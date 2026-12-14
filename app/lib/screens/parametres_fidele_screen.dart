import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/fidele.dart';
import '../services/preferences_locales.dart';
import '../services/verrouillage_securite.dart';
import '../services/t12_strings.dart';
import '../state/app_state.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import 'verrouillage_screen.dart';
import 'a_propos_screen.dart';
import 'compte_lot7_screens.dart';
import 'langue_donnees_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/cartes_paiement_section.dart';
import 'fonctions_replacees_screen.dart';

/// Paramètres du fidèle : profil modifiable réel (nom, e-mail,
/// téléphone, lot 7), langue, taille du texte, mot de passe,
/// utilisateurs bloqués, suppression du compte, aide. La photo
/// reste non modifiable, aucun stockage durable côté serveur.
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

  Future<void> _changerMotDePasse() async {
    await showChangePasswordDialog(context);
  }

  void _aide(FideleProfil profil) {
    final eglise = profil.church;
    showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Aide'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Votre église : ${eglise.name}'),
                if (eglise.city != null && eglise.city!.isNotEmpty)
                  Text('Ville : ${eglise.city}'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Réglages')),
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
          final eglise = profil.church;
          final preferences = context.watch<PreferencesLocales>();
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
            children: [
              const TitreListeEsc(titre: 'Réglages'),
              const TitreSectionEsc(titre: 'Mon profil'),
              LignePlateEsc(
                icone: 'user',
                titre: profil.user.fullName,
                sousTitre: profil.user.email,
              ),
              if (profil.user.phone != null)
                LignePlateEsc(
                  icone: 'phone',
                  titre: profil.user.phone!,
                  sousTitre: 'Téléphone',
                ),
              if (profil.matricule != null)
                LignePlateEsc(
                  icone: 'id-card',
                  titre: 'Matricule : ${profil.matricule}',
                ),
              LignePlateEsc(
                icone: 'church',
                titre: eglise.name,
                sousTitre:
                    eglise.city == null || eglise.city!.isEmpty
                        ? null
                        : eglise.city,
              ),
              LignePlateEsc(
                icone: 'pencil',
                titre: 'Modifier mon profil',
                sousTitre: 'Nom, e-mail et téléphone',
                separateur: false,
                onTap: () async {
                  final change = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => ModifierProfilScreen(user: profil.user),
                    ),
                  );
                  if (change == true && mounted) {
                    setState(() {
                      _future = context.read<AppState>().api.getMoi();
                    });
                  }
                },
              ),
              const TitreSectionEsc(titre: 'Paiement et carte'),
              LignePlateEsc(
                icone: 'credit-card',
                titre: 'Carte de paiement',
                sousTitre: 'Quatre derniers chiffres seulement',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => const Scaffold(
                            appBar: AppBarMaquette(
                              title: Text('Carte de paiement'),
                            ),
                            body: SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(14, 14, 14, 104),
                              child: CartesPaiementSection(),
                            ),
                          ),
                    ),
                  );
                },
              ),
              LignePlateEsc(
                icone: 'wallet',
                titre: 'Carte portefeuille',
                sousTitre: 'Ma carte dans le portefeuille',
                separateur: false,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CartePortefeuilleScreen(),
                    ),
                  );
                },
              ),
              const TitreSectionEsc(titre: 'Sécurité'),
              Builder(
                builder: (context) {
                  final verrouillage = context.watch<VerrouillageSecurite?>();
                  return LignePlateEsc(
                    icone: 'lock',
                    titre: 'Verrouillage de sécurité',
                    sousTitre: sousTitreVerrouillage(verrouillage),
                    separateur: false,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder:
                              (_) => ecranReglagesVerrouillage(verrouillage),
                        ),
                      );
                    },
                  );
                },
              ),
              const TitreSectionEsc(titre: 'Compte'),
              LignePlateEsc(
                icone: 'lock',
                titre: 'Changer mon mot de passe',
                onTap: _changerMotDePasse,
              ),
              LignePlateEsc(
                icone: 'circle-alert',
                titre: 'Utilisateurs bloqués',
                sousTitre: 'Voir et débloquer',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UtilisateursBloquesScreen(),
                    ),
                  );
                },
              ),
              LignePlateEsc(
                icone: 'trash-2',
                titre: 'Supprimer mon compte',
                sousTitre: 'Efface vos données personnelles',
                separateur: false,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SupprimerCompteScreen(),
                    ),
                  );
                },
              ),
              const TitreSectionEsc(titre: 'Langue et texte'),
              LignePlateEsc(
                icone: 'languages',
                titre: 'Langue de l’application',
                sousTitre: preferences.estAnglais ? 'Anglais' : 'Français',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LangueDonneesScreen(),
                    ),
                  );
                },
              ),
              LignePlateEsc(
                icone: 'type',
                titre: 'Taille du texte',
                sousTitre: T12Strings(
                  preferences.estAnglais,
                ).nomTailleTexte(preferences.tailleTexte),
                separateur: false,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LangueDonneesScreen(),
                    ),
                  );
                },
              ),
              const TitreSectionEsc(titre: 'Aide'),
              LignePlateEsc(
                icone: 'info',
                titre: 'Aide',
                sousTitre: 'Mon église et son contact',
                onTap: () => _aide(profil),
              ),
              LignePlateEsc(
                icone: 'info',
                titre: 'À propos',
                sousTitre: 'À propos de e-System Church',
                separateur: false,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AProposScreen(),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
