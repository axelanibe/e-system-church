import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'common_widgets.dart';

/// Confirmation identité mère avant envoi demande tutelle.
/// Lecture seule serveur, aucun code consommé avant confirmation.
Future<bool> confirmerDemandeTutelle(
  BuildContext context,
  String code,
) async {
  Map<String, dynamic> mere;
  try {
    mere = await context.read<AppState>().api.resoudreMereTutelle(code);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
  if (!context.mounted) return false;
  final nom = mere['nom'] as String? ?? 'Église mère';
  final ville = mere['ville'] as String?;
  final codeMere = mere['code'] as String?;
  final details = [
    if (ville != null && ville.isNotEmpty) ville,
    if (codeMere != null && codeMere.isNotEmpty) codeMere,
  ].join(' · ');
  final confirme = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: const Text('Demander la tutelle'),
          content: Text(
            details.isEmpty
                ? '$nom\nEn attente d’acceptation après envoi.'
                : '$nom\n$details\nEn attente d’acceptation après envoi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Retour'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Envoyer la demande'),
            ),
          ],
        ),
  );
  return confirme ?? false;
}

/// Attente après envoi, état visible, annulation possible ensuite.
Future<void> montrerDemandeEnvoyee(
  BuildContext context,
  String mere,
) async {
  await showDialog<void>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: const Text('Demande envoyée'),
          content: Text(
            'En attente d’acceptation par $mere. Votre église reste isolée.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Ouvrir mon église'),
            ),
          ],
        ),
  );
}

/// Confirmation annulation demande en attente.
Future<bool> confirmerAnnulationTutelle(BuildContext context) async {
  final confirme = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: const Text('Annuler la demande'),
          content: const Text('Votre église reste autonome.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Retour'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Annuler la demande'),
            ),
          ],
        ),
  );
  return confirme ?? false;
}
