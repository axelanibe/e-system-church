import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/enseignement_audio.dart';
import '../utils/devise_abonnement.dart';
import '../utils/format.dart';
import 'plan_abonnement_smart.dart';

/// Sélection pack d'espace, design cartes actuel gardé.
/// Sélection unique, aucun pack par défaut, retoucher
/// désélectionne. Aucun paiement séparé depuis la sélection,
/// le pack part dans la facture abonnement ou Offrir.
/// Durée du pack visible seulement quand un pack est choisi.
class PackEspaceSelection extends StatelessWidget {
  final List<PackCatalogue> catalogue;
  final int? tailleChoisieGo;
  final int dureePackAnnees;
  final ValueChanged<PackCatalogue?> onChoisir;
  final ValueChanged<int> onDureePack;

  const PackEspaceSelection({
    super.key,
    required this.catalogue,
    required this.tailleChoisieGo,
    required this.dureePackAnnees,
    required this.onChoisir,
    required this.onDureePack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final pack in catalogue) _carte(pack)],
          ),
        ),
        if (tailleChoisieGo != null) ...[
          const SizedBox(height: 12),
          const Text(
            'Durée du pack',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 8),
          DureeSegmentee(
            cle: const Key('duree-pack-segmentee'),
            duree: dureePackAnnees,
            onChoisir: onDureePack,
          ),
        ],
      ],
    );
  }

  Widget _carte(PackCatalogue pack) {
    final choisi = pack.tailleGo == tailleChoisieGo;
    void basculer() {
      if (!pack.prixConfigure) return;
      onChoisir(choisi ? null : pack);
    }

    return Container(
      key: Key('carte-pack-${pack.tailleGo}'),
      width: 164,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: choisi ? PaletteEsc.bleu : PaletteEsc.ligne,
          width: choisi ? 2 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: pack.prixConfigure ? basculer : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pack ${pack.tailleGo} Go',
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Espace partagé',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  pack.prixConfigure ? pack.prixLisible : 'À configurer',
                  maxLines: 2,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    color: PaletteEsc.bleuFonce,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: Key('choisir-pack-${pack.tailleGo}'),
                  onPressed: pack.prixConfigure ? basculer : null,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        choisi ? PaletteEsc.bleuFonce : PaletteEsc.bleu,
                    minimumSize: const Size(44, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    choisi ? 'Choisi' : 'Choisir',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lignes récapitulatif séparées, abonnement, pack, total.
/// Promo déjà appliquée au seul montant abonnement reçu.
/// Catalogue FCFA, XOF ou XAF, pack exact prix annuel fois
/// durée. Autre devise, aucune conversion inventée, total
/// exact serveur à l'aperçu avant paiement, libellé court.
/// [montantPackFcfaExact] vient d'une facture en attente ou
/// de l'aperçu serveur, il prime sur le calcul catalogue.
List<({String libelle, String valeur})> lignesRecapAbonnementPack({
  required String libelleAbonnement,
  required int montantAbonnementFcfa,
  required PackCatalogue pack,
  required int dureePackAnnees,
  int? montantPackFcfaExact,
  String Function(int montantFcfa) formatAbonnement = formatFcfa,
}) {
  final montantPackFcfa =
      montantPackFcfaExact ?? pack.montantFcfaDuree(dureePackAnnees);
  final String valeurPack;
  if (montantPackFcfa != null) {
    valeurPack = formatFcfa(montantPackFcfa);
  } else {
    final montantCatalogue = pack.montantCatalogueDuree(dureePackAnnees);
    valeurPack =
        montantCatalogue == null
            ? 'À configurer'
            : formatMontantDevise(
              montantCatalogue.toDouble(),
              pack.prixDevise ?? '',
            );
  }
  return [
    (
      libelle: libelleAbonnement,
      valeur: formatAbonnement(montantAbonnementFcfa),
    ),
    (
      libelle:
          'Pack ${pack.tailleGo} Go, '
          '$dureePackAnnees ${dureePackAnnees == 1 ? 'an' : 'ans'}',
      valeur: valeurPack,
    ),
    (
      libelle: 'Total',
      valeur:
          montantPackFcfa == null
              ? 'Total exact à l’aperçu'
              : formatAbonnement(montantAbonnementFcfa + montantPackFcfa),
    ),
  ];
}

/// Affichage sobre des lignes récapitulatif.
class LignesRecapPack extends StatelessWidget {
  final List<({String libelle, String valeur})> lignes;
  const LignesRecapPack({super.key, required this.lignes});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < lignes.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    lignes[i].libelle,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight:
                          i == lignes.length - 1
                              ? FontWeight.w800
                              : FontWeight.w600,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    lignes[i].valeur,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color:
                          i == lignes.length - 1
                              ? PaletteEsc.bleuFonce
                              : PaletteEsc.texte,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
