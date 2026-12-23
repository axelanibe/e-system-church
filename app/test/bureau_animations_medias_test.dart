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
      theme: BureauApp.theme,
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
    const avecNom = BureauReglagesProjection(
      moment: 'Témoignage',
      nomTemoignage: 'Marie Exemple',
      afficherNomTemoignage: true,
    );
    final reluNom = BureauReglagesProjection.fromJson(avecNom.toJson());
    expect(reluNom.nomTemoignage, 'Marie Exemple');
    expect(reluNom.afficherNomTemoignage, isTrue);
  });

  test('qualité Auto Max 8K, écrans bas gamme adaptés', () {
    const reglages = BureauReglagesProjection(
      qualite: BureauQualiteProjection.uhd8k,
    );
    expect(
      BureauReglagesProjection.fromJson(reglages.toJson()).qualite,
      BureauQualiteProjection.uhd8k,
    );
    expect(
      BureauReglagesProjection.fromJson({'qualite': 'native'}).qualite,
      BureauQualiteProjection.auto,
    );
    expect(BureauQualiteProjection.auto.largeurMax, 0);
    expect(BureauQualiteProjection.maximale.largeurMax, 0);
    expect(BureauQualiteProjection.uhd8k.largeurMax, 7680);
    const ecran8k = BureauEcranSortie(
      id: 'tv8k',
      nom: 'TV 8K',
      x: 0,
      y: 0,
      largeur: 3840,
      hauteur: 2160,
      echelle: 2,
    );
    expect(ecran8k.resolutionPhysique, (largeur: 7680, hauteur: 4320));
    expect(ecran8k.classeResolution, '8K');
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
    const ecran720 = BureauEcranSortie(
      id: 'tv720',
      nom: 'TV simple',
      x: 0,
      y: 0,
      largeur: 1280,
      hauteur: 720,
    );
    expect(ecran720.classeResolution, '720p');
    expect(
      BureauQualiteProjection.auto.largeurDecodePhoto(
        largeurEcranPhysique: 7680,
        largeurSource: 1920,
      ),
      1920,
    );
    expect(
      BureauQualiteProjection.auto.largeurDecodePhoto(
        largeurEcranPhysique: 1280,
        largeurSource: 7680,
      ),
      1280,
    );
    expect(
      BureauQualiteProjection.maximale.largeurDecodePhoto(
        largeurEcranPhysique: 1280,
        largeurSource: 7680,
      ),
      7680,
    );
    expect(
      BureauQualiteProjection.uhd4k.largeurDecodePhoto(
        largeurEcranPhysique: 7680,
        largeurSource: 7680,
      ),
      3840,
    );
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
          theme: BureauApp.theme,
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
      MaterialApp(
        theme: BureauApp.theme,
        home: const Scaffold(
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
    await _taille(tester, const Size(7680, 4320));
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: const Scaffold(
          body: BureauRenduDiapo(
            diapo: BureauDiapo(type: BureauDiapoType.annonce, titre: 'Louange'),
            reglages: BureauReglagesProjection(
              moment: 'Louange',
              fondAnime: false,
              qualite: BureauQualiteProjection.uhd8k,
            ),
            eglise: 'Temple Exemple',
          ),
        ),
      ),
    );
    await tester.pump();
    final titre8k = tester.widget<Text>(
      find.byKey(const ValueKey('sortie-moment-titre')),
    );
    expect(titre8k.style!.fontSize, greaterThan(300));
  });

  testWidgets('nom témoignage consentement, long, sortie TV', (tester) async {
    const nomLong =
        'Marie-Claire Exemple Nom Très Long Pour Vérifier La Taille Automatique';
    for (final taille in [const Size(1280, 720), const Size(1920, 1080)]) {
      await _taille(tester, taille);
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: const Scaffold(
            body: BureauRenduDiapo(
              diapo: BureauDiapo(
                type: BureauDiapoType.annonce,
                titre: 'Témoignage',
              ),
              reglages: BureauReglagesProjection(
                moment: 'Témoignage',
                fondAnime: false,
                nomTemoignage: nomLong,
              ),
              eglise: 'Temple Exemple',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('sortie-nom-temoignage')), findsNothing);
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: const Scaffold(
            body: BureauRenduDiapo(
              diapo: BureauDiapo(
                type: BureauDiapoType.annonce,
                titre: 'Témoignage',
              ),
              reglages: BureauReglagesProjection(
                moment: 'Témoignage',
                fondAnime: false,
                nomTemoignage: nomLong,
                afficherNomTemoignage: true,
              ),
              eglise: 'Temple Exemple',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('sortie-nom-temoignage')),
        findsOneWidget,
      );
      expect(find.text(nomLong), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(BureauRenduDiapo),
        matchesGoldenFile(
          'goldens/bureau_temoignage_nom_sortie_${taille.width.round()}.png',
        ),
      );
    }
  });

  testWidgets('navigation noms seuls, bas accessible', (tester) async {
    for (final taille in [const Size(1440, 900), const Size(1280, 800)]) {
      await _taille(tester, taille);
      await tester.pumpWidget(_app());
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Complété'), findsNothing);
      expect(find.text('Inventaire'), findsWidgets);
      expect(find.text('Inventaire 18'), findsNothing);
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
    await tester.pump(const Duration(milliseconds: 800));
    for (final onglet in ['Bible', 'Chants', 'Annonce', 'Récents']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Médias'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Glisser photos et vidéos ici'), findsOneWidget);
    expect(find.text('Importer'), findsOneWidget);
    expect(find.text('Local hors ligne, aucun envoi serveur.'), findsOneWidget);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_regie_medias_1440.png'),
    );

    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Temps du culte'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Animations'), findsOneWidget);
    for (final groupe in ['Début', 'Parole', 'Réponse', 'Clôture']) {
      expect(find.text(groupe), findsWidgets, reason: groupe);
    }
    expect(find.text('Bienvenue'), findsWidgets);
    expect(find.text('Louange'), findsWidgets);
    expect(find.text('Adoration'), findsWidgets);
    expect(find.text('Témoignage'), findsNothing);
    await tester.tap(find.text('Parole').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Lecture'), findsWidgets);
    expect(find.text('Prédication'), findsWidgets);
    await tester.tap(find.text('Témoignage').first);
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
    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Fond et texte'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.scrollUntilVisible(
      find.descendant(of: find.byType(Dialog), matching: find.text('Auto')),
      300,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('tiroir-plus-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.pump();
    for (final qualite in ['Auto', 'Max', '8K', '4K', '1440p', '1080p']) {
      expect(find.text(qualite), findsWidgets, reason: qualite);
    }
    await tester.scrollUntilVisible(
      find.textContaining('aucun faux natif'),
      200,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('tiroir-plus-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    expect(find.textContaining('aucun faux natif'), findsWidgets);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_regie_animations_1440.png'),
    );
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.textContaining('Temps du culte'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Réponse').first);
    await tester.pump(const Duration(milliseconds: 300));
    for (final moment in ['Prière', 'Offrande', 'Sainte Cène', 'Baptême']) {
      expect(find.text(moment), findsWidgets, reason: moment);
    }
    await tester.tap(find.text('Clôture').first);
    await tester.pump(const Duration(milliseconds: 300));
    for (final moment in ['Annonces', 'Bénédiction', 'Au revoir']) {
      expect(find.text(moment), findsWidgets, reason: moment);
    }
    expect(tester.takeException(), isNull);
  });
}
