import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/abonnement.dart';
import '../models/activites.dart';
import '../models/announcement.dart';
import '../models/cultes.dart';
import '../models/pastoral.dart';
import '../models/rapport.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'annexes_screen.dart';
import 'cultes_direct_screen.dart';
import 'cultes_screen.dart';
import 'diffuser_annonce_dialog.dart';
import 'member_form_screen.dart';
import 'a_traiter_screen.dart';
import 'rapports_mere_screen.dart';

/// Période du sélecteur du tableau de bord (pastilles, modèle Facebook).
enum PeriodeTableauBord { aujourdHui, septJours, trenteJours }

/// Libellé d'une période, tel qu'affiché dans les pastilles.
String libellePeriodeTableauBord(PeriodeTableauBord periode) {
  switch (periode) {
    case PeriodeTableauBord.aujourdHui:
      return 'Aujourd’hui';
    case PeriodeTableauBord.septJours:
      return '7 jours';
    case PeriodeTableauBord.trenteJours:
      return '30 jours';
  }
}

/// Nombre de jours d'une période.
int joursPeriodeTableauBord(PeriodeTableauBord periode) {
  switch (periode) {
    case PeriodeTableauBord.aujourdHui:
      return 1;
    case PeriodeTableauBord.septJours:
      return 7;
    case PeriodeTableauBord.trenteJours:
      return 30;
  }
}

/// Fenêtre d'une période : [debut, fin] courante et [debutPrec, finPrec]
/// précédente équivalente, en dates seules. Pour « Aujourd’hui », la
/// période précédente est hier.
({DateTime debut, DateTime fin, DateTime debutPrec, DateTime finPrec})
fenetresPeriodeTableauBord(PeriodeTableauBord periode, DateTime reference) {
  final jour = DateTime(reference.year, reference.month, reference.day);
  final duree = joursPeriodeTableauBord(periode);
  // Arithmétique de calendrier (année, mois, jour), pas de Durée :
  // une soustraction de Durée traverse le changement d'heure et
  // décale l'heure (minuit devient 01:00 après le 1er novembre).
  final debut = DateTime(jour.year, jour.month, jour.day - (duree - 1));
  final finPrec = DateTime(debut.year, debut.month, debut.day - 1);
  final debutPrec = DateTime(
    finPrec.year,
    finPrec.month,
    finPrec.day - (duree - 1),
  );
  return (debut: debut, fin: jour, debutPrec: debutPrec, finPrec: finPrec);
}

/// Texte de variation (« +3 », « -2 », « +0 »), null quand il n'y a
/// rien à comparer (0 des deux côtés : pas de bruit sur une carte vide).
String? texteVariation(int actuel, int precedent) {
  if (actuel == 0 && precedent == 0) return null;
  final diff = actuel - precedent;
  return diff >= 0 ? '+$diff' : '$diff';
}

/// Signaux d'attention du tableau de bord, uniquement à partir de
/// données déjà chargées (abonnement, compteurs, clôtures). Vide = pas
/// de carte d'attention. Rien d'inventé : sans donnée, pas de signal.
List<String> signauxAttention({
  required Abonnement? abonnement,
  required int demandesATraiter,
  required bool caisseMoisPrecedentNonCloturee,
  required String moisPrecedent,
}) {
  final signaux = <String>[];
  final abo = abonnement;
  if (abo != null) {
    if (abo.lectureSeule) {
      signaux.add('Abonnement expiré : l’application est en lecture seule.');
    } else {
      final jours = abo.joursRestants;
      if (jours != null && jours <= 30) {
        signaux.add(
          'Abonnement : $jours ${jours == 1 ? 'jour restant' : 'jours restants'}.',
        );
      }
    }
  }
  if (demandesATraiter > 0) {
    signaux.add(
      '$demandesATraiter ${demandesATraiter == 1 ? 'élément à traiter' : 'éléments à traiter'}.',
    );
  }
  if (caisseMoisPrecedentNonCloturee) {
    signaux.add('Caisse de $moisPrecedent non clôturée.');
  }
  return signaux;
}

