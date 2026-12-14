import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/activites.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mes camps, lot 6 : activités réelles de mon église dont le
/// titre ou la description parle d'un camp. Aucune date, aucun
/// lieu, aucun prix inventés. Inscription par la présence
/// existante, Je serai présent.
class CampsFideleScreen extends StatefulWidget {
  const CampsFideleScreen({super.key});

  @override
  State<CampsFideleScreen> createState() => _CampsFideleScreenState();
}

class _CampsFideleScreenState extends State<CampsFideleScreen> {
  late Future<List<Activite>> _future;
  final _recherche = TextEditingController();
  String _filtre = '';
  final _presents = <String, bool>{};
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<List<Activite>> _charger() async {
    final activites = await context.read<AppState>().api.getMesActivites();
    final camps =
        activites.where((a) {
            final texte = '${a.titre} ${a.description ?? ''}'.toLowerCase();
            return texte.contains('camp');
          }).toList()
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
    return camps;
  }

  void _refresh() => setState(() => _future = _charger());

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _basculerPresence(Activite activite, bool present) async {
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      final api = context.read<AppState>().api;
      if (present) {
        await api.confirmerPresenceActivite(activite.id);
      } else {
        await api.annulerPresenceActivite(activite.id);
      }
      if (!mounted) return;
      setState(() => _presents[activite.id] = present);
      showSuccess(
        context,
        present ? 'Inscription confirmée.' : 'Inscription annulée.',
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Mes camps')),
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
          final q = _filtre.toLowerCase();
          final camps =
              (snapshot.data ?? const <Activite>[])
                  .where(
                    (a) =>
                        q.isEmpty ||
                        a.titre.toLowerCase().contains(q) ||
                        (a.lieu ?? '').toLowerCase().contains(q),
                  )
                  .toList();
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                const TitreListeEsc(titre: 'Mes camps'),
                const SizedBox(height: 16),
                ChampRechercheEsc(
                  controller: _recherche,
                  aide: 'Rechercher un camp',
                  onChanged: (v) => setState(() => _filtre = v.trim()),
                ),
                const SizedBox(height: 8),
                if (camps.isEmpty)
                  const EtatVideEsc(
                    message:
                        'Aucun camp pour le moment. Les camps de '
                        'votre église apparaîtront ici.',
                  )
                else
                  for (var i = 0; i < camps.length; i++) ...[
                    LignePlateEsc(
                      icone: 'tent',
                      titre: camps[i].titre,
                      sousTitre: [
                        afficherDateTimeSansDecalage(camps[i].dateHeure),
                        if ((camps[i].lieu ?? '').isNotEmpty) camps[i].lieu!,
                        if ((camps[i].description ?? '').isNotEmpty)
                          camps[i].description!,
                      ].join(' · '),
                      separateur: false,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed:
                            _enCours
                                ? null
                                : () => _basculerPresence(
                                  camps[i],
                                  !(_presents[camps[i].id] ??
                                      camps[i].seraiPresent),
                                ),
                        child: Text(
                          (_presents[camps[i].id] ?? camps[i].seraiPresent)
                              ? 'Je suis inscrit'
                              : 'Je serai présent',
                        ),
                      ),
                    ),
                    if (i < camps.length - 1)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: PaletteEsc.surface,
                      ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}
