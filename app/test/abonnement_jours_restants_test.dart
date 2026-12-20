import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Jours restants sur « Mon abonnement » : affichés dans la carte
/// « Mon plan » quand une date permet le calcul, absents sinon.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;
}

/// Faux service qui sert l'abonnement donné, sans appel réseau.
class _ApiAbonnement extends FauxApiService {
  _ApiAbonnement(this._abonnement);

  final Abonnement _abonnement;

  @override
  Future<Abonnement> getMonAbonnement() async => _abonnement;
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  Future<void> pomper(WidgetTester tester, Abonnement abonnement) async {
    // Thème par défaut, pas celui de l'application : avec AppTheme,
    // le minimumSize infini des FilledButton fait planter le harnais
    // sur la ligne du code promo (préexistant, identique sur l'écran
    // d'origine, hors périmètre). Les textes affichés sont les mêmes.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(
            value: _EtatFaux(_ApiAbonnement(abonnement)),
          ),
        ],
        child: const MaterialApp(home: AbonnementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    // Section Stockage partagé, chargement sans indicateur :
    // laisser sa latence se terminer avant les assertions.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
  }

  group('Jours restants affichés', () {
    testWidgets('essai commencé il y a 10 jours : 20 restants', (tester) async {
      // dateDebut = aujourd'hui - 10 jours : passé en jour relatif
      // via le paramètre jour (-10).
      final jour = DateTime.now();
      final debut = DateTime(
        jour.year,
        jour.month,
        jour.day,
      ).subtract(const Duration(days: 10));
      await pomper(
        tester,
        Abonnement(
          estAnnexe: false,
          statut: 'essai',
          plan: 'annuel',
          montantFcfa: 200000,
          dateDebut: debut,
          essaiJours: 30,
          lectureSeule: false,
        ),
      );
      expect(find.text('20'), findsOneWidget);
      expect(find.text('jours'), findsOneWidget);
      expect(find.text('Essai gratuit'), findsOneWidget);
      expect(find.text('30 jours gratuits'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('essai prolongé 2030, actif sans essai trompeur', (
      tester,
    ) async {
      final abonnement = Abonnement(
        estAnnexe: false,
        statut: 'essai',
        plan: 'annuel',
        montantFcfa: 200000,
        dateDebut: DateTime(2026, 12, 7),
        dateExpiration: DateTime(2030, 1, 4),
        essaiJours: 30,
        lectureSeule: false,
      );
      expect(abonnement.statutAffiche, 'actif');
      expect(abonnement.statutLibelle, 'Actif');
      expect(abonnement.joursRestantsLe(DateTime(2026, 12, 17)), 1114);
      await pomper(tester, abonnement);
      expect(find.text('Actif'), findsOneWidget);
      expect(find.text('Essai gratuit'), findsNothing);
      expect(find.text('30 jours gratuits'), findsNothing);
      expect(find.text('Échéance, 04/01/2030'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('expiration dans 45 jours : 45', (tester) async {
      final jour = DateTime.now();
      final expiration = DateTime(
        jour.year,
        jour.month,
        jour.day,
      ).add(const Duration(days: 45));
      await pomper(
        tester,
        Abonnement(
          estAnnexe: false,
          statut: 'actif',
          plan: 'annuel',
          montantFcfa: 200000,
          dateExpiration: expiration,
          essaiJours: 30,
          lectureSeule: false,
        ),
      );
      expect(find.text('45'), findsOneWidget);
      expect(find.text('jours'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('grâce, expiration passée de 2 jours : 3 restants', (
      tester,
    ) async {
      final jour = DateTime.now();
      final expiration = DateTime(
        jour.year,
        jour.month,
        jour.day,
      ).subtract(const Duration(days: 2));
      await pomper(
        tester,
        Abonnement(
          estAnnexe: false,
          statut: 'grace',
          plan: 'annuel',
          montantFcfa: 200000,
          dateExpiration: expiration,
          essaiJours: 30,
          lectureSeule: false,
        ),
      );
      expect(find.text('3'), findsOneWidget);
      expect(find.text('jours'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aucune date : aucune ligne Jours restants', (tester) async {
      await pomper(
        tester,
        const Abonnement(
          estAnnexe: false,
          statut: 'actif',
          plan: 'annuel',
          montantFcfa: 200000,
          essaiJours: 30,
          lectureSeule: false,
        ),
      );
      expect(find.textContaining('jours restants'), findsNothing);
      expect(find.text('Échéance, À compléter'), findsOneWidget);
      expect(find.text('Base'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
