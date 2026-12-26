import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/login_screen.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/screens/offrir_abonnement_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/devise_abonnement.dart';
import 'package:esystem_church/utils/villes_pays.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/logo_app.dart';
import 'package:esystem_church/widgets/selecteur_indicatif_pays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot 3 reconstruction maquette exacte, 390 px.
/// Membre boutons touche 44 icône 22 en-tête fixe, Bible Livre
/// gauche Chapitre droite outils icônes Précédent Suivant mots
/// sans flèche, entrée vitrine logo transparent intact.
class _Etat extends AppState {
  _Etat(this._api, {this.admin = false});

  final bool admin;

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'membre-test',
    fullName: 'Awa Koné',
    email: 'awa@test.ci',
  );

  @override
  String get roleLabel => 'Membre';

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => true;
}

/// Bible en mémoire pour capture et test, aucun asset chargé.
/// Canon court, versets EXEMPLE, Genèse 1:1 réel Louis Segond.
class ApiBibleMemoire extends FauxApiService {
  static const _canon = <LivreBible>[
    LivreBible(code: 'GEN', nom: 'Genèse', testament: 'ancien', chapitres: 50),
    LivreBible(
      code: 'PSA',
      nom: 'Psaumes',
      testament: 'ancien',
      chapitres: 150,
    ),
    LivreBible(
      code: 'PRO',
      nom: 'Proverbes',
      testament: 'ancien',
      chapitres: 31,
    ),
    LivreBible(
      code: 'MAT',
      nom: 'Matthieu',
      testament: 'nouveau',
      chapitres: 28,
    ),
    LivreBible(code: 'JHN', nom: 'Jean', testament: 'nouveau', chapitres: 21),
  ];

  @override
  Future<List<VersionBible>> getVersionsBible() async => const [
    VersionBible(
      id: 'lsg1910',
      nom: 'Louis Segond 1910',
      langue: 'fr',
      livres: 66,
      versets: 31170,
    ),
    VersionBible(
      id: 'kjv',
      nom: 'King James Version',
      langue: 'en',
      livres: 66,
      versets: 31102,
    ),
  ];

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async =>
      List.unmodifiable(_canon);

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async {
    final livre = _canon.firstWhere((l) => l.code == code);
    return ChapitreBible(
      livre: livre.nom,
      code: code,
      chapitre: chapitre,
      chapitres: livre.chapitres,
      versets: [
        for (var n = 1; n <= 12; n++)
          VersetBible(
            numero: n,
            texte:
                code == 'GEN' && chapitre == 1 && n == 1
                    ? 'Au commencement, Dieu créa les cieux et la terre.'
                    : 'Verset EXEMPLE $code $chapitre:$n.',
          ),
      ],
    );
  }
}

