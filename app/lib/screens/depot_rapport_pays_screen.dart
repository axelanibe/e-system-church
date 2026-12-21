import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../models/depot_sycebnl.dart';
import '../state/app_state.dart';
import '../utils/annees_reelles.dart';
import '../utils/modeles_financiers.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';

/// Dépôt propre au pays de l’église, hors SYCEBNL.
/// Canada affiche Dépôt T3010, chaque pays son nom.
/// Décompte seulement, suivi réel par exercice.
class DepotRapportPaysScreen extends StatefulWidget {
  final int exerciceInitial;
  const DepotRapportPaysScreen({super.key, required this.exerciceInitial});

  @override
  State<DepotRapportPaysScreen> createState() => _DepotRapportPaysScreenState();
}

class _DepotRapportPaysScreenState extends State<DepotRapportPaysScreen> {
  late int _annee = widget.exerciceInitial;
  final Set<int> _anneesConnues = {};
  late Future<DepotSycebnl> _future;
  String _statut = 'a_preparer';
  final _dateController = TextEditingController();
  final _referenceController = TextEditingController();
  bool _enregistrement = false;

  List<int> get _annees => anneesReelles(
    anneesContributions: _anneesConnues,
    anneeCourante: DateTime.now().year,
    anneeSelectionnee: _annee,
  );

  ModeleFinancier get _modele {
    final eglise = context.read<AppState>().church;
    return modeleFinancierParCode(
      RapportVerrouilleMaquette.codeModelePourPays(
        eglise?.paysRapportIso,
        eglise?.modeleFinancier,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _chargerAnnees();
  }

  Future<void> _chargerAnnees() async {
    final annees = await chargerAnneesContributions(
      context.read<AppState>().api,
    );
    if (!mounted || annees.isEmpty) return;
    setState(() => _anneesConnues.addAll(annees));
  }

  @override
  void dispose() {
    _dateController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _future = api.getDepotSycebnl(annee: _annee).then((depot) {
        _statut = depot.suivi?.statut ?? 'a_preparer';
        _dateController.text = depot.suivi?.dateDepot ?? '';
        _referenceController.text = depot.suivi?.reference ?? '';
        return depot;
      });
    });
  }

  String get _aujourdhui {
    final j = DateTime.now();
    return '${j.year}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
  }

  Future<void> _marquerDepose() async {
    _statut = 'depose';
    if (_dateController.text.trim().isEmpty) {
      _dateController.text = _aujourdhui;
    }
    await _enregistrer();
  }

  Future<void> _annulerDepot() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Annuler le dépôt'),
            content: const Text('Le décompte reprendra pour cet exercice.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Garder'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Annuler le dépôt'),
              ),
            ],
          ),
    );
    if (ok != true || !mounted) return;
    _statut = 'a_preparer';
    _dateController.clear();
    await _enregistrer();
  }

  Future<void> _enregistrer() async {
    if (_statut == 'depose' && _dateController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Indiquez la date du dépôt pour marquer l’exercice comme déposé.',
          ),
        ),
      );
      return;
    }
    setState(() => _enregistrement = true);
    try {
      await context.read<AppState>().api.updateDepotSycebnl(
        annee: _annee,
        statut: _statut,
        dateDepot:
            _dateController.text.trim().isEmpty
                ? null
                : _dateController.text.trim(),
        reference:
            _referenceController.text.trim().isEmpty
                ? null
                : _referenceController.text.trim(),
      );
      if (mounted) showSuccess(context, 'Suivi du dépôt enregistré.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eglise = context.watch<AppState>().church;
    final modele = _modele;
    final annees = _annees;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(title: Text('Dépôt ${modele.nomCourt}')),
        body: FutureBuilder<DepotSycebnl>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return AppError(
                message: snapshot.error.toString(),
                onRetry: _refresh,
              );
            }
            final depot = snapshot.data!;
            final depose = depot.suivi?.estDepose ?? false;
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
                children: [
                  SegmentsMaquette(
                    libelles: [for (final a in annees) '$a'],
                    rangees:
                        annees.length <= 4
                            ? const []
                            : [
                              for (var i = 0; i < annees.length; i += 4)
                                (annees.length - i).clamp(0, 4),
                            ],
                    index: annees.indexOf(_annee).clamp(0, annees.length - 1),
                    onChanged: (i) {
                      setState(() {
                        _annee = annees[i];
                        _anneesConnues.add(_annee);
                      });
                      _refresh();
                    },
                  ),
                  const SizedBox(height: 12),
                  RapportVerrouilleMaquette(
                    paysIso: eglise?.paysRapportIso,
                    modeleCode: eglise?.modeleFinancier,
                    exercice: _annee,
                    rapportDepose: depose,
                    deposeLe: depot.suivi?.dateDepot,
                  ),
                  const SizedBox(height: 12),
                  BoutonRapportDepose(
                    depose: depose,
                    enCours: _enregistrement,
                    onDepose: _marquerDepose,
                    onAnnuler: _annulerDepot,
                  ),
                  const TitreSectionMaquette(titre: 'Suivi', haut: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        dialogDropdown<String>(
                          value: _statut,
                          label: 'Statut',
                          options: const {
                            'a_preparer': 'À préparer',
                            'pret': 'Prêt',
                            'depose': 'Déposé',
                          },
                          onChanged:
                              (v) =>
                                  setState(() => _statut = v ?? 'a_preparer'),
                        ),
                        dialogDateField(
                          context: context,
                          controller: _dateController,
                          label: 'Date de dépôt',
                        ),
                        dialogTextField(
                          controller: _referenceController,
                          label: 'Référence',
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _enregistrement ? null : _enregistrer,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PaletteEsc.bleu,
                            minimumSize: const Size(44, 52),
                          ),
                          child: const Text('Enregistrer'),
                        ),
                      ],
                    ),
                  ),
                  if (depot.historique.isNotEmpty) ...[
                    const TitreSectionMaquette(titre: 'Historique', haut: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: PaletteEsc.blanc,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          for (final h in depot.historique)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${h.exercice}, ${modele.nomCourt}'),
                              subtitle: Text(
                                h.estDepose && h.dateDepot != null
                                    ? 'Déposé le ${h.dateDepot}'
                                    : h.statutLibelle,
                              ),
                              trailing: Text(h.reference ?? ''),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
