import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/cultes.dart';
import '../models/rapports_culte_activite.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/liste_avec_fab.dart';
import '../widgets/en_tete_esc.dart';

/// Rapports de culte / d’activité (tranche T3, maquette admin ESC) :
/// section SÉPARÉE de la programmation. Un rapport lie un compte
/// rendu rédigé par l’administrateur à un culte passé ou à une
/// activité passée, avec les chiffres calculés par le serveur à la
/// lecture (présences, confirmations, contributions du jour).
/// Il n’existe pas d’écran de détail d’activité : le bouton
/// « Rédiger le rapport » n’existe que dans le détail d’un culte,
/// plus cette liste.
class RapportsCulteActiviteScreen extends StatefulWidget {
  /// Culte déjà choisi (bouton « Rédiger le rapport » du détail
  /// d’un culte) : la création s’ouvre sur ce culte.
  final Culte? cultePreselectionne;

  const RapportsCulteActiviteScreen({super.key, this.cultePreselectionne});

  @override
  State<RapportsCulteActiviteScreen> createState() =>
      _RapportsCulteActiviteScreenState();
}

class _RapportsCulteActiviteScreenState
    extends State<RapportsCulteActiviteScreen> {
  late Future<List<RapportCulteActivite>> _future;
  String? _filtreType;
  bool _listeVide = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    // La fermeture ne retourne rien : une flèche qui retourne le
    // Future déclenche l'assertion setState en debug (correction
    // écarts web20).
    setState(() {
      _future = context.read<AppState>().api.getRapportsCulteActivite(
        type: _filtreType,
      );
    });
  }

  void _changerFiltre(String? type) {
    if (_filtreType == type) return;
    setState(() => _filtreType = type);
    _refresh();
  }

  Future<void> _ouvrirCreation() async {
    final cree = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => NouveauRapportCulteActiviteScreen(
              cultePreselectionne: widget.cultePreselectionne,
            ),
      ),
    );
    if (cree == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rapports de culte'),
          actions: [
            if (!(_listeVide))
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: BoutonCreationPlus(
                  tooltip: 'Nouveau rapport',
                  onPressed: _ouvrirCreation,
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tous'),
                    selected: _filtreType == null,
                    onSelected: (_) => _changerFiltre(null),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Cultes'),
                    selected: _filtreType == 'culte',
                    onSelected: (_) => _changerFiltre('culte'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Activités'),
                    selected: _filtreType == 'activite',
                    onSelected: (_) => _changerFiltre('activite'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<RapportCulteActivite>>(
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
                  final rapports = snapshot.data ?? [];
                  if (rapports.isEmpty != _listeVide) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _listeVide != rapports.isEmpty) {
                        setState(() => _listeVide = rapports.isEmpty);
                      }
                    });
                  }
                  if (rapports.isEmpty) {
                    return EmptyState(
                      icon: Icons.assignment_outlined,
                      message: 'Aucun rapport pour le moment.',
                      actionLabel: 'Nouveau rapport',
                      onAction: _ouvrirCreation,
                    );
                  }
                  return ListeAvecFab(
                    child: RefreshIndicator(
                      onRefresh: () async => _refresh(),
                      child: ListView.builder(
                        itemCount: rapports.length,
                        itemBuilder: (context, index) {
                          final rapport = rapports[index];
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                rapport.estCulte
                                    ? Icons.church_outlined
                                    : Icons.event_outlined,
                              ),
                              title: Text(
                                rapport.evenement?.titre ?? rapport.typeLabel,
                                style: const TextStyle(fontSize: 13.5),
                              ),
                              subtitle: Text(
                                [
                                  rapport.typeLabel,
                                  if (rapport.evenement?.date != null)
                                    formatDateSeule(rapport.evenement!.date),
                                  if (rapport.signataire != null)
                                    'Signé : ${rapport.signataire}',
                                ].join(' · '),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: const IconeLucide(nom: 'chevron-right'),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder:
                                        (_) => RapportCulteActiviteDetailScreen(
                                          rapport: rapport,
                                        ),
                                  ),
                                );
                                _refresh();
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Création d’un rapport : choix d’un culte passé ou d’une activité
/// passée, compte rendu, signataire facultatif.
class NouveauRapportCulteActiviteScreen extends StatefulWidget {
  final Culte? cultePreselectionne;

  const NouveauRapportCulteActiviteScreen({
    super.key,
    this.cultePreselectionne,
  });

  @override
  State<NouveauRapportCulteActiviteScreen> createState() =>
      _NouveauRapportCulteActiviteScreenState();
}

class _NouveauRapportCulteActiviteScreenState
    extends State<NouveauRapportCulteActiviteScreen> {
  final _compteRenduController = TextEditingController();
  final _signataireController = TextEditingController();
  String _type = 'culte';
  String? _evenementId;
  bool _chargement = true;
  String? _erreur;
  List<Culte> _cultesPasses = [];
  List<Activite> _activitesPassees = [];
  bool _enregistrement = false;

  @override
  void initState() {
    super.initState();
    if (widget.cultePreselectionne != null) {
      _type = 'culte';
      _evenementId = widget.cultePreselectionne!.id;
    }
    _charger();
  }

  @override
  void dispose() {
    _compteRenduController.dispose();
    _signataireController.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final api = context.read<AppState>().api;
    try {
      final cultes = await api.getCultes();
      final activites = await api.getActivites();
      final maintenant = DateTime.now();
      if (!mounted) return;
      setState(() {
        _cultesPasses =
            cultes
                .where(
                  (c) =>
                      (c.date ?? maintenant).isBefore(maintenant) ||
                      c.id == widget.cultePreselectionne?.id,
                )
                .toList();
        _activitesPassees =
            activites
                .where((a) => (a.date ?? maintenant).isBefore(maintenant))
                .toList();
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  bool get _valide =>
      _evenementId != null && _compteRenduController.text.trim().isNotEmpty;

  Future<void> _enregistrer() async {
    if (!_valide || _enregistrement) return;
    setState(() => _enregistrement = true);
    try {
      await context.read<AppState>().api.createRapportCulteActivite(
        type: _type,
        culteId: _type == 'culte' ? _evenementId : null,
        activiteId: _type == 'activite' ? _evenementId : null,
        compteRendu: _compteRenduController.text.trim(),
        signataire:
            _signataireController.text.trim().isEmpty
                ? null
                : _signataireController.text.trim(),
      );
      if (mounted) {
        showSuccess(context, 'Rapport enregistré.');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Cultes et activités n’ont pas de type commun : on les ramène
    // à un même triplet (id, titre, date) pour la liste déroulante.
    final evenements =
        _type == 'culte'
            ? _cultesPasses
                .map((e) => (id: e.id, titre: e.titre, date: e.date))
                .toList()
            : _activitesPassees
                .map((e) => (id: e.id, titre: e.titre, date: e.date))
                .toList();
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(title: const Text('Nouveau rapport')),
        body:
            _chargement
                ? const AppLoading()
                : _erreur != null
                ? AppError(message: _erreur!, onRetry: _charger)
                : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      mentionChampsObligatoires,
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Culte'),
                            selected: _type == 'culte',
                            onSelected:
                                (_) => setState(() {
                                  _type = 'culte';
                                  _evenementId = widget.cultePreselectionne?.id;
                                }),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Activité'),
                            selected: _type == 'activite',
                            onSelected:
                                (_) => setState(() {
                                  _type = 'activite';
                                  _evenementId = null;
                                }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue:
                            evenements.any((e) => e.id == _evenementId)
                                ? _evenementId
                                : null,
                        decoration: InputDecoration(
                          labelText:
                              _type == 'culte'
                                  ? 'Culte passé *'
                                  : 'Activité passée *',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        style: const TextStyle(fontSize: 16),
                        items: [
                          for (final e in evenements)
                            DropdownMenuItem(
                              value: e.id,
                              child: Text(
                                '${e.titre} — ${formatDateSeule(e.date)}',
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _evenementId = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _compteRenduController,
                        maxLines: 8,
                        minLines: 4,
                        style: const TextStyle(fontSize: 16),
                        decoration: const InputDecoration(
                          labelText: 'Compte rendu *',
                          border: OutlineInputBorder(),
                          alignLabelWithHint: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _signataireController,
                        style: const TextStyle(fontSize: 16),
                        decoration: const InputDecoration(
                          labelText: 'Signataire (facultatif)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed:
                              _valide && !_enregistrement ? _enregistrer : null,
                          child:
                              _enregistrement
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Text('Enregistrer le rapport'),
                        ),
                      ),
                    ],
                  ),
                ),
      ),
    );
  }
}

/// Détail d’un rapport : chiffres calculés par le serveur à la
/// lecture + compte rendu. Le rapport lui-même est modifiable
/// (compte rendu, signataire) et supprimable par l’administrateur.
class RapportCulteActiviteDetailScreen extends StatefulWidget {
  final RapportCulteActivite rapport;

  const RapportCulteActiviteDetailScreen({super.key, required this.rapport});

  @override
  State<RapportCulteActiviteDetailScreen> createState() =>
      _RapportCulteActiviteDetailScreenState();
}

class _RapportCulteActiviteDetailScreenState
    extends State<RapportCulteActiviteDetailScreen> {
  late Future<RapportCulteActivite> _future;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(
      () =>
          _future = context.read<AppState>().api.getRapportCulteActivite(
            widget.rapport.id,
          ),
    );
  }

  Future<void> _modifier(RapportCulteActivite rapport) async {
    final compteRenduController = TextEditingController(
      text: rapport.compteRendu,
    );
    final signataireController = TextEditingController(
      text: rapport.signataire ?? '',
    );
    await showCreateDialog(
      context: context,
      title: 'Modifier le rapport',
      saveLabel: 'Enregistrer',
      fields: [
        dialogTextField(
          controller: compteRenduController,
          label: 'Compte rendu',
          maxLines: 6,
        ),
        dialogTextField(
          controller: signataireController,
          label: 'Signataire (facultatif)',
        ),
      ],
      isValid: () => compteRenduController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.updateRapportCulteActivite(
            rapport.id,
            compteRendu: compteRenduController.text.trim(),
            signataire:
                signataireController.text.trim().isEmpty
                    ? null
                    : signataireController.text.trim(),
          );
          if (mounted) showSuccess(context, 'Rapport modifié.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _supprimer(RapportCulteActivite rapport) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement ce rapport ?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<AppState>().api.deleteRapportCulteActivite(rapport.id);
      if (mounted) {
        showSuccess(context, 'Rapport supprimé.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(title: const Text('Rapport')),
        body: FutureBuilder<RapportCulteActivite>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError || snapshot.data == null) {
              return AppError(
                message: snapshot.error?.toString() ?? 'Rapport introuvable.',
                onRetry: _refresh,
              );
            }
            final rapport = snapshot.data!;
            final chiffres = rapport.chiffres;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rapport.evenement?.titre ?? rapport.typeLabel,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      rapport.typeLabel,
                      if (rapport.evenement?.date != null)
                        formatDateTimeSansDecalage(rapport.evenement!.date),
                      if (rapport.evenement?.lieu != null)
                        rapport.evenement!.lieu!,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  if (rapport.signataire != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Signé : ${rapport.signataire}',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const SectionTitle(title: 'Chiffres'),
                  if (chiffres == null)
                    const Text('Chiffres à compléter.')
                  else ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Présences pointées'),
                      trailing: Text(
                        chiffres.presences == null
                            ? 'À compléter'
                            : '${chiffres.presences}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Confirmations « Je serai présent »'),
                      trailing: Text(
                        '${chiffres.confirmations}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Contributions du jour'),
                      trailing: Text(
                        formatFcfa(chiffres.contributionsTotalFcfa),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    Text(
                      '${chiffres.contributionsNombre} contribution'
                      '${chiffres.contributionsNombre > 1 ? 's' : ''} '
                      'enregistrée${chiffres.contributionsNombre > 1 ? 's' : ''} '
                      'le jour de l’événement.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    if (chiffres.contributionsNote != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        chiffres.contributionsNote!,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  const SectionTitle(title: 'Compte rendu'),
                  Text(
                    rapport.compteRendu,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _modifier(rapport),
                          child: const Text('Modifier'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _supprimer(rapport),
                          child: const Text('Supprimer'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
