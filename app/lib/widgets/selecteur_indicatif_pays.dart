import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../utils/organes_eglise.dart';
import '../utils/villes_pays.dart';

/// Un pays et son indicatif téléphonique international.
class IndicatifPays {
  const IndicatifPays(this.iso, this.nom, this.indicatif);

  /// Code ISO 3166-1 alpha-2, il identifie le pays dans la liste.
  final String iso;

  /// Nom du pays, en français.
  final String nom;

  /// Indicatif international, « +225 » par exemple.
  final String indicatif;
}

/// Liste unique des indicatifs pays, partagée par la connexion et
/// les deux inscriptions : un seul endroit à mettre à jour. La Côte
/// d’Ivoire est en tête, c’est la valeur de départ partout ; la
/// suite est par ordre alphabétique du nom français.
const List<IndicatifPays> indicatifsPays = [
  IndicatifPays('CI', 'Côte d’Ivoire', '+225'),
  IndicatifPays('AF', 'Afghanistan', '+93'),
  IndicatifPays('ZA', 'Afrique du Sud', '+27'),
  IndicatifPays('AL', 'Albanie', '+355'),
  IndicatifPays('DZ', 'Algérie', '+213'),
  IndicatifPays('DE', 'Allemagne', '+49'),
  IndicatifPays('AD', 'Andorre', '+376'),
  IndicatifPays('AO', 'Angola', '+244'),
  IndicatifPays('AG', 'Antigua-et-Barbuda', '+1'),
  IndicatifPays('SA', 'Arabie saoudite', '+966'),
  IndicatifPays('AR', 'Argentine', '+54'),
  IndicatifPays('AM', 'Arménie', '+374'),
  IndicatifPays('AU', 'Australie', '+61'),
  IndicatifPays('AT', 'Autriche', '+43'),
  IndicatifPays('AZ', 'Azerbaïdjan', '+994'),
  IndicatifPays('BS', 'Bahamas', '+1'),
  IndicatifPays('BH', 'Bahreïn', '+973'),
  IndicatifPays('BD', 'Bangladesh', '+880'),
  IndicatifPays('BB', 'Barbade', '+1'),
  IndicatifPays('BE', 'Belgique', '+32'),
  IndicatifPays('BZ', 'Belize', '+501'),
  IndicatifPays('BJ', 'Bénin', '+229'),
  IndicatifPays('BT', 'Bhoutan', '+975'),
  IndicatifPays('BY', 'Biélorussie', '+375'),
  IndicatifPays('MM', 'Birmanie', '+95'),
  IndicatifPays('BO', 'Bolivie', '+591'),
  IndicatifPays('BA', 'Bosnie-Herzégovine', '+387'),
  IndicatifPays('BW', 'Botswana', '+267'),
  IndicatifPays('BR', 'Brésil', '+55'),
  IndicatifPays('BN', 'Brunei', '+673'),
  IndicatifPays('BG', 'Bulgarie', '+359'),
  IndicatifPays('BF', 'Burkina Faso', '+226'),
  IndicatifPays('BI', 'Burundi', '+257'),
  IndicatifPays('KH', 'Cambodge', '+855'),
  IndicatifPays('CM', 'Cameroun', '+237'),
  IndicatifPays('CA', 'Canada', '+1'),
  IndicatifPays('CV', 'Cap-Vert', '+238'),
  IndicatifPays('CF', 'Centrafrique', '+236'),
  IndicatifPays('CL', 'Chili', '+56'),
  IndicatifPays('CN', 'Chine', '+86'),
  IndicatifPays('CY', 'Chypre', '+357'),
  IndicatifPays('CO', 'Colombie', '+57'),
  IndicatifPays('KM', 'Comores', '+269'),
  IndicatifPays('CG', 'Congo', '+242'),
  IndicatifPays('CD', 'Congo (RDC)', '+243'),
  IndicatifPays('KP', 'Corée du Nord', '+850'),
  IndicatifPays('KR', 'Corée du Sud', '+82'),
  IndicatifPays('CR', 'Costa Rica', '+506'),
  IndicatifPays('HR', 'Croatie', '+385'),
  IndicatifPays('CU', 'Cuba', '+53'),
  IndicatifPays('DK', 'Danemark', '+45'),
  IndicatifPays('DJ', 'Djibouti', '+253'),
  IndicatifPays('DM', 'Dominique', '+1'),
  IndicatifPays('EG', 'Égypte', '+20'),
  IndicatifPays('AE', 'Émirats arabes unis', '+971'),
  IndicatifPays('EC', 'Équateur', '+593'),
  IndicatifPays('ER', 'Érythrée', '+291'),
  IndicatifPays('ES', 'Espagne', '+34'),
  IndicatifPays('EE', 'Estonie', '+372'),
  IndicatifPays('SZ', 'Eswatini', '+268'),
  IndicatifPays('US', 'États-Unis', '+1'),
  IndicatifPays('ET', 'Éthiopie', '+251'),
  IndicatifPays('FJ', 'Fidji', '+679'),
  IndicatifPays('FI', 'Finlande', '+358'),
  IndicatifPays('FR', 'France', '+33'),
  IndicatifPays('GA', 'Gabon', '+241'),
  IndicatifPays('GM', 'Gambie', '+220'),
  IndicatifPays('GE', 'Géorgie', '+995'),
  IndicatifPays('GH', 'Ghana', '+233'),
  IndicatifPays('GR', 'Grèce', '+30'),
  IndicatifPays('GD', 'Grenade', '+1'),
  IndicatifPays('GT', 'Guatemala', '+502'),
  IndicatifPays('GN', 'Guinée', '+224'),
  IndicatifPays('GW', 'Guinée-Bissau', '+245'),
  IndicatifPays('GQ', 'Guinée équatoriale', '+240'),
  IndicatifPays('GY', 'Guyana', '+592'),
  IndicatifPays('HT', 'Haïti', '+509'),
  IndicatifPays('HN', 'Honduras', '+504'),
  IndicatifPays('HU', 'Hongrie', '+36'),
  IndicatifPays('IN', 'Inde', '+91'),
  IndicatifPays('ID', 'Indonésie', '+62'),
  IndicatifPays('IQ', 'Irak', '+964'),
  IndicatifPays('IR', 'Iran', '+98'),
  IndicatifPays('IE', 'Irlande', '+353'),
  IndicatifPays('IS', 'Islande', '+354'),
  IndicatifPays('IL', 'Israël', '+972'),
  IndicatifPays('IT', 'Italie', '+39'),
  IndicatifPays('JM', 'Jamaïque', '+1'),
  IndicatifPays('JP', 'Japon', '+81'),
  IndicatifPays('JO', 'Jordanie', '+962'),
  IndicatifPays('KZ', 'Kazakhstan', '+7'),
  IndicatifPays('KE', 'Kenya', '+254'),
  IndicatifPays('KG', 'Kirghizistan', '+996'),
  IndicatifPays('KI', 'Kiribati', '+686'),
  IndicatifPays('KW', 'Koweït', '+965'),
  IndicatifPays('LA', 'Laos', '+856'),
  IndicatifPays('LS', 'Lesotho', '+266'),
  IndicatifPays('LV', 'Lettonie', '+371'),
  IndicatifPays('LB', 'Liban', '+961'),
  IndicatifPays('LR', 'Liberia', '+231'),
  IndicatifPays('LY', 'Libye', '+218'),
  IndicatifPays('LI', 'Liechtenstein', '+423'),
  IndicatifPays('LT', 'Lituanie', '+370'),
  IndicatifPays('LU', 'Luxembourg', '+352'),
  IndicatifPays('MG', 'Madagascar', '+261'),
  IndicatifPays('MY', 'Malaisie', '+60'),
  IndicatifPays('MW', 'Malawi', '+265'),
  IndicatifPays('MV', 'Maldives', '+960'),
  IndicatifPays('ML', 'Mali', '+223'),
  IndicatifPays('MT', 'Malte', '+356'),
  IndicatifPays('MA', 'Maroc', '+212'),
  IndicatifPays('MU', 'Maurice', '+230'),
  IndicatifPays('MR', 'Mauritanie', '+222'),
  IndicatifPays('MX', 'Mexique', '+52'),
  IndicatifPays('MD', 'Moldavie', '+373'),
  IndicatifPays('MC', 'Monaco', '+377'),
  IndicatifPays('MN', 'Mongolie', '+976'),
  IndicatifPays('ME', 'Monténégro', '+382'),
  IndicatifPays('MZ', 'Mozambique', '+258'),
  IndicatifPays('NA', 'Namibie', '+264'),
  IndicatifPays('NR', 'Nauru', '+674'),
  IndicatifPays('NP', 'Népal', '+977'),
  IndicatifPays('NI', 'Nicaragua', '+505'),
  IndicatifPays('NE', 'Niger', '+227'),
  IndicatifPays('NG', 'Nigeria', '+234'),
  IndicatifPays('NO', 'Norvège', '+47'),
  IndicatifPays('NZ', 'Nouvelle-Zélande', '+64'),
  IndicatifPays('OM', 'Oman', '+968'),
  IndicatifPays('UG', 'Ouganda', '+256'),
  IndicatifPays('UZ', 'Ouzbékistan', '+998'),
  IndicatifPays('PK', 'Pakistan', '+92'),
  IndicatifPays('PW', 'Palaos', '+680'),
  IndicatifPays('PS', 'Palestine', '+970'),
  IndicatifPays('PA', 'Panama', '+507'),
  IndicatifPays('PG', 'Papouasie-Nouvelle-Guinée', '+675'),
  IndicatifPays('PY', 'Paraguay', '+595'),
  IndicatifPays('NL', 'Pays-Bas', '+31'),
  IndicatifPays('PE', 'Pérou', '+51'),
  IndicatifPays('PH', 'Philippines', '+63'),
  IndicatifPays('PL', 'Pologne', '+48'),
  IndicatifPays('PT', 'Portugal', '+351'),
  IndicatifPays('QA', 'Qatar', '+974'),
  IndicatifPays('RO', 'Roumanie', '+40'),
  IndicatifPays('GB', 'Royaume-Uni', '+44'),
  IndicatifPays('RU', 'Russie', '+7'),
  IndicatifPays('RW', 'Rwanda', '+250'),
  IndicatifPays('KN', 'Saint-Christophe-et-Niévès', '+1'),
  IndicatifPays('LC', 'Sainte-Lucie', '+1'),
  IndicatifPays('SM', 'Saint-Marin', '+378'),
  IndicatifPays('VC', 'Saint-Vincent-et-les-Grenadines', '+1'),
  IndicatifPays('SB', 'Salomon', '+677'),
  IndicatifPays('SV', 'Salvador', '+503'),
  IndicatifPays('WS', 'Samoa', '+685'),
  IndicatifPays('ST', 'Sao Tomé-et-Principe', '+239'),
  IndicatifPays('SN', 'Sénégal', '+221'),
  IndicatifPays('RS', 'Serbie', '+381'),
  IndicatifPays('SC', 'Seychelles', '+248'),
  IndicatifPays('SL', 'Sierra Leone', '+232'),
  IndicatifPays('SG', 'Singapour', '+65'),
  IndicatifPays('SK', 'Slovaquie', '+421'),
  IndicatifPays('SI', 'Slovénie', '+386'),
  IndicatifPays('SO', 'Somalie', '+252'),
  IndicatifPays('SD', 'Soudan', '+249'),
  IndicatifPays('SS', 'Soudan du Sud', '+211'),
  IndicatifPays('LK', 'Sri Lanka', '+94'),
  IndicatifPays('SE', 'Suède', '+46'),
  IndicatifPays('CH', 'Suisse', '+41'),
  IndicatifPays('SR', 'Suriname', '+597'),
  IndicatifPays('SY', 'Syrie', '+963'),
  IndicatifPays('TJ', 'Tadjikistan', '+992'),
  IndicatifPays('TZ', 'Tanzanie', '+255'),
  IndicatifPays('TD', 'Tchad', '+235'),
  IndicatifPays('CZ', 'Tchéquie', '+420'),
  IndicatifPays('TH', 'Thaïlande', '+66'),
  IndicatifPays('TL', 'Timor-Leste', '+670'),
  IndicatifPays('TG', 'Togo', '+228'),
  IndicatifPays('TO', 'Tonga', '+676'),
  IndicatifPays('TT', 'Trinité-et-Tobago', '+1'),
  IndicatifPays('TN', 'Tunisie', '+216'),
  IndicatifPays('TM', 'Turkménistan', '+993'),
  IndicatifPays('TR', 'Turquie', '+90'),
  IndicatifPays('TV', 'Tuvalu', '+688'),
  IndicatifPays('UA', 'Ukraine', '+380'),
  IndicatifPays('UY', 'Uruguay', '+598'),
  IndicatifPays('VU', 'Vanuatu', '+678'),
  IndicatifPays('VA', 'Vatican', '+379'),
  IndicatifPays('VE', 'Venezuela', '+58'),
  IndicatifPays('VN', 'Vietnam', '+84'),
  IndicatifPays('YE', 'Yémen', '+967'),
  IndicatifPays('ZM', 'Zambie', '+260'),
  IndicatifPays('ZW', 'Zimbabwe', '+263'),
];

