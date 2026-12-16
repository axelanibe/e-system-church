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

/// Chaîne de prière fidèle smart, bleu profond #0B3D91,
/// blanc. Carte jour, thème réel en titre si servi, but
/// réel une ligne, pastilles compactes, progression.
/// Mon heure en avant, segments une ligne, grille compacte.
/// Choisir une heure libre, un toucher. Déplacer ou
/// libérer une réservation existante, confirmation.
/// Aucun badge doublé, aucun titre doublé, écritures
/// techniques cachées au fidèle. Prénoms serveur seulement,
/// jamais inventés.
///
/// Entrée fidèle Menu Prière et accueil. Réutilisé dans
/// l'onglet Chaîne de l'écran Prière admin, programmation
/// gardée pour les rôles autorisés.
class ChainePriereScreen extends StatelessWidget {
  const ChainePriereScreen({super.key, this.jourInitial});

  /// Jour affiché au départ, pour les tests, aujourd'hui sinon.
  final DateTime? jourInitial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Chaîne de prière')),
      body: ChainePriereContenu(jourInitial: jourInitial, titreVisible: false),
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
  String? _filtreCreneau;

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

  String _heureCourte(CreneauPriere c) =>
      c.minute == 0
          ? '${c.heure} h'
          : '${c.heure} h ${c.minute.toString().padLeft(2, '0')}';

  /// Confirmation avant de toucher une réservation
  /// existante, déplacement ou libération.
  Future<bool> _confirmer({
    required String titre,
    required String message,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(titre),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const Key('confirmer-chaine-priere'),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
    );
    return ok == true;
  }

