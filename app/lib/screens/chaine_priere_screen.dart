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
/// Entrée fidèle Menu Prière, et 3e onglet de l’écran Prière
/// admin. Le titre de contenu garde Chaîne de prière.
class ChainePriereScreen extends StatelessWidget {
  const ChainePriereScreen({super.key, this.jourInitial});

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prière')),
      body: ChainePriereContenu(jourInitial: jourInitial),
    );
  }
}

/// Contenu de la chaîne, sans Scaffold : réutilisé par l'onglet
/// « Chaîne de prière » de l’écran Prière.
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
  List<ProgrammeChainePriere> _programmes = const [];
  bool _modeDeplacement = false;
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
            nouvelleHeure: creneau.heure, nouvelleMinute: creneau.minute, jour: _selectionIso);
        _modeDeplacement = false;
        if (mounted) showSuccess(context, 'Créneau déplacé.');
      } else {
        await api.prendreCreneauPriere(
            heure: creneau.heure, minute: creneau.minute, jour: _selectionIso);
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
          heure: creneau.heure, minute: creneau.minute, jour: _selectionIso);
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
      await context.read<AppState>().api
          .setRappelChainePriere(jour: _selectionIso, rappelMinutes: minutes);
      if (mounted) {
        showSuccess(context, minutes == null ? 'Rappel retiré.' : 'Rappel $minutes minutes avant.');
      }
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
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
            '${jour.heuresCouvertes} / ${jour.totalCreneaux} créneaux couverts',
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
              value: jour.totalCreneaux == 0 ? 0 : jour.heuresCouvertes / jour.totalCreneaux,
              minHeight: 8,
              backgroundColor: PaletteEsc.boutonSecondaire,
              valueColor: const AlwaysStoppedAnimation<Color>(
                PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (jour.programme != null) ...[
            const SizedBox(height: 12),
            Text(jour.programme!.theme,
                style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.bold, color: PaletteEsc.texte)),
            if (jour.programme!.but != null)
              Text(jour.programme!.but!,
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 14, color: PaletteEsc.texteSecondaire)),
            if (!jour.programme!.publie)
              const Text('Non publié', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: PaletteEsc.rouge)),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            Chip(label: Text('${jour.heuresCouvertes} couverts')),
            Chip(label: Text('${jour.trous} trous')),
          ]),
          if (jour.heuresCouvertes == 0) ...[
            const SizedBox(height: 8),
            const Text(
              'Aucun créneau couvert pour ce jour.',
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
              setState(() { _selection = jourSeulChaine(jour); _jour = null; _charge = false; });
              _charger();
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 52,
              decoration: BoxDecoration(
                color: choisi ? PaletteEsc.bleu : PaletteEsc.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${jour.day}',
                    style: TextStyle(fontWeight: FontWeight.bold,
                        color: choisi ? PaletteEsc.blanc : PaletteEsc.texte)),
                Text(programme == null ? '—' : '${programme.couverts}/${programme.total}',
                    style: TextStyle(fontSize: 11,
                        color: choisi ? PaletteEsc.blanc : PaletteEsc.texteSecondaire)),
                if (programme != null && programme.trous > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(color: PaletteEsc.rouge, borderRadius: BorderRadius.circular(999)),
                    child: Text('${programme.trous}',
                        style: const TextStyle(fontSize: 10, color: PaletteEsc.blanc, fontWeight: FontWeight.bold)),
                  ),
              ]),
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
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Programmer la chaîne'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ChampEsc(controller: theme, libelle: 'Thème'),
              const SizedBox(height: 12),
              ChampEsc(controller: but, libelle: 'But, facultatif'),
              const SizedBox(height: 12),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Date de début'),
                  subtitle: Text(libelleDateChaine(debut)),
                  onTap: () async {
                    final d = await showDatePicker(context: ctx, initialDate: debut,
                        firstDate: DateTime.now().subtract(const Duration(days: 1)),
                        lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setLocal(() { debut = d; if (fin.isBefore(d)) fin = d; });
                  }),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Date de fin'),
                  subtitle: Text(libelleDateChaine(fin)),
                  onTap: () async {
                    final d = await showDatePicker(context: ctx, initialDate: fin,
                        firstDate: debut, lastDate: debut.add(const Duration(days: 30)));
                    if (d != null) setLocal(() => fin = d);
                  }),
              Row(children: [
                Expanded(child: DropdownButtonFormField<int>(
                  initialValue: heureDebut, decoration: const InputDecoration(labelText: 'Début'),
                  items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('$h h'))],
                  onChanged: (v) => setLocal(() => heureDebut = v ?? 0))),
                const SizedBox(width: 12),
                Expanded(child: DropdownButtonFormField<int>(
                  initialValue: heureFin, decoration: const InputDecoration(labelText: 'Fin'),
                  items: [for (var h = 1; h <= 24; h++) DropdownMenuItem(value: h, child: Text('$h h'))],
                  onChanged: (v) => setLocal(() => heureFin = v ?? 24))),
              ]),
              const SizedBox(height: 12),
              SegmentedButton<int>(
                segments: const [ButtonSegment(value: 30, label: Text('30 min')),
                    ButtonSegment(value: 60, label: Text('60 min'))],
                selected: {duree},
                onSelectionChanged: (v) => setLocal(() => duree = v.first)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Publier'),
                  value: publie, onChanged: (v) => setLocal(() => publie = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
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
        theme: theme.text.trim(), but: but.text.trim().isEmpty ? null : but.text.trim(),
        dateDebut: jourIsoChaine(debut), dateFin: jourIsoChaine(fin),
        heureDebut: heureDebut, heureFin: heureFin, dureeMinutes: duree, publie: publie);
      if (mounted) showSuccess(context, publie ? 'Chaîne publiée.' : 'Programme enregistré.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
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
                      texte: libelleCreneauPriere(creneau.heure, creneau.minute, creneau.dureeMinutes),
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
                  key: Key('prendre-${creneau.heure}-${creneau.minute}'),
                  onPressed: () => _prendre(creneau),
                  child: Text(_modeDeplacement ? 'Déplacer ici' : 'Prendre'),
                ),
              if (mien && !lectureSeule) ...[
                TextButton(
                  key: const Key('deplacer-creneau'),
                  onPressed: () => setState(() => _modeDeplacement = !_modeDeplacement),
                  child: Text(_modeDeplacement ? 'Annuler' : 'Déplacer'),
                ),
                TextButton(
                  key: Key('liberer-${creneau.heure}-${creneau.minute}'),
                  onPressed: () => _liberer(creneau),
                  child: const Text('Libérer'),
                ),
              ],
            ],
          ),
        ),
        if (mien && !lectureSeule)
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 6, children: [
              const Padding(padding: EdgeInsets.only(top: 8), child: Text('Rappel')),
              for (final m in <int?>[null, 15, 30, 60])
                ChoiceChip(
                  label: Text(m == null ? 'Aucun' : '$m min'),
                  selected: creneau.rappelMinutes == m,
                  onSelected: (_) => _rappel(m),
                ),
            ]),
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
          TitreListeEsc(
            titre: 'Chaîne de prière',
            action: _adminProgramme
                ? IconButton(
                    key: const Key('programmer-chaine'),
                    tooltip: 'Programmer',
                    icon: const IconeLucide(nom: 'calendar-plus', taille: 22),
                    onPressed: _programmer,
                  )
                : null,
          ),
          const SizedBox(height: 12),
          _calendrier(),
          const SizedBox(height: 12),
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
