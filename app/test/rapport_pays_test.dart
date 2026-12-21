import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/rapport_verrouille_maquette.dart';
import 'package:esystem_church/widgets/drapeau_pays.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/utils/modeles_financiers.dart';
import 'package:esystem_church/utils/pays_nom_iso.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Church eglise({
  String? pays,
  String? facturation,
  String? country,
  String? modele,
}) => Church(
  id: '1',
  code: 'ESC-0001',
  name: 'Église Exemple',
  status: 'active',
  paysIso: pays,
  paysFacturationIso: facturation,
  country: country,
  modeleFinancier: modele,
);

void main() {
  test('repli rapport pays ordonné', () {
    expect(eglise(country: 'Côte d’Ivoire').paysRapportIso, 'CI');
    expect(
      eglise(facturation: 'CA', country: 'Côte d’Ivoire').paysRapportIso,
      'CA',
    );
    expect(eglise(pays: 'FR', facturation: 'CA').paysRapportIso, 'FR');
    expect(eglise(country: 'Bingerville').paysRapportIso, isNull);
    expect(isoDepuisNomPays('Canada'), 'CA');
    // CP Canada, ancienne réponse actualisation sans pays.
    // Modèle stocké seul garde Canada T3010, jamais générique.
    final restauree = eglise(modele: 'canada_t3010');
    expect(restauree.paysRapportIso, 'CA');
    expect(
      RapportVerrouilleMaquette.codeModelePourPays(
        restauree.paysRapportIso,
        restauree.modeleFinancier,
      ),
      'canada_t3010',
    );
    expect(eglise(modele: 'france_comptes').paysRapportIso, 'FR');
    expect(eglise(modele: 'royaume_uni_annual_return').paysRapportIso, 'GB');
    expect(eglise(modele: 'etats_unis_eglise').paysRapportIso, 'US');
    expect(eglise(modele: 'sycebnl').paysRapportIso, isNull);
    expect(
      RapportVerrouilleMaquette.codeModelePourPays(null, 'sycebnl'),
      'sycebnl',
    );
    // Pays connu prioritaire sur modèle stocké périmé.
    expect(
      RapportVerrouilleMaquette.codeModelePourPays('CA', 'generique'),
      'canada_t3010',
    );
    // Modèle SYCEBNL périmé, Canada et pays générique protégés.
    expect(
      RapportVerrouilleMaquette.codeModelePourPays('CA', 'sycebnl'),
      'canada_t3010',
    );
    expect(
      RapportVerrouilleMaquette.codeModelePourPays('GH', 'sycebnl'),
      'generique',
    );
    expect(modeleFinancierParCode('canada_t3010').nomCourt, 'T3010');
    expect(modeleFinancierParCode('sycebnl').nomCourt, 'SYCEBNL');
  });

  test('lecture session Canada, connexion puis actualisation', () {
    final connexion = Church.fromJson({
      'id': '1',
      'code': 'ESC-0304',
      'name': 'CP CANADA',
      'status': 'active',
      'pays': 'CA',
      'country': 'Canada',
      'modele_financier': 'canada_t3010',
      'pays_facturation_iso': 'CA',
    });
    final actualisation = Church.fromJson({
      'id': '1',
      'code': 'ESC-0304',
      'name': 'CP CANADA',
      'status': 'active',
      'pays': 'CA',
      'country': 'Canada',
      'modele_financier': 'canada_t3010',
      'pays_facturation_iso': 'CA',
      'pays_facturation_date_effet': '2026-12-21',
    });
    final identite = Church.fromJson({
      'eglise_id': '1',
      'eglise_code': 'ESC-0304',
      'eglise_nom': 'CP CANADA',
      'statut': 'active',
      'pays': 'Canada',
      'pays_iso': 'CA',
      'modele_financier': 'canada_t3010',
    });
    for (final e in [connexion, actualisation, identite]) {
      expect(e.paysRapportIso, 'CA');
      expect(
        RapportVerrouilleMaquette.codeModelePourPays(
          e.paysRapportIso,
          e.modeleFinancier,
        ),
        'canada_t3010',
      );
    }
  });
  test('catalogue pays Europe Amériques Corée Japon', () {
    const attendus = {
      'BE': 'belgique_ipm',
      'DE': 'allemagne_kst1_gem',
      'ES': 'espagne_modelo_200',
      'IT': 'italie_redditi_enc',
      'NL': 'pays_bas_anbi_eglise',
      'MX': 'mexique_declaration_annuelle',
      'BR': 'bresil_ecf_sped',
      'AR': 'argentine_ganancias',
      'CL': 'chili_formulario_22_1945',
      'CO': 'colombie_formulario_110',
      'KR': 'coree_publication_reglement',
      'JP': 'japon_personne_morale_religieuse',
      'AU': 'australie_acnc_ais',
      'NZ': 'nouvelle_zelande_annual_return',
    };
    attendus.forEach((iso, code) {
      expect(modeleFinancierPropose(iso), code);
      final modele = modeleFinancierParCode(code);
      expect(modele.paysIso, iso);
      expect(modele.autorite, isNotEmpty);
      expect(modele.echeance, isNotEmpty);
      expect(modele.conditions, isNotEmpty);
      expect(modele.source, contains('https://'));
      expect(eglise(modele: code).paysRapportIso, iso);
    });
    expect(modeleFinancierPropose('ZZ'), 'generique');
    expect(isoDepuisNomPays('Corée du Sud'), 'KR');
    expect(isoDepuisNomPays('Japon'), 'JP');
  });
  test('échéances déterministes seulement', () {
    expect(
      modeleFinancierParCode('canada_t3010').echeanceDepot(2026, paysIso: 'CA'),
      DateTime(2027, 6, 30),
    );
    expect(
      modeleFinancierParCode('sycebnl').echeanceDepot(2026, paysIso: 'CI'),
      DateTime(2027, 5, 30),
    );
    expect(
      modeleFinancierParCode('sycebnl').echeanceDepot(2026, paysIso: 'SN'),
      isNull,
    );
    expect(
      modeleFinancierParCode('france_comptes')
          .echeanceDepot(2026, paysIso: 'FR'),
      isNull,
    );
    expect(modeleFinancierParCode('generique').echeanceDepot(2026), isNull);
  });
  testWidgets('Japon rapport structuré 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: RapportVerrouilleMaquette(
              paysIso: 'JP',
              exercice: 2026,
              aujourdHui: DateTime(2026, 12, 21),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Japon, personne morale'), findsOneWidget);
    expect(find.text('Dépôt avant 30 avril 2027 · 130 jours'), findsOneWidget);
    expect(find.textContaining('Conditions'), findsNothing);
    expect(find.textContaining('Champs'), findsNothing);
    expect(find.textContaining('Dépôt officiel'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Finances drapeau CI SYCEBNL 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: RapportVerrouilleMaquette(
              paysIso: eglise(country: 'Côte d’Ivoire').paysRapportIso,
              exercice: 2026,
              aujourdHui: DateTime(2026, 12, 21),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Côte d’Ivoire, SYCEBNL'), findsOneWidget);
    expect(find.text('Dépôt avant 30 mai 2027 · 160 jours'), findsOneWidget);
    expect(find.bySemanticsLabel('Drapeau CI'), findsOneWidget);
  });
  testWidgets('Canada déposé, décompte arrêté', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          backgroundColor: PaletteEsc.blanc,
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: RapportVerrouilleMaquette(
              paysIso: 'CA',
              exercice: 2026,
              aujourdHui: DateTime(2026, 12, 21),
              rapportDepose: true,
              deposeLe: '2027-06-15',
            ),
          ),
        ),
      ),
    );
    expect(find.text('Rapport déposé le 15 juin 2027'), findsOneWidget);
    expect(find.textContaining('191 jours'), findsNothing);
    expect(find.textContaining('Dépôt avant'), findsNothing);
  });
  testWidgets('Canada T3010 verrouillé 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          backgroundColor: PaletteEsc.blanc,
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: RapportVerrouilleMaquette(
              paysIso: 'CA',
              modeleCode: 'sycebnl',
              exercice: 2026,
              aujourdHui: DateTime(2026, 12, 21),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Canada, T3010'), findsOneWidget);
    expect(find.textContaining('SYCEBNL'), findsNothing);
    expect(RapportVerrouilleMaquette.nomCourtModele('CA'), 'T3010');
    expect(RapportVerrouilleMaquette.nomCourtModele('CI'), 'SYCEBNL');
    expect(modeleFinancierPropose('SN'), 'generique');
    expect(find.text('Dépôt avant 30 juin 2027 · 191 jours'), findsOneWidget);
    expect(find.textContaining('SYCEBNL'), findsNothing);
    expect(find.textContaining('générique'), findsNothing);
    // Drapeau Canada dessiné, aucun émoji, fond blanc pur.
    expect(find.byType(DrapeauPays), findsOneWidget);
    expect(find.bySemanticsLabel('Drapeau CA'), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, const Color(0xFFFFFFFF));
    expect(PaletteEsc.blanc, const Color(0xFFFFFFFF));
    expect(tester.takeException(), isNull);
  });

  testWidgets('drapeaux dessinés chaque pays modèle', (tester) async {
    const pays = [
      'CA',
      'CI',
      'FR',
      'GB',
      'US',
      'SN',
      'ML',
      'BF',
      'NE',
      'TG',
      'BJ',
      'GW',
      'BE',
      'CH',
      'DE',
      'ES',
      'IT',
      'PT',
      'NL',
      'IE',
      'AT',
      'PL',
      'RO',
      'GR',
      'SE',
      'NO',
      'DK',
      'FI',
      'MX',
      'BR',
      'AR',
      'CL',
      'CO',
      'PE',
      'DO',
      'HT',
      'KR',
      'JP',
      'PH',
      'ID',
      'IN',
      'AU',
      'NZ',
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          backgroundColor: PaletteEsc.blanc,
          body: Wrap(children: [for (final iso in pays) DrapeauPays(iso: iso)]),
        ),
      ),
    );
    expect(find.byType(DrapeauPays), findsNWidgets(pays.length));
    for (final iso in pays) {
      expect(find.bySemanticsLabel('Drapeau $iso'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
