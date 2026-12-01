import 'package:esystem_church/models/rapports_culte_activite.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Tranche T3, maquette admin ESC — Rapport de culte / d’activité,
/// section séparée (migration 046).
/// Les chiffres sont calculés par le serveur À LA LECTURE, jamais
/// stockés : le modèle ne fait que les lire.
/// Données EXEMPLE uniquement, jamais de données réelles.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RapportCulteActivite', () {
    test('parse un rapport de culte avec ses chiffres', () {
      final r = RapportCulteActivite.fromJson(const {
        'id': 'rapport-1',
        'type': 'culte',
        'culte_id': 'culte-1',
        'activite_id': null,
        'compte_rendu': 'Culte béni, salle pleine.',
        'signataire': 'Pasteur Koffi',
        'evenement': {
          'id': 'culte-1',
          'titre': 'Culte du dimanche',
          'date_heure': '2026-11-29T09:00',
          'lieu': 'Temple principal',
        },
        'chiffres': {
          'presences': 42,
          'confirmations': 50,
          'contributions_nombre': 12,
          'contributions_total_fcfa': 125000,
          'contributions_note':
              'Contributions enregistrées le jour de l’événement ; '
              'elles ne sont pas rattachées à ce culte ou à cette '
              'activité en base.',
        },
        'created_at': '2026-11-29T12:00:00.000Z',
      });
      expect(r.estCulte, isTrue);
      expect(r.typeLabel, 'Culte');
      expect(r.evenement?.titre, 'Culte du dimanche');
      expect(r.chiffres?.presences, 42);
      expect(r.chiffres?.confirmations, 50);
      expect(r.chiffres?.contributionsNombre, 12);
      expect(r.chiffres?.contributionsTotalFcfa, 125000);
      expect(r.signataire, 'Pasteur Koffi');
    });

    test('rapport d’activité : presences null, pas de pointage', () {
      final r = RapportCulteActivite.fromJson(const {
        'id': 'rapport-2',
        'type': 'activite',
        'culte_id': null,
        'activite_id': 'activite-1',
        'compte_rendu': 'Sortie réussie.',
        'signataire': null,
        'evenement': {
          'id': 'activite-1',
          'titre': 'Visite aux malades',
          'date_heure': '2026-11-28T15:00',
        },
        'chiffres': {
          'presences': null,
          'confirmations': 8,
          'contributions_nombre': 0,
          'contributions_total_fcfa': 0,
          'contributions_note':
              'Contributions enregistrées le jour de l’événement.',
        },
      });
      expect(r.estCulte, isFalse);
      expect(r.typeLabel, 'Activité');
      expect(r.chiffres?.presences, isNull);
      expect(r.chiffres?.confirmations, 8);
      expect(r.signataire, isNull);
    });

    test('sans chiffres ni événement : null, pas de valeur inventée', () {
      final r = RapportCulteActivite.fromJson(const {
        'id': 'rapport-3',
        'type': 'culte',
        'compte_rendu': 'À compléter.',
      });
      expect(r.evenement, isNull);
      expect(r.chiffres, isNull);
      expect(r.culteId, isNull);
      expect(r.activiteId, isNull);
    });
  });

  group('FauxApiService', () {
    test('crée un rapport de culte, liste et détail le relisent', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final cultes = await api.getCultes();
      expect(cultes, isNotEmpty);
      final rapport = await api.createRapportCulteActivite(
        type: 'culte',
        culteId: cultes.first.id,
        compteRendu: 'Culte béni, salle pleine.',
        signataire: 'Pasteur Koffi',
      );
      expect(rapport.type, 'culte');
      expect(rapport.compteRendu, 'Culte béni, salle pleine.');
      expect(rapport.signataire, 'Pasteur Koffi');
      expect(rapport.evenement?.titre, cultes.first.titre);
      final liste = await api.getRapportsCulteActivite();
      expect(liste.where((r) => r.id == rapport.id), hasLength(1));
      final relu = await api.getRapportCulteActivite(rapport.id);
      expect(relu.compteRendu, 'Culte béni, salle pleine.');
      expect(relu.chiffres, isNotNull);
    });

    test('crée un rapport d’activité, filtre par type', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final activites = await api.getActivites();
      expect(activites, isNotEmpty);
      await api.createRapportCulteActivite(
        type: 'activite',
        activiteId: activites.first.id,
        compteRendu: 'Sortie réussie.',
      );
      final cultes = await api.getRapportsCulteActivite(type: 'culte');
      expect(cultes, isEmpty);
      final activitesRapports =
          await api.getRapportsCulteActivite(type: 'activite');
      expect(activitesRapports, hasLength(1));
      expect(activitesRapports.first.chiffres?.presences, isNull);
    });

    test('modifie le compte rendu, supprime le rapport', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      );
      final cultes = await api.getCultes();
      final rapport = await api.createRapportCulteActivite(
        type: 'culte',
        culteId: cultes.first.id,
        compteRendu: 'Premier jet.',
      );
      final modifie = await api.updateRapportCulteActivite(
        rapport.id,
        compteRendu: 'Compte rendu final.',
        signataire: 'Pasteur Koffi',
      );
      expect(modifie.compteRendu, 'Compte rendu final.');
      expect(modifie.signataire, 'Pasteur Koffi');
      await api.deleteRapportCulteActivite(rapport.id);
      final liste = await api.getRapportsCulteActivite();
      expect(liste.where((r) => r.id == rapport.id), isEmpty);
    });
  });
}
