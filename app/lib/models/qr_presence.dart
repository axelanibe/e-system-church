/// QR intelligent de présence, session, compteurs, arrivées.
/// Miroir de server/src/routes/qr_presence.ts, migration 091.
class SessionQrPresence {
  const SessionQrPresence({
    required this.id,
    required this.culteId,
    required this.statut,
    required this.invitationZone,
    required this.rayonMetres,
    required this.visiteursQr,
    required this.baliseEntree,
    required this.egliseNom,
    required this.culteTitre,
    this.qrContenu,
    this.renouvelleDansSecondes,
    this.latitude,
    this.longitude,
    this.baliseUuid,
    this.baliseMajeur,
    this.baliseSeuilRssi = -75,
  });

  final String id;
  final String culteId;
  final String statut;
  final bool invitationZone;
  final int rayonMetres;
  final bool visiteursQr;
  final bool baliseEntree;
  final String egliseNom;
  final String culteTitre;
  final String? qrContenu;
  final int? renouvelleDansSecondes;
  final double? latitude;
  final double? longitude;
  final String? baliseUuid;
  final int? baliseMajeur;
  final int baliseSeuilRssi;

  bool get ouverte => statut == 'ouverte';
  bool get pause => statut == 'pause';

  factory SessionQrPresence.fromJson(Map<String, dynamic> json) =>
      SessionQrPresence(
        id: json['id'] as String,
        culteId: json['culte_id'] as String,
        statut: json['statut'] as String? ?? 'fermee',
        invitationZone: json['invitation_zone'] as bool? ?? true,
        rayonMetres: (json['rayon_metres'] as num?)?.toInt() ?? 150,
        visiteursQr: json['visiteurs_qr'] as bool? ?? true,
        baliseEntree: json['balise_entree'] as bool? ?? false,
        egliseNom: json['eglise_nom'] as String? ?? '',
        culteTitre: json['culte_titre'] as String? ?? '',
        qrContenu: json['qr_contenu'] as String?,
        renouvelleDansSecondes:
            (json['renouvelle_dans_secondes'] as num?)?.toInt(),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        baliseUuid: json['balise_uuid'] as String?,
        baliseMajeur: (json['balise_majeur'] as num?)?.toInt(),
        baliseSeuilRssi: (json['balise_seuil_rssi'] as num?)?.toInt() ?? -75,
      );
}

class ArriveeQrPresence {
  const ArriveeQrPresence({
    required this.nom,
    required this.type,
    required this.source,
    this.heure,
  });

  final String nom;
  final String type;
  final String source;
  final String? heure;

  factory ArriveeQrPresence.fromJson(Map<String, dynamic> json) =>
      ArriveeQrPresence(
        nom: json['nom'] as String? ?? '',
        type: json['type'] as String? ?? 'membre',
        source: json['source'] as String? ?? '',
        heure: json['heure'] as String?,
      );
}

class VueQrPresence {
  const VueQrPresence({
    this.session,
    this.presents = 0,
    this.membres = 0,
    this.visiteurs = 0,
    this.doublonsRefuses = 0,
    this.arrivees = const [],
  });

  final SessionQrPresence? session;
  final int presents;
  final int membres;
  final int visiteurs;
  final int doublonsRefuses;
  final List<ArriveeQrPresence> arrivees;

  factory VueQrPresence.fromJson(Map<String, dynamic> json) {
    final sessionJson = json['session'];
    final compteurs = json['compteurs'] as Map<String, dynamic>? ?? const {};
    return VueQrPresence(
      session:
          sessionJson is Map
              ? SessionQrPresence.fromJson(
                Map<String, dynamic>.from(sessionJson),
              )
              : null,
      presents: (compteurs['presents'] as num?)?.toInt() ?? 0,
      membres: (compteurs['membres'] as num?)?.toInt() ?? 0,
      visiteurs: (compteurs['visiteurs'] as num?)?.toInt() ?? 0,
      doublonsRefuses: (compteurs['doublons_refuses'] as num?)?.toInt() ?? 0,
      arrivees:
          (json['arrivees'] as List<dynamic>? ?? const [])
              .map(
                (e) => ArriveeQrPresence.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(),
    );
  }
}

/// Membre trouvé par la recherche accueil, sans téléphone.
class MembreRechercheQr {
  const MembreRechercheQr({
    required this.id,
    required this.nom,
    required this.matricule,
    required this.dejaPointe,
    this.telephone,
  });

  final String id;
  final String nom;
  final String matricule;
  final bool dejaPointe;
  final String? telephone;

