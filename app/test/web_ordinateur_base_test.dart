import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/widgets/coquille_web_ordinateur.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _chargerPolices() async {
  for (final famille in ['Inter', 'PlusJakartaSans', 'Roboto', 'Georgia']) {
    final chargeur = FontLoader(famille);
    for (final fichier in [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ]) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

const _types = {
  'eglise': ('Église Béthel', 'Église', 'Accueil', 'Cultes'),
  'mouvement': ('Mouvement Béthel', 'Mouvement', 'Vision', 'Réunions'),
  'cellule': ('Cellule Béthel', 'Cellule', 'Réunion', 'Présences'),
  'association': (
    'Association Béthel',
    'Association',
    'Supervision',
    'Réunions',
  ),
};

List<DestinationWeb> _destinations(String type, bool admin) {
  final accueil = _types[type]!.$3;
  if (!admin) {
    return [
      DestinationWeb(index: 0, icone: 'home', libelle: accueil),
      const DestinationWeb(index: 1, icone: 'book-open', libelle: 'Bible'),
      const DestinationWeb(index: 2, icone: 'id-card', libelle: 'Carte'),
      const DestinationWeb(
        index: 3,
        icone: 'messenger',
        libelle: 'Clavardage',
        badge: 2,
      ),
      const DestinationWeb(
        index: 4,
        icone: 'layout-dashboard',
        libelle: 'Menu',
      ),
    ];
  }
  return [
    DestinationWeb(index: 0, icone: 'home', libelle: accueil),
    const DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
    DestinationWeb(index: 2, icone: 'calendar', libelle: _types[type]!.$4),
    const DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
    const DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
    DestinationWeb(
      index: 5,
      icone: 'layout-dashboard',
      libelle: type == 'association' ? 'Bureau national' : 'Menu',
    ),
  ];
}

List<ActionRailWeb> _actions(
  String type,
  bool admin,
  List<String> actions, {
  bool avecDesactivee = false,
}) {
  ActionRailWeb action(
    String icone,
    String libelle, {
    String? detail,
    bool principale = false,
    int badge = 0,
  }) => ActionRailWeb(
    icone: icone,
    libelle: libelle,
    detail: detail,
    principale: principale,
    badge: badge,
    onTap: () => actions.add(libelle),
  );
  final liste =
      admin
          ? [
            action(
              'scan-line',
              type == 'cellule' ? 'Présence' : 'Scanner les présences',
              detail: 'Dimanche, 9 h 30',
              principale: true,
            ),
            action(
              'scroll-text',
              'Bureau et accès',
              detail: 'Mandats et documents',
            ),
            action('message-circle', 'Messagerie', badge: 2),
            action(
              'wallet',
              'Stockage',
              detail:
                  type == 'cellule'
                      ? 'Cellule gratuite, packs séparés'
                      : 'Abonnement et espace',
            ),
          ]
          : [
            action(
              'heart-handshake',
              'Prière',
              detail: _types[type]!.$2,
              principale: true,
            ),
            if (type == 'mouvement')
              action(
                'book-open',
                'Formation',
                detail: 'Parcours et suivi pastoral',
              ),
          ];
  if (avecDesactivee) {
    liste.add(
      const ActionRailWeb(
        icone: 'lock',
        libelle: 'Bureau restreint',
        onTap: null,
        raisonDesactivee: 'Accès réservé au président.',
      ),
    );
  }
  return liste;
}

Widget _centre(double largeur, String type, bool admin) {
  final titres =
      admin
          ? [
            (
              'Prochain rendez-vous',
              'Dimanche, 9 h 30, temple principal',
              '42',
            ),
            ('Membres actifs', 'Douze nouveaux ce mois', '186'),
            ('Présences récentes', 'Culte de dimanche dernier', '154'),
            ('Demandes de prière', 'Trois demandes confidentielles', '3'),
            ('Responsables', 'Quatorze mandats en cours', '14'),
            ('Nouveaux membres', 'Accueil après le culte', '12'),
            ('Finances du mois', 'Recettes confirmées', '485 000'),
            ('Documents', 'Rapport mensuel prêt', '8'),
            ('À traiter', 'Validations en attente', '5'),
            ('Rendez-vous pastoral', 'Mardi, 15 h, bureau', '1'),
            ('Actes récents', 'Deux certificats émis', '2'),
            ('Stockage utilisé', 'Photos et documents', '1,4 Go'),
            ('Réseau', 'Annexes et satellites suivis', '7'),
            ('Formation', 'Session des responsables', 'Samedi'),
            ('Visiteurs', 'Première visite dimanche', '9'),
            ('Rapport mensuel', 'Brouillon à relire', 'Prêt'),
            ('Cellules de maison', 'Quatre rencontres cette semaine', '4'),
            ('Chorale', 'Répétition jeudi soir', '18 h'),
            ('Jeunesse', 'Sortie préparée pour samedi', '26'),
            ('Accueil visiteurs', 'Équipe du dimanche prête', '6'),
            ('Intercession', 'Veillée du vendredi', '19 h'),
            ('Bibliothèque', 'Nouveaux livres reçus', '15'),
            ('Transport', 'Minibus réservé dimanche', '1'),
            ('Sécurité', 'Contrôle des accès terminé', 'OK'),
          ]
          : [
            (
              'Prochain rendez-vous',
              'Dimanche, 9 h 30, temple principal',
              '42',
            ),
            ('Verset du jour', 'Lecture du matin', 'Jean 3:16'),
            ('Ma carte membre', 'QR prêt pour l’accueil', 'Actif'),
            ('Demandes de prière', 'Suivi personnel', '2'),
            ('Formation', 'Prochaine session samedi', '10 h'),
            ('Activités', 'Chorale et jeunesse', '4'),
            ('Témoignages', 'Nouveau témoignage publié', '1'),
            ('Documents', 'Attestation disponible', 'PDF'),
            ('Groupes', 'Cellule et département', '2'),
            ('Rendez-vous', 'Rencontre pastorale mardi', '15 h'),
            ('Annonces', 'Camp de jeunesse annoncé', 'Nouveau'),
            ('Présences', 'Ce mois-ci', '6'),
            ('Dons', 'Reçu du dernier don', 'Reçu'),
            ('Bible audio', 'Lecture reprise', 'Psaume 23'),
            ('Événements', 'Veillée de prière vendredi', '19 h'),
            ('Profil', 'Coordonnées à jour', 'Complet'),
            ('Cellule de maison', 'Rencontre jeudi chez Marie', '18 h'),
            ('Chorale', 'Répétition ouverte jeudi', '18 h'),
            ('Jeunesse', 'Sortie samedi confirmée', '26'),
            ('Accueil visiteurs', 'Service dimanche prochain', '6'),
            ('Intercession', 'Veillée vendredi', '19 h'),
            ('Bibliothèque', 'Livre réservé disponible', '1'),
            ('Transport', 'Place minibus confirmée', 'OK'),
            ('Sécurité', 'Carte membre vérifiée', 'OK'),
          ];
  Card carte((String, String, String) ligne) => Card(
    child: ListTile(
      title: Text(ligne.$1),
      subtitle: Text(ligne.$2),
      trailing: Text(
        ligne.$3,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
  );
  return ListView(
    padding: EdgeInsets.fromLTRB(18, 18, 18, largeur < 700 ? 104 : 18),
    children: [
      Text(
        admin ? 'Vue d’ensemble' : 'Bonjour Axel',
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 14),
      if (largeur >= 700)
        Row(
          key: const Key('centre-deux-colonnes-test'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (final ligne in titres.take(titres.length ~/ 2))
                    carte(ligne),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                children: [
                  for (final ligne in titres.skip(titres.length ~/ 2))
                    carte(ligne),
                ],
              ),
            ),
          ],
        )
      else
        for (final ligne in titres) carte(ligne),
    ],
  );
}

Future<void> _pomper(
  WidgetTester tester, {
  required double largeur,
  required double hauteur,
  required List<int> destinations,
  required List<String> actions,
  String type = 'cellule',
  bool admin = true,
  EtatCompteursWeb etat = EtatCompteursWeb.succes,
  bool avecDesactivee = false,
}) async {
  tester.view.physicalSize = Size(largeur, hauteur);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final destinationsWeb = _destinations(type, admin);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: Scaffold(
        backgroundColor: const Color(0xFFF0F2F5),
        resizeToAvoidBottomInset: false,
        extendBody: true,
        bottomNavigationBar:
            largeur < 700
                ? MaquettePilule(
                  onglets: [
                    for (final d in destinationsWeb.take(5))
                      MaquetteOnglet(icone: d.icone, libelle: d.libelle),
                  ],
                  indexActif: 0,
                  onTap: destinations.add,
                  avatarNom: 'Axel Maurice',
                )
                : null,
        body: CoquilleWebOrdinateur(
          disposition: dispositionWeb(largeur),
          nomOrganisation: _types[type]!.$1,
          typeOrganisation: _types[type]!.$2,
          nomMembre: 'Axel Maurice',
          destinations: destinationsWeb,
          indexActif: 0,
          onDestination: destinations.add,
          actions: _actions(
            type,
            admin,
            actions,
            avecDesactivee: avecDesactivee,
          ),
          indicateurs:
              admin
                  ? [
                    IndicateurWeb(
                      icone: 'check',
                      valeur: '167',
                      libelle: 'Présences du mois',
                      etat: etat,
                    ),
                  ]
                  : const [],
          etatCompteurs: etat,
          onReessayerCompteurs: () => actions.add('Réessayer compteurs'),
          notifications: etat == EtatCompteursWeb.succes ? 3 : 0,
          onRecherche: () => actions.add('Rechercher'),
          onLogo: () => actions.add('Logo'),
          onChanger: () => actions.add('Changer'),
          onNotifications: () => actions.add('Notifications'),
          onQr: () => actions.add('Carte QR'),
          centre: _centre(largeur, type, admin),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(MaterialApp)),
    );
  });
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _toucher(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  setUpAll(_chargerPolices);

  test('seuils et mesures validés', () {
    expect(dispositionWeb(1440), DispositionWeb.ordinateur);
    expect(dispositionWeb(1280), DispositionWeb.ordinateur);
    expect(dispositionWeb(1279), DispositionWeb.petitOrdinateur);
    expect(dispositionWeb(1024), DispositionWeb.petitOrdinateur);
    expect(dispositionWeb(834), DispositionWeb.tablette);
    expect(dispositionWeb(390), DispositionWeb.telephone);
    expect(DispositionWeb.ordinateur.navigation, 248);
    expect(DispositionWeb.ordinateur.rail, 320);
    expect(DispositionWeb.petitOrdinateur.navigation, 216);
    expect(DispositionWeb.petitOrdinateur.rail, 280);
    expect(DispositionWeb.tablette.navigation, 84);
  });

  for (final (largeur, hauteur, nom) in [
    (1440.0, 900.0, '1440'),
    (1280.0, 800.0, '1280'),
    (834.0, 1112.0, '834'),
    (390.0, 844.0, '390'),
  ]) {
    testWidgets('coquille $nom, chaque bouton touché, capture', (tester) async {
      final destinations = <int>[];
      final actions = <String>[];
      await _pomper(
        tester,
        largeur: largeur,
        hauteur: hauteur,
        destinations: destinations,
        actions: actions,
        avecDesactivee: largeur >= 700,
      );

      expect(find.text('Vue d’ensemble'), findsOneWidget);
      expect(find.text('Détail réel'), findsNothing);
      expect(find.text('Action directe'), findsNothing);
      expect(find.textContaining('Ligne '), findsNothing);
      expect(find.textContaining('Hors ligne'), findsNothing);
      expect(tester.takeException(), isNull);

      if (largeur >= 700) {
        expect(
          find.byKey(
            Key(largeur >= 1024 ? 'nav-web-ordinateur' : 'nav-tablette-84'),
          ),
          findsOneWidget,
        );
        expect(find.text('Compteurs à jour'), findsOneWidget);
        expect(find.text('Accès réservé au président.'), findsOneWidget);
        for (final libelle in [
          'Réunion',
          'Membres',
          'Présences',
          'Finances',
          'Bible',
          'Menu',
        ]) {
          await _toucher(
            tester,
            find.byKey(ValueKey('destination-web-$libelle')),
          );
        }
        expect(destinations, [0, 1, 2, 3, 4, 5]);
        await _toucher(
          tester,
          find.byKey(const ValueKey('logo-web-ordinateur')),
        );
        await _toucher(
          tester,
          find.byKey(const ValueKey('recherche-web-ordinateur')),
        );
        await _toucher(
          tester,
          find.byKey(
            largeur >= 1024
                ? const ValueKey('changer-organisation-web')
                : const ValueKey('action-membre-Changer'),
          ),
        );
        await _toucher(
          tester,
          find.byKey(const ValueKey('action-membre-Notifications')),
        );
        await _toucher(
          tester,
          find.byKey(const ValueKey('action-membre-Carte QR')),
        );
        for (final libelle in [
          'Présence',
          'Bureau et accès',
          'Messagerie',
          'Stockage',
        ]) {
          await _toucher(tester, find.byKey(ValueKey('action-rail-$libelle')));
        }
        await _toucher(
          tester,
          find.byKey(const ValueKey('action-rail-Bureau restreint')),
        );
        expect(actions, [
          'Logo',
          'Rechercher',
          'Changer',
          'Notifications',
          'Carte QR',
          'Présence',
          'Bureau et accès',
          'Messagerie',
          'Stockage',
        ]);
      } else {
        expect(find.byKey(const Key('coquille-web-ordinateur')), findsNothing);
        expect(find.byKey(const Key('pilule-fixe')), findsOneWidget);
        for (final libelle in [
          'Réunion',
          'Membres',
          'Présences',
          'Finances',
          'Bible',
          'Menu',
        ]) {
          await _toucher(tester, find.byKey(ValueKey('onglet-$libelle')));
        }
        expect(destinations, [0, 1, 2, 3, 4, 5]);
      }

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/web_ordinateur_base_$nom.png'),
      );
    });
  }

  for (final type in _types.keys) {
    for (final admin in [true, false]) {
      testWidgets('$type ${admin ? 'admin' : 'membre'}, portes uniques', (
        tester,
      ) async {
        final destinations = <int>[];
        final actions = <String>[];
        await _pomper(
          tester,
          largeur: 1440,
          hauteur: 900,
          destinations: destinations,
          actions: actions,
          type: type,
          admin: admin,
        );
        expect(
          find.byKey(const ValueKey('destination-web-Bible')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('action-rail-Bible')), findsNothing);
        expect(
          find.byKey(const ValueKey('action-rail-Notifications')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('indicateur-web-Notifications')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('indicateur-web-Messages non lus')),
          findsNothing,
        );
        if (!admin) {
          expect(
            find.byKey(const ValueKey('action-rail-Carte QR')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('action-rail-Clavardage')),
            findsNothing,
          );
          await _toucher(
            tester,
            find.byKey(const ValueKey('action-rail-Prière')),
          );
          expect(actions, ['Prière']);
        } else {
          expect(
            find.byKey(const ValueKey('indicateur-web-Présences du mois')),
            findsOneWidget,
          );
          expect(find.text('167'), findsWidgets);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('compteurs chargement puis erreur réessayer', (tester) async {
    final destinations = <int>[];
    final actions = <String>[];
    await _pomper(
      tester,
      largeur: 1440,
      hauteur: 900,
      destinations: destinations,
      actions: actions,
      etat: EtatCompteursWeb.chargement,
    );
    expect(find.text('Compteurs en chargement'), findsOneWidget);
    expect(find.text('…'), findsOneWidget);
    expect(find.text('167'), findsNothing);

    await _pomper(
      tester,
      largeur: 1440,
      hauteur: 900,
      destinations: destinations,
      actions: actions,
      etat: EtatCompteursWeb.erreur,
    );
    expect(find.text('Compteurs indisponibles'), findsOneWidget);
    expect(find.text('Présences du mois indisponible'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    await _toucher(tester, find.byKey(const Key('reessayer-compteurs-web')));
    expect(actions, ['Réessayer compteurs']);
  });
}
