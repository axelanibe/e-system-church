import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../models/activites.dart';
import '../models/corrections.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/carte_programme.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/dialog_helpers.dart';

/// Photo d'un programme : choisie (octets, pas encore envoyée) ou déjà
/// sur le serveur (URL `/activites-photos/…`).
class PhotoProgramme {
  const PhotoProgramme({this.bytes, this.url, required this.nom});

  /// Octets lus du sélecteur (jamais un chemin de fichier, web compris).
  final Uint8List? bytes;

  /// URL serveur, pour une photo déjà publiée.
  final String? url;

  /// Nom du fichier.
  final String nom;
}

/// Section « Photo » de la modale Publier un programme (compositeur CP,
/// `page_connexion.dart` `_Compositeur`) : 4 au plus, aperçu « Photo
/// i sur n » quand plus d'une (le nom du fichier quand une seule),
/// retrait par photo. Le choix du fichier est injecté ([onChoisir])
/// pour rester testable sans sélecteur système.
class SectionPhotosProgramme extends StatefulWidget {
  const SectionPhotosProgramme({
    super.key,
    required this.photosInitiales,
    required this.onChoisir,
    required this.onChanged,
  });

  final List<PhotoProgramme> photosInitiales;
  final Future<PhotoProgramme?> Function() onChoisir;
  final ValueChanged<List<PhotoProgramme>> onChanged;

  @override
  State<SectionPhotosProgramme> createState() => _SectionPhotosProgrammeState();
}

class _SectionPhotosProgrammeState extends State<SectionPhotosProgramme> {
  late List<PhotoProgramme> _photos = [...widget.photosInitiales];

  Future<void> _ajouter() async {
    if (_photos.length >= 4) return;
    final photo = await widget.onChoisir();
    if (photo == null || !mounted) return;
    setState(() => _photos = [..._photos, photo]);
    widget.onChanged(_photos);
  }

  void _retirer(int index) {
    setState(() => _photos = [..._photos]..removeAt(index));
    widget.onChanged(_photos);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Photo',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (_photos.length < 4)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _ajouter,
                icon: const IconeAdmin(nom: 'image', taille: 18),
                label: const Text('Ajouter une photo · 4 au plus'),
              ),
            ),
          for (var i = 0; i < _photos.length; i++) ...[
            const SizedBox(height: 8),
            _ApercuPhotoProgramme(
              photo: _photos[i],
              libelle:
                  _photos.length == 1
                      ? _photos[i].nom
                      : 'Photo ${i + 1} sur ${_photos.length}',
              onRetirer: () => _retirer(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApercuPhotoProgramme extends StatelessWidget {
  const _ApercuPhotoProgramme({
    required this.photo,
    required this.libelle,
    required this.onRetirer,
  });

  final PhotoProgramme photo;
  final String libelle;
  final VoidCallback onRetirer;

  @override
  Widget build(BuildContext context) {
    final bytes = photo.bytes;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 32,
              height: 32,
              child:
                  bytes != null
                      ? Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, __, ___) =>
                                const IconeAdmin(nom: 'image', taille: 18),
                      )
                      : photo.url != null
                      ? Image.network(
                        photo.url!,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, __, ___) =>
                                const IconeAdmin(nom: 'image', taille: 18),
                      )
                      : const IconeAdmin(nom: 'image', taille: 18),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: onRetirer,
            icon: const IconeAdmin(nom: 'fermer', taille: 18),
            tooltip: 'Retirer',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}

/// Choix d'une photo de programme : sélecteur de fichier, image, 2 Mo
/// max, octets lus (comme le logo d'église), jamais un chemin.
Future<PhotoProgramme?> choisirPhotoProgramme(BuildContext context) async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = result?.files.single;
    if (file == null) return null;
    if (file.size > 2 * 1024 * 1024) {
      if (context.mounted) {
        showApiError(context, 'La photo doit peser 2 Mo au maximum.');
      }
      return null;
    }
    final bytes = file.bytes;
    if (bytes == null) {
      if (context.mounted) {
        showApiError(context, 'Impossible de lire ce fichier.');
      }
      return null;
    }
    return PhotoProgramme(bytes: bytes, nom: file.name);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return null;
  }
}

