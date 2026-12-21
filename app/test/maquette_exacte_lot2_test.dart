import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/bouton_flottant_maquette.dart';
import 'package:esystem_church/maquette/creation_maquette.dart';
import 'package:esystem_church/maquette/devise_verrouillee_maquette.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:esystem_church/maquette/finances_periode_maquette.dart';
import 'package:esystem_church/maquette/rapport_verrouille_maquette.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Contribution _contribution(String id, String type, int montant, DateTime date) {
  return Contribution(
    id: id,
    type: type,
    amountFcfa: montant,
    paymentMethod: 'especes',
    status: 'confirme',
    createdAt: date,
  );
}

void _taille390(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('recherche filtre, accents ignorés', () {
    expect(normaliserSansAccentsMaquette('Dîme Écodim'), 'dime ecodim');
    expect(normaliserSansAccentsMaquette('Présents'), 'presents');
  });

  test('finances, mois année combinable avec type, total période', () {
    final contributions = [
      _contribution('1', 'dime', 1000, DateTime(2026, 12, 5)),
      _contribution('2', 'dime', 2000, DateTime(2026, 11, 5)),
      _contribution('3', 'offrande', 4000, DateTime(2026, 12, 6)),
      _contribution('4', 'dime', 8000, DateTime(2025, 12, 6)),
    ];
    final options = optionsPeriodeFinancesMaquette(contributions);
    expect(
      options.map((o) => o.libelle),
      containsAll([
        'Toutes les périodes',
        'Année 2026',
        'Décembre 2026',
        'Novembre 2026',
        'Année 2025',
      ]),
    );
    final decembreDimes = contributions.where(
      (c) => c.type == 'dime' && contributionDansPeriodeMaquette(c, 'm2026-12'),
    );
    expect(totalContributionsMaquette(decembreDimes), 1000);
    final anneeDimes = contributions.where(
      (c) => c.type == 'dime' && contributionDansPeriodeMaquette(c, 'y2026'),
    );
    expect(totalContributionsMaquette(anneeDimes), 3000);
    expect(
      contributions
          .where(
            (c) => contributionDansPeriodeMaquette(c, periodeToutesMaquette),
          )
          .length,
      4,
    );
  });

  test('rapport verrouillé, un seul modèle par pays inscription', () {
    expect(RapportVerrouilleMaquette.codeModelePourPays('CI'), 'sycebnl');
    expect(RapportVerrouilleMaquette.codeModelePourPays('CA'), 'canada_t3010');
    expect(
      RapportVerrouilleMaquette.codeModelePourPays('FR'),
      'france_comptes',
    );
    expect(
      RapportVerrouilleMaquette.codeModelePourPays('JP'),
      'japon_personne_morale_religieuse',
    );
    expect(RapportVerrouilleMaquette.codeModelePourPays('ZZ'), 'generique');
  });

  testWidgets('390 px, filtre déroulant bleu, recherche haut, croix retirer', (
    tester,
  ) async {
    _taille390(tester);
    String? type;
    String periode = periodeToutesMaquette;
    final contributions = [
      _contribution('1', 'dime', 1000, DateTime(2026, 12, 5)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: PaireFiltresDeroulantsMaquette<String?, String>(
                  premier: DescripteurFiltreMaquette<String?>(
                    libelle: 'Type',
                    hintRecherche: 'Rechercher un type',
                    valeur: type,
                    valeurParDefaut: null,
                    options: const [
                      OptionFiltreMaquette<String?>(
                        valeur: null,
                        libelle: 'Tous',
                      ),
                      OptionFiltreMaquette<String?>(
                        valeur: 'dime',
                        libelle: 'Dîme',
                      ),
                      OptionFiltreMaquette<String?>(
                        valeur: 'offrande',
                        libelle: 'Offrande',
                      ),
                    ],
                    onChanged: (v) => setState(() => type = v),
                  ),
                  second: DescripteurFiltreMaquette<String>(
                    libelle: 'Mois / Année',
                    hintRecherche: 'Rechercher un mois ou une année',
                    valeur: periode,
                    valeurParDefaut: periodeToutesMaquette,
                    options: optionsPeriodeFinancesMaquette(contributions),
                    onChanged: (v) => setState(() => periode = v),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Mois / Année'), findsOneWidget);
    expect(find.text('Toutes'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Tous'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    final recherche = tester.getRect(find.byType(TextField));
    final option = tester.getRect(find.text('Dîme'));
    expect(recherche.top, lessThan(option.top));

    await tester.enterText(find.byType(TextField), 'dime');
    await tester.pump();
    expect(find.text('Dîme'), findsOneWidget);
    expect(find.text('Offrande'), findsNothing);

    await tester.tap(find.text('Dîme'));
    await tester.pumpAndSettle();
    expect(type, 'dime');
    expect(find.byTooltip('Retirer le filtre Dîme'), findsOneWidget);

    await tester.tap(find.byTooltip('Retirer le filtre Dîme'));
    await tester.pumpAndSettle();
    expect(type, isNull);
    expect(find.text('Tous'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 px, bouton flottant petit bas droite au dessus pilule', (
    tester,
  ) async {
    _taille390(tester);
    var touches = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: ZoneBoutonFlottantMaquette(
            tooltip: 'Créer un département',
            onPressed: () => touches++,
            child: ListView(children: const [Text('Départements')]),
          ),
        ),
      ),
    );
    final bouton = find.byType(BoutonFlottantMaquette);
    expect(bouton, findsOneWidget);
    expect(tester.getSize(bouton).height, 52);
    expect(tester.getSize(bouton).width, greaterThan(52));
    expect(find.text('Créer un département'), findsOneWidget);
    final rect = tester.getRect(bouton);
    expect(rect.left, greaterThanOrEqualTo(15));
    expect(rect.right, closeTo(390 - 15, 0.1));
    expect(rect.bottom, closeTo(844 - 92, 0.1));
    await tester.tap(bouton);
    expect(touches, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 px, enregistrer flottant, retour mot sans flèche', (
    tester,
  ) async {
    _taille390(tester);
    var enregistre = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder:
                            (_) => EcranCreationMaquette(
                              titre: 'Nouvelle famille',
                              libelleEnregistrer: 'Créer la famille',
                              champs: const [Text('Nom de la famille')],
                              estValide: () => true,
                              messageInvalide: 'Nom obligatoire.',
                              onEnregistrer: () async => enregistre = true,
                            ),
                      ),
                    );
                  },
                  child: const Text('Ouvrir'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byType(BoutonFlottantMaquette), findsOneWidget);
    expect(find.byTooltip('Créer la famille'), findsOneWidget);
    await tester.tap(find.byType(BoutonFlottantMaquette));
    await tester.pumpAndSettle();
    expect(enregistre, isTrue);
    expect(find.text('Ouvrir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 px, rapport verrouillé aucun choix', (tester) async {
    _taille390(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: RapportVerrouilleMaquette(paysIso: 'CA'),
          ),
        ),
      ),
    );
    expect(find.textContaining('T3010'), findsWidgets);
    expect(find.text('Verrouillé'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('devise verrouillée par pays inscription, aucun choix libre', () {
    expect(DeviseVerrouilleeMaquette.pourPays('CI')?.code, 'XOF');
    expect(DeviseVerrouilleeMaquette.pourPays('CM')?.code, 'XAF');
    expect(DeviseVerrouilleeMaquette.pourPays('CA')?.code, 'CAD');
    expect(DeviseVerrouilleeMaquette.pourPays('FR')?.code, 'EUR');
    expect(DeviseVerrouilleeMaquette.codeAffiche('CA', 'FCFA'), 'CAD');
    expect(DeviseVerrouilleeMaquette.codeAffiche('CI', 'EUR'), 'FCFA');
  });

  test('abonnement, conversion taux jour, total figé, CAD PayPal', () {
    final devise = DeviseVerrouilleeMaquette.pourPays('FR')!;
    final sansTaux = PrixAbonnementMaquette(
      montantBaseFcfa: 200000,
      devise: devise,
    );
    expect(sansTaux.totalDevise, isNull);
    expect(sansTaux.totalCadPaypal, isNull);
    final prix = PrixAbonnementMaquette(
      montantBaseFcfa: 200000,
      devise: devise,
      tauxJour: 0.0015,
      tauxCad: 0.0022,
      dateTaux: DateTime(2026, 12, 13),
    );
    expect(prix.totalDevise, 300.0);
    expect(prix.totalCadPaypal, 440.0);
    final facture = prix.versFacture();
    expect(facture['devise_pays'], 'EUR');
    expect(facture['total_devise'], 300.0);
    expect(facture['montant_cad_paypal'], 440.0);
    final relu = PrixAbonnementMaquette.depuisFacture(facture);
    expect(relu?.devise.code, 'EUR');
    expect(formatMontantDeviseMaquette(1234.5, 'EUR'), '1 234,50 EUR');
  });

  testWidgets('390 px, devise verrouillée aucun champ', (tester) async {
    _taille390(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: DeviseVerrouilleeLigneMaquette(paysIso: 'CA'),
          ),
        ),
      ),
    );
    expect(find.textContaining('CAD'), findsWidgets);
    expect(find.textContaining('· Verrouillé'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
