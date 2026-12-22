import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/confiance.dart';
import '../services/journal_service.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Sauvegarde Drive maquette validée.
/// Admin église mère ou tutelle, compte église propre.
/// Membre, compte personnel, notes journal préférences seulement.
class SauvegardeScreen extends StatefulWidget {
  const SauvegardeScreen({super.key, this.modePersonnel});

  /// Tests captures seulement. Production, rôle session décide.
  final bool? modePersonnel;

  @override
  State<SauvegardeScreen> createState() => _SauvegardeScreenState();
}

class _SauvegardeScreenState extends State<SauvegardeScreen> {
  ParametresConfiance? _parametres;
  List<Sauvegarde> _sauvegardes = [];
  List<DriveFichier> _fichiers = [];
  DriveStatut? _drive;
  bool _chargement = true;
  bool _action = false;
  bool _autoTente = false;
  String? _erreur;
  String? _message;
  Future<void> Function()? _reessayer;

  bool get _personnel =>
      widget.modePersonnel ?? !context.read<AppState>().isAdmin;

  String get _sousTitre {
    if (_personnel) return 'Membre, données personnelles seulement';
    final parent = context.read<AppState>().church?.parentChurchId;
    return parent == null
        ? 'Église mère, compte propre'
        : 'Église tutelle, compte propre séparé';
  }

