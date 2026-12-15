import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../services/preferences_locales.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../widgets/cartes_paiement_section.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/common_widgets.dart';
import 'a_propos_screen.dart';
import 'compte_lot7_screens.dart';
import 'fonctions_replacees_screen.dart';
import 'langue_donnees_screen.dart';
import 'verrouillage_screen.dart';

/// Paramètres fidèle. Six entrées seulement.
/// Sécurité et rôles rangés ici. Correction membre par le nom.
class ParametresFideleScreen extends StatefulWidget {
  const ParametresFideleScreen({super.key});

  @override
  State<ParametresFideleScreen> createState() => _ParametresFideleScreenState();
}

class _ParametresFideleScreenState extends State<ParametresFideleScreen> {
  late Future<FideleProfil> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMoi();
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  String _roleLisible(String role) {
    return switch (role) {
      'admin_eglise' => 'Admin église',
      'tresorier' => 'Trésorier',
      'responsable_culte' => 'Responsable de culte',
      'membre' => 'Membre',
      _ => role,
    };
  }

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<PreferencesLocales>();
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Paramètres'),
      ),
      body: FutureBuilder<FideleProfil>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: snapshot.error.toString(),
              onRetry:
                  () => setState(() {
                    _future = context.read<AppState>().api.getMoi();
                  }),
            );
          }
          final profil = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              const MaquetteTitreEcran(titre: 'Paramètres'),
              MaquetteGroupeMenu(
                icone: 'settings',
                titre: 'Compte',
                lignes: [
                  MaquetteLigneMenu(
                    icone: 'shield',
                    titre: 'Sécurité',
                    etiquette:
                        (verrouillage?.actif ?? false) ? 'Activé' : 'Désactivé',
                    onTap: () => _ouvrir(const _SecuriteFideleScreen()),
                  ),
                  MaquetteLigneMenu(
                    icone: 'users-round',
                    titre: 'Rôles et responsables',
                    etiquette: _roleLisible(profil.role),
                    onTap:
                        () => _ouvrir(
                          _RolesFideleScreen(
                            role: _roleLisible(profil.role),
                            matricule: profil.matricule,
                            eglise: profil.church.name,
                          ),
                        ),
                  ),
                  MaquetteLigneMenu(
                    icone: 'credit-card',
                    titre: 'Carte de paiement',
                    onTap: () => _ouvrir(const _CarteFideleScreen()),
                  ),
                  MaquetteLigneMenu(
                    icone: 'languages',
                    titre: 'Langue',
                    etiquette: preferences.estAnglais ? 'English' : 'Français',
                    onTap: () => _ouvrir(const LangueDonneesScreen()),
                  ),
                  MaquetteLigneMenu(
                    icone: 'info',
                    titre: 'À propos',
                    onTap: () => _ouvrir(_AProposFideleScreen(profil: profil)),
                  ),
                  MaquetteLigneMenu(
                    icone: 'log-out',
                    titre: 'Se déconnecter',
                    onTap: () => context.read<AppState>().logout(),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SecuriteFideleScreen extends StatelessWidget {
  const _SecuriteFideleScreen();

  @override
  Widget build(BuildContext context) {
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Sécurité'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          MaquetteGroupeMenu(
            icone: 'shield',
            titre: 'Sécurité',
            lignes: [
              MaquetteLigneMenu(
                icone: 'lock',
                titre: 'Verrouillage',
                etiquette: sousTitreVerrouillage(verrouillage),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ecranReglagesVerrouillage(verrouillage),
                      ),
                    ),
              ),
              MaquetteLigneMenu(
                icone: 'key',
                titre: 'Changer mon mot de passe',
                onTap: () => showChangePasswordDialog(context),
              ),
              MaquetteLigneMenu(
                icone: 'circle-alert',
                titre: 'Utilisateurs bloqués',
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const UtilisateursBloquesScreen(),
                      ),
                    ),
              ),
              MaquetteLigneMenu(
                icone: 'trash-2',
                titre: 'Supprimer mon compte',
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SupprimerCompteScreen(),
                      ),
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RolesFideleScreen extends StatelessWidget {
  const _RolesFideleScreen({
    required this.role,
    required this.matricule,
    required this.eglise,
  });

  final String role;
  final String? matricule;
  final String eglise;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Rôles et responsables'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          MaquetteGroupeMenu(
            icone: 'users-round',
            titre: 'Mon rôle',
            lignes: [
              MaquetteLigneMenu(
                icone: 'user',
                titre: role,
                etiquette: 'Lecture seule',
                onTap: () {},
              ),
              if (matricule != null && matricule!.isNotEmpty)
                MaquetteLigneMenu(
                  icone: 'id-card',
                  titre: matricule!,
                  onTap: () {},
                ),
              MaquetteLigneMenu(icone: 'church', titre: eglise, onTap: () {}),
            ],
          ),
        ],
      ),
    );
  }
}

class _CarteFideleScreen extends StatelessWidget {
  const _CarteFideleScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Carte de paiement'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          const CartesPaiementSection(),
          const SizedBox(height: 16),
          MaquetteGroupeMenu(
            icone: 'wallet',
            titre: 'Portefeuille',
            lignes: [
              MaquetteLigneMenu(
                icone: 'wallet',
                titre: 'Carte portefeuille',
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CartePortefeuilleScreen(),
                      ),
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AProposFideleScreen extends StatelessWidget {
  const _AProposFideleScreen({required this.profil});

  final FideleProfil profil;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('À propos'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          MaquetteGroupeMenu(
            icone: 'info',
            titre: 'Aide',
            lignes: [
              MaquetteLigneMenu(
                icone: 'church',
                titre: profil.church.name,
                etiquette: profil.church.city,
                onTap: () {},
              ),
              MaquetteLigneMenu(
                icone: 'info',
                titre: 'À propos',
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AProposScreen(),
                      ),
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
