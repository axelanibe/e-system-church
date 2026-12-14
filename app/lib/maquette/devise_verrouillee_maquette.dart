import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../utils/organes_eglise.dart';
import '../widgets/selecteur_indicatif_pays.dart';

/// Devise verrouillée par le pays d'inscription.
///
/// Aucun choix libre. Le pays stocké décide de la monnaie des
/// finances, du rapport, du prix d'abonnement et des factures.
/// Le prix de base reste en FCFA. La conversion utilise le taux
/// du jour fourni au paiement, jamais un taux inventé ici.
class DeviseVerrouilleeMaquette {
  final String paysIso;
  final String code;
  final String libelle;

  const DeviseVerrouilleeMaquette({
    required this.paysIso,
    required this.code,
    required this.libelle,
  });

  static const _xof = {'CI', 'SN', 'ML', 'BF', 'NE', 'TG', 'BJ', 'GW'};
  static const _xaf = {'CM', 'GA', 'CG', 'TD', 'GQ', 'CF'};

  /// Devise du pays, null si le pays est inconnu de la table.
  static DeviseVerrouilleeMaquette? pourPays(String? paysIso) {
    final iso = (paysIso ?? '').trim().toUpperCase();
    if (iso.isEmpty) return null;
    if (_xof.contains(iso)) {
      return DeviseVerrouilleeMaquette(
        paysIso: iso,
        code: 'XOF',
        libelle: 'FCFA',
      );
    }
    if (_xaf.contains(iso)) {
      return DeviseVerrouilleeMaquette(
        paysIso: iso,
        code: 'XAF',
        libelle: 'FCFA',
      );
    }
    final code = deviseParPays[iso];
    if (code == null || code == 'FCFA') return null;
    return DeviseVerrouilleeMaquette(paysIso: iso, code: code, libelle: code);
  }

  /// Code affiché dans les finances. Repli honnête sur la devise
  /// stockée seulement si le pays est inconnu de la table.
  static String codeAffiche(String? paysIso, String? deviseStockee) {
    final verrouillee = pourPays(paysIso);
    if (verrouillee != null) return verrouillee.libelle;
    final stockee = (deviseStockee ?? '').trim().toUpperCase();
    return stockee.isEmpty ? 'FCFA' : stockee;
  }

  bool get estFcfa => code == 'XOF' || code == 'XAF';

  String get nomPays => indicatifParIso(paysIso).nom;

  @override
  bool operator ==(Object other) =>
      other is DeviseVerrouilleeMaquette &&
      other.paysIso == paysIso &&
      other.code == code;

  @override
  int get hashCode => Object.hash(paysIso, code);
}

/// Prix d'abonnement converti et figé au paiement.
///
/// [tauxJour] vaut le nombre d'unités de la devise du pays pour
/// 1 FCFA, au jour du paiement. [tauxCad] vaut le nombre de CAD
/// pour 1 FCFA, au même jour, pour le montant PayPal. Sans taux
/// fourni, aucun total converti n'est produit.
class PrixAbonnementMaquette {
  final int montantBaseFcfa;
  final DeviseVerrouilleeMaquette devise;
  final double? tauxJour;
  final double? tauxCad;
  final DateTime? dateTaux;

  const PrixAbonnementMaquette({
    required this.montantBaseFcfa,
    required this.devise,
    this.tauxJour,
    this.tauxCad,
    this.dateTaux,
  });

  static const _sansCentimes = {
    'XOF',
    'XAF',
    'JPY',
    'KRW',
    'VND',
    'CLP',
    'UGX',
    'RWF',
  };

  static double _arrondir(double valeur, String code) {
    if (_sansCentimes.contains(code)) return valeur.roundToDouble();
    return (valeur * 100).roundToDouble() / 100;
  }

  /// Total dans la devise du pays. FCFA, le total de base.
  /// Autre devise, null tant que le taux du jour est absent.
  double? get totalDevise {
    if (devise.estFcfa) return montantBaseFcfa.toDouble();
    final taux = tauxJour;
    if (taux == null || taux <= 0) return null;
    return _arrondir(montantBaseFcfa * taux, devise.code);
  }

  /// Montant CAD du paiement PayPal, null sans taux du jour.
  /// Pays CAD, le total devise est déjà le montant PayPal.
  double? get totalCadPaypal {
    if (devise.code == 'CAD') return totalDevise;
    final taux = tauxCad;
    if (taux == null || taux <= 0) return null;
    return _arrondir(montantBaseFcfa * taux, 'CAD');
  }

  bool get tauxManquant => !devise.estFcfa && totalDevise == null;

  /// Instantané figé à graver sur la facture au paiement.
  Map<String, dynamic> versFacture() => {
    'montant_base_fcfa': montantBaseFcfa,
    'devise_pays': devise.code,
    'pays_inscription': devise.paysIso,
    'taux_jour': tauxJour,
    'total_devise': totalDevise,
    'montant_cad_paypal': totalCadPaypal,
    'date_taux': dateTaux?.toIso8601String(),
  };

  /// Relecture d'une facture figée, champs serveur ou locaux.
  static PrixAbonnementMaquette? depuisFacture(
    Map<String, dynamic> facture, {
    String? paysIsoRepli,
  }) {
    final devise = DeviseVerrouilleeMaquette.pourPays(
      (facture['pays_inscription'] as String?) ?? paysIsoRepli,
    );
    if (devise == null) return null;
    return PrixAbonnementMaquette(
      montantBaseFcfa:
          (facture['montant_base_fcfa'] as num?)?.toInt() ??
          (facture['montant_fcfa'] as num?)?.toInt() ??
          0,
      devise: devise,
      tauxJour: (facture['taux_jour'] as num?)?.toDouble(),
      tauxCad: (facture['taux_cad'] as num?)?.toDouble(),
      dateTaux: DateTime.tryParse('${facture['date_taux'] ?? ''}'),
    );
  }
}

/// Montant groupé, virgule décimale, code ou libellé en suffixe.
String formatMontantDeviseMaquette(num montant, String devise) {
  final entier = montant.truncate();
  final centimes = ((montant.abs() - entier.abs()) * 100).round();
  final chiffres = entier.abs().toString();
  final tampon = StringBuffer();
  for (var i = 0; i < chiffres.length; i++) {
    if (i > 0 && (chiffres.length - i) % 3 == 0) tampon.write(' ');
    tampon.write(chiffres[i]);
  }
  final signe = montant < 0 ? '-' : '';
  final decimales = centimes == 0
      ? ''
      : ',${centimes.toString().padLeft(2, '0')}';
  return '$signe$tampon$decimales $devise';
}

/// Ligne verrouillée, devise du pays d'inscription, aucun champ.
class DeviseVerrouilleeLigneMaquette extends StatelessWidget {
  final String? paysIso;

  const DeviseVerrouilleeLigneMaquette({super.key, required this.paysIso});

  @override
  Widget build(BuildContext context) {
    final devise = DeviseVerrouilleeMaquette.pourPays(paysIso);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: PaletteEsc.surface,
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: IconeLucide(
                nom: 'lock',
                taille: 22,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  devise == null
                      ? 'Devise du pays d’inscription'
                      : '${devise.nomPays}, ${devise.libelle} (${devise.code})',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Monnaie du pays d’inscription. Finances, rapport, abonnement et factures.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.28,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: PaletteEsc.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeLucide(nom: 'lock', taille: 14, couleur: PaletteEsc.bleu),
                SizedBox(width: 4),
                Text(
                  'Verrouillé',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleu,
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
