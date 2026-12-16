import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/gouvernance.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../config/icones_lucide.dart';
import 'fonctions_replacees_screen.dart';

/// T10 — Réunions du conseil et décisions. Les procès-verbaux ont
/// déménagé dans le hub Mandats et nominations (maquette, écran 7) :
/// cet écran ne garde que ses 2 premiers onglets. Plus aucune carte
/// de Gouvernance n'y pointe : il reste joignable par son nom, à
/// retirer si personne ne le rouvre.
class ReunionsConseilScreen extends StatefulWidget {
  final int ongletInitial;

  const ReunionsConseilScreen({super.key, this.ongletInitial = 0});

  @override
  State<ReunionsConseilScreen> createState() => _ReunionsConseilScreenState();
}

class _ReunionsConseilScreenState extends State<ReunionsConseilScreen> {
  int _tab = 0;
  final _recherche = TextEditingController();
  String _requete = '';
  String? _statut;
  String? _periode;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  late Future<List<ReunionConseil>> _reunionsFuture;
  late Future<List<Decision>> _decisionsFuture;

  @override
  void initState() {
    super.initState();
    _tab = widget.ongletInitial.clamp(0, 1);
    final api = context.read<AppState>().api;
    _reunionsFuture = api.getReunionsConseil();
    _decisionsFuture = api.getDecisions();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _reunionsFuture = api.getReunionsConseil();
      _decisionsFuture = api.getDecisions();
    });
  }

  bool _correspond(String texte) =>
      _requete.isEmpty ||
      normaliserSansAccentsMaquette(
        texte,
      ).contains(normaliserSansAccentsMaquette(_requete));

  bool _dansPeriode(DateTime? date) {
    if (_periode == null) return true;
    if (date == null) return false;
    final maintenant = DateTime.now();
    if (_periode == 'mois') {
      return date.month == maintenant.month && date.year == maintenant.year;
    }
    return date.year == maintenant.year;
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _createReunion() async {
    final titreController = TextEditingController();
    final dateController = TextEditingController();
    final lieuController = TextEditingController();
    final ordreController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle réunion',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: titreController, label: 'Titre'),
        dialogTextField(controller: dateController, label: 'Date et heure'),
        dialogTextField(controller: lieuController, label: 'Lieu'),
        dialogTextField(
          controller: ordreController,
          label: 'Ordre du jour',
          maxLines: 3,
        ),
      ],
      isValid:
          () =>
              titreController.text.trim().isNotEmpty &&
              dateController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createReunionConseil(
            titre: titreController.text.trim(),
            dateReunion: dateController.text.trim(),
            lieu: _opt(lieuController),
            ordreDuJour: _opt(ordreController),
          );
          if (mounted) showSuccess(context, 'Réunion créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createDecision(List<ReunionConseil> reunions) async {
    String? reunionId = reunions.isEmpty ? null : reunions.first.id;
    final titreController = TextEditingController();
    final descriptionController = TextEditingController();
    final dateController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle décision',
      saveLabel: 'Créer',
      fields: [
        dialogDropdown<String?>(
          value: reunionId,
          label: 'Réunion',
          options: {null: 'Aucune', for (final r in reunions) r.id: r.titre},
          onChanged: (v) => reunionId = v,
        ),
        dialogTextField(controller: titreController, label: 'Titre'),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
          maxLines: 3,
        ),
        dialogDateField(
          context: context,
          controller: dateController,
          label: 'Date de la décision',
        ),
      ],
      isValid: () => titreController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createDecision(
            reunionId: reunionId,
            titre: titreController.text.trim(),
            description: _opt(descriptionController),
            dateDecision: _opt(dateController),
          );
          if (mounted) showSuccess(context, 'Décision créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _supprimerReunion(ReunionConseil reunion) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement la réunion « ${reunion.titre} » ?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<AppState>().api.deleteReunionConseil(reunion.id);
      if (mounted) showSuccess(context, 'Réunion supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimerDecision(Decision decision) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement la décision « ${decision.titre} » ?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<AppState>().api.deleteDecision(decision.id);
      if (mounted) showSuccess(context, 'Décision supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _detail(String titre, List<(String, String, String?)> lignes) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    titre,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < lignes.length; i++)
                        if ((lignes[i].$3 ?? '').isNotEmpty)
                          LigneMaquette(
                            icone: lignes[i].$1,
                            titre: lignes[i].$2,
                            sousTitre: lignes[i].$3,
                            separateur: i < lignes.length - 1,
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _rechercheFiltres(List<(String, String)> statuts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RechercheMaquette(
          controller: _recherche,
          hint: 'Rechercher',
          libelleAccessible: 'Rechercher au conseil',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const SizedBox(height: 8),
        PaireFiltresDeroulantsMaquette<String?, String?>(
          premier: DescripteurFiltreMaquette<String?>(
            libelle: 'Statut',
            hintRecherche: 'Rechercher un statut',
            valeur: _statut,
            valeurParDefaut: null,
            options: [
              const OptionFiltreMaquette<String?>(
                valeur: null,
                libelle: 'Tous',
              ),
              for (final statut in statuts)
                OptionFiltreMaquette<String?>(
                  valeur: statut.$1,
                  libelle: statut.$2,
                ),
            ],
            onChanged: (v) => setState(() => _statut = v),
          ),
          second: DescripteurFiltreMaquette<String?>(
            libelle: 'Période',
            hintRecherche: 'Rechercher une période',
            valeur: _periode,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Toutes'),
              OptionFiltreMaquette<String?>(valeur: 'mois', libelle: 'Ce mois'),
              OptionFiltreMaquette<String?>(
                valeur: 'annee',
                libelle: 'Cette année',
              ),
            ],
            onChanged: (v) => setState(() => _periode = v),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _reunionsTab(List<ReunionConseil> toutes) {
    final items =
        toutes.where((r) {
          if (_statut != null && r.statut != _statut) return false;
          if (!_dansPeriode(DateTime.tryParse(r.dateReunion))) return false;
          return _correspond(
            '${r.titre} ${r.lieu ?? ''} ${r.ordreDuJour ?? ''}',
          );
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rechercheFiltres(const [
          ('prevue', 'Prévue'),
          ('tenue', 'Tenue'),
          ('annulee', 'Annulée'),
        ]),
        if (items.isEmpty)
          const EtatVideMaquette(message: 'Aucune réunion.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < items.length; i++)
                LigneMaquette(
                  icone: 'calendar-check',
                  titre: items[i].titre,
                  sousTitre: [
                    afficherDateTime(items[i].dateReunion),
                    if ((items[i].lieu ?? '').isNotEmpty) items[i].lieu!,
                  ].join(' · '),
                  valeur: items[i].statutLabel,
                  separateur: i < items.length - 1,
                  onTap:
                      () => _detail(items[i].titre, [
                        (
                          'calendar-days',
                          'Date',
                          afficherDateTime(items[i].dateReunion),
                        ),
                        ('map-pin', 'Lieu', items[i].lieu),
                        ('file-text', 'Ordre du jour', items[i].ordreDuJour),
                        ('check', 'Statut', items[i].statutLabel),
                        ('user-check', 'Qui gère', 'Admin d’église'),
                      ]),
                  fin: _TroisPointsC(
                    actions: const [
                      ('detail', 'Détail'),
                      ('supprimer', 'Supprimer'),
                    ],
                    onChoix: (choix) {
                      if (choix == 'supprimer') _supprimerReunion(items[i]);
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _decisionsTab(
    List<Decision> toutes,
    Map<String, String> reunionsNoms,
  ) {
    final items =
        toutes.where((d) {
          if (_statut != null && d.statut != _statut) return false;
          if (!_dansPeriode(DateTime.tryParse(d.dateDecision ?? ''))) {
            return false;
          }
          return _correspond(
            '${d.titre} ${d.description ?? ''} ${reunionsNoms[d.reunionId] ?? ''}',
          );
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rechercheFiltres(const [
          ('adoptee', 'Adoptée'),
          ('rejetee', 'Rejetée'),
          ('reportee', 'Reportée'),
        ]),
        if (items.isEmpty)
          const EtatVideMaquette(message: 'Aucune décision.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < items.length; i++)
                LigneMaquette(
                  icone: 'check',
                  titre: items[i].titre,
                  sousTitre:
                      items[i].dateDecision == null
                          ? 'Sans date'
                          : afficherDate(items[i].dateDecision),
                  valeur: items[i].statutLabel,
                  separateur: i < items.length - 1,
                  onTap:
                      () => _detail(items[i].titre, [
                        (
                          'calendar-check',
                          'Réunion',
                          reunionsNoms[items[i].reunionId],
                        ),
                        ('file-text', 'Description', items[i].description),
                        (
                          'calendar-days',
                          'Date',
                          items[i].dateDecision == null
                              ? 'Sans date'
                              : afficherDate(items[i].dateDecision),
                        ),
                        ('check', 'Statut', items[i].statutLabel),
                        ('user-check', 'Qui gère', 'Admin d’église'),
                      ]),
                  fin: _TroisPointsC(
                    actions: const [
                      ('detail', 'Détail'),
                      ('supprimer', 'Supprimer'),
                    ],
                    onChoix: (choix) {
                      if (choix == 'supprimer') _supprimerDecision(items[i]);
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _ajouter() async {
    try {
      final reunions = await _reunionsFuture;
      if (!mounted) return;
      if (_tab == 0) {
        await _createReunion();
      } else {
        await _createDecision(reunions);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Conseil'),
        actions: [
          BoutonCreationPlus(tooltip: 'Ajouter', onPressed: _ajouter),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _TroisPointsC(
              actions: const [('documents', 'Documents')],
              onChoix: (choix) {
                if (choix == 'documents') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DocumentsScreen(),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<ReunionConseil>>(
        future: _reunionsFuture,
        builder: (context, reunionsSnap) {
          if (reunionsSnap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (reunionsSnap.hasError) {
            return AppError(
              message: reunionsSnap.error.toString(),
              onRetry: _refresh,
            );
          }
          return FutureBuilder<List<Decision>>(
            future: _decisionsFuture,
            builder: (context, decisionsSnap) {
              if (decisionsSnap.connectionState == ConnectionState.waiting) {
                return const AppLoading();
              }
              if (decisionsSnap.hasError) {
                return AppError(
                  message: decisionsSnap.error.toString(),
                  onRetry: _refresh,
                );
              }
              final reunions = reunionsSnap.data!;
              final decisions = decisionsSnap.data!;
              final enAttente =
                  reunions.where((r) => r.statut == 'prevue').length +
                  decisions.where((d) => d.statut == 'reportee').length;
              final reunionsNoms = {for (final r in reunions) r.id: r.titre};
              return RefreshIndicator(
                color: PaletteEsc.bleu,
                onRefresh: () async => _refresh(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    _ChiffresC([
                      ('${reunions.length}', 'Réunions'),
                      ('${decisions.length}', 'Décisions'),
                      ('$enAttente', 'En attente'),
                    ]),
                    const SizedBox(height: 12),
                    const _QuiGereC('Admin d’église'),
                    SegmentsMaquette(
                      libelles: const ['Réunions', 'Décisions'],
                      index: _tab,
                      onChanged:
                          (i) => setState(() {
                            _tab = i;
                            _statut = null;
                            _requete = '';
                            _recherche.clear();
                          }),
                    ),
                    const SizedBox(height: 12),
                    if (_tab == 0)
                      _reunionsTab(reunions)
                    else
                      _decisionsTab(decisions, reunionsNoms),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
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
