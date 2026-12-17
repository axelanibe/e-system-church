import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/activites_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/notifications_push_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

class _Api extends FauxApiService {
  @override
  Future<int> getAnnoncesNonLues() async => 0;

  @override
  Future<List<NotificationFidele>> getMesNotifications() async => const [
    NotificationFidele(
      id: 'n-activite',
      titre: 'Nouvelle activité',
      message: 'Veillée EXEMPLE.',
      type: 'activite_publiee',
      referenceId: 'activite-1',
    ),
  ];

  @override
  Future<Activite> getMonActivite(String id) async => const Activite(
    id: 'activite-1',
    titre: 'Veillée EXEMPLE',
    dateHeure: '2027-02-01T19:00:00.000Z',
    lieu: 'Temple EXEMPLE',
    statut: 'publié',
  );
}

void main() {
  test('push activité, type et identifiant lus', () {
    final message = PushMessageRecue.depuisDonnees({
      'type': 'activite_publiee',
      'activite_id': 'activite-1',
      'reference_id': 'activite-1',
    }, titre: 'Nouvelle activité', corps: 'Veillée EXEMPLE.');
    expect(message.type, 'activite_publiee');
    expect(message.activiteId, 'activite-1');
    expect(message.conversationId, isNull);
  });

  test('notification cloche, référence activité lue', () {
    final notification = NotificationFidele.fromJson({
      'id': 'n1',
      'titre': 'Nouvelle activité',
      'message': 'Veillée EXEMPLE.',
      'type': 'activite_modifiee',
      'reference_id': 'activite-1',
    });
    expect(notification.type, 'activite_modifiee');
    expect(notification.referenceId, 'activite-1');
    expect(notification.lue, isFalse);
  });

  test('cloche activité, badge un et toucher vers activité', () async {
    final elements = await chargerNotifications(_Etat(_Api()));
    expect(elements, hasLength(1));
    expect(compteurNotifications(elements), 1);
    expect(elements.single.icone, 'calendar-days');
    expect(elements.single.ecran(), isA<ActiviteNotificationScreen>());
  });

  testWidgets('toucher notification, détail activité réel', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _Etat(_Api()),
        child: const MaterialApp(
          home: ActiviteNotificationScreen(activiteId: 'activite-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Veillée EXEMPLE'), findsWidgets);
    expect(find.textContaining('Temple EXEMPLE'), findsWidgets);
  });
}
