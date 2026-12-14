import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/devise_verrouillee_maquette.dart';
import '../models/abonnement.dart';
import '../services/api_service.dart';
import '../services/taux_change.dart';
import '../utils/devise_abonnement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import 'offrir_abonnement_screen.dart';

/// Mon abonnement (tranche P3) : abonnement annuel de l'église mère,
/// 200 000 FCFA par an, couvrant l'église mère et toutes ses annexes.
/// Textes repris mot pour mot de la projection validée par Axel le
/// 12 novembre 2026. Aucune date d'expiration, aucun code promo ni
/// moyen de paiement inventé : l'expiration affiche « À compléter »
/// tant qu'elle n'est pas renseignée. Devise verrouillée par le
/// pays d'inscription, aucun choix libre. Prix de base en FCFA,
/// conversion au taux du jour du paiement, total figé sur la
/// facture dans la devise du pays, montant PayPal en CAD. Sans
/// taux du jour fourni par le serveur, aucun montant converti
/// n'est inventé ni affiché.
class AbonnementScreen extends StatefulWidget {
  /// Vrai pour prévisualiser la vue d'une annexe depuis l'écran mère.
  final bool vueAnnexe;

  const AbonnementScreen({super.key, this.vueAnnexe = false});

  @override
  State<AbonnementScreen> createState() => _AbonnementScreenState();
}

class _AbonnementScreenState extends State<AbonnementScreen> {
  late Future<Abonnement> _future;
  int _dureeAnnees = 1;
  final TextEditingController _codePromo = TextEditingController();
  ValidationCodePromo? _promoValidee;
  bool _envoiPromo = false;

  /// Devise verrouillée au pays d'inscription, taux du jour figé
  /// à l'ouverture. Le total paiement utilise ce taux figé.
  String _devise = 'FCFA';
  TauxChange? _tauxFige;
  bool _tauxCharge = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMonAbonnement();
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
  });

  int get _totalAffiche =>
      _promoValidee?.totalApres ?? tarifsAbonnement[_dureeAnnees]!;

  Future<void> _appliquerCodePromo() async {
    final code = _codePromo.text.trim();
    if (code.isEmpty) {
      showApiError(context, 'Entrez votre code promo.');
      return;
    }
    setState(() => _envoiPromo = true);
    try {
      final resultat = await context.read<AppState>().api.validerCodePromo(
        code: code,
        dureeAnnees: _dureeAnnees,
      );
      if (!mounted) return;
      // La réduction réelle s'affiche dans la carte sous le champ.
      setState(() => _promoValidee = resultat);
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoiPromo = false);
    }
  }

  void _renouveler() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Le moyen de paiement du renouvellement n’est pas encore décidé.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estMere = context.watch<AppState>().church?.isMere ?? false;
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: const AppBarMaquette(title: Text('Abonnement')),
        body: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const TabBar(tabs: [Tab(text: 'Plan'), Tab(text: 'Factures')]),
              Expanded(
                child: TabBarView(
                  children: [
                    FutureBuilder<Abonnement>(
                      future: _future,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.hasError || !snapshot.hasData) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Impossible de charger l’abonnement.',
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: _refresh,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: PaletteEsc.bleu,
                                    foregroundColor: PaletteEsc.blanc,
                                  ),
                                  child: const Text(
                                    'Réessayer',
                                    style: TextStyle(fontSize: 13.5),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        final abonnement = snapshot.data!;
                        final vueAnnexe =
                            widget.vueAnnexe || abonnement.estAnnexe;
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child:
                                  vueAnnexe
                                      ? _VueAnnexe(
                                        egliseMereNom: abonnement.egliseMereNom,
                                      )
                                      : _VueMere(
                                        abonnement: abonnement,
                                        dureeAnnees: _dureeAnnees,
                                        totalAffiche: _totalAffiche,
                                        promoValidee: _promoValidee,
                                        codePromo: _codePromo,
                                        envoiPromo: _envoiPromo,
                                        onDuree:
                                            (duree) => setState(() {
                                              _dureeAnnees = duree;
                                              _promoValidee = null;
                                            }),
                                        onAppliquer: _appliquerCodePromo,
                                        onRetirerPromo:
                                            () => setState(() {
                                              _promoValidee = null;
                                              _codePromo.clear();
                                            }),
                                        onRenouveler: _renouveler,
                                        estMere: estMere,
                                        devise: _devise,
                                        tauxFige: _tauxFige,
                                        tauxCharge: _tauxCharge,
                                      ),
                            ),
                          ),
                        );
                      },
                    ),
                    const _FacturesAbonnement(),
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

