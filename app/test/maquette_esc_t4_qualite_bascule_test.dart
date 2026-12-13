import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/parametres.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tranche T4, canal de version (migration 047). L'écran Qualité
/// et bascule débranché est supprimé au lot 7, le modèle du canal
/// reste couvert. Données EXEMPLE uniquement.

void main() {
  group('Canal de version', () {
    test('parse beta, défaut stable quand le champ est absent', () {
      const beta = EgliseParametres(canalVersion: 'beta');
      expect(beta.canalVersion, 'beta');
      final sansCanal = EgliseParametres.fromJson(const {
        'eglise_nom': 'Église EXEMPLE',
      });
      expect(sansCanal.canalVersion, 'stable');
      final lu = EgliseParametres.fromJson(const {'canal_version': 'beta'});
      expect(lu.canalVersion, 'beta');
    });

    test('FauxApiService : le canal survit à un aller-retour', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: 'demo1234',
      );
      expect((await api.getParametres()).canalVersion, 'stable');
      final maj = await api.saveParametres(canalVersion: 'beta');
      expect(maj.canalVersion, 'beta');
      expect((await api.getParametres()).canalVersion, 'beta');
      final retour = await api.saveParametres(canalVersion: 'stable');
      expect(retour.canalVersion, 'stable');
    });

    test('FauxApiService : /sante simulée avec version', () async {
      final api = FauxApiService();
      final sante = await api.getSante();
      expect(sante['status'], 'ok');
      expect(sante['version'], '0.1.0');
    });
  });
}
