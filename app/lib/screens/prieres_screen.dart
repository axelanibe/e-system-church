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
import '../widgets/liste_avec_fab.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import 'chaine_priere_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Module 5 — Demandes de prière et messages internes.
class PrieresScreen extends StatefulWidget {
  const PrieresScreen({super.key});

  @override
  State<PrieresScreen> createState() => _PrieresScreenState();
}

class _PrieresScreenState extends State<PrieresScreen> {
  int _tab = 0;

  // L'onglet Demandes est-il vide ? Sert à masquer le FAB quand
  // l'état vide affiche déjà le bouton de création (un seul bouton).
  bool _demandesVides = false;
  // Idem pour l'onglet Messages internes.
  bool _messagesVides = false;
  final _searchController = TextEditingController();
  String _query = '';
  String? _statutFilter;

  late Future<List<DemandePriere>> _demandesFuture;
  late Future<List<MessageInterne>> _messagesFuture;
  late Future<MemberPage> _membresFuture;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _demandesFuture = api.getDemandesPriere();
    _messagesFuture = api.getMessagesInternes();
    _membresFuture = api.getMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      if (_tab == 0) {
        _demandesFuture = api.getDemandesPriere(statut: _statutFilter);
      } else {
        _messagesFuture = api.getMessagesInternes();
      }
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
      _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  Color _demandeColor(String statut) {
    switch (statut) {
      case 'nouvelle':
        return PaletteEsc.texteSecondaire;
      case 'en_cours':
        return AppTheme.bleuFonce;
      case 'terminee':
        return PaletteAdmin.violet;
      default:
        return Colors.grey;
    }
  }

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

