import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/finances.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Rapprochement bancaire par canal (tranche T7) : pour chaque canal
/// (Wave, Orange Money, MTN, espèces, virement, chèque), ce qui aurait
/// dû entrer ou sortir contre ce qui est comptabilisé en caisse. Un
/// écart signale des écritures manuelles ou des mouvements d'avant la
/// T7, sans écriture automatique. Les mouvements sans canal sont
/// regroupés en « Non ventilé » : rien n'est caché.
class RapprochementScreen extends StatefulWidget {
  const RapprochementScreen({super.key});

  @override
  State<RapprochementScreen> createState() => _RapprochementScreenState();
}

class _RapprochementScreenState extends State<RapprochementScreen> {
  late Future<Rapprochement> _future;
  int _annee = DateTime.now().year;
  int _mois = DateTime.now().month;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<Rapprochement> _charger() => context
      .read<AppState>()
      .api
      .getRapprochement(annee: _annee, mois: _mois);

  void _refresh() => setState(() => _future = _charger());

  void _moisPrecedent() {
    setState(() {
      if (_mois == 1) {
        _mois = 12;
        _annee -= 1;
      } else {
        _mois -= 1;
      }
      _future = _charger();
    });
  }

  void _moisSuivant() {
    setState(() {
      if (_mois == 12) {
        _mois = 1;
        _annee += 1;
      } else {
        _mois += 1;
      }
      _future = _charger();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Poussé : une route poussée n’hérite pas du thème local de la
    // coquille, l’écran s’enveloppe lui-même dans le thème admin
    // (correction écarts web25).
    final themeAdmin = AppTheme.themeAdmin(Theme.of(context));
    if (!state.canReadFinances) {
      return Theme(
        data: themeAdmin,
        child: const Scaffold(
        appBar: AppBarMaquette(title: Text('Rapprochement')),
        body: EmptyState(
          icon: Icons.lock_outline,
          message: 'Votre rôle ne donne pas accès aux finances de l’église.',
        ),
        ),
      );
    }
    return Theme(
      data: themeAdmin,
      child: Scaffold(
      appBar: const AppBarMaquette(title: Text('Rapprochement')),
      body: FutureBuilder<Rapprochement>(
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
          final rapp = snapshot.data!;
          final totaux = rapp.totaux;
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Text('Précédent'),
                      onPressed: _moisPrecedent,
                      tooltip: 'Mois précédent',
                    ),
                    Text(
                      libellePeriodeMois(rapp.periode),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    IconButton(
                      icon: const Text('Suivant'),
                      onPressed: _moisSuivant,
                      tooltip: 'Mois suivant',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount =
                        constraints.maxWidth > 600 ? 3 : 2;
                    return GridView.count(
                      crossAxisCount: crossAxisCount,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.6,
                      children: [
                        StatCard(
                          label: 'Attendu',
                          value: formatMontant(
                              totaux.attenduFcfa, state.devise),
                          icon: Icons.account_balance_wallet_outlined,
                          color: PaletteEsc.texte,
                        ),
                        StatCard(
                          label: 'En caisse',
                          value: formatMontant(
                              totaux.caisseNetFcfa, state.devise),
                          icon: Icons.trending_up,
                          color: PaletteEsc.texte,
                        ),
                        StatCard(
                          label: 'Écart total',
                          value: formatMontant(
                              totaux.ecartFcfa, state.devise),
                          icon: Icons.swap_horiz,
                          color: totaux.ecartFcfa != 0
                              ? PaletteEsc.rouge
                              : PaletteEsc.texte,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                const SectionTitle(title: 'Par canal'),
                ...rapp.canaux.map(
                  (ligne) => RapprochementCanalTile(
                    ligne: ligne,
                    devise: state.devise,
                  ),
                ),
                RapprochementCanalTile(
                  ligne: rapp.nonVentile,
                  devise: state.devise,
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

/// Une ligne du rapprochement : canal, attendu, caisse, et écart.
/// Carte de la maquette (écran Rapprochement par canal) : pastille
/// avec le sigle du canal, nom 12 px, pastille « Écart : … FCFA »,
/// puis grille en deux colonnes, une valeur par ligne, en mono gras,
/// jamais coupée au milieu d’un montant.
class RapprochementCanalTile extends StatelessWidget {
  final LigneRapprochement ligne;
  final String devise;

  const RapprochementCanalTile({
    super.key,
    required this.ligne,
    required this.devise,
  });

  @override
  Widget build(BuildContext context) {
    final teinte = _teinteCanal(ligne.canal);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: teinte.fond,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: teinte.texte.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _sigleCanal(ligne.canal),
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: teinte.texte,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ligne.canalLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ligne.alerte
                        ? PaletteEsc.surface
                        : PaletteEsc.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Écart : ${formatMontant(ligne.ecartFcfa, devise)}',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: ligne.alerte
                          ? PaletteEsc.rouge
                          : PaletteEsc.bleu,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: PaletteEsc.bordure),
                ),
              ),
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ValeurRapprochement(
                      libelle: 'Attendu (API / Bordereau)',
                      valeur: formatMontant(ligne.attenduFcfa, devise),
                      couleurValeur: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ValeurRapprochement(
                      libelle: 'Validé en comptabilité',
                      valeur: formatMontant(ligne.caisseNetFcfa, devise),
                      couleurValeur: PaletteEsc.bleu,
                      aDroite: true,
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

/// Sigle du canal pour la pastille de la carte de rapprochement
/// (maquette : WAVE, OM, MTN, CASH).
String _sigleCanal(String canal) => switch (canal) {
  'wave' => 'WAVE',
  'orange_money' => 'OM',
  'mtn_momo' => 'MTN',
  'especes' => 'CASH',
  'virement' => 'VIR',
  'cheque' => 'CHQ',
  _ => 'NV',
};

/// Teinte de la pastille du canal (maquette : un ton par canal),
/// dans la palette admin seulement.
({Color fond, Color texte}) _teinteCanal(String canal) =>
    switch (canal) {
      'orange_money' || 'mtn_momo' =>
        (fond: PaletteEsc.surface, texte: PaletteEsc.texteSecondaire),
      'especes' =>
        (fond: PaletteEsc.surface, texte: PaletteEsc.bleu),
      _ => (fond: PaletteEsc.surface, texte: PaletteEsc.texte),
    };

/// Une valeur de la grille de rapprochement : libellé 11 px, valeur
/// en mono gras sur sa propre ligne, jamais coupée au milieu d’un
/// montant (FittedBox : le montant se réduit au lieu de se couper).
class _ValeurRapprochement extends StatelessWidget {
  final String libelle;
  final String valeur;
  final Color couleurValeur;
  final bool aDroite;

  const _ValeurRapprochement({
    required this.libelle,
    required this.valeur,
    required this.couleurValeur,
    this.aDroite = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          aDroite ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontSize: 11,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment:
              aDroite ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            valeur,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: couleurValeur,
            ),
          ),
        ),
      ],
    );
  }
}
