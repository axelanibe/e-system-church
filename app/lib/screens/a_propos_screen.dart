import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// À propos : présentation de la plateforme, de ses espaces,
/// de son fondateur et des informations de version.
/// La structure visuelle de l'écran est conservée.
class AProposScreen extends StatelessWidget {
  const AProposScreen({super.key, this.fidele = false});

  /// Fidèle : logo, nom, slogan, version seulement.
  final bool fidele;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('À propos')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: 18,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    children: [
                      // Logo pro intact, fond blanc pur.
                      Image(
                        image: AssetImage('assets/logo-e-system-pro.png'),
                        width: 120,
                        height: 120,
                        fit: BoxFit.contain,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'e-System Church',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: PaletteEsc.texte,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'L’église sans frontières',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: PaletteEsc.texteSecondaire,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!fidele) ...[
                const SectionTitle(title: 'C’est quoi'),
                // Les deux paragraphes restent réunis dans la même carte.
                const Card(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'e-System Church est une plateforme de gestion destinée aux églises. Chaque communauté dispose de son propre espace et peut utiliser la plateforme en même temps que d’autres églises. Chaque fidèle reste rattaché à son église, sans confusion entre les différentes communautés.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Depuis une même application, chaque église peut suivre ses membres, ses cultes, ses finances, ses campagnes et ses attestations. La plateforme est accessible sur le web et sur téléphone, avec des données synchronisées.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionTitle(title: 'Son utilité'),
                const Card(
                  child: Column(
                    children: [
                      _UtiliteLigne(
                        icone: Icons.public_outlined,
                        qui: 'Plateforme',
                        quoi: 'Consulter l’ensemble des églises présentes sur la plateforme.',
                      ),
                      Divider(height: 1),
                      _UtiliteLigne(
                        icone: Icons.home_work_outlined,
                        qui: 'Église mère',
                        quoi: 'Administrer son église et assurer le suivi de ses annexes.',
                      ),
                      Divider(height: 1),
                      _UtiliteLigne(
                        icone: Icons.apartment_outlined,
                        qui: 'Annexes',
                        quoi: 'Gérer leur espace et les activités de leur église locale.',
                      ),
                      Divider(height: 1),
                      _UtiliteLigne(
                        icone: Icons.person_outlined,
                        qui: 'Fidèle',
                        quoi: 'Consulter sa carte de membre, sa Bible, ses cotisations et son journal, et échanger avec son église.',
                      ),
                    ],
                  ),
                ),
                ],
                const SectionTitle(title: 'Version'),
                // Version, fondateur et contact restent dans la même carte.
                const Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: IconeLucide(nom: 'info'),
                        title: Text(
                          'Version ${AppConfig.appVersion}',
                          style: TextStyle(fontSize: 13.5),
                        ),
                      ),
                      Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.auto_awesome_outlined),
                        title: Text(
                          'Fondateur',
                          style: TextStyle(fontSize: 13.5),
                        ),
                        subtitle: Text(
                          'Axel Maurice Anibe, créateur du projet',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                      Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.person_outlined),
                        title: Text(
                          'Axel Maurice Anibe',
                          style: TextStyle(fontSize: 13.5),
                        ),
                        subtitle: Text(
                          'Contact à ajouter une fois un numéro public confirmé',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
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

class _UtiliteLigne extends StatelessWidget {
  final IconData icone;
  final String qui;
  final String quoi;

  const _UtiliteLigne({
    required this.icone,
    required this.qui,
    required this.quoi,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icone, color: PaletteEsc.texteSecondaire),
      title: Text(
        qui,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
      ),
      subtitle: Text(quoi, style: const TextStyle(fontSize: 11.5)),
    );
  }
}