  Widget _demandesTab(List<Member> membres) {
    // Lot B, tranche 1 : seuls l'admin et le responsable de culte peuvent
    // modifier ou supprimer une demande (le serveur l'impose aussi) ;
    // tout membre peut en déposer une et lire les non confidentielles.
    final peutGerer = context.watch<AppState>().canManageMembers;
    return Column(
      children: [
        searchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          label: 'Rechercher une demande de prière',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry
                    in <String, String?>{
                      'Toutes': null,
                      'Nouvelles': 'nouvelle',
                      'En cours': 'en_cours',
                      'Terminées': 'terminee',
                    }.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(entry.key),
                      selected: _statutFilter == entry.value,
                      onSelected: (_) {
                        setState(() {
                          _statutFilter = entry.value;
                          _demandesFuture = context
                              .read<AppState>()
                              .api
                              .getDemandesPriere(statut: entry.value);
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<DemandePriere>>(
            future: _demandesFuture,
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
                  snapshot.data!.where((d) => _matches(d.sujet)).toList();
              if (items.isEmpty != _demandesVides) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _demandesVides != items.isEmpty) {
                    setState(() => _demandesVides = items.isEmpty);
                  }
                });
              }
              if (items.isEmpty) {
                return EmptyState(
                  icone: const IconeLucide(nom: 'flame'),
                  message:
                      snapshot.data!.isEmpty
                          ? 'Aucune demande.'
                          : 'Aucune demande ne correspond à la recherche.',
                  actionLabel: 'Créer une demande',
                  onAction: () => _createDemande(membres),
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final d = items[index];
                      return Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: IconeLucide(nom: 'flame'),
                          ),
                          title: Text(d.sujet),
                          subtitle: Text(
                            '${d.demandeurNom ?? '—'}'
                            '${d.confidentiel ? ' · Confidentiel' : ''}'
                            '${d.details != null ? ' · ${d.details}' : ''}'
                            ' · ${afficherDateTime(d.createdAt)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatusChip(
                                label: _demandeLabel(d.statut),
                                color: _demandeColor(d.statut),
                              ),
                              if (peutGerer)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Supprimer',
                                  onPressed: () => _deleteDemande(d),
                                ),
                            ],
                          ),
                          onTap:
                              peutGerer
                                  ? () async {
                                    String? choix;
                                    await showDialog<void>(
                                      context: context,
                                      builder:
                                          (ctx) => AlertDialog(
                                            title: Text(d.sujet),
                                            content: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (d.demandeurNom != null)
                                                  Text(
                                                    'Demandé par : ${d.demandeurNom}',
                                                  ),
                                                if (d.createdAt != null)
                                                  Text(
                                                    'Le ${formatDate(d.createdAt)}',
                                                  ),
                                                Text(
                                                  'Statut actuel : ${_demandeLabel(d.statut)}',
                                                ),
                                                if (d.details != null &&
                                                    d.details!.isNotEmpty) ...[
                                                  const SizedBox(height: 8),
                                                  Text(d.details!),
                                                ],
                                              ],
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed:
                                                    () =>
                                                        Navigator.of(ctx).pop(),
                                                child: const Text('Fermer'),
                                              ),
                                              if (d.statut != 'en_cours')
                                                TextButton(
                                                  onPressed: () {
                                                    choix = 'en_cours';
                                                    Navigator.of(ctx).pop();
                                                  },
                                                  child: const Text(
                                                    'Passer en cours',
                                                  ),
                                                ),
                                              if (d.statut != 'terminee')
                                                TextButton(
                                                  onPressed: () {
                                                    choix = 'terminee';
                                                    Navigator.of(ctx).pop();
                                                  },
                                                  child: const Text(
                                                    'Marquer terminée',
                                                  ),
                                                ),
                                            ],
                                          ),
                                    );
                                    if (choix != null) {
                                      await _setDemandeStatut(d, choix!);
                                    }
                                  }
                                  : null,
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _messagesTab(List<Member> membres) {
    final noms = {for (final m in membres) m.id: m.fullName};
    return Column(
      children: [
        searchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          label: 'Rechercher un message',
        ),
        Expanded(
          child: FutureBuilder<List<MessageInterne>>(
            future: _messagesFuture,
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
                  snapshot.data!.where((m) => _matches(m.sujet)).toList();
              if (items.isEmpty != _messagesVides) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _messagesVides != items.isEmpty) {
                    setState(() => _messagesVides = items.isEmpty);
                  }
                });
              }
              if (items.isEmpty) {
                return EmptyState(
                  icone: const IconeLucide(nom: 'send'),
                  message:
                      snapshot.data!.isEmpty
                          ? 'Aucun message.'
                          : 'Aucun message ne correspond à la recherche.',
                  actionLabel: 'Écrire un message',
                  onAction: () => _createMessage(membres),
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final m = items[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: IconeLucide(nom: 'send'),
                        ),
                        title: Text(m.sujet),
                        subtitle: Text(
                          '${m.destinataireId != null ? 'À : ${noms[m.destinataireId] ?? '—'} · ' : ''}${m.corps} · ${afficherDateTime(m.createdAt)}',
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBarMaquette(
            title: const Text('Prière'),
            bottom: TabBar(
              isScrollable: true,
              onTap:
                  (i) => setState(() {
                    _tab = i;
                    _query = '';
                    _searchController.clear();
                  }),
              tabs: const [
                Tab(text: 'Demandes'),
                Tab(text: 'Messages internes'),
                Tab(text: 'Chaîne de prière'),
              ],
            ),

            actions: [
              if (!(((_tab == 2) ||
                  (_tab == 0 && _demandesVides) ||
                  (_tab == 1 && _messagesVides))))
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: BoutonCreationPlus(
                    tooltip: _tab == 0 ? 'Nouvelle demande' : 'Nouveau message',
                    onPressed: () async {
                      try {
                        final membres = (await _membresFuture).membres;
                        if (!mounted) return;
                        if (_tab == 0) {
                          await _createDemande(membres);
                        } else {
                          await _createMessage(membres);
                        }
                      } catch (e) {
                        if (context.mounted) showApiError(context, e);
                      }
                    },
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
                  message: snapshot.error.toString(),
                  onRetry:
                      () => setState(() {
                        _membresFuture =
                            context.read<AppState>().api.getMembers();
                      }),
                );
              }
              final membres = snapshot.data!.membres;
              return TabBarView(
                children: [
                  _demandesTab(membres),
                  _messagesTab(membres),
                  const ChainePriereContenu(),
                ],
              );
            },
          ),
          // L'onglet Chaîne de prière n'a pas de bouton d'action
          // global : prendre ou libérer se fait sur chaque créneau.
        ),
      ),
    );
  }
}
