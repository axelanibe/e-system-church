import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/checkin_enfant.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/qr_carte.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Check-in enfants, lot 4. Segment Enfants de l'onglet Cultes,
/// et écran autonome. Double QR ECODIM gardé, arrivée jumelée,
/// QR parent puis QR enfant, saisie manuelle en repli, sortie
/// sécurisée par les mêmes codes, alerte silencieuse au parent
/// enregistrée en base seulement, pas de SMS. Membres chargés
/// par pages de 100. Lecture seule, aucune écriture.
class CheckinEnfantsScreen extends StatelessWidget {
  const CheckinEnfantsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(title: Text('Check-in enfants')),
      body: ContenuCheckinEnfants(),
    );
  }
}

/// Contenu du check-in, sans barre de titre, pour le segment.
class ContenuCheckinEnfants extends StatefulWidget {
  const ContenuCheckinEnfants({super.key});

  @override
  State<ContenuCheckinEnfants> createState() => _ContenuCheckinEnfantsState();
}

class _ContenuCheckinEnfantsState extends State<ContenuCheckinEnfants> {
  late final MobileScannerController _controller;
  final _codeParentController = TextEditingController();
  final _codeEnfantController = TextEditingController();
  final _salleController = TextEditingController();
  final _allergieController = TextEditingController();

