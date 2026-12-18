import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';

/// Personnel et paie : pasteurs, employés, prestataires, bénévoles.
/// Maquette validée par Axel le 18 décembre 2026, copie des écrans
/// Personnel, Paie, Déclarations, Accès.
/// Salaires confidentiels : admin église, super_admin, trésorier
/// seulement. Le serveur refuse tout autre rôle, lecture comprise.
/// Aucun taux inventé : retenues et règles du pays saisies par
/// l'église. Paie validée, une seule écriture Finances.
/// Même écran téléphone et logiciel, même compte, mêmes données.
class PersonnelPaieScreen extends StatefulWidget {
  const PersonnelPaieScreen({super.key, this.embarque = false});

  /// Vrai dans le logiciel : pas de barre d'application, le cadre
  /// bureau fournit déjà l'en-tête.
  final bool embarque;

  @override
  State<PersonnelPaieScreen> createState() => _PersonnelPaieScreenState();
}

typedef _Json = Map<String, dynamic>;

const _types = <String, String>{
  'pasteur': 'Pasteur',
  'employe': 'Employé',
  'prestataire': 'Prestataire',
  'benevole': 'Bénévole',
};
const _modes = <String, String>{
  'especes': 'Espèces',
  'wave': 'Wave',
  'orange_money': 'Orange Money',
  'mtn_momo': 'MTN MoMo',
  'virement': 'Virement',
  'cheque': 'Chèque',
};
const _avantagesConnus = [
  'Logement',
  'Transport',
  'Téléphone',
  'Santé',
  'Retraite',
  'Formation',
  'Repas',
];
const _moisFr = [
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

int _entier(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
String _texte(Object? v) => v?.toString() ?? '';
List<_Json> _liste(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const [];

String _contratStatut(String s) => switch (s) {
  'signe' => 'Signé',
  'a_renouveler' => 'À renouveler',
  'facture_recue' => 'Facture reçue',
  'termine' => 'Terminé',
  _ => 'À signer',
};

class _PersonnelPaieScreenState extends State<PersonnelPaieScreen> {
  int _onglet = 0;
  bool _chargement = true;
  String? _erreur;
  _Json _resume = const {};
  List<_Json> _personnel = const [];
  List<_Json> _paies = const [];
  _Json? _paie;
  List<_Json> _declarations = const [];
  _Json _regles = const {};
  _Json _acces = const {};
  String _filtre = 'tous';
  String _recherche = '';
  int _annee = DateTime.now().year;
  int _mois = DateTime.now().month;
  bool _action = false;

  ApiService get _api => context.read<AppState>().api;
  String? get _role => context.read<AppState>().role;
  bool get _peutValider => _role == 'admin_eglise' || _role == 'super_admin';
  bool get _autorise =>
      _role == 'admin_eglise' || _role == 'super_admin' || _role == 'tresorier';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    if (!_autorise) {
      setState(() => _chargement = false);
      return;
    }
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final resultats = await Future.wait([
        _api.personnelPaie('GET', '/resume'),
        _api.personnelPaie('GET', '/personnel?actif=tous'),
        _api.personnelPaie('GET', '/paies'),
        _api.personnelPaie('GET', '/declarations'),
        _api.personnelPaie('GET', '/regles'),
        _api.personnelPaie('GET', '/acces'),
      ]);
      if (!mounted) return;
      setState(() {
        _resume = resultats[0];
        _personnel = _liste(resultats[1]['personnel']);
        _paies = _liste(resultats[2]['paies']);
        _declarations = _liste(resultats[3]['declarations']);
        _regles = (resultats[4]['regles'] as Map?)?.cast<String, dynamic>() ?? {};
        _acces = resultats[5];
        _chargement = false;
      });
      final courante = _paies.where(
        (p) => _entier(p['annee']) == _annee && _entier(p['mois']) == _mois,
      );
      if (courante.isNotEmpty) await _ouvrirPaie(_texte(courante.first['id']));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = e is ApiException ? e.message : 'Chargement impossible.';
      });
    }
  }

  Future<void> _ouvrirPaie(String id) async {
    final r = await _api.personnelPaie('GET', '/paies/$id');
    if (!mounted) return;
    setState(() => _paie = (r['paie'] as Map?)?.cast<String, dynamic>());
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<bool> _executer(Future<void> Function() action, String succes) async {
    if (_action) return false;
    setState(() => _action = true);
    try {
      await action();
      if (succes.isNotEmpty) _message(succes);
      return true;
    } catch (e) {
      _message(e is ApiException ? e.message : 'Action impossible.');
      return false;
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contenu = !_autorise
        ? _aucunAcces()
        : _chargement
        ? const Center(child: CircularProgressIndicator())
        : _erreur != null
        ? _erreurVue()
        : Column(
            children: [
              _onglets(),
              Expanded(
                child: switch (_onglet) {
                  1 => _vuePaie(),
                  2 => _vueDeclarations(),
                  3 => _vueAcces(),
                  _ => _vuePersonnel(),
                },
              ),
            ],
          );
    if (widget.embarque) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Text(
              'Personnel et paie',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Pasteurs, employés, prestataires, bénévoles. Salaires confidentiels.',
              style: TextStyle(color: PaletteEsc.texteSecondaire),
            ),
          ),
          Expanded(child: contenu),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Personnel et paie')),
      body: contenu,
    );
  }

  Widget _aucunAcces() => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 44, color: PaletteEsc.bleu),
          SizedBox(height: 12),
          Text(
            'Aucun accès',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 6),
          Text(
            'Les salaires sont réservés à l’admin église, au super admin et au trésorier.',
            textAlign: TextAlign.center,
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
        ],
      ),
    ),
  );

  Widget _erreurVue() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_erreur!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(onPressed: _charger, child: const Text('Réessayer')),
        ],
      ),
    ),
  );

  Widget _onglets() {
    const libelles = ['Personnel', 'Paie', 'Déclarations', 'Accès'];
    final badge = _entier(_resume['declarations_a_faire']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Wrap(
        spacing: 8,
        children: [
          for (var i = 0; i < libelles.length; i++)
            ChoiceChip(
              label: Text(
                i == 2 && badge > 0 ? '${libelles[i]} · $badge' : libelles[i],
              ),
              selected: _onglet == i,
              onSelected: (_) => setState(() => _onglet = i),
            ),
        ],
      ),
    );
  }

  Widget _carteChiffre(IconData icone, String valeur, String libelle) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: PaletteEsc.bleuPale,
              child: Icon(icone, color: PaletteEsc.bleu, size: 20),
            ),
            const SizedBox(height: 10),
            Text(
              valeur,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            Text(
              libelle,
              style: const TextStyle(color: PaletteEsc.texteSecondaire),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grilleChiffres(List<Widget> cartes) {
    final large = MediaQuery.sizeOf(context).width >= 900;
    return GridView.count(
      crossAxisCount: large ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: large ? 1.9 : 1.35,
      children: cartes,
    );
  }

  // -- Personnel --------------------------------------------------------------
  Widget _vuePersonnel() {
    final q = _recherche.toLowerCase();
    final liste = _personnel.where((p) {
      final typeOk = _filtre == 'tous' || p['type'] == _filtre;
      final qOk =
          q.isEmpty ||
          _texte(p['nom']).toLowerCase().contains(q) ||
          _texte(p['fonction']).toLowerCase().contains(q);
      return typeOk && qOk;
    }).toList();
    final alertes = _entier(_resume['contrats_alerte']);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Personnel',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
              FilledButton.icon(
                onPressed: _action ? null : _ajouterPersonne,
                icon: const Icon(Icons.add),
                label: const Text('Ajouter'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _grilleChiffres([
            _carteChiffre(
              Icons.people_outline,
              '${_entier(_resume['personnes'])}',
              'Personnes suivies',
            ),
            _carteChiffre(
              Icons.account_balance_wallet_outlined,
              formatFcfa(_entier(_resume['net_mensuel_fcfa'])),
              'Paie nette mensuelle',
            ),
            _carteChiffre(
              Icons.schedule_outlined,
              '$alertes',
              'Contrats à surveiller',
            ),
            _carteChiffre(
              Icons.description_outlined,
              '${_entier(_resume['declarations_a_faire'])}',
              'Déclarations à faire',
            ),
          ]),
          if (alertes > 0) ...[
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              color: const Color(0xFFFFF3D6),
              child: ListTile(
                leading: const Icon(Icons.schedule, color: Color(0xFF9A6700)),
                title: Text(
                  alertes == 1
                      ? 'Un contrat arrive à échéance'
                      : '$alertes contrats arrivent à échéance',
                ),
                subtitle: const Text('Ouvrez la fiche pour renouveler.'),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Rechercher une personne',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _recherche = v),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final f in const [
                ('tous', 'Tous'),
                ('pasteur', 'Pasteurs'),
                ('employe', 'Employés'),
                ('prestataire', 'Prestataires'),
                ('benevole', 'Bénévoles'),
              ])
                ChoiceChip(
                  label: Text(
                    '${f.$2} · ${f.$1 == 'tous' ? _personnel.length : _personnel.where((p) => p['type'] == f.$1).length}',
                  ),
                  selected: _filtre == f.$1,
                  onSelected: (_) => setState(() => _filtre = f.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (liste.isEmpty)
            const Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aucune personne. Touchez Ajouter pour commencer.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          for (final p in liste) ...[
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: PaletteEsc.bleuPale,
                  child: Text(
                    _initiales(_texte(p['nom'])),
                    style: const TextStyle(
                      color: PaletteEsc.bleuFonce,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(_texte(p['nom'])),
                subtitle: Text(
                  '${_types[p['type']] ?? p['type']} · ${_texte(p['fonction'])}'
                  '${p['actif'] == true ? '' : ' · Archivé'}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatFcfa(_entier(p['net_fcfa'])),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      p['type'] == 'benevole'
                          ? 'Frais remboursés'
                          : p['type'] == 'prestataire'
                          ? 'Honoraires nets'
                          : 'Net mensuel',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
                onTap: () => _ouvrirFiche(p),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  String _initiales(String nom) {
    final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
    return mots.take(2).map((m) => m[0].toUpperCase()).join();
  }

  Future<void> _ouvrirFiche(_Json personne) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FichePersonnel(personneId: _texte(personne['id'])),
      ),
    );
    await _charger();
  }

  Future<void> _ajouterPersonne() async {
    var type = 'pasteur';
    final nom = TextEditingController();
    final fonction = TextEditingController();
    final montant = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Ajouter une personne'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in _types.entries)
                      ChoiceChip(
                        label: Text(t.value),
                        selected: type == t.key,
                        onSelected: (_) => setLocal(() => type = t.key),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  switch (type) {
                    'pasteur' =>
                      'Contrat pastoral. Salaire, avantages, retenues, bulletin.',
                    'employe' =>
                      'Contrat de travail. Salaire, congés, retenues, bulletin.',
                    'prestataire' =>
                      'Contrat de prestation. Honoraires sur facture. Sans congés.',
                    _ =>
                      'Convention bénévole. Sans salaire. Frais remboursés seulement.',
                  },
                  style: const TextStyle(color: PaletteEsc.texteSecondaire),
                ),
                TextField(
                  controller: nom,
                  decoration: const InputDecoration(labelText: 'Nom'),
                ),
                TextField(
                  controller: fonction,
                  decoration: const InputDecoration(labelText: 'Fonction'),
                ),
                TextField(
                  controller: montant,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: type == 'prestataire'
                        ? 'Honoraires, FCFA'
                        : type == 'benevole'
                        ? 'Frais remboursés, FCFA'
                        : 'Salaire de base, FCFA',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nom.text.trim().length < 2) return;
    final valeur = int.tryParse(montant.text.replaceAll(' ', '')) ?? 0;
    await _executer(() async {
      final r = await _api.personnelPaie(
        'POST',
        '/personnel',
        corps: {
          'nom': nom.text.trim(),
          'type': type,
          'fonction': fonction.text.trim(),
          'contrat_type': switch (type) {
            'pasteur' => 'Contrat pastoral',
            'employe' => 'Contrat de travail',
            'prestataire' => 'Contrat de prestation',
            _ => 'Convention bénévole',
          },
          'base_fcfa': type == 'benevole' ? 0 : valeur,
          'avantages_fcfa': type == 'benevole' ? valeur : 0,
          'documents': [
            {'titre': 'Contrat signé', 'statut': 'À recevoir', 'recu': false},
            {'titre': 'Pièce d’identité', 'statut': 'À recevoir', 'recu': false},
          ],
        },
      );
      await _charger();
      final personne = (r['personne'] as Map?)?.cast<String, dynamic>();
      if (personne != null && mounted) await _ouvrirFiche(personne);
    }, 'Personne ajoutée.');
  }

  // -- Paie du mois -------------------------------------------------------------
  Widget _vuePaie() {
    final paie = _paie;
    final lignes = paie == null ? const <_Json>[] : _liste(paie['lignes']);
    final totaux =
        (paie?['totaux'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final validee = paie?['statut'] == 'validee';
    final ecriture =
        (paie?['ecriture_finances'] as Map?)?.cast<String, dynamic>();
    final payees = _entier(totaux['payees']);
    final personnes = _entier(totaux['personnes']);
    final etape = paie == null
        ? 0
        : !validee
        ? 1
        : payees < personnes
        ? 3
        : 4;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Paie du mois',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Préparer, valider, payer, transmettre aux Finances.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Période',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  DropdownButton<int>(
                    value: _mois,
                    items: [
                      for (var m = 1; m <= 12; m++)
                        DropdownMenuItem(value: m, child: Text(_moisFr[m - 1])),
                    ],
                    onChanged: (v) => setState(() {
                      _mois = v ?? _mois;
                      _paie = null;
                    }),
                  ),
                  DropdownButton<int>(
                    value: _annee,
                    items: [
                      for (var a = DateTime.now().year - 2;
                          a <= DateTime.now().year + 1;
                          a++)
                        DropdownMenuItem(value: a, child: Text('$a')),
                    ],
                    onChanged: (v) => setState(() {
                      _annee = v ?? _annee;
                      _paie = null;
                    }),
                  ),
                  FilledButton(
                    onPressed: _action ? null : _preparerPaie,
                    child: Text(paie == null ? 'Préparer la paie' : 'Ouvrir'),
                  ),
                  if (_paies.isNotEmpty)
                    DropdownButton<String>(
                      hint: const Text('Paies existantes'),
                      items: [
                        for (final p in _paies)
                          DropdownMenuItem(
                            value: _texte(p['id']),
                            child: Text(
                              '${_moisFr[_entier(p['mois']) - 1]} ${_entier(p['annee'])}'
                              '${p['statut'] == 'validee' ? ' · validée' : ' · brouillon'}',
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) _ouvrirPaie(id);
                      },
                    ),
                ],
              ),
            ),
          ),
          if (paie == null) ...[
            const SizedBox(height: 14),
            const Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Choisissez la période puis Préparer la paie. '
                  'Les personnes actives sont reprises avec leurs montants saisis.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 14),
            _grilleChiffres([
              _carteChiffre(Icons.people_outline, '$personnes', 'Personnes'),
              _carteChiffre(
                Icons.account_balance_wallet_outlined,
                formatFcfa(_entier(totaux['net_total_fcfa'])),
                'Net total',
              ),
              _carteChiffre(
                Icons.check_circle_outline,
                '$payees sur $personnes',
                'Déjà payées',
              ),
              _carteChiffre(
                Icons.calendar_month_outlined,
                _texte(paie['date_paie']).isEmpty
                    ? 'À valider'
                    : _texte(paie['date_paie']),
                'Date de paie',
              ),
            ]),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, libelle) in const [
                  'Vérifier présences',
                  'Valider montants',
                  'Générer bulletins',
                  'Payer chacun',
                  'Écriture Finances',
                ].indexed)
                  Chip(
                    avatar: Icon(
                      i < etape ? Icons.check : Icons.circle_outlined,
                      size: 18,
                      color: i <= etape ? PaletteEsc.bleu : null,
                    ),
                    label: Text(libelle),
                    backgroundColor: i == etape ? PaletteEsc.bleuPale : null,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Personnes à payer',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(validee ? 'Validée' : 'À valider'),
                          backgroundColor: validee
                              ? const Color(0xFFE6F4EF)
                              : const Color(0xFFFFF3D6),
                        ),
                      ],
                    ),
                    if (lignes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('Aucune personne active dans cette paie.'),
                      ),
                    for (final l in lignes) _lignePaie(paie, l, validee),
                    const Divider(),
                    _kv(
                      'Salaires et avantages',
                      formatFcfa(_entier(totaux['cout_total_fcfa'])),
                    ),
                    _kv(
                      'Retenues à reverser',
                      '- ${formatFcfa(_entier(totaux['retenues_fcfa']))}',
                    ),
                    _kv(
                      'Déjà payé',
                      formatFcfa(_entier(totaux['paye_fcfa'])),
                    ),
                    _kv(
                      'Net total à payer',
                      formatFcfa(_entier(totaux['net_total_fcfa'])),
                      gras: true,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (!validee) ...[
                          OutlinedButton(
                            onPressed: _action ? null : _rafraichirPaie,
                            child: const Text('Reprendre les montants des fiches'),
                          ),
                          FilledButton(
                            onPressed: _action || !_peutValider
                                ? null
                                : _validerPaie,
                            child: const Text('Valider la paie'),
                          ),
                          if (!_peutValider)
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Text(
                                'Validation par l’admin église.',
                                style: TextStyle(
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (validee) ...[
              const SizedBox(height: 14),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Écriture Finances',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (ecriture == null)
                        const Text(
                          'Coût total nul, aucune écriture créée.',
                        )
                      else ...[
                        _kv('Date', _texte(ecriture['date_depense'])),
                        _kv('Poste', _texte(ecriture['poste'])),
                        _kv('Référence', _texte(ecriture['reference'])),
                        _kv(
                          'Salaires nets',
                          formatFcfa(_entier(totaux['net_total_fcfa'])),
                        ),
                        _kv(
                          'Retenues à reverser',
                          formatFcfa(_entier(totaux['retenues_fcfa'])),
                        ),
                        _kv(
                          'Coût total église',
                          formatFcfa(_entier(ecriture['montant_fcfa'])),
                          gras: true,
                        ),
                        _kv('Justificatifs', _texte(ecriture['justificatif_ref'])),
                        _kv(
                          'Statut',
                          ecriture['statut'] == 'payee'
                              ? 'Payée, caisse écrite'
                              : 'Validée, en attente de paiement complet',
                        ),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        'Une seule écriture par paie. Catégorie Personnel. '
                        'La caisse est écrite quand toutes les lignes sont payées.',
                        style: TextStyle(color: PaletteEsc.texteSecondaire),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _kv(String cle, String valeur, {bool gras = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            cle,
            style: const TextStyle(color: PaletteEsc.texteSecondaire),
          ),
        ),
        Text(
          valeur,
          style: TextStyle(
            fontWeight: gras ? FontWeight.bold : FontWeight.w600,
            fontSize: gras ? 16 : 14,
          ),
        ),
      ],
    ),
  );

  Widget _lignePaie(_Json paie, _Json l, bool validee) {
    final paye = l['paye'] == true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: PaletteEsc.bleuPale,
        child: Text(
          _initiales(_texte(l['nom'])),
          style: const TextStyle(
            color: PaletteEsc.bleuFonce,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(_texte(l['nom'])),
      subtitle: Text(
        '${_types[l['type']] ?? l['type']} · '
        '${_modes[l['mode_paiement']] ?? 'Mode à définir'} · '
        '${paye ? 'Payé' : 'À payer'}',
      ),
      trailing: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            formatFcfa(_entier(l['net_fcfa'])),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          if (!validee)
            IconButton(
              tooltip: 'Ajuster les montants',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _action ? null : () => _ajusterLigne(paie, l),
            ),
          TextButton(
            onPressed: _action ? null : () => _bulletin(paie, l),
            child: const Text('Bulletin'),
          ),
          if (validee)
            FilledButton.tonal(
              onPressed: _action ? null : () => _marquerPaye(paie, l, !paye),
              child: Text(paye ? 'Payé' : 'Marquer payé'),
            ),
        ],
      ),
    );
  }

  Future<void> _preparerPaie() async {
    await _executer(() async {
      final r = await _api.personnelPaie(
        'POST',
        '/paies',
        corps: {'annee': _annee, 'mois': _mois},
      );
      setState(() => _paie = (r['paie'] as Map?)?.cast<String, dynamic>());
      final liste = await _api.personnelPaie('GET', '/paies');
      if (mounted) setState(() => _paies = _liste(liste['paies']));
    }, 'Paie ${_moisFr[_mois - 1]} $_annee prête.');
  }

  Future<void> _rafraichirPaie() async {
    final id = _texte(_paie?['id']);
    await _executer(() async {
      final r = await _api.personnelPaie('POST', '/paies/$id/rafraichir', corps: {});
      setState(() => _paie = (r['paie'] as Map?)?.cast<String, dynamic>());
    }, 'Montants repris des fiches.');
  }

  Future<void> _validerPaie() async {
    final id = _texte(_paie?['id']);
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Valider la paie'),
        content: const Text(
          'Les lignes sont figées. Une seule écriture Finances est créée, '
          'au coût total salaires et avantages.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (confirme != true) return;
    await _executer(() async {
      final r = await _api.personnelPaie('POST', '/paies/$id/valider', corps: {});
      setState(() => _paie = (r['paie'] as Map?)?.cast<String, dynamic>());
      await _charger();
      await _ouvrirPaie(id);
    }, 'Paie validée. Écriture Finances créée.');
  }

  Future<void> _marquerPaye(_Json paie, _Json ligne, bool paye) async {
    await _executer(() async {
      final r = await _api.personnelPaie(
        'POST',
        '/paies/${paie['id']}/lignes/${ligne['id']}/payer',
        corps: {'paye': paye},
      );
      setState(() => _paie = (r['paie'] as Map?)?.cast<String, dynamic>());
    }, paye ? 'Paiement marqué. Aucun argent envoyé par la plateforme.' : 'Paiement rouvert.');
  }

  Future<void> _ajusterLigne(_Json paie, _Json ligne) async {
    final base = TextEditingController(text: '${_entier(ligne['base_fcfa'])}');
    final avantages = TextEditingController(
      text: '${_entier(ligne['avantages_fcfa'])}',
    );
    final retenues = TextEditingController(
      text: '${_entier(ligne['retenues_fcfa'])}',
    );
    var mode = _texte(ligne['mode_paiement']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(_texte(ligne['nom'])),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: base,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Base ou honoraires, FCFA',
                  ),
                ),
                TextField(
                  controller: avantages,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Avantages et frais, FCFA',
                  ),
                ),
                TextField(
                  controller: retenues,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Retenues saisies, FCFA',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Retenues saisies par l’église. Aucun taux inventé.',
                  style: TextStyle(color: PaletteEsc.texteSecondaire),
                ),
                DropdownButton<String>(
                  value: _modes.containsKey(mode) ? mode : null,
                  hint: const Text('Mode de paiement'),
                  isExpanded: true,
                  items: [
                    for (final m in _modes.entries)
                      DropdownMenuItem(value: m.key, child: Text(m.value)),
                  ],
                  onChanged: (v) => setLocal(() => mode = v ?? ''),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    int lire(TextEditingController c) =>
        int.tryParse(c.text.replaceAll(' ', '')) ?? 0;
    await _executer(() async {
      await _api.personnelPaie(
        'PATCH',
        '/paies/${paie['id']}/lignes/${ligne['id']}',
        corps: {
          'base_fcfa': lire(base),
          'avantages_fcfa': lire(avantages),
          'retenues_fcfa': lire(retenues),
          'mode_paiement': mode.isEmpty ? null : mode,
        },
      );
      await _ouvrirPaie(_texte(paie['id']));
    }, 'Ligne ajustée.');
  }

  Future<void> _bulletin(_Json paie, _Json ligne) async {
    await _executer(() async {
      final r = await _api.personnelPaie(
        'GET',
        '/paies/${paie['id']}/lignes/${ligne['id']}/bulletin',
      );
      final texte = _texte(r['texte']);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Bulletin de paie'),
          content: SingleChildScrollView(child: SelectableText(texte)),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: texte));
                if (ctx.mounted) Navigator.pop(ctx);
                _message('Bulletin copié.');
              },
              child: const Text('Copier'),
            ),
            TextButton(
              onPressed: () async {
                await SharePlus.instance.share(
                  ShareParams(text: texte, subject: 'Bulletin de paie'),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Partager'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _executer(() async {
                  await _api.personnelPaie(
                    'POST',
                    '/paies/${paie['id']}/lignes/${ligne['id']}/bulletin/envoyer',
                    corps: {},
                  );
                }, 'Bulletin envoyé à la personne.');
              },
              child: const Text('Envoyer à la personne'),
            ),
          ],
        ),
      );
    }, '');
  }

  // -- Déclarations -------------------------------------------------------------
  Widget _vueDeclarations() {
    final aFaire = _declarations.where((d) => d['statut'] == 'a_faire').length;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Déclarations',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Selon le pays de l’église. À valider par son comptable.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _texte(_regles['pays']).isEmpty
                              ? 'Pays à configurer'
                              : _texte(_regles['pays']),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Chip(
                        label: Text('$aFaire à faire'),
                        backgroundColor: aFaire > 0
                            ? const Color(0xFFFFF3D6)
                            : const Color(0xFFE6F4EF),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_declarations.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Aucune déclaration suivie. Ajoutez celles de votre pays, '
                        'avec leurs échéances réelles.',
                      ),
                    ),
                  for (final d in _declarations)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: d['statut'] == 'a_faire'
                            ? const Color(0xFFFFF3D6)
                            : const Color(0xFFE6F4EF),
                        child: Icon(
                          d['statut'] == 'a_faire'
                              ? Icons.schedule
                              : Icons.check,
                          color: d['statut'] == 'a_faire'
                              ? const Color(0xFF9A6700)
                              : const Color(0xFF12805C),
                        ),
                      ),
                      title: Text(_texte(d['titre'])),
                      subtitle: Text(
                        [
                          if (_texte(d['periode']).isNotEmpty) _texte(d['periode']),
                          if (_texte(d['organisme']).isNotEmpty)
                            _texte(d['organisme']),
                          if (_texte(d['echeance']).isNotEmpty)
                            'Échéance ${_texte(d['echeance'])}',
                          if (_texte(d['note']).isNotEmpty) _texte(d['note']),
                        ].join(' · '),
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Chip(
                            label: Text(switch (d['statut']) {
                              'fait' => 'Fait',
                              'pret' => 'Prêt',
                              _ => 'À faire',
                            }),
                          ),
                          IconButton(
                            tooltip: 'Modifier',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _action
                                ? null
                                : () => _declarationDialog(d),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _action ? null : () => _declarationDialog(null),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter une déclaration'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Règles du pays',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  _kv('Pays', _texte(_regles['pays']).isEmpty ? 'À configurer' : _texte(_regles['pays'])),
                  _kv('Devise', _texte(_regles['devise']).isEmpty ? 'FCFA' : _texte(_regles['devise'])),
                  _kv(
                    'Organisme social',
                    _texte(_regles['organisme_social']).isEmpty
                        ? 'À configurer'
                        : _texte(_regles['organisme_social']),
                  ),
                  _kv(
                    'Impôt',
                    _texte(_regles['impot_libelle']).isEmpty
                        ? 'À configurer'
                        : _texte(_regles['impot_libelle']),
                  ),
                  _kv('Taux', 'Configurés par l’église'),
                  _kv('Validation', 'Comptable de l’église'),
                  _kv(
                    'Courriel comptable',
                    _texte(_regles['comptable_email']).isEmpty
                        ? 'Non configuré'
                        : _texte(_regles['comptable_email']),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Organismes, taux et dates configurés par pays. '
                    'Rien n’est calculé sans règle validée.',
                    style: TextStyle(color: PaletteEsc.texteSecondaire),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton(
                        onPressed: _action ? null : _reglesDialog,
                        child: const Text('Configurer les règles'),
                      ),
                      OutlinedButton(
                        onPressed: _action ? null : _rapportAnnuel,
                        child: const Text('Rapport de fin d’année'),
                      ),
                      FilledButton(
                        onPressed: _action ? null : _envoyerComptable,
                        child: const Text('Envoyer au comptable'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _declarationDialog(_Json? existante) async {
    var type = _texte(existante?['type']).isEmpty
        ? 'cotisations'
        : _texte(existante?['type']);
    var statut = _texte(existante?['statut']).isEmpty
        ? 'a_faire'
        : _texte(existante?['statut']);
    final titre = TextEditingController(text: _texte(existante?['titre']));
    final periode = TextEditingController(text: _texte(existante?['periode']));
    final echeance = TextEditingController(text: _texte(existante?['echeance']));
    final organisme = TextEditingController(
      text: _texte(existante?['organisme']),
    );
    final note = TextEditingController(text: _texte(existante?['note']));
    const types = {
      'personnel': 'Déclaration du personnel',
      'cotisations': 'Cotisations sociales',
      'impots': 'Impôts retenus',
      'rapport_annuel': 'Rapport de fin d’année',
      'autre': 'Autre',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            existante == null ? 'Ajouter une déclaration' : 'Déclaration',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<String>(
                  value: type,
                  isExpanded: true,
                  items: [
                    for (final t in types.entries)
                      DropdownMenuItem(value: t.key, child: Text(t.value)),
                  ],
                  onChanged: (v) => setLocal(() => type = v ?? type),
                ),
                TextField(
                  controller: titre,
                  decoration: const InputDecoration(labelText: 'Titre'),
                ),
                TextField(
                  controller: periode,
                  decoration: const InputDecoration(
                    labelText: 'Période, exemple décembre 2026',
                  ),
                ),
                TextField(
                  controller: echeance,
                  decoration: const InputDecoration(
                    labelText: 'Échéance, AAAA-MM-JJ',
                  ),
                ),
                TextField(
                  controller: organisme,
                  decoration: const InputDecoration(labelText: 'Organisme'),
                ),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'Note'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in const [
                      ('a_faire', 'À faire'),
                      ('fait', 'Fait'),
                      ('pret', 'Prêt'),
                    ])
                      ChoiceChip(
                        label: Text(s.$2),
                        selected: statut == s.$1,
                        onSelected: (_) => setLocal(() => statut = s.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (existante != null)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx, false);
                  await _executer(() async {
                    await _api.personnelPaie(
                      'DELETE',
                      '/declarations/${existante['id']}',
                    );
                    await _charger();
                  }, 'Déclaration supprimée.');
                },
                child: const Text('Supprimer'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || titre.text.trim().length < 2) return;
    await _executer(() async {
      final corps = {
        'type': type,
        'titre': titre.text.trim(),
        'periode': periode.text.trim(),
        'statut': statut,
        'echeance': echeance.text.trim().isEmpty ? null : echeance.text.trim(),
        'organisme': organisme.text.trim(),
        'note': note.text.trim(),
      };
      if (existante == null) {
        await _api.personnelPaie('POST', '/declarations', corps: corps);
      } else {
        await _api.personnelPaie(
          'PATCH',
          '/declarations/${existante['id']}',
          corps: corps,
        );
      }
      await _charger();
    }, 'Déclaration enregistrée.');
  }

  Future<void> _reglesDialog() async {
    final pays = TextEditingController(text: _texte(_regles['pays']));
    final devise = TextEditingController(
      text: _texte(_regles['devise']).isEmpty ? 'FCFA' : _texte(_regles['devise']),
    );
    final organisme = TextEditingController(
      text: _texte(_regles['organisme_social']),
    );
    final impot = TextEditingController(text: _texte(_regles['impot_libelle']));
    final comptable = TextEditingController(
      text: _texte(_regles['comptable_email']),
    );
    final notes = TextEditingController(text: _texte(_regles['notes']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Règles du pays'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Saisies par l’église, validées par son comptable. '
                'Aucun taux prérempli.',
                style: TextStyle(color: PaletteEsc.texteSecondaire),
              ),
              TextField(
                controller: pays,
                decoration: const InputDecoration(labelText: 'Pays'),
              ),
              TextField(
                controller: devise,
                decoration: const InputDecoration(labelText: 'Devise'),
              ),
              TextField(
                controller: organisme,
                decoration: const InputDecoration(
                  labelText: 'Organisme social',
                ),
              ),
              TextField(
                controller: impot,
                decoration: const InputDecoration(labelText: 'Impôt'),
              ),
              TextField(
                controller: comptable,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Courriel du comptable',
                ),
              ),
              TextField(
                controller: notes,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _executer(() async {
      await _api.personnelPaie(
        'PUT',
        '/regles',
        corps: {
          'pays': pays.text.trim(),
          'devise': devise.text.trim().isEmpty ? 'FCFA' : devise.text.trim(),
          'organisme_social': organisme.text.trim(),
          'impot_libelle': impot.text.trim(),
          'comptable_email': comptable.text.trim().isEmpty
              ? null
              : comptable.text.trim(),
          'notes': notes.text.trim(),
        },
      );
      await _charger();
    }, 'Règles enregistrées.');
  }

  Future<void> _rapportAnnuel() async {
    await _executer(() async {
      final r = await _api.personnelPaie(
        'GET',
        '/rapport-annuel?annee=$_annee',
      );
      final rapport =
          (r['rapport'] as Map?)?.cast<String, dynamic>() ?? const {};
      final lignes = _liste(rapport['lignes']);
      final totaux =
          (rapport['totaux'] as Map?)?.cast<String, dynamic>() ?? const {};
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Rapport de fin d’année $_annee'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paies validées seulement. Totaux par personne, prêts pour le comptable.',
                  style: TextStyle(color: PaletteEsc.texteSecondaire),
                ),
                const SizedBox(height: 10),
                if (lignes.isEmpty) const Text('Aucune paie validée cette année.'),
                for (final l in lignes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_texte(l['nom'])),
                    subtitle: Text(
                      '${_entier(l['mois'])} mois · retenues '
                      '${formatFcfa(_entier(l['retenues_fcfa']))}',
                    ),
                    trailing: Text(
                      formatFcfa(_entier(l['net_fcfa'])),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                const Divider(),
                _kv('Base totale', formatFcfa(_entier(totaux['base_fcfa']))),
                _kv(
                  'Avantages totaux',
                  formatFcfa(_entier(totaux['avantages_fcfa'])),
                ),
                _kv(
                  'Retenues totales',
                  formatFcfa(_entier(totaux['retenues_fcfa'])),
                ),
                _kv('Net total', formatFcfa(_entier(totaux['net_fcfa'])), gras: true),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    }, '');
  }

  Future<void> _envoyerComptable() async {
    await _executer(() async {
      final r = await _api.personnelPaie(
        'POST',
        '/comptable/envoyer',
        corps: {'annee': _annee},
      );
      if (r['envoye'] == true) {
        _message('Dossier envoyé au comptable.');
        return;
      }
      if (!mounted) return;
      final dossier = _texte(r['dossier']);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Dossier comptable'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_texte(r['message'])),
                const SizedBox(height: 10),
                SelectableText(dossier),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: dossier));
                if (ctx.mounted) Navigator.pop(ctx);
                _message('Dossier copié.');
              },
              child: const Text('Copier'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    }, '');
  }

  // -- Accès confidentiel ---------------------------------------------------------
  Widget _vueAcces() {
    final autorises = _liste(_acces['roles_autorises']);
    final sans = _liste(_acces['roles_sans_acces']);
    final personnes = _liste(_acces['personnes']);
    final historique = _liste(_acces['historique']);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Accès confidentiel',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Les salaires ne sont jamais publics.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            color: const Color(0xFF111827),
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_outline, color: Colors.white, size: 30),
                  SizedBox(height: 10),
                  Text(
                    'Visible par les responsables nommés',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Admin église, super admin et trésorier seulement. '
                    'Chaque consultation est gardée dans l’historique.',
                    style: TextStyle(color: Color(0xFFC7CEDB)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Qui voit les salaires',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  for (final r in autorises)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: PaletteEsc.bleuPale,
                        child: Icon(Icons.shield_outlined, color: PaletteEsc.bleu),
                      ),
                      title: Text(_texte(r['libelle'])),
                      subtitle: Text(_texte(r['acces'])),
                      trailing: const Chip(label: Text('Accès')),
                    ),
                  for (final r in sans)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: PaletteEsc.surface,
                        child: Icon(Icons.lock_outline),
                      ),
                      title: Text(_texte(r['libelle'])),
                      subtitle: Text(_texte(r['acces'])),
                      trailing: const Chip(label: Text('Aucun accès')),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Personnes avec accès',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (personnes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Text('Aucune personne listée.'),
                    ),
                  for (final p in personnes)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_texte(p['full_name'])),
                      subtitle: Text(_texte(p['email'])),
                      trailing: Chip(label: Text(_texte(p['role']))),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Historique d’accès',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (historique.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Text('Aucune consultation gardée pour le moment.'),
                    ),
                  for (final h in historique)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        _texte(h['action']).replaceFirst('personnel_paie.', ''),
                      ),
                      subtitle: Text(
                        '${_texte(h['auteur'])} · ${_texte(h['created_at'])}',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fiche personne : contrat, avantages, documents, rémunération,
/// congés et absences, historique de paie. Copie de la maquette.
class _FichePersonnel extends StatefulWidget {
  const _FichePersonnel({required this.personneId});
  final String personneId;

  @override
  State<_FichePersonnel> createState() => _FichePersonnelState();
}

class _FichePersonnelState extends State<_FichePersonnel> {
  bool _chargement = true;
  String? _erreur;
  _Json _p = const {};
  List<_Json> _historique = const [];
  List<_Json> _conges = const [];
  final _base = TextEditingController();
  final _avantagesMontant = TextEditingController();
  final _retenues = TextEditingController();
  bool _action = false;

  ApiService get _api => context.read<AppState>().api;
  String? get _role => context.read<AppState>().role;
  bool get _peutValider => _role == 'admin_eglise' || _role == 'super_admin';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    _base.dispose();
    _avantagesMontant.dispose();
    _retenues.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final r = await _api.personnelPaie('GET', '/personnel/${widget.personneId}');
      if (!mounted) return;
      setState(() {
        _p = (r['personne'] as Map?)?.cast<String, dynamic>() ?? {};
        _historique = _liste(r['historique_paie']);
        _conges = _liste(r['conges']);
        _base.text = '${_entier(_p['base_fcfa'])}';
        _avantagesMontant.text = '${_entier(_p['avantages_fcfa'])}';
        _retenues.text = '${_entier(_p['retenues_fcfa'])}';
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = e is ApiException ? e.message : 'Chargement impossible.';
      });
    }
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<void> _patch(_Json corps, String succes) async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await _api.personnelPaie(
        'PATCH',
        '/personnel/${widget.personneId}',
        corps: corps,
      );
      await _charger();
      _message(succes);
    } catch (e) {
      _message(e is ApiException ? e.message : 'Action impossible.');
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  int _lire(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(' ', '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_texte(_p['nom']).isEmpty ? 'Fiche' : _texte(_p['nom'])),
      ),
      body: _chargement
          ? const Center(child: CircularProgressIndicator())
          : _erreur != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_erreur!),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _charger,
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            )
          : _contenu(),
    );
  }

  Widget _kv(String cle, String valeur, {bool gras = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            cle,
            style: const TextStyle(color: PaletteEsc.texteSecondaire),
          ),
        ),
        Flexible(
          child: Text(
            valeur,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: gras ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _section(String titre, List<Widget> enfants) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titre,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          ...enfants,
        ],
      ),
    ),
  );

  Widget _contenu() {
    final type = _texte(_p['type']);
    final avantages = (_p['avantages'] as List?)?.map((e) => '$e').toList() ?? [];
    final documents = _liste(_p['documents']);
    final base = _lire(_base);
    final avantagesMontant = _lire(_avantagesMontant);
    final retenues = _lire(_retenues);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${_types[type] ?? type} · ${_texte(_p['fonction'])}'
          '${_p['actif'] == true ? '' : ' · Archivé'}',
          style: const TextStyle(color: PaletteEsc.texteSecondaire),
        ),
        const SizedBox(height: 12),
        _section('Contrat', [
          _kv('État', _contratStatut(_texte(_p['contrat_statut']))),
          _kv('Type', _texte(_p['contrat_type'])),
          _kv(
            'Début',
            _texte(_p['contrat_debut']).isEmpty
                ? 'À définir'
                : _texte(_p['contrat_debut']),
          ),
          _kv(
            'Fin',
            _texte(_p['contrat_fin']).isEmpty
                ? 'Sans date de fin'
                : _texte(_p['contrat_fin']),
          ),
          _kv('Temps', _texte(_p['temps']).isEmpty ? 'À définir' : _texte(_p['temps'])),
          _kv('Lieu', _texte(_p['lieu']).isEmpty ? 'À définir' : _texte(_p['lieu'])),
          _kv(
            'Déclaration',
            _texte(_p['declaration']).isEmpty
                ? 'À déclarer'
                : _texte(_p['declaration']),
          ),
          _kv(
            'Paiement',
            _modes[_p['mode_paiement']] ?? 'À définir',
          ),
          _kv(
            'Courriel',
            _texte(_p['email']).isEmpty ? 'Non renseigné' : _texte(_p['email']),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton(
                onPressed: _action ? null : _modifierContrat,
                child: const Text('Modifier le contrat'),
              ),
              FilledButton.tonal(
                onPressed: _action ? null : _renouveler,
                child: Text(
                  _p['contrat_statut'] == 'a_renouveler'
                      ? 'Renouveler le contrat'
                      : 'Prolonger le contrat',
                ),
              ),
              TextButton(
                onPressed: _action
                    ? null
                    : () => _patch(
                        {'actif': _p['actif'] != true},
                        _p['actif'] == true
                            ? 'Fiche archivée. Historique gardé.'
                            : 'Fiche réactivée.',
                      ),
                child: Text(_p['actif'] == true ? 'Archiver' : 'Réactiver'),
              ),
            ],
          ),
        ]),
        _section('Avantages', [
          const Text(
            'Touchez pour activer ou retirer.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _avantagesConnus)
                FilterChip(
                  label: Text(a),
                  selected: avantages.contains(a),
                  onSelected: _action
                      ? null
                      : (on) {
                          final copie = [...avantages];
                          if (on) {
                            copie.add(a);
                          } else {
                            copie.remove(a);
                          }
                          _patch(
                            {'avantages': copie},
                            on ? 'Avantage ajouté.' : 'Avantage retiré.',
                          );
                        },
                ),
            ],
          ),
        ]),
        _section('Documents', [
          const Text(
            'Confidentiel. État de réception seulement, aucun fichier public.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 8),
          if (documents.isEmpty) const Text('Aucun document suivi.'),
          for (var i = 0; i < documents.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: PaletteEsc.bleuPale,
                child: Icon(Icons.description_outlined, color: PaletteEsc.bleu),
              ),
              title: Text(_texte(documents[i]['titre'])),
              subtitle: Text(_texte(documents[i]['statut'])),
              trailing: documents[i]['recu'] == true
                  ? const Chip(label: Text('OK'))
                  : TextButton(
                      onPressed: _action
                          ? null
                          : () {
                              final copie = [
                                for (final d in documents) {...d},
                              ];
                              copie[i]['recu'] = true;
                              copie[i]['statut'] = 'Reçu';
                              _patch({'documents': copie}, 'Document marqué reçu.');
                            },
                      child: const Text('Ajouter'),
                    ),
            ),
          OutlinedButton.icon(
            onPressed: _action ? null : () => _ajouterDocument(documents),
            icon: const Icon(Icons.add),
            label: const Text('Suivre un document'),
          ),
        ]),
        _section('Rémunération', [
          TextField(
            controller: _base,
            keyboardType: TextInputType.number,
            enabled: type != 'benevole',
            decoration: InputDecoration(
              labelText: type == 'prestataire'
                  ? 'Honoraires, FCFA'
                  : 'Salaire de base, FCFA',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _avantagesMontant,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Avantages et frais, FCFA',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _retenues,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Retenues, FCFA'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          _kv(
            type == 'prestataire' ? 'Honoraires' : 'Salaire de base',
            formatFcfa(base),
          ),
          _kv('Avantages et frais', '+ ${formatFcfa(avantagesMontant)}'),
          _kv('Retenues', '- ${formatFcfa(retenues)}'),
          _kv(
            'Net à payer',
            formatFcfa(base + avantagesMontant - retenues),
            gras: true,
          ),
          const SizedBox(height: 8),
          const Text(
            'Retenues saisies par l’église. Taux du pays à configurer. '
            'Aucun taux inventé.',
            style: TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _action
                ? null
                : () => _patch(
                    {
                      'base_fcfa': type == 'benevole' ? 0 : base,
                      'avantages_fcfa': avantagesMontant,
                      'retenues_fcfa': retenues,
                    },
                    'Montants enregistrés.',
                  ),
            child: const Text('Enregistrer'),
          ),
        ]),
        _section('Congés et absences', [
          _kv(
            'Congés restants',
            type == 'benevole' || type == 'prestataire'
                ? 'Non applicable'
                : '${_entier(_p['conges_restants'])} jours',
          ),
          if (_conges.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Aucune demande.'),
            ),
          for (final c in _conges)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${_texte(c['debut'])} au ${_texte(c['fin'])}'),
              subtitle: Text(_texte(c['motif'])),
              trailing: Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: Text(switch (c['statut']) {
                      'valide' => 'Validé',
                      'refuse' => 'Refusé',
                      _ => 'À valider',
                    }),
                  ),
                  if (c['statut'] == 'demande' && _peutValider) ...[
                    IconButton(
                      tooltip: 'Valider',
                      icon: const Icon(Icons.check, color: Color(0xFF12805C)),
                      onPressed: _action
                          ? null
                          : () => _deciderConge(c, 'valide'),
                    ),
                    IconButton(
                      tooltip: 'Refuser',
                      icon: const Icon(Icons.close, color: PaletteEsc.rouge),
                      onPressed: _action
                          ? null
                          : () => _deciderConge(c, 'refuse'),
                    ),
                  ],
                ],
              ),
            ),
          if (type != 'benevole' && type != 'prestataire')
            OutlinedButton(
              onPressed: _action ? null : _demanderConge,
              child: const Text('Demander un congé'),
            ),
        ]),
        _section('Historique de paie', [
          if (_historique.isEmpty)
            const Text('Aucune paie pour cette personne.'),
          for (final h in _historique)
            _kv(
              '${_moisFr[_entier(h['mois']) - 1]} ${_entier(h['annee'])}',
              '${formatFcfa(_entier(h['net_fcfa']))} · '
              '${h['paye'] == true ? 'Payé' : h['paie_statut'] == 'validee' ? 'À payer' : 'Brouillon'}',
            ),
        ]),
      ],
    );
  }

  Future<void> _modifierContrat() async {
    final fonction = TextEditingController(text: _texte(_p['fonction']));
    final email = TextEditingController(text: _texte(_p['email']));
    final telephone = TextEditingController(text: _texte(_p['telephone']));
    final contratType = TextEditingController(text: _texte(_p['contrat_type']));
    final debut = TextEditingController(text: _texte(_p['contrat_debut']));
    final fin = TextEditingController(text: _texte(_p['contrat_fin']));
    final temps = TextEditingController(text: _texte(_p['temps']));
    final lieu = TextEditingController(text: _texte(_p['lieu']));
    final declaration = TextEditingController(text: _texte(_p['declaration']));
    final conges = TextEditingController(text: '${_entier(_p['conges_restants'])}');
    var statut = _texte(_p['contrat_statut']);
    var mode = _texte(_p['mode_paiement']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Contrat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: fonction,
                  decoration: const InputDecoration(labelText: 'Fonction'),
                ),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Courriel'),
                ),
                TextField(
                  controller: telephone,
                  decoration: const InputDecoration(labelText: 'Téléphone'),
                ),
                TextField(
                  controller: contratType,
                  decoration: const InputDecoration(labelText: 'Type de contrat'),
                ),
                DropdownButton<String>(
                  value: statut.isEmpty ? 'a_signer' : statut,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'a_signer', child: Text('À signer')),
                    DropdownMenuItem(value: 'signe', child: Text('Signé')),
                    DropdownMenuItem(
                      value: 'a_renouveler',
                      child: Text('À renouveler'),
                    ),
                    DropdownMenuItem(
                      value: 'facture_recue',
                      child: Text('Facture reçue'),
                    ),
                    DropdownMenuItem(value: 'termine', child: Text('Terminé')),
                  ],
                  onChanged: (v) => setLocal(() => statut = v ?? statut),
                ),
                TextField(
                  controller: debut,
                  decoration: const InputDecoration(
                    labelText: 'Début, AAAA-MM-JJ',
                  ),
                ),
                TextField(
                  controller: fin,
                  decoration: const InputDecoration(
                    labelText: 'Fin, AAAA-MM-JJ, vide si sans fin',
                  ),
                ),
                TextField(
                  controller: temps,
                  decoration: const InputDecoration(
                    labelText: 'Temps, exemple temps plein',
                  ),
                ),
                TextField(
                  controller: lieu,
                  decoration: const InputDecoration(labelText: 'Lieu'),
                ),
                TextField(
                  controller: declaration,
                  decoration: const InputDecoration(
                    labelText: 'Déclaration, exemple déclaré',
                  ),
                ),
                DropdownButton<String>(
                  value: _modes.containsKey(mode) ? mode : null,
                  hint: const Text('Mode de paiement'),
                  isExpanded: true,
                  items: [
                    for (final m in _modes.entries)
                      DropdownMenuItem(value: m.key, child: Text(m.value)),
                  ],
                  onChanged: (v) => setLocal(() => mode = v ?? ''),
                ),
                TextField(
                  controller: conges,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Congés restants, jours',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _patch(
      {
        'fonction': fonction.text.trim(),
        'email': email.text.trim().isEmpty ? null : email.text.trim(),
        'telephone': telephone.text.trim().isEmpty
            ? null
            : telephone.text.trim(),
        'contrat_type': contratType.text.trim(),
        'contrat_statut': statut,
        'contrat_debut': debut.text.trim().isEmpty ? null : debut.text.trim(),
        'contrat_fin': fin.text.trim().isEmpty ? null : fin.text.trim(),
        'temps': temps.text.trim(),
        'lieu': lieu.text.trim(),
        'declaration': declaration.text.trim(),
        'mode_paiement': mode.isEmpty ? null : mode,
        'conges_restants': int.tryParse(conges.text.trim()) ?? 0,
      },
      'Contrat enregistré.',
    );
  }

  Future<void> _renouveler() async {
    final fin = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renouveler le contrat'),
        content: TextField(
          controller: fin,
          decoration: const InputDecoration(
            labelText: 'Nouvelle fin, AAAA-MM-JJ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Renouveler'),
          ),
        ],
      ),
    );
    if (ok != true || fin.text.trim().isEmpty) return;
    if (_action) return;
    setState(() => _action = true);
    try {
      await _api.personnelPaie(
        'POST',
        '/personnel/${widget.personneId}/renouveler',
        corps: {'contrat_fin': fin.text.trim()},
      );
      await _charger();
      _message('Contrat renouvelé.');
    } catch (e) {
      _message(e is ApiException ? e.message : 'Action impossible.');
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _ajouterDocument(List<_Json> documents) async {
    final titre = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Suivre un document'),
        content: TextField(
          controller: titre,
          decoration: const InputDecoration(labelText: 'Titre du document'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok != true || titre.text.trim().isEmpty) return;
    await _patch(
      {
        'documents': [
          ...documents,
          {'titre': titre.text.trim(), 'statut': 'À recevoir', 'recu': false},
        ],
      },
      'Document ajouté au suivi.',
    );
  }

  Future<void> _demanderConge() async {
    final debut = TextEditingController();
    final fin = TextEditingController();
    final motif = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Demander un congé'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: debut,
              decoration: const InputDecoration(labelText: 'Début, AAAA-MM-JJ'),
            ),
            TextField(
              controller: fin,
              decoration: const InputDecoration(labelText: 'Fin, AAAA-MM-JJ'),
            ),
            TextField(
              controller: motif,
              decoration: const InputDecoration(labelText: 'Motif'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Envoyer la demande'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (_action) return;
    setState(() => _action = true);
    try {
      await _api.personnelPaie(
        'POST',
        '/personnel/${widget.personneId}/conges',
        corps: {
          'debut': debut.text.trim(),
          'fin': fin.text.trim(),
          'motif': motif.text.trim(),
        },
      );
      await _charger();
      _message('Demande envoyée. Validation par l’admin église.');
    } catch (e) {
      _message(e is ApiException ? e.message : 'Action impossible.');
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _deciderConge(_Json conge, String statut) async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await _api.personnelPaie(
        'PATCH',
        '/conges/${conge['id']}',
        corps: {'statut': statut},
      );
      await _charger();
      _message(statut == 'valide' ? 'Congé validé.' : 'Congé refusé.');
    } catch (e) {
      _message(e is ApiException ? e.message : 'Action impossible.');
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }
}
