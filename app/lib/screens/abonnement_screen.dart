import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/abonnement.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';

/// Mon abonnement (tranche P3) : abonnement annuel de l'église mère,
/// 200 000 FCFA par an, couvrant l'église mère et toutes ses annexes.
/// Textes repris mot pour mot de la projection validée par Axel le
/// 12 novembre 2026. Aucune date d'expiration, aucun code promo ni
/// moyen de paiement inventé : l'expiration affiche « À compléter »
/// tant qu'elle n'est pas renseignée, et le moyen de paiement n'est
/// pas encore décidé.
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

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMonAbonnement();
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
        appBar: AppBar(
          title: const Text('Abonnement'),
        ),
        body: DefaultTabController(
          length: 2,
          child: Column(children: [
            const TabBar(tabs: [Tab(text: 'Plan'), Tab(text: 'Factures')]),
            Expanded(child: TabBarView(children: [
              FutureBuilder<Abonnement>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Impossible de charger l’abonnement.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _refresh,
                      style: FilledButton.styleFrom(
                        backgroundColor: PaletteAdmin.or,
                        foregroundColor: PaletteAdmin.violet,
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
            final vueAnnexe = widget.vueAnnexe || abonnement.estAnnexe;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child:
                      vueAnnexe
                          ? _VueAnnexe(egliseMereNom: abonnement.egliseMereNom)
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
                            onRetirerPromo: () => setState(() {
                              _promoValidee = null;
                              _codePromo.clear();
                            }),
                            onRenouveler: _renouveler,
                            estMere: estMere,
                          ),
                ),
              ),
            );
          },
              ),
              const _FacturesAbonnement(),
            ])),
          ]),
        ),
      ),
    );
  }
}

