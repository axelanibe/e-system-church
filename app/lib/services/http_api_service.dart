import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/abonnement.dart';
import '../models/activites.dart';
import '../models/attestation.dart';
import '../models/annexe.dart';
import '../models/anniversaire.dart';
import '../models/announcement.dart';
import '../models/auth.dart';
import '../models/biens.dart';
import '../models/bienvenue_adresse.dart';
import '../models/bible.dart';
import '../models/campagne.dart';
import '../models/church.dart';
import '../models/code_tutelle.dart';
import '../models/contribution.dart';
import '../models/cultes.dart';
import '../models/centre_accueil.dart';
import '../models/projection_tablette.dart';
import '../models/checkin_enfant.dart';
import '../models/confiance.dart';
import '../models/corrections.dart';
import '../models/depot_sycebnl.dart';
import '../models/enfants.dart';
import '../models/ecole_biblique.dart';
import '../models/fidele.dart';
import '../models/finances.dart';
import '../models/frequentation.dart';
import '../models/gouvernance.dart';
import '../models/identite.dart';
import '../models/enseignement_audio.dart';
import '../models/medias.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../models/messagerie.dart';
import '../models/nettoyage_test.dart';
import '../models/suppression_eglise.dart';
import '../models/paiements.dart';
import '../models/parametres.dart';
import '../models/pastoral.dart';
import '../models/presences.dart';
import '../models/qr_presence.dart';
import '../models/prieres.dart';
import '../models/chaine_priere.dart';
import '../models/profil.dart';
import '../models/plateforme.dart';
import '../models/acces_plateforme.dart';
import '../models/reglages_plateforme.dart';
import '../models/transfert.dart';
import '../models/rapport.dart';
import '../models/rapport_annexe.dart';
import '../models/rapports_culte_activite.dart';
import '../models/rattachement.dart';
import '../models/rsvp.dart';
import '../models/serviteurs.dart';
import '../models/stats.dart';
import '../models/sycebnl.dart';
import '../models/temoignage.dart';
import '../models/us_restantes.dart';
import 'api_service.dart';
import 'bible_hors_ligne_service.dart';
import '../utils/plateforme.dart';
import '../utils/reseau.dart' as reseau;

/// Client HTTP de l'API e-System Church (`server/` : Fastify + JWT bearer).
/// Seule implémentation de [ApiService] : aucune donnée de démonstration,
/// tout vient de l'API réelle (listes vides quand l'église n'a rien saisi).
class HttpApiService implements ApiService {
  @override
  final String baseUrl;
  String? _token;

  /// Bible hors ligne (tranche T9) : quand l'API est injoignable, les
  /// lectures Bible / Strong / dictionnaire basculent sur les JSON
  /// bundlés dans l'appli, sans changer les écrans.
  final BibleHorsLigneService _bibleHorsLigne = BibleHorsLigneService();

  /// Jeton de rafraîchissement (un par appareil) : renouvelle le JWT sans
  /// ressaisir le mot de passe, jusqu'à déconnexion manuelle.
  String? _refreshToken;
  String? _ticketUrl;
  DateTime? _ticketUrlExpire;
  Future<void>? _ticketUrlEnCours;
  Future<AuthResult?>? _refreshEnCours;

  /// Appelée après chaque rotation réussie (nouveau JWT + nouveau jeton),
  /// pour que l'appelant persiste les deux. Jamais appelée sur un échec.
  void Function(String token, String? refreshToken)? onTokensRefreshed;

  /// Message d'attente visible pendant le réveil du serveur, par
  /// exemple « Serveur en réveil. Reprise automatique… ». Null quand
  /// l'attente se termine. Branché par l'écran de connexion.
  void Function(String? message)? onMessageAttente;

  /// Appareil déclaré hors ligne par la plateforme. Injectable pour
  /// les tests. Internet n'est nommé que si ce retour vaut vrai.
  final bool Function() _appareilHorsLigne;

  /// Attente entre deux reprises. Injectable pour les tests.
  final Future<void> Function(Duration) _attendreReprise;

  /// Délai avant d'afficher le message de réveil sur le premier essai.
  final Duration _delaiMessageReveil;

  /// Délais des trois essais de connexion. Le premier laisse le
  /// temps au serveur de se réveiller, les suivants confirment.
  final List<Duration> _delaisConnexion;

  HttpApiService({
    required this.baseUrl,
    String? token,
    String? refreshToken,
    http.Client? client,
    bool Function()? appareilHorsLigne,
    Future<void> Function(Duration)? attendreReprise,
    Duration delaiMessageReveil = const Duration(seconds: 5),
    List<Duration> delaisConnexion = const [
      Duration(seconds: 60),
      Duration(seconds: 20),
      Duration(seconds: 20),
    ],
  }) : _token = token,
       _refreshToken = refreshToken,
       _client = client ?? http.Client(),
       _appareilHorsLigne =
           appareilHorsLigne ?? (() => reseau.appareilHorsLigne),
       _attendreReprise = attendreReprise ?? Future.delayed,
       _delaiMessageReveil = delaiMessageReveil,
       _delaisConnexion = delaisConnexion;

  /// Client HTTP : injectable pour les tests (client simulé), un vrai
  /// client sinon.
  final http.Client _client;

  void setToken(String? token) {
    if (_token != token) {
      _ticketUrl = null;
      _ticketUrlExpire = null;
    }
    _token = token;
  }

  void setRefreshToken(String? token) => _refreshToken = token;

  /// Canal réel : `web` sur le web, `mobile` ailleurs. Le canal fixe la
  /// durée du JWT côté serveur (30 min web, 2 h mobile).
  String get _channel => kIsWeb ? 'web' : 'mobile';

