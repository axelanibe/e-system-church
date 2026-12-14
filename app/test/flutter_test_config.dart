import 'dart:async';
import 'dart:typed_data';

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

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final actuel = goldenFileComparator;
  if (actuel is LocalFileComparator) {
    goldenFileComparator = _ComparateurTolerance(
      actuel.basedir.resolve('flutter_test_config.dart'),
    );
  }
  await testMain();
}
