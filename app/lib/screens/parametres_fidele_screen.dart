import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../widgets/cartes_paiement_section.dart';
import 'a_propos_screen.dart';
import 'compte_lot7_screens.dart';
import 'deux_fa_screen.dart';
import 'langue_donnees_screen.dart';
import 'sauvegarde_screen.dart';
import 'verrouillage_screen.dart';

/// Paramètres fidèle, maquette refonte : verrouillage, double
/// authentification, carte de paiement, sauvegarde, à propos,
/// langue, se déconnecter, supprimer mon compte.
/// Mot de passe dans Verrouillage de sécurité.
class ParametresFideleScreen extends StatelessWidget {
  const ParametresFideleScreen({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Paramètres'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
        children: [
          MaquetteGroupeMenu(
            icone: 'settings',
            titre: 'Paramètres',
            lignes: [
              MaquetteLigneMenu(
                icone: 'shield',
                titre: 'Verrouillage de sécurité',
                etiquette: sousTitreVerrouillage(verrouillage),
                onTap: () =>
                    _ouvrir(context, ecranReglagesVerrouillage(verrouillage)),
              ),
              MaquetteLigneMenu(
                icone: 'shield',
                titre: 'Double authentification',
                onTap: () => _ouvrir(context, const DeuxFaScreen()),
              ),
              MaquetteLigneMenu(
                icone: 'credit-card',
                titre: 'Carte de paiement',
                onTap: () => _ouvrir(
                  context,
                  const Scaffold(
                    backgroundColor: MaquetteTokens.surface,
                    appBar: AppBarMaquette(title: Text('Carte de paiement')),
                    body: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(14, 14, 14, 104),
                      child: CartesPaiementSection(),
                    ),
                  ),
                ),
              ),
              MaquetteLigneMenu(
                icone: 'hard-drive',
                titre: 'Sauvegarde',
                onTap: () => _ouvrir(context, const SauvegardeScreen()),
              ),
              MaquetteLigneMenu(
                icone: 'info',
                titre: 'À propos',
                onTap: () => _ouvrir(context, const AProposScreen()),
              ),
              MaquetteLigneMenu(
                icone: 'languages',
                titre: 'Langue',
                onTap: () => _ouvrir(context, const LangueDonneesScreen()),
              ),
              MaquetteLigneMenu(
                icone: 'log-out',
                titre: 'Se déconnecter',
                onTap: () => context.read<AppState>().logout(),
              ),
              MaquetteLigneMenu(
                icone: 'trash-2',
                titre: 'Supprimer mon compte',
                onTap: () => _ouvrir(context, const SupprimerCompteScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
