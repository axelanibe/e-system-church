import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/announcement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';

/// Modale « Diffuser une annonce » (maquette, 6 déc. 2026) : le
/// formulaire de publication (titre, message, destinataires) puis,
/// dessous, la liste des annonces récentes avec son état vide repris
/// de la maquette. Remplace la vue « Annonces récentes » supprimée :
/// un seul accès aux annonces, le raccourci « Annonce » de l'accueil.
/// La suppression d'une de ses annonces reste possible depuis la
/// liste (même geste que l'ancienne vue, rien ne disparaît).
Future<void> diffuserAnnonce(BuildContext context) async {
  final api = context.read<AppState>().api;
  final state = context.read<AppState>();
  final titleController = TextEditingController();
  final bodyController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  var broadcast = false;
  var annoncesFuture = api.getAnnonces();

  Future<void> supprimer(
    Announcement a,
    StateSetter setDialogState,
  ) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement l’annonce « ${a.title} » ?',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await api.deleteAnnonce(a.id);
      if (!context.mounted) return;
      showSuccess(context, 'Annonce supprimée.');
      setDialogState(() => annoncesFuture = api.getAnnonces());
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  final created = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text(
          'Diffuser une annonce',
          style: TextStyle(fontSize: 17),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Publication immédiate sur l’espace fidèles et l’écran du culte.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: PaletteAdmin.texteAttenue,
                ),
              ),
              const SizedBox(height: 12),
              Form(
                key: formKey,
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
                          child: Text(
                            'Mon église seulement',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                        DropdownMenuItem(
                          value: true,
                          child: Text(
                            'Publiée pour toute la structure',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => broadcast = v ?? false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              const Text(
                'Annonces récentes',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<Announcement>>(
                future: annoncesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }
                  if (snapshot.hasError) {
                    return Text('Erreur : ${snapshot.error}');
                  }
                  final annonces = snapshot.data ?? const <Announcement>[];
                  if (annonces.isEmpty) {
                    // État vide de la maquette, mot pour mot.
                    return const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Aucune annonce publiée pour l’instant.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Les annonces du réseau apparaîtront ici.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: PaletteAdmin.texteAttenue,
                          ),
                        ),
                      ],
                    );
                  }
                  // Trois plus récentes, date la plus récente d'abord
                  // (comme l'ancienne section du tableau de bord) :
                  // une colonne, pas une liste défilante — une liste
                  // dans une boîte de dialogue ne peut pas mesurer
                  // sa hauteur intrinsèque.
                  final recentes = List<Announcement>.of(annonces)
                    ..sort((a, b) {
                      final da = a.createdAt;
                      final db = b.createdAt;
                      if (da == null && db == null) return 0;
                      if (da == null) return 1;
                      if (db == null) return -1;
                      return db.compareTo(da);
                    });
                  final cartes = <Widget>[];
                  for (final a in recentes.take(3)) {
                    final isMine = a.churchId == state.church?.id;
                    cartes.add(
                      Card(
                        child: ListTile(
                          leading: IconeLucide(
                            nom: a.broadcast ? 'radio' : 'megaphone',
                            couleur:
                                Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(
                            a.title,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a.body,
                                style: const TextStyle(fontSize: 11.5),
                              ),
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
                                  label: Text(
                                    'Réseau',
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                )
                              else if (isMine)
                                const Chip(
                                  label: Text(
                                    'Mon église',
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              if (isMine)
                                IconButton(
                                  icon:
                                      const Icon(Icons.delete_outline),
                                  tooltip: 'Supprimer',
                                  onPressed: () =>
                                      supprimer(a, setDialogState),
                                ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: cartes,
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.of(dialogContext).pop(true);
            },
            child:
                const Text('Publier maintenant', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    ),
  );
  if (created != true || !context.mounted) return;
  try {
    await api.createAnnonce(
      title: titleController.text.trim(),
      body: bodyController.text.trim(),
      broadcast: broadcast,
    );
    if (context.mounted) showSuccess(context, 'Annonce publiée.');
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}
