import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../widgets/menu_esc.dart';
import 'a_propos_screen.dart';
import 'a_traiter_screen.dart';
import 'assistant_fidele_screen.dart';
import 'camps_fidele_screen.dart';
import 'chaine_priere_screen.dart';
import 'cotisations_screen.dart';
import 'ecole_biblique_screen.dart';
import 'journal_screen.dart';
import 'mes_attestations_screen.dart';
import 'parametres_fidele_screen.dart';
import 'recherche_globale_screen.dart';
import 'rendez_vous_screen.dart';
import 'temoignages_screen.dart';
import 'transparence_screen.dart';

/// Menu complet et définitif du fidèle, lot 5, façon Facebook.
/// Carte fidèle en tête avec chevron Profil, recherche pilule,
/// groupes plats Ma vie, Mon église, Compte. Chaque entrée une
/// seule fois, aucun doublon avec les onglets Bible, Carte et
/// Clavardage, aucun accès admin. À traiter mène à son écran
/// dédié avec le compteur réel des annonces non lues.
class MenuFideleScreen extends StatefulWidget {
  const MenuFideleScreen({super.key});

  @override
  State<MenuFideleScreen> createState() => _MenuFideleScreenState();
}

class _MenuFideleScreenState extends State<MenuFideleScreen> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte?> _carteFuture;
  int? _aTraiter;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api
        .getMaCarte()
        .then<MaCarte?>((carte) => carte)
        .catchError((_) => null);
    _chargerATraiter();
  }

  Future<void> _chargerATraiter() async {
    try {
      final elements = await chargerATraiter(context.read<AppState>());
      if (!mounted) return;
      setState(() => _aTraiter = compteurATraiter(elements));
    } catch (_) {
      // Sans donnée lisible, aucun compteur affiché.
    }
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder:
                (_) => Theme(
                  data: AppTheme.themeMembre(Theme.of(context)),
                  child: ecran,
                ),
          ),
        )
        .then((_) => _chargerATraiter());
  }

  EntreeMenuEsc _entree(
    String icone,
    String titre,
    String sousTitre,
    Widget ecran, {
    int? compteur,
  }) {
    return EntreeMenuEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      compteur: compteur,
      onTap: () => _ouvrir(ecran),
    );
  }

  String _initiales(String nom) {
    final mots = nom.split(' ').where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return '?';
    if (mots.length == 1) return mots.first[0].toUpperCase();
    return (mots.first[0] + mots.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<FideleProfil>(
      future: _profilFuture,
      builder: (context, snapshot) {
        final profil = snapshot.data;
        final nom = profil?.user.fullName ?? state.user?.fullName ?? '';
        return FutureBuilder<MaCarte?>(
          future: _carteFuture,
          builder: (context, carteSnapshot) {
            final matricule =
                carteSnapshot.data?.member.matricule ?? profil?.matricule;
            final sousTitre = [
              if (matricule != null && matricule.isNotEmpty) matricule,
              if (profil != null) profil.church.name,
            ].join(' · ');
            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                CarteEnteteMenu(
                  avatar: CircleAvatar(
                    radius: 26,
                    backgroundColor: PaletteEsc.boutonSecondaire,
                    backgroundImage:
                        profil?.user.photoUrl != null
                            ? NetworkImage(profil!.user.photoUrl!)
                            : null,
                    child:
                        profil?.user.photoUrl == null
                            ? Text(
                              _initiales(nom),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.texte,
                              ),
                            )
                            : null,
                  ),
                  nom: nom.isEmpty ? 'Mon compte' : nom,
                  sousTitre: sousTitre,
                  action: 'Profil',
                  onTap: () => _ouvrir(const ParametresFideleScreen()),
                ),
                RecherchePiluleMenu(
                  onTap: () => _ouvrir(const RechercheGlobaleScreen()),
                ),
                GroupeMenuEsc(
                  titre: 'Ma vie',
                  entrees: [
                    _entree(
                      'circle-alert',
                      'À traiter',
                      'Annonces non lues de mon église',
                      const ATraiterScreen(),
                      compteur: _aTraiter,
                    ),
                    _entree(
                      'pencil',
                      'Mon journal',
                      'Mes notes et mes rêves',
                      const JournalScreen(),
                    ),
                    _entree(
                      'wallet',
                      'Mes cotisations',
                      'Mes cotisations et mes reçus',
                      const CotisationsScreen(),
                    ),
                    _entree(
                      'award',
                      'Mes attestations',
                      'Mes attestations annuelles',
                      const MesAttestationsScreen(),
                    ),
                    _entree(
                      'tent',
                      'Mes camps',
                      'Camps de mon église',
                      const CampsFideleScreen(),
                    ),
                    _entree(
                      'calendar-check',
                      'Prendre rendez-vous',
                      'Rendez-vous avec mon église',
                      const RendezVousScreen(),
                    ),
                    _entree(
                      'mic',
                      'Témoignages',
                      'Témoignages de mon église',
                      const TemoignagesScreen(),
                    ),
                  ],
                ),
                GroupeMenuEsc(
                  titre: 'Mon église',
                  entrees: [
                    _entree(
                      'flame',
                      'Chaîne de prière',
                      'Créneaux de prière de mon église',
                      const ChainePriereScreen(),
                    ),
                    _entree(
                      'graduation-cap',
                      'École biblique',
                      'Cours et parcours de formation',
                      const EcoleBibliqueScreen(),
                    ),
                    _entree(
                      'eye',
                      'Transparence financière',
                      'Les finances de mon église en lecture',
                      const TransparenceScreen(),
                    ),
                    _entree(
                      'message-circle-question',
                      'Assistant ESC',
                      'Aide guidée dans l’application',
                      const AssistantFideleScreen(),
                    ),
                  ],
                ),
                GroupeMenuEsc(
                  titre: 'Compte',
                  entrees: [
                    _entree(
                      'settings',
                      'Réglages',
                      'Paramètres de mon compte',
                      const ParametresFideleScreen(),
                    ),
                    _entree(
                      'info',
                      'À propos',
                      'À propos de e-System Church',
                      const AProposScreen(),
                    ),
                    EntreeMenuEsc(
                      icone: 'log-out',
                      titre: 'Se déconnecter',
                      destructif: true,
                      onTap: () => context.read<AppState>().logout(),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}
