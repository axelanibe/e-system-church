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

/// Projection smart, Menu seulement hors Cultes.
/// Essentiel visible, détails trois points.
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
      _message('Connectée');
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
        if (transport == 'internet') 'contenu_base64': base64Encode(_octets!),
      });
      if (!mounted) return;
      _message(direct ? 'Projeté' : 'Envoyé');
      _charger();
    } catch (e) {
      if (mounted) {
        _message(_reseau == 'hors_ligne' ? 'Hors ligne' : e.toString());
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _creerSessionRegie() async {
    try {
      final session =
          await context.read<AppState>().api.creerSessionProjectionTablette();
      if (!mounted) return;
      setState(() => _appairageRegie = session);
      _message('QR prêt');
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
          tooltip: 'Détails',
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

  Future<void> _details(ProjectionTabletteData data) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder:
          (sheet) => StatefulBuilder(
            builder:
                (sheet, setSheet) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Détails',
                              style: TextStyle(
                                color: _texte,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Chip(label: Text(_roleLibelle)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Réseau',
                        style: TextStyle(
                          color: _texte,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final item in const [
                            ('local', 'Wi-Fi'),
                            ('internet', 'Internet'),
                            ('hors_ligne', 'Hors ligne'),
                          ])
                            ChoiceChip(
                              key: ValueKey('projection-reseau-${item.$1}'),
                              label: Text(item.$2),
                              selected: _reseau == item.$1,
                              onSelected: (_) {
                                setState(() => _reseau = item.$1);
                                setSheet(() {});
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Permissions',
                        style: TextStyle(
                          color: _texte,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final ligne in const [
                        ('Pasteur', true, true),
                        ('Régie', true, false),
                        ('Accueil', true, false),
                        ('Fidèle', false, false),
                      ])
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(ligne.$1),
                          trailing: Wrap(
                            spacing: 14,
                            children: [
                              Icon(
                                ligne.$2
                                    ? Icons.send_rounded
                                    : Icons.close_rounded,
                                size: 19,
                                color: ligne.$2 ? _bleu : _doux,
                              ),
                              Icon(
                                ligne.$3
                                    ? Icons.monitor_rounded
                                    : Icons.close_rounded,
                                size: 19,
                                color: ligne.$3 ? _bleu : _doux,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      const Text(
                        'Aide',
                        style: TextStyle(
                          color: _texte,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final ligne in const [
                        (Icons.qr_code_scanner_rounded, 'Scanner QR régie'),
                        (Icons.folder_open_rounded, 'Choisir média'),
                        (Icons.monitor_rounded, 'Projeter ou envoyer'),
                      ])
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(ligne.$1, color: _bleu),
                          title: Text(ligne.$2),
                        ),
                      if (_directAutorise && _sessionId.isNotEmpty) ...[
                        const SizedBox(height: 12),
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
                        const SizedBox(height: 18),
                        const Text(
                          'Régie',
                          style: TextStyle(
                            color: _texte,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _regieContenu(
                          data,
                          compact: true,
                          fermer: () {
                            if (Navigator.of(sheet).canPop()) {
                              Navigator.of(sheet).pop();
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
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

  Widget _apercu() {
    final image = (_type == 'photo' || _type == 'image') && _octets != null;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          key: const ValueKey('projection-apercu'),
          color: const Color(0xFF0B2A4A),
          alignment: Alignment.center,
          child:
              image
                  ? Image.memory(_octets!, fit: BoxFit.contain)
                  : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_iconeType(_type), color: Colors.white70, size: 40),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          _octets == null ? 'Aperçu' : _titrePropre(_titre),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }

  Widget _tablette(ProjectionTabletteData data) {
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titreCarte(
            'Média',
            _sessionId.isEmpty ? 'Non appairée' : 'Connectée',
          ),
          const SizedBox(height: 14),
          if (_sessionId.isEmpty) ...[
            if (!kIsWeb) ...[
              FilledButton.icon(
                key: const ValueKey('projection-scanner-qr'),
                onPressed: _scannerQr,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scanner QR'),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('projection-code'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Code',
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
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in const [
                  ('photo', 'Photo', Icons.photo_rounded),
                  ('video', 'Vidéo', Icons.videocam_rounded),
                  ('pdf', 'PDF', Icons.picture_as_pdf_rounded),
                  ('presentation', 'Présentation', Icons.slideshow_rounded),
                ])
                  ChoiceChip(
                    key: ValueKey('projection-type-${item.$1}'),
                    avatar: Icon(item.$3, size: 17),
                    label: Text(item.$2),
                    selected: _type == item.$1,
                    onSelected:
                        (_) => setState(() {
                          _type = item.$1;
                          _octets = null;
                          _nomFichier = '';
                          _titre = '';
                        }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _apercu(),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('projection-choisir'),
              onPressed: _choisirFichier,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(_octets == null ? 'Choisir' : 'Changer'),
            ),
            const SizedBox(height: 14),
            const Text(
              'Place',
              style: TextStyle(color: _texte, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final item in const [
                  ('plein_ecran', 'Plein'),
                  ('bas_ecran', 'Bas'),
                  ('cote_droit', 'Droit'),
                ])
                  ChoiceChip(
                    key: ValueKey('projection-place-${item.$1}'),
                    label: Text(item.$2),
                    selected: _place == item.$1,
                    onSelected: (_) => setState(() => _place = item.$1),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_directAutorise)
              FilledButton.icon(
                key: const ValueKey('projection-direct'),
                onPressed:
                    _envoi || _octets == null
                        ? null
                        : () => _envoyer(direct: true),
                icon: const Icon(Icons.monitor_rounded),
                label: const Text('Projeter'),
              )
            else
              FilledButton.icon(
                key: const ValueKey('projection-envoyer-regie'),
                onPressed:
                    _envoi || _octets == null
                        ? null
                        : () => _envoyer(direct: false),
                icon: const Icon(Icons.send_rounded),
                label: const Text('Envoyer'),
              ),
          ],
        ],
      ),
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
            Container(
              width: compact ? 104 : 132,
              height: compact ? 104 : 132,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                border: Border.all(color: _bordure),
                borderRadius: BorderRadius.circular(14),
              ),
              child:
                  _appairageRegie == null
                      ? const Icon(
                        Icons.qr_code_2_rounded,
                        size: 80,
                        color: _doux,
                      )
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
                    child: Text(_appairageRegie == null ? 'QR' : 'Nouveau QR'),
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
