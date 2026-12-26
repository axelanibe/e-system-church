import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/devise_verrouillee_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/abonnement.dart';
import '../models/enseignement_audio.dart';
import '../services/api_service.dart';
import '../services/taux_change.dart';
import '../state/app_state.dart';
import '../utils/devise_abonnement.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../utils/plateforme.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/pack_espace_selection.dart';
import '../widgets/paiement_paypal_sheet.dart';
import '../widgets/plan_abonnement_smart.dart';

/// Mon abonnement, maquette exacte. Hero bleu profond, anneau des
/// jours, avantages en carte blanche, offres en lignes basses,
/// code promo discret, total figé au dessus du bouton, support
/// Nous joindre visible, annulation en ligne de liste.
/// Segments Plan et Factures côte à côte. Factures, erreur avec
/// Réessayer, détail au toucher, une icône Imprimer en en-tête.
/// Annexe couverte, aucun prix, aucun jour de la mère, Offrir.
class AbonnementScreen extends StatefulWidget {
  final bool vueAnnexe;
  final int segmentInitial;
  const AbonnementScreen({
    super.key,
    this.vueAnnexe = false,
    this.segmentInitial = 0,
  });
  @override
  State<AbonnementScreen> createState() => _AbonnementScreenState();
}

class _AbonnementScreenState extends State<AbonnementScreen> {
  late Future<Abonnement> _future;
  late Future<List<Map<String, dynamic>>> _facturesFuture;
  late int _segment = widget.segmentInitial.clamp(0, 1);
  int _dureeAnnees = 1;
  String _planCode = 'base';
  bool _planInitialise = false;
  Abonnement? _dernierAbonnement;
  final TextEditingController _codePromo = TextEditingController();
  ValidationCodePromo? _promoValidee;
  String? _promoErreur;
  bool _envoiPromo = false;
  String _devise = 'FCFA';
  TauxChange? _tauxFige;
  bool _tauxCharge = false;
  PackCatalogue? _packChoisi;
  int _dureePackAnnees = 1;
  bool _dureePackManuelle = false;
  int? _montantPackRepriseFcfa;
  Map<String, dynamic>? _demandeReprise;
  int _rafraichissementStockage = 0;

