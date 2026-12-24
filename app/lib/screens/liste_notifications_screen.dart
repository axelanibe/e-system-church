import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/announcement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../utils/plateforme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_esc.dart';
import 'abonnement_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import 'rattachements_screen.dart';
import 'cultes_screen.dart';
import 'finances_screen.dart';
import 'mon_eglise_screen.dart';
import 'prieres_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'transferts_screen.dart';
import 'notifications_screen.dart';
import 'chaine_priere_screen.dart';
import 'activites_screen.dart';
import 'offrir_abonnement_screen.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Une notification réelle. Le poids est sa part du compteur
/// de la cloche en en-tête. Chaque notification mène à son
/// écran réel. Aucune notification inventée.
class ElementNotification {
  final String icone;
  final String titre;
  final String sousTitre;
  final int poids;
  final Widget Function() ecran;
  final String? rattachementId;

  /// Bouton visible, Abonnement pour alerte quota mère.
  final String? actionLibelle;

  /// Notification ciblée à marquer lue à l'ouverture.
  final String? notificationId;

  const ElementNotification({
    required this.icone,
    required this.titre,
    required this.sousTitre,
    this.poids = 1,
    required this.ecran,
    this.rattachementId,
    this.actionLibelle,
    this.notificationId,
  });
}

/// Charge les notifications depuis les API réelles lisibles
/// pour le rôle. Chaque source échoue seule, sans inventer.
/// Fidèle (maquette §5.1) : annonces et notifications ciblées
/// réelles seulement. La cloche ne compte que les non lues.
/// Rendez-vous et cotisation vivent sur l'accueil, pas ici.
/// Rien d'inventé.
/// Admin mère et annexe : transferts à décider, rattachements
/// reçus en attente pour la mère, demandes de liaison en attente,
/// prières nouvelles, rendez-vous en attente, abonnement proche
/// de l'expiration ou expiré, présences d'un culte passé récent
/// sans aucun pointage, caisse du mois terminé non clôturée
/// quand il y a eu des mouvements.
Future<List<ElementNotification>> chargerNotifications(AppState state) async {
  final api = state.api;

  // Sources en parallèle, chacune échoue seule sans inventer.
  Future<List<ElementNotification>> source(
    Future<List<ElementNotification>> Function() charger,
  ) async {
    try {
      return await charger();
    } catch (_) {
      return const [];
    }
  }

  if (state.isMembre) {
    final sourcesFidele = <Future<List<ElementNotification>>>[
      source(() async {
        final nonLues = await api.getAnnoncesNonLues();
        if (nonLues <= 0) return const [];
        return [
          ElementNotification(
            icone: 'megaphone',
            titre: 'Annonces non lues',
            sousTitre:
                nonLues == 1
                ? '1 annonce non lue.'
                : '$nonLues annonces non lues.',
            poids: nonLues,
            ecran: () => const _AnnoncesFideleScreen(),
          ),
        ];
      }),
      // Notifications ciblées du serveur : rappel de mon heure de
      // chaîne de prière, message adressé à mon compte.
      source(() async {
        final notifications = await api.getMesNotifications();
        final maintenant = DateTime.now();
        return [
          for (final n in notifications)
            if ((n.envoyerLe == null || !n.envoyerLe!.isAfter(maintenant)) &&
                !(surMobileSansAchat && n.type == 'offrir_abonnement'))
              ElementNotification(
                icone:
                    n.type == 'chaine_priere'
                    ? 'flame'
                    : n.type == 'offrir_abonnement'
                    ? 'heart'
                    : (n.type == 'activite_publiee' ||
                              n.type == 'activite_modifiee')
                    ? 'calendar-days'
                    : 'bell',
                titre: n.titre,
                sousTitre: n.message,
                poids: n.lue ? 0 : 1,
                notificationId: n.lue ? null : n.id,
                ecran: () {
                  if (n.type == 'chaine_priere') {
                    return const ChainePriereScreen();
                  }
                  if (n.type == 'offrir_abonnement') {
                    return const OffrirAbonnementScreen();
                  }
                  final activiteId = n.referenceId;
                  if ((n.type == 'activite_publiee' ||
                          n.type == 'activite_modifiee') &&
                      activiteId != null &&
                      activiteId.isNotEmpty) {
                    return ActiviteNotificationScreen(activiteId: activiteId);
                  }
                  return const _AnnoncesFideleScreen();
                },
              ),
        ];
      }),
    ];
    final resultats = await Future.wait(sourcesFidele);
    return [for (final liste in resultats) ...liste];
  }

  final sources = <Future<List<ElementNotification>>>[];

  if (state.isAdmin) {
    {
      sources.add(
        source(() async {
          final notifications = await api.getMesNotifications();
          final maintenant = DateTime.now();
          return [
            for (final n in notifications)
              if (((n.type == 'offrir_abonnement' && !surMobileSansAchat) ||
                      n.type == 'quota_abonnement') &&
                  (n.envoyerLe == null || !n.envoyerLe!.isAfter(maintenant)))
                ElementNotification(
                  icone: n.type == 'quota_abonnement' ? 'credit-card' : 'heart',
                  titre:
                      surMobileSansAchat && n.type == 'quota_abonnement'
                      ? 'Quota atteint'
                      : n.titre,
                  sousTitre:
                      surMobileSansAchat && n.type == 'quota_abonnement'
                      ? 'Plafond atteint, ajouts verrouillés.'
                      : n.message,
                  poids: n.lue ? 0 : 1,
                  notificationId: n.lue ? null : n.id,
                  actionLibelle:
                      n.type == 'quota_abonnement' ? 'Abonnement' : null,
                  ecran:
                      () =>
                          n.type == 'quota_abonnement'
                      ? const AbonnementScreen()
                      : const OffrirAbonnementScreen(),
                ),
          ];
        }),
      );
    }
    sources.add(
      source(() async {
        final transferts = await api.getTransferts();
        return [
          for (final t in transferts.aTraiter)
            ElementNotification(
              icone: 'route',
              titre: 'Transfert de ${t.membreNom}',
              sousTitre:
                  '${t.ancienMatricule} · ${t.egliseDepartNom} vers '
                  '${t.egliseArriveeNom}, décision en attente.',
              ecran: () => const TransfertsScreen(),
            ),
        ];
      }),
    );
    {
      sources.add(
        source(() async {
          final rattachements = await api.getRattachements();
          return [
            for (final r in rattachements.recues)
              if (r.status == 'en_attente')
                ElementNotification(
                  icone: 'network',
                  titre: 'Demande de tutelle de ${r.egliseNom}',
                  sousTitre:
                      '${r.egliseCode}, ${r.origineLabel}. '
                      '${r.transfertResume}',
                  ecran: () => const RattachementsScreen(),
                  rattachementId: r.id,
                ),
          ];
        }),
      );
    }
    sources.add(
      source(() async {
        final demandes = await api.getDemandesLiaison();
        return [
          for (final d in demandes)
            if (d.status == 'en_attente')
              ElementNotification(
                icone: 'user-check',
                titre: 'Liaison de ${d.userNom}',
                sousTitre:
                    'Fiche ${d.membreNom} (${d.matricule}), '
                    'validation en attente.',
                ecran: () => const MonEgliseScreen(),
              ),
        ];
      }),
    );
    sources.add(
      source(() async {
        final rendezVous = await api.getRendezVousAdmin();
        return [
          for (final r in rendezVous)
            if (r.statut == 'en_attente')
              ElementNotification(
                icone: 'calendar-clock',
                titre: 'Rendez-vous de ${r.membreNom ?? 'un membre'}',
                sousTitre: '${r.dateSouhaitee} · ${r.motif}, en attente.',
                ecran: () => const RendezVousAdminScreen(),
              ),
        ];
      }),
    );
    sources.add(
      source(() async {
        final abonnement = await api.getMonAbonnement();
        final jours = abonnement.joursRestants;
        if (!abonnement.lectureSeule && (jours == null || jours > 30)) {
          return const [];
        }
        return [
          ElementNotification(
            icone: 'credit-card',
            titre: 'Abonnement',
            sousTitre:
                abonnement.lectureSeule
                ? 'Abonnement expiré, application en lecture seule.'
                : 'Plus que $jours ${jours == 1 ? 'jour' : 'jours'} '
                      'avant expiration.',
            ecran: () => const AbonnementScreen(),
          ),
        ];
      }),
    );
  }

  if (state.canManageMembers) {
    sources.add(
      source(() async {
        final prieres = await api.getDemandesPriere();
        return [
          for (final p in prieres)
            if (p.statut == 'nouvelle')
              ElementNotification(
                icone: 'flame',
                titre: 'Prière de ${p.demandeurNom ?? 'un membre'}',
                sousTitre:
                    p.confidentiel
                    ? 'Sujet confidentiel, nouvelle demande.'
                    : '${p.sujet}, nouvelle demande.',
                ecran: () => const PrieresScreen(),
              ),
        ];
      }),
    );
    sources.add(
      source(() async {
        final maintenant = DateTime.now();
        final aujourdHui = DateTime(
          maintenant.year,
          maintenant.month,
          maintenant.day,
        );
        final cultes = await api.getCultes();
        final passes =
            cultes.where((c) {
          final date = c.date;
          if (date == null) return false;
          final jour = DateTime(date.year, date.month, date.day);
          final ecart = aujourdHui.difference(jour).inDays;
          return ecart >= 1 && ecart <= 7;
              }).toList()
              ..sort((a, b) => b.date!.compareTo(a.date!));
        final elements = <ElementNotification>[];
        for (final culte in passes.take(3)) {
          try {
            final presences = await api.getPresences(culteId: culte.id);
            if (presences.isEmpty) {
              elements.add(
                ElementNotification(
                  icone: 'calendar-check',
                  titre: 'Présences à saisir',
                  sousTitre:
                      '${culte.titre}, ${formatDate(culte.date)}, '
                      'aucun pointage.',
                  ecran:
                      () => const CultesScreen(
                    segmentInitial: 1,
                    afficheRetour: true,
                  ),
                ),
              );
            }
          } catch (_) {}
        }
        return elements;
      }),
    );
  }

  if (state.canReadFinances) {
    sources.add(
      source(() async {
        final moisPrecedent = dernierMoisTermine();
        final mouvements = await api.getCaisseMouvements();
        final aDesMouvements = mouvements.any((m) {
          final date = m.createdAt?.toLocal();
          return date != null && periodeMois(date) == moisPrecedent;
        });
        if (!aDesMouvements) return const [];
        final clotures = await api.getCloturesCaisse();
        if (clotures.any((c) => c.periode == moisPrecedent)) {
          return const [];
        }
        return [
          ElementNotification(
            icone: 'wallet',
            titre: 'Caisse à clôturer',
            sousTitre:
                'Caisse de ${libellePeriodeMois(moisPrecedent)} '
                'non clôturée.',
            ecran: () => const FinancesScreen(afficheRetour: true),
          ),
        ];
      }),
    );
  }

  final resultats = await Future.wait(sources);
  return [for (final liste in resultats) ...liste];
}

