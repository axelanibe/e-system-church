import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/presences.dart';
import '../models/rsvp.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'checkin_enfants_screen.dart';
import 'presences_screen.dart';
import 'rapports_culte_activite_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Demande de segment pour CultesScreen, segment cible et numéro
/// de série. 0 Cultes, 1 Présences, 2 Enfants.
typedef DemandeSegmentCultes = ({int segment, int serie, bool scanner});

/// Nom du jour de la semaine, 0 dimanche, 6 samedi.
String _nomJour(int jour) {
  const noms = [
    'Dimanche',
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
  ];
  return (jour >= 0 && jour < noms.length) ? noms[jour] : 'Jour $jour';
}

/// Cultes. Trois segments, Cultes, Présences, Enfants.
/// Carte bleue du culte affiché, liste maquette des autres
/// cultes réels, recherche maquette, plus en
/// haut à droite pour créer un culte, trois points pour les
/// actions secondaires, types, événements, export et médias.
/// Détail avec programme, modérateur et participants réels.
/// Présences et check-in enfants vivent dans leurs segments,
/// logique existante préservée. Lecture seule, aucune écriture.
class CultesScreen extends StatefulWidget {
  final int segmentInitial;
  final bool afficheRetour;
  final ValueNotifier<DemandeSegmentCultes?>? demandeSegment;

  const CultesScreen({
    super.key,
    this.segmentInitial = 0,
    this.afficheRetour = false,
    this.demandeSegment,
  });

  @override
  State<CultesScreen> createState() => _CultesScreenState();
}

class _CultesScreenState extends State<CultesScreen> {
  late int _segment;
  final ValueNotifier<int> _demandeScanner = ValueNotifier(0);
  final _rechercheController = TextEditingController();
  String _requete = '';

  late Future<List<Culte>> _cultesFuture;
  late Future<List<CulteType>> _typesFuture;
  late Future<List<EvenementSpecial>> _evenementsFuture;

  @override
  void initState() {
    super.initState();
    _segment = widget.segmentInitial.clamp(0, 2);
    widget.demandeSegment?.addListener(_appliquerDemande);
    _appliquerDemande();
    _refreshAll();
  }

  @override
  void dispose() {
    widget.demandeSegment?.removeListener(_appliquerDemande);
    _demandeScanner.dispose();
    _rechercheController.dispose();
    super.dispose();
  }

