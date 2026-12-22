import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// Comptabilité mondiale partie double, logiciel bureau.
/// Journal, balance, grand livre, rapprochement, clôture, rapports.
/// Écritures immuables, correction par contrepassation seulement.
/// Aucun taux de taxe inventé, dépôt officiel par l'église.
const _bleu = Color(0xFF1463D8);
const _bleuFonce = Color(0xFF0F4FA8);
const _bleuDoux = Color(0xFFE8F1FF);
const _bordure = Color(0xFFD9E2F0);
const _texte = Color(0xFF0D1B2E);
const _attenue = Color(0xFF5A6B84);
const _vert = Color(0xFF0B8A5F);
const _rouge = Color(0xFFD92D20);

Future<void> ouvrirComptabiliteMondiale(
  BuildContext context, {
  required ApiService api,
  required bool peutEcrire,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (_) => ComptabiliteMondialeDialogue(api: api, peutEcrire: peutEcrire),
  );
}

class ComptabiliteMondialeDialogue extends StatefulWidget {
  const ComptabiliteMondialeDialogue({
    super.key,
    required this.api,
    required this.peutEcrire,
  });

  final ApiService api;

  /// Faux en lecture finances, boutons écriture désactivés expliqués.
  final bool peutEcrire;

  @override
  State<ComptabiliteMondialeDialogue> createState() =>
      _ComptabiliteMondialeDialogueState();
}

