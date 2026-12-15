import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/contribution.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';
import 'receipt_screen.dart';

/// Reçus, aperçu maquette. Identité réelle, lignes membre et
/// montant, détail numéroté au toucher, PDF réel partagé.
class RecusScreen extends StatefulWidget {
  const RecusScreen({super.key});

  @override
  State<RecusScreen> createState() => _RecusScreenState();
}

class _RecusScreenState extends State<RecusScreen> {
  late Future<ContributionPage> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<ContributionPage> _charger() =>
      context.read<AppState>().api.getContributions(status: 'confirme');

  void _refresh() => setState(() => _future = _charger());

  Future<void> _imprimer(List<Contribution> contributions) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Imprimer',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'printer',
                titre: 'Imprimer',
                onTap: () => Navigator.of(sheetContext).pop('historique'),
              ),
              LigneMaquette(
                icone: 'file-text',
                titre: 'PDF',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('pdf'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    try {
      final api = context.read<AppState>().api;
      final bytes =
          choix == 'pdf'
              ? await api.exporterFinancesDetailPdf()
              : await api.exporterFinancesResumePdf();
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: choix == 'pdf' ? 'recus.pdf' : 'recus-resume.pdf',
              mimeType: 'application/pdf',
            ),
          ],
          subject: 'Reçus',
        ),
      );
      if (mounted) showSuccess(context, 'Export partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final eglise = state.church;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Aperçu')),
      body: FutureBuilder<ContributionPage>(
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
          final contributions =
              snapshot.data!.contributions
                  .where((c) => c.type != 'depense')
                  .toList();
          final sousTitre = [
            if ((eglise?.nomTemple ?? '').trim().isNotEmpty) eglise!.nomTemple!,
            if ((eglise?.commune ?? '').trim().isNotEmpty) eglise!.commune!,
            if ((eglise?.code ?? '').trim().isNotEmpty) eglise!.code,
          ].join(', ');
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      ChurchAvatar(church: eglise, radius: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                eglise?.name ?? '',
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                            ),
                            if (sousTitre.isNotEmpty)
                              Text(
                                sousTitre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const TitreSectionMaquette(titre: 'Reçus', haut: 8),
                if (contributions.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'Rien ici',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < contributions.length; i++)
                          Material(
                            color: PaletteEsc.blanc,
                            child: InkWell(
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) => ReceiptScreen(
                                          contributionId: contributions[i].id,
                                        ),
                                  ),
                                );
                                if (mounted) _refresh();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  border:
                                      i < contributions.length - 1
                                          ? const Border(
                                            bottom: BorderSide(
                                              color: PaletteEsc.ligne,
                                            ),
                                          )
                                          : null,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (contributions[i].membreNom ?? '')
                                                .trim()
                                                .isEmpty
                                            ? 'Collecte collective'
                                            : contributions[i].membreNom!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 14.5,
                                          color: PaletteEsc.texteSecondaire,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      formatMontant(
                                        contributions[i].amountFcfa,
                                        state.devise,
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: PaletteEsc.texte,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: FutureBuilder<ContributionPage>(
        future: _future,
        builder: (context, snapshot) {
          final contributions = snapshot.data?.contributions ?? const [];
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Material(
                color: PaletteEsc.bleu,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap:
                      contributions.isEmpty
                          ? null
                          : () => _imprimer(contributions),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    alignment: Alignment.center,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconeLucide(
                          nom: 'printer',
                          taille: 22,
                          couleur: PaletteEsc.blanc,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Imprimer',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
