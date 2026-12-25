import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:video_player/video_player.dart';

import '../bureau/bureau_projection_modele.dart';
import '../bureau/bureau_reference_bible_champ.dart';
import '../models/bible.dart';
import '../models/projection_tablette.dart';
import '../services/bible_hors_ligne_service.dart';
import '../services/api_service.dart';
import '../services/projection_locale.dart';
import '../services/projection_locale_client.dart';
import '../services/projection_locale_crypto.dart';
import '../state/app_state.dart';
import 'television_intelligente_screen.dart';

enum _EtatReseauProjection { verification, local, internet, horsLigne }

class _EnvoiProjectionFile {
  final String clientUuid;
  final String sessionId;
  final String type;
  final String titre;
  final String nomFichier;
  final String mime;
  final String place;
  final bool direct;
  final int taille;
  final Uint8List? octets;
  final String contenuBase64;
  final String endpointLocal;
  final String jetonLocal;
  final bool localRecu;
  final String? erreur;
  final DateTime creeLe;

  const _EnvoiProjectionFile({
    required this.clientUuid,
    required this.sessionId,
    required this.type,
    required this.titre,
    required this.nomFichier,
    required this.mime,
    required this.place,
    required this.direct,
    this.taille = 0,
    this.octets,
    required this.contenuBase64,
    required this.endpointLocal,
    required this.jetonLocal,
    required this.localRecu,
    required this.creeLe,
    this.erreur,
  });

  _EnvoiProjectionFile copie({
    bool? localRecu,
    String? erreur,
    String? contenuBase64,
  }) => _EnvoiProjectionFile(
    clientUuid: clientUuid,
    sessionId: sessionId,
    type: type,
    titre: titre,
    nomFichier: nomFichier,
    mime: mime,
    place: place,
    direct: direct,
    taille: taille,
    octets: octets,
    contenuBase64: contenuBase64 ?? this.contenuBase64,
    endpointLocal: endpointLocal,
    jetonLocal: jetonLocal,
    localRecu: localRecu ?? this.localRecu,
    creeLe: creeLe,
    erreur: erreur,
  );

  Map<String, dynamic> toJson() => {
    'client_uuid': clientUuid,
    'session_id': sessionId,
    'type': type,
    'titre': titre,
    'nom_fichier': nomFichier,
    'mime': mime,
    'place': place,
    'direct': direct,
    'taille': taille,
    'contenu_base64': contenuBase64,
    'endpoint_local': endpointLocal,
    // Jeton QR éphémère jamais persisté, champ gardé vide compatibilité.
    'jeton_local': '',
    'local_recu': localRecu,
    'erreur': erreur,
    'cree_le': creeLe.toIso8601String(),
  };

  factory _EnvoiProjectionFile.fromJson(Map<String, dynamic> j) =>
      _EnvoiProjectionFile(
        clientUuid: '${j['client_uuid'] ?? ''}',
        sessionId: '${j['session_id'] ?? ''}',
        type: '${j['type'] ?? 'photo'}',
        titre: '${j['titre'] ?? 'Média'}',
        nomFichier: '${j['nom_fichier'] ?? ''}',
        mime: '${j['mime'] ?? ''}',
        place: '${j['place'] ?? 'plein_ecran'}',
        direct: j['direct'] == true,
        taille: (j['taille'] as num?)?.toInt() ?? 0,
        contenuBase64: '${j['contenu_base64'] ?? ''}',
        endpointLocal: '${j['endpoint_local'] ?? ''}',
        // Ancien jeton local ignoré, purgé à la prochaine sauvegarde.
        jetonLocal: '',
        localRecu: j['local_recu'] == true,
        erreur: j['erreur']?.toString(),
        creeLe: DateTime.tryParse('${j['cree_le'] ?? ''}') ?? DateTime.now(),
      );
}

/// Média prêt à projeter, transmis à la régie mélangeur.
class MediaProjectionTablette {
  final String titre;
  final String type;
  final String chemin;
  final String place;
  final String texte;
  final String demandeId;
  final String statut;
  final bool direct;
  final int sequence;
  const MediaProjectionTablette({
    required this.titre,
    required this.type,
    this.chemin = '',
    this.place = 'plein_ecran',
    this.texte = '',
    this.demandeId = '',
    this.statut = 'validee',
    this.direct = false,
    this.sequence = 0,
  });
}

/// Projection smart, Menu seulement hors Cultes.
/// Essentiel visible, détails trois points.
class ProjectionTabletteScreen extends StatefulWidget {
  final bool bureau;

  /// Intégré interface Culte unique.
  final bool integre;
  final void Function(MediaProjectionTablette media)? onProjeter;
  final void Function(MediaProjectionTablette media)? onMediaAutomatique;
  final VoidCallback? onEcranNoir;

  /// Demandes en attente, badge logiciel même écran masqué.
  final void Function(int attente)? onAttenteChange;
  final DateTime? heureFixe;
  @visibleForTesting
  final String sessionInitiale;
  @visibleForTesting
  final String mediaInitialNom;
  @visibleForTesting
  final Uint8List? mediaInitialOctets;
  @visibleForTesting
  final bool envoiInitial;
  @visibleForTesting
  final String? erreurInitiale;
  const ProjectionTabletteScreen({
    super.key,
    this.bureau = false,
    this.integre = false,
    this.onProjeter,
    this.onMediaAutomatique,
    this.onEcranNoir,
    this.onAttenteChange,
    this.heureFixe,
    this.sessionInitiale = '',
    this.mediaInitialNom = '',
    this.mediaInitialOctets,
    this.envoiInitial = false,
    this.erreurInitiale,
  });

  @override
  State<ProjectionTabletteScreen> createState() =>
      _ProjectionTabletteScreenState();
}

class _ProjectionTabletteScreenState extends State<ProjectionTabletteScreen> {
  static const _fond = Color(0xFFEEF3F8);
  static const _texte = Color(0xFF102A43);
  static const _doux = Color(0xFF5B7186);
  static const _bleu = Color(0xFF0B5CAD);
  static const _bordure = Color(0xFFD8E2EC);

  ProjectionTabletteData? _data;
  bool _chargement = true;
  String? _erreur;
  int _onglet = 0;
  _EtatReseauProjection _etatReseau = _EtatReseauProjection.verification;
  bool? _localOk;
  bool? _internetOk;
  bool _testReseauEnCours = false;
  String _messageReseau = 'Test régie…';
  DateTime? _dernierTestReseau;

  // Tablette appairée.
  String _sessionId = '';
  bool _sessionVerifiee = false;
  bool _directAutorise = false;
  String _endpointLocal = '';
  String _jetonLocal = '';
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _appairageEnCours = false;
  String? _erreurAppairage;
  bool _scanEnCours = false;

  // Média choisi.
  String _type = 'photo';
  String _titre = '';
  final _titreControleur = TextEditingController();
  bool _afficherLegende = true;
  bool _ecranNoirActif = false;
  String? _cheminMedia;
  VideoPlayerController? _video;
  String _nomFichier = '';
  Uint8List? _octets;
  String _place = 'plein_ecran';
  bool _envoi = false;
  // Null, phase sans mesure octets, barre indéterminée honnête.
  double? _progression;
  double? _progressionPrecharge;
  bool _prechargePret = false;
  MesuresReceptionProjection _mesuresReception =
      const MesuresReceptionProjection();
  int _attenteNotifiee = -1;
  String _phaseEnvoi = 'Envoi…';
  String? _erreurEnvoi;
  String _clientUuidCourant = '';
  final _clientLocal = ClientProjectionLocale();
  String _signaturePrecharge = '';
  String _groupeWifiDirect = '';
  bool _choixEnCours = false;
  String? _recentEnCoursId;

  // Verset biblique, action principale restaurée Culte unique.
  // Rendu image programme, envoi TV existant réutilisé.
  final _bibleVerset = BibleHorsLigneService();
  final _referenceVerset = TextEditingController();
  bool _versetOuvert = false;
  bool _versetActif = false;
  String _versionVerset = 'lsg1910';
  List<LivreBible> _livresVerset = const [];
  bool _chargementVerset = false;
  String? _erreurVerset;
  String _referenceVersetPrete = '';
  String _texteVerset = '';
  String _codeLivreVerset = '';
  int _chapitreVerset = 0;
  int _versetDebut = 0;
  int _versetFin = 0;
  int _requeteVerset = 0;

  String get _nomVersionVerset =>
      _versionVerset == 'kjv' ? 'King James Version' : 'Louis Segond 1910';
  bool get _versetPret =>
      !_chargementVerset &&
      _erreurVerset == null &&
      _referenceVersetPrete.isNotEmpty &&
      _texteVerset.isNotEmpty;

  // File persistante, reprise automatique, client_uuid stable.
  final List<_EnvoiProjectionFile> _file = [];
  bool _fileEnCours = false;
  bool _ajoutFileEnCours = false;
  String? _messageFile;

  // Actions régie, retour visible immédiat.
  String? _actionDemandeId;
  bool _creationQrEnCours = false;
  String? _erreurRegie;
  bool _directEnCours = false;
  String? _revocationId;

