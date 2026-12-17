import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import '../utils/devise_abonnement.dart';
import '../utils/format.dart';
import '../utils/plateforme.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/paiement_paypal_sheet.dart';
import '../models/abonnement.dart';
import '../widgets/plan_abonnement_smart.dart';

/// Offrir l'abonnement, même feuille carte maquette.
/// Fidèle mère, sa propre église. Fidèle ou admin tutelle,
/// la mère racine. Tarifs verrouillés au paiement.
/// aperçu avant Payer, reçu complet et historique donateur.
/// iOS absent, statut seulement.
class OffrirAbonnementScreen extends StatefulWidget {
  const OffrirAbonnementScreen({super.key});

  @override
  State<OffrirAbonnementScreen> createState() => _OffrirAbonnementScreenState();
}

class _OffrirAbonnementScreenState extends State<OffrirAbonnementScreen> {
  late Future<Map<String, dynamic>> _future;
  int _duree = 1;
  String _planCode = 'base';
  bool _planInitialise = false;
  bool _envoi = false;
  Map<String, dynamic>? _recu;

  @override
  void initState() {
    super.initState();
    _future = surIosNatif
        ? Future.value(<String, dynamic>{})
        : context.read<AppState>().api.getOffrirAbonnementMere();
  }

  void _recharger() {
    setState(() {
      _future = context.read<AppState>().api.getOffrirAbonnementMere();
    });
  }

  List<Map<String, dynamic>> _offres(Map<String, dynamic> data) {
    final offres = data['offres'];
    if (offres is! List) return const [];
    return offres
        .whereType<Map>()
        .map((offre) => Map<String, dynamic>.from(offre))
        .where(
          (offre) =>
              offre['duree_annees'] is num && offre['montant_fcfa'] is num,
        )
        .toList()
      ..sort(
        (a, b) =>
            (a['duree_annees'] as num).compareTo(b['duree_annees'] as num),
      );
  }

  List<Map<String, dynamic>> _historique(Map<String, dynamic> data) {
    final historique = data['historique'];
    if (historique is! List) return const [];
    return historique
        .whereType<Map>()
        .map((recu) => Map<String, dynamic>.from(recu))
        .toList();
  }

  String _cad(Map<String, dynamic> offre) {
    final montant = (offre['montant_cad'] as num?)?.toDouble();
    if (montant == null) return 'CAD indisponible';
    return formatMontantDevise(montant, 'CAD');
  }

