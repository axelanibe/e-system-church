import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Comparateur golden avec tolérance raster.
///
/// Les goldens sont régénérés sur le poste local, la CI tourne sur un
/// runner GitHub. Le rendu Skia y diffère de quelques centaines de
/// pixels (ombres et antialiasing), 0,04 % à 0,14 % mesurés sur
/// PR 194, sans aucun écart de contenu. Tolérance 0,5 % maximum,
/// tout écart réel de maquette dépasse largement ce seuil.
class _ComparateurTolerance extends LocalFileComparator {
  _ComparateurTolerance(super.testFile);

  static const double _tolerancePourcent = 0.5;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    final ok = result.passed || result.diffPercent <= _tolerancePourcent;
    if (!ok) {
      await generateFailureOutput(result, golden, basedir);
    }
    result.dispose();
    return ok;
  }
}


/// Lot 3, polices réelles pour toutes les captures.
///
/// Sans chargement, le moteur de test rend le texte en blocs noirs
/// (police Ahem) et les icônes en carrés. Chaque fichier de capture
/// chargeait ses polices ou non, d'où des goldens illisibles.
/// Chargement central ici, familles du pubspec, alias Roboto et
/// Georgia vers Inter, MaterialIcons depuis le paquet Flutter.
Future<void> _chargerPolices() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const familles = <String, List<String>>{
    'Inter': [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ],
    'PlusJakartaSans': [
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
      'PlusJakartaSans-ExtraBold.ttf',
    ],
    'JetBrainsMono': [
      'JetBrainsMono-Regular.ttf',
      'JetBrainsMono-SemiBold.ttf',
      'JetBrainsMono-Bold.ttf',
    ],
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
  };
  for (final entree in familles.entries) {
    final chargeur = FontLoader(entree.key);
    for (final fichier in entree.value) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
  var charge = false;
  try {
    final icones = FontLoader('MaterialIcons');
    icones.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icones.load();
    charge = true;
  } catch (_) {
    charge = false;
  }
  if (!charge) {
    final racines = [
      Platform.environment['FLUTTER_ROOT'],
      '${Platform.environment['HOME']}/workspace/tools/flutter-3.47.9',
    ];
    for (final racine in racines) {
      if (racine == null) continue;
      final fichier = File(
        '$racine/bin/cache/artifacts/material_fonts/'
        'MaterialIcons-Regular.otf',
      );
      if (await fichier.exists()) {
        final secours = FontLoader('MaterialIcons');
        secours.addFont(fichier.readAsBytes().then(ByteData.sublistView));
        await secours.load();
        break;
      }
    }
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final actuel = goldenFileComparator;
  if (actuel is LocalFileComparator) {
    goldenFileComparator = _ComparateurTolerance(
      actuel.basedir.resolve('flutter_test_config.dart'),
    );
  }
  await _chargerPolices();
  // Cache tuiles carte accueil et carte complète.
  // flutter_map demande le dossier cache dès création fournisseur.
  // Sans simulation, accueil fidèle échoue MissingPluginException.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => '${Directory.systemTemp.path}/e-system-test-cache',
      );
  await testMain();
}
