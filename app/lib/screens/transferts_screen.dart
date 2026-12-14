import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/church.dart';
import '../models/member.dart';
import '../models/transfert.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Transferts de membre entre branches : demande par matricule, validation
/// par les deux pasteurs (départ puis arrivée), historique gardé. À la
/// double acceptation, le membre change d'église et reçoit un nouveau
/// matricule dans l'église d'arrivée ; l'ancienne branche ne le voit plus.
class TransfertsScreen extends StatefulWidget {
  /// Matricule pré-rempli (vérification compacte de Mes annexes).
  final String? initialMatricule;

  const TransfertsScreen({super.key, this.initialMatricule});

  @override
  State<TransfertsScreen> createState() => _TransfertsScreenState();
}

class _TransfertsScreenState extends State<TransfertsScreen> {
  late Future<TransfertsResult> _future;
  final _matriculeController = TextEditingController();
  final _codeController = TextEditingController();
  final _motifController = TextEditingController();
  bool _sending = false;

  // Vérification avant envoi (P0 F-03) : le membre et l'église
  // d'arrivée sont retrouvés et affichés avant toute demande.
  // Tant que les deux ne sont pas retrouvés, l'envoi reste inactif.
  bool _verificationEnCours = false;
  Member? _membreVerifie;
  Church? _egliseVerifiee;
  String? _membreIntrouvable;
  String? _egliseIntrouvable;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getTransferts();
    if (widget.initialMatricule != null &&
        widget.initialMatricule!.trim().isNotEmpty) {
      _matriculeController.text = widget.initialMatricule!.trim().toUpperCase();
    }
  }

  @override
  void dispose() {
    _matriculeController.dispose();
    _codeController.dispose();
    _motifController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _future = context.read<AppState>().api.getTransferts());
    await _future;
  }

  Future<void> _decide(String id, bool accept) async {
    try {
      await context.read<AppState>().api.decideTransfert(id, accept: accept);
      if (!mounted) return;
      showSuccess(
        context,
        accept ? 'Transfert accepté de votre côté.' : 'Transfert refusé.',
      );
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _annuler(String id) async {
    try {
      await context.read<AppState>().api.annulerTransfert(id);
      if (!mounted) return;
      showSuccess(context, 'Demande de transfert annulée.');
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// La saisie a changé depuis la vérification : le résultat affiché
  /// ne vaut plus, l'envoi se verrouille de nouveau.
  void _invaliderVerification() {
    if (_membreVerifie != null ||
        _egliseVerifiee != null ||
        _membreIntrouvable != null ||
        _egliseIntrouvable != null) {
      setState(() {
        _membreVerifie = null;
        _egliseVerifiee = null;
        _membreIntrouvable = null;
        _egliseIntrouvable = null;
      });
    }
  }

  Future<void> _verifier() async {
    final matricule = _matriculeController.text.trim().toUpperCase();
    final code = _codeController.text.trim().toUpperCase();
    if (matricule.isEmpty) {
      showApiError(context, 'Saisissez le matricule du membre.');
      return;
    }
    if (code.length < 4) {
      showApiError(context, 'Saisissez le code de l’église d’arrivée.');
      return;
    }
    setState(() {
      _verificationEnCours = true;
      _membreVerifie = null;
      _egliseVerifiee = null;
      _membreIntrouvable = null;
      _egliseIntrouvable = null;
    });
    final api = context.read<AppState>().api;
    Member? membre;
    Church? eglise;
    String? erreurMembre;
    String? erreurEglise;
    try {
      final page = await api.getMembers(q: matricule);
      membre =
          page.membres
              .where((m) => m.matricule.toUpperCase() == matricule)
              .firstOrNull;
      if (membre == null) {
        erreurMembre = 'Membre introuvable pour ce matricule.';
      }
    } catch (e) {
      erreurMembre = 'Membre introuvable pour ce matricule.';
    }
    try {
      final presentation = await api.getPresentation(code);
      eglise = presentation.eglise;
    } catch (e) {
      erreurEglise = 'Église introuvable pour ce code.';
    }
    if (!mounted) return;
    setState(() {
      _verificationEnCours = false;
      _membreVerifie = membre;
      _egliseVerifiee = eglise;
      _membreIntrouvable = erreurMembre;
      _egliseIntrouvable = erreurEglise;
    });
  }

  Future<void> _request() async {
    final matricule = _matriculeController.text.trim().toUpperCase();
    final code = _codeController.text.trim().toUpperCase();
    if (matricule.isEmpty) {
      showApiError(context, 'Saisissez le matricule du membre.');
      return;
    }
    if (code.length < 4) {
      showApiError(context, 'Saisissez le code de l’église d’arrivée.');
      return;
    }
    setState(() => _sending = true);
    try {
      await context.read<AppState>().api.requestTransfert(
        matricule: matricule,
        destinationCode: code,
        motif:
            _motifController.text.trim().isEmpty
                ? null
                : _motifController.text.trim(),
      );
      if (!mounted) return;
      _matriculeController.clear();
      _codeController.clear();
      _motifController.clear();
      setState(() {
        _membreVerifie = null;
        _egliseVerifiee = null;
        _membreIntrouvable = null;
        _egliseIntrouvable = null;
      });
      showSuccess(context, 'Demande envoyée.');
      await _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _transfertTile(
    TransfertMembre t, {
    required bool aTraiter,
    required bool emis,
  }) {
    final color = switch (t.status) {
      'accepte' => PaletteAdmin.violet,
      'refuse' || 'annule' => PaletteAdmin.rouge,
      _ => PaletteEsc.texteSecondaire,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.swap_horiz_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t.membreNom,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(fontSize: 13.5),
                  ),
                ),
                StatusChip(label: t.statusLabel, color: color),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Ancien matricule : ${t.ancienMatricule}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
            const SizedBox(height: 8),
            Text(
              '${t.egliseDepartNom} (${t.egliseDepartCode}) → ${t.egliseArriveeNom} (${t.egliseArriveeCode})',
            ),
            if (t.nouveauMatricule != null)
              Text('Nouveau matricule : ${t.nouveauMatricule}'),
            Text(
              'Départ : ${TransfertMembre.labelForDecision(t.decisionDepart)} · Arrivée : ${TransfertMembre.labelForDecision(t.decisionArrivee)}',
            ),
            if (t.motif != null && t.motif!.isNotEmpty)
              Text('Motif : ${t.motif}'),
            Text(formatDate(t.createdAt)),
            if (aTraiter || (emis && t.status == 'en_attente')) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (aTraiter) ...[
                    OutlinedButton.icon(
                      onPressed: () => _decide(t.id, true),
                      icon: const Icon(Icons.check),
                      label: const Text(
                        'Accepter',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _decide(t.id, false),
                      icon: const Icon(Icons.close),
                      label: const Text(
                        'Refuser',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ],
                  if (emis && t.status == 'en_attente')
                    OutlinedButton.icon(
                      onPressed: () => _annuler(t.id),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text(
                        'Annuler la demande',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(
    String title,
    List<TransfertMembre> items, {
    required bool aTraiter,
    required bool emis,
    required String vide,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title: title),
        if (items.isEmpty)
          EmptyState(icon: Icons.swap_horiz_outlined, message: vide)
        else
          ...items.map(
            (t) => _transfertTile(t, aTraiter: aTraiter, emis: emis),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Transferts de membres')),
      body: FutureBuilder<TransfertsResult>(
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
          final result = snapshot.data!;
          // Tout est vide : un seul message, pas quatre états vides
          // empilés (un par section).
          final toutVide =
              result.aTraiter.isEmpty &&
              result.emises.isEmpty &&
              result.recues.isEmpty &&
              result.historique.isEmpty;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.isAdmin) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Demander un transfert',
                            style: Theme.of(
                              context,
                            ).textTheme.titleMedium?.copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Étape 1 sur 2 — saisissez, puis vérifiez le membre et l’église d’arrivée avant tout envoi.',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _matriculeController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Matricule du membre',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => _invaliderVerification(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Code de l’église d’arrivée',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => _invaliderVerification(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _motifController,
                            decoration: const InputDecoration(
                              labelText: 'Motif (facultatif)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _verificationEnCours ? null : _verifier,
                            child:
                                _verificationEnCours
                                    ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                    : const Text(
                                      'Vérifier avant l’envoi',
                                      style: TextStyle(fontSize: 13.5),
                                    ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Vérification avant envoi',
                            style: Theme.of(
                              context,
                            ).textTheme.titleSmall?.copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: 'Membre : ',
                                  style: TextStyle(fontSize: 10.5),
                                ),
                                TextSpan(
                                  text:
                                      _membreVerifie != null
                                          ? '${_membreVerifie!.fullName} (${_membreVerifie!.matricule})'
                                          : _membreIntrouvable ??
                                              'Nom et matricule — affichés après vérification',
                                  style:
                                      _membreVerifie != null
                                          ? const TextStyle(
                                            color: PaletteAdmin.violet,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                          )
                                          : _membreIntrouvable != null
                                          ? TextStyle(
                                            color:
                                                Theme.of(
                                                  context,
                                                ).colorScheme.error,
                                            fontSize: 12.5,
                                          )
                                          : const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: 'Église d’arrivée : ',
                                  style: TextStyle(fontSize: 10.5),
                                ),
                                TextSpan(
                                  text:
                                      _egliseVerifiee != null
                                          ? '${_egliseVerifiee!.name} (${_egliseVerifiee!.code})'
                                          : _egliseIntrouvable ??
                                              'Nom et code — affichés après vérification',
                                  style:
                                      _egliseVerifiee != null
                                          ? const TextStyle(
                                            color: PaletteAdmin.violet,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                          )
                                          : _egliseIntrouvable != null
                                          ? TextStyle(
                                            color:
                                                Theme.of(
                                                  context,
                                                ).colorScheme.error,
                                            fontSize: 12.5,
                                          )
                                          : const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'L’envoi ne se débloque qu’une fois le membre et l’église d’arrivée retrouvés et confirmés à l’écran. Si l’un des deux est introuvable, rien ne part.',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 12),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed:
                                (_sending ||
                                        _membreVerifie == null ||
                                        _egliseVerifiee == null)
                                    ? null
                                    : _request,
                            child: const Text(
                              'Confirmer et envoyer',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (toutVide)
                  const EmptyState(
                    icon: Icons.swap_horiz_outlined,
                    message:
                        'Aucun transfert pour l’instant.\nLes transferts demandés s’afficheront ici.',
                  )
                else ...[
                  _section(
                    'Décisions en attente',
                    result.aTraiter,
                    aTraiter: true,
                    emis: false,
                    vide: 'Aucun transfert en attente de décision.',
                  ),
                  _section(
                    'Demandes émises',
                    result.emises,
                    aTraiter: false,
                    emis: true,
                    vide: 'Aucune demande émise.',
                  ),
                  _section(
                    'Demandes reçues',
                    result.recues,
                    aTraiter: false,
                    emis: false,
                    vide: 'Aucune demande reçue.',
                  ),
                  _section(
                    'Historique',
                    result.historique,
                    aTraiter: false,
                    emis: false,
                    vide: 'Aucun transfert dans l’historique.',
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
