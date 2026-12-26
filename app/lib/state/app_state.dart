import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/abonnement.dart';
import '../models/auth.dart';
import '../models/church.dart';
import '../maquette/devise_verrouillee_maquette.dart';
import '../models/fidele.dart';
import '../services/api_service.dart';
import '../services/http_api_service.dart';
import '../services/route_fragment.dart';
import '../services/session_store.dart';

/// État global de l'application : session et église active.
///
/// Mode API réelle uniquement : [HttpApiService] vers l'URL configurée,
/// jeton JWT persisté en stockage sécurisé. Aucune donnée de démonstration :
/// tout vient de l'API, les listes vides restent vides.
class AppState extends ChangeNotifier {
  AppState({this.bureau = false});

  /// Surface logiciel ordinateur. Le super administrateur y est
  /// reconnu directement, sans session Plateforme.
  final bool bureau;

  /// Session déjà ouverte pour les tests bureau. Aucun réseau,
  /// aucun jeton réel. Jamais utilisé par les points d'entrée.
  @visibleForTesting
  AppState.pourTests({
    required ApiService api,
    required AppUser user,
    required Church church,
    required String role,
    List<Membership> eglises = const [],
    this.bureau = false,
  }) {
    _api = api;
    _initialized = true;
    _token = 'test';
    _user = user;
    _church = church;
    _role = role;
    _eglises = eglises;
  }

  final SessionStore _store = SessionStore();

  late ApiService _api;
  bool _initialized = false;
  bool _deconnexionEnCours = false;

  /// Logo animé court pendant la déconnexion, session déjà fermée.
  bool get deconnexionEnCours => _deconnexionEnCours;
  static const Duration dureeLogoDeconnexion = Duration(milliseconds: 900);
  String _apiBaseUrl = AppConfig.defaultApiBaseUrl;

  String? _token;

  /// Jeton de rafraîchissement (un par appareil) : la session dure
  /// jusqu'à déconnexion manuelle.
  String? _refreshToken;
  AppUser? _user;
  Church? _church;
  String? _role;
  List<Membership> _eglises = [];

  /// Abonnement de l'église active, chargé après connexion (T13, D04).
  /// Null tant qu'il n'a pas été chargé : la lecture seule n'est alors
  /// jamais supposée.
  Abonnement? _abonnement;
  Abonnement? get abonnement => _abonnement;

  /// Vrai quand l'abonnement est expiré et la grâce de 30 jours passée :
  /// l'application passe en lecture seule (consultation possible,
  /// écritures bloquées). Faux par défaut, jamais supposé.
  bool get lectureSeule => _abonnement?.lectureSeule ?? false;

  // Tous les modules sont affichés pour toutes les églises (règle
  // du 11/11/2026) : plus de chargement ni de filtre par module.
  bool get initialized => _initialized;
  String get apiBaseUrl => _apiBaseUrl;
  ApiService get api => _api;

  bool get isLoggedIn => _token != null && _church != null;
  AppUser? get user => _user;
  Church? get church => _church;
  String? get role => _role;
  List<Membership> get eglises => List.unmodifiable(_eglises);

  /// Devise verrouillée par le pays d'inscription, aucun choix
  /// libre. Finances, rapport, abonnement et factures partagent
  /// cette monnaie. Repli sur la devise stockée seulement si le
  /// pays est inconnu de la table des devises.
  String get devise =>
      DeviseVerrouilleeMaquette.codeAffiche(_church?.paysIso, _church?.devise);

  /// Devise verrouillée complète, null si pays inconnu.
  DeviseVerrouilleeMaquette? get deviseVerrouillee =>
      DeviseVerrouilleeMaquette.pourPays(_church?.paysIso);

  /// L'utilisateur peut gérer les membres (création comprise).
  /// Jamais en lecture seule (abonnement expiré) : les FAB « Ajouter »
  /// et « Nouveau membre » disparaissent alors d'eux-mêmes, partout où
  /// ils sont déjà conditionnés à ce droit (T13, D04).
  bool get canManageMembers =>
      !lectureSeule &&
      (_role == 'admin_eglise' ||
          _role == 'super_admin' ||
          _role == 'responsable_culte');

  /// L'utilisateur peut voir et saisir les finances.
  /// Jamais en lecture seule (T13, D04).
  bool get canManageFinances =>
      !lectureSeule &&
      (_role == 'admin_eglise' ||
          _role == 'super_admin' ||
          _role == 'tresorier');

  /// L'utilisateur peut lire les finances.
  bool get canReadFinances =>
      _role == 'admin_eglise' ||
      _role == 'super_admin' ||
      _role == 'tresorier' ||
      _role == 'responsable_culte';

