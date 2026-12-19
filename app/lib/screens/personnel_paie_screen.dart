import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'personnel_complements_screen.dart';

/// Personnel et paie : pasteurs déclarés et payés par l'église.
/// Employé, prestataire ou bénévole. Contrat, salaire, avantages et
/// retenues déclarés par l'église, aucun taux inventé. Paie payée
/// reliée Finances et caisse, bulletin PDF, déclarations par pays.
/// Même écran téléphone et logiciel, même compte, données synchronisées.
/// Accès confidentiel : admin et trésorier, serveur seul juge.
class PersonnelPaieScreen extends StatefulWidget {
  const PersonnelPaieScreen({super.key, this.embarque = false});

  /// Vrai dans le logiciel : pas de barre d'application.
  final bool embarque;

  @override
  State<PersonnelPaieScreen> createState() => _PersonnelPaieScreenState();
}

const _libellesStatut = {
  'employe': 'Employé',
  'prestataire': 'Prestataire',
  'benevole': 'Bénévole',
};
const _libellesPaie = {
  'brouillon': 'Brouillon',
  'validee': 'Validée',
  'payee': 'Payée',
  'annulee': 'Annulée',
};
const _libellesDeclaration = {
  'a_preparer': 'À préparer',
  'preparee': 'Préparée',
  'deposee': 'Déposée',
};
const _canaux = [
  ('virement', 'Virement'),
  ('especes', 'Espèces'),
  ('wave', 'Wave'),
  ('orange_money', 'Orange Money'),
  ('mtn_momo', 'MTN MoMo'),
  ('cheque', 'Chèque'),
];

String _montant(Object? v, [Object? devise]) {
  final n = (v as num?)?.toInt() ?? 0;
  final s = n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]} ',
  );
  return '$s ${devise ?? 'FCFA'}';
}

String _periodeActuelle() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

String _periodeDecalee(String periode, int mois) {
  final p = periode.split('-');
  var total = int.parse(p[0]) * 12 + int.parse(p[1]) - 1 + mois;
  final annee = total ~/ 12;
  final mois2 = total % 12 + 1;
  return '$annee-${mois2.toString().padLeft(2, '0')}';
}

/// Champ de dialogue : étiquette au-dessus, jamais flottante sur le champ.
Widget _champDialogue(
  TextEditingController controleur,
  String etiquette, {
  String? indice,
  TextInputType? clavier,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        etiquette,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: controleur,
        keyboardType: clavier,
        decoration: InputDecoration(hintText: indice),
      ),
    ],
  );
}

/// Choix lisibles : pastilles qui passent à la ligne, mots jamais cassés.
Widget _choixDialogue<T>(
  List<(T, String)> options,
  T selection,
  ValueChanged<T> onChanged,
) {
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: ChoiceChip(
            label: Text(option.$2, maxLines: 1, softWrap: false),
            selected: selection == option.$1,
            showCheckmark: false,
            labelStyle: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color:
                  selection == option.$1
                      ? PaletteEsc.blanc
                      : PaletteEsc.texte,
            ),
            selectedColor: PaletteEsc.bleu,
            backgroundColor: PaletteEsc.surface,
            side: const BorderSide(color: PaletteEsc.ligne),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onSelected: (_) => onChanged(option.$1),
          ),
        ),
    ],
  );
}

/// Largeur dialogue adaptée téléphone et logiciel.
double _largeurDialogue(BuildContext context) {
  final largeur = MediaQuery.sizeOf(context).width - 64;
  return largeur > 520 ? 520 : largeur;
}

