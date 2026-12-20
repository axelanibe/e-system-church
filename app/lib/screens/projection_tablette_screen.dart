import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/projection_tablette.dart';
import '../services/projection_locale.dart';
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

/// Projection depuis la tablette, copie maquette validée par Axel.
/// Appairer, choisir, envoyer, valider, projeter.
/// Pasteur principal direct après confirmation, régie reprend.
class ProjectionTabletteScreen extends StatefulWidget {
  final bool bureau;
  final void Function(MediaProjectionTablette media)? onProjeter;
  final VoidCallback? onEcranNoir;
  final DateTime? heureFixe;
  const ProjectionTabletteScreen({
    super.key,
    this.bureau = false,
    this.onProjeter,
    this.onEcranNoir,
    this.heureFixe,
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
  String _reseau = 'local';

  // Tablette appairée.
  String _sessionId = '';
  bool _directAutorise = false;
  String _endpointLocal = '';
  String _jetonLocal = '';
  final _code = TextEditingController();

  // Média choisi.
  String _type = 'photo';
  String _titre = '';
  String _nomFichier = '';
  Uint8List? _octets;
  String _place = 'plein_ecran';
  bool _envoi = false;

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
    _restaurerSession();
    _charger();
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

  void _message(String texte) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(texte)));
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
    final jetonLocal = await _lireStockage('projection_jeton_local');
    if (!mounted) return;
    setState(() {
      _sessionId = session;
      _endpointLocal = endpoint;
      _jetonLocal = jetonLocal;
    });
  }

  Future<void> _appairer({String? jeton}) async {
    try {
      final resultat = await context
          .read<AppState>()
          .api
          .appairerProjectionTablette({
            if (jeton != null) 'jeton': jeton,
            if (jeton == null) 'code': _code.text.trim(),
            'appareil': widget.bureau ? 'Logiciel bureau' : 'Tablette',
          });
      if (!mounted) return;
      setState(() {
        _sessionId = resultat.sessionId;
        _directAutorise = resultat.directAutorise;
      });
      await _ecrireStockage('projection_session_id', _sessionId);
      await _ecrireStockage('projection_endpoint', _endpointLocal);
      await _ecrireStockage('projection_jeton_local', _jetonLocal);
      _message('Connectée à la régie. Session ce culte seulement.');
      _charger();
    } catch (e) {
      if (mounted) _message(e.toString());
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
      _endpointLocal = '${json['local'] ?? ''}';
      _jetonLocal = '${json['jeton_local'] ?? ''}';
      _appairer(jeton: '${json['jeton'] ?? ''}');
    } catch (_) {
      _appairer(jeton: valeur);
    }
  }

  Future<void> _choisirFichier() async {
    final extensions = switch (_type) {
      'video' => ['mp4', 'mov', 'webm', 'm4v'],
      'pdf' => ['pdf'],
      'presentation' => ['pptx', 'ppt', 'odp', 'key'],
      _ => ['jpg', 'jpeg', 'png', 'webp', 'heic'],
    };
    final resultat = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
    );
    final fichier = resultat?.files.singleOrNull;
    if (fichier == null || fichier.bytes == null) return;
    setState(() {
      _octets = fichier.bytes;
      _nomFichier = fichier.name;
      _titre = fichier.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    });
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

  Future<bool> _envoyerLocal(bool direct) async {
    if (_endpointLocal.isEmpty || _jetonLocal.isEmpty || _octets == null) {
      return false;
    }
    try {
      final etat = context.read<AppState>();
      final reponse = await http
          .post(
            Uri.parse('$_endpointLocal/demande'),
            headers: {
              'x-projection-jeton': _jetonLocal,
              'x-projection-type': _type,
              'x-projection-titre': Uri.encodeComponent(_titre),
              'x-projection-fichier': Uri.encodeComponent(_nomFichier),
              'x-projection-place': _place,
              'x-projection-direct': direct ? '1' : '0',
              'x-projection-nom': Uri.encodeComponent(
                etat.user?.fullName ?? '',
              ),
              'x-projection-role': etat.role ?? '',
              'content-type': _mime,
            },
            body: _octets,
          )
          .timeout(const Duration(seconds: 6));
      return reponse.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> _envoyer({required bool direct}) async {
    if (_sessionId.isEmpty) {
      _message('Appairez d’abord la tablette à la régie.');
      return;
    }
    if (_octets == null) {
      _message('Choisissez un média.');
      return;
    }
    if (direct) {
      final confirme = await showDialog<bool>(
        context: context,
        builder: (dialogue) => AlertDialog(
          title: const Text('Projeter maintenant'),
          content: const Text(
            'Cette image part directement à la télévision. '
            'Permission pasteur principal seulement. Aucune validation régie.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogue, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('projection-confirmer-direct'),
              onPressed: () => Navigator.pop(dialogue, true),
              child: const Text('Confirmer projection'),
            ),
          ],
        ),
      );
      if (confirme != true) return;
    }
    if (!mounted) return;
    final api = context.read<AppState>().api;
    setState(() => _envoi = true);
    try {
      var transport = 'internet';
      if (_reseau == 'local' && await _envoyerLocal(direct)) {
        transport = 'local';
      }
      // Trace serveur, file, journal, notifications régie.
      // Local, contenu déjà au bureau, qualité originale.
      // Internet, contenu joint, limites serveur par type.
      await api.creerDemandeProjectionTablette({
        'session_id': _sessionId,
        'type': _type,
        'titre': _titre,
        'nom_fichier': _nomFichier,
        'mime': _mime,
        'taille': _octets!.length,
        'place': _place,
        'transport': transport,
        'direct': direct,
        'client_uuid':
            'proj-${DateTime.now().microsecondsSinceEpoch}-${_nomFichier.hashCode}',
        if (transport == 'internet')
          'contenu_base64': base64Encode(_octets!),
      });
      if (!mounted) return;
      _message(
        direct
            ? 'Projection directe en cours. Journal gardé.'
            : 'Envoyé à la régie. Validation avant télévision.',
      );
      _charger();
    } catch (e) {
      if (mounted) {
        _message(
          _reseau == 'hors_ligne'
              ? 'Hors ligne. Gardez le média, renvoyez au retour du réseau.'
              : e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _creerSessionRegie() async {
    try {
      final session = await context
          .read<AppState>()
          .api
          .creerSessionProjectionTablette();
      if (!mounted) return;
      setState(() => _appairageRegie = session);
      _message('QR appairage affiché. Code cinq minutes.');
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  String get _qrRegie => jsonEncode({
    'type': 'esystem-projection-tablette',
    'jeton': _appairageRegie?.jeton ?? '',
    'code': _appairageRegie?.code ?? '',
    'local': _serveurLocal.endpoint,
    'jeton_local': _serveurLocal.jeton,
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
      final diapos = archive.files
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

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: _bleu),
        chipTheme: const ChipThemeData(
          selectedColor: Color(0xFFD6E8F7),
          backgroundColor: Colors.white,
          side: BorderSide(color: _bordure),
          labelStyle: TextStyle(color: _texte, fontWeight: FontWeight.w600),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(backgroundColor: _bleu, foregroundColor: Colors.white),
        ),
      ),
      child: Scaffold(
      backgroundColor: _fond,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _charger,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              widget.bureau ? 24 : 16,
              18,
              widget.bureau ? 24 : 16,
              28,
            ),
            children: [
              _entete(),
              const SizedBox(height: 14),
              _etapes(),
              const SizedBox(height: 12),
              _reseauRole(),
              const SizedBox(height: 16),
              if (_chargement)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_erreur != null)
                _carte(
                  child: Column(
                    children: [
                      Text(_erreur!, style: const TextStyle(color: _texte)),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _charger,
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                )
              else if (data != null)
                LayoutBuilder(
                  builder: (context, c) {
                    if (c.maxWidth >= 1000) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _tablette(data)),
                          const SizedBox(width: 16),
                          Expanded(child: _regie(data)),
                          const SizedBox(width: 16),
                          Expanded(child: _television(data)),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ongletsMobile(),
                        const SizedBox(height: 14),
                        switch (_onglet) {
                          1 => _regie(data),
                          2 => _television(data),
                          _ => _tablette(data),
                        },
                      ],
                    );
                  },
                ),
              const SizedBox(height: 18),
              _commentPermissions(data),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Widget _entete() => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Projection depuis la tablette',
        style: TextStyle(
          color: _texte,
          fontSize: 32,
          fontWeight: FontWeight.w800,
        ),
      ),
      SizedBox(height: 4),
      Text(
        'Application tablette et téléphone, même compte église. '
        'Photo, vidéo, PDF, présentation.',
        style: TextStyle(color: _doux, fontSize: 15),
      ),
    ],
  );

  Widget _etapes() {
    const etapes = ['Appairer', 'Choisir', 'Envoyer', 'Valider', 'Projeter'];
    final active = _sessionId.isEmpty
        ? 0
        : _octets == null
        ? 1
        : 2;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < etapes.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: i == active ? const Color(0xFFE3EEF9) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: i == active ? _bleu : _bordure),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: _bleu,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  etapes[i],
                  style: const TextStyle(
                    color: _texte,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _reseauRole() => _carte(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const SizedBox(
              width: 56,
              child: Text('Réseau', style: TextStyle(color: _doux, fontWeight: FontWeight.w700)),
            ),
            for (final item in const [
              ('local', 'Wi-Fi local'),
              ('internet', 'Internet secours'),
              ('hors_ligne', 'Hors ligne'),
            ]) ...[
              ChoiceChip(
                key: ValueKey('projection-reseau-${item.$1}'),
                label: Text(item.$2),
                selected: _reseau == item.$1,
                onSelected: (_) => setState(() => _reseau = item.$1),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const SizedBox(
              width: 56,
              child: Text('Rôle', style: TextStyle(color: _doux, fontWeight: FontWeight.w700)),
            ),
            Chip(label: Text(_roleLibelle)),
            Chip(
              label: Text(
                _sessionId.isEmpty ? 'En attente appairage' : 'Connectée à la régie',
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _ongletsMobile() => Row(
    children: [
      for (final item in const [(0, 'Tablette'), (1, 'Régie'), (2, 'Télévision')])
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(
              key: ValueKey('projection-onglet-${item.$1}'),
              label: SizedBox(width: double.infinity, child: Text(item.$2, textAlign: TextAlign.center)),
              selected: _onglet == item.$1,
              onSelected: (_) => setState(() => _onglet = item.$1),
            ),
          ),
        ),
    ],
  );

  Widget _carte({required Widget child}) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _bordure),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  Widget _titreCarte(String titre, String sous, String badge) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titre,
              style: const TextStyle(
                color: _texte,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(sous, style: const TextStyle(color: _doux)),
          ],
        ),
      ),
      Chip(label: Text(badge)),
    ],
  );

  Widget _tablette(ProjectionTabletteData data) {
    final etat = context.watch<AppState>();
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titreCarte(
            'Tablette',
            'Application e-System Church',
            _sessionId.isEmpty ? 'Non appairée' : 'Appairée',
          ),
          const SizedBox(height: 14),
          Text(
            etat.user?.fullName ?? '',
            style: const TextStyle(
              color: _texte,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text('$_roleLibelle. Salle principale', style: const TextStyle(color: _doux)),
          const SizedBox(height: 16),
          if (_sessionId.isEmpty) ...[
            const Text(
              'Appairer à la régie',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Scannez le QR affiché sur le logiciel. '
              'Session sécurisée, ce culte seulement.',
              style: TextStyle(color: _doux),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('projection-scanner-qr'),
              onPressed: kIsWeb ? null : _scannerQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scanner le QR régie'),
              style: FilledButton.styleFrom(backgroundColor: _bleu),
            ),
            const SizedBox(height: 14),
            const Text('Ou code manuel', style: TextStyle(color: _doux)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('projection-code'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      hintText: '482913',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  key: const ValueKey('projection-appairer'),
                  onPressed: () => _appairer(),
                  child: const Text('Appairer'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Même compte église exigé. Aucun câble, aucune clé USB.',
              style: TextStyle(color: _doux),
            ),
          ] else ...[
            const Text(
              'Connectée à la régie',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            Text(
              _reseau == 'local'
                  ? 'Wi-Fi local. Qualité originale gardée.'
                  : _reseau == 'internet'
                  ? 'Internet secours. Limites fichiers appliquées.'
                  : 'Hors ligne. Envoi au retour du réseau.',
              style: const TextStyle(color: _doux),
            ),
            if (_directAutorise) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Accès direct télévision. Permission pasteur principal '
                  'seulement. Aucune validation régie.',
                  style: TextStyle(color: _texte),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Choisir un média',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in const [
                  ('photo', 'Photo', Icons.photo_rounded),
                  ('image', 'Image', Icons.image_rounded),
                  ('video', 'Vidéo', Icons.videocam_rounded),
                  ('pdf', 'PDF', Icons.picture_as_pdf_rounded),
                  ('presentation', 'Présentation', Icons.slideshow_rounded),
                ])
                  ChoiceChip(
                    key: ValueKey('projection-type-${item.$1}'),
                    avatar: Icon(item.$3, size: 17),
                    label: Text(item.$2),
                    selected: _type == item.$1,
                    onSelected: (_) => setState(() {
                      _type = item.$1;
                      _octets = null;
                      _nomFichier = '';
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('projection-choisir'),
              onPressed: _choisirFichier,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(
                _nomFichier.isEmpty
                    ? 'Galerie tablette. Choisir le fichier'
                    : '$_nomFichier. Aperçu télévision identique',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Place sur l’écran',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final item in const [
                  ('plein_ecran', 'Plein écran'),
                  ('bas_ecran', 'Bas écran'),
                  ('cote_droit', 'Côté droit'),
                ])
                  ChoiceChip(
                    key: ValueKey('projection-place-${item.$1}'),
                    label: Text(item.$2),
                    selected: _place == item.$1,
                    onSelected: (_) => setState(() => _place = item.$1),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (_directAutorise)
              FilledButton.icon(
                key: const ValueKey('projection-direct'),
                onPressed: _envoi ? null : () => _envoyer(direct: true),
                icon: const Icon(Icons.monitor_rounded),
                label: const Text('Projeter maintenant'),
                style: FilledButton.styleFrom(backgroundColor: _bleu),
              ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('projection-envoyer-regie'),
              onPressed: _envoi ? null : () => _envoyer(direct: false),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Envoyer à la régie'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Rien ne passe à la télévision sans validation du responsable, '
              'sauf pasteur principal confirmé.',
              style: TextStyle(color: _doux),
            ),
          ],
        ],
      ),
    );
  }

  Widget _regie(ProjectionTabletteData data) {
    final demandes = [..._locales, ...data.demandes];
    final attente = demandes.where((d) => d.statut == 'en_attente').length;
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titreCarte('Régie', 'Logiciel ordinateur', 'File. $attente demande'),
          const SizedBox(height: 16),
          if (_peutRegie) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 132,
                  height: 132,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    border: Border.all(color: _bordure),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: _appairageRegie == null
                      ? const Icon(Icons.qr_code_2_rounded, size: 96, color: _doux)
                      : QrImageView(
                          key: const ValueKey('projection-qr-regie'),
                          data: _qrRegie,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Appairage tablette',
                        style: TextStyle(
                          color: _texte,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text(
                        'La tablette scanne ce QR. Le code change à chaque culte.',
                        style: TextStyle(color: _doux),
                      ),
                      if (_appairageRegie != null) ...[
                        Text(
                          _appairageRegie!.code.split('').join(' '),
                          style: const TextStyle(
                            color: _texte,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                          ),
                        ),
                        const Text(
                          'Expire dans 05:00',
                          style: TextStyle(color: Color(0xFFB7791F)),
                        ),
                      ],
                      const SizedBox(height: 8),
                      FilledButton(
                        key: const ValueKey('projection-creer-qr'),
                        onPressed: _creerSessionRegie,
                        style: FilledButton.styleFrom(backgroundColor: _bleu),
                        child: Text(
                          _appairageRegie == null
                              ? 'Afficher le QR'
                              : 'Nouveau QR',
                        ),
                      ),
                      if (_serveurLocal.endpoint.isNotEmpty)
                        Text(
                          'Wi-Fi local actif. ${_serveurLocal.endpoint}',
                          style: const TextStyle(color: _doux, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E0),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      data.directPasteur
                          ? 'Accès direct pasteur principal. Actif. '
                                'Projection immédiate, journal gardé.'
                          : 'Accès direct pasteur principal. Révoqué.',
                      style: const TextStyle(color: _texte),
                    ),
                  ),
                  OutlinedButton(
                    key: const ValueKey('projection-revoquer-direct'),
                    onPressed: () async {
                      await context
                          .read<AppState>()
                          .api
                          .reglagesProjectionTablette(!data.directPasteur);
                      _charger();
                    },
                    child: Text(data.directPasteur ? 'Révoquer' : 'Réactiver'),
                  ),
                ],
              ),
            ),
            if (_enDirect?.direct == true) ...[
              const SizedBox(height: 12),
              const Text(
                'Projection directe en cours. Pasteur principal projette '
                'sans validation. La régie peut reprendre à tout moment.',
                style: TextStyle(color: _texte, fontWeight: FontWeight.w700),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: const ValueKey('projection-reprendre'),
                    onPressed: () async {
                      final demande = _enDirect!;
                      setState(() => _enDirect = null);
                      await _majDemande(demande, 'terminee');
                      widget.onEcranNoir?.call();
                    },
                    child: const Text('Reprendre contrôle'),
                  ),
                  OutlinedButton(
                    key: const ValueKey('projection-noir'),
                    onPressed: widget.onEcranNoir,
                    child: const Text('Écran noir urgence'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'File de validation',
              style: TextStyle(
                color: _texte,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            if (demandes.isEmpty)
              const Text('Aucune demande.', style: TextStyle(color: _doux)),
            for (final demande in demandes.take(12))
              _demandeRegie(demande),
            const SizedBox(height: 16),
            const Text(
              'Mélangeur. Image en direct',
              style: TextStyle(
                color: _texte,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              _enDirect == null
                  ? 'Aucune image projetée. Validez une demande pour commencer.'
                  : '${_enDirect!.titre}. ${_enDirect!.libellePlace}. '
                        'Qualité originale, mélangeur télévision.',
              style: const TextStyle(color: _doux),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: widget.onEcranNoir,
                  child: const Text('Écran noir'),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _enDirect = null),
                  child: const Text('Arrêter projection'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Sessions appairées',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            for (final session in data.sessions)
              ListTile(
                dense: true,
                title: Text(
                  session.nom.isEmpty ? session.appareil : session.nom,
                ),
                subtitle: Text(
                  session.revoquee
                      ? 'Session révoquée'
                      : 'Session sécurisée. Fin du culte, session fermée.',
                ),
                trailing: session.revoquee
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await context
                              .read<AppState>()
                              .api
                              .revoquerSessionProjectionTablette(session.id);
                          _charger();
                        },
                        child: const Text('Révoquer'),
                      ),
              ),
            const SizedBox(height: 12),
            const Text(
              'Journal des envois',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            for (final ligne in data.journal.take(8))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${ligne['detail'] ?? ligne['action'] ?? ''}',
                  style: const TextStyle(color: _doux),
                ),
              ),
          ] else
            const Text(
              'File régie réservée aux responsables. '
              'Votre envoi attend validation.',
              style: TextStyle(color: _doux),
            ),
        ],
      ),
    );
  }

  Widget _demandeRegie(DemandeProjectionTablette demande) => Container(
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
        Text(
          demande.titre,
          style: const TextStyle(color: _texte, fontWeight: FontWeight.w800),
        ),
        Text(
          '${demande.libelleType}. Envoyé par ${demande.envoyeurNom}. '
          'Place demandée. ${demande.libellePlace}. '
          '${demande.transport == 'local' ? 'Wi-Fi local' : 'Internet secours'}'
          '${demande.tailleLisible.isEmpty ? '' : '. ${demande.tailleLisible}'}',
          style: const TextStyle(color: _doux),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (demande.statut == 'en_attente' ||
                demande.statut == 'plus_tard')
              FilledButton(
                key: ValueKey('projection-valider-${demande.id}'),
                onPressed: () => _projeterDemande(demande),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0E7C66),
                ),
                child: const Text('Valider et projeter'),
              ),
            if (demande.statut == 'en_attente')
              OutlinedButton(
                onPressed: () => _majDemande(demande, 'plus_tard'),
                child: const Text('Plus tard'),
              ),
            if (demande.statut == 'en_attente' ||
                demande.statut == 'plus_tard')
              TextButton(
                onPressed: () => _majDemande(demande, 'refusee'),
                child: const Text('Refuser'),
              ),
            Chip(label: Text(demande.statut)),
          ],
        ),
      ],
    ),
  );

  Widget _television(ProjectionTabletteData data) => _carte(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreCarte('Télévision', 'Salle principale', 'En direct'),
        const SizedBox(height: 16),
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
                  Icons.volunteer_activism_rounded,
                  color: Colors.white70,
                  size: 42,
                ),
                const SizedBox(height: 12),
                Text(
                  _enDirect?.titre ?? 'Bienvenue au culte',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _enDirect == null
                      ? 'Que Dieu vous bénisse abondamment'
                      : '${_enDirect!.libelleType}. ${_enDirect!.libellePlace}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Culte en direct. Source. Logiciel régie. '
          'L’image validée prendra cette place.',
          style: TextStyle(color: _doux),
        ),
      ],
    ),
  );

  Widget _commentPermissions(ProjectionTabletteData? data) => Wrap(
    spacing: 16,
    runSpacing: 16,
    children: [
      SizedBox(
        width: 520,
        child: _carte(
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Comment cela marche',
                style: TextStyle(
                  color: _texte,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 10),
              Text(
                '1. Appairage QR. Le logiciel affiche un QR. '
                'La tablette scanne, session sécurisée.\n'
                '2. Envoi local. Photo, vidéo, PDF, présentation. '
                'Même Wi-Fi, qualité originale.\n'
                '3. Validation. Le responsable valide chaque envoi. '
                'Pasteur principal seul projette direct, après confirmation.\n'
                '4. Projection. Le mélangeur place l’image. '
                'Plein écran, bas, côté droit.',
                style: TextStyle(color: _doux, height: 1.45),
              ),
            ],
          ),
        ),
      ),
      SizedBox(
        width: 520,
        child: _carte(
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Permissions par rôle',
                style: TextStyle(
                  color: _texte,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Pasteur principal. Envoyer oui. Valider oui. Projeter direct oui.\n'
                'Régie. Envoyer oui. Valider oui. Projeter direct non.\n'
                'Accueil. Envoyer oui. Valider non. Projeter direct non.\n'
                'Fidèle. Envoyer non. Valider non. Projeter direct non.',
                style: TextStyle(color: _doux, height: 1.45),
              ),
            ],
          ),
        ),
      ),
    ],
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
