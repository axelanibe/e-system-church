import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/quota_avertissement.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';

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

class _ApiQuota extends FauxApiService {
  @override
  Future<List<NotificationFidele>> getMesNotifications() async => const [
    NotificationFidele(
      id: 'n-quota',
      titre: 'Abonnement à mettre à jour',
      message:
          'Quota annexes atteint, 1 sur 1. '
          'Mettez votre abonnement à jour et passez au niveau supérieur '
          'pour ajouter des annexes ou des membres.',
      type: 'quota_abonnement',
    ),
  ];
}

void _taille390(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  test(
    'notification quota mère, bouton Abonnement, écran Abonnement',
    () async {
      final elements = await chargerNotifications(_EtatAdmin(_ApiQuota()));
      final quota = elements.where((e) => e.actionLibelle == 'Abonnement');
      expect(quota, hasLength(1));
      expect(quota.single.sousTitre, contains('1 sur 1'));
      expect(quota.single.sousTitre, contains('niveau supérieur'));
      expect(quota.single.ecran(), isA<AbonnementScreen>());
    },
  );

  testWidgets('capture 390 notification quota mère', (tester) async {
    _taille390(tester);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _EtatAdmin(_ApiQuota()),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          home: const ListeNotificationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Abonnement à mettre à jour'), findsOneWidget);
    expect(
      find.textContaining('Quota annexes atteint, 1 sur 1'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('notification_quota_abonnement')),
      findsOneWidget,
    );
    expect(find.text('Abonnement'), findsOneWidget);
    await expectLater(
      find.byType(ListeNotificationsScreen),
      matchesGoldenFile('goldens/quota_notification_mere_390.png'),
    );
  });

  testWidgets('capture 390 avertissement import quota', (tester) async {
    _taille390(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.topCenter,
              child: QuotaAvertissement(
              type: 'membres',
              quota: {
                'plein': true,
                'membres': 50,
                'membres_max': 50,
                'message':
                    'Quota membres atteint, 50 sur 50. '
                    'Mettez votre abonnement à jour et passez au niveau '
                    'supérieur pour ajouter des annexes ou des membres.',
                'action': 'abonnement',
                'action_libelle': 'Abonnement',
              },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('50 / 50'), findsOneWidget);
    expect(find.textContaining('niveau supérieur'), findsOneWidget);
    expect(
      find.byKey(const Key('quota_bouton_abonnement_membres')),
      findsOneWidget,
    );
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/quota_import_avertissement_390.png'),
    );
  });
}
