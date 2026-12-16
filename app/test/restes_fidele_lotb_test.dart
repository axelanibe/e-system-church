import 'package:flutter_test/flutter_test.dart';

import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';

void main() {
  group('Restes fidèle lot B (16/12)', () {
    test('MaCellule : membres réels listés, nom et fonction', () {
      final data = MaCellule.fromJson({
        'cellule': {
          'id': 'c1',
          'church_id': 'e1',
          'nom': 'Cellule EXEMPLE',
          'quartier': 'Bingerville',
          'jour_reunion': 'Mercredi',
          'heure_reunion': '18 h',
        },
        'responsable_nom': 'Fidèle EXEMPLE',
        'membres': 2,
        'membres_liste': [
          {
            'id': 'm1',
            'full_name': 'Fidèle EXEMPLE',
            'fonction': 'Fidèle',
            'photo_url': null,
            'est_moi': true,
            'est_responsable': true,
          },
          {
            'id': 'm2',
            'full_name': 'Membre EXEMPLE',
            'fonction': 'Intercesseur',
            'photo_url': null,
            'est_moi': false,
            'est_responsable': false,
          },
        ],
        'cell_group': 'Cellule EXEMPLE',
      });
      expect(data.membresListe.length, 2);
      expect(data.membresListe.first.estMoi, isTrue);
      expect(data.membresListe.first.estResponsable, isTrue);
      expect(data.membresListe.last.fonction, 'Intercesseur');
    });

    test('MaCellule sans cellule : liste vide, rien inventé', () {
      final data = MaCellule.fromJson({
        'cellule': null,
        'responsable_nom': null,
        'membres': 0,
        'membres_liste': [],
        'cell_group': null,
      });
      expect(data.cellule, isNull);
      expect(data.membresListe, isEmpty);
    });

    test('NotificationFidele : rappel chaîne de prière ciblé', () {
      final notification = NotificationFidele.fromJson({
        'id': 'n1',
        'titre': 'Chaîne de prière',
        'message': 'Votre créneau commence à 5 h 00.',
        'type': 'chaine_priere',
        'envoyer_le': '2026-12-17T04:45:00Z',
        'created_at': '2026-12-16T10:00:00Z',
      });
      expect(notification.type, 'chaine_priere');
      expect(notification.titre, 'Chaîne de prière');
      expect(notification.envoyerLe, isNotNull);
    });

    test('MaCotisation inactive : configurée mais non due', () {
      final cotisation = MaCotisation.fromJson({
        'configuree': true,
        'actif': false,
        'montant_fcfa': 5000,
        'periodicite': 'mensuelle',
        'reste_fcfa': null,
        'statut': 'non_configuree',
      });
      expect(cotisation.configuree, isTrue);
      expect(cotisation.actif, isFalse);
      expect(cotisation.resteFcfa, isNull);
      expect(cotisation.statutLabel, 'Non configurée');
    });
  });
}
