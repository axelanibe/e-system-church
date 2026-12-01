import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/paiements.dart';
import '../models/parametres.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';

/// Qualité et bascule (T4, maquette admin ESC) : la bascule de version
/// n’avait jamais été créée, la maquette ne la définissait que par une
/// ligne du tiroir. Lecture la plus directe : un écran avec la version
/// de l’application et de l’API, les contrôles qualité en données
/// réelles déjà accessibles, et la bascule comme choix du canal de
/// version de l’église (Stable par défaut, Bêta en option), enregistré
/// en base par un PATCH explicite de l’administrateur.
///
/// Aucun contrôle inventé, aucun chiffre fabriqué : chaque contrôle
/// affiche son état réel, avec sa date quand elle existe. La lecture
/// seule n’écrit rien en base (règle d’or read-heavy).
class QualiteBasculeScreen extends StatefulWidget {
  const QualiteBasculeScreen({super.key});

  @override
  State<QualiteBasculeScreen> createState() => _QualiteBasculeScreenState();
}

class _QualiteBasculeScreenState extends State<QualiteBasculeScreen> {
  late Future<_Donnees> _future;
  String? _canalChoisi;
  bool _enregistrement = false;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<_Donnees> _charger() async {
    final state = context.read<AppState>();
    final api = state.api;
    // Chaque contrôle est chargé séparément : l’échec de l’un ne
    // masque pas les autres, et l’API injoignable reste visible.
    bool apiJoignable = false;
    String? versionApi;
    try {
      final sante = await api.getSante();
      apiJoignable = true;
      versionApi = sante['version'] as String?;
    } catch (_) {
      apiJoignable = false;
    }
    DateTime? derniereSauvegarde;
    try {
      final sauvegardes = await api.getSauvegardes();
      for (final s in sauvegardes) {
        final date = s.createdAt;
        if (date != null &&
            (derniereSauvegarde == null || date.isAfter(derniereSauvegarde))) {
          derniereSauvegarde = date;
        }
      }
    } catch (_) {
      // Laissé null : le contrôle affiche « Non disponible ».
    }
    bool? deuxFa;
    try {
      deuxFa = await api.getEtat2fa();
    } catch (_) {
      deuxFa = null;
    }
    List<EglisePaiement>? paiements;
    final churchId = state.church?.id;
    if (churchId != null) {
      try {
        paiements = await api.getMesPaiements(churchId);
      } catch (_) {
        paiements = null;
      }
    }
    EgliseParametres? parametres;
    try {
      parametres = await api.getParametres();
    } catch (_) {
      parametres = null;
    }
    final donnees = _Donnees(
      apiJoignable: apiJoignable,
      versionApi: versionApi,
      derniereSauvegarde: derniereSauvegarde,
      deuxFa: deuxFa,
      paiements: paiements,
      parametres: parametres,
    );
    _canalChoisi ??= parametres?.canalVersion ?? 'stable';
    return donnees;
  }

  void _rafraichir() => setState(() => _future = _charger());