  /// Mobile natif sans achat, iOS et Android, statut seulement.
  bool get _sansAchat => surMobileSansAchat;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _future = api.getMonAbonnement();
    _facturesFuture = api.getFacturesAbonnement();
    _facturesFuture.ignore();
    final church = context.read<AppState>().church;
    _devise = deviseVerrouillee(
      paysIso: church?.paysIso,
      deviseStockee: church?.devise,
    );
    if (estFcfa(_devise)) {
      _tauxCharge = true;
    } else {
      TauxChangeService()
          .tauxDuJour(
            codeBase: codeIsoDevise('FCFA', paysIso: church?.paysIso),
            codeCible: codeIsoDevise(_devise, paysIso: church?.paysIso),
          )
          .then((taux) {
            if (mounted) {
              setState(() {
                _tauxFige = taux;
                _tauxCharge = true;
              });
            }
          });
    }
  }

  @override
  void dispose() {
    _codePromo.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getMonAbonnement();
    _promoValidee = null;
    _promoErreur = null;
  });

  void _refreshFactures() {
    setState(() {
      _facturesFuture = context.read<AppState>().api.getFacturesAbonnement();
    });
    _facturesFuture.ignore();
  }

  /// Abonnement seul, promo appliquée ici seulement.
  int get _montantAbonnementAffiche =>
      _promoValidee?.totalApres ??
      _dernierAbonnement?.plans
          .where((p) => p.code == _planCode)
          .firstOrNull
          ?.prixDuree(_dureeAnnees) ??
      tarifsAbonnement[_dureeAnnees]!;

  /// Pack exact en FCFA, reprise facture ou catalogue FCFA.
  /// Null si autre devise, total exact à l'aperçu serveur.
  int? get _montantPackAfficheFcfa {
    final pack = _packChoisi;
    if (pack == null) return 0;
    return _montantPackRepriseFcfa ?? pack.montantFcfaDuree(_dureePackAnnees);
  }

  int get _totalAffiche =>
      _montantAbonnementAffiche + (_montantPackAfficheFcfa ?? 0);

  void _oublierReprise() {
    _demandeReprise = null;
    _montantPackRepriseFcfa = null;
  }

  Future<void> _appliquerCodePromo() async {
    final code = _codePromo.text.trim();
    if (code.isEmpty) {
      setState(() => _promoErreur = 'Entrez votre code promo.');
      return;
    }
    setState(() {
      _envoiPromo = true;
      _promoErreur = null;
    });
    try {
      final resultat = await context.read<AppState>().api.validerCodePromo(
        code: code,
        dureeAnnees: _dureeAnnees,
        planCode: _planCode,
      );
      if (!mounted) return;
      setState(() {
        _promoValidee = resultat;
        _oublierReprise();
      });
    } on ApiException catch (e) {
      // Raison exacte du serveur, période, plan, église, plafond.
      if (mounted) setState(() => _promoErreur = e.message);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoiPromo = false);
    }
  }

  bool _paiementEnCours = false;

  /// Paiement carte PayPal, site seulement.
  /// Aperçu serveur d'abord, feuille carte ensuite, demande
  /// créée seulement à la commande quand la carte part.
  /// Pack inclus dans la même facture, aucun paiement séparé.
  /// Reprise pending, même facture, état restauré avant.
  Future<void> _renouveler({Map<String, dynamic>? demande}) async {
    if (_sansAchat || _paiementEnCours) return;
    final reprise = demande ?? _demandeReprise;
    final dureeFigee =
        (reprise?['duree_annees'] as num?)?.toInt() ?? _dureeAnnees;
    final planFige = reprise?['plan_code'] as String? ?? _planCode;
    final codePromoFige =
        reprise?['code_promo'] as String? ?? _promoValidee?.code;
    final packTailleFigee =
        (reprise?['pack_taille_go'] as num?)?.toInt() ?? _packChoisi?.tailleGo;
    final packDureeFigee =
        packTailleFigee == null
            ? null
            : (reprise?['pack_duree_annees'] as num?)?.toInt() ??
                _dureePackAnnees;
    setState(() => _paiementEnCours = true);
    try {
      final api = context.read<AppState>().api;
      final Map<String, dynamic> lignes;
      final String? apercuToken;
      if (reprise != null) {
        lignes = reprise;
        apercuToken = null;
      } else {
        lignes = await api.apercuPaypalAbonnement(
          dureeAnnees: dureeFigee,
          planCode: planFige,
          codePromo: codePromoFige,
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
        totalLibelle: formatFcfa(montantFcfa),
        totalSecondaireLibelle: formatMontantDevise(montantCad, 'CAD'),
        monnaie: 'CAD',
        mentionBas: 'Activation immédiate',
        lignesRecap: lignesRecap,
        creerCommande:
            ({required enregistrerCarte, carteId}) =>
                api.creerCommandePaypalAbonnement(
                  dureeAnnees: dureeFigee,
                  planCode: planFige,
                  codePromo: codePromoFige,
                  packTailleGo: packTailleFigee,
                  packDureeAnnees: packDureeFigee,
                  factureId: reprise?['id'] as String?,
                  apercuToken: apercuToken,
                  enregistrerCarte: enregistrerCarte,
                  carteId: carteId,
                ),
        capturerCommande: api.capturerCommandePaypalAbonnement,
      );
      if (!mounted) return;
      if (capture == null) {
        _refreshFactures();
        return;
      }
      final statut = capture['statut'] as String?;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            statut == 'active' || statut == 'deja_active'
                ? 'Abonnement activé.'
                : 'Paiement en vérification.',
          ),
        ),
      );
      setState(() {
        _oublierReprise();
        _rafraichissementStockage += 1;
      });
      _refresh();
      _refreshFactures();
    } catch (e) {
      if (mounted) {
        showApiError(context, messageErreurPaiementPropre(e));
      }
    } finally {
      if (mounted) setState(() => _paiementEnCours = false);
    }
  }

  /// Lignes exactes serveur, abonnement, pack, total.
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
    final pack = PackCatalogue(
      tailleGo: packTailleGo,
      prixMontant: lignes['pack_prix_annuel'] as num?,
      prixDevise: lignes['pack_devise'] as String?,
      pays: lignes['pack_pays'] as String?,
      etat: lignes['pack_prix_annuel'] == null ? 'a_configurer' : 'configure',
    );
    return lignesRecapAbonnementPack(
      libelleAbonnement:
          'Abonnement, $dureeAnnees ${dureeAnnees == 1 ? 'an' : 'ans'}',
      montantAbonnementFcfa: montantAbonnement,
      pack: pack,
      dureePackAnnees: packDureeAnnees ?? dureeAnnees,
      montantPackFcfaExact: montantPack,
    );
  }

  /// Reprise demande en attente. Restaure plan, durée, promo
  /// si présente, pack taille et durée, lignes et total,
  /// puis ouvre la carte sur la même facture.
  Future<void> _reprendreDemande(Map<String, dynamic> facture) async {
    final duree = (facture['duree_annees'] as num?)?.toInt() ?? 1;
    final packTaille = (facture['pack_taille_go'] as num?)?.toInt();
    final codePromo = facture['code_promo'] as String?;
    setState(() {
      _segment = 0;
      _planInitialise = true;
      _planCode = facture['plan_code'] as String? ?? _planCode;
      _dureeAnnees = duree;
      _packChoisi =
          packTaille == null
              ? null
              : PackCatalogue(
                tailleGo: packTaille,
                prixMontant: facture['pack_prix_annuel'] as num?,
                prixDevise: facture['pack_devise'] as String?,
                pays: facture['pack_pays'] as String?,
                etat:
                    facture['pack_prix_annuel'] == null
                        ? 'a_configurer'
                        : 'configure',
              );
      _dureePackAnnees =
          (facture['pack_duree_annees'] as num?)?.toInt() ?? duree;
      _dureePackManuelle = packTaille != null;
      _montantPackRepriseFcfa = (facture['montant_pack_fcfa'] as num?)?.toInt();
      _demandeReprise = facture;
      _promoErreur = null;
      if (codePromo != null && codePromo.isNotEmpty) {
        final montantPack =
            (facture['montant_pack_fcfa'] as num?)?.toInt() ?? 0;
        final totalApres =
            (facture['montant_abonnement_fcfa'] as num?)?.toInt() ??
            ((facture['montant_fcfa'] as num?)?.toInt() ?? 0) - montantPack;
        _codePromo.text = codePromo;
        _promoValidee = ValidationCodePromo(
          valide: true,
          code: codePromo,
          typeReduction: '',
          valeur: 0,
          totalAvant:
              (facture['montant_abonnement_avant_promo_fcfa'] as num?)
                  ?.toInt() ??
              totalApres,
          totalApres: totalApres,
        );
      } else {
        _codePromo.clear();
        _promoValidee = null;
      }
    });
    await _renouveler(demande: facture);
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          title: const Text('Abonnement'),
          actions: [
            if (!_sansAchat && _segment == 1)
              BoutonImprimer(
                onPressed: () => _feuilleImprimerFactures(context),
              ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_sansAchat)
              Container(
                color: PaletteEsc.surface,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: SegmentsMaquette(
                      libelles: const ['Plan', 'Factures'],
                      index: _segment,
                      onChanged: (i) => setState(() => _segment = i),
                    ),
                  ),
                ),
              ),
            Expanded(
              child:
                  !_sansAchat && _segment == 1
                      ? _FacturesAbonnement(
                        key: ValueKey(_facturesFuture),
                        future: _facturesFuture,
                        onRetry: _refreshFactures,
                        onReprendre: _reprendreDemande,
                      )
                      : FutureBuilder<Abonnement>(
                        future: _future,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const AppLoading();
                          }
                          if (snapshot.hasError || !snapshot.hasData) {
                            return AppError(
                              message: 'Impossible de charger l’abonnement.',
                              onRetry: _refresh,
                            );
                          }
                          final abonnement = snapshot.data!;
                          _dernierAbonnement = abonnement;
                          if (!_planInitialise && abonnement.plans.isNotEmpty) {
                            _planInitialise = true;
                            _planCode = !abonnement.facturationActive
                                ? (abonnement.planRecommande ??
                                    abonnement.plans.first.code)
                                : abonnement.planCode == 'gratuit'
                                ? (abonnement.planRecommande == 'gratuit'
                                    ? 'mission'
                                    : abonnement.planRecommande ?? 'mission')
                                : abonnement.planCode;
                          }
                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(14, 2, 14, 104),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 560,
                                ),
                                child:
                                    surIosNatif
                                        ? _VueIosStatut(abonnement: abonnement)
                                        : _sansAchat
                                        ? _VueAndroidStatut(
                                          abonnement: abonnement,
                                        )
                                        : _VueMere(
                                          abonnement: abonnement,
                                          dureeAnnees: _dureeAnnees,
                                          planCode: _planCode,
                                          onPlan:
                                              (plan) => setState(() {
                                                _planCode = plan;
                                                _promoValidee = null;
                                                _promoErreur = null;
                                                _oublierReprise();
                                              }),
                                          totalAffiche: _totalAffiche,
                                          montantAbonnementAffiche:
                                              _montantAbonnementAffiche,
                                          packChoisi: _packChoisi,
                                          dureePackAnnees: _dureePackAnnees,
                                          montantPackRepriseFcfa:
                                              _montantPackRepriseFcfa,
                                          onPack:
                                              (pack) => setState(() {
                                                _packChoisi = pack;
                                                if (pack != null &&
                                                    !_dureePackManuelle) {
                                                  _dureePackAnnees =
                                                      _dureeAnnees;
                                                }
                                                _oublierReprise();
                                              }),
                                          onDureePack:
                                              (duree) => setState(() {
                                                _dureePackAnnees = duree;
                                                _dureePackManuelle = true;
                                                _oublierReprise();
                                              }),
                                          promoValidee: _promoValidee,
                                          promoErreur: _promoErreur,
                                          codePromo: _codePromo,
                                          envoiPromo: _envoiPromo,
                                          onDuree:
                                              (duree) => setState(() {
                                                _dureeAnnees = duree;
                                                if (!_dureePackManuelle) {
                                                  _dureePackAnnees = duree;
                                                }
                                                _promoValidee = null;
                                                _promoErreur = null;
                                                _oublierReprise();
                                              }),
                                          onAppliquer: _appliquerCodePromo,
                                          onRetirerPromo:
                                              () => setState(() {
                                                _promoValidee = null;
                                                _promoErreur = null;
                                                _codePromo.clear();
                                                _oublierReprise();
                                              }),
                                          onRenouveler: _renouveler,
                                          rafraichissementStockage:
                                              _rafraichissementStockage,
                                          estMere:
                                              context.read<AppState>().church !=
                                              null,
                                          devise: _devise,
                                          tauxFige: _tauxFige,
                                          tauxCharge: _tauxCharge,
                                        ),
                              ),
                            ),
                          );
                        },
                      ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _feuilleImprimerFactures(BuildContext context) async {
    List<Map<String, dynamic>> factures = const [];
    try {
      factures = await _facturesFuture;
    } catch (_) {
      if (context.mounted) {
        showApiError(context, 'Factures non lisibles pour le moment.');
      }
      return;
    }
    if (!context.mounted) return;
    final paysIso = context.read<AppState>().church?.paysIso;
    final lignes = <String>[
      'Factures',
      for (final facture in factures)
        '${facture['numero'] ?? 'Facture'}, ${_infosFacture(facture, paysIso).montant}, ${_infosFacture(facture, paysIso).statut}, ${_infosFacture(facture, paysIso).detail}',
    ];
    await SharePlus.instance.share(
      ShareParams(text: lignes.join('\n'), subject: 'Factures'),
    );
  }
}

