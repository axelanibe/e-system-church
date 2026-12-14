import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/rattachement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/code_input_formatter.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/common_widgets.dart';

/// Demandes de rattachement : reçues (je suis la mère sollicitée) et
/// émises (mon église demande à rejoindre une mère), + formulaire de
/// demande par code d'invitation.
class RattachementsScreen extends StatefulWidget {
  const RattachementsScreen({super.key});

  @override
  State<RattachementsScreen> createState() => _RattachementsScreenState();
}

class _RattachementsScreenState extends State<RattachementsScreen> {
  late Future<RattachementsResult> _future;
  final _codeController = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getRattachements();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _future = context.read<AppState>().api.getRattachements());
    await _future;
  }

  Future<void> _decide(String id, bool accept) async {
    try {
      await context.read<AppState>().api.decideRattachement(id, accept: accept);
      if (!mounted) return;
      showSuccess(
        context,
        accept
            ? 'Tutelle acceptée. Le même compte église est gardé.'
            : 'Demande refusée. L’église reste autonome.',
      );
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _request() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) {
      showApiError(context, 'Saisissez le code de tutelle.');
      return;
    }
    setState(() => _sending = true);
    try {
      // Code de tutelle ESC-T-… à usage unique, ou code permanent ESC-…
      // de l'église mère : le serveur distingue les deux.
      final estTutelle = code.startsWith('ESC-T-');
      await context.read<AppState>().api.requestRattachement(
        parentCode: code,
        codeTutelle: estTutelle ? code : null,
      );
      if (!mounted) return;
      _codeController.clear();
      showSuccess(
        context,
        'Demande envoyée. Votre église reste isolée jusqu’à acceptation.',
      );
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _annuler(String id) async {
    try {
      await context.read<AppState>().api.annulerRattachement(id);
      if (!mounted) return;
      showSuccess(context, 'Demande annulée. Votre église reste autonome.');
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _rattachementTile(Rattachement r, {required bool isRecue}) {
    final color = switch (r.status) {
      'acceptee' => PaletteEsc.bleu,
      'refusee' => PaletteAdmin.rouge,
      _ => PaletteEsc.texteSecondaire,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.egliseNom,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusChip(label: r.statusLabel, color: color),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${r.egliseCode} · ${r.egliseVille ?? ''} · '
              '${formatDate(r.createdAt)} · ${r.origineLabel}',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            Text(r.transfertResume, style: const TextStyle(fontSize: 12.5)),
            if (r.message != null && r.message!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(r.message!, style: const TextStyle(fontSize: 12.5)),
            ],
            if (r.status == 'en_attente' && isRecue) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _decide(r.id, false),
                      child: const Text('Refuser'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _decide(r.id, true),
                      child: const Text('Accepter'),
                    ),
                  ),
                ],
              ),
            ],
            if (r.status == 'en_attente' && !isRecue) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _annuler(r.id),
                child: const Text('Annuler la demande'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Demandes de tutelle'),
      ),
      body: FutureBuilder<RattachementsResult>(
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
          final result = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Maquette, écran 11 : phrase d'intro.
                Text(
                  'Un seul compte église. Isolation avant acceptation. '
                  'Membres, finances et historique gardés après acceptation.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (state.isAdmin &&
                    (state.church?.parentChurchId == null) &&
                    !result.emises.any((r) => r.status == 'en_attente')) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Demander la tutelle',
                            style: Theme.of(
                              context,
                            ).textTheme.titleMedium?.copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 8),
                          // Maquette, écran 11 : champ pleine largeur,
                          // puis bouton pleine largeur dessous (pas
                          // côte à côte).
                          TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [
                              CodeInputFormatter(expectedPrefix: 'ESC-'),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Code de tutelle ou code de l’église mère *',
                              hintText: 'Saisir le code',
                              helperText:
                                  'Ex. ESC-T-AB12CD (code de tutelle) ou '
                                  'ESC-1234 (code permanent de la mère).',
                              helperMaxLines: 2,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _sending ? null : _request,
                            child: const Text(
                              'Demander la tutelle',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SectionTitle(title: 'Demandes reçues'),
                if (result.recues.isEmpty)
                  const EmptyState(
                    icon: Icons.inbox_outlined,
                    message: 'Aucune demande reçue.',
                  )
                else
                  ...result.recues.map(
                    (r) => _rattachementTile(r, isRecue: true),
                  ),
                const SectionTitle(title: 'Demandes émises'),
                if (result.emises.isEmpty)
                  const EmptyState(
                    icon: Icons.outbox_outlined,
                    message: 'Aucune demande émise.',
                  )
                else
                  ...result.emises.map(
                    (r) => _rattachementTile(r, isRecue: false),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
