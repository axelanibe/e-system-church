import '../utils/format.dart';

/// Un Go, conversion unique partout dans le client.
const int octetsParGo = 1024 * 1024 * 1024;

/// Enseignement audio publié par l'église (lot 9). Le fichier vit
/// dans R2 côté serveur, l'application ne reçoit que les
/// métadonnées et une adresse d'écoute relayée par le serveur.
class EnseignementAudio {
  final String id;
  final String titre;
  final String? orateur;
  final String datePredication; // « AAAA-MM-JJ »
  final int? dureeSecondes;
  final String? audioMime;
  final int? audioTailleOctets;

  /// en_attente, publie ou retire. Le membre ne reçoit que publie.
  final String statut;
  final String visibilite;
  final bool aAudio;
  final DateTime? createdAt;

  const EnseignementAudio({
    required this.id,
    required this.titre,
    this.orateur,
    required this.datePredication,
    this.dureeSecondes,
    this.audioMime,
    this.audioTailleOctets,
    this.statut = 'publie',
    this.visibilite = 'membres',
    this.aAudio = true,
    this.createdAt,
  });

  factory EnseignementAudio.fromJson(Map<String, dynamic> json) =>
      EnseignementAudio(
        id: json['id'] as String,
        titre: json['titre'] as String,
        orateur: json['orateur'] as String?,
        datePredication: json['date_predication'] as String,
        dureeSecondes: (json['duree_secondes'] as num?)?.toInt(),
        audioMime: json['audio_mime'] as String?,
        audioTailleOctets: (json['audio_taille_octets'] as num?)?.toInt(),
        statut: json['statut'] as String? ?? 'publie',
        visibilite: json['visibilite'] as String? ?? 'membres',
        aAudio: json['a_audio'] as bool? ?? true,
        createdAt: parseDate(json['created_at'] as String?),
      );

  bool get enAttente => statut == 'en_attente';
  bool get retire => statut == 'retire';
  bool get publie => statut == 'publie';
  bool get public => visibilite == 'public';

  /// Durée lisible, par exemple 42 min ou 1 h 05. Vide si inconnue.
  String get dureeLisible {
    final secondes = dureeSecondes;
    if (secondes == null || secondes <= 0) return '';
    final heures = secondes ~/ 3600;
    final minutes = (secondes % 3600) ~/ 60;
    if (heures > 0) {
      return '$heures h ${minutes.toString().padLeft(2, '0')}';
    }
    return '$minutes min';
  }
}

/// Pack du catalogue d'espace, 5, 10 ou 25 Go. Prix selon le
/// pays et la devise de l'église mère, depuis la grille
/// plateforme. Prix null, état a_configurer, aucun prix inventé.
class PackCatalogue {
  final int tailleGo;
  final num? prixMontant;
  final String? prixDevise;
  final String? pays;
  final String etat; // configure ou a_configurer

  const PackCatalogue({
    required this.tailleGo,
    this.prixMontant,
    this.prixDevise,
    this.pays,
    this.etat = 'a_configurer',
  });

  factory PackCatalogue.fromJson(Map<String, dynamic> json) => PackCatalogue(
    tailleGo: (json['taille_go'] as num).toInt(),
    prixMontant: json['prix_montant'] as num?,
    prixDevise: json['prix_devise'] as String?,
    pays: json['pays'] as String?,
    etat: json['etat'] as String? ?? 'a_configurer',
  );

  bool get prixConfigure =>
      etat == 'configure' &&
      prixMontant != null &&
      prixMontant! > 0 &&
      (prixDevise?.trim().isNotEmpty ?? false);

  /// Catalogue en FCFA, XOF ou XAF. Calcul local exact permis,
  /// prix annuel multiplié par la durée, aucune conversion.
  bool get prixEnFcfa {
    final devise = prixDevise?.trim().toUpperCase();
    return devise == 'FCFA' || devise == 'XOF' || devise == 'XAF';
  }

  /// Montant pack exact en FCFA pour la durée, ou null si le
  /// catalogue est dans une autre devise. Dans ce cas, seul
  /// l'aperçu serveur donne le total exact avant paiement.
  int? montantFcfaDuree(int dureeAnnees) {
    if (!prixConfigure || !prixEnFcfa) return null;
    return (prixMontant! * dureeAnnees).round();
  }

  /// Montant catalogue pour la durée, dans sa propre devise.
  num? montantCatalogueDuree(int dureeAnnees) =>
      prixConfigure ? prixMontant! * dureeAnnees : null;

  /// Prix lisible avec devise, ou état à configurer.
  String get prixLisible {
    if (!prixConfigure) return 'Prix à configurer par la plateforme';
    final montant = prixMontant!;
    final texte =
        montant == montant.roundToDouble()
            ? montant.toInt().toString()
            : montant.toStringAsFixed(2).replaceAll('.', ',');
    return '$texte ${prixDevise ?? ''}'.trim();
  }
}

