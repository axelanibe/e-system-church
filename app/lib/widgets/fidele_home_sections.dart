import 'bouton_smart_fidele.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/icones_lucide.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/activites.dart';
import '../models/chaine_priere.dart';
import '../models/cultes.dart';
import '../screens/activites_screen.dart';
import '../screens/chaine_priere_screen.dart';
import '../screens/cotisations_screen.dart';
import '../screens/culte_detail_fidele_screen.dart';
import '../screens/enseignements_audio_screen.dart';
import '../screens/notes_predication_screen.dart';
import '../screens/quiz_biblique_screen.dart';
import '../screens/rendez_vous_screen.dart';
import '../services/bible_hors_ligne_service.dart';
import '../services/verset_du_jour.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/mode_dimanche.dart';
import 'carte_accueil_eglises.dart';
import 'common_widgets.dart';

/// Message d'accueil, texte exact de la maquette (§1, point 21 :
/// « Tu es un don de Dieu », gardé jour ordinaire comme dimanche).
/// Aucune source serveur n'existe pour ce message (ni annonce
/// épinglée, ni texte d'église : ambiguïté §7.9) : le texte de la
/// maquette est donc affiché tel quel, sans donnée d'église
/// inventée. À remplacer par la donnée réelle le jour où Bouf
/// tranche la source.
const messageAccueilMaquette = 'Tu es un don de Dieu';

/// Accueil membre, maquette point 87, fond blanc.
/// Ordre fixe, 1 Bonjour, 2 Prochain culte, 3 Actions,
/// 4 Verset du jour, 5 Chaîne de prière, 6 Activités
/// si réelles, 7 Églises près de moi si consenties,
/// 8 Quiz biblique dernier. Culte vide
/// compact blanc, aucun bloc bleu empilé excessif.
/// Données réelles de l'API seulement. Bas de liste au
/// dessus de la pilule, zone sûre comprise.
class FideleHomeContenu extends StatefulWidget {
  final String titreOutils;
  final ValueChanged<int>? onAllerOnglet;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  const FideleHomeContenu({
    super.key,
    required this.titreOutils,
    this.onAllerOnglet,
    this.maintenant,
  });

  @override
  State<FideleHomeContenu> createState() => _FideleHomeContenuState();
}

class _FideleHomeContenuState extends State<FideleHomeContenu> {
  late Future<List<Culte>> _cultesFuture;
  late Future<List<Activite>> _activitesFuture;
  late Future<VersetDuJour> _versetFuture;
  late Future<int> _rendezVousFuture;
  late Future<ChainePriereJour?> _chaineFuture;

  final Map<String, bool> _rsvpParActivite = {};
  final Map<String, bool> _rsvpParCulte = {};