class _PersonnelPaieScreenState extends State<PersonnelPaieScreen> {
  String _periode = _periodeActuelle();
  int _segment = 0;
  bool _chargement = true;
  String? _erreur;
  Map<String, dynamic> _resume = {};
  List<Map<String, dynamic>> _personnel = [];
  List<Map<String, dynamic>> _paies = [];
  List<Map<String, dynamic>> _declarations = [];
  final _recherche = TextEditingController();

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    final api = context.read<AppState>().api;
    try {
      final resultats = await Future.wait([
        api.resumePersonnel(periode: _periode),
        api.listePersonnel(q: _recherche.text),
        api.listePaiesPersonnel(periode: _periode),
        api.listeDeclarationsPersonnel(annee: _periode.substring(0, 4)),
      ]);
      if (!mounted) return;
      setState(() {
        _resume = resultats[0] as Map<String, dynamic>;
        _personnel = resultats[1] as List<Map<String, dynamic>>;
        _paies = resultats[2] as List<Map<String, dynamic>>;
        _declarations = resultats[3] as List<Map<String, dynamic>>;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = '$e';
      });
    }
  }

  Future<void> _action(Future<void> Function() fn, String succes) async {
    try {
      await fn();
      if (!mounted) return;
      showSuccess(context, succes);
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _chiffre(String libelle, String valeur) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PaletteEsc.ligne),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valeur,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _petitBouton(
    String libelle,
    VoidCallback? onTap, {
    bool plein = false,
  }) {
    final style =
        plein
            ? FilledButton.styleFrom(
              backgroundColor: PaletteEsc.bleu,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            )
            : OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            );
    return plein
        ? FilledButton(onPressed: onTap, style: style, child: Text(libelle))
        : OutlinedButton(onPressed: onTap, style: style, child: Text(libelle));
  }

  @override
  Widget build(BuildContext context) {
    final contenu =
        _chargement
            ? const Center(
              child: CircularProgressIndicator(color: PaletteEsc.bleu),
            )
            : _erreur != null
            ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(_erreur!, style: const TextStyle(color: PaletteEsc.rouge)),
                const SizedBox(height: 12),
                _petitBouton('Réessayer', _charger, plein: true),
              ],
            )
            : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              children: [
                if (widget.embarque) ...[
                  const Text(
                    'Personnel et paie',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Mois précédent',
                      onPressed: () {
                        _periode = _periodeDecalee(_periode, -1);
                        _charger();
                      },
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        'Période $_periode',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mois suivant',
                      onPressed: () {
                        _periode = _periodeDecalee(_periode, 1);
                        _charger();
                      },
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _chiffre('Effectif', '${_resume['effectif'] ?? 0}'),
                    const SizedBox(width: 8),
                    _chiffre(
                      'Masse nette',
                      _montant(_resume['masse_nette_fcfa']),
                    ),
                    const SizedBox(width: 8),
                    _chiffre('À payer', _montant(_resume['a_payer_fcfa'])),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      label: Text('Personnel', style: TextStyle(fontSize: 13)),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('Paies', style: TextStyle(fontSize: 13)),
                    ),
                    ButtonSegment(
                      value: 2,
                      label: Text(
                        'Déclarations',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                  selected: {_segment},
                  onSelectionChanged: (s) => setState(() => _segment = s.first),
                ),
                const SizedBox(height: 12),
                const PersonnelComplementsEntree(),
                const SizedBox(height: 12),
                if (_segment == 0) ..._ongletPersonnel(),
                if (_segment == 1) ..._ongletPaies(),
                if (_segment == 2) ..._ongletDeclarations(),
              ],
            );
    if (widget.embarque) {
      return Material(color: PaletteEsc.surface, child: contenu);
    }
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Personnel et paie')),
      body: contenu,
    );
  }

  List<Widget> _ongletPersonnel() {
    return [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _recherche,
              decoration: const InputDecoration(
                hintText: 'Rechercher',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onSubmitted: (_) => _charger(),
            ),
          ),
          const SizedBox(width: 8),
          _petitBouton('Ajouter', _ajouterPersonnel, plein: true),
        ],
      ),
      const SizedBox(height: 12),
      if (_personnel.isEmpty)
        const Text(
          'Aucun personnel déclaré.',
          style: TextStyle(color: PaletteEsc.texteSecondaire),
        ),
      for (final p in _personnel)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            minTileHeight: 64,
            leading: const CircleAvatar(
              backgroundColor: PaletteEsc.bleuPale,
              child: Icon(Icons.badge_outlined, color: PaletteEsc.bleu),
            ),
            title: Text(
              '${p['nom']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${p['fonction']} · ${_libellesStatut[p['statut_contrat']] ?? p['statut_contrat']}'
              '${p['contrat_actif_id'] == null ? ' · Sans contrat' : ' · ${_montant(p['contrat_salaire_brut_fcfa'], p['contrat_devise'])}'}',
              maxLines: 2,
            ),
            trailing:
                p['actif'] == true
                    ? const Icon(Icons.chevron_right)
                    : const Text('Inactif'),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _DetailPersonnelScreen(id: '${p['id']}'),
                ),
              );
              if (mounted) _charger();
            },
          ),
        ),
    ];
  }

  List<Widget> _ongletPaies() {
    final api = context.read<AppState>().api;
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '${_paies.length} paie(s) · ${_resume['paies_payees'] ?? 0} payée(s)',
              style: const TextStyle(color: PaletteEsc.texteSecondaire),
            ),
          ),
          _petitBouton(
            'Générer les paies',
            () => _action(() async {
              final r = await api.genererPaiesPersonnel(_periode);
              if (mounted && (r['creees'] as num? ?? 0) == 0) {
                showSuccess(context, 'Aucune nouvelle paie, déjà générées.');
              }
            }, 'Paies générées.'),
            plein: true,
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_paies.isEmpty)
        const Text(
          'Aucune paie cette période.',
          style: TextStyle(color: PaletteEsc.texteSecondaire),
        ),
      for (final pa in _paies)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${pa['personnel_nom']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      _montant(pa['net_a_payer_fcfa'], pa['devise']),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Brut ${_montant(pa['salaire_brut_fcfa'], pa['devise'])}'
                  ' · Avantages ${_montant(pa['total_avantages_fcfa'], pa['devise'])}'
                  ' · Retenues ${_montant(pa['total_retenues_fcfa'], pa['devise'])}'
                  ' · ${_libellesPaie[pa['statut']] ?? pa['statut']}'
                  '${pa['bulletin_numero'] == null ? '' : ' · ${pa['bulletin_numero']}'}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (pa['statut'] == 'brouillon') ...[
                      _petitBouton(
                        'Valider',
                        () => _action(
                          () async => api.validerPaiePersonnel('${pa['id']}'),
                          'Paie validée.',
                        ),
                        plein: true,
                      ),
                      _petitBouton(
                        'Annuler',
                        () => _action(
                          () async => api.annulerPaiePersonnel('${pa['id']}'),
                          'Paie annulée.',
                        ),
                      ),
                    ],
                    if (pa['statut'] == 'validee') ...[
                      _petitBouton('Payer', () => _payer(pa), plein: true),
                      _petitBouton(
                        'Annuler',
                        () => _action(
                          () async => api.annulerPaiePersonnel('${pa['id']}'),
                          'Paie annulée.',
                        ),
                      ),
                    ],
                    if (pa['statut'] == 'payee')
                      _petitBouton('Bulletin PDF', () => _bulletin(pa)),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _ongletDeclarations() {
    final api = context.read<AppState>().api;
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '${_resume['declarations_a_preparer'] ?? 0} à préparer',
              style: const TextStyle(color: PaletteEsc.texteSecondaire),
            ),
          ),
          _petitBouton('Ajouter', _ajouterDeclaration, plein: true),
        ],
      ),
      const SizedBox(height: 12),
      if (_declarations.isEmpty)
        const Text(
          'Aucune déclaration cette année.',
          style: TextStyle(color: PaletteEsc.texteSecondaire),
        ),
      for (final d in _declarations)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${d['type_declaration']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${d['periode']} · ${d['pays']} · ${_libellesDeclaration[d['statut']] ?? d['statut']}'
                  '${d['date_limite'] == null ? '' : ' · Limite ${'${d['date_limite']}'.substring(0, 10)}'}'
                  '${d['reference'] == null ? '' : ' · ${d['reference']}'}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                if (d['totaux'] is Map) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Net ${_montant((d['totaux'] as Map)['masse_nette_fcfa'])}'
                    ' · Retenues ${_montant((d['totaux'] as Map)['total_retenues_fcfa'])}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (d['statut'] == 'a_preparer')
                      _petitBouton(
                        'Marquer préparée',
                        () => _action(
                          () async => api.corrigerDeclarationPersonnel(
                            '${d['id']}',
                            {'statut': 'preparee'},
                          ),
                          'Déclaration préparée.',
                        ),
                        plein: true,
                      ),
                    if (d['statut'] == 'preparee')
                      _petitBouton(
                        'Marquer déposée',
                        () => _action(
                          () async => api.corrigerDeclarationPersonnel(
                            '${d['id']}',
                            {'statut': 'deposee'},
                          ),
                          'Déclaration déposée.',
                        ),
                        plein: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> _payer(Map<String, dynamic> pa) async {
    final api = context.read<AppState>().api;
    final mode = await showModalBottomSheet<String>(
      context: context,
      builder:
          (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    'Mode de paiement',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                for (final c in _canaux)
                  ListTile(
                    minTileHeight: 52,
                    title: Text(c.$2),
                    onTap: () => Navigator.of(sheet).pop(c.$1),
                  ),
              ],
            ),
          ),
    );
    if (mode == null || !mounted) return;
    await _action(
      () async => api.payerPaiePersonnel('${pa['id']}', modePaiement: mode),
      'Paie payée, Finances à jour.',
    );
  }

  Future<void> _bulletin(Map<String, dynamic> pa) async {
    final api = context.read<AppState>().api;
    try {
      final bytes = await api.telechargerBulletinPaie('${pa['id']}');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: 'bulletin-${pa['bulletin_numero']}.pdf',
              mimeType: 'application/pdf',
            ),
          ],
          subject: 'Bulletin de paie ${pa['bulletin_numero']}',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ajouterPersonnel() async {
    final api = context.read<AppState>().api;
    final nom = TextEditingController();
    final fonction = TextEditingController(text: 'Pasteur');
    final pays = TextEditingController();
    var statut = 'employe';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => StatefulBuilder(
            builder:
                (dialog, setLocal) => AlertDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  title: const Text('Ajouter au personnel'),
                  content: SizedBox(
                    width: _largeurDialogue(dialog),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _champDialogue(nom, 'Nom', indice: 'Nom complet'),
                          const SizedBox(height: 14),
                          _champDialogue(fonction, 'Fonction'),
                          const SizedBox(height: 16),
                          const Text(
                            'Statut',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _choixDialogue<String>(
                            const [
                              ('employe', 'Employé'),
                              ('prestataire', 'Prestataire'),
                              ('benevole', 'Bénévole'),
                            ],
                            statut,
                            (s) => setLocal(() => statut = s),
                          ),
                          const SizedBox(height: 16),
                          _champDialogue(pays, 'Pays de déclaration'),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialog).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialog).pop(true),
                      child: const Text('Ajouter'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.creerPersonnel({
        'nom': nom.text.trim(),
        'fonction': fonction.text.trim(),
        'statut_contrat': statut,
        if (pays.text.trim().isNotEmpty) 'pays': pays.text.trim(),
      }),
      'Personnel ajouté.',
    );
  }

  Future<void> _ajouterDeclaration() async {
    final api = context.read<AppState>().api;
    final type = TextEditingController(text: 'Déclaration mensuelle personnel');
    final pays = TextEditingController();
    final limite = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            title: Text('Déclaration $_periode'),
            content: SizedBox(
              width: _largeurDialogue(dialog),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _champDialogue(type, 'Type'),
                    const SizedBox(height: 14),
                    _champDialogue(
                      pays,
                      'Pays',
                      indice: 'Vide = pays église',
                    ),
                    const SizedBox(height: 14),
                    _champDialogue(
                      limite,
                      'Date limite',
                      indice: 'AAAA-MM-JJ',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: const Text('Créer'),
              ),
            ],
          ),
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.creerDeclarationPersonnel({
        'periode': _periode,
        'type_declaration': type.text.trim(),
        if (pays.text.trim().isNotEmpty) 'pays': pays.text.trim(),
        if (limite.text.trim().isNotEmpty) 'date_limite': limite.text.trim(),
      }),
      'Déclaration créée.',
    );
  }
}

