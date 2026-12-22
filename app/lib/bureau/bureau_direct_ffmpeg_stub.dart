import 'bureau_direct_commande.dart';

class BureauMoteurDirect {
  bool get enCours => false;
  BureauProgressionDirect? get progression => null;
  String get dernierJournal => '';

  Future<String?> localiser() async => null;
  Future<BureauAppareilsDirect> appareils() async =>
      const BureauAppareilsDirect();
  Future<String> encodeurDisponible() async => '';
  Future<void> demarrer(
    BureauConfigDirect config, {
    required void Function(String statut) surStatut,
  }) async {
    throw UnsupportedError('Direct FFmpeg, logiciel Windows seulement.');
  }

  Future<void> arreter() async {}
}
