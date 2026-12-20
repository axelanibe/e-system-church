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
import '../widgets/pack_espace_selection.dart';
import '../widgets/paiement_paypal_sheet.dart';
import '../models/abonnement.dart';
import '../models/enseignement_audio.dart';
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
  PackCatalogue? _packChoisi;
  int _dureePack = 1;
  bool _dureePackManuelle = false;
  int? _montantPackRepriseFcfa;
  Map<String, dynamic>? _demandeReprise;

  void _oublierReprise() {
    _demandeReprise = null;
    _montantPackRepriseFcfa = null;
  }

  @override
  void initState() {
    super.initState();
    _future =
        surMobileSansAchat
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

  List<PackCatalogue> _packs(Map<String, dynamic> data) {
    final packs = data['packs'];
    if (packs is! List) return const [];
    return packs
        .whereType<Map>()
        .map((pack) => PackCatalogue.fromJson(Map<String, dynamic>.from(pack)))
        .toList();
  }

  String _cad(Map<String, dynamic> offre) {
    final montant = (offre['montant_cad'] as num?)?.toDouble();
    if (montant == null) return 'CAD indisponible';
    return formatMontantDevise(montant, 'CAD');
  }

  /// Aperçu signé sans facture, puis feuille carte.
  /// La demande en attente naît seulement à la commande,
  /// quand la carte est soumise. Pack inclus même facture.
  /// Reprise pending, état restauré, même facture.
  Future<void> _payer({Map<String, dynamic>? demandeEnAttente}) async {
    if (_envoi) return;
    final reprise = demandeEnAttente ?? _demandeReprise;
    final dureeFigee = (reprise?['duree_annees'] as num?)?.toInt() ?? _duree;
    final planFige = reprise?['plan_code'] as String? ?? _planCode;
    final factureReprise = reprise?['id'] as String?;
    final packTailleFigee =
        (reprise?['pack_taille_go'] as num?)?.toInt() ?? _packChoisi?.tailleGo;
    final packDureeFigee =
        packTailleFigee == null
            ? null
            : (reprise?['pack_duree_annees'] as num?)?.toInt() ?? _dureePack;
    setState(() => _envoi = true);
    try {
      final api = context.read<AppState>().api;
      final Map<String, dynamic> lignes;
      final String? apercuToken;
      if (reprise != null) {
        lignes = reprise;
        apercuToken = null;
      } else {
        lignes = await api.apercuPaypalOffrir(
          dureeAnnees: dureeFigee,
          planCode: planFige,
          packTailleGo: packTailleFigee,
          packDureeAnnees: packDureeFigee,
        );
        apercuToken = lignes['apercu_token'] as String?;
      }
      final montantFcfa = (lignes['montant_fcfa'] as num?)?.toInt();
      final montantCad =
          ((lignes['montant_cad'] ?? lignes['montant_devise']) as num?)
              ?.toDouble();
      if (montantFcfa == null ||
          montantCad == null ||
          (reprise == null && apercuToken == null)) {
        throw StateError('Paiement indisponible pour le moment. Réessayez.');
      }
      final lignesRecap = _lignesRecapServeur(
        lignes,
        dureeAnnees: dureeFigee,
        packTailleGo: packTailleFigee,
        packDureeAnnees: packDureeFigee,
      );
      if (!mounted) return;
      final capture = await montrerPaiementPaypalSheet(
        context,
        totalLibelle:
            '${formatFcfa(montantFcfa)} · '
            '${formatMontantDevise(montantCad, 'CAD')}',
        monnaie: 'CAD',
        mentionBas: 'Reçu immédiat',
        lignesRecap: lignesRecap,
        creerCommande:
            ({required enregistrerCarte, carteId}) =>
                api.creerCommandePaypalOffrir(
                  dureeAnnees: dureeFigee,
                  planCode: planFige,
                  packTailleGo: packTailleFigee,
                  packDureeAnnees: packDureeFigee,
                  factureId: factureReprise,
                  apercuToken: apercuToken,
                  enregistrerCarte: enregistrerCarte,
                  carteId: carteId,
                ),
        capturerCommande: api.capturerCommandePaypalOffrir,
      );
      if (!mounted) return;
      if (capture == null) {
        setState(() => _future = api.getOffrirAbonnementMere());
        return;
      }
      final recu = capture['recu_donateur'];
      setState(() {
        _oublierReprise();
        _recu =
            recu is Map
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

  List<({String libelle, String valeur})> _lignesRecapServeur(
    Map<String, dynamic> lignes, {
    required int dureeAnnees,
    int? packTailleGo,
    int? packDureeAnnees,
  }) {
    if (packTailleGo == null) return const [];
    final montantPack = (lignes['montant_pack_fcfa'] as num?)?.toInt();
    final total = (lignes['montant_fcfa'] as num?)?.toInt() ?? 0;
    final montantAbonnement =
        (lignes['montant_abonnement_fcfa'] as num?)?.toInt() ??
        total - (montantPack ?? 0);
    return lignesRecapAbonnementPack(
      libelleAbonnement:
          'Abonnement, $dureeAnnees ${dureeAnnees == 1 ? 'an' : 'ans'}',
      montantAbonnementFcfa: montantAbonnement,
      pack: PackCatalogue(
        tailleGo: packTailleGo,
        prixMontant: lignes['pack_prix_annuel'] as num?,
        prixDevise: lignes['pack_devise'] as String?,
        pays: lignes['pack_pays'] as String?,
        etat: lignes['pack_prix_annuel'] == null ? 'a_configurer' : 'configure',
      ),
      dureePackAnnees: packDureeAnnees ?? dureeAnnees,
      montantPackFcfaExact: montantPack,
    );
  }

  /// Reprise pending. Restaure plan, durée, pack taille et
  /// durée, lignes et total, puis ouvre la carte.
  Future<void> _reprendreDemande(Map<String, dynamic> demande) async {
    final duree = (demande['duree_annees'] as num?)?.toInt() ?? 1;
    final packTaille = (demande['pack_taille_go'] as num?)?.toInt();
    setState(() {
      _planInitialise = true;
      _planCode = demande['plan_code'] as String? ?? _planCode;
      _duree = duree;
      _packChoisi =
          packTaille == null
              ? null
              : PackCatalogue(
                tailleGo: packTaille,
                prixMontant: demande['pack_prix_annuel'] as num?,
                prixDevise: demande['pack_devise'] as String?,
                pays: demande['pack_pays'] as String?,
                etat:
                    demande['pack_prix_annuel'] == null
                        ? 'a_configurer'
                        : 'configure',
              );
      _dureePack = (demande['pack_duree_annees'] as num?)?.toInt() ?? duree;
      _dureePackManuelle = packTaille != null;
      _montantPackRepriseFcfa = (demande['montant_pack_fcfa'] as num?)?.toInt();
      _demandeReprise = demande;
    });
    await _payer(demandeEnAttente: demande);
  }

  Future<void> _annulerDemande(Map<String, dynamic> demande) async {
    final factureId = demande['id'] as String?;
    if (factureId == null || _envoi) return;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Demande annulée.')));
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (surMobileSansAchat) {
      return Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar: const AppBarMaquette(title: Text('Abonnement')),
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              const PlanAbonnementSmart(afficherPrix: false),
              Text(
                surIosNatif
                    ? 'Forfait de base gratuit, 50 membres maximum. Votre accès continue sur cet appareil.'
                    : 'Statut disponible dans Abonnement.',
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
          final plans =
              (data['plans'] as List<dynamic>? ?? const [])
                  .whereType<Map>()
                  .map(
                    (e) =>
                        PlanAbonnement.fromJson(Map<String, dynamic>.from(e)),
                  )
                  .toList();
          if (!_planInitialise && plans.isNotEmpty) {
            _planInitialise = true;
            _planCode = data['plan_recommande'] as String? ?? 'base';
          }
          final offres =
              _offres(
                data,
              ).where((o) => (o['plan_code'] ?? 'base') == _planCode).toList();
          final historique = _historique(data);
          final packs = _packs(data);
          final cible =
              data['eglise_cible_nom'] ?? data['eglise_mere_nom'] ?? 'Église';
          var offreChoisie =
              offres.where((o) => o['duree_annees'] == _duree).firstOrNull;
          final reprise = _demandeReprise;
          if (offreChoisie == null &&
              reprise != null &&
              (reprise['plan_code'] ?? _planCode) == _planCode &&
              (reprise['duree_annees'] as num?)?.toInt() == _duree) {
            offreChoisie = {
              'plan_code': _planCode,
              'duree_annees': _duree,
              'montant_fcfa':
                  reprise['montant_abonnement_fcfa'] ??
                  ((reprise['montant_fcfa'] as num?)?.toInt() ?? 0) -
                      ((reprise['montant_pack_fcfa'] as num?)?.toInt() ?? 0),
              'montant_cad': reprise['montant_cad'],
            };
          }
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
                recommande:
                    plans
                        .where((p) => p.code == data['plan_recommande'])
                        .firstOrNull,
                usage:
                    data['usage'] is Map
                        ? UsageAbonnement.fromJson(
                          Map<String, dynamic>.from(data['usage'] as Map),
                        )
                        : null,
                plans: plans,
                planChoisi: _planCode,
                onChoisir:
                    (plan) => setState(() {
                      _planCode = plan;
                      _oublierReprise();
                    }),
              ),
              DureeSegmentee(
                duree: _duree,
                onChoisir:
                    (duree) => setState(() {
                      _duree = duree;
                      if (!_dureePackManuelle) _dureePack = duree;
                      _oublierReprise();
                    }),
              ),
              if (packs.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Packs d’espace',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 10),
                PackEspaceSelection(
                  catalogue: packs,
                  tailleChoisieGo: _packChoisi?.tailleGo,
                  dureePackAnnees: _dureePack,
                  onChoisir:
                      (pack) => setState(() {
                        _packChoisi = pack;
                        if (pack != null && !_dureePackManuelle) {
                          _dureePack = _duree;
                        }
                        _oublierReprise();
                      }),
                  onDureePack:
                      (duree) => setState(() {
                        _dureePack = duree;
                        _dureePackManuelle = true;
                        _oublierReprise();
                      }),
                ),
              ],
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
                            onPressed:
                                _envoi ? null : () => _annulerDemande(recu),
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
                            onPressed:
                                _envoi ? null : () => _reprendreDemande(recu),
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
    final pack = _packChoisi;
    if (pack != null) {
      return Container(
        key: const Key('resume-offre-offrir'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: PaletteEsc.bleuPale,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: PaletteEsc.bleu),
        ),
        child: LignesRecapPack(
          lignes: lignesRecapAbonnementPack(
            libelleAbonnement:
                'Abonnement, $duree ${duree == 1 ? 'an' : 'ans'}',
            montantAbonnementFcfa: montantFcfa,
            pack: pack,
            dureePackAnnees: _dureePack,
            montantPackFcfaExact: _montantPackRepriseFcfa,
          ),
        ),
      );
    }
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
          const Text(
            'Total',
            style: TextStyle(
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
    final lignes =
        <(String, String?)>[
          ('Numéro', _texte('numero')),
          ('Pour', _texte('eglise_cible_nom') ?? _texte('eglise_mere_nom')),
          ('Depuis', _texte('eglise_donatrice_nom')),
          ('Donateur', _texte('donateur_nom')),
          (
            'Durée',
            recu['duree_annees'] == null
                ? null
                : '${recu['duree_annees']} an(s)',
          ),
          (
            'Abonnement',
            recu['montant_abonnement_fcfa'] == null
                ? null
                : formatFcfa((recu['montant_abonnement_fcfa'] as num).toInt()),
          ),
          (
            'Pack',
            recu['pack_taille_go'] == null
                ? null
                : '${recu['pack_taille_go']} Go, '
                    '${recu['pack_duree_annees'] ?? 1} an(s)',
          ),
          (
            'Montant pack',
            recu['pack_taille_go'] == null || recu['montant_pack_fcfa'] == null
                ? null
                : formatFcfa((recu['montant_pack_fcfa'] as num).toInt()),
          ),
          (
            'Prix pack annuel',
            recu['pack_prix_annuel'] == null
                ? null
                : '${recu['pack_prix_annuel']} ${recu['pack_devise'] ?? ''}'
                    .trim(),
          ),
          ('Total FCFA', montantFcfa == null ? null : formatFcfa(montantFcfa)),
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
