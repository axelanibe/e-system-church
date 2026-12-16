import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';

/// Rendez-vous, maquette exacte. Même écran mère et tutelle.
/// Liste réelle seulement. Toucher une ligne pour confirmer,
/// refuser ou annuler. Créneaux dans Réglages rendez-vous.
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

const _periodesCreneau = {
  'matin': 'Matin',
  'apres-midi': 'Après-midi',
  'soir': 'Soir',
};

class _RendezVousAdminScreenState extends State<RendezVousAdminScreen> {
  late Future<List<RendezVous>> _future;
  late Future<List<CreneauPasteur>> _creneauxFuture;
  List<RendezVous> _dernier = const [];

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getRendezVousAdmin();
    _creneauxFuture = context.read<AppState>().api.getCreneauxPasteur();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getRendezVousAdmin();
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
        showApiError(context, 'Aucun créneau proposé.');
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
                if (rdv.motif.trim().isNotEmpty) Text('Motif : ${rdv.motif}'),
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
                  child: const Text('Confirmer'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _changerStatut(rdv, 'refuse');
                  },
                  child: const Text('Refuser'),
                ),
              ],
              if (rdv.statut == 'confirme')
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _changerStatut(rdv, 'annule');
                  },
                  child: const Text('Annuler'),
                ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  String _titreLigne(RendezVous r) {
    final nom = r.membreNom ?? r.memberId ?? '—';
    final quand =
        (r.creneau != null && r.creneau!.trim().isNotEmpty)
            ? r.creneau!.trim()
            : afficherDate(r.dateSouhaitee);
    return '$quand · $nom';
  }

  String _sousTitreLigne(RendezVous r) {
    if (r.motif.trim().isNotEmpty) return r.motif.trim();
    return 'Avec le pasteur';
  }

  Widget _ligne(RendezVous r, {bool dernier = false}) {
    return Column(
      children: [
        InkWell(
          onTap: () => _showRendezVous(r),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: PaletteEsc.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'clock',
                      taille: 22,
                      couleur: PaletteEsc.bleu,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _titreLigne(r),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _sousTitreLigne(r),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!dernier)
          const Divider(height: 1, indent: 70, color: PaletteEsc.ligne),
      ],
    );
  }

  Future<void> _feuille({
    required String titre,
    required List<Widget> enfants,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Text(
                      titre,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  ...enfants,
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
    );
  }

  Widget _ligneFeuille({
    required String icone,
    required String titre,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: IconeLucide(nom: icone, taille: 22, couleur: PaletteEsc.bleu),
        ),
      ),
      title: Text(
        titre,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.texte,
        ),
      ),
      onTap: onTap,
    );
  }

  Future<void> _historique() async {
    final passes =
        _dernier
            .where((r) => r.statut == 'refuse' || r.statut == 'annule')
            .toList();
    await _feuille(
      titre: 'Historique',
      enfants: [
        if (passes.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              'Aucun rendez-vous passé.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          )
        else
          for (final r in passes) _ligne(r, dernier: r == passes.last),
      ],
    );
  }

  Future<void> _reglages() async {
    await _feuille(
      titre: 'Réglages rendez-vous',
      enfants: [
        FutureBuilder<List<CreneauPasteur>>(
          future: _creneauxFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: LinearProgressIndicator(),
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(
                  snapshot.error.toString(),
                  style: const TextStyle(color: PaletteEsc.rouge),
                ),
              );
            }
            final creneaux = snapshot.data!;
            if (creneaux.isEmpty) {
              return const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(
                  'Aucun créneau proposé.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (final c in creneaux)
                  ListTile(
                    title: Text(
                      '${_periodesCreneau[c.periode] ?? c.periode} · ${c.libelle}',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color:
                            c.actif
                                ? PaletteEsc.texte
                                : PaletteEsc.texteSecondaire,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: c.actif ? 'Désactiver' : 'Activer',
                          icon: Icon(
                            c.actif
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () async {
                            await _basculerCreneau(c);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        ),
                        IconButton(
                          tooltip: 'Modifier',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () async {
                            Navigator.of(context).pop();
                            await _modifierCreneau(c);
                          },
                        ),
                        IconButton(
                          tooltip: 'Supprimer',
                          icon: const Icon(Icons.delete_outlined),
                          onPressed: () async {
                            Navigator.of(context).pop();
                            await _supprimerCreneau(c);
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        _ligneFeuille(
          icone: 'plus',
          titre: 'Proposer un créneau',
          onTap: () async {
            Navigator.of(context).pop();
            await _ajouterCreneau();
          },
        ),
      ],
    );
  }

  Future<void> _menu() async {
    await _feuille(
      titre: 'Rendez-vous',
      enfants: [
        _ligneFeuille(
          icone: 'clock',
          titre: 'Historique',
          onTap: () async {
            Navigator.of(context).pop();
            await _historique();
          },
        ),
        _ligneFeuille(
          icone: 'bell',
          titre: 'Rappels',
          onTap: () {
            Navigator.of(context).pop();
            showSuccess(context, 'Rappels non disponibles.');
          },
        ),
        _ligneFeuille(
          icone: 'sliders-horizontal',
          titre: 'Réglages rendez-vous',
          onTap: () async {
            Navigator.of(context).pop();
            await _reglages();
          },
        ),
      ],
    );
  }

  Future<void> _imprimer() async {
    await _feuille(
      titre: 'Imprimer',
      enfants: [
        _ligneFeuille(
          icone: 'clock',
          titre: 'Rendez-vous',
          onTap: () async {
            Navigator.of(context).pop();
            final lignes = _dernier
                .map((r) => '${_titreLigne(r)} · ${_sousTitreLigne(r)}')
                .join('\n');
            await SharePlus.instance.share(
              ShareParams(
                text: lignes.isEmpty ? 'Rendez-vous' : 'Rendez-vous\n$lignes',
                subject: 'Rendez-vous',
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).padding.bottom;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          title: const Text('Rendez-vous'),
          actions: [
            BoutonIconeEnteteMaquette(
              icone: 'more-horizontal',
              tooltip: 'Rendez-vous',
              onPressed: _menu,
              fondBlanc: true,
            ),
            const SizedBox(width: 8),
            BoutonIconeEnteteMaquette(
              icone: 'save',
              tooltip: 'Enregistrer',
              onPressed: () {
                _refresh();
                _refreshCreneaux();
                showSuccess(context, 'Enregistré.');
              },
              fondBlanc: true,
            ),
            const SizedBox(width: 8),
            BoutonIconeEnteteMaquette(
              icone: 'printer',
              tooltip: 'Imprimer',
              onPressed: _imprimer,
              bleu: true,
            ),
            const SizedBox(width: 14),
          ],
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: FutureBuilder<List<RendezVous>>(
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
                  final items = snapshot.data!;
                  _dernier = items;
                  if (items.isEmpty) {
                    return const Center(
                      child: Text(
                        'Aucun rendez-vous.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _refresh(),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(14, 14, 14, bas + 176),
                      children: [
                        Material(
                          color: PaletteEsc.blanc,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < items.length; i++)
                                _ligne(
                                  items[i],
                                  dernier: i == items.length - 1,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: bas + 92,
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _ajouterCreneau,
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const IconeLucide(
                    nom: 'clock',
                    taille: 22,
                    couleur: PaletteEsc.blanc,
                  ),
                  label: const Text(
                    'Nouveau rendez-vous',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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
