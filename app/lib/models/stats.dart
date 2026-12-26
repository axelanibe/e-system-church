import 'rapport.dart';

/// PostgreSQL renvoie count et sum en chaînes via node-postgres.
/// Lire nombres et chaînes évite une erreur accueil complète.
int _entierApi(dynamic valeur) {
  if (valeur is num) return valeur.toInt();
  if (valeur is String) return num.tryParse(valeur.trim())?.toInt() ?? 0;
  return 0;
}

/// Statistiques globales d'une église (`GET /stats/globales` :
/// `{ eglise: {…vue v_stats_eglise…}, reseau: […] }`).
class StatsGlobales {
  final int membresActifs;
  final int nouveauxConvertis;
  final int baptemes;
  final int cultesMois;
  final int presencesMois;
  final int recettesMoisFcfa;
  final int depensesMoisFcfa;
  final List<RapportSousEglise> reseau;

  const StatsGlobales({
    required this.membresActifs,
    required this.nouveauxConvertis,
    required this.baptemes,
    required this.cultesMois,
    required this.presencesMois,
    required this.recettesMoisFcfa,
    required this.depensesMoisFcfa,
    required this.reseau,
  });

  factory StatsGlobales.fromJson(Map<String, dynamic> json) {
    final eglise = json['eglise'] as Map<String, dynamic>? ?? json;
    return StatsGlobales(
      membresActifs: _entierApi(eglise['membres_actifs']),
      nouveauxConvertis: _entierApi(eglise['nouveaux_convertis']),
      baptemes: _entierApi(eglise['baptemes']),
      cultesMois: _entierApi(eglise['cultes_mois']),
      presencesMois: _entierApi(eglise['presences_mois']),
      recettesMoisFcfa: _entierApi(eglise['recettes_mois_fcfa']),
      depensesMoisFcfa: _entierApi(eglise['depenses_mois_fcfa']),
      reseau: (json['reseau'] as List<dynamic>? ?? [])
          .map((e) => RapportSousEglise.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
