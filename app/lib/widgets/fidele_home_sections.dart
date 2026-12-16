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
import 'common_widgets.dart';

/// Message d'accueil, texte exact de la maquette (§1, point 21 :
/// « Tu es un don de Dieu », gardé jour ordinaire comme dimanche).
/// Aucune source serveur n'existe pour ce message (ni annonce
/// épinglée, ni texte d'église : ambiguïté §7.9) : le texte de la
/// maquette est donc affiché tel quel, sans donnée d'église
/// inventée. À remplacer par la donnée réelle le jour où Bouf
/// tranche la source.
const messageAccueilMaquette = 'Tu es un don de Dieu';

/// Accueil membre, maquette exacte, fond blanc.
/// Bonjour, Tu es un don de Dieu, carte culte bleue.
/// Actions en deux colonnes, Notes, Enseignements,
/// Cotisation, Rendez-vous. Affiche Quiz biblique pleine
/// largeur avec Commencer, aucune tuile Quiz. Chaîne de
/// prière, verset du jour, activités horizontales.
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
                    _AfficheQuiz(
                      onCommencer: () => _ouvrir(const QuizBibliqueScreen()),
                    ),
                    const SizedBox(height: 12),
                    _CarteChainePriere(
                      future: _chaineFuture,
                      onTap: () => _ouvrir(const ChainePriereScreen()),
                    ),
                    _VersetDuJour(future: _versetFuture),
                    _Activites(
                      future: _activitesFuture,
                      rsvpParActivite: _rsvpParActivite,
                      onBasculerPresence: _basculerPresenceActivite,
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
        final dates = cultes.where((c) => c.date != null).toList();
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
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: MaquetteTokens.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: action.icone,
                          taille: 22,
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
                    taille: 13,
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

/// Chaîne de prière, carte bleu profond, proportions maquette.
/// Thème, but, heures et couvertes réels quand ils existent.
class _CarteChainePriere extends StatelessWidget {
  const _CarteChainePriere({required this.future, required this.onTap});

  final Future<ChainePriereJour?> future;
  final VoidCallback onTap;

  Widget _pastille(String texte, {bool claire = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color:
            claire
                ? MaquetteTokens.blanc
                : MaquetteTokens.blanc.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: MaquetteTokens.texte(
          taille: 13,
          poids: FontWeight.w600,
          couleur: claire ? const Color(0xFF0B3D91) : MaquetteTokens.blanc,
          hauteur: 1.2,
        ),
      ),
    );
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
        // Surtitre seulement si un thème réel, différent du
        // titre de la carte, le justifie : sans thème, le
        // titre « Chaîne de prière » se suffit, pas de redite.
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
        final partiesDate = dateIso.split('-');
        final date =
            partiesDate.length == 3
                ? DateTime.tryParse(
                  '${partiesDate[0]}-${partiesDate[1]}-${partiesDate[2]}',
                )
                : null;
        String heurePleine(int heure) =>
            '$heure h ${0.toString().padLeft(2, '0')}';
        final plage =
            '${heurePleine(programme?.heureDebut ?? 0)} à '
            '${heurePleine(programme?.heureFin ?? 24)}';
        return Material(
          color: const Color(0xFF0B3D91),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (afficherSurtitre) ...[
                    Text(
                      'CHAÎNE DE PRIÈRE',
                      style: MaquetteTokens.texte(
                        taille: 13,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                        hauteur: 1.2,
                      ).copyWith(letterSpacing: 0.78),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    theme.isNotEmpty ? theme : 'Chaîne de prière',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MaquetteTokens.texte(
                      taille: 21,
                      poids: FontWeight.w700,
                      couleur: MaquetteTokens.blanc,
                      hauteur: 1.2,
                    ),
                  ),
                  if ((programme?.but ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      programme!.but!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(
                        taille: 14.5,
                        couleur: MaquetteTokens.blanc.withValues(alpha: 0.92),
                        hauteur: 1.45,
                      ),
                    ),
                  ],
                  if (jour != null && total > 0) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (date != null) _pastille(libelleDateChaine(date)),
                        _pastille(plage),
                        _pastille('$couvertes sur $total couvertes'),
                        if (libres > 0)
                          _pastille('$libres libres', claire: true),
                        if (monCreneau != null)
                          _pastille(
                            'Mon heure, ${monCreneau.heure} h '
                            '${monCreneau.minute.toString().padLeft(2, '0')}',
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : couvertes / total,
                        minHeight: 6,
                        backgroundColor: MaquetteTokens.blanc.withValues(
                          alpha: 0.28,
                        ),
                        color: MaquetteTokens.blanc,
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

/// Verset du jour, carte surface sur fond blanc.
/// Texte réel seulement, jamais inventé.
class _VersetDuJour extends StatelessWidget {
  const _VersetDuJour({required this.future});

  final Future<VersetDuJour> future;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: FutureBuilder<VersetDuJour>(
        future: future,
        builder: (context, snapshot) {
          final verset = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verset du jour',
                style: MaquetteTokens.texte(
                  taille: 16.5,
                  poids: FontWeight.w700,
                  hauteur: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: MaquetteTokens.bleu,
                    ),
                  ),
                )
              else if (verset == null)
                Text(
                  'Verset indisponible',
                  style: MaquetteTokens.texte(
                    taille: 14,
                    couleur: MaquetteTokens.gris,
                  ),
                )
              else ...[
                Text(
                  verset.texte,
                  style: const TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 18,
                    height: 1.55,
                    color: MaquetteTokens.encre,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  verset.reference,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MaquetteTokens.texte(
                    taille: 13.5,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.bleu,
                    hauteur: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Louis Segond 1910',
                  maxLines: 1,
                  style: MaquetteTokens.texte(
                    taille: 12.5,
                    couleur: MaquetteTokens.gris,
                    hauteur: 1.3,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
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
