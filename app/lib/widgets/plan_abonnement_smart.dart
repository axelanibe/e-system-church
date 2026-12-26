import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/abonnement.dart';
import '../utils/format.dart';

String nombreEspace(int? n) =>
    n == null
        ? 'Sur mesure'
        : n.toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => ' ',
        );
String stockageLisible(int? octets) {
  if (octets == null) return 'Sur mesure';
  final go = octets / (1024 * 1024 * 1024);
  return go < 1 ? '${(go * 1024).round()} Mo' : '${go.round()} Go';
}

class PlanAbonnementSmart extends StatelessWidget {
  final PlanAbonnement? actuel;
  final PlanAbonnement? recommande;
  final UsageAbonnement? usage;
  final List<PlanAbonnement> plans;
  final String? planChoisi;
  final ValueChanged<String>? onChoisir;
  final bool afficherPrix;
  final String titrePlan;
  final String devise;
  const PlanAbonnementSmart({
    super.key,
    this.actuel,
    this.recommande,
    this.usage,
    this.plans = const [],
    this.planChoisi,
    this.onChoisir,
    this.afficherPrix = true,
    this.titrePlan = 'Plan actuel',
    this.devise = 'FCFA',
  });

  Widget _usage(
    String titre,
    int valeur,
    int? max, {
    String? valeurLibelle,
    String? maxLibelle,
  }) {
    final part = max == null || max == 0 ? 0.0 : (valeur / max).clamp(0.0, 1.0);
    final plein = max != null && max > 0 && valeur >= max;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${valeurLibelle ?? nombreEspace(valeur)} / ${maxLibelle ?? nombreEspace(max)}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: plein ? PaletteEsc.rouge : PaletteEsc.texte,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: part,
            minHeight: 7,
            borderRadius: BorderRadius.circular(99),
            backgroundColor: PaletteEsc.surface,
            color: plein ? PaletteEsc.rouge : PaletteEsc.bleu,
          ),
          if (plein)
            const Padding(
              padding: EdgeInsets.only(top: 5),
              child: Text(
                'Plafond atteint, ajouts verrouillés.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.rouge,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _comparer(BuildContext context) => showModalBottomSheet<void>(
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
                  'Comparer les forfaits',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final plan in plans.where(
                        (p) => p.code != 'gratuit',
                      ))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            plan.nom,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${nombreEspace(plan.membresMax)} membres · ${nombreEspace(plan.annexesMax)} annexes · ${stockageLisible(plan.stockageOctets)} inclus, packs payants ensuite${plan.publicationEnseignements ? ' · Enseignements' : ''}${devise == 'CAD' && afficherPrix ? ' · Taxes en sus' : ''}${plan.code == 'sur_mesure' && afficherPrix ? devise == 'CAD' ? ' · Million dès ${nombreEspace(plan.prixMillionCad)} CAD' : ' · Million dès ${formatFcfa(plan.prixMillionFcfa ?? 0)}' : ''}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (afficherPrix)
                                Text(
                                  devise == 'CAD'
                                      ? '${nombreEspace(plan.prixAnnuelCad)} CAD'
                                      : formatFcfa(plan.prixAnnuelFcfa),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              if (plan.code == planChoisi) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.check_circle,
                                  color: PaletteEsc.bleu,
                                  size: 22,
                                ),
                              ],
                            ],
                          ),
                          selected: plan.code == planChoisi,
                          onTap:
                              onChoisir == null
                                  ? null
                                  : () {
                                    onChoisir!(plan.code);
                                    Navigator.pop(ctx);
                                  },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
  );

  @override
  Widget build(BuildContext context) {
    final plan = actuel;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titrePlan,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        color: PaletteEsc.texteSecondaire,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      plan?.nom ?? 'Gratuit',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (plans.isNotEmpty && afficherPrix)
                TextButton(
                  onPressed: () => _comparer(context),
                  child: Text(onChoisir == null ? 'Comparer' : 'Changer'),
                ),
            ],
          ),
          if (usage != null) ...[
            _usage('Membres', usage!.membres, plan?.membresMax),
            _usage('Annexes', usage!.annexes, plan?.annexesMax),
            _usage(
              'Stockage',
              usage!.stockageOctets,
              plan?.stockageOctets,
              valeurLibelle: stockageLisible(usage!.stockageOctets),
              maxLibelle: stockageLisible(plan?.stockageOctets),
            ),
          ],
          if (recommande != null && recommande!.code != plan?.code)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  const Icon(Icons.star, color: PaletteEsc.bleu, size: 19),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Recommandé, ${recommande!.nom}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleuFonce,
                      ),
                    ),
                  ),
                  if (onChoisir != null)
                    TextButton(
                      onPressed: () => onChoisir!(recommande!.code),
                      child: const Text('Adopter'),
                    ),
                ],
              ),
            ),
          if (plan?.code == 'gratuit')
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                '50 membres maximum. Publication des enseignements fermée.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  color: PaletteEsc.texteSecondaire,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class PlanIosGratuit extends StatelessWidget {
  final Abonnement abonnement;
  const PlanIosGratuit({super.key, required this.abonnement});
  @override
  Widget build(BuildContext context) {
    final gratuit =
        abonnement.plans.where((p) => p.code == 'gratuit').firstOrNull;
    final anterieur =
        abonnement.planCode != 'gratuit' && abonnement.statut != 'gratuit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanAbonnementSmart(
          actuel: gratuit,
          usage: anterieur ? null : abonnement.usage,
          afficherPrix: false,
          titrePlan: 'Forfait de base',
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            anterieur
                ? 'Votre accès continue sur cet appareil. Votre abonnement en cours peut continuer à être utilisé.'
                : 'Forfait de base gratuit, 50 membres maximum.',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Durée segmentée unique, 1 an, 3 ans, 10 ans.
/// Une seule durée sélectionnée, aucun empilement de cartes.
class DureeSegmentee extends StatelessWidget {
  final int duree;
  final ValueChanged<int> onChoisir;
  final Key cle;
  const DureeSegmentee({
    super.key,
    required this.duree,
    required this.onChoisir,
    this.cle = const Key('duree-segmentee'),
  });

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<int>(
      key: cle,
      segments: const [
        ButtonSegment(value: 1, label: Text('1 an')),
        ButtonSegment(value: 3, label: Text('3 ans')),
        ButtonSegment(value: 10, label: Text('10 ans')),
      ],
      selected: {duree},
      onSelectionChanged: (choix) => onChoisir(choix.first),
      showSelectedIcon: true,
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(44, 48),
        selectedBackgroundColor: PaletteEsc.bleu,
        selectedForegroundColor: PaletteEsc.blanc,
        foregroundColor: PaletteEsc.texte,
        backgroundColor: PaletteEsc.blanc,
        side: const BorderSide(color: PaletteEsc.ligne),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