/// Indicatif d’un pays par son code ISO, Côte d’Ivoire si inconnu.
IndicatifPays indicatifParIso(String iso) {
  for (final pays in indicatifsPays) {
    if (pays.iso == iso) return pays;
  }
  return indicatifsPays.first;
}

/// Vrai quand la saisie ressemble à un numéro de téléphone : que
/// des chiffres et la ponctuation d'un numéro (espaces, +, -, ()).
/// Un texte avec des lettres ou un @ est un e-mail, pas un numéro.
bool estNumeroTelephone(String saisie) {
  final texte = saisie.trim();
  if (texte.isEmpty) return true;
  return RegExp(r'^[0-9\s+\-()]+$').hasMatch(texte);
}

/// Préfixe l’indicatif choisi à un numéro saisi. Un e-mail (il
/// contient @ ou des lettres) est renvoyé tel quel : l’indicatif
/// est ignoré. Un numéro déjà international (il commence par +)
/// est renvoyé tel quel aussi, pour ne pas le préfixer deux fois.
/// Le serveur normalise ensuite le numéro (espaces retirés, 0
/// après +225 retiré, autre +… gardé tel quel) : la logique
/// d’envoi ne change pas, seul l’indicatif s’ajoute devant le
/// numéro.
String composerTelephoneAvecIndicatif(String indicatif, String saisie) {
  final texte = saisie.trim();
  if (texte.isEmpty || texte.startsWith('+') || !estNumeroTelephone(texte)) {
    return texte;
  }
  return '$indicatif $texte';
}

