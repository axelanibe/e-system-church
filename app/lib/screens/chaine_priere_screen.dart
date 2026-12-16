import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/chaine_priere.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Chaîne de prière (lot 3d) : 24 créneaux d'une heure par jour, un
/// membre par créneau, un créneau par membre et par jour. Adapté de
/// Connexion Prophétique (maquette : carte hero, compteur des heures
/// couvertes, filtres par moment, créneaux Libre, Couvert ou Votre
/// créneau, badge « En cours », jours passés en lecture seule), avec
/// la palette violet/or d'e-System Church. Les prénoms viennent du
/// serveur, jamais inventés ; sans créneau pris, l'état vide est
/// explicite (« Aucune heure couverte pour ce jour. »).
///
/// Entrée fidèle Menu Prière, et 3e onglet de l’écran Prière
/// admin. Le titre de contenu garde Chaîne de prière.
class ChainePriereScreen extends StatelessWidget {
  const ChainePriereScreen({super.key, this.jourInitial});

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Prière')),
      body: ChainePriereContenu(jourInitial: jourInitial),
    );
  }
}

/// Contenu de la chaîne, sans Scaffold : réutilisé par l'onglet
/// « Chaîne de prière » de l’écran Prière.
class ChainePriereContenu extends StatefulWidget {
  const ChainePriereContenu({
    super.key,
    this.jourInitial,
    this.titreVisible = true,
  });

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  /// Faux dans l'onglet Chaîne de Prière, titre déjà porté
  /// par le segment.
  final bool titreVisible;

  @override
  State<ChainePriereContenu> createState() => _ChainePriereContenuState();
}

class _ChainePriereContenuState extends State<ChainePriereContenu> {
  late DateTime _selection;
  ChainePriereJour? _jour;
  bool _charge = false;
  bool _enCours = false;
  List<ProgrammeChainePriere> _programmes = const [];
  bool _modeDeplacement = false;
  final _recherche = TextEditingController();
  String _requete = '';
  String? _filtreCreneau;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  bool get _adminProgramme {
    final role = context.read<AppState>().role;
    return role == 'admin_eglise' || role == 'responsable_culte';
  }

  String get _selectionIso => jourIsoChaine(_selection);

  @override
  void initState() {
    super.initState();
    _selection = jourSeulChaine(widget.jourInitial ?? DateTime.now());
    _charger();
  }

