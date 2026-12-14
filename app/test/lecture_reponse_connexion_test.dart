import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Lecture réponse connexion', () {
    test('lit la forme Plateforme super_admin du serveur', () {
      final result = AuthResult.fromJson({
        'token': 'jeton-test',
        'refresh_token': 'rafraichissement-test',
        'user': {
          'id': 'utilisateur-1',
          'full_name': 'Admin Plateforme',
          'email': 'admin@example.test',
        },
        'church': {
          'id': 'eglise-plateforme',
          'code': 'ESC-XZ2SCA',
          'code_fidele': null,
          'name': 'Plateforme',
          'city': null,
          'parent_church_id': null,
          'status': 'active',
          'role': 'super_admin',
          'logo_url': null,
          'couleur_principale': null,
          'devise': 'FCFA',
          'fuseau_horaire': 'Africa/Abidjan',
          'description': null,
          'horaires_cultes': [
            {'jour': 'Dimanche', 'heure': '09:00', 'titre': 'Culte'},
          ],
          'nom_temple': null,
          'temple_reduit': null,
          'abreviation': null,
          'commune': null,
          'pays': 'CI',
          'country': 'Côte d’Ivoire',
          'prefere_temple_reduit': false,
          'modele_financier': null,
        },
        'eglises': [
          {
            'role': 'super_admin',
            'church': {
              'id': 'eglise-plateforme',
              'code': 'ESC-XZ2SCA',
              'name': 'Plateforme',
              'status': 'active',
              'horaires_cultes': [],
            },
          },
        ],
      });

      expect(result.token, 'jeton-test');
      expect(result.church.role, 'super_admin');
      expect(result.eglises.single.role, 'super_admin');
      expect(result.church.horairesCultes.single.titre, 'Culte');
    });

    test('une ancienne appartenance mal formée ne bloque pas le 200', () {
      final result = AuthResult.fromJson({
        'token': 'jeton-test',
        'refresh_token': null,
        'user': {
          'id': 42,
          'full_name': null,
          'email': null,
          'phone': 2250700000000,
          'photo_url': false,
        },
        'church': {
          'id': 'eglise-plateforme',
          'code': null,
          'name': null,
          'status': null,
          'role': 'super_admin',
          'devise': 952,
          'prefere_temple_reduit': '1',
          'horaires_cultes': {'jour': 'Dimanche', 'heure': 9},
        },
        'eglises': [
          {
            'role': 'super_admin',
            'church': {
              'id': 'eglise-plateforme',
              'code': 'ESC-XZ2SCA',
              'name': 'Plateforme',
              'horaires_cultes':
                  '[{"jour":"Dimanche","heure":"09:00","titre":"Culte"}]',
            },
          },
          {
            'church': {
              'id': 'ancienne-eglise',
              'code': 9694,
              'name': 'Ancienne église',
              'role': 'membre',
              'horaires_cultes': 'ancien format illisible',
            },
          },
          null,
          'entrée illisible',
          {'role': 'membre'},
          {
            'church': {
              'id': 'sans-role',
              'code': 'ESC-0001',
              'name': 'Sans rôle',
            },
          },
        ],
        'rattachement': 'illisible',
      });

      expect(result.user.id, '42');
      expect(result.user.fullName, '');
      expect(result.user.phone, '2250700000000');
      expect(result.user.photoUrl, isNull);
      expect(result.church.code, '');
      expect(result.church.name, '');
      expect(result.church.status, 'active');
      expect(result.church.role, 'super_admin');
      expect(result.church.devise, '952');
      expect(result.church.prefereTempleReduit, isTrue);
      expect(result.church.horairesCultes.single.jour, 'Dimanche');
      expect(result.church.horairesCultes.single.heure, '9');
      expect(result.church.horairesCultes.single.titre, '');
      expect(result.eglises, hasLength(2));
      expect(result.eglises.first.church.horairesCultes.single.titre, 'Culte');
      expect(result.eglises.last.role, 'membre');
      expect(result.eglises.last.church.code, '9694');
      expect(result.eglises.last.church.horairesCultes, isEmpty);
      expect(result.rattachement, isNull);
    });

    test('lit les variantes anciennes des horaires', () {
      Church eglise(Object? horaires) => Church.fromJson({
        'id': 'eglise-1',
        'code': 'ESC-0001',
        'name': 'Église test',
        'horaires_cultes': horaires,
      });

      expect(eglise(null).horairesCultes, isEmpty);
      expect(eglise('illisible').horairesCultes, isEmpty);
      expect(
        eglise({'jour': 'Mercredi', 'heure': '18:30'})
            .horairesCultes
            .single
            .jour,
        'Mercredi',
      );
      expect(
        eglise([
          {'jour': 'Vendredi'},
          {'jour': null, 'heure': null, 'titre': null},
          'illisible',
        ]).horairesCultes,
        hasLength(1),
      );
    });

    test('garde le jeton et les identités obligatoires', () {
      Map<String, dynamic> reponse() => {
        'token': 'jeton-test',
        'user': {'id': 'utilisateur-1', 'full_name': 'Admin'},
        'church': {
          'id': 'eglise-1',
          'code': 'ESC-0001',
          'name': 'Église test',
          'role': 'super_admin',
        },
        'eglises': [],
      };

      expect(
        () => AuthResult.fromJson(reponse()..remove('token')),
        throwsFormatException,
      );
      expect(
        () => AuthResult.fromJson(reponse()..['user'] = {'full_name': 'Admin'}),
        throwsFormatException,
      );
      expect(
        () => AuthResult.fromJson(
          reponse()..['church'] = {'code': 'ESC-0001', 'name': 'Église test'},
        ),
        throwsFormatException,
      );
    });

    test('MeResult reprend le rôle porté par l’église choisie', () {
      final result = MeResult.fromJson({
        'user': {'id': 'utilisateur-1', 'full_name': null},
        'church': {
          'id': 'eglise-plateforme',
          'code': null,
          'name': null,
          'role': 'super_admin',
          'horaires_cultes': null,
        },
        'eglises': 'illisible',
      });

      expect(result.role, 'super_admin');
      expect(result.eglises, isEmpty);
    });
  });
}