/// Détail personnel : contrats, paies, bulletin.
class _DetailPersonnelScreen extends StatefulWidget {
  const _DetailPersonnelScreen({required this.id});
  final String id;

  @override
  State<_DetailPersonnelScreen> createState() => _DetailPersonnelScreenState();
}

class _DetailPersonnelScreenState extends State<_DetailPersonnelScreen> {
  Map<String, dynamic>? _detail;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final d = await context.read<AppState>().api.detailPersonnel(widget.id);
      if (mounted) setState(() => _detail = d);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Future<void> _action(Future<void> Function() fn, String succes) async {
    try {
      await fn();
      if (!mounted) return;
      showSuccess(context, succes);
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(title: Text('${d?['nom'] ?? 'Personnel'}')),
      body:
          d == null
              ? Center(
                child:
                    _erreur == null
                        ? const CircularProgressIndicator(
                          color: PaletteEsc.bleu,
                        )
                        : Text(_erreur!),
              )
              : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                children: [
                  Text(
                    '${d['fonction']} · ${_libellesStatut[d['statut_contrat']] ?? d['statut_contrat']}'
                    '${d['pays'] == null ? '' : ' · ${d['pays']}'}',
                    style: const TextStyle(color: PaletteEsc.texteSecondaire),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Contrats',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: _ajouterContrat,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Nouveau contrat'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final c in (d['contrats'] as List? ?? []))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${c['type_contrat']} · ${c['statut']} · '
                              '${_montant(c['salaire_brut_fcfa'], c['devise'])}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Début ${'${c['date_debut']}'.substring(0, 10)}'
                              '${c['date_fin'] == null ? '' : ' · Fin ${'${c['date_fin']}'.substring(0, 10)}'}'
                              ' · ${c['periodicite']}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                            for (final l in (c['avantages'] as List? ?? []))
                              Text(
                                'Avantage ${l['libelle']} · ${_montant(l['montant'], c['devise'])}',
                              ),
                            for (final l in (c['retenues'] as List? ?? []))
                              Text(
                                'Retenue déclarée ${l['libelle']} · ${_montant(l['montant'], c['devise'])}',
                              ),
                            if (c['statut'] == 'actif') ...[
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed:
                                    () => _action(
                                      () async => context
                                          .read<AppState>()
                                          .api
                                          .corrigerContratPersonnel(
                                            '${c['id']}',
                                            {'statut': 'termine'},
                                          ),
                                      'Contrat terminé.',
                                    ),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                ),
                                child: const Text('Terminer le contrat'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Paies',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  if ((d['paies'] as List? ?? []).isEmpty)
                    const Text(
                      'Aucune paie.',
                      style: TextStyle(color: PaletteEsc.texteSecondaire),
                    ),
                  for (final pa in (d['paies'] as List? ?? []))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        minTileHeight: 56,
                        title: Text(
                          '${pa['periode']} · ${_montant(pa['net_a_payer_fcfa'], pa['devise'])}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${_libellesPaie[pa['statut']] ?? pa['statut']}'
                          '${pa['bulletin_numero'] == null ? '' : ' · ${pa['bulletin_numero']}'}',
                        ),
                      ),
                    ),
                ],
              ),
    );
  }

  Future<void> _ajouterContrat() async {
    final api = context.read<AppState>().api;
    final salaire = TextEditingController(text: '0');
    final debut = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final fin = TextEditingController();
    var type = 'cdi';
    final avantages = <(TextEditingController, TextEditingController)>[];
    final retenues = <(TextEditingController, TextEditingController)>[];
    Widget lignes(
      String titre,
      List<(TextEditingController, TextEditingController)> liste,
      StateSetter setLocal,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed:
                    () => setLocal(
                      () => liste.add((
                        TextEditingController(),
                        TextEditingController(),
                      )),
                    ),
                child: const Text('Ajouter ligne'),
              ),
            ],
          ),
          for (final l in liste) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _champDialogue(l.$1, 'Libellé')),
                const SizedBox(width: 8),
                SizedBox(
                  width: 110,
                  child: _champDialogue(
                    l.$2,
                    'Montant',
                    clavier: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      );
    }

    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialog) => StatefulBuilder(
            builder:
                (dialog, setLocal) => AlertDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  title: const Text('Nouveau contrat'),
                  content: SizedBox(
                    width: _largeurDialogue(dialog),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Type de contrat',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _choixDialogue<String>(
                            const [
                              ('cdi', 'CDI'),
                              ('cdd', 'CDD'),
                              ('prestation', 'Prestation'),
                              ('benevolat', 'Bénévolat'),
                            ],
                            type,
                            (s) => setLocal(() => type = s),
                          ),
                          const SizedBox(height: 16),
                          _champDialogue(
                            salaire,
                            'Salaire brut FCFA',
                            clavier: TextInputType.number,
                          ),
                          const SizedBox(height: 14),
                          _champDialogue(
                            debut,
                            'Début',
                            indice: 'AAAA-MM-JJ',
                          ),
                          const SizedBox(height: 14),
                          _champDialogue(
                            fin,
                            'Fin, facultatif',
                            indice: 'AAAA-MM-JJ',
                          ),
                          const SizedBox(height: 16),
                          lignes('Avantages déclarés', avantages, setLocal),
                          lignes('Retenues déclarées', retenues, setLocal),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialog).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialog).pop(true),
                      child: const Text('Créer'),
                    ),
                  ],
                ),
          ),
    );
    if (ok != true || !mounted) return;
    List<Map<String, dynamic>> convertir(
      List<(TextEditingController, TextEditingController)> liste,
    ) => [
      for (final l in liste)
        if (l.$1.text.trim().isNotEmpty)
          {
            'libelle': l.$1.text.trim(),
            'montant': int.tryParse(l.$2.text.trim()) ?? 0,
          },
    ];
    await _action(
      () async => api.creerContratPersonnel(widget.id, {
        'type_contrat': type,
        'date_debut': debut.text.trim(),
        if (fin.text.trim().isNotEmpty) 'date_fin': fin.text.trim(),
        'salaire_brut_fcfa': int.tryParse(salaire.text.trim()) ?? 0,
        'avantages': convertir(avantages),
        'retenues': convertir(retenues),
      }),
      'Contrat créé.',
    );
  }
}
