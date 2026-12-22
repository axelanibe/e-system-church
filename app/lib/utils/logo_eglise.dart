import '../config/app_config.dart';

/// Résout un logo église stocké en base.
/// Téléversé, chemin relatif `/logos/...`, servi par l'API.
/// Externe, URL http ou https gardée telle quelle.
/// Sans cette résolution, web cherchait le logo sur le site
/// statique et natif recevait une URL invalide. Repli silencieux,
/// logo choisi apparemment sans effet.
String? resoudreUrlLogoEglise(String? url, {String? baseUrl}) {
  final propre = url?.trim() ?? '';
  if (propre.isEmpty) return null;
  if (propre.startsWith('http://') || propre.startsWith('https://')) {
    return propre;
  }
  if (!propre.startsWith('/')) return null;
  final base = (baseUrl?.trim().isNotEmpty == true
          ? baseUrl!.trim()
          : AppConfig.defaultApiBaseUrl)
      .replaceAll(RegExp(r'/+$'), '');
  return '$base$propre';
}
