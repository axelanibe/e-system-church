import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../models/cultes.dart';
import '../models/enfants.dart';
import '../state/app_state.dart';
import '../utils/impression.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/membres_esc.dart';
import 'checkin_enfants_screen.dart';
import 'invitation_groupe_screen.dart';

/// Écodim, détail département maquette. Enfants réels par
/// classe, présence par interrupteur, moniteurs réels du
/// département, Qui gère avec responsable nommé.
class EnfantsScreen extends StatefulWidget {
  final bool sansAppBar;

  const EnfantsScreen({super.key, this.sansAppBar = false});

  @override
  State<EnfantsScreen> createState() => _EnfantsScreenState();
}

const _classesEcodim = ['4 à 6 ans', '7 à 9 ans', '10 à 12 ans'];

String _classeDe(EnfantEcodim e) {
  final classe = (e.classe ?? '').trim();
  return classe.isEmpty ? 'Sans classe' : classe;
}

class _EnfantsScreenState extends State<EnfantsScreen> {
  final _recherche = TextEditingController();
  String _requete = '';
  String _filtre = 'tous';

  bool _chargement = true;
  String? _erreur;
  List<EnfantEcodim> _enfants = const [];
  DonneesMembres? _donnees;
  Culte? _culte;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final enfants = await api.getEnfantsEcodim();
      DonneesMembres? donnees;
      try {
        donnees = await chargerDonneesMembres(api);
      } catch (_) {
        donnees = null;
      }
      Culte? culte;
      try {
        final cultes = await api.getCultes();
        final maintenant = DateTime.now();
        final futurs =
            cultes.where((c) {
                final date = c.date;
                return date != null && date.isAfter(maintenant);
              }).toList()
              ..sort((a, b) => a.date!.compareTo(b.date!));
        culte = futurs.isEmpty ? null : futurs.first;
      } catch (_) {
        culte = null;
      }
      if (!mounted) return;
      setState(() {
        _enfants = enfants;
        _donnees = donnees;
        _culte = culte;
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

  DepartementVue get _vue {
    final vues = departementsFusionnes(_donnees?.departements ?? const []);
    for (final vue in vues) {
      if (vue.nom == 'Écodim') return vue;
    }
    return const DepartementVue(nom: 'Écodim', pole: 'Vie de l’église');
  }

  Future<String> _idDepartement() async {
    final vue = _vue;
    if (vue.id != null) return vue.id!;
    final cree = await context.read<AppState>().api.createDepartement(
      nom: vue.nom,
      description: 'Pôle : ${vue.pole}',
    );
    return cree.id;
  }

  Future<void> _nommerResponsable() async {
    final donnees = _donnees;
    if (donnees == null) return;
    final vue = _vue;
    final candidats =
        donnees.membres.where((m) => m.id != vue.responsableMemberId).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre:
          vue.responsableMemberId == null ? 'Nommer une personne' : 'Remplacer',
      membres: candidats,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    try {
      final api = context.read<AppState>().api;
      if (vue.id == null) {
        await api.createDepartement(
          nom: vue.nom,
          description: 'Pôle : ${vue.pole}',
          responsableMemberId: membre.id,
        );
      } else {
        await api.updateDepartement(
          vue.id!,
          nom: vue.nom,
          responsableMemberId: membre.id,
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Responsable nommé.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquerResponsable() async {
    final vue = _vue;
    if (vue.id == null) return;
    try {
      await context.read<AppState>().api.updateDepartement(
        vue.id!,
        nom: vue.nom,
        effacerResponsable: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable révoqué.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _inscrireMembre() async {
    final donnees = _donnees;
    if (donnees == null) return;
    final vue = _vue;
    final deja = membresDuDepartement(donnees, vue).map((m) => m.id).toSet();
    final candidats =
        donnees.membres.where((m) => !deja.contains(m.id)).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Inscrire un membre',
      membres: candidats,
      messageVide: 'Tous les membres sont déjà inscrits.',
    );
    if (membre == null || !mounted) return;
    try {
      final departementId = await _idDepartement();
      if (!mounted) return;
      await context.read<AppState>().api.ajouterMembreDepartement(
        memberId: membre.id,
        departementId: departementId,
      );
      if (!mounted) return;
      showSuccess(context, '${membre.fullName} inscrit à Écodim.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ajouterEnfant() async {
    final cree = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const _FormulaireEnfantScreen()),
    );
    if (cree == true && mounted) await _charger();
  }

  Future<void> _basculerPresent(EnfantEcodim enfant, bool valeur) async {
    try {
      await context.read<AppState>().api.setEnfantEcodimPresent(
        enfant.id,
        present: valeur,
        culteId: _culte?.id,
      );
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimerEnfant(EnfantEcodim enfant) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Supprimer'),
            content: Text('Supprimer ${enfant.nom} ?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await context.read<AppState>().api.deleteEnfantEcodim(enfant.id);
      if (!mounted) return;
      showSuccess(context, 'Enfant supprimé.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _actions() async {
    final vue = _vue;
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Écodim',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                LigneMaquette(
                  icone: 'user-plus',
                  titre: 'Invitation',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('invitation'),
                ),
                LigneMaquette(
                  icone: 'users',
                  titre: 'Inscrire un membre',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('inscrire'),
                ),
                LigneMaquette(
                  icone: 'scan-line',
                  titre: 'Scanner enfant',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('scanner'),
                ),
                LigneMaquette(
                  icone: 'printer',
                  titre: 'Imprimer',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('imprimer'),
                ),
                LigneMaquette(
                  icone: 'flag',
                  titre:
                      vue.responsableMemberId == null
                          ? 'Nommer le responsable'
                          : 'Remplacer le responsable',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('responsable'),
                ),
                if (vue.responsableMemberId != null)
                  LigneMaquette(
                    icone: 'x',
                    titre: 'Révoquer le responsable',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('revoquer'),
                  ),
                if (vue.id != null)
                  LigneMaquette(
                    icone: 'clock',
                    titre: 'Historique',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('historique'),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (!mounted) return;
    if (choix == 'invitation') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder:
              (_) => InvitationGroupeScreen(
                typeGroupe: 'departement',
                nomGroupe: 'Écodim',
                groupeId: _vue.id,
              ),
        ),
      );
    }
    if (!mounted) return;
    if (choix == 'imprimer') await _imprimer();
    if (!mounted) return;
    if (choix == 'responsable') await _nommerResponsable();
    if (!mounted) return;
    if (choix == 'revoquer') await _revoquerResponsable();
    if (!mounted) return;
    if (choix == 'inscrire') await _inscrireMembre();
    if (!mounted) return;
    if (choix == 'scanner') {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CheckinEnfantsScreen()));
      if (mounted) await _charger();
    }
    if (!mounted) return;
    if (choix == 'historique' && vue.id != null) {
      await ouvrirHistoriqueCorrection(
        context,
        entite: 'departement',
        id: vue.id!,
        titre: 'Historique, Écodim',
      );
    }
  }

  Future<void> _imprimer() async {
    final donnees = _donnees;
    final moniteurs =
        donnees == null ? const [] : membresDuDepartement(donnees, _vue);
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Imprimer',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                LigneMaquette(
                  icone: 'baby',
                  titre: 'Enfants',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('Enfants'),
                ),
                LigneMaquette(
                  icone: 'check',
                  titre: 'Présences',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('Présences'),
                ),
                LigneMaquette(
                  icone: 'graduation-cap',
                  titre: 'Moniteurs',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('Moniteurs'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (choix == null || !mounted) return;
    final List<(String, String)> lignes = switch (choix) {
      'Présences' => [
        for (final e in _enfants)
          (e.nom, '${_classeDe(e)} · ${e.present ? 'Présent' : 'Absent'}'),
      ],
      'Moniteurs' => [
        for (final m in moniteurs) (m.fullName, m.fonction ?? m.poste ?? ''),
      ],
      _ => [
        for (final e in _enfants)
          (
            e.nom,
            [
              _classeDe(e),
              if ((e.parentNom ?? '').trim().isNotEmpty) e.parentNom!.trim(),
            ].join(' · '),
          ),
      ],
    };
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ImpressionEcodimScreen(titre: choix, lignes: lignes),
      ),
    );
  }

  bool _correspond(EnfantEcodim e) {
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    if (requete.isEmpty) return true;
    return normaliserSansAccentsMaquette(
      '${e.nom} ${_classeDe(e)} ${e.parentNom ?? ''}',
    ).contains(requete);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final corps = _corps(state);
    if (widget.sansAppBar) {
      return Scaffold(backgroundColor: PaletteEsc.surface, body: corps);
    }
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Écodim'),
        actions: [
          BoutonSurplusCompact(onTap: _actions),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: BoutonSmartCompact(
              libelle: 'Enfant',
              tooltip: 'Ajouter un enfant',
              onTap: _ajouterEnfant,
            ),
          ),
        ],
      ),
      body: corps,
    );
  }

  Widget _corps(AppState state) {
    if (_chargement) return const AppLoading();
    if (_erreur != null) return AppError(message: _erreur!, onRetry: _charger);
    final donnees = _donnees;
    final vue = _vue;
    final moniteurs =
        donnees == null
            ? const []
            : membresDuDepartement(
              donnees,
              vue,
            ).where((m) => m.id != vue.responsableMemberId).toList();
    final presents = _enfants.where((e) => e.present).length;
    final programme = donnees == null ? null : prochainService(donnees, vue);
    final visibles = _enfants.where(_correspond).toList();
    final classes =
        {
          ..._classesEcodim,
          for (final e in visibles)
            if (!_classesEcodim.contains(_classeDe(e))) _classeDe(e),
        }.toList();

    final visiblesFiltres =
        visibles.where((e) {
          if (_filtre == 'presents') return e.present;
          if (_filtre == 'absents') return !e.present;
          if (_classesEcodim.contains(_filtre)) {
            return _classeDe(e) == _filtre;
          }
          return true;
        }).toList();
    final classesVisibles =
        classes
            .where(
              (classe) => visiblesFiltres.any((e) => _classeDe(e) == classe),
            )
            .toList();
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    final moniteursVisibles =
        requete.isEmpty
            ? moniteurs
            : moniteurs
                .where(
                  (m) => normaliserSansAccentsMaquette(
                    m.fullName,
                  ).contains(requete),
                )
                .toList();
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          RechercheMaquette(
            controller: _recherche,
            hint: 'Rechercher',
            libelleAccessible: 'Rechercher un enfant',
            onChanged: (v) => setState(() => _requete = v),
          ),
          const SizedBox(height: 10),
          FiltreDeroulantMaquette<String>(
            descripteur: DescripteurFiltreMaquette<String>(
              libelle: 'Filtrer',
              hintRecherche: 'Rechercher un filtre',
              valeur: _filtre,
              valeurParDefaut: 'tous',
              options: const [
                OptionFiltreMaquette<String>(
                  valeur: 'presents',
                  libelle: 'Présents',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'absents',
                  libelle: 'Absents',
                ),
                OptionFiltreMaquette<String>(
                  valeur: '4 à 6 ans',
                  libelle: '4 à 6 ans',
                ),
                OptionFiltreMaquette<String>(
                  valeur: '7 à 9 ans',
                  libelle: '7 à 9 ans',
                ),
                OptionFiltreMaquette<String>(
                  valeur: '10 à 12 ans',
                  libelle: '10 à 12 ans',
                ),
              ],
              onChanged: (v) => setState(() => _filtre = v),
            ),
          ),
          const SizedBox(height: 10),
          CartesChiffresCompactes(
            chiffres: [
              for (final classe in _classesEcodim)
                ChiffreCompact(
                  valeur:
                      '${_enfants.where((e) => _classeDe(e) == classe).length}',
                  libelle: classe,
                  icone: 'baby',
                  actif: _filtre == classe,
                  onTap: () => setState(() => _filtre = classe),
                ),
              ChiffreCompact(
                valeur: '$presents',
                libelle: 'Présents',
                icone: 'check',
                actif: _filtre == 'presents',
                onTap: () => setState(() => _filtre = 'presents'),
              ),
            ],
          ),
          if (programme != null || _culte != null) ...[
            const SizedBox(height: 10),
            ListeMaquette(
              bas: 0,
              enfants: [
                LigneMaquette(
                  icone: 'calendar',
                  titre:
                      programme != null
                          ? dateSeuleLisible(programme)
                          : dateSeuleLisible(_culte!.dateHeure),
                  separateur: false,
                ),
              ],
            ),
          ],
          if (widget.sansAppBar) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Spacer(),
                BoutonSurplusCompact(onTap: _actions),
                const SizedBox(width: 8),
                BoutonSmartCompact(
                  libelle: 'Enfant',
                  tooltip: 'Ajouter un enfant',
                  onTap: state.canManageMembers ? _ajouterEnfant : null,
                ),
              ],
            ),
          ],
          if (visiblesFiltres.isEmpty)
            const EtatVideMaquette(message: 'Aucun enfant')
          else
            for (final classe in classesVisibles) ...[
              TitreSectionMaquette(
                titre: classe,
                etiquette:
                    '${visiblesFiltres.where((e) => _classeDe(e) == classe).length}',
              ),
              ListeMaquette(
                bas: 0,
                enfants: [
                  for (
                    var i = 0;
                    i <
                        visiblesFiltres
                            .where((e) => _classeDe(e) == classe)
                            .length;
                    i++
                  )
                    _ligneEnfant(
                      visiblesFiltres
                          .where((e) => _classeDe(e) == classe)
                          .toList()[i],
                      i <
                          visiblesFiltres
                                  .where((e) => _classeDe(e) == classe)
                                  .length -
                              1,
                    ),
                ],
              ),
            ],
          if (moniteursVisibles.isNotEmpty) ...[
            const TitreSectionMaquette(titre: 'Moniteurs'),
            ListeMaquette(
              bas: 0,
              enfants: [
                for (var i = 0; i < moniteursVisibles.length; i++)
                  LigneMaquette(
                    icone: 'graduation-cap',
                    titre: moniteursVisibles[i].fullName,
                    sousTitre:
                        moniteursVisibles[i].fonction ??
                        moniteursVisibles[i].poste,
                    separateur: i < moniteursVisibles.length - 1,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _ligneEnfant(EnfantEcodim enfant, bool separateur) {
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'baby',
                    taille: 22,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MaquetteNomUneLigne(
                      texte: enfant.nom,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    if ((enfant.parentNom ?? '').trim().isNotEmpty)
                      Text(
                        enfant.parentNom!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                  ],
                ),
              ),
              BoutonSurplusCompact(
                tooltip: 'Plus d’actions, ${enfant.nom}',
                fondSurface: true,
                onTap: () => _supprimerEnfant(enfant),
              ),
              Switch(
                value: enfant.present,
                activeThumbColor: PaletteEsc.blanc,
                activeTrackColor: PaletteEsc.bleu,
                onChanged: (valeur) => _basculerPresent(enfant, valeur),
              ),
            ],
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

/// Formulaire Enfant, maquette. Retour, champs, bouton
/// Enregistrer collé en bas.
class _FormulaireEnfantScreen extends StatefulWidget {
  const _FormulaireEnfantScreen();

  @override
  State<_FormulaireEnfantScreen> createState() =>
      _FormulaireEnfantScreenState();
}

class _FormulaireEnfantScreenState extends State<_FormulaireEnfantScreen> {
  final _nom = TextEditingController();
  final _parent = TextEditingController();
  final _telephone = TextEditingController();
  String _classe = _classesEcodim.first;
  bool _envoi = false;

  @override
  void dispose() {
    _nom.dispose();
    _parent.dispose();
    _telephone.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _choisirClasse() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Classe',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                for (final classe in _classesEcodim)
                  LigneMaquette(
                    titre: classe,
                    separateur: false,
                    fin:
                        classe == _classe
                            ? const IconeLucide(
                              nom: 'check',
                              taille: 22,
                              couleur: PaletteEsc.bleu,
                            )
                            : null,
                    onTap: () => Navigator.of(sheetContext).pop(classe),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (choix != null && mounted) setState(() => _classe = choix);
  }

  Future<void> _enregistrer() async {
    if (_nom.text.trim().length < 2) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nom requis.')));
      return;
    }
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.createEnfantEcodim(
        nom: _nom.text.trim(),
        classe: _classe,
        parentNom: _opt(_parent),
        telephone: _opt(_telephone),
      );
      if (!mounted) return;
      showSuccess(context, 'Enfant enregistré.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _envoi = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Enfant'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ChampEcodim(
                        libelle: 'Nom',
                        controller: _nom,
                        action: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      _ChampListeEcodim(
                        libelle: 'Classe',
                        valeur: _classe,
                        onTap: _choisirClasse,
                      ),
                      const SizedBox(height: 12),
                      _ChampEcodim(
                        libelle: 'Parent',
                        controller: _parent,
                        action: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      _ChampEcodim(
                        libelle: 'Téléphone',
                        controller: _telephone,
                        clavier: TextInputType.phone,
                        action: TextInputAction.done,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _envoi ? null : _enregistrer,
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Enregistrer',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aperçu impression Écodim. Impression web existante,
/// limite dite sur mobile, aucun faux succès.
class _ImpressionEcodimScreen extends StatelessWidget {
  final String titre;
  final List<(String, String)> lignes;

  const _ImpressionEcodimScreen({required this.titre, required this.lignes});

  void _imprimer(BuildContext context) {
    if (!impressionWebDisponible) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('L’impression est disponible sur le web.'),
        ),
      );
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => imprimerPage());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: Text(titre),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                if (lignes.isEmpty)
                  const EtatVideMaquette(message: 'Rien ici')
                else
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < lignes.length; i++)
                        LigneMaquette(
                          titre: lignes[i].$1,
                          sousTitre: lignes[i].$2.isEmpty ? null : lignes[i].$2,
                          separateur: i < lignes.length - 1,
                        ),
                    ],
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: () => _imprimer(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const IconeLucide(
                    nom: 'printer',
                    taille: 20,
                    couleur: PaletteEsc.blanc,
                  ),
                  label: const Text(
                    'Imprimer',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChampEcodim extends StatelessWidget {
  final String libelle;
  final TextEditingController controller;
  final TextInputType? clavier;
  final TextInputAction? action;

  const _ChampEcodim({
    required this.libelle,
    required this.controller,
    this.clavier,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: clavier,
          textInputAction: action,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15.5,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: PaletteEsc.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChampListeEcodim extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback onTap;

  const _ChampListeEcodim({
    required this.libelle,
    required this.valeur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: PaletteEsc.surface,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      valeur,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const IconeLucide(
                    nom: 'chevron-down',
                    taille: 20,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
