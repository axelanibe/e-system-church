import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/carte_programme.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../models/rsvp.dart';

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
  State<SectionPhotosProgramme> createState() =>
      _SectionPhotosProgrammeState();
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
              libelle: _photos.length == 1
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
              child: bytes != null
                  ? Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const IconeAdmin(
                        nom: 'image',
                        taille: 18,
                      ),
                    )
                  : photo.url != null
                      ? Image.network(
                          photo.url!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const IconeAdmin(
                            nom: 'image',
                            taille: 18,
                          ),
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
  final descriptionController =
      TextEditingController(text: activite?.description ?? '');
  final dateController = TextEditingController(
    text: activite?.date != null
        ? '${activite!.date!.year}-${activite.date!.month.toString().padLeft(2, '0')}-${activite.date!.day.toString().padLeft(2, '0')}'
        : '',
  );
  final heureController = TextEditingController(
    text: activite?.date != null
        ? '${activite!.date!.hour.toString().padLeft(2, '0')}:${activite.date!.minute.toString().padLeft(2, '0')}'
        : '',
  );
  final lieuController = TextEditingController(text: activite?.lieu ?? '');
  final responsableController =
      TextEditingController(text: activite?.responsable ?? '');
  String statut = activite?.statut ?? 'brouillon';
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
  var photosChoisies = (activite?.photos ?? const <String>[])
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
        aide: 'Ex. Temple principal',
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
        aide: 'Choisissez un membre de la base, créez-le s’il n’y est '
            'pas, ou tapez un nom.',
      ),
      dialogDropdown<String>(
        value: statut,
        label: 'Statut',
        options: const {'brouillon': 'Brouillon', 'publié': 'Publié'},
        onChanged: (v) => statut = v ?? 'brouillon',
      ),
    ],
    isValid: () =>
        titreController.text.trim().length >= 2 &&
        dateController.text.trim().isNotEmpty &&
        heureController.text.trim().isNotEmpty,
    messageInvalide:
        'Entrez un titre (2 lettres au minimum), une date et une heure.',
    onSave: () async {
      try {
        final dateHeure =
            '${dateController.text.trim()} ${heureController.text.trim()}';
        final nouvelles =
            photosChoisies.where((p) => p.bytes != null).toList();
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
          );
          await envoyerPhotos(creee.id);
          if (context.mounted) {
            showSuccess(context, 'Activité créée.');
          }
        } else {
          final gardees = photosChoisies
              .where((p) => p.url != null)
              .map((p) => p.url!)
              .toList();
          final retirees = (activite.photos)
              .where((u) => !gardees.contains(u))
              .toList();
          await api.updateActivite(
            activite.id,
            titre: titreController.text.trim(),
            description: opt(descriptionController),
            dateHeure: dateHeure,
            lieu: opt(lieuController),
            responsable: responsableNom,
            statut: statut,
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

  Future<void> _basculerStatut(Activite activite) async {
    final publier = !activite.publiee;
    try {
      await context.read<AppState>().api.updateActivite(
            activite.id,
            statut: publier ? 'publié' : 'brouillon',
          );
      if (mounted) {
        showSuccess(
          context,
          publier ? 'Activité publiée.' : 'Activité repassée en brouillon.',
        );
      }
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimer(Activite activite) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement l’activité « ${activite.titre} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteActivite(activite.id);
      if (mounted) showSuccess(context, 'Activité supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Confirmations « Je serai présent » (lot 3b) : qui a confirmé
  /// pour cette activité, avec le compteur, dans un dialogue.
  Future<void> _voirConfirmations(Activite activite) async {
    final future =
        context.read<AppState>().api.getRsvpActivite(activite.id);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Confirmations — ${activite.titre}'),
        content: FutureBuilder<RsvpListe>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return Text('Erreur : ${snapshot.error}');
            }
            final rsvp = snapshot.data!;
            if (rsvp.confirmes.isEmpty) {
              return const Text('Aucune confirmation pour le moment.');
            }
            return SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${rsvp.total} membre${rsvp.total > 1 ? 's' : ''}'
                      ' confirmé${rsvp.total > 1 ? 's' : ''} :',
                    ),
                    const SizedBox(height: 8),
                    for (final c in rsvp.confirmes)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(c.membreNom),
                        subtitle: Text(
                          [
                            if (c.membreMatricule != null)
                              c.membreMatricule!,
                            if (c.createdAt != null)
                              afficherDateTime(c.createdAt),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(
          // Retour Lucide (maquette, barre de retour) quand l'écran a
          // été poussé ; rien à la racine.
          leading: ModalRoute.of(context)?.canPop == true
              ? IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Retour',
                  icon: const IconeLucide(nom: 'arrow-left', taille: 22),
                )
              : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Activités à venir'),
              Text(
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
                  onPressed: () =>
                      ouvrirActivite(context, onEnregistre: _refresh),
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
                message: snapshot.error.toString(),
                onRetry: _refresh,
              );
            }
            final activites = [...(snapshot.data ?? [])]
              ..sort((a, b) {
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
                description:
                    'Créez une sortie, une réunion ou une formation.',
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
                        CarteProgramme(
                          activite: activite,
                          avecCompteARebours:
                              identical(activite, prochaine),
                          urlPhoto: activite.photos.isNotEmpty
                              ? api.urlPhotoActivite(
                                  activite.photos.first,
                                )
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: activite.publiee
                                      ? PaletteAdmin.or
                                      : PaletteAdmin.bordure,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  activite.publiee ? 'Publié' : 'Brouillon',
                                  style: TextStyle(
                                    color: activite.publiee
                                        ? PaletteAdmin.violet
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: Icon(
                                  activite.publiee
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                tooltip: activite.publiee
                                    ? 'Dépublier'
                                    : 'Publier',
                                onPressed: () => _basculerStatut(activite),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Modifier',
                                onPressed: () => ouvrirActivite(
                                  context,
                                  activite: activite,
                                  onEnregistre: _refresh,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Supprimer',
                                onPressed: () => _supprimer(activite),
                              ),
                            ],
                          ),
                        ),
                        // Confirmations « Je serai présent » (lot 3b) :
                        // sous la tuile, pas dans la rangée d'actions —
                        // un 4e bouton y faisait déborder la carte sur
                        // écran étroit (1 244 px de haut, 2e ligne
                        // jamais construite).
                        Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: TextButton.icon(
                            onPressed: () => _voirConfirmations(activite),
                            icon: const IconeLucide(
                              nom: 'user-check',
                              taille: 18,
                            ),
                            label: const Text(
                              'Confirmations « Je serai présent »',
                              style: TextStyle(fontSize: 12.5),
                            ),                          ),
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
