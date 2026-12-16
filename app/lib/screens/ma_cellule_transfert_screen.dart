import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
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
                  const EtatVideMaquette(message: 'Aucune cellule')
                else ...[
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
                        separateur:
                            (cellule.jourReunion ?? '').isNotEmpty ||
                            (cellule.heureReunion ?? '').isNotEmpty,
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
                          separateur: false,
                        ),
                    ],
                  ),
                  // Membres réels de ma cellule (maquette §5.4) :
                  // nom, fonction. Aucun membre d'une autre cellule.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                    child: Text(
                      'Membres (${data.membresListe.length})',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (data.membresListe.isEmpty)
                    const EtatVideMaquette(message: 'Aucun membre')
                  else
                    ListeMaquette(
                      enfants: [
                        for (var i = 0; i < data.membresListe.length; i++)
                          LigneMaquette(
                            icone: 'users-round',
                            titre: data.membresListe[i].nom,
                            sousTitre: [
                              if ((data.membresListe[i].fonction ?? '')
                                  .isNotEmpty)
                                data.membresListe[i].fonction!,
                              if (data.membresListe[i].estResponsable)
                                'Responsable',
                              if (data.membresListe[i].estMoi) 'Moi',
                            ].join(' · '),
                            separateur: i < data.membresListe.length - 1,
                          ),
                      ],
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

/// Demander un transfert, porte unique dans Mon église fidèle.
/// Maquette §5.3 : en-tête personne, choix destination, nouvelle
/// localité facultative, motif facultatif, puis confirmation
/// De / Vers / Rôle à destination / Date / Motif /
/// « Même compte, aucun doublon » avant l'envoi. Envoi fait :
/// carte « Transfert en attente », État « En attente
/// d'acceptation », Destination, Rôle, Motif, annulation avant
/// acceptation. La personne reste dans l'église source jusqu'à
/// acceptation. L'API ne connaît ni rôle à destination ni
/// nouvelle localité : le rôle affiché est le rôle réel actuel,
/// la localité saisie part dans le motif envoyé, rien n'est
/// inventé ni perdu en silence.
class DemanderTransfertScreen extends StatefulWidget {
  const DemanderTransfertScreen({super.key});

  @override
  State<DemanderTransfertScreen> createState() =>
      _DemanderTransfertScreenState();
}

class _DemanderTransfertScreenState extends State<DemanderTransfertScreen> {
  final _localite = TextEditingController();
  final _motif = TextEditingController();
  late Future<TransfertMembre?> _future;
  late Future<FideleProfil> _profilFuture;
  bool _envoi = false;
  bool _confirmation = false;
  String _destinationCode = '';
  String? _destinationNom;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _future = api.getMonTransfert();
    _profilFuture = api.getMoi();
  }

  @override
  void dispose() {
    _localite.dispose();
    _motif.dispose();
    super.dispose();
  }

  void _recharger() => setState(_charger);

  String get _motifEnvoye {
    final localite = _localite.text.trim();
    final motif = _motif.text.trim();
    return [
      if (localite.isNotEmpty) 'Nouvelle localité : $localite',
      if (motif.isNotEmpty) motif,
    ].join(' — ');
  }

  void _voirConfirmation() {
    if (_destinationCode.trim().length < 4) {
      showApiError(context, 'Choisissez l’église destination.');
      return;
    }
    setState(() => _confirmation = true);
  }

  Future<void> _demander() async {
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.demanderMonTransfert(
        destinationCode: _destinationCode.trim().toUpperCase(),
        motif: _motifEnvoye,
      );
      if (!mounted) return;
      _localite.clear();
      _motif.clear();
      setState(() {
        _confirmation = false;
        _destinationCode = '';
        _destinationNom = null;
      });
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

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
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
          return FutureBuilder<FideleProfil>(
            future: _profilFuture,
            builder: (context, profilSnapshot) {
              final profil = profilSnapshot.data;
              final nom = profil?.user.fullName ?? state.user?.fullName ?? '';
              final egliseNom =
                  profil?.church.nomAffiche ?? state.church?.nomAffiche ?? '';
              final commune =
                  profil?.church.commune ??
                  profil?.church.city ??
                  state.church?.commune ??
                  state.church?.city ??
                  '';
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  if (profilSnapshot.hasError) ...[
                    Text(
                      'Profil indisponible. '
                      '${messageErreurSimple(profilSnapshot.error!)}',
                      style: MaquetteTokens.texte(
                        taille: 14,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ListeMaquette(
                    enfants: [
                      LigneMaquette(
                        icone: 'user',
                        titre: nom,
                        sousTitre: [
                          state.roleLabel,
                          egliseNom,
                          commune,
                        ].where((v) => v.isNotEmpty).join(', '),
                        separateur: false,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (enAttente) ...[
                    const MaquetteTitreSection(titre: 'Transfert en attente'),
                    ListeMaquette(
                      enfants: [
                        const LigneMaquette(
                          icone: 'clock',
                          titre: 'État',
                          valeur: 'En attente d’acceptation',
                        ),
                        LigneMaquette(
                          icone: 'church',
                          titre: 'Destination',
                          valeur: transfert!.egliseArriveeNom,
                        ),
                        LigneMaquette(
                          icone: 'user',
                          titre: 'Rôle',
                          valeur: state.roleLabel,
                        ),
                        if ((transfert.motif ?? '').isNotEmpty)
                          LigneMaquette(
                            icone: 'message-square',
                            titre: 'Motif',
                            valeur: transfert.motif,
                            separateur: false,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    BoutonSmartFidele(
                      icone: 'x',
                      label: 'Annuler la demande',
                      style: BoutonSmartStyle.secondaire,
                      chargement: _envoi,
                      onPressed: _envoi ? null : () => _annuler(transfert),
                    ),
                  ] else if (_confirmation) ...[
                    const MaquetteTitreSection(titre: 'Confirmation'),
                    ListeMaquette(
                      enfants: [
                        LigneMaquette(
                          icone: 'church',
                          titre: 'De',
                          valeur: [
                            egliseNom,
                            commune,
                          ].where((v) => v.isNotEmpty).join(', '),
                        ),
                        LigneMaquette(
                          icone: 'send',
                          titre: 'Vers',
                          valeur:
                              (_destinationNom ?? '').isNotEmpty
                                  ? _destinationNom
                                  : _destinationCode,
                        ),
                        LigneMaquette(
                          icone: 'user',
                          titre: 'Rôle à destination',
                          valeur: state.roleLabel,
                        ),
                        LigneMaquette(
                          icone: 'calendar-days',
                          titre: 'Date',
                          valeur: _date(DateTime.now()),
                        ),
                        if (_motifEnvoye.isNotEmpty)
                          LigneMaquette(
                            icone: 'message-square',
                            titre: 'Motif',
                            valeur: _motifEnvoye,
                          ),
                        const LigneMaquette(
                          icone: 'check',
                          titre: 'Même compte, aucun doublon',
                          separateur: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    BoutonSmartFidele(
                      icone: 'send',
                      label: 'Envoyer la demande',
                      chargement: _envoi,
                      onPressed: _envoi ? null : _demander,
                    ),
                    const SizedBox(height: 12),
                    BoutonSmartFidele(
                      icone: 'pencil',
                      label: 'Modifier',
                      style: BoutonSmartStyle.secondaire,
                      onPressed:
                          _envoi
                              ? null
                              : () => setState(() => _confirmation = false),
                    ),
                  ] else ...[
                    RechercheEgliseSmart(
                      libelle: 'Église destination, nom ou code',
                      boutonPrincipal: false,
                      onTemple: (ministere, temple) {
                        setState(() {
                          _destinationCode = '${temple['code'] ?? ''}';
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
                            sousTitre: _destinationCode,
                            separateur: false,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _localite,
                      style: const TextStyle(fontSize: 16),
                      decoration: const InputDecoration(
                        labelText: 'Nouvelle localité, facultatif',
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
                      label: 'Continuer',
                      onPressed: _voirConfirmation,
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}