/// Sélecteur d’indicatif pays, à mettre en préfixe d’un champ de
/// téléphone (InputDecoration.prefix) : dans le champ, seul
/// l’indicatif s’affiche (« +225 ») ; le menu déroulant montre le
/// nom du pays avec son indicatif. Une seule liste, un seul
/// sélecteur, utilisés par la connexion et les deux inscriptions.
/// Texte à 16 px, comme les champs de saisie.
class SelecteurIndicatifPays extends StatelessWidget {
  const SelecteurIndicatifPays({
    super.key,
    required this.iso,
    required this.onChanged,
  });

  /// Code ISO du pays choisi.
  final String iso;

  /// Appelé avec le code ISO du pays choisi.
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const styleIndicatif = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: PaletteAdmin.violet,
    );
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: iso,
        isDense: true,
        icon: const Icon(
          Icons.arrow_drop_down,
          size: 18,
          color: PaletteAdmin.violet,
        ),
        style: styleIndicatif,
        menuMaxHeight: 320,
        items:
            indicatifsPays
                .map(
                  (pays) => DropdownMenuItem<String>(
                    value: pays.iso,
                    child: Text(
                      '${drapeauPays(pays.iso)} ${pays.nom} (${pays.indicatif})',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                )
                .toList(),
        selectedItemBuilder:
            (context) =>
                indicatifsPays
                    .map(
                      (pays) => Text(
                        '${drapeauPays(pays.iso)} ${pays.indicatif}',
                        style: styleIndicatif,
                      ),
                    )
                    .toList(),
        onChanged: (nouvelIso) {
          if (nouvelIso != null) onChanged(nouvelIso);
        },
      ),
    );
  }
}

