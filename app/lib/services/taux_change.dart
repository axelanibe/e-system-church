import 'dart:convert';

import 'package:http/http.dart' as http;

/// Taux du jour réel, source nommée. Aucun taux inventé.
/// Échec API, taux null, état clair affiché, prix FCFA seul.
class TauxChange {
  /// Unités de devise cible pour 1 FCFA.
  final double taux;
  final String deviseCible;
  final String dateTaux;
  final String source;

  const TauxChange({
    required this.taux,
    required this.deviseCible,
    required this.dateTaux,
    required this.source,
  });
}

class TauxChangeService {
  final http.Client _client;

  TauxChangeService({http.Client? client}) : _client = client ?? http.Client();

  /// Source publique sans clé, ExchangeRate-API, taux quotidiens.
  /// Retourne null si API absente, devise absente ou réponse invalide.
  Future<TauxChange?> tauxDuJour({
    required String codeBase,
    required String codeCible,
  }) async {
    if (codeBase == codeCible) return null;
    try {
      final reponse = await _client
          .get(Uri.parse('https://open.er-api.com/v6/latest/$codeBase'))
          .timeout(const Duration(seconds: 10));
      if (reponse.statusCode != 200) return null;
      final json = jsonDecode(reponse.body) as Map<String, dynamic>;
      if (json['result'] != 'success') return null;
      final taux = (json['rates'] as Map<String, dynamic>?)?[codeCible];
      if (taux is! num || taux <= 0) return null;
      final maj = json['time_last_update_utc'] as String? ?? '';
      return TauxChange(
        taux: taux.toDouble(),
        deviseCible: codeCible,
        dateTaux: maj,
        source: 'ExchangeRate-API',
      );
    } catch (_) {
      return null;
    }
  }
}
