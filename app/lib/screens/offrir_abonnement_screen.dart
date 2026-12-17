import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/abonnement.dart';
import '../services/taux_change.dart';
import '../state/app_state.dart';
import '../utils/devise_abonnement.dart';
import '../utils/format.dart';
import '../utils/plateforme.dart';
import '../widgets/paiement_paypal_sheet.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Fidèle annexe offre l'abonnement à son église mère.
/// Choix durée pack 1, 3 ou 10 ans. Prix devise pays verrouillée.
/// Reçu donateur en attente à la création. Activation et
/// prolongation seulement après paiement vérifié. Aucun faux
/// succès. Même feuille Paiement, carte enregistrée ou
/// Autre carte hébergée, reçu immédiat après capture.
class OffrirAbonnementScreen extends StatefulWidget {
  const OffrirAbonnementScreen({super.key});

  @override
  State<OffrirAbonnementScreen> createState() => _OffrirAbonnementScreenState();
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
              codeBase: codeIsoDevise('FCFA', paysIso: data['pays'] as String?),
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

  /// Total, durée et taux figés avant la feuille Paiement.
  /// Reçu seulement après capture vérifiée serveur.
  Future<void> _payer(String devise) async {
    final dureeFigee = _duree;
    final montantFcfa = tarifsAbonnement[dureeFigee]!;
    final tauxFige = _tauxFige;
    if (!estFcfa(devise) && tauxFige == null) {
      showApiError(context, 'Taux du jour indisponible, aucun taux inventé.');
      return;
    }
    final totalLibelle = _prix(montantFcfa, devise);
    setState(() => _envoi = true);
    try {
      final api = context.read<AppState>().api;
      final capture = await montrerPaiementPaypalSheet(
        context,
        totalLibelle: totalLibelle,
        monnaie: devise,
        mentionBas: 'Reçu immédiat',
        creerCommande:
            ({required enregistrerCarte, carteId}) =>
                api.creerCommandePaypalOffrir(
                  dureeAnnees: dureeFigee,
                  montantDevise:
                      estFcfa(devise)
                          ? null
                          : convertirFcfa(montantFcfa, tauxFige!.taux),
                  tauxChange: estFcfa(devise) ? null : tauxFige!.taux,
                  tauxDate: estFcfa(devise) ? null : tauxFige!.dateTaux,
                  tauxSource: estFcfa(devise) ? null : tauxFige!.source,
                  enregistrerCarte: enregistrerCarte,
                  carteId: carteId,
                ),
        capturerCommande: api.capturerCommandePaypalOffrir,
      );
      if (!mounted || capture == null) return;
      final recu = capture['recu_donateur'];
      setState(() {
        _recu =
            recu is Map
                ? Map<String, dynamic>.from(recu)
                : Map<String, dynamic>.from(capture);
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (surIosNatif) {
      return const Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar: AppBarMaquette(title: Text('Abonnement')),
        body: Center(child: Text('Statut seulement sur cet appareil.')),
      );
    }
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
                    color:
                        duree == _duree
                            ? PaletteEsc.bleuPale
                            : PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color:
                            duree == _duree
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
                BoutonSmartFidele(
                  icone: 'wallet',
                  label: 'Payer',
                  chargement: _envoi,
                  onPressed: _envoi ? null : () => _payer(devise),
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
                      Text(
                        _recu!['statut'] == 'paye' ||
                                _recu!['statut'] == 'active'
                            ? 'Statut : payé, activation immédiate.'
                            : 'Statut : en vérification.',
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
