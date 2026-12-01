import 'package:esystem_church/models/ecole_biblique.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Tranche T1, maquette admin ESC — Groupes permanents / temporaires
/// et cours de baptême : modèles et service faux (mémoire).
/// Données EXEMPLE uniquement, jamais de données réelles.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConversationMessagerie', () {
    test('parse un groupe temporaire avec sa date de fin', () {
      final c = ConversationMessagerie.fromJson(const {
        'id': 'conv-1',
        'type': 'groupe_eglise',
        'title': 'Cours de baptême',
        'duree_type': 'temporaire',
        'date_fin': '2027-03-12T00:00:00.000Z',
      });
      expect(c.estTemporaire, isTrue);
      expect(c.libelleTemporaire, contains('Temporaire · jusqu’au'));
      expect(c.libelleTemporaire, contains('12/03/2027'));
    });

    test('groupe permanent : pas de badge', () {
      final c = ConversationMessagerie.fromJson(const {
        'id': 'conv-2',
        'type': 'groupe_eglise',
        'title': 'Chorale',
      });
      expect(c.dureeType, 'permanent');
      expect(c.estTemporaire, isFalse);
      expect(c.libelleTemporaire, isEmpty);
    });

    test('durées proposées : 1, 2, 3, 6 et 12 mois', () {
      expect(dureesGroupeMois, [1, 2, 3, 6, 12]);
    });
  });

  group('CoursEcole', () {
    test('parse un cours de baptême, temporaire 3 mois par défaut', () {
      final c = CoursEcole.fromJson(const {
        'id': 'cours-1',
        'titre': 'Préparation au baptême',
        'est_bapteme': true,
      });
      expect(c.estBapteme, isTrue);
      expect(c.groupeDureeType, 'temporaire');
      expect(c.groupeDureeMois, 3);
      expect(c.groupeDureeLabel, '3 mois');
    });

    test('cours ordinaire : pas baptême, groupe permanent possible', () {
      final c = CoursEcole.fromJson(const {
        'id': 'cours-2',
        'titre': 'Fondements de la foi',
        'est_bapteme': false,
        'groupe_duree_type': 'permanent',
        'groupe_duree_mois': 12,
      });
      expect(c.estBapteme, isFalse);
      expect(c.groupeDureeLabel, 'Permanent');
    });
  });

  group('FauxApiService', () {
    test('crée un groupe temporaire et un cours de baptême', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final groupe = await api.creerConversationMessagerie(
        type: 'groupe_eglise',
        title: 'Cours de baptême',
        participantMemberIds: const ['membre-1'],
        dureeType: 'temporaire',
        dureeMois: 3,
      );
      expect(groupe.estTemporaire, isTrue);
      expect(groupe.dateFin, isNotNull);
      expect(groupe.libelleTemporaire, contains('Temporaire · jusqu’au'));

      final cours = await api.createCoursEcole(
        titre: 'Préparation au baptême',
        estBapteme: true,
        groupeDureeType: 'temporaire',
        groupeDureeMois: 6,
      );
      expect(cours.estBapteme, isTrue);
      expect(cours.groupeDureeMois, 6);
      final maj = await api.updateCoursEcole(
        cours.id,
        groupeDureeType: 'permanent',
      );
      expect(maj.groupeDureeType, 'permanent');
      expect(maj.groupeDureeLabel, 'Permanent');
    });
  });
}
