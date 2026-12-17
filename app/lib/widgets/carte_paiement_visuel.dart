import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Carte enregistrée, affichage seulement. Marque, quatre
/// derniers chiffres, expiration MM/AA. Aucun numéro complet.
class CartePaiementInfo {
  final String id;
  final String marque;
  final String derniersQuatre;
  final String expiration;

  const CartePaiementInfo({
    required this.id,
    required this.marque,
    required this.derniersQuatre,
    required this.expiration,
  });

  factory CartePaiementInfo.depuisJson(Map<String, dynamic> json) {
    String texte(List<String> cles) {
      for (final cle in cles) {
        final valeur = json[cle];
        if (valeur != null && '$valeur'.trim().isNotEmpty) {
          return '$valeur'.trim();
        }
      }
      return '';
    }

    final mois = texte(['exp_mois', 'expiry_month', 'expiration_mois']);
    final annee = texte(['exp_annee', 'expiry_year', 'expiration_annee']);
    var expiration = texte(['expiration', 'expiry', 'expire']);
    if (expiration.isEmpty && mois.isNotEmpty && annee.isNotEmpty) {
      final mm = mois.padLeft(2, '0');
      final aa = annee.length > 2 ? annee.substring(annee.length - 2) : annee;
      expiration = '$mm/$aa';
    }
    final marqueBrute = texte(['marque', 'brand', 'reseau']);
    return CartePaiementInfo(
      id: texte(['id', 'carte_id', 'payment_token_id']),
      marque: _marqueLisible(marqueBrute),
      derniersQuatre: texte([
        'derniers_quatre',
        'last4',
        'last_4',
        'quatre_derniers',
      ]),
      expiration: expiration,
    );
  }

  static String _marqueLisible(String marque) {
    final bas = marque.toLowerCase().replaceAll('_', ' ').trim();
    return switch (bas) {
      'visa' => 'Visa',
      'mastercard' || 'master card' => 'Mastercard',
      'amex' || 'american express' => 'Amex',
      'discover' => 'Discover',
      '' => 'Carte',
      _ => '${bas[0].toUpperCase()}${bas.substring(1)}',
    };
  }

  String get libelle =>
      derniersQuatre.isEmpty ? marque : '$marque •••• $derniersQuatre';
}

/// Ligne carte maquette. Fond blanc ou surface, hauteur
/// minimum 60, icône dans cercle 40, coche bleue si choisie.
class CartePaiementLigne extends StatelessWidget {
  final CartePaiementInfo carte;
  final Color fond;
  final bool choisie;
  final bool montrerChoix;
  final VoidCallback? onTap;

  const CartePaiementLigne({
    super.key,
    required this.carte,
    required this.fond,
    this.choisie = false,
    this.montrerChoix = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: choisie ? PaletteEsc.bleu : PaletteEsc.ligne,
          width: choisie ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: PaletteEsc.bleuPale,
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: IconeLucide(
                nom: 'credit-card',
                taille: 20,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  carte.libelle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                if (carte.expiration.isNotEmpty)
                  Text(
                    'Expire ${carte.expiration}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
              ],
            ),
          ),
          if (montrerChoix)
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: choisie ? PaletteEsc.bleu : PaletteEsc.blanc,
                shape: BoxShape.circle,
                border: Border.all(
                  color: choisie ? PaletteEsc.bleu : PaletteEsc.bordure,
                  width: 2,
                ),
              ),
              child:
                  choisie
                      ? const Center(
                        child: IconeLucide(
                          nom: 'check',
                          taille: 14,
                          couleur: PaletteEsc.blanc,
                        ),
                      )
                      : null,
            ),
        ],
      ),
    );
    if (onTap == null) return contenu;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: contenu,
      ),
    );
  }
}
