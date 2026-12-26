import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/screens/forgot_password_screen.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/login_screen.dart';
import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/screens/reset_password_screen.dart';
import 'package:esystem_church/screens/visiteur_public_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/organisation_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;
  int appels = 0;
  String? dernierIdentifiant;
  bool? dernierePlateforme;

  @override
  ApiService get api => _api;

  @override
  Future<void> login({
    required String identifiant,
    required String password,
    bool plateforme = false,
    bool bureau = false,
    String? code2fa,
    void Function(String? message)? onMessageAttente,
  }) async {
    appels++;
    dernierIdentifiant = identifiant;
    dernierePlateforme = plateforme;
    if (code2fa == null) {
      throw const ApiException('Code requis', 401, 'code_2fa_requis');
    }
  }
}

class _PreferencesTest extends PreferencesLocales {
  _PreferencesTest(this._langueTest);

  final String _langueTest;

  @override
  String get langue => _langueTest;

  @override
  String get langueInterface => _langueTest;

  @override
  bool get estAnglais => _langueTest == 'en';
}

Future<_Etat> _pomper(
  WidgetTester tester,
  Widget ecran, {
  double largeur = 390,
  double hauteur = 844,
  String langue = 'fr',
}) async {
  tester.view.physicalSize = Size(largeur, hauteur);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final etat = _Etat(FauxApiService());
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: _PreferencesTest(langue),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  return etat;
}

