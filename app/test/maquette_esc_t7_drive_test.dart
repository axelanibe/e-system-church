import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/confiance.dart';
import 'package:esystem_church/screens/sauvegarde_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// T7, maquette admin ESC (30 nov. 2026) : Google Drive dans l’écran
/// Sauvegardes — état connecté / non connecté, boutons présents,
/// envoi par sauvegarde. Aucun appel réseau, aucun appel à Google :
/// le faux service sert l’état Drive. Données EXEMPLE uniquement.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.admin = true, this.tutelle = false});

  final ApiService _api;
  final bool admin;
  final bool tutelle;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => admin;

  @override
  AppUser? get user => const AppUser(
        id: 'utilisateur-exemple',
        fullName: 'Membre EXEMPLE',
        email: 'membre@exemple.com',
      );

  @override
  Church? get church {
    final plateau = DemoSeed().plateau;
    if (!tutelle) return plateau;
    return Church(
      id: 'eglise-tutelle-exemple',
      code: 'ESC-EXEMPLE',
      name: 'Église tutelle EXEMPLE',
      parentChurchId: plateau.id,
      status: 'active',
    );
  }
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
  final stockage = <String, String>{};
  setUp(() {
    stockage.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (appel) async {
        final args = appel.arguments as Map?;
        final cle = args?['key'] as String?;
        if (appel.method == 'read') return stockage[cle];
        if (appel.method == 'write') {
          stockage[cle!] = args!['value'] as String;
        }
        if (appel.method == 'delete') stockage.remove(cle);
        if (appel.method == 'readAll') return Map<String, String>.from(stockage);
        return null;
      },
    );
  });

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
      expect(statut.etatLabel, 'Non branché');
    });
  });

  group('SauvegardeScreen, section Google Drive', () {
    testWidgets('non connecté : bouton de connexion, pas de déconnexion',
        (tester) async {
      await _pomper(tester, const SauvegardeScreen());
      expect(find.text('Google Drive'), findsOneWidget);
      expect(find.text('Non connecté.'), findsOneWidget);
      expect(find.text('Connecter mon compte Google'), findsOneWidget);
      expect(find.text('Déconnecter Drive'), findsNothing);
      expect(
          find.textContaining('Les identifiants Google'),
          findsNothing);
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
      expect(find.text('Connecter mon compte Google'), findsNothing);
      await tester.scrollUntilVisible(find.text('Envoyer sur Drive'), 300);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Envoyer sur Drive'), findsOneWidget);
      await tester.tap(find.text('Envoyer sur Drive'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.driveEnvoyees, ['SVG-EXEMPLE-1']);
      expect(find.text('Exporter'), findsOneWidget);
      expect(find.text('Importer une sauvegarde'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Déconnecter Drive'), 300);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Déconnecter Drive'), findsOneWidget);
      // Le rechargement garde la liste défilée : on remonte pour voir
      // le message de confirmation en haut de l’écran.
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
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
      expect(find.text('Drive plateforme non branché. Sauvegarde locale disponible.'), findsOneWidget);
      expect(find.text('Non configurée.'), findsNothing);
      expect(
        find.widgetWithText(FilledButton, 'Connecter mon compte Google'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    Future<void> pomperRole(
      WidgetTester tester,
      FauxApiService api, {
      bool admin = true,
      bool tutelle = false,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
              value: _EtatFaux(api, admin: admin, tutelle: tutelle),
            ),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.theme,
            home: SauvegardeScreen(key: UniqueKey()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    DriveStatut statutConnecte({String? erreur}) => DriveStatut(
          configure: true,
          connecte: true,
          email: 'compte@exemple.com',
          dossierId: 'DOSSIER-EXEMPLE',
          dossierNom: 'e-System Church',
          derniereSynchroAt: DateTime.utc(2026, 12, 17, 6),
          derniereTentativeAt: DateTime.utc(2026, 12, 17, 6),
          dernierStatut: erreur == null ? 'reussie' : 'echouee',
          derniereErreur: erreur,
          sauvegardeFrequence: 'hebdomadaire',
          sauvegardeHeure: '06:00',
        );

    testWidgets('mère tutelle membre, contenus isolés et captures 390',
        (tester) async {
      final mere = FauxApiService()..driveStatut = statutConnecte();
      await pomperRole(tester, mere);
      expect(find.text('Église mère, compte propre'), findsOneWidget);
      expect(find.text('Membres, finances, cultes, documents'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/drive_mere_390.png'),
      );

      final tutelle = FauxApiService()..driveStatut = statutConnecte();
      await pomperRole(tester, tutelle, tutelle: true);
      expect(find.text('Église tutelle, compte propre séparé'), findsOneWidget);
      expect(find.text('Données tutelle seulement, mère invisible'),
          findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/drive_tutelle_390.png'),
      );

      final membre = FauxApiService()
        ..drivePersonnelStatut = statutConnecte();
      await pomperRole(tester, membre, admin: false);
      expect(find.text('Membre, données personnelles seulement'),
          findsOneWidget);
      expect(find.text('Notes, journal, préférences personnelles'),
          findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/drive_membre_390.png'),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('membre sauvegarde, préférence et restauration confirmée',
        (tester) async {
      final api = FauxApiService()
        ..drivePersonnelStatut = statutConnecte()
        ..driveFichiersPersonnelTest = [
          DriveFichier(
            id: 'fichier-personnel-exemple',
            nom: 'personnel-exemple.json',
            createdAt: DateTime.utc(2026, 12, 17, 6),
            tailleOctets: 512,
            type: 'personnel',
          ),
        ]
        ..drivePersonnelContenu = {
          'notes': <dynamic>[],
          'preferences': {'langue': 'fr'},
        };
      await pomperRole(tester, api, admin: false);
      await tester.tap(find.text('Sauvegarder maintenant'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.drivePersonnelContenu, isNotNull);
      expect(api.drivePersonnelContenu?['notes'], isList);

      await tester.drag(find.byType(ListView), const Offset(0, -260));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Quotidienne'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.drivePersonnelStatut.sauvegardeFrequence, 'quotidienne');

      await tester.scrollUntilVisible(
          find.text('Restaurer depuis Drive'), -300);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Restaurer depuis Drive'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Sauvegarde chiffrée').last);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'RESTAURER');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Restaurer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.driveRestaurationsPersonnel,
          ['fichier-personnel-exemple']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('erreur Drive visible, réessayer et capture 390',
        (tester) async {
      final api = FauxApiService()
        ..driveStatut = statutConnecte(erreur: 'Connexion expirée');
      await pomperRole(tester, api);
      expect(find.text('Connexion expirée'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.textContaining('GOOGLE_'), findsNothing);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/drive_erreurs_390.png'),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
