import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/creation_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import 'cartes_membres_screen.dart';
import 'departements_screen.dart';
import 'familles_screen.dart';
import 'import_membres_screen.dart';
import 'member_detail_screen.dart';
import 'member_form_screen.dart';
import 'visiteurs_screen.dart';

/// Demande de segment pour MembresScreen. 0 Tous,
/// 1 Départements, 2 Familles, 3 Cellules, 4 Impression.
typedef DemandeOngletMembres = ({int onglet, int serie});

/// Filtres réels gardés pour compatibilité des tests.
class FiltresMembres {
  final String? fonction;
  final String? statut;
  final bool anniversaireDuMois;

  const FiltresMembres({
    this.fonction,
    this.statut,
    this.anniversaireDuMois = false,
  });

  int get compte =>
      (fonction == null ? 0 : 1) +
      (statut == null ? 0 : 1) +
      (anniversaireDuMois ? 1 : 0);

  bool get aucun => compte == 0;

  FiltresMembres copie({
    String? fonction,
    bool effacerFonction = false,
    String? statut,
    bool effacerStatut = false,
    bool? anniversaireDuMois,
  }) {
    return FiltresMembres(
      fonction: effacerFonction ? null : (fonction ?? this.fonction),
      statut: effacerStatut ? null : (statut ?? this.statut),
      anniversaireDuMois: anniversaireDuMois ?? this.anniversaireDuMois,
    );
  }

  bool correspond(Member membre, {DateTime? maintenant}) {
    if (fonction != null) {
      final f = membre.fonction?.trim() ?? '';
      if (fonction == 'Sans fonction') {
        if (f.isNotEmpty && f != 'Aucun') return false;
      } else if (f != fonction) {
        return false;
      }
    }
    if (statut != null) {
      final ok = switch (statut) {
        'actif' => membre.status == 'actif' && !membre.estAncien,
        'nouveau_converti' => membre.status == 'nouveau_converti',
        'inactif' => membre.status == 'inactif' && !membre.estAncien,
        'ancien' => membre.estAncien,
        _ => true,
      };
      if (!ok) return false;
    }
    if (anniversaireDuMois) {
      final naissance = DateTime.tryParse(membre.birthDate ?? '');
      if (naissance == null) return false;
      if (naissance.month != (maintenant ?? DateTime.now()).month) {
        return false;
      }
    }
    return true;
  }
}

/// Filtre unique Tous, maquette, branché statuts réels.
/// Actifs, En parcours, À visiter, Conseil, Anniversaires du mois.
bool correspondFiltreMaquette(
  Member membre,
  String filtre, {
  DateTime? maintenant,
}) {
  return switch (filtre) {
    'actif' => membre.status == 'actif' && !membre.estAncien,
    'parcours' =>
      membre.status == 'nouveau_converti' ||
          membre.statutRiche == 'en_formation' ||
          membre.statutRiche == 'nouveau_converti',
    'visiter' => membre.status == 'inactif' && !membre.estAncien,
    'conseil' => normaliserSansAccentsMaquette(
      membre.department ?? '',
    ).contains('conseil'),
    'anniversaire' => () {
      final naissance = DateTime.tryParse(membre.birthDate ?? '');
      return naissance != null &&
          naissance.month == (maintenant ?? DateTime.now()).month;
    }(),
    _ => true,
  };
}

/// Membres, maquette. Cinq segments. Entête selon onglet actif
/// seulement. Tous invitation et bouton Membre. Départements
/// bouton Département. Familles bouton Famille. Cellules bouton
/// Cellule. Impression trois points et Imprimer. Aucun flottant
/// dans les listes, aucun bouton générique doublé.
class MembresScreen extends StatefulWidget {
  final ValueNotifier<DemandeOngletMembres?>? demandeOnglet;
  final int segmentInitial;
  final ValueChanged<int>? onSegmentChanged;

  const MembresScreen({
    super.key,
    this.demandeOnglet,
    this.segmentInitial = 0,
    this.onSegmentChanged,
  });

  @override
  State<MembresScreen> createState() => _MembresScreenState();
}

