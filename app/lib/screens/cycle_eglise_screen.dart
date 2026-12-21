import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../maquette/bouton_flottant_maquette.dart';
import '../models/suppression_eglise.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

const _bleu = Color(0xFF0B5ED7);
const _bleuFonce = Color(0xFF084298);
const _bleuDoux = Color(0xFFE8F1FD);
const _fond = Color(0xFFF4F8FF);
const _encre = Color(0xFF12233D);
const _gris = Color(0xFF5A6B84);
const _ligne = Color(0xFFD7E4F5);
const _rouge = Color(0xFFC81E1E);
const _rougeDoux = Color(0xFFFDF0F0);
const _vert = Color(0xFF137547);
const _vertDoux = Color(0xFFE9F6EF);
const _ambre = Color(0xFF9A6700);
const _ambreDoux = Color(0xFFFFF6E0);

String _nombre(int valeur) {
  final texte = valeur.abs().toString();
  final morceaux = <String>[];
  for (var i = texte.length; i > 0; i -= 3) {
    morceaux.insert(0, texte.substring(i - 3 < 0 ? 0 : i - 3, i));
  }
  return '${valeur < 0 ? '-' : ''}${morceaux.join(' ')}';
}

String _dateCourte(Object? valeur) {
  final date = DateTime.tryParse('${valeur ?? ''}');
  if (date == null) return 'sans échéance';
  const mois = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  return '${date.day} ${mois[date.month - 1]} ${date.year}';
}

class _BoutonCycle extends StatelessWidget {
  final String texte;
  final VoidCallback? onPressed;
  final Color fond;
  final Color couleur;
  final Color? bordure;
  final bool pleineLargeur;

  const _BoutonCycle({
    required this.texte,
    required this.onPressed,
    this.fond = _bleu,
    this.couleur = Colors.white,
    this.bordure,
    this.pleineLargeur = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: pleineLargeur ? double.infinity : null,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: fond,
          foregroundColor: couleur,
          disabledBackgroundColor: fond.withValues(alpha: 0.45),
          disabledForegroundColor: couleur.withValues(alpha: 0.7),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side:
                bordure == null
                    ? BorderSide.none
                    : BorderSide(color: bordure!, width: 1.5),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(
          texte,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _EncadreCycle extends StatelessWidget {
  final String texte;
  final Color fond;
  final Color couleur;

  const _EncadreCycle(this.texte, {required this.fond, required this.couleur});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: fond,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      texte,
      style: TextStyle(color: couleur, fontSize: 14.5, height: 1.5),
    ),
  );
}

class _ListeCycle extends StatelessWidget {
  final List<(String, String)> lignes;

  const _ListeCycle(this.lignes);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final ligne in lignes)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: _ligne),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${ligne.$1} ',
                  style: const TextStyle(
                    color: _bleuFonce,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: ligne.$2),
              ],
            ),
            style: const TextStyle(color: _encre, fontSize: 14.5, height: 1.45),
          ),
        ),
    ],
  );
}

class _CarteEgliseCycle extends StatelessWidget {
  final SuppressionEgliseApercu apercu;
  final String? badge;
  final Color badgeFond;
  final Color badgeCouleur;

  const _CarteEgliseCycle(
    this.apercu, {
    this.badge,
    this.badgeFond = _rougeDoux,
    this.badgeCouleur = _rouge,
  });