  void _appliquerDemande() {
    final demande = widget.demandeSegment?.value;
    if (demande == null) return;
    final segment = demande.segment.clamp(0, 2);
    if (segment != _segment && mounted) {
      setState(() => _segment = segment);
    } else {
      _segment = segment;
    }
    if (demande.scanner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _demandeScanner.value = demande.serie + 1;
      });
    }
  }

  void _refreshAll() {
    final api = context.read<AppState>().api;
    _cultesFuture = api.getCultes();
    _typesFuture = api.getCulteTypes();
    _evenementsFuture = api.getEvenementsSpeciaux();
  }

  void _refresh() {
    setState(_refreshAll);
  }

  bool _matches(String text) =>
      _requete.isEmpty || text.toLowerCase().contains(_requete);

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _createType() async {
    final nomController = TextEditingController();
    final jourController = TextEditingController();
    final heureController = TextEditingController();
    final dureeController = TextEditingController();
    final lieuController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouveau type de culte',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom'),
        dialogTextField(
          controller: jourController,
          label: 'Jour de la semaine',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: heureController, label: 'Heure de début'),
        dialogTextField(
          controller: dureeController,
          label: 'Durée en minutes',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: lieuController, label: 'Lieu'),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createCulteType(
            nom: nomController.text.trim(),
            jourSemaine: int.tryParse(jourController.text.trim()),
            heureDebut: _opt(heureController),
            dureeMinutes: int.tryParse(dureeController.text.trim()),
            lieu: _opt(lieuController),
          );
          if (mounted) showSuccess(context, 'Type de culte créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createEvenement() async {
    final api = context.read<AppState>().api;
    final titreController = TextEditingController();
    final debutController = TextEditingController();
    final finController = TextEditingController();
    final descriptionController = TextEditingController();
    final lieuController = TextEditingController();
    String? responsableNom;
    String type = 'autre';
    List<Member> membres = [];
    try {
      membres = await chargerTousMembres(api);
    } catch (_) {
      // La liste est facultative, le nom libre suffit.
    }
    if (!mounted) return;
    await showCreateDialog(
      context: context,
      title: 'Nouvel événement spécial',
      saveLabel: 'Créer',
      fields: [
        mentionChampsObligatoires,
        dialogDropdown<String>(
          value: type,
          label: 'Type',
          options: const {
            'mariage': 'Mariage',
            'bapteme_eau': 'Baptême d’eau',
            'dedicace_enfant': 'Dédicace d’enfant',
            'funerailles': 'Funérailles',
            'conference': 'Conférence',
            'campagne': 'Campagne',
            'jeune': 'Jeûne',
            'autre': 'Autre',
          },
          onChanged: (v) => type = v ?? 'autre',
        ),
        dialogTextField(
          controller: titreController,
          label: 'Titre *',
          aide: 'Ex. Mariage de Koné et Yao',
        ),
        dialogDateField(
          context: context,
          controller: debutController,
          label: 'Date de début *',
        ),
        dialogDateField(
          context: context,
          controller: finController,
          label: 'Date de fin',
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
          aide: 'Ce que les membres doivent savoir.',
        ),
        dialogTextField(
          controller: lieuController,
          label: 'Lieu',
          aide: 'Ex. Temple principal',
        ),
        ChampResponsableNomLibre(
          membres: membres,
          valeurInitiale: null,
          onChanged: (v) => responsableNom = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Responsable',
          aide:
              'Choisissez un membre de la base, créez-le s’il n’y est '
              'pas, ou tapez un nom.',
        ),
      ],
      isValid:
          () =>
              titreController.text.trim().length >= 2 &&
              debutController.text.trim().isNotEmpty,
      messageInvalide:
          'Entrez un titre (2 lettres au minimum) et une date de début.',
      onSave: () async {
        try {
          await context.read<AppState>().api.createEvenementSpecial(
            type: type,
            titre: titreController.text.trim(),
            dateDebut: debutController.text.trim(),
            dateFin:
                finController.text.trim().isEmpty
                    ? null
                    : finController.text.trim(),
            description: _opt(descriptionController),
            lieu: _opt(lieuController),
            responsable: responsableNom,
          );
          if (mounted) showSuccess(context, 'Événement créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _exporterCultesPdf() async {
    try {
      final bytes = await context.read<AppState>().api.exporterCultesPdf();
      final fileName =
          'cultes-${DateTime.now().toIso8601String().substring(0, 10)}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf'),
          ],
          subject: 'Cultes et présences',
        ),
      );
      if (mounted) showSuccess(context, 'Export PDF partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ouvrirPoints(bool lectureSeule) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Cultes',
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!lectureSeule)
              LignePlateEsc(
                icone: 'calendar-plus',
                titre: 'Nouveau type de culte',
                onTap: () => Navigator.of(sheetContext).pop('type'),
              ),
            if (!lectureSeule)
              LignePlateEsc(
                icone: 'calendar-days',
                titre: 'Nouvel événement spécial',
                onTap: () => Navigator.of(sheetContext).pop('evenement'),
              ),
            LignePlateEsc(
              icone: 'download',
              titre: 'Exporter en PDF',
              sousTitre: 'Cultes et présences',
              separateur: false,
              onTap: () => Navigator.of(sheetContext).pop('export'),
            ),
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'type':
        await _createType();
      case 'evenement':
        await _createEvenement();
      case 'export':
        await _exporterCultesPdf();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lectureSeule = state.lectureSeule;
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
                TitreEcranLot4(
                  titre: 'Cultes',
                  afficheRetour: widget.afficheRetour,
                  tooltipPlus: 'Nouveau culte',
                  onPlus:
                      _segment == 0 && !lectureSeule
                          ? () => ouvrirNouveauCulte(context, onCree: _refresh)
                          : null,
                  onPoints:
                      _segment == 0 ? () => _ouvrirPoints(lectureSeule) : null,
                ),
                const SizedBox(height: 12),
                SegmentsMaquette(
                  libelles: const ['Cultes', 'Présences', 'Enfants'],
                  index: _segment,
                  onChanged: (i) => setState(() => _segment = i),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_segment) {
              1 => ContenuPresences(demandeScanner: _demandeScanner),
              2 => const ContenuCheckinEnfants(),
              _ => _segmentCultes(state, lectureSeule),
            },
          ),
        ],
      ),
    );
  }

  Widget _segmentCultes(AppState state, bool lectureSeule) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
        children: [
          RechercheMaquette(
            controller: _rechercheController,
            libelleAccessible: 'Rechercher un culte',
            onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Culte>>(
            future: _cultesFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: AppLoading(),
                );
              }
              if (snapshot.hasError) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }
              final tous = snapshot.data!;
              final items =
                  tous
                      .where(
                        (c) =>
                            _matches(c.titre) ||
                            _matches(c.orateur ?? '') ||
                            _matches(c.moderateur ?? '') ||
                            _matches(c.theme ?? ''),
                      )
                      .toList();
              if (items.isEmpty) {
                return EtatVideMaquette(
                  message:
                      tous.isEmpty
                          ? 'Aucun culte planifié.'
                          : 'Aucun culte ne correspond à la recherche.',
                );
              }
              final affiche = items.first;
              final autres = items.skip(1).toList();
              final maintenant = DateTime.now();
              final dateAffichee = affiche.date;
              final duJour =
                  dateAffichee != null &&
                  dateAffichee.year == maintenant.year &&
                  dateAffichee.month == maintenant.month &&
                  dateAffichee.day == maintenant.day;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MaquetteCarteCulte(
                    nomEglise: state.church?.nomAffiche ?? 'e-System Church',
                    etiquette: duJour ? 'Culte du jour' : 'Prochain culte',
                    titre: affiche.titre,
                    details: [
                      afficherDateTimeSansDecalage(affiche.dateHeure),
                      if ((affiche.theme ?? '').trim().isNotEmpty)
                        'Thème, ${affiche.theme!.trim()}',
                      if ((affiche.orateur ?? '').trim().isNotEmpty)
                        'Conducteur, ${affiche.orateur!.trim()}',
                      if ((affiche.moderateur ?? '').trim().isNotEmpty)
                        'Modérateur, ${affiche.moderateur!.trim()}',
                    ],
                    pastilles: [
                      if ((affiche.lieu ?? '').trim().isNotEmpty)
                        MaquettePastilleCulte(
                          icone: 'map-pin',
                          texte: affiche.lieu!.trim(),
                        ),
                      const MaquettePastilleCulte(
                        icone: 'users',
                        texte: 'Présences ouvertes',
                      ),
                    ],
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CulteDetailScreen(culte: affiche),
                        ),
                      );
                      if (mounted) _refresh();
                    },
                  ),
                  if (autres.isNotEmpty) ...[
                    TitreSectionMaquette(
                      titre: 'Cultes',
                      etiquette: pluriel(items.length, 'culte'),
                      haut: 8,
                    ),
                    ListeMaquette(
                      enfants: [
                        for (var i = 0; i < autres.length; i++)
                          LigneMaquette(
                            icone: 'church',
                            titre: autres[i].titre,
                            sousTitre: [
                              afficherDateTimeSansDecalage(autres[i].dateHeure),
                              if ((autres[i].lieu ?? '').isNotEmpty)
                                autres[i].lieu!,
                              if ((autres[i].orateur ?? '').isNotEmpty)
                                'Conducteur, ${autres[i].orateur}',
                              if ((autres[i].moderateur ?? '').isNotEmpty)
                                'Modérateur, ${autres[i].moderateur}',
                              if ((autres[i].theme ?? '').isNotEmpty)
                                autres[i].theme!,
                            ].join(', '),
                            separateur: i < autres.length - 1,
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder:
                                      (_) =>
                                          CulteDetailScreen(culte: autres[i]),
                                ),
                              );
                              if (mounted) _refresh();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          FutureBuilder<List<CulteType>>(
            future: _typesFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const AppLoading();
              }
              if (snapshot.hasError) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }
              final types =
                  snapshot.data!.where((t) => _matches(t.nom)).toList();
              if (types.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TitreSectionMaquette(
                    titre: 'Types de cultes',
                    etiquette: '${types.length}',
                    haut: 8,
                  ),
                  for (final t in types)
                    LigneValeurEsc(
                      icone: 'calendar-clock',
                      titre: t.nom,
                      sousTitre: [
                        if (t.jourSemaine != null) _nomJour(t.jourSemaine!),
                        if ((t.heureDebut ?? '').isNotEmpty) t.heureDebut!,
                        if (t.dureeMinutes != null) '${t.dureeMinutes} min',
                        if ((t.lieu ?? '').isNotEmpty) t.lieu!,
                      ].join(' · '),
                    ),
                ],
              );
            },
          ),
          FutureBuilder<List<EvenementSpecial>>(
            future: _evenementsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const AppLoading();
              }
              if (snapshot.hasError) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }
              final evenements =
                  snapshot.data!.where((e) => _matches(e.titre)).toList();
              if (evenements.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TitreSectionMaquette(
                    titre: 'Événements spéciaux',
                    etiquette: '${evenements.length}',
                    haut: 8,
                  ),
                  for (final e in evenements)
                    LigneValeurEsc(
                      icone: 'calendar-days',
                      titre: e.titre,
                      sousTitre: [
                        e.typeLabel,
                        afficherDate(e.dateDebut),
                        if ((e.lieu ?? '').isNotEmpty) e.lieu!,
                        if ((e.responsable ?? '').isNotEmpty) e.responsable!,
                      ].join(' · '),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Formulaire « Nouveau culte ». Date et heure séparées, lieu,
/// conducteur choisi dans la liste des membres, obligatoire, son
/// nom est stocké dans le champ orateur existant, thème
/// facultatif, modérateur facultatif. Membres chargés par pages
/// de 100. Titre dérivé du jour, le serveur l'exige.
Future<void> ouvrirNouveauCulte(
  BuildContext context, {
  VoidCallback? onCree,
}) async {
  if (context.read<AppState>().lectureSeule) {
    showApiError(
      context,
      'Lecture seule, la création est bloquée pendant l’essai expiré.',
    );
    return;
  }
  final api = context.read<AppState>().api;
  List<Member> membres;
  try {
    membres = await chargerTousMembres(api);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return;
  }
  if (!context.mounted) return;
  final dateController = TextEditingController();
  final heureController = TextEditingController();
  final lieuController = TextEditingController();
  final themeController = TextEditingController();
  String? conducteurId;
  String? moderateurId;
  await showCreateDialog(
    context: context,
    title: 'Nouveau culte',
    saveLabel: 'Créer le culte',
    fields: [
      mentionChampsObligatoires,
      dialogDateField(
        context: context,
        controller: dateController,
        label: 'Date *',
      ),
      dialogTimeField(controller: heureController, label: 'Heure *'),
      dialogTextField(
        controller: lieuController,
        label: 'Lieu *',
        hintText: 'Lieu du culte',
        aide: 'Ex. Temple principal',
      ),
      dialogTextField(
        controller: themeController,
        label: 'Thème',
        hintText: 'Thème du culte',
        aide: 'Ex. La foi qui déplace les montagnes',
      ),
      ChampMembreChoisirCreer(
        membres: membres,
        valeur: conducteurId,
        onChanged: (v) => conducteurId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => membres.add(m),
        label: 'Conducteur',
        obligatoire: true,
        aide:
            'Qui conduit ce culte ? Choisissez un membre de la base, '
            'ou créez-le sur place s’il n’y est pas encore.',
      ),
      ChampMembreChoisirCreer(
        membres: membres,
        valeur: moderateurId,
        onChanged: (v) => moderateurId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => membres.add(m),
        label: 'Modérateur',
        aide:
            'Qui modère ce culte ? Facultatif, choisissez un membre '
            'de la base, ou créez-le sur place s’il n’y est pas encore.',
      ),
    ],
    isValid:
        () =>
            dateController.text.trim().isNotEmpty &&
            heureController.text.trim().isNotEmpty &&
            lieuController.text.trim().isNotEmpty &&
            conducteurId != null,
    messageInvalide:
        'Choisissez une date, une heure, un lieu et un conducteur.',
    onSave: () async {
      try {
        final date = parseDate(dateController.text.trim())!;
        final conducteur = membres.firstWhere((m) => m.id == conducteurId);
        final moderateur =
            moderateurId == null
                ? null
                : membres.firstWhere((m) => m.id == moderateurId);
        await api.createCulte(
          titre: 'Culte du ${_nomJour(date.weekday % 7)}',
          dateHeure:
              '${dateController.text.trim()} ${heureController.text.trim()}',
          lieu: lieuController.text.trim(),
          orateur: conducteur.fullName,
          theme:
              themeController.text.trim().isEmpty
                  ? null
                  : themeController.text.trim(),
          moderateur: moderateur?.fullName,
        );
        if (context.mounted) showSuccess(context, 'Culte créé.');
        onCree?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

/// Détail d'un culte, lot 4. Informations réelles, programme,
/// ordre du culte, participants pointés et confirmations, plus
/// gris pour ajouter un élément, trois points pour le rapport
/// et la suppression. Retour visible.
class CulteDetailScreen extends StatefulWidget {
  final Culte culte;

  const CulteDetailScreen({super.key, required this.culte});

  @override
  State<CulteDetailScreen> createState() => _CulteDetailScreenState();
}

class _CulteDetailScreenState extends State<CulteDetailScreen> {
  final _rechercheController = TextEditingController();
  String _requete = '';
  late Future<List<OrdreCulteItem>> _programmeFuture;
  late Future<List<Presence>> _presencesFuture;
  late Future<RsvpListe> _rsvpFuture;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _programmeFuture = api.getOrdreCulte(widget.culte.id);
    _presencesFuture = api.getPresences(culteId: widget.culte.id);
    _rsvpFuture = api.getRsvpCulte(widget.culte.id);
  }

  void _refresh() => setState(_charger);

  Future<void> _addItem() async {
    final titreController = TextEditingController();
    final ordreController = TextEditingController();
    final descriptionController = TextEditingController();
    final intervenantController = TextEditingController();
    final dureeController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Ajouter un élément au programme',
      saveLabel: 'Ajouter',
      fields: [
        dialogTextField(controller: titreController, label: 'Titre'),
        dialogTextField(
          controller: ordreController,
          label: 'Ordre',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
        ),
        dialogTextField(
          controller: intervenantController,
          label: 'Intervenant',
        ),
        dialogTextField(
          controller: dureeController,
          label: 'Durée en minutes',
          keyboardType: TextInputType.number,
        ),
      ],
      isValid: () => titreController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createOrdreCulteItem(
            culteId: widget.culte.id,
            titre: titreController.text.trim(),
            ordre: int.tryParse(ordreController.text.trim()) ?? 0,
            description:
                descriptionController.text.trim().isEmpty
                    ? null
                    : descriptionController.text.trim(),
            intervenant:
                intervenantController.text.trim().isEmpty
                    ? null
                    : intervenantController.text.trim(),
            dureeMinutes: int.tryParse(dureeController.text.trim()),
          );
          if (mounted) {
            showSuccess(context, 'Élément ajouté au programme.');
          }
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _deleteCulte() async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement le culte « ${widget.culte.titre} » ?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<AppState>().api.deleteCulte(widget.culte.id);
      if (!mounted) return;
      showSuccess(context, 'Culte supprimé.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ouvrirPoints(bool lectureSeule) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: widget.culte.titre,
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!lectureSeule)
              LignePlateEsc(
                icone: 'file-text',
                titre: 'Rédiger le rapport',
                onTap: () => Navigator.of(sheetContext).pop('rapport'),
              ),
            if (!lectureSeule)
              LignePlateEsc(
                icone: 'x',
                titre: 'Supprimer le culte',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('supprimer'),
              ),
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    if (choix == 'rapport') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder:
              (_) => NouveauRapportCulteActiviteScreen(
                cultePreselectionne: widget.culte,
              ),
        ),
      );
    } else if (choix == 'supprimer') {
      await _deleteCulte();
    }
  }

  @override
  Widget build(BuildContext context) {
    final culte = widget.culte;
    final lectureSeule = context.watch<AppState>().lectureSeule;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        title: NomUneLigne(
          texte: culte.titre,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        actions: [
          if (!lectureSeule)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: BoutonPointsSecondaire(
                onPressed: () => _ouvrirPoints(lectureSeule),
              ),
            ),
          if (!lectureSeule)
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: BoutonCreationPlus(
                tooltip: 'Ajouter un élément',
                onPressed: _addItem,
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
          children: [
            BlocGrisEsc(
              enfant: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NomUneLigne(
                    texte: culte.titre,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      afficherDateTimeSansDecalage(culte.dateHeure),
                      if ((culte.lieu ?? '').isNotEmpty) culte.lieu!,
                    ].join(' · '),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  if ((culte.orateur ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Conducteur : ${culte.orateur}',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                  if ((culte.moderateur ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Modérateur : ${culte.moderateur}',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                  if ((culte.theme ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Thème : ${culte.theme}',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            RechercheMaquette(
              controller: _rechercheController,
              libelleAccessible: 'Rechercher un élément',
              onChanged:
                  (v) => setState(() => _requete = v.trim().toLowerCase()),
            ),
            FutureBuilder<List<OrdreCulteItem>>(
              future: _programmeFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: AppLoading(),
                  );
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final tous = snapshot.data!;
                final items =
                    tous
                        .where(
                          (i) =>
                              _requete.isEmpty ||
                              i.titre.toLowerCase().contains(_requete),
                        )
                        .toList();
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: EtatVideMaquette(
                      message:
                          tous.isEmpty
                              ? 'Aucun élément dans le programme.'
                              : 'Aucun élément ne correspond à la recherche.',
                    ),
                  );
                }
                return Column(
                  children: [
                    TitreSectionMaquette(
                      titre: 'Programme',
                      etiquette: pluriel(items.length, 'élément'),
                      haut: 8,
                    ),
                    for (final item in items)
                      LigneValeurEsc(
                        titre: '${item.ordre}. ${item.titre}',
                        sousTitre: [
                          if ((item.intervenant ?? '').isNotEmpty)
                            item.intervenant!,
                          if (item.dureeMinutes != null)
                            '${item.dureeMinutes} min',
                          if ((item.description ?? '').isNotEmpty)
                            item.description!,
                        ].join(' · '),
                      ),
                  ],
                );
              },
            ),
            const TitreSectionMaquette(titre: 'Participants pointés', haut: 8),
            FutureBuilder<List<Presence>>(
              future: _presencesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final presences = snapshot.data!;
                if (presences.isEmpty) {
                  return const EtatVideMaquette(
                    message: 'Aucun participant pointé pour ce culte.',
                  );
                }
                return Column(
                  children: [
                    TitreSectionMaquette(
                      titre: 'Participants',
                      etiquette: pluriel(presences.length, 'participant'),
                      haut: 8,
                    ),
                    for (final p in presences)
                      LigneValeurEsc(
                        icone: 'user-check',
                        titre: p.membreNom ?? p.memberId,
                        sousTitre: afficherDateTime(p.pointeAt),
                        statut: p.statutLabel,
                        statutAlerte: p.statut == 'absent',
                      ),
                  ],
                );
              },
            ),
            const TitreSectionMaquette(
              titre: 'Confirmations « Je serai présent »',
              haut: 8,
            ),
            FutureBuilder<RsvpListe>(
              future: _rsvpFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final rsvp = snapshot.data!;
                if (rsvp.confirmes.isEmpty) {
                  return const EtatVideMaquette(
                    message: 'Aucune confirmation pour ce culte.',
                  );
                }
                return Column(
                  children: [
                    TitreSectionMaquette(
                      titre: 'Confirmés',
                      etiquette: pluriel(
                        rsvp.total,
                        'membre confirmé',
                        'membres confirmés',
                      ),
                      haut: 8,
                    ),
                    for (final c in rsvp.confirmes)
                      LigneValeurEsc(
                        icone: 'calendar-check',
                        titre: c.membreNom,
                        sousTitre: [
                          if (c.membreMatricule != null) c.membreMatricule!,
                          if (c.createdAt != null)
                            afficherDateTime(c.createdAt),
                        ].join(' · '),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
