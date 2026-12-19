import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Impression directe d'un PDF déjà produit, dialogue système.
/// Windows, macOS, Linux, Android, iOS et web via le paquet
/// printing. L'enregistrement du PDF reste le repli partout.
/// Aucune écriture en base, aucun envoi réseau.
typedef MoteurImpressionPdf =
    Future<bool> Function(String nom, Uint8List octets);

/// Moteur remplaçable en test seulement.
MoteurImpressionPdf? moteurImpressionPourTest;

/// Ouvre le dialogue imprimante du système avec ces octets PDF.
/// Retourne vrai quand le système confirme l'impression.
/// Retourne faux quand l'utilisateur annule le dialogue.
Future<bool> imprimerPdfDirect({
  required String nom,
  required Uint8List octets,
}) async {
  if (!_estPdf(octets)) {
    throw const FormatException('PDF illisible, impression impossible.');
  }
  final nomPropre = _nomDocument(nom);
  final moteur = moteurImpressionPourTest ?? _moteurSysteme;
  return moteur(nomPropre, octets);
}

Future<bool> _moteurSysteme(String nom, Uint8List octets) {
  // Format par défaut du paquet, A4. Mise en page fixe, les
  // octets sont déjà le document final, rien à recalculer.
  return Printing.layoutPdf(
    name: nom,
    dynamicLayout: false,
    onLayout: (_) async => octets,
  );
}

bool _estPdf(Uint8List octets) =>
    octets.length > 4 &&
    octets[0] == 0x25 && // %
    octets[1] == 0x50 && // P
    octets[2] == 0x44 && // D
    octets[3] == 0x46; // F

String _nomDocument(String nom) {
  var propre = nom.trim();
  if (propre.toLowerCase().endsWith('.pdf')) {
    propre = propre.substring(0, propre.length - 4).trim();
  }
  return propre.isEmpty ? 'Document' : propre;
}
