import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../utils/plateforme.dart';
import '../widgets/cartes_paiement_section.dart';
import 'a_propos_screen.dart';
import 'compte_lot7_screens.dart';
import 'deux_fa_screen.dart';
import 'langue_donnees_screen.dart';
import 'sauvegarde_screen.dart';
import 'verrouillage_screen.dart';

/// Paramètres fidèle. Titre unique, icônes distinctes, état
/// court à droite. Langue présente. Se déconnecter en bas,
/// bouton smart danger, session fermée, retour Connexion par
/// le shell. Mot de passe dans Verrouillage de sécurité.
class ParametresFideleScreen extends StatelessWidget {
  const ParametresFideleScreen({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Paramètres'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
        children: [
          ListeMaquette(
            enfants: [
              LigneMaquette(
                icone: 'lock',
                titre: 'Verrouillage de sécurité',
                sousTitre: sousTitreVerrouillage(verrouillage),
                onTap:
                    () => _ouvrir(
                      context,
                      ecranReglagesVerrouillage(verrouillage),
                    ),
              ),
              LigneMaquette(
                icone: 'fingerprint',
                titre: 'Double authentification',
                onTap: () => _ouvrir(context, const DeuxFaScreen()),
              ),
              if (!surMobileSansAchat)
                LigneMaquette(
                  icone: 'id-card',
                  titre: 'Carte de paiement',
                  onTap:
                      () => _ouvrir(
                        context,
                        const Scaffold(
                          backgroundColor: PaletteEsc.surface,
                          appBar: AppBarMaquette(
                            title: Text('Carte de paiement'),
                          ),
                          body: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(14, 14, 14, 104),
                            child: CartesPaiementSection(),
                          ),
                        ),
                      ),
                ),
              LigneMaquette(
                icone: 'cloud-upload',
                titre: 'Sauvegarde',
                onTap: () => _ouvrir(context, const SauvegardeScreen()),
              ),
              LigneMaquette(
                icone: 'church',
                titre: 'À propos',
                onTap: () => _ouvrir(context, const AProposScreen()),
              ),
              LigneMaquette(
                icone: 'book-open',
                titre: 'Langue',
                sousTitre: 'Français, English',
                onTap: () => _ouvrir(context, const LangueDonneesScreen()),
              ),
              LigneMaquette(
                icone: 'log-out',
                titre: 'Se déconnecter',
                separateur: false,
                onTap: () => context.read<AppState>().logout(),
              ),
            ],
          ),
          const TitreSectionMaquette(titre: 'Compte personnel', haut: 8),
          ListeMaquette(
            enfants: [
              LigneMaquette(
                icone: 'trash-2',
                titre: 'Supprimer mon compte',
                sousTitre:
                    context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libelleConservee ??
                    'Votre compte seulement, église conservée',
                danger: true,
                separateur: false,
                onTap: () => _ouvrir(context, const SupprimerCompteScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