  /// L'utilisateur est un fidèle (rôle `membre`) : accueil fidèle, sans
  /// les écrans d'administration.
  bool get isMembre => _role == 'membre';

  bool get peutCentreAccueil =>
      _role == 'admin_eglise' ||
      _role == 'responsable_culte' ||
      _role == 'accueil_culte' ||
      _role == 'regie_culte';

  /// L'utilisateur est admin de son église.
  bool get isAdmin => _role == 'admin_eglise' || _role == 'super_admin';

  /// L'utilisateur est admin de la plateforme (chiffres globaux seulement).
  bool get isSuperAdmin => _role == 'super_admin';

  /// L'utilisateur est aide Plateforme : droits limités choisis par Axel.
  bool get isAidePlateforme => _role == 'aide_plateforme';

  /// L'utilisateur est connecté à la Plateforme (admin ou aide) : sa
  /// session ouvre directement l'écran Plateforme, jamais une église.
  bool get isPlateforme => isSuperAdmin || isAidePlateforme;

  String get roleLabel {
    switch (_role) {
      case 'admin_eglise':
        return 'Admin d’église';
      case 'tresorier':
        return 'Trésorier';
      case 'responsable_culte':
        return 'Responsable de culte';
      case 'accueil_culte':
        return 'Accueil du culte';
      case 'regie_culte':
        return 'Régie du culte';
      case 'membre':
        return 'Membre';
      case 'super_admin':
        return 'Admin plateforme';
      case 'aide_plateforme':
        return 'Aide Plateforme';
      default:
        return _role ?? '—';
    }
  }

  /// Appelé au début de [logout] (et de [setApiBaseUrl]), avant la
  /// révocation de session côté serveur : le service de notifications
  /// push y retire son jeton FCM tant que l'appel reste authentifié.
  /// Un échec du crochet n'empêche jamais la déconnexion.
  Future<void> Function()? onAvantDeconnexion;

  ApiService _buildApi() {
    final api = HttpApiService(
      baseUrl: _apiBaseUrl,
      token: _token,
      refreshToken: _refreshToken,
    );
    // Rotation réussie (reprise sur 401 ou changement d'église) : les
    // deux jetons sont persistés tout de suite.
    api.onTokensRefreshed = (token, refreshToken) async {
      _token = token;
      _refreshToken = refreshToken;
      await _store.saveToken(token);
      if (refreshToken != null) {
        await _store.saveRefreshToken(refreshToken);
      }
    };
    return api;
  }

  /// Chargement initial : réglages persistés, puis restauration de session.
  Future<void> init() async {
    _apiBaseUrl = await _store.readApiUrl();
    _refreshToken = await _store.readRefreshToken();
    _api = _buildApi();
    final savedToken = await _store.readToken();
    if (savedToken != null) {
      // Mode API réelle : on tente de restaurer la session.
      _token = savedToken;
      (_api as HttpApiService).setToken(savedToken);
      try {
        final me = await _api.me();
        _applyMe(me);
        await _chargerAbonnement();
      } catch (_) {
        // JWT expiré : une rotation suffit, sans ressaisir le mot de passe.
        // Les jetons sont persistés par `onTokensRefreshed`.
        try {
          final refreshed = await _api.refresh();
          _applyAuth(refreshed);
          await _chargerAbonnement();
        } catch (_) {
          _token = null;
          _refreshToken = null;
          await _store.clearToken();
          await _store.clearRefreshToken();
        }
      }
    }
    _initialized = true;
    notifyListeners();
  }

  void _applyAuth(AuthResult result) {
    _token = result.token;
    _refreshToken = result.refreshToken;
    _user = result.user;
    _church = result.church;
    _role = result.church.role;
    _eglises = result.eglises;
  }

  void _applyMe(MeResult me) {
    _user = me.user;
    _church = me.church;
    _role = me.role;
    _eglises = me.eglises;
  }

  /// Charge l'abonnement de l'église active (T13, D04). Sans jamais
  /// faire échouer la connexion : hors ligne, rôle sans abonnement ou
  /// route indisponible laissent simplement la lecture seule à faux.
  Future<void> _chargerAbonnement() async {
    if (_role != 'admin_eglise' && !(_role == 'super_admin' && bureau)) {
      _abonnement = null;
      return;
    }
    try {
      _abonnement = await api.getMonAbonnement();
    } catch (_) {
      _abonnement = null;
    }
  }

  /// Recharge l'abonnement (après renouvellement, par exemple).
  Future<void> refreshAbonnement() async {
    await _chargerAbonnement();
    notifyListeners();
  }

