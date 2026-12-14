import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/maquette/maquette.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot 1 maquette exacte. Composants neufs testés à 390 px.
/// En-tête fixe, recherche basse, pilule verre, Menu titre seul,
/// activités horizontales, coquille mère branchée.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get isAdmin => true;
}

void _telephone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _cadre(Widget enfant) {
  return MaterialApp(
    home: Scaffold(backgroundColor: MaquetteTokens.surface, body: enfant),
  );
}

void main() {
  test('jetons maquette, badge plafond, initiales deux lettres', () {
    expect(MaquetteTokens.blanc, const Color(0xFFFFFFFF));
    expect(MaquetteTokens.bleu, const Color(0xFF1877F2));
    expect(MaquetteTokens.encre, const Color(0xFF050505));
    expect(MaquetteTokens.gris, const Color(0xFF65676B));
    expect(MaquetteTokens.surface, const Color(0xFFF0F2F5));
    expect(MaquetteTokens.ligne, const Color(0xFFE4E6EB));
    expect(MaquetteTokens.rayon, 16);
    expect(MaquetteTokens.touche, 44);
    expect(MaquetteTokens.iconeEntete, 22);
    expect(maquetteBadge(3), '3');
    expect(maquetteBadge(99), '99');
    expect(maquetteBadge(286), '99+');
    expect(maquetteInitiales('Axel Maurice Anibe'), 'AM');
    expect(maquetteInitiales('Église'), 'E');
  });

  testWidgets('en-tête 390, nom entier une ligne, recherche basse', (
    tester,
  ) async {
    _telephone(tester);
    var recherches = 0;
    await tester.pumpWidget(
      _cadre(
        Column(
          children: [
            MaquetteEntete(
              nom: 'Ministère Exemple International de la Parole',
              sousTitre: 'Cocody · ESC-7K2P',
              actions: [
                MaquetteActionEntete(
                  icone: 'scan-line',
                  libelle: 'Scanner',
                  onTap: () {},
                ),
                MaquetteActionEntete(
                  icone: 'message-circle',
                  libelle: 'Messagerie',
                  badge: 150,
                  onTap: () {},
                ),
                MaquetteActionEntete(
                  icone: 'bell',
                  libelle: 'Notifications',
                  badge: 3,
                  onTap: () {},
                ),
              ],
              onRecherche: () => recherches++,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Ministère Exemple International de la Parole'),
      findsOneWidget,
    );
    expect(find.byType(MaquetteBoutonEntete), findsNWidgets(3));
    for (final bouton in find.byType(MaquetteBoutonEntete).evaluate()) {
      expect(tester.getSize(find.byWidget(bouton.widget)), const Size(44, 44));
    }
    final iconesEntete = tester
        .widgetList<IconeLucide>(find.byType(IconeLucide))
        .where((icone) => icone.nom != 'search');
    expect(iconesEntete.every((icone) => icone.taille == 22), isTrue);
    expect(find.text('99+'), findsOneWidget);

    final nomY = tester.getTopLeft(find.byType(MaquetteNomUneLigne)).dy;
    final rechercheY = tester.getTopLeft(find.byType(MaquetteRecherche)).dy;
    expect(rechercheY, greaterThan(nomY));

    await tester.tap(find.byType(MaquetteRecherche));
    expect(recherches, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pilule verre 390, actif bleu, avatar deux lettres, badge 99+', (
    tester,
  ) async {
    _telephone(tester);
    var index = 0;
    await tester.pumpWidget(
      _cadre(
        Align(
          alignment: Alignment.bottomCenter,
          child: MaquettePilule(
            onglets: const [
              MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
              MaquetteOnglet(icone: 'users', libelle: 'Membres'),
              MaquetteOnglet(icone: 'calendar', libelle: 'Cultes', badge: 286),
              MaquetteOnglet(icone: 'wallet', libelle: 'Finances'),
              MaquetteOnglet(icone: 'book-open', libelle: 'Bible'),
            ],
            indexActif: 0,
            onTap: (valeur) => index = valeur,
            avatarNom: 'Axel Maurice',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('AM'), findsOneWidget);
    final iconeAccueil = tester
        .widgetList<IconeLucide>(find.byType(IconeLucide))
        .firstWhere((icone) => icone.nom == 'home');
    expect(iconeAccueil.couleur, MaquetteTokens.bleu);

    await tester.tap(find.text('AM'));
    expect(index, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Menu titre seul et retour par le mot Retour', (tester) async {
    _telephone(tester);
    var retours = 0;
    await tester.pumpWidget(
      _cadre(
        Column(
          children: [
            MaquetteBarreRetour(
              titre: 'Mon église mère',
              onRetour: () => retours++,
            ),
            MaquetteGroupeMenu(
              icone: 'scale',
              titre: 'Gouvernance',
              lignes: [
                MaquetteLigneMenu(
                  icone: 'users-round',
                  titre: 'Conseil',
                  onTap: () {},
                ),
                MaquetteLigneMenu(
                  icone: 'church',
                  titre: 'Mon église mère',
                  etiquette: 'Lecture seule',
                  onTap: () {},
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Conseil'), findsOneWidget);
    expect(find.text('Lecture seule'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);

    await tester.tap(find.text('Retour'));
    expect(retours, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('activités horizontales 390, carte 82 pour cent, ouverture', (
    tester,
  ) async {
    _telephone(tester);
    var ouvertures = 0;
    await tester.pumpWidget(
      _cadre(
        ListView(
          children: [
            MaquetteActivitesHorizontales(
              activites: [
                MaquetteActiviteCarte(
                  titre: 'Veillée de prière',
                  ligneDate: 'Vendredi 19 h 00',
                  ligneLieu: 'Temple principal',
                  onTap: () => ouvertures++,
                ),
                MaquetteActiviteCarte(
                  titre: 'Formation des serviteurs',
                  ligneDate: 'Samedi 10 h 00',
                  ligneLieu: 'Salle annexe',
                  onTap: () => ouvertures++,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Veillée de prière'), findsOneWidget);
    final carte = find.ancestor(
      of: find.text('Veillée de prière'),
      matching: find.byType(Material),
    );
    final largeur = tester.getSize(carte.first).width;
    expect(largeur, closeTo((390 - 32) * 0.82, 2));

    await tester.tap(find.text('Veillée de prière'));
    expect(ouvertures, 1);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Formation des serviteurs'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('coquille mère 390, accueil neuf puis Menu par avatar', (
    tester,
  ) async {
    _telephone(tester);
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(find.byType(MaquetteEntete), findsOneWidget);
    expect(find.byType(MaquettePilule), findsOneWidget);
    expect(find.byType(MaquetteAccueil), findsOneWidget);
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.text('Actions'), findsOneWidget);
    expect(find.text('Radar'), findsOneWidget);
    expect(find.text('Actes'), findsOneWidget);
    expect(find.text('Membres'), findsOneWidget);
    expect(find.text('Cartes'), findsNothing);
    expect(find.text('Nouveau membre'), findsOneWidget);
    expect(find.text('Publier'), findsOneWidget);
    expect(find.text('Rendez-vous'), findsOneWidget);
    final radarY = tester.getTopLeft(find.text('Radar')).dy;
    final actesY = tester.getTopLeft(find.text('Actes')).dy;
    final rendezVousY = tester.getTopLeft(find.text('Rendez-vous')).dy;
    expect(radarY, lessThan(actesY));
    expect((rendezVousY - actesY).abs(), lessThanOrEqualTo(8));
    expect(find.text('Activités'), findsOneWidget);

    await tester.tap(find.byType(MaquetteAvatar));
    await tester.pumpAndSettle();
    expect(find.byType(MaquetteMenu), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Gouvernance'), findsWidgets);
    expect(find.text('Conseil'), findsOneWidget);
    expect(find.text('Mes annexes'), findsOneWidget);
    expect(find.text('Membres'), findsNothing);
    expect(find.text('Cartes'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
