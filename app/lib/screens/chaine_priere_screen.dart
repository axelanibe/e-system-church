import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/chaine_priere.dart';
import '../state/app_state.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Chaîne de prière (lot 3d) : 24 créneaux d'une heure par jour, un
/// membre par créneau, un créneau par membre et par jour. Adapté de
/// Connexion Prophétique (maquette : carte hero, compteur des heures
/// couvertes, filtres par moment, créneaux Libre, Couvert ou Votre
/// créneau, badge « En cours », jours passés en lecture seule), avec
/// la palette violet/or d'e-System Church. Les prénoms viennent du
/// serveur, jamais inventés ; sans créneau pris, l'état vide est
/// explicite (« Aucune heure couverte pour ce jour. »).
///
/// Entrée dans l'application : 3e onglet de l'écran Prières
/// (Modules → Prières), une seule entrée par fonctionnalité.
class ChainePriereScreen extends StatelessWidget {
  const ChainePriereScreen({super.key, this.jourInitial});

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chaîne de prière')),
      body: ChainePriereContenu(jourInitial: jourInitial),
    );
  }
}

/// Contenu de la chaîne, sans Scaffold : réutilisé par l'onglet
/// « Chaîne de prière » de l'écran Prières.
class ChainePriereContenu extends StatefulWidget {
  const ChainePriereContenu({super.key, this.jourInitial});

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  @override
  State<ChainePriereContenu> createState() => _ChainePriereContenuState();
}

class _ChainePriereContenuState extends State<ChainePriereContenu> {
  late DateTime _selection;
  ChainePriereJour? _jour;
  bool _charge = false;
  bool _enCours = false;
  MomentChaine? _filtre;

  String get _selectionIso => jourIsoChaine(_selection);

  @override
  void initState() {
    super.initState();
    _selection = jourSeulChaine(widget.jourInitial ?? DateTime.now());
    _charger();
  }

