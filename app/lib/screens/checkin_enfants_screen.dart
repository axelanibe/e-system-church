import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/checkin_enfant.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/qr_carte.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';

/// Check-in enfants, maquette. Porte secondaire depuis Écodim.
/// Double QR gardé, parent puis enfant, saisie manuelle en
/// repli, sortie sécurisée, alerte au parent. Culte courant
/// envoyé avec l'arrivée.
class CheckinEnfantsScreen extends StatelessWidget {
  const CheckinEnfantsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Scanner enfant'),
      ),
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
  final _codeParent = TextEditingController();
  final _codeEnfant = TextEditingController();
  final _salle = TextEditingController();
  final _allergie = TextEditingController();

  late Future<List<Member>> _membresFuture;
  late Future<List<CheckinEnfant>> _presentsFuture;
  List<Member> _membres = const [];
  Culte? _culte;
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
    _chargerCulte();
  }

  Future<void> _chargerCulte() async {
    try {
      final cultes = await context.read<AppState>().api.getCultes();
      final maintenant = DateTime.now();
      final futurs =
          cultes.where((c) {
              final date = c.date;
              return date != null && date.isAfter(maintenant);
            }).toList()
            ..sort((a, b) => a.date!.compareTo(b.date!));
      if (mounted) {
        setState(() => _culte = futurs.isEmpty ? null : futurs.first);
      }
    } catch (_) {
      // Sans culte futur, l'arrivée part sans culte_id.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _codeParent.dispose();
    _codeEnfant.dispose();
    _salle.dispose();
    _allergie.dispose();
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
        _codeParent.text = lecture.matricule!;
        _parentId = parent?.id;
        _etapeParent = false;
      });
      _afficher(
        parent == null
            ? 'QR parent lu, choisissez le parent.'
            : 'Parent : ${parent.fullName}. Scannez le QR de l’enfant.',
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
      setState(() => _codeEnfant.text = code);
      _afficher('Code enfant $code lu.', succes: true);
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
      _codeParent.text = membre.matricule;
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

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _checkin() async {
    if (_lectureSeule) {
      _afficher('Lecture seule.', succes: false);
      return;
    }
    if (_enfantId == null || _parentId == null) {
      _afficher('Choisissez l’enfant et le parent.', succes: false);
      return;
    }
    final codeEnfant = _codeEnfant.text.trim().toUpperCase();
    if (!RegExp(r'^KIDS-[A-Z0-9]{4}$').hasMatch(codeEnfant)) {
      _afficher('Code enfant invalide.', succes: false);
      return;
    }
    final codeParent = _codeParent.text.trim();
    if (codeParent.isEmpty) {
      _afficher('Code du parent requis.', succes: false);
      return;
    }
    setState(() => _enCours = true);
    try {
      final checkin = await context.read<AppState>().api.checkinEnfant(
        enfantMemberId: _enfantId!,
        parentMemberId: _parentId!,
        codeParent: codeParent,
        codeEnfant: codeEnfant,
        salle: _opt(_salle),
        allergie: _opt(_allergie),
        culteId: _culte?.id,
      );
      if (!mounted) return;
      _codeEnfant.clear();
      setState(() {
        _etapeParent = true;
        _enCours = false;
      });
      _afficher(
        'Arrivée enregistrée : ${checkin.enfantNom ?? 'enfant'} '
        '(${checkin.codeAffiche}).',
        succes: true,
      );
      if (checkin.secretSortie != null && mounted) {
        await showDialog<void>(
          context: context,
          builder:
              (context) => AlertDialog(
                title: const Text('Secret de sortie'),
                content: Text(
                  'Remettez ce secret au parent, il sera exigé à la '
                  'sortie :\n\n${checkin.secretSortie}',
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Compris'),
                  ),
                ],
              ),
        );
      }
      _refreshPresents();
    } catch (e) {
      if (mounted) setState(() => _enCours = false);
      if (!mounted) return;
      showApiError(context, e);
    }
  }

  Future<void> _sortie(CheckinEnfant checkin) async {
    if (_lectureSeule) {
      _afficher('Lecture seule.', succes: false);
      return;
    }
    final codeEnfant = TextEditingController(text: _codeEnfant.text);
    final codeParent = TextEditingController(text: _codeParent.text);
    final secretSortie = TextEditingController();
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
                Text(checkin.enfantNom ?? checkin.codeAffiche),
                const SizedBox(height: 16),
                TextField(
                  controller: codeEnfant,
                  decoration: const InputDecoration(
                    labelText: 'Code enfant',
                    hintText: '#KIDS-XXXX',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeParent,
                  decoration: const InputDecoration(
                    labelText: 'Code parent',
                    hintText: 'Matricule',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: secretSortie,
                  decoration: const InputDecoration(
                    labelText: 'Secret de sortie',
                    hintText: 'XXXX-XXXX remis à l’arrivée',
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
        secretSortie: secretSortie.text.trim().toUpperCase(),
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
      _afficher('Lecture seule.', succes: false);
      return;
    }
    final message = TextEditingController();
    var ok = false;
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Alerte au parent'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(checkin.enfantNom ?? checkin.codeAffiche),
                const SizedBox(height: 12),
                TextField(
                  controller: message,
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
                child: const Text('Envoyer'),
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
      _afficher('Alerte enregistrée.', succes: true);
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
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                SegmentsMaquette(
                  libelles: const ['1. QR parent', '2. QR enfant'],
                  index: _etapeParent ? 0 : 1,
                  onChanged: (i) => setState(() => _etapeParent = i == 0),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 180,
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
                              (context, error) => Container(
                                color: PaletteEsc.blanc,
                                alignment: Alignment.center,
                                child: const Text(
                                  'Caméra indisponible.',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 15,
                                    color: PaletteEsc.texteSecondaire,
                                  ),
                                ),
                              ),
                        ),
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: Material(
                            color: _torche ? PaletteEsc.bleu : PaletteEsc.blanc,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                setState(() => _torche = !_torche);
                                _controller.toggleTorch();
                              },
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Center(
                                  child: IconeLucide(
                                    nom: 'flashlight',
                                    taille: 20,
                                    couleur:
                                        _torche
                                            ? PaletteEsc.blanc
                                            : PaletteEsc.bleu,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                      fontWeight: FontWeight.w700,
                      color: _succes ? PaletteEsc.texte : PaletteEsc.rouge,
                    ),
                  ),
                ],
                if (lectureSeule) ...[
                  const SizedBox(height: 12),
                  const EtatVideMaquette(message: 'Lecture seule'),
                ],
                const TitreSectionMaquette(titre: 'Parent'),
                _carte([
                  _ChampListeCheckin(
                    libelle: 'Parent',
                    valeur: parent?.fullName ?? 'Choisir le parent',
                    onTap: lectureSeule ? null : _choisirParent,
                  ),
                  const SizedBox(height: 12),
                  _ChampCheckin(
                    libelle: 'Code parent',
                    controller: _codeParent,
                    actif: !lectureSeule,
                    majuscules: true,
                  ),
                ]),
                const TitreSectionMaquette(titre: 'Enfant'),
                _carte([
                  _ChampListeCheckin(
                    libelle: 'Enfant',
                    valeur: enfant?.fullName ?? 'Choisir l’enfant',
                    onTap: lectureSeule ? null : _choisirEnfant,
                  ),
                  const SizedBox(height: 12),
                  _ChampCheckin(
                    libelle: 'Code enfant',
                    controller: _codeEnfant,
                    actif: !lectureSeule,
                    majuscules: true,
                  ),
                  const SizedBox(height: 12),
                  _ChampCheckin(
                    libelle: 'Salle',
                    controller: _salle,
                    actif: !lectureSeule,
                  ),
                  const SizedBox(height: 12),
                  _ChampCheckin(
                    libelle: 'Allergie',
                    controller: _allergie,
                    actif: !lectureSeule,
                  ),
                ]),
                const TitreSectionMaquette(titre: 'Présents du jour'),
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
                      return const EtatVideMaquette(message: 'Aucun enfant');
                    }
                    final enClasse = presents.where((c) => c.enClasse).length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            '${pluriel(presents.length, 'enfant enregistré', 'enfants enregistrés')}'
                            ', $enClasse en classe',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ),
                        ListeMaquette(
                          bas: 0,
                          enfants: [
                            for (var i = 0; i < presents.length; i++)
                              _lignePresent(
                                presents[i],
                                lectureSeule,
                                i < presents.length - 1,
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
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _enCours ? null : _checkin,
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Enregistrer l’arrivée',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _carte(List<Widget> enfants) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: enfants,
      ),
    );
  }

  Widget _lignePresent(CheckinEnfant c, bool lectureSeule, bool separateur) {
    final dessous = [
      if (c.salle != null) 'Salle ${c.salle}',
      if (c.parentNom != null) c.parentNom!,
      if (c.allergie != null) 'Allergie : ${c.allergie}',
      if (c.alerte) 'Alerte envoyée',
      c.enClasse ? 'En classe' : 'Sorti',
    ].join(' · ');
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'baby',
                    taille: 22,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MaquetteNomUneLigne(
                      texte: '${c.enfantNom ?? 'Enfant'} ${c.codeAffiche}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    Text(
                      dessous,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              if (c.enClasse && !lectureSeule) ...[
                BoutonIconeEnteteMaquette(
                  icone: 'bell-ring',
                  tooltip: 'Alerte au parent',
                  onPressed: () => _alerte(c),
                ),
                const SizedBox(width: 8),
                BoutonIconeEnteteMaquette(
                  icone: 'log-out',
                  tooltip: 'Sortie',
                  onPressed: () => _sortie(c),
                ),
              ] else if (!c.enClasse)
                const IconeLucide(
                  nom: 'check',
                  taille: 22,
                  couleur: PaletteEsc.texteSecondaire,
                ),
            ],
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

class _ChampCheckin extends StatelessWidget {
  final String libelle;
  final TextEditingController controller;
  final bool actif;
  final bool majuscules;

  const _ChampCheckin({
    required this.libelle,
    required this.controller,
    required this.actif,
    this.majuscules = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          enabled: actif,
          textCapitalization:
              majuscules
                  ? TextCapitalization.characters
                  : TextCapitalization.none,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15.5,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: PaletteEsc.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChampListeCheckin extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback? onTap;

  const _ChampListeCheckin({
    required this.libelle,
    required this.valeur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: PaletteEsc.surface,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      valeur,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const IconeLucide(
                    nom: 'chevron-down',
                    taille: 20,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
