import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/depot_sycebnl.dart';
import '../models/identite.dart';
import '../state/app_state.dart';
import '../utils/annees_reelles.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import 'identite_institutionnelle_screen.dart';
import 'registres_sycebnl_screen.dart';
import 'sycebnl_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../config/icones_lucide.dart';

/// Écran « Dépôt SYCEBNL » (tranche dépôt SYCEBNL, migration 043) :
/// ressources annuelles de l'exercice civil, seuil de 50 000 000
/// FCFA, dépôt requis ou non, échéance du 30 mai de l'année suivante,
/// et suivi du dépôt (à préparer, prêt, déposé).
///
/// Il n'existe pas d'API DGI : le dépôt se fait par l'église sur
/// e-impots.gouv.ci avec son NCC. L'application prépare, exporte et
/// suit, elle ne dépose pas elle-même. Le statut « déposé » ne se met
/// que par un geste explicite de l'admin, jamais automatiquement.
/// En dessous du seuil, aucun dépôt fiscal SYCEBNL n'est imposé.
class DepotSycebnlScreen extends StatefulWidget {
  const DepotSycebnlScreen({super.key});

  @override
  State<DepotSycebnlScreen> createState() => _DepotSycebnlScreenState();
}

class _DepotSycebnlScreenState extends State<DepotSycebnlScreen> {
  int _annee = DateTime.now().year;

  /// Années réelles connues, union monotone, aucune retirée.
  final Set<int> _anneesConnues = {};

  List<int> get _annees => anneesReelles(
    anneesContributions: _anneesConnues,
    anneeCourante: DateTime.now().year,
    anneeSelectionnee: _annee,
  );
  late Future<(DepotSycebnl, IdentiteInstitutionnelle)> _future;

