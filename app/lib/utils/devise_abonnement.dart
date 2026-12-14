import 'organes_eglise.dart';

/// Devise abonnement verrouillée au pays choisi à l'inscription.
/// Aucun choix libre ensuite. Le tarif de base reste en FCFA.
/// L'affichage convertit au taux du jour, source nommée.
/// Sans taux réel, aucun montant converti n'est affiché.

/// Pays FCFA zone CEMAC, code XAF. Autres FCFA, code XOF.
const Set<String> paysXaf = {'CM', 'GA', 'CG', 'TD', 'GQ', 'CF'};

/// Devise d'affichage verrouillée.
/// Priorité au pays d'inscription, sinon devise déjà stockée.
String deviseVerrouillee({String? paysIso, String? deviseStockee}) {
  final pays = paysIso?.trim().toUpperCase() ?? '';
  final parPays = deviseParPays[pays];
  if (parPays != null) return parPays;
  final stockee = deviseStockee?.trim().toUpperCase() ?? '';
  return stockee.isEmpty ? 'FCFA' : stockee;
}

/// Code ISO pour l'API de taux. FCFA devient XOF ou XAF selon pays.
String codeIsoDevise(String devise, {String? paysIso}) {
  final d = devise.trim().toUpperCase();
  if (d == 'FCFA') {
    return paysXaf.contains(paysIso?.trim().toUpperCase()) ? 'XAF' : 'XOF';
  }
  return d;
}

/// Vrai si affichage déjà en FCFA, aucune conversion requise.
bool estFcfa(String devise) =>
    devise.trim().toUpperCase() == 'FCFA' ||
    devise.trim().toUpperCase() == 'XOF' ||
    devise.trim().toUpperCase() == 'XAF';

/// Montant converti, arrondi au centime. Taux réel requis.
double convertirFcfa(int montantFcfa, double taux) =>
    (montantFcfa * taux * 100).round() / 100;

/// Format montant devise, espaces milliers, virgule décimale.
String formatMontantDevise(double montant, String devise) {
  final negatif = montant < 0;
  final fixe = montant.abs().toStringAsFixed(2);
  final parties = fixe.split('.');
  final entier = parties[0];
  final buffer = StringBuffer();
  for (var i = 0; i < entier.length; i++) {
    if (i > 0 && (entier.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(entier[i]);
  }
  final decimales = parties[1] == '00' ? '' : ',${parties[1]}';
  return '${negatif ? '-' : ''}$buffer$decimales $devise';
}

/// Ligne facture devise pays, total figé stocké serveur.
/// Retourne null si la facture ancienne ne porte que le FCFA.
String? ligneFactureDevise(Map<String, dynamic> facture) {
  final devise = facture['devise'] as String?;
  final montant = (facture['montant_devise'] as num?)?.toDouble();
  if (devise == null || montant == null) return null;
  return formatMontantDevise(montant, devise);
}

/// Ligne reçu CAD, PayPal seulement, montant réel stocké serveur.
String? ligneRecuCad(Map<String, dynamic> facture) {
  final moyen = (facture['moyen_paiement'] as String?)?.toLowerCase() ?? '';
  final recu = (facture['montant_recu_cad'] as num?)?.toDouble();
  if (!moyen.contains('paypal') || recu == null) return null;
  return 'Reçu PayPal : ${formatMontantDevise(recu, 'CAD')}';
}