/// Recherche pays sans accents ni casse : « cote » trouve
/// « Côte d’Ivoire », « senegal » trouve « Sénégal ».
String normaliserRecherchePays(String texte) {
  var t = texte.trim().toLowerCase().replaceAll('’', "'");
  const accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'ã': 'a',
    'å': 'a',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'æ': 'ae',
    'œ': 'oe',
  };
  accents.forEach((k, v) => t = t.replaceAll(k, v));
  return t.replaceAll(RegExp(r'\s+'), ' ');
}

/// Pays filtrés par nom sans accents, code ISO ou indicatif.
List<IndicatifPays> filtrerPays(String requete) {
  final q = normaliserRecherchePays(requete);
  if (q.isEmpty) return indicatifsPays;
  return indicatifsPays
      .where(
        (p) =>
            normaliserRecherchePays(p.nom).contains(q) ||
            p.iso.toLowerCase() == q ||
            p.indicatif.contains(q),
      )
      .toList();
}

/// Pays depuis un nom déjà stocké ou un code ISO, correspondance
/// exacte sans accents. Null si inconnu, aucun pays inventé.
IndicatifPays? paysParNomOuIso(String? valeur) {
  final q = normaliserRecherchePays(valeur ?? '');
  if (q.isEmpty) return null;
  for (final p in indicatifsPays) {
    if (p.iso.toLowerCase() == q || normaliserRecherchePays(p.nom) == q) {
      return p;
    }
  }
  return null;
}

