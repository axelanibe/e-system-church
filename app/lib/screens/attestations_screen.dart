import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/attestation.dart';
import '../models/corrections.dart';
import '../models/member.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/membres_esc.dart';
import '../widgets/signature_pad.dart';
import '../widgets/vitrine_esc.dart';
import 'attestations_annuelles_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Actes et certificats, entrée unique du Menu, trois onglets
/// Baptêmes, Mariages, Attestations. Attestations montre tous
/// les actes, naissances comprises. Création plus en haut à
/// droite de chaque onglet, secondaire aux trois points.
/// Le type « membre » est retiré. Les attestations annuelles de dons
/// s’ouvrent depuis l’onglet Attestations. Formulaire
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
  int _onglet = 0;
  String? get _typeFiltre => const ['bapteme', 'mariage', null][_onglet];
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
    context
        .read<AppState>()
        .api
        .getMembers()
        .then((page) {
          if (mounted) setState(() => _membres = page.membres);
        })
        .catchError((_) {});
  }

  Future<List<Attestation>> _load() => context
      .read<AppState>()
      .api
      .getAttestations(annee: _annee, type: _typeFiltre);

  void _refresh() => setState(() => _future = _load());

  Future<void> _telecharger(Attestation a) async {
    try {
      final bytes = await context
          .read<AppState>()
          .api
          .telechargerAttestationPdf(a.id);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: '${a.numero}.pdf',
              mimeType: 'application/pdf',
            ),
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
    var type = _typeFiltre ?? 'bapteme';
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
      builder:
          (ctx) => StatefulBuilder(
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
                if (picked != null) {
                  setDialogState(() => dateEvenement = picked);
                }
              }

              return AlertDialog(
                title: const Text('Délivrer une attestation'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: const InputDecoration(
                          labelText: 'Type d’acte *',
                        ),
                        items:
                            _typesEvenement
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(Attestation.libelleType(t)),
                                  ),
                                )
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
                          hintText:
                              _membres.isEmpty
                                  ? 'Aucun membre — créez d’abord un membre'
                                  : null,
                        ),
                        items:
                            _membres
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      '${m.fullName} (${m.matricule})',
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: (id) => setDialogState(() => memberId = id),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dateEvenement == null
                                  ? 'Date de l’acte *'
                                  : formatDate(dateEvenement),
                            ),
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
                        decoration: const InputDecoration(
                          labelText: 'Officiant',
                        ),
                        maxLength: 200,
                      ),
                      if (type == 'mariage') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: conjointCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom du conjoint ou de la conjointe',
                          ),
                          maxLength: 200,
                        ),
                      ],
                      if (type == 'naissance') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: pereCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom du père',
                          ),
                          maxLength: 200,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: mereCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom de la mère',
                          ),
                          maxLength: 200,
                        ),
                      ],
                      if (type == 'bapteme') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: parrainCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom du parrain',
                          ),
                          maxLength: 200,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: marraineCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom de la marraine',
                          ),
                          maxLength: 200,
                        ),
                      ],
                      if (erreur != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            erreur!,
                            style: const TextStyle(color: PaletteAdmin.rouge),
                          ),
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
                        setDialogState(
                          () =>
                              erreur =
                                  'Choisissez le membre concerné et la date de l’événement.',
                        );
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
                          showSuccess(
                            context,
                            'Attestation ${nouvelle.numero} émise.',
                          );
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
                    child: const Text(
                      'Délivrer l’attestation',
                      style: TextStyle(fontSize: 13.5),
                    ),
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
      builder:
          (ctx) => StatefulBuilder(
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
                if (picked != null) {
                  setDialogState(() => dateEvenement = picked);
                }
              }

              return AlertDialog(
                title: const Text('Corriger l’attestation'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        key: const Key('acte-correction-motif'),
                        controller: motifCtrl,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Motif obligatoire',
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
                              child: Text(
                                dateEvenement == null
                                    ? 'Date inchangée'
                                    : formatDate(dateEvenement),
                              ),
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
                            labelText: 'Lieu (vide = inchangé)',
                          ),
                          maxLength: 200,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: officiantCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Officiant (vide = inchangé)',
                          ),
                          maxLength: 200,
                        ),
                        if (a.type == 'mariage') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: conjointCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Conjoint(e) (vide = inchangé)',
                            ),
                            maxLength: 200,
                          ),
                        ],
                        if (a.type == 'naissance') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: pereCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Père (vide = inchangé)',
                            ),
                            maxLength: 200,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: mereCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Mère (vide = inchangé)',
                            ),
                            maxLength: 200,
                          ),
                        ],
                        if (a.type == 'bapteme') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: parrainCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Parrain (vide = inchangé)',
                            ),
                            maxLength: 200,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: marraineCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Marraine (vide = inchangé)',
                            ),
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
                    onPressed: motifCtrl.text.trim().length < 2
                        ? null
                        : () => Navigator.of(ctx).pop(motifCtrl.text.trim()),
                    child: const Text(
                      'Corriger',
                      style: TextStyle(fontSize: 13.5),
                    ),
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
      String? iso(DateTime? d) =>
          d == null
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
    final peutSigner = context.watch<AppState>().canManageFinances;
    const vides = [
      'Aucun baptême attesté.',
      'Aucun mariage attesté.',
      'Aucune attestation d’acte délivrée.',
    ];
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBarMaquette(
          title: const Text('Actes et certificats'),
          actions: [
            IconButton(
              tooltip: 'Délivrer l’attestation',
              onPressed: _working ? null : _emettre,
              icon: const IconeLucide(nom: 'plus', taille: 24),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: SegmentsEsc(
                libelles: const ['Baptêmes', 'Mariages', 'Attestations'],
                index: _onglet,
                onChanged: (i) {
                  if (i == _onglet) return;
                  setState(() {
                    _onglet = i;
                    _future = _load();
                  });
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Row(
                children: [
                  const Text(
                    'Année',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    value: _annee,
                    items:
                        annees
                            .map(
                              (a) =>
                                  DropdownMenuItem(value: a, child: Text('$a')),
                            )
                            .toList(),
                    onChanged: (a) {
                      if (a == null) return;
                      setState(() {
                        _annee = a;
                        _future = _load();
                      });
                    },
                  ),
                ],
              ),
            ),
            if (_onglet == 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: LignePlateEsc(
                  icone: 'award',
                  titre: 'Attestations annuelles de dons',
                  sousTitre: 'Attestations annuelles par membre',
                  separateur: false,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AttestationsAnnuellesScreen(),
                      ),
                    );
                  },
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
                  final items =
                      snapshot.data!
                          .where((a) => !a.estDon && a.type != 'membre')
                          .toList();
                  if (items.isEmpty) {
                    return EmptyState(
                      icone: const IconeLucide(nom: 'file-text'),
                      message: vides[_onglet],
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _refresh(),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      itemCount: items.length,
                      separatorBuilder:
                          (_, _) => const Divider(
                            color: PaletteEsc.surface,
                            height: 1,
                          ),
                      itemBuilder: (context, index) {
                        final a = items[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: PaletteEsc.boutonSecondaire,
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: IconeLucide(
                                nom: 'file-text',
                                taille: 20,
                                couleur: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ),
                          title: Text(
                            '${a.membreNom ?? 'Membre'} — ${a.libelle}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte,
                            ),
                          ),
                          subtitle: Text(
                            '${a.numero} · ${formatDate(a.dateEmission)}'
                            '${a.estEmise ? '' : ' · annulée'}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Actions',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: const Icon(
                              Icons.more_vert,
                              size: 20,
                              color: PaletteEsc.texteSecondaire,
                            ),
                            onSelected: (choix) async {
                              if (choix == 'signer') _signer(a);
                              if (choix == 'pdf') _telecharger(a);
                              if (choix == 'corriger') _corriger(a);
                              if (choix == choixHistoriqueCorrection) {
                                await ouvrirHistoriqueCorrection(
                                  context,
                                  entite: EntiteCorrection.acte,
                                  id: a.id,
                                  titre: 'Historique de l’acte',
                                );
                              }
                              if (choix == choixSupprimerErreur &&
                                  context.mounted) {
                                final fait = await ouvrirSuppressionCorrection(
                                  context,
                                  entite: EntiteCorrection.acte,
                                  id: a.id,
                                  titre: 'Supprimer l’acte',
                                  message:
                                      'Annuler l’acte ${a.numero} ? '
                                      'Le numéro reste dans l’historique, '
                                      'l’acte ne sera plus valable.',
                                );
                                if (fait && mounted) _refresh();
                              }
                            },
                            itemBuilder: (_) => [
                              if (a.estEmise && peutSigner && !_signees.contains(a.id))
                                const PopupMenuItem(
                                  value: 'signer',
                                  height: 44,
                                  child: Text('Signer'),
                                ),
                              if (a.estEmise)
                                const PopupMenuItem(
                                  value: 'pdf',
                                  height: 44,
                                  child: Text('Voir le PDF'),
                                ),
                              if (a.estEmise)
                                const PopupMenuItem(
                                  value: 'corriger',
                                  height: 44,
                                  child: Text('Corriger'),
                                ),
                              if (context.read<AppState>().isAdmin)
                                const PopupMenuItem(
                                  value: choixHistoriqueCorrection,
                                  height: 44,
                                  child: Text('Historique'),
                                ),
                              if (a.estEmise)
                                const PopupMenuItem(
                                  value: choixSupprimerErreur,
                                  height: 44,
                                  child: Text('Supprimer'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
