import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/contribution.dart';
import '../models/finances.dart';
import '../models/paiements.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/vitrine_esc.dart';
import 'receipt_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mes cotisations (tranche P1) : total cotisé réel du serveur,
/// historique avec reçus, et paiement par les moyens configurés de
/// l'église. Le paiement lui-même passe par le parcours existant :
/// le fidèle paie par Wave, Orange Money ou MTN sur le numéro de son
/// église, la cotisation apparaît ici une fois confirmée par la
/// structure. Aucun paiement n'est créé depuis cet écran (la création
/// de contribution reste admin et trésorier). Montant, périodicité,
/// statut, payé, reste et échéance réels de GET /moi/cotisation,
/// affichés seulement quand la cotisation est configurée et active.
class CotisationsScreen extends StatefulWidget {
  const CotisationsScreen({super.key});

  @override
  State<CotisationsScreen> createState() => _CotisationsScreenState();
}

class _CotisationsScreenState extends State<CotisationsScreen> {
  late Future<List<Contribution>> _future;
  late Future<MaCotisation> _cotisationFuture;
  final _recherche = TextEditingController();
  String _filtre = 'toutes';

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMesContributions();
    // Erreur gardée telle quelle : un échec de lecture ne doit pas
    // ressembler à une cotisation non configurée (diagnostic 16/12).
    _cotisationFuture = context.read<AppState>().api.getMaCotisation();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  /// Payer seulement si la cotisation est configurée, active et
  /// son montant réel connu. Sinon aucun bouton Payer.
  static bool _payable(MaCotisation? cotisation) =>
      cotisation != null &&
      cotisation.configuree &&
      cotisation.actif &&
      (cotisation.montantFcfa ?? 0) > 0;

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getMesContributions();
    _cotisationFuture = context.read<AppState>().api.getMaCotisation();
  });

  Future<void> _payer() async {
    final state = context.read<AppState>();
    final egliseId = state.church?.id;
    if (egliseId == null) return;
    List<EglisePaiement> moyens = [];
    try {
      moyens = (await state.api.getMesPaiements(egliseId))
          .where((m) => m.actif)
          .toList();
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payer ma cotisation'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (moyens.isEmpty)
                const EtatVideEsc(
                  message:
                      'Aucun moyen de paiement configuré par '
                      'votre église.',
                )
              else ...[
                const Text(
                  'Payez sur le moyen de votre église. La cotisation '
                  'apparaît ici une fois confirmée par la structure.',
                  style: TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < moyens.length; i++)
                  LignePlateEsc(
                    icone: 'wallet',
                    titre: moyens[i].fournisseurNom,
                    sousTitre: [
                      if ((moyens[i].libelle ?? '').isNotEmpty)
                        moyens[i].libelle!,
                      if ((moyens[i].apercu ?? '').isNotEmpty)
                        moyens[i].apercu!,
                    ].join(' · '),
                    separateur: i < moyens.length - 1,
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Ma cotisation')),
      body: FutureBuilder<List<Contribution>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: messageErreurSimple(snapshot.error!),
              onRetry: _refresh,
            );
          }
          final tous = snapshot.data ?? [];
          final requete = _recherche.text.trim().toLowerCase();
          final dons = tous.where((c) {
            if (_filtre != 'toutes' && c.status != _filtre) {
              return false;
            }
            if (requete.isEmpty) return true;
            return Contribution.labelForType(c.type)
                    .toLowerCase()
                    .contains(requete) ||
                '${c.amountFcfa}'.contains(requete) ||
                c.statusLabel.toLowerCase().contains(requete);
          }).toList();
          final confirme = tous
              .where((c) => c.status == 'confirme')
              .fold<int>(0, (s, c) => s + c.amountFcfa);
          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      if (tous.isNotEmpty)
                        BlocGrisEsc(
                          enfant: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total cotisé',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                              const SizedBox(height: 4),
                              NomUneLigne(
                                texte: formatMontant(confirme, state.devise),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                            ],
                          ),
                        ),
                      FutureBuilder<MaCotisation>(
                        future: _cotisationFuture,
                        builder: (context, cotisationSnapshot) {
                          if (cotisationSnapshot.hasError) {
                            return LignePlateEsc(
                              icone: 'wallet',
                              titre: 'Cotisation indisponible',
                              sousTitre: 'Toucher pour réessayer',
                              separateur: false,
                              onTap: _refresh,
                            );
                          }
                          final cotisation = cotisationSnapshot.data;
                          if (cotisation == null) {
                            return const SizedBox.shrink();
                          }
                          // Config absente ou inactive dans mon église :
                          // état vide court de la maquette, jamais un
                          // montant inventé ni une section disparue.
                          if (!_payable(cotisation)) {
                            return const LignePlateEsc(
                              icone: 'wallet',
                              titre: 'Cotisation non configurée',
                              separateur: false,
                            );
                          }
                          final reste = cotisation.resteFcfa ?? 0;
                          return Column(
                            children: [
                              LignePlateEsc(
                                icone: 'wallet',
                                titre:
                                    '${formatMontant(cotisation.montantFcfa!, state.devise)}'
                                    ' · ${cotisation.periodiciteLabel}'
                                    ' · ${cotisation.statutLabel}',
                                sousTitre:
                                    'Payé ${formatMontant(cotisation.payePeriodeFcfa, state.devise)}'
                                    ' · Reste ${formatMontant(reste, state.devise)}'
                                    '${cotisation.echeance == null ? '' : ' · Échéance ${cotisation.echeance}'}',
                                separateur: false,
                              ),
                            ],
                          );
                        },
                      ),
                      if (tous.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ChampRechercheEsc(
                          controller: _recherche,
                          aide: 'Rechercher',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final (valeur, libelle) in const [
                                ('toutes', 'Toutes'),
                                ('confirme', 'Confirmées'),
                                ('en_attente', 'En attente'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(libelle),
                                    selected: _filtre == valeur,
                                    selectedColor: PaletteEsc.bleu,
                                    backgroundColor: PaletteEsc.surface,
                                    side: BorderSide.none,
                                    showCheckmark: false,
                                    labelStyle: TextStyle(
                                      fontFamily: 'Inter',
                                      fontWeight: FontWeight.w700,
                                      color: _filtre == valeur
                                          ? PaletteEsc.blanc
                                          : PaletteEsc.texte,
                                    ),
                                    onSelected: (_) =>
                                        setState(() => _filtre = valeur),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const TitreSectionEsc(titre: 'Historique'),
                        if (dons.isEmpty)
                          const EtatVideEsc(message: 'Aucune cotisation.')
                        else
                          for (var i = 0; i < dons.length; i++)
                            LignePlateEsc(
                              icone: 'receipt',
                              titre:
                                  '${Contribution.labelForType(dons[i].type)}'
                                  ' — ${formatMontant(dons[i].amountFcfa, state.devise)}',
                              sousTitre:
                                  '${formatDate(dons[i].createdAt)} · '
                                  '${dons[i].statusLabel}',
                              separateur: i < dons.length - 1,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ReceiptScreen(
                                      contributionId: dons[i].id,
                                    ),
                                  ),
                                );
                              },
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              FutureBuilder<MaCotisation>(
                future: _cotisationFuture,
                builder: (context, cotisationSnapshot) {
                  if (!_payable(cotisationSnapshot.data)) {
                    return const SizedBox.shrink();
                  }
                  return SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: BoutonSmartFidele(
                        icone: 'wallet',
                        label: 'Payer',
                        onPressed: _payer,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
