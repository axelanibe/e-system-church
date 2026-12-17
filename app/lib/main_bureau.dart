import 'package:flutter/material.dart';

import 'bureau/bureau_lot4_ecrans.dart';
import 'bureau/bureau_app.dart';
import 'bureau/bureau_sortie.dart';

/// Point d'entrée du logiciel ordinateur natif.
/// Windows, macOS, Linux. Aucune notification push mobile ici.
/// Second écran, la fenêtre télévision démarre ici aussi.
/// Lancement : flutter run -t lib/main_bureau.dart
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final sortie = await demarrerFenetreSortie(
    args,
    (etat) => BureauSortieApp(etat: etat),
  );
  if (sortie) return;
  runApp(const BureauApp());
}
