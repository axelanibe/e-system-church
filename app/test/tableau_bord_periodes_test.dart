import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/dashboard_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

void main() {
  group('Tableau de bord — périodes', () {
    test('fenêtres : aujourd’hui compare à hier', () {
      final ref = DateTime(2026, 11, 23);
      final f = fenetresPeriodeTableauBord(
          PeriodeTableauBord.aujourdHui, ref);
      expect(f.debut, DateTime(2026, 11, 23));
      expect(f.fin, DateTime(2026, 11, 23));
      expect(f.debutPrec, DateTime(2026, 11, 22));
      expect(f.finPrec, DateTime(2026, 11, 22));
    });

    test('fenêtres : 7 jours contre les 7 jours précédents', () {
      final ref = DateTime(2026, 11, 23);
      final f =
          fenetresPeriodeTableauBord(PeriodeTableauBord.septJours, ref);
      expect(f.debut, DateTime(2026, 11, 17));
      expect(f.fin, DateTime(2026, 11, 23));
      expect(f.debutPrec, DateTime(2026, 11, 10));
      expect(f.finPrec, DateTime(2026, 11, 16));
    });

    test('fenêtres : 30 jours contre les 30 jours précédents', () {
      final ref = DateTime(2026, 11, 23);
      final f = fenetresPeriodeTableauBord(
          PeriodeTableauBord.trenteJours, ref);
      expect(f.debut, DateTime(2026, 10, 25));
      expect(f.fin, DateTime(2026, 11, 23));
      expect(f.debutPrec, DateTime(2026, 9, 25));
      expect(f.finPrec, DateTime(2026, 10, 24));
    });

    test('libellés des pastilles', () {
      expect(libellePeriodeTableauBord(PeriodeTableauBord.aujourdHui),
          'Aujourd’hui');
      expect(libellePeriodeTableauBord(PeriodeTableauBord.septJours),
          '7 jours');
      expect(libellePeriodeTableauBord(PeriodeTableauBord.trenteJours),
          '30 jours');
    });
  });

  group('Tableau de bord — variations', () {
    test('hausse avec signe +', () {
      expect(texteVariation(5, 2), '+3');
    });

    test('baisse avec signe -', () {
      expect(texteVariation(2, 5), '-3');
    });

    test('égalité non nulle : +0', () {
      expect(texteVariation(3, 3), '+0');
    });

    test('rien des deux côtés : pas de variation affichée', () {
      expect(texteVariation(0, 0), isNull);
    });
  });

  group('Tableau de bord — signaux d’attention', () {
    test('aucune donnée : aucun signal, pas de carte', () {
      expect(
          signauxAttention(
            abonnement: null,
            demandesATraiter: 0,
            caisseMoisPrecedentNonCloturee: false,
            moisPrecedent: 'octobre 2026',
          ),
          isEmpty);
    });

    test('abonnement à plus de 30 jours : pas de signal', () {
      final abo = Abonnement(
        estAnnexe: false,
        statut: 'actif',
        plan: 'annuel',
        montantFcfa: 200000,
        dateExpiration:
            DateTime.now().add(const Duration(days: 45)),
        essaiJours: 30,
        lectureSeule: false,
      );
      expect(
          signauxAttention(
            abonnement: abo,
            demandesATraiter: 0,
            caisseMoisPrecedentNonCloturee: false,
            moisPrecedent: 'octobre 2026',
          ),
          isEmpty);
    });

    test('abonnement à 12 jours : signal avec le nombre de jours', () {
      final abo = Abonnement(
        estAnnexe: false,
        statut: 'actif',
        plan: 'annuel',
        montantFcfa: 200000,
        dateExpiration:
            DateTime.now().add(const Duration(days: 12)),
        essaiJours: 30,
        lectureSeule: false,
      );
      final signaux = signauxAttention(
        abonnement: abo,
        demandesATraiter: 0,
        caisseMoisPrecedentNonCloturee: false,
        moisPrecedent: 'octobre 2026',
      );
      expect(signaux, hasLength(1));
      expect(signaux.first, contains('12 jours restants'));
    });

    test('abonnement expiré : signal lecture seule', () {
      const abo = Abonnement(
        estAnnexe: false,
        statut: 'expire',
        plan: 'annuel',
        montantFcfa: 200000,
        essaiJours: 30,
        lectureSeule: true,
      );
      final signaux = signauxAttention(
        abonnement: abo,
        demandesATraiter: 0,
        caisseMoisPrecedentNonCloturee: false,
        moisPrecedent: 'octobre 2026',
      );
      expect(signaux, hasLength(1));
      expect(signaux.first, contains('lecture seule'));
    });

    test('demandes et caisse : un signal par fait', () {
      final signaux = signauxAttention(
        abonnement: null,
        demandesATraiter: 3,
        caisseMoisPrecedentNonCloturee: true,
        moisPrecedent: 'octobre 2026',
      );
      expect(signaux, hasLength(2));
      expect(signaux[0], contains('3 éléments à traiter'));
      expect(
          signaux[1], 'Caisse de octobre 2026 non clôturée.');
    });
  });

  group('Tableau de bord — écran', () {
    testWidgets('pastilles, changement de période et carte d’attention',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: DemoAccounts.password,
          ));
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(onAller: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Structure de la maquette du 29 novembre 2026 : carte église,
      // pastilles, « Culte du jour » + indicateurs, résumé financier,
      // « En attente & À suivre », actions rapides.
      expect(find.text('Grâce Divine — Plateau · Église mère'),
          findsOneWidget);
      expect(find.text('GD-PLAT · Admin d’église'), findsOneWidget);
      expect(find.text('Prochain culte'), findsOneWidget);
      expect(find.text('7 jours'), findsOneWidget);
      expect(find.text('30 jours'), findsOneWidget);
      expect(find.text('Culte du jour'), findsOneWidget);
      expect(find.text('Aucun culte'), findsOneWidget);
      expect(find.text('INDICATEURS'), findsOneWidget);
      expect(find.text('MEMBRES'), findsOneWidget);
      expect(find.text('PRÉSENCES'), findsOneWidget);
      expect(find.text('VISITEURS'), findsOneWidget);
      expect(find.text('NOUVEAUX'), findsOneWidget);
      expect(find.text('Résumé financier'), findsOneWidget);
      expect(find.text('Entrées'), findsOneWidget);
      expect(find.text('Sorties'), findsOneWidget);
      expect(find.text('Cotisations du mois'), findsOneWidget);
      expect(find.text('Caisse'), findsOneWidget);
      expect(find.text('En attente & À suivre'), findsOneWidget);
      expect(find.text('Demandes de prière'), findsOneWidget);
      expect(find.text('Demandes d’adhésion'), findsOneWidget);
      expect(find.text('Rapports d’annexe & transferts'), findsOneWidget);
      expect(find.text('Absences, anniversaires & nouveaux'),
          findsOneWidget);
      expect(find.text('+ Nouveau culte'), findsOneWidget);
      expect(find.text('+ Nouvelle annonce'), findsOneWidget);
      // Retirés de l'accueil (tiroir, tranche F) : « Mes annexes »,
      // « Rapports reçus », « Annonces récentes », « Chiffres de
      // mon église ».
      expect(find.text('Mes annexes'), findsNothing);
      expect(find.text('Rapports reçus'), findsNothing);
      expect(find.text('Annonces récentes'), findsNothing);
      expect(find.text('CHIFFRES DE MON ÉGLISE'), findsNothing);
      // Données de démo : 2 prières en attente + 1 liaison + 1 transfert
      // à traiter pour la mère + 1 rattachement reçu, donc la carte
      // d'attention s'affiche avec le nombre d'éléments à traiter.
      expect(find.text('À surveiller'), findsOneWidget);
      expect(find.text('• 5 éléments à traiter.'), findsOneWidget);

      // Passage à 7 jours : le sous-libellé des présences suit.
      await tester.tap(find.text('7 jours'));
      await tester.pumpAndSettle();
      expect(find.text('7 derniers jours'), findsOneWidget);
      expect(find.text('Aujourd’hui'), findsOneWidget);
    });

    testWidgets('modale maquette : nouveau culte', (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: DemoAccounts.password,
          ));
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(onAller: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Modale culte : 2 champs exactement, comme la maquette.
      await tester.ensureVisible(find.text('+ Nouveau culte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Nouveau culte'));
      await tester.pumpAndSettle();
      expect(find.text('Intitulé et horaire'), findsOneWidget);
      expect(find.text('Lieu'), findsOneWidget);
      await tester.enterText(
          find.byType(TextField).at(0), 'Culte dominical · 09h00');
      await tester.enterText(
          find.byType(TextField).at(1), 'Temple principal');
      await tester.tap(find.text('Enregistrer le culte'));
      // Pompes bornées (et non pumpAndSettle) : le toast reste
      // visible, pumpAndSettle avancerait jusqu'à son expiration.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Culte programmé'), findsOneWidget);
      expect(find.text('Programmé'), findsOneWidget);
      expect(find.text('Culte dominical · 09h00 — Temple principal'),
          findsOneWidget);
    });

    testWidgets('modale maquette : nouvelle annonce', (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: DemoAccounts.password,
          ));
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(onAller: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Modale annonce : 1 champ exactement, comme la maquette.
      await tester.ensureVisible(find.text('+ Nouvelle annonce'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Nouvelle annonce'));
      await tester.pumpAndSettle();
      expect(find.text('Message de l’annonce'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first,
          'Réunion de prière vendredi à 18h30');
      await tester.tap(find.text('Publier l’annonce'));
      // Pompes bornées (et non pumpAndSettle) : le toast reste
      // visible, pumpAndSettle avancerait jusqu'à son expiration.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Annonce publiée (dans le menu ☰)'),
          findsOneWidget);
    });
  });
}

/// État admin factice, comme dans les tests d'écrans T10-T12.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  // L'église mère de démo (Grâce Divine — Plateau, GD-PLAT) : le
  // tableau de bord lit le nom, le code et le rôle depuis la session.
  @override
  Church? get church => const Church(
        id: DemoIds.plateau,
        code: 'GD-PLAT',
        name: 'Grâce Divine — Plateau',
        city: 'Abidjan',
        status: 'active',
        role: 'admin_eglise',
        devise: 'FCFA',
        fuseauHoraire: 'Africa/Abidjan',
      );

  @override
  String get roleLabel => 'Admin d’église';

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get canManageMembers => true;

  @override
  bool get isAdmin => true;
}
