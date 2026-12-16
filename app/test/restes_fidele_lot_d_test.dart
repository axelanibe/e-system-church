import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/chaine_priere.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/temoignage.dart';
import 'package:esystem_church/models/transfert.dart';
import 'package:esystem_church/screens/ma_cellule_transfert_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/badge_menu_fidele.dart';
import 'package:esystem_church/services/bible_hors_ligne_service.dart';
import 'package:esystem_church/services/membres_pagination.dart';
import 'package:esystem_church/services/verset_du_jour.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/bouton_smart_fidele.dart';
import 'package:esystem_church/widgets/fidele_home_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiLotD extends FauxApiService {
  bool badgeEnErreur = false;

  @override
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  }) async {
    const total = 250;
    final debut = offset ?? 0;
    final fin = (debut + (limit ?? total)).clamp(0, total);
    return MemberPage(
      total: total,
      membres: [
        for (var i = debut; i < fin; i++)
          Member(
            id: 'm$i',
            matricule: 'M-EX-$i',
            fullName: 'Membre $i',
            status: 'actif',
          ),
      ],
    );
  }

  @override
  Future<ChainePriereJour> getChainePriere({String? jour}) async {
    if (badgeEnErreur) throw Exception('réseau coupé');
    return ChainePriereJour(
      jour: '2026-12-16',
      aujourdHui: '2026-12-16',
      heuresCouvertes: 1,
      monMemberId: 'm0',
      creneaux: [
        CreneauPriere(heure: 0),
        CreneauPriere(heure: 1),
        CreneauPriere(heure: 2),
        CreneauPriere(heure: 3, memberId: 'm0'),
      ],
    );
  }

  @override
  Future<TemoignagesPageData> getTemoignages() async {
    return const TemoignagesPageData(
      miens: [
        Temoignage(id: 't1', statut: 'en_attente'),
        Temoignage(id: 't2', statut: 'en_attente'),
        Temoignage(id: 't3', statut: 'approuve'),
      ],
    );
  }

  @override
  Future<TransfertMembre?> getMonTransfert() async {
    return const TransfertMembre(
      id: 'tr1',
      membreId: 'm0',
      membreNom: 'Fidèle Exemple',
      ancienMatricule: 'M-EX-0',
      egliseDepartId: 'e1',
      egliseDepartCode: 'ESC-0001',
      egliseDepartNom: 'Église Exemple',
      egliseArriveeId: 'e2',
      egliseArriveeCode: 'ESC-0002',
      egliseArriveeNom: 'Église Destination',
      motif: 'Nouvelle localité : Bouaké — Travail',
      status: 'en_attente',
      decisionDepart: 'en_attente',
      decisionArrivee: 'en_attente',
    );
  }

  @override
  Future<FideleProfil> getMoi() async {
    return const FideleProfil(
      user: AppUser(
        id: 'u1',
        fullName: 'Fidèle Exemple',
        email: 'fidele@example.ci',
      ),
      church: Church(
        id: 'e1',
        code: 'ESC-0001',
        name: 'Église Exemple',
        city: 'Abidjan',
        commune: 'Cocody',
        status: 'active',
      ),
      role: 'membre',
    );
  }
}

class _EtatLotD extends AppState {
  _EtatLotD(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'e1',
    code: 'ESC-0001',
    name: 'Église Exemple',
    city: 'Abidjan',
    commune: 'Cocody',
    status: 'active',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'u1',
    fullName: 'Fidèle Exemple',
    email: 'fidele@example.ci',
  );

  @override
  String get roleLabel => 'Membre';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Lot D — plafond membres levé', () {
    test('250 membres chargés page par page, aucun plafond à 100', () async {
      final membres = await chargerTousLesMembres(_ApiLotD());
      expect(membres.length, 250);
      expect(membres.last.id, 'm249');
    });
  });

  group('Lot D — badge Menu composition réelle', () {
    test('heures libres + témoignages en attente', () async {
      final badge = await chargerBadgeMenuFidele(_ApiLotD());
      expect(badge.heuresLibres, 3);
      expect(badge.temoignagesEnAttente, 2);
      expect(badge.total, 5);
    });

    test('une source en échec remonte, pas de total incomplet', () async {
      final api = _ApiLotD()..badgeEnErreur = true;
      expect(() => chargerBadgeMenuFidele(api), throwsA(anything));
    });

    testWidgets('pilule : badge avatar plafonné 99+', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: MaquettePilule(
              onglets: const [
                MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
              ],
              indexActif: 0,
              onTap: (_) {},
              avatarNom: 'Fidèle Exemple',
              avatarBadge: 150,
            ),
          ),
        ),
      );
      expect(find.text('99+'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Lot D — verset du jour et message accueil', () {
    test('message accueil = texte exact de la maquette', () {
      expect(messageAccueilMaquette, 'Tu es un don de Dieu');
    });

    test(
      'verset du jour depuis la Bible embarquée, référence visible',
      () async {
        final verset = await chargerVersetDuJour(
          _ApiLotD(),
          date: DateTime(2026, 1, 1),
          bibleEmbarquee: BibleHorsLigneService(),
        );
        expect(verset.reference, 'Genèse 1:1');
        expect(
          verset.texte,
          'Au commencement, Dieu créa les cieux et la terre.',
        );
      },
    );
  });

  group('Lot D — transfert en attente', () {
    testWidgets('carte maquette complète, bouton smart', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: _EtatLotD(_ApiLotD()),
          child: const MaterialApp(home: DemanderTransfertScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Transfert en attente'), findsOneWidget);
      expect(find.text('En attente d’acceptation'), findsOneWidget);
      expect(find.text('Église Destination'), findsOneWidget);
      expect(find.text('Annuler la demande'), findsOneWidget);
      expect(find.byType(BoutonSmartFidele), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