class _FacturesAbonnement extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> future;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onReprendre;
  const _FacturesAbonnement({
    super.key,
    required this.future,
    required this.onRetry,
    required this.onReprendre,
  });

  @override
  State<_FacturesAbonnement> createState() => _FacturesAbonnementState();
}

class _FacturesAbonnementState extends State<_FacturesAbonnement> {
  bool _annulationEnCours = false;

  Future<void> _annulerDemande(Map<String, dynamic> facture) async {
    final factureId = facture['id'] as String?;
    if (factureId == null || _annulationEnCours) return;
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
    setState(() => _annulationEnCours = true);
    try {
      await context.read<AppState>().api.annulerDemandePaypalAbonnement(
        factureId,
      );
      if (!mounted) return;
      widget.onRetry();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Demande annulée.')));
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _annulationEnCours = false);
    }
  }

  final _rechercheController = TextEditingController();
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  Widget _puce(String valeur, String libelle, int nombre) {
    final choisi = _filtre == valeur;
    return Material(
      color: choisi ? PaletteEsc.bleu : PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _filtre = valeur),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            '$libelle · $nombre',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: choisi ? PaletteEsc.blanc : PaletteEsc.texteSecondaire,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: widget.future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snap.hasError) {
          return AppError(
            message: 'Impossible de charger les factures.',
            onRetry: widget.onRetry,
          );
        }
        final toutes = snap.data ?? const [];
        if (toutes.isEmpty) {
          return const EtatVideMaquette(message: 'Aucune facture');
        }
        final paysIso = context.read<AppState>().church?.paysIso;
        bool estPayee(Map<String, dynamic> f) =>
            _infosFacture(f, paysIso).statut == 'Payée';
        final payees = toutes.where(estPayee).length;
        final requete = normaliserSansAccentsMaquette(_requete.trim());
        final affichees =
            toutes.where((f) {
                if (_filtre == 'payees' && !estPayee(f)) return false;
                if (_filtre == 'en_attente' && estPayee(f)) return false;
                if (requete.isEmpty) return true;
                final infos = _infosFacture(f, paysIso);
                return normaliserSansAccentsMaquette(
                  '${f['numero'] ?? ''} ${infos.montant} ${infos.statut} ${infos.detail}',
                ).contains(requete);
              }).toList()
              ..sort((a, b) {
                final da = DateTime.tryParse(
                  '${a['created_at'] ?? a['date'] ?? ''}',
                );
                final db = DateTime.tryParse(
                  '${b['created_at'] ?? b['date'] ?? ''}',
                );
                if (da != null && db != null) return db.compareTo(da);
                if (da != null) return -1;
                if (db != null) return 1;
                return '${b['numero'] ?? ''}'.compareTo('${a['numero'] ?? ''}');
              });
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 104),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RechercheMaquette(
                      controller: _rechercheController,
                      libelleAccessible: 'Rechercher une facture',
                      onChanged: (v) => setState(() => _requete = v),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _puce('toutes', 'Toutes', toutes.length),
                        _puce('payees', 'Payées', payees),
                        _puce(
                          'en_attente',
                          'En attente',
                          toutes.length - payees,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (affichees.isEmpty)
                      const EtatVideMaquette(message: 'Rien ici')
                    else
                      ListeMaquette(
                        enfants: [
                          for (var i = 0; i < affichees.length; i++)
                            _ligneFacture(
                              context,
                              affichees[i],
                              paysIso,
                              separateur: i < affichees.length - 1,
                              onAnnuler:
                                  affichees[i]['statut'] == 'en_attente' &&
                                          affichees[i]['id'] != null &&
                                          affichees[i]['donateur_user_id'] ==
                                              null
                                      ? () => _annulerDemande(affichees[i])
                                      : null,
                              onReprendre:
                                  affichees[i]['statut'] == 'en_attente' &&
                                          affichees[i]['id'] != null &&
                                          affichees[i]['donateur_user_id'] ==
                                              null
                                      ? () => widget.onReprendre(affichees[i])
                                      : null,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

({String montant, String statut, String detail}) _infosFacture(
  Map<String, dynamic> f,
  String? paysIso,
) {
  final prix = PrixAbonnementMaquette.depuisFacture(f, paysIsoRepli: paysIso);
  final totalFige =
      ((f['montant_devise'] ?? f['total_devise']) as num?)?.toDouble();
  final cad =
      ((f['montant_recu_cad'] ?? f['montant_cad_paypal']) as num?)?.toDouble();
  final deviseCode =
      (f['devise'] as String?) ??
      (f['devise_pays'] as String?) ??
      prix?.devise.code;
  final montant =
      totalFige != null && deviseCode != null
          ? formatMontantDeviseMaquette(totalFige, deviseCode)
          : formatFcfa(((f['montant_fcfa'] as num?) ?? 0).toInt());
  final statutBrut = '${f['statut'] ?? ''}';
  final statut = switch (statutBrut) {
    'payee' || 'payée' || 'paid' => 'Payée',
    'en_attente' => 'En attente',
    'annulee' => 'Annulée',
    _ => statutBrut.isEmpty ? 'Payée' : statutBrut,
  };
  final date = DateTime.tryParse('${f['created_at'] ?? f['date'] ?? ''}');
  final detail = <String>[
    if (date != null) formatDate(date),
    '${f['duree_annees'] ?? 1} an(s)',
    if (f['montant_abonnement_fcfa'] != null)
      'Abonnement ${formatFcfa((f['montant_abonnement_fcfa'] as num).toInt())}',
    if (f['pack_taille_go'] != null)
      'Pack ${f['pack_taille_go']} Go, ${f['pack_duree_annees'] ?? 1} an(s)'
          '${f['montant_pack_fcfa'] == null ? '' : ', ${formatFcfa((f['montant_pack_fcfa'] as num).toInt())}'}',
    if (totalFige != null)
      'Base ${formatFcfa(((f['montant_fcfa'] as num?) ?? 0).toInt())}',
    if (cad != null) 'Reçu PayPal, ${formatMontantDeviseMaquette(cad, 'CAD')}',
  ].join(', ');
  return (montant: montant, statut: statut, detail: detail);
}

Widget _ligneFacture(
  BuildContext context,
  Map<String, dynamic> f,
  String? paysIso, {
  required bool separateur,
  VoidCallback? onAnnuler,
  VoidCallback? onReprendre,
}) {
  final infos = _infosFacture(f, paysIso);
  return LigneMaquette(
    icone: 'file-text',
    titre: '${f['numero'] ?? 'Facture'}',
    sousTitre: infos.detail,
    separateur: separateur,
    fin: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          infos.montant,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: PaletteEsc.texte,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: PaletteEsc.bleuPale,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            infos.statut,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.bleuFonce,
            ),
          ),
        ),
        if (onReprendre != null)
          TextButton(
            key: Key('reprendre-demande-${f['id']}'),
            onPressed: onReprendre,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: PaletteEsc.bleu,
              padding: EdgeInsets.zero,
            ),
            child: const Text('Reprendre'),
          ),
        if (onAnnuler != null)
          TextButton(
            key: Key('annuler-demande-${f['id']}'),
            onPressed: onAnnuler,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: PaletteEsc.rouge,
              padding: EdgeInsets.zero,
            ),
            child: const Text('Annuler la demande'),
          ),
      ],
    ),
    onTap:
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _FactureDetailScreen(facture: f),
          ),
        ),
  );
}

