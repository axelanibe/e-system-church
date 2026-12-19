import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

/// Pare-feu nom ministère, maquette validée Axel.
/// Blocage, rattachement annexe, preuve distincte, attente.
/// Aucun compte avant décision Plateforme.
class PareFeuBlocageScreen extends StatefulWidget {
  const PareFeuBlocageScreen({
    super.key,
    required this.payload,
    required this.pareFeu,
  });

  final Map<String, dynamic> payload;
  final Map<String, dynamic> pareFeu;

  @override
  State<PareFeuBlocageScreen> createState() => _PareFeuBlocageScreenState();
}

class _PareFeuBlocageScreenState extends State<PareFeuBlocageScreen> {
  String _etape = 'choix';
  bool _envoi = false;
  String? _erreur;
  final _membres = TextEditingController(text: '14');
  final Set<String> _preuves = {'document_officiel'};
  String? _documentNom;
  String? _documentBase64;

  Map<String, dynamic> get _ministere =>
      Map<String, dynamic>.from(widget.pareFeu['ministere'] as Map? ?? {});
  List<String> get _signaux => [
    for (final s in (widget.pareFeu['signaux'] as List? ?? const [])) '$s',
  ];

  @override
  void dispose() {
    _membres.dispose();
    super.dispose();
  }