/// Pack actif porté par l'église mère. Total figé au paiement,
/// prix, taux et devise copiés, rien ne bouge ensuite.
class PackActif {
  final String id;
  final int tailleGo;
  final String? dateExpiration;
  final num? totalFigeMontant;
  final String? totalFigeDevise;
  final num? tauxChange;
  final bool alerteExpiration;

  const PackActif({
    required this.id,
    required this.tailleGo,
    this.dateExpiration,
    this.totalFigeMontant,
    this.totalFigeDevise,
    this.tauxChange,
    this.alerteExpiration = false,
  });

  factory PackActif.fromJson(Map<String, dynamic> json) => PackActif(
    id: json['id'] as String,
    tailleGo: (json['taille_go'] as num).toInt(),
    dateExpiration: json['date_expiration'] as String?,
    totalFigeMontant: json['total_fige_montant'] as num?,
    totalFigeDevise: json['total_fige_devise'] as String?,
    tauxChange: json['taux_change'] as num?,
    alerteExpiration: json['alerte_expiration'] as bool? ?? false,
  );

  String get totalFigeLisible {
    if (totalFigeMontant == null) return '';
    final montant = totalFigeMontant!;
    final texte =
        montant == montant.roundToDouble()
            ? montant.toInt().toString()
            : montant.toStringAsFixed(2).replaceAll('.', ',');
    return 'Total figé $texte ${totalFigeDevise ?? ''}'.trim();
  }
}

/// Commande de pack en attente de paiement, choisie à
/// l'inscription ou au paiement. Total figé au paiement seulement.
class PackEnAttente {
  final String id;
  final int tailleGo;
  final String origine;
  final num? prixMontant;
  final String? prixDevise;

  const PackEnAttente({
    required this.id,
    required this.tailleGo,
    this.origine = 'paiement',
    this.prixMontant,
    this.prixDevise,
  });

  factory PackEnAttente.fromJson(Map<String, dynamic> json) => PackEnAttente(
    id: json['id'] as String,
    tailleGo: (json['taille_go'] as num).toInt(),
    origine: json['origine'] as String? ?? 'paiement',
    prixMontant: json['prix_montant'] as num?,
    prixDevise: json['prix_devise'] as String?,
  );
}

/// Détail d'une église du pool, mère ou annexe.
class EglisePoolDetail {
  final String churchId;
  final String nom;
  final bool estMere;
  final int utiliseOctets;
  final int? limiteOctets;
  final int reserveOctets;
  final int? restantOctets;

  const EglisePoolDetail({
    required this.churchId,
    required this.nom,
    this.estMere = false,
    this.utiliseOctets = 0,
    this.limiteOctets,
    this.reserveOctets = 0,
    this.restantOctets,
  });

  factory EglisePoolDetail.fromJson(Map<String, dynamic> json) =>
      EglisePoolDetail(
        churchId: json['church_id'] as String,
        nom: json['nom'] as String? ?? '',
        estMere: json['est_mere'] as bool? ?? false,
        utiliseOctets: (json['utilise_octets'] as num?)?.toInt() ?? 0,
        limiteOctets: (json['limite_octets'] as num?)?.toInt(),
        reserveOctets: (json['reserve_octets'] as num?)?.toInt() ?? 0,
        restantOctets: (json['restant_octets'] as num?)?.toInt(),
      );
}

class DemandeEspace {
  final String id;
  final String churchId;
  final String nom;
  final int demandeOctets;
  final String statut;
  const DemandeEspace({
    required this.id,
    required this.churchId,
    this.nom = '',
    required this.demandeOctets,
    this.statut = 'en_attente',
  });
  factory DemandeEspace.fromJson(Map<String, dynamic> json) => DemandeEspace(
    id: json['id'] as String,
    churchId: json['church_id'] as String,
    nom: json['nom'] as String? ?? '',
    demandeOctets: (json['demande_octets'] as num).toInt(),
    statut: json['statut'] as String? ?? 'en_attente',
  );
}

/// Espace enseignements du pool, base 2 Go mère et annexes,
/// packs 5, 10 et 25 Go en plus, jauge alerte à 80 pour cent,
/// limite annexe optionnelle.
class QuotaAudio {
  final int utiliseOctets;
  final int quotaOctets;
  final int restantOctets;
  final int baseOctets;
  final int packsOctets;
  final bool alerte80;
  final bool estMere;
  final String? pays;
  final String? devise;
  final int utiliseEgliseOctets;
  final int? limiteEgliseOctets;
  final List<PackActif> packsActifs;
  final List<PackEnAttente> packsEnAttente;
  final List<PackCatalogue> cataloguePacks;
  final List<EglisePoolDetail> detailEglises;
  final int reserveEgliseOctets;
  final bool alerteLimite80;
  final List<DemandeEspace> demandesEspace;

  /// Plan actif porté par le pool, retenu tel quel du serveur.
  final String? planCode;

