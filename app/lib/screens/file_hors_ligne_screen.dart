import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/confiance.dart';
import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Actions en attente : file du serveur (actions soumises,
/// rejouées dans l'ordre) et la file locale de l'appareil (pointages
/// et saisies enregistrés sans réseau, rejoués à la reconnexion).
class FileHorsLigneScreen extends StatefulWidget {
  const FileHorsLigneScreen({super.key});

  @override
  State<FileHorsLigneScreen> createState() => _FileHorsLigneScreenState();
}

class _FileHorsLigneScreenState extends State<FileHorsLigneScreen> {
  final _fileLocale = FileHorsLigneService();
  List<ActionHorsLigne> _actionsServeur = [];
  List<ActionEnFile> _actionsLocales = [];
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
      final state = context.read<AppState>();
      final serveur = await state.api.getActionsHorsLigne();
      final userId = state.user?.id;
      final locales =
          userId == null ? <ActionEnFile>[] : await _fileLocale.lire(userId);
      if (!mounted) return;
      setState(() {
        _actionsServeur = serveur;
        _actionsLocales = locales;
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

  Future<void> _rejouerServeur() async {
    try {
      final resultat =
          await context.read<AppState>().api.rejouerFileHorsLigne();
      if (!mounted) return;
      setState(() {
        _message =
            '${resultat.rejouees} action(s) rejouée(s), ${resultat.echouees} en échec.';
      });
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _rejouerLocale() async {
    final state = context.read<AppState>();
    final userId = state.user?.id;
    if (userId == null) return;
    try {
      final resultat = await _fileLocale.rejouer(userId, state.api);
      if (!mounted) return;
      setState(() {
        _message =
            'File locale : ${resultat.envoyees} envoyée(s), ${resultat.echecs} en échec.';
      });
      await _charger();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _garderServeur(ActionEnFile action) async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null) return;
    await _fileLocale.retirer(userId, action.cleClient);
    if (!mounted) return;
    setState(() => _message = 'Version du serveur gardée.');
    await _charger();
  }

  Future<void> _envoyerMaVersion(ActionEnFile action) async {
    final state = context.read<AppState>();
    final userId = state.user?.id;
    if (userId == null) return;
    await _fileLocale.remplacer(
      userId,
      action.copie(
        charge: {...action.charge, '_resolution': 'local'},
        conflit: false,
        effacerErreur: true,
      ),
    );
    await _rejouerLocale();
  }

  Widget _carteAction(ActionHorsLigne action) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              action.statut == 'echouee'
                  ? PaletteAdmin.rouge.withValues(alpha: 0.08)
                  : PaletteAdmin.orClair,
          child: Icon(
            action.statut == 'echouee'
                ? Icons.error_outline
                : Icons.cloud_upload_outlined,
            color:
                action.statut == 'echouee'
                    ? PaletteAdmin.rouge
                    : PaletteAdmin.ambre,
          ),
        ),
        title: Text(action.typeLabel, style: const TextStyle(fontSize: 13.5)),
        subtitle: Text(
          '${action.statutLabel} · ${formatDateTime(action.createdAt)}'
          '${action.erreur == null ? '' : '\n${messageErreurSimple(action.erreur!)}'}',
          style: const TextStyle(fontSize: 11.5),
        ),
        isThreeLine: action.erreur != null,
      ),
    );
  }

  Widget _carteLocale(ActionEnFile action) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: PaletteAdmin.orClair,
                  child: Icon(
                    action.conflit
                        ? Icons.warning_amber_rounded
                        : Icons.smartphone_outlined,
                    color: PaletteAdmin.ambre,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.conflit
                            ? 'Ton choix requis'
                            : action.typeAction == 'presence.pointer'
                            ? 'Pointage'
                            : 'Saisie',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${formatDateTime(action.createdAt)}'
                        '${action.erreur == null ? '' : '\n${messageErreurSimple(action.erreur!)}'}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (action.conflit) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: ValueKey('conflit-ma-version-${action.cleClient}'),
                    onPressed: () => _envoyerMaVersion(action),
                    child: const Text('Envoyer ma version'),
                  ),
                  OutlinedButton(
                    key: ValueKey('conflit-serveur-${action.cleClient}'),
                    onPressed: () => _garderServeur(action),
                    child: const Text('Garder le serveur'),
                  ),
                ],
              ),
            ],
          ],
        ),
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
        appBar: const AppBarMaquette(title: Text('Actions en attente')),
        body:
            _chargement
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                  onRefresh: _charger,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Maquette, écran 17 : phrase d'intro.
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
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _rejouerServeur,
                              icon: const Icon(Icons.replay_outlined),
                              label: const Text(
                                'Envoyer',
                                style: TextStyle(fontSize: 13.5),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _rejouerLocale,
                              icon: const Icon(Icons.smartphone_outlined),
                              label: const Text(
                                'Envoyer du téléphone',
                                style: TextStyle(fontSize: 13.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_actionsServeur.isEmpty && _actionsLocales.isEmpty)
                        // Maquette, écran 17 : bannière verte
                        // « Tout est synchronisé. », pas une carte neutre.
                        Card(
                          color: PaletteAdmin.vert.withValues(alpha: 0.08),
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  color: PaletteAdmin.vert,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Rien en attente.',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: PaletteAdmin.vert,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_actionsServeur.isEmpty && _actionsLocales.isEmpty)
                        const SizedBox(height: 16),
                      Text(
                        'En attente · ${_actionsServeur.length}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      if (_actionsServeur.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Aucune action en attente.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      for (final action in _actionsServeur)
                        _carteAction(action),
                      const SizedBox(height: 16),
                      Text(
                        'Sur cet appareil · ${_actionsLocales.length}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      if (_actionsLocales.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Aucune action en attente.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      for (final action in _actionsLocales)
                        _carteLocale(action),
                    ],
                  ),
                ),
      ),
    );
  }
}