  Future<void> _charger() async {
    try {
      final api = context.read<AppState>().api;
      final jour = await api.getChainePriere(jour: _selectionIso);
      List<ProgrammeChainePriere> programmes = const [];
      try {
        programmes = await api.getProgrammesChainePriere(
          debut: jourIsoChaine(_selection.subtract(const Duration(days: 3))),
          fin: jourIsoChaine(_selection.add(const Duration(days: 10))),
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _jour = jour;
        _programmes = programmes;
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
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      final api = context.read<AppState>().api;
      if (_modeDeplacement) {
        await api.deplacerCreneauPriere(
          nouvelleHeure: creneau.heure,
          nouvelleMinute: creneau.minute,
          jour: _selectionIso,
        );
        _modeDeplacement = false;
        if (mounted) showSuccess(context, 'Créneau déplacé.');
      } else {
        await api.prendreCreneauPriere(
          heure: creneau.heure,
          minute: creneau.minute,
          jour: _selectionIso,
        );
        if (mounted) showSuccess(context, 'Créneau pris. Merci !');
      }
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _liberer(CreneauPriere creneau) async {
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.libererCreneauPriere(
        heure: creneau.heure,
        minute: creneau.minute,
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

  Future<void> _rappel(int? minutes) async {
    try {
      await context.read<AppState>().api.setRappelChainePriere(
        jour: _selectionIso,
        rappelMinutes: minutes,
      );
      if (mounted) {
        showSuccess(
          context,
          minutes == null ? 'Rappel retiré.' : 'Rappel $minutes minutes avant.',
        );
      }
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Carte chaîne, maquette exacte. Bleu profond #0B3D91,
  /// rayon 20, intérieur 18, date en majuscules, thème 21,
  /// pilules, progression blanche. Compteur une seule fois.
  Widget _enTete(ChainePriereJour jour) {
    final aujourdHui = DateTime.tryParse(jour.aujourdHui) ?? DateTime.now();
    final estAujourdHui = jour.estAujourdHui;
    Widget pilule(String texte, {bool pleine = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color:
              pleine
                  ? PaletteEsc.blanc
                  : PaletteEsc.blanc.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          texte,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: pleine ? PaletteEsc.bleuProfond : PaletteEsc.blanc,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuProfond,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BoutonRondGris(
                icone: 'minus',
                tooltip: 'Jour précédent',
                onPressed: () => _changerJour(-1),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      libelleDateChaine(_selection).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: PaletteEsc.blanc.withValues(alpha: 0.85),
                      ),
                    ),
                    Text(
                      libelleRelatifChaine(_selection, aujourdHui),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.blanc.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              if (!estAujourdHui)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: PaletteEsc.blanc,
                    minimumSize: const Size(44, 44),
                  ),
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
                icone: 'plus',
                tooltip: 'Jour suivant',
                onPressed: () => _changerJour(1),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            jour.programme?.theme ?? 'Chaîne de prière',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.blanc,
            ),
          ),
          if (jour.programme?.but != null)
            Text(
              jour.programme!.but!,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                height: 1.45,
                color: PaletteEsc.blanc.withValues(alpha: 0.92),
              ),
            ),
          if (jour.programme != null && !jour.programme!.publie)
            const Text(
              'Non publié',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.blanc,
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              pilule(
                '${jour.heuresCouvertes} / ${jour.totalCreneaux} créneaux couverts',
              ),
              if (jour.trous > 0) pilule('${jour.trous} libres', pleine: true),
              if (jour.estPasse) pilule('Jour passé, lecture seule'),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value:
                  jour.totalCreneaux == 0
                      ? 0
                      : jour.heuresCouvertes / jour.totalCreneaux,
              minHeight: 6,
              backgroundColor: PaletteEsc.blanc.withValues(alpha: 0.28),
              valueColor: const AlwaysStoppedAnimation<Color>(PaletteEsc.blanc),
            ),
          ),
        ],
      ),
    );
  }

  Widget _calendrier() {
    final parJour = {for (final p in _programmes) p.dateJour: p};
    final debut = _selection.subtract(const Duration(days: 3));
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 14,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final jour = debut.add(Duration(days: i));
          final iso = jourIsoChaine(jour);
          final programme = parJour[iso];
          final choisi = iso == _selectionIso;
          return InkWell(
            key: Key('jour-chaine-$iso'),
            onTap: () {
              setState(() {
                _selection = jourSeulChaine(jour);
                _jour = null;
                _charge = false;
              });
              _charger();
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 52,
              decoration: BoxDecoration(
                color: choisi ? PaletteEsc.bleu : PaletteEsc.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${jour.day}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: choisi ? PaletteEsc.blanc : PaletteEsc.texte,
                    ),
                  ),
                  Text(
                    programme == null
                        ? '—'
                        : '${programme.couverts}/${programme.total}',
                    style: TextStyle(
                      fontSize: 11,
                      color:
                          choisi
                              ? PaletteEsc.blanc
                              : PaletteEsc.texteSecondaire,
                    ),
                  ),
                  if (programme != null && programme.trous > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: PaletteEsc.rouge,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${programme.trous}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: PaletteEsc.blanc,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _programmer() async {
    final theme = TextEditingController(text: _jour?.programme?.theme ?? '');
    final but = TextEditingController(text: _jour?.programme?.but ?? '');
    var debut = _selection;
    var fin = _selection;
    var heureDebut = _jour?.programme?.heureDebut ?? 0;
    var heureFin = _jour?.programme?.heureFin ?? 24;
    var duree = _jour?.programme?.dureeMinutes ?? 60;
    var publie = _jour?.programme?.publie ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setLocal) => AlertDialog(
                  title: const Text('Programmer la chaîne'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ChampEsc(controller: theme, libelle: 'Thème'),
                        const SizedBox(height: 12),
                        ChampEsc(controller: but, libelle: 'But, facultatif'),
                        const SizedBox(height: 12),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Date de début'),
                          subtitle: Text(libelleDateChaine(debut)),
                          onTap: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: debut,
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 1),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365),
                              ),
                            );
                            if (d != null) {
                              setLocal(() {
                                debut = d;
                                if (fin.isBefore(d)) fin = d;
                              });
                            }
                          },
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Date de fin'),
                          subtitle: Text(libelleDateChaine(fin)),
                          onTap: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: fin,
                              firstDate: debut,
                              lastDate: debut.add(const Duration(days: 30)),
                            );
                            if (d != null) setLocal(() => fin = d);
                          },
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: heureDebut,
                                decoration: const InputDecoration(
                                  labelText: 'Début',
                                ),
                                items: [
                                  for (var h = 0; h < 24; h++)
                                    DropdownMenuItem(
                                      value: h,
                                      child: Text('$h h'),
                                    ),
                                ],
                                onChanged:
                                    (v) => setLocal(() => heureDebut = v ?? 0),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: heureFin,
                                decoration: const InputDecoration(
                                  labelText: 'Fin',
                                ),
                                items: [
                                  for (var h = 1; h <= 24; h++)
                                    DropdownMenuItem(
                                      value: h,
                                      child: Text('$h h'),
                                    ),
                                ],
                                onChanged:
                                    (v) => setLocal(() => heureFin = v ?? 24),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(value: 30, label: Text('30 min')),
                            ButtonSegment(value: 60, label: Text('60 min')),
                          ],
                          selected: {duree},
                          onSelectionChanged:
                              (v) => setLocal(() => duree = v.first),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Publier'),
                          value: publie,
                          onChanged: (v) => setLocal(() => publie = v),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    if (theme.text.trim().length < 2 || heureDebut >= heureFin) {
      showApiError(context, 'Thème obligatoire et plage horaire valide.');
      return;
    }
    try {
      await context.read<AppState>().api.creerProgrammeChainePriere(
        theme: theme.text.trim(),
        but: but.text.trim().isEmpty ? null : but.text.trim(),
        dateDebut: jourIsoChaine(debut),
        dateFin: jourIsoChaine(fin),
        heureDebut: heureDebut,
        heureFin: heureFin,
        dureeMinutes: duree,
        publie: publie,
      );
      if (mounted) {
        showSuccess(
          context,
          publie ? 'Chaîne publiée.' : 'Programme enregistré.',
        );
      }
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Grille des créneaux, maquette exacte. Trois colonnes,
  /// écart 8, tuile 66 minimum, libre bordée bleue, prise
  /// atténuée avec prénom, mon heure bleu profond.
  Widget _grille(List<CreneauPriere> tous, ChainePriereJour jour) {
    final creneaux =
        tous.where((c) {
          if (_filtreCreneau == 'libres' && !c.estLibre) return false;
          if (_filtreCreneau == 'couverts' && c.estLibre) return false;
          if (_filtreCreneau == 'miens' && !c.estMien(jour.monMemberId)) {
            return false;
          }
          if (_requete.isNotEmpty &&
              !normaliserSansAccentsMaquette(
                '${c.heure} h ${c.minute} ${c.prenom}',
              ).contains(normaliserSansAccentsMaquette(_requete))) {
            return false;
          }
          return true;
        }).toList();
    if (creneaux.isEmpty) {
      return const EtatVideMaquette(message: 'Aucun créneau.');
    }
    final lectureSeule = jour.estPasse || _enCours;
    Widget tuile(CreneauPriere c) {
      final mien = c.estMien(jour.monMemberId);
      final libre = c.estLibre;
      final heure =
          '${c.heure} h${c.minute == 0 ? '' : ' ${c.minute.toString().padLeft(2, '0')}'}';
      final fond = mien ? PaletteEsc.bleuProfond : PaletteEsc.blanc;
      final avant =
          mien
              ? PaletteEsc.blanc
              : libre
              ? PaletteEsc.bleu
              : PaletteEsc.texte;
      final sous =
          mien
              ? 'Mon heure'
              : libre
              ? (_modeDeplacement ? 'Déplacer ici' : 'Libre')
              : c.prenom;
      return Material(
        color: fond,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key:
              libre && !lectureSeule
                  ? Key('prendre-${c.heure}-${c.minute}')
                  : null,
          onTap: libre && !lectureSeule ? () => _prendre(c) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color:
                    mien
                        ? PaletteEsc.bleuProfond
                        : libre
                        ? PaletteEsc.bleu
                        : PaletteEsc.ligne,
                width: 2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  heure,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: avant.withValues(alpha: !libre && !mien ? 0.5 : 1),
                  ),
                ),
                Text(
                  sous,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color:
                        mien
                            ? PaletteEsc.blanc.withValues(alpha: 0.9)
                            : libre
                            ? PaletteEsc.bleu
                            : PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.45,
      children: [for (final c in creneaux) tuile(c)],
    );
  }

  /// Mon heure, rappel, déplacer, libérer. Boutons touche 44,
  /// aucun bouton noyé dans la grille.
  Widget _monHeure(ChainePriereJour jour) {
    CreneauPriere? mien;
    for (final c in jour.creneaux) {
      if (c.estMien(jour.monMemberId)) mien = c;
    }
    if (mien == null || jour.estPasse) return const SizedBox.shrink();
    final c = mien;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreSectionEsc(
          titre:
              'Mon heure, ${libelleCreneauPriere(c.heure, c.minute, c.dureeMinutes)}',
        ),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Rappel'),
            for (final m in <int?>[null, 15, 30, 60])
              ChoiceChip(
                label: Text(m == null ? 'Aucun' : '$m min'),
                selected: c.rappelMinutes == m,
                onSelected: (_) => _rappel(m),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('deplacer-creneau'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed:
                    () => setState(() => _modeDeplacement = !_modeDeplacement),
                child: Text(_modeDeplacement ? 'Annuler' : 'Déplacer'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                key: Key('liberer-${c.heure}-${c.minute}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: _enCours ? null : () => _liberer(c),
                child: const Text('Libérer'),
              ),
            ),
          ],
        ),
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
    final creneaux = jour.creneaux;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          if (widget.titreVisible)
            TitreListeEsc(
              titre: 'Chaîne de prière',
              action:
                  _adminProgramme
                      ? BoutonRondGris(
                        key: const Key('programmer-chaine'),
                        icone: 'calendar-plus',
                        tooltip: 'Programmer',
                        onPressed: _programmer,
                      )
                      : null,
            )
          else if (_adminProgramme)
            Align(
              alignment: Alignment.centerRight,
              child: BoutonRondGris(
                key: const Key('programmer-chaine'),
                icone: 'calendar-plus',
                tooltip: 'Programmer',
                onPressed: _programmer,
              ),
            ),
          const SizedBox(height: 12),
          _calendrier(),
          const SizedBox(height: 12),
          _enTete(jour),
          _monHeure(jour),
          const SizedBox(height: 12),
          RechercheMaquette(
            controller: _recherche,
            hint: 'Rechercher',
            libelleAccessible: 'Rechercher un créneau',
            onChanged: (v) => setState(() => _requete = v.trim()),
          ),
          const SizedBox(height: 8),
          FiltreDeroulantMaquette<String?>(
            descripteur: DescripteurFiltreMaquette<String?>(
              libelle: 'Créneaux',
              hintRecherche: 'Rechercher',
              valeur: _filtreCreneau,
              valeurParDefaut: null,
              options: const [
                OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
                OptionFiltreMaquette<String?>(
                  valeur: 'libres',
                  libelle: 'Libres',
                ),
                OptionFiltreMaquette<String?>(
                  valeur: 'couverts',
                  libelle: 'Couverts',
                ),
                OptionFiltreMaquette<String?>(
                  valeur: 'miens',
                  libelle: 'Mon heure',
                ),
              ],
              onChanged: (v) => setState(() => _filtreCreneau = v),
            ),
          ),
          const TitreSectionEsc(titre: 'Heures'),
          _grille(creneaux, jour),
          const TitreSectionEsc(titre: 'Sujet de prière'),
          LignePlateEsc(
            icone: 'flame',
            titre: 'Envoyer un sujet de prière privé',
            separateur: false,
            onTap: _sujetPrive,
          ),
        ],
      ),
    );
  }
}
