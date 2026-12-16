import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../widgets/bouton_smart_fidele.dart';
import 'assistant_fidele_screen.dart';
import 'compte_lot7_screens.dart';
import 'journal_screen.dart';
import 'ma_cellule_transfert_screen.dart';
import 'mon_eglise_screen.dart';
import 'prieres_screen.dart';
import 'recherche_globale_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'camps_fidele_screen.dart';
import 'ecole_biblique_screen.dart';
import 'mes_attestations_screen.dart';
import 'offrir_abonnement_screen.dart';
import 'parametres_fidele_screen.dart';
import 'temoignages_screen.dart';

/// Menu fidèle, maquette exacte. Titre Menu, carte bleue,
/// groupes, lignes titre seul. Aucun sous-titre.
/// Aucun signe de navigation à droite.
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

  Future<void> _ouvrir(Widget ecran) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder:
            (_) => Theme(
              data: AppTheme.themeMembre(Theme.of(context)),
              child: ecran,
            ),
      ),
    );
  }

  MaquetteLigneMenu _ligne(String icone, String titre, Widget ecran) {
    return MaquetteLigneMenu(
      icone: icone,
      titre: titre,
      onTap: () => _ouvrir(ecran),
    );
  }

  Widget _carteCode({
    required String nom,
    required String? photoUrl,
    required String? matricule,
    required String? code,
    required String? nomEglise,
    required VoidCallback? onNom,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              MaquetteAvatar(
                nom: nom,
                photoUrl: photoUrl,
                taille: 44,
                surBleu: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            button: onNom != null,
                            label: nom,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: onNom,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: MaquetteNomUneLigne(
                                    texte: nom,
                                    style: MaquetteTokens.texte(
                                      taille: 15,
                                      poids: FontWeight.w700,
                                      couleur: MaquetteTokens.blanc,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (onNom != null)
                          const IconeLucide(
                            nom: 'pencil',
                            taille: 18,
                            couleur: MaquetteTokens.blanc,
                          ),
                      ],
                    ),
                    if (nomEglise != null && nomEglise.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      MaquetteNomUneLigne(
                        texte: nomEglise,
                        style: MaquetteTokens.texte(
                          taille: 12.5,
                          couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 14,
                      children: [
                        if (matricule != null && matricule.isNotEmpty)
                          Text(
                            'Matricule $matricule',
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              poids: FontWeight.w700,
                              couleur: MaquetteTokens.blanc.withValues(
                                alpha: 0.92,
                              ),
                            ),
                          ),
                        if (code != null && code.isNotEmpty)
                          Text(
                            'Code fidèle $code',
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              poids: FontWeight.w700,
                              couleur: MaquetteTokens.blanc.withValues(
                                alpha: 0.92,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<FideleProfil>(
      future: _profilFuture,
      builder: (context, snapshot) {
        final profil = snapshot.data;
        final nom = profil?.user.fullName ?? state.user?.fullName ?? 'Membre';
        return FutureBuilder<MaCarte?>(
          future: _carteFuture,
          builder: (context, carteSnapshot) {
            final matricule =
                carteSnapshot.data?.member.matricule ?? profil?.matricule;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
              children: [
                const MaquetteTitreEcran(titre: 'Menu'),
                _carteCode(
                  nom: nom,
                  photoUrl: profil?.user.photoUrl ?? state.user?.photoUrl,
                  matricule: matricule,
                  code: profil?.church.code ?? state.church?.code,
                  nomEglise: profil?.church.name ?? state.church?.name,
                  onNom:
                      profil == null
                          ? null
                          : () async {
                            await _ouvrir(
                              ModifierProfilScreen(user: profil.user),
                            );
                            if (!mounted) return;
                            setState(() {
                              _profilFuture =
                                  context.read<AppState>().api.getMoi();
                            });
                          },
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: MaquetteRecherche(
                    onTap: () => _ouvrir(const RechercheGlobaleScreen()),
                  ),
                ),
                MaquetteGroupeMenu(
                  icone: 'church',
                  titre: 'Vie de l’église',
                  lignes: [
                    _ligne(
                      'graduation-cap',
                      'École biblique',
                      const EcoleBibliqueScreen(),
                    ),
                    _ligne('tent', 'Mes camps', const CampsFideleScreen()),
                    _ligne(
                      'calendar-days',
                      'Calendrier',
                      const CalendrierAnnuelScreen(),
                    ),
                    _ligne(
                      'message-square-heart',
                      'Témoignages',
                      const TemoignagesScreen(),
                    ),
                    _ligne('flame', 'Prière', const PrieresScreen()),
                    _ligne(
                      'users-round',
                      'Ma cellule',
                      const MaCelluleScreen(),
                    ),
                    _ligne('building-2', 'Mon église', const MonEgliseScreen()),
                  ],
                ),
                MaquetteGroupeMenu(
                  icone: 'user',
                  titre: 'Mon espace',
                  lignes: [
                    _ligne('book', 'Journal', const JournalScreen()),
                    _ligne(
                      'heart',
                      'Offrir l’abonnement',
                      const OffrirAbonnementScreen(),
                    ),
                    _ligne(
                      'award',
                      'Mes attestations',
                      const MesAttestationsScreen(),
                    ),
                    _ligne(
                      'sparkles',
                      'Assistant',
                      const AssistantFideleScreen(),
                    ),
                    _ligne(
                      'settings',
                      'Paramètres',
                      const ParametresFideleScreen(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                BoutonSmartFidele(
                  icone: 'log-out',
                  label: 'Se déconnecter',
                  style: BoutonSmartStyle.danger,
                  onPressed: () => context.read<AppState>().logout(),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
