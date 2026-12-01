import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/announcement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/liste_avec_fab.dart';

/// Annonces : les miennes + celles diffusées par mes églises mères.
/// Création (admin seulement) avec diffusion à tout le réseau.
class AnnoncesScreen extends StatefulWidget {
  const AnnoncesScreen({super.key});

  @override
  State<AnnoncesScreen> createState() => _AnnoncesScreenState();
}

class _AnnoncesScreenState extends State<AnnoncesScreen> {
  late Future<List<Announcement>> _future;

  // La liste est-elle vide ? Sert à masquer le FAB quand l'état vide
  // affiche déjà le bouton de création (un seul bouton, pas deux).
  bool _listeVide = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getAnnonces();
  }

  void _refresh() {
    setState(() => _future = context.read<AppState>().api.getAnnonces());
  }

  Future<void> _deleteAnnonce(Announcement a) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement l’annonce « ${a.title} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteAnnonce(a.id);
      if (mounted) showSuccess(context, 'Annonce supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _create() async {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var broadcast = false;    final created = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nouvelle annonce', style: TextStyle(fontSize: 17)),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Titre *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().length < 2)
                            ? 'Titre requis.'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: bodyController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Message *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().length < 2)
                            ? 'Message requis.'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<bool>(
                    initialValue: broadcast,
                    decoration: const InputDecoration(
                      labelText: 'Destinataires',
                      border: OutlineInputBorder(),
                    ),
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: false,
                        child: Text('Mon église seulement', style: TextStyle(fontSize: 12.5)),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Text('Publiée pour toute la structure', style: TextStyle(fontSize: 12.5)),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => broadcast = v ?? false),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.of(context).pop(true);
              },
              child: const Text('Publier l’annonce', style: TextStyle(fontSize: 13.5)),
            ),
          ],
        ),
      ),
    );
    if (created != true || !mounted) return;
    try {
      await context.read<AppState>().api.createAnnonce(
            title: titleController.text.trim(),
            body: bodyController.text.trim(),
            broadcast: broadcast,
          );
      if (!mounted) return;
      showSuccess(context, 'Annonce publiée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      appBar: AppBar(title: const Text('Annonces')),
      body: FutureBuilder<List<Announcement>>(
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
          final annonces = snapshot.data!;
          if (annonces.isEmpty != _listeVide) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _listeVide != annonces.isEmpty) {
                setState(() => _listeVide = annonces.isEmpty);
              }
            });
          }
          if (annonces.isEmpty) {
            return EmptyState(
              icon: Icons.campaign_outlined,
              message: 'Aucune annonce.',
              actionLabel: state.isAdmin ? 'Publier une annonce' : null,
              onAction: state.isAdmin ? _create : null,
            );
          }
          return ListeAvecFab(
            child: RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: annonces.length,
                itemBuilder: (context, index) {
                  final a = annonces[index];
                  final isMine = a.churchId == state.church?.id;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        a.broadcast
                            ? Icons.cell_tower_outlined
                            : Icons.campaign_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(a.title, style: const TextStyle(fontSize: 13.5)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.body, style: const TextStyle(fontSize: 11.5)),
                          const SizedBox(height: 4),
                          Text(
                            '${a.egliseNom ?? ''} · ${formatDateTime(a.createdAt)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (a.broadcast)
                            const Chip(
                              label: Text('Réseau',
                                  style: TextStyle(fontSize: 11.5)),
                              visualDensity: VisualDensity.compact,
                            )
                          else if (isMine)
                            const Chip(
                              label: Text('Mon église',
                                  style: TextStyle(fontSize: 11.5)),
                              visualDensity: VisualDensity.compact,
                            ),
                          if (isMine)
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Supprimer',
                              onPressed: () => _deleteAnnonce(a),
                            ),
                        ],
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
      floatingActionButton: state.isAdmin && !_listeVide
          ? FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Annonce', style: TextStyle(fontSize: 13.5)),
            )
          : null,
    ));
  }
}
