import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/qr_presence.dart';
import 'package:esystem_church/screens/qr_presence_scan_screen.dart';
import 'package:esystem_church/services/invitation_presence_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

const _config = InvitationPresence(
  culteId: 'c1',
  sessionOuverte: true,
  invitationZone: true,
  rayonMetres: 150,
  baliseEntree: true,
  latitude: 5.3599,
  longitude: -4.0083,
  baliseUuid: '11111111-2222-3333-4444-555555555555',
  baliseMajeur: 1,
  baliseSeuilRssi: -75,
);

List<int> _annonceIBeacon() {
  final uuid = [
    0x11, 0x11, 0x11, 0x11, 0x22, 0x22, 0x33, 0x33,
    0x44, 0x44, 0x55, 0x55, 0x55, 0x55, 0x55, 0x55,
  ];
  return [0x02, 0x15, ...uuid, 0x00, 0x01, 0x00, 0x02, 0xC5];
}

void main() {
  test('distance locale, même point zéro, point proche dans rayon', () {
    expect(distanceMetres(5.3599, -4.0083, 5.3599, -4.0083), 0);
    final proche = distanceMetres(5.3604, -4.0083, 5.3599, -4.0083);
    expect(proche, greaterThan(40));
    expect(proche, lessThan(70));
    final loin = distanceMetres(5.37, -4.0083, 5.3599, -4.0083);
    expect(loin, greaterThan(1000));
  });

  test('GPS dans zone, hors zone, refus, non configuré', () async {
    final dans = InvitationPresenceService(
      positionUnique: () async => (latitude: 5.3604, longitude: -4.0083),
    );
    expect(
      (await dans.verifierZone(_config)).resultat,
      ResultatInvitation.dansZone,
    );
    final hors = InvitationPresenceService(
      positionUnique: () async => (latitude: 5.37, longitude: -4.0083),
    );
    expect(
      (await hors.verifierZone(_config)).resultat,
      ResultatInvitation.horsZone,
    );
    final refus = InvitationPresenceService(
      positionUnique: () async => null,
    );
    expect(
      (await refus.verifierZone(_config)).resultat,
      ResultatInvitation.refus,
    );
    expect(
      (await dans.verifierZone(
        const InvitationPresence(culteId: 'c1'),
      )).resultat,
      ResultatInvitation.nonConfigure,
    );
  });

  test('iBeacon lu, UUID et majeur comparés, mineur libre', () {
    final lue = lireIBeacon({0x004C: _annonceIBeacon()});
    expect(lue, isNotNull);
    expect(lue!.uuid, '11111111-2222-3333-4444-555555555555');
    expect(lue.majeur, 1);
    expect(lue.mineur, 2);
    expect(baliseCorrespond(lue, _config), isTrue);
    expect(
      baliseCorrespond(
        lue,
        const InvitationPresence(
          culteId: 'c1',
          baliseUuid: '11111111-2222-3333-4444-555555555555',
          baliseMajeur: 9,
        ),
      ),
      isFalse,
    );
    expect(lireIBeacon({0x004C: [0x02, 0x15, 0x00]}), isNull);
    expect(lireIBeacon({0x1234: _annonceIBeacon()}), isNull);
  });

  test('balise seuil RSSI, absente, non configurée', () async {
    final trouvee = InvitationPresenceService(
      rechercheBalise: (_) async => -60,
    );
    expect(
      (await trouvee.chercherBalise(_config)).resultat,
      ResultatInvitation.baliseTrouvee,
    );
    final faible = InvitationPresenceService(
      rechercheBalise: (_) async => -90,
    );
    expect(
      (await faible.chercherBalise(_config)).resultat,
      ResultatInvitation.baliseAbsente,
    );
    final absente = InvitationPresenceService(
      rechercheBalise: (_) async => null,
    );
    expect(
      (await absente.chercherBalise(_config)).resultat,
      ResultatInvitation.baliseAbsente,
    );
    expect(
      (await trouvee.chercherBalise(
        const InvitationPresence(culteId: 'c1'),
      )).resultat,
      ResultatInvitation.nonConfigure,
    );
  });

  test('invitation lue sans jeton QR, cache aller retour', () {
    final config = InvitationPresence.fromJson({
      'culte_id': 'c1',
      'session_ouverte': true,
      'invitation_zone': true,
      'rayon_metres': 200,
      'balise_entree': true,
      'latitude': 5.3599,
      'longitude': -4.0083,
      'balise_uuid': '11111111-2222-3333-4444-555555555555',
      'balise_majeur': 1,
      'balise_seuil_rssi': -70,
    });
    expect(config.gpsConfigure, isTrue);
    expect(config.baliseConfiguree, isTrue);
    expect(config.toJson().keys, isNot(contains('jeton')));
    expect(config.toJson().keys, isNot(contains('qr_contenu')));
    final relue = InvitationPresence.fromJson(config.toJson());
    expect(relue.rayonMetres, 200);
    expect(relue.baliseSeuilRssi, -70);
  });

  testWidgets('écran membre, toucher zone puis scan QR immédiat', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const eglise = Church(
      id: 'eglise-test',
      code: 'ESC-TEST',
      name: 'Église Exemple',
      status: 'active',
    );
    final etat = AppState.pourTests(
      api: FauxApiService(),
      user: const AppUser(
        id: 'u1',
        fullName: 'Membre Exemple',
        email: 'membre@test.local',
      ),
      church: eglise,
      role: 'membre',
      eglises: const [Membership(church: eglise, role: 'membre')],
    );
    var appelsPosition = 0;
    final service = InvitationPresenceService(
      positionUnique: () async {
        appelsPosition += 1;
        return null;
      },
      rechercheBalise: (_) async => -60,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: etat,
        child: MaterialApp(
          home: QrPresenceScanScreen(culteId: 'c1', invitation: service),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Rien avant toucher membre.
    expect(appelsPosition, 0);
    expect(find.text('Vérifier ma zone'), findsOneWidget);
    expect(find.text('Chercher la balise'), findsOneWidget);
    expect(find.text('Scanner le QR'), findsOneWidget);

    await tester.tap(find.text('Vérifier ma zone'));
    await tester.pumpAndSettle();
    expect(appelsPosition, 1);
    expect(
      find.text('Position refusée. Scannez le QR affiché, sans attente.'),
      findsOneWidget,
    );
    expect(find.text('Scanner le QR'), findsOneWidget);

    await tester.tap(find.text('Chercher la balise'));
    await tester.pumpAndSettle();
    expect(
      find.text('Balise entrée trouvée. Scannez le QR affiché.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