Future<FauxApiService> _apiMembre(WidgetTester tester) async {
  final api = ApiBibleMemoire();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.membreEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran, AppState etat) async {
  tester.view.physicalSize = const Size(390, 844);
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

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  test('pays villes drapeau devise, exemples maquette', () {
    expect(drapeauPays('CI'), isNotEmpty);
    expect(villesPourPays('FR'), contains('Paris'));
    expect(villesPourPays('CA'), contains('Montréal'));
    expect(indicatifParIso('FR').indicatif, '+33');
    expect(indicatifParIso('CA').indicatif, '+1');
  });

  testWidgets('entrée vitrine logo intact, trois entrées, 390px', (
    tester,
  ) async {
    final api = FauxApiService();
    await _pomper(tester, const LoginScreen(), _Etat(api));
    expect(find.byType(LogoApp), findsOneWidget);
    final logo = tester.widget<Image>(
      find.descendant(of: find.byType(LogoApp), matching: find.byType(Image)),
    );
    expect(logo.fit, BoxFit.contain);
    expect(find.text('e-System Church'), findsOneWidget);
    expect(find.text('Essai gratuit, 30 jours, sans carte'), findsOneWidget);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Créer une organisation'), findsOneWidget);
    expect(find.text('Rejoindre avec un code'), findsOneWidget);
    // Aucun doublon mot de passe oublié sur la vitrine.
    expect(find.text('Mot de passe oublié'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('membre en-tête fixe, touche 44, notifications, 390px', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    await _pomper(tester, const FideleShell(), _Etat(api));
    expect(find.byType(MaquetteEntete), findsOneWidget);
    expect(find.text('Temple Shalom'), findsWidgets);
    // Rendez-vous vit dans le Menu, pas en en-tête fidèle.
    expect(find.byTooltip('Rendez-vous'), findsNothing);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    final bouton = tester.getSize(find.byTooltip('Notifications'));
    expect(bouton.width, greaterThanOrEqualTo(44));
    expect(bouton.height, greaterThanOrEqualTo(44));
    // En-tête fixe, il reste après défilement du contenu.
    final avant = tester.getTopLeft(find.byType(MaquetteEntete));
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getTopLeft(find.byType(MaquetteEntete)), avant);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bible livre gauche chapitre droite outils icônes seules, 390px',
    (tester) async {
      final api = await _apiMembre(tester);
      await _pomper(
        tester,
        const Scaffold(body: BibleFideleScreen()),
        _Etat(api),
      );
      final livre = tester.getRect(find.byKey(const Key('selecteur-livre')));
      final chapitre = tester.getRect(
        find.byKey(const Key('selecteur-chapitre')),
      );
      expect(livre.left, lessThan(chapitre.left));
      expect(livre.width, greaterThan(chapitre.width));
      for (final outil in [
        'recherche',
        'favoris',
        'plan',
        'strong',
        'dico',
        'ecole',
        'quiz',
        'notes',
      ]) {
        expect(find.byKey(Key('outil-bible-$outil')), findsOneWidget);
      }
      expect(find.byKey(const Key('outil-bible-ecouter')), findsNothing);
      expect(find.byKey(const Key('audio-flottant-bible')), findsOneWidget);
      // Barre outils icônes seules, aucune écriture. Audio flottant
      // smart seul libellé, Écouter.
      expect(find.text('Recherche'), findsNothing);
      expect(find.text('Favoris'), findsNothing);
      expect(find.text('Écouter'), findsOneWidget);
      // Aucune recherche permanente, aucun titre Bible noyé.
      expect(find.byKey(const Key('recherche-passages')), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Suivant'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Précédent'), findsOneWidget);
      expect(find.text('Suivant'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('un imprimer bleu, petit enregistrer, touche 44, 390px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          appBar: AppBar(
            title: const Text('Cartes'),
            actions: [
              BoutonEnregistrerPetit(onPressed: () {}),
              const SizedBox(width: 6),
              BoutonImprimer(onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(BoutonImprimer), findsOneWidget);
    expect(find.byType(BoutonEnregistrerPetit), findsOneWidget);
    expect(tester.getSize(find.byType(BoutonImprimer)), const Size(44, 44));
    expect(
      tester.getSize(find.byType(BoutonEnregistrerPetit)),
      const Size(44, 44),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'fiche membre avatar centré entier, une photo, fond blanc, 390px',
    (tester) async {
      final api = await _apiMembre(tester);
      const membre = Member(
        id: 'm-me',
        matricule: 'ESC-0002',
        fullName: 'Mel Emmanuel',
        status: 'actif',
      );
      await _pomper(
        tester,
        const MemberDetailScreen(member: membre),
        _Etat(api, admin: true),
      );
      expect(find.text('ME'), findsOneWidget);
      final avatar = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.minWidth == 72 &&
            w.constraints?.minHeight == 72,
      );
      expect(avatar, findsOneWidget);
      final avatarRect = tester.getRect(avatar);
      final initiales = tester.getRect(find.text('ME'));
      final nom = tester.getRect(find.text('Mel Emmanuel'));
      expect(avatarRect.width, 72);
      expect(avatarRect.height, 72);
      expect(initiales.center.dx, closeTo(avatarRect.center.dx, 1));
      expect(avatarRect.left, lessThan(nom.left));
      // Une seule photo, aucun doublon compléter le profil.
      expect(find.text('Compléter le profil'), findsNothing);
      // Fond blanc, aucun gris lourd.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, PaletteEsc.surface);
      // QR et modification présents même écran, ordre Axel.
      expect(find.text('Code QR'), findsOneWidget);
      expect(find.text('Modifier'), findsOneWidget);
      expect(tester.getSize(find.text('Mel Emmanuel')).height, greaterThan(0));
      expect(find.byType(BoutonPrincipalBas), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('devise verrouillée au pays inscription, aucun choix libre', () {
    expect(deviseVerrouillee(paysIso: 'CA', deviseStockee: 'FCFA'), 'CAD');
    expect(deviseVerrouillee(paysIso: 'FR', deviseStockee: 'CAD'), 'EUR');
    expect(deviseVerrouillee(paysIso: 'CI'), 'FCFA');
    expect(codeIsoDevise('FCFA', paysIso: 'CI'), 'XOF');
    expect(codeIsoDevise('FCFA', paysIso: 'CM'), 'XAF');
    expect(convertirFcfa(200000, 0.0024), 480.0);
    expect(formatMontantDevise(480, 'CAD'), '480 CAD');
    expect(
      ligneFactureDevise({'devise': 'CAD', 'montant_devise': 480}),
      '480 CAD',
    );
    expect(ligneFactureDevise({'montant_fcfa': 200000}), isNull);
    expect(
      ligneRecuCad({'moyen_paiement': 'PayPal', 'montant_recu_cad': 465.5}),
      'Reçu PayPal : 465,50 CAD',
    );
    expect(
      ligneRecuCad({'moyen_paiement': 'Wave', 'montant_recu_cad': 465.5}),
      isNull,
    );
  });

  testWidgets('Sermon vivant accès rapide accueil membre, une porte, 390px', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    await _pomper(tester, const FideleShell(), _Etat(api));
    await tester.scrollUntilVisible(
      find.text('Sermon vivant'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sermon vivant'), findsOneWidget);
    await tester.tap(find.text('Sermon vivant'));
    await tester.pumpAndSettle();
    expect(find.text('Sermon vivant'), findsWidgets);
    await tester.dragUntilVisible(
      find.text('Enregistrer'),
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offrir abonnement mère, feuille Paiement, reçu immédiat, 390px', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    api.offrirMere = {
      ...api.offrirMere,
      'est_annexe': true,
      'eglise_cible_nom': 'Église Mère Shalom',
      'eglise_mere_nom': 'Église Mère Shalom',
      'pays': 'CI',
      'date_expiration_mere': '2027-01-01',
    };
    await _pomper(tester, const OffrirAbonnementScreen(), _Etat(api));
    expect(find.text('Pour Église Mère Shalom'), findsOneWidget);
    expect(find.text('1 an'), findsOneWidget);
    expect(find.text('3 ans'), findsOneWidget);
    expect(find.text('10 ans'), findsOneWidget);
    expect(find.textContaining('200 000 FCFA · 456,60 CAD'), findsOneWidget);
    expect(find.text('Tarifs verrouillés au paiement.'), findsOneWidget);
    await tester.tap(find.text('3 ans'));
    await tester.pump();
    expect(find.textContaining('540 000 FCFA · 1 232,82 CAD'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Payer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Payer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('Paiement sécurisé'), findsOneWidget);
    expect(find.textContaining('4242'), findsOneWidget);
    expect(find.text('Autre carte'), findsOneWidget);
    expect(find.text('Reçu immédiat'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Reçu donateur'), findsOneWidget);
    expect(find.textContaining('DON-2026-TEST01'), findsOneWidget);
    expect(find.textContaining('payé, activation immédiate'), findsOneWidget);
    expect(api.derniereCarteId, 'carte-1');
    expect(api.derniereDureePaypal, 3);
    expect(api.dernierApercuToken, 'apercu-test-offrir');
    expect(api.derniereFactureOffrir, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inscription église Ton nom Pasteur Principal, 390px', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    await _pomper(tester, const RegisterScreen(), _Etat(api));
    await tester.scrollUntilVisible(
      find.text('Pasteur Principal'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pasteur Principal'), findsOneWidget);
    expect(find.text('Pasteur Principal'), findsOneWidget);
    expect(find.text('Nom complet'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