class _FactureDetailScreen extends StatelessWidget {
  final Map<String, dynamic> facture;
  const _FactureDetailScreen({required this.facture});
  @override
  Widget build(BuildContext context) {
    final paysIso = context.read<AppState>().church?.paysIso;
    final infos = _infosFacture(facture, paysIso);
    final church = context.read<AppState>().church;
    Widget kv(String label, String valeur) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          Text(
            valeur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        title: const Text('Facture'),
        actions: [
          BoutonImprimer(
            onPressed:
                () => SharePlus.instance.share(
                  ShareParams(
                    text:
                        'Facture ${facture['numero'] ?? ''}\n'
                        '${infos.montant}\n${infos.statut}\n${infos.detail}',
                    subject: 'Facture ${facture['numero'] ?? ''}',
                  ),
                ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: PaletteEsc.bleuPale,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: IconeLucide(
                          nom: 'file-text',
                          taille: 22,
                          couleur: PaletteEsc.bleu,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${facture['numero'] ?? 'Facture'}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    Text(
                      infos.montant,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                kv('Statut', infos.statut),
                kv('Détail', infos.detail),
                if (church != null) kv('Église', church.nomAffiche),
                kv('Annexes', 'Couvertes'),
                if (facture['eglise_cible_nom'] != null)
                  kv('Pour', '${facture['eglise_cible_nom']}'),
                if (facture['eglise_donatrice_nom'] != null)
                  kv('Depuis', '${facture['eglise_donatrice_nom']}'),
                if (facture['donateur_nom'] != null)
                  kv('Donateur', '${facture['donateur_nom']}'),
                if (facture['montant_abonnement_fcfa'] != null)
                  kv(
                    'Abonnement',
                    formatFcfa(
                      (facture['montant_abonnement_fcfa'] as num).toInt(),
                    ),
                  ),
                if (facture['pack_taille_go'] != null)
                  kv(
                    'Pack',
                    '${facture['pack_taille_go']} Go, '
                        '${facture['pack_duree_annees'] ?? 1} an(s)',
                  ),
                if (facture['montant_pack_fcfa'] != null &&
                    facture['pack_taille_go'] != null)
                  kv(
                    'Montant pack',
                    formatFcfa((facture['montant_pack_fcfa'] as num).toInt()),
                  ),
                if (facture['pack_prix_annuel'] != null)
                  kv(
                    'Prix pack annuel',
                    '${facture['pack_prix_annuel']} '
                            '${facture['pack_devise'] ?? ''}'
                        .trim(),
                  ),
                kv(
                  'Total FCFA',
                  formatFcfa(((facture['montant_fcfa'] as num?) ?? 0).toInt()),
                ),
                if (facture['montant_devise'] != null)
                  kv(
                    'Montant CAD figé',
                    formatMontantDevise(
                      (facture['montant_devise'] as num).toDouble(),
                      '${facture['devise'] ?? 'CAD'}',
                    ),
                  ),
                if (facture['taux_change'] != null)
                  kv('Taux', '${facture['taux_change']}'),
                if (facture['taux_date'] != null)
                  kv('Date du taux', '${facture['taux_date']}'),
                if (facture['taux_source'] != null)
                  kv('Source du taux', '${facture['taux_source']}'),
                if (facture['moyen_paiement'] != null)
                  kv('Moyen', '${facture['moyen_paiement']}'),
                if (facture['payee_at'] != null)
                  kv('Payée le', afficherDate(facture['payee_at'])),
                if (facture['date_expiration_apres'] != null)
                  kv(
                    'Expiration',
                    afficherDate(facture['date_expiration_apres']),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hero bleu profond de la maquette, cercle décoratif, pastilles,
/// anneau des jours, pied jours restants et échéance.
class _HeroAbonnement extends StatelessWidget {
  final List<String> pastilles;
  final String titre;
  final int? jours;
  final int totalJours;
  final String? pied;
  const _HeroAbonnement({
    required this.pastilles,
    required this.titre,
    this.jours,
    this.totalJours = 365,
    this.pied,
  });

  Widget _pastille(String texte, bool plein) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: plein ? PaletteEsc.blanc : Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      texte,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: plein ? PaletteEsc.bleuProfond : PaletteEsc.blanc,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuProfond,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -95,
            top: -110,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (var i = 0; i < pastilles.length; i++)
                      _pastille(pastilles[i], i == 0),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              titre,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                                letterSpacing: -0.6,
                                color: PaletteEsc.blanc,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (jours != null) ...[
                      const SizedBox(width: 14),
                      _AnneauJours(jours: jours!, total: totalJours),
                    ],
                  ],
                ),
                if (pied != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.only(top: 11),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                    ),
                    child: Wrap(
                      spacing: 9,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          pied!,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            color: PaletteEsc.blanc.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnneauJours extends StatelessWidget {
  final int jours;
  final int total;
  const _AnneauJours({required this.jours, required this.total});
  @override
  Widget build(BuildContext context) {
    final fraction = total <= 0 ? 0.0 : (jours / total).clamp(0.0, 1.0);
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(68, 68),
            painter: _AnneauPainter(fraction),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$jours',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  color: PaletteEsc.blanc,
                ),
              ),
              Text(
                'jours',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.blanc.withValues(alpha: 0.88),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnneauPainter extends CustomPainter {
  final double fraction;
  const _AnneauPainter(this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final piste =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7;
    final prog =
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(4), 0, math.pi * 2, false, piste);
    canvas.drawArc(
      rect.deflate(4),
      -math.pi / 2,
      math.pi * 2 * fraction,
      false,
      prog,
    );
  }

  @override
  bool shouldRepaint(_AnneauPainter old) => old.fraction != fraction;
}

Widget _avantages() {
  const avantages = <(String, String)>[
    ('headphones', 'Enseignements'),
    ('network', 'Annexes'),
    ('users', 'Membres'),
    ('wallet', 'Finances'),
    ('file-text', 'Rapports pays'),
    ('id-card', 'Cartes et QR'),
    ('calendar', 'Calendrier'),
    ('flame', 'Chaîne de prière'),
    ('message-circle', 'Assistance'),
  ];
  return Container(
    margin: const EdgeInsets.only(bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(16),
    ),
    child: GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: avantages.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 48,
        crossAxisSpacing: 16,
      ),
      itemBuilder: (context, i) {
        final a = avantages[i];
        return Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: PaletteEsc.bleuPale,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: IconeLucide(
                  nom: a.$1,
                  taille: 19,
                  couleur: PaletteEsc.bleu,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                a.$2,
                maxLines: 2,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _VueMere extends StatelessWidget {
  final Abonnement abonnement;
  final int dureeAnnees;
  final String planCode;
  final ValueChanged<String> onPlan;
  final int totalAffiche;
  final int montantAbonnementAffiche;
  final PackCatalogue? packChoisi;
  final int dureePackAnnees;
  final int? montantPackRepriseFcfa;
  final ValueChanged<PackCatalogue?> onPack;
  final ValueChanged<int> onDureePack;
  final ValidationCodePromo? promoValidee;
  final String? promoErreur;
  final TextEditingController codePromo;
  final bool envoiPromo;
  final ValueChanged<int> onDuree;
  final VoidCallback onAppliquer;
  final VoidCallback onRetirerPromo;
  final VoidCallback onRenouveler;
  final int rafraichissementStockage;
  final bool estMere;
  final String devise;
  final TauxChange? tauxFige;
  final bool tauxCharge;

  const _VueMere({
    required this.abonnement,
    required this.dureeAnnees,
    required this.planCode,
    required this.onPlan,
    required this.totalAffiche,
    required this.montantAbonnementAffiche,
    required this.packChoisi,
    required this.dureePackAnnees,
    required this.montantPackRepriseFcfa,
    required this.onPack,
    required this.onDureePack,
    required this.promoValidee,
    required this.promoErreur,
    required this.codePromo,
    required this.envoiPromo,
    required this.onDuree,
    required this.onAppliquer,
    required this.onRetirerPromo,
    required this.onRenouveler,
    required this.rafraichissementStockage,
    required this.estMere,
    required this.devise,
    required this.tauxFige,
    required this.tauxCharge,
  });

  String prixAffiche(int montantFcfa) {
    final taux = tauxFige;
    if (estFcfa(devise) || taux == null) return formatFcfa(montantFcfa);
    return formatMontantDevise(convertirFcfa(montantFcfa, taux.taux), devise);
  }

  Future<void> _feuilleAvantages(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Avantages · 9',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _avantages(),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final essai = abonnement.statutAffiche == 'essai';
    final actif = abonnement.statutAffiche == 'actif';
    final parMoisTotal = (totalAffiche / (dureeAnnees * 12)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HeroAbonnement(
          pastilles: [abonnement.statutLibelle, if (essai) 'Sans carte'],
          titre:
              essai
                  ? '${abonnement.essaiJours} jours gratuits'
                  : abonnement.statut == 'annule'
                  ? 'Annulé'
                  : abonnement.planActuel?.nom ?? 'Base',
          jours: abonnement.joursRestants,
          totalJours:
              essai
                  ? abonnement.essaiJours
                  : ((abonnement.joursRestants ?? 365) > 365
                      ? abonnement.joursRestants!
                      : 365),
          pied:
              abonnement.dateExpiration == null
                  ? 'Échéance, À compléter'
                  : 'Échéance, ${formatDate(abonnement.dateExpiration)}',
        ),
        if (!abonnement.facturationActive)
          Container(
            key: const Key('facturation_organisation_desactivee'),
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: PaletteEsc.bleuPale,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  abonnement.typeOrganisation == 'cellule'
                      ? 'Cellule, gratuit'
                      : abonnement.typeOrganisation == 'association'
                      ? 'Association, facturation désactivée'
                      : 'Mouvement, proposition de forfaits',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  abonnement.messageOrganisation ??
                      'Facturation désactivée. Confirmation requise avant activation des montants.',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Stockage inclus, 0 Go. Stockage payé seulement, en pack séparé.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
              ],
            ),
          ),
        PlanAbonnementSmart(
          titrePlan: abonnement.facturationActive
              ? 'Forfait choisi'
              : 'Forfait proposé',
          actuel: abonnement.plans.where((p) => p.code == planCode).firstOrNull,
          recommande: abonnement.recommande,
          usage: abonnement.usage,
          plans: abonnement.plans,
          planChoisi: planCode,
          onChoisir: onPlan,
          devise: devise,
        ),
        if (abonnement.facturationActive) ...[
        ListeMaquette(
          bas: 8,
          enfants: [
            LigneMaquette(
              icone: 'check',
              titre: 'Avantages',
              valeur: '9',
              separateur: false,
              onTap: () => _feuilleAvantages(context),
            ),
          ],
        ),
        DeviseVerrouilleeLigneMaquette(paysIso: state.church?.paysIso),
        const TitreSectionMaquette(titre: 'Durée', haut: 14),
        DureeSegmentee(duree: dureeAnnees, onChoisir: onDuree),
        const SizedBox(height: 10),
        _offre(dureeAnnees),
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Mensuel sans surcharge, engagement annuel.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ),
        ],
        _GardeFousSection(abonnement: abonnement),
        _PacksEspaceSection(
          key: ValueKey(rafraichissementStockage),
          planChoisi:
              abonnement.plans
                  .where((plan) => plan.code == planCode)
                  .firstOrNull,
          packChoisi: packChoisi,
          dureePackAnnees: dureePackAnnees,
          onPack: onPack,
          onDureePack: onDureePack,
        ),
        const SizedBox(height: 4),
        if (!abonnement.facturationActive)
          const SizedBox.shrink()
        else if (promoValidee != null)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(
              color: PaletteEsc.bleuPale,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const IconeLucide(
                  nom: 'ticket',
                  taille: 20,
                  couleur: PaletteEsc.bleuFonce,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${promoValidee!.code}, abonnement ${prixAffiche(promoValidee!.totalApres)}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleuFonce,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('retirer-promo'),
                  tooltip: 'Retirer',
                  onPressed: onRetirerPromo,
                  icon: const Icon(Icons.close, size: 18),
                  color: PaletteEsc.bleuFonce,
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const IconeLucide(
                  nom: 'ticket',
                  taille: 20,
                  couleur: PaletteEsc.texteSecondaire,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: codePromo,
                    maxLines: 1,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'Code promo',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: envoiPromo ? null : onAppliquer,
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleuPale,
                    foregroundColor: PaletteEsc.bleuFonce,
                    minimumSize: const Size(44, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Appliquer',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        if (promoErreur != null) ...[
          const SizedBox(height: 6),
          Text(
            promoErreur!,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.rouge,
            ),
          ),
        ],
        if (abonnement.facturationActive) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x29050505),
                blurRadius: 32,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Récapitulatif',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 6),
              if (packChoisi != null)
                LignesRecapPack(
                  lignes: lignesRecapAbonnementPack(
                    libelleAbonnement:
                        'Abonnement, $dureeAnnees '
                        '${dureeAnnees == 1 ? 'an' : 'ans'}',
                    montantAbonnementFcfa: montantAbonnementAffiche,
                    pack: packChoisi!,
                    dureePackAnnees: dureePackAnnees,
                    montantPackFcfaExact: montantPackRepriseFcfa,
                    formatAbonnement: prixAffiche,
                  ),
                )
              else
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$dureeAnnees ${dureeAnnees == 1 ? 'an' : 'ans'}, '
                    '${prixAffiche(totalAffiche)}, '
                    '${prixAffiche(parMoisTotal)} / mois',
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
              if (!estFcfa(devise) && tauxCharge && tauxFige == null) ...[
                const SizedBox(height: 6),
                const Text(
                  'Taux du jour indisponible',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onRenouveler,
                style: FilledButton.styleFrom(
                  backgroundColor: PaletteEsc.bleu,
                  foregroundColor: PaletteEsc.blanc,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  actif ? 'Renouveler' : 'S’abonner',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconeLucide(
                    nom: 'credit-card',
                    taille: 15,
                    couleur: PaletteEsc.bleu,
                  ),
                  SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'Paiement par carte, total figé',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconeLucide(
                    nom: 'bell',
                    taille: 15,
                    couleur: PaletteEsc.bleu,
                  ),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Rappel, puis 5 jours de grâce en lecture seule.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _AnnulationSupportSection(abonnement: abonnement),
        ],
      ],
    );
  }

  Widget _offre(int duree) {
    final plan = abonnement.plans.where((p) => p.code == planCode).firstOrNull;
    final tarif = plan?.prixDuree(duree) ?? tarifsAbonnement[duree]!;
    final ancien =
        plan == null
            ? ancienTarifAbonnement(duree)
            : (duree == 1 ? null : plan.prixAnnuelFcfa * duree);
    final selectionnee = duree == dureeAnnees;
    final parMois = (tarif / (duree * 12)).round();
    final economie = ancien == null ? null : ancien - tarif;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selectionnee ? PaletteEsc.bleu : Colors.transparent,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selectionnee ? PaletteEsc.bleu : PaletteEsc.blanc,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selectionnee ? PaletteEsc.bleu : PaletteEsc.ligne,
                    width: 2,
                  ),
                ),
                child:
                    selectionnee
                        ? const Center(
                          child: IconeLucide(
                            nom: 'check',
                            taille: 14,
                            couleur: PaletteEsc.blanc,
                          ),
                        )
                        : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    if (economie != null) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              duree == 10
                                  ? PaletteEsc.blanc
                                  : PaletteEsc.bleuPale,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            duree == 10
                                ? 'Meilleure valeur, économie ${prixAffiche(economie)}'
                                : 'Économie ${prixAffiche(economie)}',
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: PaletteEsc.bleuFonce,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        prixAffiche(tarif),
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${prixAffiche(parMois)} / mois',
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS, statut seulement. Aucun prix, aucun bouton acheter,
/// aucun lien externe, aucune mention achat ailleurs.
class _VueIosStatut extends StatelessWidget {
  final Abonnement abonnement;
  const _VueIosStatut({required this.abonnement});
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanIosGratuit(abonnement: abonnement),
        const SizedBox(height: 12),
        _AnnulationSupportSection(abonnement: abonnement),
      ],
    );
  }
}

/// Android natif, statut seulement, décision Axel Play Store.
/// Plan réel, usage, échéance, support et annulation.
/// Aucun prix, aucun bouton achat, aucune promotion.
class _VueAndroidStatut extends StatelessWidget {
  final Abonnement abonnement;
  const _VueAndroidStatut({required this.abonnement});
  @override
  Widget build(BuildContext context) {
    final plan = abonnement.planActuel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanAbonnementSmart(
          actuel: plan,
          usage: abonnement.usage,
          afficherPrix: false,
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Statut, ${abonnement.statutLibelle}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                abonnement.dateExpiration == null
                    ? 'Échéance, à compléter'
                    : 'Échéance, ${formatDate(abonnement.dateExpiration)}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _AnnulationSupportSection(abonnement: abonnement),
      ],
    );
  }
}

/// Stockage partagé et packs espace, Abonnement seulement.
/// Pool actif, plan actif plus packs actifs. Sélection pack
/// unique sans paiement séparé, facture abonnement ensuite.
class _PacksEspaceSection extends StatefulWidget {
  final PlanAbonnement? planChoisi;
  final PackCatalogue? packChoisi;
  final int dureePackAnnees;
  final ValueChanged<PackCatalogue?>? onPack;
  final ValueChanged<int>? onDureePack;
  const _PacksEspaceSection({
    super.key,
    this.planChoisi,
    this.packChoisi,
    this.dureePackAnnees = 1,
    this.onPack,
    this.onDureePack,
  });
  @override
  State<_PacksEspaceSection> createState() => _PacksEspaceSectionState();
}

class _PacksEspaceSectionState extends State<_PacksEspaceSection> {
  late Future<EnseignementsAudioPage> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getEnseignementsAudio();
  }

  void _recharger() {
    setState(
      () => _future = context.read<AppState>().api.getEnseignementsAudio(),
    );
  }

  String _goTexte(double go) {
    final texte = go.toStringAsFixed(1).replaceAll('.', ',');
    return '${texte.endsWith(',0') ? texte.substring(0, texte.length - 2) : texte} Go';
  }

  /// Répartition sur le pool actif seulement. Curseurs min 0,
  /// max reste réel du pool, aucun minimum forcé. Réserve
  /// incluse dans la limite. Enregistrer désactivé si les
  /// limites ou les réserves dépassent le pool actif.
  Future<void> _repartir(QuotaAudio quota, EglisePoolDetail detail) async {
    final poolOctets = quota.poolActifOctets;
    final autres = quota.detailEglises.where(
      (e) => e.churchId != detail.churchId,
    );
    final autresLimites = autres.fold<int>(
      0,
      (a, e) => a + (e.limiteOctets ?? 0),
    );
    final autresReserves = autres.fold<int>(0, (a, e) => a + e.reserveOctets);
    final resteOctets = math.max(0, poolOctets - autresLimites);
    final maxGo = resteOctets / octetsParGo;
    var limiteGo = (detail.limiteOctets ?? 0) / octetsParGo;
    var reserveGo = detail.reserveOctets / octetsParGo;
    final existantDepasse =
        quota.limitesDepassentPool || quota.reservesDepassentPool;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setLocal) {
              final distribueesOctets =
                  autresLimites + (limiteGo * octetsParGo).round();
              final reservesOctets =
                  autresReserves + (reserveGo * octetsParGo).round();
              final resteApresOctets = poolOctets - distribueesOctets;
              final depasse =
                  distribueesOctets > poolOctets ||
                  reservesOctets > poolOctets ||
                  reserveGo > limiteGo;
              final maxReserveGo = math.min(limiteGo, maxGo);
              return AlertDialog(
                title: Text(detail.nom),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Pool actif, ${_goTexte(poolOctets / octetsParGo)}',
                        key: const Key('pool-actif-repartition'),
                      ),
                      Text(
                        'Base ${_goTexte(quota.baseOctets / octetsParGo)}, '
                        'packs ${_goTexte(quota.packsOctets / octetsParGo)}',
                      ),
                      if (existantDepasse)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Limites actuelles au dessus du pool actif.',
                            style: TextStyle(
                              color: PaletteEsc.rouge,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Text('Limite ${_goTexte(limiteGo)}'),
                      Slider(
                        key: const Key('curseur-limite-repartition'),
                        value: limiteGo.clamp(0, maxGo).toDouble(),
                        min: 0,
                        max: maxGo,
                        divisions:
                            maxGo <= 0
                                ? null
                                : math.max(1, (maxGo * 2).round()),
                        onChanged:
                            maxGo <= 0
                                ? null
                                : (v) => setLocal(() {
                                  limiteGo = v;
                                  reserveGo = math.min(reserveGo, v);
                                }),
                      ),
                      Text(
                        'Réserve incluse dans la limite, '
                        '${_goTexte(reserveGo)}',
                      ),
                      Slider(
                        key: const Key('curseur-reserve-repartition'),
                        value: reserveGo.clamp(0, maxReserveGo).toDouble(),
                        min: 0,
                        max: maxReserveGo,
                        divisions:
                            maxReserveGo <= 0
                                ? null
                                : math.max(1, (maxReserveGo * 2).round()),
                        onChanged:
                            maxReserveGo <= 0
                                ? null
                                : (v) => setLocal(() => reserveGo = v),
                      ),
                      Text(
                        'Limites distribuées, '
                        '${_goTexte(distribueesOctets / octetsParGo)} / '
                        '${_goTexte(poolOctets / octetsParGo)}',
                      ),
                      Text(
                        'Reste, ${_goTexte(resteApresOctets / octetsParGo)}',
                      ),
                      Text(
                        'Réserves incluses, '
                        '${_goTexte(reservesOctets / octetsParGo)}',
                      ),
                      if (depasse)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Au dessus du pool actif, réduisez la limite.',
                            style: TextStyle(
                              color: PaletteEsc.rouge,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    key: const Key('enregistrer-repartition'),
                    onPressed: depasse ? null : () => Navigator.pop(ctx, true),
                    child: const Text('Enregistrer'),
                  ),
                ],
              );
            },
          ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().api.poserLimiteAnnexeAudio(
        detail.churchId,
        (limiteGo * octetsParGo).round(),
        reserveOctets: (reserveGo * octetsParGo).round(),
      );
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _demander(QuotaAudio quota) async {
    final maxGo = math.max(0, quota.restePoolOctets) / octetsParGo;
    if (maxGo <= 0) return;
    var go = math.min(1.0, maxGo);
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setLocal) => AlertDialog(
                  title: const Text('Demander espace'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_goTexte(go)),
                      Slider(
                        key: const Key('curseur-demande-espace'),
                        value: go.clamp(0, maxGo).toDouble(),
                        min: 0,
                        max: maxGo,
                        divisions: math.max(1, (maxGo * 2).round()),
                        onChanged: (v) => setLocal(() => go = v),
                      ),
                      Text('Reste du pool actif, ${_goTexte(maxGo)}'),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          go <= 0 ? null : () => Navigator.pop(ctx, true),
                      child: const Text('Envoyer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().api.demanderEspaceAudio(
        (go * octetsParGo).round(),
      );
      if (mounted) showSuccess(context, 'Demande envoyée.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _repondre(DemandeEspace d, bool accepter) async {
    try {
      await context.read<AppState>().api.repondreDemandeEspaceAudio(
        d.id,
        accepter,
      );
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EnseignementsAudioPage>(
      future: _future,
      builder: (context, snapshot) {
        final quota = snapshot.data?.quota;
        if (quota == null) return const SizedBox.shrink();
        String go(int octets) => _goTexte(octets / octetsParGo);
        final planChoisi = widget.planChoisi;
        final stockageChoisi = planChoisi?.stockageOctets;
        final planChoisiNonPaye =
            planChoisi != null &&
            stockageChoisi != null &&
            stockageChoisi != quota.baseOctets &&
            (quota.planCode == null || quota.planCode != planChoisi.code);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitreSectionMaquette(titre: 'Stockage partagé', haut: 14),
            Container(
              padding: const EdgeInsets.all(14),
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
                          '${go(quota.utiliseOctets)} sur ${go(quota.poolActifOctets)}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                      Text(
                        '${(quota.partUtilisee * 100).round()} %',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.bleuFonce,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: quota.partUtilisee,
                      minHeight: 8,
                      backgroundColor: PaletteEsc.surface,
                      valueColor: const AlwaysStoppedAnimation(PaletteEsc.bleu),
                    ),
                  ),
                  for (final detail in quota.detailEglises) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            detail.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ),
                        Text(
                          '${go(detail.utiliseOctets)}${detail.limiteOctets == null ? '' : ' / ${go(detail.limiteOctets!)}'}${detail.reserveOctets > 0 ? ' · réserve ${go(detail.reserveOctets)}' : ''}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (quota.alerte80 || quota.alerteLimite80)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Espace presque plein, 80 % atteint.',
                        style: TextStyle(
                          color: PaletteEsc.rouge,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (planChoisiNonPaye)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Plan choisi, ${go(stockageChoisi)} après paiement.',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.bleuFonce,
                        ),
                      ),
                    ),
                  if (quota.limitesDepassentPool || quota.reservesDepassentPool)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Limites actuelles au dessus du pool actif.',
                        style: TextStyle(
                          color: PaletteEsc.rouge,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  for (final pack in quota.packsActifs.where(
                    (p) => p.alerteExpiration,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Pack ${pack.tailleGo} Go expire ${pack.dateExpiration}.',
                        style: const TextStyle(
                          color: PaletteEsc.rouge,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (quota.estMere)
                    for (final detail in quota.detailEglises.where(
                      (e) => !e.estMere,
                    ))
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => _repartir(quota, detail),
                          child: Text('Répartir ${detail.nom}'),
                        ),
                      ),
                  if (!quota.estMere)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => _demander(quota),
                        child: const Text('Demander espace'),
                      ),
                    ),
                  for (final demande in quota.demandesEspace.where(
                    (d) => d.statut == 'en_attente',
                  ))
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${demande.nom} · ${go(demande.demandeOctets)}',
                          ),
                        ),
                        if (quota.estMere) ...[
                          TextButton(
                            onPressed: () => _repondre(demande, false),
                            child: const Text('Refuser'),
                          ),
                          TextButton(
                            onPressed: () => _repondre(demande, true),
                            child: const Text('Accepter'),
                          ),
                        ] else
                          const Text('En attente'),
                      ],
                    ),
                ],
              ),
            ),
            if (quota.estMere &&
                quota.cataloguePacks.isNotEmpty &&
                widget.onPack != null)
              const TitreSectionMaquette(titre: 'Packs d’espace', haut: 14),
            if (quota.estMere)
              for (final pack in quota.packsActifs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Pack ${pack.tailleGo} Go actif',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleuFonce,
                    ),
                  ),
                ),
            if (quota.estMere &&
                quota.cataloguePacks.isNotEmpty &&
                widget.onPack != null &&
                widget.onDureePack != null)
              PackEspaceSelection(
                catalogue: quota.cataloguePacks,
                tailleChoisieGo: widget.packChoisi?.tailleGo,
                dureePackAnnees: widget.dureePackAnnees,
                onChoisir: widget.onPack!,
                onDureePack: widget.onDureePack!,
              ),
          ],
        );
      },
    );
  }
}

