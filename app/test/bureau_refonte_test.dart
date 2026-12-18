import 'package:esystem_church/bureau/bureau_mise_a_jour.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/bureau/bureau_sortie.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('version refonte distincte ancien installateur', () {
    expect(versionBureau, '0.3.0');
  });

  test('écran secondaire échelle DPI gardée aller retour', () {
    const ecran = BureauEcranSortie(
      id: '2',
      nom: 'Écran 2 · télévision',
      x: 1536,
      y: 0,
      largeur: 1536,
      hauteur: 864,
      echelle: 1.25,
    );
    final relu = BureauEcranSortie.fromJson(ecran.toJson());
    expect(relu.x, 1536);
    expect(relu.echelle, 1.25);
    expect(relu.principal, isFalse);
  });

  test('listes préétablies départements catégories paiement', () {
    expect(bureauDepartementsPreetablis.length, 15);
    expect(bureauDepartementsPreetablis.toSet().length, 15);
    expect(bureauCategoriesDocument.keys, contains('decision'));
    expect(bureauCategoriesPatrimoine.keys, contains('batiment'));
    expect(bureauTypesPaiement.keys, containsAll(['wave', 'mtn_momo']));
  });

  test('groupe archivé gardé en cache', () {
    const g = BureauGroupe(
      id: 'd1',
      type: BureauGroupeType.departement,
      nom: 'Accueil',
      archive: true,
    );
    expect(BureauGroupe.fromJson(g.toJson()).archive, isTrue);
  });

  test('journal diagnostic borné exportable', () {
    final journal = BureauJournalSortie.instance;
    journal.entrees.value = const [];
    for (var i = 0; i < 90; i++) {
      journal.ajouter('Événement $i');
    }
    expect(journal.entrees.value.length, 80);
    expect(journal.texte, contains('Événement 89'));
    journal.entrees.value = const [];
  });
}