  // Suivi : champs du formulaire, remplis à chaque chargement.
  String _statut = 'a_preparer';
  final _dateDepotController = TextEditingController();
  final _referenceController = TextEditingController();
  bool _enregistrement = false;
  bool _detailVisible = false;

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
    _dateDepotController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _future = Future.wait([
        api.getDepotSycebnl(annee: _annee),
        api.getIdentite(),
      ]).then((v) {
        final depot = v[0] as DepotSycebnl;
        _statut = depot.suivi?.statut ?? 'a_preparer';
        _dateDepotController.text = depot.suivi?.dateDepot ?? '';
        _referenceController.text = depot.suivi?.reference ?? '';
        return (depot, v[1] as IdentiteInstitutionnelle);
      });
    });
  }

  String get _aujourdhui {
    final j = DateTime.now();
    return '${j.year}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
  }

  Future<void> _marquerDepose() async {
    _statut = 'depose';
    if (_dateDepotController.text.trim().isEmpty) {
      _dateDepotController.text = _aujourdhui;
    }
    await _enregistrerSuivi();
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
    _dateDepotController.clear();
    await _enregistrerSuivi();
  }

  Future<void> _enregistrerSuivi() async {
    if (_statut == 'depose' && _dateDepotController.text.trim().isEmpty) {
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
            _dateDepotController.text.trim().isEmpty
                ? null
                : _dateDepotController.text.trim(),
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

  Widget _chiffre(String valeur, String libelle) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valeur,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
            Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ligne(String libelle, String valeur, {bool separateur = true}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border:
            separateur
                ? const Border(bottom: BorderSide(color: PaletteEsc.ligne))
                : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          Text(
            valeur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _menuDepot() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Dépôt SYCEBNL',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LigneMaquette(
                    icone: 'file-text',
                    titre: 'États SYCEBNL',
                    onTap: () => Navigator.of(ctx).pop('etats'),
                  ),
                  LigneMaquette(
                    icone: 'folder',
                    titre: 'Registres',
                    separateur: false,
                    onTap: () => Navigator.of(ctx).pop('registres'),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || choix == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) =>
                choix == 'etats'
                    ? const SycebnlScreen()
                    : const RegistresSycebnlScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.read<AppState>().devise;
    final annees = _annees;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          title: const Text('Dépôt SYCEBNL'),
          actions: [
            IconButton(
              tooltip: 'Plus d’actions',
              onPressed: _menuDepot,
              icon: const IconeLucide(
                nom: 'more-horizontal',
                taille: 22,
                couleur: PaletteEsc.texte,
              ),
            ),
          ],
        ),
        body: FutureBuilder<(DepotSycebnl, IdentiteInstitutionnelle)>(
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
            final depot = snapshot.data!.$1;
            final identite = snapshot.data!.$2;
            final ncc = (identite.ncc ?? '').trim();
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
                children: [
                  SegmentsMaquette(
                    libelles: [for (final a in annees) '$a'],
                    // Quatre années par rangée, toutes gardées.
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
                  RapportVerrouilleMaquette(
                    paysIso: context.watch<AppState>().church?.paysRapportIso,
                    modeleCode:
                        context.watch<AppState>().church?.modeleFinancier,
                    exercice: _annee,
                    rapportDepose: depot.suivi?.estDepose ?? false,
                    deposeLe: depot.suivi?.dateDepot,
                  ),
                  const SizedBox(height: 12),
                  BoutonRapportDepose(
                    depose: depot.suivi?.estDepose ?? false,
                    enCours: _enregistrement,
                    onDepose: _marquerDepose,
                    onAnnuler: _annulerDepot,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _chiffre(
                        formatMontant(depot.ressources, devise),
                        'Ressources $_annee',
                      ),
                      const SizedBox(width: 8),
                      _chiffre(
                        '${depot.pourcentageSeuil} %',
                        depot.requis ? 'Seuil atteint' : 'Du seuil',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ligne('Seuil', formatMontant(depot.seuil, devise)),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: LinearProgressIndicator(
                            value: depot.progressionSeuil,
                            minHeight: 8,
                            backgroundColor: PaletteEsc.surface,
                            color: PaletteEsc.bleu,
                            borderRadius: BorderRadius.circular(999),
                            semanticsLabel:
                                'Progression vers le seuil de dépôt SYCEBNL',
                            semanticsValue: '${depot.pourcentageSeuil}',
                          ),
                        ),
                        _ligne(
                          depot.requis ? 'Dépôt' : 'Reste avant seuil',
                          depot.requis
                              ? 'Requis'
                              : formatMontant(depot.resteAvantSeuil, devise),
                        ),
                        _ligne('Échéance', depot.echeanceAffichee),
                        _ligne(
                          'Statut',
                          depot.suivi?.estDepose == true &&
                                  depot.suivi?.dateDepot != null
                              ? 'Déposé le ${depot.suivi!.dateDepot}'
                              : depot.suivi?.statutLibelle ?? 'À préparer',
                        ),
                        _ligne(
                          'NCC',
                          ncc.isEmpty ? 'À renseigner' : ncc,
                          separateur: false,
                        ),
                      ],
                    ),
                  ),
                  if (ncc.isEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder:
                                  (_) => const IdentiteInstitutionnelleScreen(),
                            ),
                          ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 48),
                        foregroundColor: PaletteEsc.bleu,
                      ),
                      child: const Text('Renseigner le NCC'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Material(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap:
                          () =>
                              setState(() => _detailVisible = !_detailVisible),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 52),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Détail du dépôt',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                            ),
                            IconeLucide(
                              nom:
                                  _detailVisible
                                      ? 'chevron-up'
                                      : 'chevron-down',
                              taille: 20,
                              couleur: PaletteEsc.texteSecondaire,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_detailVisible)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: PaletteEsc.blanc,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'Le dépôt se fait par l’église sur e-impots.gouv.ci '
                        'avec son NCC. L’application prépare, exporte et '
                        'suit, elle ne dépose pas elle-même.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          height: 1.4,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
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
                          controller: _dateDepotController,
                          label: 'Date de dépôt',
                        ),
                        dialogTextField(
                          controller: _referenceController,
                          label: 'Référence',
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _enregistrement ? null : _enregistrerSuivi,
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
                              title: Text('${h.exercice}, SYCEBNL'),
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
