import '../models/chaine_priere.dart';
import '../models/temoignage.dart';
import 'api_service.dart';

/// Composition réelle du badge Menu fidèle (maquette §0.1, §5).
///
/// La maquette pose le principe (badge total à voir du Menu, 99+)
/// sans énumérer la composition (§7.16). Les deux seules portes du
/// Menu fidèle qui portent un compteur chiffré dans la maquette sont
/// comptées ici, depuis les données réelles du fidèle :
/// - Prière : heures libres de la chaîne du jour (§5, badge Prière) ;
/// - Témoignages : mes demandes en attente de validation (§5.5,
///   badge « Demandes »).
/// Aucune autre porte du Menu n'a de compteur dans la maquette :
/// rien d'autre n'est additionné, aucun chiffre n'est inventé.
/// Si une source échoue, l'erreur remonte : l'appelant affiche un
/// message simple au lieu d'un total silencieusement incomplet.
class BadgeMenuFidele {
  const BadgeMenuFidele({
    required this.heuresLibres,
    required this.temoignagesEnAttente,
  });

  final int heuresLibres;
  final int temoignagesEnAttente;

  int get total => heuresLibres + temoignagesEnAttente;
}

Future<BadgeMenuFidele> chargerBadgeMenuFidele(ApiService api) async {
  final jourFuture = api.getChainePriere();
  final temoignagesFuture = api.getTemoignages();
  final ChainePriereJour jour = await jourFuture;
  final TemoignagesPageData temoignages = await temoignagesFuture;
  return BadgeMenuFidele(
    heuresLibres: jour.creneaux.where((c) => c.estLibre).length,
    temoignagesEnAttente: temoignages.miens.where((t) => t.enAttente).length,
  );
}
