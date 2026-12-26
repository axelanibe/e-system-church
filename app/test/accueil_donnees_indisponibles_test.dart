import 'package:esystem_church/maquette/accueil_maquette.dart';
import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/attestation.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/pastoral.dart';
import 'package:esystem_church/models/stats.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

void main() {
  test('statistiques PostgreSQL chaînes lues sans erreur', () {
    final stats = StatsGlobales.fromJson({
      'eglise': {
        'membres_actifs': '12',
        'nouveaux_convertis': '2',
        'baptemes': '1',
        'cultes_mois': '4',
        'presences_mois': '30',
        'recettes_mois_fcfa': '150000',
        'depenses_mois_fcfa': '20000',
      },
      'reseau': [],
    });

    expect(stats.membresActifs, 12);
    expect(stats.presencesMois, 30);
    expect(stats.recettesMoisFcfa, 150000);
  });

  for (final largeur in [390.0, 834.0, 1440.0]) {
    testWidgets('Réessayer recharge chiffres largeur $largeur', (tester) async {
      final api = _ApiAccueil(echecsStats: 1);
      await _pomper(tester, api, role: 'admin_eglise', largeur: largeur);

      expect(find.byKey(const Key('accueil-erreur-donnees')), findsOneWidget);
      await tester.tap(find.byKey(const Key('accueil-reessayer-donnees')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('accueil-erreur-donnees')), findsNothing);
      expect(find.text('12'), findsOneWidget);
      expect(api.appelsStats, 2);
      expect(tester.takeException(), isNull);
    });
  }

  for (final role in [
    'tresorier',
    'responsable_culte',
    'accueil_culte',
    'regie_culte',
  ]) {
    testWidgets('rôle $role sans faux bandeau données', (tester) async {
      final api = _ApiAccueil();
      await _pomper(tester, api, role: role, largeur: 390);

      expect(find.byKey(const Key('accueil-erreur-donnees')), findsNothing);
      expect(tester.takeException(), isNull);
      if (role == 'tresorier') {
        expect(api.appelsAnnexes, 0);
        expect(api.appelsRadar, 0);
        expect(api.appelsRendezVous, 0);
      }
      if (role == 'responsable_culte') {
        expect(api.appelsAnnexes, 0);
        expect(api.appelsActes, 0);
      }
      if (role == 'accueil_culte' || role == 'regie_culte') {
        expect(api.appelsCultes, 0);
        expect(api.appelsStats, 0);
        expect(api.appelsCellules, 0);
      }
    });
  }

  testWidgets('admin satellite sans appel annexes interdit', (tester) async {
    final api = _ApiAccueil();
    await _pomper(
      tester,
      api,
      role: 'admin_eglise',
      largeur: 390,
      satellite: true,
    );

    expect(api.appelsAnnexes, 0);
    expect(find.byKey(const Key('accueil-erreur-donnees')), findsNothing);
    expect(find.text('12'), findsOneWidget);
  });
}

Future<void> _pomper(
  WidgetTester tester,
  _ApiAccueil api, {
  required String role,
  required double largeur,
  bool satellite = false,
}) async {
  tester.view.physicalSize = Size(largeur, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _EtatAccueil(api, role: role, satellite: satellite),
      child: MaterialApp(
        home: Scaffold(
          body: MaquetteAccueil(
            onAller: (_) {},
            onAllerCultes: (_) {},
            maintenant: DateTime(2026, 12, 25),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _EtatAccueil extends AppState {
  _EtatAccueil(this._api, {required String role, required this.satellite})
    : _role = role;

  final ApiService _api;
  final String _role;
  // ignore: prefer_initializing_formals
  final bool satellite;

  @override
  ApiService get api => _api;

  @override
  String? get role => _role;

  @override
  Church? get church => Church(
    id: 'eglise-test',
    code: 'ESC-0000',
    name: 'Église test',
    parentChurchId: satellite ? 'mere-test' : null,
    niveauOrganisation: satellite ? 'satellite' : 'racine',
    status: 'active',
  );
}

class _ApiAccueil extends FauxApiService {
  _ApiAccueil({this.echecsStats = 0});

  int echecsStats;
  int appelsCultes = 0;
  int appelsStats = 0;
  int appelsAnnexes = 0;
  int appelsCellules = 0;
  int appelsRendezVous = 0;
  int appelsRadar = 0;
  int appelsActes = 0;

  @override
  Future<List<Culte>> getCultes() async {
    appelsCultes++;
    return const [];
  }

  @override
  Future<StatsGlobales> getStatsGlobales() async {
    appelsStats++;
    if (echecsStats > 0) {
      echecsStats--;
      throw StateError('stats indisponibles');
    }
    return StatsGlobales.fromJson({
      'eglise': {
        'membres_actifs': '12',
        'nouveaux_convertis': '0',
        'baptemes': '0',
        'cultes_mois': '0',
        'presences_mois': '0',
        'recettes_mois_fcfa': '0',
        'depenses_mois_fcfa': '0',
      },
      'reseau': [],
    });
  }

  @override
  Future<List<Annexe>> getAnnexes({String? q}) async {
    appelsAnnexes++;
    return const [];
  }

  @override
  Future<List<Cellule>> getCellules() async {
    appelsCellules++;
    return const [];
  }

  @override
  Future<List<RendezVous>> getRendezVousAdmin({String? statut}) async {
    appelsRendezVous++;
    return const [];
  }

  @override
  Future<List<AlerteRadar>> getRadarAbsences({int seuil = 3}) async {
    appelsRadar++;
    return const [];
  }

  @override
  Future<List<Attestation>> getAttestations({int? annee, String? type}) async {
    appelsActes++;
    return const [];
  }
}