  String get _contenu => _personnel
      ? 'Notes, journal, préférences personnelles'
      : context.read<AppState>().church?.parentChurchId == null
          ? 'Membres, finances, cultes, documents'
          : 'Données tutelle seulement, mère invisible';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      if (_personnel) {
        final drive = await api.getStatutDrivePersonnel();
        var fichiers = <DriveFichier>[];
        if (drive.connecte) {
          try {
            fichiers = await api.getFichiersDrivePersonnel();
          } catch (e) {
            _erreur = messageErreurSimple(e);
          }
        }
        if (!mounted) return;
        setState(() {
          _drive = drive;
          _fichiers = fichiers;
          _chargement = false;
        });
        await _sauvegardeAutomatiquePersonnelle();
      } else {
        final parametres = await api.getParametresConfiance();
        final sauvegardes = await api.getSauvegardes();
        final drive = await api.getStatutDrive();
        var fichiers = <DriveFichier>[];
        if (drive.connecte) {
          try {
            fichiers = await api.getFichiersDrive();
          } catch (e) {
            _erreur = messageErreurSimple(e);
          }
        }
        if (!mounted) return;
        setState(() {
          _parametres = parametres;
          _sauvegardes = sauvegardes;
          _drive = drive;
          _fichiers = fichiers;
          _chargement = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurSimple(e);
        _chargement = false;
        _reessayer = _charger;
      });
    }
  }

  bool _automatiqueDue(DriveStatut drive) {
    if (!drive.connecte || drive.sauvegardeFrequence == 'jamais') return false;
    final maintenant = DateTime.now();
    final heure = int.tryParse(drive.sauvegardeHeure.split(':').first) ?? 6;
    if (maintenant.hour < heure) return false;
    final derniere = drive.derniereSynchroAt;
    if (derniere == null) return true;
    final age = maintenant.difference(derniere.toLocal());
    return drive.sauvegardeFrequence == 'quotidienne'
        ? age >= const Duration(hours: 23)
        : age >= const Duration(days: 6, hours: 20);
  }

  Future<void> _sauvegardeAutomatiquePersonnelle() async {
    final drive = _drive;
    if (_autoTente || drive == null || !_automatiqueDue(drive)) return;
    _autoTente = true;
    await _sauvegarderMaintenant(silencieux: true);
  }

  Future<Map<String, dynamic>> _contenuPersonnel() async {
    final etat = context.read<AppState>();
    final prefs = context.read<PreferencesLocales>();
    final userId = etat.user?.id ?? '';
    final notes = userId.isEmpty
        ? <NoteJournal>[]
        : await JournalService().lire(userId);
    return {
      'notes': notes.map((n) => n.toJson()).toList(),
      'preferences': {
        'langue': prefs.langue,
        'mode_economique': prefs.modeEconomique,
        'taille_texte': prefs.tailleTexte.name,
        'lecture_bible': prefs.derniereLecture == null
            ? null
            : {
                'code': prefs.derniereLecture!.code,
                'chapitre': prefs.derniereLecture!.chapitre,
                'version': prefs.derniereLecture!.version,
              },
        'favoris_bible': prefs.favorisBible
            .map(
              (f) => {
                'code': f.code,
                'chapitre': f.chapitre,
                'verset': f.verset,
                'version': f.version,
              },
            )
            .toList(),
      },
    };
  }

  Future<void> _executer(
    Future<void> Function() action, {
    String? succes,
    bool silencieux = false,
  }) async {
    if (_action) return;
    setState(() {
      _action = true;
      _erreur = null;
      if (!silencieux) _message = null;
    });
    try {
      await action();
      if (!mounted) return;
      if (succes != null) setState(() => _message = succes);
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurSimple(e);
        _reessayer = () => _executer(action, succes: succes);
      });
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _sauvegarderMaintenant({bool silencieux = false}) async {
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        if (_personnel) {
          await api.sauvegarderDrivePersonnel(await _contenuPersonnel());
        } else {
          await api.sauvegarderMaintenantDrive();
        }
      },
      succes: 'Sauvegarde chiffrée envoyée sur Google Drive.',
      silencieux: silencieux,
    );
  }

  Future<void> _creerLocale() async {
    await _executer(
      () async {
        final sauvegarde =
            await context.read<AppState>().api.creerSauvegarde();
        if (!mounted) return;
        setState(() => _sauvegardes = [sauvegarde, ..._sauvegardes]);
      },
      succes: 'Sauvegarde locale créée.',
    );
  }

  Future<bool> _confirmationForte(String titre, String detail) async {
    final controleur = TextEditingController();
    final resultat = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(titre),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(detail),
              const SizedBox(height: 14),
              TextField(
                controller: controleur,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Écris RESTAURER',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setDialogState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: controleur.text.trim() == 'RESTAURER'
                  ? () => Navigator.of(dialogContext).pop(true)
                  : null,
              child: const Text('Restaurer'),
            ),
          ],
        ),
      ),
    );
    controleur.dispose();
    return resultat == true;
  }

  Future<void> _restaurerLocale(Sauvegarde sauvegarde) async {
    final confirmer = await _confirmationForte(
      'Restaurer cette sauvegarde ?',
      'Retour à l’état du ${formatDateTime(sauvegarde.createdAt)}. '
          'Les ajouts depuis seront perdus. Historique gardé.',
    );
    if (!confirmer || !mounted) return;
    await _executer(
      () => context.read<AppState>().api.restaurerSauvegarde(sauvegarde.id),
      succes: 'Sauvegarde restaurée.',
    );
  }

  Future<void> _exporterLocale(Sauvegarde sauvegarde) async {
    await _executer(
      () async {
        final octets = await context
            .read<AppState>()
            .api
            .exporterSauvegarde(sauvegarde.id);
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                octets,
                name: 'sauvegarde-eglise.chiffre.json',
                mimeType: 'application/json',
              ),
            ],
            subject: 'Sauvegarde e-System Church chiffrée',
          ),
        );
      },
      succes: 'Sauvegarde chiffrée prête à partager.',
    );
  }

  Future<void> _importerLocale() async {
    final resultat = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    final octets = resultat?.files.single.bytes;
    if (octets == null || !mounted) return;
    Map<String, dynamic> enveloppe;
    try {
      final decode = jsonDecode(utf8.decode(octets));
      if (decode is! Map) throw const FormatException();
      enveloppe = Map<String, dynamic>.from(decode);
    } catch (_) {
      setState(() => _erreur = 'Fichier de sauvegarde illisible.');
      return;
    }
    final confirmer = await _confirmationForte(
      'Importer et restaurer ?',
      'Propriétaire et empreinte vérifiés par le serveur. '
          'Les ajouts depuis cette sauvegarde seront perdus.',
    );
    if (!confirmer || !mounted) return;
    await _executer(
      () => context.read<AppState>().api.importerSauvegarde(enveloppe),
      succes: 'Sauvegarde importée et restaurée.',
    );
  }

  Future<void> _restaurerFichier(DriveFichier fichier) async {
    final confirmer = await _confirmationForte(
      'Restaurer depuis Drive ?',
      'Sauvegarde du ${formatDateTime(fichier.createdAt)}. '
          'Les ajouts depuis seront perdus. Historique gardé.',
    );
    if (!confirmer || !mounted) return;
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        final userId = context.read<AppState>().user?.id ?? '';
        if (!_personnel) {
          await api.restaurerDepuisDrive(fichier.id);
          return;
        }
        final contenu = await api.restaurerDrivePersonnel(fichier.id);
        final notes = contenu['notes'];
        if (userId.isNotEmpty && notes is List) {
          await JournalService().importerJson(
            userId,
            utf8.encode(jsonEncode(notes)),
          );
        }
        final prefsBrutes = contenu['preferences'];
        if (prefsBrutes is Map && mounted) {
          final prefs = context.read<PreferencesLocales>();
          final langue = prefsBrutes['langue'];
          if (langue is String) await prefs.definirLangue(langue);
          final economique = prefsBrutes['mode_economique'];
          if (economique is bool) {
            await prefs.definirModeEconomique(economique);
          }
          final taille = prefsBrutes['taille_texte'];
          if (taille is String) {
            await prefs.definirTailleTexte(TailleTexte.depuisValeur(taille));
          }
          final favoris = prefsBrutes['favoris_bible'];
          if (favoris is List) {
            await prefs.definirFavorisBible([
              for (final favori in favoris)
                if (favori is Map &&
                    favori['code'] is String &&
                    favori['chapitre'] is num &&
                    favori['verset'] is num &&
                    favori['version'] is String)
                  VersetFavori(
                    code: favori['code'] as String,
                    chapitre: (favori['chapitre'] as num).toInt(),
                    verset: (favori['verset'] as num).toInt(),
                    version: favori['version'] as String,
                  ),
            ]);
          }
          final lecture = prefsBrutes['lecture_bible'];
          if (lecture is Map &&
              lecture['code'] is String &&
              lecture['chapitre'] is num &&
              lecture['version'] is String) {
            await prefs.definirLecture(
              code: lecture['code'] as String,
              chapitre: (lecture['chapitre'] as num).toInt(),
              version: lecture['version'] as String,
            );
          }
        }
      },
      succes: 'Sauvegarde Drive restaurée.',
    );
  }

  Future<void> _choisirRestaurationDrive() async {
    if (_fichiers.isEmpty) {
      setState(() => _message = 'Aucune sauvegarde Drive.');
      return;
    }
    final fichier = await showModalBottomSheet<DriveFichier>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
          children: [
            const Text(
              'Restaurer depuis Drive',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (final f in _fichiers)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_download_outlined),
                  title: Text(formatDateTime(f.createdAt)),
                  subtitle: Text(
                    f.restaurable
                        ? 'Sauvegarde chiffrée'
                        : 'Ancienne sauvegarde, restauration indisponible',
                  ),
                  trailing: f.restaurable
                      ? const Text('Restaurer')
                      : null,
                  onTap: f.restaurable
                      ? () => Navigator.of(context).pop(f)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
    if (fichier != null && mounted) await _restaurerFichier(fichier);
  }

  Future<void> _connecterDrive() async {
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        final url = _personnel
            ? await api.getUrlAutorisationDrivePersonnel()
            : await api.getUrlAutorisationDrive();
        final uri = Uri.tryParse(url);
        final ouvert = uri != null &&
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!ouvert) throw Exception('Indisponible pour le moment.');
      },
      succes: 'Autorisation ouverte. Revenez ici après acceptation.',
    );
  }

  Future<void> _envoyerSurDrive(Sauvegarde sauvegarde) async {
    await _executer(
      () => context
          .read<AppState>()
          .api
          .envoyerSauvegardeSurDrive(sauvegarde.id),
      succes: 'Sauvegarde envoyée sur Google Drive.',
    );
  }

  Future<void> _deconnecterDrive() async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Déconnecter Google Drive ?'),
        content: const Text(
          'Fichiers Drive conservés après déconnexion. '
          'Les prochaines sauvegardes ne seront plus envoyées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Déconnecter'),
          ),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        if (_personnel) {
          await api.deconnecterDrivePersonnel();
        } else {
          await api.deconnecterDrive();
        }
      },
      succes: 'Compte Google déconnecté. Fichiers Drive conservés.',
    );
  }

  Future<void> _changerFrequence(String frequence) async {
    if (frequence == _drive?.sauvegardeFrequence) return;
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        final drive = _personnel
            ? await api.patchPreferencesDrivePersonnel(
                sauvegardeFrequence: frequence,
              )
            : await api.patchPreferencesDrive(
                sauvegardeFrequence: frequence,
              );
        if (mounted) setState(() => _drive = drive);
      },
      succes: 'Préférence enregistrée.',
    );
  }

  Future<void> _changerHeure() async {
    final actuel = _drive?.sauvegardeHeure ?? '06:00';
    final parties = actuel.split(':');
    final choisie = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parties.first) ?? 6,
        minute: parties.length > 1 ? int.tryParse(parties[1]) ?? 0 : 0,
      ),
    );
    if (choisie == null || !mounted) return;
    final heure =
        '${choisie.hour.toString().padLeft(2, '0')}:${choisie.minute.toString().padLeft(2, '0')}';
    await _executer(
      () async {
        final api = context.read<AppState>().api;
        final drive = _personnel
            ? await api.patchPreferencesDrivePersonnel(
                sauvegardeHeure: heure,
              )
            : await api.patchPreferencesDrive(sauvegardeHeure: heure);
        if (mounted) setState(() => _drive = drive);
      },
      succes: 'Heure enregistrée.',
    );
  }

  Widget _carteDrive() {
    final drive = _drive;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Google Drive',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleuPale,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    drive?.etatLabel ?? 'Indisponible',
                    style: const TextStyle(
                      color: PaletteEsc.bleu,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              drive == null || !drive.configure
                  ? _personnel
                      ? 'Drive plateforme non branché.'
                      : 'Drive plateforme non branché. Sauvegarde locale disponible.'
                  : drive.connecte
                      ? 'Connecté : ${drive.email ?? ''}'
                      : 'Non connecté.',
            ),
            if (drive?.connecte == true) ...[
              const SizedBox(height: 4),
              Text('Dossier ${drive!.dossierNom}'),
              Text(
                drive.derniereSynchroAt == null
                    ? 'Aucune synchronisation.'
                    : 'Dernière synchronisation : '
                        '${formatDateTime(drive.derniereSynchroAt)}.',
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _action ? null : _sauvegarderMaintenant,
                  child: const Text('Sauvegarder maintenant'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _action ? null : _choisirRestaurationDrive,
                  child: const Text('Restaurer depuis Drive'),
                ),
              ),
            ] else if (drive?.configure == true) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _action ? null : _connecterDrive,
                  icon: const Icon(Icons.cloud_outlined),
                  label: const Text('Connecter mon compte Google'),
                ),
              ),
            ],
            if (drive?.dernierStatut == 'echouee' ||
                drive?.derniereErreur != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PaletteAdmin.rouge.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  drive!.derniereErreur ??
                      'Envoi échoué, sauvegarde locale gardée',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _action
                    ? null
                    : () async {
                        final retry = _reessayer;
                        if (retry != null) {
                          await retry();
                        } else if (drive.connecte) {
                          await _sauvegarderMaintenant();
                        } else {
                          await _connecterDrive();
                        }
                      },
                child: Text(drive.connecte ? 'Réessayer' : 'Reconnecter'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _carteAutomatique() {
    final drive = _drive;
    final frequence = drive?.sauvegardeFrequence ??
        _parametres?.sauvegardeFrequence ??
        'jamais';
    final heure = drive?.sauvegardeHeure ??
        _parametres?.sauvegardeHeure ??
        '06:00';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Automatique',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 12.5),
                selectedBackgroundColor: PaletteEsc.bleuPale,
                selectedForegroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.texte,
                side: const BorderSide(color: PaletteEsc.ligne),
              ),
              segments: const [
                ButtonSegment(
                  value: 'jamais',
                  label: Text('Jamais', maxLines: 1, softWrap: false),
                ),
                ButtonSegment(
                  value: 'quotidienne',
                  label: Text('Quotidienne', maxLines: 1, softWrap: false),
                ),
                ButtonSegment(
                  value: 'hebdomadaire',
                  label: Text('Hebdomadaire', maxLines: 1, softWrap: false),
                ),
              ],
              selected: {frequence},
              onSelectionChanged: _action
                  ? null
                  : (choix) => _changerFrequence(choix.first),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Heure'),
              trailing: Text(
                heure,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: _action ? null : _changerHeure,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Sauvegarde chiffrée',
                style: TextStyle(color: PaletteEsc.texte),
              ),
              value: true,
              activeThumbColor: PaletteEsc.blanc,
              activeTrackColor: PaletteEsc.bleu,
              thumbColor: WidgetStateProperty.resolveWith(
                (etats) => PaletteEsc.blanc,
              ),
              trackColor: WidgetStateProperty.resolveWith(
                (etats) => PaletteEsc.bleu,
              ),
              onChanged: null,
            ),
            if (!_personnel) ...[
              const SizedBox(height: 8),
              Text(
                _parametres?.sauvegardeAutoDerniereAt == null
                    ? 'Aucune sauvegarde automatique.'
                    : 'Dernière sauvegarde automatique : '
                        '${formatDateTime(_parametres!.sauvegardeAutoDerniereAt)}.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _action ? null : _creerLocale,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('Créer une sauvegarde locale'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _action ? null : _importerLocale,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Importer une sauvegarde'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Sauvegarde')),
      body: _chargement
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _charger,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sauvegarde',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _sousTitre,
                              style: const TextStyle(
                                color: PaletteEsc.texteSecondaire,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const CircleAvatar(
                        backgroundColor: PaletteEsc.bleuPale,
                        child: Icon(
                          Icons.cloud_outlined,
                          color: PaletteEsc.bleu,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_erreur != null)
                    Card(
                      color: PaletteAdmin.rouge.withValues(alpha: 0.08),
                      child: ListTile(
                        title: Text(_erreur!),
                        trailing: TextButton(
                          onPressed: _action
                              ? null
                              : () async {
                                  final retry = _reessayer;
                                  if (retry != null) await retry();
                                },
                          child: const Text('Réessayer'),
                        ),
                      ),
                    ),
                  if (_message != null)
                    Card(
                      color: PaletteEsc.bleuPale,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_message!),
                      ),
                    ),
                  _carteDrive(),
                  const SizedBox(height: 12),
                  _carteAutomatique(),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text('Dernière sauvegarde'),
                              ),
                              Text(
                                _drive?.dernierStatutLabel ?? 'Jamais',
                                style: const TextStyle(
                                  color: PaletteEsc.bleu,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _contenu,
                            style: const TextStyle(
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_drive?.connecte == true) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              PaletteAdmin.rouge.withValues(alpha: 0.08),
                          foregroundColor: PaletteAdmin.rouge,
                        ),
                        onPressed: _action ? null : _deconnecterDrive,
                        icon: const Icon(Icons.link_off_outlined),
                        label: const Text('Déconnecter Drive'),
                      ),
                    ),
                  ],
                  if (!_personnel) ...[
                    const SizedBox(height: 18),
                    const Text(
                      'Sauvegardes locales',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_sauvegardes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text('Aucune sauvegarde.'),
                      ),
                    for (final sauvegarde in _sauvegardes)
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: PaletteAdmin.orClair,
                                child: Icon(
                                  Icons.backup_outlined,
                                  color: PaletteAdmin.ambre,
                                ),
                              ),
                              title:
                                  Text(formatDateTime(sauvegarde.createdAt)),
                              subtitle: Text(
                                '${sauvegarde.tailleLabel} · ${sauvegarde.statutLabel}',
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 16,
                                right: 8,
                                bottom: 8,
                              ),
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  if (_drive?.connecte == true)
                                    TextButton(
                                      onPressed: _action
                                          ? null
                                          : () =>
                                              _envoyerSurDrive(sauvegarde),
                                      child: const Text('Envoyer sur Drive'),
                                    ),
                                  TextButton(
                                    onPressed: _action
                                        ? null
                                        : () => _exporterLocale(sauvegarde),
                                    child: const Text('Exporter'),
                                  ),
                                  TextButton(
                                    onPressed: _action
                                        ? null
                                        : () => _restaurerLocale(sauvegarde),
                                    child: const Text('Restaurer'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
