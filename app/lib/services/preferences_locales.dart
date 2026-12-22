import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'langues_logiciel.dart';

/// Taille du texte (réglage local, par appareil) : quatre choix, Normal
/// par défaut, qui correspond aux tailles actuelles du thème. Le facteur
/// multiplie toutes les tailles de texte de l'application (mise à
/// l'échelle globale dans main.dart) ; les champs de saisie gardent
/// 16 px minimum une fois mis à l'échelle (voir AppTheme).
enum TailleTexte {
  petit(0.9),
  normal(1.0),
  grand(1.15),
  tresGrand(1.3);

  const TailleTexte(this.facteur);

  /// Facteur multiplicateur appliqué aux tailles de texte.
  final double facteur;

  static TailleTexte depuisValeur(String? valeur) =>
      values.firstWhere((v) => v.name == valeur, orElse: () => normal);
}

/// Préférences locales de l'application (US15, US16) : langue des
/// nouveaux écrans et mode économique. Persistées sur l'appareil
/// (stockage sécurisé), jamais envoyées au serveur.
///
/// US15 : seuls les écrans de la tranche T12 sont traduits (français
/// par défaut, anglais au choix) ; le reste de l'application reste en
/// français.
/// US16 : le mode économique coupe le chargement des photos en réseau
/// (avatars et carte) pour économiser les données. Le repli SMS, lui,
/// dépend d'un fournisseur non choisi : aucun envoi réel, aucun coût.
/// Dernière position de lecture de la Bible (livre, chapitre,
/// version), persistée sur l'appareil comme les autres réglages.
/// Reprise seule à l'ouverture de la Bible, sans carte en-tête.
/// Absente tant que rien n'a été lu.
class PositionLecture {
  final String code;
  final int chapitre;
  final String version;

  const PositionLecture({
    required this.code,
    required this.chapitre,
    required this.version,
  });
}

/// Un verset favori, gardé sur l'appareil seulement. Le texte
/// n'est pas copié ici, il se relit dans la Bible réelle.
class VersetFavori {
  final String code;
  final int chapitre;
  final int verset;
  final String version;

  const VersetFavori({
    required this.code,
    required this.chapitre,
    required this.verset,
    required this.version,
  });

  String get cle => '$code|$chapitre|$verset|$version';
}

/// Identifiants stables des 8 portes du Menu fidèle (maquette
/// §5) : Favoris et Récents ne gardent que ces identifiants,
/// jamais un titre affiché ni une porte inventée.
abstract final class PortesMenuFidele {
  static const monEglise = 'mon-eglise';
  static const eglisesPresDeMoi = 'eglises-pres-de-moi';
  static const maCellule = 'ma-cellule';
  static const priere = 'priere';
  static const temoignages = 'temoignages';
  static const calendrier = 'calendrier';
  static const offrir = 'offrir-abonnement';
  static const assistant = 'assistant';
  static const parametres = 'parametres';

  static const toutes = <String>[
    monEglise,
    eglisesPresDeMoi,
    maCellule,
    priere,
    temoignages,
    calendrier,
    offrir,
    assistant,
    parametres,
  ];
}

class PreferencesLocales extends ChangeNotifier {
  static const _cleLangue = 'langue';
  static const _cleFavorisBible = 'favoris_bible';
  static const _cleEconomique = 'mode_economique';
  static const _cleTailleTexte = 'taille_texte';
  static const _cleLecture = 'lecture_bible';
  static const _cleSelectionCartes = 'selection_cartes';
  static const _cleMenuFavoris = 'menu_fidele_favoris';
  static const _cleMenuRecents = 'menu_fidele_recents';

  final FlutterSecureStorage _stockage;
  String _langue = 'fr';
  bool _langueChoisie = false;
  bool _modeEconomique = false;
  TailleTexte _tailleTexte = TailleTexte.normal;
  bool _initialise = false;
  PositionLecture? _derniereLecture;
  List<VersetFavori> _favorisBible = const [];
  Set<String> _selectionCartes = const {};
  List<String> _menuFavoris = const [];
  List<String> _menuRecents = const [];

