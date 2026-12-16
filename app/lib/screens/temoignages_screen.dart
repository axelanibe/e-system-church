import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/temoignage.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import 'creation_temoignage_screen.dart';
import 'lecteur_temoignage_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Page Témoignages (lot 3c) : fil des témoignages approuvés, mes
/// témoignages avec leur statut, file de modération pour l'admin de
/// l'église. Modèle : Connexion Prophétique (lib/temoignages.dart),
/// adapté : palette violet/or du logo, une seule entrée par
/// fonctionnalité (carte Modules côté admin, menu Plus côté fidèle).
/// Le statut s'affiche pour l'auteur et pour l'admin, jamais dans le
/// fil public.
class TemoignagesScreen extends StatefulWidget {
  const TemoignagesScreen({super.key});

  @override
  State<TemoignagesScreen> createState() => _TemoignagesScreenState();
}

class _TemoignagesScreenState extends State<TemoignagesScreen> {
  late Future<TemoignagesPageData> _donneesFuture;
  bool _actionEnCours = false;
  int _onglet = 0;
  final _recherche = TextEditingController();
  String _requete = '';
  String? _typeMedia;
  String? _statut;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _donneesFuture = context.read<AppState>().api.getTemoignages();
  }

  void _recharger() {
    setState(() {
      _donneesFuture = context.read<AppState>().api.getTemoignages();
    });
  }

  Future<void> _moderer(Temoignage t, String statut) async {
    if (_actionEnCours) return;
    final api = context.read<AppState>().api;
    if (statut == 'rejete') {
      final confirmer = await confirmDelete(
        context,
        'Refuser ce témoignage ? Il restera visible par son auteur seulement.',
      );
      if (!confirmer) return;
    }
    setState(() => _actionEnCours = true);
    try {
      await api.modererTemoignage(t.id, statut);
      if (mounted) {
        showSuccess(
          context,
          statut == 'approuve'
              ? 'Témoignage approuvé, il est visible dans le fil.'
              : 'Témoignage refusé, il reste visible par son auteur seulement.',
        );
      }
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  Future<void> _supprimer(Temoignage t) async {
    final api = context.read<AppState>().api;
    final confirmer = await confirmDelete(
      context,
      'Supprimer définitivement ce témoignage ?',
    );
    if (!confirmer) return;
    try {
      await api.supprimerTemoignage(t.id);
      if (mounted) showSuccess(context, 'Témoignage supprimé.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _lire(Temoignage t) {
    final url = context.read<AppState>().api.urlMediaTemoignage(t);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LecteurTemoignageScreen(temoignage: t, urlMedia: url),
      ),
    );
  }

  bool _correspond(Temoignage t) {
    if (_typeMedia != null && t.typeMedia != _typeMedia) return false;
    if (_statut != null && t.statut != _statut) return false;
    if (_requete.isEmpty) return true;
    return normaliserSansAccentsMaquette(
      '${t.auteurNom} ${t.texte}',
    ).contains(normaliserSansAccentsMaquette(_requete));
  }

  Widget _ligne(
    Temoignage t, {
    bool montreStatut = false,
    Widget? fin,
    bool separateur = true,
  }) {
    return LigneMaquette(
      icone: _iconeTypeMedia(t.typeMedia),
      titre: t.auteurNom.isEmpty ? 'Témoignage' : t.auteurNom,
      sousTitre: [
        if (montreStatut) libelleStatutTemoignage(t.statut),
        if (t.creeLe != null) formatDateSeule(t.creeLe),
        if (t.texte.isNotEmpty) t.texte,
      ].join(' · '),
      valeur: t.estVideo || t.estAudio ? '▶' : null,
      separateur: separateur,
      onTap: () => _lire(t),
      fin: fin,
    );
  }

  Widget _demandes(TemoignagesPageData donnees) {
    final state = context.watch<AppState>();
    final moderation = donnees.moderation.where(_correspond).toList();
    final miens = donnees.miens.where(_correspond).toList();
    final fil = donnees.fil.where(_correspond).toList();
    final valideur =
        state.role == 'admin_eglise' && (state.user?.fullName ?? '').isNotEmpty
            ? 'Validation · ${state.user!.fullName}'
            : 'Validation · Admin d’église';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _ChiffresC([
          ('${donnees.moderation.length}', 'Demandes'),
          ('${donnees.fil.length}', 'Approuvés'),
          ('${donnees.miens.length}', 'Mes témoignages'),
        ]),
        const SizedBox(height: 12),
        _QuiGereC(valideur),
        RechercheMaquette(
          controller: _recherche,
          hint: 'Rechercher',
          libelleAccessible: 'Rechercher un témoignage',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const SizedBox(height: 8),
        PaireFiltresDeroulantsMaquette<String?, String?>(
          premier: DescripteurFiltreMaquette<String?>(
            libelle: 'Type',
            hintRecherche: 'Rechercher un type',
            valeur: _typeMedia,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
              OptionFiltreMaquette<String?>(valeur: 'texte', libelle: 'Texte'),
              OptionFiltreMaquette<String?>(valeur: 'photo', libelle: 'Photo'),
              OptionFiltreMaquette<String?>(valeur: 'video', libelle: 'Vidéo'),
              OptionFiltreMaquette<String?>(valeur: 'audio', libelle: 'Audio'),
            ],
            onChanged: (v) => setState(() => _typeMedia = v),
          ),
          second: DescripteurFiltreMaquette<String?>(
            libelle: 'Statut',
            hintRecherche: 'Rechercher un statut',
            valeur: _statut,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
              OptionFiltreMaquette<String?>(
                valeur: 'en_attente',
                libelle: 'En attente',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'approuve',
                libelle: 'Approuvé',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'rejete',
                libelle: 'Rejeté',
              ),
            ],
            onChanged: (v) => setState(() => _statut = v),
          ),
        ),
        if (donnees.moderation.isNotEmpty) ...[
          const TitreSectionMaquette(titre: 'À valider'),
          if (moderation.isEmpty)
            const EtatVideMaquette(message: 'Aucune demande.')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < moderation.length; i++)
                  _ligne(
                    moderation[i],
                    separateur: i < moderation.length - 1,
                    fin: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton(
                          onPressed:
                              _actionEnCours
                                  ? null
                                  : () => _moderer(moderation[i], 'approuve'),
                          style: FilledButton.styleFrom(
                            backgroundColor: PaletteEsc.bleu,
                            foregroundColor: PaletteEsc.blanc,
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: const Text('Approuver'),
                        ),
                        const SizedBox(width: 4),
                        _TroisPointsC(
                          actions: const [
                            ('refuser', 'Refuser'),
                            ('supprimer', 'Supprimer'),
                          ],
                          onChoix: (choix) {
                            if (choix == 'refuser') {
                              _moderer(moderation[i], 'rejete');
                            }
                            if (choix == 'supprimer') {
                              _supprimer(moderation[i]);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
        if (donnees.miens.isNotEmpty) ...[
          const TitreSectionMaquette(titre: 'Mes témoignages'),
          if (miens.isEmpty)
            const EtatVideMaquette(message: 'Aucun témoignage.')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < miens.length; i++)
                  _ligne(
                    miens[i],
                    montreStatut: true,
                    separateur: i < miens.length - 1,
                    fin: _TroisPointsC(
                      actions: const [('supprimer', 'Supprimer')],
                      onChoix: (_) => _supprimer(miens[i]),
                    ),
                  ),
              ],
            ),
        ],
        const TitreSectionMaquette(titre: 'Approuvés'),
        if (fil.isEmpty)
          const EtatVideMaquette(message: 'Aucun témoignage approuvé.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < fil.length; i++)
                _ligne(fil[i], separateur: i < fil.length - 1),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Témoignages'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SegmentsMaquette(
              libelles: const ['Enregistrer', 'Demandes'],
              index: _onglet,
              onChanged: (i) => setState(() => _onglet = i),
            ),
          ),
          Expanded(
            child:
                _onglet == 0
                    ? CreationTemoignageScreen(
                      sansAppBar: true,
                      onEnregistre: () {
                        _recharger();
                        setState(() => _onglet = 1);
                      },
                    )
                    : FutureBuilder<TemoignagesPageData>(
                      future: _donneesFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: PaletteEsc.bleu,
                            ),
                          );
                        }
                        if (snapshot.hasError) {
                          return EmptyState(
                            icone: const IconeLucide(
                              nom: 'circle-alert',
                              taille: 22,
                            ),
                            message: 'Témoignages non lisibles.',
                            actionLabel: 'Réessayer',
                            onAction: _recharger,
                          );
                        }
                        final donnees =
                            snapshot.data ?? const TemoignagesPageData();
                        return RefreshIndicator(
                          color: PaletteEsc.bleu,
                          onRefresh: () async => _recharger(),
                          child: _demandes(donnees),
                        );
                      },
                    ),
          ),
        ],
      ),
    );
  }
}

