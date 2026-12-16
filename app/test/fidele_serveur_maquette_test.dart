import 'package:flutter_test/flutter_test.dart';

import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/messagerie.dart';

void main() {
  group('Tranche serveur fidèle (maquette refonte)', () {
    test('MaCotisation : montant, reste, échéance, statut', () {
      final cotisation = MaCotisation.fromJson({
        'configuree': true,
        'actif': true,
        'montant_fcfa': 5000,
        'periodicite': 'mensuelle',
        'periode': '2026-12',
        'echeance': '2026-12-31',
        'paye_periode_fcfa': 2000,
        'total_verse_fcfa': 7000,
        'reste_fcfa': 3000,
        'surplus_fcfa': 0,
        'statut': 'partielle',
      });
      expect(cotisation.montantFcfa, 5000);
      expect(cotisation.resteFcfa, 3000);
      expect(cotisation.echeance, '2026-12-31');
      expect(cotisation.statutLabel, 'Partielle');
      expect(cotisation.periodiciteLabel, 'Mensuelle');
    });

    test('MaCotisation non configurée : aucun montant inventé', () {
      final cotisation = MaCotisation.fromJson({
        'configuree': false,
        'actif': false,
        'montant_fcfa': null,
        'reste_fcfa': null,
        'statut': 'non_configuree',
      });
      expect(cotisation.montantFcfa, isNull);
      expect(cotisation.resteFcfa, isNull);
      expect(cotisation.statutLabel, 'Non configurée');
    });

    test('MaCarte : fonction et statut cotisation du serveur', () {
      final carte = MaCarte.fromJson({
        'member': {
          'id': 'm1',
          'church_id': 'e1',
          'matricule': 'M-EX-1',
          'full_name': 'Fidèle EXEMPLE',
          'fonction': 'Chantre',
          'status': 'actif',
        },
        'church': {
          'id': 'e1',
          'code': 'ESC-9001',
          'name': 'Église EXEMPLE',
          'status': 'active',
        },
        'cotisation': {
          'configuree': true,
          'actif': true,
          'montant_fcfa': 5000,
          'periodicite': 'mensuelle',
          'statut': 'payee',
          'reste_fcfa': 0,
        },
      });
      expect(carte.member.fonctionAffichee, 'Chantre');
      expect(carte.cotisation?.statutLabel, 'À jour');
    });

    test('Conversation : épinglée, archivée, silence par participant', () {
      final conversation = ConversationMessagerie.fromJson({
        'id': 'c1',
        'type': 'directe',
        'pinned_at': '2026-12-16T05:00:00Z',
        'archived_at': null,
        'notifications_muted': true,
      });
      expect(conversation.epinglee, isTrue);
      expect(conversation.archivee, isFalse);
      expect(conversation.notificationsMuted, isTrue);
      final maj = conversation.copyWith(effacerPinned: true);
      expect(maj.epinglee, isFalse);
      expect(maj.notificationsMuted, isTrue);
    });
  });
}
