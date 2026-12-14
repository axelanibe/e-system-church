import 'dart:typed_data';

import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/screens/activites_screen.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/carte_programme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Activités à venir (V1, migration 039) : section fidèle sur l'accueil
/// (publiées à venir seulement, brouillons jamais visibles) et écran
/// admin (créer, modifier, publier et dépublier, supprimer).
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;
  @override
  String? get role => 'admin_eglise';
}

const _activitePubliee = Activite(
  id: 'test-act-publiee',
  titre: 'Sortie jeunesse EXEMPLE',
  description: 'Une sortie pour les jeunes de l’église.',
  dateHeure: '2027-01-16T09:00',
  lieu: 'Parc EXEMPLE',
  responsable: 'Responsable EXEMPLE',
  statut: 'publié',
);

const _activiteBrouillon = Activite(
  id: 'test-act-brouillon',
  titre: 'Formation EXEMPLE',
  dateHeure: '2027-01-23T18:30',
  lieu: 'Salle EXEMPLE',
  responsable: 'Formatrice EXEMPLE',
  statut: 'brouillon',
);

/// Activité telle que le serveur la renvoie : la date-heure arrive
/// avec le suffixe Z (TIMESTAMPTZ lue en UTC). L'heure saisie, 14:00
/// heure murale de l'église, doit s'afficher 14:00, pas 09:00 en heure
/// de l'Est (UTC−5).
const _activiteServeurUtc = Activite(
  id: 'test-act-serveur-utc',
  titre: 'Visite EXEMPLE',
  dateHeure: '2026-11-25T14:00:00.000Z',
  lieu: 'Lieu EXEMPLE',
  responsable: 'Responsable EXEMPLE',
  statut: 'publié',
);

/// PNG 1x1 transparent, pour les aperçus photo des tests.
final _png1x1 = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

Future<FauxApiService> _connecter(
  WidgetTester tester, {
  String identifiant = DemoAccounts.membreEmail,
}) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: identifiant, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  // Pompes manuelles, pas pumpAndSettle : le compte à rebours de
  // Prochain culte tourne sur un minuteur périodique. La pompe de 3 s
  // laisse aussi finir le chargement différé des non lus de la
  // messagerie (latence de 120 ms), sinon un minuteur reste en
  // attente à la fin du test.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Démonte l'écran pompé : annule le minuteur périodique du compte