  /// En-têtes : `Content-Type: application/json` seulement quand un corps
  /// est envoyé. Un POST sans corps (ex. accepter ou refuser un
  /// rattachement) avec ce content-type arrive corps vide au serveur, et
  /// Fastify le rejette (« Body cannot be empty when content-type is set
  /// to 'application/json' »).
  Map<String, String> _headers({required bool withBody}) => <String, String>{
    if (withBody) 'Content-Type': 'application/json',
    'x-esystem-platform': plateformeClient,
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  /// Erreur de transport précise. Internet n'est nommé que si
  /// l'appareil est déclaré hors ligne. Sinon, le serveur peut être
  /// endormi chez l'hébergeur, le message le dit. Code hors_ligne
  /// gardé, file hors ligne et replis inchangés.
  ApiException _erreurTransport() {
    if (_appareilHorsLigne()) {
      return const ApiException(
        'Pas de connexion internet. Vérifiez votre connexion et réessayez.',
        null,
        'hors_ligne',
      );
    }
    return const ApiException(
      'Serveur injoignable. Réessayez dans un instant.',
      null,
      'hors_ligne',
    );
  }

  /// Vrai si l'échec peut venir d'un serveur en réveil et mérite une
  /// reprise. Une réponse métier, 401, 403, 423 ou un code serveur
  /// précis, ne se rejoue jamais.
  bool _reprisePossible(ApiException e) {
    if (_appareilHorsLigne()) return false;
    if (e.code == 'hors_ligne' || e.code == 'serveur_injoignable') {
      return true;
    }
    final statut = e.statusCode;
    return (statut == 502 || statut == 503 || statut == 504) &&
        (e.code == null || e.code == 'reponse_illisible');
  }

  /// Appel sûr avec reprise, connexion et santé seulement. Trois
  /// essais espacés, message d'attente visible pendant le réveil.
  /// Jamais utilisé pour un paiement ou une écriture sensible, ces
  /// appels gardent [_call] direct, un seul essai.
  Future<Map<String, dynamic>> _callReprise(
    String method,
    String path, {
    Map<String, dynamic>? body,
    List<Duration>? delais,
  }) async {
    final essais = delais ?? _delaisConnexion;
    const attentes = [Duration(seconds: 3), Duration(seconds: 6)];
    ApiException? derniere;
    for (var i = 0; i < essais.length; i++) {
      Timer? minuteur;
      if (i == 0) {
        minuteur = Timer(_delaiMessageReveil, () {
          onMessageAttente?.call('Serveur en réveil. Reprise automatique…');
        });
      }
      try {
        final data = await _call(
          method,
          path,
          body: body,
          rafraichir: false,
          delai: essais[i],
        );
        minuteur?.cancel();
        onMessageAttente?.call(null);
        return data;
      } on ApiException catch (e) {
        minuteur?.cancel();
        derniere = e;
        if (!_reprisePossible(e) || i == essais.length - 1) {
          onMessageAttente?.call(null);
          rethrow;
        }
        onMessageAttente?.call('Serveur en réveil. Reprise automatique…');
        await _attendreReprise(
          attentes[i < attentes.length ? i : attentes.length - 1],
        );
      }
    }
    onMessageAttente?.call(null);
    throw derniere ?? _erreurTransport();
  }

  /// Appel HTTP générique : renvoie le JSON décodé, ou lève [ApiException].
  /// Sur 401 d'un appel authentifié, le jeton est rafraîchi une fois et
  /// l'appel est rejoué (sauf pour `/auth/refresh` et `/auth/login`).
  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool rafraichir = true,
    Duration delai = const Duration(seconds: 20),
  }) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query?.isEmpty ?? true ? null : query);
    final headers = _headers(withBody: body != null);
    http.Response res;
    try {
      switch (method) {
        case 'GET':
          res = await _client.get(uri, headers: headers).timeout(delai);
        case 'POST':
          res = await _client
              .post(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(delai);
        case 'PATCH':
          res = await _client
              .patch(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(delai);
        case 'DELETE':
          res = await _client
              .delete(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(delai);
        default:
          throw const ApiException('Méthode HTTP inconnue.');
      }
    } on TimeoutException {
      // Délai dépassé, serveur lent ou réveil hébergeur. Internet peut
      // être présent, ne pas l'accuser. Code hors_ligne gardé, file
      // hors ligne et replis inchangés.
      throw _erreurTransport();
    } on SocketException {
      throw _erreurTransport();
    } on http.ClientException {
      // Échec de transport seulement, aucune réponse serveur reçue.
      // Une réponse 401 ou 423 ne passe jamais ici. Un serveur
      // endormi chez l'hébergeur échoue aussi ici, sans en-têtes
      // CORS, le navigateur bloque alors l'appel.
      throw _erreurTransport();
    }
    // Les routes à tableau nu (GET /moi/rapports-annexe/recus,
    // GET /budgets-mensuels) renvoient un JSON qui n'est pas un
    // objet : on enveloppe la liste pour garder le type de retour
    // (la liste se lit ensuite via `data['items']`, comme `_items`).
    dynamic brut;
    try {
      brut = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
    } on FormatException {
      // Réponse reçue mais illisible. Ce n'est pas un échec réseau.
      throw ApiException(
        'Le serveur a renvoyé une réponse illisible. Réessayez.',
        res.statusCode,
        'reponse_illisible',
      );
    }
    final Map<String, dynamic> data =
        brut is Map<String, dynamic>
            ? brut
            : brut is List<dynamic>
            ? <String, dynamic>{'items': brut}
            : <String, dynamic>{};
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (_token != null &&
          path != '/auth/ticket-url' &&
          !path.startsWith('/auth/')) {
        await assurerTicketUrl();
      }
      return data;
    }
    if (res.statusCode == 401 &&
        rafraichir &&
        _token != null &&
        _refreshToken != null &&
        path != '/auth/refresh' &&
        path != '/auth/login') {
      if (await _rafraichir()) {
        return _call(
          method,
          path,
          body: body,
          query: query,
          rafraichir: false,
          delai: delai,
        );
      }
    }
    throw ApiException(
      (data['message'] as String?) ?? 'Erreur ${res.statusCode}.',
      res.statusCode,
      data['error'] as String?,
      (data['retry_after_seconds'] as num?)?.toInt(),
      data,
    );
  }

  /// Appel `/auth/refresh` : nouveau JWT + nouveau jeton (rotation).
  /// Renvoie null si la session est expirée. Un échec réseau ne
  /// déconnecte pas : l'erreur est relayée telle quelle.
  Future<AuthResult?> _refreshCallInterne() async {
    final refreshToken = _refreshToken;
    if (refreshToken == null) return null;
    try {
      final data = await _call(
        'POST',
        '/auth/refresh',
        body: {'refresh_token': refreshToken},
        rafraichir: false,
      );
      final result = AuthResult.fromJson(data);
      setToken(result.token);
      _refreshToken = result.refreshToken;
      onTokensRefreshed?.call(result.token, result.refreshToken);
      return result;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        setToken(null);
        _refreshToken = null;
        return null;
      }
      rethrow;
    }
  }

  Future<AuthResult?> _refreshCall() {
    final enCours = _refreshEnCours;
    if (enCours != null) return enCours;
    final futur = _refreshCallInterne().whenComplete(() {
      _refreshEnCours = null;
    });
    _refreshEnCours = futur;
    return futur;
  }

  @override
  String? get ticketUrl =>
      _ticketUrlExpire != null && _ticketUrlExpire!.isAfter(DateTime.now())
          ? _ticketUrl
          : null;

  @override
  Future<void> assurerTicketUrl() {
    if (ticketUrl != null || _token == null) return Future.value();
    final enCours = _ticketUrlEnCours;
    if (enCours != null) return enCours;
    final futur = () async {
      try {
        final data = await _call('POST', '/auth/ticket-url');
        _ticketUrl = data['ticket'] as String?;
        final secondes = (data['expires_in'] as num?)?.toInt() ?? 600;
        _ticketUrlExpire = DateTime.now().add(
          Duration(seconds: secondes > 60 ? secondes - 60 : secondes),
        );
      } catch (_) {
        _ticketUrl = null;
        _ticketUrlExpire = null;
      }
    }().whenComplete(() => _ticketUrlEnCours = null);
    _ticketUrlEnCours = futur;
    return futur;
  }

  /// Rafraîchit le JWT par le jeton de rafraîchissement (rotation).
  /// Renvoie faux si la session est expirée ou injoignable.
  Future<bool> _rafraichir() async {
    try {
      return await _refreshCall() != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthResult> refresh() async {
    final result = await _refreshCall();
    if (result == null) {
      throw const ApiException(
        'Session expirée. Connectez-vous à nouveau.',
        401,
      );
    }
    return result;
  }

  @override
  Future<void> logout() async {
    try {
      await _call(
        'POST',
        '/auth/logout',
        body: {if (_refreshToken != null) 'refresh_token': _refreshToken},
      );
    } catch (_) {
      // Hors ligne ou session déjà expirée : la déconnexion locale a lieu
      // quand même, le jeton serveur expire seul.
    }
    setToken(null);
    _refreshToken = null;
  }

  /// Liste générique : `GET` + `data['items']`.
  List<T> _items<T>(
    Map<String, dynamic> data,
    T Function(Map<String, dynamic>) fromJson,
  ) =>
      (data['items'] as List<dynamic>? ?? [])
          .map((e) => fromJson(e as Map<String, dynamic>))
          .toList();

  /// Toutes les pages d'une liste CRUD, 100 par page au maximum,
  /// plafond serveur. Le total renvoyé par le serveur arrête la
  /// boucle, aucun élément n'est perdu ni inventé.
  Future<List<T>> _itemsToutesPages<T>(
    String path,
    T Function(Map<String, dynamic>) fromJson, {
    Map<String, dynamic> query = const {},
  }) async {
    final tout = <T>[];
    var offset = 0;
    while (true) {
      final data = await _call(
        'GET',
        path,
        query: _q({...query, 'limit': 100, 'offset': offset}),
      );
      final page = _items(data, fromJson);
      tout.addAll(page);
      final total = (data['total'] as num?)?.toInt() ?? tout.length;
      if (page.isEmpty || tout.length >= total) break;
      offset = tout.length;
    }
    return tout;
  }

  /// Paramètres de requête : on ne garde que les valeurs non nulles.
  Map<String, String> _q(Map<String, dynamic> params) => {
    for (final e in params.entries)
      if (e.value != null) e.key: e.value.toString(),
  };

  @override
  Future<AuthResult> login({
    required String identifiant,
    required String password,
    bool plateforme = false,
    bool bureau = false,
    String? code2fa,
  }) async {
    // Connexion reprise trois fois si le serveur se réveille.
    // Premier délai long, message d'attente visible, aucune reprise
    // sur réponse métier, identifiant refusé ou compte verrouillé.
    final data = await _callReprise(
      'POST',
      '/auth/login',
      body: {
        'identifiant': identifiant,
        'password': password,
        'plateforme': plateforme,
        'bureau': bureau,
        'channel': _channel,
        if (code2fa != null && code2fa.isNotEmpty) 'code_2fa': code2fa,
      },
    );
    final result = AuthResult.fromJson(data);
    setToken(result.token);
    _refreshToken = result.refreshToken;
    return result;
  }

  @override
  Future<AuthResult> register({
    required String churchName,
    required String city,
    String? churchPhone,
    String? churchEmail,
    required String adminName,
    required String adminEmail,
    String? adminPhone,
    required String password,
    String? parentCode,
    String? logoBase64,
    String? logoFilename,
    int? packCapaciteGo,
    String? paysIso,
    String? country,
    String? affiliation,
    String? nomMinistere,
    String? nomTemple,
    String? adresse,
  }) async {
    final data = await _call(
      'POST',
      '/auth/register',
      body: {
        'eglise': {
          'name': churchName,
          'city': city,
          if (churchPhone != null) 'phone': churchPhone,
          if (churchEmail != null) 'email': churchEmail,
          if (parentCode != null) 'parent_code': parentCode,
          if (packCapaciteGo != null) 'pack_capacite_go': packCapaciteGo,
          if (paysIso != null) 'pays': paysIso,
          if (country != null) 'country': country,
          if (affiliation != null) 'affiliation': affiliation,
          if (nomMinistere != null && nomMinistere.isNotEmpty)
            'nom_ministere': nomMinistere,
          if (nomTemple != null && nomTemple.isNotEmpty)
            'nom_temple': nomTemple,
          if (adresse != null && adresse.isNotEmpty) 'adresse': adresse,
        },
        'admin': {
          'full_name': adminName,
          'email': adminEmail,
          if (adminPhone != null) 'phone': adminPhone,
          'password': password,
        },
        'channel': _channel,
      },
    );
    final result = AuthResult.fromJson(data);
    setToken(result.token);
    _refreshToken = result.refreshToken;
    if (logoBase64 != null) {
      // Logo choisi à l'inscription : téléversé après la création,
      // comme dans Mon église (même route, même limite de 2 Mo).
      final logoUrl = await uploadLogo(
        churchId: result.church.id,
        base64: logoBase64,
        filename: logoFilename,
      );
      return AuthResult(
        token: result.token,
        refreshToken: result.refreshToken,
        user: result.user,
        church: result.church.avecLogo(logoUrl),
        eglises: [
          for (final appartenance in result.eglises)
            appartenance.church.id == result.church.id
                ? Membership(
                  church: appartenance.church.avecLogo(logoUrl),
                  role: appartenance.role,
                )
                : appartenance,
        ],
        rattachement: result.rattachement,
      );
    }
    return result;
  }

  @override
  Future<Map<String, dynamic>> demandePareFeu(Map<String, dynamic> payload) =>
      _call('POST', '/auth/pare-feu/demandes', body: payload);

  @override
  Future<Map<String, dynamic>> verifierQuotaAnnexe({
    String? codeTutelle,
    String? mereId,
  }) => _call(
    'POST',
    '/auth/quota-annexe/verifier',
    body: {
      if (codeTutelle != null && codeTutelle.isNotEmpty)
        'code_tutelle': codeTutelle,
      if (mereId != null && mereId.isNotEmpty) 'mere_id': mereId,
    },
  );

  @override
  Future<List<Map<String, dynamic>>> demandesPareFeuPlateforme() async {
    final data = await _call('GET', '/plateforme/pare-feu');
    final items = data['demandes'] ?? data['items'] ?? const [];
    return [
      for (final item in items as List) Map<String, dynamic>.from(item as Map),
    ];
  }

  @override
  Future<Map<String, dynamic>> demandePareFeuPlateforme(String id) =>
      _call('GET', '/plateforme/pare-feu/$id');

  @override
  Future<Map<String, dynamic>> deciderPareFeuPlateforme(
    String id, {
    required String decision,
    String? motif,
  }) => _call(
    'POST',
    '/plateforme/pare-feu/$id/decision',
    body: {'decision': decision, if (motif != null) 'motif': motif},
  );

  @override
  Future<MeResult> me() async =>
      MeResult.fromJson(await _call('GET', '/moi/eglise'));

  // -- Mot de passe et accès fidèle (modules 15-16) -------------------------
  @override
  Future<bool> forgotPassword({required String email}) async {
    final data = await _call(
      'POST',
      '/auth/mot-de-passe-oublie',
      body: {'email': email},
    );
    return data['email_envoye'] as bool? ?? false;
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    await _call(
      'POST',
      '/auth/reinitialiser-mot-de-passe',
      body: {'token': token, 'mot_de_passe': password},
    );
  }

  @override
  Future<void> resetPasswordCode({
    required String email,
    required String code,
    required String password,
  }) async {
    await _call(
      'POST',
      '/auth/reinitialiser-mot-de-passe-code',
      body: {'email': email, 'code': code, 'mot_de_passe': password},
    );
  }

  @override
  Future<void> initPassword({
    required String token,
    required String password,
  }) async {
    await _call(
      'POST',
      '/auth/initialiser-mot-de-passe',
      body: {'token': token, 'mot_de_passe': password},
    );
  }

  @override
  Future<void> changePassword({
    required String ancien,
    required String nouveau,
  }) async {
    await _call(
      'POST',
      '/auth/changer-mot-de-passe',
      body: {'ancien': ancien, 'nouveau': nouveau},
    );
  }

  @override
  Future<String> inviter({
    required String email,
    required String role,
    String? memberId,
    String? fullName,
  }) async {
    final data = await _call(
      'POST',
      '/auth/inviter',
      body: {
        'email': email,
        'role': role,
        if (memberId != null) 'member_id': memberId,
        if (fullName != null) 'full_name': fullName,
      },
    );
    return data['lien_invitation'] as String;
  }

  @override
  Future<String> adminResetLink({required String email}) async {
    final data = await _call(
      'POST',
      '/auth/admin/lien-reinitialisation',
      body: {'email': email},
    );
    return data['message'] as String? ?? 'Lien envoyé au destinataire.';
  }

  @override
  Future<FideleInscriptionResult> registerFidele({
    required String email,
    required String password,
    required String matricule,
    String? codeFidele,
  }) async {
    final data = await _call(
      'POST',
      '/auth/inscription-fidele',
      body: {
        'email': email,
        'mot_de_passe': password,
        'matricule': matricule,
        if (codeFidele != null && codeFidele.isNotEmpty)
          'code_fidele': codeFidele,
        'channel': _channel,
      },
    );
    final result = FideleInscriptionResult.fromJson(data);
    if (result.auth != null) {
      setToken(result.auth!.token);
      _refreshToken = result.auth!.refreshToken;
    }
    return result;
  }

  @override
  Future<FideleInscriptionResult> registerMembreParCode({
    required String nomPrenom,
    String? email,
    String? telephone,
    required String password,
    String? codeEglise,
    String? egliseId,
    String? invitationCode,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
  }) async {
    final data = await _call(
      'POST',
      '/auth/inscription-par-code',
      body: {
        'nom_prenom': nomPrenom,
        if (email != null) 'email': email,
        if (telephone != null) 'telephone': telephone,
        'mot_de_passe': password,
        if (codeEglise != null) 'code_eglise': codeEglise,
        if (egliseId != null) 'eglise_id': egliseId,
        if (invitationCode != null) 'invitation_code': invitationCode,
        if (birthDate != null) 'birth_date': birthDate,
        if (anneeNaissanceVisible != null)
          'annee_naissance_visible': anneeNaissanceVisible,
        if (sexe != null) 'sexe': sexe,
        if (department != null) 'department': department,
        if (fonction != null) 'fonction': fonction,
        'channel': _channel,
      },
    );
    final result = FideleInscriptionResult.fromJson(data);
    if (result.auth != null) {
      setToken(result.auth!.token);
      _refreshToken = result.auth!.refreshToken;
    }
    return result;
  }

  @override
  Future<Map<String, dynamic>> creerInvitationGroupe({
    required String typeGroupe,
    required String nomGroupe,
    String? groupeId,
  }) async => _call(
    'POST',
    '/invitations-groupe',
    body: {
      'type_groupe': typeGroupe,
      'nom_groupe': nomGroupe,
      if (groupeId != null) 'groupe_id': groupeId,
    },
  );

  @override
  Future<Map<String, dynamic>> resoudreInvitationGroupe(String code) async =>
      _call('GET', '/invitations-groupe/resoudre/$code');

  @override
  Future<FideleProfil> getMoi() async =>
      FideleProfil.fromJson(await _call('GET', '/moi'));

  @override
  Future<AppUser> modifierProfil({
    String? fullName,
    String? email,
    String? phone,
    String? birthDate,
    bool? anneeNaissanceVisible,
  }) async {
    final data = await _call(
      'PATCH',
      '/moi/profil',
      body: {
        if (fullName != null) 'full_name': fullName,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
        if (birthDate != null) 'birth_date': birthDate,
        if (anneeNaissanceVisible != null)
          'annee_naissance_visible': anneeNaissanceVisible,
      },
    );
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> supprimerCompte({required String motDePasse}) async {
    await _call('DELETE', '/moi/compte', body: {'mot_de_passe': motDePasse});
  }

  @override
  Future<List<DemandeLiaison>> getDemandesLiaison() async {
    final data = await _call('GET', '/membres/demandes-liaison');
    return (data['demandes'] as List<dynamic>? ?? [])
        .map((e) => DemandeLiaison.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> decideDemandeLiaison(String id, {required bool accept}) async {
    await _call(
      'POST',
      '/membres/demandes-liaison/$id/${accept ? 'valider' : 'refuser'}',
    );
  }

  @override
  Future<List<Announcement>> getMesAnnonces() async {
    final data = await _call('GET', '/moi/annonces');
    return (data['annonces'] as List<dynamic>? ?? [])
        .map((e) => Announcement.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<NotificationFidele>> getMesNotifications() async {
    final data = await _call('GET', '/moi/notifications');
    return (data['notifications'] as List<dynamic>? ?? [])
        .map(
          (e) =>
              NotificationFidele.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  @override
  Future<void> marquerNotificationLue(String id) async {
    await _call('POST', '/moi/notifications/$id/lue');
  }

  @override
  Future<int> getAnnoncesNonLues() async {
    final data = await _call('GET', '/moi/annonces');
    return (data['non_lues'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> marquerAnnonceLue(String id) async {
    await _call('POST', '/moi/annonces/$id/lue');
  }

  @override
  Future<List<Culte>> getMesCultes() async {
    final data = await _call('GET', '/moi/cultes');
    return (data['cultes'] as List<dynamic>? ?? [])
        .map((e) => Culte.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Activite>> getMesActivites() async {
    final data = await _call('GET', '/moi/activites');
    return (data['activites'] as List<dynamic>? ?? [])
        .map((e) => Activite.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Activite> getMonActivite(String id) async {
    final data = await _call('GET', '/moi/activites/$id');
    return Activite.fromJson(
      Map<String, dynamic>.from(data['activite'] as Map),
    );
  }

  @override
  Future<List<Presence>> getMesPresences() async {
    final data = await _call('GET', '/moi/presences');
    return (data['presences'] as List<dynamic>? ?? [])
        .map((e) => Presence.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Contribution>> getMesContributions() async {
    final data = await _call('GET', '/moi/contributions');
    return (data['contributions'] as List<dynamic>? ?? [])
        .map((e) => Contribution.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Attestation>> getMesAttestations() async {
    final data = await _call('GET', '/moi/attestations');
    return (data['attestations'] as List<dynamic>? ?? [])
        .map((e) => Attestation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<MaCarte> getMaCarte() async =>
      MaCarte.fromJson(await _call('GET', '/moi/carte'));

  @override
  Future<MaCellule> getMaCellule() async =>
      MaCellule.fromJson(await _call('GET', '/moi/cellule'));

  @override
  Future<FilMessages> getMesMessages() async =>
      FilMessages.fromJson(await _call('GET', '/moi/messages'));

  @override
  Future<MessageFidele> envoyerMessageFidele({required String corps}) async {
    final data = await _call('POST', '/moi/messages', body: {'corps': corps});
    return MessageFidele.fromJson(data['message'] as Map<String, dynamic>);
  }

  // -- Messagerie (T-Msg-1) : seules des méthodes de route, la couche
  // [_call] n'est pas touchée. Les listes nues sont lues via
  // `data['items']` (enveloppe de [_call]).
  @override
  String? get token => _token;

  @override
  Future<List<ConversationMessagerie>> getConversationsMessagerie() async {
    final data = await _call('GET', '/messagerie/conversations');
    final items = (data['items'] as List<dynamic>? ?? []);
    return items
        .map((e) => ConversationMessagerie.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ConversationMessagerie> getConversationMessagerie(String id) async {
    final data = await _call('GET', '/messagerie/conversations/$id');
    return ConversationMessagerie.fromJson(data);
  }

  @override
  Future<ConversationMessagerie> creerConversationMessagerie({
    required String type,
    String? title,
    required List<String> participantMemberIds,
    String dureeType = 'permanent',
    int? dureeMois,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/conversations',
      body: {
        'type': type,
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
        'participant_member_ids': participantMemberIds,
        'duree_type': dureeType,
        if (dureeMois != null) 'duree_mois': dureeMois,
      },
    );
    return ConversationMessagerie.fromJson(data);
  }

  @override
  Future<List<MessageMessagerie>> getMessagesConversation(
    String conversationId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final data = await _call(
      'GET',
      '/messagerie/conversations/$conversationId/messages',
      query: {'limit': '$limit', 'offset': '$offset'},
    );
    final items = (data['items'] as List<dynamic>? ?? []);
    return items
        .map((e) => MessageMessagerie.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<MessageMessagerie> envoyerMessageConversation(
    String conversationId, {
    required String content,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/conversations/$conversationId/messages',
      body: {'content': content, 'type': 'text'},
    );
    return MessageMessagerie.fromJson(data);
  }

  // -- Messagerie, signalement / modération (tranche T-Msg-4) -----------

  @override
  Future<MessageMessagerie> modifierMessageConversation(
    String conversationId,
    String messageId, {
    required String content,
  }) async {
    final data = await _call(
      'PATCH',
      '/messagerie/conversations/$conversationId/messages/$messageId',
      body: {'content': content},
    );
    return MessageMessagerie.fromJson(data);
  }

  @override
  Future<MessageMessagerie> supprimerMessageConversation(
    String conversationId,
    String messageId,
  ) async {
    final data = await _call(
      'DELETE',
      '/messagerie/conversations/$conversationId/messages/$messageId',
    );
    return MessageMessagerie.fromJson(data);
  }

  @override
  Future<Signalement> signalerContenu({
    required String targetType,
    required String targetId,
    required String motif,
    String? description,
    String destinataire = 'local',
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/signalements',
      body: {
        'target_type': targetType,
        'target_id': targetId,
        'reason': motif,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'routed_to': destinataire,
      },
    );
    return Signalement.fromJson(data);
  }

  @override
  Future<List<Signalement>> getSignalementsModeration({
    String? statut,
    String? motif,
  }) async {
    final data = await _call(
      'GET',
      '/messagerie/signalements',
      query: {
        if (statut != null) 'statut': statut,
        if (motif != null) 'motif': motif,
      },
    );
    final items = (data['items'] as List<dynamic>? ?? []);
    return items
        .map((e) => Signalement.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Signalement> getSignalement(String id) async {
    final data = await _call('GET', '/messagerie/signalements/$id');
    return Signalement.fromJson(data);
  }

  @override
  Future<ModerationAction> traiterSignalement(
    String id, {
    required String action,
    int? dureeHeures,
    required String notes,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/signalements/$id/actions',
      body: {
        'action': action,
        if (dureeHeures != null) 'duree_heures': dureeHeures,
        'notes': notes,
      },
    );
    return ModerationAction.fromJson(data);
  }

  @override
  Future<Signalement> escaladerSignalement(
    String id, {
    required String destination,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/signalements/$id/escalade',
      body: {'destination': destination},
    );
    // La route renvoie un résumé (id, routed_to, status) : on relit
    // le détail complet pour l'écran.
    if (data.containsKey('evidence_snapshot')) {
      return Signalement.fromJson(data);
    }
    return getSignalement(id);
  }

  @override
  Future<List<SanctionMessagerie>> getMesSanctions() async {
    final data = await _call('GET', '/messagerie/mes-sanctions');
    final items = (data['items'] as List<dynamic>? ?? []);
    return items
        .map((e) => SanctionMessagerie.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> bloquerMembre(String memberId) async {
    await _call('POST', '/messagerie/blocages', body: {'member_id': memberId});
  }

  @override
  Future<void> debloquerMembre(String memberId) async {
    await _call('DELETE', '/messagerie/blocages/$memberId');
  }

  @override
  Future<List<UtilisateurBloque>> getUtilisateursBloques() async {
    final data = await _call('GET', '/messagerie/blocages');
    return (data['items'] as List<dynamic>? ?? [])
        .map((e) => UtilisateurBloque.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<RecoursMessagerie> contesterSanction(
    String signalementId, {
    String? moderationActionId,
    String? motif,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/signalements/$signalementId/recours',
      body: {
        if (moderationActionId != null)
          'moderation_action_id': moderationActionId,
        if (motif != null && motif.trim().isNotEmpty) 'reason': motif.trim(),
      },
    );
    return RecoursMessagerie.fromJson(data);
  }

  @override
  Future<List<RecoursMessagerie>> getRecoursSignalement(String id) async {
    final data = await _call('GET', '/messagerie/signalements/$id/recours');
    final items = (data['items'] as List<dynamic>? ?? []);
    return items
        .map((e) => RecoursMessagerie.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<RecoursMessagerie> traiterRecours(
    String id, {
    required String statut,
  }) async {
    final data = await _call(
      'POST',
      '/messagerie/recours/$id/traiter',
      body: {'statut': statut},
    );
    return RecoursMessagerie.fromJson(data);
  }

  /// Notifications push (tranche push FCM) : enregistrement du jeton
  /// FCM de cet appareil, pour recevoir les nouveaux messages en push.
  @override
  Future<void> enregistrerJetonPush({
    required String jeton,
    required String plateforme,
  }) async {
    await _call(
      'POST',
      '/messagerie/jetons',
      body: {'jeton': jeton, 'plateforme': plateforme},
    );
  }

  /// Notifications push (tranche push FCM) : retrait du jeton FCM à la
  /// déconnexion, pour ne plus recevoir de push sur cet appareil.
  @override
  Future<void> retirerJetonPush({required String jeton}) async {
    await _call('DELETE', '/messagerie/jetons', body: {'jeton': jeton});
  }

  // -- Témoignages (lot 3c) -------------------------------------------------
  @override
  @override
  Future<CentreAccueilData> getCentreAccueil() async =>
      CentreAccueilData.fromJson(await _call('GET', '/centre-accueil'));

  @override
  Future<DemandeCentreAccueil> creerDemandeCentreAccueil(
    Map<String, dynamic> corps,
  ) async => DemandeCentreAccueil.fromJson(
    await _call('POST', '/centre-accueil/demandes', body: corps),
  );

  @override
  Future<DemandeCentreAccueil> majDemandeCentreAccueil(
    String id,
    Map<String, dynamic> corps,
  ) async => DemandeCentreAccueil.fromJson(
    await _call('PATCH', '/centre-accueil/demandes/$id', body: corps),
  );

  @override
  Future<SessionQrCentreAccueil> creerSessionQrCentreAccueil() async =>
      SessionQrCentreAccueil.fromJson(
        await _call('POST', '/centre-accueil/session-qr', body: const {}),
      );

  @override
  Future<String> egliseCentreAccueilPublic(String jeton) async {
    final data = await _call('GET', '/public/centre-accueil/$jeton');
    return '${data['eglise'] ?? ''}';
  }

  @override
  Future<void> envoyerDemandeCentreAccueilPublic(
    String jeton,
    Map<String, dynamic> corps,
  ) async {
    await _call('POST', '/public/centre-accueil/$jeton/demandes', body: corps);
  }

  @override
  Future<ProjectionTabletteData> getProjectionTablette() async =>
      ProjectionTabletteData.fromJson(
        await _call('GET', '/projection-tablette'),
      );

  @override
  Future<AppairageProjection> creerSessionProjectionTablette() async =>
      AppairageProjection.fromJson(
        await _call('POST', '/projection-tablette/session', body: const {}),
      );

  @override
  Future<AppairageProjection> appairerProjectionTablette(
    Map<String, dynamic> corps,
  ) async => AppairageProjection.fromJson(
    await _call('POST', '/projection-tablette/appairer', body: corps),
  );

  @override
  Future<void> revoquerSessionProjectionTablette(String id) async {
    await _call(
      'POST',
      '/projection-tablette/sessions/$id/revoquer',
      body: const {},
    );
  }

  @override
  Future<void> reglagesProjectionTablette(bool directPasteur) async {
    await _call(
      'PATCH',
      '/projection-tablette/reglages',
      body: {'direct_pasteur': directPasteur},
    );
  }

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTablette(
    Map<String, dynamic> corps,
  ) async => DemandeProjectionTablette.fromJson(
    await _call('POST', '/projection-tablette/demandes', body: corps),
  );

  @override
  Future<DemandeProjectionTablette> majDemandeProjectionTablette(
    String id,
    Map<String, dynamic> corps,
  ) async => DemandeProjectionTablette.fromJson(
    await _call('PATCH', '/projection-tablette/demandes/$id', body: corps),
  );

  @override
  Future<Map<String, dynamic>> contenuDemandeProjectionTablette(
    String id,
  ) async => _call('GET', '/projection-tablette/demandes/$id/contenu');

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTabletteBinaire(
    Map<String, dynamic> corps,
    Uint8List octets, {
    void Function(double progression)? surProgression,
  }) async {
    final clientUuid = '${corps['client_uuid'] ?? ''}';
    if (clientUuid.isEmpty || octets.isEmpty) {
      return creerDemandeProjectionTablette(corps);
    }
    const tailleMorceau = 1024 * 1024;
    final total = (octets.length + tailleMorceau - 1) ~/ tailleMorceau;
    var recus = <int>{};
    try {
      final etat = await _call(
        'GET',
        '/projection-tablette/demandes/morceaux/$clientUuid',
      );
      recus = {
        for (final e in (etat['recus'] as List? ?? const []))
          if (e is num) e.toInt(),
      };
    } on ApiException catch (e) {
      // Ancien serveur, repli base64 seulement route absente.
      if (e.statusCode == 404) {
        return creerDemandeProjectionTablette({
          ...corps,
          'contenu_base64': base64Encode(octets),
        });
      }
      rethrow;
    }
    var envoyes = recus.fold<int>(
      0,
      (somme, i) =>
          somme + min(tailleMorceau, octets.length - i * tailleMorceau),
    );
    surProgression?.call(octets.isEmpty ? 1 : envoyes / octets.length);
    final metadata = base64UrlEncode(
      utf8.encode(jsonEncode({...corps, 'taille': octets.length})),
    ).replaceAll('=', '');
    final aEnvoyer = [
      for (var i = 0; i < total; i++)
        if (!recus.contains(i)) i,
    ];
    var curseur = 0;
    Future<void> travailleur() async {
      while (curseur < aEnvoyer.length) {
        final index = aEnvoyer[curseur++];
        final debut = index * tailleMorceau;
        final fin = min(debut + tailleMorceau, octets.length);
        Object? derniere;
        for (var essai = 0; essai < 3; essai++) {
          try {
            final requete = http.StreamedRequest(
              'POST',
              Uri.parse('$baseUrl/projection-tablette/demandes/morceaux'),
            );
            requete.headers.addAll({
              ..._headers(withBody: false),
              'content-type': 'application/octet-stream',
              'x-projection-metadata': metadata,
              'x-projection-index': '$index',
              'x-projection-total': '$total',
            });
            requete.contentLength = fin - debut;
            final envoi = _client
                .send(requete)
                .timeout(const Duration(seconds: 45));
            requete.sink.add(Uint8List.sublistView(octets, debut, fin));
            await requete.sink.close();
            final reponse = await envoi;
            final corpsReponse = await reponse.stream.bytesToString();
            if (reponse.statusCode >= 200 && reponse.statusCode < 300) {
              derniere = null;
              break;
            }
            final data =
                corpsReponse.isEmpty
                    ? <String, dynamic>{}
                    : jsonDecode(corpsReponse) as Map<String, dynamic>;
            throw ApiException(
              '${data['message'] ?? 'Morceau refusé.'}',
              reponse.statusCode,
              data['error']?.toString(),
            );
          } catch (e) {
            derniere = e;
            if (e is ApiException && e.statusCode != null) rethrow;
            if (essai < 2) {
              await Future<void>.delayed(
                Duration(milliseconds: 350 * (essai + 1)),
              );
            }
          }
        }
        if (derniere != null) throw _erreurTransport();
        envoyes += fin - debut;
        surProgression?.call(envoyes / octets.length);
      }
    }

    // Deux morceaux parallèles, ordre serveur par index, reprise exacte.
    await Future.wait([travailleur(), travailleur()]);
    surProgression?.call(0.98);
    final demande = DemandeProjectionTablette.fromJson(
      await _call(
        'POST',
        '/projection-tablette/demandes/morceaux/finaliser',
        body: {...corps, 'taille': octets.length},
        delai: const Duration(seconds: 45),
      ),
    );
    surProgression?.call(1);
    return demande;
  }

  @override
  Future<Uint8List> contenuBinaireDemandeProjectionTablette(String id) async {
    Future<http.Response> lire() => _client
        .get(
          Uri.parse(
            '$baseUrl/projection-tablette/demandes/$id/contenu-binaire',
          ),
          headers: _headers(withBody: false),
        )
        .timeout(const Duration(seconds: 45));
    var reponse = await lire();
    if (reponse.statusCode == 401 && await _rafraichir()) {
      reponse = await lire();
    }
    if (reponse.statusCode >= 200 && reponse.statusCode < 300) {
      return reponse.bodyBytes;
    }
    Map<String, dynamic> data = const {};
    try {
      final decode = jsonDecode(reponse.body);
      if (decode is Map<String, dynamic>) data = decode;
    } catch (_) {}
    throw ApiException(
      '${data['message'] ?? 'Contenu indisponible.'}',
      reponse.statusCode,
      data['error']?.toString(),
    );
  }

  @override
  Future<void> journalTelevisionIntelligente(Map<String, dynamic> corps) async {
    await _call('POST', '/projection-tablette/television/journal', body: corps);
  }

  @override
  Future<TemoignagesPageData> getTemoignages() async =>
      TemoignagesPageData.fromJson(await _call('GET', '/temoignages'));

  @override
  Future<Temoignage> publierTemoignage({
    String? texte,
    Uint8List? mediaOctets,
    String? mediaNom,
    String? mediaMime,
  }) async {
    final data = await _call(
      'POST',
      '/temoignages',
      // Une vidéo de 25 Mo part en base64 (~33 Mo) : le délai de 20 s
      // des appels courants est trop court sur une connexion lente.
      delai: const Duration(seconds: 120),
      body: {
        if (texte != null && texte.trim().isNotEmpty) 'texte': texte.trim(),
        if (mediaOctets != null) ...{
          'media_base64': base64Encode(mediaOctets),
          if (mediaMime != null) 'media_mime': mediaMime,
          if (mediaNom != null) 'media_nom': mediaNom,
        },
      },
    );
    return Temoignage.fromJson(data);
  }

  @override
  Future<Temoignage> modererTemoignage(
    String id,
    String statut, {
    String? motifRejet,
  }) async => Temoignage.fromJson(
    await _call(
      'POST',
      '/temoignages/$id/moderer',
      body: {
        'statut': statut,
        if (motifRejet != null && motifRejet.trim().isNotEmpty)
          'motif_rejet': motifRejet.trim(),
      },
    ),
  );

  @override
  Future<void> supprimerTemoignage(String id) async {
    await _call('DELETE', '/temoignages/$id');
  }

  @override
  String urlMediaTemoignage(Temoignage temoignage) {
    final chemin = temoignage.urlMedia;
    if (chemin == null || chemin.isEmpty) return '';
    final ticket = ticketUrl;
    if (ticket == null || ticket.isEmpty) {
      unawaited(assurerTicketUrl());
      return '$baseUrl$chemin';
    }
    return Uri.parse(
      '$baseUrl$chemin',
    ).replace(queryParameters: {'ticket': ticket}).toString();
  }

  @override
  Future<void> confirmerPresenceCulte(String culteId) async {
    await _call('POST', '/moi/cultes/$culteId/present');
  }

  @override
  Future<void> annulerPresenceCulte(String culteId) async {
    await _call('DELETE', '/moi/cultes/$culteId/present');
  }

  @override
  Future<void> confirmerPresenceActivite(String activiteId) async {
    await _call('POST', '/moi/activites/$activiteId/present');
  }

  @override
  Future<void> annulerPresenceActivite(String activiteId) async {
    await _call('DELETE', '/moi/activites/$activiteId/present');
  }

  @override
  Future<RsvpListe> getRsvpCulte(String culteId) async =>
      RsvpListe.fromJson(await _call('GET', '/cultes/$culteId/rsvp'));

  @override
  Future<RsvpListe> getRsvpActivite(String activiteId) async =>
      RsvpListe.fromJson(await _call('GET', '/activites/$activiteId/rsvp'));

  @override
  Future<Abonnement> getMonAbonnement() async =>
      Abonnement.fromJson(await _call('GET', '/moi/abonnement'));

  @override
  Future<List<Map<String, dynamic>>> getFacturesAbonnement() async {
    final data = await _call('GET', '/moi/abonnement/factures');
    return (data['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> apercuPaypalAbonnement({
    required int dureeAnnees,
    String planCode = 'base',
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/paypal/apercu',
      body: {
        'duree_annees': dureeAnnees,
        'plan_code': planCode,
        if (codePromo != null && codePromo.isNotEmpty) 'code_promo': codePromo,
        'pack_taille_go': packTailleGo,
        'pack_duree_annees': packDureeAnnees,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> creerCommandePaypalAbonnement({
    required int dureeAnnees,
    String planCode = 'base',
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
    String? factureId,
    String? apercuToken,
    bool enregistrerCarte = false,
    String? carteId,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/paypal/commande',
      body: {
        'duree_annees': dureeAnnees,
        'plan_code': planCode,
        if (codePromo != null && codePromo.isNotEmpty) 'code_promo': codePromo,
        'pack_taille_go': packTailleGo,
        'pack_duree_annees': packDureeAnnees,
        if (factureId != null && factureId.isNotEmpty) 'facture_id': factureId,
        if (apercuToken != null && apercuToken.isNotEmpty)
          'apercu_token': apercuToken,
        'enregistrer_carte': enregistrerCarte,
        if (carteId != null && carteId.isNotEmpty) 'carte_id': carteId,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> annulerDemandePaypalAbonnement(
    String factureId,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/paypal/annuler',
      body: {'facture_id': factureId},
    ),
  );

  @override
  Future<Map<String, dynamic>> capturerCommandePaypalAbonnement(
    String orderId,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/paypal/capture',
      body: {'order_id': orderId},
    ),
  );

  @override
  Future<Map<String, dynamic>> getOffrirAbonnementMere() async =>
      Map<String, dynamic>.from(
        await _call('GET', '/moi/abonnement/offrir-mere'),
      );

  @override
  Future<Map<String, dynamic>> apercuPaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/offrir-mere/paypal/apercu',
      body: {
        'duree_annees': dureeAnnees,
        'plan_code': planCode,
        'pack_taille_go': packTailleGo,
        'pack_duree_annees': packDureeAnnees,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> creerCommandePaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
    String? factureId,
    String? apercuToken,
    bool enregistrerCarte = false,
    String? carteId,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/offrir-mere/paypal/commande',
      body: {
        'duree_annees': dureeAnnees,
        'plan_code': planCode,
        'pack_taille_go': packTailleGo,
        'pack_duree_annees': packDureeAnnees,
        if (factureId != null && factureId.isNotEmpty) 'facture_id': factureId,
        if (apercuToken != null && apercuToken.isNotEmpty)
          'apercu_token': apercuToken,
        'enregistrer_carte': enregistrerCarte,
        if (carteId != null && carteId.isNotEmpty) 'carte_id': carteId,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> annulerDemandePaypalOffrir(
    String factureId,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/offrir-mere/paypal/annuler',
      body: {'facture_id': factureId},
    ),
  );

  @override
  Future<Map<String, dynamic>> capturerCommandePaypalOffrir(
    String orderId,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/offrir-mere/paypal/capture',
      body: {'order_id': orderId},
    ),
  );

  @override
  Future<Map<String, dynamic>> annulerAbonnement({String? motif}) async =>
      Map<String, dynamic>.from(
        await _call(
          'POST',
          '/moi/abonnement/annuler',
          body: {'confirmation': true, if (motif != null) 'motif': motif},
        ),
      );

  @override
  Future<Map<String, dynamic>> supportAbonnement({
    required String sujet,
    required String message,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/abonnement/support',
      body: {'sujet': sujet, 'message': message},
    ),
  );

  List<Map<String, dynamic>> _cartesItems(Map<String, dynamic> data) =>
      (data['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  @override
  Future<List<Map<String, dynamic>>> getDemandesSupportAbonnement() async =>
      _cartesItems(await _call('GET', '/moi/abonnement/support'));

  @override
  Future<List<Map<String, dynamic>>> getEglisesPlateforme() async =>
      _cartesItems(await _call('GET', '/plateforme/eglises'));

  @override
  Future<Map<String, dynamic>> creerEglisePlateforme({
    required String nom,
    required String ville,
    required String telephone,
    required String email,
    required String pasteurNom,
  }) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/plateforme/eglises',
      body: {
        'nom': nom,
        'ville': ville,
        'telephone': telephone,
        'email': email,
        'pasteur_nom': pasteurNom,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> modifierEglisePlateforme(
    String id, {
    String? statut,
    int? prolongerJours,
  }) async => Map<String, dynamic>.from(
    await _call(
      'PATCH',
      '/plateforme/eglises/$id',
      body: {
        if (statut != null) 'statut': statut,
        if (prolongerJours != null) 'prolonger_jours': prolongerJours,
      },
    ),
  );

  @override
  Future<List<Map<String, dynamic>>> getSupportPlateforme() async =>
      _cartesItems(await _call('GET', '/plateforme/support'));

  @override
  Future<Map<String, dynamic>> repondreSupportPlateforme(
    String id,
    String reponse,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/plateforme/support/$id/reponse',
      body: {'reponse': reponse},
    ),
  );

  @override
  Future<Map<String, dynamic>> getVisiteurPublic(String code) async =>
      Map<String, dynamic>.from(
        await _call(
          'GET',
          '/public/eglises/${Uri.encodeComponent(code.trim().toUpperCase())}',
          rafraichir: false,
        ),
      );

  @override
  @override
  Future<List<Map<String, dynamic>>> rechercherEglises(String q) async {
    final data = await _call(
      'GET',
      '/public/recherche-eglises?q=${Uri.encodeQueryComponent(q.trim())}',
      rafraichir: false,
    );
    final liste = data['ministeres'];
    if (liste is! List) return const [];
    return liste
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  String urlAudioPublic(String code, String enseignementId) =>
      '$baseUrl/public/eglises/${Uri.encodeComponent(code.trim().toUpperCase())}'
      '/enseignements/$enseignementId/audio';

  @override
  Future<Map<String, dynamic>> getCartesPaiement() async =>
      Map<String, dynamic>.from(await _call('GET', '/moi/cartes-paiement'));

  @override
  Future<Map<String, dynamic>> creerSetupTokenCartePaypal() async =>
      Map<String, dynamic>.from(
        await _call('POST', '/moi/cartes-paiement/paypal/setup-token'),
      );

  @override
  Future<Map<String, dynamic>> enregistrerCartePaypal(
    String setupToken,
  ) async => Map<String, dynamic>.from(
    await _call(
      'POST',
      '/moi/cartes-paiement/paypal/enregistrer',
      body: {'setup_token': setupToken},
    ),
  );

  @override
  Future<void> supprimerCartePaiement(String id) async {
    await _call('DELETE', '/moi/cartes-paiement/$id');
  }

  @override
  Future<List<Map<String, dynamic>>> getFacturesPlateforme() async {
    final data = await _call('GET', '/plateforme/factures');
    return (data['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getCodesPromoPlateforme() async {
    final data = await _call('GET', '/plateforme/codes-promo');
    return (data['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerCodePromoPlateforme({
    required String code,
    required String typeReduction,
    required int valeur,
    required String dateFin,
    int? utilisationsMax,
    DateTime? debutAt,
    DateTime? finAt,
    List<String>? plansCibles,
    String? cibleEglises,
    List<String>? eglisesCibles,
    int? utilisationsMaxParEglise,
    bool? repetitionAnnuelle,
    bool? notificationActive,
    int? notificationAvantJours,
  }) {
    String jour(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    return _call(
      'POST',
      '/plateforme/codes-promo',
      body: {
        'code': code,
        'type_reduction': typeReduction,
        'valeur': valeur,
        // date_fin legacy gardée, fin_at porte l'heure exacte.
        'date_fin': dateFin,
        if (debutAt != null) 'date_debut': jour(debutAt),
        if (debutAt != null) 'debut_at': debutAt.toUtc().toIso8601String(),
        if (finAt != null) 'fin_at': finAt.toUtc().toIso8601String(),
        if (plansCibles != null) 'plans_cibles': plansCibles,
        if (cibleEglises != null) 'cible_eglises': cibleEglises,
        if (eglisesCibles != null) 'eglises_cibles': eglisesCibles,
        if (utilisationsMax != null) 'utilisations_max': utilisationsMax,
        if (utilisationsMaxParEglise != null)
          'utilisations_max_par_eglise': utilisationsMaxParEglise,
        if (repetitionAnnuelle != null)
          'repetition_annuelle': repetitionAnnuelle,
        if (notificationActive != null)
          'notification_active': notificationActive,
        if (notificationAvantJours != null)
          'notification_avant_jours': notificationAvantJours,
      },
    );
  }

  @override
  Future<Map<String, dynamic>> actionCodePromoPlateforme(
    String id,
    String action,
  ) => _call(
    'POST',
    '/plateforme/codes-promo/$id/action',
    body: {'action': action},
  );

  @override
  Future<void> setCodePromoActif(String id, bool actif) async {
    await _call('PATCH', '/plateforme/codes-promo/$id', body: {'actif': actif});
  }

  @override
  Future<ValidationCodePromo> validerCodePromo({
    required String code,
    required int dureeAnnees,
    String planCode = 'base',
  }) async {
    final data = await _call(
      'POST',
      '/moi/abonnement/code-promo',
      body: {'code': code, 'duree_annees': dureeAnnees, 'plan_code': planCode},
    );
    return ValidationCodePromo.fromJson(data);
  }

  @override
  Future<List<RendezVous>> getMesRendezVous() async {
    final data = await _call('GET', '/moi/rendez-vous');
    return (data['rendez_vous'] as List<dynamic>? ?? [])
        .map((e) => RendezVous.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<EgliseMereContact> getMaMere() async =>
      EgliseMereContact.fromJson(await _call('GET', '/moi/eglise-mere'));

  @override
  Future<RapportAnnexe> envoyerRapportAnnexe({
    required String type,
    String? message,
    required int membres,
    required int recettesFcfa,
    required int depensesFcfa,
    required int soldeFcfa,
  }) async {
    final data = await _call(
      'POST',
      '/moi/rapports-annexe',
      body: {
        'type': type,
        'message': message,
        'membres': membres,
        'recettes_fcfa': recettesFcfa,
        'depenses_fcfa': depensesFcfa,
        'solde_fcfa': soldeFcfa,
      },
    );
    return RapportAnnexe.fromJson(data);
  }

  @override
  Future<List<RapportAnnexe>> getRapportsRecus() async => _items(
    await _call('GET', '/moi/rapports-annexe/recus'),
    RapportAnnexe.fromJson,
  );

  // -- Rapports de culte / d’activité (T3, maquette admin ESC) --------------
  @override
  Future<List<RapportCulteActivite>> getRapportsCulteActivite({
    String? type,
  }) async => _items(
    await _call(
      'GET',
      '/rapports-culte-activite${type == null ? '' : '?type=$type'}',
    ),
    RapportCulteActivite.fromJson,
  );

  @override
  Future<RapportCulteActivite> getRapportCulteActivite(String id) async =>
      RapportCulteActivite.fromJson(
        await _call('GET', '/rapports-culte-activite/$id'),
      );

  @override
  Future<RapportCulteActivite> createRapportCulteActivite({
    required String type,
    String? culteId,
    String? activiteId,
    required String compteRendu,
    String? signataire,
  }) async => RapportCulteActivite.fromJson(
    await _call(
      'POST',
      '/rapports-culte-activite',
      body: {
        'type': type,
        if (culteId != null) 'culte_id': culteId,
        if (activiteId != null) 'activite_id': activiteId,
        'compte_rendu': compteRendu,
        if (signataire != null) 'signataire': signataire,
      },
    ),
  );

  @override
  Future<RapportCulteActivite> updateRapportCulteActivite(
    String id, {
    String? compteRendu,
    String? signataire,
  }) async => RapportCulteActivite.fromJson(
    await _call(
      'PATCH',
      '/rapports-culte-activite/$id',
      body: {
        if (compteRendu != null) 'compte_rendu': compteRendu,
        if (signataire != null) 'signataire': signataire,
      },
    ),
  );

  @override
  Future<void> deleteRapportCulteActivite(String id) async {
    await _call('DELETE', '/rapports-culte-activite/$id');
  }

  @override
  Future<List<CreneauPasteur>> getMesCreneaux() async {
    final data = await _call('GET', '/moi/rendez-vous/creneaux');
    return (data['creneaux'] as List<dynamic>? ?? [])
        .map((e) => CreneauPasteur.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<RendezVous> demanderRendezVous({
    required String dateSouhaitee,
    String? creneau,
    required String motif,
  }) async {
    final data = await _call(
      'POST',
      '/moi/rendez-vous',
      body: {
        'date_souhaitee': dateSouhaitee,
        if (creneau != null) 'creneau': creneau,
        'motif': motif,
      },
    );
    return RendezVous.fromJson(data['rendez_vous'] as Map<String, dynamic>);
  }

  @override
  Future<TreeResult> getTree() async {
    final data = await _call('GET', '/eglises/arbre');
    return TreeResult(
      arbre: ChurchNode.fromJson(data['arbre'] as Map<String, dynamic>),
      demandesRattachement:
          (data['demandes_rattachement'] as List<dynamic>)
              .map((e) => Rattachement.fromJson(e as Map<String, dynamic>))
              .toList(),
    );
  }

  @override
  Future<Church> createSubChurch({
    required String name,
    required String city,
    String? phone,
    String? email,
  }) async {
    final data = await _call(
      'POST',
      '/eglises',
      body: {
        'name': name,
        'city': city,
        if (phone != null) 'phone': phone,
        if (email != null) 'email': email,
      },
    );
    return Church.fromJson(data);
  }

  @override
  Future<RattachementsResult> getRattachements() async {
    final data = await _call('GET', '/rattachements');
    return RattachementsResult(
      recues:
          (data['recues'] as List<dynamic>)
              .map((e) => Rattachement.fromJson(e as Map<String, dynamic>))
              .toList(),
      emises:
          (data['emises'] as List<dynamic>)
              .map((e) => Rattachement.fromJson(e as Map<String, dynamic>))
              .toList(),
    );
  }

  @override
  Future<Map<String, dynamic>> resoudreMereTutelle(String code) async => _call(
    'POST',
    '/rattachements/resoudre',
    body: {'code': code.trim().toUpperCase()},
  );

  @override
  Future<Rattachement> requestRattachement({
    String? parentCode,
    String? parentChurchId,
    String? codeTutelle,
    String? message,
  }) async {
    final data = await _call(
      'POST',
      '/rattachements',
      body: {
        if (parentChurchId != null) 'parent_church_id': parentChurchId,
        if (parentChurchId == null)
          'code': (codeTutelle ?? parentCode ?? '').trim().toUpperCase(),
        if (message != null && message.trim().isNotEmpty)
          'message': message.trim(),
      },
    );
    return Rattachement.fromJson(data);
  }

  @override
  Future<void> decideRattachement(
    String id, {
    required bool accept,
    String? motif,
  }) async {
    await _call(
      'POST',
      '/rattachements/$id/${accept ? 'accepter' : 'refuser'}',
      body: {
        if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim(),
      },
    );
  }

  @override
  Future<void> annulerRattachement(String id) async {
    await _call('POST', '/rattachements/$id/annuler', body: {});
  }

  // -- Annexes et codes de tutelle (migration 009) -------------------------
  @override
  Future<List<Annexe>> getAnnexes({String? q}) async {
    final data = await _call(
      'GET',
      '/annexes',
      query: q == null || q.isEmpty ? null : {'q': q},
    );
    return (data['annexes'] as List<dynamic>)
        .map((e) => Annexe.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AnnexeDetail> getAnnexeDetail(String id) async =>
      AnnexeDetail.fromJson(await _call('GET', '/annexes/$id'));

  @override
  Future<AnnexeMembresPage> getAnnexeMembres(
    String id, {
    String? q,
    int limit = 50,
    int offset = 0,
  }) async => AnnexeMembresPage.fromJson(
    await _call(
      'GET',
      '/annexes/$id/membres',
      query: {
        if (q != null && q.isNotEmpty) 'q': q,
        'limit': '$limit',
        'offset': '$offset',
      },
    ),
  );

  @override
  Future<AnnexeFinances> getAnnexeFinances(
    String id, {
    int limit = 20,
    int contributionsOffset = 0,
    int depensesOffset = 0,
  }) async => AnnexeFinances.fromJson(
    await _call(
      'GET',
      '/annexes/$id/finances',
      query: {
        'limit': '$limit',
        'contributions_offset': '$contributionsOffset',
        'depenses_offset': '$depensesOffset',
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> releverFonctionsTutelle(
    String annexeId,
    String memberId, {
    required String motif,
    required String mode,
    required String confirmation,
  }) async => await _call(
    'POST',
    '/annexes/$annexeId/membres/$memberId/relever-fonctions',
    body: {'motif': motif, 'mode': mode, 'confirmation': confirmation},
  );

  @override
  Future<List<Map<String, dynamic>>> getRevocationsFonctionsAnnexe(
    String annexeId,
  ) async {
    final data = await _call('GET', '/annexes/$annexeId/revocations-fonctions');
    return (data['revocations'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getMesRevocationsFonctions() async {
    final data = await _call('GET', '/moi/revocations-fonctions');
    return (data['revocations'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<void> contesterRevocationFonctions(
    String revocationId, {
    required String motif,
  }) async {
    await _call(
      'POST',
      '/moi/revocations-fonctions/$revocationId/contester',
      body: {'motif': motif},
    );
  }

  @override
  Future<void> deciderContestationRevocation(
    String annexeId,
    String revocationId, {
    required String decision,
    required String motif,
    required String confirmation,
  }) async {
    await _call(
      'POST',
      '/annexes/$annexeId/revocations-fonctions/$revocationId/decision',
      body: {
        'decision': decision,
        'motif': motif,
        'confirmation': confirmation,
      },
    );
  }

  @override
  Future<List<CodeTutelle>> getCodesTutelle() async {
    final data = await _call('GET', '/codes-tutelle');
    return (data['codes'] as List<dynamic>)
        .map((e) => CodeTutelle.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<CodeTutelle> createCodeTutelle() async =>
      CodeTutelle.fromJson(await _call('POST', '/codes-tutelle'));

  @override
  Future<void> annulerCodeTutelle(String id) async {
    await _call('POST', '/codes-tutelle/$id/annuler');
  }

  @override
  Future<NettoyageTestApercu> getNettoyageTestApercu() async =>
      NettoyageTestApercu.fromJson(
        await _call('POST', '/admin/nettoyage-test', body: {}),
      );

  @override
  Future<NettoyageTestResultat> executerNettoyageTest() async =>
      NettoyageTestResultat.fromJson(
        await _call('POST', '/admin/nettoyage-test', body: {'confirmer': true}),
      );

  @override
  Future<SuppressionEgliseApercu> getSuppressionEgliseApercu({
    String? egliseId,
  }) async => SuppressionEgliseApercu.fromJson(
    await _call(
      'POST',
      '/admin/supprimer-eglise',
      body: {if (egliseId != null) 'eglise_id': egliseId},
    ),
  );

  @override
  Future<SuppressionEgliseResultat> executerSuppressionEglise({
    String? egliseId,
  }) async => SuppressionEgliseResultat.fromJson(
    await _call(
      'POST',
      '/admin/supprimer-eglise',
      body: {'confirmer': true, if (egliseId != null) 'eglise_id': egliseId},
    ),
  );

  @override
  Future<SuppressionEgliseApercu> getCycleEglise() async =>
      SuppressionEgliseApercu.fromJson(await _call('GET', '/eglise/cycle'));

  @override
  Future<Map<String, dynamic>> exporterCycleEglise() async =>
      _call('GET', '/eglise/cycle/export');

  Map<String, dynamic> _corpsCycle(String motDePasse, String? code2fa) => {
    'mot_de_passe': motDePasse,
    if (code2fa != null && code2fa.isNotEmpty) 'code_2fa': code2fa,
  };

  @override
  Future<Map<String, dynamic>> desactiverEglise({
    required String motDePasse,
    String? code2fa,
    required String duree,
  }) async => _call(
    'POST',
    '/eglise/cycle/desactiver',
    body: {..._corpsCycle(motDePasse, code2fa), 'duree': duree},
  );

  @override
  Future<Map<String, dynamic>> reactiverEglise({
    required String motDePasse,
    String? code2fa,
  }) async => _call(
    'POST',
    '/eglise/cycle/reactiver',
    body: _corpsCycle(motDePasse, code2fa),
  );

  @override
  Future<Map<String, dynamic>> demanderSuppressionEglise({
    required String motDePasse,
    String? code2fa,
    required String nomExact,
    String? raison,
    required bool exportFait,
    required List<Map<String, dynamic>> annexes,
  }) async => _call(
    'POST',
    '/eglise/cycle/suppression',
    body: {
      ..._corpsCycle(motDePasse, code2fa),
      'confirmation': true,
      'nom_exact': nomExact,
      if (raison != null && raison.isNotEmpty) 'raison': raison,
      'export_fait': exportFait,
      'annexes': annexes,
    },
  );

  @override
  Future<Map<String, dynamic>> annulerSuppressionEglise({
    required String motDePasse,
    String? code2fa,
  }) async => _call(
    'POST',
    '/eglise/cycle/suppression/annuler',
    body: _corpsCycle(motDePasse, code2fa),
  );

  @override
  Future<Map<String, dynamic>> refuserPropositionSuppression() async =>
      _call('POST', '/eglise/cycle/suppression/refuser-proposition');

  @override
  Future<Map<String, dynamic>> contesterSuspensionEglise(String motif) async =>
      _call('POST', '/eglise/cycle/contestation', body: {'motif': motif});

  @override
  Future<List<Map<String, dynamic>>> getTransfertsAnnexeCycle() async {
    final data = await _call('GET', '/eglise/cycle/transferts-annexe');
    return (data['transferts'] as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> deciderTransfertAnnexeCycle(
    String id, {
    required bool accepter,
  }) async => _call(
    'POST',
    '/eglise/cycle/transferts-annexe/$id/decision',
    body: {'accepter': accepter},
  );

  @override
  Future<Map<String, dynamic>> plateformeCycleEglise(
    String egliseId,
    String action, {
    required String motDePasse,
    String? code2fa,
    required String motif,
    String typeCas = 'fraude_suspectee',
    bool dangerProuve = false,
    String? nomExact,
  }) async => _call(
    'POST',
    '/plateforme/eglises/$egliseId/cycle/$action',
    body: {
      ..._corpsCycle(motDePasse, code2fa),
      'motif': motif,
      'type_cas': typeCas,
      'danger_prouve': dangerProuve,
      if (nomExact != null && nomExact.isNotEmpty) 'nom_exact': nomExact,
    },
  );

  @override
  Future<Map<String, dynamic>> getPlateformeSuppressionDefinitiveApercu(
    String egliseId,
  ) async => _call(
    'GET',
    '/plateforme/eglises/$egliseId/suppression-definitive/apercu',
  );

  @override
  Future<Map<String, dynamic>> supprimerDefinitivementPlateforme(
    String egliseId, {
    required String motDePasse,
    String? code2fa,
    required String codeExact,
    String? destinationRattachementId,
  }) async {
    final resultat = await _call(
      'POST',
      '/plateforme/eglises/$egliseId/suppression-definitive',
      body: {
        ..._corpsCycle(motDePasse, code2fa),
        'confirmation': true,
        'code_exact': codeExact,
        if (destinationRattachementId != null)
          'destination_rattachement_id': destinationRattachementId,
      },
    );
    final nouveauToken = resultat['token'];
    if (nouveauToken is String && nouveauToken.isNotEmpty) {
      _token = nouveauToken;
    }
    return resultat;
  }

  @override
  Future<Map<String, dynamic>> reprendreCourrielsSuppressionPlateforme() =>
      _call('POST', '/plateforme/courriels-suppression/reprendre');

  @override
  Future<Map<String, dynamic>> getContestationSuppression(String token) =>
      _call('GET', '/suppression/contestation', query: {'token': token});

  @override
  Future<Map<String, dynamic>> contesterSuppressionLien(
    String token,
    String motif,
  ) => _call(
    'POST',
    '/suppression/contestation',
    body: {'token': token, 'motif': motif},
  );

  @override
  Future<Map<String, dynamic>> plateformeDecisionContestation(
    String egliseId, {
    required String decision,
    required String motif,
  }) async => _call(
    'POST',
    '/plateforme/eglises/$egliseId/cycle/contestation/decision',
    body: {'decision': decision, 'motif': motif},
  );

  @override
  Future<TransfertsResult> getTransferts() async {
    final data = await _call('GET', '/transferts');
    List<TransfertMembre> list(String key) =>
        (data[key] as List<dynamic>)
            .map((e) => TransfertMembre.fromJson(e as Map<String, dynamic>))
            .toList();
    return TransfertsResult(
      aTraiter: list('a_traiter'),
      emises: list('emises'),
      recues: list('recues'),
      historique: list('historique'),
    );
  }

  @override
  Future<TransfertMembre> requestTransfert({
    required String matricule,
    required String destinationCode,
    String? motif,
  }) async {
    final data = await _call(
      'POST',
      '/transferts',
      body: {
        'matricule': matricule,
        'eglise_arrivee_code': destinationCode,
        if (motif != null && motif.isNotEmpty) 'motif': motif,
      },
    );
    // La réponse ne contient pas les noms des églises : on relit la demande.
    final id = data['id'] as String;
    final result = await getTransferts();
    final found =
        [
          ...result.emises,
          ...result.aTraiter,
        ].where((t) => t.id == id).firstOrNull;
    if (found != null) return found;
    throw const ApiException('Transfert créé, mais relecture impossible.');
  }

  @override
  Future<void> decideTransfert(String id, {required bool accept}) async {
    await _call('POST', '/transferts/$id/${accept ? 'accepter' : 'refuser'}');
  }

  @override
  Future<void> annulerTransfert(String id) async {
    await _call('POST', '/transferts/$id/annuler');
  }

  @override
  Future<TransfertMembre?> getMonTransfert() async {
    final data = await _call('GET', '/moi/transfert');
    final transfert = data['transfert'];
    if (transfert == null) return null;
    return TransfertMembre.fromJson(
      Map<String, dynamic>.from(transfert as Map),
    );
  }

  @override
  Future<TransfertMembre> demanderMonTransfert({
    required String destinationCode,
    String? motif,
  }) async {
    final data = await _call(
      'POST',
      '/moi/transfert',
      body: {
        'eglise_arrivee_code': destinationCode.trim().toUpperCase(),
        if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim(),
      },
    );
    return TransfertMembre.fromJson(
      Map<String, dynamic>.from(data['transfert'] as Map),
    );
  }

  @override
  Future<void> annulerMonTransfert(String id) async {
    await _call('POST', '/moi/transfert/$id/annuler');
  }

  @override
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  }) async {
    final data = await _call(
      'GET',
      '/membres',
      query: {
        if (q != null && q.isNotEmpty) 'q': q,
        if (department != null) 'department': department,
        if (status != null) 'status': status,
        if (limit != null) 'limit': '$limit',
        if (offset != null) 'offset': '$offset',
        if (createdFrom != null) 'created_from': createdFrom,
        if (createdTo != null) 'created_to': createdTo,
      },
    );
    return MemberPage(
      total: (data['total'] as num).toInt(),
      membres:
          (data['membres'] as List<dynamic>)
              .map((e) => Member.fromJson(e as Map<String, dynamic>))
              .toList(),
    );
  }

  @override
  Future<Member> getMember(String id) async =>
      Member.fromJson(await _call('GET', '/membres/$id'));

  @override
  Future<Member> createMember({
    required String fullName,
    String? phone,
    String? email,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
    String? poste,
    String? cellGroup,
    String? status,
    String? dateMariage,
    String? dateConversion,
  }) async {
    final data = await _call(
      'POST',
      '/membres',
      body: {
        'full_name': fullName,
        if (phone != null) 'phone': phone,
        if (email != null) 'email': email,
        if (birthDate != null) 'birth_date': birthDate,
        if (anneeNaissanceVisible != null)
          'annee_naissance_visible': anneeNaissanceVisible,
        if (sexe != null) 'sexe': sexe,
        if (department != null) 'department': department,
        if (fonction != null) 'fonction': fonction,
        if (poste != null) 'poste': poste,
        if (cellGroup != null) 'cell_group': cellGroup,
        if (status != null) 'status': status,
        if (dateMariage != null) 'date_mariage': dateMariage,
        if (dateConversion != null) 'date_conversion': dateConversion,
      },
    );
    return Member.fromJson(data);
  }

  @override
  Future<Member> updateMember(
    String id, {
    required String fullName,
    String? phone,
    String? email,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
    String? poste,
    String? cellGroup,
    String? status,
    String? dateMariage,
    String? dateConversion,
  }) async {
    final data = await _call(
      'PATCH',
      '/membres/$id',
      body: {
        'full_name': fullName,
        'phone': phone,
        'email': email,
        'birth_date': birthDate,
        if (anneeNaissanceVisible != null)
          'annee_naissance_visible': anneeNaissanceVisible,
        'sexe': sexe,
        'department': department,
        'fonction': fonction,
        'poste': poste,
        'cell_group': cellGroup,
        'status': status,
        'date_mariage': dateMariage,
        'date_conversion': dateConversion,
      },
    );
    return Member.fromJson(data);
  }

  @override
  Future<void> deleteMember(String id) async {
    await _call('DELETE', '/membres/$id');
  }

  @override
  Future<String> televerserPhotoMembre(
    String id, {
    required Uint8List bytes,
    required String filename,
  }) async {
    final data = await _call(
      'POST',
      '/membres/$id/photo',
      body: {'image_base64': base64Encode(bytes), 'filename': filename},
    );
    return data['photo_url'] as String;
  }

  @override
  Future<String> televerserMaPhoto({
    required Uint8List bytes,
    required String filename,
  }) async {
    final data = await _call(
      'POST',
      '/moi/photo',
      body: {'image_base64': base64Encode(bytes), 'filename': filename},
    );
    return data['photo_url'] as String;
  }

  @override
  Future<List<Anniversaire>> getAnniversaires({int jours = 30}) async {
    final data = await _call(
      'GET',
      '/membres/anniversaires',
      query: {'jours': '$jours'},
    );
    return (data['anniversaires'] as List<dynamic>? ?? [])
        .map((e) => Anniversaire.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Frequentation> getFrequentation(String memberId) async =>
      Frequentation.fromJson(
        await _call('GET', '/membres/$memberId/frequentation'),
      );

  // -- Import des fidèles (tranche A) ----------------------------------------
  // Section séparée et marquée : modèle, aperçu, confirmation, historique.
  // Le contenu CSV ou les lignes (XLSX lu côté client) partent en JSON,
  // le serveur n'a pas de support multipart.
  @override
  Future<Uint8List> telechargerModeleImport() async =>
      _getBytes('/import/modele');

  @override
  Future<Map<String, dynamic>> apercuImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => _call(
    'POST',
    '/import/apercu',
    body: {
      if (contenuCsv != null) 'contenu_csv': contenuCsv,
      if (lignes != null) 'lignes': lignes,
      if (mapping != null) 'mapping': mapping,
      if (nomFichier != null) 'nom_fichier': nomFichier,
    },
  );

  @override
  Future<Map<String, dynamic>> confirmerImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => _call(
    'POST',
    '/import/confirmer',
    body: {
      if (contenuCsv != null) 'contenu_csv': contenuCsv,
      if (lignes != null) 'lignes': lignes,
      if (mapping != null) 'mapping': mapping,
      if (nomFichier != null) 'nom_fichier': nomFichier,
    },
  );

  @override
  Future<List<Map<String, dynamic>>> historiqueImports() async {
    final data = await _call('GET', '/import/historique');
    return (data['imports'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  // -- Import général : groupes, finances, reçus, cultes, annexes ----------
  @override
  Future<Map<String, dynamic>> typesImportGeneral() =>
      _call('GET', '/import-general/types');

  @override
  Future<Uint8List> telechargerModeleImportGeneral(String type) =>
      _getBytes('/import-general/modeles/$type');

  Map<String, dynamic> _corpsImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) => {
    'type': type,
    if (contenuCsv != null) 'contenu_csv': contenuCsv,
    if (lignes != null) 'lignes': lignes,
    if (mapping != null) 'mapping': mapping,
    if (nomFichier != null) 'nom_fichier': nomFichier,
  };

  @override
  Future<Map<String, dynamic>> apercuImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) => _call(
    'POST',
    '/import-general/apercu',
    body: _corpsImportGeneral(
      type: type,
      contenuCsv: contenuCsv,
      lignes: lignes,
      mapping: mapping,
      nomFichier: nomFichier,
    ),
  );

  @override
  Future<Map<String, dynamic>> confirmerImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) => _call(
    'POST',
    '/import-general/confirmer',
    body: _corpsImportGeneral(
      type: type,
      contenuCsv: contenuCsv,
      lignes: lignes,
      mapping: mapping,
      nomFichier: nomFichier,
    ),
  );

  @override
  Future<List<Map<String, dynamic>>> historiqueImportsGeneraux() async {
    final data = await _call('GET', '/import-general/historique');
    return (data['imports'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> annulerImportGeneral(String importId) =>
      _call('POST', '/import-general/$importId/annuler', body: {});

  @override
  Future<List<Map<String, dynamic>>> annexesImportEnAttente() async {
    final data = await _call('GET', '/import-general/annexes/en-attente');
    return (data['annexes'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> validerAnnexeImport(
    String annexeId,
    String decision,
  ) => _call(
    'POST',
    '/import-general/annexes/$annexeId/valider',
    body: {'decision': decision},
  );

  @override
  Future<Map<String, dynamic>> apercuRecuImport(Map<String, dynamic> champs) =>
      _call('POST', '/import-general/recus/apercu', body: champs);

  @override
  Future<Map<String, dynamic>> confirmerRecuImport(
    Map<String, dynamic> champs,
  ) => _call('POST', '/import-general/recus/confirmer', body: champs);

  // -- Personnel et paie -----------------------------------------------------
  @override
  Future<Map<String, dynamic>> resumePersonnel({String? periode}) => _call(
    'GET',
    '/personnel/resume${periode == null ? '' : '?periode=$periode'}',
  );

  @override
  Future<List<Map<String, dynamic>>> listePersonnel({
    String? q,
    String? statut,
  }) async {
    final params = <String>[
      if (q != null && q.trim().isNotEmpty)
        'q=${Uri.encodeQueryComponent(q.trim())}',
      if (statut != null) 'statut=$statut',
    ];
    final data = await _call(
      'GET',
      '/personnel${params.isEmpty ? '' : '?${params.join('&')}'}',
    );
    return (data['personnel'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerPersonnel(Map<String, dynamic> champs) =>
      _call('POST', '/personnel', body: champs);

  @override
  Future<Map<String, dynamic>> detailPersonnel(String id) =>
      _call('GET', '/personnel/$id');

  @override
  Future<Map<String, dynamic>> corrigerPersonnel(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/personnel/$id', body: champs);

  @override
  Future<Map<String, dynamic>> creerContratPersonnel(
    String personnelId,
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/$personnelId/contrats', body: champs);

  @override
  Future<Map<String, dynamic>> corrigerContratPersonnel(
    String contratId,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/personnel/contrats/$contratId', body: champs);

  @override
  Future<List<Map<String, dynamic>>> listePaiesPersonnel({
    String? periode,
  }) async {
    final data = await _call(
      'GET',
      '/personnel/paies${periode == null ? '' : '?periode=$periode'}',
    );
    return (data['paies'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> genererPaiesPersonnel(String periode) =>
      _call('POST', '/personnel/paies/generer', body: {'periode': periode});

  @override
  Future<Map<String, dynamic>> corrigerPaiePersonnel(
    String paieId,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/personnel/paies/$paieId', body: champs);

  @override
  Future<Map<String, dynamic>> validerPaiePersonnel(String paieId) =>
      _call('POST', '/personnel/paies/$paieId/valider', body: {});

  @override
  Future<Map<String, dynamic>> annulerPaiePersonnel(String paieId) =>
      _call('POST', '/personnel/paies/$paieId/annuler', body: {});

  @override
  Future<Map<String, dynamic>> payerPaiePersonnel(
    String paieId, {
    required String modePaiement,
    String? datePaiement,
  }) => _call(
    'POST',
    '/personnel/paies/$paieId/payer',
    body: {
      'mode_paiement': modePaiement,
      if (datePaiement != null) 'date_paiement': datePaiement,
    },
  );

  @override
  Future<List<Map<String, dynamic>>> mesBulletinsPersonnel() async {
    final data = await _call('GET', '/personnel/mes-bulletins');
    return (data['bulletins'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Uint8List> telechargerBulletinPaie(String paieId) =>
      _getBytes('/personnel/paies/$paieId/bulletin.pdf');

  @override
  Future<List<Map<String, dynamic>>> listeDeclarationsPersonnel({
    String? annee,
  }) async {
    final data = await _call(
      'GET',
      '/personnel/declarations${annee == null ? '' : '?annee=$annee'}',
    );
    return (data['declarations'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerDeclarationPersonnel(
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/declarations', body: champs);

  @override
  Future<Map<String, dynamic>> corrigerDeclarationPersonnel(
    String declarationId,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/personnel/declarations/$declarationId', body: champs);

  @override
  Future<Map<String, dynamic>> accesPersonnel() =>
      _call('GET', '/personnel/acces');

  @override
  Future<Map<String, dynamic>> attribuerAccesPersonnel(
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/acces', body: champs);

  @override
  Future<Map<String, dynamic>> revoquerAccesPersonnel(String accesId) =>
      _call('PATCH', '/personnel/acces/$accesId/revoquer', body: {});

  @override
  Future<List<Map<String, dynamic>>> listeCongesPersonnel({
    String? annee,
  }) async {
    final data = await _call(
      'GET',
      '/personnel/conges${annee == null ? '' : '?annee=$annee'}',
    );
    return (data['conges'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerCongePersonnel(
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/conges', body: champs);

  @override
  Future<Map<String, dynamic>> statutCongePersonnel(
    String congeId,
    String statut,
  ) => _call(
    'PATCH',
    '/personnel/conges/$congeId/statut',
    body: {'statut': statut},
  );

  @override
  Future<List<Map<String, dynamic>>> listeDocumentsPersonnel({
    bool? archives,
  }) async {
    final data = await _call(
      'GET',
      '/personnel/documents${archives == null ? '' : '?archives=${archives ? 1 : 0}'}',
    );
    return (data['documents'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerDocumentPersonnel(
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/documents', body: champs);

  @override
  Future<Map<String, dynamic>> archivageDocumentPersonnel(
    String documentId,
    bool archive,
  ) => _call(
    'PATCH',
    '/personnel/documents/$documentId/archivage',
    body: {'archive': archive},
  );

  @override
  Future<List<Map<String, dynamic>>> listeReglesPaysPersonnel() async {
    final data = await _call('GET', '/personnel/regles-pays');
    return (data['regles'] as List<dynamic>? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> creerReglePaysPersonnel(
    Map<String, dynamic> champs,
  ) => _call('POST', '/personnel/regles-pays', body: champs);

  @override
  Future<Map<String, dynamic>> corrigerReglePaysPersonnel(
    String regleId,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/personnel/regles-pays/$regleId', body: champs);

  @override
  Future<Map<String, dynamic>> rapportAnnuelPersonnel({String? annee}) => _call(
    'GET',
    '/personnel/rapport-annuel${annee == null ? '' : '?annee=$annee'}',
  );

  @override
  Future<Uint8List> telechargerRapportAnnuelPersonnel(String annee) =>
      _getBytes('/personnel/rapport-annuel.pdf?annee=$annee');

  /// GET binaire générique (modèle CSV, comme le PDF d'attestation) :
  /// octets bruts ou [ApiException] avec le message du serveur.
  Future<Uint8List> _getBytes(String path) async {
    final uri = Uri.parse('$baseUrl$path');
    http.Response res;
    try {
      res = await http
          .get(uri, headers: _headers(withBody: false))
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ApiException('Le serveur ne répond pas.');
    } on SocketException {
      throw const ApiException('Impossible de joindre le serveur.');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return Uint8List.fromList(res.bodyBytes);
    }
    String message = 'Erreur ${res.statusCode}.';
    try {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      message = (data['message'] as String?) ?? message;
    } catch (_) {}
    throw ApiException(message, res.statusCode);
  }

  // -- Membres (complément, module 1) ----------------------------------------
  @override
  Future<List<Famille>> getFamilles() async =>
      _itemsToutesPages('/familles', Famille.fromJson);

  @override
  Future<Famille> createFamille({
    required String nom,
    String? chefFamilleId,
    String? adresse,
    String? telephone,
  }) async => Famille.fromJson(
    await _call(
      'POST',
      '/familles',
      body: {
        'nom': nom,
        if (chefFamilleId != null) 'chef_famille_id': chefFamilleId,
        if (adresse != null) 'adresse': adresse,
        if (telephone != null) 'telephone': telephone,
      },
    ),
  );

  @override
  Future<void> deleteFamille(String id) async {
    await _call('DELETE', '/familles/$id');
  }

  @override
  Future<Famille> updateFamille(
    String id, {
    required String nom,
    String? chefFamilleId,
    bool effacerChef = false,
  }) async => Famille.fromJson(
    await _call(
      'PATCH',
      '/familles/$id',
      body: {
        'nom': nom,
        if (effacerChef)
          'chef_famille_id': null
        else if (chefFamilleId != null)
          'chef_famille_id': chefFamilleId,
      },
    ),
  );

  @override
  Future<List<MembreStatut>> getMembreStatuts(String memberId) async => _items(
    await _call('GET', '/membre-statuts', query: {'member_id': memberId}),
    MembreStatut.fromJson,
  );

  @override
  Future<MembreStatut> changerStatutMembre(
    String memberId, {
    required String statut,
    String? motif,
  }) async {
    // POST /membres/:id/statut ne renvoie que { membre_id, statut,
    // statut_simple } : on relit l'historique (trié par date desc).
    await _call(
      'POST',
      '/membres/$memberId/statut',
      body: {'statut': statut, if (motif != null) 'motif': motif},
    );
    final statuts = await getMembreStatuts(memberId);
    if (statuts.isEmpty) {
      throw const ApiException('Statut introuvable après le changement.');
    }
    return statuts.first;
  }

  @override
  Future<List<Bapteme>> getBaptemes({String? memberId}) async => _items(
    await _call('GET', '/baptemes', query: _q({'member_id': memberId})),
    Bapteme.fromJson,
  );

  @override
  Future<Bapteme> createBapteme({
    required String memberId,
    required String dateBapteme,
    String? lieu,
    String? pasteur,
    String? certificatNumero,
  }) async => Bapteme.fromJson(
    await _call(
      'POST',
      '/baptemes',
      body: {
        'member_id': memberId,
        'date_bapteme': dateBapteme,
        if (lieu != null) 'lieu': lieu,
        if (pasteur != null) 'pasteur': pasteur,
        if (certificatNumero != null) 'certificat_numero': certificatNumero,
      },
    ),
  );

  @override
  Future<List<LienParentEnfant>> getLiensParentEnfant({
    String? enfantMemberId,
    String? parentMemberId,
  }) async => _items(
    await _call(
      'GET',
      '/liens-parent-enfant',
      query: _q({
        'enfant_member_id': enfantMemberId,
        'parent_member_id': parentMemberId,
      }),
    ),
    LienParentEnfant.fromJson,
  );

  @override
  Future<LienParentEnfant> createLienParentEnfant({
    required String parentMemberId,
    required String enfantMemberId,
    required String lien,
  }) async => LienParentEnfant.fromJson(
    await _call(
      'POST',
      '/liens-parent-enfant',
      body: {
        'parent_member_id': parentMemberId,
        'enfant_member_id': enfantMemberId,
        'lien': lien,
      },
    ),
  );

  @override
  Future<List<Departement>> getDepartements() async =>
      _itemsToutesPages('/departements', Departement.fromJson);

  @override
  Future<Departement> createDepartement({
    required String nom,
    String? description,
    String? responsableMemberId,
  }) async => Departement.fromJson(
    await _call(
      'POST',
      '/departements',
      body: {
        'nom': nom,
        if (description != null) 'description': description,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
      },
    ),
  );

  @override
  Future<void> deleteDepartement(String id) async {
    await _call('DELETE', '/departements/$id');
  }

  @override
  Future<Departement> updateDepartement(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
    bool? archive,
  }) async => Departement.fromJson(
    await _call(
      'PATCH',
      '/departements/$id',
      body: {
        'nom': nom,
        if (effacerResponsable)
          'responsable_member_id': null
        else if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
        if (archive != null) 'archive': archive,
      },
    ),
  );

  @override
  Future<List<Fonction>> getFonctions() async =>
      _itemsToutesPages('/fonctions', Fonction.fromJson);

  @override
  Future<Fonction> createFonction({required String nom}) async =>
      Fonction.fromJson(await _call('POST', '/fonctions', body: {'nom': nom}));

  @override
  Future<Fonction> updateFonction(String id, {required String nom}) async =>
      Fonction.fromJson(
        await _call('PATCH', '/fonctions/$id', body: {'nom': nom}),
      );

  @override
  Future<void> deleteFonction(String id) async {
    await _call('DELETE', '/fonctions/$id');
  }

  @override
  Future<List<Poste>> getPostes() async =>
      _items(await _call('GET', '/postes'), Poste.fromJson);

  @override
  Future<Poste> createPoste({required String nom}) async =>
      Poste.fromJson(await _call('POST', '/postes', body: {'nom': nom}));

  @override
  Future<Poste> updatePoste(String id, {required String nom}) async =>
      Poste.fromJson(await _call('PATCH', '/postes/$id', body: {'nom': nom}));

  @override
  Future<void> deletePoste(String id) async {
    await _call('DELETE', '/postes/$id');
  }

  @override
  Future<List<Cellule>> getCellules() async =>
      _itemsToutesPages('/cellules', Cellule.fromJson);

  @override
  Future<Cellule> createCellule({
    required String nom,
    String? quartier,
    String? responsableMemberId,
    String? jourReunion,
    String? heureReunion,
  }) async => Cellule.fromJson(
    await _call(
      'POST',
      '/cellules',
      body: {
        'nom': nom,
        if (quartier != null) 'quartier': quartier,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
        if (jourReunion != null) 'jour_reunion': jourReunion,
        if (heureReunion != null) 'heure_reunion': heureReunion,
      },
    ),
  );

  @override
  Future<void> deleteCellule(String id) async {
    await _call('DELETE', '/cellules/$id');
  }

  @override
  Future<Cellule> updateCellule(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
  }) async => Cellule.fromJson(
    await _call(
      'PATCH',
      '/cellules/$id',
      body: {
        'nom': nom,
        if (effacerResponsable)
          'responsable_member_id': null
        else if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
      },
    ),
  );

  @override
  Future<List<MembreDepartement>> getMembreDepartements({
    String? memberId,
    String? departementId,
  }) async => _itemsToutesPages(
    '/membre-departements',
    MembreDepartement.fromJson,
    query: {'member_id': memberId, 'departement_id': departementId},
  );

  @override
  Future<MembreDepartement> ajouterMembreDepartement({
    required String memberId,
    required String departementId,
  }) async => MembreDepartement.fromJson(
    await _call(
      'POST',
      '/membre-departements',
      body: {'member_id': memberId, 'departement_id': departementId},
    ),
  );

  @override
  Future<void> retirerMembreDepartement(String id) async {
    await _call('DELETE', '/membre-departements/$id');
  }

  @override
  Future<List<MembreCellule>> getMembreCellules({
    String? memberId,
    String? celluleId,
  }) async => _itemsToutesPages(
    '/membre-cellules',
    MembreCellule.fromJson,
    query: {'member_id': memberId, 'cellule_id': celluleId},
  );

  @override
  Future<MembreCellule> ajouterMembreCellule({
    required String memberId,
    required String celluleId,
  }) async => MembreCellule.fromJson(
    await _call(
      'POST',
      '/membre-cellules',
      body: {'member_id': memberId, 'cellule_id': celluleId},
    ),
  );

  @override
  Future<void> ajouterMembreFamille({
    required String memberId,
    required String familleId,
  }) async {
    await _call(
      'POST',
      '/membre-familles',
      body: {'member_id': memberId, 'famille_id': familleId},
    );
  }

  @override
  Future<void> retirerMembreCellule(String id) async {
    await _call('DELETE', '/membre-cellules/$id');
  }

  @override
  Future<Map<String, dynamic>> getMembreComplet(String memberId) async =>
      await _call('GET', '/membres/$memberId/complet');

  // -- Cultes et programmes (module 2) ---------------------------------------
  @override
  Future<List<CulteType>> getCulteTypes() async =>
      _items(await _call('GET', '/culte-types'), CulteType.fromJson);

  @override
  Future<CulteType> createCulteType({
    required String nom,
    int? jourSemaine,
    String? heureDebut,
    int? dureeMinutes,
    String? lieu,
  }) async => CulteType.fromJson(
    await _call(
      'POST',
      '/culte-types',
      body: {
        'nom': nom,
        if (jourSemaine != null) 'jour_semaine': jourSemaine,
        if (heureDebut != null) 'heure_debut': heureDebut,
        if (dureeMinutes != null) 'duree_minutes': dureeMinutes,
        if (lieu != null) 'lieu': lieu,
      },
    ),
  );

  @override
  Future<List<Culte>> getCultes() async =>
      _items(await _call('GET', '/cultes'), Culte.fromJson);

  @override
  Future<Culte> createCulte({
    String? culteTypeId,
    required String titre,
    required String dateHeure,
    String? dateHeureFin,
    String? lieu,
    String? orateur,
    String? theme,
    String? moderateur,
    String? dirigeant,
    String? programmation,
    String? typeLibelle,
  }) async => Culte.fromJson(
    await _call(
      'POST',
      '/cultes',
      body: {
        if (culteTypeId != null) 'culte_type_id': culteTypeId,
        'titre': titre,
        'date_heure': dateHeure,
        if (dateHeureFin != null) 'date_heure_fin': dateHeureFin,
        if (lieu != null) 'lieu': lieu,
        if (orateur != null) 'orateur': orateur,
        if (theme != null) 'theme': theme,
        if (moderateur != null) 'moderateur': moderateur,
        if (dirigeant != null) 'dirigeant': dirigeant,
        if (programmation != null) 'programmation': programmation,
        if (typeLibelle != null) 'type_libelle': typeLibelle,
      },
    ),
  );

  @override
  Future<Culte> updateCulte(
    String id, {
    String? culteTypeId,
    String? titre,
    String? dateHeure,
    String? dateHeureFin,
    String? lieu,
    String? orateur,
    String? theme,
    String? moderateur,
    String? dirigeant,
    String? programmation,
    String? typeLibelle,
  }) async => Culte.fromJson(
    await _call(
      'PATCH',
      '/cultes/$id',
      body: {
        if (culteTypeId != null) 'culte_type_id': culteTypeId,
        if (titre != null) 'titre': titre,
        if (dateHeure != null) 'date_heure': dateHeure,
        if (dateHeureFin != null) 'date_heure_fin': dateHeureFin,
        if (lieu != null) 'lieu': lieu,
        if (orateur != null) 'orateur': orateur,
        if (theme != null) 'theme': theme,
        if (moderateur != null) 'moderateur': moderateur,
        if (dirigeant != null) 'dirigeant': dirigeant,
        if (programmation != null) 'programmation': programmation,
        if (typeLibelle != null) 'type_libelle': typeLibelle,
      },
    ),
  );

  @override
  Future<List<ConflitCulte>> getConflitsCulte({
    required String debut,
    required String fin,
    String? lieu,
    String? dirigeant,
    String? exclureId,
  }) async => _items(
    await _call(
      'GET',
      '/cultes/conflits',
      query: {
        'debut': debut,
        'fin': fin,
        if (lieu != null && lieu.isNotEmpty) 'lieu': lieu,
        if (dirigeant != null && dirigeant.isNotEmpty) 'dirigeant': dirigeant,
        if (exclureId != null) 'exclure_id': exclureId,
      },
    ),
    ConflitCulte.fromJson,
  );

  @override
  Future<void> deleteCulte(String id) async {
    await _call('DELETE', '/cultes/$id');
  }

  @override
  Future<List<Activite>> getActivites() async =>
      _items(await _call('GET', '/activites'), Activite.fromJson);

  @override
  Future<Activite> createActivite({
    required String titre,
    String? description,
    required String dateHeure,
    String? lieu,
    String? responsable,
    String type = 'Activité',
    String statut = 'brouillon',
    String visibilite = 'membres',
  }) async => Activite.fromJson(
    await _call(
      'POST',
      '/activites',
      body: {
        'titre': titre,
        if (description != null) 'description': description,
        'date_heure': dateHeure,
        if (lieu != null) 'lieu': lieu,
        if (responsable != null) 'responsable': responsable,
        'type': type,
        'statut': statut,
        'visibilite': visibilite,
      },
    ),
  );

  @override
  Future<Activite> updateActivite(
    String id, {
    String? titre,
    String? description,
    String? dateHeure,
    String? lieu,
    String? responsable,
    String? type,
    String? statut,
    String? visibilite,
  }) async => Activite.fromJson(
    await _call(
      'PATCH',
      '/activites/$id',
      body: {
        if (titre != null) 'titre': titre,
        if (description != null) 'description': description,
        if (dateHeure != null) 'date_heure': dateHeure,
        if (lieu != null) 'lieu': lieu,
        if (responsable != null) 'responsable': responsable,
        if (type != null) 'type': type,
        if (statut != null) 'statut': statut,
        if (visibilite != null) 'visibilite': visibilite,
      },
    ),
  );

  @override
  Future<void> deleteActivite(String id) async {
    await _call('DELETE', '/activites/$id');
  }

  @override
  Future<String> uploadPhotoActivite({
    required String activiteId,
    required String base64,
    String? filename,
  }) async {
    final data = await _call(
      'POST',
      '/activites/$activiteId/photos',
      body: {
        'image_base64': base64,
        if (filename != null) 'filename': filename,
      },
    );
    return data['photo_url'] as String;
  }

  @override
  Future<void> supprimerPhotoActivite({
    required String activiteId,
    required String fichier,
  }) async {
    await _call('DELETE', '/activites/$activiteId/photos/$fichier');
  }

  @override
  String urlPhotoActivite(String chemin) {
    if (chemin.isEmpty) return '';
    return '$baseUrl$chemin';
  }

  // -- Dépôt SYCEBNL (V1, migration 043) -------------------------------------
  @override
  Future<List<Immobilisation>> getImmobilisations() async =>
      _items(await _call('GET', '/immobilisations'), Immobilisation.depuisJson);

  @override
  Future<Immobilisation> createImmobilisation({
    required String libelle,
    required String dateAcquisition,
    required int valeurAcquisition,
    int amortissementCumule = 0,
  }) async => Immobilisation.depuisJson(
    await _call(
      'POST',
      '/immobilisations',
      body: {
        'libelle': libelle,
        'date_acquisition': dateAcquisition,
        'valeur_acquisition': valeurAcquisition,
        'amortissement_cumule': amortissementCumule,
      },
    ),
  );

  @override
  Future<Immobilisation> updateImmobilisation(
    String id, {
    String? libelle,
    String? dateAcquisition,
    int? valeurAcquisition,
    int? amortissementCumule,
  }) async => Immobilisation.depuisJson(
    await _call(
      'PATCH',
      '/immobilisations/$id',
      body: {
        if (libelle != null) 'libelle': libelle,
        if (dateAcquisition != null) 'date_acquisition': dateAcquisition,
        if (valeurAcquisition != null) 'valeur_acquisition': valeurAcquisition,
        if (amortissementCumule != null)
          'amortissement_cumule': amortissementCumule,
      },
    ),
  );

  @override
  Future<void> deleteImmobilisation(String id) async {
    await _call('DELETE', '/immobilisations/$id');
  }

  @override
  Future<List<Dette>> getDettes() async =>
      _items(await _call('GET', '/dettes'), Dette.depuisJson);

  @override
  Future<Dette> createDette({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  }) async => Dette.depuisJson(
    await _call(
      'POST',
      '/dettes',
      body: {
        'libelle': libelle,
        'montant': montant,
        if (echeance != null) 'echeance': echeance,
        'statut': statut,
      },
    ),
  );

  @override
  Future<Dette> updateDette(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  }) async => Dette.depuisJson(
    await _call(
      'PATCH',
      '/dettes/$id',
      body: {
        if (libelle != null) 'libelle': libelle,
        if (montant != null) 'montant': montant,
        if (echeance != null) 'echeance': echeance,
        if (statut != null) 'statut': statut,
      },
    ),
  );

  @override
  Future<void> deleteDette(String id) async {
    await _call('DELETE', '/dettes/$id');
  }

  @override
  Future<List<Creance>> getCreances() async =>
      _items(await _call('GET', '/creances'), Creance.depuisJson);

  @override
  Future<Creance> createCreance({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  }) async => Creance.depuisJson(
    await _call(
      'POST',
      '/creances',
      body: {
        'libelle': libelle,
        'montant': montant,
        if (echeance != null) 'echeance': echeance,
        'statut': statut,
      },
    ),
  );

  @override
  Future<Creance> updateCreance(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  }) async => Creance.depuisJson(
    await _call(
      'PATCH',
      '/creances/$id',
      body: {
        if (libelle != null) 'libelle': libelle,
        if (montant != null) 'montant': montant,
        if (echeance != null) 'echeance': echeance,
        if (statut != null) 'statut': statut,
      },
    ),
  );

  @override
  Future<void> deleteCreance(String id) async {
    await _call('DELETE', '/creances/$id');
  }

  @override
  Future<List<NoteAnnexe>> getNotesAnnexes({int? exercice}) async => _items(
    await _call('GET', '/notes-annexes', query: _q({'exercice': exercice})),
    NoteAnnexe.depuisJson,
  );

  @override
  Future<NoteAnnexe> createNoteAnnexe({
    required String titre,
    required String contenu,
    required int exercice,
  }) async => NoteAnnexe.depuisJson(
    await _call(
      'POST',
      '/notes-annexes',
      body: {'titre': titre, 'contenu': contenu, 'exercice': exercice},
    ),
  );

  @override
  Future<NoteAnnexe> updateNoteAnnexe(
    String id, {
    String? titre,
    String? contenu,
    int? exercice,
  }) async => NoteAnnexe.depuisJson(
    await _call(
      'PATCH',
      '/notes-annexes/$id',
      body: {
        if (titre != null) 'titre': titre,
        if (contenu != null) 'contenu': contenu,
        if (exercice != null) 'exercice': exercice,
      },
    ),
  );

  @override
  Future<void> deleteNoteAnnexe(String id) async {
    await _call('DELETE', '/notes-annexes/$id');
  }

  @override
  Future<DepotSycebnl> getDepotSycebnl({required int annee}) async =>
      DepotSycebnl.depuisJson(
        await _call('GET', '/sycebnl/depot', query: _q({'annee': annee})),
      );

  @override
  Future<SuiviDepotSycebnl> updateDepotSycebnl({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
  }) async => SuiviDepotSycebnl.depuisJson(
    await _call(
      'PATCH',
      '/sycebnl/depot',
      body: {
        'annee': annee,
        'statut': statut,
        if (dateDepot != null) 'date_depot': dateDepot,
        if (reference != null) 'reference': reference,
      },
    ),
  );

  @override
  Future<DepotRapport> getDepotRapport({required int annee}) async =>
      DepotRapport.depuisJson(
        await _call('GET', '/rapports/depot', query: _q({'annee': annee})),
      );

  @override
  Future<SuiviDepotSycebnl> updateDepotRapport({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
    String? finExercice,
  }) async => SuiviDepotSycebnl.depuisJson(
    await _call(
      'PATCH',
      '/rapports/depot',
      body: {
        'annee': annee,
        'statut': statut,
        if (dateDepot != null) 'date_depot': dateDepot,
        if (reference != null) 'reference': reference,
        if (finExercice != null) 'fin_exercice': finExercice,
      },
    ),
  );

  @override
  Future<List<OrdreCulteItem>> getOrdreCulte(String culteId) async => _items(
    await _call('GET', '/ordre-culte', query: {'culte_id': culteId}),
    OrdreCulteItem.fromJson,
  );

  @override
  Future<OrdreCulteItem> createOrdreCulteItem({
    required String culteId,
    required String titre,
    int ordre = 0,
    String? description,
    String? intervenant,
    int? dureeMinutes,
  }) async => OrdreCulteItem.fromJson(
    await _call(
      'POST',
      '/ordre-culte',
      body: {
        'culte_id': culteId,
        'titre': titre,
        'ordre': ordre,
        if (description != null) 'description': description,
        if (intervenant != null) 'intervenant': intervenant,
        if (dureeMinutes != null) 'duree_minutes': dureeMinutes,
      },
    ),
  );

  @override
  Future<List<EvenementSpecial>> getEvenementsSpeciaux({String? type}) async =>
      _items(
        await _call('GET', '/evenements-speciaux', query: _q({'type': type})),
        EvenementSpecial.fromJson,
      );

  @override
  Future<EvenementSpecial> createEvenementSpecial({
    required String type,
    required String titre,
    required String dateDebut,
    String? dateFin,
    String? description,
    String? lieu,
    String? responsable,
  }) async => EvenementSpecial.fromJson(
    await _call(
      'POST',
      '/evenements-speciaux',
      body: {
        'type': type,
        'titre': titre,
        'date_debut': dateDebut,
        if (dateFin != null) 'date_fin': dateFin,
        if (description != null) 'description': description,
        if (lieu != null) 'lieu': lieu,
        if (responsable != null) 'responsable': responsable,
      },
    ),
  );

  // -- Présences (module 3) --------------------------------------------------
  @override
  Future<List<Presence>> getPresences({
    String? culteId,
    String? eventId,
    String? memberId,
  }) async => _items(
    await _call(
      'GET',
      '/presences',
      query: _q({
        'culte_id': culteId,
        'event_id': eventId,
        'member_id': memberId,
      }),
    ),
    Presence.fromJson,
  );

  @override
  Future<Presence> pointerPresence({
    String? matricule,
    String? memberId,
    String? culteId,
    String? eventId,
    String statut = 'present',
    String mode = 'scan_qr',
  }) async => Presence.fromJson(
    await _call(
      'POST',
      '/presences/pointer',
      body: {
        if (matricule != null) 'matricule': matricule,
        if (memberId != null) 'member_id': memberId,
        if (culteId != null) 'culte_id': culteId,
        if (eventId != null) 'event_id': eventId,
        'statut': statut,
        'mode': mode,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> getRapportPresencesCulte(String culteId) async =>
      _call('GET', '/cultes/$culteId/rapport-presences');

  @override
  Future<void> ajouterVisiteurCulte(String culteId, {String? nom}) async {
    await _call(
      'POST',
      '/presences/visiteur',
      body: {'culte_id': culteId, if (nom != null) 'nom': nom},
    );
  }

  @override
  Future<void> retirerPresence(String id) async {
    await _call('DELETE', '/presences/$id');
  }

  // -- QR intelligent de présence (migration 091) ---------------------------
  @override
  Future<VueQrPresence> ouvrirSessionQrPresence(String culteId) async =>
      VueQrPresence.fromJson(
        await _call(
          'POST',
          '/qr-presence/sessions',
          body: {'culte_id': culteId},
        ),
      );

  @override
  Future<VueQrPresence> sessionQrPresenceActive(String culteId) async =>
      VueQrPresence.fromJson(
        await _call(
          'GET',
          '/qr-presence/sessions/active',
          query: _q({'culte_id': culteId}),
        ),
      );

  @override
  Future<VueQrPresence> sessionQrPresence(String sessionId) async =>
      VueQrPresence.fromJson(
        await _call('GET', '/qr-presence/sessions/$sessionId'),
      );

  @override
  Future<VueQrPresence> reglerSessionQrPresence(
    String sessionId, {
    String? statut,
    bool? invitationZone,
    int? rayonMetres,
    bool? visiteursQr,
    bool? baliseEntree,
    double? latitude,
    double? longitude,
    String? baliseUuid,
    int? baliseMajeur,
    int? baliseSeuilRssi,
  }) async => VueQrPresence.fromJson(
    await _call(
      'PATCH',
      '/qr-presence/sessions/$sessionId',
      body: {
        if (statut != null) 'statut': statut,
        if (invitationZone != null) 'invitation_zone': invitationZone,
        if (rayonMetres != null) 'rayon_metres': rayonMetres,
        if (visiteursQr != null) 'visiteurs_qr': visiteursQr,
        if (baliseEntree != null) 'balise_entree': baliseEntree,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (baliseUuid != null) 'balise_uuid': baliseUuid,
        if (baliseMajeur != null) 'balise_majeur': baliseMajeur,
        if (baliseSeuilRssi != null) 'balise_seuil_rssi': baliseSeuilRssi,
      },
    ),
  );

  @override
  Future<ReglagesPresenceInvitation> reglagesPresenceInvitation() async =>
      ReglagesPresenceInvitation.fromJson(
        await _call('GET', '/qr-presence/reglages'),
      );

  @override
  Future<ReglagesPresenceInvitation> reglerReglagesPresenceInvitation({
    double? latitude,
    double? longitude,
    String? baliseUuid,
    int? baliseMajeur,
    int? baliseSeuilRssi,
    bool effacerCoordonnees = false,
    bool effacerBalise = false,
  }) async => ReglagesPresenceInvitation.fromJson(
    await _call(
      'PATCH',
      '/qr-presence/reglages',
      body: {
        if (effacerCoordonnees) ...{
          'latitude': null,
          'longitude': null,
        } else if (latitude != null || longitude != null) ...{
          'latitude': latitude,
          'longitude': longitude,
        },
        if (effacerBalise) ...{
          'balise_uuid': null,
          'balise_majeur': null,
        } else if (baliseUuid != null) ...{
          'balise_uuid': baliseUuid,
          'balise_majeur': baliseMajeur,
        },
        if (baliseSeuilRssi != null) 'balise_seuil_rssi': baliseSeuilRssi,
      },
    ),
  );

  @override
  Future<ReglageBienvenueAdresse> reglageBienvenueAdresse() async =>
      ReglageBienvenueAdresse.fromJson(
        await _call('GET', '/bienvenue-adresse'),
      );

  @override
  Future<ReglageBienvenueAdresse> enregistrerBienvenueAdresse(
    Map<String, dynamic> corps,
  ) async => ReglageBienvenueAdresse.fromJson(
    await _call('PATCH', '/bienvenue-adresse', body: corps),
  );

  @override
  Future<List<SuggestionAdresse>> suggestionsAdresse({
    required String requete,
    required String sessionToken,
    String? ville,
    double? latitude,
    double? longitude,
  }) async {
    final json = await _call('POST', '/bienvenue-adresse/suggestions', body: {
      'requete': requete,
      'session_token': sessionToken,
      'ville': ville,
      'latitude': latitude,
      'longitude': longitude,
    });
    return (json['suggestions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => SuggestionAdresse.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.placeId.isNotEmpty)
        .toList();
  }

  @override
  Future<DetailAdresse> detailAdresse({
    required String placeId,
    required String sessionToken,
  }) async {
    final json = await _call('POST', '/bienvenue-adresse/detail', body: {
      'place_id': placeId,
      'session_token': sessionToken,
    });
    return DetailAdresse.fromJson(
      Map<String, dynamic>.from(json['detail'] as Map? ?? const {}),
    );
  }

  @override
  Future<AdresseInverse> adresseInverse({
    required double latitude,
    required double longitude,
  }) async {
    final json = await _call('POST', '/bienvenue-adresse/inverse', body: {
      'latitude': latitude,
      'longitude': longitude,
    });
    return AdresseInverse.fromJson(
      Map<String, dynamic>.from(json['inverse'] as Map? ?? const {}),
    );
  }

  @override
  Future<List<ZoneBienvenue>> zonesBienvenue({
    double? latitude,
    double? longitude,
  }) async {
    final json = await _call(
      'GET',
      '/bienvenue-adresse/zones',
      query: _q({'latitude': latitude, 'longitude': longitude}),
    );
    return (json['zones'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => ZoneBienvenue.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.egliseId.isNotEmpty)
        .toList();
  }

  @override
  Future<ApercuImportAdresse> apercuImportAdresse(String lienMap) async =>
      ApercuImportAdresse.fromJson(
        await _call(
          'POST',
          '/bienvenue-adresse/import-apercu',
          body: {'lien_map': lienMap},
        ),
      );

  @override
  Future<ReglageBienvenueAdresse> revendiquerFicheAdresse({
    required String lienMap,
    required bool attestationPropriete,
    String? adresse,
    String? ville,
  }) async => ReglageBienvenueAdresse.fromJson(
    await _call(
      'POST',
      '/bienvenue-adresse/revendiquer',
      body: {
        'lien_map': lienMap,
        'attestation_propriete': attestationPropriete,
        'adresse': adresse,
        'ville': ville,
      },
    ),
  );

  @override
  Future<AnnuaireEglisesCarte> annuaireEglisesCarte({
    String? recherche,
    double? latitude,
    double? longitude,
    int rayonKm = 10,
    bool public = false,
  }) async => AnnuaireEglisesCarte.fromJson(
    await _call(
      'GET',
      public
          ? '/public/bienvenue-adresse/annuaire'
          : '/bienvenue-adresse/annuaire',
      query: _q({
        'q': recherche,
        'latitude': latitude,
        'longitude': longitude,
        'rayon_km': rayonKm,
      }),
    ),
  );

  @override
  Future<Map<String, dynamic>> prevoirVisiteEglise(String egliseId) => _call(
    'POST',
    '/bienvenue-adresse/visites',
    body: {'eglise_id': egliseId},
  );

  @override
  Future<CarteQrBienvenue> signalerEntreeBienvenue({
    required String egliseId,
    required double latitude,
    required double longitude,
    required double precisionMetres,
  }) async => CarteQrBienvenue.fromJson(
    await _call(
      'POST',
      '/bienvenue-adresse/geofence/entree',
      body: {
        'eglise_id': egliseId,
        'latitude': latitude,
        'longitude': longitude,
        'precision_metres': precisionMetres,
        'horodatage': DateTime.now().toUtc().toIso8601String(),
      },
    ),
  );

  @override
  Future<CarteQrBienvenue> carteQrBienvenue(String egliseId) async =>
      CarteQrBienvenue.fromJson(
        await _call(
          'POST',
          '/bienvenue-adresse/carte-qr',
          body: {'eglise_id': egliseId},
        ),
      );

  @override
  Future<InvitationPresence> invitationPresence(String culteId) async =>
      InvitationPresence.fromJson(
        await _call(
          'GET',
          '/qr-presence/invitation',
          query: _q({'culte_id': culteId}),
        ),
      );

  @override
  Future<VueQrPresence> renouvelerSessionQrPresence(String sessionId) async =>
      VueQrPresence.fromJson(
        await _call('POST', '/qr-presence/sessions/$sessionId/renouveler'),
      );

  @override
  Future<Map<String, dynamic>> pointerBorneQrPresence(
    String sessionId,
    String code,
  ) => _call(
    'POST',
    '/qr-presence/sessions/$sessionId/borne',
    body: {'code': code},
  );

  @override
  Future<List<MembreRechercheQr>> rechercherMembresQrPresence(
    String sessionId,
    String requete,
  ) async => _items(
    await _call(
      'GET',
      '/qr-presence/sessions/$sessionId/recherche',
      query: _q({'q': requete}),
    ),
    MembreRechercheQr.fromJson,
  );

  @override
  Future<Map<String, dynamic>> pointerRechercheQrPresence(
    String sessionId,
    String memberId,
  ) => _call(
    'POST',
    '/qr-presence/sessions/$sessionId/recherche/pointer',
    body: {'member_id': memberId},
  );

  @override
  Future<Map<String, dynamic>> scannerQrPresence(String jeton) =>
      _call('POST', '/qr-presence/scan', body: {'jeton': jeton});

  @override
  Future<PresenceStats> getPresenceStats({String? from, String? to}) async =>
      PresenceStats.fromJson(
        await _call(
          'GET',
          '/presences/stats',
          query: _q({'from': from, 'to': to}),
        ),
      );

  // -- Finances (module 4) ---------------------------------------------------
  @override
  Future<List<PosteBudgetaire>> getPostesBudgetaires({
    String? categorie,
  }) async => _items(
    await _call(
      'GET',
      '/postes-budgetaires',
      query: _q({'categorie': categorie}),
    ),
    PosteBudgetaire.fromJson,
  );

  @override
  Future<PosteBudgetaire> createPosteBudgetaire({
    required String nom,
    required String categorie,
    String? description,
  }) async => PosteBudgetaire.fromJson(
    await _call(
      'POST',
      '/postes-budgetaires',
      body: {
        'nom': nom,
        'categorie': categorie,
        if (description != null) 'description': description,
      },
    ),
  );

  @override
  Future<void> deletePosteBudgetaire(String id) async {
    await _call('DELETE', '/postes-budgetaires/$id');
  }

  @override
  Future<List<Budget>> getBudgets({int? annee}) async => _items(
    await _call('GET', '/budgets', query: _q({'annee': annee})),
    Budget.fromJson,
  );

  @override
  Future<Budget> createBudget({
    required String posteId,
    required int annee,
    required int montantPrevu,
  }) async => Budget.fromJson(
    await _call(
      'POST',
      '/budgets',
      body: {
        'poste_id': posteId,
        'annee': annee,
        'montant_prevu': montantPrevu,
      },
    ),
  );

  @override
  Future<void> deleteBudget(String id) async {
    await _call('DELETE', '/budgets/$id');
  }

  @override
  Future<List<Depense>> getDepenses({String? statut}) async => _items(
    await _call('GET', '/depenses', query: _q({'statut': statut})),
    Depense.fromJson,
  );

  @override
  Future<Depense> createDepense({
    String? posteId,
    required int montantFcfa,
    required String motif,
    String? justificatifRef,
    String? dateDepense,
  }) async => Depense.fromJson(
    await _call(
      'POST',
      '/depenses',
      body: {
        if (posteId != null) 'poste_id': posteId,
        'montant_fcfa': montantFcfa,
        'motif': motif,
        if (justificatifRef != null) 'justificatif_ref': justificatifRef,
        if (dateDepense != null) 'date_depense': dateDepense,
      },
    ),
  );

  @override
  Future<void> deleteDepense(String id) async {
    await _call('DELETE', '/depenses/$id');
  }

  @override
  Future<Depense> setDepenseStatut(String id, String statut) async {
    // PATCH /depenses/:id/statut ne renvoie qu'un résumé : on relit la
    // dépense complète.
    await _call('PATCH', '/depenses/$id/statut', body: {'statut': statut});
    return Depense.fromJson(await _call('GET', '/depenses/$id'));
  }

  @override
  Future<List<CaisseMouvement>> getCaisseMouvements({String? type}) async =>
      _items(
        await _call('GET', '/caisse-mouvements', query: _q({'type': type})),
        CaisseMouvement.fromJson,
      );

  @override
  Future<CaisseMouvement> createCaisseMouvement({
    required String type,
    required int montantFcfa,
    required String motif,
    String? canal,
  }) async => CaisseMouvement.fromJson(
    await _call(
      'POST',
      '/caisse-mouvements',
      body: {
        'type': type,
        'montant_fcfa': montantFcfa,
        'motif': motif,
        if (canal != null) 'canal': canal,
      },
    ),
  );

  @override
  Future<CaisseSolde> getCaisseSolde() async =>
      CaisseSolde.fromJson(await _call('GET', '/finances/caisse'));

  @override
  Future<RapportFinancier> getRapportFinancier({
    int? annee,
    String? from,
    String? to,
  }) async => RapportFinancier.fromJson(
    await _call(
      'GET',
      '/finances/rapport',
      query: _q({'annee': annee, 'from': from, 'to': to}),
    ),
  );

  // -- Contributions (existant) ----------------------------------------------
  @override
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
    String? from,
    String? to,
    bool toutesPages = false,
  }) async {
    // Période filtrée côté serveur sur la date effective.
    // Toutes pages enchaîne les pages de 100, aucun mois tronqué.
    final contributions = <Contribution>[];
    var totaux = <String, ContributionTotals>{};
    var periodes = <String>[];
    var offset = 0;
    while (true) {
      final data = await _call(
        'GET',
        '/contributions',
        query: {
          if (type != null) 'type': type,
          if (status != null) 'status': status,
          if (from != null) 'from': from,
          if (to != null) 'to': to,
          'limit': '100',
          'offset': '$offset',
        },
      );
      final page =
          (data['contributions'] as List<dynamic>)
              .map((e) => Contribution.fromJson(e as Map<String, dynamic>))
              .toList();
      contributions.addAll(page);
      if (offset == 0) {
        totaux = <String, ContributionTotals>{};
        (data['totaux'] as Map<String, dynamic>).forEach((key, value) {
          totaux[key] = ContributionTotals.fromJson(
            value as Map<String, dynamic>,
          );
        });
        periodes = [
          for (final p in (data['periodes'] as List<dynamic>? ?? const []))
            '$p',
        ];
      }
      if (!toutesPages || page.length < 100) break;
      offset += page.length;
    }
    return ContributionPage(
      contributions: contributions,
      totaux: totaux,
      periodes: periodes,
    );
  }

  @override
  Future<Contribution> getReceipt(String id) async {
    final data = await _call('GET', '/contributions/$id');
    return Contribution.fromJson(data['recu'] as Map<String, dynamic>);
  }

  @override
  Future<Contribution> createContribution({
    required String type,
    required int amountFcfa,
    required String paymentMethod,
    String? paymentRef,
    String? memberId,
    String? campagneId,
    String? note,
    String? dateContribution,
    String? lieuCollecte,
    String? lieuCollecteId,
  }) async {
    final data = await _call(
      'POST',
      '/contributions',
      body: {
        'type': type,
        'amount_fcfa': amountFcfa,
        'payment_method': paymentMethod,
        if (paymentRef != null) 'payment_ref': paymentRef,
        if (memberId != null) 'member_id': memberId,
        if (campagneId != null) 'campagne_id': campagneId,
        if (note != null) 'note': note,
        if (dateContribution != null) 'date_contribution': dateContribution,
        if (lieuCollecte != null) 'lieu_collecte': lieuCollecte,
        if (lieuCollecteId != null) 'lieu_collecte_id': lieuCollecteId,
      },
    );
    return Contribution.fromJson(data);
  }

  @override
  Future<Contribution> setContributionStatus(String id, String status) async {
    final data = await _call(
      'PATCH',
      '/contributions/$id/statut',
      body: {'status': status},
    );
    // La réponse est partielle : on relit le reçu complet.
    if (data.containsKey('recu')) {
      return Contribution.fromJson(data['recu'] as Map<String, dynamic>);
    }
    return getReceipt(id);
  }

  // -- Finances complètes (tranche T7) --------------------------------------
  @override
  Future<CotisationConfig?> getCotisationsConfig() async {
    try {
      final data = await _call('GET', '/cotisations/config');
      return CotisationConfig.fromJson(data);
    } on TypeError {
      // Le serveur renvoie JSON `null` quand aucune cotisation n'est
      // configurée : `_call` ne décode que les objets JSON.
      return null;
    }
  }

  @override
  Future<MaCotisation> getMaCotisation() async =>
      MaCotisation.fromJson(await _call('GET', '/moi/cotisation'));

  @override
  Future<ConversationMessagerie> setPreferencesConversation(
    String conversationId, {
    bool? epingler,
    bool? archiver,
    bool? silence,
  }) async {
    final data = await _call(
      'PATCH',
      '/messagerie/conversations/$conversationId/preferences',
      body: {
        if (epingler != null) 'epingler': epingler,
        if (archiver != null) 'archiver': archiver,
        if (silence != null) 'silence': silence,
      },
    );
    return ConversationMessagerie.fromJson({
      'id': conversationId,
      'type': 'directe',
      ...data,
    });
  }

  @override
  Future<CotisationConfig> saveCotisationsConfig({
    required int montantFcfa,
    String? periodicite,
    bool? actif,
  }) async => CotisationConfig.fromJson(
    await _call(
      'POST',
      '/cotisations/config',
      body: {
        'montant_fcfa': montantFcfa,
        if (periodicite != null) 'periodicite': periodicite,
        if (actif != null) 'actif': actif,
      },
    ),
  );

  @override
  Future<SuiviCotisations> getCotisationsSuivi({String? periode}) async =>
      SuiviCotisations.fromJson(
        await _call(
          'GET',
          '/cotisations/suivi',
          query: _q({'periode': periode}),
        ),
      );

  @override
  Future<List<CompteBancaire>> getComptesBancaires() async =>
      _items(await _call('GET', '/comptes-bancaires'), CompteBancaire.fromJson);

  @override
  Future<CompteBancaire> createCompteBancaire({
    required String banque,
    String? titulaire,
    String? numeroCompte,
    String type = 'banque',
    String devise = 'FCFA',
  }) async => CompteBancaire.fromJson(
    await _call(
      'POST',
      '/comptes-bancaires',
      body: {
        'banque': banque,
        if (titulaire != null) 'titulaire': titulaire,
        if (numeroCompte != null) 'numero_compte': numeroCompte,
        'type': type,
        'devise': devise,
      },
    ),
  );

  @override
  Future<CompteBancaire> updateCompteBancaire(
    String id, {
    String? banque,
    String? titulaire,
    String? numeroCompte,
    String? type,
    String? devise,
    bool? actif,
  }) async => CompteBancaire.fromJson(
    await _call(
      'PATCH',
      '/comptes-bancaires/$id',
      body: {
        if (banque != null) 'banque': banque,
        if (titulaire != null) 'titulaire': titulaire,
        if (numeroCompte != null) 'numero_compte': numeroCompte,
        if (type != null) 'type': type,
        if (devise != null) 'devise': devise,
        if (actif != null) 'actif': actif,
      },
    ),
  );

  @override
  Future<void> deleteCompteBancaire(String id) async {
    await _call('DELETE', '/comptes-bancaires/$id');
  }

  @override
  Future<Rapprochement> getRapprochement({int? annee, int? mois}) async =>
      Rapprochement.fromJson(
        await _call(
          'GET',
          '/finances/rapprochement',
          query: _q({'annee': annee, 'mois': mois}),
        ),
      );

  /// GET JSON qui renvoie un tableau nu (`[...]`, pas un objet) : certaines
  /// routes renvoient `reply.send(rows)` directement (clôtures de caisse,
  /// budgets par département). `_call` ne décode que les objets JSON, on
  /// passe donc par les octets bruts, avec le jeton Bearer et le message
  /// du serveur en cas d'erreur, comme `_telechargerPdf`.
  Future<List<Map<String, dynamic>>> _getListe(
    String path,
    Map<String, String> query,
  ) async {
    final bytes = await _telechargerPdf(path, query);
    final decoded = jsonDecode(utf8.decode(bytes));
    return (decoded as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<List<ClotureCaisse>> getCloturesCaisse() async =>
      (await _getListe(
        '/finances/caisse/clotures',
        {},
      )).map(ClotureCaisse.fromJson).toList();

  @override
  Future<ClotureCaisse> cloturerCaisse({
    required String periode,
    int? soldeCompteFcfa,
    String? commentaire,
  }) async => ClotureCaisse.fromJson(
    await _call(
      'POST',
      '/finances/caisse/cloturer',
      body: {
        'periode': periode,
        if (soldeCompteFcfa != null) 'solde_compte_fcfa': soldeCompteFcfa,
        if (commentaire != null) 'commentaire': commentaire,
      },
    ),
  );

  @override
  Future<Uint8List> telechargerRecuPdf(String id) =>
      _telechargerPdf('/contributions/$id/recu.pdf', {});

  // -- Campagnes de collecte (US2) ------------------------------------------
  @override
  Future<List<Campagne>> getCampagnes() async {
    final data = await _call('GET', '/campagnes');
    return (data['campagnes'] as List<dynamic>? ?? [])
        .map((e) => Campagne.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // -- Attestations annuelles de dons (US3) ----------------------------------
  @override
  Future<List<Attestation>> getAttestations({int? annee, String? type}) async {
    final data = await _call(
      'GET',
      '/attestations',
      query: _q({'annee': annee, 'type': type}),
    );
    return (data['attestations'] as List<dynamic>? ?? [])
        .map((e) => Attestation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Campagne> createCampagne({
    required String nom,
    required int objectifFcfa,
    required String dateDebut,
    required String dateFin,
    String statut = 'brouillon',
    bool visibleMembres = false,
  }) async {
    final data = await _call(
      'POST',
      '/campagnes',
      body: {
        'nom': nom,
        'objectif_fcfa': objectifFcfa,
        'date_debut': dateDebut,
        'date_fin': dateFin,
        'statut': statut,
        'visible_membres': visibleMembres,
      },
    );
    return Campagne.fromJson(data);
  }

  @override
  Future<Campagne> setCampagneStatut(String id, String statut) async {
    final data = await _call(
      'PATCH',
      '/campagnes/$id',
      body: {'statut': statut},
    );
    return Campagne.fromJson(data);
  }

  @override
  Future<void> cloturerCampagne(String id) async {
    await _call('PATCH', '/campagnes/$id/cloturer');
  }

  @override
  Future<Contribution> affecterContributionCampagne(
    String id,
    String? campagneId,
  ) async {
    await _call(
      'PATCH',
      '/contributions/$id/campagne',
      body: {'campagne_id': campagneId},
    );
    // La réponse est partielle : on relit le reçu complet.
    return getReceipt(id);
  }

  @override
  Future<List<Attestation>> genererAttestations({required int annee}) async {
    final data = await _call(
      'POST',
      '/attestations/generer',
      body: {'annee': annee},
    );
    return (data['creees'] as List<dynamic>? ?? [])
        .map((e) => Attestation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Attestation> emettreAttestation({
    required String type,
    required String memberId,
    required String dateEvenement,
    String? lieu,
    String? officiant,
    String? conjointNom,
    String? pereNom,
    String? mereNom,
    String? parrainNom,
    String? marraineNom,
  }) async {
    final data = await _call(
      'POST',
      '/attestations/emette',
      body: {
        'type': type,
        'member_id': memberId,
        'date_evenement': dateEvenement,
        if (lieu != null && lieu.isNotEmpty) 'lieu': lieu,
        if (officiant != null && officiant.isNotEmpty) 'officiant': officiant,
        if (conjointNom != null && conjointNom.isNotEmpty)
          'conjoint_nom': conjointNom,
        if (pereNom != null && pereNom.isNotEmpty) 'pere_nom': pereNom,
        if (mereNom != null && mereNom.isNotEmpty) 'mere_nom': mereNom,
        if (parrainNom != null && parrainNom.isNotEmpty)
          'parrain_nom': parrainNom,
        if (marraineNom != null && marraineNom.isNotEmpty)
          'marraine_nom': marraineNom,
      },
    );
    return Attestation.fromJson(data);
  }

  @override
  Future<Attestation> corrigerAttestation(
    String id, {
    required String motif,
    String? dateEvenement,
    String? lieu,
    String? officiant,
    String? conjointNom,
    String? pereNom,
    String? mereNom,
    String? parrainNom,
    String? marraineNom,
  }) async {
    final data = await _call(
      'POST',
      '/attestations/$id/corriger',
      body: {
        'motif': motif,
        if (dateEvenement != null && dateEvenement.isNotEmpty)
          'date_evenement': dateEvenement,
        if (lieu != null && lieu.isNotEmpty) 'lieu': lieu,
        if (officiant != null && officiant.isNotEmpty) 'officiant': officiant,
        if (conjointNom != null && conjointNom.isNotEmpty)
          'conjoint_nom': conjointNom,
        if (pereNom != null && pereNom.isNotEmpty) 'pere_nom': pereNom,
        if (mereNom != null && mereNom.isNotEmpty) 'mere_nom': mereNom,
        if (parrainNom != null && parrainNom.isNotEmpty)
          'parrain_nom': parrainNom,
        if (marraineNom != null && marraineNom.isNotEmpty)
          'marraine_nom': marraineNom,
      },
    );
    return Attestation.fromJson(data);
  }

  @override
  Future<Uint8List> telechargerAttestationPdf(String id) async {
    final uri = Uri.parse('$baseUrl/attestations/$id/pdf');
    http.Response res;
    try {
      res = await http
          .get(uri, headers: _headers(withBody: false))
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ApiException('Le serveur ne répond pas.');
    } on SocketException {
      throw const ApiException('Impossible de joindre le serveur.');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return Uint8List.fromList(res.bodyBytes);
    }
    String message = 'Erreur ${res.statusCode}.';
    try {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      message = (data['message'] as String?) ?? message;
    } catch (_) {}
    throw ApiException(message, res.statusCode);
  }

  // -- Signature électronique dessinée (V1) ----------------------------------
  static const int _signaturePngMaxOctets = 200 * 1024;

  Map<String, dynamic> _corpsSignature(
    List<Offset> points,
    Uint8List imagePng,
    String? nomAffiche,
  ) {
    if (imagePng.lengthInBytes > _signaturePngMaxOctets) {
      throw const ApiException('Signature trop lourde (200 Ko maximum).');
    }
    return {
      'points': [
        for (final p in points) {'x': p.dx, 'y': p.dy},
      ],
      'image_png_base64': base64Encode(imagePng),
      if (nomAffiche != null && nomAffiche.isNotEmpty)
        'nom_affiche': nomAffiche,
    };
  }

  @override
  Future<Signature> signerAttestation(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  }) async => Signature.fromJson(
    await _call(
      'POST',
      '/attestations/$id/signer',
      body: _corpsSignature(points, imagePng, nomAffiche),
    ),
  );

  @override
  Future<Signature?> getSignature({
    required String documentType,
    required String documentId,
  }) async {
    try {
      return Signature.fromJson(
        await _call('GET', '/signatures/$documentType/$documentId'),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  // -- Communication : prières et messages (module 5) ------------------------
  @override
  Future<List<DemandePriere>> getDemandesPriere({String? statut}) async =>
      _items(
        await _call('GET', '/demandes-priere', query: _q({'statut': statut})),
        DemandePriere.fromJson,
      );

  @override
  Future<DemandePriere> createDemandePriere({
    required String sujet,
    String? memberId,
    String? demandeurNom,
    String? details,
    bool confidentiel = false,
  }) async => DemandePriere.fromJson(
    await _call(
      'POST',
      '/demandes-priere',
      body: {
        'sujet': sujet,
        if (memberId != null) 'member_id': memberId,
        if (demandeurNom != null) 'demandeur_nom': demandeurNom,
        if (details != null) 'details': details,
        'confidentiel': confidentiel,
      },
    ),
  );

  @override
  Future<void> deleteDemandePriere(String id) async {
    await _call('DELETE', '/demandes-priere/$id');
  }

  @override
  Future<DemandePriere> setDemandePriereStatut(
    String id,
    String statut,
  ) async => DemandePriere.fromJson(
    await _call('PATCH', '/demandes-priere/$id', body: {'statut': statut}),
  );

  @override
  Future<List<MessageInterne>> getMessagesInternes() async =>
      _items(await _call('GET', '/messages-internes'), MessageInterne.fromJson);

  @override
  Future<MessageInterne> createMessageInterne({
    required String sujet,
    required String corps,
    String? destinataireId,
  }) async {
    // Le serveur exige expediteur_id = utilisateur connecté.
    final moi = await me();
    return MessageInterne.fromJson(
      await _call(
        'POST',
        '/messages-internes',
        body: {
          'expediteur_id': moi.user.id,
          if (destinataireId != null) 'destinataire_id': destinataireId,
          'sujet': sujet,
          'corps': corps,
        },
      ),
    );
  }

  @override
  Future<ChainePriereJour> getChainePriere({String? jour}) async =>
      ChainePriereJour.fromJson(
        await _call('GET', '/chaine-priere', query: _q({'jour': jour})),
      );

  @override
  Future<void> prendreCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
    int? rappelMinutes,
  }) async {
    await _call(
      'POST',
      '/chaine-priere',
      body: {
        'heure': heure,
        'minute': minute,
        if (jour != null) 'jour': jour,
        if (rappelMinutes != null) 'rappel_minutes': rappelMinutes,
      },
    );
  }

  @override
  Future<void> libererCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
  }) async {
    await _call(
      'DELETE',
      '/chaine-priere/$heure',
      query: _q({'jour': jour, 'minute': '$minute'}),
    );
  }

  @override
  Future<void> deplacerCreneauPriere({
    required int nouvelleHeure,
    int nouvelleMinute = 0,
    String? jour,
  }) async {
    await _call(
      'PATCH',
      '/chaine-priere/deplacer',
      body: {
        'nouvelle_heure': nouvelleHeure,
        'nouvelle_minute': nouvelleMinute,
        if (jour != null) 'jour': jour,
      },
    );
  }

  @override
  Future<void> setRappelChainePriere({String? jour, int? rappelMinutes}) async {
    await _call(
      'PATCH',
      '/chaine-priere/rappel',
      body: {if (jour != null) 'jour': jour, 'rappel_minutes': rappelMinutes},
    );
  }

  @override
  Future<List<ProgrammeChainePriere>> getProgrammesChainePriere({
    required String debut,
    required String fin,
  }) async {
    final data = await _call(
      'GET',
      '/chaine-priere/programmes',
      query: _q({'debut': debut, 'fin': fin}),
    );
    return ((data['items'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ProgrammeChainePriere.fromJson)
        .toList();
  }

  @override
  Future<void> creerProgrammeChainePriere({
    required String theme,
    String? but,
    required String dateDebut,
    required String dateFin,
    required int heureDebut,
    required int heureFin,
    required int dureeMinutes,
    required bool publie,
  }) async {
    await _call(
      'POST',
      '/chaine-priere/programmes',
      body: {
        'theme': theme,
        if (but != null && but.isNotEmpty) 'but': but,
        'date_debut': dateDebut,
        'date_fin': dateFin,
        'heure_debut': heureDebut,
        'heure_fin': heureFin,
        'duree_minutes': dureeMinutes,
        'publie': publie,
      },
    );
  }

  @override
  Future<void> setProgrammeChainePublie(String id, bool publie) async {
    await _call(
      'PATCH',
      '/chaine-priere/programmes/$id',
      body: {'publie': publie},
    );
  }

  // -- Suivi pastoral (module 6) ---------------------------------------------
  @override
  Future<List<ParcoursNouveau>> getParcoursNouveaux({String? etape}) async =>
      _items(
        await _call('GET', '/parcours-nouveaux', query: _q({'etape': etape})),
        ParcoursNouveau.fromJson,
      );

  @override
  Future<ParcoursNouveau> createParcoursNouveau({
    required String memberId,
    String etape = 'accueil',
    String? note,
  }) async => ParcoursNouveau.fromJson(
    await _call(
      'POST',
      '/parcours-nouveaux',
      body: {
        'member_id': memberId,
        'etape': etape,
        if (note != null) 'note': note,
      },
    ),
  );

  @override
  Future<ParcoursNouveau> setParcoursEtape(String id, String etape) async =>
      ParcoursNouveau.fromJson(
        await _call('PATCH', '/parcours-nouveaux/$id', body: {'etape': etape}),
      );

  @override
  Future<List<AlerteRadar>> getRadarAbsences({int seuil = 3}) async => _items(
    await _call('GET', '/radar-absences', query: _q({'seuil': seuil})),
    AlerteRadar.fromJson,
  );

  @override
  Future<List<RendezVous>> getRendezVousAdmin({String? statut}) async => _items(
    await _call('GET', '/rendez-vous', query: _q({'statut': statut})),
    RendezVous.fromJson,
  );

  @override
  Future<RendezVous> setRendezVousStatut(
    String id,
    String statut, {
    String? creneau,
  }) async => RendezVous.fromJson(
    await _call(
      'PATCH',
      '/rendez-vous/$id/statut',
      body: {'statut': statut, if (creneau != null) 'creneau': creneau},
    ),
  );

  @override
  Future<List<CreneauPasteur>> getCreneauxPasteur() async {
    final data = await _call('GET', '/rendez-vous/creneaux');
    return (data['creneaux'] as List<dynamic>? ?? [])
        .map((e) => CreneauPasteur.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<CreneauPasteur> createCreneau({
    required String periode,
    required String libelle,
  }) async {
    final data = await _call(
      'POST',
      '/rendez-vous/creneaux',
      body: {'periode': periode, 'libelle': libelle},
    );
    return CreneauPasteur.fromJson(data['creneau'] as Map<String, dynamic>);
  }

  @override
  Future<CreneauPasteur> updateCreneau(
    String id, {
    String? periode,
    String? libelle,
    bool? actif,
  }) async {
    final data = await _call(
      'PATCH',
      '/rendez-vous/creneaux/$id',
      body: {
        if (periode != null) 'periode': periode,
        if (libelle != null) 'libelle': libelle,
        if (actif != null) 'actif': actif,
      },
    );
    return CreneauPasteur.fromJson(data['creneau'] as Map<String, dynamic>);
  }

  @override
  Future<void> deleteCreneau(String id) async {
    await _call('DELETE', '/rendez-vous/creneaux/$id');
  }

  @override
  Future<List<Accompagnement>> getCasOuverts({
    String type = 'difficulte',
    String? priorite,
  }) async => _items(
    await _call(
      'GET',
      '/accompagnements/cas-ouverts',
      query: _q({'type': type, 'priorite': priorite}),
    ),
    Accompagnement.fromJson,
  );

  @override
  Future<List<RencontreAccompagnement>> getRencontresAccompagnement(
    String accompagnementId,
  ) async => _items(
    await _call(
      'GET',
      '/rencontres-accompagnement',
      query: _q({'accompagnement_id': accompagnementId}),
    ),
    RencontreAccompagnement.fromJson,
  );

  @override
  Future<RencontreAccompagnement> createRencontreAccompagnement({
    required String accompagnementId,
    required String dateRencontre,
    String? note,
  }) async => RencontreAccompagnement.fromJson(
    await _call(
      'POST',
      '/rencontres-accompagnement',
      body: {
        'accompagnement_id': accompagnementId,
        'date_rencontre': dateRencontre,
        if (note != null) 'note': note,
      },
    ),
  );

  @override
  Future<Accompagnement> setAccompagnementPriorite(
    String id,
    String priorite,
  ) async => Accompagnement.fromJson(
    await _call('PATCH', '/accompagnements/$id', body: {'priorite': priorite}),
  );

  @override
  Future<List<VisitePastorale>> getVisitesPastorales({
    String? statut,
    String? type,
  }) async => _items(
    await _call(
      'GET',
      '/visites-pastorales',
      query: _q({'statut': statut, 'type': type}),
    ),
    VisitePastorale.fromJson,
  );

  @override
  Future<VisitePastorale> createVisitePastorale({
    required String memberId,
    required String dateVisite,
    String? motif,
    String? compteRendu,
    String? type,
    String? lieu,
  }) async => VisitePastorale.fromJson(
    await _call(
      'POST',
      '/visites-pastorales',
      body: {
        'member_id': memberId,
        'date_visite': dateVisite,
        if (motif != null) 'motif': motif,
        if (compteRendu != null) 'compte_rendu': compteRendu,
        if (type != null) 'type': type,
        if (lieu != null) 'lieu': lieu,
      },
    ),
  );

  @override
  Future<List<Accompagnement>> getAccompagnements({
    String? type,
    String? statut,
  }) async => _items(
    await _call(
      'GET',
      '/accompagnements',
      query: _q({'type': type, 'statut': statut}),
    ),
    Accompagnement.fromJson,
  );

  @override
  Future<Accompagnement> createAccompagnement({
    required String memberId,
    required String type,
    String? description,
    String priorite = 'normale',
  }) async => Accompagnement.fromJson(
    await _call(
      'POST',
      '/accompagnements',
      body: {
        'member_id': memberId,
        'type': type,
        if (description != null) 'description': description,
        'priorite': priorite,
      },
    ),
  );

  // -- Serviteurs (module 7) -------------------------------------------------
  @override
  Future<List<Serviteur>> getServiteurs({String? departementId}) async =>
      _itemsToutesPages(
        '/serviteurs',
        Serviteur.fromJson,
        query: {'departement_id': departementId},
      );

  @override
  Future<Serviteur> createServiteur({
    required String memberId,
    required String departementId,
    String role = 'serviteur',
    String? disponibilite,
  }) async => Serviteur.fromJson(
    await _call(
      'POST',
      '/serviteurs',
      body: {
        'member_id': memberId,
        'departement_id': departementId,
        'role': role,
        if (disponibilite != null) 'disponibilite': disponibilite,
      },
    ),
  );

  @override
  Future<void> deleteServiteur(String id) async {
    await _call('DELETE', '/serviteurs/$id');
  }

  @override
  Future<List<PlanningServiteur>> getPlanningServiteurs() async =>
      _itemsToutesPages('/planning-serviteurs', PlanningServiteur.fromJson);

  @override
  Future<PlanningServiteur> createPlanningServiteur({
    required String serviteurId,
    required String dateService,
    String? culteId,
    String? roleService,
  }) async => PlanningServiteur.fromJson(
    await _call(
      'POST',
      '/planning-serviteurs',
      body: {
        'serviteur_id': serviteurId,
        'date_service': dateService,
        if (culteId != null) 'culte_id': culteId,
        if (roleService != null) 'role_service': roleService,
      },
    ),
  );

  // -- Enfants et jeunesse (module 8) -----------------------------------------
  @override
  Future<List<ClasseEnfant>> getClassesEnfants() async =>
      _items(await _call('GET', '/classes-enfants'), ClasseEnfant.fromJson);

  @override
  Future<ClasseEnfant> createClasseEnfant({
    required String nom,
    int? ageMin,
    int? ageMax,
    String? salle,
  }) async => ClasseEnfant.fromJson(
    await _call(
      'POST',
      '/classes-enfants',
      body: {
        'nom': nom,
        if (ageMin != null) 'age_min': ageMin,
        if (ageMax != null) 'age_max': ageMax,
        if (salle != null) 'salle': salle,
      },
    ),
  );

  @override
  Future<void> deleteClasseEnfant(String id) async {
    await _call('DELETE', '/classes-enfants/$id');
  }

  @override
  Future<List<AutorisationSortie>> getAutorisationsSorties({
    String? statut,
  }) async => _items(
    await _call('GET', '/autorisations-sorties', query: _q({'statut': statut})),
    AutorisationSortie.fromJson,
  );

  @override
  Future<AutorisationSortie> createAutorisationSortie({
    required String enfantMemberId,
    required String activite,
    required String dateSortie,
    String? parentMemberId,
  }) async => AutorisationSortie.fromJson(
    await _call(
      'POST',
      '/autorisations-sorties',
      body: {
        'enfant_member_id': enfantMemberId,
        'activite': activite,
        'date_sortie': dateSortie,
        if (parentMemberId != null) 'parent_member_id': parentMemberId,
      },
    ),
  );

  @override
  Future<AutorisationSortie> setAutorisationStatut(
    String id,
    String statut,
  ) async => AutorisationSortie.fromJson(
    await _call(
      'PATCH',
      '/autorisations-sorties/$id',
      body: {'statut': statut},
    ),
  );

  @override
  Future<List<ActiviteJeunesse>> getActivitesJeunesse() async => _items(
    await _call('GET', '/activites-jeunesse'),
    ActiviteJeunesse.fromJson,
  );

  @override
  Future<ActiviteJeunesse> createActiviteJeunesse({
    required String titre,
    required String dateActivite,
    String? description,
    String? lieu,
    String? responsableMemberId,
  }) async => ActiviteJeunesse.fromJson(
    await _call(
      'POST',
      '/activites-jeunesse',
      body: {
        'titre': titre,
        'date_activite': dateActivite,
        if (description != null) 'description': description,
        if (lieu != null) 'lieu': lieu,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
      },
    ),
  );

  @override
  Future<List<EnfantEcodim>> getEnfantsEcodim() async =>
      _items(await _call('GET', '/ecodim/enfants'), EnfantEcodim.fromJson);

  @override
  Future<EnfantEcodim> createEnfantEcodim({
    required String nom,
    String? classe,
    String? parentNom,
    String? telephone,
  }) async => EnfantEcodim.fromJson(
    await _call(
      'POST',
      '/ecodim/enfants',
      body: {
        'nom': nom,
        if (classe != null) 'classe': classe,
        if (parentNom != null) 'parent_nom': parentNom,
        if (telephone != null) 'telephone': telephone,
      },
    ),
  );

  @override
  Future<EnfantEcodim> setEnfantEcodimPresent(
    String id, {
    required bool present,
    String? culteId,
  }) async => EnfantEcodim.fromJson(
    await _call(
      'PATCH',
      '/ecodim/enfants/$id',
      body: {'present': present, if (culteId != null) 'culte_id': culteId},
    ),
  );

  @override
  Future<void> deleteEnfantEcodim(String id) async {
    await _call('DELETE', '/ecodim/enfants/$id');
  }

  @override
  Future<CheckinEnfant> checkinEnfant({
    required String enfantMemberId,
    required String parentMemberId,
    required String codeParent,
    required String codeEnfant,
    String? salle,
    String? allergie,
    String? culteId,
  }) async => CheckinEnfant.fromJson(
    await _call(
      'POST',
      '/checkins-enfants/checkin',
      body: {
        'enfant_member_id': enfantMemberId,
        'parent_member_id': parentMemberId,
        'code_parent': codeParent,
        'code_enfant': codeEnfant,
        if (salle != null) 'salle': salle,
        if (allergie != null) 'allergie': allergie,
        if (culteId != null) 'culte_id': culteId,
      },
    ),
  );

  @override
  Future<CheckinEnfant> sortieEnfant({
    required String checkinId,
    required String codeEnfant,
    required String codeParent,
    required String secretSortie,
  }) async => CheckinEnfant.fromJson(
    await _call(
      'POST',
      '/checkins-enfants/$checkinId/sortie',
      body: {
        'code_enfant': codeEnfant,
        'code_parent': codeParent,
        'secret_sortie': secretSortie,
      },
    ),
  );

  @override
  Future<CheckinEnfant> alerteCheckinEnfant({
    required String checkinId,
    required String message,
  }) async => CheckinEnfant.fromJson(
    await _call(
      'POST',
      '/checkins-enfants/$checkinId/alerte',
      body: {'message': message},
    ),
  );

  @override
  Future<List<CheckinEnfant>> getCheckinsEnfantsJour({String? salle}) async =>
      _items(
        await _call(
          'GET',
          '/checkins-enfants/jour',
          query: _q({'salle': salle}),
        ),
        CheckinEnfant.fromJson,
      );

  // -- Enseignements audio (lot 9) -------------------------------------------
  @override
  Future<EnseignementsAudioPage> getEnseignementsAudio() async =>
      EnseignementsAudioPage.fromJson(
        await _call('GET', '/enseignements-audio'),
      );

  @override
  Future<EnseignementAudio> publierEnseignementAudio({
    required String titre,
    required String datePredication,
    String? orateur,
    int? dureeSecondes,
    required String audioBase64,
    String visibilite = 'membres',
  }) async => EnseignementAudio.fromJson(
    await _call(
      'POST',
      '/enseignements-audio',
      body: {
        'titre': titre,
        'date_predication': datePredication,
        if (orateur != null && orateur.isNotEmpty) 'orateur': orateur,
        if (dureeSecondes != null) 'duree_secondes': dureeSecondes,
        'audio_base64': audioBase64,
        'visibilite': visibilite,
      },
      // Un fichier de 50 Mo en base64 met plus de 20 secondes à
      // partir sur une connexion lente.
      delai: const Duration(minutes: 5),
    ),
  );

  @override
  Future<EnseignementAudio> modererEnseignementAudio(
    String id,
    String statut,
  ) async => EnseignementAudio.fromJson(
    await _call(
      'PATCH',
      '/enseignements-audio/$id/moderation',
      body: {'statut': statut},
    ),
  );

  @override
  Future<EnseignementAudio> setVisibiliteEnseignementAudio(
    String id,
    String visibilite,
  ) async => EnseignementAudio.fromJson(
    await _call(
      'PATCH',
      '/enseignements-audio/$id/moderation',
      body: {'visibilite': visibilite},
    ),
  );

  @override
  Future<void> supprimerEnseignementAudio(String id) async {
    await _call('DELETE', '/enseignements-audio/$id');
  }

  @override
  Future<QuotaAudio> poserLimiteAnnexeAudio(
    String churchId,
    int? limiteOctets, {
    int reserveOctets = 0,
  }) async => QuotaAudio.fromJson(
    await _call(
      'PATCH',
      '/enseignements-audio/limites/$churchId',
      body: {'limite_octets': limiteOctets, 'reserve_octets': reserveOctets},
    ),
  );
  @override
  Future<void> demanderEspaceAudio(int demandeOctets) async {
    await _call(
      'POST',
      '/enseignements-audio/demandes-espace',
      body: {'demande_octets': demandeOctets},
    );
  }

  @override
  Future<QuotaAudio> repondreDemandeEspaceAudio(
    String id,
    bool accepter,
  ) async => QuotaAudio.fromJson(
    await _call(
      'PATCH',
      '/enseignements-audio/demandes-espace/$id',
      body: {'accepter': accepter},
    ),
  );

  String _urlEnseignement(EnseignementAudio enseignement, bool telecharger) {
    final uri = Uri.parse(
      '$baseUrl/enseignements-audio/${enseignement.id}/audio',
    );
    final parametres = <String, String>{
      if (ticketUrl != null && ticketUrl!.isNotEmpty) 'ticket': ticketUrl!,
      if (telecharger) 'telecharger': '1',
    };
    return uri.replace(queryParameters: parametres).toString();
  }

  @override
  String urlAudioEnseignement(EnseignementAudio enseignement) =>
      _urlEnseignement(enseignement, false);

  @override
  String urlTelechargementEnseignement(EnseignementAudio enseignement) =>
      _urlEnseignement(enseignement, true);

  // -- Médias et enseignements (module 9) ------------------------------------
  @override
  Future<List<Predication>> getPredications() async =>
      _items(await _call('GET', '/predications'), Predication.fromJson);

  @override
  Future<Predication> createPredication({
    required String titre,
    required String datePredication,
    String? orateur,
    String? serie,
    String? urlAudio,
    String? urlVideo,
  }) async => Predication.fromJson(
    await _call(
      'POST',
      '/predications',
      body: {
        'titre': titre,
        'date_predication': datePredication,
        if (orateur != null) 'orateur': orateur,
        if (serie != null) 'serie': serie,
        if (urlAudio != null) 'url_audio': urlAudio,
        if (urlVideo != null) 'url_video': urlVideo,
      },
    ),
  );

  @override
  Future<List<PlanLecture>> getPlansLecture() async =>
      _items(await _call('GET', '/plans-lecture'), PlanLecture.fromJson);

  @override
  Future<PlanLecture> createPlanLecture({
    required String nom,
    String? description,
    int? dureeJours,
  }) async => PlanLecture.fromJson(
    await _call(
      'POST',
      '/plans-lecture',
      body: {
        'nom': nom,
        if (description != null) 'description': description,
        if (dureeJours != null) 'duree_jours': dureeJours,
      },
    ),
  );

  @override
  Future<List<Livre>> getLivres() async =>
      _items(await _call('GET', '/livres'), Livre.fromJson);

  @override
  Future<Livre> createLivre({
    required String titre,
    String? auteur,
    String? categorie,
    int exemplaires = 1,
  }) async => Livre.fromJson(
    await _call(
      'POST',
      '/livres',
      body: {
        'titre': titre,
        if (auteur != null) 'auteur': auteur,
        if (categorie != null) 'categorie': categorie,
        'exemplaires': exemplaires,
      },
    ),
  );

  @override
  Future<void> deleteLivre(String id) async {
    await _call('DELETE', '/livres/$id');
  }

  @override
  Future<List<PretLivre>> getPretsLivres({String? statut}) async => _items(
    await _call('GET', '/prets-livres', query: _q({'statut': statut})),
    PretLivre.fromJson,
  );

  @override
  Future<PretLivre> createPretLivre({
    required String livreId,
    required String memberId,
    String? dateRetourPrevue,
  }) async => PretLivre.fromJson(
    await _call(
      'POST',
      '/prets-livres',
      body: {
        'livre_id': livreId,
        'member_id': memberId,
        if (dateRetourPrevue != null) 'date_retour_prevue': dateRetourPrevue,
      },
    ),
  );

  @override
  Future<PretLivre> rendreLivre(String id) async =>
      PretLivre.fromJson(await _call('POST', '/prets-livres/$id/rendre'));

  // -- Bible et école biblique (tranche T9) ----------------------------------
  /// Le repli hors ligne s'applique quand l'API est injoignable
  /// (`hors_ligne`) ET quand le serveur répond 404 « Route inconnue. » :
  /// la route Bible n'existe pas sur ce serveur (API antérieure à la
  /// T9) — les JSON embarqués servent alors. On teste le message
  /// exact : une ressource introuvable renvoie le même code
  /// `not_found` mais un autre message (« Livre introuvable. »,
  /// « Entrée Strong introuvable. »…) et ne doit PAS basculer.
  static bool repliHorsLigne(ApiException e) =>
      e.code == 'hors_ligne' ||
      (e.statusCode == 404 && e.message == 'Route inconnue.');

  @override
  Future<List<VersionBible>> getVersionsBible() async {
    try {
      final data = await _call('GET', '/bible/versions');
      return ((data['versions'] as List<dynamic>?) ?? [])
          .map((e) => VersionBible.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) return _bibleHorsLigne.getVersionsBible();
      rethrow;
    }
  }

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async {
    try {
      final data = await _call(
        'GET',
        '/bible/livres',
        query: _q({'version': version}),
      );
      return ((data['livres'] as List<dynamic>?) ?? [])
          .map((e) => LivreBible.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.getLivresBible(version: version);
      }
      rethrow;
    }
  }

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async {
    try {
      return ChapitreBible.fromJson(
        await _call(
          'GET',
          '/bible/livres/$code/chapitres/$chapitre',
          query: _q({'version': version}),
        ),
      );
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.getChapitreBible(
          code: code,
          chapitre: chapitre,
          version: version,
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<ResultatRechercheBible>> rechercherBible(
    String terme, {
    String version = 'lsg1910',
  }) async {
    try {
      return ((await _call(
                    'GET',
                    '/bible/recherche',
                    query: _q({'q': terme, 'version': version}),
                  ))['resultats']
                  as List<dynamic>? ??
              [])
          .map(
            (e) => ResultatRechercheBible.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.rechercherBible(terme, version: version);
      }
      rethrow;
    }
  }

  @override
  Future<EntreeStrong> getEntreeStrong(String numero) async {
    try {
      return EntreeStrong.fromJson(
        (await _call(
              'GET',
              '/bible/strong/${Uri.encodeComponent(numero)}',
            ))['entree']
            as Map<String, dynamic>,
      );
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.getEntreeStrong(numero);
      }
      rethrow;
    }
  }

  @override
  Future<List<EntreeStrong>> rechercherStrong(String terme) async {
    try {
      return ((await _call(
                    'GET',
                    '/bible/strong/recherche',
                    query: _q({'q': terme}),
                  ))['resultats']
                  as List<dynamic>? ??
              [])
          .map((e) => EntreeStrong.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.rechercherStrong(terme);
      }
      rethrow;
    }
  }

  @override
  Future<ArticleDictionnaire> getArticleDictionnaire(
    String titre, {
    String langue = 'fra',
  }) async {
    try {
      return ArticleDictionnaire.fromJson(
        (await _call(
              'GET',
              '/bible/dictionnaire/${Uri.encodeComponent(titre)}',
              query: _q({'langue': langue}),
            ))['article']
            as Map<String, dynamic>,
      );
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.getArticleDictionnaire(titre, langue: langue);
      }
      rethrow;
    }
  }

  @override
  Future<List<ArticleDictionnaire>> rechercherDictionnaire(
    String terme, {
    String langue = 'fra',
  }) async {
    try {
      return ((await _call(
                    'GET',
                    '/bible/dictionnaire/recherche',
                    query: _q({'q': terme, 'langue': langue}),
                  ))['resultats']
                  as List<dynamic>? ??
              [])
          .map((e) => ArticleDictionnaire.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      if (repliHorsLigne(e)) {
        return _bibleHorsLigne.rechercherDictionnaire(terme, langue: langue);
      }
      rethrow;
    }
  }

  @override
  Future<List<CoursEcole>> getCoursEcole() async =>
      _items(await _call('GET', '/cours-ecole'), CoursEcole.fromJson);

  @override
  Future<CoursEcole> createCoursEcole({
    required String titre,
    String? description,
    String? niveau,
    bool estBapteme = false,
    String groupeDureeType = 'temporaire',
    int groupeDureeMois = 3,
  }) async => CoursEcole.fromJson(
    await _call(
      'POST',
      '/cours-ecole',
      body: {
        'titre': titre,
        if (description != null) 'description': description,
        if (niveau != null) 'niveau': niveau,
        'est_bapteme': estBapteme,
        'groupe_duree_type': groupeDureeType,
        'groupe_duree_mois': groupeDureeMois,
      },
    ),
  );

  @override
  Future<CoursEcole> updateCoursEcole(
    String id, {
    String? titre,
    String? description,
    String? niveau,
    bool? actif,
    bool? estBapteme,
    String? groupeDureeType,
    int? groupeDureeMois,
  }) async => CoursEcole.fromJson(
    await _call(
      'PATCH',
      '/cours-ecole/$id',
      body: {
        if (titre != null) 'titre': titre,
        if (description != null) 'description': description,
        if (niveau != null) 'niveau': niveau,
        if (actif != null) 'actif': actif,
        if (estBapteme != null) 'est_bapteme': estBapteme,
        if (groupeDureeType != null) 'groupe_duree_type': groupeDureeType,
        if (groupeDureeMois != null) 'groupe_duree_mois': groupeDureeMois,
      },
    ),
  );

  @override
  Future<void> deleteCoursEcole(String id) async {
    await _call('DELETE', '/cours-ecole/$id');
  }

  @override
  Future<List<LeconEcole>> getLeconsEcole({required String coursId}) async =>
      _items(
        await _call('GET', '/lecons-ecole', query: _q({'cours_id': coursId})),
        LeconEcole.fromJson,
      );

  @override
  Future<LeconEcole> createLeconEcole({
    required String coursId,
    required int ordre,
    required String titre,
    String? contenu,
    String? referenceBiblique,
  }) async => LeconEcole.fromJson(
    await _call(
      'POST',
      '/lecons-ecole',
      body: {
        'cours_id': coursId,
        'ordre': ordre,
        'titre': titre,
        if (contenu != null) 'contenu': contenu,
        if (referenceBiblique != null) 'reference_biblique': referenceBiblique,
      },
    ),
  );

  @override
  Future<LeconEcole> updateLeconEcole(
    String id, {
    int? ordre,
    String? titre,
    String? contenu,
    String? referenceBiblique,
  }) async => LeconEcole.fromJson(
    await _call(
      'PATCH',
      '/lecons-ecole/$id',
      body: {
        if (ordre != null) 'ordre': ordre,
        if (titre != null) 'titre': titre,
        if (contenu != null) 'contenu': contenu,
        if (referenceBiblique != null) 'reference_biblique': referenceBiblique,
      },
    ),
  );

  @override
  Future<void> deleteLeconEcole(String id) async {
    await _call('DELETE', '/lecons-ecole/$id');
  }

  @override
  Future<List<InscriptionEcole>> getInscriptionsEcole({
    String? coursId,
    String? memberId,
  }) async => _items(
    await _call(
      'GET',
      '/inscriptions-ecole',
      query: _q({'cours_id': coursId, 'member_id': memberId}),
    ),
    InscriptionEcole.fromJson,
  );

  @override
  Future<InscriptionEcole> inscrireEcole({
    required String coursId,
    String? memberId,
  }) async => InscriptionEcole.fromJson(
    await _call(
      'POST',
      '/inscriptions-ecole',
      body: {'cours_id': coursId, if (memberId != null) 'member_id': memberId},
    ),
  );

  @override
  Future<InscriptionEcole> updateInscriptionEcole({
    required String id,
    required String statut,
  }) async => InscriptionEcole.fromJson(
    await _call('PATCH', '/inscriptions-ecole/$id', body: {'statut': statut}),
  );

  @override
  Future<void> deleteInscriptionEcole(String id) async {
    await _call('DELETE', '/inscriptions-ecole/$id');
  }

  @override
  Future<ProgressionCours> getProgressionEcole(String inscriptionId) async =>
      ProgressionCours.fromJson(
        await _call('GET', '/inscriptions-ecole/$inscriptionId/progression'),
      );

  @override
  Future<void> terminerLeconEcole({
    required String inscriptionId,
    required String leconId,
  }) async {
    await _call(
      'POST',
      '/inscriptions-ecole/$inscriptionId/terminer',
      body: {'lecon_id': leconId},
    );
  }

  // -- Biens et inventaire (module 10) ---------------------------------------
  @override
  Future<List<Salle>> getSalles() async =>
      _items(await _call('GET', '/salles'), Salle.fromJson);

  @override
  Future<Salle> createSalle({
    required String nom,
    int? capacite,
    String? description,
  }) async => Salle.fromJson(
    await _call(
      'POST',
      '/salles',
      body: {
        'nom': nom,
        if (capacite != null) 'capacite': capacite,
        if (description != null) 'description': description,
      },
    ),
  );

  @override
  Future<void> deleteSalle(String id) async {
    await _call('DELETE', '/salles/$id');
  }

  @override
  Future<List<ReservationSalle>> getReservationsSalles({
    String? salleId,
  }) async => _items(
    await _call(
      'GET',
      '/reservations-salles',
      query: _q({'salle_id': salleId}),
    ),
    ReservationSalle.fromJson,
  );

  @override
  Future<ReservationSalle> createReservationSalle({
    required String salleId,
    required String titre,
    required String debut,
    required String fin,
    String? reservePar,
  }) async => ReservationSalle.fromJson(
    await _call(
      'POST',
      '/reservations-salles',
      body: {
        'salle_id': salleId,
        'titre': titre,
        'debut': debut,
        'fin': fin,
        if (reservePar != null) 'reserve_par': reservePar,
      },
    ),
  );

  @override
  Future<List<Materiel>> getMateriel({String? etat}) async => _items(
    await _call('GET', '/materiel', query: _q({'etat': etat})),
    Materiel.fromJson,
  );

  @override
  Future<Materiel> createMateriel({
    required String nom,
    String? categorie,
    int quantite = 1,
    String etat = 'bon',
    String? responsableMemberId,
  }) async => Materiel.fromJson(
    await _call(
      'POST',
      '/materiel',
      body: {
        'nom': nom,
        if (categorie != null) 'categorie': categorie,
        'quantite': quantite,
        'etat': etat,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
      },
    ),
  );

  @override
  Future<List<MaintenanceMateriel>> getMaintenanceMateriel({
    String? materielId,
  }) async => _items(
    await _call(
      'GET',
      '/maintenance-materiel',
      query: _q({'materiel_id': materielId}),
    ),
    MaintenanceMateriel.fromJson,
  );

  @override
  Future<MaintenanceMateriel> createMaintenanceMateriel({
    required String materielId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
  }) async => MaintenanceMateriel.fromJson(
    await _call(
      'POST',
      '/maintenance-materiel',
      body: {
        'materiel_id': materielId,
        'description': description,
        if (dateMaintenance != null) 'date_maintenance': dateMaintenance,
        if (coutFcfa != null) 'cout_fcfa': coutFcfa,
        if (realisePar != null) 'realise_par': realisePar,
      },
    ),
  );

  // -- Gouvernance, secrétariat, documents, action sociale (T10) ------------
  @override
  Future<List<ReunionConseil>> getReunionsConseil({String? statut}) async =>
      _items(
        await _call('GET', '/reunions-conseil', query: _q({'statut': statut})),
        ReunionConseil.fromJson,
      );

  @override
  Future<ReunionConseil> createReunionConseil({
    required String titre,
    required String dateReunion,
    String? lieu,
    String? ordreDuJour,
    String statut = 'prevue',
  }) async => ReunionConseil.fromJson(
    await _call(
      'POST',
      '/reunions-conseil',
      body: {
        'titre': titre,
        'date_reunion': dateReunion,
        if (lieu != null) 'lieu': lieu,
        if (ordreDuJour != null) 'ordre_du_jour': ordreDuJour,
        'statut': statut,
      },
    ),
  );

  @override
  Future<void> deleteReunionConseil(String id) async {
    await _call('DELETE', '/reunions-conseil/$id');
  }

  @override
  Future<List<Decision>> getDecisions({
    String? statut,
    String? reunionId,
  }) async => _items(
    await _call(
      'GET',
      '/decisions',
      query: _q({'statut': statut, 'reunion_id': reunionId}),
    ),
    Decision.fromJson,
  );

  @override
  Future<Decision> createDecision({
    String? reunionId,
    required String titre,
    String? description,
    String? dateDecision,
    String statut = 'adoptee',
  }) async => Decision.fromJson(
    await _call(
      'POST',
      '/decisions',
      body: {
        if (reunionId != null) 'reunion_id': reunionId,
        'titre': titre,
        if (description != null) 'description': description,
        if (dateDecision != null) 'date_decision': dateDecision,
        'statut': statut,
      },
    ),
  );

  @override
  Future<void> deleteDecision(String id) async {
    await _call('DELETE', '/decisions/$id');
  }

  @override
  Future<List<Mandat>> getMandats({String? statut}) async => _items(
    await _call('GET', '/mandats', query: _q({'statut': statut})),
    Mandat.fromJson,
  );

  @override
  Future<Mandat> createMandat({
    required String memberId,
    required String fonction,
    required String dateDebut,
    String? dateFin,
    String? decisionId,
  }) async => Mandat.fromJson(
    await _call(
      'POST',
      '/mandats',
      body: {
        'member_id': memberId,
        'fonction': fonction,
        'date_debut': dateDebut,
        if (dateFin != null) 'date_fin': dateFin,
        if (decisionId != null) 'decision_id': decisionId,
      },
    ),
  );

  @override
  Future<Mandat> terminerMandat(String id) async => Mandat.fromJson(
    await _call('PATCH', '/mandats/$id', body: {'statut': 'termine'}),
  );

  @override
  Future<void> deleteMandat(String id) async {
    await _call('DELETE', '/mandats/$id');
  }

  @override
  Future<List<ProcesVerbal>> getProcesVerbaux({
    String? statut,
    String? reunionId,
  }) async => _items(
    await _call(
      'GET',
      '/proces-verbaux',
      query: _q({'statut': statut, 'reunion_id': reunionId}),
    ),
    ProcesVerbal.fromJson,
  );

  @override
  Future<ProcesVerbal> createProcesVerbal({
    String? reunionId,
    String? numero,
    required String contenu,
    String? datePv,
    String? signataire,
  }) async => ProcesVerbal.fromJson(
    await _call(
      'POST',
      '/proces-verbaux',
      body: {
        if (reunionId != null) 'reunion_id': reunionId,
        if (numero != null) 'numero': numero,
        'contenu': contenu,
        if (datePv != null) 'date_pv': datePv,
        if (signataire != null) 'signataire': signataire,
      },
    ),
  );

  @override
  Future<Signature> signerProcesVerbal(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  }) async => Signature.fromJson(
    await _call(
      'POST',
      '/proces-verbaux/$id/signer',
      body: _corpsSignature(points, imagePng, nomAffiche),
    ),
  );

  @override
  Future<Uint8List> telechargerProcesVerbalPdf(String id) =>
      _telechargerPdf('/proces-verbaux/$id/pdf', {});

  @override
  Future<void> deleteProcesVerbal(String id) async {
    await _call('DELETE', '/proces-verbaux/$id');
  }

  @override
  Future<List<GouvernanceDocument>> getDocuments({
    String? q,
    String? categorie,
    String? sens,
  }) async => _items(
    await _call(
      'GET',
      '/documents',
      query: _q({'q': q, 'categorie': categorie, 'sens': sens}),
    ),
    GouvernanceDocument.fromJson,
  );

  @override
  Future<GouvernanceDocument> createDocument({
    required String titre,
    String categorie = 'autre',
    String? sens,
    String? reference,
    String? fichierUrl,
    String? description,
    String? dateDocument,
  }) async => GouvernanceDocument.fromJson(
    await _call(
      'POST',
      '/documents',
      body: {
        'titre': titre,
        'categorie': categorie,
        if (sens != null) 'sens': sens,
        if (reference != null) 'reference': reference,
        if (fichierUrl != null) 'fichier_url': fichierUrl,
        if (description != null) 'description': description,
        if (dateDocument != null) 'date_document': dateDocument,
      },
    ),
  );

  @override
  Future<void> deleteDocument(String id) async {
    await _call('DELETE', '/documents/$id');
  }

  @override
  Future<List<Beneficiaire>> getBeneficiaires({String? statut}) async => _items(
    await _call('GET', '/beneficiaires', query: _q({'statut': statut})),
    Beneficiaire.fromJson,
  );

  @override
  Future<Beneficiaire> createBeneficiaire({
    required String nom,
    String? telephone,
    String? adresse,
    String? besoin,
    String? memberId,
  }) async => Beneficiaire.fromJson(
    await _call(
      'POST',
      '/beneficiaires',
      body: {
        'nom': nom,
        if (telephone != null) 'telephone': telephone,
        if (adresse != null) 'adresse': adresse,
        if (besoin != null) 'besoin': besoin,
        if (memberId != null) 'member_id': memberId,
      },
    ),
  );

  @override
  Future<void> deleteBeneficiaire(String id) async {
    await _call('DELETE', '/beneficiaires/$id');
  }

  @override
  Future<List<Aide>> getAides({String? beneficiaireId, String? statut}) async =>
      _items(
        await _call(
          'GET',
          '/aides',
          query: _q({'beneficiaire_id': beneficiaireId, 'statut': statut}),
        ),
        Aide.fromJson,
      );

  @override
  Future<Aide> createAide({
    required String beneficiaireId,
    required String typeAide,
    int? montantFcfa,
    String? dateAide,
    String? description,
  }) async => Aide.fromJson(
    await _call(
      'POST',
      '/aides',
      body: {
        'beneficiaire_id': beneficiaireId,
        'type_aide': typeAide,
        if (montantFcfa != null) 'montant_fcfa': montantFcfa,
        if (dateAide != null) 'date_aide': dateAide,
        if (description != null) 'description': description,
      },
    ),
  );

  @override
  Future<Aide> marquerAideVersee(String id) async => Aide.fromJson(
    await _call('PATCH', '/aides/$id', body: {'statut': 'versee'}),
  );

  @override
  Future<void> deleteAide(String id) async {
    await _call('DELETE', '/aides/$id');
  }

  // -- Patrimoine (T10, avec les biens) ---------------------------------------
  @override
  Future<List<BienPatrimoine>> getBiensPatrimoine({String? categorie}) async =>
      _items(
        await _call(
          'GET',
          '/biens-patrimoine',
          query: _q({'categorie': categorie}),
        ),
        BienPatrimoine.fromJson,
      );

  @override
  Future<List<Equipement>> getEquipements({
    String? etat,
    String? departement,
  }) async => _items(
    await _call(
      'GET',
      '/equipements',
      query: _q({'etat': etat, 'departement': departement}),
    ),
    Equipement.fromJson,
  );

  @override
  Future<Equipement> createEquipement({
    required String nom,
    required String departement,
    String? partie,
    int quantite = 1,
  }) async => Equipement.fromJson(
    await _call(
      'POST',
      '/equipements',
      body: {
        'nom': nom,
        'departement': departement,
        if (partie != null) 'partie': partie,
        'quantite': quantite,
      },
    ),
  );

  @override
  Future<void> setEquipementEtat(String id, String etat) async {
    await _call('PATCH', '/equipements/$id', body: {'etat': etat});
  }

  @override
  Future<BienPatrimoine> createBienPatrimoine({
    required String nom,
    required String categorie,
    int? valeurFcfa,
    String? assurance,
    String? photoUrl,
    String? codeInventaire,
  }) async => BienPatrimoine.fromJson(
    await _call(
      'POST',
      '/biens-patrimoine',
      body: {
        'nom': nom,
        'categorie': categorie,
        if (valeurFcfa != null) 'valeur_fcfa': valeurFcfa,
        if (assurance != null) 'assurance': assurance,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (codeInventaire != null) 'code_inventaire': codeInventaire,
      },
    ),
  );

  @override
  Future<void> deleteBienPatrimoine(String id) async {
    await _call('DELETE', '/biens-patrimoine/$id');
  }

  @override
  Future<List<MaintenancePatrimoine>> getMaintenancePatrimoine({
    String? bienId,
  }) async => _items(
    await _call(
      'GET',
      '/maintenance-patrimoine',
      query: _q({'bien_id': bienId}),
    ),
    MaintenancePatrimoine.fromJson,
  );

  @override
  Future<MaintenancePatrimoine> createMaintenancePatrimoine({
    required String bienId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
    String? depenseId,
  }) async => MaintenancePatrimoine.fromJson(
    await _call(
      'POST',
      '/maintenance-patrimoine',
      body: {
        'bien_id': bienId,
        'description': description,
        if (dateMaintenance != null) 'date_maintenance': dateMaintenance,
        if (coutFcfa != null) 'cout_fcfa': coutFcfa,
        if (realisePar != null) 'realise_par': realisePar,
        if (depenseId != null) 'depense_id': depenseId,
      },
    ),
  );

  // -- Statistiques et export (module 11) ------------------------------------
  @override
  Future<StatsGlobales> getStatsGlobales() async =>
      StatsGlobales.fromJson(await _call('GET', '/stats/globales'));

  @override
  Future<String> exportCsv(String type) async {
    // Le CSV est du texte brut : on n'utilise pas _call (qui attend du JSON).
    final uri = Uri.parse(
      '$baseUrl/stats/export',
    ).replace(queryParameters: {'type': type});
    http.Response res;
    try {
      res = await http
          .get(uri, headers: _headers(withBody: false))
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ApiException(
        'Le serveur ne répond pas. Vérifiez l’URL de l’API dans Réglages.',
        null,
        'hors_ligne',
      );
    } on SocketException {
      throw const ApiException(
        'Impossible de joindre le serveur. Vérifiez l’URL de l’API dans Réglages.',
        null,
        'hors_ligne',
      );
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return res.body;
    String message = 'Erreur ${res.statusCode}.';
    try {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      message = (data['message'] as String?) ?? message;
    } catch (_) {
      // Corps non JSON : on garde le message générique.
    }
    throw ApiException(message, res.statusCode);
  }

  // -- Exports PDF (tranche C) ------------------------------------------------
  /// Téléchargement d'un PDF brut (octets) : même mécanisme que
  /// telechargerAttestationPdf (GET + jeton Bearer, ApiException sinon).
  Future<Uint8List> _telechargerPdf(
    String path,
    Map<String, String> query,
  ) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query.isEmpty ? null : query);
    http.Response res;
    try {
      res = await http
          .get(uri, headers: _headers(withBody: false))
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ApiException('Le serveur ne répond pas.');
    } on SocketException {
      throw const ApiException('Impossible de joindre le serveur.');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return Uint8List.fromList(res.bodyBytes);
    }
    String message = 'Erreur ${res.statusCode}.';
    try {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      message = (data['message'] as String?) ?? message;
    } catch (_) {
      // Corps non JSON : on garde le message générique.
    }
    throw ApiException(message, res.statusCode);
  }

  @override
  Future<Uint8List> exporterFinancesDetailPdf({String? from, String? to}) =>
      _telechargerPdf('/exports/finances/detail', _q({'from': from, 'to': to}));

  @override
  Future<Uint8List> exporterFinancesResumePdf({
    String? from,
    String? to,
    int? annee,
  }) => _telechargerPdf(
    '/exports/finances/resume',
    _q({'from': from, 'to': to, 'annee': annee}),
  );

  @override
  Future<Uint8List> exporterCultesPdf({String? from, String? to}) =>
      _telechargerPdf('/exports/cultes', _q({'from': from, 'to': to}));

  @override
  Future<Uint8List> exporterRapportConsolidePdf() =>
      _telechargerPdf('/exports/rapports/consolide', {});

  // -- Plan comptable des dépenses (tranche dépenses prévisibles) ------------
  @override
  Future<List<CategorieDepense>> getCategoriesDepenses() async => _items(
    await _call('GET', '/categories-depenses'),
    CategorieDepense.fromJson,
  );

  @override
  Future<PosteBudgetaire> creerPostePlanComptable({
    required String nom,
    required String categorie,
    String? description,
    String? categorieId,
    bool estRecurrente = false,
  }) async => PosteBudgetaire.fromJson(
    await _call(
      'POST',
      '/plan-comptable/postes',
      body: {
        'nom': nom,
        'categorie': categorie,
        if (description != null) 'description': description,
        if (categorieId != null) 'categorie_id': categorieId,
        'est_recurrente': estRecurrente,
      },
    ),
  );

  @override
  Future<PosteBudgetaire> modifierPostePlanComptable({
    required String id,
    String? categorieId,
    required bool estRecurrente,
  }) async => PosteBudgetaire.fromJson(
    await _call(
      'PATCH',
      '/plan-comptable/postes/$id',
      body: {'categorie_id': categorieId, 'est_recurrente': estRecurrente},
    ),
  );

  @override
  Future<List<BudgetMensuel>> getBudgetsMensuels({
    int? annee,
    int? mois,
    String? posteId,
  }) async => _items(
    await _call(
      'GET',
      '/budgets-mensuels',
      query: _q({'annee': annee, 'mois': mois, 'poste_id': posteId}),
    ),
    BudgetMensuel.fromJson,
  );

  @override
  Future<BudgetMensuel> creerBudgetMensuel({
    required String posteId,
    required int annee,
    required int mois,
    required int montantPrevu,
  }) async => BudgetMensuel.fromJson(
    await _call(
      'POST',
      '/budgets-mensuels',
      body: {
        'poste_id': posteId,
        'annee': annee,
        'mois': mois,
        'montant_prevu': montantPrevu,
      },
    ),
  );

  @override
  Future<void> supprimerBudgetMensuel(String id) async {
    await _call('DELETE', '/budgets-mensuels/$id');
  }

  @override
  Future<Depense> creerDepenseComplete({
    String? posteId,
    required int montantFcfa,
    required String motif,
    String? justificatifRef,
    String? dateDepense,
    String? departementId,
    String? modePaiement,
    String? fournisseurBeneficiaire,
    String? responsableDepense,
    String? responsableAutorisation,
    String? devise,
  }) async => Depense.fromJson(
    await _call(
      'POST',
      '/plan-comptable/depenses',
      body: {
        if (posteId != null) 'poste_id': posteId,
        'montant_fcfa': montantFcfa,
        'motif': motif,
        if (justificatifRef != null) 'justificatif_ref': justificatifRef,
        if (dateDepense != null) 'date_depense': dateDepense,
        if (departementId != null) 'departement_id': departementId,
        if (modePaiement != null) 'mode_paiement': modePaiement,
        if (fournisseurBeneficiaire != null)
          'fournisseur_beneficiaire': fournisseurBeneficiaire,
        if (responsableDepense != null)
          'responsable_depense': responsableDepense,
        if (responsableAutorisation != null)
          'responsable_autorisation': responsableAutorisation,
        if (devise != null) 'devise': devise,
      },
    ),
  );

  @override
  Future<SuiviMensuel> getSuiviMensuel({
    required int annee,
    required int mois,
  }) async => SuiviMensuel.fromJson(
    await _call(
      'GET',
      '/plan-comptable/suivi-mensuel',
      query: _q({'annee': annee, 'mois': mois}),
    ),
  );

  // -- Budgets par département (tranche T7) ----------------------------------
  @override
  Future<List<BudgetDepartement>> getBudgetsDepartements({
    int? annee,
    int? mois,
    String? departementId,
  }) async =>
      (await _getListe(
        '/budgets-departements',
        _q({'annee': annee, 'mois': mois, 'departement_id': departementId}),
      )).map(BudgetDepartement.fromJson).toList();

  @override
  Future<BudgetDepartement> creerBudgetDepartement({
    required String departementId,
    required int annee,
    required int mois,
    required int montantPrevu,
  }) async => BudgetDepartement.fromJson(
    await _call(
      'POST',
      '/budgets-departements',
      body: {
        'departement_id': departementId,
        'annee': annee,
        'mois': mois,
        'montant_prevu': montantPrevu,
      },
    ),
  );

  @override
  Future<void> supprimerBudgetDepartement(String id) async {
    await _call('DELETE', '/budgets-departements/$id');
  }

  @override
  Future<SuiviDepartements> getSuiviDepartements({
    required int annee,
    required int mois,
  }) async => SuiviDepartements.fromJson(
    await _call(
      'GET',
      '/plan-comptable/suivi-departements',
      query: _q({'annee': annee, 'mois': mois}),
    ),
  );

  @override
  Future<RapportPlanComptable> getRapportPlanComptable({
    required int annee,
    int? mois,
  }) async => RapportPlanComptable.fromJson(
    await _call(
      'GET',
      '/plan-comptable/rapport',
      query: _q({'annee': annee, 'mois': mois}),
    ),
  );

  @override
  Future<Uint8List> exporterRapportPlanComptablePdf({
    required int annee,
    int? mois,
  }) => _telechargerPdf(
    '/plan-comptable/rapport/pdf',
    _q({'annee': annee, 'mois': mois}),
  );

  @override
  Future<Uint8List> exporterSycebnlPdf({required String etat, int? annee}) =>
      _telechargerPdf('/exports/sycebnl', _q({'etat': etat, 'annee': annee}));

  @override
  Future<EtatsSycebnl> getDonneesSycebnl({required int annee}) async {
    final data = await _call(
      'GET',
      '/exports/sycebnl/donnees',
      query: _q({'annee': annee}),
    );
    return EtatsSycebnl.depuisDonnees(
      annee: (data['annee'] as num?)?.toInt() ?? annee,
      produits: (data['produits'] as num?)?.toInt() ?? 0,
      charges: (data['charges'] as num?)?.toInt() ?? 0,
      ouverture: (data['ouverture'] as num?)?.toInt() ?? 0,
      actifImmobilise: (data['actifImmobilise'] as num?)?.toInt() ?? 0,
      actifCirculant: (data['actifCirculant'] as num?)?.toInt() ?? 0,
      dettes: (data['dettes'] as num?)?.toInt() ?? 0,
      fluxInvestissement: (data['fluxInvestissement'] as num?)?.toInt() ?? 0,
      fluxFinancement: (data['fluxFinancement'] as num?)?.toInt() ?? 0,
      notesRedigees: (data['notesRedigees'] as num?)?.toInt() ?? 0,
    );
  }

  // -- Administration : paramètres, rôles, audit (module 12) -----------------
  @override
  Future<Map<String, dynamic>> getSante() async => _callReprise(
    'GET',
    '/sante',
    delais: const [
      Duration(seconds: 20),
      Duration(seconds: 20),
      Duration(seconds: 20),
    ],
  );

  @override
  Future<EgliseParametres> getParametres() async =>
      EgliseParametres.fromJson(await _call('GET', '/parametres'));

  @override
  Future<EgliseParametres> saveParametres({
    String? adresse,
    String? ville,
    String? telephone,
    String? email,
    String? logoUrl,
    String? waveNumero,
    String? orangeNumero,
    String? mtnNumero,
    String? devise,
    String? fuseauHoraire,
    String? signataireNominations,
    String? signataireProcesVerbaux,
    int? montantDimeSuggere,
    bool effacerDimeSuggere = false,
    bool? transparenceVisibleMembres,
    int? seuilInactiviteSemaines,
    int? seuilBaisseContributionsPct,
    String? canalVersion,
  }) async => EgliseParametres.fromJson(
    await _call(
      'PATCH',
      '/parametres',
      body: {
        if (adresse != null) 'adresse': adresse,
        if (ville != null) 'ville': ville,
        if (telephone != null) 'telephone': telephone,
        if (email != null) 'email': email,
        if (logoUrl != null) 'logo_url': logoUrl,
        if (waveNumero != null) 'wave_numero': waveNumero,
        if (orangeNumero != null) 'orange_numero': orangeNumero,
        if (mtnNumero != null) 'mtn_numero': mtnNumero,
        if (devise != null) 'devise': devise,
        if (fuseauHoraire != null) 'fuseau_horaire': fuseauHoraire,
        if (signataireNominations != null)
          'signataire_nominations': signataireNominations,
        if (signataireProcesVerbaux != null)
          'signataire_proces_verbaux': signataireProcesVerbaux,
        if (montantDimeSuggere != null)
          'montant_dime_suggere': montantDimeSuggere,
        if (effacerDimeSuggere) 'montant_dime_suggere': null,
        if (transparenceVisibleMembres != null)
          'transparence_visible_membres': transparenceVisibleMembres,
        if (seuilInactiviteSemaines != null)
          'seuil_inactivite_semaines': seuilInactiviteSemaines,
        if (seuilBaisseContributionsPct != null)
          'seuil_baisse_contributions_pct': seuilBaisseContributionsPct,
        if (canalVersion != null) 'canal_version': canalVersion,
      },
    ),
  );

  @override
  Future<IdentiteInstitutionnelle> getIdentite() async =>
      IdentiteInstitutionnelle.fromJson(await _call('GET', '/identite'));

  @override
  Future<IdentiteInstitutionnelle> patchIdentite(
    Map<String, dynamic> champs,
  ) async => IdentiteInstitutionnelle.fromJson(
    await _call('PATCH', '/identite', body: champs),
  );

  @override
  Future<List<RoleEglise>> getRoles() async {
    final data = await _call('GET', '/parametres/roles');
    return (data['roles'] as List<dynamic>)
        .map((e) => RoleEglise.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<RoleEglise> setRole(String userId, String role) async {
    // PATCH ne renvoie que { user_id, role } : on relit la liste des rôles.
    await _call('PATCH', '/parametres/roles/$userId', body: {'role': role});
    final roles = await getRoles();
    final trouve = roles.where((r) => r.userId == userId).firstOrNull;
    return trouve ?? RoleEglise(userId: userId, role: role);
  }

  @override
  Future<List<AuditEntree>> getAudit({String? action, String? userId}) async {
    final data = await _call(
      'GET',
      '/audit',
      query: _q({'action': action, 'user_id': userId}),
    );
    return (data['items'] as List<dynamic>)
        .map((e) => AuditEntree.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // -- Lot 8, correction des erreurs par l'église -------------------------
  @override
  Future<void> corrigerEntite(
    String entite,
    String id, {
    required String motif,
    required Map<String, dynamic> champs,
  }) async {
    await _call(
      'POST',
      '/corrections/$entite/$id/corriger',
      body: {'motif': motif, 'champs': champs},
    );
  }

  @override
  Future<void> supprimerEntiteCorrigeable(
    String entite,
    String id, {
    required String motif,
  }) async {
    await _call(
      'POST',
      '/corrections/$entite/$id/supprimer',
      body: {'motif': motif, 'confirmation': true},
    );
  }

  @override
  Future<List<HistoriqueCorrection>> getHistoriqueCorrection(
    String entite,
    String id,
  ) async {
    final data = await _call('GET', '/corrections/$entite/$id/historique');
    return (data['items'] as List<dynamic>? ?? [])
        .map((e) => HistoriqueCorrection.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // -- Présentation et identité de l'église (module 13) ----------------------
  @override
  Future<ProfilEglise> getPresentation(String code) async =>
      ProfilEglise.fromJson(await _call('GET', '/eglises/$code/presentation'));

  @override
  Future<String> regenererCode({required String type}) async {
    final data = await _call(
      'POST',
      '/eglises/moi/codes/regenerer',
      body: {'type': type},
    );
    return data['nouveau_code'] as String;
  }

  @override
  Future<Church> updateProfil({
    required String churchId,
    String? name,
    String? description,
    List<HoraireCulte>? horaires,
    String? couleurPrincipale,
    String? devise,
    String? fuseauHoraire,
    String? address,
    String? phone,
    String? email,
    String? city,
    String? nomTemple,
    String? templeReduit,
    String? abreviation,
    String? commune,
    String? paysIso,
    String? country,
    bool? prefereTempleReduit,
    String? modeleFinancier,
  }) async => Church.fromJson(
    await _call(
      'PATCH',
      '/eglises/$churchId/profil',
      body: {
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (horaires != null)
          'horaires_cultes': horaires.map((h) => h.toJson()).toList(),
        if (couleurPrincipale != null) 'couleur_principale': couleurPrincipale,
        if (devise != null) 'devise': devise,
        if (fuseauHoraire != null) 'fuseau_horaire': fuseauHoraire,
        if (address != null) 'address': address,
        if (phone != null) 'phone': phone,
        if (email != null) 'email': email,
        if (city != null) 'city': city,
        if (nomTemple != null) 'nom_temple': nomTemple,
        if (templeReduit != null) 'temple_reduit': templeReduit,
        if (abreviation != null) 'abreviation': abreviation,
        if (commune != null) 'commune': commune,
        if (paysIso != null) 'pays': paysIso,
        if (country != null) 'country': country,
        if (prefereTempleReduit != null)
          'prefere_temple_reduit': prefereTempleReduit,
        if (modeleFinancier != null) 'modele_financier': modeleFinancier,
      },
    ),
  );

  @override
  Future<Church> changerPaysFacturation({
    required String churchId,
    required String paysFacturationIso,
    required DateTime dateEffet,
  }) async {
    final jour =
        '${dateEffet.year.toString().padLeft(4, '0')}-'
        '${dateEffet.month.toString().padLeft(2, '0')}-'
        '${dateEffet.day.toString().padLeft(2, '0')}';
    final data = await _call(
      'PATCH',
      '/identite/pays-facturation',
      body: {
        'pays_facturation_iso': paysFacturationIso,
        'date_effet': jour,
        'confirmation': true,
      },
    );
    // Réponse identité serveur, eglise_id devient id.
    return Church.fromJson({...data, 'id': data['eglise_id'] ?? churchId});
  }

  @override
  Future<String> uploadLogo({
    required String churchId,
    required String base64,
    String? filename,
  }) async {
    final data = await _call(
      'POST',
      '/eglises/$churchId/logo',
      body: {
        'image_base64': base64,
        if (filename != null) 'filename': filename,
      },
    );
    return data['logo_url'] as String;
  }

  @override
  Future<void> switchChurch(String churchId) async {
    final data = await _call(
      'POST',
      '/auth/eglise-active',
      body: {
        'church_id': churchId,
        'channel': _channel,
        if (_refreshToken != null) 'refresh_token': _refreshToken,
      },
    );
    _token = data['token'] as String?;
    final rotated = data['refresh_token'] as String?;
    if (rotated != null) {
      _refreshToken = rotated;
      onTokensRefreshed?.call(_token!, rotated);
    }
  }

  @override
  Future<MesEglisesPage> listerMesEglises({
    String? recherche,
    int page = 1,
    int limite = 50,
  }) async => MesEglisesPage.fromJson(
    await _call(
      'GET',
      '/moi/eglises',
      query: {
        if (recherche != null && recherche.trim().isNotEmpty)
          'recherche': recherche.trim(),
        'page': '$page',
        'limite': '$limite',
      },
    ),
  );

  // -- Paiements par pays et clés API (module 14) ---------------------------
  @override
  Future<List<FournisseurPaiement>> getFournisseursPaiement({
    String? pays,
  }) async => _items(
    await _call('GET', '/paiements/fournisseurs', query: _q({'pays': pays})),
    FournisseurPaiement.fromJson,
  );

  @override
  Future<List<EglisePaiement>> getMesPaiements(String churchId) async => _items(
    await _call('GET', '/eglises/$churchId/paiements'),
    EglisePaiement.fromJson,
  );

  @override
  Future<EglisePaiement> configurerPaiement({
    required String churchId,
    required String fournisseurCode,
    required String pays,
    String? libelle,
    bool? actif,
    required List<Map<String, String>> secrets,
  }) async => EglisePaiement.fromJson(
    await _call(
      'POST',
      '/eglises/$churchId/paiements',
      body: {
        'fournisseur_code': fournisseurCode,
        'pays': pays,
        if (libelle != null) 'libelle': libelle,
        if (actif != null) 'actif': actif,
        'secrets':
            secrets
                .map(
                  (s) => {'nom_champ': s['nom_champ'], 'valeur': s['valeur']},
                )
                .toList(),
      },
    ),
  );

  @override
  Future<void> supprimerPaiement({
    required String churchId,
    required String fournisseurCode,
  }) async {
    await _call('DELETE', '/eglises/$churchId/paiements/$fournisseurCode');
  }

  @override
  Future<({bool ok, String message})> testerPaiement({
    required String churchId,
    required String fournisseurCode,
  }) async {
    final data = await _call(
      'POST',
      '/eglises/$churchId/paiements/$fournisseurCode/tester',
    );
    return (
      ok: data['ok'] as bool? ?? false,
      message: data['message'] as String? ?? 'Test terminé.',
    );
  }

  @override
  Future<Map<String, dynamic>> executerPaiement({
    required String fournisseurCode,
    required String type,
    required int montant,
    String devise = 'XOF',
    String? memberId,
    required String successUrl,
    required String errorUrl,
    String? note,
  }) async => await _call(
    'POST',
    '/paiements/executer',
    body: {
      'fournisseur_code': fournisseurCode,
      'type': type,
      'montant': montant,
      'devise': devise,
      if (memberId != null) 'member_id': memberId,
      'success_url': successUrl,
      'error_url': errorUrl,
      if (note != null) 'note': note,
    },
  );

  // -- Rapports et annonces --------------------------------------------------
  @override
  Future<RapportConsolide> getRapport() async =>
      RapportConsolide.fromJson(await _call('GET', '/rapports/consolide'));

  @override
  Future<RapportDetailConsolide> getRapportDetail({
    required String periode,
    String? mois,
  }) async => RapportDetailConsolide.fromJson(
    await _call(
      'GET',
      '/rapports/consolide/detail',
      query: {'periode': periode, if (mois != null) 'mois': mois},
    ),
  );

  @override
  Future<ChiffresPlateforme> getPlateforme({
    DateTime? debut,
    DateTime? fin,
  }) async {
    String jour(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final data = await _call(
      'GET',
      '/plateforme/chiffres',
      query: {
        if (debut != null) 'debut': jour(debut),
        if (fin != null) 'fin': jour(fin),
      },
    );
    return ChiffresPlateforme.fromJson(
      data['chiffres'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<AccesPlateforme>> listerAccesPlateforme() async {
    final data = await _call('GET', '/plateforme/acces');
    return (data['acces'] as List<dynamic>)
        .map((e) => AccesPlateforme.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AccesPlateformeCree> creerAccesPlateforme({
    required String email,
    String? nom,
    required List<String> droits,
  }) async {
    final data = await _call(
      'POST',
      '/plateforme/acces',
      body: {
        'email': email,
        if (nom != null) 'full_name': nom,
        'droits': droits,
      },
    );
    return AccesPlateformeCree.fromJson(data);
  }

  @override
  Future<void> revoquerAccesPlateforme(String userId) async {
    await _call('DELETE', '/plateforme/acces/$userId');
  }

  @override
  Future<ReglagesPlateforme> getReglagesPlateforme() async {
    final data = await _call('GET', '/plateforme/reglages');
    return ReglagesPlateforme.fromJson({
      ...Map<String, dynamic>.from(data['reglages'] as Map),
      'plans': data['plans'],
      'packs_prix': data['packs_prix'],
    });
  }

  @override
  Future<ReglagesPlateforme> enregistrerReglagesPlateforme(
    ReglagesPlateforme reglages,
  ) async {
    final data = await _call(
      'PUT',
      '/plateforme/reglages',
      body: reglages.toJson(),
    );
    return ReglagesPlateforme.fromJson({
      ...Map<String, dynamic>.from(data['reglages'] as Map),
      'plans': data['plans'],
      'packs_prix': data['packs_prix'],
    });
  }

  @override
  Future<List<Announcement>> getAnnonces() async {
    final data = await _call('GET', '/annonces');
    return (data['annonces'] as List<dynamic>)
        .map((e) => Announcement.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Announcement> createAnnonce({
    required String title,
    required String body,
    required bool broadcast,
  }) async {
    final data = await _call(
      'POST',
      '/annonces',
      body: {'title': title, 'body': body, 'broadcast': broadcast},
    );
    return Announcement.fromJson(data);
  }

  @override
  Future<void> deleteAnnonce(String id) async {
    await _call('DELETE', '/annonces/$id');
  }

  // -- Confiance (T11) -------------------------------------------------------
  @override
  Future<bool> getEtat2fa() async {
    final data = await _call('GET', '/2fa/etat');
    return data['actif'] as bool? ?? false;
  }

  @override
  Future<Demarrage2fa> demarrer2fa() async =>
      Demarrage2fa.fromJson(await _call('POST', '/2fa/demarrer'));

  @override
  Future<void> verifier2fa(String code) async {
    await _call('POST', '/2fa/verifier', body: {'code': code});
  }

  @override
  Future<void> desactiver2fa(String code) async {
    await _call('POST', '/2fa/desactiver', body: {'code': code});
  }

  @override
  Future<VerificationAudit> verifierAudit() async =>
      VerificationAudit.fromJson(await _call('GET', '/audit/verifier-chaine'));

  @override
  Future<List<ConsultationSensible>> getConsultations() async => _items(
    await _call('GET', '/audit/consultations'),
    ConsultationSensible.fromJson,
  );

  @override
  Future<Sauvegarde> creerSauvegarde() async =>
      Sauvegarde.fromJson(await _call('POST', '/sauvegardes'));

  @override
  Future<List<Sauvegarde>> getSauvegardes() async =>
      _items(await _call('GET', '/sauvegardes'), Sauvegarde.fromJson);

  @override
  Future<void> restaurerSauvegarde(String id) async {
    await _call(
      'POST',
      '/sauvegardes/restaurer',
      body: {'sauvegarde_id': id, 'confirmation': 'RESTAURER'},
    );
  }

  @override
  Future<Uint8List> exporterSauvegarde(String id) =>
      _getBytes('/sauvegardes/$id/exporter');

  @override
  Future<void> importerSauvegarde(Map<String, dynamic> enveloppe) async {
    await _call(
      'POST',
      '/sauvegardes/importer',
      body: {'enveloppe': enveloppe, 'confirmation': 'RESTAURER'},
    );
  }

  @override
  Future<DriveStatut> getStatutDrive() async =>
      DriveStatut.fromJson(await _call('GET', '/drive/statut'));

  @override
  Future<String> getUrlAutorisationDrive() async {
    final data = await _call('GET', '/drive/oauth/authorize');
    final url = data['authorize_url'] as String?;
    if (url == null || url.isEmpty) {
      throw const ApiException(
        'Le serveur n’a pas renvoyé d’URL d’autorisation.',
      );
    }
    return url;
  }

  @override
  Future<void> envoyerSauvegardeSurDrive(String id) async {
    await _call('POST', '/drive/sauvegardes/$id/envoyer');
  }

  @override
  Future<void> deconnecterDrive() async {
    await _call('DELETE', '/drive/connexion');
  }

  @override
  Future<DriveStatut> patchPreferencesDrive({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  }) async => DriveStatut.fromJson(
    await _call(
      'PATCH',
      '/drive/preferences',
      body: {
        if (sauvegardeFrequence != null)
          'sauvegarde_frequence': sauvegardeFrequence,
        if (sauvegardeHeure != null) 'sauvegarde_heure': sauvegardeHeure,
      },
    ),
  );

  @override
  Future<void> sauvegarderMaintenantDrive() async {
    await _call('POST', '/drive/sauvegarder-maintenant');
  }

  @override
  Future<List<DriveFichier>> getFichiersDrive() async =>
      _items(await _call('GET', '/drive/fichiers'), DriveFichier.fromJson);

  @override
  Future<void> restaurerDepuisDrive(String fichierId) async {
    await _call(
      'POST',
      '/drive/restaurer',
      body: {'fichier_id': fichierId, 'confirmation': 'RESTAURER'},
    );
  }

  @override
  Future<DriveStatut> getStatutDrivePersonnel() async =>
      DriveStatut.fromJson(await _call('GET', '/drive/personnel/statut'));

  @override
  Future<String> getUrlAutorisationDrivePersonnel() async {
    final data = await _call('GET', '/drive/personnel/oauth/authorize');
    final url = data['authorize_url'] as String?;
    if (url == null || url.isEmpty) {
      throw const ApiException(
        'Le serveur n’a pas renvoyé d’URL d’autorisation.',
      );
    }
    return url;
  }

  @override
  Future<DriveStatut> patchPreferencesDrivePersonnel({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  }) async => DriveStatut.fromJson(
    await _call(
      'PATCH',
      '/drive/personnel/preferences',
      body: {
        if (sauvegardeFrequence != null)
          'sauvegarde_frequence': sauvegardeFrequence,
        if (sauvegardeHeure != null) 'sauvegarde_heure': sauvegardeHeure,
      },
    ),
  );

  @override
  Future<void> sauvegarderDrivePersonnel(Map<String, dynamic> contenu) async {
    await _call('POST', '/drive/personnel/sauvegarder', body: contenu);
  }

  @override
  Future<List<DriveFichier>> getFichiersDrivePersonnel() async => _items(
    await _call('GET', '/drive/personnel/fichiers'),
    DriveFichier.fromJson,
  );

  @override
  Future<Map<String, dynamic>> restaurerDrivePersonnel(
    String fichierId,
  ) async => _call(
    'POST',
    '/drive/personnel/restaurer',
    body: {'fichier_id': fichierId, 'confirmation': 'RESTAURER'},
  );

  @override
  Future<void> deconnecterDrivePersonnel() async {
    await _call('DELETE', '/drive/personnel/connexion');
  }

  @override
  Future<ParametresConfiance> getParametresConfiance() async =>
      ParametresConfiance.fromJson(await _call('GET', '/confiance/parametres'));

  @override
  Future<ParametresConfiance> patchParametresConfiance({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
    bool? notificationsActives,
    String? notificationFournisseur,
    String? notificationCle,
    int? notificationPlafondMensuel,
  }) async => ParametresConfiance.fromJson(
    await _call(
      'PATCH',
      '/confiance/parametres',
      body: {
        if (sauvegardeFrequence != null)
          'sauvegarde_frequence': sauvegardeFrequence,
        if (sauvegardeHeure != null) 'sauvegarde_heure': sauvegardeHeure,
        if (notificationsActives != null)
          'notifications_actives': notificationsActives,
        if (notificationFournisseur != null)
          'notification_fournisseur': notificationFournisseur,
        if (notificationCle != null) 'notification_cle': notificationCle,
        if (notificationPlafondMensuel != null)
          'notification_plafond_mensuel': notificationPlafondMensuel,
      },
    ),
  );

  @override
  Future<List<NotificationConfiance>> getNotifications({
    String? statut,
    String? canal,
  }) async => _items(
    await _call(
      'GET',
      '/notifications',
      query: _q({'statut': statut, 'canal': canal}),
    ),
    NotificationConfiance.fromJson,
  );

  @override
  Future<NotificationConfiance> createNotification({
    required String canal,
    required String titre,
    required String message,
    String? userId,
  }) async => NotificationConfiance.fromJson(
    await _call(
      'POST',
      '/notifications',
      body: {
        'canal': canal,
        'titre': titre,
        'message': message,
        if (userId != null) 'user_id': userId,
      },
    ),
  );

  @override
  Future<NotificationConfiance> envoyerNotification(String id) async =>
      NotificationConfiance.fromJson(
        await _call('POST', '/notifications/$id/envoyer'),
      );

  @override
  Future<ActionHorsLigne> soumettreActionHorsLigne({
    required String typeAction,
    required Map<String, dynamic> charge,
    required String cleClient,
  }) async => ActionHorsLigne.fromJson(
    await _call(
      'POST',
      '/file-hors-ligne',
      body: {
        'type_action': typeAction,
        'charge': charge,
        'cle_client': cleClient,
      },
    ),
  );

  @override
  Future<List<ActionHorsLigne>> getActionsHorsLigne({String? statut}) async =>
      _items(
        await _call('GET', '/file-hors-ligne', query: _q({'statut': statut})),
        ActionHorsLigne.fromJson,
      );

  @override
  Future<RejeuFile> rejouerFileHorsLigne() async =>
      RejeuFile.fromJson(await _call('POST', '/file-hors-ligne/rejouer-tout'));

  @override
  Future<ActionHorsLigne> rejouerActionHorsLigne(String id) async =>
      ActionHorsLigne.fromJson(
        await _call('POST', '/file-hors-ligne/$id/rejouer'),
      );

  // -- US4 à US17 restantes (T12) --------------------------------------------
  @override
  Future<List<Promesse>> getPromesses({String? memberId}) async {
    final data = await _call(
      'GET',
      '/promesses',
      query: {
        if (memberId != null && memberId.isNotEmpty) 'member_id': memberId,
      },
    );
    return (data['items'] as List<dynamic>)
        .map((e) => Promesse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Promesse> getPromesse(String id) async =>
      Promesse.fromJson(await _call('GET', '/promesses/$id'));

  @override
  Future<Promesse> createPromesse({
    required String memberId,
    required int montantTotalFcfa,
    String? dateDebut,
    int nbVersements = 1,
  }) async => Promesse.fromJson(
    await _call(
      'POST',
      '/promesses',
      body: {
        'member_id': memberId,
        'montant_total_fcfa': montantTotalFcfa,
        if (dateDebut != null) 'date_debut': dateDebut,
        'nb_versements': nbVersements,
      },
    ),
  );

  @override
  Future<Promesse> annulerPromesse(String id) async => Promesse.fromJson(
    await _call('PATCH', '/promesses/$id', body: {'statut': 'annulee'}),
  );

  @override
  Future<Map<String, dynamic>> verserPromesse({
    required String promesseId,
    required String echeanceId,
    required int amountFcfa,
    required String paymentMethod,
    String? paymentRef,
    String? note,
  }) async => _call(
    'POST',
    '/promesses/$promesseId/versements',
    body: {
      'echeance_id': echeanceId,
      'amount_fcfa': amountFcfa,
      'payment_method': paymentMethod,
      if (paymentRef != null && paymentRef.isNotEmpty)
        'payment_ref': paymentRef,
      if (note != null && note.isNotEmpty) 'note': note,
    },
  );

  @override
  Future<List<DonNature>> getDonsNature({String? typeDon}) async {
    final data = await _call(
      'GET',
      '/dons-nature',
      query: {if (typeDon != null && typeDon.isNotEmpty) 'type_don': typeDon},
    );
    return (data['items'] as List<dynamic>)
        .map((e) => DonNature.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<DonNature> createDonNature({
    String? memberId,
    required String description,
    int quantite = 1,
    String? unite,
    String typeDon = 'materiel',
    double? heures,
    String? dateDon,
    bool anonyme = false,
  }) async => DonNature.fromJson(
    await _call(
      'POST',
      '/dons-nature',
      body: {
        if (memberId != null) 'member_id': memberId,
        'description': description,
        'quantite': quantite,
        if (unite != null && unite.isNotEmpty) 'unite': unite,
        'type_don': typeDon,
        if (heures != null) 'heures': heures,
        if (dateDon != null) 'date_don': dateDon,
        'anonyme': anonyme,
      },
    ),
  );

  @override
  Future<List<Visiteur>> getVisiteurs({
    String? statut,
    int? limit,
    String? culteId,
  }) async {
    final data = await _call(
      'GET',
      '/visiteurs',
      query: {
        if (statut != null && statut.isNotEmpty) 'statut': statut,
        if (limit != null) 'limit': '$limit',
        if (culteId != null) 'culte_id': culteId,
      },
    );
    return (data['items'] as List<dynamic>)
        .map((e) => Visiteur.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Visiteur> createVisiteur({
    required String nom,
    String? dateVenue,
    String? telephone,
    String? email,
    String? moyenContact,
    String? lieuHabitation,
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
  }) async => Visiteur.fromJson(
    await _call(
      'POST',
      '/visiteurs',
      body: {
        'nom': nom,
        if (dateVenue != null) 'date_venue': dateVenue,
        if (telephone != null && telephone.isNotEmpty) 'telephone': telephone,
        if (email != null && email.isNotEmpty) 'email': email,
        if (moyenContact != null && moyenContact.isNotEmpty)
          'moyen_contact': moyenContact,
        if (lieuHabitation != null && lieuHabitation.isNotEmpty)
          'lieu_habitation': lieuHabitation,
        if (salue != null) 'salue': salue,
        if (suivi != null) 'suivi': suivi,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
        if (culteId != null) 'culte_id': culteId,
      },
    ),
  );

  @override
  Future<Visiteur> updateVisiteur(
    String id, {
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
    String? lieuHabitation,
    String? telephone,
  }) async => Visiteur.fromJson(
    await _call(
      'PATCH',
      '/visiteurs/$id',
      body: {
        if (salue != null) 'salue': salue,
        if (suivi != null) 'suivi': suivi,
        if (responsableMemberId != null)
          'responsable_member_id': responsableMemberId,
        if (culteId != null) 'culte_id': culteId,
        if (lieuHabitation != null) 'lieu_habitation': lieuHabitation,
        if (telephone != null) 'telephone': telephone,
      },
    ),
  );

  @override
  Future<Visiteur> devenirMembre(
    String visiteurId,
    String memberId, {
    bool accord = false,
  }) async => Visiteur.fromJson(
    await _call(
      'POST',
      '/visiteurs/$visiteurId/devenir-membre',
      body: {'member_id': memberId, 'accord': accord},
    ),
  );

  @override
  Future<List<EvenementVie>> getEvenementsVie({int jours = 30}) async {
    final data = await _call(
      'GET',
      '/evenements-vie',
      query: {'jours': '$jours'},
    );
    return (data['items'] as List<dynamic>)
        .map((e) => EvenementVie.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> masquerEvenementsVie(List<String> types) async {
    await _call('PATCH', '/moi/evenements-vie-masques', body: {'types': types});
  }

  @override
  Future<Transparence> getTransparence({String? periode}) async =>
      Transparence.fromJson(
        await _call(
          'GET',
          '/moi/transparence',
          query: {
            if (periode != null && periode.isNotEmpty) 'periode': periode,
          },
        ),
      );

  @override
  Future<CartePortefeuille> getCartePortefeuille() async =>
      CartePortefeuille.fromJson(await _call('GET', '/moi/carte/portefeuille'));

  @override
  Future<MesConsentements> getMesConsentements() async =>
      MesConsentements.fromJson(await _call('GET', '/moi/consentements'));

  @override
  Future<MesConsentements> saveMesConsentements({
    bool? whatsapp,
    bool? smsRepli,
    bool? activitesNePasRappeler,
  }) async => MesConsentements.fromJson(
    await _call(
      'PATCH',
      '/moi/consentements',
      body: {
        if (whatsapp != null) 'whatsapp_consentement': whatsapp,
        if (smsRepli != null) 'sms_repli_consentement': smsRepli,
        if (activitesNePasRappeler != null)
          'activites_ne_pas_rappeler': activitesNePasRappeler,
      },
    ),
  );

  @override
  Future<List<WhatsappConsentement>> getWhatsappConsentements() async {
    final data = await _call('GET', '/whatsapp/consentements');
    return (data['items'] as List<dynamic>)
        .map((e) => WhatsappConsentement.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<AlerteMere>> getAlertesMere({String? statut}) async {
    final data = await _call(
      'GET',
      '/alertes-mere',
      query: {if (statut != null && statut.isNotEmpty) 'statut': statut},
    );
    return (data['items'] as List<dynamic>)
        .map((e) => AlerteMere.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> detecterAlertes() async =>
      _call('POST', '/alertes-mere/detecter');

  @override
  Future<AlerteMere> traiterAlerte(String id) async =>
      AlerteMere.fromJson(await _call('PATCH', '/alertes-mere/$id/traiter'));

  @override
  Future<List<ListeConfigurable>> getListesConfigurables({String? type}) async {
    final data = await _call(
      'GET',
      '/listes-configurables',
      query: {if (type != null && type.isNotEmpty) 'type': type},
    );
    return (data['items'] as List<dynamic>)
        .map((e) => ListeConfigurable.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ListeConfigurable> createListeConfigurable({
    required String type,
    required String libelle,
    String? niveau,
  }) async => ListeConfigurable.fromJson(
    await _call(
      'POST',
      '/listes-configurables',
      body: {
        'type': type,
        'libelle': libelle,
        if (niveau != null) 'niveau': niveau,
      },
    ),
  );

  @override
  Future<ListeConfigurable> updateListeConfigurable(
    String id, {
    bool? archive,
  }) async => ListeConfigurable.fromJson(
    await _call(
      'PATCH',
      '/listes-configurables/$id',
      body: {if (archive != null) 'archive': archive},
    ),
  );

  @override
  Future<void> deleteListeConfigurable(String id) async {
    await _call('DELETE', '/listes-configurables/$id');
  }

  @override
  Future<List<String>> getStatutsMembre() async {
    final data = await _call('GET', '/listes-configurables/statuts-membre');
    return (data['items'] as List<dynamic>).map((e) => e as String).toList();
  }

  @override
  Future<List<ConsultationSensible>> getConsultationsSensibles() async {
    final data = await _call('GET', '/consultations-sensibles');
    return (data['items'] as List<dynamic>)
        .map((e) => ConsultationSensible.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<ConsultationSensible>> getMesConsultations() async {
    final data = await _call('GET', '/moi/consultations');
    return (data['items'] as List<dynamic>)
        .map((e) => ConsultationSensible.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> journaliserConsultation(
    String ressource, {
    String? ressourceId,
  }) async {
    await _call(
      'POST',
      '/consultations-sensibles',
      body: {
        'ressource': ressource,
        if (ressourceId != null) 'ressource_id': ressourceId,
      },
    );
  }

  @override
  Future<Map<String, dynamic>> importerChantsProjection(
    Map<String, dynamic> lot,
  ) => _call(
    'POST',
    '/projection/chants/import',
    body: lot,
    delai: const Duration(minutes: 2),
  );

  @override
  Future<Map<String, dynamic>> importerBibleProjection(
    Map<String, dynamic> lot,
  ) => _call(
    'POST',
    '/projection/bibles/import',
    body: lot,
    delai: const Duration(minutes: 5),
  );

  @override
  Future<Map<String, dynamic>> getChantsProjection() =>
      _call('GET', '/projection/chants');

  @override
  Future<Map<String, dynamic>> getBiblesProjection() =>
      _call('GET', '/projection/bibles');

  // Régie, formation, communication ciblée, migration 096.
  @override
  Future<List<Map<String, dynamic>>> getPreparationsPredication({
    String? statut,
  }) => _itemsToutesPages(
    '/preparations-predication',
    (j) => j,
    query: {'statut': statut},
  );
  @override
  Future<Map<String, dynamic>> creerPreparationPredication(
    Map<String, dynamic> champs,
  ) => _call('POST', '/preparations-predication', body: champs);
  @override
  Future<Map<String, dynamic>> modifierPreparationPredication(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/preparations-predication/$id', body: champs);
  @override
  Future<void> supprimerPreparationPredication(String id) async {
    await _call('DELETE', '/preparations-predication/$id');
  }

  @override
  Future<List<Map<String, dynamic>>> getProgrammesLouange({String? statut}) =>
      _itemsToutesPages(
        '/programmes-louange',
        (j) => j,
        query: {'statut': statut},
      );
  @override
  Future<Map<String, dynamic>> creerProgrammeLouange(
    Map<String, dynamic> champs,
  ) => _call('POST', '/programmes-louange', body: champs);
  @override
  Future<Map<String, dynamic>> modifierProgrammeLouange(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/programmes-louange/$id', body: champs);
  @override
  Future<void> supprimerProgrammeLouange(String id) async {
    await _call('DELETE', '/programmes-louange/$id');
  }

  @override
  Future<List<Map<String, dynamic>>> getCampagnesCommunication({
    String? statut,
  }) => _itemsToutesPages(
    '/campagnes-communication',
    (j) => j,
    query: {'statut': statut},
  );
  @override
  Future<Map<String, dynamic>> creerCampagneCommunication(
    Map<String, dynamic> champs,
  ) => _call('POST', '/campagnes-communication', body: champs);
  @override
  Future<Map<String, dynamic>> modifierCampagneCommunication(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/campagnes-communication/$id', body: champs);
  @override
  Future<void> supprimerCampagneCommunication(String id) async {
    await _call('DELETE', '/campagnes-communication/$id');
  }

  @override
  Future<List<Map<String, dynamic>>> getCertificatsFormation({
    String? statut,
  }) => _itemsToutesPages(
    '/certificats-formation',
    (j) => j,
    query: {'statut': statut},
  );
  @override
  Future<Map<String, dynamic>> creerCertificatFormation(
    Map<String, dynamic> champs,
  ) => _call('POST', '/certificats-formation', body: champs);
  @override
  Future<Map<String, dynamic>> modifierCertificatFormation(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/certificats-formation/$id', body: champs);
  @override
  Future<void> supprimerCertificatFormation(String id) async {
    await _call('DELETE', '/certificats-formation/$id');
  }

  // Certificats bureau, contrat serveur dédié. Lecture modèles et
  // registre en {items}, génération lot en {items} numérotés.
  @override
  Future<List<Map<String, dynamic>>> getModelesCertificats() async =>
      _items(await _call('GET', '/certificats/modeles'), (j) => j);
  @override
  Future<Map<String, dynamic>> creerModeleCertificat(
    Map<String, dynamic> champs,
  ) => _call('POST', '/certificats/modeles', body: champs);
  @override
  Future<Map<String, dynamic>> modifierModeleCertificat(
    String id,
    Map<String, dynamic> champs,
  ) => _call('PATCH', '/certificats/modeles/$id', body: champs);
  @override
  Future<void> supprimerModeleCertificat(String id) async {
    await _call('DELETE', '/certificats/modeles/$id');
  }

  @override
  Future<List<Map<String, dynamic>>> getCertificatsRegistre({
    String? usage,
    String? statut,
    String? q,
  }) async => _items(
    await _call(
      'GET',
      '/certificats',
      query: _q({'usage': usage, 'statut': statut, 'q': q}),
    ),
    (j) => j,
  );
  @override
  Future<List<Map<String, dynamic>>> genererCertificats(
    Map<String, dynamic> champs,
  ) async {
    final data = await _call('POST', '/certificats/generer', body: champs);
    final brut = data['items'] ?? data['certificats'];
    return [
      for (final e in (brut as List<dynamic>? ?? const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  @override
  Future<Map<String, dynamic>> modifierCertificatRegistre(
    String id, {
    required String statut,
  }) => _call('PATCH', '/certificats/$id', body: {'statut': statut});

  // -- Comptabilité mondiale partie double --------------------------------
  @override
  Future<Map<String, dynamic>> comptaMondialeEtat() =>
      _call('GET', '/comptabilite-mondiale/etat');
  @override
  Future<Map<String, dynamic>> comptaMondialeInstallerPlan() =>
      _call('POST', '/comptabilite-mondiale/plan', body: const {});
  @override
  Future<List<Map<String, dynamic>>> comptaMondialeComptes() async =>
      _items(await _call('GET', '/comptabilite-mondiale/comptes'), (j) => j);
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerCompte(
    Map<String, dynamic> champs,
  ) => _call('POST', '/comptabilite-mondiale/comptes', body: champs);
  @override
  Future<List<Map<String, dynamic>>> comptaMondialePeriodes() async =>
      _items(await _call('GET', '/comptabilite-mondiale/periodes'), (j) => j);
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerPeriode({
    required int annee,
    required int mois,
  }) => _call(
    'POST',
    '/comptabilite-mondiale/periodes',
    body: {'annee': annee, 'mois': mois},
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeCloturerPeriode(String id) =>
      _call(
        'POST',
        '/comptabilite-mondiale/periodes/$id/cloturer',
        body: const {'confirmation': true},
      );
  @override
  Future<List<Map<String, dynamic>>> comptaMondialeJournal({
    int? annee,
  }) async => _items(
    await _call(
      'GET',
      '/comptabilite-mondiale/journal',
      query: _q({'annee': annee, 'limite': 200}),
    ),
    (j) => j,
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerEcriture(
    Map<String, dynamic> champs,
  ) => _call('POST', '/comptabilite-mondiale/ecritures', body: champs);
  @override
  Future<Map<String, dynamic>> comptaMondialeContrepasser(
    String id, {
    String? dateEcriture,
  }) => _call(
    'POST',
    '/comptabilite-mondiale/ecritures/$id/contrepasser',
    body: {if (dateEcriture != null) 'date_ecriture': dateEcriture},
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeRepriseAncien() =>
      _call('POST', '/comptabilite-mondiale/reprise-ancien', body: const {});
  @override
  Future<Map<String, dynamic>> comptaMondialeBalance({int? annee}) => _call(
    'GET',
    '/comptabilite-mondiale/balance',
    query: _q({'annee': annee}),
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeGrandLivre(
    String compteId, {
    int? annee,
  }) => _call(
    'GET',
    '/comptabilite-mondiale/grand-livre',
    query: _q({'compte_id': compteId, 'annee': annee, 'limite': 500}),
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeRapports({int? annee}) => _call(
    'GET',
    '/comptabilite-mondiale/rapports',
    query: _q({'annee': annee}),
  );
  @override
  Future<List<Map<String, dynamic>>> comptaMondialeReleves() async =>
      _items(await _call('GET', '/comptabilite-mondiale/releves'), (j) => j);
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerReleve(
    Map<String, dynamic> champs,
  ) => _call('POST', '/comptabilite-mondiale/releves', body: champs);
  @override
  Future<Map<String, dynamic>> comptaMondialeReleve(String id) =>
      _call('GET', '/comptabilite-mondiale/releves/$id');
  @override
  Future<Map<String, dynamic>> comptaMondialeRapprocher(
    String releveLigneId,
    String ligneId,
  ) => _call(
    'POST',
    '/comptabilite-mondiale/releve-lignes/$releveLigneId/rapprocher',
    body: {'ligne_id': ligneId},
  );
  @override
  Future<Map<String, dynamic>> comptaMondialeStatutReleveLigne(
    String id,
    String statut,
  ) => _call(
    'POST',
    '/comptabilite-mondiale/releve-lignes/$id/statut',
    body: {'statut': statut},
  );
}
