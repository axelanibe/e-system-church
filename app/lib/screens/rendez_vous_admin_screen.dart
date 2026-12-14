import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Rendez-vous côté admin (extrait du Suivi pastoral, tranche T6) :
/// les demandes des membres et les créneaux pastoraux, avec
/// confirmation, refus ou annulation. Une seule entrée par fonction :
/// la carte Rendez-vous des Modules ouvre cet écran, le Suivi pastoral
/// garde le radar, les parcours, les visites et les accompagnements.
class RendezVousAdminScreen extends StatefulWidget {
  const RendezVousAdminScreen({super.key});

  @override
  State<RendezVousAdminScreen> createState() => _RendezVousAdminScreenState();
}

const _rdvStatuts = {
  'en_attente': 'En attente',
  'confirme': 'Confirmé',
  'refuse': 'Refusé',
  'annule': 'Annulé',
};

/// Périodes des créneaux du pasteur (migration 033, E-RV1), dans
/// l'ordre de la Projection : matin, après-midi, soir.
const _periodesCreneau = {
  'matin': 'Matin',
  'apres-midi': 'Après-midi',
  'soir': 'Soir',
};

class _RendezVousAdminScreenState extends State<RendezVousAdminScreen> {
  String? _statut;
  late Future<List<RendezVous>> _future;
  late Future<List<CreneauPasteur>> _creneauxFuture;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getRendezVousAdmin();
    _creneauxFuture = context.read<AppState>().api.getCreneauxPasteur();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getRendezVousAdmin(
        statut: _statut,
      );
    });
  }

  void _refreshCreneaux() {
    setState(() {
      _creneauxFuture = context.read<AppState>().api.getCreneauxPasteur();
    });
  }

  Future<void> _ajouterCreneau() async {
    String? periode;
    final libelleController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Proposer un créneau',
      saveLabel: 'Proposer',
      fields: [
        dialogDropdown<String>(
          value: periode,
          label: 'Période',
          options: _periodesCreneau,
          onChanged: (v) => periode = v,
        ),
        dialogTextField(
          controller: libelleController,
          label: 'Libellé du créneau',
        ),
      ],
      isValid:
          () =>
              periode != null &&
              libelleController.text.trim().isNotEmpty &&
              libelleController.text.trim().length <= 50,
      onSave: () async {
        try {
          await context.read<AppState>().api.createCreneau(
            periode: periode!,
            libelle: libelleController.text.trim(),
          );
          if (mounted) showSuccess(context, 'Créneau proposé.');
          _refreshCreneaux();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _modifierCreneau(CreneauPasteur creneau) async {
    var periode = creneau.periode;
    final libelleController = TextEditingController(text: creneau.libelle);
    await showCreateDialog(
      context: context,
      title: 'Modifier le créneau',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDropdown<String>(
          value: periode,
          label: 'Période',
          options: _periodesCreneau,
          onChanged: (v) => periode = v ?? periode,
        ),
        dialogTextField(
          controller: libelleController,
          label: 'Libellé du créneau',
        ),
      ],
      isValid:
          () =>
              libelleController.text.trim().isNotEmpty &&
              libelleController.text.trim().length <= 50,
      onSave: () async {
        try {
          await context.read<AppState>().api.updateCreneau(
            creneau.id,
            periode: periode,
            libelle: libelleController.text.trim(),
          );
          if (mounted) showSuccess(context, 'Créneau modifié.');
          _refreshCreneaux();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _supprimerCreneau(CreneauPasteur creneau) async {
    final api = context.read<AppState>().api;
    final confirme = await confirmDelete(
      context,
      'Supprimer le créneau « ${creneau.libelle} » ?',
    );
    if (!confirme) return;
    try {
      await api.deleteCreneau(creneau.id);
      if (mounted) showSuccess(context, 'Créneau supprimé.');
      _refreshCreneaux();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _basculerCreneau(CreneauPasteur creneau) async {
    try {
      await context.read<AppState>().api.updateCreneau(
        creneau.id,
        actif: !creneau.actif,
      );
      _refreshCreneaux();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _changerStatut(RendezVous rdv, String statut) async {
    final api = context.read<AppState>().api;
    String? creneau;
    if (statut == 'confirme') {
      // La confirmation se fait en choisissant parmi les créneaux
      // actifs proposés par l'église, jamais en texte libre.
      List<CreneauPasteur> actifs;
      try {
        final creneaux = await api.getCreneauxPasteur();
        actifs = creneaux.where((c) => c.actif).toList();
      } catch (e) {
        if (mounted) showApiError(context, e);
        return;
      }
      if (!mounted) return;
      if (actifs.isEmpty) {
        if (mounted) {
          showApiError(
            context,
            'Aucun créneau proposé pour l’instant : proposez d’abord un créneau.',
          );
        }
        return;
      }
      var choix =
          actifs.any((c) => c.libelle == rdv.creneau)
              ? rdv.creneau
              : actifs.first.libelle;
      await showCreateDialog(
        context: context,
        title: 'Confirmer le rendez-vous',
        saveLabel: 'Confirmer',
        fields: [
          dialogDropdown<String>(
            value: choix,
            label: 'Créneau proposé',
            options: {
              for (final c in actifs)
                c.libelle:
                    '${_periodesCreneau[c.periode] ?? c.periode} — ${c.libelle}',
            },
            onChanged: (v) => choix = v,
          ),
        ],
        isValid: () => choix != null && choix!.isNotEmpty,
        onSave: () async {
          creneau = choix;
        },
      );
      if (creneau == null) return;
    }
    try {
      await api.setRendezVousStatut(rdv.id, statut, creneau: creneau);
      if (mounted) {
        showSuccess(
          context,
          'Rendez-vous ${_rdvStatuts[statut]!.toLowerCase()}.',
        );
      }
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _showRendezVous(RendezVous rdv) async {
    final nom = rdv.membreNom ?? rdv.memberId ?? '—';
    await showDialog<void>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(nom, style: const TextStyle(fontSize: 17)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Date souhaitée : ${afficherDate(rdv.dateSouhaitee)}'),
                if (rdv.creneau != null) Text('Créneau : ${rdv.creneau}'),
                Text('Motif : ${rdv.motif}'),
                Text('Statut : ${_rdvStatuts[rdv.statut] ?? rdv.statut}'),
              ],
            ),
            actions: [
              if (rdv.statut == 'en_attente') ...[
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _changerStatut(rdv, 'confirme');
                  },
                  child: const Text(
                    'Confirmer',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _changerStatut(rdv, 'refuse');
                  },
                  child: const Text(
                    'Refuser',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
              if (rdv.statut == 'confirme')
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _changerStatut(rdv, 'annule');
                  },
                  child: const Text(
                    'Annuler',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Fermer', style: TextStyle(fontSize: 13.5)),
              ),
            ],
          ),
    );
  }

  Widget _sectionCreneaux() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Créneaux proposés',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontSize: 11.5),
              ),
              FutureBuilder<List<CreneauPasteur>>(
                future: _creneauxFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    );
                  }
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        snapshot.error.toString(),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    );
                  }
                  final creneaux = snapshot.data!;
                  if (creneaux.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Aucun créneau proposé pour l’instant.',
                        style: TextStyle(fontSize: 13),
                      ),
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final periode in _periodesCreneau.keys)
                            if (creneaux.any((c) => c.periode == periode)) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  _periodesCreneau[periode]!,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              for (final c in creneaux.where(
                                (c) => c.periode == periode,
                              ))
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    c.libelle,
                                    style:
                                        c.actif
                                            ? const TextStyle(fontSize: 13.5)
                                            : TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withValues(alpha: 0.5),
                                              fontSize: 13.5,
                                            ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip:
                                            c.actif ? 'Désactiver' : 'Activer',
                                        icon: Icon(
                                          c.actif
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                        ),
                                        onPressed: () => _basculerCreneau(c),
                                      ),
                                      IconButton(
                                        tooltip: 'Modifier',
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () => _modifierCreneau(c),
                                      ),
                                      IconButton(
                                        tooltip: 'Supprimer',
                                        icon: const Icon(Icons.delete_outlined),
                                        onPressed: () => _supprimerCreneau(c),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: const AppBarMaquette(title: Text('Rendez-vous')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in <(String?, String)>[
                      (null, 'Tous'),
                      for (final e in _rdvStatuts.entries) (e.key, e.value),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            entry.$2,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          selected: _statut == entry.$1,
                          onSelected: (_) {
                            setState(() => _statut = entry.$1);
                            _refresh();
                          },
                        ),
                      ),
                    // Marge de fin (correction web27, point E) : sans
                    // elle la dernière pastille est tronquée en plein
                    // mot au bord droit de l'écran.
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Demandes reçues',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  Expanded(
                    child: FutureBuilder<List<RendezVous>>(
                      future: _future,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const AppLoading();
                        }
                        if (snapshot.hasError) {
                          return AppError(
                            message: snapshot.error.toString(),
                            onRetry: _refresh,
                          );
                        }
                        final items = snapshot.data!;
                        if (items.isEmpty) {
                          return const EmptyState(
                            icone: IconeLucide(nom: 'clock'),
                            message: 'Aucune demande de rendez-vous.',
                          );
                        }
                        return RefreshIndicator(
                          onRefresh: () async => _refresh(),
                          child: ListView.builder(
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final r = items[index];
                              return ListTile(
                                leading: const CircleAvatar(
                                  child: IconeLucide(nom: 'clock'),
                                ),
                                title: Text(
                                  r.membreNom ?? r.memberId ?? '—',
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                                subtitle: Text(
                                  '${afficherDate(r.dateSouhaitee)}'
                                  '${r.creneau != null ? ' · ${r.creneau}' : ''} · ${r.motif}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: StatusChip(
                                  label: _rdvStatuts[r.statut] ?? r.statut,
                                  color:
                                      r.statut == 'confirme'
                                          ? PaletteAdmin.violet
                                          : r.statut == 'en_attente'
                                          ? PaletteEsc.texteSecondaire
                                          : PaletteAdmin.rouge,
                                ),
                                onTap: () => _showRendezVous(r),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            _sectionCreneaux(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _ajouterCreneau,
                  icon: const IconeLucide(nom: 'plus'),
                  label: const Text(
                    'Proposer un créneau',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