/// Support visible et annulation, lignes de liste maquette.
/// Nous joindre ouvre le fil, sujets, message, réponse plateforme.
class _AnnulationSupportSection extends StatefulWidget {
  final Abonnement abonnement;
  const _AnnulationSupportSection({required this.abonnement});
  @override
  State<_AnnulationSupportSection> createState() =>
      _AnnulationSupportSectionState();
}

class _AnnulationSupportSectionState extends State<_AnnulationSupportSection> {
  bool _enCours = false;
  String? _resultat;

  String get _finAcces =>
      widget.abonnement.dateExpiration == null
          ? 'date à compléter'
          : formatDate(widget.abonnement.dateExpiration);

  Future<void> _annuler() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Annuler l’abonnement ?'),
            content: Text(
              surIosNatif
                  ? 'Votre accès continue sur cet appareil. '
                      'Android et le site passent en lecture seule après 5 jours de grâce. '
                      'Vos données sont gardées, rien n’est effacé.'
                  : 'Accès gardé jusqu’au $_finAcces. '
                      'Aucun remboursement. '
                      'Ensuite 5 jours de grâce. '
                      'Après la grâce, lecture seule. '
                      'Vos données sont gardées, rien n’est effacé. Aucun remboursement.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Garder mon abonnement'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Confirmer l’annulation'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    try {
      final resultat = await context.read<AppState>().api.annulerAbonnement();
      if (!mounted) return;
      setState(() {
        _resultat =
            surIosNatif
                ? 'Annulation confirmée. Votre accès continue sur cet appareil. Données gardées.'
                : 'Annulation confirmée. Accès jusqu’au '
                    '${resultat['acces_jusqu_au'] ?? _finAcces}. '
                    'Grâce 5 jours, puis lecture seule. Données gardées.';
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListeMaquette(
          bas: 0,
          enfants: [
            LigneMaquette(
              icone: 'message-circle',
              titre: 'Nous joindre',
              onTap:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const _SupportAbonnementScreen(),
                    ),
                  ),
            ),
            LigneMaquette(
              icone: 'log-out',
              titre: 'Annuler l’abonnement',
              separateur: false,
              onTap: _enCours ? null : _annuler,
            ),
          ],
        ),
        if (_resultat != null) ...[
          const SizedBox(height: 10),
          Text(
            _resultat!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texte,
            ),
          ),
        ],
      ],
    );
  }
}

