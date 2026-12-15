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
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/en_tete_esc.dart';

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
      final updated = await context.read<AppState>().api.setContributionStatus(
        widget.contributionId,
        status,
      );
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
      final bytes = await context.read<AppState>().api.telechargerRecuPdf(c.id);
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
            'cheque': 'Chèque',
            'en_nature': 'En nature',
            'mobile_money': 'Mobile money',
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
      setState(() => _future = context.read<AppState>().api.getReceipt(c.id));
    }
  }

  Future<void> _supprimer(Contribution c) async {
    final fait = await ouvrirSuppressionCorrection(
      context,
      entite: EntiteCorrection.contribution,
      id: c.id,
      titre: 'Supprimer la contribution',
      message:
          c.status == 'confirme'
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
          backgroundColor: PaletteEsc.surface,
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
                  icon: const Icon(Icons.more_horiz, size: 22),
                  onSelected: (choix) async {
                    if (choix == choixCorrigerErreur) await _corriger(c);
                    if (choix == choixHistoriqueCorrection && context.mounted) {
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
                  itemBuilder: (_) => itemsCorrectionMenu(admin: state.isAdmin),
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
                  onRetry:
                      () => setState(
                        () =>
                            _future = context.read<AppState>().api.getReceipt(
                              widget.contributionId,
                            ),
                      ),
                );
              }
              final c = snapshot.data!;
              final lignes =
                  <(String, String?)>[
                        ('Église', c.egliseNom),
                        ('Code', c.egliseCode),
                        ('Type', c.typeLabel),
                        ('Montant', formatMontant(c.amountFcfa, state.devise)),
                        ('Statut', c.statusLabel),
                        ('Membre', c.membreNom),
                        ('Matricule', c.membreMatricule),
                        ('Moyen', c.paymentLabel),
                        ('Lieu', c.lieuLabel.isEmpty ? null : c.lieuLabel),
                        ('Référence', c.paymentRef),
                        ('Reçu', c.recuNumero),
                        ('Date', formatDateTime(c.dateAffichee)),
                        ('Note', c.note),
                      ]
                      .where((ligne) => (ligne.$2 ?? '').trim().isNotEmpty)
                      .toList();
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
                children: [
                  ListeMaquette(
                    enfants: [
                      for (var i = 0; i < lignes.length; i++)
                        LigneMaquette(
                          titre: lignes[i].$1,
                          valeur: lignes[i].$2,
                          separateur: i < lignes.length - 1,
                        ),
                    ],
                  ),
                  if (c.status == 'confirme') ...[
                    const SizedBox(height: 16),
                    BoutonPrincipalBas(
                      label: 'Partager le reçu',
                      onPressed: _working ? null : () => _partagerRecu(c),
                    ),
                  ],
                  if (c.status == 'en_attente' && state.canManageFinances) ...[
                    const SizedBox(height: 16),
                    if (state.isAdmin)
                      BoutonPrincipalBas(
                        label:
                            c.type == 'depense'
                                ? 'Confirmer la dépense'
                                : 'Confirmer la contribution',
                        onPressed:
                            _working
                                ? null
                                : () =>
                                    _setStatus('confirme', c.type == 'depense'),
                      ),
                    const SizedBox(height: 12),
                    Material(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap:
                            _working
                                ? null
                                : () =>
                                    _setStatus('annule', c.type == 'depense'),
                        child: SizedBox(
                          height: 52,
                          child: Center(
                            child: Text(
                              c.type == 'depense'
                                  ? 'Annuler la dépense'
                                  : 'Annuler la contribution',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: PaletteEsc.rouge,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }
}
