import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../models/member.dart';
import '../models/pastoral.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/impression.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/membres_esc.dart';
import 'rendez_vous_admin_screen.dart';

/// Radar, maquette. Segments Parcours, Visite, Accompagnement.
/// Visite actif par défaut, absences réelles du serveur.
/// Parcours et accompagnements réels, formulaires réels.
/// Aucune écriture explicative.
class PastoralScreen extends StatefulWidget {
  const PastoralScreen({super.key});

  @override
  State<PastoralScreen> createState() => _PastoralScreenState();
}

const _etapes = {
  'accueil': 'Accueil',
  'formation': 'Formation',
  'bapteme': 'Baptême',
  'integration_cellule': 'Intégration en cellule',
  'integre': 'Intégré',
};

const _priorites = {
  'basse': 'Basse',
  'normale': 'Normale',
  'haute': 'Haute',
  'urgente': 'Urgente',
};

class _PastoralScreenState extends State<PastoralScreen> {
  int _segment = 1;
  int _seuil = 3;

  bool _chargement = true;
  String? _erreur;
  List<AlerteRadar> _radar = const [];
  List<ParcoursNouveau> _parcours = const [];
  List<VisitePastorale> _visites = const [];
  List<Accompagnement> _accompagnements = const [];
  List<Member> _membres = const [];
  final _recherche = TextEditingController();
  String _requete = '';
  String _filtre = 'tous';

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