/// « AAAA-MM-JJ » pour une date seule.
String _aaaammjj(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class _DashboardData {
  final int membresTotal;
  final int presencesJour;
  final int presencesPrecedentes;
  final int visiteursJour;
  final int visiteursPrecedents;

  /// Vrai quand la liste des visiteurs a été tronquée à la limite
  /// demandée : la variation des visiteurs n'est alors pas fiable,
  /// elle n'est pas affichée.
  final bool visiteursTronques;
  final int nouveauxMembres;
  final int nouveauxMembresPrecedents;

  /// Vrai quand le mois précédent a eu des mouvements de caisse et
  /// aucune clôture : signal d'attention, jamais deviné sans données.
  final bool caisseMoisPrecedentNonCloturee;
  final int cotisationsMois;
  final int entreesJour;
  final int sortiesJour;
  final int caisse;
  final int prieresEnAttente;

  /// Demandes de prière nouvelles, non encore prises en charge :
  /// c'est la ligne « à traiter » des prières, le modèle n'ayant
  /// pas de champ d'urgence.
  final int prieresNouvelles;
  final int liaisonsEnAttente;
  final int rapportsRecus;
  final int transfertsRattachements;

  /// Alertes du radar des absences (seuil 3, calcul serveur) : la
  /// liste sert la ligne « À traiter », sa longueur le compteur
  /// « À suivre ».
  final List<AlerteRadar> alertesRadar;
  final int absencesASuivre;
  final int anniversairesJour;

  /// Vrai quand le NCC est absent de l'identité, null quand
  /// l'identité n'a pas pu être lue : pas de ligne inventée.
  final bool? nccManquant;
  final String? mereNom;
  final String? mereCode;
  final RapportConsolide? rapport;
  final List<Announcement> annonces;
  final List<Culte> cultes;

  /// Activités de l'église (section « Activités à venir ») : la
  /// section ne garde que les publiées à venir.
  final List<Activite> activites;

  /// Compteur À traiter partagé cloche, Menu et accueil, lot 5.
  final int aTraiterTotal;
  final String? aTraiterPremier;

  const _DashboardData({
    required this.membresTotal,
    required this.presencesJour,
    required this.presencesPrecedentes,
    required this.visiteursJour,
    required this.visiteursPrecedents,
    required this.visiteursTronques,
    required this.nouveauxMembres,
    required this.nouveauxMembresPrecedents,
    required this.caisseMoisPrecedentNonCloturee,
    required this.cotisationsMois,
    required this.entreesJour,
    required this.sortiesJour,
    required this.caisse,
    required this.prieresEnAttente,
    required this.prieresNouvelles,
    required this.liaisonsEnAttente,
    required this.rapportsRecus,
    required this.transfertsRattachements,
    required this.alertesRadar,
    required this.absencesASuivre,
    required this.anniversairesJour,
    required this.nccManquant,
    required this.mereNom,
    required this.mereCode,
    required this.rapport,
    required this.annonces,
    required this.cultes,
    required this.activites,
    required this.aTraiterTotal,
    required this.aTraiterPremier,
  });
}

/// Accueil vitrine mère et annexe, lot 2. Même grille pour les
/// deux, nom entier et recherche pilule dans l'en-tête de la
/// coquille, culte du jour en bloc gris, chiffres réels en quatre
/// cellules égales, actions rapides, bouton bleu bas Scanner les
/// présences. Aucun bloc À traiter, une ligne discrète au maximum
/// avec compteur réel. Annexe, Mon église mère sur une ligne en
/// lecture seule, Rapports au lieu de Mes annexes, aucune section
/// réseau, aucune bascule. Aucune donnée inventée, états vides
/// honnêtes. Un seul bouton bleu, aucun flottant.
class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onAller;

  /// Aller à Membres sur le segment demandé (0 Tous). Sans lui,
  /// les cartes Membres, Visiteurs et Nouveaux ouvrent l’onglet
  /// Membres sans préciser le segment. Présences va à Cultes.
  final ValueChanged<int>? onAllerMembres;

  /// Aller à Cultes sur le segment demandé, 1 Présences. Sans
  /// lui, Scanner les présences ouvre Cultes segment Présences.
  final ValueChanged<int>? onAllerCultes;

  const DashboardScreen({
    super.key,
    required this.onAller,
    this.onAllerMembres,
    this.onAllerCultes,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _future;
  final _periode = PeriodeTableauBord.aujourdHui;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DashboardData> _load() async {
    final state = context.read<AppState>();
    final api = state.api;
    // Compteur À traiter en parallèle du reste du tableau.
    final aTraiterFuture = chargerATraiter(state);
    final membres = await api.getMembers();
    // Cotisations du mois en cours : le même suivi que l'écran
    // Finances complètes (`GET /cotisations/suivi`, mois en cours),
    // total payé, pas le total de tous les temps.
    int cotisationsMois = 0;
    if (state.canReadFinances) {
      try {
        final suivi = await api.getCotisationsSuivi();
        cotisationsMois = suivi.totaux.totalPayeFcfa;
      } catch (_) {
        cotisationsMois = 0;
      }
    }
    RapportConsolide? rapport;
    if (state.isAdmin) {
      try {
        rapport = await api.getRapport();
      } catch (_) {
        rapport = null; // Une annexe admin n'a pas de réseau : on ignore.
      }
    }
    final maintenant = DateTime.now();
    final fenetres = fenetresPeriodeTableauBord(_periode, maintenant);
    final debut = _aaaammjj(fenetres.debut);
    final fin = _aaaammjj(fenetres.fin);
    final debutPrec = _aaaammjj(fenetres.debutPrec);
    final finPrec = _aaaammjj(fenetres.finPrec);
    // Présences de la période et de la période précédente équivalente
    // (GET /presences/stats, lecture seule, fenêtres arbitraires).
    int presencesJour = 0;
    int presencesPrecedentes = 0;
    try {
      final stats = await api.getPresenceStats(from: debut, to: fin);
      presencesJour = stats.presents;
      final statsPrec = await api.getPresenceStats(
        from: debutPrec,
        to: finPrec,
      );
      presencesPrecedentes = statsPrec.presents;
    } catch (_) {
      presencesJour = 0; // Sans statistiques lisibles, la carte reste à 0.
      presencesPrecedentes = 0;
    }
    // Nouveaux membres : créés dans la période (GET /membres,
    // created_from / created_to, lecture seule, seul le total sert),
    // et dans la période précédente pour la variation.
    int nouveauxMembres = 0;
    int nouveauxMembresPrecedents = 0;
    try {
      nouveauxMembres =
          (await api.getMembers(
            limit: 1,
            createdFrom: debut,
            createdTo: fin,
          )).total;
      nouveauxMembresPrecedents =
          (await api.getMembers(
            limit: 1,
            createdFrom: debutPrec,
            createdTo: finPrec,
          )).total;
    } catch (_) {
      nouveauxMembres = 0;
      nouveauxMembresPrecedents = 0;
    }
    // Tableau du jour (maquette, écrans 19 et 36) : visiteurs,
    // demandes, membres à suivre, rapports reçus. Chaque compteur
    // vient d'une vraie lecture serveur ; un échec ne bloque pas le
    // tableau, le compteur reste à 0.
    int visiteursJour = 0;
    int visiteursPrecedents = 0;
    bool visiteursTronques = false;
    int entreesJour = 0;
    int sortiesJour = 0;
    int caisse = 0;
    bool caisseMoisPrecedentNonCloturee = false;
    int prieresEnAttente = 0;
    int prieresNouvelles = 0;
    int liaisonsEnAttente = 0;
    int rapportsRecus = 0;
    int transfertsRattachements = 0;
    List<AlerteRadar> alertesRadar = const [];
    int absencesASuivre = 0;
    int anniversairesJour = 0;
    bool? nccManquant;
    if (state.canReadFinances) {
      try {
        final mouvements = await api.getCaisseMouvements();
        final aujourdHui = DateTime(
          maintenant.year,
          maintenant.month,
          maintenant.day,
        );
        // Dernier mois terminé, pour le signal « caisse non clôturée » :
        // il ne se déclenche que s'il y a eu des mouvements ce mois-là.
        final moisPrecedent = dernierMoisTermine(maintenant);
        var mouvementsMoisPrecedent = 0;
        for (final m in mouvements) {
          final date = m.createdAt?.toLocal();
          if (date == null) continue;
          if (date.year == aujourdHui.year &&
              date.month == aujourdHui.month &&
              date.day == aujourdHui.day) {
            if (m.type == 'entree') {
              entreesJour += m.montantFcfa;
            } else {
              sortiesJour += m.montantFcfa;
            }
          }
          if (periodeMois(date) == moisPrecedent) {
            mouvementsMoisPrecedent++;
          }
        }
        caisse = (await api.getCaisseSolde()).solde;
        if (mouvementsMoisPrecedent > 0) {
          try {
            final clotures = await api.getCloturesCaisse();
            caisseMoisPrecedentNonCloturee =
                !clotures.any((c) => c.periode == moisPrecedent);
          } catch (_) {
            // Sans clôtures lisibles, pas de signal inventé.
            caisseMoisPrecedentNonCloturee = false;
          }
        }
      } catch (_) {
        entreesJour = 0;
        sortiesJour = 0;
        caisse = 0;
      }
    }
    if (state.isAdmin) {
      try {
        // Demandes d'adhésion : il n'existe pas de notion
        // d'adhésion côté serveur ; les demandes de rattachement
        // en attente sont la notion réelle la plus proche.
        final demandes = await api.getDemandesLiaison();
        liaisonsEnAttente =
            demandes.where((d) => d.status == 'en_attente').length;
      } catch (_) {
        liaisonsEnAttente = 0;
      }
    }
    if (state.canManageMembers) {
      try {
        // Les 100 visiteurs les plus récents (date_venue décroissante
        // côté serveur) : la variation n'est fiable que si la liste
        // n'est pas tronquée, sinon elle n'est pas affichée.
        final visiteurs = await api.getVisiteurs(limit: 100);
        visiteursTronques = visiteurs.length >= 100;
        bool dansFenetre(String date, DateTime debutF, DateTime finF) =>
            date.compareTo(_aaaammjj(debutF)) >= 0 &&
            date.compareTo(_aaaammjj(finF)) <= 0;
        visiteursJour =
            visiteurs
                .where(
                  (v) => dansFenetre(v.dateVenue, fenetres.debut, fenetres.fin),
                )
                .length;
        visiteursPrecedents =
            visiteurs
                .where(
                  (v) => dansFenetre(
                    v.dateVenue,
                    fenetres.debutPrec,
                    fenetres.finPrec,
                  ),
                )
                .length;
      } catch (_) {
        visiteursJour = 0;
        visiteursPrecedents = 0;
        visiteursTronques = false;
      }
      try {
        final demandes = await api.getDemandesPriere();
        prieresEnAttente =
            demandes
                .where((d) => d.statut == 'nouvelle' || d.statut == 'en_cours')
                .length;
        prieresNouvelles = demandes.where((d) => d.statut == 'nouvelle').length;
      } catch (_) {
        prieresEnAttente = 0;
        prieresNouvelles = 0;
      }
      try {
        final radar = await api.getRadarAbsences();
        alertesRadar = radar;
        absencesASuivre = radar.length;
      } catch (_) {
        alertesRadar = const [];
        absencesASuivre = 0;
      }
      try {
        final anniversaires = await api.getAnniversaires();
        anniversairesJour =
            anniversaires.where((a) => a.joursRestants == 0).length;
      } catch (_) {
        anniversairesJour = 0;
      }
    }
    if (state.isAdmin && (state.church?.isMere ?? false)) {
      try {
        final recus = await api.getRapportsRecus();
        rapportsRecus = recus.length;
      } catch (_) {
        rapportsRecus = 0;
      }
      try {
        final transferts = await api.getTransferts();
        final rattachements = await api.getRattachements();
        transfertsRattachements =
            transferts.aTraiter.length +
            rattachements.recues.where((r) => r.status == 'en_attente').length;
      } catch (_) {
        transfertsRattachements = 0;
      }
    }
    // NCC manquant (alerte joignable par Identité) :
    // lecture seule de l'identité, admin seulement. Sans identité
    // lisible, pas de ligne : rien d'inventé.
    if (state.isAdmin) {
      try {
        final identite = await api.getIdentite();
        nccManquant = identite.ncc == null || identite.ncc!.isEmpty;
      } catch (_) {
        nccManquant = null;
      }
    }
    // Église mère d'une annexe (maquette, écran 36) : nom et code.
    // Le code vient des églises de l'état quand l'admin est aussi
    // membre de sa mère ; sinon, GET /moi/mere ne donne que le nom
    // (pas de route par identifiant pour retrouver le code), la
    // ligne s'affiche alors sans code, jamais inventé.
    String? mereNom;
    String? mereCode;
    if (state.isAdmin && !(state.church?.isMere ?? false)) {
      final parentId = state.church?.parentChurchId;
      if (parentId != null) {
        for (final m in state.eglises) {
          if (m.church.id == parentId) {
            mereNom = m.church.name;
            mereCode = m.church.code;
            break;
          }
        }
      }
      if (mereNom == null) {
        try {
          mereNom = (await api.getMaMere()).nom;
        } catch (_) {
          mereNom = null;
        }
      }
    }
    final annonces = await api.getAnnonces();
    List<Culte> cultes = [];
    try {
      cultes = await api.getCultes();
    } catch (_) {
      cultes = []; // Sans culte lisible, la carte « Aujourd'hui » reste vide.
    }
    // Activités à venir (maquette) : la section d'accueil ne garde que
    // les publiées à venir ; sans activités lisibles, elle est masquée.
    List<Activite> activites = [];
    try {
      activites = await api.getActivites();
    } catch (_) {
      activites = [];
    }
    var aTraiterTotal = 0;
    String? aTraiterPremier;
    try {
      final elements = await aTraiterFuture;
      aTraiterTotal = compteurATraiter(elements);
      aTraiterPremier = elements.isEmpty ? null : elements.first.sousTitre;
    } catch (_) {
      // Sans éléments lisibles, pas de ligne À traiter.
    }
    return _DashboardData(
      membresTotal: membres.total,
      presencesJour: presencesJour,
      presencesPrecedentes: presencesPrecedentes,
      visiteursJour: visiteursJour,
      visiteursPrecedents: visiteursPrecedents,
      visiteursTronques: visiteursTronques,
      nouveauxMembres: nouveauxMembres,
      nouveauxMembresPrecedents: nouveauxMembresPrecedents,
      caisseMoisPrecedentNonCloturee: caisseMoisPrecedentNonCloturee,
      cotisationsMois: cotisationsMois,
      entreesJour: entreesJour,
      sortiesJour: sortiesJour,
      caisse: caisse,
      prieresEnAttente: prieresEnAttente,
      prieresNouvelles: prieresNouvelles,
      liaisonsEnAttente: liaisonsEnAttente,
      rapportsRecus: rapportsRecus,
      transfertsRattachements: transfertsRattachements,
      alertesRadar: alertesRadar,
      absencesASuivre: absencesASuivre,
      anniversairesJour: anniversairesJour,
      nccManquant: nccManquant,
      mereNom: mereNom,
      mereCode: mereCode,
      rapport: rapport,
      annonces: annonces,
      cultes: cultes,
      activites: activites,
      aTraiterTotal: aTraiterTotal,
      aTraiterPremier: aTraiterPremier,
    );
  }

  /// Culte du jour (maquette, vue 1) : le culte dont la date est
  /// aujourd’hui, le plus tôt d’abord. Un culte d’un autre jour ne
  /// s’affiche pas ici, même s’il est le prochain.
  Culte? _culteDuJour(List<Culte> cultes) {
    final maintenant = DateTime.now();
    final aujourdHui = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
    );
    final duJour =
        cultes.where((c) {
          final d = c.date;
          return d != null && DateTime(d.year, d.month, d.day) == aujourdHui;
        }).toList();
    duJour.sort((a, b) => a.date!.compareTo(b.date!));
    return duJour.isEmpty ? null : duJour.first;
  }

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }

  /// Aller à Membres sur l’onglet demandé quand la coque le permet,
  /// sinon à l’onglet Membres sans préciser l’onglet.
  void _allerMembres(int onglet) {
    final allerMembres = widget.onAllerMembres;
    if (allerMembres != null) {
      allerMembres(onglet);
    } else {
      widget.onAller(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;
    final estMere = church?.isMere ?? false;

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              setState(() => _future = _load());
              await _future;
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: FutureBuilder<_DashboardData>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: AppLoading(),
                        );
                      }
                      if (snapshot.hasError) {
                        return AppError(
                          message: snapshot.error.toString(),
                          onRetry: () => setState(() => _future = _load()),
                        );
                      }
                      final data = snapshot.data!;
                      final culteDuJour = _culteDuJour(data.cultes);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!estMere && state.isAdmin) ...[
                            LignePlateEsc(
                              icone: 'church',
                              titre: 'Mon église mère',
                              sousTitre:
                                  data.mereNom == null
                                      ? 'Non renseignée'
                                      : data.mereCode == null
                                      ? data.mereNom
                                      : '${data.mereNom} · ${data.mereCode}',
                            ),
                            const SizedBox(height: 8),
                          ],
                          const TitreSectionEsc(titre: 'Culte du jour'),
                          BlocGrisEsc(
                            onTap: () {
                              if (culteDuJour != null) {
                                _ouvrir(context, const CultesDirectScreen());
                              } else if (state.canManageMembers) {
                                ouvrirNouveauCulte(context);
                              }
                            },
                            enfant:
                                culteDuJour == null
                                    ? const Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Aucun culte programmé aujourd’hui',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: PaletteEsc.texte,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          'Le culte du jour s’affichera ici dès qu’il sera créé, avec l’heure et le lieu.',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 14,
                                            color: PaletteEsc.texteSecondaire,
                                          ),
                                        ),
                                      ],
                                    )
                                    : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        NomUneLigne(
                                          texte: culteDuJour.titre,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold,
                                            color: PaletteEsc.texte,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${formatDateTimeSansDecalage(culteDuJour.date)}'
                                          '${culteDuJour.lieu == null || culteDuJour.lieu!.isEmpty ? '' : ' · ${culteDuJour.lieu}'}'
                                          '${culteDuJour.orateur == null || culteDuJour.orateur!.isEmpty ? '' : ' · ${culteDuJour.orateur}'}',
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 14,
                                            color: PaletteEsc.texteSecondaire,
                                          ),
                                        ),
                                      ],
                                    ),
                          ),
                          const TitreSectionEsc(
                            titre: 'Chiffres de mon église',
                          ),
                          ChiffresEsc(
                            chiffres: [
                              (
                                valeur: '${data.membresTotal}',
                                libelle: 'Membres',
                                onTap: () => _allerMembres(0),
                              ),
                              (
                                valeur: '${data.presencesJour}',
                                libelle: 'Présences',
                                onTap: () => widget.onAller(2),
                              ),
                              (
                                valeur: '${data.visiteursJour}',
                                libelle: 'Visiteurs',
                                onTap: () => _allerMembres(0),
                              ),
                              (
                                valeur: '${data.nouveauxMembres}',
                                libelle: 'Nouveaux',
                                onTap: () => _allerMembres(0),
                              ),
                            ],
                          ),
                          if (data.aTraiterTotal > 0) ...[
                            const SizedBox(height: 12),
                            LignePlateEsc(
                              icone: 'circle-alert',
                              titre: 'À traiter',
                              sousTitre: data.aTraiterPremier,
                              fin: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 24,
                                  minHeight: 24,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: const BoxDecoration(
                                  color: PaletteEsc.bleu,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '${data.aTraiterTotal}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: PaletteEsc.blanc,
                                  ),
                                ),
                              ),
                              onTap:
                                  () =>
                                      _ouvrir(context, const ATraiterScreen()),
                            ),
                          ],
                          const TitreSectionEsc(titre: 'Actions rapides'),
                          ActionsRapidesEsc(
                            actions: [
                              if (state.canManageMembers)
                                (
                                  icone: 'calendar-plus',
                                  libelle: 'Nouveau culte',
                                  onTap: () => ouvrirNouveauCulte(context),
                                ),
                              if (state.isAdmin)
                                (
                                  icone: 'megaphone',
                                  libelle: 'Annonce',
                                  onTap: () => diffuserAnnonce(context),
                                ),
                              if (state.canManageMembers)
                                (
                                  icone: 'user-check',
                                  libelle: 'Nouveau membre',
                                  onTap:
                                      () => _ouvrir(
                                        context,
                                        const MemberFormScreen(),
                                      ),
                                ),
                              if (estMere && state.isAdmin)
                                (
                                  icone: 'network',
                                  libelle: 'Mes annexes',
                                  onTap:
                                      () => _ouvrir(
                                        context,
                                        const AnnexesScreen(),
                                      ),
                                ),
                              if (!estMere && state.isAdmin)
                                (
                                  icone: 'file-text',
                                  libelle: 'Rapports',
                                  onTap:
                                      () => _ouvrir(
                                        context,
                                        const RapportsMereScreen(),
                                      ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        BoutonPrincipalBas(
          label: 'Scanner les présences',
          onPressed: () {
            final allerCultes = widget.onAllerCultes;
            if (allerCultes != null) {
              allerCultes(1);
            } else {
              _ouvrir(
                context,
                const CultesScreen(segmentInitial: 1, afficheRetour: true),
              );
            }
          },
        ),
      ],
    );
  }
}