  /// Réveil du serveur avant connexion, appelé à l'ouverture de
  /// l'écran de connexion. Pendant la saisie, le serveur endormi
  /// chez l'hébergeur se réveille. Échec silencieux, la connexion
  /// reprise prend ensuite le relais.
  void reveillerServeur() {
    unawaited(() async {
      try {
        await api.getSante();
      } catch (_) {
        // Silencieux, aucun message avant la tentative de connexion.
      }
    }());
  }

  Future<void> login({
    required String identifiant,
    required String password,
    bool plateforme = false,
    bool bureau = false,
    String? code2fa,
    void Function(String? message)? onMessageAttente,
  }) async {
    final http = api is HttpApiService ? api as HttpApiService : null;
    http?.onMessageAttente = onMessageAttente;
    final AuthResult result;
    try {
      result = await api.login(
        identifiant: identifiant,
        password: password,
        plateforme: plateforme,
        bureau: bureau,
        code2fa: code2fa,
      );
    } finally {
      http?.onMessageAttente = null;
      onMessageAttente?.call(null);
    }
    _applyAuth(result);
    await _chargerAbonnement();
    await _store.saveToken(result.token);
    if (result.refreshToken != null) {
      await _store.saveRefreshToken(result.refreshToken!);
    }
    notifyListeners();
  }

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
    String? typeOrganisation,
    bool age13Plus = false,
  }) async {
    final result = await _api.register(
      churchName: churchName,
      city: city,
      churchPhone: churchPhone,
      churchEmail: churchEmail,
      adminName: adminName,
      adminEmail: adminEmail,
      adminPhone: adminPhone,
      password: password,
      parentCode: parentCode,
      logoBase64: logoBase64,
      logoFilename: logoFilename,
      packCapaciteGo: packCapaciteGo,
      paysIso: paysIso,
      country: country,
      affiliation: affiliation,
      nomMinistere: nomMinistere,
      nomTemple: nomTemple,
      adresse: adresse,
      typeOrganisation: typeOrganisation,
      age13Plus: age13Plus,
    );
    _applyAuth(result);
    await _chargerAbonnement();
    await _store.saveToken(result.token);
    if (result.refreshToken != null) {
      await _store.saveRefreshToken(result.refreshToken!);
    }
    notifyListeners();
    return result;
  }

  /// Inscription fidèle par matricule : si la liaison est immédiate,
  /// la session est appliquée (connexion) ; sinon, le résultat porte le
  /// message « demande envoyée » et l'écran l'affiche.
  Future<FideleInscriptionResult> registerFidele({
    required String email,
    required String password,
    required String matricule,
    bool age13Plus = false,
  }) async {
    final result = await _api.registerFidele(
      email: email,
      password: password,
      matricule: matricule,
      age13Plus: age13Plus,
    );
    if (result.auth != null) {
      _applyAuth(result.auth!);
      await _chargerAbonnement();
      await _store.saveToken(result.auth!.token);
      if (result.auth!.refreshToken != null) {
        await _store.saveRefreshToken(result.auth!.refreshToken!);
      }
      notifyListeners();
    }
    return result;
  }

  /// Inscription membre par code d'église, sans validation : le code fait
  /// foi, le matricule est attribué automatiquement, la session est
  /// appliquée tout de suite (connexion).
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
    bool age13Plus = false,
  }) async {
    // Par le getter `api` (et non le champ `_api`) : les tests
    // remplacent le service par le faux service en surchargeant
    // le getter, la session doit suivre le même service.
    final result = await api.registerMembreParCode(
      nomPrenom: nomPrenom,
      email: email,
      telephone: telephone,
      password: password,
      codeEglise: codeEglise,
      egliseId: egliseId,
      invitationCode: invitationCode,
      birthDate: birthDate,
      anneeNaissanceVisible: anneeNaissanceVisible,
      sexe: sexe,
      department: department,
      fonction: fonction,
      age13Plus: age13Plus,
    );
    if (result.auth != null) {
      _applyAuth(result.auth!);
      await _chargerAbonnement();
      await _store.saveToken(result.auth!.token);
      if (result.auth!.refreshToken != null) {
        await _store.saveRefreshToken(result.auth!.refreshToken!);
      }
      notifyListeners();
    }
    return result;
  }

  /// Recharge mon église et mon rôle depuis l'API.
  Future<void> refreshMe() async {
    final me = await api.me();
    _applyMe(me);
    await _chargerAbonnement();
    notifyListeners();
  }

  /// Applique immédiatement un logo confirmé par le serveur.
  /// Église active et appartenances changent ensemble, en-tête,
  /// Menu, profil et carte se reconstruisent sans reconnexion.
  void appliquerLogoEglise(String churchId, String logoUrl) {
    if (_church?.id == churchId) {
      _church = _church!.avecLogo(logoUrl);
    }
    _eglises = [
      for (final appartenance in _eglises)
        appartenance.church.id == churchId
            ? Membership(
              church: appartenance.church.avecLogo(logoUrl),
              role: appartenance.role,
            )
            : appartenance,
    ];
    notifyListeners();
  }

  /// Téléverse puis applique le logo. Succès serveur d'abord,
  /// état local ensuite. Rafraîchissement tenté sans annuler
  /// le logo confirmé si le réseau tombe juste après.
  Future<String> changerLogoEglise(String churchId, String base64) async {
    final logoUrl = await api.uploadLogo(churchId: churchId, base64: base64);
    appliquerLogoEglise(churchId, logoUrl);
    try {
      await refreshMe();
      appliquerLogoEglise(churchId, logoUrl);
    } catch (_) {
      // Logo confirmé gardé localement, prochaine lecture resynchronise.
    }
    return logoUrl;
  }

  /// Bascule l'église active (sélecteur d'église) : le jeton est renouvelé
  /// par l'API, puis on recharge mon église et mon rôle.
  Future<void> switchChurch(String churchId) async {
    await _api.switchChurch(churchId);
    await refreshMe();
  }

  /// Secours du verrouillage de sécurité (lot 5) : vérifie le mot
  /// de passe du compte par la connexion API existante, avec
  /// l'identifiant du compte courant (e-mail ou téléphone) et le
  /// périmètre courant (plateforme ou église). La session fraîche
  /// remplace l'ancienne. Lève [ApiException] si le mot de passe
  /// est refusé, ou si le compte n'a ni e-mail ni téléphone connus,
  /// auquel cas le secours est indisponible et le code reste requis.
  /// Un compte plateforme avec double authentification peut se voir
  /// demander son code 2FA par le serveur : l'erreur est montrée
  /// telle quelle, le code PIN reste alors la voie.
  Future<void> verifierMotDePasseCompte(String motDePasse) async {
    final identifiant = _user?.email ?? _user?.phone;
    if (identifiant == null || identifiant.isEmpty) {
      throw const ApiException(
        'Aucun e-mail ni téléphone connu pour ce compte. '
        'Entrez votre code.',
      );
    }
    final result = await api.login(
      identifiant: identifiant,
      password: motDePasse,
      plateforme: isPlateforme,
    );
    _applyAuth(result);
    await _store.saveToken(result.token);
    if (result.refreshToken != null) {
      await _store.saveRefreshToken(result.refreshToken!);
    }
    notifyListeners();
  }

  Future<void> logout() async {
    if (_deconnexionEnCours) return;
    _deconnexionEnCours = true;
    // Effacement URL jamais bloquant.
    try {
      pontRouteFragment.effacer();
    } catch (_) {}
    // Révocation lancée avec l'ancienne session, sans bloquer l'écran.
    final revocation = () async {
      try {
        await onAvantDeconnexion?.call();
      } catch (_) {
        // Le retrait du jeton push ne bloque jamais la déconnexion.
      }
      if (_initialized) {
        try {
          await _api.logout();
        } catch (_) {
          // Hors ligne : la déconnexion locale a lieu quand même.
        }
      }
    }();
    // Session locale fermée aussitôt, avant toute attente réseau.
    _token = null;
    _refreshToken = null;
    _user = null;
    _church = null;
    _role = null;
    _eglises = [];
    _abonnement = null;
    notifyListeners();
    await Future.wait([
      Future<void>.delayed(dureeLogoDeconnexion),
      revocation.timeout(const Duration(seconds: 4), onTimeout: () {}),
      _store
          .clearToken()
          .timeout(const Duration(seconds: 2), onTimeout: () {})
          .catchError((_) {}),
      _store
          .clearRefreshToken()
          .timeout(const Duration(seconds: 2), onTimeout: () {})
          .catchError((_) {}),
    ]);
    _deconnexionEnCours = false;
    notifyListeners();
  }

  /// Change l'URL de l'API. La session est fermée.
  Future<void> setApiBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    try {
      await onAvantDeconnexion?.call();
    } catch (_) {
      // Le retrait du jeton push ne bloque jamais le changement d'URL.
    }
    _apiBaseUrl = cleaned;
    // Effacement URL jamais bloquant.
    try {
      pontRouteFragment.effacer();
    } catch (_) {}
    await _store.saveApiUrl(cleaned);
    _token = null;
    _refreshToken = null;
    _user = null;
    _church = null;
    _role = null;
    _eglises = [];
    _abonnement = null;
    await _store.clearToken();
    await _store.clearRefreshToken();
    _api = _buildApi();
    notifyListeners();
  }
}
