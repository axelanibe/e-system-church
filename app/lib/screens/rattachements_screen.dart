import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/rattachement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/code_input_formatter.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/confirmation_tutelle.dart';
import '../maquette/filtre_deroulant_maquette.dart';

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
      if (accept) {
        await showDialog<void>(
          context: context,
          builder:
              (dialogContext) => AlertDialog(
                title: const Text('Rattachée'),
                content: const Text('Historique gardé.'),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Ouvrir mon annexe'),
                  ),
                ],
              ),
        );
        if (!mounted) return;
      } else {
        showSuccess(context, 'Demande refusée.');
      }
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
    if (!await confirmerDemandeTutelle(context, code)) return;
    if (!mounted) return;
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
      await _refresh();
      if (!mounted) return;
      final emises = (await _future).emises;
      final mere = emises.isEmpty ? 'l’église mère' : emises.first.egliseNom;
      if (mounted) await montrerDemandeEnvoyee(context, mere);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _annuler(String id) async {
    if (!await confirmerAnnulationTutelle(context)) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.annulerRattachement(id);
      if (!mounted) return;
      showSuccess(context, 'Demande annulée.');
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
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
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
          const SizedBox(height: 4),
          Text(
            [
              if (r.egliseCode.isNotEmpty) r.egliseCode,
              if ((r.egliseVille ?? '').isNotEmpty) r.egliseVille!,
              formatDate(r.createdAt),
            ].join(' · '),
            style: const TextStyle(
              fontSize: 12.5,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 4),
          Text(r.transfertResume, style: const TextStyle(fontSize: 12.5)),
          if (r.message != null && r.message!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(r.message!, style: const TextStyle(fontSize: 12.5)),
          ],
          if (r.status == 'en_attente' && isRecue) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _decide(r.id, false),
                    child: const Text('Refuser'),
                  ),
                ),
                if (context.read<AppState>().church?.peutAvoirAnnexes ??
                    false) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _decide(r.id, true),
                      child: const Text('Accepter'),
                    ),
                  ),
                ],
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      backgroundColor: PaletteEsc.surface,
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
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              children: [
                if (state.isAdmin &&
                    (state.church?.peutPasserSousTutelle ?? false) &&
                    !result.emises.any((r) => r.status == 'en_attente')) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            CodeInputFormatter(expectedPrefix: 'ESC-'),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Code de tutelle',
                            hintText: 'ESC-T-…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _sending ? null : _request,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(44, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Envoyer la demande'),
                      ),
                    ],
                  ),
                ],
                if (result.recues.isNotEmpty) ...[
                  const TitreSectionMaquette(titre: 'Reçues', haut: 10),
                  ...result.recues.map(
                    (r) => _rattachementTile(r, isRecue: true),
                  ),
                ],
                if (result.recues.isEmpty && result.emises.isEmpty)
                  const EtatVideMaquette(
                    compact: true,
                    message: 'Aucune demande.',
                  ),
                if (result.emises.isNotEmpty) ...[
                  const TitreSectionMaquette(titre: 'Émises', haut: 10),
                  ...result.emises.map(
                    (r) => _rattachementTile(r, isRecue: false),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
