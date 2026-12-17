import 'package:esystem_church/config/app_config.dart';
import 'package:esystem_church/services/session_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot 6 pilote MEC SHILO, simulation seulement.
/// Données fictives, aucune donnée réelle écrite.
/// Défaut trouvé au lancement Linux natif : trousseau verrouillé
/// faisait échouer AppState.init avant l'écran de connexion.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  test('trousseau verrouillé, démarrage sans session, aucun plantage',
      () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async {
      throw PlatformException(
        code: 'Libsecret error',
        message: 'Failed to unlock the keyring',
      );
    });

    final store = SessionStore();
    expect(await store.readToken(), isNull);
    expect(await store.readRefreshToken(), isNull);
    expect(await store.readApiUrl(), AppConfig.defaultApiBaseUrl);
    await store.saveToken('jeton-fictif');
    await store.saveRefreshToken('rafraichissement-fictif');
    await store.saveApiUrl('https://exemple.test');
    await store.clearToken();
    await store.clearRefreshToken();
  });
}
