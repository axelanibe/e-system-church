import 'church.dart';
import 'json_lecture.dart';

/// Horaire de culte affiché dans la présentation de l'église
/// (`horaires_cultes` : `[{ jour, heure, titre }]`).
class HoraireCulte {
  final String jour;
  final String heure;
  final String titre;

  const HoraireCulte({
    required this.jour,
    required this.heure,
    required this.titre,
  });

  factory HoraireCulte.fromJson(Map<String, dynamic> json) => HoraireCulte(
    jour: texteJson(json['jour']),
    heure: texteJson(json['heure']),
    titre: texteJson(json['titre']),
  );

  /// Horaires anciens ou incomplets. Null, objet unique, texte JSON
  /// et entrées partielles ne bloquent jamais la connexion.
  static List<HoraireCulte> listeDepuisJson(Object? valeur) {
    return listeMapsJson(valeur)
        .map(HoraireCulte.fromJson)
        .where(
          (horaire) =>
              horaire.jour.isNotEmpty ||
              horaire.heure.isNotEmpty ||
              horaire.titre.isNotEmpty,
        )
        .toList();
  }

  Map<String, dynamic> toJson() => {
    'jour': jour,
    'heure': heure,
    'titre': titre,
  };
}

/// Présentation publique d'une église (`GET /eglises/:code/presentation` :
/// `{ eglise, pasteur_principal, antennes }`).
class ProfilEglise {
  final Church eglise;
  final String? pasteurPrincipal;
  final List<Church> antennes;

  const ProfilEglise({
    required this.eglise,
    this.pasteurPrincipal,
    required this.antennes,
  });

  factory ProfilEglise.fromJson(Map<String, dynamic> json) => ProfilEglise(
    eglise: Church.fromJson(mapJsonRequis(json['eglise'], 'eglise')),
    pasteurPrincipal: texteOptionnelJson(json['pasteur_principal']),
    antennes: listeMapsJson(json['antennes']).map(Church.fromJson).toList(),
  );
}
