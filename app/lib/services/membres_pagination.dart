import '../models/member.dart';
import 'api_service.dart';

/// Tous les membres de l'église active, page par page.
///
/// Remplace les lectures plafonnées à 100 en silence (écart E-45) :
/// `GET /membres` accepte `limit`/`offset` et rend le `total` réel,
/// donc le choix d'un membre (nouvelle conversation, Mon église)
/// voit toute l'église, quelle que soit sa taille. La boucle
/// s'arrête sur le total annoncé, sur une page vide, ou sur une
/// page incomplète : jamais de boucle infinie si le serveur rend
/// moins que promis.
Future<List<Member>> chargerTousLesMembres(
  ApiService api, {
  int taillePage = 100,
}) async {
  final membres = <Member>[];
  var offset = 0;
  while (true) {
    final page = await api.getMembers(limit: taillePage, offset: offset);
    membres.addAll(page.membres);
    offset += page.membres.length;
    if (page.membres.isEmpty ||
        page.membres.length < taillePage ||
        membres.length >= page.total) {
      return membres;
    }
  }
}