  /// Portes du Menu fidèle mises en favori (étoile), dans
  /// l'ordre où elles ont été étoilées. Appareil seulement.
  List<String> get menuFavorisFidele => _menuFavoris;

  bool estFavoriMenuFidele(String porte) => _menuFavoris.contains(porte);

  /// Portes du Menu fidèle ouvertes, la plus récente d'abord.
  /// L'écran n'en affiche que 3 hors favoris ; la liste gardée
  /// couvre les 8 portes pour que ces 3 restent affichables
  /// même si une porte récente est aussi en favori.
  List<String> get menuRecentsFidele => _menuRecents;

  /// Sélection de cartes enregistrée sur l'appareil.
  Set<String> get selectionCartes => _selectionCartes;

  /// Versets favoris du fidèle, sur l'appareil seulement.
  List<VersetFavori> get favorisBible => _favorisBible;

  bool estFavori(VersetFavori favori) =>
      _favorisBible.any((f) => f.cle == favori.cle);

  /// Dernière position de lecture, null si rien n'a encore été lu.
  PositionLecture? get derniereLecture => _derniereLecture;

  PreferencesLocales([FlutterSecureStorage? stockage])
    : _stockage = stockage ?? const FlutterSecureStorage();

  String get langue => _langue;

  /// Vrai si un choix langue explicite est enregistré.
  bool get langueChoisie => _langueChoisie;

  /// Langue affichée, repli français si traduction non chargée.
  String get langueInterface => langueInterfacePour(_langue);
  bool get estAnglais => langueInterface == 'en';
  bool get modeEconomique => _modeEconomique;
  TailleTexte get tailleTexte => _tailleTexte;
  double get facteurTailleTexte => _tailleTexte.facteur;
  bool get initialise => _initialise;

  Future<void> init() async {
    final langue = await _stockage.read(key: _cleLangue);
    if (langue != null && langueLogicielConnue(langue)) {
      _langue = langue;
      _langueChoisie = true;
    }
    _modeEconomique = await _stockage.read(key: _cleEconomique) == '1';
    _tailleTexte = TailleTexte.depuisValeur(
      await _stockage.read(key: _cleTailleTexte),
    );
    _derniereLecture = _positionDepuisValeur(
      await _stockage.read(key: _cleLecture),
    );
    _favorisBible = _favorisDepuisValeur(
      await _stockage.read(key: _cleFavorisBible),
    );
    final selection = await _stockage.read(key: _cleSelectionCartes);
    _selectionCartes =
        selection == null || selection.isEmpty
            ? const {}
            : selection.split(';').where((e) => e.isNotEmpty).toSet();
    _menuFavoris = _portesDepuisValeur(
      await _stockage.read(key: _cleMenuFavoris),
    );
    _menuRecents = _portesDepuisValeur(
      await _stockage.read(key: _cleMenuRecents),
    );
    _initialise = true;
    notifyListeners();
  }

  static PositionLecture? _positionDepuisValeur(String? valeur) {
    if (valeur == null) return null;
    final parties = valeur.split('|');
    if (parties.length != 3) return null;
    final chapitre = int.tryParse(parties[1]);
    if (parties[0].isEmpty || chapitre == null || chapitre < 1) {
      return null;
    }
    return PositionLecture(
      code: parties[0],
      chapitre: chapitre,
      version: parties[2],
    );
  }

  /// Mémorise la position de lecture en cours (livre ouvert,
  /// chapitre affiché, version choisie).
  Future<void> definirLecture({
    required String code,
    required int chapitre,
    required String version,
  }) async {
    _derniereLecture = PositionLecture(
      code: code,
      chapitre: chapitre,
      version: version,
    );
    await _stockage.write(key: _cleLecture, value: '$code|$chapitre|$version');
    notifyListeners();
  }

  static List<VersetFavori> _favorisDepuisValeur(String? valeur) {
    if (valeur == null || valeur.isEmpty) return const [];
    final favoris = <VersetFavori>[];
    for (final entree in valeur.split(';')) {
      final parties = entree.split('|');
      if (parties.length != 4) continue;
      final chapitre = int.tryParse(parties[1]);
      final verset = int.tryParse(parties[2]);
      if (parties[0].isEmpty || chapitre == null || verset == null) {
        continue;
      }
      favoris.add(
        VersetFavori(
          code: parties[0],
          chapitre: chapitre,
          verset: verset,
          version: parties[3],
        ),
      );
    }
    return favoris;
  }

