import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/compte_lot7_screens.dart';
import 'package:esystem_church/screens/messagerie_conversation_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 7. Profil modifiable, suppression de
/// compte, blocage, retraits finaux, à 390 px.
/// Données EXEMPLE uniquement, jamais réelles.
class _EtatLot7 extends AppState {
  _EtatLot7(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => DemoSeed().plateau;

  @override
  AppUser? get user => const AppUser(
    id: 'fidele-exemple',
    email: 'fidele@example.ci',
    fullName: 'Fidèle Exemple',
  );

  @override
  bool get isAdmin => false;

  @override
  bool get isMembre => true;
}

Future<FauxApiService> _apiConnectee(WidgetTester tester, String email) async {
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
  double hauteur = 1600,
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
}

void _sansFlottant(WidgetTester tester) {
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  group('Compte fidèle à 390 px', () {
    testWidgets('paramètres six entrées, aucun profil', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const ParametresFideleScreen(), _EtatLot7(api));
      expect(find.text('Paramètres'), findsWidgets);
      expect(find.text('Verrouillage de sécurité'), findsOneWidget);
      expect(find.text('Double authentification'), findsOneWidget);
      expect(find.text('Rôles et responsables'), findsNothing);
      expect(find.text('Carte de paiement'), findsOneWidget);
      expect(find.text('Sauvegarde'), findsOneWidget);
      expect(find.text('Supprimer mon compte'), findsOneWidget);
      expect(find.text('À propos'), findsOneWidget);
      expect(find.text('Langue'), findsOneWidget);
      expect(find.text('Se déconnecter'), findsOneWidget);
      expect(find.text('Modifier mon profil'), findsNothing);
      expect(find.text('Profil'), findsNothing);
      await tester.tap(find.text('Verrouillage de sécurité'));
      await tester.pumpAndSettle();
      expect(find.text('Mot de passe'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('suppression visible, mot de passe exigé', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const SupprimerCompteScreen(), _EtatLot7(api));
      expect(find.textContaining('Compte personnel distinct.'), findsOneWidget);
      await tester.tap(find.text('Supprimer mon compte').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Entrez votre mot de passe.'), findsOneWidget);
      expect(api.compteSupprime, isFalse);
      _sansFlottant(tester);
    });

    testWidgets('liste des bloqués, déblocage', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await tester.runAsync(() => api.bloquerMembre('demo-m-002'));
      await _pomper(tester, const UtilisateursBloquesScreen(), _EtatLot7(api));
      expect(find.text('Koffi Yao'), findsOneWidget);
      await tester.tap(find.text('Débloquer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aucun utilisateur bloqué'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('conversation directe, bloquer aux trois points', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      final conversation = await tester.runAsync(
        () => api.creerConversationMessagerie(
          type: 'directe',
          participantMemberIds: const ['demo-m-002'],
        ),
      );
      await _pomper(
        tester,
        MessagerieConversationScreen(
          conversation: conversation!,
          titre: 'Koffi Yao',
        ),
        _EtatLot7(api),
      );
      await tester.tap(find.byTooltip('Plus d’actions'));
      await tester.pumpAndSettle();
      expect(find.text('Signaler'), findsOneWidget);
      expect(find.text('Bloquer Koffi Yao'), findsOneWidget);
      expect(find.text('Utilisateurs bloqués'), findsOneWidget);
      await tester.tap(find.text('Bloquer Koffi Yao'));
      await tester.pumpAndSettle();
      expect(find.text('Bloquer la conversation'), findsOneWidget);
      await tester.tap(find.text('Bloquer la conversation'));
      await tester.pumpAndSettle();
      final bloques = await tester.runAsync(() => api.getUtilisateursBloques());
      expect(bloques!.map((b) => b.memberId), ['demo-m-002']);
      _sansFlottant(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 300));
    });
  });

  group('Retraits finaux lot 7', () {
    test('écrans morts supprimés, aucun appel vivant', () {
      // Les 10 fichiers supprimés par la refonte. La poussée par
      // instantané ne supprime rien côté distant, ce test garde la
      // suppression complète, écrans et tiroirs.
      for (final fichier in [
        'modules_screen.dart',
        'campagnes_screen.dart',
        'medias_screen.dart',
        'evenements_vie_screen.dart',
        'consultations_screen.dart',
        'qualite_bascule_screen.dart',
        'whatsapp_screen.dart',
        'finances_completes_screen.dart',
      ]) {
        expect(
          File('lib/screens/$fichier').existsSync(),
          isFalse,
          reason: fichier,
        );
      }
      for (final fichier in ['short_drawer.dart', 'tiroir_fidele.dart']) {
        expect(
          File('lib/widgets/$fichier').existsSync(),
          isFalse,
          reason: fichier,
        );
      }
      final sources = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      for (final classe in [
        'ModulesScreen',
        'CampagnesScreen',
        'MediasScreen',
        'EvenementsVieScreen',
        'ConsultationsScreen',
        'QualiteBasculeScreen',
        'WhatsappScreen',
        'ContenuFinancesCompletes',
        'TiroirCourt',
        'TiroirFidele',
      ]) {
        expect(sources.contains(classe), isFalse, reason: classe);
      }
      // Aucun bouton flottant vivant, aucun hamburger.
      expect(sources.contains('FloatingActionButton.extended'), isFalse);
      expect(RegExp(r'Icons\.menu(?![\w])').hasMatch(sources), isFalse);
      // Aucune ancienne couleur littérale.
      for (final couleur in [
        'Colors.green',
        'Colors.orange',
        'Colors.amber',
        'Colors.purple',
        'Colors.yellow',
      ]) {
        expect(sources.contains(couleur), isFalse, reason: couleur);
      }
    });

    test('conversation modèle, autre participant résolu', () {
      const conversation = ConversationMessagerie(
        id: 'c1',
        type: 'directe',
        participants: [
          ParticipantConversation(memberId: 'm1', fullName: 'Awa'),
          ParticipantConversation(memberId: 'm2', fullName: 'Koffi'),
        ],
        monMemberId: 'm1',
        autreBloque: true,
      );
      expect(conversation.autreParticipant?.fullName, 'Koffi');
      expect(conversation.autreBloque, isTrue);
    });
  });
}