class _ComptabiliteMondialeDialogueState
    extends State<ComptabiliteMondialeDialogue> {
  static const _onglets = [
    'Journal',
    'Balance',
    'Grand livre',
    'Rapprochement',
    'Clôture',
    'Rapports',
  ];

  int _onglet = 0;
  bool _chargement = true;
  bool _actionEnCours = false;
  String? _erreur;
  String? _succes;
  Map<String, dynamic> _etat = const {};
  List<Map<String, dynamic>> _comptes = const [];
  List<Map<String, dynamic>> _journal = const [];
  Map<String, dynamic> _balance = const {};
  Map<String, dynamic> _rapports = const {};
  List<Map<String, dynamic>> _periodes = const [];
  List<Map<String, dynamic>> _releves = const [];
  Map<String, dynamic>? _releveDetail;
  Map<String, dynamic>? _grandLivre;
  String? _compteGrandLivre;

  int get _annee => DateTime.now().year;
  String get _devise => (_etat['devise'] ?? 'FCFA').toString();
  bool get _planInstalle => _etat['plan_installe'] == true;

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
      final resultats = await Future.wait([
        widget.api.comptaMondialeEtat(),
        widget.api.comptaMondialeComptes(),
        widget.api.comptaMondialeJournal(annee: _annee),
        widget.api.comptaMondialeBalance(annee: _annee),
        widget.api.comptaMondialeRapports(annee: _annee),
        widget.api.comptaMondialePeriodes(),
        widget.api.comptaMondialeReleves(),
      ]);
      if (!mounted) return;
      setState(() {
        _etat = resultats[0] as Map<String, dynamic>;
        _comptes = resultats[1] as List<Map<String, dynamic>>;
        _journal = resultats[2] as List<Map<String, dynamic>>;
        _balance = resultats[3] as Map<String, dynamic>;
        _rapports = resultats[4] as Map<String, dynamic>;
        _periodes = resultats[5] as List<Map<String, dynamic>>;
        _releves = resultats[6] as List<Map<String, dynamic>>;
        _chargement = false;
      });
      if (_compteGrandLivre != null) {
        await _chargerGrandLivre(_compteGrandLivre!);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = _messageErreur(e);
      });
    }
  }

  String _messageErreur(Object e) =>
      e is ApiException ? e.message : 'Chargement impossible. Réessayez.';

  Future<void> _action(
    Future<Map<String, dynamic>> Function() operation,
    String succes,
  ) async {
    setState(() {
      _actionEnCours = true;
      _erreur = null;
      _succes = null;
    });
    try {
      await operation();
      if (!mounted) return;
      setState(() {
        _actionEnCours = false;
        _succes = succes;
      });
      await _charger();
      if (mounted) setState(() => _succes = succes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionEnCours = false;
        _erreur = _messageErreur(e);
      });
    }
  }

  String _montant(Object? valeur) {
    final nombre = valeur is num ? valeur.toDouble() : 0.0;
    final entier = nombre == nombre.roundToDouble();
    final texte =
        entier
            ? nombre.round().abs().toString()
            : nombre.abs().toStringAsFixed(2);
    final parties = texte.split('.');
    final chiffres = parties.first;
    final tampon = StringBuffer();
    for (var i = 0; i < chiffres.length; i++) {
      if (i > 0 && (chiffres.length - i) % 3 == 0) tampon.write(' ');
      tampon.write(chiffres[i]);
    }
    final decimales = parties.length > 1 ? ',${parties[1]}' : '';
    return '${nombre < 0 ? '-' : ''}$tampon$decimales $_devise';
  }

  Widget _bouton({
    required String libelle,
    required IconData icone,
    required VoidCallback? onPressed,
    String? raisonDesactive,
    bool principal = false,
  }) {
    final bouton =
        principal
            ? FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(icone, size: 16),
              label: Text(libelle),
              style: FilledButton.styleFrom(
                backgroundColor: _bleu,
                visualDensity: VisualDensity.compact,
              ),
            )
            : OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(icone, size: 16),
              label: Text(libelle),
              style: OutlinedButton.styleFrom(
                foregroundColor: _bleuFonce,
                side: const BorderSide(color: _bordure),
                visualDensity: VisualDensity.compact,
              ),
            );
    if (onPressed != null || raisonDesactive == null) return bouton;
    return Tooltip(message: raisonDesactive, child: bouton);
  }

  String get _raisonEcriture =>
      widget.peutEcrire
          ? 'Action en cours, attendre la fin.'
          : 'Lecture finances seulement, écriture réservée admin et trésorier.';

  bool get _ecriturePossible => widget.peutEcrire && !_actionEnCours;

  @override
  Widget build(BuildContext context) {
    final taille = MediaQuery.sizeOf(context);
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _bleu,
        ).copyWith(primary: _bleu, surface: Colors.white, onSurface: _texte),
        scaffoldBackgroundColor: Colors.white,
        cardTheme: const CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        chipTheme: const ChipThemeData(
          backgroundColor: _bleuDoux,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(18),
        child: SizedBox(
          width: taille.width > 1180 ? 1120 : taille.width - 36,
          height: taille.height > 820 ? 760 : taille.height - 36,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _entete(),
              if (_succes != null)
                _bandeau(_succes!, _vert, Icons.check_circle),
              if (_erreur != null && !_chargement)
                _bandeau(_erreur!, _rouge, Icons.error_outline),
              _barreOnglets(),
              const Divider(height: 1, color: _bordure),
              Expanded(child: _corps()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
      child: Row(
        children: [
          const Icon(Icons.public_rounded, color: _bleu, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Comptabilité mondiale',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: _texte,
                  ),
                ),
                Text(
                  _chargement
                      ? 'Chargement des écritures partie double…'
                      : 'Modèle ${_etat['modele_financier'] ?? 'générique'} · '
                          '$_devise · ${_etat['ecritures'] ?? 0} écritures · '
                          '${_etat['equilibre'] == true ? 'équilibré' : 'à vérifier'}',
                  style: const TextStyle(fontSize: 12.5, color: _attenue),
                ),
              ],
            ),
          ),
          _bouton(
            libelle: _planInstalle ? 'Plan installé' : 'Installer le plan',
            icone: Icons.account_tree_rounded,
            onPressed:
                _planInstalle || !_ecriturePossible
                    ? null
                    : () => _action(
                      widget.api.comptaMondialeInstallerPlan,
                      'Plan de départ installé, à valider par votre comptable.',
                    ),
            raisonDesactive:
                _planInstalle
                    ? 'Plan déjà installé, historique gardé.'
                    : _raisonEcriture,
          ),
          const SizedBox(width: 8),
          _bouton(
            libelle: 'Reprise ancien',
            icone: Icons.history_rounded,
            onPressed:
                !_ecriturePossible || !_planInstalle
                    ? null
                    : () => _action(
                      widget.api.comptaMondialeRepriseAncien,
                      'Reprise terminée, aucun doublon créé.',
                    ),
            raisonDesactive:
                !_planInstalle
                    ? 'Installer le plan avant la reprise.'
                    : _raisonEcriture,
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _chargement ? null : _charger,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _bandeau(String texte, Color couleur, IconData icone) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: couleur.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icone, size: 17, color: couleur),
          const SizedBox(width: 8),
          Expanded(child: Text(texte, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _barreOnglets() {
    return SizedBox(
      height: 42,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (var i = 0; i < _onglets.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: TextButton(
                  onPressed: () => setState(() => _onglet = i),
                  style: TextButton.styleFrom(
                    backgroundColor:
                        _onglet == i ? _bleuDoux : Colors.transparent,
                    foregroundColor: _onglet == i ? _bleuFonce : _attenue,
                  ),
                  child: Text(
                    _onglets[i],
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: _bleu),
            SizedBox(height: 12),
            Text('Chargement comptabilité mondiale…'),
          ],
        ),
      );
    }
    if (_erreur != null && _comptes.isEmpty && _journal.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 36, color: _attenue),
            const SizedBox(height: 10),
            Text(_erreur!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _charger,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Réessayer'),
              style: FilledButton.styleFrom(backgroundColor: _bleu),
            ),
          ],
        ),
      );
    }
    return switch (_onglet) {
      0 => _ongletJournal(),
      1 => _ongletBalance(),
      2 => _ongletGrandLivre(),
      3 => _ongletRapprochement(),
      4 => _ongletCloture(),
      _ => _ongletRapports(),
    };
  }

  Widget _vide(String texte) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _attenue),
      ),
    ),
  );

  // -- Journal --------------------------------------------------------------
  Widget _ongletJournal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Écritures immuables $_annee, correction par contrepassation.',
                  style: const TextStyle(color: _attenue, fontSize: 13),
                ),
              ),
              _bouton(
                libelle: 'Nouvelle écriture',
                icone: Icons.add_rounded,
                principal: true,
                onPressed:
                    !_ecriturePossible || !_planInstalle
                        ? null
                        : _formulaireEcriture,
                raisonDesactive:
                    !_planInstalle
                        ? 'Installer le plan avant saisir.'
                        : _raisonEcriture,
              ),
            ],
          ),
        ),
        Expanded(
          child:
              _journal.isEmpty
                  ? _vide(
                    'Aucune écriture. Installer le plan, puis Reprise ancien '
                    'ou Nouvelle écriture.',
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                    itemCount: _journal.length,
                    itemBuilder: (_, i) => _carteEcriture(_journal[i]),
                  ),
        ),
      ],
    );
  }

  Widget _carteEcriture(Map<String, dynamic> e) {
    final lignes =
        (e['lignes'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((l) => Map<String, dynamic>.from(l))
            .toList();
    final contrepassation = e['source'] == 'contrepassation';
    return Card(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _bordure),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${e['numero'] ?? ''} · ${e['date_ecriture'] ?? ''} · '
                    '${e['libelle'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Chip(
                  label: Text('${e['source'] ?? 'manuelle'}'),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 8),
                _bouton(
                  libelle: 'Contrepasser',
                  icone: Icons.undo_rounded,
                  onPressed:
                      contrepassation || !_ecriturePossible
                          ? null
                          : () => _confirmerContrepassation(e),
                  raisonDesactive:
                      contrepassation
                          ? 'Une contrepassation ne se contrepasse pas.'
                          : _raisonEcriture,
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final l in lignes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text('${l['code']} ${l['compte']}')),
                    SizedBox(
                      width: 150,
                      child: Text(
                        (l['debit'] as num? ?? 0) > 0
                            ? 'Débit ${_montant(l['debit'])}'
                            : '',
                        textAlign: TextAlign.right,
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: Text(
                        (l['credit'] as num? ?? 0) > 0
                            ? 'Crédit ${_montant(l['credit'])}'
                            : '',
                        textAlign: TextAlign.right,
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

  Future<void> _confirmerContrepassation(Map<String, dynamic> e) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: const Text('Contrepasser cette écriture ?'),
            content: Text(
              '${e['numero']} restera visible. Une écriture inverse sera créée '
              'dans la période ouverte du jour.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: _bleu),
                child: const Text('Contrepasser'),
              ),
            ],
          ),
    );
    if (confirme == true) {
      await _action(
        () => widget.api.comptaMondialeContrepasser('${e['id']}'),
        'Contrepassation créée, écriture origine gardée.',
      );
    }
  }

  Future<void> _formulaireEcriture() async {
    final date = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final libelle = TextEditingController();
    final montant = TextEditingController();
    String? compteDebit = _comptes.isEmpty ? null : '${_comptes.first['id']}';
    String? compteCredit =
        _comptes.length > 1 ? '${_comptes[1]['id']}' : compteDebit;
    final champs = await showDialog<Map<String, dynamic>>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, maj) {
              final valeur =
                  double.tryParse(montant.text.replaceAll(',', '.')) ?? 0;
              final valide =
                  libelle.text.trim().length >= 2 &&
                  valeur > 0 &&
                  compteDebit != null &&
                  compteCredit != null &&
                  compteDebit != compteCredit;
              String raison = '';
              if (libelle.text.trim().length < 2) {
                raison = 'Libellé trop court.';
              }
              if (valeur <= 0) {
                raison = 'Montant positif exigé.';
              }
              if (compteDebit == compteCredit) {
                raison = 'Comptes débit et crédit différents exigés.';
              }
              return AlertDialog(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                title: const Text('Nouvelle écriture équilibrée'),
                content: SizedBox(
                  width: 520,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: date,
                        decoration: const InputDecoration(
                          labelText: 'Date AAAA-MM-JJ',
                        ),
                      ),
                      TextField(
                        controller: libelle,
                        onChanged: (_) => maj(() {}),
                        decoration: const InputDecoration(labelText: 'Libellé'),
                      ),
                      _choixCompte(
                        'Compte débit',
                        compteDebit,
                        (v) => maj(() => compteDebit = v),
                      ),
                      _choixCompte(
                        'Compte crédit',
                        compteCredit,
                        (v) => maj(() => compteCredit = v),
                      ),
                      TextField(
                        controller: montant,
                        onChanged: (_) => maj(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Montant $_devise',
                          helperText:
                              valeur > 0
                                  ? 'Débit ${_montant(valeur)} = Crédit ${_montant(valeur)}'
                                  : raison,
                        ),
                      ),
                      if (!valide && raison.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            raison,
                            style: const TextStyle(
                              color: _rouge,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed:
                        valide
                            ? () => Navigator.pop(ctx, {
                              'date_ecriture': date.text.trim(),
                              'libelle': libelle.text.trim(),
                              'lignes': [
                                {
                                  'compte_id': compteDebit,
                                  'debit': valeur,
                                  'credit': 0,
                                },
                                {
                                  'compte_id': compteCredit,
                                  'debit': 0,
                                  'credit': valeur,
                                },
                              ],
                            })
                            : null,
                    style: FilledButton.styleFrom(backgroundColor: _bleu),
                    child: const Text('Enregistrer'),
                  ),
                ],
              );
            },
          ),
    );
    if (champs != null) {
      await _action(
        () => widget.api.comptaMondialeCreerEcriture(champs),
        'Écriture équilibrée enregistrée.',
      );
    }
  }

  Widget _choixCompte(
    String libelle,
    String? valeur,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: valeur,
      decoration: InputDecoration(labelText: libelle),
      items: [
        for (final c in _comptes)
          DropdownMenuItem(
            value: '${c['id']}',
            child: Text('${c['code']} ${c['libelle']}'),
          ),
      ],
      onChanged: onChanged,
    );
  }

  // -- Balance --------------------------------------------------------------
  Widget _ongletBalance() {
    final items =
        (_balance['items'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((l) => Map<String, dynamic>.from(l))
            .toList();
    if (items.isEmpty) return _vide('Aucun compte. Installer le plan.');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Balance $_annee · Débit ${_montant(_balance['total_debit'])} · '
            'Crédit ${_montant(_balance['total_credit'])}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 12),
          _tableau(
            const [
              'Compte',
              'Nature',
              'Débit',
              'Crédit',
              'Solde débiteur',
              'Solde créditeur',
            ],
            [
              for (final l in items)
                [
                  '${l['code']} ${l['libelle']}',
                  '${l['nature']}',
                  _montant(l['debit']),
                  _montant(l['credit']),
                  _montant(l['solde_debiteur']),
                  _montant(l['solde_crediteur']),
                ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _tableau(List<String> entetes, List<List<String>> lignes) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStateProperty.all(_bleuDoux),
        columns: [
          for (final h in entetes)
            DataColumn(
              label: Text(
                h,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
        ],
        rows: [
          for (final ligne in lignes)
            DataRow(cells: [for (final c in ligne) DataCell(Text(c))]),
        ],
      ),
    );
  }

  // -- Grand livre ----------------------------------------------------------
  Future<void> _chargerGrandLivre(String compteId) async {
    setState(() {
      _compteGrandLivre = compteId;
      _actionEnCours = true;
      _erreur = null;
    });
    try {
      final livre = await widget.api.comptaMondialeGrandLivre(
        compteId,
        annee: _annee,
      );
      if (!mounted) return;
      setState(() {
        _grandLivre = livre;
        _actionEnCours = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionEnCours = false;
        _erreur = _messageErreur(e);
      });
    }
  }

  Widget _ongletGrandLivre() {
    final items =
        (_grandLivre?['items'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((l) => Map<String, dynamic>.from(l))
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              SizedBox(
                width: 360,
                child: _choixCompte('Compte grand livre', _compteGrandLivre, (
                  v,
                ) {
                  if (v != null) _chargerGrandLivre(v);
                }),
              ),
              const SizedBox(width: 12),
              if (_actionEnCours)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              const Expanded(
                child: Text(
                  'Choisir un compte, solde progressif débit moins crédit.',
                  style: TextStyle(color: _attenue, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child:
              _compteGrandLivre == null
                  ? _vide('Aucun compte choisi.')
                  : items.isEmpty
                  ? _vide('Aucune ligne ce compte cette année.')
                  : SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: _tableau(
                      const [
                        'Date',
                        'Numéro',
                        'Libellé',
                        'Débit',
                        'Crédit',
                        'Solde',
                      ],
                      [
                        for (final l in items)
                          [
                            '${l['date_ecriture']}',
                            '${l['numero']}',
                            '${l['libelle']}',
                            _montant(l['debit']),
                            _montant(l['credit']),
                            _montant(l['solde']),
                          ],
                      ],
                    ),
                  ),
        ),
      ],
    );
  }

  // -- Rapprochement --------------------------------------------------------
  Widget _ongletRapprochement() {
    final detailLignes =
        (_releveDetail?['items'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((l) => Map<String, dynamic>.from(l))
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Relevé ligne par ligne, suggestion même montant même compte.',
                  style: TextStyle(color: _attenue, fontSize: 13),
                ),
              ),
              _bouton(
                libelle: 'Nouveau relevé',
                icone: Icons.receipt_long_rounded,
                principal: true,
                onPressed:
                    !_ecriturePossible || !_planInstalle
                        ? null
                        : _formulaireReleve,
                raisonDesactive:
                    !_planInstalle
                        ? 'Installer le plan avant relevé.'
                        : _raisonEcriture,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            children: [
              if (_releves.isEmpty) _vide('Aucun relevé. Nouveau relevé.'),
              for (final r in _releves)
                Card(
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: _bordure),
                  ),
                  child: ListTile(
                    title: Text(
                      '${r['libelle']} · ${r['compte_code']} ${r['compte']}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      '${r['date_debut']} au ${r['date_fin']} · '
                      '${r['rapprochees']}/${r['lignes']} rapprochées · '
                      'solde final ${_montant(r['solde_final'])}',
                    ),
                    trailing: _bouton(
                      libelle: 'Ouvrir',
                      icone: Icons.open_in_new_rounded,
                      onPressed:
                          _actionEnCours
                              ? null
                              : () => _ouvrirReleve('${r['id']}'),
                      raisonDesactive: 'Action en cours, attendre.',
                    ),
                  ),
                ),
              if (_releveDetail != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Lignes du relevé ${_releveDetail!['releve']?['libelle'] ?? ''}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                for (final l in detailLignes) _carteReleveLigne(l),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _carteReleveLigne(Map<String, dynamic> l) {
    final suggestions =
        (l['suggestions'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((s) => Map<String, dynamic>.from(s))
            .toList();
    final rapprochee = l['statut'] == 'rapprochee';
    return Card(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _bordure),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${l['date_ligne']} · ${l['libelle']} · ${_montant(l['montant'])}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: Text('${l['statut']}'),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 8),
                _bouton(
                  libelle: rapprochee ? 'Dérapprocher' : 'Ignorer',
                  icone:
                      rapprochee
                          ? Icons.link_off_rounded
                          : Icons.visibility_off_rounded,
                  onPressed:
                      !_ecriturePossible
                          ? null
                          : () => _action(
                            () => widget.api.comptaMondialeStatutReleveLigne(
                              '${l['id']}',
                              rapprochee ? 'a_rapprocher' : 'ignoree',
                            ),
                            rapprochee
                                ? 'Ligne remise à rapprocher.'
                                : 'Ligne ignorée, relevé gardé.',
                          ).then(
                            (_) => _ouvrirReleve(
                              '${_releveDetail!['releve']['id']}',
                            ),
                          ),
                  raisonDesactive: _raisonEcriture,
                ),
              ],
            ),
            if (!rapprochee && suggestions.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Aucune suggestion journal même montant, saisir écriture ou ignorer.',
                  style: TextStyle(color: _attenue, fontSize: 12.5),
                ),
              ),
            for (final s in suggestions)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Suggestion ${s['numero']} · ${s['date_ecriture']} · ${s['libelle']}',
                      ),
                    ),
                    _bouton(
                      libelle: 'Rapprocher',
                      icone: Icons.link_rounded,
                      principal: true,
                      onPressed:
                          !_ecriturePossible
                              ? null
                              : () => _action(
                                () => widget.api.comptaMondialeRapprocher(
                                  '${l['id']}',
                                  '${s['ligne_id']}',
                                ),
                                'Ligne rapprochée.',
                              ).then(
                                (_) => _ouvrirReleve(
                                  '${_releveDetail!['releve']['id']}',
                                ),
                              ),
                      raisonDesactive: _raisonEcriture,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _ouvrirReleve(String id) async {
    setState(() {
      _actionEnCours = true;
      _erreur = null;
    });
    try {
      final detail = await widget.api.comptaMondialeReleve(id);
      if (!mounted) return;
      setState(() {
        _releveDetail = detail;
        _actionEnCours = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionEnCours = false;
        _erreur = _messageErreur(e);
      });
    }
  }

  Future<void> _formulaireReleve() async {
    final libelle = TextEditingController(text: 'Relevé banque');
    final debut = TextEditingController(text: '$_annee-01-01');
    final fin = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final soldeInitial = TextEditingController(text: '0');
    final soldeFinal = TextEditingController(text: '0');
    final ligneDate = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final ligneLibelle = TextEditingController();
    final ligneMontant = TextEditingController();
    final lignes = <Map<String, dynamic>>[];
    String? compte;
    for (final c in _comptes) {
      if (c['role'] == 'banque') compte = '${c['id']}';
    }
    compte ??= _comptes.isEmpty ? null : '${_comptes.first['id']}';
    final champs = await showDialog<Map<String, dynamic>>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, maj) {
              final montantLigne =
                  double.tryParse(ligneMontant.text.replaceAll(',', '.')) ?? 0;
              final ligneValide =
                  ligneLibelle.text.trim().isNotEmpty && montantLigne != 0;
              return AlertDialog(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                title: const Text('Nouveau relevé trésorerie'),
                content: SizedBox(
                  width: 560,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _choixCompte(
                          'Compte trésorerie',
                          compte,
                          (v) => maj(() => compte = v),
                        ),
                        TextField(
                          controller: libelle,
                          decoration: const InputDecoration(
                            labelText: 'Libellé',
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: debut,
                                decoration: const InputDecoration(
                                  labelText: 'Début AAAA-MM-JJ',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: fin,
                                decoration: const InputDecoration(
                                  labelText: 'Fin AAAA-MM-JJ',
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: soldeInitial,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Solde initial',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: soldeFinal,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Solde final',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Ligne relevé, positif entrée, négatif sortie.',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextField(
                          controller: ligneDate,
                          decoration: const InputDecoration(
                            labelText: 'Date ligne AAAA-MM-JJ',
                          ),
                        ),
                        TextField(
                          controller: ligneLibelle,
                          onChanged: (_) => maj(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Libellé ligne',
                          ),
                        ),
                        TextField(
                          controller: ligneMontant,
                          onChanged: (_) => maj(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Montant signé $_devise',
                            helperText:
                                ligneValide
                                    ? '${lignes.length} ligne déjà ajoutée'
                                    : 'Libellé et montant non nul exigés pour ajouter.',
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed:
                                ligneValide
                                    ? () => maj(() {
                                      lignes.add({
                                        'date_ligne': ligneDate.text.trim(),
                                        'libelle': ligneLibelle.text.trim(),
                                        'montant': montantLigne,
                                      });
                                      ligneLibelle.clear();
                                      ligneMontant.clear();
                                    })
                                    : null,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: Text('Ajouter ligne (${lignes.length})'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed:
                        compte == null || libelle.text.trim().length < 2
                            ? null
                            : () => Navigator.pop(ctx, {
                              'compte_id': compte,
                              'libelle': libelle.text.trim(),
                              'date_debut': debut.text.trim(),
                              'date_fin': fin.text.trim(),
                              'solde_initial':
                                  double.tryParse(
                                    soldeInitial.text.replaceAll(',', '.'),
                                  ) ??
                                  0,
                              'solde_final':
                                  double.tryParse(
                                    soldeFinal.text.replaceAll(',', '.'),
                                  ) ??
                                  0,
                              'lignes': lignes,
                            }),
                    style: FilledButton.styleFrom(backgroundColor: _bleu),
                    child: const Text('Créer relevé'),
                  ),
                ],
              );
            },
          ),
    );
    if (champs != null) {
      await _action(
        () => widget.api.comptaMondialeCreerReleve(champs),
        'Relevé créé, lignes à rapprocher.',
      );
    }
  }

  // -- Clôture --------------------------------------------------------------
  Widget _ongletCloture() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Clôture définitive, période clôturée refuse toute écriture.',
                  style: TextStyle(color: _attenue, fontSize: 13),
                ),
              ),
              _bouton(
                libelle: 'Nouvelle période',
                icone: Icons.calendar_month_rounded,
                principal: true,
                onPressed: !_ecriturePossible ? null : _formulairePeriode,
                raisonDesactive: _raisonEcriture,
              ),
            ],
          ),
        ),
        Expanded(
          child:
              _periodes.isEmpty
                  ? _vide(
                    'Aucune période. Nouvelle période ou première écriture.',
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                    itemCount: _periodes.length,
                    itemBuilder: (_, i) {
                      final p = _periodes[i];
                      final cloturee = p['statut'] == 'cloturee';
                      final libelle =
                          p['mois'] == 0
                              ? 'Année ${p['annee']}'
                              : '${p['annee']}-${p['mois'].toString().padLeft(2, '0')}';
                      return Card(
                        color: Colors.white,
                        surfaceTintColor: Colors.transparent,
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: _bordure),
                        ),
                        child: ListTile(
                          leading: Icon(
                            cloturee
                                ? Icons.lock_rounded
                                : Icons.lock_open_rounded,
                            color: cloturee ? _attenue : _bleu,
                          ),
                          title: Text(
                            '$libelle · ${p['statut']}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${p['debut']} au ${p['fin']} · ${p['ecritures']} écritures',
                          ),
                          trailing: _bouton(
                            libelle: cloturee ? 'Clôturée' : 'Clôturer',
                            icone: Icons.lock_rounded,
                            onPressed:
                                cloturee || !_ecriturePossible
                                    ? null
                                    : () => _confirmerCloture(p, libelle),
                            raisonDesactive:
                                cloturee
                                    ? 'Période déjà clôturée, jamais rouverte.'
                                    : _raisonEcriture,
                          ),
                        ),
                      );
                    },
                  ),
        ),
      ],
    );
  }

  Future<void> _confirmerCloture(
    Map<String, dynamic> periode,
    String libelle,
  ) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text('Clôturer $libelle ?'),
            content: const Text(
              'Clôture définitive. Toute correction passera par contrepassation '
              'dans une période ouverte.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: _bleu),
                child: const Text('Clôturer définitivement'),
              ),
            ],
          ),
    );
    if (confirme == true) {
      await _action(
        () => widget.api.comptaMondialeCloturerPeriode('${periode['id']}'),
        'Période $libelle clôturée.',
      );
    }
  }

  Future<void> _formulairePeriode() async {
    var annee = _annee;
    var mois = DateTime.now().month;
    final choix = await showDialog<(int, int)>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, maj) => AlertDialog(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  title: const Text('Nouvelle période'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: annee,
                        decoration: const InputDecoration(labelText: 'Année'),
                        items: [
                          for (var a = _annee - 2; a <= _annee + 2; a++)
                            DropdownMenuItem(value: a, child: Text('$a')),
                        ],
                        onChanged: (v) => maj(() => annee = v ?? annee),
                      ),
                      DropdownButtonFormField<int>(
                        initialValue: mois,
                        decoration: const InputDecoration(labelText: 'Mois'),
                        items: [
                          const DropdownMenuItem(
                            value: 0,
                            child: Text('Année entière'),
                          ),
                          for (var m = 1; m <= 12; m++)
                            DropdownMenuItem(
                              value: m,
                              child: Text(m.toString().padLeft(2, '0')),
                            ),
                        ],
                        onChanged: (v) => maj(() => mois = v ?? mois),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, (annee, mois)),
                      style: FilledButton.styleFrom(backgroundColor: _bleu),
                      child: const Text('Créer période'),
                    ),
                  ],
                ),
          ),
    );
    if (choix != null) {
      await _action(
        () => widget.api.comptaMondialeCreerPeriode(
          annee: choix.$1,
          mois: choix.$2,
        ),
        'Période créée ouverte.',
      );
    }
  }

  // -- Rapports -------------------------------------------------------------
  Widget _ongletRapports() {
    final bilan = Map<String, dynamic>.from(
      _rapports['bilan'] as Map? ?? const {},
    );
    final resultat = Map<String, dynamic>.from(
      _rapports['resultat'] as Map? ?? const {},
    );
    Widget chiffre(String libelle, Object? valeur, IconData icone) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _bleuDoux,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _bordure),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icone, color: _bleuFonce, size: 20),
              const SizedBox(height: 8),
              Text(
                _montant(valeur),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(libelle, style: const TextStyle(color: _attenue)),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Rapports $_annee · modèle ${_rapports['modele_financier'] ?? _etat['modele_financier'] ?? 'générique'} · $_devise',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '${_rapports['note'] ?? 'Préparation seulement, dépôt officiel par l’église.'}',
            style: const TextStyle(color: _attenue, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              chiffre(
                'Actif bilan',
                bilan['actif'],
                Icons.account_balance_rounded,
              ),
              const SizedBox(width: 12),
              chiffre(
                'Passif bilan',
                bilan['passif'],
                Icons.receipt_long_rounded,
              ),
              const SizedBox(width: 12),
              chiffre('Capitaux', bilan['capitaux'], Icons.savings_rounded),
              const SizedBox(width: 12),
              chiffre(
                'Résultat exercice',
                bilan['resultat_exercice'],
                Icons.trending_up_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              chiffre(
                'Produits',
                resultat['produits'],
                Icons.arrow_downward_rounded,
              ),
              const SizedBox(width: 12),
              chiffre(
                'Charges',
                resultat['charges'],
                Icons.arrow_upward_rounded,
              ),
              const SizedBox(width: 12),
              chiffre(
                'Résultat net',
                resultat['resultat'],
                Icons.balance_rounded,
              ),
              const SizedBox(width: 12),
              chiffre(
                bilan['equilibre'] == true
                    ? 'Bilan équilibré, écart'
                    : 'Écart bilan',
                bilan['ecart'],
                bilan['equilibre'] == true
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Validation comptable local requise avant dépôt. '
            'Aucun taux de taxe calculé par le logiciel.',
            style: TextStyle(color: _attenue, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
