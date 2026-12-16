import 'package:flutter/material.dart';

import 'bureau/bureau_app.dart';

/// Point d'entrée du logiciel ordinateur natif.
/// Windows, macOS, Linux. Aucune notification push mobile ici.
/// Lancement : flutter run -t lib/main_bureau.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BureauApp());
}