/// Icône d'une carte selon le type de média du témoignage.
String _iconeTypeMedia(String typeMedia) {
  switch (typeMedia) {
    case 'photo':
      return 'image';
    case 'audio':
      return 'mic';
    case 'texte':
      return 'file-text';
    default:
      return 'video';
  }
}

/// Chiffres compacts du groupe C. Trois cartes blanches au plus,
/// chiffre d'abord, libellé court dessous. Aide locale, aucun
/// composant partagé créé sans accord.
class _ChiffresC extends StatelessWidget {
  const _ChiffresC(this.entrees);

  final List<(String, String)> entrees;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$1,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$2,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Trois points du groupe C. Surplus d'actions seulement,
/// action principale visible hors du menu.
class _TroisPointsC extends StatelessWidget {
  const _TroisPointsC({required this.actions, required this.onChoix});

  final List<(String, String)> actions;
  final ValueChanged<String> onChoix;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Plus d’actions',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: IconeLucide(
            nom: 'more-horizontal',
            taille: 22,
            couleur: PaletteEsc.texte,
          ),
        ),
      ),
      onSelected: onChoix,
      itemBuilder:
          (context) => [
            for (final action in actions)
              PopupMenuItem<String>(value: action.$1, child: Text(action.$2)),
          ],
    );
  }
}

/// Qui gère compact, une ligne. Nom réel si connu, rôle sinon,
/// aucun nom inventé.
class _QuiGereC extends StatelessWidget {
  const _QuiGereC(this.sousTitre);

  final String sousTitre;

  @override
  Widget build(BuildContext context) {
    return ListeMaquette(
      bas: 12,
      enfants: [
        LigneMaquette(
          icone: 'user-check',
          titre: 'Qui gère',
          sousTitre: sousTitre,
          separateur: false,
        ),
      ],
    );
  }
}
