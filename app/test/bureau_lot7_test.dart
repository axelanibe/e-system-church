import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:esystem_church/bureau/bureau_mise_a_jour.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('versions comparées sans retour silencieux', () {
    expect(comparerVersions('0.5.1', '0.5.0'), greaterThan(0));
    expect(comparerVersions('0.4.0', versionBureau), lessThan(0));
    expect(comparerVersions('0.1.0', versionBureau), lessThan(0));
    expect(
      const EtatMiseAJour(
        versionPrecedente: '0.1.0',
        installee: true,
      ).retourPossible,
      isTrue,
    );
  });

  test('manifeste signé Ed25519 et empreinte vérifiés', () async {
    final paire = await Ed25519().newKeyPair();
    final publique = await paire.extractPublicKey();
    final octets = utf8.encode('installateur fictif');
    final brouillon = ManifesteMiseAJour(
      version: '0.2.1',
      url: 'https://exemple.test/e-system.exe',
      sha256: sha256.convert(octets).toString(),
      signature: '',
      notes: 'Correction',
    );
    final signature = await Ed25519().sign(
      utf8.encode(brouillon.chargeUtile),
      keyPair: paire,
    );
    final manifeste = ManifesteMiseAJour(
      version: brouillon.version,
      url: brouillon.url,
      sha256: brouillon.sha256,
      signature: base64Encode(signature.bytes),
      notes: brouillon.notes,
    );
    final verificateur = VerificateurMiseAJour(
      clePubliqueBase64: base64Encode(publique.bytes),
    );
    expect(await verificateur.signatureValide(manifeste), isTrue);
    expect(verificateur.empreinteValide(octets, manifeste.sha256), isTrue);
    expect(verificateur.empreinteValide([1], manifeste.sha256), isFalse);
  });

  test('signature absente toujours refusée', () async {
    const manifeste = ManifesteMiseAJour(
      version: '9.0.0',
      url: 'https://exemple.test/x',
      sha256: '00',
      signature: '',
      notes: '',
    );
    expect(
      await VerificateurMiseAJour(
        clePubliqueBase64: '',
      ).signatureValide(manifeste),
      isFalse,
    );
  });
}