  late Future<List<Member>> _membresFuture;
  late Future<List<CheckinEnfant>> _presentsFuture;
  List<Member> _membres = [];
  String? _enfantId;
  String? _parentId;
  bool _etapeParent = true;
  bool _enCours = false;
  bool _torche = false;
  String? _message;
  bool _succes = false;
  String? _dernierCode;
  DateTime? _dernierInstant;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.normal,
    );
    final api = context.read<AppState>().api;
    _membresFuture = chargerTousMembres(api);
    _presentsFuture = api.getCheckinsEnfantsJour();
  }

  @override
  void dispose() {
    _controller.dispose();
    _codeParentController.dispose();
    _codeEnfantController.dispose();
    _salleController.dispose();
    _allergieController.dispose();
    super.dispose();
  }

  void _refreshPresents() {
    setState(() {
      _presentsFuture = context.read<AppState>().api.getCheckinsEnfantsJour();
    });
  }

  void _refreshMembres() {
    setState(() {
      _membresFuture = chargerTousMembres(context.read<AppState>().api);
    });
  }

  void _afficher(String message, {required bool succes}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _succes = succes;
    });
  }

  Member? _parId(String? id) {
    for (final m in _membres) {
      if (m.id == id) return m;
    }
    return null;
  }

  Member? _parMatricule(String matricule) {
    final cherche = matricule.trim().toUpperCase();
    for (final m in _membres) {
      if (m.matricule.toUpperCase() == cherche) return m;
    }
    return null;
  }

  void _traiterCode(String brut) {
    if (_enCours) return;
    final maintenant = DateTime.now();
    if (_dernierCode == brut &&
        _dernierInstant != null &&
        maintenant.difference(_dernierInstant!).inSeconds < 3) {
      return;
    }
    _dernierCode = brut;
    _dernierInstant = maintenant;
    final state = context.read<AppState>();
    if (_etapeParent) {
      final lecture = lireQrCarte(brut, codeEglise: state.church?.code);
      if (!lecture.ok) {
        _afficher(lecture.erreur!, succes: false);
        return;
      }
      final parent = _parMatricule(lecture.matricule!);
      setState(() {
        _codeParentController.text = lecture.matricule!;
        _parentId = parent?.id;
        _etapeParent = false;
      });
      _afficher(
        parent == null
            ? 'QR parent lu (${lecture.matricule}), choisissez le parent '
                'dans la liste.'
            : 'Parent : ${parent.fullName}. Scannez maintenant le QR '
                'de l’enfant.',
        succes: true,
      );
    } else {
      final contenu = brut.trim().toUpperCase();
      final code =
          contenu.contains(':') ? contenu.split(':').last.trim() : contenu;
      if (!RegExp(r'^KIDS-[A-Z0-9]{4}$').hasMatch(code)) {
        _afficher('Code enfant invalide.', succes: false);
        return;
      }
      setState(() => _codeEnfantController.text = code);
      _afficher(
        'Code enfant $code lu. Choisissez l’enfant, puis validez.',
        succes: true,
      );
    }
  }

  Future<void> _choisirParent() async {
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Parent',
      membres: _membres,
    );
    if (membre == null || !mounted) return;
    setState(() {
      _parentId = membre.id;
      _codeParentController.text = membre.matricule;
    });
  }

  Future<void> _choisirEnfant() async {
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Enfant',
      membres: _membres,
    );
    if (membre == null || !mounted) return;
    setState(() => _enfantId = membre.id);
  }

  bool get _lectureSeule => context.read<AppState>().lectureSeule;

  Future<void> _checkin() async {
    if (_lectureSeule) {
      _afficher(
        'Lecture seule, le check-in est bloqué pendant l’essai expiré.',
        succes: false,
      );
      return;
    }
    if (_enfantId == null || _parentId == null) {
      _afficher('Choisissez l’enfant et le parent.', succes: false);
      return;
    }
    final codeEnfant = _codeEnfantController.text.trim().toUpperCase();
    if (!RegExp(r'^KIDS-[A-Z0-9]{4}$').hasMatch(codeEnfant)) {
      _afficher('Code enfant invalide.', succes: false);
      return;
    }
    final codeParent = _codeParentController.text.trim();
    if (codeParent.isEmpty) {
      _afficher('Saisissez ou scannez le code du parent.', succes: false);
      return;
    }
    setState(() => _enCours = true);
    try {
      final checkin = await context.read<AppState>().api.checkinEnfant(
        enfantMemberId: _enfantId!,
        parentMemberId: _parentId!,
        codeParent: codeParent,
        codeEnfant: codeEnfant,
        salle:
            _salleController.text.trim().isEmpty
                ? null
                : _salleController.text.trim(),
        allergie:
            _allergieController.text.trim().isEmpty
                ? null
                : _allergieController.text.trim(),
      );
      if (!mounted) return;
      _codeEnfantController.clear();
      setState(() {
        _etapeParent = true;
        _enCours = false;
      });
      _afficher(
        'Arrivée enregistrée : ${checkin.enfantNom ?? 'enfant'} '
        '(${checkin.codeAffiche}).',
        succes: true,
      );
      _refreshPresents();
    } catch (e) {
      if (mounted) setState(() => _enCours = false);
      if (!mounted) return;
      showApiError(context, e);
    }
  }

  Future<void> _sortie(CheckinEnfant checkin) async {
    if (_lectureSeule) {
      _afficher(
        'Lecture seule, la sortie est bloquée pendant l’essai expiré.',
        succes: false,
      );
      return;
    }
    final codeEnfant = TextEditingController(text: _codeEnfantController.text);
    final codeParent = TextEditingController(text: _codeParentController.text);
    var ok = false;
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Sortie sécurisée'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Enfant : ${checkin.enfantNom ?? checkin.codeAffiche}'),
                const SizedBox(height: 16),
                TextField(
                  controller: codeEnfant,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Code enfant',
                    hintText: '#KIDS-XXXX',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeParent,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Code parent',
                    hintText: 'Matricule',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  ok = true;
                  Navigator.of(context).pop();
                },
                child: const Text('Confirmer la sortie'),
              ),
            ],
          ),
    );
    if (!ok || !mounted) return;
    try {
      await context.read<AppState>().api.sortieEnfant(
        checkinId: checkin.id,
        codeEnfant: codeEnfant.text.trim().toUpperCase(),
        codeParent: codeParent.text.trim(),
      );
      if (!mounted) return;
      _afficher(
        'Sortie enregistrée : ${checkin.enfantNom ?? ''}.',
        succes: true,
      );
      _refreshPresents();
    } catch (e) {
      if (!mounted) return;
      showApiError(context, e);
    }
  }

  Future<void> _alerte(CheckinEnfant checkin) async {
    if (_lectureSeule) {
      _afficher(
        'Lecture seule, l’alerte est bloquée pendant l’essai expiré.',
        succes: false,
      );
      return;
    }
    final message = TextEditingController();
    var ok = false;
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Alerte silencieuse au parent'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Enfant : ${checkin.enfantNom ?? checkin.codeAffiche}.'),
                const SizedBox(height: 12),
                const Text(
                  'Enregistrement en base seulement, pas de SMS.',
                  style: TextStyle(
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: message,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Message pour le parent',
                  ),
                  maxLines: 3,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  ok = true;
                  Navigator.of(context).pop();
                },
                child: const Text('Envoyer l’alerte'),
              ),
            ],
          ),
    );
    if (!ok || message.text.trim().isEmpty || !mounted) return;
    try {
      await context.read<AppState>().api.alerteCheckinEnfant(
        checkinId: checkin.id,
        message: message.text.trim(),
      );
      if (!mounted) return;
      _afficher('Alerte silencieuse enregistrée.', succes: true);
      _refreshPresents();
    } catch (e) {
      if (!mounted) return;
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lectureSeule = context.watch<AppState>().lectureSeule;
    return FutureBuilder<List<Member>>(
      future: _membresFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _refreshMembres,
          );
        }
        _membres = snapshot.data!;
        return _contenu(lectureSeule);
      },
    );
  }

  Widget _contenu(bool lectureSeule) {
    final parent = _parId(_parentId);
    final enfant = _parId(_enfantId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              _refreshMembres();
              _refreshPresents();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                SegmentsEsc(
                  libelles: const ['1. QR parent', '2. QR enfant'],
                  index: _etapeParent ? 0 : 1,
                  onChanged: (i) => setState(() => _etapeParent = i == 0),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 220,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _controller,
                        onDetect: (capture) {
                          for (final code in capture.barcodes) {
                            final valeur = code.rawValue;
                            if (valeur != null && valeur.isNotEmpty) {
                              _traiterCode(valeur);
                              break;
                            }
                          }
                        },
                        errorBuilder:
                            (context, error) => const Center(
                              child: Text(
                                'Caméra indisponible, saisissez les codes '
                                'à la main.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 15),
                              ),
                            ),
                      ),
                      Center(
                        child: Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: PaletteEsc.blanc,
                              width: 3,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Material(
                          color:
                              _torche
                                  ? PaletteEsc.bleu
                                  : PaletteEsc.texte.withValues(alpha: 0.55),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              setState(() => _torche = !_torche);
                              _controller.toggleTorch();
                            },
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: IconeLucide(
                                  nom: 'flashlight',
                                  couleur: PaletteEsc.blanc,
                                  taille: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _succes ? PaletteEsc.texte : PaletteEsc.rouge,
                    ),
                  ),
                ],
                if (lectureSeule) ...[
                  const SizedBox(height: 12),
                  const EtatVideEsc(
                    message:
                        'Lecture seule, le check-in est bloqué pendant '
                        'l’essai expiré.',
                  ),
                ],
                const TitreSectionEsc(titre: '1. Parent ou accompagnateur'),
                LigneValeurEsc(
                  icone: 'user',
                  titre: parent?.fullName ?? 'Choisir le parent',
                  sousTitre: parent?.matricule,
                  onTap: lectureSeule ? null : _choisirParent,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _codeParentController,
                  enabled: !lectureSeule,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Code parent, matricule',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const TitreSectionEsc(titre: '2. Enfant et salle d’accueil'),
                LigneValeurEsc(
                  icone: 'baby',
                  titre: enfant?.fullName ?? 'Choisir l’enfant',
                  sousTitre: enfant?.matricule,
                  onTap: lectureSeule ? null : _choisirEnfant,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _codeEnfantController,
                  enabled: !lectureSeule,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Code enfant',
                    hintText: '#KIDS-XXXX',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _salleController,
                  enabled: !lectureSeule,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(labelText: 'Salle'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _allergieController,
                  enabled: !lectureSeule,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Allergie ou remarque santé',
                  ),
                ),
                const TitreSectionEsc(titre: 'Présents du jour'),
                FutureBuilder<List<CheckinEnfant>>(
                  future: _presentsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const AppLoading();
                    }
                    if (snapshot.hasError) {
                      return AppError(
                        message: snapshot.error.toString(),
                        onRetry: _refreshPresents,
                      );
                    }
                    final presents = snapshot.data!;
                    if (presents.isEmpty) {
                      return const EtatVideEsc(
                        message: 'Aucun enfant enregistré aujourd’hui.',
                      );
                    }
                    final enClasse = presents.where((c) => c.enClasse).length;
                    return Column(
                      children: [
                        CompteLignesEsc(
                          texte:
                              '${pluriel(presents.length, 'enfant enregistré', 'enfants enregistrés')}'
                              ', $enClasse en classe',
                        ),
                        for (final c in presents)
                          Column(
                            children: [
                              Container(
                                constraints: const BoxConstraints(
                                  minHeight: 64,
                                ),
                                child: Row(
                                  children: [
                                    const IconeLucide(
                                      nom: 'baby',
                                      taille: 24,
                                      couleur: PaletteEsc.texteSecondaire,
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          NomUneLigne(
                                            texte:
                                                '${c.enfantNom ?? 'Enfant'} ${c.codeAffiche}',
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 16,
                                              color: PaletteEsc.texte,
                                            ),
                                          ),
                                          Text(
                                            [
                                              if (c.salle != null)
                                                'Salle ${c.salle}',
                                              if (c.parentNom != null)
                                                'Parent : ${c.parentNom}',
                                              if (c.allergie != null)
                                                'Allergie : ${c.allergie}',
                                              if (c.alerte)
                                                'Alerte envoyée au parent',
                                              c.enClasse
                                                  ? 'En classe'
                                                  : 'Sorti',
                                            ].join(' · '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 14,
                                              color: PaletteEsc.texteSecondaire,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (c.enClasse && !lectureSeule) ...[
                                      BoutonRondGris(
                                        icone: 'bell-ring',
                                        tooltip: 'Alerte silencieuse',
                                        onPressed: () => _alerte(c),
                                      ),
                                      const SizedBox(width: 8),
                                      BoutonRondGris(
                                        icone: 'log-out',
                                        tooltip: 'Sortie',
                                        onPressed: () => _sortie(c),
                                      ),
                                    ] else if (!c.enClasse)
                                      const IconeLucide(
                                        nom: 'check-circle-2',
                                        taille: 24,
                                        couleur: PaletteEsc.texteSecondaire,
                                      ),
                                  ],
                                ),
                              ),
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: PaletteEsc.surface,
                              ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        if (!lectureSeule)
          BoutonPrincipalBas(
            label: 'Enregistrer l’arrivée',
            onPressed: _enCours ? null : _checkin,
          ),
      ],
    );
  }
}