  Future<void> _choisirDocument() async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    final file = result?.files.single;
    if (file == null) return;
    if (file.size > 2 * 1024 * 1024 || file.bytes == null) {
      setState(() => _erreur = 'Document 2 Mo maximum.');
      return;
    }
    setState(() {
      _documentNom = file.name;
      _documentBase64 = base64Encode(file.bytes!);
      _erreur = null;
    });
  }

  Future<void> _envoyer(String type) async {
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final payload = Map<String, dynamic>.from(widget.payload);
      payload['type'] = type;
      payload['mere_id'] = _ministere['id'];
      payload['membres_estimes'] = int.tryParse(_membres.text.trim()) ?? 0;
      payload['preuves'] = _preuves.toList();
      if (_documentBase64 != null) {
        payload['document'] = {
          'nom': _documentNom,
          'base64': _documentBase64,
        };
      }
      await context.read<AppState>().api.demandePareFeu(payload);
      if (mounted) setState(() => _etape = 'attente');
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _stats(List<(String, String)> stats) => Row(
    children: [
      for (final stat in stats) ...[
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              color: PaletteEsc.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  stat.$1,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  stat.$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (stat != stats.last) const SizedBox(width: 8),
      ],
    ],
  );

  Widget _choix(String titre, String sousTitre, IconData icone, VoidCallback fn) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: fn,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(color: PaletteEsc.ligne),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: PaletteEsc.bleuPale,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icone, color: PaletteEsc.bleu),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titre,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          sousTitre,
                          style: const TextStyle(
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _corps() {
    final nom = '${_ministere['nom'] ?? 'Ministère existant'}';
    final lieu = [
      _ministere['ville'],
      _ministere['pays'],
    ].where((e) => '$e'.trim().isNotEmpty && e != null).join(', ');
    switch (_etape) {
      case 'annexe':
        final estimes = int.tryParse(_membres.text.trim()) ?? 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Demande de rattachement',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const Text(
              'L’annexe rejoint la mère. Jamais de compte gratuit séparé.',
            ),
            const SizedBox(height: 16),
            _choix(nom, 'Église mère, $lieu', Icons.church, () {}),
            TextField(
              controller: _membres,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Membres estimés',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text(
              'Compteur commun. $estimes membres estimés ajoutés à la mère et ses annexes. Plafond gratuit 50.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _envoi ? null : () => _envoyer('annexe'),
              child: Text(_envoi ? 'Envoi…' : 'Envoyer la demande'),
            ),
          ],
        );
      case 'distincte':
        const preuves = {
          'document_officiel':
              'Document officiel, récépissé, statuts ou enregistrement',
          'adresse_differente': 'Adresse du temple différente',
          'responsable_different': 'Responsable différent',
          'anciennete': 'Ancienneté prouvée, photos datées ou archives',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Preuve église distincte',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Même nom, autre église. Prouve la différence, la Plateforme décide.',
            ),
            const SizedBox(height: 12),
            for (final preuve in preuves.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _preuves.contains(preuve.key),
                title: Text(preuve.value),
                onChanged: (v) => setState(() {
                  v == true
                      ? _preuves.add(preuve.key)
                      : _preuves.remove(preuve.key);
                }),
              ),
            OutlinedButton.icon(
              onPressed: _choisirDocument,
              icon: const Icon(Icons.upload_file),
              label: Text(_documentNom ?? 'Ajouter un document'),
            ),
            const SizedBox(height: 12),
            const Text('Aucun compte pendant l’examen.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _envoi ? null : () => _envoyer('distincte'),
              child: Text(_envoi ? 'Envoi…' : 'Envoyer les preuves'),
            ),
          ],
        );
      case 'attente':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.schedule, size: 64, color: PaletteEsc.bleu),
            const SizedBox(height: 14),
            const Text(
              'En vérification',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Demande reçue. La Plateforme examine, réponse par courriel.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            _stats(const [
              ('0', 'Compte créé'),
              ('0', 'Accès ouvert'),
              ('48 h', 'Délai visé'),
            ]),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).popUntil((r) => r.isFirst),
              child: const Text('Retour accueil'),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.shield_outlined, size: 64, color: PaletteEsc.bleu),
            const SizedBox(height: 14),
            const Text(
              'Ce nom existe déjà',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Inscription bloquée. La Plateforme vérifie avant toute décision.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            _choix(nom, lieu, Icons.church, () {}),
            if (_signaux.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Signaux, ${_signaux.join(', ')}.'),
              ),
            _stats(const [
              ('0', 'Compte créé'),
              ('0', 'Accès ouvert'),
              ('1', 'Vérification'),
            ]),
            const SizedBox(height: 16),
            _choix(
              'Nous sommes une annexe',
              'Demander le rattachement à l’église mère.',
              Icons.account_tree_outlined,
              () => setState(() => _etape = 'annexe'),
            ),
            _choix(
              'Église différente, même nom',
              'Envoyer les preuves. La Plateforme tranche.',
              Icons.fact_check_outlined,
              () => setState(() => _etape = 'distincte'),
            ),
            _choix(
              'Modifier le nom',
              'Revenir à l’inscription et corriger.',
              Icons.edit_outlined,
              () => Navigator.of(context).pop(),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final titres = {
      'choix': 'Nom déjà existant',
      'annexe': 'Rattachement annexe',
      'distincte': 'Église distincte',
      'attente': 'Attente vérification',
    };
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    if (_etape == 'choix' || _etape == 'attente') {
                      Navigator.of(context).pop();
                    } else {
                      setState(() => _etape = 'choix');
                    }
                  },
                  child: const Text('Retour'),
                ),
                Expanded(
                  child: Text(
                    titres[_etape]!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 72),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _corps(),
                        if (_erreur != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _erreur!,
                            style: const TextStyle(color: PaletteEsc.rouge),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Refus motivé, sorties maquette.
class PareFeuRefus extends StatelessWidget {
  const PareFeuRefus({super.key, required this.motif});
  final String motif;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Icon(Icons.cancel_outlined, size: 64, color: PaletteEsc.rouge),
      const Text(
        'Demande refusée',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
      ),
      Text(motif, textAlign: TextAlign.center),
    ],
  );
}

/// Acceptation annexe ou distincte, compteur réel fourni.
class PareFeuAcceptation extends StatelessWidget {
  const PareFeuAcceptation({
    super.key,
    required this.annexe,
    required this.compteur,
  });
  final bool annexe;
  final String compteur;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Icon(Icons.check_circle_outline, size: 64, color: PaletteEsc.bleu),
      Text(
        annexe ? 'Annexe rattachée' : 'Église distincte reconnue',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
      ),
      Text(compteur, textAlign: TextAlign.center),
    ],
  );
}

