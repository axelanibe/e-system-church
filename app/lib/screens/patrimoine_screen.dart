import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/finances.dart';
import '../models/gouvernance.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/tokens.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import 'biens_screen.dart';
import 'inventaire_equipement_screen.dart';

/// Patrimoine : bâtiments et biens avec valeur, assurance, photo
/// et code d’inventaire, maintenance reliée aux dépenses, et accès
/// aux salles, réservations et matériel de BiensScreen. Données
/// distinctes, une seule entrée Menu.
class PatrimoineScreen extends StatefulWidget {
  const PatrimoineScreen({super.key});

  @override
  State<PatrimoineScreen> createState() => _PatrimoineScreenState();
}

/// Types de maintenance (maquette, écran 8). L'API n'a pas de champ
/// type : le type choisi est envoyé comme description.
const _typesMaintenance = {
  'entretien': 'Entretien',
  'reparation': 'Réparation',
  'controle': 'Contrôle',
  'renovation': 'Rénovation',
  'autre': 'Autre',
};

class _PatrimoineScreenState extends State<PatrimoineScreen> {
  int _tab = 0;
  late Future<List<BienPatrimoine>> _biensFuture;
  late Future<List<MaintenancePatrimoine>> _maintenanceFuture;
  late Future<List<Depense>> _depensesFuture;

