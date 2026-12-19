import 'dart:convert';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/http_api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/plateforme.dart';
import 'package:esystem_church/widgets/quota_avertissement.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatAdmin extends AppState {
  _EtatAdmin(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;

  @override
  bool get isMembre => false;

  @override
  String? get role => 'admin_eglise';
}

class _ApiNotifications extends FauxApiService {
  @override
  Future<List<NotificationFidele>> getMesNotifications() async => const [
    NotificationFidele(
      id: 'n-quota',
      titre: 'Abonnement à mettre à jour',
      message:
          'Quota annexes atteint, 1 sur 1. '
          'Mettez votre abonnement à jour et passez au niveau supérieur.',
      type: 'quota_abonnement',
    ),
    NotificationFidele(
      id: 'n-offrir',
      titre: 'Offrir l’abonnement',
      message: 'Promotion.',
      type: 'offrir_abonnement',
    ),
  ];
}

void _android() {
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
}

void _taille390(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('Android natif déclaré au serveur, sans achat', () async {
    _android();
    expect(surAndroidNatif, isTrue);
    expect(surMobileSansAchat, isTrue);
    expect(surIosNatif, isFalse);
    String? plateforme;
    final api = HttpApiService(
      baseUrl: 'https://exemple.test',
      client: MockClient((req) async {
        plateforme = req.headers['x-esystem-platform'];
        return http.Response(
          jsonEncode({
            'est_annexe': false,
            'abonnement': {
              'statut': 'actif',
              'plan': 'base',
              'plan_code': 'base',
              'essai_jours': 30,
              'lecture_seule': false,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await api.getMonAbonnement();
    expect(plateforme, 'android');
  });

  testWidgets('Android Abonnement, statut usage échéance seulement', (
    tester,
  ) async {
    _android();
    _taille390(tester);
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _EtatAdmin(api),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          home: const AbonnementScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plan actuel'), findsOneWidget);
    expect(find.textContaining('320 / 5 000'), findsOneWidget);
    expect(find.textContaining('Statut, Actif'), findsOneWidget);
    expect(find.textContaining('Échéance,'), findsOneWidget);
    expect(find.text('Nous joindre'), findsOneWidget);
    expect(find.text('Annuler l’abonnement'), findsOneWidget);
    expect(find.textContaining('FCFA'), findsNothing);
    expect(find.textContaining('Payer'), findsNothing);
    expect(find.text('Factures'), findsNothing);
    expect(find.textContaining('Offrir'), findsNothing);
    expect(find.textContaining('Recommandé'), findsNothing);
    expect(find.text('Comparer'), findsNothing);
    expect(find.text('Changer'), findsNothing);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(AbonnementScreen),
      matchesGoldenFile('goldens/android_abonnement_statut_390.png'),
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android quota neutre, aucun bouton', (tester) async {
    _android();
    _taille390(tester);
    await tester.pumpWidget(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(14),
            child: QuotaAvertissement(
              type: 'annexes',
              quota: {
                'plein': true,
                'annexes': 1,
                'annexes_max': 1,
                'action': 'abonnement',
                'message':
                    'Mettez votre abonnement à jour et passez '
                    'au niveau supérieur.',
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('Quota atteint'), findsOneWidget);
    expect(find.text('Plafond atteint, ajouts verrouillés.'), findsOneWidget);
    expect(find.textContaining('niveau supérieur'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    await expectLater(
      find.byType(QuotaAvertissement),
      matchesGoldenFile('goldens/android_quota_neutre_390.png'),
    );
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android notifications, quota neutre, offrir absent', () async {
    _android();
    final elements = await chargerNotifications(
      _EtatAdmin(_ApiNotifications()),
    );
    final quota = elements.where((e) => e.titre == 'Quota atteint');
    expect(quota, hasLength(1));
    expect(quota.single.sousTitre, 'Plafond atteint, ajouts verrouillés.');
    expect(
      elements.where((e) => e.titre.contains('Offrir')),
      isEmpty,
    );
  });
}