/// à rebours, sinon le test échoue (« Timer is still pending »).
Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Accueil fidèle : section Activités à venir', () {
    testWidgets('activité publiée affichée, brouillon caché', (tester) async {
      final api = await _connecter(tester);
      api.definirActivites([_activitePubliee, _activiteBrouillon]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Activités'), findsOneWidget);
      expect(find.text('Sortie jeunesse EXEMPLE'), findsOneWidget);
      // Le lieu s'affiche dans la même ligne que la date : on cherche
      // la ligne complète plutôt que le lieu seul.
      expect(find.textContaining('Parc EXEMPLE'), findsOneWidget);
      expect(find.text('Formation EXEMPLE'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('aucune activité publiée : état vide', (tester) async {
      final api = await _connecter(tester);
      api.definirActivites([_activiteBrouillon]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Activités'), findsOneWidget);
      expect(find.text('Aucune activité à venir.'), findsOneWidget);
      expect(find.text('Sortie jeunesse EXEMPLE'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('heure renvoyée en UTC affichée telle quelle, sans décalage', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirActivites([_activiteServeurUtc]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Visite EXEMPLE'), findsOneWidget);
      expect(find.textContaining('25/11/2026 14:00'), findsOneWidget);
      expect(find.textContaining('25/11/2026 09:00'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });
  });

  group('Écran admin : liste, publication, suppression', () {
    testWidgets('liste avec pastilles Publié et Brouillon', (tester) async {
      final api = await _connecter(
        tester,
        identifiant: DemoAccounts.adminEmail,
      );
      api.definirActivites([_activitePubliee, _activiteBrouillon]);
      await _pomper(tester, const ActivitesScreen(), api);
      expect(find.text('Activités à venir'), findsOneWidget);
      expect(find.text('Programmes publiés par l’église'), findsOneWidget);
      expect(find.text('Sortie jeunesse EXEMPLE'), findsOneWidget);
      expect(find.text('Formation EXEMPLE'), findsOneWidget);
      expect(find.text('sam. 16 janv. · 09h00'), findsOneWidget);
      expect(find.text('Prochaine activité dans'), findsOneWidget);
      expect(find.text('Publié'), findsOneWidget);
      expect(find.text('Brouillon'), findsOneWidget);
      // Création par l'icône + de la barre (maquette) : pas de bouton
      // en bas de liste.
      expect(find.byTooltip('Nouveau programme'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('publier un brouillon : pastille devient Publié', (
      tester,
    ) async {
      final api = await _connecter(
        tester,
        identifiant: DemoAccounts.adminEmail,
      );
      api.definirActivites([_activitePubliee, _activiteBrouillon]);
      await _pomper(tester, const ActivitesScreen(), api);
      expect(find.text('Brouillon'), findsOneWidget);
      await tester.ensureVisible(find.text(_activiteBrouillon.titre));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(_activiteBrouillon.titre));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('activite-trois-points')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Publier').last);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Brouillon'), findsNothing);
      expect(find.text('Publié'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('liste vide : état vide sans bouton de création', (
      tester,
    ) async {
      final api = await _connecter(
        tester,
        identifiant: DemoAccounts.adminEmail,
      );
      api.definirActivites([]);
      await _pomper(tester, const ActivitesScreen(), api);
      expect(find.text('Aucune activité.'), findsOneWidget);
      expect(
        find.text('Créez une sortie, une réunion ou une formation.'),
        findsOneWidget,
      );
      // La création passe par l'icône + de la barre, l'état vide n'a
      // plus de bouton.
      expect(find.byTooltip('Nouveau programme'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('liste admin : heure renvoyée en UTC affichée telle quelle', (
      tester,
    ) async {
      final api = await _connecter(
        tester,
        identifiant: DemoAccounts.adminEmail,
      );
      api.definirActivites([_activiteServeurUtc]);
      await _pomper(tester, const ActivitesScreen(), api);
      expect(find.text('Visite EXEMPLE'), findsOneWidget);
      expect(find.text('mer. 25 nov. · 14h00'), findsOneWidget);
      expect(find.textContaining('09h00'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('modale : titre Publier un programme et section Photo', (
      tester,
    ) async {
      final api = await _connecter(
        tester,
        identifiant: DemoAccounts.adminEmail,
      );
      api.definirActivites([]);
      await _pomper(tester, const ActivitesScreen(), api);
      await tester.tap(find.byTooltip('Nouveau programme'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Publier un programme'), findsOneWidget);
      expect(find.text('Photo'), findsOneWidget);
      expect(find.text('Ajouter une photo · 4 au plus'), findsOneWidget);
      expect(find.text('Publier le programme'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });
  });

  group('Photos de programme (migration 051)', () {
    testWidgets('aperçu, retrait, limite 4', (tester) async {
      var appels = 0;
      Future<PhotoProgramme?> choisir() async {
        appels++;
        return PhotoProgramme(bytes: _png1x1, nom: 'photo$appels.jpg');
      }

      var courantes = <PhotoProgramme>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SectionPhotosProgramme(
              photosInitiales: const [],
              onChoisir: choisir,
              onChanged: (photos) => courantes = photos,
            ),
          ),
        ),
      );
      // Une seule photo : son nom de fichier.
      await tester.tap(find.text('Ajouter une photo · 4 au plus'));
      await tester.pump();
      expect(find.text('photo1.jpg'), findsOneWidget);
      expect(courantes.length, 1);
      // Deux photos : libellés « Photo 1 sur 2 » et « Photo 2 sur 2 ».
      await tester.tap(find.text('Ajouter une photo · 4 au plus'));
      await tester.pump();
      expect(find.text('Photo 1 sur 2'), findsOneWidget);
      expect(find.text('Photo 2 sur 2'), findsOneWidget);
      expect(find.text('photo1.jpg'), findsNothing);
      expect(courantes.length, 2);
      // Retrait de la première : il ne reste que la deuxième, libellé nom.
      await tester.tap(find.byTooltip('Retirer').first);
      await tester.pump();
      expect(find.text('photo2.jpg'), findsOneWidget);
      expect(find.text('Photo 1 sur 2'), findsNothing);
      expect(courantes.length, 1);
      // Limite 4 : le bouton disparaît à 4 photos.
      await tester.tap(find.text('Ajouter une photo · 4 au plus'));
      await tester.pump();
      await tester.tap(find.text('Ajouter une photo · 4 au plus'));
      await tester.pump();
      await tester.tap(find.text('Ajouter une photo · 4 au plus'));
      await tester.pump();
      expect(find.text('Ajouter une photo · 4 au plus'), findsNothing);
      expect(find.text('Photo 1 sur 4'), findsOneWidget);
      expect(find.text('Photo 4 sur 4'), findsOneWidget);
      expect(courantes.length, 4);
      expect(tester.takeException(), isNull);
    });

    testWidgets('carte : photo affichée en haut quand elle existe', (
      tester,
    ) async {
      const activite = Activite(
        id: 'test-act-photo',
        titre: 'Veillée EXEMPLE',
        description: 'Une nuit de prière EXEMPLE.',
        dateHeure: '2027-01-16T19:00',
        lieu: 'Temple EXEMPLE',
        statut: 'publié',
        photos: ['/activites-photos/test.jpg'],
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CarteProgramme(
              activite: activite,
              urlPhoto: 'https://faux.local/activites-photos/test.jpg',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Veillée EXEMPLE'), findsOneWidget);
      expect(find.text('Une nuit de prière EXEMPLE.'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('carte : sans photo, aucune image', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CarteProgramme(activite: _activitePubliee)),
        ),
      );
      await tester.pump();
      expect(find.text('Sortie jeunesse EXEMPLE'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    test('faux service : téléversement et retrait de photo', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: 'demo1234',
      );
      final creee = await api.createActivite(
        titre: 'Sortie EXEMPLE',
        dateHeure: '2027-01-16 09:00',
      );
      final url = await api.uploadPhotoActivite(
        activiteId: creee.id,
        base64: 'aGVsbG8=',
      );
      expect(url, startsWith('/activites-photos/'));
      final apres = await api.getActivites();
      expect(apres.firstWhere((a) => a.id == creee.id).photos, [url]);
      await api.supprimerPhotoActivite(
        activiteId: creee.id,
        fichier: url.split('/').last,
      );
      final apresRetrait = await api.getActivites();
      expect(apresRetrait.firstWhere((a) => a.id == creee.id).photos, isEmpty);
    });
  });

  group('Accueil fidèle : Je serai présent aux activités (lot 3b)', () {
    testWidgets(
      'activité publiée : bouton confirme, pastille puis Annuler annule',
      (tester) async {
        final api = await _connecter(tester);
        // Sans culte daté, la carte Prochain culte est masquée : le seul
        // bouton « Je serai présent » de l'écran est celui de l'activité.
        api.definirCultes([]);
        api.definirActivites([_activitePubliee]);
        await _pomper(tester, const FideleHomeScreen(), api);
        expect(find.text('Sortie jeunesse EXEMPLE'), findsOneWidget);
        final bouton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Je serai présent'),
        );
        expect(bouton.onPressed, isNotNull);
        await tester.scrollUntilVisible(
          find.text('Je serai présent'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Je serai présent'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Présence confirmée'), findsOneWidget);
        expect(find.text('Annuler'), findsOneWidget);
        expect(find.text('Je serai présent'), findsNothing);
        await tester.ensureVisible(find.text('Annuler'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Annuler'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Je serai présent'), findsOneWidget);
        expect(find.text('Présence confirmée'), findsNothing);
        expect(tester.takeException(), isNull);
        await _demonter(tester);
      },
    );

    testWidgets('activité déjà confirmée : pastille affichée d’emblée', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([]);
      api.definirActivites([
        const Activite(
          id: 'test-act-confirmee',
          titre: 'Sortie confirmée EXEMPLE',
          dateHeure: '2027-01-16T09:00',
          lieu: 'Parc EXEMPLE',
          statut: 'publié',
          seraiPresent: true,
        ),
      ]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Sortie confirmée EXEMPLE'), findsOneWidget);
      expect(find.text('Présence confirmée'), findsOneWidget);
      expect(find.text('Annuler'), findsOneWidget);
      expect(find.text('Je serai présent'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });
  });
}
