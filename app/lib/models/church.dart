import 'dart:ui';

import '../utils/organes_eglise.dart';
import 'json_lecture.dart';
import 'profil.dart';
import 'rattachement.dart';

/// Église (réponse API : `churches`).
class Church {
  final String id;

  /// Code de tutelle (ESC-…, ex. ESC-0411) : une église secondaire
  /// l'utilise pour se rattacher à sa mère.
  final String code;

  /// Code fidèle (ESC-F-…, ex. ESC-F-0411) : les membres l'utilisent
  /// pour s'inscrire dans cette église. Nullable pour compatibilité avec
  /// les réponses servies avant la migration 010.
  final String? codeFidele;

  final String name;
  final String? parentChurchId;
  final String? city;

  /// Coordonnées de l'église, renvoyées par le serveur
  /// (phone, email de churches), verso de la carte fidèle.
  final String? phone;
  final String? email;
  final String status;

  /// Rôle de l'utilisateur dans cette église (présent dans les réponses
  /// d'authentification, absent sinon).
  final String? role;

  /// Logo de l'église (URL, null si aucun logo : on affiche les initiales).
  final String? logoUrl;

  /// Bannière de l'église (migration 018) : URL fournie par l'église,
  /// null tant qu'aucune bannière n'est fournie, jamais inventée.
  final String? banniereUrl;

  /// Couleur principale de l'église, au format hex (« #0B1F3A »).
  final String? couleurPrincipale;

  /// Devise de l'église (« FCFA », « EUR »…).
  final String? devise;

  /// Fuseau horaire de l'église (« Africa/Abidjan »).
  final String? fuseauHoraire;

  /// Texte de présentation de l'église.
  final String? description;

  /// Horaires des cultes affichés dans la présentation.
  final List<HoraireCulte> horairesCultes;
  final String? nomTemple;
  final String? templeReduit;
  final String? abreviation;
  final String? commune;
  final String? paysIso;
  final String? country;
  final bool prefereTempleReduit;
  final String? modeleFinancier;

  /// Nom affiché, temple jusqu'à 24 caractères, sinon choix de
  /// l'église, abréviation par défaut.
  String get nomAffiche => nomAfficheEglise(
    nomComplet: name,
    nomTemple: nomTemple,
    templeReduit: templeReduit,
    abreviation: abreviation,
    prefereTempleReduit: prefereTempleReduit,
  );

  const Church({
    required this.id,
    required this.code,
    this.codeFidele,
    required this.name,
    this.parentChurchId,
    this.city,
    this.phone,
    this.email,
    required this.status,
    this.role,
    this.logoUrl,
    this.banniereUrl,
    this.couleurPrincipale,
    this.devise,
    this.fuseauHoraire,
    this.description,
    this.horairesCultes = const [],
    this.nomTemple,
    this.templeReduit,
    this.abreviation,
    this.commune,
    this.paysIso,
    this.country,
    this.prefereTempleReduit = false,
    this.modeleFinancier,
  });

  factory Church.fromJson(Map<String, dynamic> json) => Church(
    id: texteRequis(json['id'], 'church.id'),
    code: texteJson(json['code']),
    codeFidele: texteOptionnelJson(json['code_fidele']),
    name: texteJson(json['name']),
    parentChurchId: texteOptionnelJson(json['parent_church_id']),
    city: texteOptionnelJson(json['city']),
    phone: texteOptionnelJson(json['phone']),
    email: texteOptionnelJson(json['email']),
    status: texteJson(json['status'], defaut: 'active').isEmpty
        ? 'active'
        : texteJson(json['status'], defaut: 'active'),
    role: texteOptionnelJson(json['role']),
    logoUrl: texteOptionnelJson(json['logo_url']),
    banniereUrl: texteOptionnelJson(json['banniere_url']),
    couleurPrincipale: texteOptionnelJson(json['couleur_principale']),
    devise: texteOptionnelJson(json['devise']),
    fuseauHoraire: texteOptionnelJson(json['fuseau_horaire']),
    description: texteOptionnelJson(json['description']),
    horairesCultes: HoraireCulte.listeDepuisJson(json['horaires_cultes']),
    nomTemple: texteOptionnelJson(json['nom_temple']),
    templeReduit: texteOptionnelJson(json['temple_reduit']),
    abreviation: texteOptionnelJson(json['abreviation']),
    commune: texteOptionnelJson(json['commune']),
    paysIso: texteOptionnelJson(json['pays']),
    country: texteOptionnelJson(json['country']),
    prefereTempleReduit: boolJson(json['prefere_temple_reduit']),
    modeleFinancier: texteOptionnelJson(json['modele_financier']),
  );

