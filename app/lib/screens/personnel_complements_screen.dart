import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

/// Point d'entrée unique des compléments Personnel.
/// Même écran téléphone et logiciel, depuis Personnel et paie.
class PersonnelComplementsEntree extends StatelessWidget {
  const PersonnelComplementsEntree({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed:
            () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const PersonnelComplementsScreen(),
              ),
            ),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
        icon: const Icon(Icons.folder_open_outlined, size: 18),
        label: const Text('Accès, congés, documents, rapport'),
      ),
    );
  }
}

/// Accès nommé, congés, documents archivés, règles pays déclarées,
/// rapport annuel. Aucun solde, aucun taux, aucune loi inventés.
/// Serveur seul juge des droits, lecture ou gestion.
class PersonnelComplementsScreen extends StatefulWidget {
  const PersonnelComplementsScreen({super.key});

  @override
  State<PersonnelComplementsScreen> createState() =>
      _PersonnelComplementsScreenState();
}

const _onglets = ['Accès', 'Congés', 'Documents', 'Règles pays', 'Rapport'];
const _libellesConge = {
  'demande': 'En demande',
  'approuve': 'Approuvé',
  'refuse': 'Refusé',
  'annule': 'Annulé',
};
const _libellesRole = {
  'admin_eglise': 'Admin église',
  'tresorier': 'Trésorier',
  'responsable_culte': 'Responsable de culte',
  'membre': 'Membre',
};

String _date(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String _montant(Object? v) {
  final n = (v as num?)?.toInt() ?? 0;
  final s = n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(?:\d{3})+$)'),
    (m) => '${m[1]} ',
  );
  return '$s FCFA';
}

