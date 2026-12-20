import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/projection_tablette.dart';
import '../services/projection_file_attente.dart';
import '../services/projection_locale.dart';
import '../services/projection_locale_client.dart';
import '../services/projection_locale_crypto.dart';
import '../state/app_state.dart';

/// Média prêt à projeter, transmis à la régie mélangeur.
class MediaProjectionTablette {
  final String titre;
  final String type;
  final String chemin;
  final String place;
  final String texte;
  const MediaProjectionTablette({
    required this.titre,
    required this.type,
    this.chemin = '',
    this.place = 'plein_ecran',
    this.texte = '',
  });
}

/// Projection smart, Menu seulement hors Cultes.
/// Essentiel visible, détails trois points.
class ProjectionTabletteScreen extends StatefulWidget {
  final bool bureau;
  final void Function(MediaProjectionTablette media)? onProjeter;
  final VoidCallback? onEcranNoir;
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
    this.onProjeter,
    this.onEcranNoir,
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

  // Tablette appairée.
  String _sessionId = '';
  bool _directAutorise = false;
  final _clientLocal = ClientProjectionLocale();
  final _fileAttente = FileAttenteProjection();
  int _enAttenteHorsLigne = 0;
  Timer? _repriseFile;
  String _requeteMediaId = '';
  String _signaturePrecharge = '';
  String _groupeWifiDirect = '';
  final _code = TextEditingController();

  // Média choisi.
  String _type = 'photo';
  String _titre = '';
  String _nomFichier = '';
  Uint8List? _octets;
  String _place = 'plein_ecran';
  bool _envoi = false;
  double _progression = 0;
  String? _erreurEnvoi;