  /// Une église sans mère est une église mère (racine de son réseau).
  bool get isMere => parentChurchId == null;

  /// Code fidèle dérivé d'un code de tutelle : `ESC-F-` + les chiffres
  /// du code (`ESC-9694` donne `ESC-F-9694`). Le code fidèle ne se
  /// régénère jamais : il suit la racine du code de tutelle, et
  /// l'inscription accepte le code enregistré comme le dérivé.
  static String deriverCodeFidele(String code) =>
      'ESC-F-${code.replaceAll(RegExp(r'[^0-9]'), '')}';

  /// Code fidèle dérivé de [code] (voir [deriverCodeFidele]).
  String get codeFideleDerive => Church.deriverCodeFidele(code);

  /// Initiales de l'église : première lettre de chaque mot du nom,
  /// 3 lettres maximum, accents supprimés, en majuscules (règle
  /// d'Axel, correction web27 : « Ministère Évangélique
  /// Charismatique » donne « MEC », pas « MÉ »). Sert de logo par
  /// défaut quand l'église n'a pas de logo.
  String get initiales {
    // Accents supprimés : É, È, Ê vers E, À vers A, et ainsi de
    // suite. Pas de normalisation Unicode dans dart:core, la table
    // couvre les lettres accentuées du français.
    const sansAccent = {
      'À': 'A',
      'Á': 'A',
      'Â': 'A',
      'Ã': 'A',
      'Ä': 'A',
      'Å': 'A',
      'Ç': 'C',
      'È': 'E',
      'É': 'E',
      'Ê': 'E',
      'Ë': 'E',
      'Ì': 'I',
      'Í': 'I',
      'Î': 'I',
      'Ï': 'I',
      'Ñ': 'N',
      'Ò': 'O',
      'Ó': 'O',
      'Ô': 'O',
      'Õ': 'O',
      'Ö': 'O',
      'Ù': 'U',
      'Ú': 'U',
      'Û': 'U',
      'Ü': 'U',
      'Ý': 'Y',
    };
    final mots = name
        .split(RegExp(r'\s+'))
        .where((mot) => mot.isNotEmpty)
        .take(3)
        .toList();
    if (mots.isEmpty) return '';
    return mots.map((mot) {
      final lettre = mot[0].toUpperCase();
      return sansAccent[lettre] ?? lettre;
    }).join();
  }

  /// Couleur principale parsée depuis [couleurPrincipale] (hex), null si
  /// absente ou invalide.
  Color? get couleur {
    final hex = couleurPrincipale;
    if (hex == null) return null;
    final nettoye = hex.replaceFirst('#', '');
    final valeur = int.tryParse(
      nettoye.length == 6 ? 'FF$nettoye' : nettoye,
      radix: 16,
    );
    if (valeur == null) return null;
    return Color(valeur);
  }
}

/// Nœud de l'arborescence (`GET /eglises/arbre`) : une église + ses enfants.
class ChurchNode extends Church {
  final int membresActifs;
  final List<ChurchNode> children;

  const ChurchNode({
    required super.id,
    required super.code,
    super.codeFidele,
    required super.name,
    super.parentChurchId,
    super.city,
    super.phone,
    super.email,
    required super.status,
    super.role,
    super.logoUrl,
    super.banniereUrl,
    super.couleurPrincipale,
    super.devise,
    super.fuseauHoraire,
    super.description,
    super.horairesCultes,
    super.nomTemple,
    super.templeReduit,
    super.abreviation,
    super.commune,
    super.paysIso,
    super.country,
    super.prefereTempleReduit,
    super.modeleFinancier,
    this.membresActifs = 0,
    this.children = const [],
  });

