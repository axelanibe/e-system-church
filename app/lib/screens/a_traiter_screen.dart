import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/announcement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_esc.dart';
import 'abonnement_screen.dart';
import 'annexes_screen.dart';
import 'cultes_screen.dart';
import 'finances_screen.dart';
import 'mon_eglise_screen.dart';
import 'prieres_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'transferts_screen.dart';

/// Un élément réel à traiter. Le poids est sa part du compteur
/// partagé cloche, Menu et accueil. Chaque élément mène à son
/// écran réel. Aucun élément inventé.
class ElementATraiter {
  final String icone;
  final String titre;
  final String sousTitre;
  final int poids;
  final Widget Function() ecran;

  const ElementATraiter({
    required this.icone,
    required this.titre,
    required this.sousTitre,
    this.poids = 1,
    required this.ecran,
  });
}

/// Charge les éléments à traiter depuis les API réelles lisibles
/// pour le rôle. Chaque source échoue seule, sans inventer.
/// Fidèle : annonces non lues, compteur réel du serveur.
/// Admin mère et annexe : transferts à décider, rattachements
/// reçus en attente pour la mère, demandes de liaison en attente,
/// prières nouvelles, rendez-vous en attente, abonnement proche
/// de l'expiration ou expiré, présences d'un culte passé récent
/// sans aucun pointage, caisse du mois terminé non clôturée
/// quand il y a eu des mouvements.
Future<List<ElementATraiter>> chargerATraiter(AppState state) async {
  final api = state.api;

  // Sources en parallèle, chacune échoue seule sans inventer.
  Future<List<ElementATraiter>> source(
    Future<List<ElementATraiter>> Function() charger,
  ) async {
    try {
      return await charger();
    } catch (_) {
      return const [];
    }
  }

  if (state.isMembre) {
    return source(() async {
      final nonLues = await api.getAnnoncesNonLues();
      if (nonLues <= 0) return const [];
      return [
        ElementATraiter(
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
    });
  }

  final sources = <Future<List<ElementATraiter>>>[];

  if (state.isAdmin) {
    sources.add(
      source(() async {
        final transferts = await api.getTransferts();
        return [
          for (final t in transferts.aTraiter)
            ElementATraiter(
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
    if (state.church?.isMere ?? false) {
      sources.add(
        source(() async {
          final rattachements = await api.getRattachements();
          return [
            for (final r in rattachements.recues)
              if (r.status == 'en_attente')
                ElementATraiter(
                  icone: 'network',
                  titre: 'Rattachement de ${r.egliseNom}',
                  sousTitre: '${r.egliseCode}, demande en attente de décision.',
                  ecran: () => const AnnexesScreen(),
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
              ElementATraiter(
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
              ElementATraiter(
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
          ElementATraiter(
            icone: 'credit-card',
            titre: 'Mon abonnement',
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
              ElementATraiter(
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
        final elements = <ElementATraiter>[];
        for (final culte in passes.take(3)) {
          try {
            final presences = await api.getPresences(culteId: culte.id);
            if (presences.isEmpty) {
              elements.add(
                ElementATraiter(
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
          ElementATraiter(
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
int compteurATraiter(List<ElementATraiter> elements) =>
    elements.fold(0, (total, e) => total + e.poids);

/// Écran dédié À traiter, lot 5. Ouvert depuis la cloche avec
/// pastille et depuis le Menu avec compteur. Contenu réel
/// seulement, état vide honnête.
class ATraiterScreen extends StatefulWidget {
  const ATraiterScreen({super.key});

  @override
  State<ATraiterScreen> createState() => _ATraiterScreenState();
}

class _ATraiterScreenState extends State<ATraiterScreen> {
  late Future<List<ElementATraiter>> _future;

  @override
  void initState() {
    super.initState();
    _future = chargerATraiter(context.read<AppState>());
  }

  void _rafraichir() {
    setState(() => _future = chargerATraiter(context.read<AppState>()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBar(title: const Text('À traiter')),
      body: FutureBuilder<List<ElementATraiter>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final elements = snapshot.data ?? const <ElementATraiter>[];
          if (elements.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Rien à traiter',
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
                GroupeMenuEsc(
                  entrees: [
                    for (final element in elements)
                      EntreeMenuEsc(
                        icone: element.icone,
                        titre: element.titre,
                        sousTitre: element.sousTitre,
                        compteur: element.poids > 1 ? element.poids : null,
                        onTap:
                            () => Navigator.of(context)
                                .push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => element.ecran(),
                                  ),
                                )
                                .then((_) => _rafraichir()),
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

/// Annonces du fidèle, ouvertes depuis À traiter. Liste réelle,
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
      appBar: AppBar(title: const Text('Annonces')),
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
                'Rien à traiter',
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
