import 'dart:typed_data';

import 'package:esystem_church/widgets/flux_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Logo 25 Mo avec compression (correction web27, point J) : une
/// photo de téléphone est redimensionnée à 512 px et encodée JPEG,
/// un logo transparent reste PNG, un fichier corrompu donne null.
void main() {
  Uint8List imageTest({int largeur = 1000, int hauteur = 800}) {
    final image = img.Image(width: largeur, height: hauteur);
    img.fill(image, color: img.ColorRgb8(45, 10, 94));
    return Uint8List.fromList(img.encodePng(image));
  }

  test('une grande photo devient un JPEG de 512 px maximum', () {
    final compresse = compresserLogo(imageTest());
    expect(compresse, isNotNull);
    final image = img.decodeImage(compresse!);
    expect(image, isNotNull);
    expect(image!.width, 512);
    expect(image.height, 410);
    // JPEG : commence par FFD8.
    expect(compresse[0], 0xFF);
    expect(compresse[1], 0xD8);
    expect(compresse.length, lessThan(100 * 1024));
  });

  test('un logo transparent reste PNG', () {
    // numChannels 4 : le canal alpha existe, sinon la transparence
    // est ignorée dès la création de l'image.
    final image = img.Image(width: 200, height: 200, numChannels: 4);
    img.fill(image, color: img.ColorRgb8(45, 10, 94));
    // Un coin transparent : le logo a vraiment de la transparence.
    img.fillRect(image,
        x1: 0, y1: 0, x2: 99, y2: 99, color: img.ColorRgba8(45, 10, 94, 0));
    final png = Uint8List.fromList(img.encodePng(image));
    final compresse = compresserLogo(png);
    expect(compresse, isNotNull);
    // PNG : commence par 89504E47.
    expect(compresse![0], 0x89);
    expect(compresse[1], 0x50);
    expect(compresse[2], 0x4E);
    expect(compresse[3], 0x47);
  });

  test('une petite image garde sa taille, un fichier corrompu donne null',
      () {
    final compresse = compresserLogo(imageTest(largeur: 100, hauteur: 80));
    expect(compresse, isNotNull);
    expect(img.decodeImage(compresse!)!.width, 100);
    expect(compresserLogo(Uint8List.fromList([1, 2, 3, 4])), isNull);
    expect(compresserLogo(Uint8List(0)), isNull);
  });

  test('la limite du logo est 25 Mo', () {
    expect(tailleMaxLogo, 25 * 1024 * 1024);
    expect(largeurMaxLogo, 512);
  });
}
