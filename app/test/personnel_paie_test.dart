import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/personnel_paie_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiPersonnelPaie extends FauxApiService {
  @override
  Future<Map<String, dynamic>> personnelPaie(
    String methode,
    String chemin, {
    Map<String, dynamic>? corps,
  }) async {
    if (chemin == '/resume') {
      return {
        'personnes': 2,
        'net_mensuel_fcfa': 1012000,
        'contrats_alerte': 1,
        'declarations_a_faire': 1,
        'derniere_paie': null,
      };
    }
    if (chemin.startsWith('/personnel')) {
      return {
        'personnel': [
          {
            'id': 'p1',
            'nom': 'Pasteur Test',
            'type': 'pasteur',
            'fonction': 'Pasteur principal',
            'actif': true,
            'net_fcfa': 755000,
            'contrat_statut': 'signe',
          },
          {
            'id': 'p2',
            'nom': 'Secrétaire Test',
            'type': 'employe',
            'fonction': 'Secrétaire',
            'actif': true,
            'net_fcfa': 257000,
            'contrat_statut': 'a_renouveler',
          },
        ],
      };
    }
    if (chemin == '/paies') return {'paies': <dynamic>[]};
    if (chemin == '/declarations') {
      return {
        'declarations': [
          {
            'id': 'd1',
            'type': 'cotisations',
            'titre': 'Cotisations sociales',
            'periode': 'décembre 2026',
            'statut': 'a_faire',
            'echeance': '2027-01-15',
            'organisme': '',
            'note': '',
          },
        ],
      };
    }
    if (chemin == '/regles') {
      return {
        'regles': {
          'pays': 'Côte d’Ivoire',
          'devise': 'FCFA',
          'organisme_social': '',
          'impot_libelle': '',
          'comptable_email': null,
          'notes': '',
        },
      };
    }
    if (chemin == '/acces') {
      return {
        'roles_autorises': [
          {
            'role': 'admin_eglise',
            'libelle': 'Admin église, pasteur principal',
            'acces': 'Voit tout. Valide la paie.',
          },
          {
            'role': 'tresorier',
            'libelle': 'Trésorier',
            'acces': 'Voit les salaires. Prépare la paie.',
          },
        ],
        'roles_sans_acces': [
          {
            'role': 'membre',
            'libelle': 'Fidèles',
            'acces': 'Aucun accès au personnel.',
          },
        ],
        'personnes': <dynamic>[],
        'historique': <dynamic>[],
      };
    }
    throw UnimplementedError(chemin);
  }
}

class _Etat extends AppState {
  _Etat(this._api, this._roleTest);
  final ApiService _api;
  final String _roleTest;

  @override
  ApiService get api => _api;

  @override
  String? get role => _roleTest;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Test',
    status: 'active',
  );
}

Future<void> _pomper(
  WidgetTester tester,
  String role, {
  Size taille = const Size(1440, 900),
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _Etat(_ApiPersonnelPaie(), role),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const Scaffold(body: PersonnelPaieScreen(embarque: true)),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  test('module bureau Administration, accès salaires restreint', () {
    expect(BureauModule.personnelPaie.groupe, 'Administration');
    expect(
      modulesPourRole('admin_eglise'),
      contains(BureauModule.personnelPaie),
    );
    expect(
      modulesPourRole('super_admin'),
      contains(BureauModule.personnelPaie),
    );
    expect(modulesPourRole('tresorier'), contains(BureauModule.personnelPaie));
    expect(
      modulesPourRole('responsable_culte'),
      isNot(contains(BureauModule.personnelPaie)),
    );
    expect(
      modulesPourRole('membre'),
      isNot(contains(BureauModule.personnelPaie)),
    );
  });

  testWidgets('personnel logiciel 1440, quatre onglets', (tester) async {
    await _pomper(tester, 'tresorier');
    expect(find.text('Personnel et paie'), findsWidgets);
    expect(find.text('Pasteur Test'), findsOneWidget);
    expect(find.text('Secrétaire Test'), findsOneWidget);
    expect(find.text('Déclarations · 1'), findsOneWidget);
    expect(find.text('Accès'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paie et accès, aucun taux inventé', (tester) async {
    await _pomper(tester, 'admin_eglise');
    await tester.tap(find.text('Paie'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Paie du mois'), findsOneWidget);
    expect(find.text('Préparer la paie'), findsOneWidget);
    await tester.tap(find.text('Déclarations · 1'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cotisations sociales'), findsOneWidget);
    expect(find.text('Configurés par l’église'), findsOneWidget);
    await tester.tap(find.text('Accès'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Accès confidentiel'), findsOneWidget);
    expect(find.text('Qui voit les salaires'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('membre aucun accès salaires', (tester) async {
    await _pomper(tester, 'membre', taille: const Size(390, 844));
    expect(find.text('Aucun accès'), findsOneWidget);
    expect(find.text('Pasteur Test'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
