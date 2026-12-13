import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'departements_screen.dart';
import 'familles_screen.dart';
import 'import_membres_screen.dart';
import 'invitation_groupe_screen.dart';
import 'member_detail_screen.dart';
import 'member_form_screen.dart';
import 'visiteurs_screen.dart';

/// Demande de segment pour MembresScreen, segment cible et numéro
/// de série. 0 Tous, 1 Départements, 2 Familles, 3 Cellules.
/// L'ancien onglet Check-in Enfants, 5, retombe sur Tous, le
/// check-in va dans Cultes au lot suivant.
typedef DemandeOngletMembres = ({int onglet, int serie});

/// Filtres réels du segment Tous. Fonction, statut et
/// anniversaire du mois, appliqués sur tous les membres chargés
/// par pages de 100, compte de résultats exact.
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

const Map<String, String> _libellesStatuts = {
  'actif': 'Actif',
  'nouveau_converti': 'Nouveau converti',
  'inactif': 'Inactif',
  'ancien': 'Ancien',
};

/// Membres, lot 3. Quatre segments, Tous, Départements, Familles,
/// Cellules. Même structure mère et annexe, isolation par
/// l'église de la session, lecture seule préservée. Check-in
/// Enfants, Anniversaires, Cartes et Importer ne sont plus des
/// sous onglets.
class MembresScreen extends StatefulWidget {
  final ValueNotifier<DemandeOngletMembres?>? demandeOnglet;

  const MembresScreen({super.key, this.demandeOnglet});

  @override
  State<MembresScreen> createState() => _MembresScreenState();
}

class _MembresScreenState extends State<MembresScreen> {
  int _segment = 0;
  DonneesMembres? _donnees;
  String? _erreur;
  bool _chargement = true;

  final _recherche = TextEditingController();
  String _requete = '';
  FiltresMembres _filtres = const FiltresMembres();

  @override
  void initState() {
    super.initState();
    widget.demandeOnglet?.addListener(_appliquerDemande);
    _appliquerDemande();
    _charger();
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
    final segment = demande.onglet.clamp(0, 3);
    if (segment != _segment && mounted) {
      setState(() => _segment = segment);
    } else {
      _segment = segment;
    }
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
    final membres =
        donnees.membres.where((m) {
            if (_requete.isNotEmpty &&
                !m.fullName.toLowerCase().contains(_requete) &&
                !m.matricule.toLowerCase().contains(_requete)) {
              return false;
            }
            return _filtres.correspond(m);
          }).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    return membres;
  }

  List<String> get _fonctionsProposees {
    final donnees = _donnees;
    if (donnees == null) return const [];
    final noms =
        <String>{
            for (final f in donnees.fonctions)
              if (f.nom.trim().isNotEmpty && f.nom.trim() != 'Aucun')
                f.nom.trim(),
            for (final m in donnees.membres)
              if ((m.fonction ?? '').trim().isNotEmpty &&
                  m.fonction!.trim() != 'Aucun')
                m.fonction!.trim(),
          }.toList()
          ..sort();
    return [...noms, 'Sans fonction'];
  }

