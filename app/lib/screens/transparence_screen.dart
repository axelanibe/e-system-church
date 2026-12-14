import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/us_restantes.dart';
import '../services/preferences_locales.dart';
import '../services/t12_strings.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Transparence financière agrégée côté membre (US8) : totaux par type
/// et dépenses par poste, sans aucune ligne nominative. Une annexe voit
/// les chiffres de sa mère. La visibilité aux membres se règle par
/// église (désactivée par défaut, bureau seulement) ; le serveur refuse
/// sinon, l'écran l'explique.
class TransparenceScreen extends StatefulWidget {
  const TransparenceScreen({super.key});

  @override
  State<TransparenceScreen> createState() => _TransparenceScreenState();
}

class _TransparenceScreenState extends State<TransparenceScreen> {
  late Future<Transparence> _future;
  String _periode = DateTime.now().toIso8601String().substring(0, 7);

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Transparence> _load() =>
      context.read<AppState>().api.getTransparence(periode: _periode);

  void _refresh() => setState(() => _future = _load());

  Future<void> _choisirPeriode() async {
    final choisie = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse('$_periode-01') ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (choisie == null || !mounted) return;
    setState(() {
      _periode = choisie.toIso8601String().substring(0, 7);
      _refresh();
    });
  }

  String _libelleMois(String periode) {
    const mois = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    final parties = periode.split('-');
    if (parties.length != 2) return periode;
    final m = int.tryParse(parties[1]);
    if (m == null || m < 1 || m > 12) return periode;
    return '${mois[m - 1]} ${parties[0]}';
  }

  String _libelleType(String type) => switch (type) {
    'dime' => 'Dîme',
    'offrande' => 'Offrande',
    'don' => 'Don',
    'cotisation' => 'Cotisation',
    'campagne' => 'Campagne',
    'depense' => 'Dépense',
    _ => type,
  };

  @override
  Widget build(BuildContext context) {
    final t = T12Strings(context.watch<PreferencesLocales>().estAnglais);
    final devise = context.watch<AppState>().devise;
    return Scaffold(
      appBar: AppBarMaquette(
        title: Text(t.transparence),
        actions: [
          IconButton(
            icon: const IconeLucide(nom: 'calendar-days'),
            tooltip: _periode,
            onPressed: _choisirPeriode,
          ),
        ],
      ),
      body: FutureBuilder<Transparence>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            final message = snapshot.error.toString();
            if (message.contains('transparence')) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(t.nonActivee, textAlign: TextAlign.center),
                ),
              );
            }
            return AppError(message: t.erreurChargement, onRetry: _refresh);
          }
          final d = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                TitreListeEsc(titre: t.transparence),
                const SizedBox(height: 8),
                Text(
                  t.introTransparence,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${t.resumePublie(_libelleMois(_periode))} · '
                  '${d.eglise} · $_periode',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 16),
                BlocGrisEsc(
                  enfant: Text(
                    t.sansLigneNominative,
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
                const SizedBox(height: 16),
                ChiffresEsc(
                  chiffres: [
                    (
                      valeur: formatMontant(d.totalRecettesFcfa, devise),
                      libelle: t.recettes,
                      onTap: null,
                    ),
                    (
                      valeur: formatMontant(d.totalDepensesFcfa, devise),
                      libelle: t.depenses,
                      onTap: null,
                    ),
                    (
                      valeur: formatMontant(d.soldeFcfa, devise),
                      libelle: t.solde,
                      onTap: null,
                    ),
                  ],
                ),
                TitreSectionEsc(titre: t.publication),
                Text(
                  t.notePublication,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                TitreSectionEsc(titre: t.parType),
                if (d.totauxParType.isEmpty)
                  EtatVideEsc(message: t.aucuneDonneePeriode)
                else
                  for (var i = 0; i < d.totauxParType.length; i++)
                    LignePlateEsc(
                      titre: _libelleType(d.totauxParType[i].type),
                      fin: Text(
                        formatMontant(d.totauxParType[i].totalFcfa, devise),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      separateur: i < d.totauxParType.length - 1,
                    ),
                TitreSectionEsc(titre: t.parPoste),
                if (d.depensesParPoste.isEmpty)
                  EtatVideEsc(message: t.aucuneDonneePeriode)
                else
                  for (var i = 0; i < d.depensesParPoste.length; i++)
                    LignePlateEsc(
                      titre: d.depensesParPoste[i].poste,
                      fin: Text(
                        formatMontant(d.depensesParPoste[i].totalFcfa, devise),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      separateur: i < d.depensesParPoste.length - 1,
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}