class _FacturesAbonnement extends StatelessWidget {
  const _FacturesAbonnement();
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: context.read<AppState>().api.getFacturesAbonnement(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final factures = snap.data ?? const [];
        if (factures.isEmpty) {
          return const EmptyState(
              icon: Icons.receipt_long_outlined, message: 'Aucune facture.');
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            for (final f in factures)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined, size: 22),
                title: Text('${f['numero']}'),
                subtitle: Text('${f['duree_annees']} an(s) · ${f['statut']}'),
                trailing: Text(formatFcfa((f['montant_fcfa'] as num).toInt())),
              ),
          ],
        );
      },
    );
  }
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
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (abonnement.lectureSeule) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Votre abonnement est expiré. L’application est en lecture seule.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
        const SectionTitle(title: 'Mon plan', taille: 15),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Abonnement annuel',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatFcfa(abonnement.montantFcfa)} par an. '
                  'Il couvre l’église mère et toutes ses annexes.',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Essai gratuit',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${abonnement.essaiJours} jours',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const Text(
                  'Pour essayer l’application avant de payer.',
                  style: TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                Text(
                  'Statut : ${abonnement.statutLibelle}',
                  style: const TextStyle(fontSize: 13),
                ),
                if (abonnement.joursRestants != null)
                  Text(
                    'Jours restants : ${abonnement.joursRestants}',
                    style: const TextStyle(fontSize: 13),
                  ),
                if (abonnement.dateExpiration == null)
                  // État vide atténué, pas une valeur : aucune date
                  // d'expiration n'est connue.
                  Text(
                    'Date d’expiration : À compléter',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Text(
                    'Date d’expiration : ${formatDate(abonnement.dateExpiration)}',
                    style: const TextStyle(fontSize: 13),
                  ),
              ],
            ),
          ),
        ),
        const SectionTitle(title: 'Durée', taille: 15),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choisissez la durée. La remise grandit avec la durée.',
                  style: TextStyle(fontSize: 12.5),
                ),
                // Durées en cartes sélectionnables (maquette,
                // écran 13) : la carte choisie est violette, prix
                // en or, les autres sont blanches à bordure.
                Column(
                  children:
                      [1, 3, 10].map((duree) {
                        final tarif = tarifsAbonnement[duree]!;
                        final ancien = ancienTarifAbonnement(duree);
                        final selectionnee = duree == dureeAnnees;
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: InkWell(
                            onTap: () => onDuree(duree),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                // Carte choisie violette #2D0A5E
                                // (restes web21), prix en or.
                                color:
                                    selectionnee
                                        ? PaletteAdmin.violet
                                        : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    selectionnee
                                        ? null
                                        : Border.all(
                                          color: PaletteAdmin.bordure,
                                        ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '$duree ${duree == 1 ? 'an' : 'ans'}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          selectionnee
                                              ? Colors.white
                                              : PaletteAdmin.violet,
                                    ),
                                  ),
                                  Expanded(child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        formatFcfa(tarif),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color:
                                              selectionnee
                                                  ? PaletteAdmin.or
                                                  : PaletteAdmin.violet,
                                        ),
                                      ),
                                      if (ancien != null)
                                        Text(
                                          'au lieu de ${formatFcfa(ancien)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color:
                                                selectionnee
                                                    ? PaletteEsc.surface
                                                    : PaletteAdmin.texteAttenue,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                    ],
                                  )),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                ),
                const Divider(),
                Text(
                  'Total pour $dureeAnnees ${dureeAnnees == 1 ? 'an' : 'ans'} : ${formatFcfa(totalAffiche)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'La remise de durée est déjà incluse dans le total affiché.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SectionTitle(title: 'Code promo', taille: 15),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Champ compact à hauteur fixe : sans elle le champ
                // s'étirait en une grande boîte blanche vide, sans
                // libellé visible, et le bouton Appliquer sortait
                // de l'écran. Le titre de section « Code promo »
                // sert déjà de libellé, le champ ne garde que
                // l'exemple en indice.
                SizedBox(
                  height: 56,
                  child: Row(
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
                              vertical: 12,
                            ),
                          ),
                          textCapitalization: TextCapitalization.characters,
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: envoiPromo ? null : onAppliquer,
                        style: FilledButton.styleFrom(
                          backgroundColor: PaletteAdmin.or,
                          foregroundColor: PaletteAdmin.violet,
                        ),
                        child: const Text(
                          'Appliquer',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
                if (promoValidee != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Code ${promoValidee!.code} appliqué : '
                    '${formatFcfa(promoValidee!.totalAvant)} → '
                    '${formatFcfa(promoValidee!.totalApres)}.',
                    style: const TextStyle(fontSize: 16),
                  ),
                  Text(
                    'Réduction : ${formatFcfa(promoValidee!.totalAvant - promoValidee!.totalApres)}',
                    style: const TextStyle(fontSize: 14),
                  ),
                  TextButton(
                    key: const Key('retirer-promo'),
                    onPressed: onRetirerPromo,
                    child: const Text('Retirer le code'),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'La réduction dépend du code.',
                  style: TextStyle(fontSize: 12.5),
                ),
                const Text(
                  'Codes promo réservés au lancement, avec une date de fin.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Encadré IMPORTANT violet #2D0A5E et or (maquette, écran
        // 13, restes web21).
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: PaletteAdmin.violet,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PaletteAdmin.or, width: 1.5),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'IMPORTANT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: PaletteAdmin.or,
                ),
              ),
              SizedBox(height: 7),
              Text(
                'À l’expiration, l’application passe en lecture seule, toutes les fonctionnalités s’interrompent automatiquement.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 7),
              Text(
                'Rappels avant l’expiration, puis 30 jours de grâce '
                'avant la lecture seule.',
                style: TextStyle(fontSize: 12.5, color: PaletteEsc.surface),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onRenouveler,
          style: FilledButton.styleFrom(
            backgroundColor: PaletteAdmin.or,
            foregroundColor: PaletteAdmin.violet,
          ),
          child: const Text(
            'Renouveler mon abonnement',
            style: TextStyle(fontSize: 13.5),
          ),
        ),
        const SizedBox(height: 16),
        if (estMere) ...[
          // Lien « Voir la vue d'une annexe » retiré (maquette, écran
          // 13 ; audit : Axel l'a supprimé). L'annexe voit sa propre
          // vue automatiquement (abonnement.estAnnexe), sans passer
          // par un lien depuis l'écran mère.
          const Text(
            'Une annexe voit un écran différent, sans paiement.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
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
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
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
          ],
        ),
      ),
    );
  }
}