  factory MembreRechercheQr.fromJson(Map<String, dynamic> json) =>
      MembreRechercheQr(
        id: json['id'] as String,
        nom: json['full_name'] as String? ?? '',
        matricule: json['matricule'] as String? ?? '',
        dejaPointe: json['deja_pointe'] as bool? ?? false,
        telephone: json['phone'] as String?,
      );
}

/// Vrai si le contenu scanné est un QR de session de présence.
/// La carte de membre, matricule seul, reste hors de ce test.
bool estQrSessionPresence(String brut) {
  final texte = brut.trim();
  if (texte.contains('/qr-presence/p')) return true;
  return texte.length > 80 &&
      RegExp(r'^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$').hasMatch(texte);
}

/// Libellé court d'une source de pointage, bureau et arrivées.
String libelleSourceQr(String source) => switch (source) {
  'qr_intelligent' => 'QR',
  'borne_usb' => 'Borne',
  'recherche_accueil' => 'Accueil',
  'scan_qr' => 'Carte',
  'manuel' || 'liste' => 'Accueil',
  _ => source,
};

/// Réglages église, coordonnées et balise entrée.
/// Saisis au bureau ou dans les paramètres, mère et tutelle pareils.
class ReglagesPresenceInvitation {
  const ReglagesPresenceInvitation({
    this.egliseNom = '',
    this.latitude,
    this.longitude,
    this.baliseUuid,
    this.baliseMajeur,
    this.baliseSeuilRssi = -75,
  });

  final String egliseNom;
  final double? latitude;
  final double? longitude;
  final String? baliseUuid;
  final int? baliseMajeur;
  final int baliseSeuilRssi;

  factory ReglagesPresenceInvitation.fromJson(Map<String, dynamic> json) =>
      ReglagesPresenceInvitation(
        egliseNom: json['eglise_nom'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        baliseUuid: json['balise_uuid'] as String?,
        baliseMajeur: (json['balise_majeur'] as num?)?.toInt(),
        baliseSeuilRssi: (json['balise_seuil_rssi'] as num?)?.toInt() ?? -75,
      );
}

/// Invitation présence d'un culte, lecture membre.
/// Aucun jeton QR ici, invitation seulement.
/// Coordonnées église mises en cache local sur le téléphone.
/// Position membre jamais envoyée, distance calculée localement.
class InvitationPresence {
  const InvitationPresence({
    required this.culteId,
    this.culteTitre = '',
    this.egliseNom = '',
    this.sessionOuverte = false,
    this.invitationZone = true,
    this.rayonMetres = 150,
    this.baliseEntree = false,
    this.latitude,
    this.longitude,
    this.baliseUuid,
    this.baliseMajeur,
    this.baliseSeuilRssi = -75,
  });

  final String culteId;
  final String culteTitre;
  final String egliseNom;
  final bool sessionOuverte;
  final bool invitationZone;
  final int rayonMetres;
  final bool baliseEntree;
  final double? latitude;
  final double? longitude;
  final String? baliseUuid;
  final int? baliseMajeur;
  final int baliseSeuilRssi;

  bool get gpsConfigure => latitude != null && longitude != null;
  bool get baliseConfiguree =>
      baliseUuid != null && baliseUuid!.trim().isNotEmpty;

  factory InvitationPresence.fromJson(Map<String, dynamic> json) =>
      InvitationPresence(
        culteId: json['culte_id'] as String? ?? '',
        culteTitre: json['culte_titre'] as String? ?? '',
        egliseNom: json['eglise_nom'] as String? ?? '',
        sessionOuverte: json['session_ouverte'] as bool? ?? false,
        invitationZone: json['invitation_zone'] as bool? ?? true,
        rayonMetres: (json['rayon_metres'] as num?)?.toInt() ?? 150,
        baliseEntree: json['balise_entree'] as bool? ?? false,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        baliseUuid: json['balise_uuid'] as String?,
        baliseMajeur: (json['balise_majeur'] as num?)?.toInt(),
        baliseSeuilRssi: (json['balise_seuil_rssi'] as num?)?.toInt() ?? -75,
      );

  Map<String, dynamic> toJson() => {
    'culte_id': culteId,
    'culte_titre': culteTitre,
    'eglise_nom': egliseNom,
    'session_ouverte': sessionOuverte,
    'invitation_zone': invitationZone,
    'rayon_metres': rayonMetres,
    'balise_entree': baliseEntree,
    'latitude': latitude,
    'longitude': longitude,
    'balise_uuid': baliseUuid,
    'balise_majeur': baliseMajeur,
    'balise_seuil_rssi': baliseSeuilRssi,
  };
}
