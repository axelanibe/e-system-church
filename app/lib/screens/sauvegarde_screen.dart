import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/confiance.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// T11 — Sauvegardes : paramètres (fréquence, heure), création manuelle,
/// liste des sauvegardes chiffrées et restauration avec confirmation.
/// La restauration remet les données de l'église à l'état sauvegardé ;
/// le journal d'audit n'est jamais réécrit.
class SauvegardeScreen extends StatefulWidget {
  const SauvegardeScreen({super.key});

  @override
  State<SauvegardeScreen> createState() => _SauvegardeScreenState();
}

class _SauvegardeScreenState extends State<SauvegardeScreen> {
  ParametresConfiance? _parametres;
  List<Sauvegarde> _sauvegardes = [];
  DriveStatut? _drive;
  bool _chargement = true;
  String? _erreur;
  String? _message;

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
      final parametres = await api.getParametresConfiance();
      final sauvegardes = await api.getSauvegardes();
      final drive = await api.getStatutDrive();
      if (!mounted) return;
      setState(() {
        _parametres = parametres;
        _sauvegardes = sauvegardes;
        _drive = drive;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurSimple(e);
        _chargement = false;
      });
    }
  }

  Future<void> _creer() async {
    setState(() => _message = null);
    try {
      final sauvegarde =
          await context.read<AppState>().api.creerSauvegarde();
      if (!mounted) return;
      setState(() {
        _sauvegardes = [sauvegarde, ..._sauvegardes];
        _message = 'Sauvegarde créée (${sauvegarde.tailleLabel}).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _restaurer(Sauvegarde sauvegarde) async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurer cette sauvegarde ?'),
        content: Text(
          'Les données de l’église reviennent à l’état du '
          '${formatDateTime(sauvegarde.createdAt)}. '
          'Les données ajoutées depuis seront perdues. '
          'Le journal d’audit n’est pas modifié.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restaurer'),
          ),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    final api = context.read<AppState>().api;
    try {
      await api.restaurerSauvegarde(sauvegarde.id);
      if (!mounted) return;
      setState(() => _message = 'Sauvegarde restaurée.');
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  /// Ouvre l’autorisation Google dans le navigateur externe (T7) :
  /// le compte connecté est celui de l’église, jamais un secret saisi
  /// dans l’application.
  Future<void> _connecterDrive() async {
    setState(() => _message = null);
    try {
      final url =
          await context.read<AppState>().api.getUrlAutorisationDrive();
      final uri = Uri.tryParse(url);
      final ouvert = uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      setState(() {
        _message = ouvert
            ? 'L’autorisation Google est ouverte dans le navigateur. Revenez ici après avoir accepté, puis tirez pour actualiser.'
            : 'Le lien d’autorisation n’a pas pu s’ouvrir : $url';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _envoyerSurDrive(Sauvegarde sauvegarde) async {
    setState(() => _message = null);
    try {
      await context
          .read<AppState>()
          .api
          .envoyerSauvegardeSurDrive(sauvegarde.id);
      if (!mounted) return;
      setState(() {
        _message = 'Sauvegarde envoyée sur Google Drive.';
      });
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _deconnecterDrive() async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Déconnecter Google Drive ?'),
        content: const Text(
          'Les sauvegardes déjà envoyées restent sur le Drive. '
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
    try {
      await context.read<AppState>().api.deconnecterDrive();
      if (!mounted) return;
      setState(() => _message = 'Compte Google déconnecté.');
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _changerFrequence(String? frequence) async {
    if (frequence == null || frequence == _parametres?.sauvegardeFrequence) {
      return;
    }
    try {
      final parametres = await context
          .read<AppState>()
          .api
          .patchParametresConfiance(sauvegardeFrequence: frequence);
      if (!mounted) return;
      setState(() => _parametres = parametres);
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Sauvegardes')),
      body: _chargement
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _charger,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_erreur != null)
                    Card(
                      color: PaletteAdmin.rouge.withValues(alpha: 0.08),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_erreur!),
                      ),
                    ),
                  if (_message != null)
                    Card(
                      color: PaletteAdmin.vert.withValues(alpha: 0.08),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_message!),
                      ),
                    ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sauvegarde automatique',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _parametres?.sauvegardeFrequence,
                            decoration: const InputDecoration(
                              labelText: 'Fréquence',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'jamais',
                                  child: Text('Jamais')),
                              DropdownMenuItem(
                                  value: 'quotidienne',
                                  child: Text('Quotidienne')),
                              DropdownMenuItem(
                                  value: 'hebdomadaire',
                                  child: Text('Hebdomadaire')),
                            ],
                            onChanged: _changerFrequence,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _parametres?.sauvegardeAutoDerniereAt == null
                                ? 'Aucune sauvegarde automatique.'
                                : 'Dernière sauvegarde automatique : '
                                    '${formatDateTime(_parametres!.sauvegardeAutoDerniereAt)}.',
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _creer,
                            icon: const Icon(Icons.backup_outlined),
                            label: const Text('Créer une sauvegarde'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Google Drive',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _drive == null
                                ? 'État de la synchronisation inconnu.'
                                : _drive!.connecte
                                    ? 'Connecté : ${_drive!.email ?? ''}'
                                    : _drive!.configure
                                        ? 'Non connecté.'
                                        : 'Non configurée.',
                          ),
                          if (_drive?.message != null) ...[
                            const SizedBox(height: 4),
                            Text(_drive!.message!),
                          ],
                          if (_drive?.connecte == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              _drive!.derniereSynchroAt == null
                                  ? 'Aucune synchronisation.'
                                  : 'Dernière synchronisation : '
                                      '${formatDateTime(_drive!.derniereSynchroAt)}.',
                            ),
                          ],
                          const SizedBox(height: 8),
                          const Text(
                            'Les identifiants Google se saisissent dans Render par la structure. Aucun secret n’est demandé ici.',
                          ),
                          const SizedBox(height: 12),
                          if (_drive?.connecte == true)
                            OutlinedButton.icon(
                              onPressed: _deconnecterDrive,
                              icon: const Icon(Icons.link_off_outlined),
                              label: const Text('Déconnecter'),
                            )
                          else
                            FilledButton.icon(
                              onPressed:
                                  _drive?.configure == true ? _connecterDrive : null,
                              icon: const Icon(Icons.cloud_outlined),
                              label: const Text(
                                  'Connecter mon compte Google'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_sauvegardes.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Aucune sauvegarde.'),
                      ),
                    ),
                  for (final sauvegarde in _sauvegardes)
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: PaletteAdmin.orClair,
                              child: Icon(Icons.backup_outlined,
                                  color: PaletteAdmin.ambre),
                            ),
                            title:
                                Text(formatDateTime(sauvegarde.createdAt)),
                            subtitle: Text(
                              '${sauvegarde.tailleLabel} · ${sauvegarde.statutLabel}',
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                                left: 16, right: 8, bottom: 8),
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              children: [
                                if (_drive?.connecte == true)
                                  TextButton(
                                    onPressed: () =>
                                        _envoyerSurDrive(sauvegarde),
                                    child:
                                        const Text('Envoyer sur Drive'),
                                  ),
                                TextButton(
                                  onPressed: () => _restaurer(sauvegarde),
                                  child: const Text('Restaurer'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
