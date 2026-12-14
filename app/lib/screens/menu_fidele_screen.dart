import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../widgets/menu_esc.dart';
import 'assistant_fidele_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'camps_fidele_screen.dart';
import 'ecole_biblique_screen.dart';
import 'enseignements_audio_screen.dart';
import 'mes_attestations_screen.dart';
import 'offrir_abonnement_screen.dart';
import 'parametres_fidele_screen.dart';
import 'temoignages_screen.dart';

/// Menu membre, lot 1. Liste plate, titre seul, aucune carte
/// raccourci, aucun sous-titre. Groupes Vie de l'église et
/// Mon espace. Code église en carte compacte en tête.
/// Cotisation, rendez-vous et chaîne de prière sur l'accueil,
/// hors Menu. Bible, Carte et Clavardage dans les onglets.
/// Assistant ici et dans la recherche, jamais flottant.
class MenuFideleScreen extends StatefulWidget {
  const MenuFideleScreen({super.key});

  @override
  State<MenuFideleScreen> createState() => _MenuFideleScreenState();
}

class _MenuFideleScreenState extends State<MenuFideleScreen> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte?> _carteFuture;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api
        .getMaCarte()
        .then<MaCarte?>((carte) => carte)
        .catchError((_) => null);
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Theme(
              data: AppTheme.themeMembre(Theme.of(context)),
              child: ecran,
            ),
      ),
    );
  }

  EntreeMenuEsc _entree(
    String icone,
    String titre,
    String sousTitre,
    Widget ecran,
  ) {
    return EntreeMenuEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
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
              padding: const EdgeInsets.only(bottom: 104),
              children: [
                CarteEnteteMenu(
                  avatar: CircleAvatar(
                    radius: 22,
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
                ),
                CarteCodeEglise(code: profil?.church.code),
                GroupeMenuEsc(
                  sousTitres: false,
                  limite: null,
                  titre: 'Vie de l’église',
                  entrees: [
                    _entree(
                      'graduation-cap',
                      'École biblique',
                      'Cours et parcours de formation',
                      const EcoleBibliqueScreen(),
                    ),
                    _entree(
                      'tent',
                      'Mes camps',
                      'Camps de mon église',
                      const CampsFideleScreen(),
                    ),
                    _entree(
                      'calendar-days',
                      'Calendrier',
                      'Événements de l’année',
                      const CalendrierAnnuelScreen(),
                    ),
                    _entree(
                      'circle-play',
                      'Enseignements',
                      'Enseignements de mon église',
                      const EnseignementsAudioScreen(),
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
                  sousTitres: false,
                  limite: null,
                  titre: 'Mon espace',
                  entrees: [
                    _entree(
                      'heart',
                      'Offrir l’abonnement',
                      'Pour mon église mère',
                      const OffrirAbonnementScreen(),
                    ),
                    _entree(
                      'award',
                      'Mes attestations',
                      'Mes attestations annuelles',
                      const MesAttestationsScreen(),
                    ),
                    _entree(
                      'message-circle-question',
                      'Assistant ESC',
                      'Aide guidée',
                      const AssistantFideleScreen(),
                    ),
                    _entree(
                      'settings',
                      'Réglages',
                      'Paramètres de mon compte',
                      const ParametresFideleScreen(),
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
