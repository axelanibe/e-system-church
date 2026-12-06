import 'package:esystem_church/models/church.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sigle sans accent (règle d'Axel, correction web27) : première
/// lettre de chaque mot, 3 lettres maximum, accents supprimés.
/// « Ministère Évangélique Charismatique » donne « MEC ».
void main() {
  Church eglise(String nom) => Church(
        id: 'e1',
        code: 'ESC-0000',
        name: nom,
        status: 'active',
      );

  test('Ministère Évangélique Charismatique donne MEC', () {
    expect(eglise('Ministère Évangélique Charismatique').initiales,
        'MEC');
    expect(
        eglise('MINISTÈRE ÉVANGÉLIQUE CHARISMATIQUE').initiales, 'MEC');
  });

  test('deux mots donnent deux lettres, accents supprimés', () {
    expect(eglise('Église Évangile').initiales, 'EE');
    // « Côte d’Ivoire » : deux mots, le « d’ » compte pour un mot.
    expect(eglise('Côte d’Ivoire').initiales, 'CD');
  });

  test('un seul mot donne une lettre, vide donne vide', () {
    expect(eglise('Shiloh').initiales, 'S');
    expect(eglise('   ').initiales, '');
  });

  test('plus de trois mots, trois lettres seulement', () {
    expect(eglise('Assemblée Chrétienne Évangélique Unie').initiales,
        'ACE');
  });
}
