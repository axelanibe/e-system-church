import 'dart:io';

import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Centrage sortie télévision, toutes résolutions et échelles.
/// Défaut photo Axel, versets et logo décalés à droite,
/// textes coupés, échelles DPI différentes entre écrans.

const _texteLong =
    'Au commencement, Dieu créa les cieux et la terre. '
    'La terre était informe et vide, il y avait des ténèbres '
    'à la surface de l abîme, et l esprit de Dieu se mouvait '
    'au dessus des eaux. Dieu dit, que la lumière soit, et la '
    'lumière fut. Dieu vit que la lumière était bonne, et Dieu '
    'sépara la lumière d avec les ténèbres.';

BureauEtatSortie _etat(BureauDiapo diapo) => BureauEtatSortie(
  diapo: diapo,
  reglages: const BureauReglagesProjection(horloge: false),
  eglise: 'Temple Exemple',
);

Future<void> _afficher(
  WidgetTester tester,
  Size logique,
  BureauDiapo diapo, {
  double dpr = 1,
  double echelleTexte = 1,
}) async {
  tester.view.physicalSize = Size(
    logique.width * dpr,
    logique.height * dpr,
  );
  tester.view.devicePixelRatio = dpr;
  tester.platformDispatcher.textScaleFactorTestValue = echelleTexte;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    BureauSortieApp(etat: ValueNotifier(_etat(diapo))),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _capture(WidgetTester tester, String nom) async {
  // Capture seulement si le golden existe déjà, convention lots.
  if (File('test/goldens/$nom').existsSync()) {
    await expectLater(
      find.byType(BureauRenduDiapo),
      matchesGoldenFile('goldens/$nom'),
    );
  }
}

void _centreEtBornes(WidgetTester tester, Finder cible, Size logique) {
  final rect = tester.getRect(cible);
  final marge = logique.width * 0.08;
  expect(
    rect.center.dx,
    closeTo(logique.width / 2, 1),
    reason: 'centre horizontal exact, aucun décalage droite',
  );
  expect(rect.left, greaterThanOrEqualTo(marge - 1));
  expect(rect.right, lessThanOrEqualTo(logique.width - marge + 1));
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(logique.height));
}

