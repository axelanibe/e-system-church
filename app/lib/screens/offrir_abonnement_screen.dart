import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/abonnement.dart';
import '../services/taux_change.dart';
import '../state/app_state.dart';
import '../utils/devise_abonnement.dart';
import '../utils/format.dart';
import '../widgets/cartes_paiement_section.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Fidèle annexe offre l'abonnement à son église mère.
/// Choix durée pack 1, 3 ou 10 ans. Prix devise pays verrouillée.
/// Reçu donateur en attente à la création. Activation et
/// prolongation seulement après paiement vérifié. Aucun faux
/// succès. PayPal Côte d'Ivoire en envoi seulement, limite dite.
class OffrirAbonnementScreen extends StatefulWidget {
  const OffrirAbonnementScreen({super.key});

  @override
  State<OffrirAbonnementScreen> createState() =>
      _OffrirAbonnementScreenState();
}

class _OffrirAbonnementScreenState extends State<OffrirAbonnementScreen> {
  late Future<Map<String, dynamic>> _future;
  int _duree = 1;
  TauxChange? _tauxFige;
  bool _envoi = false;
  Map<String, dynamic>? _recu;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getOffrirAbonnementMere().then((
      data,
    ) {
      final devise = deviseVerrouillee(
        paysIso: data['pays'] as String?,
        deviseStockee: data['devise'] as String?,
      );
      if (estFcfa(devise)) {
      } else {
        TauxChangeService()
            .tauxDuJour(
              codeBase: codeIsoDevise(
                'FCFA',
                paysIso: data['pays'] as String?,
              ),
              codeCible: codeIsoDevise(
                devise,
                paysIso: data['pays'] as String?,
              ),
            )
            .then((taux) {
              if (mounted) {
                setState(() {
                  _tauxFige = taux;
                          });
              }
            });
      }
      return data;
    });
  }

  String _prix(int montantFcfa, String devise) {
    final taux = _tauxFige;
    if (estFcfa(devise) || taux == null) return formatFcfa(montantFcfa);
    return formatMontantDevise(convertirFcfa(montantFcfa, taux.taux), devise);
  }

  Future<void> _creerRecu(String devise) async {
    final montantFcfa = tarifsAbonnement[_duree]!;
    if (!estFcfa(devise) && _tauxFige == null) {
      showApiError(
        context,
        'Taux du jour indisponible, aucun taux inventé.',
      );
      return;
    }
    setState(() => _envoi = true);
    try {
      final resultat = await context
          .read<AppState>()
          .api
          .offrirAbonnementMere(
            dureeAnnees: _duree,
            montantDevise: estFcfa(devise)
                ? null
                : convertirFcfa(montantFcfa, _tauxFige!.taux),
            tauxChange: estFcfa(devise) ? null : _tauxFige!.taux,
            tauxDate: estFcfa(devise) ? null : _tauxFige!.dateTaux,
            tauxSource: estFcfa(devise) ? null : _tauxFige!.source,
          );
      if (!mounted) return;
      setState(() {
        _recu = Map<String, dynamic>.from(
          resultat['recu_donateur'] as Map,
        );
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Offrir l’abonnement')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return const Center(
              child: Text('Offre indisponible pour le moment.'),
            );
          }
          final data = snapshot.data!;
          final devise = deviseVerrouillee(
            paysIso: data['pays'] as String?,
            deviseStockee: data['devise'] as String?,
          );
          if (data['est_annexe'] != true) {
            return const Center(
              child: Text('Votre église est déjà l’église mère.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
            children: [
              Text(
                'Pour ${data['eglise_mere_nom']}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 16),
              for (final duree in const [1, 3, 10])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: duree == _duree
                        ? PaletteEsc.bleuPale
                        : PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: duree == _duree
                            ? PaletteEsc.bleu
                            : PaletteEsc.ligne,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _duree = duree),
                      child: SizedBox(
                        height: 64,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                duree == 1 ? '1 an' : '$duree ans',
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    _prix(tarifsAbonnement[duree]!, devise),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: PaletteEsc.bleu,
                                    ),
                                  ),
                                  Text(
                                    '${formatFcfa((tarifsAbonnement[duree]! / (duree * 12)).round())}/mois',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      color: PaletteEsc.texteSecondaire,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Text(
                'Monnaie, $devise',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              const SizedBox(height: 16),
              if (_recu == null)
                FilledButton(
                  onPressed: _envoi ? null : () => _creerRecu(devise),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _envoi ? 'Paiement…' : 'Payer',
                    style: const TextStyle(fontSize: 16),
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleuPale,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Reçu donateur',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('Numéro : ${_recu!['numero']}'),
                      Text(
                        'Montant : ${ligneFactureDevise(_recu!) ?? formatFcfa((_recu!['montant_fcfa'] as num).toInt())}',
                      ),
                      Text('Durée : ${_recu!['duree_annees']} an(s)'),
                      const Text(
                        'Statut : en attente de paiement vérifié.',
                      ),
                      const Text(
                        'En attente de paiement.',
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              const CartesPaiementSection(),
              const SizedBox(height: 12),
              const Text(
                'PayPal, envoi seulement.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
