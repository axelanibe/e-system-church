import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/temoignage.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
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

  Future<void> _publier() async {
    final publie = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreationTemoignageScreen()),
    );
    if (publie == true) _recharger();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Témoignages')),
      body: FutureBuilder<TemoignagesPageData>(
        future: _donneesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return EmptyState(
              icone: const IconeLucide(nom: 'circle-alert', taille: 22),
              message: 'Impossible de charger les témoignages.',
              actionLabel: 'Réessayer',
              onAction: _recharger,
            );
          }
          final donnees = snapshot.data ?? const TemoignagesPageData();
          return RefreshIndicator(
            onRefresh: () async => _recharger(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                TitreListeEsc(
                  titre: 'Témoignages',
                  action: BoutonCreationPlus(
                    tooltip: 'Publier un témoignage',
                    onPressed: _publier,
                  ),
                ),
                const SizedBox(height: 8),
                if (donnees.moderation.isNotEmpty) ...[
                  TitreSectionEsc(
                    titre: 'À modérer (${donnees.moderation.length})',
                  ),
                  for (final t in donnees.moderation) ...[
                    _CarteTemoignage(
                      temoignage: t,
                      onTap: () => _lire(t),
                      actions: [
                        IconButton(
                          tooltip: 'Supprimer',
                          onPressed:
                              _actionEnCours ? null : () => _supprimer(t),
                          icon: const IconeLucide(nom: 'trash-2'),
                        ),
                        TextButton(
                          onPressed:
                              _actionEnCours
                                  ? null
                                  : () => _moderer(t, 'rejete'),
                          child: const Text('Refuser'),
                        ),
                        OutlinedButton(
                          onPressed:
                              _actionEnCours
                                  ? null
                                  : () => _moderer(t, 'approuve'),
                          child: const Text('Approuver'),
                        ),
                      ],
                    ),
                  ],
                ],
                if (donnees.miens.isNotEmpty) ...[
                  const TitreSectionEsc(titre: 'Mes témoignages'),
                  for (final t in donnees.miens) ...[
                    _CarteTemoignage(
                      temoignage: t,
                      montreStatut: true,
                      onTap: () => _lire(t),
                      actions: [
                        IconButton(
                          tooltip: 'Supprimer',
                          onPressed: () => _supprimer(t),
                          icon: const IconeLucide(nom: 'trash-2'),
                        ),
                      ],
                    ),
                  ],
                ],
                if (donnees.fil.isEmpty)
                  const EtatVideEsc(
                    message: 'Aucun témoignage approuvé pour le moment.',
                  )
                else
                  for (final t in donnees.fil) ...[
                    _CarteTemoignage(temoignage: t, onTap: () => _lire(t)),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          );
        },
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

/// Une carte du fil : icône du média, auteur et date, extrait du
/// texte quand il y en a, toucher pour lire en plein écran. Le statut
/// s'affiche pour l'auteur et pour l'admin, jamais dans le fil public.
class _CarteTemoignage extends StatelessWidget {
  const _CarteTemoignage({
    required this.temoignage,
    required this.onTap,
    this.actions,
    this.montreStatut = false,
  });

  final Temoignage temoignage;
  final VoidCallback onTap;
  final List<Widget>? actions;
  final bool montreStatut;

  @override
  Widget build(BuildContext context) {
    final t = temoignage;
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: PaletteEsc.boutonSecondaire,
                    child: IconeLucide(
                      nom: _iconeTypeMedia(t.typeMedia),
                      couleur: PaletteEsc.texteSecondaire,
                      taille: 24,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NomUneLigne(
                          texte:
                              t.auteurNom.isEmpty ? 'Témoignage' : t.auteurNom,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (montreStatut)
                          Text(
                            libelleStatutTemoignage(t.statut),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color:
                                  t.rejete
                                      ? PaletteEsc.rouge
                                      : PaletteEsc.texteSecondaire,
                            ),
                          ),
                        Text(
                          [
                            if (t.creeLe != null) formatDateSeule(t.creeLe),
                            if (t.texte.isNotEmpty) t.texte,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color:
                                montreStatut && t.rejete
                                    ? PaletteEsc.rouge
                                    : PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (t.estVideo || t.estAudio) ...[
                    const SizedBox(width: 12),
                    const IconeLucide(
                      nom: 'circle-play',
                      taille: 28,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (actions != null)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            runSpacing: 4,
            children: actions!,
          ),
        const Divider(height: 1, thickness: 1, color: PaletteEsc.surface),
      ],
    );
  }
}