  bool _correspondNom(String nom, [String extra = '']) {
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    if (requete.isEmpty) return true;
    return normaliserSansAccentsMaquette('$nom $extra').contains(requete);
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final resultats = await Future.wait([
        api.getRadarAbsences(seuil: _seuil),
        api.getParcoursNouveaux(),
        api.getVisitesPastorales(),
        api.getAccompagnements(),
        chargerTousMembres(api),
      ]);
      if (!mounted) return;
      setState(() {
        _radar = resultats[0] as List<AlerteRadar>;
        _parcours = resultats[1] as List<ParcoursNouveau>;
        _visites = resultats[2] as List<VisitePastorale>;
        _accompagnements = resultats[3] as List<Accompagnement>;
        _membres = resultats[4] as List<Member>;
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

  String _nom(String? memberId) {
    for (final m in _membres) {
      if (m.id == memberId) return m.fullName;
    }
    return 'Membre';
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  String get _libelleNouveau => switch (_segment) {
    0 => 'Nouveau parcours',
    2 => 'Nouvel accompagnement',
    _ => 'Nouvelle visite',
  };

  Future<void> _nouveau() async {
    final membres = List<Member>.of(_membres);
    if (_segment == 0) {
      await _createParcours(membres);
    } else if (_segment == 2) {
      await _createAccompagnement(membres);
    } else {
      await _createVisite(membres);
    }
  }

  Future<void> _createParcours(List<Member> membres) async {
    final api = context.read<AppState>().api;
    String? memberId;
    var etape = 'accueil';
    final note = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouveau parcours',
      saveLabel: 'Créer',
      fields: [
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: memberId,
          onChanged: (v) => memberId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Nouveau converti',
          obligatoire: true,
        ),
        dialogDropdown<String>(
          value: etape,
          label: 'Étape',
          options: _etapes,
          onChanged: (v) => etape = v ?? 'accueil',
        ),
        dialogTextField(controller: note, label: 'Note'),
      ],
      isValid: () => memberId != null,
      messageInvalide: 'Choisissez le nouveau converti.',
      onSave: () async {
        try {
          await api.createParcoursNouveau(
            memberId: memberId!,
            etape: etape,
            note: _opt(note),
          );
          if (mounted) showSuccess(context, 'Parcours créé.');
          await _charger();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _avancerEtape(ParcoursNouveau parcours) async {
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: MaquetteNomUneLigne(
                    texte: _nom(parcours.memberId),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                for (final entree in _etapes.entries)
                  LigneMaquette(
                    titre: entree.value,
                    separateur: false,
                    fin:
                        entree.key == parcours.etape
                            ? const IconeLucide(
                              nom: 'check',
                              taille: 22,
                              couleur: PaletteEsc.bleu,
                            )
                            : null,
                    onTap: () => Navigator.of(sheetContext).pop(entree.key),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (choix == null || choix == parcours.etape || !mounted) return;
    try {
      await context.read<AppState>().api.setParcoursEtape(parcours.id, choix);
      if (mounted) showSuccess(context, 'Étape mise à jour.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _createVisite(
    List<Member> membres, {
    String? memberIdPrefill,
    String? motifPrefill,
    String? typePrefill,
  }) async {
    final api = context.read<AppState>().api;
    String? memberId = memberIdPrefill;
    String? type = typePrefill;
    final date = TextEditingController();
    final motif = TextEditingController(text: motifPrefill ?? '');
    final lieu = TextEditingController();
    final compteRendu = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle visite',
      saveLabel: 'Enregistrer',
      fields: [
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: memberId,
          onChanged: (v) => memberId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Membre visité',
          obligatoire: true,
        ),
        dialogDateField(
          context: context,
          controller: date,
          label: 'Date de la visite *',
        ),
        dialogDropdown<String?>(
          value: type,
          label: 'Type',
          options: const {
            null: 'Non précisé',
            'domicile': 'Domicile',
            'hopital': 'Hôpital',
          },
          onChanged: (v) => type = v,
        ),
        dialogTextField(controller: lieu, label: 'Lieu'),
        dialogTextField(controller: motif, label: 'Motif'),
        dialogTextField(
          controller: compteRendu,
          label: 'Compte rendu',
          maxLines: 3,
        ),
      ],
      isValid: () => memberId != null && date.text.trim().isNotEmpty,
      messageInvalide: 'Choisissez le membre visité et une date.',
      onSave: () async {
        try {
          await api.createVisitePastorale(
            memberId: memberId!,
            dateVisite: date.text.trim(),
            motif: _opt(motif),
            compteRendu: _opt(compteRendu),
            type: type,
            lieu: _opt(lieu),
          );
          if (mounted) showSuccess(context, 'Visite enregistrée.');
          await _charger();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createAccompagnement(List<Member> membres) async {
    final api = context.read<AppState>().api;
    String? memberId;
    var type = 'autre';
    var priorite = 'normale';
    final description = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvel accompagnement',
      saveLabel: 'Créer',
      fields: [
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: memberId,
          onChanged: (v) => memberId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Membre accompagné',
          obligatoire: true,
        ),
        dialogDropdown<String>(
          value: type,
          label: 'Type',
          options: const {
            'couple': 'Couple',
            'famille': 'Famille',
            'malade': 'Malade',
            'difficulte': 'En difficulté',
            'autre': 'Autre',
          },
          onChanged: (v) => type = v ?? 'autre',
        ),
        dialogDropdown<String>(
          value: priorite,
          label: 'Priorité',
          options: _priorites,
          onChanged: (v) => priorite = v ?? 'normale',
        ),
        dialogTextField(
          controller: description,
          label: 'Description',
          maxLines: 3,
        ),
      ],
      isValid: () => memberId != null,
      messageInvalide: 'Choisissez le membre accompagné.',
      onSave: () async {
        try {
          await api.createAccompagnement(
            memberId: memberId!,
            type: type,
            description: _opt(description),
            priorite: priorite,
          );
          if (mounted) showSuccess(context, 'Accompagnement créé.');
          await _charger();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _showAccompagnement(Accompagnement a) async {
    var priorite = a.priorite;
    final date = TextEditingController();
    final note = TextEditingController();
    await showDialog<void>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (dialogContext, setDialogState) => AlertDialog(
                  title: Text(_nom(a.memberId)),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          [
                            a.typeLabel,
                            if ((a.description ?? '').trim().isNotEmpty)
                              a.description!.trim(),
                          ].join(' · '),
                        ),
                        const SizedBox(height: 12),
                        DropdownButton<String>(
                          value: priorite,
                          isExpanded: true,
                          items: [
                            for (final e in _priorites.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged: (v) async {
                            if (v == null || v == priorite) return;
                            try {
                              await context
                                  .read<AppState>()
                                  .api
                                  .setAccompagnementPriorite(a.id, v);
                              setDialogState(() => priorite = v);
                              if (mounted) {
                                showSuccess(context, 'Priorité mise à jour.');
                              }
                              await _charger();
                            } catch (e) {
                              if (mounted) showApiError(context, e);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Rencontres',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        FutureBuilder<List<RencontreAccompagnement>>(
                          future: context
                              .read<AppState>()
                              .api
                              .getRencontresAccompagnement(a.id),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: AppLoading(),
                              );
                            }
                            if (snapshot.hasError) {
                              return Text(snapshot.error.toString());
                            }
                            final rencontres = snapshot.data!;
                            if (rencontres.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text('Rien ici'),
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final r in rencontres)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      [
                                        afficherDate(r.dateRencontre),
                                        if ((r.note ?? '').trim().isNotEmpty)
                                          r.note!.trim(),
                                      ].join(' · '),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        dialogDateField(
                          context: dialogContext,
                          controller: date,
                          label: 'Date de la rencontre',
                        ),
                        dialogTextField(controller: note, label: 'Note'),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () async {
                        if (date.text.trim().isEmpty) return;
                        try {
                          await context
                              .read<AppState>()
                              .api
                              .createRencontreAccompagnement(
                                accompagnementId: a.id,
                                dateRencontre: date.text.trim(),
                                note: _opt(note),
                              );
                          if (mounted) {
                            showSuccess(context, 'Rencontre enregistrée.');
                          }
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                          await _charger();
                        } catch (e) {
                          if (mounted) showApiError(context, e);
                        }
                      },
                      child: const Text('Ajouter la rencontre'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Fermer'),
                    ),
                  ],
                ),
          ),
    );
  }

  Future<void> _actions() async {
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
                    'Radar',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                LigneMaquette(
                  icone: 'printer',
                  titre: 'Imprimer',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('imprimer'),
                ),
                LigneMaquette(
                  icone: 'calendar',
                  titre: 'Rendez-vous',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('rdv'),
                ),
                LigneMaquette(
                  icone: 'sliders-horizontal',
                  titre: 'Seuil d’absence',
                  sousTitre: '$_seuil cultes',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('seuil'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (!mounted) return;
    if (choix == 'imprimer') await _imprimer();
    if (!mounted) return;
    if (choix == 'rdv') {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const RendezVousAdminScreen()));
    }
    if (choix == 'seuil') await _choisirSeuil();
  }

  Future<void> _choisirSeuil() async {
    final choix = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Text(
                      'Seuil d’absence',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  for (var s = 1; s <= 10; s++)
                    LigneMaquette(
                      titre: '$s cultes',
                      separateur: false,
                      fin:
                          s == _seuil
                              ? const IconeLucide(
                                nom: 'check',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              )
                              : null,
                      onTap: () => Navigator.of(sheetContext).pop(s),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
    );
    if (choix == null || choix == _seuil || !mounted) return;
    setState(() => _seuil = choix);
    await _charger();
  }

  Future<void> _imprimer() async {
    final (titre, lignes) = switch (_segment) {
      0 => (
        'Parcours',
        [for (final p in _parcours) (_nom(p.memberId), p.etapeLabel)],
      ),
      2 => (
        'Accompagnement',
        [
          for (final a in _accompagnements)
            (_nom(a.memberId), '${a.typeLabel} · ${a.prioriteLabel}'),
        ],
      ),
      _ => (
        'Visite',
        [
          for (final a in _radar)
            (
              a.membreNom,
              'Absent ${a.absencesConsecutives} cultes · ${a.alerte}',
            ),
        ],
      ),
    };
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ImpressionRadarScreen(titre: titre, lignes: lignes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Radar'),
        actions: [
          BoutonSurplusCompact(onTap: _actions),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: BoutonSmartCompact(
              libelle: switch (_segment) {
                0 => 'Parcours',
                2 => 'Accompagnement',
                _ => 'Visite',
              },
              tooltip: _libelleNouveau,
              onTap: _chargement ? null : _nouveau,
            ),
          ),
        ],
      ),
      body: _corps(),
    );
  }

  Widget _corps() {
    if (_chargement) return const AppLoading();
    if (_erreur != null) return AppError(message: _erreur!, onRetry: _charger);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          SegmentsMaquette(
            libelles: const ['Parcours', 'Visite', 'Accompagnement'],
            index: _segment,
            onChanged:
                (i) => setState(() {
                  _segment = i;
                  _filtre = 'tous';
                }),
          ),
          const SizedBox(height: 12),
          RechercheMaquette(
            controller: _recherche,
            libelleAccessible: 'Rechercher dans le radar',
            onChanged: (v) => setState(() => _requete = v),
          ),
          const SizedBox(height: 10),
          FiltreDeroulantMaquette<String>(
            descripteur: DescripteurFiltreMaquette<String>(
              libelle: 'Filtrer',
              hintRecherche: 'Rechercher un filtre',
              valeur: _filtre,
              valeurParDefaut: 'tous',
              options: switch (_segment) {
                0 => const [
                  OptionFiltreMaquette<String>(
                    valeur: 'accueil',
                    libelle: 'Accueil',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'formation',
                    libelle: 'Formation',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'bapteme',
                    libelle: 'Baptême',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'integre',
                    libelle: 'Intégré',
                  ),
                ],
                2 => const [
                  OptionFiltreMaquette<String>(
                    valeur: 'en_cours',
                    libelle: 'En cours',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'termine',
                    libelle: 'Terminé',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'haute',
                    libelle: 'Priorité haute',
                  ),
                ],
                _ => const [
                  OptionFiltreMaquette<String>(
                    valeur: 'alertes',
                    libelle: 'Alertes',
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'visites',
                    libelle: 'Visites',
                  ),
                ],
              },
              onChanged: (v) => setState(() => _filtre = v),
            ),
          ),
          const SizedBox(height: 10),
          CartesChiffresCompactes(
            chiffres: [
              ChiffreCompact(
                valeur: '${_parcours.length}',
                libelle: 'Parcours',
                icone: 'route',
                actif: _segment == 0,
                onTap:
                    () => setState(() {
                      _segment = 0;
                      _filtre = 'tous';
                    }),
              ),
              ChiffreCompact(
                valeur: '${_radar.length}',
                libelle: 'Alertes',
                icone: 'radar',
                actif: _segment == 1 && _filtre == 'alertes',
                onTap:
                    () => setState(() {
                      _segment = 1;
                      _filtre = 'alertes';
                    }),
              ),
              ChiffreCompact(
                valeur: '${_visites.length}',
                libelle: 'Visites',
                icone: 'home',
                actif: _segment == 1 && _filtre == 'visites',
                onTap:
                    () => setState(() {
                      _segment = 1;
                      _filtre = 'visites';
                    }),
              ),
              ChiffreCompact(
                valeur: '${_accompagnements.length}',
                libelle: 'Suivis',
                icone: 'heart-handshake',
                actif: _segment == 2,
                onTap:
                    () => setState(() {
                      _segment = 2;
                      _filtre = 'tous';
                    }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_segment == 0) ..._sectionParcours(),
          if (_segment == 1) ..._sectionVisite(),
          if (_segment == 2) ..._sectionAccompagnement(),
        ],
      ),
    );
  }

  List<Widget> _sectionParcours() {
    final parcours =
        _parcours
            .where(
              (p) =>
                  (_filtre == 'tous' || p.etape == _filtre) &&
                  _correspondNom(_nom(p.memberId), p.etapeLabel),
            )
            .toList();
    if (parcours.isEmpty) {
      return const [EtatVideMaquette(message: 'Aucun parcours.')];
    }
    return [
      ListeMaquette(
        bas: 0,
        enfants: [
          for (var i = 0; i < parcours.length; i++)
            LigneMaquette(
              debut: MaquetteAvatar(nom: _nom(parcours[i].memberId)),
              titre: _nom(parcours[i].memberId),
              sousTitre: [
                parcours[i].etapeLabel,
                if ((parcours[i].dateEtape ?? '').isNotEmpty)
                  afficherDate(parcours[i].dateEtape),
                if ((parcours[i].note ?? '').trim().isNotEmpty)
                  parcours[i].note!.trim(),
              ].join(' · '),
              separateur: i < _parcours.length - 1,
              onTap: () => _avancerEtape(parcours[i]),
            ),
        ],
      ),
    ];
  }

  List<Widget> _sectionVisite() {
    final radar =
        _filtre == 'visites'
            ? const <AlerteRadar>[]
            : _radar
                .where((a) => _correspondNom(a.membreNom, a.alerte))
                .toList();
    final visites =
        _filtre == 'alertes'
            ? const <VisitePastorale>[]
            : _visites
                .where((v) => _correspondNom(_nom(v.memberId), v.typeLabel))
                .toList();
    if (radar.isEmpty && visites.isEmpty) {
      return const [EtatVideMaquette(message: 'Aucune visite.')];
    }
    return [
      if (radar.isNotEmpty)
        ListeMaquette(
          bas: 0,
          enfants: [
            for (var i = 0; i < radar.length; i++)
              _ligneRadar(radar[i], i < radar.length - 1),
          ],
        ),
      if (visites.isNotEmpty) ...[
        const SizedBox(height: 12),
        ListeMaquette(
          bas: 0,
          enfants: [
            for (var i = 0; i < visites.length; i++)
              LigneMaquette(
                debut: MaquetteAvatar(nom: _nom(visites[i].memberId)),
                titre: _nom(visites[i].memberId),
                sousTitre: [
                  afficherDate(visites[i].dateVisite),
                  if (visites[i].typeLabel != 'Non précisé')
                    visites[i].typeLabel,
                  if ((visites[i].lieu ?? '').trim().isNotEmpty)
                    visites[i].lieu!.trim(),
                  visites[i].statutLabel,
                ].join(' · '),
                separateur: i < _visites.length - 1,
              ),
          ],
        ),
      ],
    ];
  }

  Widget _ligneRadar(AlerteRadar a, bool separateur) {
    final dessous = [
      'Absent ${a.absencesConsecutives} cultes',
      if (a.alerte.trim().isNotEmpty) a.alerte.trim(),
      if (a.dernierePresence != null)
        'Dernière présence ${afficherDate(a.dernierePresence)}',
      if ((a.visiteMotif ?? '').trim().isNotEmpty) a.visiteMotif!.trim(),
    ].join(' · ');
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              MaquetteAvatar(nom: a.membreNom),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MaquetteNomUneLigne(
                      texte: a.membreNom,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    Text(
                      dessous,
                      maxLines: 2,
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
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: 'Visite, ${a.membreNom}',
                child: Material(
                  color: PaletteEsc.bleu,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap:
                        () => _createVisite(
                          List<Member>.of(_membres),
                          memberIdPrefill: a.memberId,
                          motifPrefill: a.visiteMotif,
                          typePrefill: a.visiteType,
                        ),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: const Text(
                        'Visite',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  List<Widget> _sectionAccompagnement() {
    final accompagnements =
        _accompagnements.where((a) {
          if (_filtre == 'en_cours' && a.statut != 'en_cours') return false;
          if (_filtre == 'termine' && a.statut == 'en_cours') return false;
          if (_filtre == 'haute' &&
              a.priorite != 'haute' &&
              a.priorite != 'urgente') {
            return false;
          }
          return _correspondNom(_nom(a.memberId), a.typeLabel);
        }).toList();
    if (accompagnements.isEmpty) {
      return const [EtatVideMaquette(message: 'Aucun accompagnement.')];
    }
    return [
      ListeMaquette(
        bas: 0,
        enfants: [
          for (var i = 0; i < accompagnements.length; i++)
            LigneMaquette(
              debut: MaquetteAvatar(nom: _nom(accompagnements[i].memberId)),
              titre: _nom(accompagnements[i].memberId),
              sousTitre: [
                if (accompagnements[i].typeLabel != 'Non précisé')
                  accompagnements[i].typeLabel,
                accompagnements[i].prioriteLabel,
                accompagnements[i].statut == 'en_cours'
                    ? 'En cours'
                    : 'Terminé',
              ].join(' · '),
              separateur: i < _accompagnements.length - 1,
              onTap: () => _showAccompagnement(accompagnements[i]),
            ),
        ],
      ),
    ];
  }
}

/// Aperçu impression Radar. Impression web existante,
/// limite dite sur mobile, aucun faux succès.
class _ImpressionRadarScreen extends StatelessWidget {
  final String titre;
  final List<(String, String)> lignes;

  const _ImpressionRadarScreen({required this.titre, required this.lignes});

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
                          sousTitre: lignes[i].$2,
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
