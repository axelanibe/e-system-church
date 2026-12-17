import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';
import 'bureau_modele.dart';

/// Lot 5, synchronisation complète du logiciel ordinateur.
/// Base locale chiffrée par le coffre du système, file rejouable,
/// conflits jamais écrasés, sauvegarde locale datée vérifiée.

enum BureauEtatAction { enAttente, conflit, erreur }

class BureauActionSynchro {
  const BureauActionSynchro({
    required this.cleClient,
    required this.typeAction,
    required this.charge,
    required this.creeeLe,
    this.erreur,
    this.tentatives = 0,
    this.conflit = false,
    this.serveur = '',
  });

  factory BureauActionSynchro.depuisFile(ActionEnFile a) => BureauActionSynchro(
    cleClient: a.cleClient,
    typeAction: a.typeAction,
    charge: a.charge,
    creeeLe: a.createdAt,
    erreur: a.erreur,
    tentatives: a.tentatives,
    conflit: a.conflit,
    serveur: a.serveur,
  );

  final String cleClient;
  final String typeAction;
  final Map<String, dynamic> charge;
  final DateTime creeeLe;
  final String? erreur;
  final int tentatives;
  final bool conflit;
  final String serveur;

  BureauEtatAction get etat =>
      conflit
          ? BureauEtatAction.conflit
          : (erreur == null
              ? BureauEtatAction.enAttente
              : BureauEtatAction.erreur);

  String get libelle => switch (typeAction) {
    'bureau.membre.creer' => 'Membre créé hors ligne',
    'bureau.membre.modifier' => 'Membre modifié hors ligne',
    'bureau.membre.statut' => 'Statut membre hors ligne',
    'bureau.groupe.departement' => 'Département hors ligne',
    'bureau.groupe.famille' => 'Famille hors ligne',
    'bureau.groupe.cellule' => 'Cellule hors ligne',
    'bureau.groupe.affectation' => 'Affectation groupe hors ligne',
    'bureau.culte.creer' => 'Culte créé hors ligne',
    'bureau.culte.modifier' => 'Culte modifié hors ligne',
    'presence.pointer' => 'Présence pointée hors ligne',
    'bureau.presence.retirer' => 'Présence retirée hors ligne',
    'bureau.visiteur.creer' => 'Visiteur enregistré hors ligne',
    'bureau.visiteur.modifier' => 'Visiteur suivi hors ligne',
    'bureau.visiteur.membre' => 'Visiteur devenu membre hors ligne',
    'contribution.creer' => 'Recette créée hors ligne',
    'bureau.depense.creer' => 'Dépense créée hors ligne',
    'bureau.contribution.statut' => 'Validation recette hors ligne',
    'bureau.depense.statut' => 'Validation dépense hors ligne',
    'bureau.caisse.mouvement' => 'Mouvement caisse hors ligne',
    _ => typeAction,
  };

  String get avant => '${charge['avant'] ?? ''}';
  String get apres => '${charge['apres'] ?? ''}';
  String get auteur => '${charge['auteur'] ?? ''}';
  String get motif => '${charge['motif'] ?? ''}';
}

class BureauSauvegardeInfo {
  const BureauSauvegardeInfo({
    required this.date,
    required this.tailleOctets,
    required this.empreinte,
    this.automatique = false,
  });

  final DateTime date;
  final int tailleOctets;
  final String empreinte;
  final bool automatique;

  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'taille': tailleOctets,
    'empreinte': empreinte,
    'automatique': automatique,
  };

  factory BureauSauvegardeInfo.fromJson(Map<String, dynamic> j) =>
      BureauSauvegardeInfo(
        date: DateTime.tryParse('${j['date'] ?? ''}') ?? DateTime.now(),
        tailleOctets: (j['taille'] as num?)?.toInt() ?? 0,
        empreinte: '${j['empreinte'] ?? ''}',
        automatique: j['automatique'] == true,
      );
}

class BureauEtatSynchro {
  const BureauEtatSynchro({
    this.actions = const [],
    this.historique = const [],
    this.sauvegardes = const [],
    this.derniereSynchro,
  });

  final List<BureauActionSynchro> actions;
  final List<BureauHistorique> historique;
  final List<BureauSauvegardeInfo> sauvegardes;
  final DateTime? derniereSynchro;

