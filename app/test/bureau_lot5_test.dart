import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/bureau/bureau_synchro.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/services/file_hors_ligne_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _SourceLot5 implements BureauSource, BureauSourceLot5 {
  bool resolu = false;
  bool sauvegarde = false;
  bool restaure = false;

  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    membresActifs: 128,
    fileEnAttente: resolu ? 0 : 2,
    conflitsSynchro: resolu ? 0 : 1,
    derniereSauvegarde: DateTime(2026, 12, 16, 17, 30),
    synchroniseLe: DateTime(2026, 12, 16, 18, 5),
  );

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;

  @override
  Future<BureauEtatSynchro> etatSynchro(AppState etat) async =>
      BureauEtatSynchro(
        actions:
            resolu
                ? const []
                : [
                  BureauActionSynchro(
                    cleClient: 'cle-conflit-1',
                    typeAction: 'bureau.membre.modifier',
                    charge: const {
                      'avant': 'Marie Exemple · Louange',
                      'apres': 'Marie Exemple · Intercession',
                      'auteur': 'Bureau Exemple',
                      'motif': 'Changement département',
                    },
                    creeeLe: DateTime(2026, 12, 16, 17, 45),
                    erreur: 'Version serveur différente.',
                    tentatives: 2,
                    conflit: true,
                    serveur: 'Marie Exemple · Accueil',
                  ),
                  BureauActionSynchro(
                    cleClient: 'cle-attente-1',
                    typeAction: 'contribution.creer',
                    charge: const {
                      'apres': 'offrande · 25000 · especes',
                      'auteur': 'Bureau Exemple',
                    },
                    creeeLe: DateTime(2026, 12, 16, 17, 50),
                  ),
                ],
        historique: const [
          BureauHistorique(
            date: '2026-12-16T17:40:00',
            auteur: 'Bureau Exemple',
            action: 'Synchronisé',
            cible: 'Présence pointée hors ligne',
            avant: '',
            apres: 'present',
          ),
          BureauHistorique(
            date: '2026-12-16T17:30:00',
            auteur: 'Bureau Exemple',
            action: 'Sauvegarde automatique',
            cible: 'Temple Exemple',
            apres: 'a1b2c3d4e5f6',
          ),
        ],
        sauvegardes: [
          BureauSauvegardeInfo(
            date: DateTime(2026, 12, 16, 17, 30),
            tailleOctets: 48210,
            empreinte: 'a1b2c3d4e5f6',
            automatique: true,
          ),
        ],
        derniereSynchro: DateTime(2026, 12, 16, 18, 5),
      );

  @override
  Future<void> resoudreConflit(
    AppState etat,
    String cleClient, {
    required bool garderLocal,
  }) async {
    resolu = true;
  }

  @override
  Future<BureauSauvegardeInfo> sauvegarderLocale(AppState etat) async {
    sauvegarde = true;
    return BureauSauvegardeInfo(
      date: DateTime(2026, 12, 16, 18, 9),
      tailleOctets: 48210,
      empreinte: 'a1b2c3d4e5f6',
    );
  }

  @override
  Future<void> restaurerLocale(AppState etat) async {
    restaure = true;
  }
}

Widget _app(_SourceLot5 source, {bool mere = true}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: mere ? null : 'eglise-mere-test',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: 'admin_eglise',
    eglises: [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: source,
        heureFixe: DateTime(2026, 12, 16, 18, 9),
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _capture(WidgetTester tester, String nom) async {
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(BureauCoquille)),
    );
  });
  await tester.pump();
  await expectLater(
    find.byType(BureauCoquille),
    matchesGoldenFile('goldens/$nom'),
  );
}

void main() {
  test('base locale aller retour, empreinte et périmètre vérifiés', () {
    final base = BureauBaseLocale(
      compteId: 'u1',
      egliseId: 'e1',
      donnees: const BureauDonnees(membresActifs: 12),
      historique: const [
        BureauHistorique(
          date: '2026-12-16T18:00:00',
          auteur: 'Bureau Exemple',
          action: 'Membre modifié',
          cible: 'Marie Exemple',
          avant: 'Louange',
          apres: 'Accueil',
          motif: 'Service',
        ),
      ],
      actions: [
        ActionEnFile(
          cleClient: 'cle-12345678',
          typeAction: 'bureau.membre.modifier',
          charge: const {'avant': 'Louange', 'apres': 'Accueil'},
          createdAt: DateTime(2026, 12, 16, 18),
          conflit: true,
          serveur: 'Intercession',
        ),
      ],
      creeeLe: DateTime(2026, 12, 16, 18, 5),
      automatique: true,
    );
    final relu = BureauBaseLocale.decoder(
      base.encoder(),
      compteId: 'u1',
      egliseId: 'e1',
    );
    expect(relu.donnees.membresActifs, 12);
    expect(relu.actions.single.conflit, isTrue);
    expect(relu.historique.single.motif, 'Service');
    expect(
      () => BureauBaseLocale.decoder(
        base.encoder(),
        compteId: 'u2',
        egliseId: 'e1',
      ),
      throwsFormatException,
    );
    expect(
      () => BureauBaseLocale.decoder(
        base.encoder().replaceFirst('Marie', 'Autre'),
        compteId: 'u1',
        egliseId: 'e1',
      ),
      throwsFormatException,
    );
  });

  testWidgets('synchro 1440 mère, conflit avant après résolution', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    final source = _SourceLot5();
    await tester.pumpWidget(_app(source));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('Conflits 1'), findsOneWidget);
    await tester.tap(find.text('Paramètres').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('File et conflits'), findsOneWidget);
    expect(find.text('Conflit à résoudre'), findsOneWidget);
    expect(find.textContaining('Avant : Marie Exemple'), findsOneWidget);
    expect(find.textContaining('Local : Marie Exemple'), findsOneWidget);
    expect(find.textContaining('Serveur : Marie Exemple'), findsOneWidget);
    expect(find.text('Sauvegarde locale'), findsOneWidget);
    expect(find.text('Historique'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot5_synchro_1440.png');

    await tester.tap(find.text('Garder local'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(source.resolu, isTrue);
    expect(find.text('Aucune action en attente.'), findsOneWidget);
  });

  testWidgets('synchro 1280 tutelle, sauvegarde restauration', (tester) async {
    await _taille(tester, const Size(1280, 800));
    final source = _SourceLot5();
    await tester.pumpWidget(_app(source, mere: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.scrollUntilVisible(
      find.text('Paramètres'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Paramètres').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('Vue : Annexe'), findsOneWidget);
    expect(find.text('File et conflits'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot5_synchro_tutelle_1280.png');

    await tester.tap(find.text('Sauvegarder maintenant'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(source.sauvegarde, isTrue);
    await tester.tap(find.text('Restaurer la dernière'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(source.restaure, isTrue);
  });
}
