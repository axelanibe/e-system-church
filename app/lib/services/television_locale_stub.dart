import 'television_intelligente.dart';

ServiceTelevisionIntelligente creerServiceTelevisionLocale() =>
    const _ServiceTelevisionLocaleIndisponible();

class _ServiceTelevisionLocaleIndisponible
    implements ServiceTelevisionIntelligente {
  const _ServiceTelevisionLocaleIndisponible();

  static const _raison =
      'Recherche DLNA et Roku indisponible sur le web. '
      'Utilisez Android, iPhone ou la régie HDMI.';

  @override
  Future<EtatTelevisionIntelligente> etat() async =>
      const EtatTelevisionIntelligente(
        disponible: false,
        raison: _raison,
        protocole: 'DLNA · Roku',
        capacites: {},
        limite: _raison,
      );

  @override
  Future<List<TelevisionDecouverte>> rechercher() async => const [];

  @override
  Future<DemandeAppairageTelevision> demanderAppairage(
    String televisionId,
  ) async => throw StateError(_raison);

  @override
  Future<EtatTelevisionIntelligente> confirmerCodeTelevision(
    String televisionId,
    String code,
  ) async => throw StateError(_raison);

  @override
  Future<EtatTelevisionIntelligente> connecter(String televisionId) async =>
      throw StateError(_raison);

  @override
  Future<void> envoyer(ContenuTelevision contenu) async =>
      throw StateError(_raison);

  @override
  Future<void> pauseLecture(bool pause) async => throw StateError(_raison);

  @override
  Future<void> volume(int valeur) async => throw StateError(_raison);

  @override
  Future<void> deconnecter() async {}

  @override
  Future<void> revoquer() async {}

  @override
  Future<void> ouvrirAirPlay() async => throw StateError(_raison);
}