  /// Aperçu signé sans facture, puis feuille carte.
  /// La demande en attente naît seulement à la commande,
  /// quand la carte est soumise. Reprise d'une demande en
  /// attente, même facture, aucune nouvelle demande.
  Future<void> _payer({Map<String, dynamic>? demandeEnAttente}) async {
    if (_envoi) return;
    final dureeFigee =
        (demandeEnAttente?['duree_annees'] as num?)?.toInt() ?? _duree;
    final planFige = demandeEnAttente?['plan_code'] as String? ?? _planCode;
    final factureReprise = demandeEnAttente?['id'] as String?;
    setState(() => _envoi = true);
    try {
      final api = context.read<AppState>().api;
      final int montantFcfa;
      final double montantCad;
      final String? apercuToken;
      if (demandeEnAttente != null) {
        montantFcfa = (demandeEnAttente['montant_fcfa'] as num).toInt();
        montantCad =
            ((demandeEnAttente['montant_cad'] ??
                        demandeEnAttente['montant_devise'])
                    as num)
                .toDouble();
        apercuToken = null;
      } else {
        final apercu = await api.apercuPaypalOffrir(
          dureeAnnees: dureeFigee,
          planCode: planFige,
        );
        final fcfa = (apercu['montant_fcfa'] as num?)?.toInt();
        final cad = (apercu['montant_cad'] as num?)?.toDouble();
        apercuToken = apercu['apercu_token'] as String?;
        if (fcfa == null || cad == null || apercuToken == null) {
          throw StateError('Paiement indisponible pour le moment. Réessayez.');
        }
        montantFcfa = fcfa;
        montantCad = cad;
      }
      if (!mounted) return;
      final capture = await montrerPaiementPaypalSheet(
        context,
        totalLibelle:
            '${formatFcfa(montantFcfa)} · '
            '${formatMontantDevise(montantCad, 'CAD')}',
        monnaie: 'CAD',
        mentionBas: 'Reçu immédiat',
        creerCommande: ({required enregistrerCarte, carteId}) =>
            api.creerCommandePaypalOffrir(
              dureeAnnees: dureeFigee,
              planCode: planFige,
              factureId: factureReprise,
              apercuToken: apercuToken,
              enregistrerCarte: enregistrerCarte,
              carteId: carteId,
            ),
        capturerCommande: api.capturerCommandePaypalOffrir,
      );
      if (!mounted) return;
      if (capture == null) {
        // Feuille fermée, historique relu. Toute demande en
        // attente reste annulable ou reprenable ci-dessous.
        setState(() => _future = api.getOffrirAbonnementMere());
        return;
      }
      final recu = capture['recu_donateur'];
      setState(() {
        _recu = recu is Map
            ? Map<String, dynamic>.from(recu)
            : Map<String, dynamic>.from(capture);
        _future = api.getOffrirAbonnementMere();
      });
    } catch (e) {
      if (mounted) showApiError(context, messageErreurPaiementPropre(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _annulerDemande(Map<String, dynamic> demande) async {
    final factureId = demande['id'] as String?;
    if (factureId == null || _envoi) return;
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler la demande ?'),
        content: const Text(
          'Aucun paiement ne sera prélevé pour cette demande.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Garder'),
          ),
          FilledButton(
            key: const Key('confirmer-annuler-demande'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Annuler la demande'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _envoi = true);
    try {
      final api = context.read<AppState>().api;
      await api.annulerDemandePaypalOffrir(factureId);
      if (!mounted) return;
      setState(() => _future = api.getOffrirAbonnementMere());
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Demande annulée.')));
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
        body: Padding(
          padding: EdgeInsets.all(14),
          child: Column(
            children: [
              PlanAbonnementSmart(afficherPrix: false),
              Text(
                'Forfait de base gratuit, 50 membres maximum. Votre accès continue sur cet appareil.',
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Offrir l’abonnement')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              _recu == null) {
            return const AppLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return AppError(
              message: 'Offre indisponible pour le moment.',
              onRetry: _recharger,
            );
          }
          final data = snapshot.data!;
          final plans = (data['plans'] as List<dynamic>? ?? const [])
              .whereType<Map>()
              .map((e) => PlanAbonnement.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (!_planInitialise && plans.isNotEmpty) {
            _planInitialise = true;
            _planCode = data['plan_recommande'] as String? ?? 'base';
          }
          final offres = _offres(data)
              .where((o) => (o['plan_code'] ?? 'base') == _planCode)
              .toList();
          final historique = _historique(data);
          final cible =
              data['eglise_cible_nom'] ?? data['eglise_mere_nom'] ?? 'Église';
          final offreChoisie = offres
              .where((o) => o['duree_annees'] == _duree)
              .firstOrNull;
          final cadDisponible = offreChoisie?['montant_cad'] is num;
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
            children: [
              Text(
                'Pour $cible',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                data['est_annexe'] == true
                    ? 'Église mère racine'
                    : 'Votre église',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              const SizedBox(height: 16),
              PlanAbonnementSmart(
                titrePlan: 'Forfait choisi',
                actuel: plans.where((p) => p.code == _planCode).firstOrNull,
                recommande: plans
                    .where((p) => p.code == data['plan_recommande'])
                    .firstOrNull,
                usage: data['usage'] is Map
                    ? UsageAbonnement.fromJson(
                        Map<String, dynamic>.from(data['usage'] as Map),
                      )
                    : null,
                plans: plans,
                planChoisi: _planCode,
                onChoisir: (plan) => setState(() => _planCode = plan),
              ),
              DureeSegmentee(
                duree: _duree,
                onChoisir: (duree) => setState(() => _duree = duree),
              ),
              const SizedBox(height: 10),
              if (offreChoisie == null)
                const Text('Prix serveur indisponible, aucun prix inventé.')
              else
                _resumeOffre(offreChoisie),
              const SizedBox(height: 4),
              const Text(
                'Tarifs verrouillés au paiement.',
                style: TextStyle(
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
                  onPressed: _envoi || !cadDisponible ? null : _payer,
                )
              else
                _RecuOffrir(recu: _recu!, titre: 'Reçu donateur'),
              if (historique.isNotEmpty) ...[
                const SizedBox(height: 22),
                const Text(
                  'Historique',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 10),
                for (final recu in historique) ...[
                  _RecuOffrir(recu: recu, titre: '${recu['numero'] ?? 'Reçu'}'),
                  if (recu['statut'] == 'en_attente') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: Key('annuler-demande-${recu['id']}'),
                            onPressed: _envoi
                                ? null
                                : () => _annulerDemande(recu),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(44, 48),
                              foregroundColor: PaletteEsc.rouge,
                              side: const BorderSide(color: PaletteEsc.rouge),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Annuler la demande'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            key: Key('reprendre-demande-${recu['id']}'),
                            onPressed: _envoi
                                ? null
                                : () => _payer(demandeEnAttente: recu),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(44, 48),
                              backgroundColor: PaletteEsc.bleu,
                              foregroundColor: PaletteEsc.blanc,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Payer'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _resumeOffre(Map<String, dynamic> offre) {
    final duree = (offre['duree_annees'] as num).toInt();
    final montantFcfa = (offre['montant_fcfa'] as num).toInt();
    return Container(
      key: const Key('resume-offre-offrir'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PaletteEsc.bleu),
      ),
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
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${formatFcfa(montantFcfa)} · ${_cad(offre)}',
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
                Text(
                  'environ ${formatFcfa((montantFcfa / (duree * 12)).round())}/mois',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reçu complet, même carte pour capture et historique.
class _RecuOffrir extends StatelessWidget {
  final Map<String, dynamic> recu;
  final String titre;
  const _RecuOffrir({required this.recu, required this.titre});

  String? _texte(String cle) {
    final valeur = recu[cle];
    if (valeur == null || '$valeur'.trim().isEmpty) return null;
    return '$valeur'.trim();
  }

  String? _date(String cle) {
    final valeur = _texte(cle);
    if (valeur == null) return null;
    final date = DateTime.tryParse(valeur);
    return date == null ? valeur : formatDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final montantFcfa = (recu['montant_fcfa'] as num?)?.toInt();
    final montantCad =
        (recu['montant_cad'] as num?)?.toDouble() ??
        (recu['devise'] == 'CAD'
            ? (recu['montant_devise'] as num?)?.toDouble()
            : null);
    final statutBrut = _texte('statut');
    final statut = switch (statutBrut) {
      'payee' || 'paye' || 'active' => 'payé, activation immédiate',
      'en_attente' => 'en attente de paiement vérifié',
      'annulee' => 'annulée, aucun paiement',
      _ => statutBrut,
    };
    final lignes = <(String, String?)>[
      ('Numéro', _texte('numero')),
      ('Pour', _texte('eglise_cible_nom') ?? _texte('eglise_mere_nom')),
      ('Depuis', _texte('eglise_donatrice_nom')),
      ('Donateur', _texte('donateur_nom')),
      (
        'Durée',
        recu['duree_annees'] == null ? null : '${recu['duree_annees']} an(s)',
      ),
      ('Montant FCFA', montantFcfa == null ? null : formatFcfa(montantFcfa)),
      (
        'Montant CAD',
        montantCad == null ? null : formatMontantDevise(montantCad, 'CAD'),
      ),
      ('Taux', _texte('taux_change')),
      ('Date du taux', _date('taux_date')),
      ('Source du taux', _texte('taux_source')),
      ('Moyen', _texte('moyen_paiement')),
      ('Statut', statut),
      ('Créé le', _date('created_at')),
      ('Payé le', _date('payee_at')),
      ('Expiration', _date('date_expiration_apres')),
    ].where((ligne) => ligne.$2 != null).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 8),
          for (final ligne in lignes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      ligne.$1,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      ligne.$2!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