/// Ouvre le dialogue « Publier un programme » (ou la modification d'une
/// activité existante quand [activite] est fournie) : titre, description,
/// date et heure, lieu, photo (4 au plus), responsable (nom libre),
/// statut brouillon ou publié. La date et l'heure sont combinées comme
/// pour le culte (« AAAA-MM-JJ HH:mm »). Les photos choisies sont
/// téléversées après la création (ou la mise à jour), les photos
/// retirées sont supprimées du serveur.
Future<void> ouvrirActivite(
  BuildContext context, {
  Activite? activite,
  VoidCallback? onEnregistre,
}) async {
  final api = context.read<AppState>().api;
  final titreController = TextEditingController(text: activite?.titre ?? '');
  final descriptionController = TextEditingController(
    text: activite?.description ?? '',
  );
  final dateController = TextEditingController(
    text:
        activite?.date != null
            ? '${activite!.date!.year}-${activite.date!.month.toString().padLeft(2, '0')}-${activite.date!.day.toString().padLeft(2, '0')}'
            : '',
  );
  final heureController = TextEditingController(
    text:
        activite?.date != null
            ? '${activite!.date!.hour.toString().padLeft(2, '0')}:${activite.date!.minute.toString().padLeft(2, '0')}'
            : '',
  );
  final lieuController = TextEditingController(text: activite?.lieu ?? '');
  final responsableController = TextEditingController(
    text: activite?.responsable ?? '',
  );
  String statut = activite?.statut ?? 'brouillon';
  String visibilite = activite?.visibilite ?? 'membres';
  String? opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  // Membres de la base, pour « choisir ou créer » le responsable
  // (Tranche Formulaires P0). Sans eux, le nom reste un texte libre.
  List<Member> membres = [];
  try {
    membres = (await api.getMembers(limit: 100)).membres;
  } catch (_) {
    // La liste est facultative : le nom libre suffit.
  }
  if (!context.mounted) return;
  String? responsableNom = opt(responsableController);
  // Photos : celles du serveur au départ, la section tient la liste
  // courante à jour.
  var photosChoisies =
      (activite?.photos ?? const <String>[])
          .map((u) => PhotoProgramme(url: u, nom: u.split('/').last))
          .toList();

  await showCreateDialog(
    context: context,
    title: activite == null ? 'Publier un programme' : 'Modifier l’activité',
    saveLabel: activite == null ? 'Publier le programme' : 'Enregistrer',
    fields: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: titreController,
        label: 'Titre *',
        aide: 'Ex. Veillée de prière',
      ),
      dialogTextField(
        controller: descriptionController,
        label: 'Description',
        aide: 'Ce que les membres doivent savoir.',
        maxLines: 3,
      ),
      dialogDateField(
        context: context,
        controller: dateController,
        label: 'Date *',
      ),
      dialogTimeField(controller: heureController, label: 'Heure *'),
      dialogTextField(
        controller: lieuController,
        label: 'Lieu',
        aide:
            context.read<AppState>().church?.organisation.nomLieu == 'Temple'
                ? 'Ex. Temple principal'
                : 'Ex. Siège principal',
      ),
      SectionPhotosProgramme(
        photosInitiales: photosChoisies,
        onChoisir: () => choisirPhotoProgramme(context),
        onChanged: (photos) => photosChoisies = photos,
      ),
      ChampResponsableNomLibre(
        membres: membres,
        valeurInitiale: opt(responsableController),
        onChanged: (v) => responsableNom = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => membres.add(m),
        label: 'Responsable',
        aide:
            'Choisissez un membre de la base, créez-le s’il n’y est '
            'pas, ou tapez un nom.',
      ),
      dialogDropdown<String>(
        value: statut,
        label: 'Statut',
        options: const {'brouillon': 'Brouillon', 'publié': 'Publié'},
        onChanged: (v) => statut = v ?? 'brouillon',
      ),
      dialogDropdown<String>(
        value: visibilite,
        label: 'Visibilité',
        options: const {'membres': 'Membres', 'public': 'Public'},
        onChanged: (v) => visibilite = v ?? 'membres',
      ),
    ],
    isValid:
        () =>
            titreController.text.trim().length >= 2 &&
            dateController.text.trim().isNotEmpty &&
            heureController.text.trim().isNotEmpty,
    messageInvalide:
        'Entrez un titre (2 lettres au minimum), une date et une heure.',
    onSave: () async {
      try {
        final dateHeure =
            '${dateController.text.trim()} ${heureController.text.trim()}';
        final nouvelles = photosChoisies.where((p) => p.bytes != null).toList();
        Future<void> envoyerPhotos(String activiteId) async {
          for (final photo in nouvelles) {
            await api.uploadPhotoActivite(
              activiteId: activiteId,
              base64: base64Encode(photo.bytes!),
              filename: photo.nom,
            );
          }
        }

        if (activite == null) {
          final creee = await api.createActivite(
            titre: titreController.text.trim(),
            description: opt(descriptionController),
            dateHeure: dateHeure,
            lieu: opt(lieuController),
            responsable: responsableNom,
            statut: statut,
            visibilite: visibilite,
          );
          await envoyerPhotos(creee.id);
          if (context.mounted) {
            showSuccess(context, 'Activité créée.');
          }
        } else {
          final gardees =
              photosChoisies
                  .where((p) => p.url != null)
                  .map((p) => p.url!)
                  .toList();
          final retirees =
              (activite.photos).where((u) => !gardees.contains(u)).toList();
          await api.updateActivite(
            activite.id,
            titre: titreController.text.trim(),
            description: opt(descriptionController),
            dateHeure: dateHeure,
            lieu: opt(lieuController),
            responsable: responsableNom,
            statut: statut,
            visibilite: visibilite,
          );
          await envoyerPhotos(activite.id);
          for (final url in retirees) {
            await api.supprimerPhotoActivite(
              activiteId: activite.id,
              fichier: url.split('/').last,
            );
          }
          if (context.mounted) {
            showSuccess(context, 'Activité mise à jour.');
          }
        }
        onEnregistre?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

/// Écran « Activités à venir » (maquette Charismatic OS) : programmes
/// publiés par l'église, chaque programme est une carte violet profond
/// avec le décompte animé sur le prochain ; créer, modifier, publier
/// et dépublier, supprimer. Les brouillons ne sont visibles que côté
/// admin, jamais côté fidèle.
class ActivitesScreen extends StatefulWidget {
  const ActivitesScreen({super.key});

  @override
  State<ActivitesScreen> createState() => _ActivitesScreenState();
}

class _ActivitesScreenState extends State<ActivitesScreen> {
  late Future<List<Activite>> _future;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getActivites();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBarMaquette(
          // Retour en mot quand l'écran a été poussé, rien à la racine.
          automaticallyImplyLeading: false,
          leadingWidth: 84,
          leading:
              ModalRoute.of(context)?.canPop == true
                  ? const RetourMotMaquette()
                  : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Activités à venir'),
              Text(
                context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libelleProgrammesPublies ??
                'Programmes publiés par l’église',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          // Création par l'icône + (maquette, barre de retour) : bouton
          // violet 36 px, plus Lucide blanche, même modale.
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  onPressed:
                      () => ouvrirActivite(context, onEnregistre: _refresh),
                  tooltip: 'Nouveau programme',
                  style: IconButton.styleFrom(
                    backgroundColor: PaletteAdmin.violet,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const IconeLucide(
                    nom: 'plus',
                    taille: 20,
                    couleur: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: FutureBuilder<List<Activite>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return AppError(
                message: messageErreurSimple(snapshot.error!),
                onRetry: _refresh,
              );
            }
            final activites = [...(snapshot.data ?? [])]..sort((a, b) {
              final da = a.date;
              final db = b.date;
              if (da == null && db == null) return 0;
              if (da == null) return 1;
              if (db == null) return -1;
              return da.compareTo(db);
            });
            if (activites.isEmpty) {
              return const EmptyState(
                icone: IconeLucide(nom: 'calendar-days'),
                message: 'Aucune activité.',
                description: 'Créez une sortie, une réunion ou une formation.',
              );
            }
            // Le prochain programme est le premier dont la date n'est
            // pas passée : c'est lui qui porte le décompte animé.
            final maintenant = DateTime.now();
            Activite? prochaine;
            for (final a in activites) {
              final d = a.date;
              if (d == null || d.isBefore(maintenant)) continue;
              prochaine = a;
              break;
            }
            final api = context.read<AppState>().api;
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: activites.length,
                itemBuilder: (context, index) {
                  final activite = activites[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap:
                                () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) => ActiviteDetailScreen(
                                          activite: activite,
                                          onChange: _refresh,
                                        ),
                                  ),
                                ),
                            child: CarteProgramme(
                              activite: activite,
                              avecCompteARebours: identical(
                                activite,
                                prochaine,
                              ),
                              urlPhoto:
                                  activite.photos.isNotEmpty
                                      ? api.urlPhotoActivite(
                                        activite.photos.first,
                                      )
                                      : null,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      activite.publiee
                                          ? PaletteAdmin.or
                                          : PaletteAdmin.bordure,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  activite.publiee ? 'Publié' : 'Brouillon',
                                  style: TextStyle(
                                    color:
                                        activite.publiee
                                            ? PaletteAdmin.violet
                                            : Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Activité ouverte depuis la cloche ou le push. Charge le détail
/// réel de mon église, publiée seulement. Retirée ou dépubliée,
/// erreur honnête, aucun détail inventé.
class ActiviteNotificationScreen extends StatefulWidget {
  final String activiteId;
  const ActiviteNotificationScreen({super.key, required this.activiteId});

  @override
  State<ActiviteNotificationScreen> createState() =>
      _ActiviteNotificationScreenState();
}

class _ActiviteNotificationScreenState
    extends State<ActiviteNotificationScreen> {
  late Future<Activite> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMonActivite(widget.activiteId);
  }

  void _reessayer() {
    setState(() {
      _future = context.read<AppState>().api.getMonActivite(widget.activiteId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Activite>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: AppLoading());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Scaffold(
            appBar: const AppBarMaquette(title: Text('Activité')),
            body: AppError(
              message: 'Activité introuvable ou non publiée.',
              onRetry: _reessayer,
            ),
          );
        }
        return ActiviteDetailScreen(activite: snapshot.data!);
      },
    );
  }
}

/// Détail activité, lecture seule. Modifier et supprimer vivent
/// ici, trois points, admin seulement. Accueil et liste ouvrent
/// seulement ce détail, aucun bouton direct.
class ActiviteDetailScreen extends StatelessWidget {
  final Activite activite;
  final VoidCallback? onChange;
  const ActiviteDetailScreen({
    super.key,
    required this.activite,
    this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final admin =
        state.role == 'admin_eglise' || state.role == 'responsable_culte';
    final api = state.api;
    return Scaffold(
      appBar: AppBarMaquette(
        title: const Text('Activité'),
        actions: [
          if (admin)
            PopupMenuButton<String>(
              key: const Key('activite-trois-points'),
              tooltip: 'Plus',
              icon: const Icon(Icons.more_vert, size: 22),
              onSelected: (choix) async {
                if (choix == 'modifier') {
                  await ouvrirActivite(
                    context,
                    activite: activite,
                    onEnregistre: () {
                      onChange?.call();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  );
                } else if (choix == choixCorrigerErreur) {
                  final fait = await ouvrirCorrectionErreur(
                    context,
                    entite: EntiteCorrection.activite,
                    id: activite.id,
                    titre: 'Corriger l’activité',
                    champs: [
                      ChampCorrection(
                        cle: 'titre',
                        label: 'Titre',
                        valeur: activite.titre,
                      ),
                      ChampCorrection(
                        cle: 'description',
                        label: 'Description',
                        valeur: activite.description ?? '',
                      ),
                      ChampCorrection(
                        cle: 'lieu',
                        label: 'Lieu',
                        valeur: activite.lieu ?? '',
                      ),
                      ChampCorrection(
                        cle: 'responsable',
                        label: 'Responsable',
                        valeur: activite.responsable ?? '',
                      ),
                    ],
                  );
                  if (fait && context.mounted) {
                    onChange?.call();
                    Navigator.of(context).pop();
                  }
                } else if (choix == choixHistoriqueCorrection) {
                  await ouvrirHistoriqueCorrection(
                    context,
                    entite: EntiteCorrection.activite,
                    id: activite.id,
                    titre: 'Historique de l’activité',
                  );
                } else if (choix == choixSupprimerErreur) {
                  final fait = await ouvrirSuppressionCorrection(
                    context,
                    entite: EntiteCorrection.activite,
                    id: activite.id,
                    titre: 'Supprimer l’activité',
                    message:
                        'Supprimer définitivement l’activité '
                        '« ${activite.titre} » ?',
                  );
                  if (fait && context.mounted) {
                    onChange?.call();
                    Navigator.of(context).pop();
                  }
                } else if (choix == 'confirmations') {
                  final rsvp = await api.getRsvpActivite(activite.id);
                  if (!context.mounted) return;
                  await showDialog<void>(
                    context: context,
                    builder:
                        (ctx) => AlertDialog(
                          title: Text('Confirmations — ${activite.titre}'),
                          content:
                              rsvp.confirmes.isEmpty
                                  ? const Text(
                                    'Aucune confirmation pour le moment.',
                                  )
                                  : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${rsvp.confirmes.length} membres confirmés :',
                                      ),
                                      for (final c in rsvp.confirmes) ...[
                                        Text(c.membreNom),
                                        if (c.membreMatricule != null)
                                          Text(c.membreMatricule!),
                                      ],
                                    ],
                                  ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Fermer'),
                            ),
                          ],
                        ),
                  );
                } else if (choix == 'statut') {
                  try {
                    await api.updateActivite(
                      activite.id,
                      statut: activite.publiee ? 'brouillon' : 'publié',
                    );
                    onChange?.call();
                    if (context.mounted) Navigator.of(context).pop();
                  } catch (e) {
                    if (context.mounted) showApiError(context, e);
                  }
                }
              },
              itemBuilder:
                  (_) => [
                    const PopupMenuItem(
                      value: 'modifier',
                      height: 44,
                      child: Text('Modifier'),
                    ),
                    if (state.isAdmin) ...itemsCorrectionMenu(admin: true),
                    const PopupMenuItem(
                      value: 'confirmations',
                      height: 44,
                      child: Text('Confirmations'),
                    ),
                    PopupMenuItem(
                      value: 'statut',
                      height: 44,
                      child: Text(activite.publiee ? 'Dépublier' : 'Publier'),
                    ),
                  ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          CarteProgramme(
            activite: activite,
            urlPhoto:
                activite.photos.isNotEmpty
                    ? api.urlPhotoActivite(activite.photos.first)
                    : null,
          ),
          const SizedBox(height: 16),
          Text(
            [
              formatDateTimeSansDecalage(activite.date),
              if (activite.lieu != null) activite.lieu!,
              if (activite.responsable != null) 'Avec ${activite.responsable}',
            ].join(' · '),
            style: const TextStyle(
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}