/// Plateforme, demandes pare-feu, décision super admin.
class PlateformePareFeuScreen extends StatefulWidget {
  const PlateformePareFeuScreen({super.key});
  @override
  State<PlateformePareFeuScreen> createState() =>
      _PlateformePareFeuScreenState();
}

class _PlateformePareFeuScreenState extends State<PlateformePareFeuScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.demandesPareFeuPlateforme();
  }

  void _recharger() => setState(() {
    _future = context.read<AppState>().api.demandesPareFeuPlateforme();
  });

  Future<void> _detail(Map<String, dynamic> demande) async {
    final api = context.read<AppState>().api;
    final detail = await api.demandePareFeuPlateforme('${demande['id']}');
    if (!mounted) return;
    final d = Map<String, dynamic>.from(
      detail['demande'] as Map? ?? detail,
    );
    final motif = TextEditingController();
    final decision = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            18 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${d['nom_ministere'] ?? d['nom'] ?? 'Demande'}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text('Type, ${d['type'] ?? ''}. Statut, ${d['statut'] ?? ''}.'),
                Text('Signaux, ${(d['signaux'] as List? ?? []).join(', ')}.'),
                Text('Preuves, ${(d['preuves'] as List? ?? []).join(', ')}.'),
                if (d['document_nom'] != null)
                  Text('Document, ${d['document_nom']}.'),
                Builder(
                  builder: (_) {
                    final compteur = Map<String, dynamic>.from(
                      d['compteur'] as Map? ?? {},
                    );
                    return Text(
                      'Annexes, ${compteur['annexes'] ?? 0} sur '
                      '${compteur['annexes_max'] ?? 'illimité'}. '
                      'Membres, ${compteur['membres_actuels'] ?? 0} sur '
                      '${compteur['membres_max'] ?? compteur['plafond'] ?? 'illimité'}.'
                      '${compteur['quota_annexes_plein'] == true ? ' Quota annexes atteint, mère avertie.' : ''}',
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: motif,
                  decoration: const InputDecoration(
                    labelText: 'Motif refus',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed:
                      d['type'] == 'annexe' &&
                              (d['compteur'] as Map?)?['quota_annexes_plein'] ==
                                  true
                          ? null
                          : () => Navigator.pop(sheet, 'accepter'),
                  child: const Text('Accepter'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.pop(sheet, 'refuser:${motif.text}'),
                  child: const Text('Refuser'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (decision == null) return;
    final refuse = decision.startsWith('refuser');
    await api.deciderPareFeuPlateforme(
      '${demande['id']}',
      decision: refuse ? 'refuser' : 'accepter',
      motif: refuse ? decision.substring(8).trim() : null,
    );
    _recharger();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: PaletteEsc.surface,
    body: SafeArea(
      child: Column(
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Retour'),
              ),
              const Expanded(
                child: Text(
                  'Pare-feu ministère',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 72),
            ],
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text(messageErreurSimple(snap.error!)));
                }
                final demandes = snap.data ?? const [];
                if (demandes.isEmpty) {
                  return const Center(child: Text('Aucune demande.'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: demandes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final d = demandes[i];
                    return ListTile(
                      tileColor: PaletteEsc.blanc,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      leading: const Icon(
                        Icons.shield_outlined,
                        color: PaletteEsc.bleu,
                      ),
                      title: Text(
                        '${d['nom_ministere'] ?? d['nom'] ?? 'Demande'}',
                      ),
                      subtitle: Text(
                        '${d['type'] ?? ''}, ${d['statut'] ?? ''}, ${d['ville'] ?? ''}',
                      ),
                      onTap: () => _detail(d),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
