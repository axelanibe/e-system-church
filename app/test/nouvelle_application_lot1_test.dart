import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/maquette/accueil_maquette.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/mode_dimanche.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/menu_esc.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Nouvelle application, lot 1, navigation et accueil, 390 px.
class _Etat extends AppState {
  _Etat(this._api, {this.admin = true});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Grâce Divine',
    city: 'Abidjan',
    status: 'active',
  );

  @override
  AppUser? get user =>
      admin
          ? null
          : const AppUser(
            id: 'membre-test',
            fullName: 'Awa Koné',
            email: 'awa@test.ci',
          );

  @override
  String get roleLabel => admin ? 'Admin d’église' : 'Membre';

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin;

  @override
  bool get canManageMembers => admin;

  @override
  bool get canReadFinances => admin;

  @override
  bool get canManageFinances => admin;
}

Future<FauxApiService> _api(WidgetTester tester, String email) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  AppState etat, {
  double hauteur = 844,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

const _culteDimanche = Culte(
  id: 'culte-test-dimanche',
  titre: 'Culte du dimanche',
  dateHeure: '2026-12-13T09:00',
  lieu: 'Temple central',
  orateur: 'Pasteur Test',
  theme: 'La foi qui avance',
  moderateur: 'Diacre Test',
);

const _activite = Activite(
  id: 'activite-test',
  titre: 'Sortie jeunesse',
  dateHeure: '2026-12-20T09:00',
  lieu: 'Parc central',
  statut: 'publié',
);

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  test('badge plafonné à 99+, dimanche réel', () {
    expect(texteCompteurBadge(0), '0');
    expect(texteCompteurBadge(99), '99');
    expect(texteCompteurBadge(100), '99+');
    expect(texteCompteurBadge(250), '99+');
    expect(estDimanche(DateTime(2026, 12, 13)), isTrue);
    expect(estDimanche(DateTime(2026, 12, 14)), isFalse);
    expect(PaletteEsc.bleu.toARGB32(), 0xFF1877F2);
    expect(PaletteEsc.bleuProfond.toARGB32(), 0xFF0B3D91);
    expect(PaletteEsc.blanc.toARGB32(), 0xFFFFFFFF);
  });

  testWidgets('admin six onglets, Bible onglet, scan et messagerie en tête', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const HomeScreen(), _Etat(api));
    for (final libelle in [
      'Accueil',
      'Membres',
      'Cultes',
      'Finances',
      'Bible',
      'Menu',
    ]) {
      expect(_onglet(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.bySemanticsLabel('Scanner les présences'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Messagerie')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Notifications')), findsOneWidget);
    expect(find.byType(Drawer), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Chiffres de mon église'), findsNothing);
    expect(find.text('Scanner les présences'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Scanner les présences'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Présences'), findsWidgets);
    expect(
      find.text('Scanner').evaluate().isNotEmpty ||
          find.text('Choisissez le culte à pointer.').evaluate().isNotEmpty ||
          find.text('Scanner une carte').evaluate().isNotEmpty,
      isTrue,
    );
    if (find.text('Choisissez le culte à pointer.').evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(20, 20));
      await tester.pump(const Duration(milliseconds: 500));
    }
    if (find.text('Scanner une carte').evaluate().isNotEmpty) {
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.tap(_onglet('Menu'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Bible'), findsNothing);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.textContaining('ESC-0001'), findsWidgets);
    expect(find.text('Gouvernance'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Vie de l’église'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Vie de l’église'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Compte'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Compte'), findsOneWidget);
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Raccourcis'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('membre cinq onglets, messagerie onglet seul', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _pomper(tester, const FideleShell(), _Etat(api, admin: false));
    for (final libelle in ['Accueil', 'Bible', 'Carte', 'Clavardage', 'Menu']) {
      expect(_onglet(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.byTooltip('Messagerie'), findsNothing);
    expect(find.byTooltip('Scanner'), findsNothing);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    // Rendez-vous vit dans le Menu, pas en en-tête fidèle.
    expect(find.byTooltip('Rendez-vous'), findsNothing);
    expect(find.text('Tu es un don de Dieu'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('menus plats, titre seul, aucune carte raccourci', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      const Scaffold(body: MaquetteMenu()),
      _Etat(api),
      hauteur: 3000,
    );
    final groupesAdmin = tester.widgetList<GroupeMenuExactEsc>(
      find.byType(GroupeMenuExactEsc),
    );
    expect(
      groupesAdmin.map((g) => g.titre),
      containsAll(['Gouvernance', 'Vie de l’église', 'Compte']),
    );
    expect(find.text('Activités'), findsOneWidget);
    await tester.tap(find.text('Activités'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Activités à venir'), findsOneWidget);
    expect(find.text('Sortie jeunesse'), findsWidgets);
    await tester.tap(find.text('Retour'));
    await tester.pump(const Duration(milliseconds: 500));

    final apiMembre = await _api(tester, DemoAccounts.membreEmail);
    await _pomper(
      tester,
      const Scaffold(body: MenuFideleScreen()),
      _Etat(apiMembre, admin: false),
      hauteur: 3000,
    );
    expect(find.text('Vie de l’église'), findsOneWidget);
    expect(find.text('Mon espace'), findsOneWidget);
    expect(find.text('Étude'), findsNothing);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Assistant'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil admin dimanche, ordre du culte', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    api.definirCultes([_culteDimanche]);
    api.definirActivites([_activite]);
    await _pomper(
      tester,
      Scaffold(
        body: MaquetteAccueil(
          onAller: (_) {},
          onAllerCultes: (_) {},
          maintenant: DateTime(2026, 12, 13, 8),
        ),
      ),
      _Etat(api),
      hauteur: 1600,
    );
    expect(find.text('CULTE DU JOUR'), findsOneWidget);
    expect(find.text('La foi qui avance'), findsOneWidget);
    expect(find.text('Pasteur Test'), findsOneWidget);
    expect(find.text('Diacre Test'), findsOneWidget);
    // Chiffre Présences gardé, quatre raccourcis doublons retirés.
    expect(find.text('Présences'), findsOneWidget);
    for (final libelle in ['Scanner', 'Écodim', 'Offrande']) {
      expect(find.text(libelle), findsNothing, reason: libelle);
    }
    expect(find.text('Sortie jeunesse'), findsNothing);
    expect(find.byType(ChiffresEsc), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil admin lundi, actions concrètes', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    api.definirCultes([]);
    api.definirActivites([_activite]);
    await _pomper(
      tester,
      Scaffold(
        body: MaquetteAccueil(
          onAller: (_) {},
          onAllerCultes: (_) {},
          maintenant: DateTime(2026, 12, 14, 8),
        ),
      ),
      _Etat(api),
      hauteur: 1600,
    );
    expect(find.text('CULTE DU JOUR'), findsNothing);
    expect(find.text('PROCHAIN CULTE'), findsOneWidget);
    for (final libelle in ['Nouveau membre', 'Publier', 'Radar', 'Actes']) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.text('Sortie jeunesse'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil membre lundi, actions cotisation et rendez-vous', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    api.definirCultes([
      const Culte(
        id: 'culte-test-lundi',
        titre: 'Culte à venir',
        dateHeure: '2026-12-20T09:00',
      ),
    ]);
    api.definirActivites([_activite]);
    await _pomper(
      tester,
      Scaffold(body: FideleHomeScreen(maintenant: DateTime(2026, 12, 14, 8))),
      _Etat(api, admin: false),
      hauteur: 2000,
    );
    expect(find.text('Tu es un don de Dieu'), findsOneWidget);
    expect(find.text('Prochain culte'), findsOneWidget);
    expect(find.text('Verset du jour'), findsOneWidget);
    expect(find.text('Cotisation'), findsOneWidget);
    expect(find.text('Rendez-vous'), findsOneWidget);
    expect(find.text('Mon journal'), findsNothing);
    expect(find.text('Témoignages'), findsNothing);
    expect(find.text('Lire le chapitre'), findsNothing);
    expect(find.text('Chaîne de prière'), findsOneWidget);
    final chaine = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Chaîne de prière'),
            matching: find.byType(Material),
          )
          .first,
    );
    // Point 87, chaîne blanche, pastilles allégées.
    expect(chaine.color, PaletteEsc.blanc);
    // Ordre point 87, Verset, Chaîne, Activités, Quiz.
    final dyVerset = tester.getTopLeft(find.text('Verset du jour')).dy;
    final dyChaine = tester.getTopLeft(find.text('Chaîne de prière')).dy;
    final dyQuiz = tester.getTopLeft(find.text('Quiz biblique')).dy;
    expect(dyVerset < dyChaine, isTrue);
    expect(dyChaine < dyQuiz, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil membre dimanche, détails du culte', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    api.definirCultes([_culteDimanche]);
    api.definirActivites([_activite]);
    var onglet = -1;
    await _pomper(
      tester,
      Scaffold(
        body: FideleHomeScreen(
          maintenant: DateTime(2026, 12, 13, 8),
          onAllerOnglet: (i) => onglet = i,
        ),
      ),
      _Etat(api, admin: false),
      hauteur: 2000,
    );
    expect(find.textContaining('Bon dimanche'), findsNothing);
    expect(find.text('Tu es un don de Dieu'), findsOneWidget);
    expect(find.text('Ma carte est prête'), findsNothing);
    expect(find.text('Thème, La foi qui avance'), findsOneWidget);
    expect(find.text('Orateur, Pasteur Test'), findsOneWidget);
    expect(find.text('Dirigeant, Diacre Test'), findsOneWidget);
    expect(find.text('Je serai présent'), findsNWidgets(2));
    expect(
      find.widgetWithText(OutlinedButton, 'Je serai présent'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, 'Je serai présent'),
      findsOneWidget,
    );
    expect(find.text('Verset du jour'), findsOneWidget);
    expect(find.text('Cotisation'), findsOneWidget);
    expect(find.text('Rendez-vous'), findsOneWidget);
    expect(onglet, -1);
    expect(tester.takeException(), isNull);
  });
}
