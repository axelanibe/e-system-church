import 'dart:typed_data';

import 'projection_locale_crypto.dart';

class DemandeLocaleRecue {
  final String titre;
  final String type;
  final String nomFichier;
  final String place;
  final bool direct;
  final String envoyeurNom;
  final String envoyeurRole;
  final String chemin;
  final int taille;
  final String priorite;
  final bool prechargement;
  final String clientUuid;
  const DemandeLocaleRecue({
    required this.titre,
    required this.type,
    required this.nomFichier,
    required this.place,
    required this.direct,
    required this.envoyeurNom,
    required this.envoyeurRole,
    required this.chemin,
    required this.taille,
    this.priorite = 'normale',
    this.prechargement = false,
    this.clientUuid = '',
  });
}

class MesuresReceptionProjection {
  const MesuresReceptionProjection({
    this.enCours = 0,
    this.recues = 0,
    this.prechargees = 0,
    this.activationsCache = 0,
    this.reprises = 0,
    this.octetsRecus = 0,
    this.debitMbps = 0,
    this.progression,
    this.cacheOctets = 0,
  });
  final int enCours;
  final int recues;
  final int prechargees;
  final int activationsCache;
  final int reprises;
  final int octetsRecus;
  final double debitMbps;
  final double? progression;
  final int cacheOctets;
  String get libelle => 'Réception permanente';
}

class InterfaceLocaleProjection {
  const InterfaceLocaleProjection({
    required this.nom,
    required this.adresse,
    required this.pointAcces,
  });
  final String nom;
  final String adresse;
  final bool pointAcces;
  String get libelle => '$nom · $adresse';
}

class ServeurProjectionLocale {
  String get endpoint => '';
  String get jeton => '';
  AppairageLocalQr? get appairage => null;
  List<InterfaceLocaleProjection> get interfaces => const [];
  bool get appaire => false;
  MesuresReceptionProjection get mesures => const MesuresReceptionProjection();
  Future<bool> demarrer(
    void Function(DemandeLocaleRecue demande) surDemande, {
    void Function(MesuresReceptionProjection mesures)? surMesures,
  }) async => false;
  Future<void> renouvelerAppairage({String? adresse}) async {}
  Future<void> arreter() async {}
}

Future<String?> ecrireFichierTemporaire(
  String nomFichier,
  Uint8List octets,
) async => null;

Future<Uint8List?> lireFichierLocal(String? chemin) async => null;

Future<String?> ecrireFichierCacheProjection(
  String cle,
  String nomFichier,
  Uint8List octets,
) async => null;

Future<String?> cheminCacheProjection(String cle, String nomFichier) async =>
    null;

Uint8List? lireFichierLocalSync(String? chemin) => null;

/// Web, aperçu vidéo fichier local indisponible.
Object? fichierLocalVideo(String? chemin) => null;