class _FacturesAbonnement extends StatefulWidget {
  const _FacturesAbonnement();
  @override
  State<_FacturesAbonnement> createState() => _FacturesAbonnementState();
}

class _FacturesAbonnementState extends State<_FacturesAbonnement> {
  late final Future<List<Map<String, dynamic>>> _future =
      context.read<AppState>().api.getFacturesAbonnement();
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final factures = snap.data ?? const [];
        if (factures.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            message: 'Aucune facture.',
          );
        }
        final paysIso = context.read<AppState>().church?.paysIso;
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
          children: [for (final f in factures) _ligneFacture(f, paysIso)],
        );
      },
    );
  }
}

/// Facture en devise du pays, total figé au paiement. Le montant
/// CAD PayPal s'affiche quand il est gravé sur la facture. Une
/// ancienne facture sans total figé garde son montant FCFA réel,
/// jamais réétiqueté dans une autre devise.
Widget _ligneFacture(Map<String, dynamic> f, String? paysIso) {
  final prix = PrixAbonnementMaquette.depuisFacture(f, paysIsoRepli: paysIso);
  // Champs serveur lot 3, montant_devise et montant_recu_cad.
  // Champs maquette lot 2 acceptés en repli, total_devise et
  // montant_cad_paypal. Un seul affichage, total figé réel.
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
  final details = <String>[
    '${f['duree_annees']} an(s)',
    '${f['statut']}',
    if (totalFige != null)
      'Base ${formatFcfa(((f['montant_fcfa'] as num?) ?? 0).toInt())}',
    if (cad != null) 'Reçu PayPal : ${formatMontantDeviseMaquette(cad, 'CAD')}',
  ];
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.receipt_long_outlined, size: 22),
    title: Text('${f['numero']}'),
    subtitle: Text(details.join(' · ')),
    trailing: Text(montant),
  );
}

/// Vue église mère : plan, durée, code promo, encadré Important,
/// bouton Renouveler, et lien vers la vue d'une annexe.
class _VueMere extends StatelessWidget {
  final Abonnement abonnement;
  final int dureeAnnees;
  final int totalAffiche;
  final ValidationCodePromo? promoValidee;
  final TextEditingController codePromo;
  final bool envoiPromo;
  final ValueChanged<int> onDuree;
  final VoidCallback onAppliquer;
  final VoidCallback onRetirerPromo;
  final VoidCallback onRenouveler;
  final bool estMere;
  final String devise;
  final TauxChange? tauxFige;
  final bool tauxCharge;

  const _VueMere({
    required this.abonnement,
    required this.dureeAnnees,
    required this.totalAffiche,
    required this.promoValidee,
    required this.codePromo,
    required this.envoiPromo,
    required this.onDuree,
    required this.onAppliquer,
    required this.onRetirerPromo,
    required this.onRenouveler,
    required this.estMere,
    required this.devise,
    required this.tauxFige,
    required this.tauxCharge,
  });

  /// Prix affiché en devise verrouillée si taux réel figé.
  /// Sans taux, FCFA seul, aucun montant inventé.
  String prixAffiche(int montantFcfa) {
    final taux = tauxFige;
    if (estFcfa(devise) || taux == null) return formatFcfa(montantFcfa);
    return formatMontantDevise(convertirFcfa(montantFcfa, taux.taux), devise);
  }

