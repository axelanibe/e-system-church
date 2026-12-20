import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_service.dart';

/// File d'attente hors ligne, côté application (T11).
///
/// Quand le réseau est absent, les pointages et les saisies sont
/// enregistrés localement (une clé cliente unique par action) puis
/// soumis au serveur à la reconnexion. Le serveur déduplique par
/// `cle_client` : une action déjà enregistrée n'est jamais appliquée
/// deux fois, même si elle est rejouée plusieurs fois.
class ActionEnFile {
  final String cleClient;
  final String typeAction;
  final Map<String, dynamic> charge;
  final DateTime createdAt;
  final String? erreur;
  final int tentatives;
  final bool conflit;
  final String serveur;

  const ActionEnFile({
    required this.cleClient,
    required this.typeAction,
    required this.charge,
    required this.createdAt,
    this.erreur,
    this.tentatives = 0,
    this.conflit = false,
    this.serveur = '',
  });

  ActionEnFile copie({
    Map<String, dynamic>? charge,
    String? erreur,
    bool effacerErreur = false,
    int? tentatives,
    bool? conflit,
    String? serveur,
  }) => ActionEnFile(
    cleClient: cleClient,
    typeAction: typeAction,
    charge: charge ?? this.charge,
    createdAt: createdAt,
    erreur: effacerErreur ? null : (erreur ?? this.erreur),
    tentatives: tentatives ?? this.tentatives,
    conflit: conflit ?? this.conflit,
    serveur: serveur ?? this.serveur,
  );

  Map<String, dynamic> toJson() => {
    'cle_client': cleClient,
    'type_action': typeAction,
    'charge': charge,
    'created_at': createdAt.toIso8601String(),
    if (erreur != null) 'erreur': erreur,
    'tentatives': tentatives,
    'conflit': conflit,
    'serveur': serveur,
  };

  factory ActionEnFile.fromJson(Map<String, dynamic> json) => ActionEnFile(
    cleClient: json['cle_client'] as String,
    typeAction: json['type_action'] as String,
    charge: (json['charge'] as Map<String, dynamic>?) ?? {},
    createdAt:
        DateTime.tryParse(json['created_at'] as String? ?? '') ??
        DateTime.now(),
    erreur: json['erreur'] as String?,
    tentatives: (json['tentatives'] as num?)?.toInt() ?? 0,
    conflit: json['conflit'] == true,
    serveur: json['serveur']?.toString() ?? '',
  );
}

/// Résultat du rejeu de la file locale.
class RejeuLocal {
  final int envoyees;
  final int echecs;

  const RejeuLocal({required this.envoyees, required this.echecs});
}

class FileHorsLigneService {
  FileHorsLigneService([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, Future<void>> _verrous = {};
  final Map<String, Future<RejeuLocal>> _rejeux = {};

  Future<T> _verrouiller<T>(String userId, Future<T> Function() action) {
    final avant = _verrous[userId] ?? Future<void>.value();
    final resultat = avant.then((_) => action());
    _verrous[userId] = resultat.then<void>((_) {}, onError: (_) {});
    return resultat;
  }

  String _cle(String userId) => 'file_hors_ligne_$userId';

  Future<List<ActionEnFile>> lire(String userId) async {
    final brut = await _storage.read(key: _cle(userId));
    if (brut == null || brut.isEmpty) return [];
    final decode = jsonDecode(brut);
    if (decode is! List) return [];
    return decode
        .whereType<Map<String, dynamic>>()
        .map(ActionEnFile.fromJson)
        .toList();
  }

  Future<void> sauverTout(String userId, List<ActionEnFile> actions) =>
      _verrouiller(userId, () => _sauver(userId, actions));

  Future<void> remplacer(String userId, ActionEnFile action) =>
      _verrouiller(userId, () async {
        final actions = await lire(userId);
        final i = actions.indexWhere((a) => a.cleClient == action.cleClient);
        if (i < 0) {
          actions.add(action);
        } else {
          actions[i] = action;
        }
        await _sauver(userId, actions);
      });

  Future<void> _sauver(String userId, List<ActionEnFile> actions) =>
      _storage.write(
        key: _cle(userId),
        value: jsonEncode(actions.map((a) => a.toJson()).toList()),
      );

  /// Ajoute une action à la file. La clé cliente est unique : elle
  /// sert d'identifiant d'idempotence côté serveur.
  Future<ActionEnFile> ajouter(
    String userId, {
    required String typeAction,
    required Map<String, dynamic> charge,
  }) async {
    final action = ActionEnFile(
      cleClient:
          '${DateTime.now().microsecondsSinceEpoch}-${charge.hashCode.abs()}-${Object().hashCode.abs()}',
      typeAction: typeAction,
      charge: charge,
      createdAt: DateTime.now(),
    );
    await _verrouiller(userId, () async {
      final actions = await lire(userId);
      actions.add(action);
      await _sauver(userId, actions);
    });
    return action;
  }

  Future<void> retirer(String userId, String cleClient) =>
      _verrouiller(userId, () async {
        final actions = await lire(userId);
        actions.removeWhere((a) => a.cleClient == cleClient);
        await _sauver(userId, actions);
      });

  Future<void> marquerErreur(String userId, String cleClient, String erreur) =>
      _verrouiller(userId, () async {
        final actions = await lire(userId);
        final index = actions.indexWhere((a) => a.cleClient == cleClient);
        if (index < 0) return;
        actions[index] = actions[index].copie(erreur: erreur);
        await _sauver(userId, actions);
      });

  /// Rejoue la file dans l'ordre : chaque action est soumise au
  /// serveur, puis retirée de la file locale. Une action rejetée par
  /// le serveur (données invalides) reste dans la file avec son
  /// erreur, elle n'est pas perdue.
  Future<RejeuLocal> rejouer(
    String userId,
    ApiService api, {
    String egliseId = '',
  }) {
    final enCours = _rejeux[userId];
    if (enCours != null) return enCours;
    final futur = _rejouer(userId, api, egliseId: egliseId);
    _rejeux[userId] = futur;
    return futur.whenComplete(() => _rejeux.remove(userId));
  }

  Future<RejeuLocal> _rejouer(
    String userId,
    ApiService api, {
    String egliseId = '',
  }) async {
    final actions =
        (await lire(userId)).where((a) {
          final eglise = '${a.charge['eglise_id'] ?? ''}';
          return egliseId.isEmpty || eglise.isEmpty || eglise == egliseId;
        }).toList();
    var envoyees = 0;
    var echecs = 0;
    for (final action in actions) {
      final tentative = action.copie(tentatives: action.tentatives + 1);
      await remplacer(userId, tentative);
      try {
        await api.soumettreActionHorsLigne(
          typeAction: tentative.typeAction,
          charge: tentative.charge,
          cleClient: tentative.cleClient,
        );
        await retirer(userId, tentative.cleClient);
        envoyees++;
      } on ApiException catch (e) {
        if (e.code == 'hors_ligne') break;
        final conflit = e.code == 'conflit_synchro' || e.statusCode == 409;
        await remplacer(
          userId,
          tentative.copie(
            erreur: e.message,
            conflit: conflit,
            serveur: conflit ? e.message : tentative.serveur,
          ),
        );
        echecs++;
        // Ordre gardé, une action bloquée bloque les suivantes
        // dépendantes. Aucune perte, aucun saut silencieux.
        break;
      }
    }
    return RejeuLocal(envoyees: envoyees, echecs: echecs);
  }
}
