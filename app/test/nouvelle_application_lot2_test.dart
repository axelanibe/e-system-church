import 'package:esystem_church/utils/organes_eglise.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('organes nommés, Son jamais séparé', () {
    expect(organesParDefaut, contains('Collège pastoral'));
    expect(organesParDefaut, contains('Secrétariat'));
    expect(organesParDefaut, contains('Écodim'));
    expect(organesParDefaut, contains('Musical et choral'));
    expect(organesParDefaut.any((n) => n == 'Son'), isFalse);
  });
  test('filtre intelligent retire les autres options', () {
    const f = FiltreIntelligent();
    final choisi = f.choisir('Culte');
    expect(choisi.optionsVisibles(const ['Culte', 'Activité']), isEmpty);
    expect(choisi.retirer().actif, isFalse);
  });
  test('code intelligent', () {
    expect(typeCodeEntree('ESC-F-7K2P'), TypeCodeEntree.fidele);
    expect(typeCodeEntree('ESC-T-7K2P'), TypeCodeEntree.annexe);
    expect(typeCodeEntree('ESC-7K2P'), TypeCodeEntree.eglise);
    expect(typeCodeEntree('abc'), TypeCodeEntree.inconnu);
  });
  test('temple 24 caractères, abréviation au-delà', () {
    expect(
        nomAfficheEglise(nomComplet: 'Ministère X', nomTemple: 'Temple Shalom'),
        'Temple Shalom');
    expect(
        nomAfficheEglise(
            nomComplet: 'Ministère X',
            nomTemple: 'Temple de la Grâce et de la Restauration Divine',
            abreviation: 'MEIPP'),
        'MEIPP');
  });
  test('invitation groupe et types contribution', () {
    expect(
        lienInvitationGroupe(
            codeFidele: 'ESC-F-7K2P',
            typeGroupe: 'cellule',
            nomGroupe: 'Cellule Nord'),
        contains('/cellule/cellule-nord'));
    expect(typesContribution.keys,
        containsAll(['engagement', 'appel_fonds', 'don_nature']));
    expect(lieuxCollecte.keys, containsAll(['culte', 'cellule', 'campagne']));
  });
}