class _MembresScreenState extends State<MembresScreen> {
  late int _segment;
  DonneesMembres? _donnees;
  String? _erreur;
  bool _chargement = true;
  String _filtre = 'tous';

  final _recherche = TextEditingController();
  String _requete = '';
  final _cleImpression = GlobalKey<CartesMembresScreenState>();

  @override
  void initState() {
    super.initState();
    _segment = widget.segmentInitial.clamp(0, 4);
    widget.demandeOnglet?.addListener(_appliquerDemande);
    _appliquerDemande();
    _charger();
  }

  @override
  void didUpdateWidget(covariant MembresScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.segmentInitial != widget.segmentInitial) {
      _segment = widget.segmentInitial.clamp(0, 4);
    }
  }

  @override
  void dispose() {
    widget.demandeOnglet?.removeListener(_appliquerDemande);
    _recherche.dispose();
    super.dispose();
  }

  void _appliquerDemande() {
    final demande = widget.demandeOnglet?.value;
    if (demande == null) return;
    final segment = demande.onglet.clamp(0, 4);
    if (segment != _segment && mounted) {
      setState(() => _segment = segment);
    } else {
      _segment = segment;
    }
    widget.onSegmentChanged?.call(segment);
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final donnees = await chargerDonneesMembres(context.read<AppState>().api);
      if (!mounted) return;
      setState(() {
        _donnees = donnees;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  List<Member> get _membresFiltres {
    final donnees = _donnees;
    if (donnees == null) return const [];
    final requete = normaliserSansAccentsMaquette(_requete);
    final membres =
        donnees.membres.where((m) {
          if (requete.isNotEmpty &&
              !normaliserSansAccentsMaquette(
                '${m.fullName} ${m.matricule} ${m.fonction ?? ''} '
                '${m.department ?? ''} ${m.statutAffiche}',
              ).contains(requete)) {
            return false;
          }
          return correspondFiltreMaquette(m, _filtre);
        }).toList()..sort((a, b) {
          if (_filtre == 'anniversaire') {
            final da = DateTime.tryParse(a.birthDate ?? '')?.day ?? 99;
            final db = DateTime.tryParse(b.birthDate ?? '')?.day ?? 99;
            if (da != db) return da.compareTo(db);
          }
          return a.fullName.compareTo(b.fullName);
        });
    return membres;
  }

  Future<void> _nouveauMembre() async {
    final cree = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const MemberFormScreen()));
    if (cree == true && mounted) {
      showSuccess(context, 'Membre ajouté.');
      await _charger();
    }
  }

  Future<void> _invitation() async {
    final state = context.read<AppState>();
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Invitation',
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LigneMaquette(
            icone: 'user-plus',
            titre: 'Inviter',
            onTap: () => Navigator.of(sheetContext).pop('inviter'),
          ),
          if (state.isAdmin && !state.lectureSeule)
            LigneMaquette(
              icone: 'download',
              titre: 'Importer',
              onTap: () => Navigator.of(sheetContext).pop('importer'),
            ),
          LigneMaquette(
            icone: 'users',
            titre: 'Visiteurs',
            separateur: false,
            onTap: () => Navigator.of(sheetContext).pop('visiteurs'),
          ),
        ],
      ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'inviter') {
      await _inviter();
    } else if (choix == 'importer') {
      final change = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const ImportMembresScreen()),
      );
      if (change == true && mounted) {
        showSuccess(context, 'Import terminé.');
        await _charger();
      }
    } else if (choix == 'visiteurs') {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const VisiteursScreen()));
    }
  }

  Future<void> _inviter() async {
    final emailController = TextEditingController();
    final nomController = TextEditingController();
    String? lien;
    await ouvrirCreationMaquette(
      context: context,
      titre: 'Invitation membre',
      libelleEnregistrer: 'Créer l’invitation',
      champs: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: emailController,
          label: 'Courriel *',
          keyboardType: TextInputType.emailAddress,
        ),
        dialogTextField(controller: nomController, label: 'Nom'),
      ],
      estValide: () => emailController.text.trim().contains('@'),
      messageInvalide: 'Entrez un courriel valide.',
      onEnregistrer: () async {
        try {
          lien = await context.read<AppState>().api.inviter(
            email: emailController.text.trim(),
            role: 'membre',
            fullName: nomController.text.trim().isEmpty
                ? null
                : nomController.text.trim(),
          );
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
    if (!mounted || lien == null) return;
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Invitation créée',
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LigneMaquette(
            icone: 'copy',
            titre: lien!,
            separateur: false,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: lien!));
              if (sheetContext.mounted) {
                showSuccess(sheetContext, 'Lien copié.');
              }
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _actionsEntete(AppState state) {
    final donnees = _donnees;
    final peutGerer = state.canManageMembers && donnees != null;
    return switch (_segment) {
      0 =>
        peutGerer
            ? [
                BoutonSurplusCompact(
                  tooltip: 'Invitation membre',
                  onTap: _invitation,
                ),
                const SizedBox(width: 8),
                BoutonSmartCompact(
                  libelle: 'Membre',
                  tooltip: 'Nouveau membre',
                  onTap: _nouveauMembre,
                ),
              ]
            : const [],
      1 =>
        peutGerer
            ? [
                BoutonSmartCompact(
                  libelle: 'Département',
                  tooltip: 'Nouveau département',
                  onTap: () =>
                      creerDepartementMaquette(context, donnees, _charger),
                ),
              ]
            : const [],
      2 =>
        !state.lectureSeule && donnees != null
            ? [
                BoutonSmartCompact(
                  libelle: 'Famille',
                  tooltip: 'Nouvelle famille',
                  onTap: () => creerFamilleOuTribuMaquette(
                    context,
                    donnees.membres,
                    _charger,
                  ),
                ),
              ]
            : const [],
      3 =>
        !state.lectureSeule && donnees != null
            ? [
                BoutonSmartCompact(
                  libelle: 'Cellule',
                  tooltip: 'Nouvelle cellule',
                  onTap: () =>
                      creerCelluleMaquette(context, donnees.membres, _charger),
                ),
              ]
            : const [],
      4 => [
        BoutonIconeEnteteMaquette(
          icone: 'more-horizontal',
          tooltip: 'Options, Membres, impression',
          fondBlanc: true,
          onPressed: () =>
              _cleImpression.currentState?.ouvrirOptionsImpression(),
        ),
        const SizedBox(width: 8),
        BoutonIconeEnteteMaquette(
          icone: 'printer',
          tooltip: 'Imprimer',
          bleu: true,
          onPressed: () => _cleImpression.currentState?.ouvrirImpression(),
        ),
      ],
      _ => const [],
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final donnees = _donnees;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: NomUneLigne(
                        texte: 'Membres',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    ..._actionsEntete(state),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentsMaquette(
                  libelles: const [
                    'Tous',
                    'Départements',
                    'Familles',
                    'Cellules',
                    'Impression',
                  ],
                  rangees: const [3, 2],
                  index: _segment,
                  onChanged: (i) {
                    setState(() => _segment = i);
                    widget.onSegmentChanged?.call(i);
                  },
                ),
              ],
            ),
          ),
          Expanded(child: _segmentContenu(state, donnees)),
        ],
      ),
    );
  }

  Widget _segmentContenu(AppState state, DonneesMembres? donnees) {
    if (_segment == 4) {
      return CartesMembresScreen(key: _cleImpression, integre: true);
    }
    if (_chargement) return const AppLoading();
    if (_erreur != null) return AppError(message: _erreur!, onRetry: _charger);
    final chargees = donnees!;
    return switch (_segment) {
      1 => DepartementsSegment(donnees: chargees, onChangement: _charger),
      2 => FamillesSegment(donnees: chargees, onChangement: _charger),
      3 => CellulesSegment(donnees: chargees, onChangement: _charger),
      _ => _tous(chargees),
    };
  }

  Widget _tous(DonneesMembres donnees) {
    final membres = _membresFiltres;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
        children: [
          RechercheMaquette(
            controller: _recherche,
            libelleAccessible: 'Rechercher un membre',
            onChanged: (v) => setState(() => _requete = v.trim()),
          ),
          const SizedBox(height: 12),
          FiltreDeroulantMaquette<String>(
            descripteur: DescripteurFiltreMaquette<String>(
              libelle: 'Filtrer',
              hintRecherche: 'Rechercher un filtre',
              valeur: _filtre,
              valeurParDefaut: 'tous',
              options: const [
                OptionFiltreMaquette<String>(
                  valeur: 'actif',
                  libelle: 'Actifs',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'parcours',
                  libelle: 'En parcours',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'visiter',
                  libelle: 'À visiter',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'conseil',
                  libelle: 'Conseil',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'anniversaire',
                  libelle: 'Anniversaires du mois',
                ),
              ],
              onChanged: (v) => setState(() => _filtre = v),
            ),
          ),
          const SizedBox(height: 12),
          CartesChiffresCompactes(
            chiffres: [
              ChiffreCompact(
                valeur: '${donnees.membres.length}',
                libelle: 'Total',
                icone: 'users',
                actif: _filtre == 'tous',
                onTap: () => setState(() => _filtre = 'tous'),
              ),
              ChiffreCompact(
                valeur:
                    '${donnees.membres.where((m) => correspondFiltreMaquette(m, 'actif')).length}',
                libelle: 'Actifs',
                icone: 'check',
                actif: _filtre == 'actif',
                onTap: () => setState(() => _filtre = 'actif'),
              ),
              ChiffreCompact(
                valeur:
                    '${donnees.membres.where((m) => correspondFiltreMaquette(m, 'visiter')).length}',
                libelle: 'À visiter',
                icone: 'radar',
                actif: _filtre == 'visiter',
                onTap: () => setState(() => _filtre = 'visiter'),
              ),
              ChiffreCompact(
                valeur: '${membres.length}',
                libelle: 'Affichés',
                icone: 'search',
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (membres.isEmpty)
            const EtatVideMaquette(message: 'Aucun membre')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < membres.length; i++)
                  _ligneMembre(membres[i], separateur: i < membres.length - 1),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _actionsMembre(Member membre) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: membre.fullName,
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LigneMaquette(
            icone: 'user',
            titre: 'Fiche membre',
            onTap: () => Navigator.of(sheetContext).pop('fiche'),
          ),
          LigneMaquette(
            icone: 'pencil',
            titre: 'Modifier',
            separateur: false,
            onTap: () => Navigator.of(sheetContext).pop('modifier'),
          ),
        ],
      ),
    );
    if (!mounted || choix == null) return;
    final change = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => choix == 'modifier'
            ? MemberFormScreen(member: membre)
            : MemberDetailScreen(member: membre),
      ),
    );
    if (change == true && mounted) await _charger();
  }

  Widget _ligneMembre(Member membre, {required bool separateur}) {
    final anniversaire = _filtre == 'anniversaire';
    final fonction = membre.fonction?.trim() ?? '';
    final sousTitre = anniversaire
        ? [
            membre.anniversaireAffiche,
            if ((membre.cellGroup ?? '').trim().isNotEmpty)
              membre.cellGroup!.trim(),
          ].join(', ')
        : [
            if (fonction.isNotEmpty && fonction != 'Aucun') fonction,
            if ((membre.department ?? '').trim().isNotEmpty)
              membre.department!.trim(),
            membre.statutAffiche,
          ].join(', ');
    return LigneMaquette(
      debut: AvatarMembreEsc(membre: membre, rayon: 20),
      titre: membre.fullName,
      sousTitre: sousTitre,
      separateur: separateur,
      fin: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (anniversaire) ...[
            const IconeLucide(
              nom: 'cake',
              taille: 22,
              couleur: PaletteEsc.bleu,
            ),
            const SizedBox(width: 4),
          ],
          BoutonSurplusCompact(
            tooltip: 'Plus d’actions, ${membre.fullName}',
            fondSurface: true,
            onTap: () => _actionsMembre(membre),
          ),
        ],
      ),
      onTap: () async {
        final change = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => MemberDetailScreen(member: membre)),
        );
        if (change == true && mounted) await _charger();
      },
    );
  }
}