  Future<void> _prendre(CreneauPriere creneau) async {
    if (_enCours) return;
    // Réservation existante, ce toucher est un déplacement
    // confirmé, jamais un second créneau ni une erreur.
    final deplacement = _modeDeplacement || _jour?.monCreneau != null;
    if (deplacement) {
      final ok = await _confirmer(
        titre: 'Déplacer mon heure',
        message: 'Déplacer votre heure à ${_heureCourte(creneau)} ?',
        action: 'Déplacer',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _enCours = true);
    try {
      final api = context.read<AppState>().api;
      if (deplacement) {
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
    final ok = await _confirmer(
      titre: 'Libérer mon heure',
      message: 'Libérer votre heure de ${_heureCourte(creneau)} ?',
      action: 'Libérer',
    );
    if (!ok || !mounted) return;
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

  /// Carte jour smart. Bleu profond #0B3D91, rayon 20,
  /// intérieur 16. Date et relatif, thème réel en titre
  /// seulement, but réel une ligne, pastilles compactes,
  /// progression blanche. Compteur une seule fois.
  Widget _enTete(ChainePriereJour jour) {
    final aujourdHui = DateTime.tryParse(jour.aujourdHui) ?? DateTime.now();
    final estAujourdHui = jour.estAujourdHui;
    final theme = (jour.programme?.theme ?? '').trim();
    final but = (jour.programme?.but ?? '').trim();
    final themeNormalise = theme
        .toLowerCase()
        .replaceAll('î', 'i')
        .replaceAll('è', 'e');
    // Sans thème réel distinct, aucun titre dans la carte.
    // Le titre Chaîne de prière vit déjà en barre ou segment.
    final afficherTheme =
        theme.isNotEmpty && themeNormalise != 'chaine de priere';
    Widget pilule(String texte, {bool pleine = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color:
              pleine
                  ? PaletteEsc.blanc
                  : PaletteEsc.blanc.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          texte,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: pleine ? PaletteEsc.bleuProfond : PaletteEsc.blanc,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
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
          if (afficherTheme) ...[
            const SizedBox(height: 12),
            Text(
              theme,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.blanc,
              ),
            ),
          ],
          if (but.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              but,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                height: 1.35,
                color: PaletteEsc.blanc.withValues(alpha: 0.92),
              ),
            ),
          ],
          // État de publication, rôles de programmation seuls.
          if (_adminProgramme &&
              jour.programme != null &&
              !jour.programme!.publie) ...[
            const SizedBox(height: 6),
            const Text(
              'Non publié',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.blanc,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (jour.programme != null)
                pilule(
                  '${jour.programme!.heureDebut} h à '
                  '${jour.programme!.heureFin} h',
                ),
              pilule('${jour.heuresCouvertes}/${jour.totalCreneaux} couvertes'),
              if (jour.trous > 0) pilule('${jour.trous} libres', pleine: true),
              if (jour.estPasse) pilule('Jour passé'),
            ],
          ),
          const SizedBox(height: 12),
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
      height: 62,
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
              width: 54,
              decoration: BoxDecoration(
                color: choisi ? PaletteEsc.bleuProfond : PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: choisi ? PaletteEsc.bleuProfond : PaletteEsc.ligne,
                ),
              ),
              // Aucun badge chiffré ici. Les libres vivent en
              // pastille dans la carte jour, une seule fois.
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    const [
                      'lun.',
                      'mar.',
                      'mer.',
                      'jeu.',
                      'ven.',
                      'sam.',
                      'dim.',
                    ][jour.weekday - 1],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color:
                          choisi
                              ? PaletteEsc.blanc.withValues(alpha: 0.85)
                              : PaletteEsc.texteSecondaire,
                    ),
                  ),
                  Text(
                    '${jour.day}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: choisi ? PaletteEsc.blanc : PaletteEsc.texte,
                    ),
                  ),
                  Text(
                    programme == null
                        ? ''
                        : '${programme.couverts}/${programme.total}',
                    style: TextStyle(
                      fontSize: 11,
                      color:
                          choisi
                              ? PaletteEsc.blanc.withValues(alpha: 0.85)
                              : PaletteEsc.texteSecondaire,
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

  /// Grille des heures smart compacte. Quatre colonnes au
  /// téléphone, plus sur grand écran, écart 8. Libre bordée
  /// bleue, touchable. Prise atténuée avec prénom réel.
  /// Mon heure bleu profond blanc. Vide compact par filtre.
  Widget _grille(List<CreneauPriere> tous, ChainePriereJour jour) {
    final creneaux =
        tous.where((c) {
          if (_filtreCreneau == 'libres' && !c.estLibre) return false;
          if (_filtreCreneau == 'couverts' && c.estLibre) return false;
          if (_filtreCreneau == 'miens' && !c.estMien(jour.monMemberId)) {
            return false;
          }
          return true;
        }).toList();
    if (creneaux.isEmpty) {
      return EtatVideMaquette(
        compact: true,
        message: switch (_filtreCreneau) {
          'libres' => 'Aucune heure libre.',
          'couverts' => 'Aucune heure couverte.',
          'miens' => 'Aucune heure choisie.',
          _ => 'Aucune heure.',
        },
      );
    }
    final lectureSeule = jour.estPasse || _enCours;
    final deplacement = _modeDeplacement || jour.monCreneau != null;
    Widget tuile(CreneauPriere c) {
      final mien = c.estMien(jour.monMemberId);
      final libre = c.estLibre;
      final heure = '${c.heure} h ${c.minute.toString().padLeft(2, '0')}';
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
              ? (deplacement ? 'Déplacer ici' : 'Libre')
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
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color:
                    mien
                        ? PaletteEsc.bleuProfond
                        : libre
                        ? PaletteEsc.bleu
                        : PaletteEsc.ligne,
                width: 1.5,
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
                    fontSize: 14.5,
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
                    fontSize: 11,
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

    return LayoutBuilder(
      builder: (context, contraintes) {
        final colonnes =
            contraintes.maxWidth >= 760
                ? 6
                : contraintes.maxWidth >= 520
                ? 5
                : 4;
        return GridView.count(
          crossAxisCount: colonnes,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.25,
          children: [for (final c in creneaux) tuile(c)],
        );
      },
    );
  }

  /// Segments une ligne, Tous, Libres, Couvertes, Mon heure.
  Widget _filtres() {
    const valeurs = <String?>[null, 'libres', 'couverts', 'miens'];
    return SegmentsMaquette(
      libelles: const ['Tous', 'Libres', 'Couvertes', 'Mon heure'],
      index: valeurs.indexOf(_filtreCreneau),
      onChanged: (i) => setState(() => _filtreCreneau = valeurs[i]),
    );
  }

  /// Mon heure en avant, carte compacte juste sous la
  /// carte jour. Rappel, déplacer, libérer. Touches 44.
  Widget _monHeure(ChainePriereJour jour) {
    CreneauPriere? mien;
    for (final c in jour.creneaux) {
      if (c.estMien(jour.monMemberId)) mien = c;
    }
    if (mien == null || jour.estPasse) return const SizedBox.shrink();
    final c = mien;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaletteEsc.bleuProfond, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Mon heure, ${libelleCreneauPriere(c.heure, c.minute, c.dureeMinutes)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15.5,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.bleuProfond,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Rappel',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              for (final m in <int?>[null, 15, 30, 60])
                ChoiceChip(
                  label: Text(m == null ? 'Aucun' : '$m min'),
                  selected: c.rappelMinutes == m,
                  visualDensity: VisualDensity.compact,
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
                      () =>
                          setState(() => _modeDeplacement = !_modeDeplacement),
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
      ),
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
          _filtres(),
          const SizedBox(height: 12),
          _grille(creneaux, jour),
          const SizedBox(height: 12),
          LignePlateEsc(
            icone: 'flame',
            titre: 'Sujet de prière',
            separateur: false,
            onTap: _sujetPrive,
          ),
        ],
      ),
    );
  }
}
