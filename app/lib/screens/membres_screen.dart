import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'departements_screen.dart';
import 'familles_screen.dart';
import 'import_membres_screen.dart';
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
/// sous onglets. Entrée Membres séparée côté église pour les
/// cartes et l'impression, aucune fusion ici.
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
                const TitreEcranMembres(titre: 'Membres'),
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
    final peutCreer =
        state.canManageMembers || (state.isAdmin && !state.lectureSeule);
    // Aucun bouton flottant ici. Le flottant reste réservé aux
    // contextes clairs département, famille, tribu et cellule.
    // Créer ou importer garde une entrée écrite dans la liste.
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
        children: [
          if (peutCreer) ...[
            LignePlateEsc(
              icone: 'user-check',
              titre: 'Créer ou importer un membre',
              onTap: () => _ouvrirPlus(state),
            ),
            const SizedBox(height: 12),
          ],
            RecherchePiluleEsc(
              controller: _recherche,
              hint: 'Rechercher un membre',
              onChanged: (v) =>
                  setState(() => _requete = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            PaireFiltresDeroulantsMaquette<String?, String?>(
              premier: DescripteurFiltreMaquette<String?>(
                libelle: 'Fonction',
                hintRecherche: 'Rechercher une fonction',
                valeur: _filtres.fonction,
                valeurParDefaut: null,
                options: [
                  const OptionFiltreMaquette<String?>(
                      valeur: null, libelle: 'Toutes'),
                  for (final fonction in _fonctionsProposees)
                    OptionFiltreMaquette<String?>(
                        valeur: fonction, libelle: fonction),
                ],
                onChanged: (v) => setState(() => _filtres = v == null
                    ? _filtres.copie(effacerFonction: true)
                    : _filtres.copie(fonction: v)),
              ),
              second: DescripteurFiltreMaquette<String?>(
                libelle: 'Statut',
                hintRecherche: 'Rechercher un statut',
                valeur: _filtres.statut,
                valeurParDefaut: null,
                options: [
                  const OptionFiltreMaquette<String?>(
                      valeur: null, libelle: 'Tous'),
                  for (final entree in _libellesStatuts.entries)
                    OptionFiltreMaquette<String?>(
                        valeur: entree.key, libelle: entree.value),
                ],
                onChanged: (v) => setState(() => _filtres = v == null
                    ? _filtres.copie(effacerStatut: true)
                    : _filtres.copie(statut: v)),
              ),
            ),
            const SizedBox(height: 8),
            FiltreDeroulantMaquette<bool>(
              descripteur: DescripteurFiltreMaquette<bool>(
                libelle: 'Anniversaire',
                hintRecherche: 'Rechercher un anniversaire',
                valeur: _filtres.anniversaireDuMois,
                valeurParDefaut: false,
                options: const [
                  OptionFiltreMaquette<bool>(valeur: false, libelle: 'Tous'),
                  OptionFiltreMaquette<bool>(
                      valeur: true, libelle: 'Anniversaires du mois'),
                ],
                onChanged: (v) => setState(
                    () => _filtres = _filtres.copie(anniversaireDuMois: v)),
              ),
            ),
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
                message: donnees.membres.isEmpty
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
                        builder: (_) =>
                            MemberDetailScreen(member: membres[i]),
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
