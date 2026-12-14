import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:esystem_church/screens/verrouillage_screen.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';

/// Lot 5 : verrouillage de sécurité. Code haché salé, jamais en
/// clair, délai, échecs limités avec attente, libellés exacts
/// Face ID, Empreinte, Code selon la disponibilité réelle, aucun
/// bouton biométrie si indisponible, repli code si elle échoue,
/// écran de verrouillage sans flèche sur 390 px, boutons 44 px
/// minimum. Données EXEMPLE uniquement.

class StockageMemoire implements StockageVerrouillage {
  final Map<String, String> valeurs = {};

  @override
  Future<String?> lire(String cle) async => valeurs[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;

  @override
  Future<void> supprimer(String cle) async => valeurs.remove(cle);
}

class FausseBiometrie implements BiometrieAppareil {
  FausseBiometrie(this.type, {this.reconnait = false});

  final TypeBiometrie type;
  final bool reconnait;
  int tentatives = 0;

  @override
  Future<TypeBiometrie> typeDisponible() async => type;

  @override
  Future<bool> authentifier(String raison) async {
    tentatives++;
    return reconnait;
  }
}

void main() {
  group('Code PIN', () {
    test('haché salé, jamais en clair, vérification exacte', () async {
      final stockage = StockageMemoire();
      final service = VerrouillageSecurite(
        stockage: stockage,
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: MethodeDeverrouillage.code,
      );
      final brut = stockage.valeurs.values.single;
      expect(brut.contains('2468'), isFalse);
      expect(brut.contains('"hachage"'), isTrue);
      expect(brut.contains('"sel"'), isTrue);
      expect(await service.verifierCode('2468'), ResultatCode.correct);
      expect(await service.verifierCode('0000'), ResultatCode.incorrect);
    });

    test('configuration propre à chaque compte', () async {
      final stockage = StockageMemoire();
      final service = VerrouillageSecurite(
        stockage: stockage,
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte(
        'EXEMPLE-MEMBRE',
        sessionRestauree: false,
      );
      await service.activer(
        code: '1357',
        delai: DelaiVerrouillage.immediat,
        methode: MethodeDeverrouillage.code,
      );
      await service.chargerPourCompte(
        'EXEMPLE-PLATEFORME',
        sessionRestauree: false,
      );
      expect(service.actif, isFalse);
      await service.chargerPourCompte('EXEMPLE-MEMBRE', sessionRestauree: true);
      expect(service.actif, isTrue);
      expect(service.verrouille, isTrue);
    });

    test('connexion fraîche, pas de reverrouillage immédiat', () async {
      final stockage = StockageMemoire();
      final service = VerrouillageSecurite(
        stockage: stockage,
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.immediat,
        methode: MethodeDeverrouillage.code,
      );
      await service.chargerPourCompte('EXEMPLE-2', sessionRestauree: false);
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      expect(service.actif, isTrue);
      expect(service.verrouille, isFalse);
    });
  });

  group('Délai de verrouillage', () {
    test('immédiat, 1, 5 et 15 minutes', () async {
      var maintenant = DateTime(2026, 12, 13, 12);
      final service = VerrouillageSecurite(
        stockage: StockageMemoire(),
        horloge: () => maintenant,
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: MethodeDeverrouillage.code,
      );
      final passage = maintenant;
      expect(
        service.delaiEcoule(
          passage,
          passage.add(const Duration(minutes: 4, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        service.delaiEcoule(passage, passage.add(const Duration(minutes: 5))),
        isTrue,
      );

      // Retour avant le délai : pas de verrouillage, masque levé.
      service.surMasquage(arrierePlan: true);
      expect(service.masqueApercu, isTrue);
      maintenant = maintenant.add(const Duration(minutes: 2));
      service.surRetour();
      expect(service.masqueApercu, isFalse);
      expect(service.verrouille, isFalse);

      // Retour après le délai : verrouillé.
      service.surMasquage(arrierePlan: true);
      maintenant = maintenant.add(const Duration(minutes: 6));
      service.surRetour();
      expect(service.verrouille, isTrue);
      service.deverrouiller();
      expect(service.verrouille, isFalse);

      // Immédiat : verrouillé dès l'arrière-plan.
      await service.definirDelai(DelaiVerrouillage.immediat);
      service.surMasquage(arrierePlan: true);
      expect(service.verrouille, isTrue);
    });

    test('libellés des délais', () {
      expect(DelaiVerrouillage.immediat.libelle, 'Immédiat');
      expect(DelaiVerrouillage.uneMinute.libelle, '1 minute');
      expect(DelaiVerrouillage.cinqMinutes.libelle, '5 minutes');
      expect(DelaiVerrouillage.quinzeMinutes.libelle, '15 minutes');
    });
  });

  group('Échecs limités', () {
    test('attente après 5 échecs, puis reprise', () async {
      var maintenant = DateTime(2026, 12, 13, 12);
      final stockage = StockageMemoire();
      final service = VerrouillageSecurite(
        stockage: stockage,
        horloge: () => maintenant,
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: MethodeDeverrouillage.code,
      );
      for (var i = 0; i < echecsAvantAttente - 1; i++) {
        expect(await service.verifierCode('0000'), ResultatCode.incorrect);
      }
      expect(await service.verifierCode('0000'), ResultatCode.bloque);
      expect(service.bloque, isTrue);
      // Même le bon code attend pendant le blocage.
      expect(await service.verifierCode('2468'), ResultatCode.bloque);

      // Le blocage survit à un redémarrage, lu depuis le stockage.
      final relance = VerrouillageSecurite(
        stockage: stockage,
        horloge: () => maintenant,
        biometrie: const BiometrieIndisponible(),
      );
      await relance.chargerPourCompte('EXEMPLE-1', sessionRestauree: true);
      expect(relance.bloque, isTrue);

      maintenant = maintenant.add(attenteInitiale + const Duration(seconds: 1));
      expect(await service.verifierCode('2468'), ResultatCode.correct);
      expect(service.bloque, isFalse);
    });
  });

  group('Biométrie, libellés exacts', () {
    test('Face ID, Empreinte, Code', () {
      expect(MethodeDeverrouillage.faceId.libelle, 'Face ID');
      expect(MethodeDeverrouillage.empreinte.libelle, 'Empreinte');
      expect(MethodeDeverrouillage.code.libelle, 'Code');
      expect(TypeBiometrie.faceId.methode, MethodeDeverrouillage.faceId);
      expect(TypeBiometrie.empreinte.methode, MethodeDeverrouillage.empreinte);
      expect(TypeBiometrie.aucune.methode, isNull);
    });

    test('indisponible par défaut, méthode biométrique refusée', () async {
      final service = VerrouillageSecurite(
        stockage: StockageMemoire(),
        biometrie: const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      expect(service.typeBiometrie, TypeBiometrie.aucune);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: MethodeDeverrouillage.faceId,
      );
      expect(service.methode, MethodeDeverrouillage.code);
      expect(await service.tenterBiometrie(), isFalse);
    });

    test('Face ID disponible, choix gardé', () async {
      final service = VerrouillageSecurite(
        stockage: StockageMemoire(),
        biometrie: FausseBiometrie(TypeBiometrie.faceId, reconnait: true),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: false);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: MethodeDeverrouillage.faceId,
      );
      expect(service.methode, MethodeDeverrouillage.faceId);
      expect(await service.tenterBiometrie(), isTrue);
    });
  });

  group('Écran de verrouillage 390 px', () {
    Future<VerrouillageSecurite> serviceActif({
      BiometrieAppareil? biometrie,
      MethodeDeverrouillage methode = MethodeDeverrouillage.code,
    }) async {
      final service = VerrouillageSecurite(
        stockage: StockageMemoire(),
        biometrie: biometrie ?? const BiometrieIndisponible(),
      );
      await service.chargerPourCompte('EXEMPLE-1', sessionRestauree: true);
      await service.activer(
        code: '2468',
        delai: DelaiVerrouillage.cinqMinutes,
        methode: methode,
      );
      return service;
    }

    Future<void> pomper(
      WidgetTester tester,
      VerrouillageSecurite service, {
      VoidCallback? onDeverrouille,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: EcranVerrouillage(
            service: service,
            onDeverrouille: onDeverrouille ?? () {},
            verifierMotDePasse: (_) async {},
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('aucune flèche, aucun bouton biométrie si indisponible', (
      tester,
    ) async {
      await pomper(tester, await serviceActif());
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Face ID'), findsNothing);
      expect(find.text('Empreinte'), findsNothing);
      expect(find.text('Mot de passe du compte'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('boutons du pavé, 44 px minimum', (tester) async {
      await pomper(tester, await serviceActif());
      for (final chiffre in [
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        '7',
        '8',
        '9',
        '0',
      ]) {
        final taille = tester.getSize(find.text(chiffre));
        final bouton = tester.getSize(
          find.ancestor(
            of: find.text(chiffre),
            matching: find.byType(TextButton),
          ),
        );
        expect(bouton.width, greaterThanOrEqualTo(44), reason: chiffre);
        expect(bouton.height, greaterThanOrEqualTo(44), reason: chiffre);
        expect(taille.height, greaterThan(0));
      }
    });

    testWidgets('bon code déverrouille, mauvais code refusé', (tester) async {
      var deverrouille = false;
      await pomper(
        tester,
        await serviceActif(),
        onDeverrouille: () => deverrouille = true,
      );
      for (final chiffre in ['0', '0', '0', '0']) {
        await tester.tap(find.text(chiffre));
        await tester.pump();
      }
      await tester.pump();
      expect(deverrouille, isFalse);
      expect(find.text('Code incorrect.'), findsOneWidget);
      for (final chiffre in ['2', '4', '6', '8']) {
        await tester.tap(find.text(chiffre));
        await tester.pump();
      }
      await tester.pump();
      expect(deverrouille, isTrue);
    });

    testWidgets('Face ID échoue, repli sur le code', (tester) async {
      final biometrie = FausseBiometrie(TypeBiometrie.faceId);
      var deverrouille = false;
      await pomper(
        tester,
        await serviceActif(
          biometrie: biometrie,
          methode: MethodeDeverrouillage.faceId,
        ),
        onDeverrouille: () => deverrouille = true,
      );
      await tester.pump();
      expect(biometrie.tentatives, 1);
      expect(find.text('Face ID'), findsOneWidget);
      expect(
        find.text('Face ID n’a pas abouti. Entrez votre code.'),
        findsOneWidget,
      );
      for (final chiffre in ['2', '4', '6', '8']) {
        await tester.tap(find.text(chiffre));
        await tester.pump();
      }
      await tester.pump();
      expect(deverrouille, isTrue);
    });

    testWidgets('Empreinte reconnue déverrouille', (tester) async {
      var deverrouille = false;
      await pomper(
        tester,
        await serviceActif(
          biometrie: FausseBiometrie(TypeBiometrie.empreinte, reconnait: true),
          methode: MethodeDeverrouillage.empreinte,
        ),
        onDeverrouille: () => deverrouille = true,
      );
      await tester.pump();
      expect(find.text('Empreinte'), findsOneWidget);
      expect(deverrouille, isTrue);
    });
  });
}
