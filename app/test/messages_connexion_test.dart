import 'dart:convert';

import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/http_api_service.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> reponseConnexion() => {
  'token': 'jeton-test',
  'refresh_token': 'rafraichissement-test',
  'user': {
    'id': 'u1',
    'full_name': 'Membre EXEMPLE',
    'email': 'a@exemple.test',
  },
  'church': {'id': 'c1', 'code': 'ESC-0001', 'name': 'Église EXEMPLE'},
  'eglises': [],
};

HttpApiService apiTest(
  http.Client client, {
  bool horsLigne = false,
  List<Duration>? delais,
}) => HttpApiService(
  baseUrl: 'https://exemple.test',
  client: client,
  appareilHorsLigne: () => horsLigne,
  attendreReprise: (_) async {},
  delaiMessageReveil: Duration.zero,
  delaisConnexion:
      delais ??
      const [Duration(seconds: 5), Duration(seconds: 5), Duration(seconds: 5)],
);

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

    test('transport serveur endormi, trois essais, message serveur', () async {
      var essais = 0;
      final attentes = <String?>[];
      final apiReseau = apiTest(
        MockClient((_) async {
          essais++;
          throw http.ClientException('Load failed');
        }),
      );
      apiReseau.onMessageAttente = attentes.add;
      await expectLater(
        apiReseau.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'hors_ligne')
              .having(
                messageErreurConnexion,
                'message',
                'Serveur injoignable. Réessayez dans un instant.',
              ),
        ),
      );
      expect(essais, 3);
      expect(attentes, contains('Serveur en réveil. Reprise automatique…'));
      expect(attentes.last, isNull);
    });

    test('appareil hors ligne réel, internet nommé, un essai', () async {
      var essais = 0;
      final api = apiTest(
        MockClient((_) async {
          essais++;
          throw http.ClientException('Load failed');
        }),
        horsLigne: true,
      );
      await expectLater(
        api.login(identifiant: 'a@exemple.test', password: 'faux'),
        throwsA(
          isA<ApiException>().having(
            messageErreurConnexion,
            'message',
            contains('Pas de connexion internet'),
          ),
        ),
      );
      expect(essais, 1);
    });

    test('réveil puis succès, 503 puis transport puis connexion', () async {
      var essais = 0;
      final attentes = <String?>[];
      final api = apiTest(
        MockClient((_) async {
          essais++;
          if (essais == 1) return http.Response('<html>', 503);
          if (essais == 2) throw http.ClientException('Load failed');
          return http.Response(
            jsonEncode(reponseConnexion()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      api.onMessageAttente = attentes.add;
      final resultat = await api.login(
        identifiant: 'a@exemple.test',
        password: 'secret',
      );
      expect(resultat.token, 'jeton-test');
      expect(essais, 3);
      expect(attentes, contains('Serveur en réveil. Reprise automatique…'));
      expect(attentes.last, isNull);
    });

    test('délai dépassé puis succès au deuxième essai', () async {
      var essais = 0;
      final api = apiTest(
        MockClient((_) async {
          essais++;
          if (essais == 1) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
          return http.Response(
            jsonEncode(reponseConnexion()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
        delais: const [
          Duration(milliseconds: 20),
          Duration(seconds: 5),
          Duration(seconds: 5),
        ],
      );
      final resultat = await api.login(
        identifiant: 'a@exemple.test',
        password: 'secret',
      );
      expect(resultat.token, 'jeton-test');
      expect(essais, 2);
    });

    test('santé réveil avant connexion, reprise puis succès', () async {
      var essais = 0;
      final api = apiTest(
        MockClient((_) async {
          essais++;
          if (essais < 3) return http.Response('<html>', 503);
          return http.Response(
            jsonEncode({'ok': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      expect(await api.getSante(), {'ok': true});
      expect(essais, 3);
    });

    test('paiement jamais rejoué, un seul essai', () async {
      var essais = 0;
      final api = apiTest(
        MockClient((_) async {
          essais++;
          throw http.ClientException('Load failed');
        }),
      );
      await expectLater(
        api.creerCommandePaypalAbonnement(dureeAnnees: 1),
        throwsA(isA<ApiException>()),
      );
      expect(essais, 1);
    });

    test('réponse illisible 502, reprise puis message serveur', () async {
      var essais = 0;
      final apiIllisible = apiTest(
        MockClient((_) async {
          essais++;
          return http.Response('<html>', 502);
        }),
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
      expect(essais, 3);
    });
  });

  group('Capture attente réveil', () {
    testWidgets('message réveil visible 390', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Padding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 320),
                  FilledButton(onPressed: null, child: Text('Connexion…')),
                  MessageAttenteConnexion(
                    message: 'Serveur en réveil. Reprise automatique…',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('Serveur en réveil. Reprise automatique…'),
        findsOneWidget,
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/connexion_reveil_390.png'),
      );
    });
  });
}