  Future<void> _enregistrerCanal() async {
    final canal = _canalChoisi;
    if (canal == null || _enregistrement) return;
    setState(() => _enregistrement = true);
    try {
      final maj = await context
          .read<AppState>()
          .api
          .saveParametres(canalVersion: canal);
      if (!mounted) return;
      setState(() => _canalChoisi = maj.canalVersion);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            maj.canalVersion == 'beta'
                ? 'Canal Bêta enregistré pour l’église.'
                : 'Canal Stable enregistré pour l’église.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Poussé depuis le tiroir : une route poussée n'hérite pas du
    // thème local de la coquille, l'écran s'enveloppe lui-même.
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      appBar: AppBar(title: const Text('Qualité et bascule')),
      body: FutureBuilder<_Donnees>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return AppError(
              message: snapshot.error?.toString() ??
                  'Chargement impossible.',
              onRetry: _rafraichir,
            );
          }
          final d = snapshot.data!;
          final isAdmin = context.watch<AppState>().isAdmin;
          return RefreshIndicator(
            onRefresh: () async => _rafraichir(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const SectionTitle(title: 'Version'),
                const _LigneControle(
                  titre: 'Application',
                  valeur: AppConfig.appVersion,
                  etat: 'Installée',
                  ok: true,
                ),
                _LigneControle(
                  titre: 'API',
                  valeur: d.apiJoignable
                      ? (d.versionApi ?? 'Non renseignée')
                      : 'Injoignable',
                  etat: d.apiJoignable ? 'Joignable' : 'Injoignable',
                  ok: d.apiJoignable,
                ),
                const SectionTitle(title: 'Contrôles qualité'),
                _LigneControle(
                  titre: 'API joignable',
                  valeur: d.apiJoignable
                      ? 'L’API répond.'
                      : 'L’API ne répond pas.',
                  etat: d.apiJoignable ? 'Actif' : 'Injoignable',
                  ok: d.apiJoignable,
                ),
                _LigneControle(
                  titre: 'Dernière sauvegarde',
                  valeur: d.derniereSauvegarde == null
                      ? 'Aucune sauvegarde.'
                      : formatDateTime(d.derniereSauvegarde),
                  etat: d.derniereSauvegarde == null
                      ? 'Aucune'
                      : 'À jour',
                  ok: d.derniereSauvegarde != null,
                ),
                _LigneControle(
                  titre: 'Double authentification',
                  valeur: d.deuxFa == null
                      ? 'Non disponible.'
                      : d.deuxFa!
                          ? 'Activée pour ce compte.'
                          : 'Non activée pour ce compte.',
                  etat: d.deuxFa == null
                      ? 'Non disponible'
                      : d.deuxFa!
                          ? 'Activée'
                          : 'Non activée',
                  ok: d.deuxFa ?? false,
                ),
                _LigneControle(
                  titre: 'Clés marchandes',
                  valeur: _texteCles(d.paiements),
                  etat: _etatCles(d.paiements),
                  ok: _nbCles(d.paiements) > 0,
                ),
                const SectionTitle(title: 'Bascule de version'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Le canal de version de l’église. Le choix est enregistré en base dès que vous l’enregistrez.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Aujourd’hui, un seul build est diffusé : le canal Bêta ne reçoit pas encore de build distinct. La diffusion d’un build bêta demande une deuxième cible de déploiement, hors de ce lot.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 12),
                        RadioGroup<String>(
                          groupValue: _canalChoisi,
                          onChanged: (v) {
                            if (isAdmin) {
                              setState(() => _canalChoisi = v);
                            }
                          },
                          child: const Column(
                            children: [
                              RadioListTile<String>(
                                title: Text(
                                  'Stable',
                                  style: TextStyle(fontSize: 16),
                                ),
                                subtitle: Text(
                                  'La version diffusée à tous.',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                                value: 'stable',
                              ),
                              RadioListTile<String>(
                                title: Text(
                                  'Bêta',
                                  style: TextStyle(fontSize: 16),
                                ),
                                subtitle: Text(
                                  'La version en test, quand un build bêta sera diffusé.',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                                value: 'beta',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (isAdmin)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed:
                                  _enregistrement ? null : _enregistrerCanal,
                              child: Text(
                                _enregistrement
                                    ? 'Enregistrement…'
                                    : 'Enregistrer le canal',
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          )
                        else
                          const Text(
                            'Seul un administrateur peut changer le canal.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

/// Données réelles des contrôles, chargées une par une.
class _Donnees {
  final bool apiJoignable;
  final String? versionApi;
  final DateTime? derniereSauvegarde;
  final bool? deuxFa;
  final List<EglisePaiement>? paiements;
  final EgliseParametres? parametres;

  const _Donnees({
    required this.apiJoignable,
    this.versionApi,
    this.derniereSauvegarde,
    this.deuxFa,
    this.paiements,
    this.parametres,
  });
}

/// Nombre de comptes marchands configurés (au moins une clé
/// enregistrée, même règle que l’écran État des comptes marchands).
int _nbCles(List<EglisePaiement>? paiements) {
  if (paiements == null) return 0;
  return paiements
      .where((c) => c.champs.any((champ) => champ.configure))
      .length;
}

String _texteCles(List<EglisePaiement>? paiements) {
  if (paiements == null) return 'Non disponible.';
  final n = _nbCles(paiements);
  if (n == 0) return 'Aucun compte configuré.';
  return n == 1
      ? '1 compte configuré sur 3.'
      : '$n comptes configurés sur 3.';
}

String _etatCles(List<EglisePaiement>? paiements) {
  if (paiements == null) return 'Non disponible';
  final n = _nbCles(paiements);
  return n == 0 ? 'Non configuré' : 'Configuré';
}

class _LigneControle extends StatelessWidget {
  final String titre;
  final String valeur;
  final String etat;
  final bool ok;

  const _LigneControle({
    required this.titre,
    required this.valeur,
    required this.etat,
    required this.ok,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(
                            fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(valeur, style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ),
            StatusChip(
              label: etat,
              color: ok
                  ? PaletteAdmin.violet
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