  // Régie bureau.
  AppairageProjection? _appairageRegie;
  final _serveurLocal = ServeurProjectionLocale();
  final List<DemandeProjectionTablette> _locales = [];
  DemandeProjectionTablette? _enDirect;
  Timer? _sondage;
  Timer? _sondageReseau;
  final Set<String> _directsTraites = {};
  final Set<String> _demandesVues = {};
  bool _premierChargementDemandes = true;
  bool _chargementServeurEnCours = false;
  bool _dernierChargementOk = false;
  String _signatureDemandes = '';
  int _sequenceMedia = 0;
  final Map<String, Future<MediaProjectionTablette?>> _mediasPrepares = {};
  final Map<String, DateTime> _echecsPreparation = {};
  final Map<String, String> _cheminsLocauxParClient = {};
  String _receptionEtat = '';
  String? _receptionErreur;
  double _prechargementProgression = 0;
  static const _stockage = FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    _sessionId = widget.sessionInitiale;
    _nomFichier = widget.mediaInitialNom;
    _type = _typeDepuisNom(widget.mediaInitialNom);
    _titre =
        widget.mediaInitialNom.isEmpty
            ? ''
            : _type == 'video'
            ? 'Vidéo'
            : 'Image';
    _titreControleur.text = _titre;
    _octets = widget.mediaInitialOctets;
    _envoi = widget.envoiInitial;
    _progression = widget.envoiInitial ? 0.62 : null;
    _erreurEnvoi = widget.erreurInitiale;
    _demarrer();
    unawaited(_chargerLivresVerset());
    _sondageReseau = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _testerReseau(silencieux: true),
    );
    if (widget.bureau) {
      _demarrerLocal();
      _planifierSondage(const Duration(milliseconds: 250));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    _titreControleur.dispose();
    _referenceVerset.dispose();
    _video?.dispose();
    _sondage?.cancel();
    _sondageReseau?.cancel();
    _serveurLocal.arreter();
    _clientLocal.fermer();
    super.dispose();
  }

  Future<void> _demarrer() async {
    await _restaurerSessionEtFile();
    if (!mounted) return;
    await _testerReseau(silencieux: true);
  }

  void _notifierAttente() {
    final attente =
        [
          ..._locales,
          ...?_data?.demandes,
        ].where((d) => d.statut == 'en_attente').length;
    if (attente == _attenteNotifiee) return;
    _attenteNotifiee = attente;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onAttenteChange?.call(attente);
    });
  }

  void _planifierSondage([Duration? delai]) {
    _sondage?.cancel();
    if (!widget.bureau || !mounted) return;
    final actif =
        _data?.demandes.any(
          (d) => d.statut == 'en_attente' || d.statut == 'validee',
        ) ??
        false;
    _sondage = Timer(
      delai ??
          (actif
              ? const Duration(milliseconds: 700)
              : const Duration(seconds: 2)),
      () async {
        await _charger(silencieux: true);
        if (mounted) _planifierSondage();
      },
    );
  }

  Future<void> _demarrerLocal() async {
    await _serveurLocal.demarrer(
      (recue) {
        if (!mounted) return;
        final idLocal =
            recue.clientUuid.isEmpty
                ? 'local-${DateTime.now().microsecondsSinceEpoch}'
                : 'local-${recue.clientUuid}';
        if (_locales.any((d) => d.id == idLocal)) return;
        final demande = DemandeProjectionTablette(
          id: idLocal,
          type: recue.type,
          titre: recue.titre.isEmpty ? recue.nomFichier : recue.titre,
          nomFichier: recue.nomFichier,
          taille: recue.taille,
          place: recue.place.isEmpty ? 'plein_ecran' : recue.place,
          statut: 'en_attente',
          direct: false,
          transport: 'local',
          envoyeurNom: recue.envoyeurNom,
          envoyeurRole: recue.envoyeurRole,
          aContenu: true,
          cheminLocal: recue.chemin,
          creeLe: DateTime.now(),
          clientUuid: recue.clientUuid,
        );
        if (recue.clientUuid.isNotEmpty) {
          _cheminsLocauxParClient[recue.clientUuid] = recue.chemin;
        }
        setState(() {
          _locales.insert(0, demande);
          _receptionEtat = 'Reçu · préparation aperçu…';
          _receptionErreur = null;
        });
        _notifierAttente();
        _message('Média tablette reçu · ${demande.titre}');
        // Aperçu programme automatiques, direct local jamais automatique.
        unawaited(_mediaAutomatique(demande));
        unawaited(_charger(silencieux: true));
      },
      surMesures: (mesures) {
        if (!mounted) return;
        final avant = _mesuresReception.progression;
        final apres = mesures.progression;
        if (avant != null &&
            apres != null &&
            (avant * 100).round() == (apres * 100).round() &&
            mesures.enCours == _mesuresReception.enCours) {
          _mesuresReception = mesures;
          return;
        }
        setState(() => _mesuresReception = mesures);
      },
    );
    if (mounted) setState(() {});
  }

  bool get _peutEnvoyer {
    final role = context.read<AppState>().role;
    return role == 'admin_eglise' ||
        role == 'responsable_culte' ||
        role == 'accueil_culte' ||
        role == 'regie_culte';
  }

  bool get _peutRegie {
    final role = context.read<AppState>().role;
    return role == 'admin_eglise' ||
        role == 'responsable_culte' ||
        role == 'regie_culte';
  }

  String get _roleLibelle => switch (context.read<AppState>().role) {
    'admin_eglise' => 'Pasteur principal',
    'regie_culte' => 'Régie',
    'responsable_culte' => 'Responsable de culte',
    'accueil_culte' => 'Accueil',
    'tresorier' => 'Trésorier',
    _ => 'Fidèle',
  };

  bool get _directEffectif =>
      _directAutorise && context.read<AppState>().role == 'admin_eglise';

  String get _reseauLibelle => switch (_etatReseau) {
    _EtatReseauProjection.local => 'Local direct',
    _EtatReseauProjection.internet => 'Internet secours',
    _EtatReseauProjection.horsLigne =>
      _file.isEmpty ? 'TV à vérifier' : 'En file · ${_file.length}',
    _EtatReseauProjection.verification => 'Test régie…',
  };

  IconData get _reseauIcone => switch (_etatReseau) {
    _EtatReseauProjection.local => Icons.wifi_rounded,
    _EtatReseauProjection.internet => Icons.public_rounded,
    _EtatReseauProjection.horsLigne => Icons.cloud_off_rounded,
    _EtatReseauProjection.verification => Icons.sync_rounded,
  };

  void _majEtatReseau() {
    _etatReseau =
        _localOk == true
            ? _EtatReseauProjection.local
            : _internetOk == true
            ? _EtatReseauProjection.internet
            : _internetOk == false
            ? _EtatReseauProjection.horsLigne
            : _EtatReseauProjection.verification;
    _messageReseau = switch (_etatReseau) {
      _EtatReseauProjection.local => 'Régie locale joignable',
      _EtatReseauProjection.internet => 'Serveur joignable',
      _EtatReseauProjection.horsLigne =>
        _file.isEmpty ? 'Aucun chemin joignable' : 'File persistante active',
      _EtatReseauProjection.verification => 'Test régie…',
    };
  }

  void _message(String texte) {
    if (!mounted) return;
    final messager = ScaffoldMessenger.maybeOf(context);
    messager?.clearSnackBars();
    messager?.showSnackBar(
      SnackBar(content: Text(texte), duration: const Duration(seconds: 2)),
    );
  }

  String _messageErreur(Object e) {
    if (e is ApiException) return e.message;
    final texte = e.toString().replaceFirst('Exception: ', '').trim();
    return texte.isEmpty ? 'Action impossible. Réessayez.' : texte;
  }

  bool _estHorsLigne(Object e) =>
      e is ApiException && (e.code == 'hors_ligne' || e.statusCode == null);

  Future<String> _lireStockage(String cle) async {
    try {
      return await _stockage.read(key: cle) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<bool> _ecrireStockage(String cle, String valeur) async {
    try {
      await _stockage.write(key: cle, value: valeur);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _supprimerStockage(String cle) async {
    try {
      await _stockage.delete(key: cle);
    } catch (_) {}
  }

  String get _cleFile {
    final etat = context.read<AppState>();
    final user = etat.user?.id ?? 'local';
    final eglise = etat.church?.id ?? 'sans-eglise';
    return 'projection_file_${user}_$eglise';
  }

  Future<bool> _sauverFile() async {
    if (_file.isEmpty) {
      await _supprimerStockage(_cleFile);
      return true;
    }
    return _ecrireStockage(
      _cleFile,
      jsonEncode(_file.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _restaurerSessionEtFile() async {
    final session = await _lireStockage('projection_session_id');
    final endpoint = await _lireStockage('projection_endpoint');
    // Ancien jeton QR durable purgé, appairage chiffré seul fait foi.
    await _supprimerStockage('projection_jeton_local');
    final sessionLocale = await _lireStockage('projection_session_locale');
    final cleLocale = await _lireStockage('projection_cle_locale');
    final expireLocale = await _lireStockage('projection_expire_locale');
    if (endpoint.isNotEmpty &&
        sessionLocale.isNotEmpty &&
        cleLocale.isNotEmpty) {
      try {
        var propre = cleLocale.replaceAll('-', '+').replaceAll('_', '/');
        while (propre.length % 4 != 0) {
          propre += '=';
        }
        _clientLocal.restaurer(
          SessionLocaleChiffree(
            endpoint: endpoint,
            sessionId: sessionLocale,
            cle: base64Decode(propre),
            expireLe:
                DateTime.tryParse(expireLocale) ??
                DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      } catch (_) {}
    }
    final fileBrute = await _lireStockage(_cleFile);
    if (!mounted) return;
    final file = <_EnvoiProjectionFile>[];
    if (fileBrute.isNotEmpty) {
      try {
        final decode = jsonDecode(fileBrute);
        if (decode is List) {
          for (final item in decode.whereType<Map>()) {
            final entree = _EnvoiProjectionFile.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (entree.clientUuid.isNotEmpty &&
                entree.contenuBase64.isNotEmpty) {
              file.add(entree);
            }
          }
        }
      } catch (_) {
        _messageFile = 'File illisible, aucun envoi inventé';
      }
    }
    setState(() {
      if (_sessionId.isEmpty && session.isNotEmpty) {
        _sessionId = session;
        _endpointLocal = endpoint;
        _jetonLocal = '';
        _sessionVerifiee = false;
      }
      _file
        ..clear()
        ..addAll(file);
      if (_file.isNotEmpty) {
        _messageFile = '${_file.length} en file, reprise automatique';
      }
    });
  }

  Future<void> _oublierSession(String message) async {
    setState(() {
      _sessionId = '';
      _sessionVerifiee = false;
      _directAutorise = false;
      _endpointLocal = '';
      _jetonLocal = '';
      _localOk = false;
      _erreurAppairage = message;
      _majEtatReseau();
    });
    await _supprimerStockage('projection_session_id');
    await _supprimerStockage('projection_endpoint');
    await _supprimerStockage('projection_jeton_local');
    await _supprimerStockage('projection_session_locale');
    await _supprimerStockage('projection_cle_locale');
    await _supprimerStockage('projection_expire_locale');
  }

  Future<bool> _charger({bool silencieux = false}) async {
    if (_chargementServeurEnCours) return _dernierChargementOk;
    _chargementServeurEnCours = true;
    try {
      final ok = await _chargerInterne(silencieux: silencieux);
      _dernierChargementOk = ok;
      return ok;
    } finally {
      _chargementServeurEnCours = false;
    }
  }

  Future<bool> _chargerInterne({bool silencieux = false}) async {
    if (!_peutEnvoyer && !widget.bureau) {
      try {
        await context.read<AppState>().api.getSante();
        if (!mounted) return false;
        setState(() {
          _data = const ProjectionTabletteData();
          _chargement = false;
          _erreur = null;
          _internetOk = true;
          _majEtatReseau();
        });
        return true;
      } catch (e) {
        if (!mounted) return false;
        setState(() {
          _data = const ProjectionTabletteData();
          _chargement = false;
          _erreur = null;
          _internetOk = false;
          _majEtatReseau();
        });
        return false;
      }
    }
    try {
      final brut = await context.read<AppState>().api.getProjectionTablette();
      if (!mounted) return false;
      // Fichier local déjà reçu, aucun retéléchargement Internet.
      final demandes = [
        for (final d in brut.demandes)
          _cheminsLocauxParClient[d.clientUuid]?.isNotEmpty == true
              ? d.copie(cheminLocal: _cheminsLocauxParClient[d.clientUuid])
              : d,
      ];
      final data = ProjectionTabletteData(
        demandes: demandes,
        sessions: brut.sessions,
        journal: brut.journal,
        directPasteur: brut.directPasteur,
        directAutorise: brut.directAutorise,
        role: brut.role,
      );
      var sessionExpiree = false;
      if (_sessionId.isNotEmpty) {
        final session =
            data.sessions.where((s) => s.id == _sessionId).firstOrNull;
        sessionExpiree =
            session == null ||
            !session.activeA(widget.heureFixe ?? DateTime.now());
      }
      final premier = _premierChargementDemandes;
      final nouvelles = <DemandeProjectionTablette>[];
      for (final demande in data.demandes) {
        if (_demandesVues.add(demande.id) && !premier) {
          nouvelles.add(demande);
        }
      }
      _premierChargementDemandes = false;
      final signature = [
        for (final d in data.demandes)
          '${d.id}|${d.statut}|${d.place}|${d.direct}|${d.clientUuid}|${d.cheminLocal}',
        for (final session in data.sessions)
          '${session.id}|${session.revoquee}|${session.expireLe}',
        '${data.directPasteur}|${data.directAutorise}|${data.role}',
      ].join(';');
      final inchange = signature == _signatureDemandes && _data != null;
      _signatureDemandes = signature;
      if (!inchange || _chargement || _internetOk != true) {
        setState(() {
          _data = data;
          _directAutorise = data.directAutorise;
          _chargement = false;
          _erreur = null;
          _internetOk = true;
          if (_sessionId.isNotEmpty && !sessionExpiree) {
            _sessionVerifiee = true;
            _erreurAppairage = null;
          }
          _majEtatReseau();
        });
      } else {
        _data = data;
        _directAutorise = data.directAutorise;
      }
      if (sessionExpiree) {
        await _oublierSession(
          'Session expirée ou révoquée. Appairez à nouveau.',
        );
        _message('Session expirée. Appairage requis.');
      }
      _notifierAttente();
      if (widget.bureau &&
          (widget.onProjeter != null || widget.onMediaAutomatique != null)) {
        // Direct pasteur validé serveur, télévision automatique.
        for (final demande in data.demandes) {
          final recent =
              demande.creeLe == null ||
              DateTime.now().difference(demande.creeLe!) <
                  const Duration(minutes: 10);
          if (demande.direct &&
              demande.statut == 'validee' &&
              recent &&
              _directsTraites.add(demande.id)) {
            unawaited(_projeterDemande(demande));
          }
        }
        // Nouvelles demandes ordinaires, aperçu programme automatiques.
        // Trois préparations maximum, ordre réception gardé.
        final ordinaires = nouvelles
            .where(
              (d) =>
                  !d.direct &&
                  (d.statut == 'en_attente' || d.statut == 'validee'),
            )
            .toList()
            .reversed
            .take(3);
        for (final demande in ordinaires) {
          if (_locales.any((d) => d.clientUuid == demande.clientUuid) &&
              demande.clientUuid.isNotEmpty) {
            continue;
          }
          unawaited(_mediaAutomatique(demande));
        }
      }
      if (_file.isNotEmpty) {
        unawaited(_rejouerFile());
      }
      return true;
    } catch (e) {
      if (!mounted) return false;
      final horsLigne = _estHorsLigne(e);
      setState(() {
        _chargement = false;
        _internetOk = horsLigne ? false : true;
        if (horsLigne) {
          _data ??= const ProjectionTabletteData();
          _erreur = null;
          if (_file.isNotEmpty) {
            _messageFile = '${_file.length} en file, reprise automatique';
          }
        } else if (!silencieux || _data == null) {
          _erreur = _messageErreur(e);
        }
        _majEtatReseau();
      });
      return false;
    }
  }

  Future<bool> _testerLocal() async {
    if (widget.bureau && _serveurLocal.endpoint.isNotEmpty) {
      _localOk = true;
      return true;
    }
    _localOk =
        _clientLocal.appaire &&
        (_clientLocal.poulsRecentOk || await _clientLocal.mesurerLatence());
    return _localOk == true;
  }

  Future<void> _testerReseau({bool silencieux = false}) async {
    if (_testReseauEnCours || !mounted) return;
    setState(() {
      _testReseauEnCours = true;
      if (!silencieux) {
        _etatReseau = _EtatReseauProjection.verification;
        _messageReseau = 'Test régie…';
      }
    });
    await _testerLocal();
    final internet = await _charger(silencieux: silencieux);
    if (!mounted) return;
    setState(() {
      _testReseauEnCours = false;
      _dernierTestReseau = widget.heureFixe ?? DateTime.now();
      _majEtatReseau();
    });
    if (!silencieux) {
      _message(
        _etatReseau == _EtatReseauProjection.local
            ? 'Local direct joignable'
            : internet
            ? 'Internet secours joignable'
            : 'Hors ligne, file active',
      );
    }
    if (_localOk == true && _octets != null && !_prechargePret) {
      unawaited(_prechargerMedia());
    }
    if (_file.isNotEmpty && (_localOk == true || _internetOk == true)) {
      unawaited(_rejouerFile());
    }
  }

  Future<void> _appairer({
    String? jeton,
    String endpointLocal = '',
    AppairageLocalQr? qrLocal,
  }) async {
    if (_appairageEnCours) return;
    final code = _code.text.trim();
    if (jeton == null && !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _erreurAppairage = 'Code régie à 6 chiffres requis.');
      _codeFocus.requestFocus();
      return;
    }
    if (jeton != null && jeton.trim().length < 16 && qrLocal == null) {
      setState(() => _erreurAppairage = 'QR régie invalide ou expiré.');
      _codeFocus.requestFocus();
      return;
    }
    final api = context.read<AppState>().api;
    setState(() {
      _appairageEnCours = true;
      _erreurAppairage = null;
    });
    var localOk = false;
    if (qrLocal != null) {
      localOk = await _clientLocal.appairer(qrLocal);
      if (localOk) {
        final session = _clientLocal.session!;
        _endpointLocal = session.endpoint;
        _jetonLocal = '';
        await _ecrireStockage('projection_endpoint', session.endpoint);
        await _ecrireStockage('projection_session_locale', session.sessionId);
        await _ecrireStockage(
          'projection_cle_locale',
          base64UrlEncode(session.cle).replaceAll('=', ''),
        );
        await _ecrireStockage(
          'projection_expire_locale',
          session.expireLe.toUtc().toIso8601String(),
        );
        if (mounted) {
          setState(() {
            _localOk = true;
            _majEtatReseau();
          });
          _message('Régie locale connectée');
        }
      }
    }
    try {
      final resultat = await api.appairerProjectionTablette({
        if (jeton != null && jeton.trim().length >= 16) 'jeton': jeton.trim(),
        if (jeton == null || jeton.trim().length < 16) 'code': code,
        'appareil': widget.bureau ? 'Logiciel bureau' : 'Tablette',
      });
      if (!mounted) return;
      setState(() {
        _sessionId = resultat.sessionId;
        _sessionVerifiee = true;
        _directAutorise = resultat.directAutorise;
        if (endpointLocal.isNotEmpty) _endpointLocal = endpointLocal;
        _jetonLocal = '';
        _code.clear();
      });
      await _ecrireStockage('projection_session_id', _sessionId);
      await _ecrireStockage('projection_endpoint', _endpointLocal);
      await _supprimerStockage('projection_jeton_local');
      _message('Régie connectée');
      await _testerReseau(silencieux: true);
    } catch (e) {
      if (mounted && localOk) {
        setState(() {
          _erreurAppairage = null;
          _localOk = true;
          _majEtatReseau();
        });
        _message('Local connecté, trace serveur en attente');
        unawaited(_rejouerFile());
      } else if (mounted) {
        setState(() => _erreurAppairage = _messageErreur(e));
        _codeFocus.requestFocus();
      }
    } finally {
      if (mounted) setState(() => _appairageEnCours = false);
    }
  }

  Future<void> _scannerQr() async {
    if (_scanEnCours) return;
    setState(() {
      _scanEnCours = true;
      _erreurAppairage = null;
    });
    try {
      final valeur = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const _ScannerQrProjection()),
      );
      if (!mounted || valeur == null) {
        if (mounted) _message('Scan annulé, code manuel disponible');
        return;
      }
      if (valeur == '__code_manuel__') {
        _codeFocus.requestFocus();
        _message('Entrez le code régie');
        return;
      }
      _lireQr(valeur);
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              _erreurAppairage = 'Caméra indisponible. Utilisez le code régie.',
        );
        _codeFocus.requestFocus();
      }
    } finally {
      if (mounted) setState(() => _scanEnCours = false);
    }
  }

  void _lireQr(String valeur) {
    try {
      final json = jsonDecode(valeur) as Map<String, dynamic>;
      if (json['type'] != 'esystem-projection-tablette') {
        throw const FormatException('QR autre');
      }
      _appairer(
        jeton: '${json['jeton'] ?? ''}',
        endpointLocal: '${json['local'] ?? ''}',
        qrLocal: AppairageLocalQr.fromJson(json),
      );
    } catch (_) {
      setState(
        () => _erreurAppairage = 'QR régie invalide. Code manuel possible.',
      );
      _codeFocus.requestFocus();
    }
  }

  String _typeDepuisNom(String nom) => switch (nom
      .split('.')
      .last
      .toLowerCase()) {
    'mp4' || 'mov' || 'webm' || 'm4v' => 'video',
    'pdf' => 'pdf',
    'pptx' || 'ppt' || 'odp' || 'key' => 'presentation',
    _ => 'photo',
  };

  void _basculerVerset() {
    setState(() => _versetOuvert = !_versetOuvert);
    if (_versetOuvert && _livresVerset.isEmpty) {
      unawaited(_chargerLivresVerset());
    }
    _message(_versetOuvert ? 'Verset biblique' : 'Verset replié');
  }

  Future<void> _chargerLivresVerset() async {
    final version = _versionVerset;
    try {
      final livres = await _bibleVerset.getLivresBible(version: version);
      if (!mounted || version != _versionVerset) return;
      setState(() => _livresVerset = livres);
    } catch (_) {
      if (!mounted || version != _versionVerset) return;
      setState(() => _erreurVerset = 'Bible hors ligne indisponible.');
    }
  }

  void _referenceVersetChangee(String valeur) {
    if (_referenceVersetPrete.isNotEmpty &&
        valeur.trim() != _referenceVersetPrete &&
        !_chargementVerset) {
      setState(() {
        _referenceVersetPrete = '';
        _texteVerset = '';
        _erreurVerset = null;
      });
    }
  }

  Future<void> _chargerReferenceVerset(String saisie) async {
    final reference = analyserReference(saisie);
    if (reference == null) {
      setState(() {
        _referenceVersetPrete = '';
        _texteVerset = '';
        _erreurVerset = 'Référence Bible introuvable.';
        if (_versetActif) {
          _versetActif = false;
          _octets = null;
          _clientUuidCourant = '';
        }
      });
      return;
    }
    await _chargerPassageVerset(
      livreSaisi: reference.livre,
      chapitre: reference.chapitre,
      debut: reference.verset ?? 1,
      fin: reference.versetFin ?? reference.verset ?? 1,
    );
  }

  Future<void> _chargerPassageVerset({
    String? livreSaisi,
    String? codeLivre,
    required int chapitre,
    required int debut,
    required int fin,
    String? versionForcee,
  }) async {
    final requete = ++_requeteVerset;
    final version = versionForcee ?? _versionVerset;
    setState(() {
      _chargementVerset = true;
      _erreurVerset = null;
      _referenceVersetPrete = '';
      _texteVerset = '';
    });
    try {
      final livres = await _bibleVerset.getLivresBible(version: version);
      LivreBible? livre;
      if (codeLivre != null) {
        livre = livres.where((l) => l.code == codeLivre).firstOrNull;
      } else {
        final resolu = resoudreLivreReference(livreSaisi ?? '', [
          for (final l in livres)
            BureauLivreReference(l.code, l.nomCourt, l.nom),
        ]);
        livre =
            resolu == null
                ? null
                : livres.where((l) => l.code == resolu.code).firstOrNull;
      }
      if (livre == null) throw const FormatException('Livre introuvable.');
      if (chapitre < 1 || chapitre > livre.chapitres) {
        throw const FormatException('Chapitre introuvable.');
      }
      final chapitreBible = await _bibleVerset.getChapitreBible(
        code: livre.code,
        chapitre: chapitre,
        version: version,
      );
      if (debut < 1 || fin < debut || fin > chapitreBible.versets.length) {
        throw const FormatException('Verset introuvable.');
      }
      final versets =
          chapitreBible.versets
              .where((v) => v.numero >= debut && v.numero <= fin)
              .toList();
      if (versets.length != fin - debut + 1) {
        throw const FormatException('Verset introuvable.');
      }
      final texte =
          versets.length == 1
              ? versets.first.texte
              : versets.map((v) => '${v.numero} ${v.texte}').join(' ');
      final reference =
          '${livre.nomCourt} $chapitre:$debut${fin == debut ? '' : '-$fin'}';
      if (!mounted || requete != _requeteVerset) return;
      setState(() {
        _livresVerset = livres;
        _versionVerset = version;
        _codeLivreVerset = livre!.code;
        _chapitreVerset = chapitre;
        _versetDebut = debut;
        _versetFin = fin;
        _referenceVersetPrete = reference;
        _texteVerset = texte;
        _erreurVerset = null;
      });
      if (_referenceVerset.text.trim() != reference) {
        _referenceVerset.value = TextEditingValue(
          text: reference,
          selection: TextSelection.collapsed(offset: reference.length),
        );
      }
      await _mettreVerset();
    } catch (e) {
      if (!mounted || requete != _requeteVerset) return;
      setState(() {
        _referenceVersetPrete = '';
        _texteVerset = '';
        if (_versetActif) {
          _versetActif = false;
          _octets = null;
          _clientUuidCourant = '';
        }
        _erreurVerset =
            e is FormatException
                ? e.message
                : e is ApiException
                ? e.message
                : 'Bible hors ligne indisponible.';
      });
    } finally {
      if (mounted && requete == _requeteVerset) {
        setState(() => _chargementVerset = false);
      }
    }
  }

  Future<void> _changerVersionVerset(String version) async {
    if (_envoi || _chargementVerset || version == _versionVerset) return;
    if (_codeLivreVerset.isEmpty) {
      setState(() {
        _versionVerset = version;
        _livresVerset = const [];
        _erreurVerset = null;
      });
      await _chargerLivresVerset();
      _message(_nomVersionVerset);
      return;
    }
    await _chargerPassageVerset(
      codeLivre: _codeLivreVerset,
      chapitre: _chapitreVerset,
      debut: _versetDebut,
      fin: _versetFin,
      versionForcee: version,
    );
  }

  Future<({String code, int chapitre, int verset})?> _versetVoisin(
    bool suivant,
  ) async {
    final livres = await _bibleVerset.getLivresBible(version: _versionVerset);
    final index = livres.indexWhere((l) => l.code == _codeLivreVerset);
    if (index < 0) return null;
    if (suivant) {
      final chapitre = await _bibleVerset.getChapitreBible(
        code: _codeLivreVerset,
        chapitre: _chapitreVerset,
        version: _versionVerset,
      );
      if (_versetFin < chapitre.versets.length) {
        return (
          code: _codeLivreVerset,
          chapitre: _chapitreVerset,
          verset: _versetFin + 1,
        );
      }
      if (_chapitreVerset < livres[index].chapitres) {
        return (
          code: _codeLivreVerset,
          chapitre: _chapitreVerset + 1,
          verset: 1,
        );
      }
      if (index + 1 < livres.length) {
        return (code: livres[index + 1].code, chapitre: 1, verset: 1);
      }
      return null;
    }
    if (_versetDebut > 1) {
      return (
        code: _codeLivreVerset,
        chapitre: _chapitreVerset,
        verset: _versetDebut - 1,
      );
    }
    if (_chapitreVerset > 1) {
      final chapitre = await _bibleVerset.getChapitreBible(
        code: _codeLivreVerset,
        chapitre: _chapitreVerset - 1,
        version: _versionVerset,
      );
      return (
        code: _codeLivreVerset,
        chapitre: _chapitreVerset - 1,
        verset: chapitre.versets.length,
      );
    }
    if (index > 0) {
      final precedent = livres[index - 1];
      final chapitre = await _bibleVerset.getChapitreBible(
        code: precedent.code,
        chapitre: precedent.chapitres,
        version: _versionVerset,
      );
      return (
        code: precedent.code,
        chapitre: precedent.chapitres,
        verset: chapitre.versets.length,
      );
    }
    return null;
  }

  Future<void> _naviguerVerset(bool suivant) async {
    if (_envoi || _chargementVerset || !_versetPret) return;
    final taille = _versetFin - _versetDebut + 1;
    setState(() {
      _chargementVerset = true;
      _erreurVerset = null;
    });
    try {
      final voisin = await _versetVoisin(suivant);
      if (voisin == null) {
        if (!mounted) return;
        setState(() {
          _chargementVerset = false;
          _erreurVerset =
              suivant
                  ? 'Dernier verset de la Bible atteint.'
                  : 'Premier verset de la Bible atteint.';
        });
        return;
      }
      final chapitre = await _bibleVerset.getChapitreBible(
        code: voisin.code,
        chapitre: voisin.chapitre,
        version: _versionVerset,
      );
      final debut =
          suivant
              ? voisin.verset
              : (voisin.verset - taille + 1).clamp(1, voisin.verset);
      final fin =
          suivant
              ? (debut + taille - 1).clamp(debut, chapitre.versets.length)
              : voisin.verset;
      _chargementVerset = false;
      await _chargerPassageVerset(
        codeLivre: voisin.code,
        chapitre: voisin.chapitre,
        debut: debut,
        fin: fin,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chargementVerset = false;
        _erreurVerset = 'Navigation Bible impossible.';
      });
    }
  }

  Future<Uint8List> _rendreVersetPng() async {
    const largeur = 1920.0;
    const hauteur = 1080.0;
    final enregistreur = ui.PictureRecorder();
    final canvas = Canvas(enregistreur);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, largeur, hauteur),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, largeur, 18),
      Paint()..color = _bleu,
    );
    void dessiner(
      String valeur,
      double y,
      double taille,
      FontWeight poids,
      Color couleur,
    ) {
      final peintre = TextPainter(
        text: TextSpan(
          text: valeur,
          style: TextStyle(
            color: couleur,
            fontFamily: 'Inter',
            fontSize: taille,
            fontWeight: poids,
            height: 1.18,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 8,
        ellipsis: '…',
      )..layout(maxWidth: largeur - 240);
      peintre.paint(canvas, Offset((largeur - peintre.width) / 2, y));
    }

    dessiner(_referenceVersetPrete, 120, 76, FontWeight.w800, _bleu);
    dessiner(_texteVerset, 300, 92, FontWeight.w700, _texte);
    dessiner(_nomVersionVerset, 930, 42, FontWeight.w600, _doux);
    final image = await enregistreur.endRecording().toImage(1920, 1080);
    final octets = await image.toByteData(format: ui.ImageByteFormat.png);
    if (octets == null) throw StateError('Image verset impossible.');
    return octets.buffer.asUint8List();
  }

  /// Verset prêt devient média programme, aperçu et envoi TV existants.
  Future<void> _mettreVerset() async {
    if (_referenceVersetPrete.isEmpty || _texteVerset.isEmpty) return;
    try {
      final octets = await _rendreVersetPng();
      if (!mounted) return;
      _video?.dispose();
      _video = null;
      setState(() {
        _octets = octets;
        _nomFichier = 'verset.png';
        _cheminMedia = null;
        _type = 'photo';
        _titre = _referenceVersetPrete;
        _titreControleur.text = _titre;
        _afficherLegende = true;
        _versetActif = true;
        _erreurEnvoi = null;
        _clientUuidCourant = _nouveauClientUuid();
        _signaturePrecharge = '';
        _prechargePret = false;
        _progressionPrecharge = null;
      });
      unawaited(_prechargerMedia());
      _message('Verset prêt · $_referenceVersetPrete');
    } catch (_) {
      if (!mounted) return;
      setState(() => _erreurVerset = 'Image verset impossible. Réessayez.');
    }
  }

  void _retirerVerset() {
    final actif = _versetActif;
    setState(() {
      _referenceVerset.clear();
      _referenceVersetPrete = '';
      _texteVerset = '';
      _codeLivreVerset = '';
      _chapitreVerset = 0;
      _versetDebut = 0;
      _versetFin = 0;
      _erreurVerset = null;
      _versetActif = false;
    });
    if (actif) _retirerMedia();
    _message('Verset retiré');
  }

  Widget _panneauVerset() {
    return Container(
      key: const ValueKey('projection-panneau-verset'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  key: const ValueKey('projection-verset-louis-segond'),
                  label: const Text(
                    'Louis Segond 1910',
                    style: TextStyle(fontSize: 12),
                  ),
                  showCheckmark: false,
                  selected: _versionVerset == 'lsg1910',
                  onSelected:
                      _envoi || _chargementVerset
                          ? null
                          : (_) => _changerVersionVerset('lsg1910'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  key: const ValueKey('projection-verset-king-james'),
                  label: const Text(
                    'King James Version',
                    style: TextStyle(fontSize: 12),
                  ),
                  showCheckmark: false,
                  selected: _versionVerset == 'kjv',
                  onSelected:
                      _envoi || _chargementVerset
                          ? null
                          : (_) => _changerVersionVerset('kjv'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BureauChampReferenceBible(
            key: ValueKey('projection-reference-verset-$_versionVerset'),
            controller: _referenceVerset,
            textFieldKey: const ValueKey('projection-reference-verset'),
            labelText: 'Référence',
            hintText: _versionVerset == 'kjv' ? '1 John 1:1-5' : '1 Jean 1:1-5',
            livres: [
              for (final livre in _livresVerset)
                BureauLivreReference(livre.code, livre.nomCourt, livre.nom),
            ],
            anglais: _versionVerset == 'kjv',
            onChanged: _referenceVersetChangee,
            onReferenceComplete: _chargerReferenceVerset,
          ),
          const SizedBox(height: 10),
          if (_chargementVerset)
            const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Bible en chargement…')),
              ],
            )
          else if (_erreurVerset != null)
            Text(
              _erreurVerset!,
              key: const ValueKey('projection-verset-erreur'),
              style: const TextStyle(
                color: Color(0xFFB3261E),
                fontWeight: FontWeight.w700,
              ),
            )
          else if (_versetPret) ...[
            Text(
              '$_referenceVersetPrete · $_nomVersionVerset',
              key: const ValueKey('projection-verset-pret'),
              style: const TextStyle(
                color: _texte,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _texteVerset,
              key: const ValueKey('projection-verset-texte'),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _texte, height: 1.35),
            ),
          ] else
            const Text(
              'Écrivez la référence, texte automatique.',
              style: TextStyle(color: _doux, fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('projection-verset-precedent'),
                  onPressed:
                      _envoi || _chargementVerset || !_versetPret
                          ? null
                          : () => _naviguerVerset(false),
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Précédent'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('projection-verset-suivant'),
                  onPressed:
                      _envoi || _chargementVerset || !_versetPret
                          ? null
                          : () => _naviguerVerset(true),
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Suivant'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _chargementVerset
                ? 'Précédent et Suivant désactivés, Bible en chargement.'
                : _versetPret
                ? 'Précédent et Suivant déplacent l’intervalle fermé.'
                : 'Précédent et Suivant désactivés, référence Bible requise.',
            style: const TextStyle(color: _doux, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('projection-mettre-verset'),
                  onPressed:
                      _envoi || _chargementVerset || !_versetPret
                          ? null
                          : _mettreVerset,
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Mettre le verset'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('projection-retirer-verset'),
                onPressed:
                    _envoi ||
                            (_referenceVerset.text.isEmpty &&
                                !_versetActif &&
                                _erreurVerset == null)
                        ? null
                        : _retirerVerset,
                icon: const Icon(Icons.close_rounded),
                label: const Text('Retirer'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _versetPret
                ? 'Mettre le verset, aperçu programme, Envoyer ensuite.'
                : 'Mettre le verset désactivé, référence Bible requise.',
            style: const TextStyle(color: _doux, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _choisirFichier([String? typeForce]) async {
    if (_choixEnCours || _envoi) {
      _message(_envoi ? 'Envoi en cours' : 'Choix média en cours');
      return;
    }
    setState(() {
      _choixEnCours = true;
      _erreurEnvoi = null;
    });
    try {
      final resultat = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: switch (typeForce) {
          'image' => const ['jpg', 'jpeg', 'png', 'webp', 'heic'],
          'video' => const ['mp4', 'mov', 'webm', 'm4v'],
          _ => const [
            'jpg',
            'jpeg',
            'png',
            'webp',
            'heic',
            'mp4',
            'mov',
            'webm',
            'm4v',
            'pdf',
            'pptx',
            'ppt',
            'odp',
            'key',
          ],
        },
        withData: true,
      );
      final fichier = resultat?.files.singleOrNull;
      if (!mounted) return;
      if (fichier == null) {
        _message('Aucun média choisi');
        return;
      }
      final octets =
          fichier.bytes != null && fichier.bytes!.isNotEmpty
              ? fichier.bytes
              : await lireFichierLocal(fichier.path);
      if (!mounted) return;
      if (octets == null || octets.isEmpty) {
        setState(
          () => _erreurEnvoi = 'Média illisible. Choisissez un autre fichier.',
        );
        return;
      }
      final typeChoisi = _typeDepuisNom(fichier.name);
      final limiteMo = switch (typeChoisi) {
        'video' => 60,
        'pdf' || 'presentation' => 30,
        _ => 15,
      };
      if (octets.length > limiteMo * 1024 * 1024) {
        setState(
          () =>
              _erreurEnvoi =
                  'Média trop lourd. Maximum $limiteMo Mo pour ce type.',
        );
        return;
      }
      setState(() {
        _octets = octets;
        _nomFichier = fichier.name;
        _cheminMedia = fichier.path;
        _type = _typeDepuisNom(fichier.name);
        // Nom du fichier jamais affiché TV, titre modifiable seulement.
        _titre =
            _type == 'video'
                ? 'Vidéo'
                : _type == 'photo'
                ? 'Image'
                : 'Média';
        _titreControleur.text = _titre;
        _erreurEnvoi = null;
        _versetActif = false;
        _clientUuidCourant = _nouveauClientUuid();
        _signaturePrecharge = '';
        _prechargePret = false;
        _progressionPrecharge = null;
      });
      unawaited(_preparerVideo());
      unawaited(_prechargerMedia());
      _message('Média prêt');
    } catch (_) {
      if (mounted) {
        setState(() => _erreurEnvoi = 'Choix média impossible. Réessayez.');
      }
    } finally {
      if (mounted) setState(() => _choixEnCours = false);
    }
  }

  void _retirerMedia() {
    _video?.dispose();
    _video = null;
    final verset = _versetActif;
    setState(() {
      if (verset) {
        _versetActif = false;
        _referenceVerset.clear();
        _referenceVersetPrete = '';
        _texteVerset = '';
        _codeLivreVerset = '';
        _erreurVerset = null;
      }
      _octets = null;
      _nomFichier = '';
      _cheminMedia = null;
      _titre = '';
      _titreControleur.clear();
      _erreurEnvoi = null;
      _clientUuidCourant = '';
      _signaturePrecharge = '';
      _prechargePret = false;
      _progressionPrecharge = null;
    });
    _message('Média retiré');
  }

  Future<void> _reprendreDemande(DemandeProjectionTablette demande) async {
    if (_recentEnCoursId != null) return;
    if (_sessionId.isEmpty) {
      setState(
        () => _erreurAppairage = 'Appairage requis avant reprise du média.',
      );
      _codeFocus.requestFocus();
      _message('Appairage requis');
      return;
    }
    if (!demande.aContenu) {
      setState(
        () => _erreurEnvoi = 'Média local bureau, reprise tablette impossible.',
      );
      return;
    }
    setState(() {
      _recentEnCoursId = demande.id;
      _erreurEnvoi = null;
    });
    try {
      final api = context.read<AppState>().api;
      Uint8List octets;
      try {
        octets = await api.contenuBinaireDemandeProjectionTablette(demande.id);
      } on ApiException catch (e) {
        if (e.statusCode != 404) rethrow;
        final contenu = await api.contenuDemandeProjectionTablette(demande.id);
        octets = base64Decode('${contenu['contenu_base64'] ?? ''}');
      }
      if (!mounted) return;
      if (octets.isEmpty) {
        setState(() => _erreurEnvoi = 'Média indisponible');
        return;
      }
      setState(() {
        _octets = octets;
        _nomFichier =
            demande.nomFichier.isEmpty ? demande.titre : demande.nomFichier;
        _titre = demande.titre;
        _titreControleur.text = _titre;
        _type = demande.type == 'image' ? 'photo' : demande.type;
        _place = demande.place;
        _versetActif = false;
        _erreurEnvoi = null;
        _clientUuidCourant = _nouveauClientUuid();
        _signaturePrecharge = '';
        _prechargePret = false;
        _progressionPrecharge = null;
      });
      unawaited(_prechargerMedia());
      _message('Média repris');
    } catch (e) {
      if (mounted) setState(() => _erreurEnvoi = _messageErreur(e));
    } finally {
      if (mounted) setState(() => _recentEnCoursId = null);
    }
  }

  String get _mime => switch (_nomFichier.split('.').last.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    'm4v' => 'video/x-m4v',
    'pdf' => 'application/pdf',
    'pptx' =>
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'ppt' => 'application/vnd.ms-powerpoint',
    'odp' => 'application/vnd.oasis.opendocument.presentation',
    'key' => 'application/vnd.apple.keynote',
    _ => 'application/octet-stream',
  };

  String _nouveauClientUuid() =>
      'proj-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(this).abs()}';

  Map<String, dynamic> _manifesteLocalEntree(_EnvoiProjectionFile entree) {
    final etat = context.read<AppState>();
    return {
      'client_uuid': entree.clientUuid,
      'session_id': entree.sessionId,
      'type': entree.type,
      'titre': entree.titre,
      'nom_fichier': entree.nomFichier,
      'place': entree.place,
      'direct': entree.direct,
      'nom': etat.user?.fullName ?? '',
      'role': etat.role ?? '',
      'mime': entree.mime,
      'taille':
          entree.taille > 0
              ? entree.taille
              : entree.octets?.length ?? (entree.contenuBase64.length * 3 ~/ 4),
    };
  }

  Future<void> _prechargerMedia() async {
    if (!_clientLocal.appaire ||
        _octets == null ||
        _clientUuidCourant.isEmpty) {
      return;
    }
    // Signature octets seulement, titre place mis à jour activation.
    final signature = '$_clientUuidCourant|${_octets!.length}';
    if (_signaturePrecharge == signature && _prechargePret) return;
    final entree = _entreeCourante(direct: false, encoder: false);
    if (mounted) {
      setState(() {
        _prechargePret = false;
        _progressionPrecharge = 0;
        _prechargementProgression = 0;
      });
    }
    final ok = await _clientLocal.envoyer(
      requeteId: entree.clientUuid,
      manifeste: _manifesteLocalEntree(entree),
      octets: _octets!,
      priorite: PrioriteProjectionLocale.prechargement,
      surProgression: (valeur) {
        if (mounted) {
          setState(() {
            _progressionPrecharge = valeur;
            _prechargementProgression = valeur;
          });
        }
      },
    );
    // Échec jamais figé, prochain test réseau relance préchargement.
    _signaturePrecharge = ok ? signature : '';
    if (mounted) {
      setState(() {
        _prechargePret = ok;
        _progressionPrecharge = ok ? 1 : null;
        _prechargementProgression = ok ? 1 : 0;
        _majEtatReseau();
      });
    }
  }

  Future<bool> _envoyerLocalEntree(
    _EnvoiProjectionFile entree, {
    void Function(double progression)? surProgression,
  }) async {
    final octets =
        entree.octets ??
        (entree.contenuBase64.isEmpty
            ? null
            : base64Decode(entree.contenuBase64));
    if (!_clientLocal.appaire || octets == null || octets.isEmpty) {
      return false;
    }
    try {
      final ok = await _clientLocal.envoyer(
        requeteId: entree.clientUuid,
        manifeste: _manifesteLocalEntree(entree),
        octets: octets,
        priorite:
            entree.direct
                ? PrioriteProjectionLocale.urgente
                : PrioriteProjectionLocale.normale,
        surProgression: surProgression,
      );
      _localOk = ok;
      return ok;
    } catch (_) {
      _localOk = false;
      return false;
    }
  }

  Future<bool> _mettreEnFile(_EnvoiProjectionFile entreeBrute) async {
    final entree =
        entreeBrute.contenuBase64.isEmpty && entreeBrute.octets != null
            ? entreeBrute.copie(
              contenuBase64: base64Encode(entreeBrute.octets!),
            )
            : entreeBrute;
    final i = _file.indexWhere((e) => e.clientUuid == entree.clientUuid);
    setState(() {
      if (i < 0) {
        _file.add(entree);
      } else {
        _file[i] = entree;
      }
      _messageFile = '${_file.length} en file, reprise automatique';
      _majEtatReseau();
    });
    final ok = await _sauverFile();
    if (!ok && mounted) {
      setState(() {
        _messageFile = 'File impossible, média gardé à l’écran';
        _erreurEnvoi = 'File impossible sur cet appareil. Média gardé.';
      });
    }
    return ok;
  }

  Future<void> _retirerFile(String clientUuid) async {
    setState(() {
      _file.removeWhere((e) => e.clientUuid == clientUuid);
      _messageFile = _file.isEmpty ? 'File vide' : '${_file.length} en file';
      _majEtatReseau();
    });
    await _sauverFile();
    _message('Envoi retiré de la file');
  }

  _EnvoiProjectionFile _entreeCourante({
    required bool direct,
    bool encoder = true,
  }) {
    if (_clientUuidCourant.isEmpty) {
      _clientUuidCourant = _nouveauClientUuid();
    }
    return _EnvoiProjectionFile(
      clientUuid: _clientUuidCourant,
      sessionId: _sessionId,
      type: _type,
      titre:
          _versetActif
              ? (_titreControleur.text.trim().isEmpty
                  ? _referenceVersetPrete
                  : _titreControleur.text.trim())
              : !_afficherLegende || _titreControleur.text.trim().isEmpty
              ? (_type == 'video' ? 'Vidéo' : 'Image')
              : _titreControleur.text.trim(),
      nomFichier: _nomFichier,
      mime: _mime,
      place: _place,
      direct: direct,
      taille: _octets!.length,
      octets: _octets,
      contenuBase64: encoder ? base64Encode(_octets!) : '',
      endpointLocal: _endpointLocal,
      jetonLocal: _jetonLocal,
      localRecu: false,
      creeLe: DateTime.now(),
    );
  }

  Future<void> _ajouterAFile() async {
    if (_ajoutFileEnCours || _envoi) {
      _message(_envoi ? _phaseEnvoi : 'Ajout file en cours…');
      return;
    }
    if (_sessionId.isEmpty) {
      setState(() => _erreurAppairage = 'Appairage requis avant file.');
      _codeFocus.requestFocus();
      _message('Appairage requis');
      return;
    }
    if (_octets == null) {
      setState(() => _erreurEnvoi = 'Média requis avant file.');
      _message('Média requis');
      return;
    }
    final deja = _file.indexWhere(
      (e) =>
          e.clientUuid == _clientUuidCourant && _clientUuidCourant.isNotEmpty,
    );
    if (deja >= 0) {
      _message('Déjà en file · position ${deja + 1}');
      return;
    }
    setState(() {
      _ajoutFileEnCours = true;
      _erreurEnvoi = null;
    });
    try {
      final entree = _entreeCourante(direct: _directEffectif);
      final ok = await _mettreEnFile(entree);
      if (!mounted) return;
      if (!ok) return;
      final position =
          _file.indexWhere((e) => e.clientUuid == entree.clientUuid) + 1;
      setState(() {
        _octets = null;
        _nomFichier = '';
        _titre = '';
        _clientUuidCourant = '';
        _messageFile = '${_file.length} en file, reprise automatique';
      });
      _message('Ajouté à la file · position $position');
      if (_internetOk == true || _localOk == true) {
        unawaited(_rejouerFile());
      }
    } finally {
      if (mounted) setState(() => _ajoutFileEnCours = false);
    }
  }

  Future<void> _deplacerFile(String clientUuid, int delta) async {
    final i = _file.indexWhere((e) => e.clientUuid == clientUuid);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= _file.length) {
      _message(i == 0 ? 'Déjà en premier' : 'Déjà en dernier');
      return;
    }
    setState(() {
      final entree = _file.removeAt(i);
      _file.insert(j, entree);
      _messageFile = '${_file.length} en file, reprise automatique';
    });
    await _sauverFile();
    _message('File · position ${j + 1}');
  }

  Future<void> _rejouerFile({bool manuel = false}) async {
    if (_fileEnCours || _file.isEmpty || !mounted) {
      if (manuel && _file.isEmpty) _message('File vide');
      return;
    }
    setState(() {
      _fileEnCours = true;
      _messageFile = 'Reprise file…';
    });
    var envoyees = 0;
    final api = context.read<AppState>().api;
    try {
      for (final initiale in List<_EnvoiProjectionFile>.from(_file)) {
        var entree = initiale;
        if (!entree.localRecu && _clientLocal.appaire) {
          if (await _testerLocal()) {
            if (mounted) {
              setState(() {
                _messageFile = 'Envoi local direct…';
                _majEtatReseau();
              });
            }
            if (await _envoyerLocalEntree(entree)) {
              entree = entree.copie(localRecu: true);
              final i = _file.indexWhere(
                (e) => e.clientUuid == entree.clientUuid,
              );
              if (i >= 0) _file[i] = entree;
              await _sauverFile();
            }
          }
        }
        if (_internetOk != true) {
          final internet = await _charger(silencieux: true);
          if (!internet) break;
        }
        try {
          await api.creerDemandeProjectionTablette({
            'session_id': _sessionId.isNotEmpty ? _sessionId : entree.sessionId,
            'type': entree.type,
            'titre': entree.titre,
            'nom_fichier': entree.nomFichier,
            'mime': entree.mime,
            'taille':
                entree.taille > 0
                    ? entree.taille
                    : entree.octets?.length ??
                        (entree.contenuBase64.length * 3 ~/ 4),
            'place': entree.place,
            'transport': entree.localRecu ? 'local' : 'internet',
            'direct': entree.direct,
            'client_uuid': entree.clientUuid,
            if (!entree.localRecu) 'contenu_base64': entree.contenuBase64,
          });
          _file.removeWhere((e) => e.clientUuid == entree.clientUuid);
          await _sauverFile();
          envoyees++;
        } catch (e) {
          if (_estHorsLigne(e)) {
            _internetOk = false;
            break;
          }
          final i = _file.indexWhere((x) => x.clientUuid == entree.clientUuid);
          if (i >= 0) {
            _file[i] = entree.copie(erreur: _messageErreur(e));
            await _sauverFile();
          }
          break;
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _fileEnCours = false;
          _majEtatReseau();
          _messageFile =
              _file.isEmpty
                  ? (envoyees > 0 ? 'File envoyée' : 'File vide')
                  : _file.first.erreur ??
                      '${_file.length} en file, reprise automatique';
        });
      }
    }
    if (envoyees > 0) {
      _message('File envoyée');
      await _charger(silencieux: true);
    } else if (manuel && _file.isNotEmpty) {
      _message(_messageFile ?? 'File gardée, reprise automatique');
    }
  }

  Future<void> _envoyer({required bool direct}) async {
    if (_envoi) return;
    if (_sessionId.isEmpty) {
      setState(() => _erreurAppairage = 'Appairage requis avant envoi.');
      _codeFocus.requestFocus();
      _message('Appairage requis');
      return;
    }
    if (_octets == null) {
      setState(() => _erreurEnvoi = 'Média requis avant envoi.');
      _message('Média requis');
      return;
    }
    if (direct) {
      final confirme = await showDialog<bool>(
        context: context,
        builder:
            (dialogue) => AlertDialog(
              title: const Text('Projeter'),
              content: const Text('Télévision directe ?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogue, false),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  key: const ValueKey('projection-confirmer-direct'),
                  onPressed: () => Navigator.pop(dialogue, true),
                  child: const Text('Projeter'),
                ),
              ],
            ),
      );
      if (confirme != true) {
        _message('Projection annulée');
        return;
      }
    }
    if (!mounted) return;
    var entree = _entreeCourante(direct: direct, encoder: false);
    setState(() {
      _envoi = true;
      _progression = 0.02;
      _phaseEnvoi = 'Test régie…';
      _erreurEnvoi = null;
    });
    try {
      final localJoignable = await _testerLocal();
      if (!mounted) return;
      setState(_majEtatReseau);
      if (localJoignable) {
        setState(() {
          _progression = _prechargePret ? 0.8 : 0.05;
          _phaseEnvoi =
              _prechargePret
                  ? 'Cache régie, activation…'
                  : 'Envoi local direct…';
        });
        if (await _envoyerLocalEntree(
          entree,
          surProgression: (progression) {
            if (!mounted) return;
            setState(() {
              _progression = 0.05 + progression * 0.75;
              _phaseEnvoi = 'Envoi local ${(progression * 100).round()} %';
            });
          },
        )) {
          entree = entree.copie(localRecu: true);
        } else {
          _localOk = false;
          setState(() {
            _progression = 0.08;
            _phaseEnvoi = 'Bascule Internet secours…';
            _majEtatReseau();
          });
        }
      } else {
        setState(() {
          _progression = 0.05;
          _phaseEnvoi = 'Internet secours…';
        });
      }
      if (!mounted) return;
      setState(() {
        _progression = entree.localRecu ? 0.85 : 0.08;
        _phaseEnvoi =
            entree.localRecu ? 'Enregistrement régie…' : 'Envoi Internet…';
      });
      final corps = <String, dynamic>{
        'session_id': entree.sessionId,
        'type': entree.type,
        'titre': entree.titre,
        'nom_fichier': entree.nomFichier,
        'mime': entree.mime,
        'taille': _octets!.length,
        'place': entree.place,
        'transport': entree.localRecu ? 'local' : 'internet',
        'direct': entree.direct,
        'client_uuid': entree.clientUuid,
      };
      if (entree.localRecu) {
        await context.read<AppState>().api.creerDemandeProjectionTablette(
          corps,
        );
      } else {
        await context
            .read<AppState>()
            .api
            .creerDemandeProjectionTabletteBinaire(
              corps,
              _octets!,
              surProgression: (progression) {
                if (mounted) {
                  setState(() {
                    _progression = 0.08 + progression * 0.9;
                    _phaseEnvoi =
                        'Envoi Internet ${(progression * 100).round()} %';
                  });
                }
              },
            );
      }
      if (!mounted) return;
      _internetOk = true;
      setState(() {
        _progression = 1;
        _phaseEnvoi =
            entree.localRecu ? 'Envoyé local direct' : 'Envoyé Internet';
        _clientUuidCourant = '';
        _majEtatReseau();
      });
      _message(
        entree.localRecu ? 'Envoyé local direct' : 'Envoyé Internet secours',
      );
      await _charger(silencieux: true);
    } catch (e) {
      if (!mounted) return;
      if (_estHorsLigne(e)) {
        _internetOk = false;
        final enFile = await _mettreEnFile(entree);
        if (!mounted) return;
        setState(() {
          _progression = 1;
          _phaseEnvoi = enFile ? 'En file, reprise automatique' : 'Média gardé';
          _erreurEnvoi = enFile ? null : _erreurEnvoi;
          _majEtatReseau();
        });
        if (enFile) _message('Hors ligne, média en file');
      } else {
        setState(() {
          _phaseEnvoi = 'Envoi impossible';
          _erreurEnvoi = _messageErreur(e);
        });
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<bool> _creerSessionRegie() async {
    if (_creationQrEnCours) return false;
    setState(() {
      _creationQrEnCours = true;
      _erreurRegie = null;
    });
    final api = context.read<AppState>().api;
    try {
      if (widget.bureau &&
          (_serveurLocal.appairage == null ||
              _serveurLocal.appairage!.expire)) {
        await _serveurLocal.renouvelerAppairage().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
      }
      final session = await api.creerSessionProjectionTablette();
      if (!mounted) return false;
      setState(() => _appairageRegie = session);
      if (!widget.bureau) _message('QR régie prêt, 5 minutes');
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _erreurRegie = _messageErreur(e));
        _message(_messageErreur(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _creationQrEnCours = false);
    }
  }

  String get _qrRegie => jsonEncode({
    'type': 'esystem-projection-tablette',
    'jeton': _appairageRegie?.jeton ?? '',
    'code': _appairageRegie?.code ?? '',
    'local': _serveurLocal.endpoint,
    ...?_serveurLocal.appairage?.toJson(),
  });

  Future<MediaProjectionTablette?> _preparerMedia(
    DemandeProjectionTablette demande,
  ) {
    final cle =
        demande.clientUuid.isNotEmpty
            ? 'client-${demande.clientUuid}'
            : demande.id;
    final api = context.read<AppState>().api;
    return _mediasPrepares.putIfAbsent(cle, () async {
      try {
        var chemin = demande.cheminLocal;
        if (chemin.isEmpty && demande.clientUuid.isNotEmpty) {
          chemin = _cheminsLocauxParClient[demande.clientUuid] ?? '';
        }
        if (chemin.isEmpty && demande.type != 'presentation') {
          chemin =
              await cheminCacheProjection(demande.id, demande.nomFichier) ?? '';
        }
        var texte = '';
        Uint8List? octets;
        if (chemin.isNotEmpty &&
            (demande.type == 'pdf' || demande.type == 'presentation')) {
          octets = lireFichierLocalSync(chemin);
        }
        if (chemin.isEmpty && demande.aContenu) {
          try {
            octets = await api.contenuBinaireDemandeProjectionTablette(
              demande.id,
            );
          } on ApiException catch (e) {
            if (e.statusCode != 404) rethrow;
            final contenu = await api.contenuDemandeProjectionTablette(
              demande.id,
            );
            octets = base64Decode('${contenu['contenu_base64'] ?? ''}');
          }
          if (octets.isNotEmpty) {
            chemin =
                await ecrireFichierCacheProjection(
                  demande.id,
                  demande.nomFichier,
                  octets,
                ) ??
                '';
          }
        }
        if (demande.type == 'pdf' && octets != null && octets.isNotEmpty) {
          await for (final page in Printing.raster(octets, dpi: 192)) {
            final png = await page.toPng();
            chemin =
                await ecrireFichierCacheProjection(
                  '${demande.id}-pdf',
                  '${demande.titre}.png',
                  png,
                ) ??
                chemin;
            break;
          }
        }
        if (demande.type == 'presentation' &&
            octets != null &&
            octets.isNotEmpty) {
          texte = _textePresentation(octets);
        }
        if (chemin.isEmpty && texte.isEmpty) return null;
        return MediaProjectionTablette(
          titre: demande.titre,
          type: demande.type,
          chemin: chemin,
          place: demande.place,
          texte: texte,
          demandeId: demande.id,
          statut: demande.statut,
          direct: demande.direct,
        );
      } catch (e) {
        _echecsPreparation[cle] = DateTime.now();
        if (mounted) {
          setState(() {
            _receptionErreur = _messageErreur(e);
            _receptionEtat = 'Réception impossible, reprise automatique';
            _erreurRegie = _messageErreur(e);
          });
        }
        return null;
      }
    });
  }

  Future<void> _mediaAutomatique(DemandeProjectionTablette demande) async {
    if (mounted) {
      setState(() {
        _receptionEtat = 'Reçu · préparation aperçu…';
        _receptionErreur = null;
      });
    }
    final media = await _preparerMedia(demande);
    if (!mounted || media == null) return;
    final pret = MediaProjectionTablette(
      titre: media.titre,
      type: media.type,
      chemin: media.chemin,
      place: media.place,
      texte: media.texte,
      demandeId: demande.id,
      statut: demande.statut,
      direct: demande.direct,
      sequence: ++_sequenceMedia,
    );
    setState(() {
      _receptionEtat =
          demande.statut == 'en_attente'
              ? 'Reçu · aperçu prêt, validation régie'
              : 'Reçu · aperçu prêt';
      _receptionErreur = null;
    });
    (widget.onMediaAutomatique ?? widget.onProjeter)?.call(pret);
  }

  Future<bool> _projeterDemande(DemandeProjectionTablette demande) async {
    if (widget.onProjeter == null && widget.onMediaAutomatique == null) {
      final ok = await _majDemande(demande, 'validee');
      if (ok) _message('Demande validée, régie bureau projettera');
      return ok;
    }
    if (mounted) {
      setState(() {
        _receptionEtat = 'Préparation télévision…';
        _receptionErreur = null;
      });
    }
    final media = await _preparerMedia(demande);
    if (!mounted || media == null) return false;
    setState(() {
      _enDirect = demande;
      _receptionEtat = 'Télévision automatique';
    });
    widget.onProjeter?.call(
      MediaProjectionTablette(
        titre: media.titre,
        type: media.type,
        chemin: media.chemin,
        place: media.place,
        texte: media.texte,
        demandeId: demande.id,
        statut: 'projetee',
        direct: true,
        sequence: ++_sequenceMedia,
      ),
    );
    if (!widget.bureau) _message('Projection télévision lancée');
    if (!demande.id.startsWith('local-')) {
      try {
        await context.read<AppState>().api.majDemandeProjectionTablette(
          demande.id,
          {'statut': 'projetee', 'place': demande.place},
        );
        await _charger(silencieux: true);
      } catch (e) {
        if (mounted) {
          setState(() {
            _erreurRegie = _messageErreur(e);
            _receptionErreur = 'Projeté, statut non enregistré';
          });
          _message('Projeté, statut non enregistré');
        }
        return false;
      }
    }
    return true;
  }

  String _textePresentation(Uint8List octets) {
    try {
      final archive = ZipDecoder().decodeBytes(octets);
      final diapos =
          archive.files
              .where(
                (f) =>
                    f.name.startsWith('ppt/slides/slide') &&
                    f.name.endsWith('.xml'),
              )
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      final textes = <String>[];
      for (final diapo in diapos) {
        final xml = utf8.decode(diapo.content as List<int>);
        final morceaux = RegExp(r'<a:t>([^<]+)</a:t>')
            .allMatches(xml)
            .map((m) => m.group(1) ?? '')
            .where((t) => t.trim().isNotEmpty)
            .join(' ');
        if (morceaux.isNotEmpty) textes.add(morceaux);
      }
      return textes.join('\n\n');
    } catch (_) {
      return '';
    }
  }

  void _remplacerDemandeLocale(DemandeProjectionTablette demande) {
    final data = _data;
    if (data == null) return;
    _data = ProjectionTabletteData(
      demandes: [
        for (final d in data.demandes) d.id == demande.id ? demande : d,
      ],
      sessions: data.sessions,
      journal: data.journal,
      directPasteur: data.directPasteur,
      directAutorise: data.directAutorise,
      role: data.role,
    );
  }

  Future<bool> _majDemande(
    DemandeProjectionTablette demande,
    String statut,
  ) async {
    if (_actionDemandeId != null) return false;
    setState(() {
      _actionDemandeId = demande.id;
      _erreurRegie = null;
    });
    try {
      if (demande.id.startsWith('local-')) {
        setState(() {
          final i = _locales.indexWhere((d) => d.id == demande.id);
          if (i >= 0) _locales[i] = demande.copie(statut: statut);
        });
      } else {
        final maj = await context
            .read<AppState>()
            .api
            .majDemandeProjectionTablette(demande.id, {'statut': statut});
        if (!mounted) return false;
        setState(() => _remplacerDemandeLocale(maj));
        await _charger(silencieux: true);
      }
      _message(switch (statut) {
        'refusee' => 'Demande refusée',
        'plus_tard' => 'Demande gardée pour plus tard',
        'en_attente' => 'Demande remise en file',
        'validee' => 'Demande validée',
        'terminee' => 'Projection terminée',
        _ => 'Demande mise à jour',
      });
      _notifierAttente();
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _erreurRegie = _messageErreur(e));
        _message(_messageErreur(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _actionDemandeId = null);
    }
  }

  Future<void> _refuserDemande(DemandeProjectionTablette demande) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Refuser'),
            content: Text(_titrePropre(demande.titre)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogue, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: ValueKey('projection-confirmer-refus-${demande.id}'),
                onPressed: () => Navigator.pop(dialogue, true),
                child: const Text('Refuser'),
              ),
            ],
          ),
    );
    if (confirme == true) {
      await _majDemande(demande, 'refusee');
    } else {
      _message('Refus annulé');
    }
  }

  Future<void> _actionProjeterDemande(
    DemandeProjectionTablette demande, {
    VoidCallback? fermer,
  }) async {
    if (_actionDemandeId != null) return;
    setState(() {
      _actionDemandeId = demande.id;
      _erreurRegie = null;
    });
    try {
      final ok = await _projeterDemande(demande);
      if (ok) fermer?.call();
    } finally {
      if (mounted) setState(() => _actionDemandeId = null);
    }
  }

  String _titrePropre(String brut) {
    var titre = brut.trim().replaceAll(RegExp(r'\.[^.]+$'), '');
    final uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    final technique = RegExp(r'^[0-9a-fA-F_-]{16,}$');
    if (titre.isEmpty || uuid.hasMatch(titre) || technique.hasMatch(titre)) {
      return 'Média';
    }
    return titre.replaceAll('_', ' ');
  }

  String _statutCourt(String statut) => switch (statut) {
    'en_attente' => 'En attente',
    'plus_tard' => 'Plus tard',
    'validee' => 'Validée',
    'projetee' => 'Projetée',
    'refusee' => 'Refusée',
    'terminee' => 'Terminée',
    _ => 'En attente',
  };

  IconData _iconeType(String type) => switch (type) {
    'video' => Icons.videocam_rounded,
    'pdf' => Icons.picture_as_pdf_rounded,
    'presentation' => Icons.slideshow_rounded,
    _ => Icons.photo_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final largeur = MediaQuery.of(context).size.width;
    final telephone = !widget.bureau && largeur < 700;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: _bleu),
        chipTheme: const ChipThemeData(
          selectedColor: Color(0xFFD6E8F7),
          backgroundColor: Colors.white,
          side: BorderSide(color: _bordure),
          labelStyle: TextStyle(
            color: _texte,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _bleu,
            foregroundColor: Colors.white,
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: _fond,
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => _testerReseau(silencieux: true),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                telephone ? 14 : 24,
                12,
                telephone ? 14 : 24,
                telephone ? 112 : 28,
              ),
              children: [
                if (!widget.integre) _entete(data),
                if (widget.bureau &&
                    (_receptionEtat.isNotEmpty ||
                        _receptionErreur != null)) ...[
                  const SizedBox(height: 8),
                  Container(
                    key: const ValueKey('projection-reception-etat'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _bordure),
                    ),
                    child: Row(
                      children: [
                        if (_receptionEtat.contains('préparation') ||
                            _receptionEtat.contains('Préparation'))
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            _receptionErreur == null
                                ? Icons.check_circle_rounded
                                : Icons.error_outline_rounded,
                            color: _bleu,
                            size: 20,
                          ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            _receptionErreur ?? _receptionEtat,
                            style: const TextStyle(
                              color: _texte,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_receptionErreur != null)
                          TextButton(
                            key: const ValueKey('projection-reception-reprise'),
                            onPressed: () => _charger(silencieux: true),
                            child: const Text('Reprendre'),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (_chargement)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_erreur != null)
                  _carte(
                    child: Column(
                      children: [
                        const Icon(Icons.wifi_off_rounded, color: _doux),
                        const SizedBox(height: 8),
                        Text(
                          _erreur!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _texte),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          key: const ValueKey('projection-reessayer'),
                          onPressed:
                              _testReseauEnCours ? null : () => _testerReseau(),
                          icon:
                              _testReseauEnCours
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                  : const Icon(Icons.refresh_rounded),
                          label: Text(
                            _testReseauEnCours ? 'Test…' : 'Réessayer',
                          ),
                        ),
                      ],
                    ),
                  )
                else if (data != null)
                  if (!_peutEnvoyer && !widget.bureau)
                    _accesRefuse()
                  else if (widget.integre)
                    _integre(data)
                  else if (telephone)
                    _tablette(data)
                  else if (largeur >= 1000)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _tablette(data)),
                        const SizedBox(width: 16),
                        Expanded(child: _regie(data)),
                        const SizedBox(width: 16),
                        Expanded(child: _television(data)),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ongletsMobile(),
                        const SizedBox(height: 12),
                        switch (_onglet) {
                          1 => _regie(data),
                          2 => _television(data),
                          _ => _tablette(data),
                        },
                      ],
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _preparerVideo() async {
    await _video?.dispose();
    _video = null;
    if (_type != 'video' || _cheminMedia == null || kIsWeb) return;
    final fichier = fichierLocalVideo(_cheminMedia);
    if (fichier == null) return;
    try {
      final controleur = VideoPlayerController.file(fichier as dynamic);
      await controleur.initialize();
      if (!mounted) {
        await controleur.dispose();
        return;
      }
      setState(() => _video = controleur);
    } catch (_) {
      // Aperçu vidéo indisponible, envoi gardé.
    }
  }

  Widget _integre(ProjectionTabletteData data) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _diffusion(data),
      const SizedBox(height: 12),
      _tablette(data),
      if (_peutRegie) ...[
        const SizedBox(height: 12),
        ExpansionTile(
          key: const ValueKey('projection-programme-regie'),
          title: const Text('Programme'),
          children: [_regieContenu(data)],
        ),
      ],
      const SizedBox(height: 12),
      ExpansionTile(
        key: const ValueKey('projection-outils-rares'),
        title: const Text('Outils rares'),
        children: [_television(data)],
      ),
    ],
  );

  Widget _diffusion(ProjectionTabletteData data) {
    final demandes = [..._locales, ...data.demandes];
    final aLecran =
        _ecranNoirActif
            ? 'Écran noir'
            : _enDirect != null
            ? _titrePropre(_enDirect!.titre)
            : demandes
                    .where((d) => d.statut == 'projetee')
                    .map((d) => _titrePropre(d.titre))
                    .firstOrNull ??
                'Rien';
    final apercu =
        _octets != null
            ? (_afficherLegende && _titreControleur.text.trim().isNotEmpty
                ? _titreControleur.text.trim()
                : _typeLibelle)
            : demandes
                    .where(
                      (d) => d.statut == 'validee' || d.statut == 'en_attente',
                    )
                    .map((d) => _titrePropre(d.titre))
                    .firstOrNull ??
                'Rien';
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.monitor_rounded, color: _bleu),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'À l’écran · $aLecran',
                  key: const ValueKey('projection-a-lecran'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _texte,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _pastilleStatut(
                _reseauIcone,
                _reseauLibelle,
                actif: _localOk == true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Aperçu suivant · $apercu',
            key: const ValueKey('projection-apercu-suivant'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _doux, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('projection-ecran-noir'),
                onPressed: _ecranNoirActif ? null : _confirmerEcranNoir,
                icon: const Icon(Icons.dark_mode_rounded, size: 18),
                label: const Text('Écran noir'),
              ),
              if (_ecranNoirActif) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const ValueKey('projection-reprendre-ecran'),
                  onPressed: () {
                    setState(() => _ecranNoirActif = false);
                    _message('Écran repris');
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Reprendre'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmerEcranNoir() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Écran noir'),
            content: const Text('Masquer la télévision ?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogue, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('projection-confirmer-noir'),
                onPressed: () => Navigator.pop(dialogue, true),
                child: const Text('Écran noir'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _ecranNoirActif = true);
    widget.onEcranNoir?.call();
    _message('Écran noir télévision');
  }

  Widget _entete(ProjectionTabletteData? data) {
    final attente =
        (data == null
            ? 0
            : [
              ..._locales,
              ...data.demandes,
            ].where((d) => d.statut == 'en_attente').length) +
        _file.length;
    return Row(
      children: [
        if (Navigator.of(context).canPop())
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Retour'),
          ),
        const Expanded(
          child: Text(
            'Projection',
            maxLines: 1,
            style: TextStyle(
              color: _texte,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('projection-details'),
          tooltip: 'Réglages projection',
          onPressed: () => _details(data ?? const ProjectionTabletteData()),
          icon: Badge(
            isLabelVisible: attente > 0,
            label: Text('$attente'),
            child: const Icon(Icons.more_vert_rounded, color: _texte),
          ),
        ),
      ],
    );
  }

  Widget _accesRefuse() => _carte(
    child: Column(
      children: [
        const Icon(Icons.lock_rounded, color: _bleu, size: 34),
        const SizedBox(height: 10),
        const Text(
          'Projection réservée',
          style: TextStyle(
            color: _texte,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$_roleLibelle · envoi non autorisé',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _doux),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          key: const ValueKey('projection-voir-permissions'),
          onPressed: () => _details(_data ?? const ProjectionTabletteData()),
          icon: const Icon(Icons.lock_open_rounded),
          label: const Text('Voir permissions'),
        ),
      ],
    ),
  );

  Widget _marquePermission(bool ok) => Icon(
    ok ? Icons.check_circle_rounded : Icons.close_rounded,
    size: 20,
    color: ok ? _bleu : const Color(0xFF9AA9B5),
  );

  Widget _titreSection(String titre) => Text(
    titre,
    style: const TextStyle(
      color: _texte,
      fontSize: 15,
      fontWeight: FontWeight.w800,
    ),
  );

  Future<void> _basculerDirect(bool valeur) async {
    if (_directEnCours) return;
    setState(() {
      _directEnCours = true;
      _erreurRegie = null;
    });
    try {
      await context.read<AppState>().api.reglagesProjectionTablette(valeur);
      await _charger(silencieux: true);
      _message(valeur ? 'Direct pasteur activé' : 'Direct pasteur désactivé');
    } catch (e) {
      if (mounted) {
        setState(() => _erreurRegie = _messageErreur(e));
        _message(_messageErreur(e));
      }
    } finally {
      if (mounted) setState(() => _directEnCours = false);
    }
  }

  Future<void> _revoquerSession(SessionProjectionTablette session) async {
    if (_revocationId != null) return;
    setState(() {
      _revocationId = session.id;
      _erreurRegie = null;
    });
    try {
      await context.read<AppState>().api.revoquerSessionProjectionTablette(
        session.id,
      );
      await _charger(silencieux: true);
      _message('Session fermée');
    } catch (e) {
      if (mounted) {
        setState(() => _erreurRegie = _messageErreur(e));
        _message(_messageErreur(e));
      }
    } finally {
      if (mounted) setState(() => _revocationId = null);
    }
  }

  Future<void> _details(ProjectionTabletteData dataInitiale) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (sheet) => StatefulBuilder(
            builder: (sheet, setSheet) {
              final data = _data ?? dataInitiale;
              final demandes = [..._locales, ...data.demandes];
              final attente =
                  demandes.where((d) => d.statut == 'en_attente').length;
              return SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(sheet).size.height * 0.88,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Color(0xFFD6E8F7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.monitor_rounded,
                              color: _bleu,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Projection',
                              style: TextStyle(
                                color: _texte,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(_roleLibelle),
                          ),
                          IconButton(
                            tooltip: 'Fermer',
                            onPressed: () => Navigator.of(sheet).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(child: _titreSection('Réseau automatique')),
                          Chip(
                            key: const ValueKey('projection-etat-reseau'),
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(_reseauIcone, size: 16, color: _bleu),
                            label: Text(_reseauLibelle),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F8FB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _bordure),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(_reseauIcone, color: _bleu, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _messageReseau,
                                        style: const TextStyle(
                                          color: _texte,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        _sessionId.isEmpty
                                            ? 'À appairer${_dernierTestReseau == null ? '' : ' · test ${_dernierTestReseau!.hour.toString().padLeft(2, '0')}:${_dernierTestReseau!.minute.toString().padLeft(2, '0')}:${_dernierTestReseau!.second.toString().padLeft(2, '0')}'}'
                                            : _sessionVerifiee
                                            ? 'Session vérifiée${_dernierTestReseau == null ? '' : ' · test ${_dernierTestReseau!.hour.toString().padLeft(2, '0')}:${_dernierTestReseau!.minute.toString().padLeft(2, '0')}:${_dernierTestReseau!.second.toString().padLeft(2, '0')}'}'
                                            : 'Session gardée, test requis',
                                        style: const TextStyle(
                                          color: _doux,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                FilledButton.icon(
                                  key: const ValueKey(
                                    'projection-tester-regie',
                                  ),
                                  onPressed:
                                      _testReseauEnCours
                                          ? null
                                          : () async {
                                            final test = _testerReseau();
                                            if (sheet.mounted) {
                                              setSheet(() {});
                                            }
                                            await test;
                                            if (sheet.mounted) {
                                              setSheet(() {});
                                            }
                                          },
                                  icon:
                                      _testReseauEnCours
                                          ? const SizedBox(
                                            width: 17,
                                            height: 17,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                          : const Icon(
                                            Icons.network_check_rounded,
                                            size: 18,
                                          ),
                                  label: Text(
                                    _testReseauEnCours ? 'Test…' : 'Tester',
                                  ),
                                ),
                              ],
                            ),
                            if (_file.isNotEmpty) ...[
                              const Divider(height: 22),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'File hors ligne · ${_file.length}',
                                      style: const TextStyle(
                                        color: _texte,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    key: const ValueKey(
                                      'projection-envoyer-file',
                                    ),
                                    onPressed:
                                        _fileEnCours
                                            ? null
                                            : () async {
                                              await _rejouerFile(manuel: true);
                                              if (sheet.mounted) {
                                                setSheet(() {});
                                              }
                                            },
                                    icon:
                                        _fileEnCours
                                            ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.cloud_upload_rounded,
                                            ),
                                    label: Text(
                                      _fileEnCours ? 'Envoi…' : 'Envoyer file',
                                    ),
                                  ),
                                ],
                              ),
                              for (final (indexFile, entree) in _file.indexed)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    _iconeType(entree.type),
                                    color: _bleu,
                                  ),
                                  title: Text(
                                    '${indexFile + 1}. ${_titrePropre(entree.titre)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    entree.erreur ??
                                        (entree.localRecu
                                            ? 'Local reçu, trace en attente'
                                            : 'Reprise automatique'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    key: ValueKey(
                                      'projection-retirer-file-${entree.clientUuid}',
                                    ),
                                    tooltip: 'Retirer file',
                                    onPressed: () async {
                                      await _retirerFile(entree.clientUuid);
                                      if (sheet.mounted) setSheet(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                                ),
                            ] else if (_messageFile != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _messageFile!,
                                style: const TextStyle(color: _doux),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              _clientLocal.appaire
                                  ? _clientLocal.mesures.libelle
                                  : 'Local chiffré, Wi-Fi église, Internet, file hors ligne.',
                              style: const TextStyle(
                                color: _doux,
                                fontSize: 12,
                              ),
                            ),
                            if (widget.bureau) ...[
                              const SizedBox(height: 4),
                              Text(
                                _mesuresReception.libelle,
                                key: const ValueKey(
                                  'projection-mesures-reception',
                                ),
                                style: const TextStyle(
                                  color: _doux,
                                  fontSize: 12,
                                ),
                              ),
                              if (_mesuresReception.progression != null) ...[
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  key: const ValueKey(
                                    'projection-progression-reception',
                                  ),
                                  value: _mesuresReception.progression,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ],
                            ],
                            if (widget.bureau) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    key: const ValueKey(
                                      'projection-point-acces-windows',
                                    ),
                                    onPressed: () async {
                                      final ok = await launchUrl(
                                        Uri.parse(
                                          'ms-settings:network-mobilehotspot',
                                        ),
                                      );
                                      if (!ok) {
                                        _message(
                                          'Réglages point d’accès indisponibles',
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.wifi_tethering),
                                    label: const Text('Point d’accès régie'),
                                  ),
                                  OutlinedButton.icon(
                                    key: const ValueKey(
                                      'projection-renouveler-qr-local',
                                    ),
                                    onPressed: () async {
                                      await _serveurLocal.renouvelerAppairage();
                                      if (mounted) setState(() {});
                                      if (sheet.mounted) setSheet(() {});
                                      _message(
                                        _serveurLocal.appairage == null
                                            ? 'Aucun réseau local détecté'
                                            : 'Nouveau QR local prêt',
                                      );
                                    },
                                    icon: const Icon(Icons.qr_code_2_rounded),
                                    label: const Text('Nouveau QR local'),
                                  ),
                                ],
                              ),
                              if (_serveurLocal.interfaces.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                for (final interface
                                    in _serveurLocal.interfaces)
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      interface.pointAcces
                                          ? Icons.wifi_tethering
                                          : Icons.wifi_rounded,
                                      color: _bleu,
                                    ),
                                    title: Text(interface.libelle),
                                    trailing:
                                        _serveurLocal.endpoint.contains(
                                              interface.adresse,
                                            )
                                            ? const Icon(
                                              Icons.check_circle_rounded,
                                              color: _bleu,
                                            )
                                            : null,
                                    onTap: () async {
                                      await _serveurLocal.renouvelerAppairage(
                                        adresse: interface.adresse,
                                      );
                                      if (mounted) setState(() {});
                                      if (sheet.mounted) setSheet(() {});
                                    },
                                  ),
                              ],
                            ] else ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                key: const ValueKey(
                                  'projection-wifi-direct-android',
                                ),
                                onPressed: () async {
                                  try {
                                    final resultat = await const MethodChannel(
                                      'ci.esystemchurch/wifi_direct',
                                    ).invokeMapMethod<String, dynamic>(
                                      'creerGroupe',
                                    );
                                    if (!mounted) return;
                                    setState(
                                      () =>
                                          _groupeWifiDirect =
                                              '${resultat?['nom'] ?? ''}',
                                    );
                                    if (sheet.mounted) setSheet(() {});
                                  } on PlatformException catch (e) {
                                    _message(
                                      e.message ?? 'Wi-Fi Direct indisponible',
                                    );
                                  } on MissingPluginException {
                                    _message(
                                      'Wi-Fi Direct Android seulement. '
                                      'Rejoindre le point d’accès régie.',
                                    );
                                  }
                                },
                                icon: const Icon(Icons.wifi_tethering),
                                label: Text(
                                  _groupeWifiDirect.isEmpty
                                      ? 'Wi-Fi Direct'
                                      : 'Groupe $_groupeWifiDirect',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F8FB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _bordure),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: _titreSection('Permissions')),
                                const SizedBox(
                                  width: 72,
                                  child: Text(
                                    'Envoyer',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _doux,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(
                                  width: 72,
                                  child: Text(
                                    'Direct',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _doux,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            for (final ligne in const [
                              ('Pasteur', true, true),
                              ('Régie', true, false),
                              ('Accueil', true, false),
                              ('Fidèle', false, false),
                            ])
                              SizedBox(
                                height: 36,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ligne.$1,
                                        style: TextStyle(
                                          color: _texte,
                                          fontWeight:
                                              _roleLibelle.startsWith(ligne.$1)
                                                  ? FontWeight.w800
                                                  : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 72,
                                      child: Center(
                                        child: _marquePermission(ligne.$2),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 72,
                                      child: Center(
                                        child: _marquePermission(ligne.$3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_directEffectif && _sessionId.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        OutlinedButton.icon(
                          key: const ValueKey(
                            'projection-envoyer-regie-details',
                          ),
                          onPressed:
                              _envoi
                                  ? null
                                  : () {
                                    Navigator.of(sheet).pop();
                                    _envoyer(direct: false);
                                  },
                          icon:
                              _envoi
                                  ? const SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(Icons.send_rounded),
                          label: Text(_envoi ? _phaseEnvoi : 'Envoyer régie'),
                        ),
                      ],
                      if (_peutRegie) ...[
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(child: _titreSection('Régie')),
                            if (attente > 0)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text('$attente en attente'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_erreurRegie != null) ...[
                          Text(
                            _erreurRegie!,
                            style: const TextStyle(
                              color: Color(0xFFB3261E),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (_appairageRegie == null)
                          FilledButton.icon(
                            key: const ValueKey('projection-creer-qr'),
                            onPressed:
                                _creationQrEnCours
                                    ? null
                                    : () async {
                                      await _creerSessionRegie();
                                      if (sheet.mounted) setSheet(() {});
                                    },
                            icon:
                                _creationQrEnCours
                                    ? const SizedBox(
                                      width: 17,
                                      height: 17,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                    : const Icon(Icons.qr_code_2_rounded),
                            label: Text(
                              _creationQrEnCours ? 'Création…' : 'Afficher QR',
                            ),
                          )
                        else
                          Row(
                            children: [
                              Container(
                                width: 112,
                                height: 112,
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  border: Border.all(color: _bordure),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: QrImageView(
                                  key: const ValueKey('projection-qr-regie'),
                                  data: _qrRegie,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _appairageRegie!.code.split('').join(' '),
                                      style: const TextStyle(
                                        color: _texte,
                                        fontSize: 25,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Chip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: Icon(
                                        Icons.timer_rounded,
                                        size: 16,
                                      ),
                                      label: Text('5 min'),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton(
                                      key: const ValueKey(
                                        'projection-creer-qr',
                                      ),
                                      onPressed:
                                          _creationQrEnCours
                                              ? null
                                              : () async {
                                                await _creerSessionRegie();
                                                if (sheet.mounted) {
                                                  setSheet(() {});
                                                }
                                              },
                                      child: Text(
                                        _creationQrEnCours
                                            ? 'Création…'
                                            : 'Nouveau QR',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        SwitchListTile(
                          key: const ValueKey('projection-direct-pasteur'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            _directEnCours
                                ? 'Direct pasteur…'
                                : 'Direct pasteur',
                          ),
                          secondary:
                              _directEnCours
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : null,
                          value: data.directPasteur,
                          onChanged:
                              _directEnCours
                                  ? null
                                  : (valeur) async {
                                    await _basculerDirect(valeur);
                                    if (sheet.mounted) setSheet(() {});
                                  },
                        ),
                        ExpansionTile(
                          key: const PageStorageKey('projection-file-details'),
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.inbox_rounded,
                            color: _bleu,
                          ),
                          title: Text('File · ${demandes.length}'),
                          children: [
                            if (demandes.isEmpty)
                              const ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('Aucune demande'),
                              ),
                            for (final demande in demandes.take(12))
                              _demandeRegie(
                                demande,
                                fermer: () {
                                  if (Navigator.of(sheet).canPop()) {
                                    Navigator.of(sheet).pop();
                                  }
                                },
                                rafraichir: () {
                                  if (sheet.mounted) setSheet(() {});
                                },
                              ),
                            for (final session in data.sessions)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  session.revoquee
                                      ? Icons.link_off_rounded
                                      : Icons.link_rounded,
                                  color: _bleu,
                                ),
                                title: Text(
                                  session.nom.isEmpty
                                      ? session.appareil
                                      : session.nom,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  session.revoquee ||
                                          !session.activeA(
                                            widget.heureFixe ?? DateTime.now(),
                                          )
                                      ? 'Fermée ou expirée'
                                      : 'Active',
                                ),
                                trailing:
                                    session.revoquee ||
                                            !session.activeA(
                                              widget.heureFixe ??
                                                  DateTime.now(),
                                            )
                                        ? const Chip(label: Text('Fermée'))
                                        : IconButton(
                                          key: ValueKey(
                                            'projection-revoquer-${session.id}',
                                          ),
                                          tooltip: 'Révoquer',
                                          onPressed:
                                              _revocationId != null
                                                  ? null
                                                  : () async {
                                                    await _revoquerSession(
                                                      session,
                                                    );
                                                    if (sheet.mounted) {
                                                      setSheet(() {});
                                                    }
                                                  },
                                          icon:
                                              _revocationId == session.id
                                                  ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                  : const Icon(
                                                    Icons.close_rounded,
                                                  ),
                                        ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }

  Widget _ongletsMobile() => Row(
    children: [
      for (final item in const [(0, 'Média'), (1, 'Régie'), (2, 'TV')])
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(
              key: ValueKey('projection-onglet-${item.$1}'),
              label: SizedBox(
                width: double.infinity,
                child: Text(item.$2, textAlign: TextAlign.center),
              ),
              selected: _onglet == item.$1,
              onSelected: (_) => setState(() => _onglet = item.$1),
            ),
          ),
        ),
    ],
  );

  Widget _carte({required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _bordure),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  Widget _titreCarte(String titre, String badge) => Row(
    children: [
      Expanded(
        child: Text(
          titre,
          style: const TextStyle(
            color: _texte,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      Chip(label: Text(badge)),
    ],
  );

  String get _tailleMedia {
    final octets = _octets?.length ?? 0;
    if (octets <= 0) return '';
    final mo = octets / 1024 / 1024;
    return mo >= 0.1
        ? '${mo.toStringAsFixed(1).replaceAll('.', ',')} Mo'
        : '${(octets / 1024).round()} Ko';
  }

  String get _typeLibelle =>
      _versetActif
          ? 'Verset'
          : switch (_type) {
            'video' => 'Vidéo',
            'pdf' => 'PDF',
            'presentation' => 'Présentation',
            _ => 'Photo',
          };

  Widget _pastilleStatut(
    IconData icone,
    String texte, {
    bool actif = false,
    VoidCallback? onTap,
    Key? key,
    bool chargement = false,
  }) {
    final contenu = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: actif ? const Color(0xFFD6E8F7) : const Color(0xFFF0F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (chargement)
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icone, size: 15, color: actif ? _bleu : _doux),
          const SizedBox(width: 5),
          Text(
            texte,
            style: TextStyle(
              color: actif ? _bleu : _texte,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return contenu;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: contenu,
    );
  }

  Widget _apercu() {
    final image = (_type == 'photo' || _type == 'image') && _octets != null;
    final connecte = _sessionId.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('projection-apercu'),
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          if (_envoi) {
            _message(_phaseEnvoi);
          } else {
            _choisirFichier();
          }
        },
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF0B2A4A), Color(0xFF0B5CAD)],
                    ),
                  ),
                ),
                if (image) Image.memory(_octets!, fit: BoxFit.contain),
                if (!image)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Icon(
                              _choixEnCours
                                  ? Icons.hourglass_top_rounded
                                  : !connecte
                                  ? Icons.qr_code_scanner_rounded
                                  : _octets == null
                                  ? Icons.add_rounded
                                  : _iconeType(_type),
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _choixEnCours
                                ? 'Choix média…'
                                : !connecte
                                ? 'Choisir un média'
                                : _octets == null
                                ? 'Choisir un média'
                                : _titrePropre(_titre),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            !connecte
                                ? 'QR ou code'
                                : _octets == null
                                ? ''
                                : '$_typeLibelle · $_tailleMedia',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (image)
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: _pastilleStatut(
                      _iconeType(_type),
                      '$_typeLibelle · $_tailleMedia',
                      actif: true,
                    ),
                  ),
                if (_octets != null && !_envoi)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Row(
                      children: [
                        IconButton.filledTonal(
                          key: const ValueKey('projection-remplacer'),
                          tooltip: 'Remplacer',
                          onPressed: _choixEnCours ? null : _choisirFichier,
                          icon:
                              _choixEnCours
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(Icons.swap_horiz_rounded),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          key: const ValueKey('projection-retirer'),
                          tooltip: 'Retirer',
                          onPressed: _retirerMedia,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniTelevision(String place, String libelle) {
    final choisi = _place == place;
    return Expanded(
      child: InkWell(
        key: ValueKey('projection-place-$place'),
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          setState(() => _place = place);
          _message('Place $libelle');
        },
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: choisi ? const Color(0xFFD6E8F7) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: choisi ? _bleu : _bordure,
              width: choisi ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B2A4A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Align(
                    alignment: switch (place) {
                      'bas_ecran' => Alignment.bottomCenter,
                      'cote_droit' => Alignment.centerRight,
                      _ => Alignment.center,
                    },
                    child: Container(
                      width: place == 'cote_droit' ? 22 : double.infinity,
                      height: place == 'bas_ecran' ? 12 : double.infinity,
                      margin: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: _bleu,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                libelle,
                style: TextStyle(
                  color: choisi ? _bleu : _texte,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recents(ProjectionTabletteData data) {
    final demandes = [..._locales, ...data.demandes].take(6).toList();
    if (demandes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _titreSection('Récents')),
            Text(
              '${demandes.length}',
              style: const TextStyle(color: _doux, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: demandes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final demande = demandes[i];
              return InkWell(
                key: ValueKey('projection-recent-${demande.id}'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => _reprendreDemande(demande),
                child: Container(
                  width: 150,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _bordure),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _iconeType(demande.type),
                            color: _bleu,
                            size: 19,
                          ),
                          const Spacer(),
                          if (_recentEnCoursId == demande.id)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            Text(
                              _statutCourt(demande.statut),
                              style: const TextStyle(
                                color: _doux,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        _titrePropre(demande.titre),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _texte,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        demande.tailleLisible.isEmpty
                            ? demande.libelleType
                            : '${demande.libelleType} · ${demande.tailleLisible}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _doux, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _fileSection(ProjectionTabletteData data) {
    if (_file.isEmpty) return const SizedBox.shrink();
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.playlist_play_rounded, color: _bleu),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'File · ${_file.length}',
                  style: const TextStyle(
                    color: _texte,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('projection-envoyer-file-principal'),
                onPressed:
                    _fileEnCours ? null : () => _rejouerFile(manuel: true),
                icon:
                    _fileEnCours
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                label: Text(_fileEnCours ? 'Envoi…' : 'Envoyer'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final (indexFile, entree) in _file.indexed)
            ListTile(
              key: ValueKey('projection-file-entree-${entree.clientUuid}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 15,
                backgroundColor: const Color(0xFFD6E8F7),
                child: Text(
                  '${indexFile + 1}',
                  style: const TextStyle(
                    color: _bleu,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              title: Text(
                _titrePropre(entree.titre),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _texte,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                entree.erreur ??
                    (entree.localRecu
                        ? 'Local reçu'
                        : _fileEnCours && indexFile == 0
                        ? 'Envoi…'
                        : 'En attente'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey(
                      'projection-file-monter-${entree.clientUuid}',
                    ),
                    tooltip: 'Monter',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _deplacerFile(entree.clientUuid, -1),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                  ),
                  IconButton(
                    key: ValueKey(
                      'projection-file-descendre-${entree.clientUuid}',
                    ),
                    tooltip: 'Descendre',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _deplacerFile(entree.clientUuid, 1),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 19),
                  ),
                  IconButton(
                    key: ValueKey(
                      'projection-file-retirer-${entree.clientUuid}',
                    ),
                    tooltip: 'Retirer',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _retirerFile(entree.clientUuid),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionPrincipale(ProjectionTabletteData data) {
    if (_envoi) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            key: const ValueKey('projection-progression'),
            value: _progression,
            minHeight: 7,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 8),
          Text(
            _phaseEnvoi,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _bleu, fontWeight: FontWeight.w800),
          ),
        ],
      );
    }
    if (_octets == null) {
      if (widget.integre) return const SizedBox.shrink();
      return FilledButton.icon(
        key: const ValueKey('projection-choisir-media'),
        onPressed: _choixEnCours ? null : _choisirFichier,
        icon:
            _choixEnCours
                ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                : const Icon(Icons.add_rounded),
        label: Text(_choixEnCours ? 'Choix média…' : 'Choisir média'),
      );
    }
    final direct = _directEffectif;
    final horsLigne = _etatReseau == _EtatReseauProjection.horsLigne;
    final dejaEnFile =
        _clientUuidCourant.isNotEmpty &&
        _file.any((e) => e.clientUuid == _clientUuidCourant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_prechargementProgression > 0 && _prechargementProgression < 1) ...[
          LinearProgressIndicator(
            key: const ValueKey('projection-prechargement-progression'),
            value: _prechargementProgression,
            minHeight: 5,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          Text(
            'Préchargement régie ${(_prechargementProgression * 100).round()} %',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _doux, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          key: ValueKey(
            direct ? 'projection-direct' : 'projection-envoyer-regie',
          ),
          onPressed:
              dejaEnFile
                  ? () => _details(data)
                  : () => _envoyer(direct: direct),
          icon: Icon(
            dejaEnFile
                ? Icons.inbox_rounded
                : horsLigne
                ? Icons.cloud_off_rounded
                : direct
                ? Icons.monitor_rounded
                : Icons.send_rounded,
          ),
          label: Text(
            dejaEnFile
                ? 'En file · voir'
                : _erreurEnvoi != null
                ? 'Réessayer'
                : horsLigne
                ? 'Mettre en file'
                : direct
                ? 'Projeter'
                : 'Envoyer régie',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('projection-ajouter-file'),
          onPressed: _ajoutFileEnCours ? null : _ajouterAFile,
          icon:
              _ajoutFileEnCours
                  ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : Icon(
                    dejaEnFile
                        ? Icons.check_rounded
                        : Icons.playlist_add_rounded,
                  ),
          label: Text(
            _ajoutFileEnCours
                ? 'Ajout file…'
                : dejaEnFile
                ? 'Ajouté à la file'
                : 'Ajouter à la file',
          ),
        ),
      ],
    );
  }

  Widget _controlesVideo() {
    final video = _video;
    if (video == null || !video.value.isInitialized) {
      return const Text(
        'Aperçu vidéo indisponible ici, envoi gardé.',
        style: TextStyle(color: _doux, fontWeight: FontWeight.w600),
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: video,
      builder: (context, valeur, _) {
        final duree = valeur.duration;
        final position = valeur.position;
        String temps(Duration d) =>
            '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
        return Column(
          children: [
            AspectRatio(
              aspectRatio:
                  valeur.aspectRatio == 0 ? 16 / 9 : valeur.aspectRatio,
              child: VideoPlayer(video),
            ),
            LinearProgressIndicator(
              key: const ValueKey('projection-video-progression'),
              value:
                  duree.inMilliseconds == 0
                      ? 0
                      : position.inMilliseconds / duree.inMilliseconds,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  key: const ValueKey('projection-video-retour'),
                  tooltip: 'Retour début',
                  onPressed: () => video.seekTo(Duration.zero),
                  icon: const Icon(Icons.replay_rounded),
                ),
                IconButton(
                  key: const ValueKey('projection-video-lecture'),
                  tooltip: valeur.isPlaying ? 'Pause' : 'Lecture',
                  onPressed:
                      () => valeur.isPlaying ? video.pause() : video.play(),
                  icon: Icon(
                    valeur.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
                IconButton(
                  key: const ValueKey('projection-video-arret'),
                  tooltip: 'Arrêt',
                  onPressed: () async {
                    await video.pause();
                    await video.seekTo(Duration.zero);
                  },
                  icon: const Icon(Icons.stop_rounded),
                ),
                Text('${temps(position)} / ${temps(duree)}'),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _tablette(ProjectionTabletteData data) {
    final connecte = _sessionId.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            _pastilleStatut(
              connecte ? Icons.link_rounded : Icons.link_off_rounded,
              !connecte
                  ? 'À appairer'
                  : _sessionVerifiee
                  ? 'Connectée'
                  : 'Session gardée',
              actif: connecte && _sessionVerifiee,
            ),
            _pastilleStatut(Icons.person_rounded, _roleLibelle),
            if (!widget.integre)
              _pastilleStatut(
                _reseauIcone,
                _reseauLibelle,
                key: const ValueKey('projection-reseau-chip'),
                chargement: _testReseauEnCours,
                onTap: () {
                  if (_testReseauEnCours) {
                    _message('Test régie…');
                  } else {
                    _testerReseau();
                  }
                },
              ),
          ],
        ),
        if (!widget.bureau) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('projection-television-intelligente'),
            onPressed: () async {
              final hdmi = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => const TelevisionIntelligenteScreen(),
                ),
              );
              if (mounted && hdmi == true) {
                _message('Régie HDMI active');
              }
            },
            icon: const Icon(Icons.cast_rounded),
            label: const Text('Télévision intelligente'),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('projection-choisir-image'),
                onPressed:
                    _choixEnCours || _envoi
                        ? null
                        : () => _choisirFichier('image'),
                icon: const Icon(Icons.photo_rounded),
                label: const Text('Image'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('projection-choisir-video'),
                onPressed:
                    _choixEnCours || _envoi
                        ? null
                        : () => _choisirFichier('video'),
                icon: const Icon(Icons.videocam_rounded),
                label: const Text('Vidéo'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('projection-choisir-verset'),
                onPressed: _envoi ? null : _basculerVerset,
                icon: const Icon(Icons.menu_book_rounded),
                label: const Text('Verset'),
              ),
            ),
          ],
        ),
        if (_versetOuvert) ...[const SizedBox(height: 12), _panneauVerset()],
        const SizedBox(height: 12),
        _apercu(),
        if (_octets != null) ...[
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('projection-titre-media'),
            controller: _titreControleur,
            enabled: !_envoi,
            onChanged: (v) => setState(() => _titre = v),
            decoration: const InputDecoration(
              labelText: 'Titre TV',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('projection-legende'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Légende TV'),
            value: _afficherLegende,
            onChanged:
                _envoi ? null : (v) => setState(() => _afficherLegende = v),
          ),
          if (_type == 'video') _controlesVideo(),
        ],
        if (_progressionPrecharge != null) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            key: const ValueKey('projection-progression-precharge'),
            value: _progressionPrecharge,
            minHeight: 6,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 4),
          Text(
            _prechargePret
                ? 'Cache régie prêt, envoi immédiat'
                : 'Préchargement régie · '
                    '${((_progressionPrecharge ?? 0) * 100).round()} %',
            key: const ValueKey('projection-etat-precharge'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _bleu,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            IconButton.filledTonal(
              key: const ValueKey('projection-scanner-qr'),
              tooltip: 'Scanner QR',
              onPressed: _scanEnCours ? null : _scannerQr,
              icon:
                  _scanEnCours
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.qr_code_scanner_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const ValueKey('projection-code'),
                controller: _code,
                focusNode: _codeFocus,
                onChanged: (valeur) {
                  if (_erreurAppairage != null) {
                    setState(() => _erreurAppairage = null);
                  }
                  if (valeur.trim().length == 6 && !_appairageEnCours) {
                    _appairer();
                  }
                },
                onSubmitted: (_) => _appairer(),
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                ),
                decoration: const InputDecoration(
                  labelText: 'Code 6 chiffres',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const ValueKey('projection-appairer'),
              onPressed: _appairageEnCours ? null : () => _appairer(),
              icon:
                  _appairageEnCours
                      ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(Icons.link_rounded, size: 18),
              label: Text(
                _appairageEnCours
                    ? 'Appairage…'
                    : connecte
                    ? 'Reconnecter'
                    : 'Appairer',
              ),
            ),
          ],
        ),
        if (_erreurAppairage != null) ...[
          const SizedBox(height: 10),
          Container(
            key: const ValueKey('projection-erreur-appairage'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF0C4C4)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xFFB3261E),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _erreurAppairage!,
                    style: const TextStyle(
                      color: Color(0xFF7A1F1A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_erreurEnvoi != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('projection-erreur'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF0C4C4)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xFFB3261E),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _erreurEnvoi!,
                    style: const TextStyle(
                      color: Color(0xFF7A1F1A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (connecte && _octets != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              _miniTelevision('plein_ecran', 'Plein'),
              const SizedBox(width: 8),
              _miniTelevision('bas_ecran', 'Bas'),
              const SizedBox(width: 8),
              _miniTelevision('cote_droit', 'Droit'),
            ],
          ),
        ],
        const SizedBox(height: 12),
        _actionPrincipale(data),
        if (_file.isNotEmpty) ...[
          const SizedBox(height: 14),
          _fileSection(data),
        ],
        const SizedBox(height: 16),
        _recents(data),
      ],
    );
  }

  Widget _regie(ProjectionTabletteData data) {
    final attente =
        [
          ..._locales,
          ...data.demandes,
        ].where((d) => d.statut == 'en_attente').length;
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titreCarte('Régie', '$attente'),
          const SizedBox(height: 14),
          if (_peutRegie)
            _regieContenu(data)
          else
            Row(
              children: [
                const Icon(Icons.lock_rounded, color: _doux),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Régie seulement',
                    style: TextStyle(color: _doux),
                  ),
                ),
                TextButton(
                  key: const ValueKey('projection-permissions-regie'),
                  onPressed: () => _details(data),
                  child: const Text('Permissions'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _regieContenu(
    ProjectionTabletteData data, {
    bool compact = false,
    VoidCallback? fermer,
  }) {
    final demandes = [..._locales, ...data.demandes];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_erreurRegie != null) ...[
          Text(
            _erreurRegie!,
            style: const TextStyle(
              color: Color(0xFFB3261E),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_appairageRegie != null) ...[
              Container(
                width: compact ? 104 : 132,
                height: compact ? 104 : 132,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: _bordure),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: QrImageView(
                  key: const ValueKey('projection-qr-regie'),
                  data: _qrRegie,
                ),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Appairage',
                    style: TextStyle(
                      color: _texte,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_appairageRegie != null) ...[
                    Text(
                      _appairageRegie!.code.split('').join(' '),
                      style: const TextStyle(
                        color: _texte,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                      ),
                    ),
                    const Chip(
                      avatar: Icon(Icons.timer_rounded, size: 16),
                      label: Text('5 min'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: const ValueKey('projection-creer-qr'),
                    onPressed: _creationQrEnCours ? null : _creerSessionRegie,
                    icon:
                        _creationQrEnCours
                            ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: Text(
                      _creationQrEnCours
                          ? 'Création…'
                          : _appairageRegie == null
                          ? 'Afficher QR'
                          : 'Nouveau QR',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          key: const ValueKey('projection-direct-pasteur'),
          contentPadding: EdgeInsets.zero,
          title: Text(_directEnCours ? 'Direct pasteur…' : 'Direct pasteur'),
          secondary:
              _directEnCours
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : null,
          value: data.directPasteur,
          onChanged: _directEnCours ? null : _basculerDirect,
        ),
        if (_enDirect != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.monitor_rounded, color: _bleu),
            title: Text(
              _titrePropre(_enDirect!.titre),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(_enDirect!.libellePlace),
            trailing: Wrap(
              children: [
                if (widget.onEcranNoir != null) ...[
                  IconButton(
                    key: const ValueKey('projection-reprendre'),
                    tooltip: 'Reprendre',
                    onPressed:
                        _actionDemandeId != null
                            ? null
                            : () async {
                              final demande = _enDirect!;
                              setState(() => _enDirect = null);
                              await _majDemande(demande, 'terminee');
                              widget.onEcranNoir?.call();
                              fermer?.call();
                            },
                    icon:
                        _actionDemandeId == _enDirect!.id
                            ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.stop_circle_rounded),
                  ),
                  IconButton(
                    key: const ValueKey('projection-noir'),
                    tooltip: 'Écran noir',
                    onPressed: () {
                      widget.onEcranNoir?.call();
                      _message('Écran noir télévision');
                    },
                    icon: const Icon(Icons.dark_mode_rounded),
                  ),
                ] else
                  TextButton.icon(
                    key: const ValueKey('projection-terminer'),
                    onPressed:
                        _actionDemandeId != null
                            ? null
                            : () async {
                              final demande = _enDirect!;
                              setState(() => _enDirect = null);
                              await _majDemande(demande, 'terminee');
                              fermer?.call();
                            },
                    icon:
                        _actionDemandeId == _enDirect!.id
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.stop_circle_rounded),
                    label: const Text('Terminer'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        const Text(
          'File',
          style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (demandes.isEmpty)
          const Text('Aucune demande', style: TextStyle(color: _doux)),
        for (final demande in demandes.take(12))
          _demandeRegie(demande, fermer: fermer),
        if (data.sessions.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            'Sessions',
            style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
          ),
          for (final session in data.sessions)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                session.revoquee ? Icons.link_off_rounded : Icons.link_rounded,
                color: _bleu,
              ),
              title: Text(
                session.nom.isEmpty ? session.appareil : session.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                session.revoquee ||
                        !session.activeA(widget.heureFixe ?? DateTime.now())
                    ? 'Fermée ou expirée'
                    : 'Active',
              ),
              trailing:
                  session.revoquee ||
                          !session.activeA(widget.heureFixe ?? DateTime.now())
                      ? const Chip(label: Text('Fermée'))
                      : IconButton(
                        key: ValueKey('projection-revoquer-${session.id}'),
                        tooltip: 'Révoquer',
                        onPressed:
                            _revocationId != null
                                ? null
                                : () => _revoquerSession(session),
                        icon:
                            _revocationId == session.id
                                ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.close_rounded),
                      ),
            ),
        ],
      ],
    );
  }

  Widget _demandeRegie(
    DemandeProjectionTablette demande, {
    VoidCallback? fermer,
    VoidCallback? rafraichir,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F8FB),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _bordure),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(_iconeType(demande.type), color: _bleu),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _titrePropre(demande.titre),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _texte,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Chip(label: Text(_statutCourt(demande.statut))),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (demande.envoyeurNom.isNotEmpty)
              Chip(
                avatar: const Icon(Icons.person_rounded, size: 16),
                label: Text(demande.envoyeurNom),
              ),
            Chip(label: Text(demande.libellePlace)),
            if (demande.tailleLisible.isNotEmpty)
              Chip(label: Text(demande.tailleLisible)),
          ],
        ),
        if (demande.statut == 'en_attente' || demande.statut == 'plus_tard')
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                key: ValueKey('projection-refuser-${demande.id}'),
                tooltip: 'Refuser',
                onPressed:
                    _actionDemandeId != null
                        ? null
                        : () async {
                          await _refuserDemande(demande);
                          rafraichir?.call();
                        },
                icon: const Icon(Icons.close_rounded),
              ),
              IconButton(
                key: ValueKey('projection-plus-tard-${demande.id}'),
                tooltip:
                    demande.statut == 'plus_tard'
                        ? 'Reprendre file'
                        : 'Plus tard',
                onPressed:
                    _actionDemandeId != null
                        ? null
                        : () async {
                          await _majDemande(
                            demande,
                            demande.statut == 'plus_tard'
                                ? 'en_attente'
                                : 'plus_tard',
                          );
                          rafraichir?.call();
                        },
                icon: Icon(
                  demande.statut == 'plus_tard'
                      ? Icons.inbox_rounded
                      : Icons.schedule_rounded,
                ),
              ),
              FilledButton.icon(
                key: ValueKey('projection-valider-${demande.id}'),
                onPressed:
                    _actionDemandeId != null
                        ? null
                        : () => _actionProjeterDemande(demande, fermer: fermer),
                icon:
                    _actionDemandeId == demande.id
                        ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : Icon(
                          widget.onProjeter == null
                              ? Icons.check_rounded
                              : Icons.monitor_rounded,
                        ),
                label: Text(
                  _actionDemandeId == demande.id
                      ? 'Action…'
                      : widget.onProjeter == null
                      ? 'Valider'
                      : 'Projeter',
                ),
              ),
            ],
          ),
      ],
    ),
  );

  Widget _television(ProjectionTabletteData data) => _carte(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreCarte('TV', _enDirect == null ? 'Prête' : 'En direct'),
        const SizedBox(height: 14),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('projection-apercu-tv'),
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                _message(
                  _enDirect == null
                      ? 'TV prête, aucune projection'
                      : 'TV en direct',
                );
                _testerReseau(silencieux: true);
              },
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B2A4A),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.monitor_rounded,
                      color: Colors.white70,
                      size: 40,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _enDirect == null
                          ? 'Bienvenue'
                          : _titrePropre(_enDirect!.titre),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_enDirect != null)
                      Text(
                        _enDirect!.libellePlace,
                        style: const TextStyle(color: Colors.white70),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ScannerQrProjection extends StatefulWidget {
  const _ScannerQrProjection();

  @override
  State<_ScannerQrProjection> createState() => _ScannerQrProjectionState();
}

class _ScannerQrProjectionState extends State<_ScannerQrProjection> {
  bool _termine = false;
  String? _erreur;

  void _fermer(String? valeur) {
    if (_termine) return;
    _termine = true;
    Navigator.of(context).pop(valeur);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner QR régie'),
        actions: [
          IconButton(
            key: const ValueKey('projection-scanner-fermer'),
            tooltip: 'Fermer',
            onPressed: () => _fermer(null),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: (capture) {
              final valeur = capture.barcodes.firstOrNull?.rawValue;
              if (valeur != null && valeur.trim().isNotEmpty) {
                _fermer(valeur);
              }
            },
            onDetectError: (error, _) {
              if (mounted && _erreur == null) {
                setState(
                  () =>
                      _erreur = 'Caméra indisponible. Utilisez le code régie.',
                );
              }
            },
            errorBuilder: (context, error) {
              return ColoredBox(
                color: const Color(0xFF0B2A4A),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.no_photography_rounded,
                          color: Colors.white,
                          size: 42,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Caméra indisponible',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          key: const ValueKey('projection-scanner-code-manuel'),
                          onPressed: () => _fermer('__code_manuel__'),
                          icon: const Icon(Icons.keyboard_rounded),
                          label: const Text('Code manuel'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_erreur != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _erreur!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF7A1F1A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  key: const ValueKey('projection-scanner-code-manuel'),
                  onPressed: () => _fermer('__code_manuel__'),
                  icon: const Icon(Icons.keyboard_rounded),
                  label: const Text('Code manuel'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
