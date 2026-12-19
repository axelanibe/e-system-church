import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiAnnexe extends FauxApiService {
  String? nomRecu;
  String? villeRecue;
  String? telephoneRecu;
  String? emailRecu;

  @override
  Future<Church> createSubChurch({
    required String name,
    required String city,
    String? phone,
    String? email,
  }) async {
    nomRecu = name;
    villeRecue = city;
    telephoneRecu = phone;
    emailRecu = email;
    return Church(
      id: 'annexe-creee',
      code: 'ESC-4321',
      codeFidele: 'ESC-F-AB12CD',
      name: name,
      city: city,
      phone: phone,
      email: email,
      status: 'active',
      parentChurchId: 'eglise-test',
    );
  }
}

class _SourceTest implements BureauSource {
  int chargements = 0;

  @override
  Future<BureauDonnees> charger(AppState etat) async {
    chargements++;
    return BureauDonnees(
      synchroniseLe: DateTime(2026, 12, 19, 10),
      compteurs: const {BureauModule.annexes: 1},
      lignes: const {
        BureauModule.annexes: [
          BureauLigne('Annexe Exemple', 'Abidjan', '42 membres'),
        ],
      },
      annexes: const [BureauLigne('Annexe Exemple', 'Abidjan', '42 membres')],
    );
  }

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

Widget _app(_ApiAnnexe api, _SourceTest source, String role) {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
  );
  final etat = AppState.pourTests(
    api: api,
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: role,
    eglises: const [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Inter'),
      home: BureauCoquille(
        source: source,
        heureFixe: DateTime(2026, 12, 19, 10),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final coffre = <String, String>{};

  setUp(() {
    coffre.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async {
          final args = Map<String, dynamic>.from(appel.arguments as Map);
          final cle = '${args['key']}';
          return switch (appel.method) {
            'read' => coffre[cle],
            'write' => coffre[cle] = '${args['value']}',
            'delete' => coffre.remove(cle),
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  Future<void> pomper(
    WidgetTester tester,
    _ApiAnnexe api,
    _SourceTest source,
    String role,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(api, source, role));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annexes').first);
    await tester.pumpAndSettle();
  }

  testWidgets('admin crée une annexe, codes affichés, liste rafraîchie', (
    tester,
  ) async {
    final api = _ApiAnnexe();
    final source = _SourceTest();
    await pomper(tester, api, source, 'admin_eglise');
    expect(find.text('Nouvelle annexe'), findsOneWidget);
    final chargementsAvant = source.chargements;
    await tester.tap(find.text('Nouvelle annexe'));
    await tester.pumpAndSettle();
    expect(find.text('Nom de l’annexe *'), findsOneWidget);
    expect(find.text('Ville *'), findsOneWidget);
    expect(find.text('Téléphone, facultatif'), findsOneWidget);
    expect(find.text('E-mail, facultatif'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nom de l’annexe *'),
      'Annexe de Bouaké',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Ville *'), 'Bouaké');
    await tester.enterText(
      find.widgetWithText(TextField, 'Téléphone, facultatif'),
      '0707070707',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'E-mail, facultatif'),
      'contact@annexe.ci',
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(coffre.keys, contains('bureau_brouillon_annexe_creation'));
    await tester.tap(find.text('Créer l’annexe'));
    await tester.pumpAndSettle();
    expect(api.nomRecu, 'Annexe de Bouaké');
    expect(api.villeRecue, 'Bouaké');
    expect(api.telephoneRecu, '0707070707');
    expect(api.emailRecu, 'contact@annexe.ci');
    expect(find.text('Code tutelle'), findsOneWidget);
    expect(find.text('ESC-4321'), findsOneWidget);
    expect(find.text('Code fidèle'), findsOneWidget);
    expect(find.text('ESC-F-AB12CD'), findsOneWidget);
    expect(source.chargements, greaterThan(chargementsAvant));
    expect(coffre.containsKey('bureau_brouillon_annexe_creation'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trésorier voit les annexes sans bouton création', (
    tester,
  ) async {
    await pomper(tester, _ApiAnnexe(), _SourceTest(), 'tresorier');
    expect(find.text('Annexe Exemple'), findsWidgets);
    expect(find.text('Nouvelle annexe'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