  Widget _pastilleHero(String texte, {bool plein = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: plein ? PaletteEsc.blanc : Colors.white24,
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
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Prix selon la monnaie du pays, méthode prixAffiche ci-dessus.
    // Taux du jour réel figé à l'ouverture, aucun taux inventé.

    final avantages = <(String, String)>[
      ('headphones', 'Enseignements'),
      ('network', 'Annexes incluses'),
      ('users', 'Membres illimités'),
      ('wallet', 'Finances'),
      ('file-text', 'SYCEBNL'),
      ('id-card', 'Cartes et QR'),
      ('calendar', 'Calendrier'),
      ('flame', 'Chaîne de prière'),
      ('message-circle', 'Assistance'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: PaletteEsc.bleuProfond,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  _pastilleHero(abonnement.statutLibelle, plein: true),
                  _pastilleHero(
                    abonnement.statut == 'essai'
                        ? 'Sans carte'
                        : 'Annexes couvertes',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          abonnement.statut == 'essai'
                              ? '${abonnement.essaiJours} jours gratuits'
                              : abonnement.statutLibelle,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 27,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                        const Text(
                          'Tout inclus, annexes comprises',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13.5,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (abonnement.joursRestants != null)
                    Column(
                      children: [
                        Text(
                          '${abonnement.joursRestants}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                        const Text(
                          'jours',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: Colors.white24, height: 1),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  if (abonnement.joursRestants != null)
                    _pastilleHero(
                      '${abonnement.joursRestants} jours restants',
                      plein: true,
                    ),
                  Text(
                    abonnement.dateExpiration == null
                        ? 'Échéance, À compléter'
                        : 'Échéance, ${formatDate(abonnement.dateExpiration)}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                ],
              ),
              if (abonnement.lectureSeule) ...[
                const SizedBox(height: 8),
                const Text(
                  'Lecture seule',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.blanc,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        DeviseVerrouilleeLigneMaquette(paysIso: state.church?.paysIso),
        const SizedBox(height: 22),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: avantages.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 48,
            crossAxisSpacing: 10,
          ),
          itemBuilder: (context, i) {
            final avantage = avantages[i];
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
                      nom: avantage.$1,
                      taille: 19,
                      couleur: PaletteEsc.bleu,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    avantage.$2,
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        for (final duree in [1, 3, 10]) ...[
          Builder(
            builder: (context) {
              final tarif = tarifsAbonnement[duree]!;
              final ancien = ancienTarifAbonnement(duree);
              final selectionnee = duree == dureeAnnees;
              final parMois = (tarif / (duree * 12)).round();
              return InkWell(
                onTap: () => onDuree(duree),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                          selectionnee ? PaletteEsc.bleu : PaletteEsc.bordure,
                      width: selectionnee ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$duree ${duree == 1 ? 'an' : 'ans'}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                prixAffiche(tarif),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                              Text(
                                ancien == null
                                    ? '${prixAffiche(parMois)} / mois'
                                    : 'au lieu de ${prixAffiche(ancien)}',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: PaletteEsc.texteSecondaire,
                                  decoration:
                                      ancien == null
                                          ? null
                                          : TextDecoration.lineThrough,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 22,
                        child:
                            selectionnee
                                ? const IconeLucide(
                                  nom: 'check',
                                  taille: 20,
                                  couleur: PaletteEsc.bleu,
                                )
                                : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Total',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
            Text(
              prixAffiche(totalAffiche),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PaletteEsc.texte,
              ),
            ),
          ],
        ),
        if (!estFcfa(devise) && tauxCharge && tauxFige == null) ...[
          const SizedBox(height: 6),
          const Text(
            'Taux du jour indisponible',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: codePromo,
                maxLines: 1,
                decoration: const InputDecoration(
                  hintText: 'Code promo',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 13,
                  ),
                ),
                textCapitalization: TextCapitalization.characters,
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: envoiPromo ? null : onAppliquer,
              style: FilledButton.styleFrom(
                backgroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.blanc,
                minimumSize: const Size(44, 48),
              ),
              child: const Text('Appliquer'),
            ),
          ],
        ),
        if (promoValidee != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${promoValidee!.code} · ${prixAffiche(promoValidee!.totalApres)}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              TextButton(
                key: const Key('retirer-promo'),
                onPressed: onRetirerPromo,
                child: const Text('Retirer'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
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
          child: const Text(
            'S’abonner',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        _AnnulationSupportSection(abonnement: abonnement),
      ],
    );
  }
}

/// Annulation fin de période et support problème, église mère.
/// Confirmation avec date fin accès. Données gardées. Lecture
/// seule après expiration plus grâce 30 jours.
class _AnnulationSupportSection extends StatefulWidget {
  final Abonnement abonnement;
  const _AnnulationSupportSection({required this.abonnement});

  @override
  State<_AnnulationSupportSection> createState() =>
      _AnnulationSupportSectionState();
}

class _AnnulationSupportSectionState extends State<_AnnulationSupportSection> {
  final _sujet = TextEditingController();
  final _message = TextEditingController();
  bool _enCours = false;
  bool _supportOuvert = false;
  String? _resultat;
  late Future<List<Map<String, dynamic>>> _demandesFuture;

  @override
  void initState() {
    super.initState();
    _demandesFuture =
        context.read<AppState>().api.getDemandesSupportAbonnement();
  }

  void _rechargerDemandes() {
    setState(
      () =>
          _demandesFuture =
              context.read<AppState>().api.getDemandesSupportAbonnement(),
    );
  }

  @override
  void dispose() {
    _sujet.dispose();
    _message.dispose();
    super.dispose();
  }

  String get _finAcces =>
      widget.abonnement.dateExpiration == null
          ? 'date à compléter'
          : formatDate(widget.abonnement.dateExpiration);

  Future<void> _annuler() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Annuler l’abonnement ?'),
            content: Text(
              'Accès gardé jusqu’au $_finAcces. '
              'Ensuite 30 jours de grâce. '
              'Après la grâce, lecture seule. '
              'Vos données sont gardées, rien n’est effacé.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Garder'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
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
            'Annulation confirmée. Accès jusqu’au ${resultat['acces_jusqu_au'] ?? _finAcces}. '
            'Grâce 30 jours, puis lecture seule. Données gardées.';
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _support() async {
    if (_sujet.text.trim().isEmpty || _message.text.trim().isEmpty) {
      showApiError(context, 'Sujet et message requis.');
      return;
    }
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.supportAbonnement(
        sujet: _sujet.text.trim(),
        message: _message.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _resultat = 'Demande support envoyée. Statut ouverte.';
        _sujet.clear();
        _message.clear();
      });
      _rechargerDemandes();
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
        TextButton(
          onPressed: () => setState(() => _supportOuvert = !_supportOuvert),
          child: const Text('Nous joindre'),
        ),
        if (_supportOuvert) ...[
          TextField(
            controller: _sujet,
            decoration: const InputDecoration(labelText: 'Sujet'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _enCours ? null : _support,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Envoyer'),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _demandesFuture,
            builder: (context, snapshot) {
              final demandes = snapshot.data ?? const [];
              if (demandes.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  for (final demande in demandes) ...[
                    Text(
                      '${demande['sujet'] ?? ''} · '
                      '${demande['statut'] == 'repondue' ? 'Répondu' : 'Ouverte'}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    Text(
                      '${demande['message'] ?? ''}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    if ('${demande['reponse'] ?? ''}'.trim().isNotEmpty)
                      Text(
                        'Plateforme : ${demande['reponse']}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaletteEsc.bleu,
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
        TextButton(
          onPressed: _enCours ? null : _annuler,
          style: TextButton.styleFrom(foregroundColor: PaletteEsc.rouge),
          child: const Text('Annuler l’abonnement'),
        ),
        if (_resultat != null) ...[
          const SizedBox(height: 8),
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

/// Vue annexe : seule la couverture par l'abonnement de l'église
/// mère, sans prix, durée, promo ni renouvellement.
class _VueAnnexe extends StatelessWidget {
  final String? egliseMereNom;

  const _VueAnnexe({this.egliseMereNom});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          IconeLucide(
            nom: 'check-circle-2',
            taille: 48,
            couleur: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          const Text(
            'Votre accès est couvert par l’abonnement de votre église mère.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18),
          ),
          if (egliseMereNom != null) ...[
            const SizedBox(height: 8),
            Text(
              egliseMereNom!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OffrirAbonnementScreen(),
                  ),
                ),
            style: FilledButton.styleFrom(
              backgroundColor: PaletteEsc.bleu,
              foregroundColor: PaletteEsc.blanc,
              minimumSize: const Size(44, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Offrir l’abonnement'),
          ),
        ],
      ),
    );
  }
}