  int get enAttente =>
      actions.where((a) => a.etat == BureauEtatAction.enAttente).length;
  int get conflits =>
      actions.where((a) => a.etat == BureauEtatAction.conflit).length;
  int get erreurs =>
      actions.where((a) => a.etat == BureauEtatAction.erreur).length;
  String get libelleEtat =>
      conflits > 0
          ? 'Conflit à résoudre'
          : actions.isNotEmpty
          ? 'En attente envoi'
          : 'Synchronisé';
}

/// Enveloppe versionnée de la base locale. Empreinte SHA-256 du
/// contenu, restauration refusée si compte, église ou empreinte
/// diffèrent. Le stockage réel reste le coffre chiffré système.
class BureauBaseLocale {
  const BureauBaseLocale({
    required this.compteId,
    required this.egliseId,
    required this.donnees,
    required this.historique,
    required this.actions,
    required this.creeeLe,
    this.automatique = false,
  });

  static const version = 1;

  final String compteId;
  final String egliseId;
  final BureauDonnees donnees;
  final List<BureauHistorique> historique;
  final List<ActionEnFile> actions;
  final DateTime creeeLe;
  final bool automatique;

  Map<String, dynamic> _contenu() => {
    'version': version,
    'compte_id': compteId,
    'eglise_id': egliseId,
    'creee_le': creeeLe.toIso8601String(),
    'automatique': automatique,
    'donnees': donnees.toJson(),
    'historique': historique.map((e) => e.toJson()).toList(),
    'actions': actions.map((e) => e.toJson()).toList(),
  };

  String get empreinte =>
      sha256.convert(utf8.encode(jsonEncode(_contenu()))).toString();

  String encoder() => jsonEncode({..._contenu(), 'empreinte': empreinte});

  BureauSauvegardeInfo get info => BureauSauvegardeInfo(
    date: creeeLe,
    tailleOctets: utf8.encode(encoder()).length,
    empreinte: empreinte.substring(0, 12),
    automatique: automatique,
  );

  static BureauBaseLocale decoder(
    String brut, {
    required String compteId,
    required String egliseId,
  }) {
    final decode = jsonDecode(brut);
    if (decode is! Map) throw const FormatException('Sauvegarde illisible.');
    final j = Map<String, dynamic>.from(decode);
    if (j['version'] != version) {
      throw const FormatException('Version sauvegarde inconnue.');
    }
    if (j['compte_id'] != compteId || j['eglise_id'] != egliseId) {
      throw const FormatException('Sauvegarde autre compte ou église.');
    }
    final empreinte = '${j['empreinte'] ?? ''}';
    final contenu = Map<String, dynamic>.from(j)..remove('empreinte');
    final calculee =
        sha256.convert(utf8.encode(jsonEncode(contenu))).toString();
    if (empreinte != calculee) {
      throw const FormatException('Sauvegarde corrompue, empreinte fausse.');
    }
    List<T> liste<T>(Object? brut, T Function(Map<String, dynamic>) f) =>
        brut is List
            ? brut
                .whereType<Map>()
                .map((e) => f(Map<String, dynamic>.from(e)))
                .toList()
            : <T>[];
    return BureauBaseLocale(
      compteId: compteId,
      egliseId: egliseId,
      donnees: BureauDonnees.fromJson(
        Map<String, dynamic>.from(j['donnees'] as Map? ?? const {}),
      ),
      historique: liste(j['historique'], BureauHistorique.fromJson),
      actions: liste(j['actions'], ActionEnFile.fromJson),
      creeeLe: DateTime.tryParse('${j['creee_le'] ?? ''}') ?? DateTime.now(),
      automatique: j['automatique'] == true,
    );
  }
}

/// Interface lot 5, séparée pour garder les sources tests lots 1 à 4.
abstract class BureauSourceLot5 {
  Future<BureauEtatSynchro> etatSynchro(AppState etat);
  Future<void> resoudreConflit(
    AppState etat,
    String cleClient, {
    required bool garderLocal,
  });
  Future<BureauSauvegardeInfo> sauvegarderLocale(AppState etat);
  Future<void> restaurerLocale(AppState etat);
}
