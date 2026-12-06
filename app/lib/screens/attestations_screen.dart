import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/attestation.dart';
import '../models/member.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/signature_pad.dart';

/// US3 + tranche B + T10 — Attestations d'actes (maquette, écran 30),
/// côté trésorier / admin : baptême, mariage, naissance seulement.
/// Le type « membre » est retiré, et les attestations annuelles de dons
/// vivent dans leur propre écran (« Attestations annuelles »). Formulaire
/// Type / Membre / Date, « Délivrer l'attestation ». PDF exclusivement,
/// jamais d'autre format. Une attestation émise est figée ; une
/// correction en crée une nouvelle et annule l'ancienne (remplace_id).
class AttestationsScreen extends StatefulWidget {
  const AttestationsScreen({super.key});

  @override
  State<AttestationsScreen> createState() => _AttestationsScreenState();
}

const _typesEvenement = ['bapteme', 'mariage', 'naissance'];

class _AttestationsScreenState extends State<AttestationsScreen> {
  late int _annee;
  String? _typeFiltre; // null = tous les types
  late Future<List<Attestation>> _future;
  List<Member> _membres = [];
  bool _working = false;

  /// Attestations signées pendant cette session : la liste serveur
  /// n'expose pas l'état signé, le bouton Signer se masque après
  /// signature (et sur 409, déjà signée côté serveur).
  final Set<String> _signees = {};

  @override
  void initState() {
    super.initState();
    _annee = DateTime.now().year;
    _future = _load();
    context.read<AppState>().api.getMembers().then((page) {
      if (mounted) setState(() => _membres = page.membres);
    }).catchError((_) {});
  }

  Future<List<Attestation>> _load() => context
      .read<AppState>()
      .api
      .getAttestations(annee: _annee, type: _typeFiltre);

  void _refresh() => setState(() => _future = _load());

