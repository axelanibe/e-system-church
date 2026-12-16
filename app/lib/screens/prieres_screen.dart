import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'package:provider/provider.dart';

import '../models/member.dart';
import '../models/prieres.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import 'chaine_priere_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Module 5 — Demandes de prière et messages internes.
class PrieresScreen extends StatefulWidget {
  const PrieresScreen({super.key});

  @override
  State<PrieresScreen> createState() => _PrieresScreenState();
}

class _PrieresScreenState extends State<PrieresScreen> {
  int _tab = 0;
  final _searchController = TextEditingController();
  String _query = '';
  String? _statutFilter;
  bool? _confidentielFilter;

  late Future<List<DemandePriere>> _demandesFuture;
  late Future<List<MessageInterne>> _messagesFuture;
  late Future<MemberPage> _membresFuture;
  late Future<int> _heuresLibresFuture;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _demandesFuture = api.getDemandesPriere();
    _messagesFuture = api.getMessagesInternes();
    _membresFuture = api.getMembers();
    _heuresLibresFuture = api.getChainePriere().then(
      (jour) => jour.creneaux.where((c) => c.estLibre).length,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _demandesFuture = api.getDemandesPriere();
      _messagesFuture = api.getMessagesInternes();
      _heuresLibresFuture = api.getChainePriere().then(
        (jour) => jour.creneaux.where((c) => c.estLibre).length,
      );
    });
  }

  Future<void> _deleteDemande(DemandePriere demande) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement la demande de prière « ${demande.sujet} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteDemandePriere(demande.id);
      if (mounted) showSuccess(context, 'Demande de prière supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  bool _matches(String text) =>
      _query.isEmpty ||
      normaliserSansAccentsMaquette(
        text,
      ).contains(normaliserSansAccentsMaquette(_query));

  String _demandeLabel(String statut) {
    switch (statut) {
      case 'nouvelle':
        return 'Nouvelle';
      case 'en_cours':
        return 'En cours';
      case 'terminee':
        return 'Terminée';
      default:
        return statut;
    }
  }

  Future<void> _createDemande(List<Member> membres) async {
    final api = context.read<AppState>().api;
    final sujetController = TextEditingController();
    final demandeurController = TextEditingController();
    final detailsController = TextEditingController();
    String? memberId;
    bool confidentiel = false;
    await showCreateDialog(
      context: context,
      title: 'Nouvelle demande de prière',
      saveLabel: 'Créer',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: sujetController,
          label: 'Sujet *',
          aide: 'Ex. Guérison, emploi, famille',
        ),
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: memberId,
          onChanged: (v) => memberId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Membre concerné',
          aide:
              'Pour qui prie-t-on ? Choisissez un membre de la base, '
              'ou créez-le sur place s’il n’y est pas encore.',
        ),
        dialogTextField(
          controller: demandeurController,
          label: 'Nom du demandeur',
          aide:
              'Nom de la personne qui demande, s’il diffère du membre '
              'concerné.',
        ),
        dialogTextField(
          controller: detailsController,
          label: 'Détails',
          aide: 'Précisez la demande, sans détail médical sensible.',
          maxLines: 3,
        ),
        StatefulBuilder(
          builder:
              (context, setDialogState) => CheckboxListTile(
                title: const Text('Confidentiel'),
                value: confidentiel,
                contentPadding: EdgeInsets.zero,
                onChanged:
                    (v) => setDialogState(() => confidentiel = v ?? false),
              ),
        ),
      ],
      isValid: () => sujetController.text.trim().length >= 2,
      messageInvalide: 'Entrez un sujet (2 lettres au minimum).',
      onSave: () async {
        try {
          await context.read<AppState>().api.createDemandePriere(
            sujet: sujetController.text.trim(),
            memberId: memberId,
            demandeurNom:
                demandeurController.text.trim().isEmpty
                    ? null
                    : demandeurController.text.trim(),
            details:
                detailsController.text.trim().isEmpty
                    ? null
                    : detailsController.text.trim(),
            confidentiel: confidentiel,
          );
          if (mounted) showSuccess(context, 'Demande de prière créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _setDemandeStatut(DemandePriere demande, String statut) async {
    try {
      await context.read<AppState>().api.setDemandePriereStatut(
        demande.id,
        statut,
      );
      if (mounted) showSuccess(context, 'Demande mise à jour.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _createMessage(List<Member> membres) async {
    final api = context.read<AppState>().api;
    final sujetController = TextEditingController();
    final corpsController = TextEditingController();
    String? destinataireId;
    await showCreateDialog(
      context: context,
      title: 'Nouveau message interne',
      saveLabel: 'Envoyer',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: sujetController,
          label: 'Sujet *',
          aide: 'Ex. Réunion du département',
        ),
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: destinataireId,
          onChanged: (v) => destinataireId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Destinataire',
          aide:
              'À qui s’adresse ce message ? Choisissez un membre de la '
              'base, ou créez-le sur place s’il n’y est pas encore.',
        ),
        dialogTextField(
          controller: corpsController,
          label: 'Message *',
          aide: 'Le message lui-même, en clair.',
          maxLines: 4,
        ),
      ],
      isValid:
          () =>
              sujetController.text.trim().length >= 2 &&
              corpsController.text.trim().isNotEmpty,
      messageInvalide: 'Entrez un sujet (2 lettres au minimum) et un message.',
      onSave: () async {
        try {
          await context.read<AppState>().api.createMessageInterne(
            sujet: sujetController.text.trim(),
            corps: corpsController.text.trim(),
            destinataireId: destinataireId,
          );
          if (mounted) showSuccess(context, 'Message envoyé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  void _detailDemande(DemandePriere d, bool peutGerer) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    d.sujet,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      if ((d.demandeurNom ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'user',
                          titre: 'Demandeur',
                          sousTitre: d.demandeurNom,
                        ),
                      if (d.createdAt != null)
                        LigneMaquette(
                          icone: 'calendar-days',
                          titre: 'Date',
                          sousTitre: formatDate(d.createdAt),
                        ),
                      if ((d.details ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'file-text',
                          titre: 'Détails',
                          sousTitre: d.details,
                        ),
                      if (peutGerer)
                        const LigneMaquette(
                          icone: 'user-check',
                          titre: 'Qui gère',
                          sousTitre: 'Responsable de culte',
                          separateur: false,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _demandesTab(List<Member> membres) {
    final peutGerer = context.watch<AppState>().canManageMembers;
    return FutureBuilder<List<DemandePriere>>(
      future: _demandesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: messageErreurSimple(snapshot.error!),
            onRetry: _refresh,
          );
        }
        final toutes = snapshot.data!;
        final items =
            toutes.where((d) {
              if (_statutFilter != null && d.statut != _statutFilter) {
                return false;
              }
              if (_confidentielFilter != null &&
                  d.confidentiel != _confidentielFilter) {
                return false;
              }
              return _matches('${d.sujet} ${d.demandeurNom ?? ''}');
            }).toList();
        return FutureBuilder<int>(
          future: _heuresLibresFuture,
          builder: (context, heuresSnap) {
            return RefreshIndicator(
              color: PaletteEsc.bleu,
              onRefresh: () async => _refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  _ChiffresC([
                    (
                      '${toutes.where((d) => d.statut == 'nouvelle').length}',
                      'Nouvelles',
                    ),
                    (
                      '${toutes.where((d) => d.statut == 'en_cours').length}',
                      'En cours',
                    ),
                    (
                      '${heuresSnap.hasError ? '—' : (heuresSnap.data ?? 0)}',
                      'Heures libres',
                    ),
                  ]),
                  if (heuresSnap.hasError) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Heures libres indisponibles. '
                      '${messageErreurSimple(heuresSnap.error!)}',
                      style: const TextStyle(color: PaletteEsc.texteSecondaire),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (peutGerer) const _QuiGereC('Responsable de culte'),
                  RechercheMaquette(
                    controller: _searchController,
                    hint: 'Rechercher',
                    libelleAccessible: 'Rechercher une demande de prière',
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                  const SizedBox(height: 8),
                  PaireFiltresDeroulantsMaquette<String?, bool?>(
                    premier: DescripteurFiltreMaquette<String?>(
                      libelle: 'Statut',
                      hintRecherche: 'Rechercher un statut',
                      valeur: _statutFilter,
                      valeurParDefaut: null,
                      options: const [
                        OptionFiltreMaquette<String?>(
                          valeur: null,
                          libelle: 'Toutes',
                        ),
                        OptionFiltreMaquette<String?>(
                          valeur: 'nouvelle',
                          libelle: 'Nouvelles',
                        ),
                        OptionFiltreMaquette<String?>(
                          valeur: 'en_cours',
                          libelle: 'En cours',
                        ),
                        OptionFiltreMaquette<String?>(
                          valeur: 'terminee',
                          libelle: 'Terminées',
                        ),
                      ],
                      onChanged: (v) => setState(() => _statutFilter = v),
                    ),
                    second: DescripteurFiltreMaquette<bool?>(
                      libelle: 'Confidentiel',
                      hintRecherche: 'Rechercher',
                      valeur: _confidentielFilter,
                      valeurParDefaut: null,
                      options: const [
                        OptionFiltreMaquette<bool?>(
                          valeur: null,
                          libelle: 'Tous',
                        ),
                        OptionFiltreMaquette<bool?>(
                          valeur: true,
                          libelle: 'Confidentiel',
                        ),
                        OptionFiltreMaquette<bool?>(
                          valeur: false,
                          libelle: 'Non confidentiel',
                        ),
                      ],
                      onChanged: (v) => setState(() => _confidentielFilter = v),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    const EtatVideMaquette(message: 'Aucune demande.')
                  else
                    ListeMaquette(
                      enfants: [
                        for (var i = 0; i < items.length; i++)
                          LigneMaquette(
                            icone: 'flame',
                            titre: items[i].sujet,
                            sousTitre: [
                              if ((items[i].demandeurNom ?? '').isNotEmpty)
                                items[i].demandeurNom!,
                              if (items[i].createdAt != null)
                                formatDate(items[i].createdAt),
                              if (items[i].confidentiel) 'Confidentiel',
                            ].join(' · '),
                            valeur:
                                items[i].statut == 'nouvelle'
                                    ? null
                                    : _demandeLabel(items[i].statut),
                            separateur: i < items.length - 1,
                            onTap: () => _detailDemande(items[i], peutGerer),
                            fin:
                                peutGerer
                                    ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (items[i].statut == 'nouvelle')
                                          TextButton(
                                            onPressed:
                                                () => _setDemandeStatut(
                                                  items[i],
                                                  'en_cours',
                                                ),
                                            child: const Text('En cours'),
                                          ),
                                        _TroisPointsC(
                                          actions: [
                                            if (items[i].statut != 'en_cours')
                                              ('en_cours', 'Passer en cours'),
                                            if (items[i].statut != 'terminee')
                                              ('terminee', 'Marquer terminée'),
                                            ('supprimer', 'Supprimer'),
                                          ],
                                          onChoix: (choix) {
                                            if (choix == 'supprimer') {
                                              _deleteDemande(items[i]);
                                            } else {
                                              _setDemandeStatut(
                                                items[i],
                                                choix,
                                              );
                                            }
                                          },
                                        ),
                                      ],
                                    )
                                    : null,
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _messagesContenu(List<Member> membres) {
    final noms = {for (final m in membres) m.id: m.fullName};
    return FutureBuilder<List<MessageInterne>>(
      future: _messagesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: messageErreurSimple(snapshot.error!),
            onRetry: _refresh,
          );
        }
        final tous = snapshot.data!;
        final items =
            tous.where((m) => _matches('${m.sujet} ${m.corps}')).toList();
        return RefreshIndicator(
          color: PaletteEsc.bleu,
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _ChiffresC([
                ('${tous.length}', 'Messages'),
                (
                  '${tous.where((m) => m.destinataireId != null).length}',
                  'Destinataires',
                ),
                ('${membres.length}', 'Membres'),
              ]),
              const SizedBox(height: 12),
              RechercheMaquette(
                controller: _searchController,
                hint: 'Rechercher',
                libelleAccessible: 'Rechercher un message',
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                const EtatVideMaquette(message: 'Aucun message.')
              else
                ListeMaquette(
                  enfants: [
                    for (var i = 0; i < items.length; i++)
                      LigneMaquette(
                        icone: 'send',
                        titre: items[i].sujet,
                        sousTitre: [
                          if (items[i].destinataireId != null)
                            noms[items[i].destinataireId] ?? '',
                          afficherDateTime(items[i].createdAt),
                        ].where((e) => e.isNotEmpty).join(' · '),
                        separateur: i < items.length - 1,
                        onTap: () => _detailDemandeMessage(items[i], noms),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  void _detailDemandeMessage(MessageInterne m, Map<String, String> noms) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    m.sujet,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      if (m.destinataireId != null)
                        LigneMaquette(
                          icone: 'user',
                          titre: 'Destinataire',
                          sousTitre: noms[m.destinataireId] ?? '',
                        ),
                      LigneMaquette(
                        icone: 'message-circle',
                        titre: 'Message',
                        sousTitre: m.corps,
                        separateur: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  void _ouvrirMessages(List<Member> membres) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              backgroundColor: PaletteEsc.surface,
              appBar: AppBarMaquette(
                automaticallyImplyLeading: false,
                leadingWidth: 84,
                leading: const RetourMotMaquette(),
                title: const Text('Messages internes'),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: BoutonCreationPlus(
                      tooltip: 'Nouveau message',
                      onPressed: () => _createMessage(membres),
                    ),
                  ),
                ],
              ),
              body: StatefulBuilder(
                builder: (context, setLocal) => _messagesContenu(membres),
              ),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          automaticallyImplyLeading: false,
          leadingWidth: 84,
          leading: const RetourMotMaquette(),
          title: const Text('Prière'),
          actions: [
            if (_tab == 0)
              BoutonCreationPlus(
                tooltip: 'Nouvelle demande',
                onPressed: () async {
                  try {
                    final membres = (await _membresFuture).membres;
                    if (mounted) await _createDemande(membres);
                  } catch (e) {
                    if (context.mounted) showApiError(context, e);
                  }
                },
              ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FutureBuilder<MemberPage>(
                future: _membresFuture,
                builder:
                    (context, snapshot) => _TroisPointsC(
                      actions: const [('messages', 'Messages internes')],
                      onChoix: (_) {
                        final membres =
                            snapshot.data?.membres ?? const <Member>[];
                        _ouvrirMessages(membres);
                      },
                    ),
              ),
            ),
          ],
        ),
        body: FutureBuilder<MemberPage>(
          future: _membresFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return AppError(
                message: messageErreurSimple(snapshot.error!),
                onRetry:
                    () => setState(() {
                      _membresFuture =
                          context.read<AppState>().api.getMembers();
                    }),
              );
            }
            final membres = snapshot.data!.membres;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: SegmentsMaquette(
                    libelles: const ['Demandes', 'Chaîne'],
                    index: _tab,
                    onChanged:
                        (i) => setState(() {
                          _tab = i;
                          _query = '';
                          _searchController.clear();
                        }),
                  ),
                ),
                Expanded(
                  child:
                      _tab == 0
                          ? _demandesTab(membres)
                          : const ChainePriereContenu(titreVisible: false),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Chiffres compacts du groupe C. Trois cartes blanches au plus,
/// chiffre d'abord, libellé court dessous. Aide locale, aucun
/// composant partagé créé sans accord.
class _ChiffresC extends StatelessWidget {
  const _ChiffresC(this.entrees);

  final List<(String, String)> entrees;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$1,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$2,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Trois points du groupe C. Surplus d'actions seulement,
/// action principale visible hors du menu.
class _TroisPointsC extends StatelessWidget {
  const _TroisPointsC({required this.actions, required this.onChoix});

  final List<(String, String)> actions;
  final ValueChanged<String> onChoix;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Plus d’actions',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: IconeLucide(
            nom: 'more-horizontal',
            taille: 22,
            couleur: PaletteEsc.texte,
          ),
        ),
      ),
      onSelected: onChoix,
      itemBuilder:
          (context) => [
            for (final action in actions)
              PopupMenuItem<String>(value: action.$1, child: Text(action.$2)),
          ],
    );
  }
}

/// Qui gère compact, une ligne. Nom réel si connu, rôle sinon,
/// aucun nom inventé.
class _QuiGereC extends StatelessWidget {
  const _QuiGereC(this.sousTitre);

  final String sousTitre;

  @override
  Widget build(BuildContext context) {
    return ListeMaquette(
      bas: 12,
      enfants: [
        LigneMaquette(
          icone: 'user-check',
          titre: 'Qui gère',
          sousTitre: sousTitre,
          separateur: false,
        ),
      ],
    );
  }
}
