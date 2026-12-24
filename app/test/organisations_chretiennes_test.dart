import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/organisation_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _EtatOrganisation extends AppState {
  _EtatOrganisation(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'organisation-test',
    code: 'ESC-9999',
    name: 'Organisation Essai',
    city: 'Abidjan',
    commune: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  bool get isAdmin => true;

  @override
  bool get isMembre => false;
}

Future<void> _chargerPolices() async {
  const familles = {
    'Inter': [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ],
    'PlusJakartaSans': [
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
      'PlusJakartaSans-ExtraBold.ttf',
    ],
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
  };
  for (final entree in familles.entries) {
    final chargeur = FontLoader(entree.key);
    for (final fichier in entree.value) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

Future<void> _pomperInscription(
  WidgetTester tester, {
  required double largeur,
  required double hauteur,
}) async {
  tester.view.physicalSize = Size(largeur, hauteur);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatOrganisation(FauxApiService()),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const RegisterScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(_chargerPolices);

  test('configurations séparées, gouvernance et fonctions', () {
    expect(organisationMouvement.gouvernance, contains('Leader seul'));
    expect(organisationMouvement.fonctionsRacine.first, 'Leader');
    expect(organisationMouvement.fonctionsSatellite, isNot(contains('Leader')));
    expect(organisationCellule.gouvernance, contains('réunions'));
    expect(organisationCellule.peutAvoirSatellites, isFalse);
    expect(organisationCellule.prefixeCodeMembre, 'CEL');
    expect(organisationAssociation.gouvernance, contains('Bureau national'));
    expect(organisationAssociation.fonctionsRacine, contains('Vice-président'));
    expect(
      organisationAssociation.fonctionsSatellite,
      isNot(contains('Vice-président')),
    );
    expect(organisationAssociation.fonctionsSatellite.first, 'Président');
    expect(organisationAssociation.prefixeCodeMembre, 'ASS');
    expect(organisationsChretiennes.length, 4);
    expect(organisationConfig(null).type, 'eglise');
    expect(organisationEglise.libellePossessif, 'Mon église');
    expect(organisationMouvement.libellePossessif, 'Mon mouvement');
    expect(organisationCellule.libellePossessif, 'Ma cellule');
    expect(organisationCellule.libelleOuverture, 'Ouvrir ma cellule');
    expect(organisationCellule.libelleVie, 'Vie de la cellule');
    expect(organisationAssociation.libelleSatellites, 'Mes satellites');
    expect(organisationAssociation.libellePossessif, 'Mon association');
    expect(organisationCellule.libelleAdmin, 'Admin de la cellule');
    expect(organisationCellule.libelleCodeMembre, 'Code membre');
    expect(organisationMouvement.libellePresDeMoi, 'Mouvements près de moi');
    expect(organisationCellule.libellePresDeMoi, 'Cellules près de moi');
  });

  test('abonnement mouvement, proposition facturation désactivée', () {
    final abonnement = Abonnement.fromJson({
      'type_organisation': 'mouvement',
      'niveau_organisation': 'racine',
      'facturation_active': false,
      'organisation': {
        'message': 'Facturation désactivée, confirmation requise.',
      },
      'plan_recommande': 'mouvement_101_300',
      'plans': [
        {
          'code': 'mouvement_101_300',
          'nom': 'Mouvement 101 à 300',
          'membres_max': 300,
          'stockage_inclus_octets': 0,
          'prix_annuel_fcfa': 15000,
        },
      ],
      'abonnement': {
        'statut': 'gratuit',
        'plan_code': 'gratuit',
        'membres_max': null,
        'stockage_octets': 0,
      },
    });
    expect(abonnement.typeOrganisation, 'mouvement');
    expect(abonnement.facturationActive, isFalse);
    expect(abonnement.recommande?.prixAnnuelFcfa, 15000);
    expect(abonnement.recommande?.stockageOctets, 0);
    expect(abonnement.messageOrganisation, contains('désactivée'));
  });

  test('église modèle, type niveau satellite lus', () {
    final church = Church.fromJson({
      'id': 'sat-1',
      'code': 'ESC-1234',
      'name': 'Satellite Alpha',
      'parent_church_id': 'racine-1',
      'status': 'active',
      'type_organisation': 'association',
      'niveau_organisation': 'satellite',
    });
    expect(church.estAssociation, isTrue);
    expect(church.estSatellite, isTrue);
    expect(church.organisation.libelleNiveau('satellite'), 'Satellite');
  });

  testWidgets('choix mouvement inscription 390, capture', (tester) async {
    await _pomperInscription(tester, largeur: 390, hauteur: 844);

    expect(find.byKey(const Key('champ_type_organisation')), findsOneWidget);
    expect(find.text('Type d’organisation'), findsOneWidget);
    expect(find.text('Église'), findsWidgets);

    await tester.tap(find.byKey(const Key('champ_type_organisation')));
    await tester.pumpAndSettle();
    expect(find.text('Que créez-vous ?'), findsOneWidget);
    expect(find.text('Mouvement'), findsWidgets);
    expect(find.text('Cellule'), findsWidgets);
    expect(find.text('Association'), findsOneWidget);
    expect(
      find.text('Leader seul, bureau, secrétariat, responsables'),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('type_organisation_choix_mouvement')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Créer un mouvement'), findsOneWidget);
    expect(find.text('Nom complet du mouvement'), findsOneWidget);
    expect(find.text('Leader'), findsWidgets);
    expect(find.byKey(const Key('champ_affiliation')), findsNothing);
    expect(tester.takeException(), isNull);

    // Capture produite localement, binaire non poussable par connecteur.
    if (File('test/goldens/organisations_inscription_390.png').existsSync()) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/organisations_inscription_390.png'),
      );
    }
  });

  testWidgets('choix cellule inscription 834, capture', (tester) async {
    await _pomperInscription(tester, largeur: 834, hauteur: 1112);

    await tester.tap(find.byKey(const Key('champ_type_organisation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('type_organisation_choix_cellule')));
    await tester.pumpAndSettle();

    expect(find.text('Créer une cellule'), findsOneWidget);
    expect(find.text('Ma cellule'), findsOneWidget);
    expect(find.text('Mon cellule'), findsNothing);
    expect(find.text('Nom complet de la cellule'), findsOneWidget);
    expect(find.text('Président'), findsWidgets);
    expect(find.text('Président, responsables, réunions'), findsWidgets);
    expect(find.textContaining('Bureau national'), findsNothing);
    expect(tester.takeException(), isNull);

    if (File('test/goldens/organisations_inscription_834.png').existsSync()) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/organisations_inscription_834.png'),
      );
    }
  });
}