void main() {
  group('cadre physique DPI écrans différents', () {
    test('principal 125 pour cent, télévision 1366x768 à 100', () {
      // screen_retriever, x et taille divisés par échelle TV.
      const tv = BureauEcranSortie(
        id: 'tv',
        nom: 'Écran 2 · télévision',
        x: 1920,
        y: 0,
        largeur: 1366,
        hauteur: 768,
      );
      expect(tv.cadrePhysique.x, 1920);
      expect(tv.cadrePhysique.largeur, 1366);
      // Fille née sur principal 125 pour cent, window_manager
      // multiplie par 1,25. Cadre passé divisé par 1,25, le
      // produit natif redonne le cadre physique exact.
      final cadre = tv.cadreWindowManager(1.25);
      expect(cadre.x * 1.25, 1920);
      expect(cadre.largeur * 1.25, 1366);
      expect(cadre.hauteur * 1.25, 768);
      // Après arrivée sur la télévision, ratio 1, même cadre.
      final arrive = tv.cadreWindowManager(1);
      expect(arrive.x, 1920);
      expect(arrive.largeur, 1366);
    });

    test('principal 100 pour cent, télévision 1920 à 125', () {
      // screen_retriever, position 1920 divisée par 1,25.
      const tv = BureauEcranSortie(
        id: 'tv',
        nom: 'Écran 2 · télévision',
        x: 1536,
        y: 0,
        largeur: 1536,
        hauteur: 864,
        echelle: 1.25,
      );
      expect(tv.cadrePhysique.x, 1920);
      expect(tv.cadrePhysique.largeur, 1920);
      expect(tv.cadrePhysique.hauteur, 1080);
      final cadre = tv.cadreWindowManager(1);
      expect(cadre.x, 1920);
      expect(cadre.largeur, 1920);
      final arrive = tv.cadreWindowManager(1.25);
      expect(arrive.x * 1.25, 1920);
      expect(arrive.largeur * 1.25, 1920);
    });

    test('échelle absente ou zéro, repli un', () {
      const ecran = BureauEcranSortie(
        id: 'x',
        nom: 'Écran',
        x: 10,
        y: 20,
        largeur: 800,
        hauteur: 600,
        echelle: 0,
      );
      expect(ecran.echelleSure, 1);
      expect(ecran.cadreWindowManager(0).largeur, 800);
    });
  });

  group('verset centré, zone sûre symétrique', () {
    for (final logique in const [
      Size(1536, 864),
      Size(1920, 1080),
      Size(1366, 768),
    ]) {
      testWidgets(
        '${logique.width.round()}x${logique.height.round()}',
        (tester) async {
          await _afficher(
            tester,
            logique,
            const BureauDiapo(
              type: BureauDiapoType.verset,
              titre: 'Genèse 1:1',
              texte: _texteLong,
            ),
          );
          _centreEtBornes(
            tester,
            find.byKey(const ValueKey('sortie-texte-principal')),
            logique,
          );
          _centreEtBornes(
            tester,
            find.textContaining('Louis Segond 1910'),
            logique,
          );
          final zone = tester.getRect(
            find.byKey(const ValueKey('sortie-zone-sure')),
          );
          expect(zone.center.dx, closeTo(logique.width / 2, 1));
          await _capture(
            tester,
            'bureau_projection_centrage_'
            '${logique.width.round()}x${logique.height.round()}.png',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('échelle simulée 125 pour cent et texte système 130', (
      tester,
    ) async {
      const logique = Size(1536, 864);
      await _afficher(
        tester,
        logique,
        const BureauDiapo(
          type: BureauDiapoType.verset,
          titre: 'Genèse 1:1',
          texte: _texteLong,
        ),
        dpr: 1.25,
        echelleTexte: 1.3,
      );
      _centreEtBornes(
        tester,
        find.byKey(const ValueKey('sortie-texte-principal')),
        logique,
      );
      _centreEtBornes(
        tester,
        find.textContaining('Louis Segond 1910'),
        logique,
      );
      await _capture(
        tester,
        'bureau_projection_centrage_1536x864_echelle125.png',
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('logo pause et nom centrés', () {
    for (final logique in const [
      Size(1536, 864),
      Size(1920, 1080),
      Size(1366, 768),
    ]) {
      testWidgets(
        'pause ${logique.width.round()}x${logique.height.round()}',
        (tester) async {
          await _afficher(tester, logique, BureauDiapo.logo);
          // Pulsation à zéro, phase moitié du cycle.
          await tester.pump(const Duration(milliseconds: 1550));
          final logo = tester.getRect(find.byType(Image));
          expect(logo.center.dx, closeTo(logique.width / 2, 1));
          expect(logo.left, greaterThanOrEqualTo(0));
          expect(logo.right, lessThanOrEqualTo(logique.width));
          final nom = tester.getRect(
            find.byKey(const ValueKey('sortie-nom-eglise')),
          );
          expect(nom.center.dx, closeTo(logique.width / 2, 1));
          expect(nom.left, greaterThanOrEqualTo(logique.width * 0.06 - 1));
          expect(
            nom.right,
            lessThanOrEqualTo(logique.width * 0.94 + 1),
          );
          await _capture(
            tester,
            'bureau_projection_centrage_pause_'
            '${logique.width.round()}x${logique.height.round()}.png',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('pause échelle simulée 150 pour cent', (tester) async {
      const logique = Size(1280, 720);
      await _afficher(tester, logique, BureauDiapo.logo, dpr: 1.5);
      await tester.pump(const Duration(milliseconds: 1550));
      final logo = tester.getRect(find.byType(Image));
      expect(logo.center.dx, closeTo(logique.width / 2, 1));
      final nom = tester.getRect(
        find.byKey(const ValueKey('sortie-nom-eglise')),
      );
      expect(nom.center.dx, closeTo(logique.width / 2, 1));
      expect(tester.takeException(), isNull);
    });
  });
}
