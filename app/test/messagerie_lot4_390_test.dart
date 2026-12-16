import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/messagerie_conversation_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/widgets/bouton_messagerie_entete.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/messagerie_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot 4 maquette exacte, messagerie à 390 px.
///
/// Disposition de référence, identité blanc et bleu e-System.
/// Liste en cartes rayon 12, avatar rayon 20, bande titre 20,
/// conversation avatar rayon 18, bulles rayon 16, saisie rayon 24,
/// boutons touche 44 icône 22, retour en mot sans chevron.
/// Blocage et signalement gardent les fonctions serveur e-System.
/// Captures de comparaison dans test/goldens, assertion golden.
/// Lot 3, polices réelles chargées par flutter_test_config,
/// tolérance raster du comparateur pour l'horodatage.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;
}

Future<FauxApiService> _apiConnectee(
  WidgetTester tester, [
  String email = DemoAccounts.adminEmail,
]) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _pomper390(
  WidgetTester tester,
  FauxApiService api,
  Widget ecran,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('390 liste, cartes, bande, filtres, capture', (tester) async {
    final api = await _apiConnectee(tester);
    await tester.runAsync(() async {
      final directe = await api.creerConversationMessagerie(
        type: 'directe',
        participantMemberIds: ['demo-m-002'],
      );
      await api.envoyerMessageConversation(
        directe.id,
        content: 'Bonjour, la réunion de samedi est confirmée.',
      );
      final groupe = await api.creerConversationMessagerie(
        type: 'groupe_departement',
        title: 'Chorale',
        participantMemberIds: ['demo-m-002'],
      );
      await api.envoyerMessageConversation(
        groupe.id,
        content: 'Répétition jeudi à 18 h.',
      );
    });
    await _pomper390(tester, api, const MessagerieListeScreen());

    expect(find.text('Messagerie'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('Retour'), findsOneWidget);
    for (final filtre in [
      'Toutes',
      'Non lues',
      'Directes',
      'Groupes',
      'Pastorale',
    ]) {
      expect(find.text(filtre), findsOneWidget);
    }
    // Lignes verre maquette, plus de Card ancienne.
    expect(find.byType(Card), findsNothing);
    expect(find.byType(VerreMessagerie), findsNWidgets(2));
    final verre = tester.widget<VerreMessagerie>(
      find.byType(VerreMessagerie).first,
    );
    expect(verre.rayon, 16);
    expect(find.byType(BackdropFilter), findsWidgets);
    final avatar = tester.widget<AvatarMessagerie>(
      find.byType(AvatarMessagerie).first,
    );
    expect(avatar.radius, 20);
    // Boutons de bande, touche 44.
    expect(find.byTooltip('Modération'), findsNothing);
    for (final tooltip in ['Plus d’actions', 'Nouveau message']) {
      final taille = tester.getSize(find.byTooltip(tooltip));
      expect(taille.width, 44, reason: tooltip);
      expect(taille.height, 44, reason: tooltip);
    }
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/messagerie_liste_390.png'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('390 conversation, en-tête, bulles, saisie, capture', (
    tester,
  ) async {
    final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
    late ConversationMessagerie conversation;
    await tester.runAsync(() async {
      conversation = await api.creerConversationMessagerie(
        type: 'directe',
        participantMemberIds: ['demo-m-002'],
      );
      await api.envoyerMessageConversation(
        conversation.id,
        content: 'Bonjour, merci pour le programme de dimanche.',
      );
    });
    await _pomper390(
      tester,
      api,
      MessagerieConversationScreen(
        conversation: conversation,
        titre: 'Koffi Yao',
        monMembreId: conversation.monMemberId,
      ),
    );

    expect(find.text('Koffi Yao'), findsOneWidget);
    expect(find.text('Directe'), findsOneWidget);
    expect(find.text('Retour'), findsOneWidget);
    expect(
      find.text('Bonjour, merci pour le programme de dimanche.'),
      findsOneWidget,
    );
    final avatar = tester.widget<AvatarMessagerie>(
      find.byType(AvatarMessagerie),
    );
    expect(avatar.radius, 18);
    for (final tooltip in ['Plus d’actions', 'Envoyer']) {
      final taille = tester.getSize(find.byTooltip(tooltip));
      expect(taille.width, 44, reason: tooltip);
      expect(taille.height, 44, reason: tooltip);
    }
    // Ma bulle, fond bleu e-System, rayon 16.
    final bulles =
        tester
            .widgetList<Container>(find.byType(Container))
            .where((c) => c.decoration is BoxDecoration)
            .map((c) => c.decoration! as BoxDecoration)
            .where((d) => d.borderRadius == BorderRadius.circular(16))
            .toList();
    expect(bulles, isNotEmpty);
    expect(bulles.first.color, PaletteEsc.bleu);
    // Saisie rayon 24.
    final champ = tester.widget<TextField>(find.byType(TextField));
    final bordure = champ.decoration!.enabledBorder! as OutlineInputBorder;
    expect(bordure.borderRadius, BorderRadius.circular(24));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/messagerie_conversation_390.png'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('390 blocage, bloquer puis débloquer depuis le menu', (
    tester,
  ) async {
    final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
    late ConversationMessagerie conversation;
    await tester.runAsync(() async {
      conversation = await api.creerConversationMessagerie(
        type: 'directe',
        participantMemberIds: ['demo-m-002'],
      );
    });
    await _pomper390(
      tester,
      api,
      MessagerieConversationScreen(
        conversation: conversation,
        titre: 'Koffi Yao',
        monMembreId: conversation.monMemberId,
      ),
    );

    await tester.tap(find.byTooltip('Plus d’actions'));
    await tester.pumpAndSettle();
    expect(find.text('Conversation'), findsOneWidget);
    expect(find.text('Signaler'), findsOneWidget);
    expect(find.text('Bloquer Koffi Yao'), findsOneWidget);
    expect(find.text('Utilisateurs bloqués'), findsOneWidget);
    expect(find.text('Retour'), findsNWidgets(2));

    await tester.tap(find.text('Bloquer Koffi Yao'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquer la conversation'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Koffi Yao est bloqué.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));

    await tester.tap(find.byTooltip('Plus d’actions'));
    await tester.pumpAndSettle();
    expect(find.text('Débloquer Koffi Yao'), findsOneWidget);
    await tester.tap(find.text('Débloquer Koffi Yao'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Koffi Yao est débloqué.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/messagerie_blocage_390.png'),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('vraie bulle messagerie, badge non lus, en-tête admin', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: EnTeteEsc(
            nom: 'Église Exemple',
            messagesNonLus: 3,
            onMessagerie: () {},
            onNotifications: () {},
            onRecherche: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    final icones =
        tester
            .widgetList<IconeLucide>(find.byType(IconeLucide))
            .map((i) => i.nom)
            .toList();
    expect(icones, contains('messenger'));
    expect(icones, isNot(contains('message-circle')));
    expect(find.text('3'), findsOneWidget);
    expect(find.byTooltip('Messagerie'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BoutonMessagerieEnTete(nonLus: 0, onPressed: _rien),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0'), findsNothing);
  });

  test('onglet membre et liste, vraie bulle jamais générique', () {
    final shell = File('lib/screens/fidele_shell.dart').readAsStringSync();
    expect(shell, contains("nom: 'messenger'"));
    expect(shell, isNot(contains("nom: 'message-circle'")));
    final liste =
        File('lib/screens/messagerie_liste_screen.dart').readAsStringSync();
    expect(liste, contains("'messenger'"));
    expect(liste, isNot(contains("'message-circle'")));
  });
}

void _rien() {}
