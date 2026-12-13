import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/code_tutelle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Annexe.fromJson lit nom, code, ville, niveau et chiffres', () {
    final a = Annexe.fromJson({
      'eglise_id': 'a1',
      'eglise_nom': 'Église Annexe de Yopougon',
      'eglise_code': 'ESC-ABC123',
      'eglise_ville': 'Yopougon',
      'eglise_statut': 'active',
      'niveau': 1,
      'membres_actifs': 12,
      'nombre_contributions': 5,
      'total_fcfa': 75000,
    });
    expect(a.egliseNom, 'Église Annexe de Yopougon');
    expect(a.egliseCode, 'ESC-ABC123');
    expect(a.niveau, 1);
    expect(a.membresActifs, 12);
    expect(a.totalFcfa, 75000);
  });

  test('Annexe.fromJson accepte les nombres en chaînes (bigint Postgres)', () {
    final a = Annexe.fromJson({
      'eglise_id': 'a1',
      'eglise_nom': 'Annexe',
      'eglise_code': 'ESC-ABC123',
      'eglise_statut': 'active',
      'niveau': '2',
      'membres_actifs': '3',
      'nombre_contributions': '1',
      'total_fcfa': '10000',
    });
    expect(a.niveau, 2);
    expect(a.membresActifs, 3);
    expect(a.totalFcfa, 10000);
  });

  test('AnnexeDetail.fromJson lit chiffres, compteurs et modules', () {
    final d = AnnexeDetail.fromJson({
      'eglise': {
        'id': 'a1',
        'code': 'ESC-ABC123',
        'name': 'Annexe',
        'city': 'Bouaké',
        'status': 'active',
      },
      'membres_actifs': 12,
      'nombre_contributions': 5,
      'total_fcfa': 75000,
      'depenses_fcfa': 10000,
      'cultes': 4,
      'presences': 40,
      'annonces': 2,
      'modules': [
        {'code': 'membres', 'label': 'Membres', 'noyau': true, 'actif': true},
        {'code': 'cultes', 'label': 'Cultes', 'noyau': false, 'actif': true},
        {'code': 'medias', 'label': 'Médias', 'noyau': false, 'actif': true},
      ],
    });
    expect(d.name, 'Annexe');
    expect(d.depensesFcfa, 10000);
    expect(d.cultes, 4);
    // Tous les modules sont actifs pour toutes les églises (règle
    // du 11/11/2026) : le détail renvoie `actif: true` partout.
    expect(d.modules.length, 3);
    expect(d.modules.every((m) => m.actif), isTrue);
  });

  test('CodeTutelle.fromJson lit code, statut et église utilisatrice', () {
    final c = CodeTutelle.fromJson({
      'id': 'c1',
      'code': 'ESC-T-AB12CD',
      'status': 'utilise',
      'utilisee_par_nom': 'Église Annexe',
      'utilisee_par_code': 'ESC-ABC123',
      'used_at': '2026-11-11T10:00:00.000Z',
      'created_at': '2026-11-11T09:00:00.000Z',
    });
    expect(c.code, 'ESC-T-AB12CD');
    expect(c.statusLabel, 'Utilisé');
    expect(c.estActif, isFalse);
    expect(c.utiliseeParCode, 'ESC-ABC123');
  });

  test('CodeTutelle actif : libellé et estActif', () {
    final c = CodeTutelle.fromJson({
      'id': 'c1',
      'code': 'ESC-T-XY9876',
      'status': 'actif',
    });
    expect(c.statusLabel, 'Actif');
    expect(c.estActif, isTrue);
  });

  test('AnnexeMembresPage.fromJson lit nominatif, total et suite', () {
    final page = AnnexeMembresPage.fromJson({
      'membres': [
        {
          'id': 'm1',
          'full_name': 'KOFFI JEAN',
          'matricule': 'M-0001',
          'fonction': 'Chantre',
          'department': 'Louange',
          'phone': '07 07 07 07 07',
          'email': null,
          'status': 'actif',
        },
      ],
      'total': 3,
      'limit': 1,
      'offset': 0,
      'next_offset': 1,
    });
    expect(page.membres.single.fullName, 'KOFFI JEAN');
    expect(page.membres.single.contact, '07 07 07 07 07');
    expect(page.total, 3);
    expect(page.nextOffset, 1);
  });

  test('AnnexeFinances.fromJson lit soldes et mouvements récents', () {
    final f = AnnexeFinances.fromJson({
      'eglise_id': 'a1',
      'soldes': {
        'solde_caisse_fcfa': 8000,
        'entrees_caisse_fcfa': 10000,
        'sorties_caisse_fcfa': 2000,
        'nombre_mouvements_caisse': 2,
        'total_contributions_confirmees_fcfa': 10000,
        'nombre_contributions_confirmees': 1,
        'depenses_payees_fcfa': 2000,
        'nombre_depenses_payees': 1,
        'depenses_contributions_confirmees_fcfa': 0,
        'total_depenses_fcfa': 2000,
      },
      'contributions_recentes': [
        {
          'id': 'c1',
          'type': 'dime',
          'amount_fcfa': 10000,
          'payment_method': 'especes',
          'status': 'confirme',
          'created_at': '2026-12-01T10:00:00.000Z',
          'membre_nom': 'KOFFI JEAN',
          'membre_matricule': 'M-0001',
        },
      ],
      'contributions_total': 1,
      'contributions_next_offset': null,
      'depenses_recentes': [
        {
          'id': 'd1',
          'source': 'depense',
          'libelle': 'Location de chaises',
          'montant_fcfa': 2000,
          'statut': 'payee',
          'mode_paiement': 'especes',
          'date_depense': '2026-12-02',
        },
      ],
      'depenses_total': 1,
      'depenses_next_offset': null,
    });
    expect(f.soldeCaisseFcfa, 8000);
    expect(f.totalDepensesFcfa, 2000);
    expect(f.contributionsRecentes.single.membreNom, 'KOFFI JEAN');
    expect(f.depensesRecentes.single.libelle, 'Location de chaises');
    expect(f.contributionsNextOffset, isNull);
  });
}
