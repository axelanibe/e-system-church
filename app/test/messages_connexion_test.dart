import 'dart:convert';

import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/http_api_service.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('Messages connexion exacts', () {
    test('401 identifiant ou mot de passe, jamais réseau', () {
      const erreur = ApiException(
        'Identifiant ou mot de passe incorrect.',
        401,
        'invalid_credentials',
      );
      expect(
        messageErreurConnexion(erreur),
        'Identifiant ou mot de passe incorrect.',
      );
    });

    test('423 compte verrouillé avec délai restant', () {
      const erreur = ApiException(
        'Compte verrouillé. Réessayez dans 7 minutes.',
        423,
        'locked',
        421,
      );
      expect(
        messageErreurConnexion(erreur),
        'Compte verrouillé. Réessayez dans 8 minutes.',
      );
      const courte = ApiException('Compte verrouillé.', 423, 'locked', 42);
      expect(
        messageErreurConnexion(courte),
        'Compte verrouillé. Réessayez dans 42 secondes.',
      );
    });

    test('réseau seulement sur vrai échec transport', () {
      const erreur = ApiException(
        'Pas de connexion internet. Vérifiez votre connexion et réessayez.',
        null,
        'hors_ligne',
      );
      expect(messageErreurConnexion(erreur), contains('Pas de connexion'));
      expect(
        messageErreurConnexion(StateError('panne locale')),
        'Quelque chose ne va pas. Réessayez.',
      );
      expect(
        messageErreurConnexion(const ApiException('Erreur 500.', 500)),
        'Le serveur ne répond pas correctement. Réessayez.',
      );
    });

    test('message serveur long gardé exact', () {
      const message =
          "Ce compte n'a pas accès à la Plateforme. Seuls l'admin de la plateforme et ses aides s'y connectent.";
      const erreur = ApiException(message, 403, 'pas_acces_plateforme');
      expect(messageErreurConnexion(erreur), message);
    });
  });

  group('HTTP connexion', () {
    test('401 et 423 gardent statut, code et délai', () async {
      final reponses = [
        http.Response(
          jsonEncode({
            'error': 'invalid_credentials',
            'message': 'Identifiant ou mot de passe incorrect.',
          }),
          401,
          headers: {'content-type': 'application/json'},
        ),
        http.Response(
          jsonEncode({
            'error': 'locked',
            'message': 'Compte verrouillé. Réessayez dans 7 minutes.',
            'retry_after_seconds': 421,
          }),
          423,
          headers: {'content-type': 'application/json'},
        ),
      ];
      final api = HttpApiService(
        baseUrl: 'https://exemple.test',
        client: MockClient((_) async => reponses.removeAt(0)),
      );

      await expectLater(
        api.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statut', 401)
              .having((e) => e.code, 'code', 'invalid_credentials')
              .having(
                messageErreurConnexion,
                'message',
                'Identifiant ou mot de passe incorrect.',
              ),
        ),
      );
      await expectLater(
        api.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statut', 423)
              .having((e) => e.code, 'code', 'locked')
              .having((e) => e.retryAfterSeconds, 'délai', 421)
              .having(
                messageErreurConnexion,
                'message',
                'Compte verrouillé. Réessayez dans 8 minutes.',
              ),
        ),
      );
    });

    test('ClientException devient hors ligne, réponse illisible non', () async {
      final apiReseau = HttpApiService(
        baseUrl: 'https://exemple.test',
        client: MockClient(
          (_) async => throw http.ClientException('Load failed'),
        ),
      );
      await expectLater(
        apiReseau.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'hors_ligne')
              .having(
                messageErreurConnexion,
                'message',
                contains('Pas de connexion internet'),
              ),
        ),
      );

      final apiIllisible = HttpApiService(
        baseUrl: 'https://exemple.test',
        client: MockClient((_) async => http.Response('<html>', 502)),
      );
      await expectLater(
        apiIllisible.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'reponse_illisible')
              .having(
                messageErreurConnexion,
                'message',
                'Le serveur ne répond pas correctement. Réessayez.',
              ),
        ),
      );
    });
  });
}
