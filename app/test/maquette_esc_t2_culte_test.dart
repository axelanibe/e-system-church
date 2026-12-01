import 'package:esystem_church/models/cultes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Tranche T2, maquette admin ESC — Culte : thème au formulaire et
/// modérateur (migration 045).
/// Le Conducteur reste le champ qui définit l'orateur (obligatoire,
/// stocké dans `orateur`) : aucun second champ Orateur n'est créé.
/// Données EXEMPLE uniquement, jamais de données réelles.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Culte', () {
    test('parse le thème et le modérateur', () {
      final c = Culte.fromJson(const {
        'id': 'culte-1',
        'titre': 'Culte du dimanche',
        'date_heure': '2026-12-06T09:00',
        'lieu': 'Temple principal',
        'orateur': 'Pasteur Koffi',
        'theme': 'La foi qui déplace les montagnes',
        'moderateur': 'Sœur Aya',
      });
      expect(c.orateur, 'Pasteur Koffi');
      expect(c.theme, 'La foi qui déplace les montagnes');
      expect(c.moderateur, 'Sœur Aya');
    });

    test('thème et modérateur absents : null, pas de chaîne vide', () {
      final c = Culte.fromJson(const {
        'id': 'culte-2',
        'titre': 'Culte du dimanche',
        'date_heure': '2026-12-06T09:00',
      });
      expect(c.orateur, isNull);
      expect(c.theme, isNull);
      expect(c.moderateur, isNull);
    });
  });

  group('FauxApiService', () {
    test('crée un culte avec thème et modérateur', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final culte = await api.createCulte(
        titre: 'Culte du dimanche',
        dateHeure: '2026-12-06 09:00',
        lieu: 'Temple principal',
        orateur: 'Pasteur Koffi',
        theme: 'La foi qui déplace les montagnes',
        moderateur: 'Sœur Aya',
      );
      expect(culte.orateur, 'Pasteur Koffi');
      expect(culte.theme, 'La foi qui déplace les montagnes');
      expect(culte.moderateur, 'Sœur Aya');
      final relus = await api.getCultes();
      expect(
        relus.where((c) => c.id == culte.id).single.moderateur,
        'Sœur Aya',
      );
    });

    test('crée un culte sans thème ni modérateur', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final culte = await api.createCulte(
        titre: 'Culte du dimanche',
        dateHeure: '2026-12-06 09:00',
        lieu: 'Temple principal',
        orateur: 'Pasteur Koffi',
      );
      expect(culte.theme, isNull);
      expect(culte.moderateur, isNull);
    });
  });
}