/// Compteur réel partagé, somme des poids des éléments.
int compteurNotifications(List<ElementNotification> elements) =>
    elements.fold(0, (total, e) => total + e.poids);

/// Liste des notifications. Ouverte seulement depuis la cloche
/// en en-tête, avec sa pastille réelle. Contenu réel seulement,
/// état vide honnête.
class ListeNotificationsScreen extends StatefulWidget {
  const ListeNotificationsScreen({super.key});

  @override
  State<ListeNotificationsScreen> createState() =>
      _ListeNotificationsScreenState();
}

class _ListeNotificationsScreenState extends State<ListeNotificationsScreen> {
  late Future<List<ElementNotification>> _future;

  @override
  void initState() {
    super.initState();
    _future = chargerNotifications(context.read<AppState>());
  }

  void _rafraichir() {
    setState(() => _future = chargerNotifications(context.read<AppState>()));
  }

  final Set<String> _decisionsEnCours = {};

  /// Ouvre l'écran réel, marque la notification lue au passage.
  Future<void> _ouvrir(ElementNotification element) async {
    final id = element.notificationId;
    if (id != null) {
      try {
        await context.read<AppState>().api.marquerNotificationLue(id);
      } catch (_) {
        // Ouverture gardée, badge recalculé au retour.
      }
    }
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => element.ecran()));
    if (mounted) _rafraichir();
  }

  Future<void> _deciderTutelle(
    ElementNotification element,
    bool accepter,
  ) async {
    final id = element.rattachementId;
    if (id == null || _decisionsEnCours.contains(id)) return;
    setState(() => _decisionsEnCours.add(id));
    try {
      await context.read<AppState>().api.decideRattachement(
        id,
        accept: accepter,
      );
      if (!mounted) return;
      showSuccess(
        context,
        accepter
            ? (context.read<AppState>().church?.organisation.estEglise ?? true
            ? 'Tutelle acceptée. Le même compte église est gardé.'
                : 'Tutelle acceptée. Le même compte organisation est gardé.')
            : (context.read<AppState>().church?.organisation.estEglise ?? true
                ? 'Demande refusée. L’église reste autonome.'
                : 'Demande refusée. Le satellite reste autonome.'),
      );
      _rafraichir();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) {
        setState(() => _decisionsEnCours.remove(id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Notifications'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (context.watch<AppState>().isAdmin)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: ListeMaquette(
                bas: 0,
                enfants: [
                  LigneMaquette(
                    icone: 'bell',
                    titre: 'Messages admin',
                    sousTitre: 'Envois et file des notifications',
                    separateur: false,
                    onTap:
                        () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: FutureBuilder<List<ElementNotification>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                final elements = snapshot.data ?? const <ElementNotification>[];
                if (elements.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Aucune notification',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    _rafraichir();
                    await _future;
                  },
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 32),
                    children: [
                      for (final element in elements)
                        if (element.rattachementId != null ||
                            element.actionLibelle != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    InkWell(
                                      onTap: () => _ouvrir(element),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            element.titre,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            element.sousTitre,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 14,
                                              height: 1.35,
                                              color: PaletteEsc.texteSecondaire,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (element.actionLibelle != null)
                                      FilledButton(
                                        key: const Key(
                                          'notification_quota_abonnement',
                                        ),
                                        onPressed: () => _ouvrir(element),
                                        child: Text(element.actionLibelle!),
                                      )
                                    else
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                            onPressed:
                                                _decisionsEnCours.contains(
                                                  element.rattachementId,
                                                )
                                                ? null
                                                : () => _deciderTutelle(
                                                    element,
                                                    false,
                                                  ),
                                            child: const Text('Refuser'),
                                          ),
                                        ),
                                        if (context
                                                .read<AppState>()
                                                .church
                                                ?.peutAvoirAnnexes ??
                                            false) ...[
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: FilledButton(
                                              onPressed:
                                                  _decisionsEnCours.contains(
                                                          element
                                                              .rattachementId,
                                                  )
                                                  ? null
                                                  : () => _deciderTutelle(
                                                      element,
                                                      true,
                                                    ),
                                              child: const Text('Accepter'),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          GroupeMenuEsc(
                            entrees: [
                              EntreeMenuEsc(
                                icone: element.icone,
                                titre: element.titre,
                                sousTitre: element.sousTitre,
                                compteur:
                                    element.poids > 1 ? element.poids : null,
                                onTap: () => _ouvrir(element),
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
      ),
    );
  }
}

/// Annonces du fidèle, ouvertes depuis les notifications. Liste réelle,
/// lecture marque l'annonce lue côté serveur.
class _AnnoncesFideleScreen extends StatefulWidget {
  const _AnnoncesFideleScreen();

  @override
  State<_AnnoncesFideleScreen> createState() => _AnnoncesFideleScreenState();
}

class _AnnoncesFideleScreenState extends State<_AnnoncesFideleScreen> {
  late Future<List<Announcement>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMesAnnonces();
  }

  Future<void> _lire(Announcement annonce) async {
    try {
      await context.read<AppState>().api.marquerAnnonceLue(annonce.id);
    } catch (_) {
      // La lecture reste affichée même si le marquage échoue.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
        title: Text(annonce.title),
        content: Text(
          [
            if (annonce.createdAt != null) formatDate(annonce.createdAt),
            annonce.body,
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Annonces')),
      body: FutureBuilder<List<Announcement>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final annonces = snapshot.data ?? const <Announcement>[];
          if (annonces.isEmpty) {
            return const Center(
              child: Text(
                'Aucune notification',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              GroupeMenuEsc(
                entrees: [
                  for (final annonce in annonces)
                    EntreeMenuEsc(
                      icone: 'megaphone',
                      titre: annonce.title,
                      sousTitre: annonce.body,
                      onTap: () => _lire(annonce),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