  // Régie bureau.
  AppairageProjection? _appairageRegie;
  final _serveurLocal = ServeurProjectionLocale();
  final List<DemandeProjectionTablette> _locales = [];
  DemandeProjectionTablette? _enDirect;
  Timer? _sondage;
  final Set<String> _directsTraites = {};
  static const _stockage = FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    _sessionId = widget.sessionInitiale;
    _nomFichier = widget.mediaInitialNom;
    _titre = widget.mediaInitialNom.replaceAll(RegExp(r'\.[^.]+$'), '');
    _type = _typeDepuisNom(widget.mediaInitialNom);
    _octets = widget.mediaInitialOctets;
    _envoi = widget.envoiInitial;
    _progression = widget.envoiInitial ? 0.62 : 0;
    _erreurEnvoi = widget.erreurInitiale;
    _restaurerSession();
    _charger();
    unawaited(_rejouerFileAttente());
    _repriseFile = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_rejouerFileAttente()),
    );
    if (widget.bureau) {
      _demarrerLocal();
      _sondage = Timer.periodic(
        const Duration(seconds: 3),
        (_) => _charger(silencieux: true),
      );
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _sondage?.cancel();
    _repriseFile?.cancel();
    _clientLocal.fermer();
    _serveurLocal.arreter();
    super.dispose();
  }

  Future<void> _demarrerLocal() async {
    await _serveurLocal.demarrer((recue) {
      if (!mounted) return;
      final demande = DemandeProjectionTablette(
        id: 'local-${DateTime.now().microsecondsSinceEpoch}',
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
      );
      setState(() => _locales.insert(0, demande));
      // Direct local jamais automatique: rôle déclaré non prouvé.
      // Régie valide, ou direct pasteur confirmé par serveur.
    });
    if (mounted) setState(() {});
  }

  Future<void> _charger({bool silencieux = false}) async {
    try {
      final data = await context.read<AppState>().api.getProjectionTablette();
      if (!mounted) return;
      setState(() {
        _data = data;
        _directAutorise = data.directAutorise;
        _chargement = false;
        _erreur = null;
      });
      if (widget.bureau && widget.onProjeter != null) {
        for (final demande in data.demandes) {
          if (demande.direct &&
              demande.statut == 'validee' &&
              _directsTraites.add(demande.id)) {
            await _projeterDemande(demande);
          }
        }
      }
    } catch (e) {
      if (!mounted || silencieux) return;
      setState(() {
        _chargement = false;
        _erreur = e.toString();
      });
    }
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
    _ => 'Fidèle',
  };

  bool get _directEffectif =>
      _directAutorise && context.read<AppState>().role == 'admin_eglise';

  String get _reseauLibelle {
    if (_clientLocal.appaire) return _clientLocal.mesures.libelle;
    if (_enAttenteHorsLigne > 0) {
      return 'File hors ligne · $_enAttenteHorsLigne';
    }
    return 'Automatique';
  }

  IconData get _reseauIcone =>
      _clientLocal.appaire ? Icons.wifi_rounded : Icons.sync_rounded;

  void _message(String texte) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<String> _lireStockage(String cle) async {
    try {
      return await _stockage.read(key: cle) ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  Future<void> _ecrireStockage(String cle, String valeur) async {
    try {
      await _stockage.write(key: cle, value: valeur);
    } on MissingPluginException {
      // Session mémoire gardée, appairage à refaire au prochain lancement.
    } on PlatformException {
      // Session mémoire gardée, appairage à refaire au prochain lancement.
    }
  }

  Future<void> _restaurerSession() async {
    final session = await _lireStockage('projection_session_id');
    if (!mounted || session.isEmpty) return;
    final endpoint = await _lireStockage('projection_endpoint');
    final sessionLocale = await _lireStockage('projection_session_locale');
    final cleLocale = await _lireStockage('projection_cle_locale');
    final expireLocale = await _lireStockage('projection_expire_locale');
    if (!mounted) return;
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
    setState(() {
      _sessionId = session;
    });
  }

  Future<void> _appairer({String? jeton, AppairageLocalQr? qrLocal}) async {
    var localOk = false;
    if (qrLocal != null) {
      localOk = await _clientLocal.appairer(qrLocal);
      if (localOk && mounted) {
        final session = _clientLocal.session!;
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
        if (mounted) setState(() {});
        _message('Régie locale connectée');
        unawaited(_rejouerFileAttente());
      }
    }
    final api = context.read<AppState>().api;
    try {
      final resultat = await api.appairerProjectionTablette({
        if (jeton != null && jeton.isNotEmpty) 'jeton': jeton,
        if (jeton == null || jeton.isEmpty) 'code': _code.text.trim(),
        'appareil': widget.bureau ? 'Logiciel bureau' : 'Tablette',
      });
      if (!mounted) return;
      setState(() {
        _sessionId = resultat.sessionId;
        _directAutorise = resultat.directAutorise;
      });
      await _ecrireStockage('projection_session_id', _sessionId);
      _charger();
    } catch (e) {
      // Local seul suffit projeter, trace serveur reprise plus tard.
      if (!localOk && mounted) _message(e.toString());
    }
  }

  Future<void> _scannerQr() async {
    final valeur = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _ScannerQrProjection()),
    );
    if (valeur == null || !mounted) return;
    _lireQr(valeur);
  }

  void _lireQr(String valeur) {
    try {
      final json = jsonDecode(valeur) as Map<String, dynamic>;
      final qrLocal = AppairageLocalQr.fromJson(json);
      _appairer(jeton: '${json['jeton'] ?? ''}', qrLocal: qrLocal);
    } catch (_) {
      _appairer(jeton: valeur);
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

  Future<void> _choisirFichier() async {
    final resultat = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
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
      withData: true,
    );
    final fichier = resultat?.files.singleOrNull;
    if (fichier == null || fichier.bytes == null) return;
    setState(() {
      _octets = fichier.bytes;
      _nomFichier = fichier.name;
      _titre = fichier.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      _type = _typeDepuisNom(fichier.name);
      _erreurEnvoi = null;
      _requeteMediaId = 'proj-${identifiantAleatoireLocal()}';
      _signaturePrecharge = '';
    });
    unawaited(_prechargerMedia());
  }

  void _retirerMedia() => setState(() {
    _octets = null;
    _nomFichier = '';
    _titre = '';
    _erreurEnvoi = null;
    _requeteMediaId = '';
    _signaturePrecharge = '';
  });

  Map<String, dynamic> _manifesteLocal(bool direct) {
    final etat = context.read<AppState>();
    return {
      'type': _type,
      'titre': _titre,
      'nom_fichier': _nomFichier,
      'place': _place,
      'direct': direct,
      'nom': etat.user?.fullName ?? '',
      'role': etat.role ?? '',
      'mime': _mime,
      'taille': _octets?.length ?? 0,
    };
  }

  Future<void> _prechargerMedia() async {
    if (!_clientLocal.appaire || _octets == null || _requeteMediaId.isEmpty) {
      return;
    }
    final signature = '$_requeteMediaId|$_titre|$_place|${_octets!.length}';
    if (_signaturePrecharge == signature) return;
    _signaturePrecharge = signature;
    await _clientLocal.envoyer(
      requeteId: _requeteMediaId,
      manifeste: _manifesteLocal(false),
      octets: _octets!,
      priorite: PrioriteProjectionLocale.prechargement,
    );
    if (mounted) setState(() {});
  }

  Future<void> _reprendreDemande(DemandeProjectionTablette demande) async {
    if (!demande.aContenu) {
      setState(() => _erreurEnvoi = 'Média indisponible');
      return;
    }
    try {
      final contenu = await context
          .read<AppState>()
          .api
          .contenuDemandeProjectionTablette(demande.id);
      final octets = base64Decode('${contenu['contenu_base64'] ?? ''}');
      if (!mounted || octets.isEmpty) return;
      setState(() {
        _octets = octets;
        _nomFichier =
            demande.nomFichier.isEmpty ? demande.titre : demande.nomFichier;
        _titre = demande.titre;
        _type = demande.type == 'image' ? 'photo' : demande.type;
        _place = demande.place;
        _erreurEnvoi = null;
      });
    } catch (_) {
      if (mounted) setState(() => _erreurEnvoi = 'Média indisponible');
    }
  }

  String get _mime => switch (_nomFichier.split('.').last.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    'pdf' => 'application/pdf',
    'pptx' =>
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    _ => 'application/octet-stream',
  };

  Future<bool> _envoyerLocal(
    bool direct, {
    required String requeteId,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    void Function(double progression)? surProgression,
  }) {
    return _clientLocal.envoyer(
      requeteId: requeteId,
      manifeste: manifeste,
      octets: octets,
      priorite:
          direct
              ? PrioriteProjectionLocale.urgente
              : PrioriteProjectionLocale.normale,
      surProgression: surProgression,
    );
  }

  Future<void> _rejouerFileAttente() async {
    final demandes = await _fileAttente.lire();
    if (mounted) setState(() => _enAttenteHorsLigne = demandes.length);
    final maintenant = DateTime.now();
    for (final demande in demandes) {
      if (demande.prochainEssai.isAfter(maintenant)) continue;
      final manifeste = demande.manifeste;
      var localLivre = demande.localLivre;
      if (!localLivre && _clientLocal.appaire) {
        localLivre = await _envoyerLocal(
          manifeste['direct'] == true,
          requeteId: demande.id,
          manifeste: manifeste,
          octets: demande.octets,
        );
      }
      var traceOk = false;
      final api = context.read<AppState>().api;
      final sessionId = '${manifeste['session_id'] ?? _sessionId}';
      if (sessionId.isNotEmpty) {
        try {
          await api.creerDemandeProjectionTablette({
            'session_id': sessionId,
            'type': manifeste['type'],
            'titre': manifeste['titre'],
            'nom_fichier': manifeste['nom_fichier'],
            'mime': manifeste['mime'],
            'taille': demande.octets.length,
            'place': manifeste['place'],
            'transport': localLivre ? 'local' : 'internet',
            'direct': manifeste['direct'] == true,
            'client_uuid': demande.id,
            if (!localLivre) 'contenu_base64': base64Encode(demande.octets),
          });
          traceOk = true;
        } catch (_) {}
      }
      if (traceOk) {
        await _fileAttente.retirer(demande.id);
      } else {
        await _fileAttente.marquerEchec(demande.id);
      }
    }
    final restantes = await _fileAttente.lire();
    if (mounted) setState(() => _enAttenteHorsLigne = restantes.length);
  }

  Future<void> _envoyer({required bool direct}) async {
    if (_sessionId.isEmpty && !_clientLocal.appaire) {
      _message('Appairage requis');
      return;
    }
    if (_octets == null) {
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
      if (confirme != true) return;
    }
    if (!mounted) return;
    final api = context.read<AppState>().api;
    final requeteId =
        _requeteMediaId.isEmpty
            ? 'proj-${identifiantAleatoireLocal()}'
            : _requeteMediaId;
    final manifeste = {..._manifesteLocal(direct), 'session_id': _sessionId};
    setState(() {
      _envoi = true;
      _progression = 0.08;
      _erreurEnvoi = null;
    });
    var localLivre = false;
    try {
      // Ordre automatique, local permanent, Internet, file durable.
      if (_clientLocal.appaire) {
        localLivre = await _envoyerLocal(
          direct,
          requeteId: requeteId,
          manifeste: manifeste,
          octets: _octets!,
          surProgression: (p) {
            if (mounted) setState(() => _progression = 0.08 + p * 0.72);
          },
        );
      }
      if (mounted) setState(() => _progression = 0.86);
      if (_sessionId.isEmpty) {
        throw StateError('Trace serveur en attente');
      }
      await api.creerDemandeProjectionTablette({
        'session_id': _sessionId,
        'type': _type,
        'titre': _titre,
        'nom_fichier': _nomFichier,
        'mime': _mime,
        'taille': _octets!.length,
        'place': _place,
        'transport': localLivre ? 'local' : 'internet',
        'direct': direct,
        'client_uuid': requeteId,
        if (!localLivre) 'contenu_base64': base64Encode(_octets!),
      });
      if (!mounted) return;
      setState(() => _progression = 1);
      _charger();
    } catch (_) {
      await _fileAttente.ajouter(
        id: requeteId,
        manifeste: manifeste,
        octets: _octets!,
        localLivre: localLivre,
      );
      final restantes = await _fileAttente.lire();
      if (mounted) {
        setState(() {
          _enAttenteHorsLigne = restantes.length;
          _erreurEnvoi =
              localLivre
                  ? 'Reçu régie, trace en reprise'
                  : 'Gardé hors ligne, reprise automatique';
        });
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _creerSessionRegie() async {
    final api = context.read<AppState>().api;
    await _serveurLocal.renouvelerAppairage();
    try {
      final session = await api.creerSessionProjectionTablette();
      if (!mounted) return;
      setState(() => _appairageRegie = session);
    } catch (e) {
      // QR local seul, projection sans Internet possible.
      if (mounted) {
        setState(() {});
        if (_serveurLocal.appairage == null) _message(e.toString());
      }
    }
  }

  String get _qrRegie => jsonEncode({
    'type': 'esystem-projection-tablette',
    'jeton': _appairageRegie?.jeton ?? '',
    'code': _appairageRegie?.code ?? '',
    ...?_serveurLocal.appairage?.toJson(),
  });

  Future<void> _projeterDemande(DemandeProjectionTablette demande) async {
    var chemin = demande.cheminLocal;
    var texte = '';
    try {
      if (chemin.isEmpty && demande.aContenu) {
        final contenu = await context
            .read<AppState>()
            .api
            .contenuDemandeProjectionTablette(demande.id);
        final octets = base64Decode('${contenu['contenu_base64'] ?? ''}');
        chemin =
            await ecrireFichierTemporaire(demande.nomFichier, octets) ?? '';
        if (demande.type == 'pdf' && octets.isNotEmpty) {
          await for (final page in Printing.raster(octets, dpi: 150)) {
            final png = await page.toPng();
            chemin =
                await ecrireFichierTemporaire('${demande.titre}.png', png) ??
                chemin;
            break;
          }
        }
        if (demande.type == 'presentation') {
          texte = _textePresentation(octets);
        }
      } else if (demande.type == 'presentation' && chemin.isNotEmpty) {
        texte = demande.titre;
      }
    } catch (e) {
      if (mounted) _message(e.toString());
      return;
    }
    if (!mounted) return;
    setState(() => _enDirect = demande);
    widget.onProjeter?.call(
      MediaProjectionTablette(
        titre: demande.titre,
        type: demande.type,
        chemin: chemin,
        place: demande.place,
        texte: texte,
      ),
    );
    if (!demande.id.startsWith('local-')) {
      await context.read<AppState>().api.majDemandeProjectionTablette(
        demande.id,
        {'statut': 'projetee', 'place': demande.place},
      );
      _charger();
    }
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

  Future<void> _majDemande(
    DemandeProjectionTablette demande,
    String statut,
  ) async {
    if (demande.id.startsWith('local-')) {
      setState(() {
        final i = _locales.indexWhere((d) => d.id == demande.id);
        if (i >= 0) _locales[i] = demande.copie(statut: statut);
      });
      return;
    }
    await context.read<AppState>().api.majDemandeProjectionTablette(
      demande.id,
      {'statut': statut},
    );
    _charger();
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
            onRefresh: _charger,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                telephone ? 14 : 24,
                12,
                telephone ? 14 : 24,
                telephone ? 112 : 28,
              ),
              children: [
                _entete(data),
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
                        const Text(
                          'Connexion impossible',
                          style: TextStyle(color: _texte),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _charger,
                          child: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  )
                else if (data != null)
                  if (telephone)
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

  Widget _entete(ProjectionTabletteData? data) {
    final attente =
        data == null
            ? 0
            : [
              ..._locales,
              ...data.demandes,
            ].where((d) => d.statut == 'en_attente').length;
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
          onPressed: data == null ? null : () => _details(data),
          icon: Badge(
            isLabelVisible: attente > 0,
            label: Text('$attente'),
            child: const Icon(Icons.more_vert_rounded, color: _texte),
          ),
        ),
      ],
    );
  }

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

  Future<void> _details(ProjectionTabletteData data) async {
    var aideOuverte = false;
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
                      _titreSection('Réseau automatique'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F5F9),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(_reseauIcone, color: _bleu, size: 19),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _reseauLibelle,
                                    style: const TextStyle(
                                      color: _texte,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (_enAttenteHorsLigne > 0)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      '$_enAttenteHorsLigne en reprise',
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Local chiffré, Wi-Fi église, Internet, file hors ligne.',
                              style: TextStyle(color: _doux, fontSize: 12),
                            ),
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
                                      await launchUrl(
                                        Uri.parse(
                                          'ms-settings:network-mobilehotspot',
                                        ),
                                      );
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
                                      setSheet(() {});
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
                                      setSheet(() {});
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
                                    setSheet(() {});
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
                      InkWell(
                        key: const ValueKey('projection-aide'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setSheet(() => aideOuverte = !aideOuverte),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.help_outline_rounded,
                                color: _bleu,
                                size: 21,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Aide',
                                  style: TextStyle(
                                    color: _texte,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Icon(
                                aideOuverte
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: _doux,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (aideOuverte)
                        const Padding(
                          padding: EdgeInsets.only(left: 31, bottom: 8),
                          child: Text(
                            'Scanner, choisir, projeter.',
                            style: TextStyle(color: _doux),
                          ),
                        ),
                      if (_directEffectif && _sessionId.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        OutlinedButton.icon(
                          key: const ValueKey('projection-envoyer-regie'),
                          onPressed:
                              _envoi
                                  ? null
                                  : () {
                                    Navigator.of(sheet).pop();
                                    _envoyer(direct: false);
                                  },
                          icon: const Icon(Icons.send_rounded),
                          label: const Text('Envoyer régie'),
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
                        if (_appairageRegie == null)
                          FilledButton.icon(
                            key: const ValueKey('projection-creer-qr'),
                            onPressed: () async {
                              await _creerSessionRegie();
                              if (sheet.mounted) setSheet(() {});
                            },
                            icon: const Icon(Icons.qr_code_2_rounded),
                            label: const Text('Afficher QR'),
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
                                      onPressed: () async {
                                        await _creerSessionRegie();
                                        if (sheet.mounted) setSheet(() {});
                                      },
                                      child: const Text('Nouveau QR'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Direct pasteur'),
                          value: data.directPasteur,
                          onChanged: (_) async {
                            await context
                                .read<AppState>()
                                .api
                                .reglagesProjectionTablette(
                                  !data.directPasteur,
                                );
                            await _charger();
                            if (sheet.mounted) setSheet(() {});
                          },
                        ),
                        ExpansionTile(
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
                                trailing:
                                    session.revoquee
                                        ? const Chip(label: Text('Fermée'))
                                        : IconButton(
                                          tooltip: 'Révoquer',
                                          onPressed: () async {
                                            await context
                                                .read<AppState>()
                                                .api
                                                .revoquerSessionProjectionTablette(
                                                  session.id,
                                                );
                                            await _charger();
                                            if (sheet.mounted) setSheet(() {});
                                          },
                                          icon: const Icon(Icons.close_rounded),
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

  String get _typeLibelle => switch (_type) {
    'video' => 'Vidéo',
    'pdf' => 'PDF',
    'presentation' => 'Présentation',
    _ => 'Photo',
  };

  Widget _pastilleStatut(IconData icone, String texte, {bool actif = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: actif ? const Color(0xFFD6E8F7) : const Color(0xFFF0F5F9),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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

  Widget _apercu() {
    final image = (_type == 'photo' || _type == 'image') && _octets != null;
    final connecte = _sessionId.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('projection-apercu'),
        borderRadius: BorderRadius.circular(20),
        onTap: connecte && !_envoi ? _choisirFichier : null,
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
                              !connecte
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
                            !connecte
                                ? 'Connecter la régie'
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
                                ? 'Photo · Vidéo · PDF · Présentation'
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
                          onPressed: _choisirFichier,
                          icon: const Icon(Icons.swap_horiz_rounded),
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
        onTap: () => setState(() => _place = place),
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
                onTap:
                    _sessionId.isEmpty
                        ? null
                        : () => _reprendreDemande(demande),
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

  Widget _activite(ProjectionTabletteData data) {
    final demandes = [..._locales, ...data.demandes];
    final attente = demandes.where((d) => d.statut == 'en_attente').length;
    DemandeProjectionTablette? derniere;
    for (final demande in demandes) {
      if (demande.statut == 'projetee' || demande.statut == 'validee') {
        derniere = demande;
        break;
      }
    }
    return _carte(
      child: Column(
        children: [
          InkWell(
            key: const ValueKey('projection-file'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _details(data),
            child: Row(
              children: [
                const Icon(Icons.inbox_rounded, color: _bleu),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'File',
                    style: TextStyle(
                      color: _texte,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Badge(
                  isLabelVisible: attente > 0,
                  label: Text('$attente'),
                  child: const Icon(Icons.chevron_right_rounded, color: _doux),
                ),
              ],
            ),
          ),
          if (derniere != null) ...[
            const Divider(height: 22),
            Row(
              children: [
                const Icon(Icons.monitor_rounded, color: _bleu),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dernière projection',
                        style: TextStyle(
                          color: _doux,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _titrePropre(derniere.titre),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _texte,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(_statutCourt(derniere.statut)),
                ),
              ],
            ),
          ],
          if (data.journal.isNotEmpty) ...[
            const Divider(height: 22),
            Row(
              children: [
                const Icon(Icons.history_rounded, color: _bleu),
                const SizedBox(width: 10),
                Expanded(child: _titreSection('Activité')),
              ],
            ),
            const SizedBox(height: 8),
            for (final ligne in data.journal.take(2))
              Padding(
                padding: const EdgeInsets.only(left: 34, bottom: 6),
                child: Text(
                  '${ligne['detail'] ?? ligne['action'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _doux, fontSize: 12),
                ),
              ),
          ],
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
          const Text(
            'Envoi…',
            textAlign: TextAlign.center,
            style: TextStyle(color: _bleu, fontWeight: FontWeight.w800),
          ),
        ],
      );
    }
    final direct = _directEffectif;
    return FilledButton.icon(
      key: ValueKey(direct ? 'projection-direct' : 'projection-envoyer-regie'),
      onPressed: () => _envoyer(direct: direct),
      icon: Icon(direct ? Icons.monitor_rounded : Icons.send_rounded),
      label: Text(
        _erreurEnvoi == null
            ? (direct ? 'Projeter' : 'Envoyer régie')
            : 'Réessayer',
      ),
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
              connecte ? 'Connectée' : 'À appairer',
              actif: connecte,
            ),
            _pastilleStatut(Icons.person_rounded, _roleLibelle),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _details(data),
              child: _pastilleStatut(_reseauIcone, _reseauLibelle),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _apercu(),
        if (!connecte) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (!kIsWeb) ...[
                IconButton.filledTonal(
                  key: const ValueKey('projection-scanner-qr'),
                  tooltip: 'Scanner QR',
                  onPressed: _scannerQr,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  key: const ValueKey('projection-code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Code régie',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('projection-appairer'),
                onPressed: () => _appairer(),
                child: const Text('Appairer'),
              ),
            ],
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
          const SizedBox(height: 12),
          _actionPrincipale(data),
        ],
        const SizedBox(height: 16),
        _recents(data),
        const SizedBox(height: 12),
        _activite(data),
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
            const Row(
              children: [
                Icon(Icons.lock_rounded, color: _doux),
                SizedBox(width: 8),
                Text('Régie seulement', style: TextStyle(color: _doux)),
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
                  FilledButton(
                    key: const ValueKey('projection-creer-qr'),
                    onPressed: _creerSessionRegie,
                    child: Text(
                      _appairageRegie == null ? 'Afficher QR' : 'Nouveau QR',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Direct pasteur'),
          value: data.directPasteur,
          onChanged: (_) async {
            await context.read<AppState>().api.reglagesProjectionTablette(
              !data.directPasteur,
            );
            _charger();
          },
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
                IconButton(
                  key: const ValueKey('projection-reprendre'),
                  tooltip: 'Reprendre',
                  onPressed: () async {
                    final demande = _enDirect!;
                    fermer?.call();
                    setState(() => _enDirect = null);
                    await _majDemande(demande, 'terminee');
                    widget.onEcranNoir?.call();
                  },
                  icon: const Icon(Icons.stop_circle_rounded),
                ),
                IconButton(
                  key: const ValueKey('projection-noir'),
                  tooltip: 'Écran noir',
                  onPressed: widget.onEcranNoir,
                  icon: const Icon(Icons.dark_mode_rounded),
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
              trailing:
                  session.revoquee
                      ? const Chip(label: Text('Fermée'))
                      : IconButton(
                        tooltip: 'Révoquer',
                        onPressed: () async {
                          await context
                              .read<AppState>()
                              .api
                              .revoquerSessionProjectionTablette(session.id);
                          _charger();
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
            ),
        ],
      ],
    );
  }

  Widget _demandeRegie(
    DemandeProjectionTablette demande, {
    VoidCallback? fermer,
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
                tooltip: 'Refuser',
                onPressed: () => _majDemande(demande, 'refusee'),
                icon: const Icon(Icons.close_rounded),
              ),
              IconButton(
                tooltip: 'Plus tard',
                onPressed: () => _majDemande(demande, 'plus_tard'),
                icon: const Icon(Icons.schedule_rounded),
              ),
              FilledButton.icon(
                key: ValueKey('projection-valider-${demande.id}'),
                onPressed: () {
                  fermer?.call();
                  _projeterDemande(demande);
                },
                icon: const Icon(Icons.monitor_rounded),
                label: const Text('Projeter'),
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
          child: Container(
            key: const ValueKey('projection-apercu-tv'),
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
      ],
    ),
  );
}

class _ScannerQrProjection extends StatelessWidget {
  const _ScannerQrProjection();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanner le QR régie')),
      body: MobileScanner(
        onDetect: (capture) {
          final valeur = capture.barcodes.firstOrNull?.rawValue;
          if (valeur != null) Navigator.of(context).pop(valeur);
        },
      ),
    );
  }
}