  DateTime get _maintenant => widget.maintenant ?? DateTime.now();
  bool get _dimanche => estDimanche(_maintenant);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _cultesFuture = api.getMesCultes().then((cultes) {
      final jour = DateTime(
        _maintenant.year,
        _maintenant.month,
        _maintenant.day,
      );
      return cultes.where((c) {
        final date = c.date;
        if (date == null) return true;
        return !DateTime(date.year, date.month, date.day).isBefore(jour);
      }).toList();
    });
    _activitesFuture = api.getMesActivites();
    _versetFuture = chargerVersetDuJour(
      api,
      bibleEmbarquee: BibleHorsLigneService(),
    );
    _rendezVousFuture = api
        .getMesRendezVous()
        .then((liste) => liste.where((r) => r.statut == 'en_attente').length)
        .catchError((_) => 0);
    _chaineFuture = api
        .getChainePriere()
        .then<ChainePriereJour?>((jour) => jour)
        .catchError((_) => null);
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  Future<void> _basculerPresenceActivite(
    Activite activite,
    bool confirme,
  ) async {
    try {
      if (confirme) {
        await context.read<AppState>().api.confirmerPresenceActivite(
          activite.id,
        );
      } else {
        await context.read<AppState>().api.annulerPresenceActivite(activite.id);
      }
      if (mounted) {
        setState(() => _rsvpParActivite[activite.id] = confirme);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _basculerPresenceCulte(Culte culte, bool confirme) async {
    try {
      if (confirme) {
        await context.read<AppState>().api.confirmerPresenceCulte(culte.id);
      } else {
        await context.read<AppState>().api.annulerPresenceCulte(culte.id);
      }
      if (mounted) {
        setState(() => _rsvpParCulte[culte.id] = confirme);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _titreSection(String titre) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Text(
        titre,
        style: MaquetteTokens.texte(
          taille: 16.5,
          poids: FontWeight.w700,
          hauteur: 1.2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).padding.bottom;
    return ColoredBox(
      color: MaquetteTokens.surface,
      child: RefreshIndicator(
        color: MaquetteTokens.bleu,
        onRefresh: () async => setState(_charger),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(14, 14, 14, 96 + bas),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
                      child: Text(
                        'Bonjour',
                        style: MaquetteTokens.texte(
                          taille: 24,
                          poids: FontWeight.w700,
                          hauteur: 1.15,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 2, 2, 14),
                      child: Text(
                        messageAccueilMaquette,
                        style: MaquetteTokens.texte(
                          taille: 15,
                          couleur: MaquetteTokens.gris,
                          hauteur: 1.3,
                        ),
                      ),
                    ),
                    _CarteCulteMembre(
                      future: _cultesFuture,
                      dimanche: _dimanche,
                      rsvpParCulte: _rsvpParCulte,
                      onBasculerPresence: _basculerPresenceCulte,
                      onDetail:
                          (culte) =>
                              _ouvrir(CulteDetailFideleScreen(culte: culte)),
                    ),
                    _titreSection(widget.titreOutils),
                    FutureBuilder<int>(
                      future: _rendezVousFuture,
                      builder: (context, snapshot) {
                        return _GrilleActionsMembre(
                          actions: [
                            _ActionMembre(
                              icone: 'note',
                              libelle: 'Sermon vivant',
                              onTap:
                                  () => _ouvrir(const NotesPredicationScreen()),
                            ),
                            _ActionMembre(
                              icone: 'headphones',
                              libelle: 'Enseignements',
                              onTap:
                                  () =>
                                      _ouvrir(const EnseignementsAudioScreen()),
                            ),
                            _ActionMembre(
                              icone: 'wallet',
                              libelle: 'Cotisation',
                              onTap: () => _ouvrir(const CotisationsScreen()),
                            ),
                            _ActionMembre(
                              icone: 'clock',
                              libelle: 'Rendez-vous',
                              badge: snapshot.data ?? 0,
                              onTap: () => _ouvrir(const RendezVousScreen()),
                            ),
                          ],
                        );
                      },
                    ),
                    _VersetDuJour(future: _versetFuture),
                    const SizedBox(height: 12),
                    _CarteChainePriere(
                      future: _chaineFuture,
                      onTap: () => _ouvrir(const ChainePriereScreen()),
                    ),
                    _Activites(
                      future: _activitesFuture,
                      rsvpParActivite: _rsvpParActivite,
                      onBasculerPresence: _basculerPresenceActivite,
                    ),
                    const CarteAccueilEglises(),
                    _AfficheQuiz(
                      onCommencer: () => _ouvrir(const QuizBibliqueScreen()),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carte culte bleue membre, proportions maquette.
/// Rayon 18, marge interne 16, titre 20, pastilles dessous.
/// Détails thème, orateur et dirigeant le dimanche seul.
class _CarteCulteMembre extends StatelessWidget {
  const _CarteCulteMembre({
    required this.future,
    required this.dimanche,
    required this.onDetail,
    required this.rsvpParCulte,
    required this.onBasculerPresence,
  });

  final Future<List<Culte>> future;
  final bool dimanche;
  final ValueChanged<Culte> onDetail;
  final Map<String, bool> rsvpParCulte;
  final Future<void> Function(Culte culte, bool confirme) onBasculerPresence;

  String _heure(Culte culte) {
    final d = culte.date;
    if (d == null) return '';
    return '${d.hour} h ${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _pastille(String icone, String texte) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconeLucide(nom: icone, taille: 16, couleur: MaquetteTokens.blanc),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texte,
              style: MaquetteTokens.texte(
                taille: 13,
                poids: FontWeight.w600,
                couleur: MaquetteTokens.blanc,
                hauteur: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Culte>>(
      future: future,
      builder: (context, snapshot) {
        final cultes = [...(snapshot.data ?? const <Culte>[])]..sort((a, b) {
          final da = a.date;
          final db = b.date;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });
        final dates =
            cultes.where((c) => c.date != null && estVraiCulte(c)).toList();
        final culte = dates.isEmpty ? null : dates.first;
        final details = <String>[
          if (dimanche && (culte?.theme ?? '').trim().isNotEmpty)
            'Thème, ${culte!.theme!.trim()}',
          if (dimanche && (culte?.orateur ?? '').trim().isNotEmpty)
            'Orateur, ${culte!.orateur!.trim()}',
          if (dimanche && (culte?.moderateur ?? '').trim().isNotEmpty)
            'Dirigeant, ${culte!.moderateur!.trim()}',
        ];
        final pastilles = <Widget>[
          if (culte != null && _heure(culte).isNotEmpty)
            _pastille('clock', _heure(culte)),
          if ((culte?.lieu ?? '').trim().isNotEmpty)
            _pastille('map-pin', culte!.lieu!.trim()),
          if (culte != null) _pastille('users', 'Présences ouvertes'),
        ];
        if (culte == null &&
            snapshot.connectionState != ConnectionState.waiting) {
          // Culte vide compact, blanc, une ligne, point 87.
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: MaquetteTokens.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'calendar',
                      taille: 20,
                      couleur: MaquetteTokens.bleu,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Prochain culte',
                        style: MaquetteTokens.texte(
                          taille: 12.5,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.gris,
                          hauteur: 1.2,
                        ),
                      ),
                      Text(
                        'Aucun culte',
                        style: MaquetteTokens.texte(
                          taille: 16,
                          poids: FontWeight.w700,
                          hauteur: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Material(
          color: MaquetteTokens.bleu,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: culte == null ? null : () => onDetail(culte),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Prochain culte',
                    style: MaquetteTokens.texte(
                      taille: 13,
                      poids: FontWeight.w700,
                      couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                      hauteur: 1.2,
                    ).copyWith(letterSpacing: 0.78),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    snapshot.connectionState == ConnectionState.waiting
                        ? 'Chargement'
                        : culte?.titre ?? 'Aucun culte',
                    style: MaquetteTokens.texte(
                      taille: 20,
                      poids: FontWeight.w700,
                      couleur: MaquetteTokens.blanc,
                      hauteur: 1.2,
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (var i = 0; i < details.length; i++) ...[
                      if (i > 0) const SizedBox(height: 3),
                      Text(
                        details[i],
                        style: MaquetteTokens.texte(
                          taille: 14,
                          couleur: MaquetteTokens.blanc.withValues(alpha: 0.92),
                          hauteur: 1.45,
                        ),
                      ),
                    ],
                  ],
                  if (pastilles.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: pastilles),
                  ],
                  if (culte != null) ...[
                    const SizedBox(height: 12),
                    if (rsvpParCulte[culte.id] ?? culte.seraiPresent)
                      Row(
                        children: [
                          const IconeLucide(
                            nom: 'circle-check',
                            taille: 20,
                            couleur: MaquetteTokens.blanc,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Présence confirmée',
                              maxLines: 1,
                              style: MaquetteTokens.texte(
                                taille: 14.5,
                                poids: FontWeight.w600,
                                couleur: MaquetteTokens.blanc,
                                hauteur: 1.2,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => onBasculerPresence(culte, false),
                            style: TextButton.styleFrom(
                              foregroundColor: MaquetteTokens.blanc,
                            ),
                            child: const Text('Annuler'),
                          ),
                        ],
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: () => onBasculerPresence(culte, true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: MaquetteTokens.blanc,
                            side: BorderSide(
                              color: MaquetteTokens.blanc.withValues(
                                alpha: 0.85,
                              ),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: const Text('Je serai présent'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Action membre verticale, fond surface sur fond blanc.
/// Cercle blanc 42, icône 22, libellé entier 13.
class _ActionMembre {
  const _ActionMembre({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.badge = 0,
  });

  final String icone;
  final String libelle;
  final VoidCallback onTap;
  final int badge;
}

class _GrilleActionsMembre extends StatelessWidget {
  const _GrilleActionsMembre({required this.actions});

  final List<_ActionMembre> actions;

  @override
  Widget build(BuildContext context) {
    // Maquette §1 : 4 tuiles en une rangée.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _tuile(actions[i])),
        ],
      ],
    );
  }

  Widget _tuile(_ActionMembre action) {
    return Semantics(
      button: true,
      label:
          action.badge > 0
              ? '${action.libelle}, ${maquetteBadge(action.badge)}'
              : action.libelle,
      child: Material(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: action.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        color: MaquetteTokens.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: action.icone,
                          taille: 23,
                          couleur: MaquetteTokens.bleu,
                        ),
                      ),
                    ),
                    if (action.badge > 0)
                      Positioned(
                        top: -5,
                        right: -9,
                        child: MaquettePastille(valeur: action.badge),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                MaquetteNomUneLigne(
                  texte: action.libelle,
                  alignement: Alignment.center,
                  style: MaquetteTokens.texte(
                    taille: 13.5,
                    poids: FontWeight.w600,
                    hauteur: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Affiche Quiz biblique pleine largeur, proportions maquette.
/// Carte blanche bordée de bleu, rayon 20, marge interne 16.
/// Icône 52, titre 19, pastille Solo, Commencer pleine largeur.
class _AfficheQuiz extends StatelessWidget {
  const _AfficheQuiz({required this.onCommencer});

  final VoidCallback onCommencer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border.all(color: MaquetteTokens.bleu, width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: MaquetteTokens.bleu,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'message-circle-question',
                    taille: 26,
                    couleur: MaquetteTokens.blanc,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Quiz biblique',
                  maxLines: 1,
                  style: MaquetteTokens.texte(
                    taille: 19,
                    poids: FontWeight.w700,
                    hauteur: 1.2,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FE),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Solo',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.bleuFonce,
                    hauteur: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          BoutonSmartFidele(
            icone: 'play',
            label: 'Commencer',
            onPressed: onCommencer,
          ),
        ],
      ),
    );
  }
}

/// Chaîne de prière accueil, carte blanche point 87,
/// entière touchable, aucun bouton doublé. Pastilles
/// surface allégées, libres en pastille bleue seule.
/// Thème réel en titre, but réel une ligne. Sans thème
/// serveur, titre Chaîne de prière seul, rien inventé.
/// Pastilles compactes en deux lignes maximum, date,
/// plage, couvertes, libres, mon heure si réelle.
/// Le nombre de libres vit ici en pastille, par exemple
/// 24 libres, jamais en badge de notification.
class _CarteChainePriere extends StatelessWidget {
  const _CarteChainePriere({required this.future, required this.onTap});

  final Future<ChainePriereJour?> future;
  final VoidCallback onTap;

  Widget _pastille(String texte, {bool claire = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: claire ? MaquetteTokens.bleu : MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: MaquetteTokens.texte(
          taille: 12.5,
          poids: FontWeight.w600,
          couleur: claire ? MaquetteTokens.blanc : MaquetteTokens.gris,
          hauteur: 1.2,
        ),
      ),
    );
  }

  String _dateCourte(DateTime date) {
    const jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
    const mois = [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];
    return '${jours[date.weekday - 1]} ${date.day} ${mois[date.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ChainePriereJour?>(
      future: future,
      builder: (context, snapshot) {
        final jour = snapshot.data;
        final programme = jour?.programme;
        // Programme sans total servi, créneaux réels comptés.
        final total =
            (programme?.total ?? 0) > 0
                ? programme!.total
                : (jour?.totalCreneaux ?? 0);
        final couvertesBrutes =
            (programme?.couverts ?? 0) > (jour?.heuresCouvertes ?? 0)
                ? programme!.couverts
                : (jour?.heuresCouvertes ?? 0);
        final couvertes = couvertesBrutes.clamp(0, total);
        final libres = total > couvertes ? total - couvertes : 0;
        final monCreneau = jour?.monCreneau;
        final theme = (programme?.theme ?? '').trim();
        final but = (programme?.but ?? '').trim();
        // Surtitre seulement si un thème réel, différent du
        // titre de la carte, le justifie. Sans thème, le
        // titre Chaîne de prière se suffit, pas de redite.
        final themeNormalise = theme
            .toLowerCase()
            .replaceAll('î', 'i')
            .replaceAll('è', 'e');
        final afficherSurtitre =
            theme.isNotEmpty && themeNormalise != 'chaine de priere';
        final dateIso =
            (programme?.dateJour.isNotEmpty ?? false)
                ? programme!.dateJour
                : (jour?.jour ?? '');
        final date = DateTime.tryParse(dateIso);
        final plage =
            '${programme?.heureDebut ?? 0} h à '
            '${programme?.heureFin ?? 24} h';
        final monHeure =
            monCreneau == null
                ? null
                : monCreneau.minute == 0
                ? 'Mon heure ${monCreneau.heure} h'
                : 'Mon heure ${monCreneau.heure} h '
                    '${monCreneau.minute.toString().padLeft(2, '0')}';
        return Material(
          color: MaquetteTokens.blanc,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('carte-chaine-priere-accueil'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (afficherSurtitre) ...[
                    Text(
                      'CHAÎNE DE PRIÈRE',
                      style: MaquetteTokens.texte(
                        taille: 12.5,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                        hauteur: 1.2,
                      ).copyWith(letterSpacing: 0.78),
                    ),
                    const SizedBox(height: 5),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          theme.isNotEmpty ? theme : 'Chaîne de prière',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MaquetteTokens.texte(
                            taille: 21,
                            poids: FontWeight.w700,
                            hauteur: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const IconeLucide(
                        nom: 'chevron-right',
                        taille: 22,
                        couleur: MaquetteTokens.gris,
                      ),
                    ],
                  ),
                  if (but.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      but,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(
                        taille: 14.5,
                        couleur: MaquetteTokens.gris,
                        hauteur: 1.35,
                      ),
                    ),
                  ],
                  if (jour != null && total > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (date != null) ...[
                          Flexible(child: _pastille(_dateCourte(date))),
                          const SizedBox(width: 8),
                        ],
                        Flexible(child: _pastille(plage)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: _pastille('$couvertes/$total couvertes'),
                        ),
                        if (libres > 0) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: _pastille('$libres libres', claire: true),
                          ),
                        ],
                        if (monHeure != null) ...[
                          const SizedBox(width: 8),
                          Flexible(child: _pastille(monHeure)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : couvertes / total,
                        minHeight: 6,
                        backgroundColor: MaquetteTokens.surface,
                        color: MaquetteTokens.bleu,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Verset du jour, carte smart illustrée intégrée.
/// Dégradé bleu profond, soleil et collines peints en code,
/// aucun asset binaire. Texte blanc, contraste fort.
/// Référence courte, Louis Segond 1910 dessous.
/// Texte réel seulement, jamais inventé.
class _VersetDuJour extends StatelessWidget {
  const _VersetDuJour({required this.future});

  final Future<VersetDuJour> future;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _FondVerset())),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: FutureBuilder<VersetDuJour>(
              future: future,
              builder: (context, snapshot) {
                final verset = snapshot.data;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: MaquetteTokens.blanc.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: IconeLucide(
                              nom: 'book-open',
                              taille: 18,
                              couleur: MaquetteTokens.blanc,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Verset du jour',
                          style: MaquetteTokens.texte(
                            taille: 16,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.blanc,
                            hauteur: 1.2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: MaquetteTokens.blanc,
                          ),
                        ),
                      )
                    else if (verset == null)
                      Text(
                        'Verset indisponible',
                        style: MaquetteTokens.texte(
                          taille: 14.5,
                          poids: FontWeight.w600,
                          couleur: MaquetteTokens.blanc,
                          hauteur: 1.35,
                        ),
                      )
                    else ...[
                      Text(
                        verset.texte,
                        style: const TextStyle(
                          fontFamily: 'Georgia',
                          fontStyle: FontStyle.italic,
                          fontSize: 17.5,
                          height: 1.45,
                          color: MaquetteTokens.blanc,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Container(
                        width: 36,
                        height: 2,
                        decoration: BoxDecoration(
                          color: MaquetteTokens.blanc.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        verset.reference,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MaquetteTokens.texte(
                          taille: 14,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.blanc,
                          hauteur: 1.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Louis Segond 1910',
                        maxLines: 1,
                        style: MaquetteTokens.texte(
                          taille: 12.5,
                          couleur: MaquetteTokens.blanc.withValues(alpha: 0.82),
                          hauteur: 1.3,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Fond du verset, peint en code. Bleu profond vers
/// #1877F2, soleil pâle en haut à droite, collines en bas,
/// voile sombre en bas pour la référence. Bleu et blanc
/// seulement. Aucun violet, vert ni or.
class _FondVerset extends CustomPainter {
  const _FondVerset();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF05295C), Color(0xFF0B3D91), Color(0xFF1463CC)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );
    // Soleil pâle, surtout hors cadre, halo bleu clair.
    final soleil = Offset(size.width * 0.98, size.height * 0.02);
    for (final (rayon, alpha) in [(86.0, 0.10), (58.0, 0.16), (34.0, 0.92)]) {
      canvas.drawCircle(
        soleil,
        rayon,
        Paint()..color = MaquetteTokens.blanc.withValues(alpha: alpha),
      );
    }
    canvas.drawCircle(
      soleil,
      58,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF1877F2).withValues(alpha: 0.45),
    );
    // Points de lumière, positions fixes.
    final point = Paint()..color = MaquetteTokens.blanc.withValues(alpha: 0.5);
    for (final (x, y, r) in [
      (0.72, 0.16, 1.6),
      (0.82, 0.30, 1.2),
      (0.62, 0.08, 1.2),
      (0.90, 0.42, 1.4),
      (0.55, 0.22, 1.0),
    ]) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), r, point);
    }
    // Colline arrière, bleu clair translucide.
    final arriere =
        Path()
          ..moveTo(0, size.height * 0.82)
          ..quadraticBezierTo(
            size.width * 0.30,
            size.height * 0.64,
            size.width * 0.58,
            size.height * 0.80,
          )
          ..quadraticBezierTo(
            size.width * 0.82,
            size.height * 0.93,
            size.width,
            size.height * 0.84,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
    canvas.drawPath(
      arriere,
      Paint()..color = const Color(0xFF1877F2).withValues(alpha: 0.38),
    );
    // Colline avant, bleu nuit translucide.
    final avant =
        Path()
          ..moveTo(0, size.height * 0.94)
          ..quadraticBezierTo(
            size.width * 0.34,
            size.height * 0.76,
            size.width * 0.66,
            size.height * 0.92,
          )
          ..quadraticBezierTo(
            size.width * 0.86,
            size.height * 1.02,
            size.width,
            size.height * 0.95,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
    canvas.drawPath(
      avant,
      Paint()..color = const Color(0xFF04224E).withValues(alpha: 0.55),
    );
    // Voile bas, référence blanche toujours lisible.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            MaquetteTokens.blanc.withValues(alpha: 0),
            const Color(0xFF031A3D).withValues(alpha: 0.38),
          ],
          stops: const [0.45, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Activités horizontales, carte 82 pour cent, points dessous.
/// Bouton de présence dans la carte, hauteur 48.
/// La liste de l'accueil laisse 96 plus zone sûre en bas.
/// Le bouton ne passe jamais derrière la pilule.
class _Activites extends StatefulWidget {
  const _Activites({
    required this.future,
    required this.rsvpParActivite,
    required this.onBasculerPresence,
  });

  final Future<List<Activite>> future;
  final Map<String, bool> rsvpParActivite;
  final Future<void> Function(Activite activite, bool confirme)
  onBasculerPresence;

  @override
  State<_Activites> createState() => _ActivitesState();
}

class _ActivitesState extends State<_Activites> {
  int _page = 0;
  PageController? _controleur;
  double _fraction = 0;

  @override
  void dispose() {
    _controleur?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Activite>>(
      future: widget.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        final activites = [...(snapshot.data ?? const <Activite>[])]
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
        if (activites.isEmpty) {
          // Vide masqué, aucun grand espace sous le verset.
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
              child: Text(
                'Activités',
                style: MaquetteTokens.texte(
                  taille: 16.5,
                  poids: FontWeight.w700,
                  hauteur: 1.2,
                ),
              ),
            ),
            SizedBox(
              height: 232,
              child: LayoutBuilder(
                builder: (context, contraintes) {
                  final largeur = contraintes.maxWidth;
                  final fraction =
                      largeur > 0
                          ? ((largeur * 0.82 + 12) / largeur).clamp(0.5, 1.0)
                          : 0.82;
                  if (_controleur == null ||
                      (_fraction - fraction).abs() > 0.001) {
                    _controleur?.dispose();
                    _fraction = fraction;
                    _controleur = PageController(
                      viewportFraction: fraction,
                      initialPage: _page,
                    );
                  }
                  return PageView.builder(
                    controller: _controleur,
                    padEnds: false,
                    itemCount: activites.length,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (context, index) {
                      final activite = activites[index];
                      final confirme =
                          widget.rsvpParActivite[activite.id] ??
                          activite.seraiPresent;
                      final lieu = (activite.lieu ?? '').trim();
                      return Padding(
                        padding: const EdgeInsets.only(right: 12, bottom: 8),
                        child: Material(
                          color: MaquetteTokens.surface,
                          borderRadius: BorderRadius.circular(18),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap:
                                () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) => ActiviteDetailScreen(
                                          activite: activite,
                                        ),
                                  ),
                                ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(
                                      color: MaquetteTokens.blanc,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Center(
                                      child: IconeLucide(
                                        nom: 'calendar',
                                        taille: 22,
                                        couleur: MaquetteTokens.bleu,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    activite.titre,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: MaquetteTokens.texte(
                                      taille: 16.5,
                                      poids: FontWeight.w700,
                                      hauteur: 1.25,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    [
                                      activite.type,
                                      formatDateTimeSansDecalage(activite.date),
                                      if (lieu.isNotEmpty) lieu,
                                    ].join(', '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: MaquetteTokens.texte(
                                      taille: 13.5,
                                      couleur: MaquetteTokens.gris,
                                      hauteur: 1.4,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (confirme)
                                    Row(
                                      children: [
                                        const IconeLucide(
                                          nom: 'circle-check',
                                          taille: 20,
                                          couleur: MaquetteTokens.bleu,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Présence confirmée',
                                            maxLines: 1,
                                            style: MaquetteTokens.texte(
                                              taille: 14.5,
                                              poids: FontWeight.w600,
                                              hauteur: 1.2,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed:
                                              () => widget.onBasculerPresence(
                                                activite,
                                                false,
                                              ),
                                          child: const Text('Annuler'),
                                        ),
                                      ],
                                    )
                                  else
                                    SizedBox(
                                      height: 48,
                                      width: double.infinity,
                                      child: FilledButton(
                                        onPressed:
                                            () => widget.onBasculerPresence(
                                              activite,
                                              true,
                                            ),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: MaquetteTokens.blanc,
                                          foregroundColor: MaquetteTokens.bleu,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          'Je serai présent',
                                          style: MaquetteTokens.texte(
                                            taille: 15,
                                            poids: FontWeight.w700,
                                            couleur: MaquetteTokens.bleu,
                                            hauteur: 1.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < activites.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 20 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color:
                          i == _page
                              ? MaquetteTokens.bleu
                              : MaquetteTokens.ligne,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
          ],
        );
      },
    );
  }
}
