/// Langues proposées à l'installation et au premier lancement.
/// Traductions interface complètes vérifiées, français anglais.
/// Autres choix gardés, repli français annoncé, aucun texte inventé.
const languesLogiciel = <(String, String)>[
  ('fr', 'Français'),
  ('en', 'English'),
  ('es', 'Español'),
  ('pt', 'Português'),
  ('de', 'Deutsch'),
  ('it', 'Italiano'),
  ('nl', 'Nederlands'),
  ('pl', 'Polski'),
  ('sv', 'Svenska'),
  ('da', 'Dansk'),
  ('nb', 'Norsk'),
  ('fi', 'Suomi'),
  ('cs', 'Čeština'),
  ('hu', 'Magyar'),
  ('ro', 'Română'),
  ('el', 'Ελληνικά'),
  ('tr', 'Türkçe'),
  ('uk', 'Українська'),
  ('ru', 'Русский'),
  ('ja', '日本語'),
  ('ko', '한국어'),
  ('ar', 'العربية'),
  ('he', 'עברית'),
  ('th', 'ไทย'),
  ('id', 'Bahasa Indonesia'),
  ('vi', 'Tiếng Việt'),
  ('hi', 'हिन्दी'),
  ('sw', 'Kiswahili'),
  ('ha', 'Hausa'),
  ('yo', 'Yorùbá'),
  ('ig', 'Igbo'),
  ('am', 'አማርኛ'),
  ('ln', 'Lingála'),
  ('wo', 'Wolof'),
  ('bm', 'Bamanankan'),
  ('ff', 'Fulfulde'),
];

const languesInterfacePretes = {'fr', 'en'};

bool langueLogicielConnue(String code) =>
    languesLogiciel.any((l) => l.$1 == code);

String nomLangueLogiciel(String code) =>
    languesLogiciel
        .firstWhere((l) => l.$1 == code, orElse: () => (code, code))
        .$2;

/// Langue réellement affichée, repli français si traduction absente.
String langueInterfacePour(String code) =>
    languesInterfacePretes.contains(code) ? code : 'fr';
