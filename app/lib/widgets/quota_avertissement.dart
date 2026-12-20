import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../screens/abonnement_screen.dart';
import '../utils/plateforme.dart';

/// Avertissement quota avant import, décision Axel.
/// Quota actuel et maximum, message forfait supérieur,
/// bouton Abonnement. Mobile natif, message neutre, aucun bouton.
class QuotaAvertissement extends StatelessWidget {
  final Map<String, dynamic>? quota;
  final String type;

  const QuotaAvertissement({
    super.key,
    required this.quota,
    required this.type,
  });

  bool get plein => quota?['plein'] == true;

  @override
  Widget build(BuildContext context) {
    final q = quota;
    if (q == null || !plein) return const SizedBox.shrink();
    final message = q['message'] as String?;
    final actuel = type == 'annexes' ? q['annexes'] : q['membres'];
    final maximum = type == 'annexes' ? q['annexes_max'] : q['membres_max'];
    return Card(
      key: Key('quota_avertissement_$type'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.credit_card_outlined,
                  color: PaletteEsc.bleu,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    surMobileSansAchat
                        ? 'Quota atteint'
                        : 'Abonnement à mettre à jour',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                if (actuel != null && maximum != null)
                  Text(
                    '$actuel / $maximum',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleu,
                    ),
                  ),
              ],
            ),
            if (surMobileSansAchat ||
                (message != null && message.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Text(
                surMobileSansAchat
                    ? 'Plafond atteint, ajouts verrouillés.'
                    : message!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  height: 1.35,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
            if (!surMobileSansAchat && q['action'] == 'abonnement') ...[
              const SizedBox(height: 12),
              FilledButton(
                key: Key('quota_bouton_abonnement_$type'),
                onPressed:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AbonnementScreen(),
                      ),
                    ),
                child: const Text('Abonnement'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