  Future<void> _ouvrirFiltres() async {
    var brouillon = _filtres;
    final fonctions = _fonctionsProposees;
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Filtres',
      libelleBouton: 'Appliquer',
      onBouton: () {
        setState(() => _filtres = brouillon);
        Navigator.of(context).pop();
      },
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setStateFeuille) {
            Widget section(String titre, List<Widget> puces) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TitreSectionEsc(titre: titre),
                  Wrap(spacing: 8, runSpacing: 8, children: puces),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      setStateFeuille(() => brouillon = const FiltresMembres());
                    },
                    child: const Text('Effacer tout'),
                  ),
                ),
                section('Fonction', [
                  for (final fonction in fonctions)
                    PastilleEsc(
                      libelle: fonction,
                      choisie: brouillon.fonction == fonction,
                      onTap: () {
                        setStateFeuille(() {
                          brouillon =
                              brouillon.fonction == fonction
                                  ? brouillon.copie(effacerFonction: true)
                                  : brouillon.copie(fonction: fonction);
                        });
                      },
                    ),
                ]),
                section('Statut', [
                  for (final entree in _libellesStatuts.entries)
                    PastilleEsc(
                      libelle: entree.value,
                      choisie: brouillon.statut == entree.key,
                      onTap: () {
                        setStateFeuille(() {
                          brouillon =
                              brouillon.statut == entree.key
                                  ? brouillon.copie(effacerStatut: true)
                                  : brouillon.copie(statut: entree.key);
                        });
                      },
                    ),
                ]),
                section('Anniversaire du mois', [
                  PastilleEsc(
                    libelle: 'Anniversaires du mois',
                    choisie: brouillon.anniversaireDuMois,
                    onTap: () {
                      setStateFeuille(() {
                        brouillon = brouillon.copie(
                          anniversaireDuMois: !brouillon.anniversaireDuMois,
                        );
                      });
                    },
                  ),
                ]),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _ouvrirPlus(AppState state) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Membres',
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.canManageMembers)
              LignePlateEsc(
                icone: 'user-check',
                titre: 'Créer un membre',
                onTap: () => Navigator.of(sheetContext).pop('creer'),
              ),
            if (state.isAdmin && !state.lectureSeule)
              LignePlateEsc(
                icone: 'download',
                titre: 'Importer',
                sousTitre: 'Importer des membres depuis un fichier',
                onTap: () => Navigator.of(sheetContext).pop('importer'),
              ),
            if (state.canManageMembers)
              LignePlateEsc(
                icone: 'users',
                titre: 'Visiteurs',
                onTap: () => Navigator.of(sheetContext).pop('visiteurs'),
              ),
            if (state.canManageMembers)
              LignePlateEsc(
                icone: 'users',
                titre: 'Invitation tribu',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('tribu'),
              ),
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    if (choix == 'creer') {
      final cree = await Navigator.of(
        context,
      ).push<bool>(MaterialPageRoute(builder: (_) => const MemberFormScreen()));
      if (cree == true && mounted) {
        showSuccess(context, 'Membre ajouté.');
        await _charger();
      }
    } else if (choix == 'importer') {
      final change = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const ImportMembresScreen()),
      );
      if (change == true && mounted) {
        showSuccess(context, 'Import terminé.');
        await _charger();
      }
    } else if (choix == 'tribu') {
      final nom = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Invitation tribu'),
          content: TextField(controller: nom,
              decoration: const InputDecoration(labelText: 'Nom de la tribu')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true),
                child: const Text('Continuer')),
          ],
        ),
      );
      if (ok == true && nom.text.trim().isNotEmpty && mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => InvitationGroupeScreen(
                typeGroupe: 'tribu', nomGroupe: nom.text.trim())));
      }
    } else if (choix == 'visiteurs') {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const VisiteursScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final donnees = _donnees;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TitreEcranMembres(
                  titre: 'Membres',
                  tooltipPlus: 'Créer ou importer',
                  onPlus:
                      _segment == 0 &&
                              (state.canManageMembers ||
                                  (state.isAdmin && !state.lectureSeule))
                          ? () => _ouvrirPlus(state)
                          : null,
                ),
                const SizedBox(height: 16),
                SegmentsEsc(
                  libelles: const [
                    'Tous',
                    'Départements',
                    'Familles',
                    'Cellules',
                  ],
                  index: _segment,
                  onChanged: (i) => setState(() => _segment = i),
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
    if (_chargement) return const AppLoading();
    if (_erreur != null) return AppError(message: _erreur!, onRetry: _charger);
    final chargees = donnees!;
    return switch (_segment) {
      1 => DepartementsSegment(donnees: chargees, onChangement: _charger),
      2 => FamillesSegment(donnees: chargees, onChangement: _charger),
      3 => CellulesSegment(donnees: chargees, onChangement: _charger),
      _ => _tous(state, chargees),
    };
  }

  Widget _tous(AppState state, DonneesMembres donnees) {
    final membres = _membresFiltres;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
        children: [
          RecherchePiluleEsc(
            controller: _recherche,
            hint: 'Rechercher un membre',
            filtresActifs: _filtres.compte,
            onFiltre: _ouvrirFiltres,
            onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
          ),
          if (!_filtres.aucun) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_filtres.fonction != null)
                  PastilleEsc(
                    libelle: _filtres.fonction!,
                    choisie: true,
                    onRetirer: () {
                      setState(
                        () => _filtres = _filtres.copie(effacerFonction: true),
                      );
                    },
                  ),
                if (_filtres.statut != null)
                  PastilleEsc(
                    libelle: _libellesStatuts[_filtres.statut!]!,
                    choisie: true,
                    onRetirer: () {
                      setState(
                        () => _filtres = _filtres.copie(effacerStatut: true),
                      );
                    },
                  ),
                if (_filtres.anniversaireDuMois)
                  PastilleEsc(
                    libelle: 'Anniversaires du mois',
                    choisie: true,
                    onRetirer: () {
                      setState(
                        () =>
                            _filtres = _filtres.copie(
                              anniversaireDuMois: false,
                            ),
                      );
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            pluriel(membres.length, 'membre'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 8),
          if (membres.isEmpty)
            EtatVideEsc(
              message:
                  donnees.membres.isEmpty
                      ? 'Aucun membre enregistré.'
                      : 'Aucun membre ne correspond à la recherche.',
            )
          else
            for (var i = 0; i < membres.length; i++)
              LigneMembreEsc(
                membre: membres[i],
                separateur: i < membres.length - 1,
                onTap: () async {
                  final change = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => MemberDetailScreen(member: membres[i]),
                    ),
                  );
                  if (change == true && mounted) await _charger();
                },
              ),
        ],
      ),
    );
  }
}
