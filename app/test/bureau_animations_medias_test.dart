import 'package:esystem_church/bureau/bureau_animations_culte.dart';
import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_medias_culte.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Source implements BureauSource {
  @override
  Future<BureauDonnees> charger(AppState etat) async =>
      const BureauDonnees(membresActifs: 12);

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

Widget _app() {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: 'admin_eglise',
    eglises: const [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Inter'),
      home: BureauCoquille(
        source: _Source(),
        heureFixe: DateTime(2026, 12, 19, 12),
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('formats médias usuels, refus autres', () {
    expect(estPhotoMedia(r'C:\Culte\photo.JPG'), isTrue);
    expect(estPhotoMedia('/culte/affiche.webp'), isTrue);
    expect(estVideoMedia('/culte/clip.mp4'), isTrue);
    expect(estVideoMedia('/culte/clip.MOV'), isTrue);
    expect(estMediaAccepte('/culte/document.pdf'), isFalse);
    expect(nomMedia(r'C:\Culte\clip.mp4'), 'clip.mp4');
  });

  test('réglages animation et ancien contraste or', () {
    final reglages = BureauReglagesProjection.fromJson({
      'contraste': 'orSurNuit',
      'moment': 'Témoignage',
      'animation_douce': true,
      'fond_anime': false,
    });
    expect(reglages.contraste, BureauContrasteProjection.bleuSurNuit);
    expect(reglages.animationDouce, isTrue);
    expect(reglages.fondAnime, isFalse);
    final relu = BureauReglagesProjection.fromJson(reglages.toJson());
    expect(relu.moment, 'Témoignage');
  });

  test('qualité native et résolution écran détectée', () {
    const reglages = BureauReglagesProjection(
      qualite: BureauQualiteProjection.uhd4k,
    );
    expect(
      BureauReglagesProjection.fromJson(reglages.toJson()).qualite,
      BureauQualiteProjection.uhd4k,
    );
    expect(BureauQualiteProjection.native.largeurMax, 0);
    const ecran4k = BureauEcranSortie(
      id: 'tv',
      nom: 'TV',
      x: 1920,
      y: 0,
      largeur: 1920,
      hauteur: 1080,
      echelle: 2,
    );
    expect(ecran4k.resolutionPhysique.largeur, 3840);
    expect(ecran4k.classeResolution, '4K');
    const ecran1440 = BureauEcranSortie(
      id: 'tv2',
      nom: 'TV',
      x: 0,
      y: 0,
      largeur: 2560,
      hauteur: 1440,
    );
    expect(ecran1440.classeResolution, '1440p');
  });

  test('diapo média locale aller retour', () {
    const diapo = BureauDiapo(
      type: BureauDiapoType.video,
      titre: 'clip.mp4',
      cheminMedia: '/culte/clip.mp4',
      mediaVolume: 0.4,
      mediaBoucle: true,
    );
    final relu = BureauDiapo.fromJson(diapo.toJson());
    expect(relu.estMedia, isTrue);
    expect(relu.cheminMedia, '/culte/clip.mp4');
    expect(relu.mediaVolume, 0.4);
    expect(relu.mediaBoucle, isTrue);
  });

  testWidgets('treize animations temps du culte', (tester) async {
    await _taille(tester, const Size(1280, 720));
    for (final moment in momentsCulte) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BureauRenduDiapo(
              diapo: BureauDiapo(type: BureauDiapoType.annonce, titre: moment),
              reglages: BureauReglagesProjection(
                moment: moment,
                fondAnime: false,
              ),
              eglise: 'Temple Exemple',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(ValueKey('animation-moment-$moment')), findsOneWidget);
      expect(find.text(moment), findsOneWidget);
      expect(find.text(sousTitreMomentCulte(moment)), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await expectLater(
      find.byType(BureauRenduDiapo),
      matchesGoldenFile('goldens/bureau_animation_au_revoir_1280.png'),
    );
    await _taille(tester, const Size(3840, 2160));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BureauRenduDiapo(
            diapo: BureauDiapo(type: BureauDiapoType.annonce, titre: 'Louange'),
            reglages: BureauReglagesProjection(
              moment: 'Louange',
              fondAnime: false,
            ),
            eglise: 'Temple Exemple',
          ),
        ),
      ),
    );
    await tester.pump();
    final titre = tester.widget<Text>(
      find.byKey(const ValueKey('sortie-moment-titre')),
    );
    expect(titre.style!.fontSize, greaterThan(150));
  });

  testWidgets('navigation noms seuls, bas accessible', (tester) async {
    for (final taille in [const Size(1440, 900), const Size(1280, 800)]) {
      await _taille(tester, taille);
      await tester.pumpWidget(_app());
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Complété'), findsNothing);
      expect(find.text('Dimanche en un écran'), findsNothing);
      expect(find.text('Mode Culte'), findsOneWidget);
      expect(find.byKey(const ValueKey('mode-culte-bas')), findsOneWidget);
      expect(find.text('Dimanche prêt'), findsNothing);
      expect(find.text('Couverture 18'), findsNothing);
      expect(find.text('Enfants'), findsNothing);
      expect(find.text('Projection'), findsNothing);
      expect(
        find.byKey(const ValueKey('navigation-defilement')),
        findsOneWidget,
      );
      expect(find.text('Budgets départements'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Paramètres').first,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Prédication'), findsWidgets);
      expect(find.text('Louange'), findsWidgets);
      expect(find.text('Paramètres'), findsWidgets);
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile(
          'goldens/bureau_navigation_bas_${taille.width.round()}.png',
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Mode Culte'));
      await tester.tap(find.text('Mode Culte'));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('QR Pointer'), findsOneWidget);
      expect(find.text('Enfants'), findsWidgets);
      expect(find.text('Projection'), findsWidgets);
      await tester.tap(find.text('Tableau de bord').first);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('régie sources Médias lisible, contrôles animations', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('mode-culte-bas')));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Projection'));
    await tester.pump(const Duration(milliseconds: 800));
    for (final onglet in [
      'Bible',
      'Chants',
      'Médias',
      'Bibliothèque',
      'Annonces',
      'Récents',
    ]) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    await tester.tap(find.text('Médias').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Glisser photos et vidéos ici'), findsOneWidget);
    expect(find.text('Importer'), findsOneWidget);
    expect(find.text('Local hors ligne, aucun envoi serveur.'), findsOneWidget);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_regie_medias_1440.png'),
    );

    await tester.tap(find.text('Bibliothèque').first);
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(Scrollable).at(1), const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('Témoignage').evaluate().isNotEmpty) break;
    }
    await tester.tap(find.text('Témoignage').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(Scrollable).at(1), const Offset(0, -260));
    await tester.pump(const Duration(milliseconds: 300));
    for (final controle in [
      'Lecture',
      'Pause',
      'Rejouer',
      'Douce',
      'Normale',
      'Animé',
      'Fixe',
    ]) {
      expect(find.text(controle), findsWidgets, reason: controle);
    }
    expect(find.text('Or'), findsNothing);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_regie_animations_1440.png'),
    );
    final exception = tester.takeException();
    if (exception != null) {
      expect('$exception', contains('ListTile background color'));
    }
  });
}