/// Sélecteur pays commun, 191 pays. Champ lisible, drapeau, nom,
/// code ISO. Au toucher, feuille basse recherchable sans accents,
/// clavier pris en compte, aucun panneau coupé, saisie visible.
class SelecteurPays extends StatelessWidget {
  const SelecteurPays({
    super.key,
    required this.iso,
    required this.onChanged,
    this.libelle = 'Pays',
    this.actif = true,
  });

  final String iso;
  final ValueChanged<IndicatifPays> onChanged;
  final String libelle;
  final bool actif;

  Future<void> _ouvrir(BuildContext context) async {
    final choisi = await showModalBottomSheet<IndicatifPays>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: PaletteEsc.blanc,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _FeuilleChoixPays(isoActuel: iso, libelle: libelle),
    );
    if (choisi != null) onChanged(choisi);
  }

  @override
  Widget build(BuildContext context) {
    final pays = indicatifParIso(iso);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texte,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: const Key('selecteur_pays'),
            onTap: actif ? () => _ouvrir(context) : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PaletteEsc.ligne),
              ),
              child: Row(
                children: [
                  Text(
                    drapeauPays(pays.iso),
                    style: const TextStyle(fontSize: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pays.nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  Text(
                    pays.iso,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.keyboard_arrow_down,
                    size: 22,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FeuilleChoixPays extends StatefulWidget {
  const _FeuilleChoixPays({required this.isoActuel, required this.libelle});

  final String isoActuel;
  final String libelle;

  @override
  State<_FeuilleChoixPays> createState() => _FeuilleChoixPaysState();
}

class _FeuilleChoixPaysState extends State<_FeuilleChoixPays> {
  final _recherche = TextEditingController();

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clavier = MediaQuery.viewInsetsOf(context).bottom;
    final hauteur = MediaQuery.sizeOf(context).height * 0.92;
    final resultats = filtrerPays(_recherche.text);
    return Padding(
      padding: EdgeInsets.only(bottom: clavier),
      child: SizedBox(
        height: hauteur,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: PaletteEsc.ligne,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.libelle,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('recherche_pays'),
                    controller: _recherche,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(
                      fontSize: 16,
                      color: PaletteEsc.texte,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Rechercher un pays',
                      hintStyle: const TextStyle(
                        fontSize: 16,
                        color: PaletteEsc.texteSecondaire,
                      ),
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      prefixIcon: const Icon(Icons.search, size: 22),
                      suffixIcon:
                          _recherche.text.isEmpty
                              ? null
                              : IconButton(
                                tooltip: 'Effacer',
                                onPressed:
                                    () => setState(() => _recherche.clear()),
                                icon: const Icon(Icons.close, size: 20),
                              ),
                      filled: true,
                      fillColor: PaletteEsc.blanc,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: PaletteEsc.ligne),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: PaletteEsc.ligne),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: PaletteEsc.bleu,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child:
                  resultats.isEmpty
                      ? const Center(
                        child: Text(
                          'Aucun pays trouvé.',
                          style: TextStyle(color: PaletteEsc.texteSecondaire),
                        ),
                      )
                      : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: resultats.length,
                        itemBuilder: (context, i) {
                          final p = resultats[i];
                          final choisi = p.iso == widget.isoActuel;
                          return ListTile(
                            minTileHeight: 52,
                            tileColor:
                                choisi ? PaletteEsc.bleuPale : PaletteEsc.blanc,
                            leading: Text(
                              drapeauPays(p.iso),
                              style: const TextStyle(fontSize: 20),
                            ),
                            title: Text(
                              p.nom,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                color: PaletteEsc.texte,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${p.iso} · ${p.indicatif}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: PaletteEsc.texteSecondaire,
                                  ),
                                ),
                                if (choisi) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.check,
                                    size: 20,
                                    color: PaletteEsc.bleu,
                                  ),
                                ],
                              ],
                            ),
                            onTap: () => Navigator.of(context).pop(p),
                          );
                        },
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pays, ville et devise, maquette exacte, un seul sélecteur
/// partagé par l'inscription église, l'annexe et l'Identité.
/// Pays recherchable avec drapeau, nom et indicatif. Ville
/// chargée selon le pays, saisie libre gardée si absente,
/// jamais bloqué. Devise verrouillée au pays d'inscription,
/// aucun choix libre. À l'inscription elle suit le pays choisi.
/// Ensuite elle ne change plus, même si le pays affiché change.
class ChampsPaysVilleDevise extends StatelessWidget {
  final String paysIso;
  final ValueChanged<String> onPaysChanged;
  final TextEditingController villeController;
  final TextEditingController deviseController;
  final String libelleVille;

  /// Vrai après inscription, devise figée, pays sans effet dessus.
  final bool deviseFigee;

  const ChampsPaysVilleDevise({
    super.key,
    required this.paysIso,
    required this.onPaysChanged,
    required this.villeController,
    required this.deviseController,
    this.libelleVille = 'Commune ou ville',
    this.deviseFigee = false,
  });

  @override
  Widget build(BuildContext context) {
    const styleLibelle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: PaletteEsc.texte,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelecteurPays(
          iso: paysIso,
          onChanged: (p) {
            onPaysChanged(p.iso);
            final devise = deviseParPays[p.iso];
            if (!deviseFigee && devise != null) deviseController.text = devise;
          },
        ),
        const SizedBox(height: 16),
        Text(libelleVille, style: styleLibelle),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder:
              (context, contraintes) => Autocomplete<String>(
                key: ValueKey('ville-$paysIso'),
                initialValue: TextEditingValue(text: villeController.text),
                optionsBuilder: (v) {
                  final q = normaliserRecherchePays(v.text);
                  return villesPourPays(paysIso).where(
                    (ville) =>
                        q.isEmpty || normaliserRecherchePays(ville).contains(q),
                  );
                },
                optionsViewBuilder: (context, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(14),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: 280,
                          maxWidth: contraintes.maxWidth,
                        ),
                        child: SizedBox(
                          width: contraintes.maxWidth,
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (context, i) {
                              final ville = options.elementAt(i);
                              return ListTile(
                                minTileHeight: 48,
                                title: Text(
                                  ville,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    color: PaletteEsc.texte,
                                  ),
                                ),
                                onTap: () => onSelected(ville),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
                onSelected: (ville) => villeController.text = ville,
                fieldViewBuilder:
                    (context, controller, focus, onSubmit) => TextField(
                      controller: controller,
                      focusNode: focus,
                      style: const TextStyle(
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                      onChanged: (v) => villeController.text = v,
                      decoration: const InputDecoration(
                        hintText: 'Rechercher ou saisir librement',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
              ),
        ),
        const SizedBox(height: 16),
        const Text('Devise', style: styleLibelle),
        const SizedBox(height: 8),
        TextField(
          controller: deviseController,
          readOnly: true,
          style: const TextStyle(fontSize: 16, color: PaletteEsc.texte),
          decoration: const InputDecoration(
            hintText: 'FCFA',
            floatingLabelBehavior: FloatingLabelBehavior.never,
            suffixIcon: Icon(Icons.lock_outline, size: 22),
          ),
        ),
      ],
    );
  }
}
