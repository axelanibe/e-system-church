/// Projection depuis la tablette, maquette validée par Axel.
class DemandeProjectionTablette {
  final String id;
  final String type;
  final String titre;
  final String nomFichier;
  final String mime;
  final int taille;
  final String place;
  final String statut;
  final bool direct;
  final String transport;
  final String envoyeurNom;
  final String envoyeurRole;
  final bool aContenu;
  final DateTime? creeLe;

  /// Chemin local bureau, envoi même Wi-Fi seulement.
  final String cheminLocal;
  final String clientUuid;

  const DemandeProjectionTablette({
    required this.id,
    required this.type,
    required this.titre,
    this.nomFichier = '',
    this.mime = '',
    this.taille = 0,
    this.place = 'plein_ecran',
    this.statut = 'en_attente',
    this.direct = false,
    this.transport = 'internet',
    this.envoyeurNom = '',
    this.envoyeurRole = '',
    this.aContenu = false,
    this.creeLe,
    this.cheminLocal = '',
    this.clientUuid = '',
  });

  String get libelleType => switch (type) {
    'photo' => 'Photo',
    'image' => 'Image',
    'video' => 'Vidéo',
    'pdf' => 'PDF',
    'presentation' => 'Présentation',
    _ => type,
  };

  String get libellePlace => switch (place) {
    'bas_ecran' => 'Bas écran',
    'cote_droit' => 'Côté droit',
    _ => 'Plein écran',
  };

  String get tailleLisible {
    if (taille <= 0) return '';
    final mo = taille / 1024 / 1024;
    return mo >= 0.1
        ? '${mo.toStringAsFixed(1).replaceAll('.', ',')} Mo'
        : '${(taille / 1024).round()} Ko';
  }

  DemandeProjectionTablette copie({
    String? statut,
    String? place,
    String? cheminLocal,
    bool? direct,
  }) => DemandeProjectionTablette(
    id: id,
    type: type,
    titre: titre,
    nomFichier: nomFichier,
    mime: mime,
    taille: taille,
    place: place ?? this.place,
    statut: statut ?? this.statut,
    direct: direct ?? this.direct,
    transport: transport,
    envoyeurNom: envoyeurNom,
    envoyeurRole: envoyeurRole,
    aContenu: aContenu,
    creeLe: creeLe,
    cheminLocal: cheminLocal ?? this.cheminLocal,
    clientUuid: clientUuid,
  );

  factory DemandeProjectionTablette.fromJson(Map<String, dynamic> j) =>
      DemandeProjectionTablette(
        id: '${j['id'] ?? ''}',
        type: '${j['type'] ?? 'photo'}',
        titre: '${j['titre'] ?? ''}',
        nomFichier: '${j['nom_fichier'] ?? ''}',
        mime: '${j['mime'] ?? ''}',
        taille: (j['taille'] as num?)?.toInt() ?? 0,
        place: '${j['place'] ?? 'plein_ecran'}',
        statut: '${j['statut'] ?? 'en_attente'}',
        direct: j['direct'] == true,
        transport: '${j['transport'] ?? 'internet'}',
        envoyeurNom: '${j['envoyeur_nom'] ?? ''}',
        envoyeurRole: '${j['envoyeur_role'] ?? ''}',
        aContenu: j['a_contenu'] == true,
        creeLe: DateTime.tryParse('${j['cree_le'] ?? ''}'),
        clientUuid: '${j['client_uuid'] ?? ''}',
      );
}

class SessionProjectionTablette {
  final String id;
  final String appareil;
  final String nom;
  final String role;
  final bool revoquee;
  final DateTime? expireLe;
  const SessionProjectionTablette({
    required this.id,
    this.appareil = '',
    this.nom = '',
    this.role = '',
    this.revoquee = false,
    this.expireLe,
  });

  bool activeA(DateTime maintenant) =>
      !revoquee && (expireLe == null || expireLe!.isAfter(maintenant));

  factory SessionProjectionTablette.fromJson(Map<String, dynamic> j) =>
      SessionProjectionTablette(
        id: '${j['id'] ?? ''}',
        appareil: '${j['appareil'] ?? ''}',
        nom: '${j['nom'] ?? ''}',
        role: '${j['appaire_role'] ?? ''}',
        revoquee: j['revoquee'] == true,
        expireLe: DateTime.tryParse('${j['session_expire_le'] ?? ''}'),
      );
}

class ProjectionTabletteData {
  final List<DemandeProjectionTablette> demandes;
  final List<SessionProjectionTablette> sessions;
  final List<Map<String, dynamic>> journal;
  final bool directPasteur;
  final bool directAutorise;
  final String role;
  const ProjectionTabletteData({
    this.demandes = const [],
    this.sessions = const [],
    this.journal = const [],
    this.directPasteur = true,
    this.directAutorise = false,
    this.role = '',
  });
  factory ProjectionTabletteData.fromJson(
    Map<String, dynamic> j,
  ) => ProjectionTabletteData(
    demandes: [
      for (final e in (j['demandes'] as List? ?? const []))
        DemandeProjectionTablette.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    sessions: [
      for (final e in (j['sessions'] as List? ?? const []))
        SessionProjectionTablette.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    journal: [
      for (final e in (j['journal'] as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ],
    directPasteur: j['direct_pasteur'] != false,
    directAutorise: j['direct_autorise'] == true,
    role: '${j['role'] ?? ''}',
  );
}

class AppairageProjection {
  final String sessionId;
  final String code;
  final String jeton;
  final bool directAutorise;
  const AppairageProjection({
    required this.sessionId,
    this.code = '',
    this.jeton = '',
    this.directAutorise = false,
  });
  factory AppairageProjection.fromJson(Map<String, dynamic> j) =>
      AppairageProjection(
        sessionId: '${j['session_id'] ?? ''}',
        code: '${j['code'] ?? ''}',
        jeton: '${j['jeton'] ?? ''}',
        directAutorise: j['direct_autorise'] == true,
      );
}