  /// Ajoute ou retire un favori. Renvoie vrai si le verset est
  /// favori après le geste.
  Future<bool> basculerFavori(VersetFavori favori) async {
    final liste = [..._favorisBible];
    final i = liste.indexWhere((f) => f.cle == favori.cle);
    if (i >= 0) {
      liste.removeAt(i);
    } else {
      liste.add(favori);
    }
    _favorisBible = liste;
    await _stockage.write(
      key: _cleFavorisBible,
      value: liste.map((f) => f.cle).join(';'),
    );
    notifyListeners();
    return i < 0;
  }

  /// Restaure les favoris Bible depuis Drive personnel.
  Future<void> definirFavorisBible(List<VersetFavori> favoris) async {
    final uniques = <String, VersetFavori>{};
    for (final favori in favoris) {
      if (favori.code.isEmpty || favori.chapitre < 1 || favori.verset < 1) {
        continue;
      }
      uniques[favori.cle] = favori;
    }
    _favorisBible = uniques.values.toList();
    await _stockage.write(
      key: _cleFavorisBible,
      value: _favorisBible.map((f) => f.cle).join(';'),
    );
    notifyListeners();
  }

  static List<String> _portesDepuisValeur(String? valeur) {
    if (valeur == null || valeur.isEmpty) return const [];
    final portes = <String>[];
    for (final porte in valeur.split(';')) {
      if (PortesMenuFidele.toutes.contains(porte) && !portes.contains(porte)) {
        portes.add(porte);
      }
    }
    return portes;
  }

  /// Étoile du Menu fidèle : ajoute la porte aux Favoris, ou
  /// l'en retire si elle y est déjà. Renvoie vrai si la porte
  /// est en favori après le geste. Porte inconnue : rien.
  Future<bool> basculerFavoriMenuFidele(String porte) async {
    if (!PortesMenuFidele.toutes.contains(porte)) return false;
    final liste = [..._menuFavoris];
    final i = liste.indexOf(porte);
    if (i >= 0) {
      liste.removeAt(i);
    } else {
      liste.add(porte);
    }
    _menuFavoris = liste;
    await _stockage.write(key: _cleMenuFavoris, value: liste.join(';'));
    notifyListeners();
    return i < 0;
  }

  /// Porte du Menu fidèle ouverte (Menu ou recherche) : elle
  /// passe en tête des Récents, sans doublon.
  Future<void> enregistrerRecentMenuFidele(String porte) async {
    if (!PortesMenuFidele.toutes.contains(porte)) return;
    final liste = [porte, ..._menuRecents.where((p) => p != porte)];
    _menuRecents = liste.take(PortesMenuFidele.toutes.length).toList();
    await _stockage.write(key: _cleMenuRecents, value: _menuRecents.join(';'));
    notifyListeners();
  }

  /// Enregistre la sélection de cartes sur l'appareil.
  Future<void> definirSelectionCartes(Set<String> ids) async {
    _selectionCartes = {...ids};
    await _stockage.write(key: _cleSelectionCartes, value: ids.join(';'));
    notifyListeners();
  }

  Future<void> definirLangue(String langue) async {
    if (!langueLogicielConnue(langue)) return;
    if (_langue == langue && _langueChoisie) return;
    _langue = langue;
    _langueChoisie = true;
    await _stockage.write(key: _cleLangue, value: langue);
    notifyListeners();
  }

  Future<void> definirModeEconomique(bool actif) async {
    if (_modeEconomique == actif) return;
    _modeEconomique = actif;
    await _stockage.write(key: _cleEconomique, value: actif ? '1' : '0');
    notifyListeners();
  }

  Future<void> definirTailleTexte(TailleTexte taille) async {
    if (_tailleTexte == taille) return;
    _tailleTexte = taille;
    await _stockage.write(key: _cleTailleTexte, value: taille.name);
    notifyListeners();
  }
}