  final _recherche = TextEditingController();
  String _requete = '';
  String? _categorie;
  String? _assurance;
  String? _typeMaintenance;
  String? _periode;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _biensFuture = api.getBiensPatrimoine();
    _maintenanceFuture = api.getMaintenancePatrimoine();
    _depensesFuture = api.getDepenses();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _biensFuture = api.getBiensPatrimoine();
      _maintenanceFuture = api.getMaintenancePatrimoine();
    });
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _createBien() async {
    final nomController = TextEditingController();
    final valeurController = TextEditingController();
    final assuranceController = TextEditingController();
    final codeController = TextEditingController();
    String categorie = 'batiment';
    // Photo du bien (maquette, écran 8) : sélecteur appareil photo
    // ou galerie, motif FilePicker avec lecture des octets sur le
    // web. Il n'existe pas de route serveur de téléversement pour
    // les photos de biens : la photo choisie est enregistrée en
    // data URI dans `photo_url`, en attendant une route dédiée.
    Uint8List? photoBytes;
    String? photoNom;
    String? photoMime;
    await showCreateDialog(
      context: context,
      title: 'Nouveau bien',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom du bien'),
        dialogDropdown<String>(
          value: categorie,
          label: 'Catégorie',
          options: const {
            'batiment': 'Bâtiment',
            'terrain': 'Terrain',
            'vehicule': 'Véhicule',
            'equipement': 'Équipement',
            'autre': 'Autre',
          },
          onChanged: (v) => categorie = v ?? 'batiment',
        ),
        dialogTextField(
          controller: valeurController,
          label: 'Valeur (FCFA)',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: assuranceController, label: 'Assurance'),
        StatefulBuilder(
          builder:
              (dialogContext, setDialogState) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final result = await FilePicker.platform.pickFiles(
                            type: FileType.image,
                            withData: true,
                          );
                          final file = result?.files.single;
                          if (file == null) return;
                          if (file.size > 2 * 1024 * 1024) {
                            if (mounted) {
                              showApiError(
                                context,
                                'La photo doit peser 2 Mo au maximum.',
                              );
                            }
                            return;
                          }
                          final bytes = file.bytes;
                          if (bytes == null) {
                            if (mounted) {
                              showApiError(
                                context,
                                'Impossible de lire cette photo.',
                              );
                            }
                            return;
                          }
                          final ext = (file.extension ?? 'jpg').toLowerCase();
                          setDialogState(() {
                            photoBytes = bytes;
                            photoNom = file.name;
                            photoMime =
                                ext == 'png' ? 'image/png' : 'image/jpeg';
                          });
                        } catch (e) {
                          if (mounted) showApiError(context, e);
                        }
                      },
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(
                        photoNom ?? 'Ajouter une photo',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Appareil photo ou galerie',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
        ),
        dialogTextField(controller: codeController, label: 'Code d’inventaire'),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createBienPatrimoine(
            nom: nomController.text.trim(),
            categorie: categorie,
            valeurFcfa: int.tryParse(valeurController.text.trim()),
            assurance: _opt(assuranceController),
            photoUrl:
                photoBytes == null
                    ? null
                    : 'data:${photoMime ?? 'image/jpeg'};base64,${base64Encode(photoBytes!)}',
            codeInventaire: _opt(codeController),
          );
          if (mounted) showSuccess(context, 'Bien créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createMaintenance(
    List<BienPatrimoine> biens,
    List<Depense> depenses,
  ) async {
    String? bienId = biens.isEmpty ? null : biens.first.id;
    String? depenseId;
    String type = 'entretien';
    final dateController = TextEditingController();
    final coutController = TextEditingController();
    final prestataireController = TextEditingController();
    // Maquette, écran 8 : quand aucun bien n'existe, le champ Bien
    // affiche « Aucun bien — ajoutez d'abord un bien ».
    final champBien =
        biens.isEmpty
            ? const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Aucun bien — ajoutez d’abord un bien',
                style: TextStyle(fontSize: 12.5),
              ),
            )
            : dialogDropdown<String?>(
              value: bienId,
              label: 'Bien *',
              options: {for (final b in biens) b.id: b.nom},
              onChanged: (v) => bienId = v,
            );
    await showCreateDialog(
      context: context,
      title: 'Enregistrer une maintenance',
      saveLabel: 'Créer',
      fields: [
        champBien,
        dialogDateField(
          context: context,
          controller: dateController,
          label: 'Date de la maintenance',
        ),
        dialogDropdown<String>(
          value: type,
          label: 'Type *',
          options: _typesMaintenance,
          onChanged: (v) => type = v ?? 'entretien',
        ),
        dialogTextField(
          controller: coutController,
          label: 'Coût (FCFA)',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: prestataireController,
          label: 'Prestataire (facultatif)',
        ),
        dialogDropdown<String?>(
          value: depenseId,
          label: 'Dépense liée',
          options: {
            null: 'Aucune',
            for (final d in depenses)
              d.id: '${d.reference ?? d.motif} · ${formatFcfa(d.montantFcfa)}',
          },
          onChanged: (v) => depenseId = v,
        ),
      ],
      isValid: () => bienId != null,
      onSave: () async {
        try {
          await context.read<AppState>().api.createMaintenancePatrimoine(
            bienId: bienId!,
            // L'API n'a pas de champ type ni prestataire : le
            // type part comme description, le prestataire comme
            // « réalisé par ».
            description: _typesMaintenance[type] ?? 'Entretien',
            dateMaintenance: _opt(dateController),
            coutFcfa: int.tryParse(coutController.text.trim()),
            realisePar: _opt(prestataireController),
            depenseId: depenseId,
          );
          if (mounted) showSuccess(context, 'Maintenance enregistrée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _supprimerBien(BienPatrimoine bien) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement le bien « ${bien.nom} » ? Ses maintenances seront aussi supprimées.',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<AppState>().api.deleteBienPatrimoine(bien.id);
      if (mounted) showSuccess(context, 'Bien supprimé.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  bool _correspond(String texte) =>
      _requete.isEmpty ||
      normaliserSansAccentsMaquette(
        texte,
      ).contains(normaliserSansAccentsMaquette(_requete));

  void _detailBien(BienPatrimoine b) {
    final state = context.read<AppState>();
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
                    b.nom,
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
                      LigneMaquette(
                        icone: 'tag',
                        titre: 'Catégorie',
                        sousTitre: b.categorieLabel,
                      ),
                      if (b.valeurFcfa != null)
                        LigneMaquette(
                          icone: 'coins',
                          titre: 'Valeur',
                          sousTitre: formatMontant(b.valeurFcfa!, state.devise),
                        ),
                      if ((b.codeInventaire ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'qr-code',
                          titre: 'Code d’inventaire',
                          sousTitre: b.codeInventaire,
                        ),
                      if ((b.assurance ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'shield',
                          titre: 'Assurance',
                          sousTitre: b.assurance,
                        ),
                      const LigneMaquette(
                        icone: 'user-check',
                        titre: 'Qui gère',
                        sousTitre: 'Admin d’église',
                        separateur: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _biensTab(List<BienPatrimoine> tous) {
    final state = context.watch<AppState>();
    final categories = <String>[];
    final assurances = <String>[];
    for (final b in tous) {
      if (!categories.contains(b.categorie)) categories.add(b.categorie);
      final a = (b.assurance ?? '').trim();
      if (a.isNotEmpty && !assurances.contains(a)) assurances.add(a);
    }
    final items =
        tous.where((b) {
          if (_categorie != null && b.categorie != _categorie) return false;
          if (_assurance != null && (b.assurance ?? '') != _assurance) {
            return false;
          }
          return _correspond(
            '${b.nom} ${b.categorieLabel} ${b.codeInventaire ?? ''} ${b.assurance ?? ''}',
          );
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RechercheMaquette(
          controller: _recherche,
          hint: 'Rechercher',
          libelleAccessible: 'Rechercher un bien',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const SizedBox(height: 8),
        PaireFiltresDeroulantsMaquette<String?, String?>(
          premier: DescripteurFiltreMaquette<String?>(
            libelle: 'Catégorie',
            hintRecherche: 'Rechercher une catégorie',
            valeur: _categorie,
            valeurParDefaut: null,
            options: [
              const OptionFiltreMaquette<String?>(
                valeur: null,
                libelle: 'Toutes',
              ),
              for (final c in categories)
                OptionFiltreMaquette<String?>(
                  valeur: c,
                  libelle: BienPatrimoine.labelForCategorie(c),
                ),
            ],
            onChanged: (v) => setState(() => _categorie = v),
          ),
          second: DescripteurFiltreMaquette<String?>(
            libelle: 'Assurance',
            hintRecherche: 'Rechercher une assurance',
            valeur: _assurance,
            valeurParDefaut: null,
            options: [
              const OptionFiltreMaquette<String?>(
                valeur: null,
                libelle: 'Toutes',
              ),
              for (final a in assurances)
                OptionFiltreMaquette<String?>(valeur: a, libelle: a),
            ],
            onChanged: (v) => setState(() => _assurance = v),
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const EtatVideMaquette(message: 'Aucun bien.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < items.length; i++)
                LigneMaquette(
                  icone: 'building-2',
                  titre: items[i].nom,
                  sousTitre: [
                    items[i].categorieLabel,
                    if ((items[i].codeInventaire ?? '').isNotEmpty)
                      items[i].codeInventaire!,
                  ].join(' · '),
                  valeur:
                      items[i].valeurFcfa == null
                          ? null
                          : formatMontant(items[i].valeurFcfa!, state.devise),
                  separateur: i < items.length - 1,
                  onTap: () => _detailBien(items[i]),
                  fin: _TroisPointsC(
                    actions: const [
                      ('detail', 'Détail'),
                      ('supprimer', 'Supprimer'),
                    ],
                    onChoix: (choix) {
                      if (choix == 'supprimer') _supprimerBien(items[i]);
                      if (choix == 'detail') _detailBien(items[i]);
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }

  void _detailMaintenance(MaintenancePatrimoine m, String nomBien) {
    final state = context.read<AppState>();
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
                    nomBien,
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
                      LigneMaquette(
                        icone: 'settings',
                        titre: 'Type',
                        sousTitre: m.description,
                      ),
                      if (m.dateMaintenance != null)
                        LigneMaquette(
                          icone: 'calendar-days',
                          titre: 'Date',
                          sousTitre: afficherDate(m.dateMaintenance),
                        ),
                      if (m.coutFcfa != null)
                        LigneMaquette(
                          icone: 'coins',
                          titre: 'Coût',
                          sousTitre: formatMontant(m.coutFcfa!, state.devise),
                        ),
                      LigneMaquette(
                        icone: 'user-check',
                        titre: 'Qui gère',
                        sousTitre:
                            (m.realisePar ?? '').isNotEmpty
                                ? m.realisePar!
                                : 'Admin d’église',
                        separateur: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _maintenanceTab(
    List<MaintenancePatrimoine> toutes,
    Map<String, String> biensNoms,
  ) {
    final state = context.watch<AppState>();
    final types = <String>[];
    for (final m in toutes) {
      if (!types.contains(m.description)) types.add(m.description);
    }
    final maintenant = DateTime.now();
    final items =
        toutes.where((m) {
          if (_typeMaintenance != null && m.description != _typeMaintenance) {
            return false;
          }
          if (_periode != null) {
            final date = DateTime.tryParse(m.dateMaintenance ?? '');
            if (date == null) return false;
            if (_periode == 'mois' &&
                (date.month != maintenant.month ||
                    date.year != maintenant.year)) {
              return false;
            }
            if (_periode == 'annee' && date.year != maintenant.year) {
              return false;
            }
          }
          return _correspond(
            '${biensNoms[m.bienId] ?? ''} ${m.description} ${m.realisePar ?? ''}',
          );
        }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RechercheMaquette(
          controller: _recherche,
          hint: 'Rechercher',
          libelleAccessible: 'Rechercher une maintenance',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const SizedBox(height: 8),
        PaireFiltresDeroulantsMaquette<String?, String?>(
          premier: DescripteurFiltreMaquette<String?>(
            libelle: 'Type',
            hintRecherche: 'Rechercher un type',
            valeur: _typeMaintenance,
            valeurParDefaut: null,
            options: [
              const OptionFiltreMaquette<String?>(
                valeur: null,
                libelle: 'Tous',
              ),
              for (final t in types)
                OptionFiltreMaquette<String?>(valeur: t, libelle: t),
            ],
            onChanged: (v) => setState(() => _typeMaintenance = v),
          ),
          second: DescripteurFiltreMaquette<String?>(
            libelle: 'Période',
            hintRecherche: 'Rechercher une période',
            valeur: _periode,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Toutes'),
              OptionFiltreMaquette<String?>(valeur: 'mois', libelle: 'Ce mois'),
              OptionFiltreMaquette<String?>(
                valeur: 'annee',
                libelle: 'Cette année',
              ),
            ],
            onChanged: (v) => setState(() => _periode = v),
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const EtatVideMaquette(message: 'Aucune maintenance.')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < items.length; i++)
                LigneMaquette(
                  icone: 'settings',
                  titre: biensNoms[items[i].bienId] ?? 'Bien',
                  sousTitre: [
                    if (items[i].dateMaintenance != null)
                      afficherDate(items[i].dateMaintenance),
                    items[i].description,
                  ].join(' · '),
                  valeur:
                      items[i].coutFcfa == null
                          ? null
                          : formatMontant(items[i].coutFcfa!, state.devise),
                  separateur: i < items.length - 1,
                  onTap:
                      () => _detailMaintenance(
                        items[i],
                        biensNoms[items[i].bienId] ?? 'Bien',
                      ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _partager() async {
    try {
      final biens = await _biensFuture;
      final maintenances = await _maintenanceFuture;
      final lignes = <String>[
        'Patrimoine',
        '',
        'Biens, ${biens.length}',
        for (final b in biens)
          '${b.nom}, ${b.categorieLabel}'
              '${b.codeInventaire == null ? '' : ', ${b.codeInventaire}'}',
        '',
        'Maintenance, ${maintenances.length}',
        for (final m in maintenances)
          '${m.description}'
              '${m.dateMaintenance == null ? '' : ', ${afficherDate(m.dateMaintenance)}'}',
      ];
      await SharePlus.instance.share(
        ShareParams(text: lignes.join('\n'), subject: 'Patrimoine'),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ajouter() async {
    try {
      if (_tab == 0) {
        await _createBien();
      } else {
        final biens = await _biensFuture;
        final depenses = await _depensesFuture;
        if (mounted) await _createMaintenance(biens, depenses);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          automaticallyImplyLeading: false,
          leadingWidth: 76,
          leading: const RetourMotMaquette(),
          title: Text(
            'Patrimoine',
            style: MaquetteTokens.texte(taille: 18, poids: FontWeight.w700),
          ),
          actions: [
            BoutonCreationPlus(
              tooltip:
                  _tab == 0 ? 'Ajouter un bien' : 'Enregistrer une maintenance',
              onPressed: _ajouter,
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _TroisPointsC(
                actions: const [('partager', 'Partager')],
                onChoix: (choix) {
                  if (choix == 'partager') _partager();
                },
              ),
            ),
          ],
        ),
        body: FutureBuilder<List<BienPatrimoine>>(
          future: _biensFuture,
          builder: (context, biensSnap) {
            if (biensSnap.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (biensSnap.hasError) {
              return AppError(
                message: biensSnap.error.toString(),
                onRetry: _refresh,
              );
            }
            return FutureBuilder<List<MaintenancePatrimoine>>(
              future: _maintenanceFuture,
              builder: (context, maintSnap) {
                if (maintSnap.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                if (maintSnap.hasError) {
                  return AppError(
                    message: maintSnap.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final biens = biensSnap.data!;
                final maintenances = maintSnap.data!;
                final valeur = biens.fold<int>(
                  0,
                  (somme, b) => somme + (b.valeurFcfa ?? 0),
                );
                final noms = {for (final b in biens) b.id: b.nom};
                return RefreshIndicator(
                  color: PaletteEsc.bleu,
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      _ChiffresC([
                        ('${biens.length}', 'Biens'),
                        (formatMontant(valeur, state.devise), 'Valeur'),
                        ('${maintenances.length}', 'Maintenance'),
                      ]),
                      const SizedBox(height: 12),
                      const _QuiGereC('Admin d’église'),
                      ListeMaquette(
                        enfants: [
                          LigneMaquette(
                            icone: 'hard-drive',
                            titre: 'Équipement',
                            onTap:
                                () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) =>
                                            const InventaireEquipementScreen(),
                                  ),
                                ),
                          ),
                          LigneMaquette(
                            icone: 'building-2',
                            titre: 'Salles et réservations',
                            separateur: false,
                            onTap:
                                () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const BiensScreen(),
                                  ),
                                ),
                          ),
                        ],
                      ),
                      SegmentsMaquette(
                        libelles: const ['Biens', 'Maintenance'],
                        index: _tab,
                        onChanged:
                            (i) => setState(() {
                              _tab = i;
                              _requete = '';
                              _recherche.clear();
                            }),
                      ),
                      const SizedBox(height: 12),
                      if (_tab == 0)
                        _biensTab(biens)
                      else
                        _maintenanceTab(maintenances, noms),
                    ],
                  ),
                );
              },
            );
          },
        ),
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
