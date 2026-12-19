import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Goldens modules bureau, lot C.
/// Douze modules, largeurs 1440 et 1280, comparaison
/// inconditionnelle, échec si golden absent ou écart.
/// Régénération volontaire par --update-goldens seulement.
/// Données fictives figées, heure figée, aucun réseau réel.

class _SourceGoldens
    implements BureauSource, BureauSourceLot2, BureauSourceLot3 {
  // Écrans réels lot2 et lot3, actions non exercées en capture.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 16, 18, 5),
    membresActifs: 248,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 450000,
    depensesMois: 180000,
    compteurs: const {
      BureauModule.membres: 248,
      BureauModule.cultes: 8,
      BureauModule.visiteurs: 6,
      BureauModule.annexes: 3,
    },
    lignes: {
      for (final module in BureauModule.values)
        module: const [
          BureauLigne('Exemple un', 'Temple Exemple', '21 déc. 09:00'),
          BureauLigne('Exemple deux', 'Salle annexe', '21 déc. 17:00'),
          BureauLigne('Exemple trois', 'Bureau', '22 déc. 10:00'),
        ],
    },
    membresLot2: const [
      BureauMembre(
        id: 'm1',
        nom: 'Marie Exemple',
        matricule: 'MEC-001',
        departement: 'Accueil',
        fonction: 'Responsable',
        cellule: 'Cellule Nord',
        statut: 'actif',
      ),
      BureauMembre(
        id: 'm2',
        nom: 'Jean Exemple',
        matricule: 'MEC-002',
        departement: 'Louange',
        cellule: 'Cellule Sud',
        statut: 'actif',
      ),
    ],
    groupes: const [
      BureauGroupe(
        id: 'g1',
        type: BureauGroupeType.departement,
        nom: 'Accueil',
        responsableId: 'm1',
        membres: 12,
      ),
      BureauGroupe(
        id: 'g2',
        type: BureauGroupeType.cellule,
        nom: 'Cellule Nord',
        detail: 'Nord, mercredi 18:30',
        responsableId: 'm1',
        membres: 18,
      ),
    ],
    cultesLot2: const [
      BureauCulte(
        id: 'c1',
        titre: 'Culte du dimanche',
        debut: '2026-12-20T09:00',
        fin: '2026-12-20T11:30',
        lieu: 'Temple Exemple',
        dirigeant: 'Marie Exemple',
        presents: 142,
      ),
      BureauCulte(
        id: 'c2',
        titre: 'Étude biblique',
        debut: '2026-12-23T18:30',
        fin: '2026-12-23T20:00',
        lieu: 'Salle annexe',
        dirigeant: 'Jean Exemple',
        presents: 38,
      ),
    ],
    visiteursLot2: const [
      BureauVisiteur(
        id: 'v1',
        nom: 'Sara Visiteuse',
        venue: '2026-12-13T09:00',
        habitation: 'Bingerville',
        salue: true,
        suivi: 'appel',
        responsableId: 'm1',
        culteId: 'c1',
      ),
    ],
    finances: const BureauFinances(
      caisse: BureauCaisse(
        entrees: 450000,
        sorties: 180000,
        solde: 270000,
        mouvements: 24,
      ),
    ),
    notifications: const [
      BureauLigne('Visiteurs à rappeler', 'Dimanche', 'En attente'),
      BureauLigne('Cotisations en retard', 'Décembre', '12 membres'),
    ],
    annexes: const [
      BureauLigne('Annexe Exemple', 'Abidjan', '42 membres'),
      BureauLigne('Annexe Nord', 'Bouaké', '28 membres'),
    ],
  );

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

String _nomFichier(BureauModule module, int largeur) {
  final nom = switch (module) {
    BureauModule.tableauBord => 'tableau_bord',
    BureauModule.membres => 'membres',
    BureauModule.cultes => 'cultes',
    BureauModule.visiteurs => 'visiteurs',
    BureauModule.departements => 'departements',
    BureauModule.evenements => 'evenements',
    BureauModule.comptabilite => 'comptabilite',
    BureauModule.communication => 'communication',
    BureauModule.documents => 'documents',
    BureauModule.patrimoine => 'patrimoine',
    BureauModule.rapports => 'rapports',
    BureauModule.annexes => 'annexes',
  };
  return 'goldens/bureau_module_${nom}_$largeur.png';
}

Widget _app(BureauModule module) {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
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
    eglises: const [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Inter'),
      home: BureauCoquille(
        source: _SourceGoldens(),
        heureFixe: DateTime(2026, 12, 16, 18, 9),
        moduleInitial: module,
      ),
    ),
  );
}

void main() {
  for (final largeur in const [1440, 1280]) {
    for (final module in BureauModule.values) {
      testWidgets('golden module ${module.name} $largeur', (tester) async {
        tester.view.physicalSize = Size(
          largeur.toDouble(),
          largeur == 1440 ? 900 : 800,
        );
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(module));
        await tester.runAsync(() async {
          await precacheImage(
            const AssetImage('assets/logo-e-system-pro-transparent.png'),
            tester.element(find.byType(BureauCoquille)),
          );
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(BureauCoquille),
          matchesGoldenFile(_nomFichier(module, largeur)),
        );
      });
    }
  }
}