  Future<void> _charger() async {
    try {
      final jour = await context.read<AppState>().api.getChainePriere(
        jour: _selectionIso,
      );
      if (!mounted) return;
      setState(() {
        _jour = jour;
        _charge = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _charge = true);
      showApiError(context, e);
    }
  }

  void _changerJour(int jours) {
    setState(() {
      _selection = jourSeulChaine(_selection.add(Duration(days: jours)));
      _jour = null;
      _charge = false;
    });
    _charger();
  }

  Future<void> _prendre(CreneauPriere creneau) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Prendre ce créneau ?'),
            content: Text(
              'Vous vous engagez à prier de ${creneau.heure} h à '
              '${(creneau.heure + 1) % 24} h, '
              '${libelleDateChaine(_selection)}.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Prendre'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.prendreCreneauPriere(
        heure: creneau.heure,
        jour: _selectionIso,
      );
      if (mounted) showSuccess(context, 'Créneau pris. Merci !');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _liberer(CreneauPriere creneau) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Libérer votre créneau ?'),
            content: Text(
              'Votre créneau de ${creneau.heure} h à '
              '${(creneau.heure + 1) % 24} h, '
              '${libelleDateChaine(_selection)}, redeviendra libre.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Libérer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.libererCreneauPriere(
        heure: creneau.heure,
        jour: _selectionIso,
      );
      if (mounted) showSuccess(context, 'Créneau libéré.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _enTete(ChainePriereJour jour) {
    final aujourdHui = DateTime.tryParse(jour.aujourdHui) ?? DateTime.now();
    final estAujourdHui = jour.estAujourdHui;
    return BlocGrisEsc(
      enfant: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BoutonRondGris(
                icone: 'chevron-left',
                tooltip: 'Jour précédent',
                onPressed: () => _changerJour(-1),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NomUneLigne(
                      texte: libelleDateChaine(_selection),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        color: PaletteEsc.texte,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      libelleRelatifChaine(_selection, aujourdHui),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              if (!estAujourdHui)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selection = jourSeulChaine(aujourdHui);
                      _jour = null;
                      _charge = false;
                    });
                    _charger();
                  },
                  child: const Text('Aujourd’hui'),
                ),
              BoutonRondGris(
                icone: 'chevron-right',
                tooltip: 'Jour suivant',
                onPressed: () => _changerJour(1),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '${jour.heuresCouvertes} / $nbCreneauxPriere heures couvertes',
            style: const TextStyle(
              fontFamily: 'Inter',
              color: PaletteEsc.texte,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: jour.heuresCouvertes / nbCreneauxPriere,
              minHeight: 8,
              backgroundColor: PaletteEsc.boutonSecondaire,
              valueColor: const AlwaysStoppedAnimation<Color>(
                PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (jour.heuresCouvertes == 0) ...[
            const SizedBox(height: 8),
            const Text(
              'Aucune heure couverte pour ce jour.',
              style: TextStyle(
                fontFamily: 'Inter',
                color: PaletteEsc.texteSecondaire,
                fontSize: 14,
              ),
            ),
          ],
          if (jour.estPasse) ...[
            const SizedBox(height: 8),
            const Text(
              'Jour passé — lecture seule.',
              style: TextStyle(
                fontFamily: 'Inter',
                color: PaletteEsc.texteSecondaire,
                fontSize: 14,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filtres() {
    const choix = <(String, MomentChaine?)>[
      ('Toutes', null),
      ('Nuit', MomentChaine.nuit),
      ('Matin', MomentChaine.matin),
      ('Après-midi', MomentChaine.apresMidi),
      ('Soir', MomentChaine.soir),
    ];
    return Padding(
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (label, moment) in choix)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _filtre == moment,
                  selectedColor: PaletteEsc.boutonSecondaire,
                  backgroundColor: PaletteEsc.surface,
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    fontWeight:
                        _filtre == moment ? FontWeight.bold : FontWeight.normal,
                    color: PaletteEsc.texte,
                  ),
                  onSelected: (_) => setState(() => _filtre = moment),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _ligne(CreneauPriere creneau, ChainePriereJour jour) {
    final mien = creneau.estMien(jour.monMemberId);
    final enCours = jour.estAujourdHui && creneau.heure == DateTime.now().hour;
    final lectureSeule = jour.estPasse || _enCours;
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: PaletteEsc.boutonSecondaire,
                child:
                    creneau.estLibre
                        ? const IconeLucide(
                          nom: 'clock',
                          couleur: PaletteEsc.texteSecondaire,
                        )
                        : Text(
                          initialesDepuisPrenom(creneau.prenom),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.texte,
                          ),
                        ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    NomUneLigne(
                      texte: libelleCreneauPriere(creneau.heure),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    Text(
                      creneau.estLibre
                          ? 'Libre'
                          : mien
                          ? 'Votre créneau'
                          : 'Couvert par ${creneau.prenom}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              if (enCours)
                const Text(
                  'En cours',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
              if (!creneau.estLibre && !mien)
                const Text(
                  'Couvert',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              if (creneau.estLibre && !lectureSeule)
                TextButton(
                  key: Key('prendre-${creneau.heure}'),
                  onPressed: () => _prendre(creneau),
                  child: const Text('Prendre'),
                ),
              if (mien && !lectureSeule)
                TextButton(
                  key: Key('liberer-${creneau.heure}'),
                  onPressed: () => _liberer(creneau),
                  child: const Text('Libérer'),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: PaletteEsc.surface),
      ],
    );
  }

  /// Sujet de prière privé, lot 6. Envoi seul, aucune liste des
  /// sujets des autres. Confidentiel toujours.
  Future<void> _sujetPrive() async {
    final sujetController = TextEditingController();
    final detailsController = TextEditingController();
    final envoyer = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Sujet de prière privé'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Votre sujet part en privé à votre église. '
                    'Il ne s’affiche pas publiquement.',
                    style: TextStyle(fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(controller: sujetController, libelle: 'Sujet'),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: detailsController,
                    libelle: 'Détails, facultatif',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Envoyer'),
              ),
            ],
          ),
    );
    if (envoyer != true || !mounted) return;
    final sujet = sujetController.text.trim();
    if (sujet.length < 2) {
      showApiError(context, 'Entrez un sujet, 2 lettres au minimum.');
      return;
    }
    try {
      await context.read<AppState>().api.createDemandePriere(
        sujet: sujet,
        details:
            detailsController.text.trim().isEmpty
                ? null
                : detailsController.text.trim(),
        confidentiel: true,
      );
      if (mounted) showSuccess(context, 'Sujet de prière envoyé en privé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_charge) return const AppLoading();
    final jour = _jour;
    if (jour == null) {
      return AppError(
        message: 'Impossible de charger la chaîne de prière.',
        onRetry: _charger,
      );
    }
    final creneaux = creneauxFiltresChaine(jour.creneaux, _filtre);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const TitreListeEsc(titre: 'Chaîne de prière'),
          const SizedBox(height: 16),
          _enTete(jour),
          const SizedBox(height: 16),
          _filtres(),
          const SizedBox(height: 8),
          for (final creneau in creneaux) _ligne(creneau, jour),
          const TitreSectionEsc(titre: 'Sujet de prière'),
          LignePlateEsc(
            icone: 'flame',
            titre: 'Envoyer un sujet de prière privé',
            sousTitre: 'Privé, jamais affiché publiquement',
            separateur: false,
            onTap: _sujetPrive,
          ),
        ],
      ),
    );
  }
}
