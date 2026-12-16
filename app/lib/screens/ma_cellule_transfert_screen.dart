import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../models/transfert.dart';
import '../state/app_state.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/recherche_eglise.dart';

/// Ma cellule, porte unique dans le Menu fidèle.
/// Données réelles du membre lié seulement.
class MaCelluleScreen extends StatefulWidget {
  const MaCelluleScreen({super.key});

  @override
  State<MaCelluleScreen> createState() => _MaCelluleScreenState();
}

class _MaCelluleScreenState extends State<MaCelluleScreen> {
  late Future<MaCellule> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaCellule();
  }

  void _recharger() {
    setState(() => _future = context.read<AppState>().api.getMaCellule());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Ma cellule'),
      ),
      body: FutureBuilder<MaCellule>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: messageErreurSimple(snapshot.error!),
              onRetry: _recharger,
            );
          }
          final data = snapshot.data!;
          final cellule = data.cellule;
          return RefreshIndicator(
            onRefresh: () async {
              _recharger();
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                if (cellule == null)
                  const EtatVideMaquette(message: 'Aucune cellule.')
                else
                  ListeMaquette(
                    enfants: [
                      LigneMaquette(
                        icone: 'users-round',
                        titre: cellule.nom,
                        sousTitre: cellule.quartier,
                      ),
                      LigneMaquette(
                        icone: 'user',
                        titre: 'Responsable',
                        valeur: data.responsableNom ?? 'Sans responsable',
                      ),
                      if ((cellule.jourReunion ?? '').isNotEmpty ||
                          (cellule.heureReunion ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'clock',
                          titre: 'Réunion',
                          valeur: [
                            cellule.jourReunion,
                            cellule.heureReunion,
                          ].where((v) => (v ?? '').isNotEmpty).join(' '),
                        ),
                      LigneMaquette(
                        icone: 'users',
                        titre: 'Membres',
                        valeur: '${data.membres}',
                        separateur: false,
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Demander un transfert, porte unique dans Mon église fidèle.
/// Destination par code, état visible, annulation avant décision.
class DemanderTransfertScreen extends StatefulWidget {
  const DemanderTransfertScreen({super.key});

  @override
  State<DemanderTransfertScreen> createState() =>
      _DemanderTransfertScreenState();
}

class _DemanderTransfertScreenState extends State<DemanderTransfertScreen> {
  final _code = TextEditingController();
  final _motif = TextEditingController();
  late Future<TransfertMembre?> _future;
  bool _envoi = false;
  String? _destinationNom;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMonTransfert();
  }

  @override
  void dispose() {
    _code.dispose();
    _motif.dispose();
    super.dispose();
  }

  void _recharger() {
    setState(() => _future = context.read<AppState>().api.getMonTransfert());
  }

  Future<void> _demander() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length < 4) {
      showApiError(context, 'Code destination obligatoire.');
      return;
    }
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.demanderMonTransfert(
        destinationCode: code,
        motif: _motif.text.trim(),
      );
      if (!mounted) return;
      _code.clear();
      _motif.clear();
      showSuccess(context, 'Demande envoyée.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _annuler(TransfertMembre transfert) async {
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.annulerMonTransfert(transfert.id);
      if (!mounted) return;
      showSuccess(context, 'Demande annulée.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  String _etat(TransfertMembre transfert) {
    if (transfert.status == 'en_attente') {
      if (transfert.decisionDepart == 'en_attente') {
        return 'En attente, église actuelle';
      }
      return 'En attente, église destination';
    }
    return transfert.statusLabel;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Demander un transfert'),
      ),
      body: FutureBuilder<TransfertMembre?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: messageErreurSimple(snapshot.error!),
              onRetry: _recharger,
            );
          }
          final transfert = snapshot.data;
          final enAttente = transfert?.status == 'en_attente';
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              if (transfert != null) ...[
                ListeMaquette(
                  enfants: [
                    LigneMaquette(
                      icone: 'church',
                      titre: transfert.egliseArriveeNom,
                      sousTitre: transfert.egliseArriveeCode,
                    ),
                    LigneMaquette(
                      icone: 'clock',
                      titre: 'État',
                      valeur: _etat(transfert),
                      separateur: false,
                    ),
                  ],
                ),
                if (enAttente) ...[
                  const SizedBox(height: 12),
                  BoutonSmartFidele(
                    icone: 'x',
                    label: 'Annuler la demande',
                    style: BoutonSmartStyle.secondaire,
                    chargement: _envoi,
                    onPressed: _envoi ? null : () => _annuler(transfert),
                  ),
                ],
              ],
              if (!enAttente) ...[
                RechercheEgliseSmart(
                  libelle: 'Église destination, nom ou code',
                  boutonPrincipal: false,
                  onTemple: (ministere, temple) {
                    setState(() {
                      _code.text = '${temple['code'] ?? ''}';
                      _destinationNom =
                          '${temple['nom'] ?? ministere['nom'] ?? ''}';
                    });
                  },
                ),
                if ((_destinationNom ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ListeMaquette(
                    enfants: [
                      LigneMaquette(
                        icone: 'church',
                        titre: _destinationNom!,
                        sousTitre: _code.text,
                        separateur: false,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Code de l’église destination',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _motif,
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: 'Motif, facultatif',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                BoutonSmartFidele(
                  icone: 'send',
                  label: 'Envoyer la demande',
                  chargement: _envoi,
                  onPressed: _envoi ? null : _demander,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
