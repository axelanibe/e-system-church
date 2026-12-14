import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/contribution.dart';
import '../models/corrections.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Reçu d'une contribution (`GET /contributions/:id`) : détail complet,
/// avec confirmation par le pasteur seul et annulation (admin ou
/// trésorier) quand elle est en attente. Une contribution confirmée est
/// verrouillée : son reçu numéroté est téléchargeable en PDF.
class ReceiptScreen extends StatefulWidget {
  final String contributionId;

  const ReceiptScreen({super.key, required this.contributionId});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  late Future<Contribution> _future;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getReceipt(widget.contributionId);
  }

  Future<void> _setStatus(String status, bool estDepense) async {
    setState(() => _working = true);
    try {
      final updated = await context
          .read<AppState>()
          .api
          .setContributionStatus(widget.contributionId, status);
      if (!mounted) return;
      showSuccess(
        context,
        status == 'confirme'
            ? (estDepense ? 'Dépense confirmée.' : 'Contribution confirmée.')
            : (estDepense ? 'Dépense annulée.' : 'Contribution annulée.'),
      );
      setState(() => _future = Future.value(updated));
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Télécharge le reçu numéroté en PDF (contribution confirmée).
  Future<void> _partagerRecu(Contribution c) async {
    try {
      final bytes =
          await context.read<AppState>().api.telechargerRecuPdf(c.id);
      final nom = 'recu-${c.recuNumero ?? c.id}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: nom, mimeType: 'application/pdf'),
          ],
          subject: 'Reçu ${c.recuNumero ?? ''}',
        ),
      );
      if (mounted) showSuccess(context, 'Reçu partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'confirme':
        return PaletteEsc.texte;
      case 'en_attente':
        return PaletteEsc.texteSecondaire;
      case 'annule':
        return PaletteEsc.rouge;
      default:
        return PaletteEsc.texteSecondaire;
    }
  }

  Widget _row(BuildContext context, String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(value ?? '—',
                style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }

  /// Lot 8 : corriger une erreur de contribution, motif obligatoire.
  /// Confirmée, la caisse suit dans la même transaction côté serveur.
  Future<void> _corriger(Contribution c) async {
    final fait = await ouvrirCorrectionErreur(
      context,
      entite: EntiteCorrection.contribution,
      id: c.id,
      titre: 'Corriger la contribution',
      champs: [
        ChampCorrection(
          cle: 'amount_fcfa',
          label: 'Montant',
          valeur: '${c.amountFcfa}',
          nombre: true,
        ),
        ChampCorrection(
          cle: 'type',
          label: 'Type',
          valeur: c.type,
          choix: const {
            'dime': 'Dîme',
            'offrande': 'Offrande',
            'don': 'Don',
            'cotisation': 'Cotisation',
            'depense': 'Dépense',
            'engagement': 'Engagement',
            'appel_fonds': 'Appel de fonds',
            'don_nature': 'Don en nature',
          },
        ),
        ChampCorrection(
          cle: 'payment_method',
          label: 'Moyen de paiement',
          valeur: c.paymentMethod,
          choix: const {
            'wave': 'Wave',
            'orange_money': 'Orange Money',
            'mtn_momo': 'MTN Mobile Money',
            'especes': 'Espèces',
            'virement': 'Virement',
          },
        ),
        ChampCorrection(
          cle: 'payment_ref',
          label: 'Référence',
          valeur: c.paymentRef ?? '',
        ),
        ChampCorrection(cle: 'note', label: 'Note', valeur: c.note ?? ''),
      ],
    );
    if (fait && mounted) {
      setState(
        () => _future = context.read<AppState>().api.getReceipt(c.id),
      );
    }
  }

  Future<void> _supprimer(Contribution c) async {
    final fait = await ouvrirSuppressionCorrection(
      context,
      entite: EntiteCorrection.contribution,
      id: c.id,
      titre: 'Supprimer la contribution',
      message: c.status == 'confirme'
          ? 'Annuler cette contribution confirmée ? Le reçu '
              '${c.recuNumero ?? ''} reste dans l’historique et la '
              'caisse est corrigée.'
          : 'Supprimer définitivement cette contribution ?',
    );
    if (fait && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return FutureBuilder<Contribution>(
      future: _future,
      builder: (context, snapshot) {
        final c = snapshot.data;
        return Scaffold(
          appBar: AppBarMaquette(
            title: const Text('Reçu'),
            actions: [
              if (c != null && state.canManageFinances)
                PopupMenuButton<String>(
                  tooltip: 'Plus d’actions',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(Icons.more_vert, size: 22),
                  onSelected: (choix) async {
                    if (choix == choixCorrigerErreur) await _corriger(c);
                    if (choix == choixHistoriqueCorrection &&
                        context.mounted) {
                      await ouvrirHistoriqueCorrection(
                        context,
                        entite: EntiteCorrection.contribution,
                        id: c.id,
                        titre: 'Historique de la contribution',
                      );
                    }
                    if (choix == choixSupprimerErreur) {
                      await _supprimer(c);
                    }
                  },
                  itemBuilder: (_) =>
                      itemsCorrectionMenu(admin: state.isAdmin),
                ),
            ],
          ),
          body: Builder(
            builder: (context) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const AppLoading();
              }
              if (snapshot.hasError) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: () => setState(
                    () => _future = context
                        .read<AppState>()
                        .api
                        .getReceipt(widget.contributionId),
                  ),
                );
              }
              final c = snapshot.data!;
              return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      color:
                          PaletteEsc.surface,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Text(
                              c.egliseNom ?? 'e-System Church',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ),
                            if (c.egliseCode != null)
                              Text('Code : ${c.egliseCode}'),
                            const SizedBox(height: 12),
                            Text(
                              formatFcfa(c.amountFcfa),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(c.typeLabel),
                            const SizedBox(height: 8),
                            StatusChip(
                              label: c.statusLabel,
                              color: _statusColor(c.status),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _row(context, 'Moyen', c.paymentLabel),
                            _row(context, 'Référence', c.paymentRef),
                            _row(context, 'Reçu', c.recuNumero),
                            _row(context, 'Membre',
                                c.membreNom == null
                                    ? null
                                    : (c.membreMatricule == null ||
                                            c.membreMatricule!.isEmpty)
                                        ? c.membreNom
                                        : '${c.membreNom} (${c.membreMatricule})'),
                            _row(context, 'Note', c.note),
                            _row(context, 'Date',
                                formatDateTime(c.createdAt)),
                          ],
                        ),
                      ),
                    ),
                    if (c.status == 'confirme') ...[
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _working
                            ? null
                            : () => _partagerRecu(c),
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Partager le reçu (PDF)'),
                      ),
                    ],
                    if (c.status == 'en_attente' &&
                        !state.canManageFinances) ...[
                      const SizedBox(height: 24),
                      const Text(
                        'Seul le pasteur confirme une contribution.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (c.status == 'en_attente' &&
                        state.canManageFinances) ...[
                      const SizedBox(height: 24),
                      // Seul le pasteur (admin de l'église) confirme :
                      // le trésorier enregistre, il ne confirme pas
                      // (le serveur refuse sa confirmation, 403).
                      if (state.isAdmin)
                        FilledButton.icon(
                          onPressed: _working
                              ? null
                              : () => _setStatus(
                                  'confirme', c.type == 'depense'),
                          icon: const Icon(Icons.check),
                          label: Text(c.type == 'depense'
                              ? 'Confirmer la dépense'
                              : 'Confirmer la contribution'),
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _working
                            ? null
                            : () =>
                                _setStatus('annule', c.type == 'depense'),
                        icon: const Icon(Icons.close),
                        label: Text(c.type == 'depense'
                            ? 'Annuler la dépense'
                            : 'Annuler la contribution'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
            },
          ),
        );
      },
    );
  }
}
