import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/bouton_flottant_maquette.dart';
import 'package:esystem_church/maquette/membres_maquette.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot Membres A à Z, maquette. Entête par onglet, aucun
/// flottant listes, filtre unique, Qui gère, captures 390.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;

  @override
  bool get canManageMembers => true;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
    phone: '07 07 07 07 07',
    email: 'contact@temple.ci',
  );
}

Future<void> _polices() async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => null,
      );
  final chargeur = FontLoader('Inter');
  for (final fichier in [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
  ]) {
    final octets = await File('assets/fonts/$fichier').readAsBytes();
    chargeur.addFont(Future.value(ByteData.sublistView(octets)));
  }
  await chargeur.load();
  final fichierIcones = File(
    '${Platform.environment['HOME']}/workspace/tools/flutter-3.47.9/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (await fichierIcones.exists()) {
    final icones = FontLoader('MaterialIcons');
    icones.addFont(fichierIcones.readAsBytes().then(ByteData.sublistView));
    await icones.load();
  }
}

Future<void> _ouvrir(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const Scaffold(body: MembresScreen()),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 600));
  expect(tester.takeException(), isNull);
}

Future<void> _capture(WidgetTester tester, String nom) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/membres_${nom}_390.png'),
  );
}

void main() {
  setUpAll(_polices);

  test('filtre maquette branché statuts réels', () {
    Member membre(String status, {String? department, String? birth}) {
      return Member(
        id: 'm-$status',
        fullName: 'Awa Koné',
        matricule: 'ESC-F-0001',
        status: status,
        department: department,
        birthDate: birth,
      );
    }

    expect(correspondFiltreMaquette(membre('actif'), 'actif'), isTrue);
    expect(
      correspondFiltreMaquette(membre('nouveau_converti'), 'parcours'),
      isTrue,
    );
    expect(correspondFiltreMaquette(membre('inactif'), 'visiter'), isTrue);
    expect(
      correspondFiltreMaquette(
        membre('actif', department: 'Conseil de l’église'),
        'conseil',
      ),
      isTrue,
    );
    expect(
      correspondFiltreMaquette(
        membre('actif', birth: '1990-12-05'),
        'anniversaire',
        maintenant: DateTime(2026, 12, 15),
      ),
      isTrue,
    );
  });

  testWidgets('Membres, cinq onglets, entête selon onglet, captures 390', (
    tester,
  ) async {
    await _ouvrir(tester);
    expect(find.byType(BoutonFlottantMaquette), findsNothing);
    expect(find.byTooltip('Nouveau membre'), findsOneWidget);
    expect(find.byTooltip('Invitation membre'), findsOneWidget);
    expect(find.text('Filtrer'), findsOneWidget);
    await _capture(tester, 'tous');

    await tester.tap(find.text('Départements'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byTooltip('Nouveau département'), findsOneWidget);
    expect(find.byTooltip('Nouveau membre'), findsNothing);
    expect(find.byType(BoutonFlottantMaquette), findsNothing);
    await _capture(tester, 'departements');

    await tester.tap(find.text('Familles'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byTooltip('Nouvelle famille'), findsOneWidget);
    await _capture(tester, 'familles');

    await tester.tap(find.text('Cellules'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byTooltip('Nouvelle cellule'), findsOneWidget);
    await _capture(tester, 'cellules');

    await tester.tap(find.text('Impression'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Cartes et impression'), findsOneWidget);
    expect(find.byTooltip('Imprimer'), findsOneWidget);
    expect(find.byTooltip('Options, Membres, impression'), findsOneWidget);
    expect(find.byTooltip('Enregistrer'), findsNothing);
    await _capture(tester, 'impression');

    await tester.tap(find.byTooltip('Options, Membres, impression'));
    await tester.pumpAndSettle();
    expect(find.text('Tout cocher'), findsOneWidget);
    expect(find.text('Tout décocher'), findsOneWidget);
    await tester.tap(find.text('Tout cocher'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Imprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Liste des membres'), findsOneWidget);
    expect(find.text('Cartes de membres'), findsOneWidget);
    expect(find.text('Cotisations'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tous').first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Awa Koné').first);
    await tester.pumpAndSettle();
    expect(find.text('Fiche membre'), findsOneWidget);
    await _capture(tester, 'fiche');
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Nouveau membre'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau membre'), findsWidgets);
    await _capture(tester, 'nouveau');
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Départements'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Conseil de l’église'));
    await tester.pumpAndSettle();
    expect(find.text('Qui gère'), findsOneWidget);
    await _capture(tester, 'departement_detail');
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Familles'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Famille Koné'));
    await tester.pumpAndSettle();
    expect(find.text('Qui gère'), findsOneWidget);
    await _capture(tester, 'famille_detail');
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cellules'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Cellule Cocody'));
    await tester.pumpAndSettle();
    expect(find.text('Qui gère'), findsOneWidget);
    await _capture(tester, 'cellule_detail');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Qui gère, absent, nommer, remplacer, révoquer', (tester) async {
    var nomme = 0;
    var remplace = 0;
    var revoque = 0;
    Widget ecran(String? responsable) {
      return MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          backgroundColor: PaletteEsc.surface,
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              QuiGereMaquette(
                entiteNom: 'Intercession',
                responsableNom: responsable,
                roleLibelle: 'Responsable',
                peutGerer: true,
                onNommer: () => nomme++,
                onRemplacer: () => remplace++,
                onRevoquer: () => revoque++,
              ),
            ],
          ),
        ),
      );
    }

    await tester.pumpWidget(ecran(null));
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.text('Accès limité'), findsOneWidget);
    expect(find.text('Responsable absent'), findsOneWidget);
    await tester.ensureVisible(find.text('Nommer un responsable'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.ancestor(
        of: find.text('Nommer un responsable'),
        matching: find.byType(InkWell),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(nomme, 1);

    await tester.pumpWidget(ecran('Awa Koné'));
    await tester.tap(find.text('Awa Koné'));
    await tester.pumpAndSettle();
    expect(find.text('Remplacer'), findsOneWidget);
    expect(find.text('Révoquer'), findsOneWidget);
    await tester.tap(find.text('Révoquer'));
    await tester.pumpAndSettle();
    expect(revoque, 1);
    expect(remplace, 0);
  });
}