class _PersonnelComplementsScreenState
    extends State<PersonnelComplementsScreen> {
  int _onglet = 0;
  int _annee = DateTime.now().year;
  bool _chargement = true;
  bool _archives = false;
  String? _erreur;
  String? _niveau;
  bool _peutGererAcces = false;
  List<Map<String, dynamic>> _acces = [];
  List<Map<String, dynamic>> _candidats = [];
  List<Map<String, dynamic>> _personnel = [];
  List<Map<String, dynamic>> _conges = [];
  List<Map<String, dynamic>>? _documents;
  List<Map<String, dynamic>> _regles = [];
  Map<String, dynamic> _rapport = {};

  bool get _gestion => _niveau == 'gestion';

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
    final api = context.read<AppState>().api;
    try {
      final acces = await api.accesPersonnel();
      _niveau = acces['mon_niveau'] as String?;
      _peutGererAcces = acces['peut_gerer_acces'] == true;
      _acces = _liste(acces['acces']);
      _candidats = _liste(acces['candidats']);
      if (_niveau == null) {
        if (mounted) setState(() => _chargement = false);
        return;
      }
      final resultats = await Future.wait<Object?>([
        api.listePersonnel(),
        api.listeCongesPersonnel(annee: '$_annee'),
        api
            .listeDocumentsPersonnel(archives: _archives)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        api.listeReglesPaysPersonnel(),
        api.rapportAnnuelPersonnel(annee: '$_annee'),
      ]);
      if (!mounted) return;
      setState(() {
        _personnel = resultats[0] as List<Map<String, dynamic>>;
        _conges = resultats[1] as List<Map<String, dynamic>>;
        _documents = resultats[2] as List<Map<String, dynamic>>?;
        _regles = resultats[3] as List<Map<String, dynamic>>;
        _rapport = resultats[4] as Map<String, dynamic>;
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

  List<Map<String, dynamic>> _liste(Object? v) =>
      (v as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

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

  Widget _bouton(String libelle, VoidCallback? onTap, {bool plein = false}) {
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

  Widget _carte({
    required String titre,
    required String detail,
    List<Widget> actions = const [],
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titre,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vide(String texte) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      texte,
      style: const TextStyle(color: PaletteEsc.texteSecondaire),
    ),
  );

  Widget _anneeBarre() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Année précédente',
          onPressed: () {
            _annee--;
            _charger();
          },
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            'Année $_annee',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Année suivante',
          onPressed: () {
            _annee++;
            _charger();
          },
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Personnel, compléments')),
      body:
          _chargement
              ? const Center(
                child: CircularProgressIndicator(color: PaletteEsc.bleu),
              )
              : _erreur != null
              ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    _erreur!,
                    style: const TextStyle(color: PaletteEsc.rouge),
                  ),
                  const SizedBox(height: 12),
                  _bouton('Réessayer', _charger, plein: true),
                ],
              )
              : _niveau == null
              ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _vide('Accès Personnel refusé pour ce compte.'),
                  const Text(
                    'Un admin peut nommer un accès lecture ou gestion.',
                    style: TextStyle(color: PaletteEsc.texteSecondaire),
                  ),
                ],
              )
              : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _onglets.length; i++)
                        ChoiceChip(
                          label: Text(_onglets[i]),
                          selected: _onglet == i,
                          showCheckmark: false,
                          selectedColor: PaletteEsc.bleu,
                          backgroundColor: PaletteEsc.surface,
                          side: const BorderSide(color: PaletteEsc.ligne),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color:
                                _onglet == i
                                    ? PaletteEsc.blanc
                                    : PaletteEsc.texte,
                          ),
                          onSelected: (_) => setState(() => _onglet = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_onglet == 0) ..._vueAcces(),
                  if (_onglet == 1) ..._vueConges(),
                  if (_onglet == 2) ..._vueDocuments(),
                  if (_onglet == 3) ..._vueRegles(),
                  if (_onglet == 4) ..._vueRapport(),
                ],
              ),
    );
  }

  // -- Accès nommé ---------------------------------------------------------
  List<Widget> _vueAcces() {
    return [
      Text(
        'Mon niveau : ${_niveau == 'gestion' ? 'Gestion' : 'Lecture'}',
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      const Text(
        'Lecture voit sans modifier. Gestion modifie. Révocation immédiate.',
        style: TextStyle(color: PaletteEsc.texteSecondaire),
      ),
      const SizedBox(height: 16),
      if (!_peutGererAcces)
        _vide('Seul un admin nomme ou révoque un accès.')
      else ...[
        Row(
          children: [
            const Expanded(
              child: Text(
                'Accès nommés et historique',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            _bouton('Nommer', _nommerAcces, plein: true),
          ],
        ),
        const SizedBox(height: 12),
        if (_acces.isEmpty) _vide('Aucun accès nommé.'),
        for (final a in _acces)
          _carte(
            titre: '${a['utilisateur_nom'] ?? a['utilisateur_email'] ?? ''}',
            detail:
                '${a['niveau'] == 'gestion' ? 'Gestion' : 'Lecture'}'
                ' · ${a['statut'] == 'actif' ? 'Actif' : 'Révoqué'}'
                '${a['utilisateur_role'] == null ? '' : ' · ${_libellesRole[a['utilisateur_role']] ?? a['utilisateur_role']}'}'
                '\nAttribué le ${_date(a['created_at'])}'
                '${a['attribue_par_nom'] == null ? '' : ' par ${a['attribue_par_nom']}'}'
                '${a['statut'] == 'revoque' ? '\nRévoqué le ${_date(a['revoque_le'])}' : ''}'
                '${a['revoque_par_nom'] == null ? '' : ' par ${a['revoque_par_nom']}'}'
                '${a['motif'] == null ? '' : '\n${a['motif']}'}',
            actions: [
              if (a['statut'] == 'actif')
                _bouton(
                  'Révoquer',
                  () => _action(
                    () async => context
                        .read<AppState>()
                        .api
                        .revoquerAccesPersonnel('${a['id']}'),
                    'Accès révoqué.',
                  ),
                ),
            ],
          ),
      ],
    ];
  }

  Future<void> _nommerAcces() async {
    final api = context.read<AppState>().api;
    final candidats =
        _candidats
            .where(
              (c) =>
                  !{
                    'admin_eglise',
                    'tresorier',
                    'super_admin',
                  }.contains(c['role']),
            )
            .toList();
    if (candidats.isEmpty) {
      showSuccess(context, 'Aucune personne à nommer dans cette église.');
      return;
    }
    var userId = '${candidats.first['user_id']}';
    var niveau = 'lecture';
    final motif = TextEditingController();
    final ok = await _dialogue(
      titre: 'Nommer un accès',
      champs:
          (setLocal) => [
            _choixPersonne(
              libelle: 'Personne',
              valeur: userId,
              options: [
                for (final c in candidats)
                  (
                    '${c['user_id']}',
                    '${c['full_name'] ?? c['email'] ?? ''} · ${_libellesRole[c['role']] ?? c['role']}',
                  ),
              ],
              onChanged: (v) => setLocal(() => userId = v),
            ),
            const SizedBox(height: 14),
            _choixNiveau(
              valeur: niveau,
              onChanged: (v) => setLocal(() => niveau = v),
            ),
            const SizedBox(height: 14),
            _champ(motif, 'Motif, facultatif'),
          ],
      valider: 'Nommer',
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.attribuerAccesPersonnel({
        'user_id': userId,
        'niveau': niveau,
        if (motif.text.trim().isNotEmpty) 'motif': motif.text.trim(),
      }),
      'Accès attribué.',
    );
  }

  // -- Congés ---------------------------------------------------------------
  List<Widget> _vueConges() {
    return [
      _anneeBarre(),
      const SizedBox(height: 8),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Registre des congés',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          if (_gestion) _bouton('Ajouter', _ajouterConge, plein: true),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'Aucun solde calculé. Chevauchement refusé à la validation.',
        style: TextStyle(color: PaletteEsc.texteSecondaire),
      ),
      const SizedBox(height: 12),
      if (_conges.isEmpty) _vide('Aucun congé cette année.'),
      for (final c in _conges)
        _carte(
          titre: '${c['personnel_nom']} · ${c['libelle']}',
          detail:
              '${_date(c['date_debut'])} au ${_date(c['date_fin'])}'
              ' · ${c['jours']} jour${c['jours'] == 1 ? '' : 's'}'
              ' · ${_libellesConge[c['statut']] ?? c['statut']}'
              '${c['motif'] == null ? '' : '\n${c['motif']}'}',
          actions: [
            if (_gestion && c['statut'] == 'demande') ...[
              _bouton(
                'Approuver',
                () => _statutConge(c, 'approuve', 'Congé approuvé.'),
                plein: true,
              ),
              _bouton(
                'Refuser',
                () => _statutConge(c, 'refuse', 'Congé refusé.'),
              ),
            ],
            if (_gestion &&
                (c['statut'] == 'demande' || c['statut'] == 'approuve'))
              _bouton(
                'Annuler',
                () => _statutConge(c, 'annule', 'Congé annulé.'),
              ),
          ],
        ),
    ];
  }

  void _statutConge(Map<String, dynamic> c, String statut, String succes) {
    _action(
      () async => context.read<AppState>().api.statutCongePersonnel(
        '${c['id']}',
        statut,
      ),
      succes,
    );
  }

  Future<void> _ajouterConge() async {
    if (_personnel.isEmpty) {
      showSuccess(context, 'Ajoutez d’abord une personne au personnel.');
      return;
    }
    final api = context.read<AppState>().api;
    var personnelId = '${_personnel.first['id']}';
    final libelle = TextEditingController(text: 'Congé annuel');
    final debut = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    final fin = TextEditingController(text: debut.text);
    final motif = TextEditingController();
    final ok = await _dialogue(
      titre: 'Ajouter un congé',
      champs:
          (setLocal) => [
            _choixPersonne(
              libelle: 'Personne',
              valeur: personnelId,
              options: [
                for (final p in _personnel) ('${p['id']}', '${p['nom']}'),
              ],
              onChanged: (v) => setLocal(() => personnelId = v),
            ),
            const SizedBox(height: 14),
            _champ(libelle, 'Libellé'),
            const SizedBox(height: 14),
            _champ(debut, 'Début', indice: 'AAAA-MM-JJ'),
            const SizedBox(height: 14),
            _champ(fin, 'Fin', indice: 'AAAA-MM-JJ'),
            const SizedBox(height: 14),
            _champ(motif, 'Motif, facultatif'),
          ],
      valider: 'Enregistrer',
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.creerCongePersonnel({
        'personnel_id': personnelId,
        'libelle': libelle.text.trim(),
        'date_debut': debut.text.trim(),
        'date_fin': fin.text.trim(),
        if (motif.text.trim().isNotEmpty) 'motif': motif.text.trim(),
      }),
      'Congé enregistré.',
    );
  }

  // -- Documents --------------------------------------------------------------
  List<Widget> _vueDocuments() {
    final documents = _documents;
    return [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Documents du personnel',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          if (documents != null)
            _bouton('Ajouter', _ajouterDocument, plein: true),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'Accès gestion seulement. Archivage gardé dans le registre.',
        style: TextStyle(color: PaletteEsc.texteSecondaire),
      ),
      const SizedBox(height: 12),
      if (documents == null)
        _vide('Documents réservés au niveau gestion.')
      else ...[
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Actifs'),
              selected: !_archives,
              showCheckmark: false,
              onSelected: (_) {
                _archives = false;
                _charger();
              },
            ),
            ChoiceChip(
              label: const Text('Archivés'),
              selected: _archives,
              showCheckmark: false,
              onSelected: (_) {
                _archives = true;
                _charger();
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (documents.isEmpty)
          _vide(
            _archives ? 'Aucun document archivé.' : 'Aucun document actif.',
          ),
        for (final d in documents)
          _carte(
            titre: '${d['titre']}',
            detail:
                '${d['personnel_nom']} · ${d['categorie']}'
                '${d['reference'] == null ? '' : ' · Réf. ${d['reference']}'}'
                '${d['date_document'] == null ? '' : ' · ${_date(d['date_document'])}'}'
                '${d['notes'] == null ? '' : '\n${d['notes']}'}',
            actions: [
              _bouton(
                d['archive'] == true ? 'Désarchiver' : 'Archiver',
                () => _action(
                  () async =>
                      context.read<AppState>().api.archivageDocumentPersonnel(
                        '${d['id']}',
                        d['archive'] != true,
                      ),
                  d['archive'] == true
                      ? 'Document désarchivé.'
                      : 'Document archivé.',
                ),
              ),
            ],
          ),
      ],
    ];
  }

  Future<void> _ajouterDocument() async {
    if (_personnel.isEmpty) {
      showSuccess(context, 'Ajoutez d’abord une personne au personnel.');
      return;
    }
    final api = context.read<AppState>().api;
    var personnelId = '${_personnel.first['id']}';
    final titre = TextEditingController();
    final categorie = TextEditingController(text: 'Contrat');
    final reference = TextEditingController();
    final date = TextEditingController();
    final notes = TextEditingController();
    final ok = await _dialogue(
      titre: 'Ajouter un document',
      champs:
          (setLocal) => [
            _choixPersonne(
              libelle: 'Personne',
              valeur: personnelId,
              options: [
                for (final p in _personnel) ('${p['id']}', '${p['nom']}'),
              ],
              onChanged: (v) => setLocal(() => personnelId = v),
            ),
            const SizedBox(height: 14),
            _champ(titre, 'Titre'),
            const SizedBox(height: 14),
            _champ(categorie, 'Catégorie'),
            const SizedBox(height: 14),
            _champ(reference, 'Référence, facultatif'),
            const SizedBox(height: 14),
            _champ(date, 'Date, facultatif', indice: 'AAAA-MM-JJ'),
            const SizedBox(height: 14),
            _champ(notes, 'Notes, facultatif'),
          ],
      valider: 'Enregistrer',
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.creerDocumentPersonnel({
        'personnel_id': personnelId,
        'titre': titre.text.trim(),
        'categorie':
            categorie.text.trim().isEmpty ? 'Autre' : categorie.text.trim(),
        if (reference.text.trim().isNotEmpty)
          'reference': reference.text.trim(),
        if (date.text.trim().isNotEmpty) 'date_document': date.text.trim(),
        if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
      }),
      'Document enregistré.',
    );
  }

  // -- Règles pays -------------------------------------------------------------
  List<Widget> _vueRegles() {
    return [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Règles pays déclarées',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          if (_gestion) _bouton('Déclarer', _ajouterRegle, plein: true),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'Texte déclaré par votre église. Aucune loi ajoutée ici.',
        style: TextStyle(color: PaletteEsc.texteSecondaire),
      ),
      const SizedBox(height: 12),
      if (_regles.isEmpty) _vide('Aucune règle déclarée.'),
      for (final r in _regles)
        _carte(
          titre: '${r['pays']} · ${r['titre']}',
          detail:
              '${r['description']}'
              '${r['reference_declaree'] == null ? '' : '\nRéférence déclarée : ${r['reference_declaree']}'}'
              '${r['date_effet'] == null ? '' : '\nEffet le ${_date(r['date_effet'])}'}'
              '\n${r['actif'] == true ? 'Active' : 'Inactive'}',
          actions: [
            if (_gestion)
              _bouton(
                r['actif'] == true ? 'Désactiver' : 'Activer',
                () => _action(
                  () async =>
                      context.read<AppState>().api.corrigerReglePaysPersonnel(
                        '${r['id']}',
                        {'actif': r['actif'] != true},
                      ),
                  r['actif'] == true ? 'Règle désactivée.' : 'Règle activée.',
                ),
              ),
          ],
        ),
    ];
  }

  Future<void> _ajouterRegle() async {
    final api = context.read<AppState>().api;
    final pays = TextEditingController();
    final titre = TextEditingController();
    final description = TextEditingController();
    final reference = TextEditingController();
    final dateEffet = TextEditingController();
    final ok = await _dialogue(
      titre: 'Déclarer une règle pays',
      champs:
          (_) => [
            _champ(pays, 'Pays'),
            const SizedBox(height: 14),
            _champ(titre, 'Titre'),
            const SizedBox(height: 14),
            _champ(description, 'Description déclarée'),
            const SizedBox(height: 14),
            _champ(reference, 'Référence déclarée, facultatif'),
            const SizedBox(height: 14),
            _champ(dateEffet, 'Date d’effet, facultatif', indice: 'AAAA-MM-JJ'),
          ],
      valider: 'Déclarer',
    );
    if (ok != true || !mounted) return;
    await _action(
      () async => api.creerReglePaysPersonnel({
        'pays': pays.text.trim(),
        'titre': titre.text.trim(),
        'description': description.text.trim(),
        if (reference.text.trim().isNotEmpty)
          'reference_declaree': reference.text.trim(),
        if (dateEffet.text.trim().isNotEmpty)
          'date_effet': dateEffet.text.trim(),
      }),
      'Règle déclarée.',
    );
  }

  // -- Rapport annuel ------------------------------------------------------------
  List<Widget> _vueRapport() {
    final r = _rapport;
    final mois = _liste(r['mois']);
    Widget ligne(String libelle, String valeur) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(libelle)),
          Text(valeur, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
    return [
      _anneeBarre(),
      const SizedBox(height: 8),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Rapport annuel Personnel',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          _bouton('PDF', _partagerRapport, plein: true),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'Totaux réels des paies enregistrées. Aucun taux calculé.',
        style: TextStyle(color: PaletteEsc.texteSecondaire),
      ),
      const SizedBox(height: 12),
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              ligne('Effectif actif', '${r['effectif_actif'] ?? 0}'),
              ligne('Employés', '${r['employes'] ?? 0}'),
              ligne('Prestataires', '${r['prestataires'] ?? 0}'),
              ligne('Bénévoles', '${r['benevoles'] ?? 0}'),
              const Divider(height: 16, color: PaletteEsc.ligne),
              ligne('Paies payées', '${r['paies_payees'] ?? 0}'),
              ligne('Masse brute payée', _montant(r['masse_brute_payee_fcfa'])),
              ligne(
                'Avantages déclarés payés',
                _montant(r['total_avantages_payes_fcfa']),
              ),
              ligne(
                'Retenues déclarées payées',
                _montant(r['total_retenues_payees_fcfa']),
              ),
              ligne('Masse nette payée', _montant(r['masse_nette_payee_fcfa'])),
              ligne(
                'Reste validé à payer',
                _montant(r['reste_valide_a_payer_fcfa']),
              ),
              const Divider(height: 16, color: PaletteEsc.ligne),
              ligne(
                'Déclarations déposées',
                '${r['declarations_deposees'] ?? 0}',
              ),
              ligne('Congés approuvés', '${r['conges_approuves'] ?? 0}'),
              ligne(
                'Jours de congés approuvés',
                '${r['jours_conges_approuves'] ?? 0}',
              ),
              ligne('Documents actifs', '${r['documents_actifs'] ?? 0}'),
              ligne('Documents archivés', '${r['documents_archives'] ?? 0}'),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Mois par mois',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      if (mois.isEmpty) _vide('Aucune paie cette année.'),
      for (final m in mois)
        _carte(
          titre: '${m['periode']}',
          detail:
              '${m['paies_payees']} paie${m['paies_payees'] == 1 ? '' : 's'} payée${m['paies_payees'] == 1 ? '' : 's'}'
              ' · Net ${_montant(m['masse_nette_payee_fcfa'])}',
        ),
    ];
  }

  Future<void> _partagerRapport() async {
    final api = context.read<AppState>().api;
    try {
      final bytes = await api.telechargerRapportAnnuelPersonnel('$_annee');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: 'rapport-personnel-$_annee.pdf',
              mimeType: 'application/pdf',
            ),
          ],
          subject: 'Rapport annuel Personnel $_annee',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  // -- Dialogues -------------------------------------------------------------------
  Widget _champ(
    TextEditingController controleur,
    String etiquette, {
    String? indice,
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
          decoration: InputDecoration(hintText: indice),
        ),
      ],
    );
  }

  Widget _choixPersonne({
    required String libelle,
    required String valeur,
    required List<(String, String)> options,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          libelle,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: valeur,
          isExpanded: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            for (final o in options)
              DropdownMenuItem(
                value: o.$1,
                child: Text(o.$2, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _choixNiveau({
    required String valeur,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Niveau',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final o in const [
              ('lecture', 'Lecture'),
              ('gestion', 'Gestion'),
            ])
              ChoiceChip(
                label: Text(o.$2),
                selected: valeur == o.$1,
                showCheckmark: false,
                selectedColor: PaletteEsc.bleu,
                backgroundColor: PaletteEsc.surface,
                side: const BorderSide(color: PaletteEsc.ligne),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: valeur == o.$1 ? PaletteEsc.blanc : PaletteEsc.texte,
                ),
                onSelected: (_) => onChanged(o.$1),
              ),
          ],
        ),
      ],
    );
  }

  Future<bool?> _dialogue({
    required String titre,
    required List<Widget> Function(StateSetter setLocal) champs,
    required String valider,
  }) {
    final largeur = MediaQuery.sizeOf(context).width - 64;
    return showDialog<bool>(
      context: context,
      builder:
          (dialog) => StatefulBuilder(
            builder:
                (dialog, setLocal) => AlertDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  title: Text(titre),
                  content: SizedBox(
                    width: largeur > 520 ? 520 : largeur,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: champs(setLocal),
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
                      child: Text(valider),
                    ),
                  ],
                ),
          ),
    );
  }
}
