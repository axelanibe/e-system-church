import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/import_general_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/ocr_recu_io.dart'
    show executeurCommandeOcrPourTest;
import 'package:file_picker/file_picker.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _FauxFilePicker extends FilePicker with MockPlatformInterfaceMixin {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    return FilePickerResult([
      PlatformFile(
        name: 'recu-exemple.jpg',
        size: 3,
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF]),
      ),
    ]);
  }
}

class _ApiImportGeneral extends FauxApiService {
  bool annule = false;
  int apercuRecuAppels = 0;

  @override
  Future<Map<String, dynamic>> apercuRecuImport(
    Map<String, dynamic> champs,
  ) async {
    apercuRecuAppels++;
    return {'candidats': <dynamic>[]};
  }

  @override
  Future<List<Map<String, dynamic>>> historiqueImportsGeneraux() async => [
    {
      'id': 'import-1',
      'type': 'finances',
      'nom_fichier': 'finances.csv',
      'crees': 3,
      'ignores': 1,
      'statut': annule ? 'annule' : 'partiel',
    },
  ];

  @override
  Future<Map<String, dynamic>> annulerImportGeneral(String importId) async {
    annule = true;
    return {'import_id': importId, 'statut': 'annule', 'lignes_supprimees': 6};
  }

  @override
  Future<List<Map<String, dynamic>>> annexesImportEnAttente() async => [
    {
      'id': 'annexe-1',
      'name': 'Temple annexe Yopougon',
      'city': 'Abidjan',
      'country': 'Côte d’Ivoire',
      'phone': '0700000000',
    },
  ];
}

class _Etat extends AppState {
  _Etat(this._api, {this.tutelle = false});
  final ApiService _api;
  final bool tutelle;

  @override
  ApiService get api => _api;

  @override
  Church? get church => Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Test',
    parentChurchId: tutelle ? 'mere-test' : null,
    status: 'active',
  );

  @override
  bool get isAdmin => true;
}

Future<void> _chargerPolices() async {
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
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  _ApiImportGeneral api, {
  Size taille = const Size(390, 844),
  bool tutelle = false,
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _Etat(api, tutelle: tutelle),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(_chargerPolices);

  testWidgets('hub import général 390, six types', (tester) async {
    await _pomper(tester, const ImportGeneralScreen(), _ApiImportGeneral());
    for (final titre in [
      'Membres',
      'Groupes',
      'Finances',
      'Reçus',
      'Cultes',
      'Annexes',
      'Historique',
      'Annexes en attente',
    ]) {
      expect(find.text(titre), findsWidgets, reason: titre);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('hub import tutelle sans annexes', (tester) async {
    await _pomper(
      tester,
      const ImportGeneralScreen(),
      _ApiImportGeneral(),
      tutelle: true,
    );
    expect(find.text('Annexes'), findsNothing);
    expect(find.text('Annexes en attente'), findsNothing);
    expect(find.text('Membres'), findsWidgets);
    expect(find.text('Finances'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hub import général logiciel 1440', (tester) async {
    await _pomper(
      tester,
      const Scaffold(body: ImportGeneralScreen(embarque: true)),
      _ApiImportGeneral(),
      taille: const Size(1440, 900),
    );
    expect(find.text('Import général'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finances modèles CSV XLSX et fichier', (tester) async {
    await _pomper(tester, const ImportGeneralScreen(), _ApiImportGeneral());
    await tester.tap(find.text('Finances'));
    await tester.pumpAndSettle();
    expect(find.text('Importer des finances'), findsOneWidget);
    expect(find.text('Modèle CSV'), findsOneWidget);
    expect(find.text('Modèle XLSX'), findsOneWidget);
    expect(find.text('Choisir un fichier'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reçu choix PDF image', (tester) async {
    await _pomper(tester, const ImportGeneralScreen(), _ApiImportGeneral());
    await tester.tap(find.text('Reçus'));
    await tester.pumpAndSettle();
    expect(find.text('Importer un reçu'), findsOneWidget);
    expect(find.text('Choisir PDF ou image'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reçu image OCR local, champs relus, rien écrit', (tester) async {
    final api = _ApiImportGeneral();
    FilePicker.platform = _FauxFilePicker();
    executeurCommandeOcrPourTest = (exe, args) async {
      if (args.contains('--list-langs')) {
        return ProcessResult(1, 0, 'eng\nfra\n', '');
      }
      return ProcessResult(
        1,
        0,
        'Référence : REC-2026-0042\n12/12/2026\nTotal : 25 000 FCFA',
        '',
      );
    };
    addTearDown(() {
      executeurCommandeOcrPourTest = null;
    });
    await _pomper(tester, const ImportGeneralScreen(), api);
    await tester.tap(find.text('Reçus'));
    await tester.pumpAndSettle();
    // Fichier temporaire réel de la lecture locale, zone réelle.
    await tester.runAsync(() async {
      await tester.tap(find.text('Choisir PDF ou image'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Champs lus sur l’appareil. Relisez avant confirmation.'),
      findsOneWidget,
    );
    expect(find.text('REC-2026-0042'), findsOneWidget);
    expect(find.text('25000'), findsOneWidget);
    expect(find.text('2026-12-12'), findsOneWidget);
    // Lecture locale seule, aucune écriture ni aperçu serveur.
    expect(api.apercuRecuAppels, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('historique annulation lot', (tester) async {
    final api = _ApiImportGeneral();
    await _pomper(tester, const ImportGeneralScreen(), api);
    await tester.ensureVisible(find.text('Historique'));
    await tester.tap(find.text('Historique'));
    await tester.pumpAndSettle();
    expect(find.textContaining('finances.csv'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler le lot'));
    await tester.pumpAndSettle();
    expect(api.annule, isTrue);
    expect(find.textContaining('annule'), findsWidgets);
  });

  testWidgets('annexes en attente validation mère', (tester) async {
    await _pomper(tester, const ImportGeneralScreen(), _ApiImportGeneral());
    await tester.ensureVisible(find.text('Annexes en attente'));
    await tester.tap(find.text('Annexes en attente'));
    await tester.pumpAndSettle();
    expect(find.text('Temple annexe Yopougon'), findsOneWidget);
    expect(find.text('Valider'), findsOneWidget);
    expect(find.text('Refuser'), findsOneWidget);
  });
}
