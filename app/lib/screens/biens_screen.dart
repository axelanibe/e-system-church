import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/biens.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Salles et réservations, matériel et maintenance.
/// Intérieur smart compact, chiffres, recherche et filtres
/// avant les listes, surplus dans trois points.
class BiensScreen extends StatefulWidget {
  const BiensScreen({super.key});

  @override
  State<BiensScreen> createState() => _BiensScreenState();
}

class _BiensScreenState extends State<BiensScreen> {
  int _tab = 0;
  final _searchController = TextEditingController();
  String _query = '';
  String? _statutReservation;
  String? _categorieMateriel;
  String? _etatMateriel;

  late Future<List<Salle>> _sallesFuture;
  late Future<List<ReservationSalle>> _reservationsFuture;
  late Future<List<Materiel>> _materielFuture;
  late Future<List<MaintenanceMateriel>> _maintenanceFuture;
  late Future<MemberPage> _membresFuture;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _sallesFuture = api.getSalles();
    _reservationsFuture = api.getReservationsSalles();
    _materielFuture = api.getMateriel();
    _maintenanceFuture = api.getMaintenanceMateriel();
    _membresFuture = api.getMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _sallesFuture = api.getSalles();
      _reservationsFuture = api.getReservationsSalles();
      _materielFuture = api.getMateriel();
      _maintenanceFuture = api.getMaintenanceMateriel();
    });
  }

  Future<void> _deleteSalle(Salle salle) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement la salle « ${salle.nom} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteSalle(salle.id);
      if (mounted) showSuccess(context, 'Salle supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  bool _matches(String text) =>
      _query.isEmpty ||
      normaliserSansAccentsMaquette(
        text,
      ).contains(normaliserSansAccentsMaquette(_query));

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<List<Member>> _membres() async => (await _membresFuture).membres;

  Future<void> _createSalle() async {
    final nomController = TextEditingController();
    final capaciteController = TextEditingController();
    final descriptionController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle salle',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom de la salle'),
        dialogTextField(
          controller: capaciteController,
          label: 'Capacité',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
        ),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createSalle(
            nom: nomController.text.trim(),
            capacite: int.tryParse(capaciteController.text.trim()),
            description: _opt(descriptionController),
          );
          if (mounted) showSuccess(context, 'Salle créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createReservation(List<Salle> salles) async {
    String? salleId = salles.isEmpty ? null : salles.first.id;
    final titreController = TextEditingController();
    final debutController = TextEditingController();
    final finController = TextEditingController();
    final reserveParController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle réservation',
      saveLabel: 'Créer',
      fields: [
        dialogDropdown<String?>(
          value: salleId,
          label: 'Salle',
          options: {for (final s in salles) s.id: s.nom},
          onChanged: (v) => salleId = v,
        ),
        dialogTextField(controller: titreController, label: 'Titre'),
        dialogTextField(controller: debutController, label: 'Début'),
        dialogTextField(controller: finController, label: 'Fin'),
        dialogTextField(controller: reserveParController, label: 'Réservé par'),
      ],
      isValid: () => salleId != null && titreController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createReservationSalle(
            salleId: salleId!,
            titre: titreController.text.trim(),
            debut: debutController.text.trim(),
            fin: finController.text.trim(),
            reservePar: _opt(reserveParController),
          );
          if (mounted) showSuccess(context, 'Réservation créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createMateriel(List<Member> membres) async {
    final nomController = TextEditingController();
    final categorieController = TextEditingController();
    final quantiteController = TextEditingController();
    String etat = 'bon';
    String? responsableId;
    await showCreateDialog(
      context: context,
      title: 'Nouveau matériel',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom du matériel'),
        dialogTextField(controller: categorieController, label: 'Catégorie'),
        dialogTextField(
          controller: quantiteController,
          label: 'Quantité',
          keyboardType: TextInputType.number,
        ),
        dialogDropdown<String>(
          value: etat,
          label: 'État',
          options: const {
            'bon': 'Bon',
            'a_reparer': 'À réparer',
            'hors_service': 'Hors service',
          },
          onChanged: (v) => etat = v ?? 'bon',
        ),
        dialogDropdown<String?>(
          value: responsableId,
          label: 'Responsable',
          options: {
            null: 'Aucun',
            for (final m in membres) m.id: '${m.fullName} (${m.matricule})',
          },
          onChanged: (v) => responsableId = v,
        ),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createMateriel(
            nom: nomController.text.trim(),
            categorie: _opt(categorieController),
            quantite: int.tryParse(quantiteController.text.trim()) ?? 1,
            etat: etat,
            responsableMemberId: responsableId,
          );
          if (mounted) showSuccess(context, 'Matériel ajouté.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createMaintenance(List<Materiel> materiels) async {
    String? materielId = materiels.isEmpty ? null : materiels.first.id;
    final descriptionController = TextEditingController();
    final dateController = TextEditingController();
    final coutController = TextEditingController();
    final realiseParController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle maintenance',
      saveLabel: 'Créer',
      fields: [
        dialogDropdown<String?>(
          value: materielId,
          label: 'Matériel',
          options: {for (final m in materiels) m.id: m.nom},
          onChanged: (v) => materielId = v,
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
        ),
        dialogDateField(
          context: context,
          controller: dateController,
          label: 'Date de la maintenance',
        ),
        dialogTextField(
          controller: coutController,
          label: 'Coût',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: realiseParController, label: 'Réalisé par'),
      ],
      isValid: () => materielId != null,
      onSave: () async {
        try {
          await context.read<AppState>().api.createMaintenanceMateriel(
            materielId: materielId!,
            description: descriptionController.text.trim(),
            dateMaintenance:
                dateController.text.trim().isEmpty
                    ? null
                    : dateController.text.trim(),
            coutFcfa: int.tryParse(coutController.text.trim()),
            realisePar: _opt(realiseParController),
          );
          if (mounted) showSuccess(context, 'Maintenance enregistrée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  void _detail(String titre, List<(String, String, String?)> lignes) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    titre,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < lignes.length; i++)
                        if ((lignes[i].$3 ?? '').isNotEmpty)
                          LigneMaquette(
                            icone: lignes[i].$1,
                            titre: lignes[i].$2,
                            sousTitre: lignes[i].$3,
                            separateur: i < lignes.length - 1,
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _recherche(String libelle) {
    return RechercheMaquette(
      controller: _searchController,
      hint: 'Rechercher',
      libelleAccessible: libelle,
      onChanged: (v) => setState(() => _query = v.trim()),
    );
  }

  Widget _sallesTab(
    List<Salle> toutesSalles,
    List<ReservationSalle> toutesReservations,
  ) {
    final salles =
        toutesSalles
            .where((s) => _matches('${s.nom} ${s.description ?? ''}'))
            .toList();
    final reservations =
        toutesReservations.where((r) {
          if (_statutReservation != null && r.statut != _statutReservation) {
            return false;
          }
          return _matches('${r.titre} ${r.reservePar ?? ''}');
        }).toList();
    final sallesNoms = {for (final s in toutesSalles) s.id: s.nom};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _recherche('Rechercher une salle ou une réservation'),
        const SizedBox(height: 8),
        FiltreDeroulantMaquette<String?>(
          descripteur: DescripteurFiltreMaquette<String?>(
            libelle: 'Statut',
            hintRecherche: 'Rechercher un statut',
            valeur: _statutReservation,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
              OptionFiltreMaquette<String?>(
                valeur: 'confirmee',
                libelle: 'Confirmée',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'annulee',
                libelle: 'Annulée',
              ),
            ],
            onChanged: (v) => setState(() => _statutReservation = v),
          ),
        ),
        const SizedBox(height: 12),
        const TitreSectionMaquette(titre: 'Salles', haut: 0),
        if (salles.isEmpty)
          const EtatVideMaquette(message: 'Aucune salle.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < salles.length; i++)
                LigneMaquette(
                  icone: 'building-2',
                  titre: salles[i].nom,
                  sousTitre: salles[i].description,
                  valeur:
                      salles[i].capacite == null
                          ? null
                          : '${salles[i].capacite} places',
                  separateur: i < salles.length - 1,
                  onTap:
                      () => _detail(salles[i].nom, [
                        ('users', 'Capacité', salles[i].capacite?.toString()),
                        ('file-text', 'Description', salles[i].description),
                        ('user-check', 'Qui gère', 'Admin d’église'),
                      ]),
                  fin: _TroisPointsC(
                    actions: const [('supprimer', 'Supprimer')],
                    onChoix: (choix) {
                      if (choix == 'supprimer') _deleteSalle(salles[i]);
                    },
                  ),
                ),
            ],
          ),
        const TitreSectionMaquette(titre: 'Réservations'),
        if (reservations.isEmpty)
          const EtatVideMaquette(message: 'Aucune réservation.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < reservations.length; i++)
                LigneMaquette(
                  icone: 'calendar-check',
                  titre: reservations[i].titre,
                  sousTitre:
                      '${sallesNoms[reservations[i].salleId] ?? ''} · ${afficherDateTime(reservations[i].debut)}',
                  valeur: reservations[i].statutLabel,
                  separateur: i < reservations.length - 1,
                  onTap:
                      () => _detail(reservations[i].titre, [
                        (
                          'building-2',
                          'Salle',
                          sallesNoms[reservations[i].salleId],
                        ),
                        (
                          'clock',
                          'Début',
                          afficherDateTime(reservations[i].debut),
                        ),
                        ('clock', 'Fin', afficherDateTime(reservations[i].fin)),
                        (
                          'user-check',
                          'Qui gère',
                          reservations[i].reservePar ?? 'Admin d’église',
                        ),
                      ]),
                ),
            ],
          ),
      ],
    );
  }

  Widget _materielTab(
    List<Materiel> toutMateriel,
    List<MaintenanceMateriel> toutesMaintenances,
    Map<String, String> noms,
  ) {
    final state = context.watch<AppState>();
    final categories = <String>[];
    for (final m in toutMateriel) {
      final c = (m.categorie ?? '').trim();
      if (c.isNotEmpty && !categories.contains(c)) categories.add(c);
    }
    final items =
        toutMateriel.where((m) {
          if (_categorieMateriel != null && m.categorie != _categorieMateriel) {
            return false;
          }
          if (_etatMateriel != null && m.etat != _etatMateriel) return false;
          return _matches('${m.nom} ${m.categorie ?? ''} ${m.etat}');
        }).toList();
    final maintenances =
        toutesMaintenances.where((m) => _matches(m.description)).toList();
    final materielNoms = {for (final m in toutMateriel) m.id: m.nom};
    String etatLabel(String etat) => switch (etat) {
      'a_reparer' => 'À réparer',
      'hors_service' => 'Hors service',
      _ => 'Bon',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _recherche('Rechercher du matériel'),
        const SizedBox(height: 8),
        PaireFiltresDeroulantsMaquette<String?, String?>(
          premier: DescripteurFiltreMaquette<String?>(
            libelle: 'Catégorie',
            hintRecherche: 'Rechercher une catégorie',
            valeur: _categorieMateriel,
            valeurParDefaut: null,
            options: [
              const OptionFiltreMaquette<String?>(
                valeur: null,
                libelle: 'Toutes',
              ),
              for (final c in categories)
                OptionFiltreMaquette<String?>(valeur: c, libelle: c),
            ],
            onChanged: (v) => setState(() => _categorieMateriel = v),
          ),
          second: DescripteurFiltreMaquette<String?>(
            libelle: 'État',
            hintRecherche: 'Rechercher un état',
            valeur: _etatMateriel,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
              OptionFiltreMaquette<String?>(valeur: 'bon', libelle: 'Bon'),
              OptionFiltreMaquette<String?>(
                valeur: 'a_reparer',
                libelle: 'À réparer',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'hors_service',
                libelle: 'Hors service',
              ),
            ],
            onChanged: (v) => setState(() => _etatMateriel = v),
          ),
        ),
        const SizedBox(height: 12),
        const TitreSectionMaquette(titre: 'Matériel', haut: 0),
        if (items.isEmpty)
          const EtatVideMaquette(message: 'Aucun matériel.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < items.length; i++)
                LigneMaquette(
                  icone: 'hard-drive',
                  titre: items[i].nom,
                  sousTitre: [
                    if ((items[i].categorie ?? '').isNotEmpty)
                      items[i].categorie!,
                    etatLabel(items[i].etat),
                  ].join(' · '),
                  valeur: '× ${items[i].quantite}',
                  separateur: i < items.length - 1,
                  onTap:
                      () => _detail(items[i].nom, [
                        ('tag', 'Catégorie', items[i].categorie),
                        ('check', 'État', etatLabel(items[i].etat)),
                        (
                          'user-check',
                          'Qui gère',
                          noms[items[i].responsableMemberId] ??
                              'Admin d’église',
                        ),
                      ]),
                ),
            ],
          ),
        const TitreSectionMaquette(titre: 'Maintenance'),
        if (maintenances.isEmpty)
          const EtatVideMaquette(message: 'Aucune maintenance.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < maintenances.length; i++)
                LigneMaquette(
                  icone: 'settings',
                  titre: materielNoms[maintenances[i].materielId] ?? 'Matériel',
                  sousTitre: [
                    afficherDate(maintenances[i].dateMaintenance),
                    if (maintenances[i].description.isNotEmpty)
                      maintenances[i].description,
                  ].join(' · '),
                  valeur:
                      maintenances[i].coutFcfa == null
                          ? null
                          : formatMontant(
                            maintenances[i].coutFcfa!,
                            state.devise,
                          ),
                  separateur: i < maintenances.length - 1,
                  onTap:
                      () => _detail(
                        materielNoms[maintenances[i].materielId] ?? 'Matériel',
                        [
                          (
                            'settings',
                            'Description',
                            maintenances[i].description,
                          ),
                          (
                            'calendar-days',
                            'Date',
                            afficherDate(maintenances[i].dateMaintenance),
                          ),
                          (
                            'user-check',
                            'Qui gère',
                            maintenances[i].realisePar ?? 'Admin d’église',
                          ),
                        ],
                      ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _ajouter() async {
    try {
      if (_tab == 0) {
        final choix = await showDialog<String>(
          context: context,
          builder:
              (ctx) => SimpleDialog(
                children: [
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(ctx).pop('salle'),
                    child: const Text('Une salle'),
                  ),
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(ctx).pop('reservation'),
                    child: const Text('Une réservation'),
                  ),
                ],
              ),
        );
        if (choix == 'salle' && mounted) {
          await _createSalle();
        } else if (choix == 'reservation' && mounted) {
          final salles = await _sallesFuture;
          if (mounted) await _createReservation(salles);
        }
      } else {
        final choix = await showDialog<String>(
          context: context,
          builder:
              (ctx) => SimpleDialog(
                children: [
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(ctx).pop('materiel'),
                    child: const Text('Du matériel'),
                  ),
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(ctx).pop('maintenance'),
                    child: const Text('Une maintenance'),
                  ),
                ],
              ),
        );
        if (choix == 'materiel' && mounted) {
          final membres = await _membres();
          if (mounted) await _createMateriel(membres);
        } else if (choix == 'maintenance' && mounted) {
          final materiels = await _materielFuture;
          if (mounted) await _createMaintenance(materiels);
        }
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Salles et réservations'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: BoutonCreationPlus(tooltip: 'Ajouter', onPressed: _ajouter),
          ),
        ],
      ),
      body: FutureBuilder<MemberPage>(
        future: _membresFuture,
        builder: (context, membresSnap) {
          if (membresSnap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (membresSnap.hasError) {
            return AppError(
              message: membresSnap.error.toString(),
              onRetry:
                  () => setState(() {
                    _membresFuture = context.read<AppState>().api.getMembers();
                  }),
            );
          }
          return FutureBuilder<List<Salle>>(
            future: _sallesFuture,
            builder: (context, sallesSnap) {
              if (sallesSnap.connectionState == ConnectionState.waiting) {
                return const AppLoading();
              }
              if (sallesSnap.hasError) {
                return AppError(
                  message: sallesSnap.error.toString(),
                  onRetry: _refresh,
                );
              }
              return FutureBuilder<List<ReservationSalle>>(
                future: _reservationsFuture,
                builder: (context, resSnap) {
                  if (resSnap.connectionState == ConnectionState.waiting) {
                    return const AppLoading();
                  }
                  if (resSnap.hasError) {
                    return AppError(
                      message: resSnap.error.toString(),
                      onRetry: _refresh,
                    );
                  }
                  return FutureBuilder<List<Materiel>>(
                    future: _materielFuture,
                    builder: (context, matSnap) {
                      if (matSnap.connectionState == ConnectionState.waiting) {
                        return const AppLoading();
                      }
                      if (matSnap.hasError) {
                        return AppError(
                          message: matSnap.error.toString(),
                          onRetry: _refresh,
                        );
                      }
                      return FutureBuilder<List<MaintenanceMateriel>>(
                        future: _maintenanceFuture,
                        builder: (context, maintSnap) {
                          if (maintSnap.connectionState ==
                              ConnectionState.waiting) {
                            return const AppLoading();
                          }
                          if (maintSnap.hasError) {
                            return AppError(
                              message: maintSnap.error.toString(),
                              onRetry: _refresh,
                            );
                          }
                          final noms = {
                            for (final m in membresSnap.data!.membres)
                              m.id: m.fullName,
                          };
                          return RefreshIndicator(
                            color: PaletteEsc.bleu,
                            onRefresh: () async => _refresh(),
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                32,
                              ),
                              children: [
                                _ChiffresC([
                                  ('${sallesSnap.data!.length}', 'Salles'),
                                  ('${resSnap.data!.length}', 'Réservations'),
                                  ('${matSnap.data!.length}', 'Matériel'),
                                ]),
                                const SizedBox(height: 12),
                                const _QuiGereC('Admin d’église'),
                                SegmentsMaquette(
                                  libelles: const ['Salles', 'Matériel'],
                                  index: _tab,
                                  onChanged:
                                      (i) => setState(() {
                                        _tab = i;
                                        _query = '';
                                        _searchController.clear();
                                      }),
                                ),
                                const SizedBox(height: 12),
                                if (_tab == 0)
                                  _sallesTab(sallesSnap.data!, resSnap.data!)
                                else
                                  _materielTab(
                                    matSnap.data!,
                                    maintSnap.data!,
                                    noms,
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// Chiffres compacts du groupe C. Trois cartes blanches au plus,
/// chiffre d'abord, libellé court dessous. Aide locale, aucun
/// composant partagé créé sans accord.
class _ChiffresC extends StatelessWidget {
  const _ChiffresC(this.entrees);

  final List<(String, String)> entrees;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$1,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$2,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Trois points du groupe C. Surplus d'actions seulement,
/// action principale visible hors du menu.
class _TroisPointsC extends StatelessWidget {
  const _TroisPointsC({required this.actions, required this.onChoix});

  final List<(String, String)> actions;
  final ValueChanged<String> onChoix;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Plus d’actions',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: IconeLucide(
            nom: 'more-horizontal',
            taille: 22,
            couleur: PaletteEsc.texte,
          ),
        ),
      ),
      onSelected: onChoix,
      itemBuilder:
          (context) => [
            for (final action in actions)
              PopupMenuItem<String>(value: action.$1, child: Text(action.$2)),
          ],
    );
  }
}

/// Qui gère compact, une ligne. Nom réel si connu, rôle sinon,
/// aucun nom inventé.
class _QuiGereC extends StatelessWidget {
  const _QuiGereC(this.sousTitre);

  final String sousTitre;

  @override
  Widget build(BuildContext context) {
    return ListeMaquette(
      bas: 12,
      enfants: [
        LigneMaquette(
          icone: 'user-check',
          titre: 'Qui gère',
          sousTitre: sousTitre,
          separateur: false,
        ),
      ],
    );
  }
}
