import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

/// Persistance locale : jeton JWT + jeton de rafraîchissement + URL de l'API.
/// `flutter_secure_storage` fonctionne aussi sur le web.
///
/// Lot 6 pilote : trousseau système verrouillé ou absent, Linux
/// notamment, ne bloque jamais le démarrage. Lecture en échec vaut
/// aucune session, écriture en échec vaut session non persistée.
/// Aucun jeton n'est gardé ailleurs en clair.
class SessionStore {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'esystem_token';
  static const _refreshTokenKey = 'esystem_refresh_token';
  static const _apiUrlKey = 'esystem_api_url';

  Future<String?> _lire(String cle) async {
    try {
      return await _storage.read(key: cle);
    } catch (_) {
      return null;
    }
  }

  Future<void> _ecrire(String cle, String? valeur) async {
    try {
      if (valeur == null) {
        await _storage.delete(key: cle);
      } else {
        await _storage.write(key: cle, value: valeur);
      }
    } catch (_) {
      // Trousseau indisponible, session gardée en mémoire seulement.
    }
  }

  Future<String?> readToken() => _lire(_tokenKey);

  Future<void> saveToken(String token) => _ecrire(_tokenKey, token);

  Future<void> clearToken() => _ecrire(_tokenKey, null);

  Future<String?> readRefreshToken() => _lire(_refreshTokenKey);

  Future<void> saveRefreshToken(String token) =>
      _ecrire(_refreshTokenKey, token);

  Future<void> clearRefreshToken() => _ecrire(_refreshTokenKey, null);

  Future<String> readApiUrl() async =>
      (await _lire(_apiUrlKey)) ?? AppConfig.defaultApiBaseUrl;

  Future<void> saveApiUrl(String url) => _ecrire(_apiUrlKey, url);
}