void main() {
  test('indicatif détecté locale, modes et composition', () {
    expect(detecterPaysConnexion(locale: const Locale('fr', 'CA')), 'CA');
    expect(detecterPaysConnexion(locale: const Locale('fr', 'CI')), 'CI');
    expect(detecterPaysConnexion(locale: const Locale('fr', 'FR')), 'FR');
    expect(
      detecterPaysConnexion(
        locale: const Locale('fr', 'CA'),
        fuseauNom: 'Europe/Paris',
      ),
      'FR',
    );
    expect(
      detecterPaysConnexion(
        locale: const Locale('fr', 'FR'),
        fuseauNom: 'America/Toronto',
      ),
      'CA',
    );
    expect(
      modeIdentifiantConnexion('axel@exemple.ci'),
      ModeIdentifiantConnexion.courriel,
    );
    expect(
      modeIdentifiantConnexion('+225 07 00 00 00 00'),
      ModeIdentifiantConnexion.international,
    );
    expect(
      identifiantConnexionCompose('CA', '514 000 0000'),
      '+1 514 000 0000',
    );
    expect(
      identifiantConnexionCompose('CI', '+225 07 00 00 00 00'),
      '+225 07 00 00 00 00',
    );
    expect(numeroCompletConnexion('CI', '0700000000'), '+225 07 00 00 00 00');
    expect(validerIdentifiantConnexion('abcdef'), isNotNull);
    expect(validerIdentifiantConnexion('07 00 00 00 00'), isNull);
  });

  testWidgets('entrée vitrine, essai une fois, vide encadré', (tester) async {
    await _pomper(tester, const LoginScreen(paysInitial: 'CI'));
    expect(find.text('e-System Church'), findsOneWidget);
    expect(find.text('L’église sans frontière'), findsOneWidget);
    expect(find.text('Essai gratuit, 30 jours, sans carte'), findsOneWidget);
    expect(find.text('Essai gratuit, sans carte'), findsNothing);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Créer une organisation'), findsOneWidget);
    expect(
      find.text('Église, Mouvement, Cellule, Association'),
      findsOneWidget,
    );
    expect(find.text('Rejoindre avec un code'), findsOneWidget);
    expect(find.text('Membre ou satellite, selon le code'), findsOneWidget);
    expect(find.text('Découvrir'), findsOneWidget);
    expect(find.text('Plateforme'), findsOneWidget);
    final plateforme = tester.getRect(find.text('Plateforme'));
    expect(plateforme.bottom, greaterThan(760));
    expect(tester.takeException(), isNull);
  });

  testWidgets('connexion église indicatif, courriel, plus, manuel', (
    tester,
  ) async {
    final etat = await _pomper(
      tester,
      const LoginScreen(paysInitial: 'CI', formulaireInitial: true),
    );
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('🇨🇮'), findsWidgets);
    expect(find.text('+225'), findsOneWidget);
    expect(find.textContaining('Numéro local seulement'), findsNothing);
    expect(find.textContaining('Pays détecté'), findsNothing);
    expect(find.textContaining('Choix manuel'), findsNothing);
    expect(find.byIcon(Icons.visibility), findsNothing);
    expect(find.byIcon(Icons.visibility_off), findsNothing);

    final champ = find.byType(TextField).first;
    await tester.enterText(champ, '0700000000');
    await tester.pump();
    expect(find.textContaining('Numéro complet'), findsNothing);

    await tester.enterText(champ, 'a');
    await tester.pump();
    expect(find.textContaining('Courriel reconnu'), findsNothing);
    expect(find.text('+225'), findsNothing);

    await tester.enterText(champ, '+1 514 000 0000');
    await tester.pump();
    expect(find.textContaining('Indicatif gardé'), findsNothing);

    await tester.enterText(champ, '');
    await tester.pump();
    await tester.tap(find.text('+225'));
    await tester.pump();
    expect(find.text('Rechercher un pays'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Rechercher un pays'),
      'Canada',
    );
    await tester.pump();
    await tester.tap(
      find
          .ancestor(
            of: find.text('Canada').last,
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pump();
    expect(find.text('+1'), findsOneWidget);
    expect(find.textContaining('Choix manuel gardé'), findsNothing);

    await tester.enterText(champ, '5140000000');
    await tester.enterText(find.byType(TextFormField).last, 'secret123');
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Code à 6 chiffres'), findsOneWidget);
    expect(etat.dernierIdentifiant, '+1 5140000000');
    expect(etat.dernierePlateforme, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plateforme double authentification si exigée', (tester) async {
    final etat = await _pomper(
      tester,
      const LoginPlateformeScreen(paysInitial: 'CA'),
    );
    expect(find.text('Plateforme'), findsOneWidget);
    expect(find.text('Super admin seulement'), findsOneWidget);
    expect(find.text('🇨🇦'), findsWidgets);
    expect(find.text('Code à 6 chiffres'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '5140000000');
    await tester.enterText(find.byType(TextFormField).last, 'secret123');
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Code à 6 chiffres'), findsOneWidget);
    expect(etat.dernierePlateforme, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('créer, rejoindre, découvrir, oublié, nouveau mot de passe', (
    tester,
  ) async {
    await _pomper(tester, const RegisterScreen());
    expect(find.text('Créer une organisation'), findsOneWidget);
    expect(find.text('Essai gratuit, 30 jours, sans carte'), findsOneWidget);
    expect(find.text('Nom complet du ministère'), findsOneWidget);
    expect(find.textContaining('Sans code'), findsNothing);
    expect(find.textContaining('Pays détecté'), findsNothing);
    expect(find.byIcon(Icons.visibility), findsNothing);
    expect(find.text('Code ou ministère'), findsWidgets);
    expect(find.text('Code de tutelle, facultatif'), findsNothing);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.byKey(const Key('age_13_plus')), findsOneWidget);
    expect(find.text('J’ai 13 ans ou plus'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pomper(tester, const RegisterFideleScreen());
    expect(find.text('Rejoindre'), findsOneWidget);
    expect(find.text('Nom ou code'), findsWidgets);
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.text('Scanner le code'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pomper(tester, const VisiteurPublicScreen());
    expect(find.text('Découvrir'), findsOneWidget);
    expect(find.text('Code église'), findsOneWidget);
    expect(find.text('Ouvrir'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pomper(tester, const ForgotPasswordScreen());
    expect(find.text('Mot de passe oublié'), findsOneWidget);
    expect(find.text('Courriel'), findsOneWidget);
    expect(find.text('Lien et code valables 1 heure.'), findsOneWidget);
    expect(find.text('Envoyer le lien'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pomper(
      tester,
      const ResetPasswordScreen(emailInitial: 'membre@example.com'),
    );
    expect(find.text('Code reçu par courriel'), findsOneWidget);
    expect(find.text('Ou colle le lien reçu'), findsOneWidget);

    await _pomper(
      tester,
      const ResetPasswordScreen(initialToken: 'jeton-secret'),
    );
    expect(find.text('Nouveau mot de passe'), findsWidgets);
    expect(find.text('Lien reconnu.'), findsOneWidget);
    expect(find.text('jeton-secret'), findsNothing);
    expect(find.byIcon(Icons.visibility), findsNothing);
    expect(find.byIcon(Icons.visibility_off), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('descriptions quatre types entières, largeurs et langues', (
    tester,
  ) async {
    for (final langue in ['fr', 'en']) {
      for (final taille in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1440, 1000),
      ]) {
        await _pomper(
          tester,
          const RegisterScreen(),
          largeur: taille.width,
          hauteur: taille.height,
          langue: langue,
        );

        for (final organisation in organisationsChretiennes) {
          await tester.tap(find.byKey(const Key('champ_type_organisation')));
          await tester.pumpAndSettle();

          for (final choix in organisationsChretiennes) {
            final descriptions = find.text(choix.gouvernance);
            expect(descriptions, findsWidgets);
            for (final element in descriptions.evaluate()) {
              final texte = element.widget as Text;
              expect(texte.maxLines, isNull);
              expect(texte.overflow, isNot(TextOverflow.ellipsis));
            }
          }

          await tester.tap(
            find.byKey(Key('type_organisation_choix_${organisation.type}')),
          );
          await tester.pumpAndSettle();

          final description = find.text(organisation.gouvernance);
          expect(description, findsOneWidget);
          final texte = tester.widget<Text>(description);
          expect(texte.maxLines, isNull);
          expect(texte.overflow, isNot(TextOverflow.ellipsis));
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('captures entrées 390', (tester) async {
    final ecrans = <String, Widget>{
      'entree': const LoginScreen(paysInitial: 'CI'),
      'connexion': const LoginScreen(
        paysInitial: 'CI',
        formulaireInitial: true,
      ),
      'plateforme': const LoginPlateformeScreen(paysInitial: 'CA'),
      'creer': const RegisterScreen(),
      'rejoindre': const RegisterFideleScreen(),
      'decouvrir': const VisiteurPublicScreen(),
    };
    for (final entree in ecrans.entries) {
      await _pomper(
        tester,
        KeyedSubtree(key: ValueKey(entree.key), child: entree.value),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/lot4_${entree.key}_390.png'),
      );
    }
  });
}