class _SupportAbonnementScreen extends StatefulWidget {
  const _SupportAbonnementScreen();
  @override
  State<_SupportAbonnementScreen> createState() =>
      _SupportAbonnementScreenState();
}

class _SupportAbonnementScreenState extends State<_SupportAbonnementScreen> {
  String _sujet = 'Problème';
  final _message = TextEditingController();
  bool _enCours = false;
  String? _resultat;
  late Future<List<Map<String, dynamic>>> _demandesFuture;

  @override
  void initState() {
    super.initState();
    _demandesFuture =
        context.read<AppState>().api.getDemandesSupportAbonnement();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _recharger() => setState(
    () =>
        _demandesFuture =
            context.read<AppState>().api.getDemandesSupportAbonnement(),
  );

  Future<void> _envoyer() async {
    if (_message.text.trim().isEmpty) {
      showApiError(context, 'Message requis.');
      return;
    }
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.supportAbonnement(
        sujet: _sujet,
        message: _message.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _resultat = 'Demande support envoyée. Statut ouverte.';
        _message.clear();
      });
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const sujets = ['Problème', 'Question', 'Facture', 'Autre'];
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Nous joindre')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in sujets)
                        ChoiceChip(
                          label: Text(s),
                          selected: _sujet == s,
                          selectedColor: PaletteEsc.bleu,
                          labelStyle: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            color:
                                _sujet == s
                                    ? PaletteEsc.blanc
                                    : PaletteEsc.texte,
                          ),
                          backgroundColor: PaletteEsc.blanc,
                          side: const BorderSide(color: PaletteEsc.ligne),
                          onSelected: (_) => setState(() => _sujet = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: TextField(
                      controller: _message,
                      minLines: 4,
                      maxLines: 8,
                      decoration: const InputDecoration(
                        hintText: 'Votre message',
                        border: InputBorder.none,
                      ),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _enCours ? null : _envoyer,
                    style: FilledButton.styleFrom(
                      backgroundColor: PaletteEsc.bleu,
                      foregroundColor: PaletteEsc.blanc,
                      minimumSize: const Size(44, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Envoyer',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_resultat != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _resultat!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ],
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _demandesFuture,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: AppError(
                            message: 'Fil support non lisible.',
                            onRetry: _recharger,
                          ),
                        );
                      }
                      final demandes = snapshot.data ?? const [];
                      if (demandes.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TitreSectionMaquette(titre: 'Mon fil'),
                          ListeMaquette(
                            enfants: [
                              for (var i = 0; i < demandes.length; i++)
                                LigneMaquette(
                                  icone: 'message-circle',
                                  titre: '${demandes[i]['sujet'] ?? ''}',
                                  sousTitre:
                                      '${demandes[i]['message'] ?? ''}'
                                      '${'${demandes[i]['reponse'] ?? ''}'.trim().isEmpty ? '' : '\nPlateforme, ${demandes[i]['reponse']}'}',
                                  valeur:
                                      demandes[i]['statut'] == 'repondue'
                                          ? 'Répondu'
                                          : 'Ouverte',
                                  separateur: i < demandes.length - 1,
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// Usage et alertes garde-fous, chiffres seulement.
class _GardeFousSection extends StatelessWidget {
  final Abonnement abonnement;
  const _GardeFousSection({required this.abonnement});
  @override
  Widget build(BuildContext context) {
    final gf = abonnement.gardeFous;
    if (gf.isEmpty) return const SizedBox.shrink();
    final limites = gf['limites'] as Map? ?? const {};
    final usage = gf['usage_mensuel'] as Map? ?? const {};
    final alertes = gf['alertes'] as Map? ?? const {};
    String ligne(String nom, Object? actuel, Object? max, String cle) {
      final a = alertes[cle];
      final suffixe = a == 'bloque_100'
          ? ', limite atteinte'
          : a == 'alerte_80'
              ? ', 80 % atteint'
              : '';
      return '$nom, ${actuel ?? 0} sur ${max ?? 'sur mesure'}$suffixe';
    }
    final journalier = gf['usage_journalier'] as Map? ?? const {};
    String go(Object? octets) {
      final valeur = (octets as num?)?.toDouble() ?? 0;
      return '${(valeur / (1024 * 1024 * 1024)).toStringAsFixed(1)} Go';
    }

    final lignes = [
      ligne('Comptes actifs 90 jours', gf['comptes_actifs_90j'], limites['comptes_actifs_90j'], 'comptes_actifs_90j'),
      ligne('Sessions simultanées', gf['sessions_simultanees'], limites['sessions_simultanees'], 'sessions_simultanees'),
      ligne('Administrateurs', gf['administrateurs'], limites['administrateurs'], 'administrateurs'),
      ligne('Bande passante mois', go(usage['bande_passante_octets']), limites['bande_passante_octets_mois'] == null ? null : go(limites['bande_passante_octets_mois']), 'bande_passante'),
      ligne('Notifications mois', usage['notifications'], limites['notifications_mois'], 'notifications'),
      ligne('Imports jour', journalier['imports'], limites['imports_jour'], 'imports'),
      ligne('Exports jour', journalier['exports'], limites['exports_jour'], 'exports'),
      ligne('Membres', abonnement.usage?.membres, abonnement.membresMax, 'membres'),
      ligne('Annexes', abonnement.usage?.annexes, abonnement.annexesMax, 'annexes'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TitreSectionMaquette(titre: 'Usage', haut: 14),
          for (final l in lignes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(l,
                  style: const TextStyle(
                      fontFamily: 'Inter', fontSize: 13,
                      color: PaletteEsc.texteSecondaire)),
            ),
        ],
      ),
    );
  }
}
