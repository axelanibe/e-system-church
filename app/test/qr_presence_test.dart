import 'package:esystem_church/models/qr_presence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vue session, compteurs et arrivées lus', () {
    final vue = VueQrPresence.fromJson({
      'session': {
        'id': 's1',
        'culte_id': 'c1',
        'statut': 'ouverte',
        'invitation_zone': true,
        'rayon_metres': 150,
        'visiteurs_qr': true,
        'balise_entree': false,
        'eglise_nom': 'Église Exemple',
        'culte_titre': 'Culte 9 h 30',
        'qr_contenu': 'https://exemple.test/qr-presence/p?t=abc.def',
        'renouvelle_dans_secondes': 21,
      },
      'compteurs': {
        'presents': 128,
        'membres': 104,
        'visiteurs': 24,
        'doublons_refuses': 3,
      },
      'arrivees': [
        {
          'nom': 'Membre 01',
          'type': 'membre',
          'source': 'qr_intelligent',
          'heure': '2026-12-20T09:24:00Z',
        },
        {'nom': 'Visiteur 01', 'type': 'visiteur', 'source': 'qr_intelligent'},
      ],
    });
    expect(vue.session?.ouverte, isTrue);
    expect(vue.session?.rayonMetres, 150);
    expect(vue.presents, 128);
    expect(vue.membres, 104);
    expect(vue.visiteurs, 24);
    expect(vue.doublonsRefuses, 3);
    expect(vue.arrivees.length, 2);
    expect(libelleSourceQr('borne_usb'), 'Borne');
    expect(libelleSourceQr('recherche_accueil'), 'Accueil');
  });

  test('session absente, vue vide sans erreur', () {
    final vue = VueQrPresence.fromJson({'session': null});
    expect(vue.session, isNull);
    expect(vue.presents, 0);
    expect(vue.arrivees, isEmpty);
  });

  test('QR session reconnu, carte membre écartée', () {
    expect(
      estQrSessionPresence('https://exemple.test/qr-presence/p?t=abc.def'),
      isTrue,
    );
    expect(estQrSessionPresence('QR-001'), isFalse);
    expect(estQrSessionPresence('CODE:QR-001'), isFalse);
  });
}
