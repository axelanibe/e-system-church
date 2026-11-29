import 'package:flutter/material.dart';

import '../widgets/common_widgets.dart';
import 'settings_screen.dart';

/// Paiements automatiques (maquette du 29/11, écran 13) : UI
/// SEULEMENT. Aucun moteur de prélèvements récurrents n'existe :
/// aucune route, aucune table côté serveur — l'état vide est donc
/// l'état réel, pas une maquette. Le bouton « Programmer un
/// prélèvement » renvoie vers les comptes marchands des Réglages
/// (aucun formulaire de programmation n'est construit) et le second
/// bouton ouvre les Réglages directement sur l'onglet Clés API.
class PaiementsAutomatiquesScreen extends StatelessWidget {
  const PaiementsAutomatiquesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paiements automatiques')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const SectionTitle(title: 'Prélèvements programmés'),
                        const CircleAvatar(
                          radius: 22,
                          child: Icon(Icons.credit_card_outlined),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Aucun prélèvement programmé.',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Nécessite un compte marchand actif dans Réglages et confidentialité.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Configurez un compte marchand dans Réglages et confidentialité.'),
                              ),
                            );
                          },
                          child: const Text('Programmer un prélèvement',
                              style: TextStyle(fontSize: 13.5)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionTitle(title: 'Comptes utilisés'),
                        const Text(
                          'Wave, Orange Money, MTN Mobile Money',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13.5),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Les clés marchandes et API se saisissent uniquement dans Réglages et confidentialité.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    const SettingsScreen(ongletInitial: 2),
                              ),
                            );
                          },
                          child: const Text(
                              'Aller aux Clés marchandes & API',
                              style: TextStyle(fontSize: 13.5)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
