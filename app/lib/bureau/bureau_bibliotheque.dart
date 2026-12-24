/// Bibliothèque intégrée téléchargeable directement dans le logiciel.
/// Domaine public et licences libres vérifiées seulement.
/// Aucun chemin manuel, recherche, aperçu, progression, hors ligne
/// après téléchargement dans le cache chiffré de l'église.
library;

enum BureauTypeBibliotheque { bible, recueil, fond }

class BureauEntreeBibliotheque {
  const BureauEntreeBibliotheque({
    required this.id,
    required this.type,
    required this.titre,
    required this.langue,
    required this.licence,
    required this.url,
    required this.apercu,
    this.taille = '',
  });

  final String id;
  final BureauTypeBibliotheque type;
  final String titre;
  final String langue;
  final String licence;
  final String url;
  final String apercu;
  final String taille;

  String get nomFichier => url.split('/').last;
}

/// Sources vérifiées le 18 déc. 2026, eBible.org domaine public,
/// Open Hymnal recueil librement distribuable.
const catalogueBibliotheque = <BureauEntreeBibliotheque>[
  BureauEntreeBibliotheque(
    id: 'fraLSG',
    type: BureauTypeBibliotheque.bible,
    titre: 'Louis Segond 1910',
    langue: 'Français',
    licence: 'Domaine public',
    url: 'https://ebible.org/Scriptures/fraLSG_usfm.zip',
    apercu: 'Genèse 1:1, Au commencement, Dieu créa les cieux et la terre.',
    taille: 'environ 3 Mo',
  ),
  BureauEntreeBibliotheque(
    id: 'fra_fob',
    type: BureauTypeBibliotheque.bible,
    titre: 'Ostervald',
    langue: 'Français',
    licence: 'Domaine public',
    url: 'https://ebible.org/Scriptures/fra_fob_usfm.zip',
    apercu: 'La Sainte Bible, traduction Ostervald.',
    taille: 'environ 3 Mo',
  ),
  BureauEntreeBibliotheque(
    id: 'eng-kjv',
    type: BureauTypeBibliotheque.bible,
    titre: 'King James Version',
    langue: 'English',
    licence: 'Public domain',
    url: 'https://ebible.org/Scriptures/eng-kjv_usfm.zip',
    apercu:
        'Genesis 1:1, In the beginning God created the heaven and the earth.',
    taille: 'about 3 MB',
  ),
  BureauEntreeBibliotheque(
    id: 'eng-web',
    type: BureauTypeBibliotheque.bible,
    titre: 'World English Bible',
    langue: 'English',
    licence: 'Public domain',
    url: 'https://ebible.org/Scriptures/eng-web_usfm.zip',
    apercu: 'Modern English, public domain.',
    taille: 'about 3 MB',
  ),
  BureauEntreeBibliotheque(
    id: 'eng-asv',
    type: BureauTypeBibliotheque.bible,
    titre: 'American Standard Version 1901',
    langue: 'English',
    licence: 'Public domain',
    url: 'https://ebible.org/Scriptures/eng-asv_usfm.zip',
    apercu: 'American Standard Version, 1901.',
    taille: 'about 3 MB',
  ),
  BureauEntreeBibliotheque(
    id: 'open-hymnal',
    type: BureauTypeBibliotheque.recueil,
    titre: 'Open Hymnal',
    langue: 'English',
    licence: 'Freely distributable, check each song',
    url: 'https://openhymnal.org/OpenHymnal2026.11.abc',
    apercu: 'Recueil de cantiques, paroles et copyright par chant.',
    taille: 'about 2 MB',
  ),
  BureauEntreeBibliotheque(
    id: 'fond-lumiere',
    type: BureauTypeBibliotheque.fond,
    titre: 'Fond lumière',
    langue: 'Image 1920x1080',
    licence: 'Libre, Picsum',
    url: 'https://picsum.photos/seed/lumiere-eglise/1920/1080',
    apercu: 'Fond image en ligne, téléchargé puis hors ligne.',
    taille: 'environ 200 Ko',
  ),
  BureauEntreeBibliotheque(
    id: 'fond-ciel',
    type: BureauTypeBibliotheque.fond,
    titre: 'Fond ciel',
    langue: 'Image 1920x1080',
    licence: 'Libre, Picsum',
    url: 'https://picsum.photos/seed/ciel-eglise/1920/1080',
    apercu: 'Fond image en ligne, téléchargé puis hors ligne.',
    taille: 'environ 200 Ko',
  ),
  BureauEntreeBibliotheque(
    id: 'fond-nature',
    type: BureauTypeBibliotheque.fond,
    titre: 'Fond nature',
    langue: 'Image 1920x1080',
    licence: 'Libre, Picsum',
    url: 'https://picsum.photos/seed/nature-eglise/1920/1080',
    apercu: 'Fond image en ligne, téléchargé puis hors ligne.',
    taille: 'environ 200 Ko',
  ),
];

List<BureauEntreeBibliotheque> chercherBibliotheque(String saisie) {
  final cherche = saisie.trim().toLowerCase();
  if (cherche.isEmpty) return catalogueBibliotheque;
  return [
    for (final e in catalogueBibliotheque)
      if ('${e.titre} ${e.langue} ${e.licence}'.toLowerCase().contains(cherche))
        e,
  ];
}