  const QuotaAudio({
    this.utiliseOctets = 0,
    this.quotaOctets = 0,
    this.restantOctets = 0,
    this.baseOctets = 0,
    this.packsOctets = 0,
    this.alerte80 = false,
    this.estMere = false,
    this.pays,
    this.devise,
    this.utiliseEgliseOctets = 0,
    this.limiteEgliseOctets,
    this.packsActifs = const [],
    this.packsEnAttente = const [],
    this.cataloguePacks = const [],
    this.detailEglises = const [],
    this.reserveEgliseOctets = 0,
    this.alerteLimite80 = false,
    this.demandesEspace = const [],
    this.planCode,
  });

  factory QuotaAudio.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const QuotaAudio();
    int entier(String cle) => (json[cle] as num?)?.toInt() ?? 0;
    return QuotaAudio(
      utiliseOctets: entier('utilise_octets'),
      quotaOctets: entier('quota_octets'),
      restantOctets: entier('restant_octets'),
      baseOctets: entier('base_octets'),
      packsOctets: entier('packs_octets'),
      alerte80: json['alerte_80'] as bool? ?? false,
      estMere: json['est_mere'] as bool? ?? false,
      pays: json['pays'] as String?,
      devise: json['devise'] as String?,
      utiliseEgliseOctets: entier('utilise_eglise_octets'),
      limiteEgliseOctets: (json['limite_eglise_octets'] as num?)?.toInt(),
      reserveEgliseOctets: entier('reserve_eglise_octets'),
      alerteLimite80: json['alerte_limite_80'] as bool? ?? false,
      planCode: json['plan_code'] as String?,
      demandesEspace:
          ((json['demandes_espace'] as List?) ?? const [])
              .map(
                (e) =>
                    DemandeEspace.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(),
      packsActifs:
          ((json['packs_actifs'] as List?) ?? const [])
              .map(
                (e) => PackActif.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(),
      packsEnAttente:
          ((json['packs_en_attente'] as List?) ?? const [])
              .map(
                (e) =>
                    PackEnAttente.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(),
      cataloguePacks:
          ((json['catalogue_packs'] as List?) ?? const [])
              .map(
                (e) =>
                    PackCatalogue.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(),
      detailEglises:
          ((json['detail_eglises'] as List?) ?? const [])
              .map(
                (e) => EglisePoolDetail.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(),
    );
  }

  /// Pool actif réel, stockage du plan actif plus packs actifs.
  /// Un plan choisi non payé ne gonfle jamais ce pool.
  /// Repli sur quota_octets seulement si base et packs absents.
  int get poolActifOctets {
    final pool = baseOctets + packsOctets;
    return pool > 0 ? pool : quotaOctets;
  }

  /// Somme des limites distribuées aux églises du pool.
  /// La réserve est incluse dans chaque limite, jamais ajoutée.
  int get limitesDistribueesOctets =>
      detailEglises.fold<int>(0, (somme, e) => somme + (e.limiteOctets ?? 0));

  /// Somme des réserves, incluses dans les limites.
  int get reservesOctets =>
      detailEglises.fold<int>(0, (somme, e) => somme + e.reserveOctets);

  /// Reste du pool actif après limites distribuées.
  int get restePoolOctets => poolActifOctets - limitesDistribueesOctets;

  bool get limitesDepassentPool =>
      poolActifOctets > 0 && limitesDistribueesOctets > poolActifOctets;

  bool get reservesDepassentPool =>
      poolActifOctets > 0 && reservesOctets > poolActifOctets;

  /// Part utilisée du pool actif, entre 0 et 1, pour la jauge.
  double get partUtilisee {
    if (poolActifOctets <= 0) return 0;
    return (utiliseOctets / poolActifOctets).clamp(0, 1).toDouble();
  }
}

/// Réponse de la liste des enseignements audio.
class EnseignementsAudioPage {
  final List<EnseignementAudio> items;
  final QuotaAudio quota;

  /// Faux quand R2 n'est pas configuré sur le serveur. La
  /// publication est alors fermée, et l'écran le dit.
  final bool stockageDisponible;

  const EnseignementsAudioPage({
    this.items = const [],
    this.quota = const QuotaAudio(),
    this.stockageDisponible = false,
  });

  factory EnseignementsAudioPage.fromJson(Map<String, dynamic> json) =>
      EnseignementsAudioPage(
        items:
            ((json['items'] as List?) ?? const [])
                .map(
                  (e) => EnseignementAudio.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList(),
        quota: QuotaAudio.fromJson(
          json['quota'] == null
              ? null
              : Map<String, dynamic>.from(json['quota'] as Map),
        ),
        stockageDisponible: json['stockage_disponible'] as bool? ?? false,
      );
}

/// Taille lisible en Mo ou Go, virgule française.
String tailleAudioLisible(int octets) {
  const mo = 1024 * 1024;
  const go = octetsParGo;
  String nombre(double valeur) {
    final texte = valeur
        .toStringAsFixed(valeur >= 100 ? 0 : 1)
        .replaceAll('.', ',');
    return texte.endsWith(',0') ? texte.substring(0, texte.length - 2) : texte;
  }

  if (octets >= go) return '${nombre(octets / go)} Go';
  return '${nombre(octets / mo)} Mo';
}
