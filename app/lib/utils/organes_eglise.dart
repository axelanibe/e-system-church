/// Organes réels d'une église, catalogue de départ validé par Axel
/// le 13 décembre 2026. Départements nommés en première rangée,
/// Son intégré au Musical et choral, jamais séparé. Chaque église
/// crée ensuite ses propres départements, familles et tribus.
const Map<String, List<String>> organesParGroupe = {
  'Gouvernance': ['Conseil de l’église', 'Collège pastoral', 'Secrétariat'],
  'Vie de l’église': [
    'Écodim',
    'Jeunesse',
    'Musical et choral',
    'Accueil',
    'Prière et intercession',
    'Évangélisation et missions',
  ],
  'Service': [
    'Département social',
    'Département financier',
    'Formation biblique',
    'Femmes, hommes et familles',
    'Logistique et patrimoine',
    'Communication et médias',
  ],
};

const List<String> organesParDefaut = [
  'Conseil de l’église',
  'Collège pastoral',
  'Secrétariat',
  'Écodim',
  'Jeunesse',
  'Musical et choral',
  'Accueil',
  'Prière et intercession',
  'Évangélisation et missions',
  'Département social',
  'Département financier',
  'Formation biblique',
  'Femmes, hommes et familles',
  'Logistique et patrimoine',
  'Communication et médias',
];

String? groupeOrgane(String nom) {
  for (final e in organesParGroupe.entries) {
    if (e.value.contains(nom)) return e.key;
  }
  return null;
}

/// Filtre intelligent : un choix retire les autres options,
/// puce retirable, Filtrer rouvre les choix.
class FiltreIntelligent {
  final String? choix;
  const FiltreIntelligent([this.choix]);
  bool get actif => choix != null;
  FiltreIntelligent choisir(String valeur) => FiltreIntelligent(valeur);
  FiltreIntelligent retirer() => const FiltreIntelligent();
  List<String> optionsVisibles(List<String> toutes) =>
      actif ? const [] : toutes;
}

/// Lien d'invitation ciblée département, famille, tribu, cellule.
String lienInvitationGroupe({
  required String codeFidele,
  required String typeGroupe,
  required String nomGroupe,
}) {
  final slug = nomGroupe
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return 'https://e-system-church-web.onrender.com/app/i/$codeFidele/$typeGroupe/$slug';
}

enum TypeCodeEntree { fidele, annexe, eglise, inconnu }

/// Code intelligent à l'entrée, un seul champ.
TypeCodeEntree typeCodeEntree(String brut) {
  final code = brut.trim().toUpperCase();
  if (RegExp(r'^(ESC-F|CEL|ASS|MOV)-[A-Z][A-Z0-9]{5}$').hasMatch(code) ||
      RegExp(r'^ESC-F-[A-Z0-9]{4,}$').hasMatch(code)) {
    return TypeCodeEntree.fidele;
  }
  if (RegExp(r'^ESC-T-[A-Z0-9]{4,}$').hasMatch(code)) {
    return TypeCodeEntree.annexe;
  }
  if (RegExp(r'^(ESC|CEL|ASS|MOV)-[A-Z0-9]{4,}$').hasMatch(code)) {
    return TypeCodeEntree.eglise;
  }
  return TypeCodeEntree.inconnu;
}

/// Nom affiché : temple jusqu'à 24 caractères, au-delà choix de
/// l'église, abréviation par défaut.
String nomAfficheEglise({
  required String nomComplet,
  String? nomTemple,
  String? templeReduit,
  String? abreviation,
  bool prefereTempleReduit = false,
}) {
  final temple = (nomTemple ?? '').trim();
  if (temple.isNotEmpty && temple.length <= 24) return temple;
  if (temple.length > 24) {
    if (prefereTempleReduit && (templeReduit ?? '').trim().isNotEmpty) {
      return templeReduit!.trim();
    }
    if ((abreviation ?? '').trim().isNotEmpty) return abreviation!.trim();
    if ((templeReduit ?? '').trim().isNotEmpty) return templeReduit!.trim();
  }
  return nomComplet;
}

/// Types de contribution, liste de choix à l'enregistrement.
const Map<String, String> typesContribution = {
  'dime': 'Dîme',
  'offrande': 'Offrande',
  'don': 'Don',
  'engagement': 'Engagement',
  'appel_fonds': 'Appel de fonds',
  'cotisation': 'Cotisation',
  'don_nature': 'Don en nature',
};

const Map<String, String> lieuxCollecte = {
  'culte': 'Culte',
  'cellule': 'Cellule',
  'campagne': 'Campagne d’évangélisation',
  'bureau': 'Bureau',
  'autre': 'Autre',
};

/// Devise proposée selon le pays, modifiable par l'église.
const Map<String, String> deviseParPays = {
  'CI': 'FCFA', 'SN': 'FCFA', 'ML': 'FCFA', 'BF': 'FCFA', 'NE': 'FCFA',
  'TG': 'FCFA', 'BJ': 'FCFA', 'GW': 'FCFA', 'CM': 'FCFA', 'GA': 'FCFA',
  'CG': 'FCFA', 'TD': 'FCFA', 'GQ': 'FCFA', 'CF': 'FCFA',
  'FR': 'EUR', 'BE': 'EUR', 'DE': 'EUR', 'ES': 'EUR', 'IT': 'EUR',
  'CA': 'CAD', 'US': 'USD', 'GB': 'GBP', 'CH': 'CHF', 'CD': 'CDF',
  'GN': 'GNF', 'GH': 'GHS', 'NG': 'NGN', 'MA': 'MAD', 'DZ': 'DZD',
  'TN': 'TND', 'HT': 'HTG', 'MG': 'MGA', 'AO': 'AOA', 'MZ': 'MZN',
  'ZA': 'ZAR', 'KE': 'KES', 'TZ': 'TZS', 'UG': 'UGX', 'RW': 'RWF',
  'ET': 'ETB', 'EG': 'EGP', 'AU': 'AUD', 'NZ': 'NZD', 'JP': 'JPY',
  'CN': 'CNY', 'IN': 'INR', 'BR': 'BRL', 'MX': 'MXN', 'AR': 'ARS',
  'CL': 'CLP', 'CO': 'COP', 'PE': 'PEN', 'PT': 'EUR', 'NL': 'EUR',
  'LU': 'EUR', 'IE': 'EUR', 'AT': 'EUR', 'GR': 'EUR', 'PL': 'PLN',
  'SE': 'SEK', 'NO': 'NOK', 'DK': 'DKK', 'TR': 'TRY', 'AE': 'AED',
  'SA': 'SAR', 'IL': 'ILS', 'KR': 'KRW', 'SG': 'SGD', 'MY': 'MYR',
  'ID': 'IDR', 'TH': 'THB', 'VN': 'VND', 'PH': 'PHP', 'PK': 'PKR',
  'BD': 'BDT', 'LK': 'LKR', 'NP': 'NPR', 'UA': 'UAH', 'RU': 'RUB',
};