  @override
  Widget build(BuildContext context) {
    final eglise = apercu.eglise;
    final type =
        eglise.parentChurchId == null ? 'Église mère' : 'Église sous tutelle';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _ligne),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _bleu,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              eglise.nom.isEmpty
                  ? 'É'
                  : eglise.nom.characters.first.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      eglise.nom,
                      style: const TextStyle(
                        color: _encre,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeFond,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            color: badgeCouleur,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  '$type · ${_nombre(apercu.chiffre('membres'))} membres',
                  style: const TextStyle(color: _gris, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CadreCycle extends StatelessWidget {
  final String fil;
  final String titre;
  final String? intro;
  final int? etape;
  final List<Widget> enfants;

  const _CadreCycle({
    required this.fil,
    required this.titre,
    this.intro,
    this.etape,
    required this.enfants,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 48),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Container(
              constraints: const BoxConstraints(minHeight: 520),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _ligne),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(fil, style: const TextStyle(color: _gris, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(
                    titre,
                    style: const TextStyle(
                      color: _encre,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (etape != null) ...[
                    Row(
                      children: [
                        for (var i = 1; i <= 4; i++) ...[
                          Expanded(
                            child: Container(
                              height: 6,
                              decoration: BoxDecoration(
                                color: i <= etape! ? _bleu : _ligne,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                          if (i < 4) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (intro != null) ...[
                    Text(
                      intro!,
                      style: const TextStyle(
                        color: _encre,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  ...enfants,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _VueCycle {
  parametres,
  desactiver,
  desactivee,
  etape1,
  etape2,
  etape3,
  etape4,
  grace,
  suspendue,
}

class _AnnulationCycle implements Exception {
  const _AnnulationCycle();
}

typedef PartagerExportCycle =
    Future<ShareResult> Function(List<int> bytes, String code, String nom);

class CycleEgliseScreen extends StatefulWidget {
  final PartagerExportCycle? partagerExport;

  const CycleEgliseScreen({super.key, this.partagerExport});

  @override
  State<CycleEgliseScreen> createState() => _CycleEgliseScreenState();
}

class _CycleEgliseScreenState extends State<CycleEgliseScreen> {
  late Future<SuppressionEgliseApercu> _future;
  SuppressionEgliseApercu? _apercu;
  _VueCycle _vue = _VueCycle.parametres;
  String _duree = '30_jours';
  String _actionAnnexes = 'detacher';
  String? _destinationId;
  String? _destinationNom;
  List<Map<String, dynamic>> _destinations = const [];
  final _rechercheDestination = TextEditingController();
  bool _exportFait = false;
  bool _exportEnCours = false;
  bool _passageSansExportAverti = false;
  String? _raisonChoix;
  final _raisonPrecision = TextEditingController();
  final _motDePasse = TextEditingController();
  final _code2fa = TextEditingController();
  final _nomExact = TextEditingController();
  final _codeExact = TextEditingController();
  final _motifContestation = TextEditingController();
  String? _erreur;
  bool _enCours = false;
  List<Map<String, dynamic>> _transferts = const [];

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  @override
  void dispose() {
    _rechercheDestination.dispose();
    _raisonPrecision.dispose();
    _motDePasse.dispose();
    _code2fa.dispose();
    _nomExact.dispose();
    _codeExact.dispose();
    _motifContestation.dispose();
    super.dispose();
  }

  Future<SuppressionEgliseApercu> _charger() async {
    final api = context.read<AppState>().api;
    final apercu = await api.getCycleEglise();
    _apercu = apercu;
    _vue = switch (apercu.eglise.cycleEtat) {
      'desactivee' => _VueCycle.desactivee,
      'suppression_en_cours' => _VueCycle.grace,
      'suspendue_plateforme' => _VueCycle.suspendue,
      _ => _vue == _VueCycle.parametres ? _VueCycle.parametres : _vue,
    };
    try {
      _transferts = await api.getTransfertsAnnexeCycle();
    } catch (_) {
      _transferts = const [];
    }
    return apercu;
  }

  void _recharger() {
    setState(() {
      _future = _charger();
    });
  }

  Future<void> _action(Future<void> Function() travail) async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await travail();
    } on _AnnulationCycle {
      if (mounted) setState(() => _erreur = null);
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _champ(
    TextEditingController controleur,
    String libelle,
    String aide, {
    bool secret = false,
    int lignes = 1,
    TextInputType? clavier,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            libelle,
            style: const TextStyle(
              color: _encre,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controleur,
            obscureText: secret,
            maxLines: lignes,
            keyboardType: clavier,
            style: const TextStyle(fontSize: 16, color: _encre),
            decoration: InputDecoration(
              hintText: aide,
              constraints: const BoxConstraints(minHeight: 48),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _ligne, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _ligne, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _bleu, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(
    List<(String, String)> choix,
    String? valeur,
    ValueChanged<String> onChoix,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final choixItem in choix)
          ChoiceChip(
            label: Text(choixItem.$2),
            selected: valeur == choixItem.$1,
            onSelected: (_) => onChoix(choixItem.$1),
            selectedColor: _bleu,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: valeur == choixItem.$1 ? Colors.white : _encre,
              fontWeight: FontWeight.w600,
            ),
            side: const BorderSide(color: _ligne, width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          ),
      ],
    );
  }

  Widget _rangeeBoutons(List<Widget> boutons) =>
      Wrap(spacing: 10, runSpacing: 10, children: boutons);

  Widget _erreurWidget() =>
      _erreur == null
          ? const SizedBox.shrink()
          : _EncadreCycle(_erreur!, fond: _rougeDoux, couleur: _rouge);

  Future<void> _demanderIdentite(String titre) async {
    _motDePasse.clear();
    _code2fa.clear();
    final apercu = _apercu!;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AlertDialog(
                  title: Text(titre),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _champ(
                          _motDePasse,
                          'Mot de passe admin',
                          'Votre mot de passe',
                          secret: true,
                        ),
                        if (apercu.doubleAuthentificationActive)
                          _champ(
                            _code2fa,
                            'Code de double authentification',
                            'Code à six chiffres',
                            clavier: TextInputType.number,
                          ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Retour'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Confirmer'),
                    ),
                  ],
                ),
          ),
    );
    if (confirme != true) throw const _AnnulationCycle();
  }

  Widget _vueParametres(SuppressionEgliseApercu apercu) {
    final tutelle = apercu.eglise.parentChurchId != null;
    return _CadreCycle(
      fil: 'Paramètres · Église',
      titre: 'Paramètres de l’église',
      enfants: [
        _CarteEgliseCycle(apercu),
        if (_transferts.isNotEmpty) ...[
          const Text(
            'Transferts annexe à décider',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _encre,
            ),
          ),
          const SizedBox(height: 8),
          for (final transfert in _transferts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _fond,
                border: Border.all(color: _ligne),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${transfert['annexe_nom']} demande votre tutelle.'),
                  const SizedBox(height: 8),
                  _rangeeBoutons([
                    _BoutonCycle(
                      texte:
                          _enCours ? 'Acceptation…' : 'Accepter le transfert',
                      onPressed:
                          _enCours
                              ? null
                              : () => _action(() async {
                                await context
                                    .read<AppState>()
                                    .api
                                    .deciderTransfertAnnexeCycle(
                                      '${transfert['id']}',
                                      accepter: true,
                                    );
                                if (mounted) {
                                  showSuccess(context, 'Transfert accepté.');
                                }
                                _recharger();
                              }),
                    ),
                    _BoutonCycle(
                      texte: _enCours ? 'Refus…' : 'Refuser',
                      fond: Colors.white,
                      couleur: _bleu,
                      bordure: _bleu,
                      onPressed:
                          _enCours
                              ? null
                              : () => _action(() async {
                                await context
                                    .read<AppState>()
                                    .api
                                    .deciderTransfertAnnexeCycle(
                                      '${transfert['id']}',
                                      accepter: false,
                                    );
                                if (mounted) {
                                  showSuccess(context, 'Transfert refusé.');
                                }
                                _recharger();
                              }),
                    ),
                  ]),
                ],
              ),
            ),
        ],
        if (apercu.demandeSuppression?['statut'] == 'proposee') ...[
          const _EncadreCycle(
            'Suppression séparée proposée. Votre admin décide seul.',
            fond: _ambreDoux,
            couleur: _ambre,
          ),
          _rangeeBoutons([
            _BoutonCycle(
              texte: _enCours ? 'Refus…' : 'Refuser la proposition',
              fond: Colors.white,
              couleur: _bleu,
              bordure: _bleu,
              onPressed:
                  _enCours
                      ? null
                      : () => _action(() async {
                        await context
                            .read<AppState>()
                            .api
                            .refuserPropositionSuppression();
                        if (mounted) {
                          showSuccess(context, 'Proposition refusée.');
                        }
                        _recharger();
                      }),
            ),
          ]),
          const SizedBox(height: 12),
        ],
        _EncadreCycle(
          tutelle
              ? 'Autonomie tutelle. Aucun accord de la mère requis. La mère reçoit seulement une notification.'
              : 'Annexes sous tutelle autonomes. La mère ne les supprime plus directement. Chaque tutelle supprime sa propre église.',
          fond: _bleuDoux,
          couleur: _bleuFonce,
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _rougeDoux,
            border: Border.all(color: const Color(0xFFF0B4B4), width: 1.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Zone danger',
                style: TextStyle(
                  color: _rouge,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Désactiver masque l’église sans rien détruire. Supprimer lance un délai de grâce de trente jours.',
                style: TextStyle(
                  color: Color(0xFF6B3434),
                  fontSize: 14.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              _rangeeBoutons([
                _BoutonCycle(
                  texte: 'Désactiver temporairement',
                  fond: Colors.white,
                  couleur: _bleu,
                  bordure: _bleu,
                  onPressed: () => setState(() => _vue = _VueCycle.desactiver),
                ),
                _BoutonCycle(
                  texte: 'Supprimer l’église',
                  fond: _rouge,
                  onPressed: () => setState(() => _vue = _VueCycle.etape1),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vueDesactiver(SuppressionEgliseApercu apercu) {
    return _CadreCycle(
      fil: 'Paramètres · Zone danger',
      titre: 'Désactiver temporairement',
      intro:
          'Église masquée partout. Membres, finances et annexes gardés intacts. Réactivation possible à tout moment par un admin.',
      enfants: [
        _CarteEgliseCycle(apercu),
        const Text(
          'Durée prévue',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        _chips(
          const [
            ('7_jours', '7 jours'),
            ('30_jours', '30 jours'),
            ('sans_date', 'Sans date de retour'),
          ],
          _duree,
          (v) => setState(() => _duree = v),
        ),
        const SizedBox(height: 14),
        const _ListeCycle([
          ('Visible.', 'Non, fiche publique et recherche masquées.'),
          ('Membres.', 'Notifiés, comptes personnels gardés.'),
          ('Abonnement.', 'Inchangé pendant la désactivation.'),
        ]),
        _erreurWidget(),
        _rangeeBoutons([
          _BoutonCycle(
            texte: 'Retour',
            fond: Colors.white,
            couleur: _bleu,
            bordure: _bleu,
            onPressed: () => setState(() => _vue = _VueCycle.parametres),
          ),
          _BoutonCycle(
            texte: _enCours ? 'Désactivation…' : 'Désactiver maintenant',
            onPressed:
                _enCours
                    ? null
                    : () => _action(() async {
                      final api = context.read<AppState>().api;
                      await _demanderIdentite('Désactiver temporairement');
                      await api.desactiverEglise(
                        motDePasse: _motDePasse.text,
                        code2fa: _code2fa.text.isEmpty ? null : _code2fa.text,
                        duree: _duree,
                      );
                      if (mounted) {
                        showSuccess(context, 'Église désactivée.');
                        setState(() => _vue = _VueCycle.desactivee);
                        _recharger();
                      }
                    }),
          ),
        ]),
      ],
    );
  }

  Widget _vueDesactivee(SuppressionEgliseApercu apercu) {
    final duree = switch (apercu.eglise.desactivationDuree) {
      '7_jours' => '7 jours',
      'sans_date' => 'sans date de retour',
      _ => '30 jours',
    };
    return _CadreCycle(
      fil: 'État de l’église',
      titre: 'Église désactivée',
      enfants: [
        _CarteEgliseCycle(apercu, badge: 'Masquée'),
        _EncadreCycle(
          'Rien détruit. Durée prévue : $duree.',
          fond: _vertDoux,
          couleur: _vert,
        ),
        const _ListeCycle([
          ('Fiche publique.', 'Masquée immédiatement.'),
          ('Données.', 'Membres, finances, annexes intacts.'),
          ('Retour.', 'Un admin réactive en un toucher.'),
        ]),
        _erreurWidget(),
        _rangeeBoutons([
          _BoutonCycle(
            texte: _enCours ? 'Réactivation…' : 'Réactiver l’église',
            onPressed:
                _enCours
                    ? null
                    : () => _action(() async {
                      final api = context.read<AppState>().api;
                      await _demanderIdentite('Réactiver l’église');
                      await api.reactiverEglise(
                        motDePasse: _motDePasse.text,
                        code2fa: _code2fa.text.isEmpty ? null : _code2fa.text,
                      );
                      if (mounted) {
                        showSuccess(context, 'Église réactivée.');
                        setState(() => _vue = _VueCycle.parametres);
                        _recharger();
                      }
                    }),
          ),
          _BoutonCycle(
            texte: 'Supprimer plutôt',
            fond: Colors.white,
            couleur: _rouge,
            bordure: _rouge,
            onPressed: () => setState(() => _vue = _VueCycle.etape1),
          ),
        ]),
      ],
    );
  }

  Future<void> _exporter() async {
    if (_exportEnCours) return;
    setState(() {
      _exportEnCours = true;
      _erreur = null;
    });
    try {
      final data = await context.read<AppState>().api.exporterCycleEglise();
      final bytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(data),
      );
      final partage =
          widget.partagerExport != null
              ? await widget.partagerExport!(
                bytes,
                _apercu!.eglise.code,
                _apercu!.eglise.nom,
              )
              : await SharePlus.instance.share(
                ShareParams(
                  files: [
                    XFile.fromData(
                      bytes,
                      name: 'export-eglise-${_apercu!.eglise.code}.json',
                      mimeType: 'application/json',
                    ),
                  ],
                  subject: 'Export église ${_apercu!.eglise.nom}',
                ),
              );
      if (mounted) {
        if (partage.status == ShareResultStatus.dismissed) {
          setState(
            () =>
                _erreur =
                    'Partage annulé. Archive non téléchargée, export non validé.',
          );
        } else {
          setState(() => _exportFait = true);
          showSuccess(context, 'Archive téléchargée.');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _exportEnCours = false);
    }
  }

  Widget _optionAnnexes(String valeur, String titre, String detail) {
    final selectionnee = _actionAnnexes == valeur;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: selectionnee ? _fond : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selectionnee ? _bleu : _ligne, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _actionAnnexes = valeur),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _encre,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _gris,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _vueEtape1(SuppressionEgliseApercu apercu) {
    final plan = '${apercu.abonnement?['plan_code'] ?? 'gratuit'}';
    final fin = _dateCourte(apercu.abonnement?['date_expiration']);
    return _CadreCycle(
      fil: 'Supprimer · Étape 1 sur 4',
      titre: 'Conséquences réelles',
      etape: 1,
      intro: 'Chiffres réels de l’église affichés ici.',
      enfants: [
        _CarteEgliseCycle(apercu),
        LayoutBuilder(
          builder: (context, constraints) {
            final colonnes = constraints.maxWidth >= 640 ? 4 : 2;
            final stats = [
              (_nombre(apercu.chiffre('membres')), 'Membres concernés'),
              (_nombre(apercu.chiffre('annexes')), 'Annexes'),
              (_nombre(apercu.chiffre('factures_legales')), 'Factures légales'),
              ('30 j', 'Délai de grâce'),
            ];
            return GridView.count(
              crossAxisCount: colonnes,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: colonnes == 4 ? 1.35 : 1.7,
              children: [
                for (final stat in stats)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _fond,
                      border: Border.all(color: _ligne),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          stat.$1,
                          style: const TextStyle(
                            fontSize: 22,
                            color: _bleuFonce,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          stat.$2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12.5, color: _gris),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _ListeCycle([
          (
            'Masquée immédiatement.',
            'Fiche publique retirée dès confirmation.',
          ),
          (
            'Finances.',
            'Historique ${_nombre(apercu.chiffre('finances_fcfa'))} FCFA détruit après le délai.',
          ),
          (
            'Abonnement $plan.',
            'Annulé à la fin de la période. Fin $fin. Aucun remboursement promis.',
          ),
          (
            'Factures légales.',
            '${apercu.chiffre('factures_legales')} factures conservées anonymisées selon les règles en vigueur.',
          ),
          (
            'Dernier admin.',
            'Après suppression définitive, plus aucun accès admin.',
          ),
          (
            'Comptes membres.',
            'Comptes personnels gardés. Seul le lien église disparaît.',
          ),
        ]),
        if (apercu.annexes.isNotEmpty) ...[
          Text(
            'Sort des ${apercu.annexes.length} annexes',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          _optionAnnexes(
            'detacher',
            'Détacher les annexes',
            'Chaque annexe devient église autonome. Aucune donnée perdue. Choix recommandé.',
          ),
          _optionAnnexes(
            'transferer',
            'Transférer les annexes',
            'Une autre église mère reprend la tutelle. Accord de la destination requis.',
          ),
          _optionAnnexes(
            'supprimer_separement',
            'Supprimer chaque annexe séparément',
            'Chaque annexe suit son propre parcours. Jamais de cascade silencieuse.',
          ),
          if (_actionAnnexes == 'transferer') ...[
            _champ(
              _rechercheDestination,
              'Église mère destination',
              'Rechercher une église mère',
            ),
            _BoutonCycle(
              texte: _enCours ? 'Recherche…' : 'Rechercher la destination',
              fond: _bleuDoux,
              couleur: _bleuFonce,
              onPressed:
                  _enCours
                      ? null
                      : () => _action(() async {
                        final requete = _rechercheDestination.text.trim();
                        if (requete.isEmpty) {
                          throw const ApiException(
                            'Écrivez le nom ou le code de la destination.',
                          );
                        }
                        final resultats = await context
                            .read<AppState>()
                            .api
                            .rechercherEglises(requete);
                        if (mounted) {
                          setState(() {
                            _destinations = resultats;
                            _erreur =
                                resultats.isEmpty
                                    ? 'Aucune église destination trouvée.'
                                    : null;
                          });
                        }
                      }),
            ),
            const SizedBox(height: 8),
            for (final destination in _destinations)
              Material(
                color: Colors.transparent,
                child: ListTile(
                  title: Text(
                    '${destination['nom'] ?? destination['name'] ?? 'Église'}',
                  ),
                  subtitle: Text('${destination['code'] ?? ''}'),
                  trailing:
                      _destinationId == '${destination['id']}'
                          ? const Icon(Icons.check_circle, color: _bleu)
                          : null,
                  onTap:
                      () => setState(() {
                        _destinationId = '${destination['id']}';
                        _destinationNom =
                            '${destination['nom'] ?? destination['name'] ?? 'Église'}';
                      }),
                ),
              ),
            if (_destinationNom != null)
              _EncadreCycle(
                'Destination choisie : $_destinationNom.',
                fond: _bleuDoux,
                couleur: _bleuFonce,
              ),
          ],
          if (_actionAnnexes == 'supprimer_separement')
            const _EncadreCycle(
              'Chaque annexe recevra sa propre demande. Son admin décidera seul. Rien ne part en silence.',
              fond: _ambreDoux,
              couleur: _ambre,
            ),
        ],
        const Text(
          'Exporter avant de supprimer',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        const Text(
          'Membres, finances, cultes et documents dans une archive téléchargeable.',
        ),
        const SizedBox(height: 8),
        _BoutonCycle(
          texte:
              _exportEnCours
                  ? 'Préparation de l’archive…'
                  : 'Exporter les données',
          fond: _bleuDoux,
          couleur: _bleuFonce,
          pleineLargeur: true,
          onPressed: _exportEnCours ? null : _exporter,
        ),
        if (_exportEnCours)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(
              color: _bleu,
              backgroundColor: _bleuDoux,
            ),
          ),
        if (_exportFait)
          const _EncadreCycle(
            'Archive prête et téléchargée. Export daté gardé dans le journal.',
            fond: _vertDoux,
            couleur: _vert,
          ),
        _erreurWidget(),
        _rangeeBoutons([
          _BoutonCycle(
            texte: 'Retour',
            fond: Colors.white,
            couleur: _bleu,
            bordure: _bleu,
            onPressed: () => setState(() => _vue = _VueCycle.parametres),
          ),
          _BoutonCycle(
            texte: 'Continuer',
            fond: _rouge,
            onPressed: () {
              if (_actionAnnexes == 'transferer' &&
                  apercu.annexes.isNotEmpty &&
                  _destinationId == null) {
                setState(
                  () =>
                      _erreur =
                          'Choisissez l’église mère destination avant de continuer.',
                );
                return;
              }
              if (!_exportFait && !_passageSansExportAverti) {
                setState(() {
                  _passageSansExportAverti = true;
                  _erreur =
                      'Export non fait. Touchez encore Continuer pour passer sans export.';
                });
                return;
              }
              setState(() {
                _erreur = null;
                _vue = _VueCycle.etape2;
              });
            },
          ),
        ]),
      ],
    );
  }

  Widget _vueEtape2(SuppressionEgliseApercu apercu) {
    return _CadreCycle(
      fil: 'Supprimer · Étape 2 sur 4',
      titre: 'Raison facultative',
      etape: 2,
      intro:
          'Réponse libre, jamais bloquante. Elle aide seulement à améliorer le service.',
      enfants: [
        _chips(
          const [
            ('Fermeture définitive', 'Fermeture définitive'),
            ('Fusion avec une autre église', 'Fusion avec une autre église'),
            ('Doublon créé par erreur', 'Doublon créé par erreur'),
            ('Autre raison', 'Autre raison'),
          ],
          _raisonChoix,
          (v) => setState(() => _raisonChoix = _raisonChoix == v ? null : v),
        ),
        const SizedBox(height: 14),
        _champ(
          _raisonPrecision,
          'Précision libre, facultative',
          'Écrivez ici si vous voulez',
          lignes: 3,
        ),
        const _EncadreCycle(
          'Désactiver suffit souvent. La suppression reste annulable pendant trente jours.',
          fond: _bleuDoux,
          couleur: _bleuFonce,
        ),
        _rangeeBoutons([
          _BoutonCycle(
            texte: 'Retour',
            fond: Colors.white,
            couleur: _bleu,
            bordure: _bleu,
            onPressed: () => setState(() => _vue = _VueCycle.etape1),
          ),
          _BoutonCycle(
            texte: 'Désactiver plutôt',
            fond: _bleuDoux,
            couleur: _bleuFonce,
            onPressed: () => setState(() => _vue = _VueCycle.desactiver),
          ),
          _BoutonCycle(
            texte: 'Continuer',
            fond: _rouge,
            onPressed: () => setState(() => _vue = _VueCycle.etape3),
          ),
        ]),
      ],
    );
  }

  Widget _vueEtape3(SuppressionEgliseApercu apercu) {
    return _CadreCycle(
      fil: 'Supprimer · Étape 3 sur 4',
      titre: 'Vérification sécurité',
      etape: 3,
      intro:
          'Seul un admin autorisé peut continuer. Mot de passe et nom exact exigés.',
      enfants: [
        _champ(
          _motDePasse,
          'Mot de passe admin',
          'Votre mot de passe',
          secret: true,
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(
            border: Border.all(color: _ligne),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Double authentification',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Code demandé seulement si active.',
                      style: TextStyle(color: _gris, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color:
                      apercu.doubleAuthentificationActive
                          ? _vertDoux
                          : _ambreDoux,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  apercu.doubleAuthentificationActive ? 'Active' : 'Inactive',
                  style: TextStyle(
                    color: apercu.doubleAuthentificationActive ? _vert : _ambre,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (apercu.doubleAuthentificationActive)
          _champ(
            _code2fa,
            'Code de double authentification',
            'Code à six chiffres',
            clavier: TextInputType.number,
          ),
        _champ(_nomExact, 'Tapez le nom exact de l’église', apercu.eglise.nom),
        _erreurWidget(),
        _rangeeBoutons([
          _BoutonCycle(
            texte: 'Retour',
            fond: Colors.white,
            couleur: _bleu,
            bordure: _bleu,
            onPressed: () => setState(() => _vue = _VueCycle.etape2),
          ),
          _BoutonCycle(
            texte: 'Vérifier',
            fond: _rouge,
            onPressed: () {
              if (_motDePasse.text.isEmpty) {
                setState(() => _erreur = 'Mot de passe incorrect. Réessayez.');
                return;
              }
              if (apercu.doubleAuthentificationActive &&
                  !RegExp(r'^\d{6}$').hasMatch(_code2fa.text.trim())) {
                setState(
                  () => _erreur = 'Code de double authentification incorrect.',
                );
                return;
              }
              if (_nomExact.text.trim() != apercu.eglise.nom) {
                setState(
                  () => _erreur = 'Nom exact attendu : ${apercu.eglise.nom}.',
                );
                return;
              }
              setState(() {
                _erreur = null;
                _vue = _VueCycle.etape4;
              });
            },
          ),
        ]),
      ],
    );
  }

  String get _raisonComplete {
    final morceaux = [
      if (_raisonChoix != null) _raisonChoix!,
      if (_raisonPrecision.text.trim().isNotEmpty) _raisonPrecision.text.trim(),
    ];
    return morceaux.join('. ');
  }

  Widget _vueEtape4(SuppressionEgliseApercu apercu) {
    final annexesTexte =
        apercu.annexes.isEmpty
            ? 'Aucune annexe concernée.'
            : switch (_actionAnnexes) {
              'transferer' =>
                '${apercu.annexes.length} annexes transférées vers ${_destinationNom ?? 'destination'}, accord requis.',
              'supprimer_separement' =>
                '${apercu.annexes.length} annexes traitées séparément, jamais en cascade.',
              _ =>
                '${apercu.annexes.length} annexes détachées, devenues autonomes.',
            };
    return _CadreCycle(
      fil: 'Supprimer · Étape 4 sur 4',
      titre: 'Confirmation finale',
      etape: 4,
      enfants: [
        _CarteEgliseCycle(apercu, badge: 'Masquée dès confirmation'),
        _ListeCycle([
          ('Immédiat.', 'Église masquée, membres et annexes notifiés.'),
          ('Trente jours.', 'Annulation possible par un admin autorisé.'),
          ('Annexes.', annexesTexte),
          (
            'Export.',
            _exportFait
                ? 'Archive téléchargée.'
                : 'Passé sans export, choix tracé.',
          ),
          (
            'Abonnement.',
            'Annulé fin de période, ${_dateCourte(apercu.abonnement?['date_expiration'])}. Aucun remboursement promis.',
          ),
          (
            'Factures.',
            '${apercu.chiffre('factures_legales')} factures conservées anonymisées selon les règles.',
          ),
          if (apercu.eglise.parentChurchId != null)
            ('Mère.', 'Notifiée seulement. Son accord n’est pas requis.'),
        ]),
        _erreurWidget(),
        _rangeeBoutons([
          _BoutonCycle(
            texte: 'Retour',
            fond: Colors.white,
            couleur: _bleu,
            bordure: _bleu,
            onPressed: () => setState(() => _vue = _VueCycle.etape3),
          ),
          _BoutonCycle(
            texte:
                _enCours
                    ? 'Confirmation…'
                    : 'Supprimer définitivement après 30 jours',
            fond: _rouge,
            onPressed:
                _enCours
                    ? null
                    : () => _action(() async {
                      await context
                          .read<AppState>()
                          .api
                          .demanderSuppressionEglise(
                            motDePasse: _motDePasse.text,
                            code2fa:
                                _code2fa.text.isEmpty ? null : _code2fa.text,
                            nomExact: _nomExact.text.trim(),
                            raison:
                                _raisonComplete.isEmpty
                                    ? null
                                    : _raisonComplete,
                            exportFait: _exportFait,
                            annexes: [
                              for (final annexe in apercu.annexes)
                                {
                                  'id': annexe.id,
                                  'action': _actionAnnexes,
                                  if (_actionAnnexes == 'transferer')
                                    'destination_id': _destinationId,
                                },
                            ],
                          );
                      if (mounted) {
                        showSuccess(context, 'Église masquée. Grâce ouverte.');
                        setState(() => _vue = _VueCycle.grace);
                        _recharger();
                      }
                    }),
          ),
        ]),
      ],
    );
  }

  Widget _vueGrace(SuppressionEgliseApercu apercu) {
    final effective = DateTime.tryParse(
      '${apercu.demandeSuppression?['effective_le'] ?? ''}',
    );
    final restants =
        effective == null
            ? 30
            : (effective.difference(DateTime.now()).inHours / 24).ceil().clamp(
              0,
              30,
            );
    final ecoule = 30 - restants;
    return _CadreCycle(
      fil: 'Suppression en cours',
      titre: 'Délai de grâce',
      enfants: [
        _CarteEgliseCycle(apercu, badge: 'Masquée'),
        Text(
          '$restants jours',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 44,
            fontWeight: FontWeight.w800,
            color: _bleuFonce,
          ),
        ),
        const Text(
          'restants avant suppression définitive',
          textAlign: TextAlign.center,
          style: TextStyle(color: _gris),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: ecoule / 30,
          minHeight: 10,
          color: _bleu,
          backgroundColor: _bleuDoux,
          borderRadius: BorderRadius.circular(99),
        ),
        const SizedBox(height: 14),
        const _ListeCycle([
          ('État.', 'Masquée partout, données encore récupérables.'),
          ('Annulation.', 'Admin autorisé seulement, mot de passe requis.'),
          ('Rappels.', 'Admins notifiés aux jours 7, 23 et 29.'),
          (
            'Après le délai.',
            'Suppression définitive, restauration impossible.',
          ),
        ]),
        _erreurWidget(),
        _BoutonCycle(
          texte: _enCours ? 'Annulation…' : 'Annuler la suppression',
          pleineLargeur: true,
          onPressed:
              _enCours
                  ? null
                  : () => _action(() async {
                    final api = context.read<AppState>().api;
                    await _demanderIdentite('Annuler la suppression');
                    await api.annulerSuppressionEglise(
                      motDePasse: _motDePasse.text,
                      code2fa: _code2fa.text.isEmpty ? null : _code2fa.text,
                    );
                    if (mounted) {
                      showSuccess(
                        context,
                        'Suppression annulée. Église restaurée.',
                      );
                      setState(() => _vue = _VueCycle.parametres);
                      _recharger();
                    }
                  }),
        ),
      ],
    );
  }

  Widget _vueSuspendue(SuppressionEgliseApercu apercu) {
    final contestee = apercu.demandeSuppression?['statut'] == 'contestee';
    return _CadreCycle(
      fil: 'État de l’église',
      titre: 'Église suspendue',
      intro:
          'Suspension Plateforme. Motif et audit enregistrés. Contestation ouverte trente jours.',
      enfants: [
        _CarteEgliseCycle(
          apercu,
          badge: contestee ? 'Contestation en cours' : 'Suspendue',
          badgeFond: contestee ? _bleuDoux : _ambreDoux,
          badgeCouleur: contestee ? _bleuFonce : _ambre,
        ),
        if (contestee)
          const _EncadreCycle(
            'Contestation reçue. Examen plateforme en cours. Suppression bloquée pendant l’examen.',
            fond: _bleuDoux,
            couleur: _bleuFonce,
          )
        else ...[
          _champ(
            _motifContestation,
            'Motif de contestation',
            'Faits, preuves, référence du dossier',
            lignes: 3,
          ),
          _BoutonCycle(
            texte: _enCours ? 'Envoi…' : 'Contester la suspension',
            pleineLargeur: true,
            onPressed:
                _enCours
                    ? null
                    : () => _action(() async {
                      if (_motifContestation.text.trim().length < 10) {
                        throw const ApiException(
                          'Motif trop court. Écrivez les faits.',
                        );
                      }
                      await context
                          .read<AppState>()
                          .api
                          .contesterSuspensionEglise(
                            _motifContestation.text.trim(),
                          );
                      if (mounted) {
                        showSuccess(context, 'Contestation reçue.');
                        _recharger();
                      }
                    }),
          ),
        ],
        _erreurWidget(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fond,
      appBar: const AppBarMaquette(title: Text('Paramètres de l’église')),
      body: FutureBuilder<SuppressionEgliseApercu>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              _apercu == null) {
            return const AppLoading();
          }
          if (snapshot.hasError && _apercu == null) {
            return AppError(
              message: messageErreurSimple(snapshot.error!),
              onRetry: _recharger,
            );
          }
          final apercu = snapshot.data ?? _apercu!;
          return switch (_vue) {
            _VueCycle.parametres => _vueParametres(apercu),
            _VueCycle.desactiver => _vueDesactiver(apercu),
            _VueCycle.desactivee => _vueDesactivee(apercu),
            _VueCycle.etape1 => _vueEtape1(apercu),
            _VueCycle.etape2 => _vueEtape2(apercu),
            _VueCycle.etape3 => _vueEtape3(apercu),
            _VueCycle.etape4 => _vueEtape4(apercu),
            _VueCycle.grace => _vueGrace(apercu),
            _VueCycle.suspendue => _vueSuspendue(apercu),
          };
        },
      ),
    );
  }
}

enum ModeSuppressionPlateforme { ordinaire, urgence }

class PlateformeCycleEgliseScreen extends StatefulWidget {
  final String egliseId;
  final String nom;
  final String code;
  final ModeSuppressionPlateforme mode;

  const PlateformeCycleEgliseScreen({
    super.key,
    required this.egliseId,
    required this.nom,
    required this.code,
    this.mode = ModeSuppressionPlateforme.urgence,
  });

  @override
  State<PlateformeCycleEgliseScreen> createState() =>
      _PlateformeCycleEgliseScreenState();
}

class _PlateformeCycleEgliseScreenState
    extends State<PlateformeCycleEgliseScreen> {
  String _typeCas = 'fraude_suspectee';
  final _motif = TextEditingController();
  final _motDePasse = TextEditingController();
  final _code2fa = TextEditingController();
  final _nomExact = TextEditingController();
  final _codeExact = TextEditingController();
  bool _dangerProuve = false;
  bool _enCours = false;
  String? _erreur;
  String? _succes;
  Map<String, dynamic>? _apercuDefinitif;
  String? _destinationRattachement;
  bool _chargementApercu = true;
  bool _courrielReprise = false;

  @override
  void dispose() {
    _motif.dispose();
    _motDePasse.dispose();
    _code2fa.dispose();
    _nomExact.dispose();
    _codeExact.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.mode == ModeSuppressionPlateforme.ordinaire) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _chargerApercu());
    }
  }

  Future<void> _chargerApercu() async {
    try {
      final apercu = await context
          .read<AppState>()
          .api
          .getPlateformeSuppressionDefinitiveApercu(widget.egliseId);
      if (!mounted) return;
      final detail = apercu['suppression_definitive'];
      final destinations =
          detail is Map ? detail['destinations_rattachement'] : null;
      setState(() {
        _apercuDefinitif = apercu;
        _chargementApercu = false;
        if (destinations is List && destinations.isNotEmpty) {
          final premiere = destinations.first;
          if (premiere is Map) {
            _destinationRattachement = premiere['id']?.toString();
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargementApercu = false;
        _erreur = messageErreurSimple(e);
      });
    }
  }

  Future<void> _supprimerDefinitivement() async {
    if (_enCours) return;
    if (_codeExact.text.trim() != widget.code) {
      setState(() => _erreur = 'Code exact attendu : ${widget.code}.');
      return;
    }
    if (_motDePasse.text.isEmpty) {
      setState(() => _erreur = 'Mot de passe incorrect. Réessayez.');
      return;
    }
    final detail = _apercuDefinitif?['suppression_definitive'];
    final rattachements =
        detail is Map
            ? (detail['rattachements_plateforme'] as num?)?.toInt() ?? 0
            : 0;
    if (rattachements > 0 && _destinationRattachement == null) {
      setState(
        () =>
            _erreur =
                'Choisissez une église gardée pour le rattachement Plateforme.',
      );
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
      _succes = null;
    });
    try {
      final resultat = await context
          .read<AppState>()
          .api
          .supprimerDefinitivementPlateforme(
            widget.egliseId,
            motDePasse: _motDePasse.text,
            code2fa: _code2fa.text.isEmpty ? null : _code2fa.text,
            codeExact: _codeExact.text.trim(),
            destinationRattachementId: _destinationRattachement,
          );
      if (!mounted) return;
      setState(() {
        final courriel = resultat['courriel_suppression'] as Map?;
        final courrielTexte = switch (courriel?['statut']) {
          'envoye' => 'Courriel client envoyé avec lien Contester.',
          'partiel' =>
            'Suppression programmée. Courriel partiellement envoyé, reprise enregistrée.',
          'echec' =>
            'Suppression programmée. Courriel en échec, reprise enregistrée.',
          _ => 'Suppression programmée. Courriel en attente de reprise.',
        };
        _courrielReprise = courriel?['reprise'] == true;
        _succes =
            'Suppression programmée. Compte masqué, données gardées 30 jours. Purge le ${resultat['effective_le'] ?? ''} sans contestation. $courrielTexte';
      });
      showSuccess(context, _succes!);
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _reprendreCourriel() async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final resultat =
          await context
              .read<AppState>()
              .api
              .reprendreCourrielsSuppressionPlateforme();
      final courriel = resultat['courriel_suppression'] as Map?;
      if (!mounted) return;
      setState(() {
        _courrielReprise = courriel?['reprise'] == true;
        _succes =
            _courrielReprise
                ? 'Courriel encore en échec. Reprise enregistrée.'
                : 'Courriel de suppression envoyé.';
      });
      showSuccess(context, _succes!);
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _executer(String action) async {
    if (_enCours) return;
    if (_motif.text.trim().length < 10) {
      setState(
        () =>
            _erreur = 'Motif trop court. Écrivez les faits avant toute action.',
      );
      return;
    }
    if (_motDePasse.text.isEmpty) {
      setState(() => _erreur = 'Mot de passe incorrect. Réessayez.');
      return;
    }
    if (action == 'suppression' && _nomExact.text.trim() != widget.nom) {
      setState(() => _erreur = 'Nom exact attendu : ${widget.nom}.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
      _succes = null;
    });
    try {
      final resultat = await context.read<AppState>().api.plateformeCycleEglise(
        widget.egliseId,
        action,
        motDePasse: _motDePasse.text,
        code2fa: _code2fa.text.isEmpty ? null : _code2fa.text,
        motif: _motif.text.trim(),
        typeCas: _typeCas,
        dangerProuve: _dangerProuve,
        nomExact: _nomExact.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _succes = switch (action) {
          'suspendre' =>
            'Église suspendue immédiatement. Motif et audit enregistrés. Contestation ouverte trente jours.',
          'suppression' =>
            resultat['executee'] == true
                ? 'Suppression plateforme exécutée. Motif, audit et contestation gardés au journal.'
                : 'Suppression plateforme en grâce de 30 jours. Motif et audit enregistrés.',
          _ => 'Église réactivée. Motif et audit enregistrés.',
        };
      });
      showSuccess(context, _succes!);
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _deciderContestation(String decision) async {
    if (_enCours) return;
    if (_motif.text.trim().length < 10) {
      setState(
        () =>
            _erreur = 'Motif trop court. Écrivez les faits avant toute action.',
      );
      return;
    }
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.plateformeDecisionContestation(
        widget.egliseId,
        decision: decision,
        motif: _motif.text.trim(),
      );
      if (mounted) {
        setState(() {
          _succes =
              decision == 'acceptee'
                  ? 'Contestation acceptée. Église restaurée.'
                  : 'Contestation refusée. Grâce de suppression en cours.';
          _erreur = null;
        });
        showSuccess(context, _succes!);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordinaire = widget.mode == ModeSuppressionPlateforme.ordinaire;
    return Scaffold(
      backgroundColor: _fond,
      appBar: AppBarMaquette(
        title: Text(
          ordinaire ? 'Suppression ordinaire' : 'Suppression urgence fraude',
        ),
      ),
      body: _CadreCycle(
        fil: ordinaire ? 'Plateforme · Suppression' : 'Plateforme · Urgence',
        titre:
            ordinaire ? 'Suppression ordinaire' : 'Suppression urgence fraude',
        intro:
            ordinaire
                ? 'Compte masqué immédiatement. Données gardées 30 jours, contestation possible.'
                : 'Réservé aux cas graves. Motif obligatoire, audit complet, contestation possible.',
        enfants: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _ligne),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _bleu,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    widget.nom.isEmpty
                        ? 'É'
                        : widget.nom.characters.first.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.nom,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        widget.code,
                        style: const TextStyle(color: _gris, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!ordinaire) ...[
            const Text(
              'Type de cas',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _typeCas,
              decoration: InputDecoration(
                constraints: const BoxConstraints(minHeight: 48),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'fraude_suspectee',
                  child: Text('Fraude suspectée'),
                ),
                DropdownMenuItem(
                  value: 'usurpation_identite',
                  child: Text('Usurpation d’identité'),
                ),
                DropdownMenuItem(
                  value: 'abus_grave',
                  child: Text('Abus grave signalé'),
                ),
                DropdownMenuItem(
                  value: 'ordre_legal',
                  child: Text('Ordre légal reçu'),
                ),
              ],
              onChanged: (v) => setState(() => _typeCas = v ?? _typeCas),
            ),
            const SizedBox(height: 12),
            _ChampPlateforme(
              controleur: _motif,
              libelle: 'Motif écrit, obligatoire',
              aide: 'Faits constatés, preuves, référence du dossier',
              lignes: 3,
            ),
          ],
          _ChampPlateforme(
            controleur: _motDePasse,
            libelle: 'Mot de passe admin',
            aide: 'Votre mot de passe',
            secret: true,
          ),
          _ChampPlateforme(
            controleur: _code2fa,
            libelle: 'Code de double authentification',
            aide: 'Code à six chiffres si active',
            clavier: TextInputType.number,
          ),
          if (!ordinaire)
            _ChampPlateforme(
              controleur: _nomExact,
              libelle: 'Tapez le nom exact de l’église',
              aide: widget.nom,
            ),
          if (ordinaire) ...[
            const SizedBox(height: 6),
            if (_chargementApercu)
              const _EncadreCycle(
                'Chargement des conséquences…',
                fond: _bleuDoux,
                couleur: _bleuFonce,
              )
            else if (_apercuDefinitif != null)
              _EncadreCycle(
                'Purge au jour 31 sans contestation. '
                '${(_apercuDefinitif!['chiffres'] as Map?)?['membres'] ?? 0} membres, '
                '${(_apercuDefinitif!['chiffres'] as Map?)?['annexes'] ?? 0} annexes détachées, '
                '${(_apercuDefinitif!['chiffres'] as Map?)?['factures_legales'] ?? 0} factures anonymisées. '
                'Comptes personnels gardés.',
                fond: _rougeDoux,
                couleur: _rouge,
              ),
            if ((_apercuDefinitif?['suppression_definitive']
                    as Map?)?['destinations_rattachement']
                is List)
              DropdownButtonFormField<String>(
                initialValue: _destinationRattachement,
                decoration: const InputDecoration(
                  labelText: 'Église gardée du rattachement Plateforme',
                  constraints: BoxConstraints(minHeight: 48),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                ),
                items: [
                  for (final destination
                      in ((_apercuDefinitif!['suppression_definitive']
                                  as Map)['destinations_rattachement']
                              as List)
                          .whereType<Map>())
                    DropdownMenuItem<String>(
                      value: destination['id']?.toString(),
                      child: Text(
                        '${destination['nom']} · ${destination['code']}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _destinationRattachement = v),
              ),
            const SizedBox(height: 12),
            _ChampPlateforme(
              controleur: _codeExact,
              libelle: 'Tapez le code exact de l’église',
              aide: widget.code,
            ),
            _BoutonCycle(
              texte: _enCours ? 'Programmation…' : 'Programmer la suppression',
              fond: _rouge,
              onPressed: _enCours ? null : _supprimerDefinitivement,
            ),
          ],
          if (!ordinaire) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Danger prouvé',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Suppression immédiate seulement si danger prouvé.',
                        style: TextStyle(color: _gris, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _dangerProuve,
                  activeThumbColor: Colors.white,
                  activeTrackColor: _rouge,
                  onChanged: (v) => setState(() => _dangerProuve = v),
                ),
              ],
            ),
          ],
          if (_erreur != null)
            _EncadreCycle(_erreur!, fond: _rougeDoux, couleur: _rouge),
          if (_succes != null)
            _EncadreCycle(_succes!, fond: _vertDoux, couleur: _vert),
          if (ordinaire && _courrielReprise)
            _BoutonCycle(
              texte: _enCours ? 'Reprise courriel…' : 'Reprendre le courriel',
              onPressed: _enCours ? null : _reprendreCourriel,
            ),
          if (!ordinaire) ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _BoutonCycle(
                  texte: _enCours ? 'Suspension…' : 'Suspendre immédiatement',
                  onPressed: _enCours ? null : () => _executer('suspendre'),
                ),
                _BoutonCycle(
                  texte: _enCours ? 'Réactivation…' : 'Réactiver',
                  fond: _bleuDoux,
                  couleur: _bleuFonce,
                  onPressed: _enCours ? null : () => _executer('reactiver'),
                ),
                _BoutonCycle(
                  texte: _enCours ? 'Suppression…' : 'Supprimer après examen',
                  fond: _rouge,
                  onPressed: _enCours ? null : () => _executer('suppression'),
                ),
                _BoutonCycle(
                  texte: _enCours ? 'Décision…' : 'Accepter contestation',
                  fond: Colors.white,
                  couleur: _bleu,
                  bordure: _bleu,
                  onPressed:
                      _enCours ? null : () => _deciderContestation('acceptee'),
                ),
                _BoutonCycle(
                  texte: _enCours ? 'Décision…' : 'Refuser contestation',
                  fond: Colors.white,
                  couleur: _rouge,
                  bordure: _rouge,
                  onPressed:
                      _enCours ? null : () => _deciderContestation('refusee'),
                ),
              ],
            ),
            const _EncadreCycle(
              'La plateforme ne supprime jamais sans motif. Chaque geste part dans l’audit.',
              fond: _bleuDoux,
              couleur: _bleuFonce,
            ),
          ],
        ],
      ),
    );
  }
}

class _ChampPlateforme extends StatelessWidget {
  final TextEditingController controleur;
  final String libelle;
  final String aide;
  final bool secret;
  final int lignes;
  final TextInputType? clavier;

  const _ChampPlateforme({
    required this.controleur,
    required this.libelle,
    required this.aide,
    this.secret = false,
    this.lignes = 1,
    this.clavier,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controleur,
          obscureText: secret,
          maxLines: lignes,
          keyboardType: clavier,
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            hintText: aide,
            constraints: const BoxConstraints(minHeight: 48),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    ),
  );
}

class ContestationSuppressionScreen extends StatefulWidget {
  final String token;
  const ContestationSuppressionScreen({super.key, required this.token});
  @override
  State<ContestationSuppressionScreen> createState() =>
      _ContestationSuppressionScreenState();
}

class _ContestationSuppressionScreenState
    extends State<ContestationSuppressionScreen> {
  final _motif = TextEditingController();
  Map<String, dynamic>? _info;
  String? _erreur;
  String? _succes;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final info = await context
          .read<AppState>()
          .api
          .getContestationSuppression(widget.token);
      if (mounted) setState(() => _info = info);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    }
  }

  Future<void> _contester() async {
    if (_motif.text.trim().length < 10) {
      setState(() => _erreur = 'Motif trop court. Écrivez les faits.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().api.contesterSuppressionLien(
        widget.token,
        _motif.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _succes = 'Contestation reçue. Purge suspendue pendant examen.';
        _info = {...?_info, 'statut': 'contestee'};
      });
      showSuccess(context, _succes!);
    } catch (e) {
      if (mounted) {
        setState(() => _erreur = messageErreurSimple(e));
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contestee = _info?['statut'] == 'contestee';
    return Scaffold(
      backgroundColor: _fond,
      appBar: const AppBarMaquette(title: Text('Contester la suppression')),
      body: _CadreCycle(
        fil: 'e-System Church',
        titre: 'Contester la suppression',
        intro: 'La contestation suspend la purge pendant examen Plateforme.',
        enfants: [
          if (_info == null && _erreur == null)
            const _EncadreCycle(
              'Chargement…',
              fond: _bleuDoux,
              couleur: _bleuFonce,
            ),
          if (_info != null)
            _EncadreCycle(
              '${_info!['nom']} (${_info!['code']}). '
              'Purge prévue le ${_info!['effective_le']} sans contestation.',
              fond: _rougeDoux,
              couleur: _rouge,
            ),
          if (!contestee) ...[
            _ChampPlateforme(
              controleur: _motif,
              libelle: 'Motif de contestation',
              aide: 'Faits précis et preuves',
              lignes: 4,
            ),
            _BoutonCycle(
              texte: _enCours ? 'Envoi…' : 'Contester',
              fond: _rouge,
              onPressed: _enCours ? null : _contester,
            ),
          ],
          if (_erreur != null)
            _EncadreCycle(_erreur!, fond: _rougeDoux, couleur: _rouge),
          if (_succes != null || contestee)
            _EncadreCycle(
              _succes ?? 'Contestation reçue. Purge suspendue pendant examen.',
              fond: _vertDoux,
              couleur: _vert,
            ),
        ],
      ),
    );
  }
}