  factory ChurchNode.fromJson(Map<String, dynamic> json) => ChurchNode(
    id: texteRequis(json['id'], 'church.id'),
    code: texteJson(json['code']),
    codeFidele: texteOptionnelJson(json['code_fidele']),
    name: texteJson(json['name']),
    parentChurchId: texteOptionnelJson(json['parent_church_id']),
    city: texteOptionnelJson(json['city']),
    phone: texteOptionnelJson(json['phone']),
    email: texteOptionnelJson(json['email']),
    status: texteJson(json['status'], defaut: 'active').isEmpty
        ? 'active'
        : texteJson(json['status'], defaut: 'active'),
    role: texteOptionnelJson(json['role']),
    logoUrl: texteOptionnelJson(json['logo_url']),
    banniereUrl: texteOptionnelJson(json['banniere_url']),
    couleurPrincipale: texteOptionnelJson(json['couleur_principale']),
    devise: texteOptionnelJson(json['devise']),
    fuseauHoraire: texteOptionnelJson(json['fuseau_horaire']),
    description: texteOptionnelJson(json['description']),
    horairesCultes: HoraireCulte.listeDepuisJson(json['horaires_cultes']),
    nomTemple: texteOptionnelJson(json['nom_temple']),
    templeReduit: texteOptionnelJson(json['temple_reduit']),
    abreviation: texteOptionnelJson(json['abreviation']),
    commune: texteOptionnelJson(json['commune']),
    paysIso: texteOptionnelJson(json['pays']),
    country: texteOptionnelJson(json['country']),
    prefereTempleReduit: boolJson(json['prefere_temple_reduit']),
    modeleFinancier: texteOptionnelJson(json['modele_financier']),
    membresActifs: entierJson(json['membres_actifs']),
    children: listeMapsJson(json['children']).map(ChurchNode.fromJson).toList(),
  );

  /// Nombre total d'églises dans ce sous-arbre (le nœud compris).
  int get totalEglises =>
      1 + children.fold<int>(0, (sum, c) => sum + c.totalEglises);

  /// Nombre total de membres actifs dans ce sous-arbre.
  int get totalMembresActifs =>
      membresActifs +
      children.fold<int>(0, (sum, c) => sum + c.totalMembresActifs);
}

/// Appartenance d'un utilisateur à une église (réponses `/auth/login`,
/// `/moi/eglise` : `{ role, church }`).
class Membership {
  final Church church;
  final String role;

  const Membership({required this.church, required this.role});

  factory Membership.fromJson(Map<String, dynamic> json) {
    final church = Church.fromJson(
      mapJsonRequis(json['church'], 'membership.church'),
    );
    final role = texteJson(json['role']).isNotEmpty
        ? texteJson(json['role'])
        : (church.role ?? '');
    if (role.isEmpty) {
      throw const FormatException('Champ membership.role absent.');
    }
    return Membership(church: church, role: role);
  }

  /// Une ancienne appartenance illisible est écartée sans bloquer
  /// une connexion valide. L'église choisie reste lue séparément.
  static Membership? essayerDepuisJson(Object? valeur) {
    final json = mapJson(valeur);
    if (json == null) return null;
    try {
      return Membership.fromJson(json);
    } on FormatException {
      return null;
    }
  }

  static List<Membership> listeDepuisJson(Object? valeur) {
    return listeJson(valeur)
        .map(Membership.essayerDepuisJson)
        .whereType<Membership>()
        .toList();
  }
}

/// Une page de `GET /moi/eglises` : mes églises, paginées + recherche.
/// Le sélecteur d'églises charge 50 églises par page et ne demande la
/// suite qu'au défilement, pour rester utilisable avec 500 branches.
class MesEglisesPage {
  final List<Membership> eglises;
  final int total;
  final int page;
  final int limite;
  final int pages;

  const MesEglisesPage({
    required this.eglises,
    required this.total,
    required this.page,
    required this.limite,
    required this.pages,
  });

  factory MesEglisesPage.fromJson(Map<String, dynamic> json) => MesEglisesPage(
    eglises: Membership.listeDepuisJson(json['eglises']),
    total: entierJson(json['total']),
    page: entierJson(json['page'], defaut: 1),
    limite: entierJson(json['limite'], defaut: 50),
    pages: entierJson(json['pages']),
  );

  /// Vrai s'il reste des pages à charger après celle-ci.
  bool get aUneSuite => page < pages;
}

/// Résultat de `GET /eglises/arbre`.
class TreeResult {
  final ChurchNode arbre;
  final List<Rattachement> demandesRattachement;

  const TreeResult({required this.arbre, required this.demandesRattachement});
}
