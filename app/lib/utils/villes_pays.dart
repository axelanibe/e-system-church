/// Villes principales vérifiables par pays, jeu léger chargé avec
/// le code. Liste volontairement non exhaustive, saisie libre
/// toujours possible pour toute commune du monde.
const Map<String, List<String>> villesPrincipalesParPays = {
  'CI': ['Abidjan', 'Bouaké', 'Daloa', 'Yamoussoukro', 'Korhogo', 'San Pedro', 'Man', 'Gagnoa', 'Divo', 'Abengourou', 'Bingerville', 'Grand-Bassam'],
  'SN': ['Dakar', 'Thiès', 'Kaolack', 'Ziguinchor', 'Saint-Louis'],
  'ML': ['Bamako', 'Sikasso', 'Mopti', 'Kayes'],
  'BF': ['Ouagadougou', 'Bobo-Dioulasso', 'Koudougou'],
  'NE': ['Niamey', 'Zinder', 'Maradi'],
  'TG': ['Lomé', 'Sokodé', 'Kara'],
  'BJ': ['Cotonou', 'Porto-Novo', 'Parakou'],
  'GW': ['Bissau'],
  'CM': ['Douala', 'Yaoundé', 'Bafoussam', 'Garoua'],
  'GA': ['Libreville', 'Port-Gentil'],
  'CG': ['Brazzaville', 'Pointe-Noire'],
  'CD': ['Kinshasa', 'Lubumbashi', 'Goma'],
  'TD': ['N’Djamena'],
  'CF': ['Bangui'],
  'GQ': ['Malabo', 'Bata'],
  'GN': ['Conakry', 'Kankan'],
  'GH': ['Accra', 'Kumasi'],
  'NG': ['Lagos', 'Abuja', 'Kano'],
  'MA': ['Casablanca', 'Rabat', 'Marrakech'],
  'DZ': ['Alger', 'Oran', 'Constantine'],
  'TN': ['Tunis', 'Sfax'],
  'MG': ['Antananarivo'],
  'HT': ['Port-au-Prince'],
  'CA': ['Toronto', 'Montréal', 'Vancouver', 'Calgary', 'Ottawa', 'Québec', 'Winnipeg', 'Edmonton'],
  'US': ['New York', 'Los Angeles', 'Chicago', 'Houston', 'Atlanta', 'Miami'],
  'FR': ['Paris', 'Marseille', 'Lyon', 'Toulouse', 'Nice', 'Nantes', 'Strasbourg', 'Bordeaux', 'Lille'],
  'BE': ['Bruxelles', 'Anvers', 'Gand', 'Liège'],
  'CH': ['Zurich', 'Genève', 'Bâle', 'Berne', 'Lausanne'],
  'GB': ['Londres', 'Birmingham', 'Manchester', 'Leeds', 'Glasgow'],
  'DE': ['Berlin', 'Hambourg', 'Munich', 'Cologne'],
  'ES': ['Madrid', 'Barcelone', 'Valence'],
  'IT': ['Rome', 'Milan', 'Naples'],
  'PT': ['Lisbonne', 'Porto'],
  'NL': ['Amsterdam', 'Rotterdam'],
};

List<String> villesPourPays(String iso) =>
    villesPrincipalesParPays[iso.toUpperCase()] ?? const [];

/// Drapeau depuis le code ISO, pour le sélecteur téléphone seulement.
String drapeauPays(String iso) {
  final code = iso.toUpperCase();
  if (code.length != 2) return '';
  return String.fromCharCodes(
      code.codeUnits.map((c) => 0x1F1E6 + c - 0x41));
}