  /// Une cellule de la grille des catégories : pastille d'icône
  /// 36 px et libellé 11 px. La cellule sélectionnée a une bordure
  /// violette et une pastille violette pleine ; les autres ont une
  /// bordure neutre et une pastille violette claire.
  Widget _celluleType({
    required String icone,
    required String libelle,
    required String? type,
  }) {
    final selectionne = _typeFiltre == type;
    return Expanded(
      child: InkWell(
        onTap: () {
          if (_typeFiltre == type) return;
          setState(() {
            _typeFiltre = type;
            _future = _load();
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: PaletteAdmin.fond,
            border: Border.all(
              color:
                  selectionne
                      ? PaletteAdmin.violet
                      : PaletteAdmin.bordure,
              width: selectionne ? 1.5 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color:
                      selectionne
                          ? PaletteAdmin.violet
                          : PaletteAdmin.surfaceDouce,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: IconeLucide(
                  nom: icone,
                  taille: 18,
                  couleur:
                      selectionne
                          ? Colors.white
                          : PaletteAdmin.violet,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                libelle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color:
                      selectionne
                          ? PaletteAdmin.violet
                          : PaletteAdmin.texte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _telecharger(Attestation a) async {
    try {
      final bytes =
          await context.read<AppState>().api.telechargerAttestationPdf(a.id);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: '${a.numero}.pdf', mimeType: 'application/pdf'),
          ],
          subject: 'Attestation ${a.numero}',
        ),
      );
      if (mounted) {
        showSuccess(context, 'Attestation ${a.numero} partagée.');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Formulaire d'émission d'une attestation d'événement. Membre et date
  /// obligatoires ; lieu, officiant et champs propres au type facultatifs.
  Future<void> _emettre() async {
    var type = 'bapteme';
    String? memberId;
    DateTime? dateEvenement;
    final lieuCtrl = TextEditingController();
    final officiantCtrl = TextEditingController();
    final conjointCtrl = TextEditingController();
    final pereCtrl = TextEditingController();
    final mereCtrl = TextEditingController();
    final parrainCtrl = TextEditingController();
    final marraineCtrl = TextEditingController();
    String? erreur;
    await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          String iso(DateTime d) =>
              '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          Future<void> choisirDate() async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: ctx,
              initialDate: dateEvenement ?? now,
              firstDate: DateTime(1900),
              lastDate: now,
              helpText: 'Date de l’événement',
              cancelText: 'Annuler',
              confirmText: 'Choisir',
            );
            if (picked != null) setDialogState(() => dateEvenement = picked);
          }

          return AlertDialog(
            title: const Text('Délivrer une attestation'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration:
                        const InputDecoration(labelText: 'Type d’acte *'),
                    items: _typesEvenement
                        .map((t) => DropdownMenuItem(
                              value: t,
                              child: Text(Attestation.libelleType(t)),
                            ))
                        .toList(),
                    onChanged: (t) {
                      if (t != null) setDialogState(() => type = t);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: memberId,
                    decoration: InputDecoration(
                      labelText: 'Membre *',
                      hintText: _membres.isEmpty
                          ? 'Aucun membre — créez d’abord un membre'
                          : null,
                    ),
                    items: _membres
                        .map((m) => DropdownMenuItem(
                              value: m.id,
                              child: Text('${m.fullName} (${m.matricule})'),
                            ))
                        .toList(),
                    onChanged: (id) => setDialogState(() => memberId = id),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(dateEvenement == null
                            ? 'Date de l’acte *'
                            : formatDate(dateEvenement)),
                      ),
                      TextButton(
                        onPressed: choisirDate,
                        child: const Text('Choisir la date'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: lieuCtrl,
                    decoration: const InputDecoration(labelText: 'Lieu'),
                    maxLength: 200,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: officiantCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Officiant'),
                    maxLength: 200,
                  ),
                  if (type == 'mariage') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: conjointCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Nom du conjoint ou de la conjointe'),
                      maxLength: 200,
                    ),
                  ],
                  if (type == 'naissance') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: pereCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Nom du père'),
                      maxLength: 200,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: mereCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Nom de la mère'),
                      maxLength: 200,
                    ),
                  ],
                  if (type == 'bapteme') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: parrainCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Nom du parrain'),
                      maxLength: 200,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: marraineCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Nom de la marraine'),
                      maxLength: 200,
                    ),
                  ],
                  if (erreur != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(erreur!,
                          style: const TextStyle(color: PaletteAdmin.rouge)),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () async {
                  if (memberId == null || dateEvenement == null) {
                    setDialogState(() => erreur =
                        'Choisissez le membre concerné et la date de l’événement.');
                    return;
                  }
                  setState(() => _working = true);
                  try {
                    final nouvelle = await context
                        .read<AppState>()
                        .api
                        .emettreAttestation(
                          type: type,
                          memberId: memberId!,
                          dateEvenement: iso(dateEvenement!),
                          lieu: lieuCtrl.text.trim(),
                          officiant: officiantCtrl.text.trim(),
                          conjointNom: conjointCtrl.text.trim(),
                          pereNom: pereCtrl.text.trim(),
                          mereNom: mereCtrl.text.trim(),
                          parrainNom: parrainCtrl.text.trim(),
                          marraineNom: marraineCtrl.text.trim(),
                        );
                    if (ctx.mounted) Navigator.of(ctx).pop(true);
                    if (mounted) {
                      showSuccess(context,
                          'Attestation ${nouvelle.numero} émise.');
                      _refresh();
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      setDialogState(() => erreur = e.toString());
                    }
                  } finally {
                    if (mounted) setState(() => _working = false);
                  }
                },
                child: const Text('Délivrer l’attestation', style: TextStyle(fontSize: 13.5)),
              ),
            ],
          );
        },
      ),
    );
    lieuCtrl.dispose();
    officiantCtrl.dispose();
    conjointCtrl.dispose();
    pereCtrl.dispose();
    mereCtrl.dispose();
    parrainCtrl.dispose();
    marraineCtrl.dispose();
  }

  /// Signature dessinée (V1) : pad, POST .../signer, puis le PDF signé
  /// est re-téléchargé. Admin et trésorier seulement.
  Future<void> _signer(Attestation a) async {
    final resultat = await montrerDialogueSignature(
      context,
      titre: 'Signer l’attestation ${a.numero}',
      nomInitial: context.read<AppState>().user?.fullName ?? '',
    );
    if (resultat == null || !mounted) return;
    setState(() => _working = true);
    try {
      await context.read<AppState>().api.signerAttestation(
            a.id,
            points: resultat.trace.points,
            imagePng: resultat.trace.pngBytes,
            nomAffiche: resultat.nom,
          );
      if (!mounted) return;
      setState(() => _signees.add(a.id));
      showSuccess(context, 'Attestation ${a.numero} signée.');
      await _telecharger(a);
      _refresh();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        if (mounted) {
          setState(() => _signees.add(a.id));
          showApiError(context, 'Attestation déjà signée.');
        }
      } else if (mounted) {
        showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _corriger(Attestation a) async {
    final motifCtrl = TextEditingController();
    DateTime? dateEvenement;
    final lieuCtrl = TextEditingController();
    final officiantCtrl = TextEditingController();
    final conjointCtrl = TextEditingController();
    final pereCtrl = TextEditingController();
    final mereCtrl = TextEditingController();
    final parrainCtrl = TextEditingController();
    final marraineCtrl = TextEditingController();
    final motif = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> choisirDate() async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: ctx,
              initialDate: dateEvenement ?? now,
              firstDate: DateTime(1900),
              lastDate: now,
              helpText: 'Nouvelle date de l’événement',
              cancelText: 'Annuler',
              confirmText: 'Choisir',
            );
            if (picked != null) setDialogState(() => dateEvenement = picked);
          }

          return AlertDialog(
            title: const Text('Corriger l’attestation'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: motifCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Motif de la correction',
                    ),
                    maxLength: 500,
                    autofocus: true,
                  ),
                  // Événement : seuls les champs remplis changent,
                  // les autres gardent leur valeur figée.
                  if (!a.estDon) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(dateEvenement == null
                              ? 'Date inchangée'
                              : formatDate(dateEvenement)),
                        ),
                        TextButton(
                          onPressed: choisirDate,
                          child: const Text('Changer la date'),
                        ),
                      ],
                    ),
                    TextField(
                      controller: lieuCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Lieu (vide = inchangé)'),
                      maxLength: 200,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: officiantCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Officiant (vide = inchangé)'),
                      maxLength: 200,
                    ),
                    if (a.type == 'mariage') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: conjointCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Conjoint(e) (vide = inchangé)'),
                        maxLength: 200,
                      ),
                    ],
                    if (a.type == 'naissance') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: pereCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Père (vide = inchangé)'),
                        maxLength: 200,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: mereCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Mère (vide = inchangé)'),
                        maxLength: 200,
                      ),
                    ],
                    if (a.type == 'bapteme') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: parrainCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Parrain (vide = inchangé)'),
                        maxLength: 200,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: marraineCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Marraine (vide = inchangé)'),
                        maxLength: 200,
                      ),
                    ],
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(motifCtrl.text.trim()),
                child: const Text('Corriger', style: TextStyle(fontSize: 13.5)),
              ),
            ],
          );
        },
      ),
    );
    if (motif == null || motif.length < 2) return;
    if (!mounted) return;
    setState(() => _working = true);
    try {
      String? iso(DateTime? d) => d == null
          ? null
          : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final nouvelle = await context.read<AppState>().api.corrigerAttestation(
            a.id,
            motif: motif,
            dateEvenement: iso(dateEvenement),
            lieu: lieuCtrl.text.trim(),
            officiant: officiantCtrl.text.trim(),
            conjointNom: conjointCtrl.text.trim(),
            pereNom: pereCtrl.text.trim(),
            mereNom: mereCtrl.text.trim(),
            parrainNom: parrainCtrl.text.trim(),
            marraineNom: marraineCtrl.text.trim(),
          );
      if (!mounted) return;
      showSuccess(context, 'Nouvelle attestation ${nouvelle.numero} créée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final annees = [for (var i = 0; i < 3; i++) DateTime.now().year - i];
    // Signature : admin et trésorier seulement (canManageFinances),
    // jamais en lecture seule (abonnement expiré).
    final peutSigner = context.watch<AppState>().canManageFinances;
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      appBar: AppBar(title: const Text('Attestations d’actes')),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Délivrer une attestation d’acte pastoral : baptême, '
              'mariage, naissance.',
              style: TextStyle(fontSize: 12.5),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DropdownButton<int>(
                value: _annee,
                items: annees
                    .map((a) => DropdownMenuItem(value: a, child: Text('$a')))
                    .toList(),
                onChanged: (a) {
                  if (a == null) return;
                  setState(() {
                    _annee = a;
                    _future = _load();
                  });
                },
              ),
            ),
          ),
          // Maquette Charismatic, 6 déc. 2026 : les 3 catégories en
          // grille 3 colonnes avec pastilles d'icônes, Baptêmes,
          // Mariages, Attestations (toutes), au lieu de la liste
          // déroulante de type. Le bouton reste pleine largeur
          // dessous, dans la même carte. « Attestations » montre
          // tous les types, naissances comprises : la maquette ne
          // donne que 3 catégories, le filtre naissance distinct
          // disparaît dans ce regroupement.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _celluleType(
                          icone: 'droplets',
                          libelle: 'Baptêmes',
                          type: 'bapteme',
                        ),
                        _celluleType(
                          icone: 'heart',
                          libelle: 'Mariages',
                          type: 'mariage',
                        ),
                        _celluleType(
                          icone: 'award',
                          libelle: 'Attestations',
                          type: null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _working ? null : _emettre,
                        icon: const IconeLucide(nom: 'plus'),
                        label: const Text(
                          'Délivrer l’attestation',
                          style: TextStyle(fontSize: 13.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Attestation>>(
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
                // Actes seulement : les attestations annuelles de dons
                // et les certificats de membre ne s'affichent pas ici.
                final items = snapshot.data!
                    .where((a) => !a.estDon && a.type != 'membre')
                    .toList();
                if (items.isEmpty) {
                  return const EmptyState(
                    icone: IconeLucide(nom: 'file-text'),
                    message: 'Aucune attestation d’acte délivrée.',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: items
                        .map((a) => Card(
                              child: ListTile(
                                leading: const IconeLucide(nom: 'file-text'),
                                title: Text(a.estDon && a.totalFcfa != null
                                    ? '${a.membreNom ?? 'Donateur'} — ${formatFcfa(a.totalFcfa!)}'
                                    : '${a.membreNom ?? 'Membre'} — ${a.libelle}',
                                style: const TextStyle(fontSize: 13.5)),
                                subtitle: Text(
                                    '${a.numero}${a.estDon && a.nbDons != null ? ' · ${pluriel(a.nbDons!, 'don')}' : ''} · ${formatDate(a.dateEmission)}${a.estEmise ? '' : ' · annulée'}',
                                    style: const TextStyle(fontSize: 11.5)),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (a.estEmise &&
                                        peutSigner &&
                                        !_signees.contains(a.id))
                                      IconButton(
                                        icon: const Icon(Icons.draw_outlined),
                                        tooltip: 'Signer',
                                        onPressed: () => _signer(a),
                                      ),
                                    if (a.estEmise)
                                      IconButton(
                                        icon: const IconeLucide(nom: 'download'),
                                        tooltip: 'Voir le PDF',
                                        onPressed: () => _telecharger(a),
                                      ),
                                    if (a.estEmise)
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined),
                                        tooltip: 'Corriger',
                                        onPressed: () => _corriger(a),
                                      ),
                                    if (!a.estEmise)
                                      const Icon(Icons.cancel_outlined,
                                          color: PaletteAdmin.rouge),
                                  ],
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ));
  }
}
