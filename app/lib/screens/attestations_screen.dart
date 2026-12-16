import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/attestation.dart';
import '../models/corrections.dart';
import '../models/member.dart';
import '../models/pastoral.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/membres_esc.dart';
import '../widgets/signature_pad.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import 'attestations_annuelles_screen.dart';
import 'pastoral_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Actes, maquette exacte. Baptêmes, Naissances, Mariages.
/// Bandeau identité blanc, segments blancs, listes blanches,
/// Suivi de couple réel, Attestations séparées, Nouvel acte
/// collé en bas. Mère et tutelle identiques.
class AttestationsScreen extends StatefulWidget {
  const AttestationsScreen({super.key});

  @override
  State<AttestationsScreen> createState() => _AttestationsScreenState();
}

const _typesEvenement = ['bapteme', 'naissance', 'mariage'];

class _AttestationsScreenState extends State<AttestationsScreen> {
  late int _annee;
  int _onglet = 0;
  String get _typeFiltre => _typesEvenement[_onglet];
  String get _libelleOnglet =>
      const ['Baptêmes', 'Naissances', 'Mariages'][_onglet];
  late Future<List<Attestation>> _future;
  late Future<List<_SuiviCouple>> _couplesFuture;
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
    _couplesFuture = _loadCouples();
    context
        .read<AppState>()
        .api
        .getMembers()
        .then((page) {
          if (mounted) setState(() => _membres = page.membres);
        })
        .catchError((_) {});
  }

  Future<List<Attestation>> _load() =>
      context.read<AppState>().api.getAttestations(annee: _annee);

  Future<List<_SuiviCouple>> _loadCouples() async {
    final api = context.read<AppState>().api;
    try {
      final suivis = await api.getAccompagnements(type: 'couple');
      final membres = (await api.getMembers(limit: 200)).membres;
      final noms = {for (final membre in membres) membre.id: membre.fullName};
      final resultat = <_SuiviCouple>[];
      for (final suivi in suivis) {
        int? rencontres;
        try {
          rencontres = (await api.getRencontresAccompagnement(suivi.id)).length;
        } catch (_) {
          rencontres = null;
        }
        final nom = noms[suivi.memberId] ?? suivi.description?.trim() ?? '';
        resultat.add(
          _SuiviCouple(
            suivi: suivi,
            nom: nom.isEmpty ? 'Couple' : nom,
            rencontres: rencontres,
          ),
        );
      }
      resultat.sort((a, b) {
        final pa = a.suivi.statut == 'en_cours' ? 0 : 1;
        final pb = b.suivi.statut == 'en_cours' ? 0 : 1;
        return pa.compareTo(pb);
      });
      return resultat;
    } catch (_) {
      return const [];
    }
  }

  void _refresh() => setState(() {
    _future = _load();
    _couplesFuture = _loadCouples();
  });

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
    var type = _typeFiltre;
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
                title: const Text('Nouvel acte'),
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
                          () => erreur = 'Membre et date obligatoires.',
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
                title: const Text('Corriger l’acte'),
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
                    onPressed:
                        motifCtrl.text.trim().length < 2
                            ? null
                            : () =>
                                Navigator.of(ctx).pop(motifCtrl.text.trim()),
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

  List<Attestation> _actes(List<Attestation> tous, [String? type]) {
    final filtre = type ?? _typeFiltre;
    return tous.where((a) => !a.estDon && a.type == filtre).toList()..sort(
      (a, b) => (b.dateEmission ?? DateTime(1900)).compareTo(
        a.dateEmission ?? DateTime(1900),
      ),
    );
  }

  List<Attestation> _toutes(List<Attestation> tous) {
    return tous.where((a) => !a.estDon && a.type != 'membre').toList()..sort(
      (a, b) => (b.dateEmission ?? DateTime(1900)).compareTo(
        a.dateEmission ?? DateTime(1900),
      ),
    );
  }

  String _statut(Attestation acte) => acte.estEmise ? 'Émise' : 'Annulée';

  Widget _iconeActe(String type) {
    if (type == 'mariage') {
      return const SizedBox(
        width: 22,
        height: 22,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(
                    BorderSide(color: PaletteEsc.texteSecondaire, width: 1.8),
                  ),
                ),
                child: SizedBox(width: 13, height: 13),
              ),
            ),
            Positioned(
              right: 0,
              top: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(
                    BorderSide(color: PaletteEsc.texteSecondaire, width: 1.8),
                  ),
                ),
                child: SizedBox(width: 13, height: 13),
              ),
            ),
          ],
        ),
      );
    }
    return IconeLucide(
      nom: type == 'naissance' ? 'baby' : 'droplets',
      taille: 21,
      couleur: PaletteEsc.texteSecondaire,
    );
  }

  Widget _ligneActe(Attestation acte, {bool separateur = true}) {
    final nom = (acte.membreNom ?? '').trim();
    final details = [
      _statut(acte),
      acte.numero,
      if (acte.dateEmission != null) formatDate(acte.dateEmission),
    ].where((v) => v.isNotEmpty).join(' · ');
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: _working ? null : () => _corriger(acte),
            onLongPress: _working ? null : () => _actionsActe(acte),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Center(child: _iconeActe(acte.type)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          nom.isEmpty ? acte.libelle : nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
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
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  Widget _listeActes(List<Attestation> actes, String messageVide) {
    if (actes.isEmpty) {
      return ListeMaquette(
        enfants: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Text(
              messageVide,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
        ],
      );
    }
    return ListeMaquette(
      enfants: [
        for (var i = 0; i < actes.length; i++)
          _ligneActe(actes[i], separateur: i < actes.length - 1),
      ],
    );
  }

  Future<void> _actionsActe(Attestation acte) async {
    final peutSigner = context.read<AppState>().canManageFinances;
    final estAdmin = context.read<AppState>().isAdmin;
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: acte.membreNom ?? acte.libelle,
      builder:
          (sheetContext) => ListeMaquette(
            bas: 0,
            enfants: [
              if (acte.estEmise && peutSigner && !_signees.contains(acte.id))
                LigneMaquette(
                  icone: 'pencil',
                  titre: 'Signer',
                  onTap: () => Navigator.of(sheetContext).pop('signer'),
                ),
              if (acte.estEmise)
                LigneMaquette(
                  icone: 'file-text',
                  titre: 'Voir le PDF',
                  onTap: () => Navigator.of(sheetContext).pop('pdf'),
                ),
              if (acte.estEmise)
                LigneMaquette(
                  icone: 'pencil',
                  titre: 'Corriger',
                  onTap: () => Navigator.of(sheetContext).pop('corriger'),
                ),
              if (estAdmin)
                LigneMaquette(
                  icone: 'clock',
                  titre: 'Historique',
                  onTap: () => Navigator.of(sheetContext).pop('historique'),
                ),
              if (acte.estEmise)
                LigneMaquette(
                  icone: 'trash-2',
                  titre: 'Supprimer',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('supprimer'),
                ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'signer':
        await _signer(acte);
      case 'pdf':
        await _telecharger(acte);
      case 'corriger':
        await _corriger(acte);
      case 'historique':
        await ouvrirHistoriqueCorrection(
          context,
          entite: EntiteCorrection.acte,
          id: acte.id,
          titre: 'Historique de l’acte',
        );
      case 'supprimer':
        final fait = await ouvrirSuppressionCorrection(
          context,
          entite: EntiteCorrection.acte,
          id: acte.id,
          titre: 'Supprimer l’acte',
          message:
              'Annuler l’acte ${acte.numero} ? '
              'Le numéro reste dans l’historique, '
              'l’acte ne sera plus valable.',
        );
        if (fait && mounted) _refresh();
    }
  }

  void _ouvrirAttestations() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (pageContext) => Scaffold(
              backgroundColor: PaletteEsc.surface,
              appBar: const AppBarMaquette(title: Text('Attestations')),
              body: FutureBuilder<List<Attestation>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const AppLoading();
                  }
                  if (snapshot.hasError || snapshot.data == null) {
                    return AppError(
                      message:
                          snapshot.error?.toString() ??
                          'Attestations non lisibles.',
                      onRetry: _refresh,
                    );
                  }
                  final actes = _toutes(snapshot.data!);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    children: [
                      ListeMaquette(
                        enfants: [
                          LigneMaquette(
                            icone: 'award',
                            titre: 'Attestations annuelles de dons',
                            separateur: false,
                            onTap:
                                () => Navigator.of(pageContext).push(
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) =>
                                            const AttestationsAnnuellesScreen(),
                                  ),
                                ),
                          ),
                        ],
                      ),
                      _listeActes(actes, 'Aucune attestation.'),
                    ],
                  );
                },
              ),
            ),
      ),
    );
  }

  Future<void> _feuilleHistorique(List<Attestation> tous) async {
    final actes = _toutes(tous);
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Historique',
      builder:
          (sheetContext) =>
              actes.isEmpty
                  ? const EtatVideMaquette(message: 'Aucun acte.')
                  : ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < actes.length; i++)
                        LigneMaquette(
                          icone: 'file-text',
                          titre: actes[i].membreNom ?? actes[i].libelle,
                          sousTitre:
                              '${_statut(actes[i])} · ${actes[i].numero} · ${formatDate(actes[i].dateEmission)}',
                          separateur: i < actes.length - 1,
                          onTap: () async {
                            Navigator.of(sheetContext).pop();
                            if (context.read<AppState>().isAdmin) {
                              await ouvrirHistoriqueCorrection(
                                context,
                                entite: EntiteCorrection.acte,
                                id: actes[i].id,
                                titre: 'Historique de l’acte',
                              );
                            } else if (actes[i].estEmise) {
                              await _telecharger(actes[i]);
                            }
                          },
                        ),
                    ],
                  ),
    );
  }

  Future<void> _feuilleReglages() async {
    final annees = [for (var i = 0; i < 3; i++) DateTime.now().year - i];
    final choix = await montrerFeuilleEsc<int>(
      context: context,
      titre: 'Réglages Actes',
      builder:
          (sheetContext) => ListeMaquette(
            bas: 0,
            enfants: [
              for (var i = 0; i < annees.length; i++)
                LigneMaquette(
                  icone: 'calendar-days',
                  titre: 'Année ${annees[i]}',
                  separateur: i < annees.length - 1,
                  fin:
                      annees[i] == _annee
                          ? const IconeLucide(
                            nom: 'check',
                            taille: 20,
                            couleur: PaletteEsc.bleu,
                          )
                          : null,
                  onTap: () => Navigator.of(sheetContext).pop(annees[i]),
                ),
            ],
          ),
    );
    if (!mounted || choix == null || choix == _annee) return;
    setState(() {
      _annee = choix;
      _future = _load();
    });
  }

  Future<void> _feuillePoints(List<Attestation> tous) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Actes',
      builder:
          (sheetContext) => ListeMaquette(
            bas: 0,
            enfants: [
              LigneMaquette(
                icone: 'clock',
                titre: 'Historique',
                onTap: () => Navigator.of(sheetContext).pop('historique'),
              ),
              LigneMaquette(
                icone: 'file-text',
                titre: 'Attestations',
                onTap: () => Navigator.of(sheetContext).pop('attestations'),
              ),
              LigneMaquette(
                icone: 'sliders-horizontal',
                titre: 'Réglages Actes',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('reglages'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'historique':
        await _feuilleHistorique(tous);
      case 'attestations':
        _ouvrirAttestations();
      case 'reglages':
        await _feuilleReglages();
    }
  }

  Future<void> _partagerListe(List<Attestation> actes) async {
    if (actes.isEmpty) {
      showApiError(context, 'Aucun acte à imprimer.');
      return;
    }
    final lignes = [
      _libelleOnglet,
      '',
      for (final acte in actes)
        '${acte.membreNom ?? acte.libelle} · ${_statut(acte)} · ${acte.numero} · ${formatDate(acte.dateEmission)}',
    ];
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(lignes.join('\n'))),
              name: 'actes-$_typeFiltre-$_annee.txt',
              mimeType: 'text/plain',
            ),
          ],
          subject: 'Liste des ${_libelleOnglet.toLowerCase()}',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _partagerAttestations(List<Attestation> actes) async {
    final emises = actes.where((a) => a.estEmise).toList();
    if (emises.isEmpty) {
      showApiError(context, 'Aucune attestation à imprimer.');
      return;
    }
    setState(() => _working = true);
    try {
      final fichiers = <XFile>[];
      for (final acte in emises) {
        final bytes = await context
            .read<AppState>()
            .api
            .telechargerAttestationPdf(acte.id);
        fichiers.add(
          XFile.fromData(
            bytes,
            name: '${acte.numero}.pdf',
            mimeType: 'application/pdf',
          ),
        );
      }
      await SharePlus.instance.share(
        ShareParams(files: fichiers, subject: 'Attestations $_libelleOnglet'),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _feuilleImprimer(List<Attestation> tous) async {
    final actes = _actes(tous);
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Imprimer',
      builder:
          (sheetContext) => ListeMaquette(
            bas: 0,
            enfants: [
              LigneMaquette(
                icone: 'printer',
                titre: 'Liste des ${_libelleOnglet.toLowerCase()}',
                onTap: () => Navigator.of(sheetContext).pop('liste'),
              ),
              LigneMaquette(
                icone: 'file-text',
                titre: 'Attestations',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('attestations'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'liste') await _partagerListe(actes);
    if (choix == 'attestations') await _partagerAttestations(actes);
  }

  Widget _bandeauIdentite(AppState state) {
    final church = state.church;
    final nom = (church?.name ?? '').trim();
    final temple = (church?.nomTemple ?? church?.nomAffiche ?? '').trim();
    final commune = (church?.commune ?? church?.city ?? '').trim();
    final sousTitre = [
      temple,
      commune,
    ].where((v) => v.isNotEmpty && v != nom).join(' · ');
    final logoUrl = (church?.logoUrl ?? '').trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          if (logoUrl.isEmpty)
            const MaquetteLogo(taille: 44)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.network(
                logoUrl,
                width: 44,
                height: 44,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const MaquetteLogo(taille: 44),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (nom.isNotEmpty)
                  MaquetteNomUneLigne(
                    texte: nom,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                if (sousTitre.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    sousTitre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _suiviCouples() {
    return FutureBuilder<List<_SuiviCouple>>(
      future: _couplesFuture,
      builder: (context, snapshot) {
        final couples = snapshot.data ?? const <_SuiviCouple>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitreSectionMaquette(titre: 'Suivi de couple', haut: 8),
            if (snapshot.connectionState == ConnectionState.waiting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: CircularProgressIndicator(color: PaletteEsc.bleu),
                ),
              )
            else if (couples.isEmpty)
              const ListeMaquette(
                enfants: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Text(
                      'Aucun suivi de couple.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.5,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              )
            else
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < couples.length; i++)
                    LigneMaquette(
                      debut: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: PaletteEsc.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Center(child: _iconeActe('mariage')),
                      ),
                      titre: couples[i].nom,
                      sousTitre: couples[i].sousTitre,
                      separateur: i < couples.length - 1,
                      onTap:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const PastoralScreen(),
                            ),
                          ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _boutonEntete({
    required String icone,
    required String tooltip,
    required VoidCallback? onPressed,
    bool bleu = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: bleu ? PaletteEsc.bleu : PaletteEsc.blanc,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: IconeLucide(
                  nom: icone,
                  taille: 22,
                  couleur: bleu ? PaletteEsc.blanc : PaletteEsc.texte,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    const vides = ['Aucun baptême.', 'Aucune naissance.', 'Aucun mariage.'];
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: SafeArea(
          bottom: false,
          child: FutureBuilder<List<Attestation>>(
            future: _future,
            builder: (context, snapshot) {
              final tous = snapshot.data ?? const <Attestation>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: Row(
                      children: [
                        const RetourMotMaquette(),
                        const Expanded(
                          child: Text(
                            'Actes',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                        _boutonEntete(
                          icone: 'more-horizontal',
                          tooltip: 'Actes',
                          onPressed:
                              _working ? null : () => _feuillePoints(tous),
                        ),
                        const SizedBox(width: 8),
                        _boutonEntete(
                          icone: 'save',
                          tooltip: 'Enregistrer',
                          onPressed:
                              _working
                                  ? null
                                  : () {
                                    _refresh();
                                    showSuccess(context, 'Enregistré.');
                                  },
                        ),
                        const SizedBox(width: 8),
                        _boutonEntete(
                          icone: 'printer',
                          tooltip: 'Imprimer',
                          bleu: true,
                          onPressed:
                              _working ? null : () => _feuilleImprimer(tous),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const AppLoading();
                        }
                        if (snapshot.hasError) {
                          return AppError(
                            message: snapshot.error.toString(),
                            onRetry: _refresh,
                          );
                        }
                        final actes = _actes(tous);
                        return RefreshIndicator(
                          onRefresh: () async => _refresh(),
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                            children: [
                              _bandeauIdentite(state),
                              SegmentsMaquette(
                                libelles: const [
                                  'Baptêmes',
                                  'Naissances',
                                  'Mariages',
                                ],
                                index: _onglet,
                                onChanged: (i) {
                                  if (i == _onglet) return;
                                  setState(() => _onglet = i);
                                },
                              ),
                              TitreSectionMaquette(
                                titre: _libelleOnglet,
                                haut: 16,
                              ),
                              _listeActes(actes, vides[_onglet]),
                              if (_onglet == 2) _suiviCouples(),
                              ListeMaquette(
                                bas: 0,
                                enfants: [
                                  LigneMaquette(
                                    icone: 'file-text',
                                    titre: 'Attestations',
                                    separateur: false,
                                    onTap: _ouvrirAttestations,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              onPressed: _working ? null : _emettre,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                backgroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.blanc,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconeLucide(
                    nom: 'file-text',
                    taille: 21,
                    couleur: PaletteEsc.blanc,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Nouvel acte',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuiviCouple {
  final Accompagnement suivi;
  final String nom;
  final int? rencontres;

  const _SuiviCouple({
    required this.suivi,
    required this.nom,
    required this.rencontres,
  });

  String get sousTitre {
    final nombre = rencontres;
    if (nombre != null && nombre <= 6) return 'Rencontre $nombre/6';
    return suivi.statut == 'termine' ? 'Terminé' : 'En cours';
  }
}
