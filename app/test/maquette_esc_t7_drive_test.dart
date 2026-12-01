import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/confiance.dart';
import 'package:esystem_church/screens/sauvegarde_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// T7, maquette admin ESC (30 nov. 2026) : Google Drive dans l’écran
/// Sauvegardes — état connecté / non connecté, boutons présents,
/// envoi par sauvegarde. Aucun appel réseau, aucun appel à Google :
/// le faux service sert l’état Drive. Données EXEMPLE uniquement.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;

  @override
  Church? get church => DemoSeed().plateau;
}

Future<FauxApiService> _pomper(
    WidgetTester tester, Widget ecran) async {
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
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales()),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return api;
}

void main() {
  group('DriveStatut', () {
    test('parse un statut non connecté mais configuré', () {
      final statut = DriveStatut.fromJson(const {
        'configure': true,
        'connecte': false,
        'email': null,
        'dossier_id': null,
        'derniere_synchro_at': null,
      });
      expect(statut.etatLabel, 'Non connecté');
      expect(statut.connecte, isFalse);
    });

    test('parse un statut connecté avec e-mail et dernière synchro', () {
      final statut = DriveStatut.fromJson(const {
        'configure': true,
        'connecte': true,
        'email': 'eglise@exemple.com',
        'dossier_id': 'DOSSIER-EXEMPLE',
        'derniere_synchro_at': '2026-11-30T10:00:00Z',
      });
      expect(statut.etatLabel, 'Connecté');
      expect(statut.email, 'eglise@exemple.com');
      expect(statut.derniereSynchroAt, isNotNull);
    });

    test('parse un statut non configuré', () {
      const statut = DriveStatut(configure: false, connecte: false);
      expect(statut.etatLabel, 'Non configurée');
    });
  });

  group('SauvegardeScreen, section Google Drive', () {
    testWidgets('non connecté : bouton de connexion, pas de déconnexion',
        (tester) async {
      await _pomper(tester, const SauvegardeScreen());
      expect(find.text('Google Drive'), findsOneWidget);
      expect(find.text('Non connecté.'), findsOneWidget);
      expect(find.text('Connecter mon compte Google'), findsOneWidget);
      expect(find.text('Déconnecter'), findsNothing);
      expect(
          find.text(
              'Les identifiants Google se saisissent dans Render par la structure. Aucun secret n’est demandé ici.'),
          findsOneWidget);
      expect(find.text('Envoyer sur Drive'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'connecté : e-mail, dernière synchro, déconnexion et envoi par sauvegarde',
        (tester) async {
      final api = FauxApiService();
      api.driveStatut = DriveStatut(
        configure: true,
        connecte: true,
        email: 'eglise@exemple.com',
        dossierId: 'DOSSIER-EXEMPLE',
        derniereSynchroAt: DateTime.utc(2026, 11, 30, 10),
      );
      api.sauvegardesTest = [
        Sauvegarde(
          id: 'SVG-EXEMPLE-1',
          tailleOctets: 2048,
          empreinte: 'abc123',
          nbTables: 12,
          tables: const ['members'],
          statut: 'ok',
          createdAt: DateTime.utc(2026, 11, 30, 9),
        ),
      ];
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(home: SauvegardeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Connecté : eglise@exemple.com'), findsOneWidget);
      expect(find.textContaining('Dernière synchronisation :'),
          findsOneWidget);
      expect(find.text('Déconnecter'), findsOneWidget);
      expect(find.text('Connecter mon compte Google'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Envoyer sur Drive'), findsOneWidget);
      await tester.tap(find.text('Envoyer sur Drive'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.driveEnvoyees, ['SVG-EXEMPLE-1']);
      // Le rechargement garde la liste défilée : on remonte pour voir
      // le message de confirmation en haut de l’écran.
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sauvegarde envoyée sur Google Drive.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('non configuré : bouton de connexion désactivé',
        (tester) async {
      final api = FauxApiService();
      api.driveStatut = const DriveStatut(
        configure: false,
        connecte: false,
        message: 'La synchronisation Google Drive n’est pas configurée.',
      );
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(home: SauvegardeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Non configurée.'), findsOneWidget);
      final bouton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Connecter mon compte Google'));
      expect(bouton.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  });
}
