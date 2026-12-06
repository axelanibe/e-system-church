import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'package:provider/provider.dart';

import '../models/abonnement.dart';
import '../models/activites.dart';
import '../models/announcement.dart';
import '../models/cultes.dart';
import '../models/pastoral.dart';
import '../models/rapport.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/carte_programme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/logo_app.dart';
import '../widgets/soft_button.dart';
import '../widgets/soft_card.dart';
import 'activites_screen.dart';
import 'diffuser_annonce_dialog.dart';
import 'contribution_form_screen.dart';
import 'cultes_direct_screen.dart';
import 'cultes_screen.dart';
import 'identite_institutionnelle_screen.dart';
import 'pastoral_screen.dart';
import 'presences_screen.dart';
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
    fenetresPeriodeTableauBord(
        PeriodeTableauBord periode, DateTime reference) {
  final jour =
      DateTime(reference.year, reference.month, reference.day);
  final duree = joursPeriodeTableauBord(periode);
  // Arithmétique de calendrier (année, mois, jour), pas de Durée :
  // une soustraction de Durée traverse le changement d'heure et
  // décale l'heure (minuit devient 01:00 après le 1er novembre).
  final debut =
      DateTime(jour.year, jour.month, jour.day - (duree - 1));
  final finPrec = DateTime(debut.year, debut.month, debut.day - 1);
  final debutPrec =
      DateTime(finPrec.year, finPrec.month, finPrec.day - (duree - 1));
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
            'Abonnement : $jours ${jours == 1 ? 'jour restant' : 'jours restants'}.');
      }
    }
  }
  if (demandesATraiter > 0) {
    signaux.add(
        '$demandesATraiter ${demandesATraiter == 1 ? 'élément à traiter' : 'éléments à traiter'}.');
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
  });
}

/// Tableau de bord (maquette Membres Finances, écrans 19 et 36, le même
/// écran pour la mère et pour l'annexe) : carte « Culte du jour »,
/// « Chiffres de mon église », « Résumé financier » avec le lien vers
/// Finances, « Mon église mère » (annexe), actions rapides
/// (Nouveau culte, Annonce). Rien d'inventé : que des
/// données réelles, et des états vides quand il n'y a rien. L'espace
/// fidèle ne s'ouvre pas depuis l'admin (périmètres étanches) : pas
/// d'aperçu fidèle ici. La Plateforme (super admin) ne s'ouvre pas
/// depuis une église (maquette, écran 33 : « Rien ici ne s'ouvre
/// depuis une église ») : aucune carte « Toute la plateforme » ici.
class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onAller;

  /// Aller à Membres sur l’onglet demandé (0 Liste, 5 Check-in
  /// Enfants). Sans lui, les cartes Membres, Présences et Visiteurs
  /// ouvrent l’onglet Membres sans préciser l’onglet.
  final ValueChanged<int>? onAllerMembres;

  const DashboardScreen(
      {super.key, required this.onAller, this.onAllerMembres});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _future;
  var _periode = PeriodeTableauBord.aujourdHui;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DashboardData> _load() async {
    final state = context.read<AppState>();
    final api = state.api;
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
      final statsPrec =
          await api.getPresenceStats(from: debutPrec, to: finPrec);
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
      nouveauxMembres = (await api.getMembers(
              limit: 1, createdFrom: debut, createdTo: fin))
          .total;
      nouveauxMembresPrecedents = (await api.getMembers(
              limit: 1, createdFrom: debutPrec, createdTo: finPrec))
          .total;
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
        final aujourdHui =
            DateTime(maintenant.year, maintenant.month, maintenant.day);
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
        visiteursJour = visiteurs
            .where(
                (v) => dansFenetre(v.dateVenue, fenetres.debut, fenetres.fin))
            .length;
        visiteursPrecedents = visiteurs
            .where((v) => dansFenetre(
                v.dateVenue, fenetres.debutPrec, fenetres.finPrec))
            .length;
      } catch (_) {
        visiteursJour = 0;
        visiteursPrecedents = 0;
        visiteursTronques = false;
      }
      try {
        final demandes = await api.getDemandesPriere();
        prieresEnAttente = demandes
            .where((d) => d.statut == 'nouvelle' || d.statut == 'en_cours')
            .length;
        prieresNouvelles =
            demandes.where((d) => d.statut == 'nouvelle').length;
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
        transfertsRattachements = transferts.aTraiter.length +
            rattachements.recues
                .where((r) => r.status == 'en_attente')
                .length;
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
    );
  }

  /// Libellé d'une carte de chiffres selon la période : « Présences
  /// du jour » pour aujourd'hui, « Présences · 7 jours » sinon.
  String _libelleCartePeriode(String base) {
    if (_periode == PeriodeTableauBord.aujourdHui) return '$base du jour';
    return '$base · ${joursPeriodeTableauBord(_periode)} jours';
  }

  /// Activités à venir (maquette) : publiées, date non passée, triées
  /// par date. Les brouillons et les passées ne sortent pas sur
  /// l'accueil (ils restent visibles dans la vue Activités à venir).
  List<Activite> _activitesAVenir(List<Activite> activites) {
    final maintenant = DateTime.now();
    final aVenir = activites.where((a) {
      final d = a.date;
      return a.publiee && d != null && !d.isBefore(maintenant);
    }).toList();
    aVenir.sort((a, b) => a.date!.compareTo(b.date!));
    return aVenir;
  }

  /// Culte du jour (maquette, vue 1) : le culte dont la date est
  /// aujourd’hui, le plus tôt d’abord. Un culte d’un autre jour ne
  /// s’affiche pas ici, même s’il est le prochain.
  Culte? _culteDuJour(List<Culte> cultes) {
    final maintenant = DateTime.now();
    final aujourdHui =
        DateTime(maintenant.year, maintenant.month, maintenant.day);
    final duJour = cultes.where((c) {
      final d = c.date;
      return d != null &&
          DateTime(d.year, d.month, d.day) == aujourdHui;
    }).toList();
    duJour.sort((a, b) => a.date!.compareTo(b.date!));
    return duJour.isEmpty ? null : duJour.first;
  }

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ecran),
    );
  }

  /// Aller à Membres sur l’onglet demandé quand la coque le permet,
  /// sinon à l’onglet Membres sans préciser l’onglet.
  void _allerMembres(int onglet) {
    final allerMembres = widget.onAllerMembres;
    if (allerMembres != null) {
      allerMembres(onglet);
    } else {
      widget.onAller(2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;

    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _future = _load());
        await _future;
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Marge basse 160 px (point 6) : la dernière ligne passe
        // au-dessus de l'assistant flottant de l'accueil. 96 px ne
        // suffisaient pas : la barre du bas fait 80 px, le bouton
        // étendu 48 px, le contenu débordait encore de 40 px sous
        // le bouton et chevauchait « Aucun nouveau membre ».
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.md, AppSpacing.md, 160),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Titre dans le contenu (point 1) : l'en-tête
                // sobre n'a plus de titre d'écran.
                const Text(
                  'Accueil administrateur',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: PaletteAdmin.violet,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                // En-tête de l'espace connecté : nom et logo de
                // l'église (règle d'Axel, 14 novembre 2026), pas le
                // logo e-System Church en grand. Pour une annexe,
                // l'en-tête montre aussi le rôle, le badge « Annexe »
                // et l'église mère (maquette, écran 36).
                if (state.isAdmin && !(church?.isMere ?? false))
                  Container(
                    decoration: BoxDecoration(
                      // Maquette ESC : bandeau annexe or clair, bordure or.
                      color: PaletteAdmin.orClair,
                      border: Border.all(
                        color: PaletteAdmin.or,
                      ),
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                    ),
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: InkWell(
                      onTap: () => _ouvrir(context,
                          const IdentiteInstitutionnelleScreen()),
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      child: EnteteEspace(
                        eglise: church,
                        couleurAvatarRepli: PaletteAdmin.violet,
                      ),
                    ),
                  )
                else
                  InkWell(
                    onTap: () => _ouvrir(
                        context, const IdentiteInstitutionnelleScreen()),
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                    child: EnteteEspace(
                      eglise: church,
                      couleurAvatarRepli: PaletteAdmin.violet,
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                // Sélecteur de période (pastilles, modèle Facebook) :
                // il pilote les chiffres et leurs variations.
                _PastillesPeriode(
                  periode: _periode,
                  onChoisir: (periode) {
                    if (periode == _periode) return;
                    setState(() {
                      _periode = periode;
                      _future = _load();
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                FutureBuilder<_DashboardData>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                        child: AppLoading(),
                      );
                    }
                    if (snapshot.hasError) {
                      return AppError(
                        message: snapshot.error.toString(),
                        onRetry: () =>
                            setState(() => _future = _load()),
                      );
                    }
                    final data = snapshot.data!;
                    final culteDuJour = _culteDuJour(data.cultes);
                    // Signaux d'attention, uniquement à partir de données
                    // déjà chargées : la carte ne s'affiche que s'il y
                    // en a au moins un.
                    final signaux = signauxAttention(
                      abonnement: state.abonnement,
                      demandesATraiter: data.prieresEnAttente +
                          data.liaisonsEnAttente +
                          data.rapportsRecus +
                          data.transfertsRattachements,
                      caisseMoisPrecedentNonCloturee:
                          data.caisseMoisPrecedentNonCloturee,
                      moisPrecedent:
                          libellePeriodeMois(dernierMoisTermine()),
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (signaux.isNotEmpty) ...[
                          _CarteAttention(signaux: signaux),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        // Culte du jour (maquette Charismatic OS) :
                        // dégradé violet dans les deux cas, y compris
                        // quand aucun culte n'est programmé : la
                        // maquette montre le héros en dégradé même
                        // sans culte. Aucun chiffre inventé. Tout le
                        // héros est cliquable : culte en direct s’il
                        // y en a un, création de culte sinon. Le
                        // bouton interne « Programmer un culte »
                        // garde son action propre.
                        InkWell(
                          onTap: () {
                            if (culteDuJour != null) {
                              _ouvrir(context, const CultesDirectScreen());
                            } else {
                              ouvrirNouveauCulte(context);
                            }
                          },
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                          child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                PaletteAdmin.violet,
                                PaletteAdmin.violetSecondaire,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.lg),
                          ),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Culte du jour',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      // Maquette, écrans 19 et 36 : 16 px.
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              color: Colors.white,
                                              fontSize: AppFontSizes.s16),
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.sm,
                                        vertical: 6),
                                    decoration: BoxDecoration(
                                      color: PaletteAdmin.or,
                                      borderRadius:
                                          BorderRadius.circular(AppRadii.pill),
                                    ),
                                    child: Text(
                                      culteDuJour == null
                                          ? 'Aucun culte'
                                          : 'Aujourd’hui',
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: AppFontSizes.s11_5,
                                        fontWeight: FontWeight.bold,
                                        color: PaletteAdmin.violet,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (culteDuJour == null) ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const IconeLucide(
                                      nom: 'radio',
                                      couleur: Colors.white,
                                      taille: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Aucun culte programmé aujourd’hui',
                                            // Maquette, écrans 19 et 36 : 13,5 px.
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    color: Colors.white,
                                                    fontSize:
                                                        AppFontSizes.s13_5),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            (church?.isMere ?? false)
                                                ? 'Le culte du jour s’affichera ici dès qu’il sera créé, avec l’heure et le lieu.'
                                                : 'Le prochain culte de l’annexe s’affichera ici dès qu’il sera créé, avec l’heure et le lieu.',
                                            // Maquette, écrans 19 et 36 : 11,5 px.
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                    color: Colors.white70,
                                                    fontSize:
                                                        AppFontSizes.s11_5),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _MiniStatJour(
                                        libelle: 'Présences du jour',
                                        valeur: '${data.presencesJour}',
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: _MiniStatJour(
                                        libelle: 'Visiteurs du jour',
                                        valeur: '${data.visiteursJour}',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    // Maquette Charismatic : bouton
                                    // principal violet fond, texte blanc
                                    // (thème admin), même cible que
                                    // l'action rapide « Nouveau culte ».
                                    onPressed: () =>
                                        ouvrirNouveauCulte(context),
                                    icon: const IconeLucide(nom: 'plus', taille: 16),
                                    label: const Text(
                                      'Programmer un culte',
                                    ),
                                  ),
                                ),
                              ] else
                                Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: Colors.white.withValues(
                                            alpha: 0.25)),
                                    borderRadius: BorderRadius.circular(AppRadii.md),
                                  ),
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: Column(
                                    children: [
                                      Text(
                                        culteDuJour.titre,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        // Maquette, écrans 19 et 36 : 13,5 px.
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                                color: Colors.white,
                                                fontSize: AppFontSizes.s13_5),
                                      ),
                                      const SizedBox(height: AppSpacing.xxs),
                                      Text(
                                        '${formatDateTimeSansDecalage(culteDuJour.date)}'
                                        '${culteDuJour.lieu == null || culteDuJour.lieu!.isEmpty ? '' : ' · ${culteDuJour.lieu}'}'
                                        '${culteDuJour.orateur == null || culteDuJour.orateur!.isEmpty ? '' : ' · ${culteDuJour.orateur}'}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        // Maquette, écrans 19 et 36 : 11,5 px.
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color: Colors.white70,
                                                fontSize: AppFontSizes.s11_5),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        // Chiffres de mon église (maquette, écrans 19
                        // et 36) : compteurs réels, rien d'inventé.
                        // L'aide sous un compteur est son texte vide
                        // du HTML quand il est à 0.
                        const SectionTitle(title: 'Chiffres de mon église'),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            // Maquette, écran 19 : 4 cartes, Membres,
                            // Présences du jour, Visiteurs du jour,
                            // Nouveaux membres. « Contributions du
                            // mois » est retirée (décision d'Axel) ;
                            // Visiteurs du jour est la 4e carte,
                            // choisie par Muse sur délégation d'Axel.
                            return _GrilleCartes(
                              colonnes: constraints.maxWidth > 600 ? 4 : 2,
                              enfants: [
                                StatCard(
                                  label: 'Membres',
                                  value: '${data.membresTotal}',
                                  iconeLucide: 'users',
                                  tailleValeur: 22,
                                  color: PaletteAdmin.violet,
                                  // Variation du total = nouveaux de la
                                  // période contre nouveaux de la
                                  // précédente (pas d'historique du total
                                  // côté serveur).
                                  variation: texteVariation(
                                      data.nouveauxMembres,
                                      data.nouveauxMembresPrecedents),
                                  onTap: () => _allerMembres(0),
                                ),
                                StatCard(
                                  label: _libelleCartePeriode('Présences'),
                                  value: '${data.presencesJour}',
                                  iconeLucide: 'user-check',
                                  tailleValeur: 22,
                                  color: PaletteAdmin.vert,
                                  variation: texteVariation(
                                      data.presencesJour,
                                      data.presencesPrecedentes),
                                  onTap: () => _allerMembres(5),
                                ),
                                StatCard(
                                  label: _libelleCartePeriode('Visiteurs'),
                                  value: '${data.visiteursJour}',
                                  iconeLucide: 'sparkles',
                                  tailleValeur: 22,
                                  color: PaletteAdmin.ambre,
                                  // Liste tronquée à 100 : la variation
                                  // ne serait pas fiable, on ne l'affiche
                                  // pas plutôt qu'un faux chiffre.
                                  variation: data.visiteursTronques
                                      ? null
                                      : texteVariation(data.visiteursJour,
                                          data.visiteursPrecedents),
                                  onTap: () => _allerMembres(0),
                                ),
                                StatCard(
                                  label: 'Nouveaux membres',
                                  value: '${data.nouveauxMembres}',
                                  iconeLucide: 'heart-handshake',
                                  tailleValeur: 22,
                                  color: PaletteAdmin.or,
                                  variation: texteVariation(
                                      data.nouveauxMembres,
                                      data.nouveauxMembresPrecedents),
                                  aide: data.nouveauxMembres == 0
                                      ? 'Aucun nouveau membre'
                                      : null,
                                  onTap: () =>
                                      _ouvrir(context, const PastoralScreen()),
                                ),
                              ],
                            );
                          },
                        ),
                        // Résumé financier (maquette, point 14) :
                        // grille 2x2, vraies valeurs, chaque cellule
                        // ouvre l'onglet Finances.
                        if (state.canReadFinances) ...[
                          Padding(
                            padding:
                                const EdgeInsets.fromLTRB(0, 20, 0, 8),
                            child: Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.center,
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Synthèse financière',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: PaletteAdmin.texte,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Caisse & Mobile Money consolidés',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color:
                                              PaletteAdmin.texteAttenue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  onTap: () => widget.onAller(3),
                                  borderRadius: BorderRadius.circular(
                                      AppRadii.pill),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Finances',
                                          style: TextStyle(
                                            fontSize:
                                                AppFontSizes.s12_5,
                                            fontWeight: FontWeight.bold,
                                            color: PaletteAdmin.violet,
                                          ),
                                        ),
                                        SizedBox(width: 2),
                                        IconeLucide(
                                          nom: 'arrow-right',
                                          taille: 14,
                                          couleur: PaletteAdmin.violet,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _GrilleCartes(
                            colonnes: 2,
                            enfants: [
                              _CelluleSynthese(
                                libelle: 'Caisse disponible',
                                valeur: formatFcfa(data.caisse),
                                couleurLibelle:
                                    PaletteAdmin.texteAttenue,
                                couleurValeur: PaletteAdmin.violet,
                                couleurFond: PaletteAdmin.fond,
                                couleurBordure: PaletteAdmin.bordure,
                                onTap: () => widget.onAller(3),
                              ),
                              _CelluleSynthese(
                                libelle: 'Cotisations du mois',
                                valeur:
                                    formatFcfa(data.cotisationsMois),
                                couleurLibelle:
                                    PaletteAdmin.texteAttenue,
                                couleurValeur: PaletteAdmin.texte,
                                couleurFond: PaletteAdmin.fond,
                                couleurBordure: PaletteAdmin.bordure,
                                onTap: () => widget.onAller(3),
                              ),
                              _CelluleSynthese(
                                libelle: 'Entrées',
                                valeur:
                                    '+ ${formatFcfa(data.entreesJour)}',
                                couleurLibelle: PaletteAdmin.vert,
                                couleurValeur: PaletteAdmin.vert,
                                couleurFond: PaletteAdmin.fondVert,
                                couleurBordure: PaletteAdmin.vert,
                                tailleValeur: 12,
                                onTap: () => widget.onAller(3),
                              ),
                              _CelluleSynthese(
                                libelle: 'Sorties',
                                valeur:
                                    '- ${formatFcfa(data.sortiesJour)}',
                                couleurLibelle: PaletteAdmin.rose,
                                couleurValeur: PaletteAdmin.rose,
                                couleurFond: PaletteAdmin.fondRose,
                                couleurBordure: PaletteAdmin.rose,
                                tailleValeur: 12,
                                onTap: () => widget.onAller(3),
                              ),
                            ],
                          ),
                        ],
                        // Actions rapides (maquette Charismatic OS,
                        // accueil admin) : 4 actions, Culte, Dîme /
                        // Don, Check-in, Annonce, chacune vers son
                        // écran existant. Seulement celles que le rôle
                        // permet ; sans aucune action permise, rien ne
                        // s'affiche.
                        if (state.canManageMembers ||
                            state.canManageFinances ||
                            state.isAdmin) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(0, 20, 0, 8),
                            child: Text(
                              'Actions rapides',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: PaletteAdmin.texte,
                              ),
                            ),
                          ),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              return _GrilleCartes(
                                colonnes: constraints.maxWidth > 600 ? 4 : 2,
                                enfants: [
                                  if (state.canManageMembers)
                                    _ActionRapide(
                                      icone: 'calendar-plus',
                                      titre: 'Culte',
                                      couleur: PaletteAdmin.violet,
                                      couleurPastille:
                                          PaletteAdmin.surfaceDouce,
                                      onTap: () => ouvrirNouveauCulte(context),
                                    ),
                                  if (state.canManageFinances)
                                    _ActionRapide(
                                      icone: 'plus-circle',
                                      titre: 'Dîme / Don',
                                      couleur: PaletteAdmin.vert,
                                      couleurPastille:
                                          PaletteAdmin.fondVert,
                                      onTap: () => _ouvrir(
                                          context,
                                          const ContributionFormScreen(
                                              initialType: 'dime')),
                                    ),
                                  if (state.canManageMembers)
                                    _ActionRapide(
                                      icone: 'qr-code',
                                      titre: 'Check-in',
                                      couleur: PaletteAdmin.ambre,
                                      couleurPastille:
                                          PaletteAdmin.orClair,
                                      onTap: () => _ouvrir(
                                          context, const PresencesScreen()),
                                    ),
                                  if (state.isAdmin)
                                    _ActionRapide(
                                      icone: 'megaphone',
                                      titre: 'Annonce',
                                      couleur: PaletteAdmin.violet,
                                      couleurPastille:
                                          PaletteAdmin.surfaceDouce,
                                      onTap: () => diffuserAnnonce(context),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                        // Activités à venir (maquette Charismatic OS) :
                        // programmes publiés à venir, mêmes cartes que
                        // la vue, même décompte. Rien quand il n'y a
                        // aucune activité à venir (accueil allégé, la
                        // vue reste joignable par Services puis
                        // Activités).
                        if (_activitesAVenir(data.activites).isNotEmpty) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Expanded(
                                child: SectionTitle(
                                  title: 'Activités à venir',
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  onTap: () => _ouvrir(
                                    context,
                                    const ActivitesScreen(),
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.pill,
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Voir tout',
                                      style: TextStyle(
                                        fontSize: AppFontSizes.s12_5,
                                        fontWeight: FontWeight.bold,
                                        color: PaletteAdmin.violet,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          _RangeeActivitesAVenir(
                            activites: _activitesAVenir(data.activites),
                          ),
                        ],
                        // Mon église mère (annexe, maquette, écran 36) :
                        // nom et code de la mère, bouton d'envoi du
                        // rapport. Pour une mère, c'est la section
                        // « Mes annexes » ci-dessus qui s'affiche.
                        if (state.isAdmin &&
                            !(church?.isMere ?? false)) ...[
                          const SectionTitle(title: 'Mon église mère'),
                          SoftCard(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                if (data.mereNom != null) ...[
                                  Text(
                                    'Église mère ${data.mereNom}',
                                    // Maquette, écran 36 : 13 px.
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontSize: AppFontSizes.s13),
                                  ),
                                  if (data.mereCode != null) ...[
                                    const SizedBox(height: AppSpacing.xxs),
                                    // Maquette, écran 36 : 13 px. Pastille
                                    // or clair (design couleurs messagerie).
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: AppSpacing.xxs,
                                      ),
                                      decoration: BoxDecoration(
                                        color: PaletteAdmin.orClair,
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.md),
                                      ),
                                      child: Text(
                                        'Code ${data.mereCode}',
                                        style: const TextStyle(
                                          fontSize: AppFontSizes.s13,
                                          fontWeight: FontWeight.bold,
                                          color: PaletteAdmin.violet,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'Le rapport part à ${data.mereNom}'
                                    '${data.mereCode != null ? ' · ${data.mereCode}' : ''}.',
                                    // Maquette, écran 36 : 11,5 px.
                                    style:
                                        const TextStyle(fontSize: AppFontSizes.s11_5),
                                  ),
                                ] else
                                  const Text(
                                    'Contactez votre église mère et envoyez '
                                    'vos rapports par e-mail, directement '
                                    'depuis votre espace.',
                                  ),
                                const SizedBox(height: AppSpacing.sm),
                                BoutonDoux(
                                  label:
                                      'Envoyer un rapport à mon église mère',
                                  icon: Icons.email_outlined,
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const RapportsMereScreen(),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },                ),
                const SizedBox(height: AppSpacing.md),
                // Rapports reçus : supprimé (maquette, 6 déc. 2026),
                // les rapports vivent dans la fiche de chaque annexe
                // (Mes annexes), un seul accès, pas de doublon.
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pastilles de sélection de la période (modèle Facebook) : la
/// pastille choisie est violet profond, les autres sont bordurées.
class _PastillesPeriode extends StatelessWidget {
  final PeriodeTableauBord periode;
  final ValueChanged<PeriodeTableauBord> onChoisir;

  const _PastillesPeriode({required this.periode, required this.onChoisir});

  @override
  Widget build(BuildContext context) {
    // Wrap plutôt que Row : sur un petit écran les pastilles passent
    // à la ligne au lieu de déborder.
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final p in PeriodeTableauBord.values)
          InkWell(
            onTap: () => onChoisir(p),
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
              decoration: BoxDecoration(
                color: p == periode
                    ? PaletteAdmin.violet
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: p == periode
                    ? null
                    : Border.all(
                        color:
                            PaletteAdmin.violet.withValues(alpha: 0.4)),
              ),
              child: Text(
                libellePeriodeTableauBord(p),
                style: TextStyle(
                  fontSize: AppFontSizes.s12_5,
                  fontWeight:
                      p == periode ? FontWeight.bold : FontWeight.normal,
                  color: p == periode
                      ? Colors.white
                      : PaletteAdmin.violet,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Carte d'attention : un signal par ligne, sur fond or clair.
/// Ne s'affiche que s'il y a au moins un signal réel.
class _CarteAttention extends StatelessWidget {
  final List<String> signaux;

  const _CarteAttention({required this.signaux});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PaletteAdmin.orClair,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_outlined,
                color: PaletteAdmin.or,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'À surveiller',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: AppFontSizes.s13_5,
                      fontWeight: FontWeight.bold,
                      color: PaletteAdmin.violet,
                    ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final signal in signaux)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                '• $signal',
                style: const TextStyle(fontSize: AppFontSizes.s12_5),
              ),
            ),
        ],
      ),
    );
  }
}

/// Grille à hauteurs intrinsèques : chaque rangée prend la hauteur
/// de sa carte la plus haute, sans ratio fixe. Un childAspectRatio
/// fige la hauteur depuis la largeur : il laisse un vide blanc quand
/// le contenu est court et tronque quand il grandit (l'ancien 0,85,
/// puis 1,25, ne faisaient que déplacer le problème). Ici chaque
/// carte s'adapte à son contenu.
class _GrilleCartes extends StatelessWidget {
  final int colonnes;
  final List<Widget> enfants;

  const _GrilleCartes({required this.colonnes, required this.enfants});

  @override
  Widget build(BuildContext context) {
    const espacement = AppSpacing.sm;
    final rangees = <Widget>[];
    for (var debut = 0; debut < enfants.length; debut += colonnes) {
      final fin = debut + colonnes > enfants.length
          ? enfants.length
          : debut + colonnes;
      final rangee = enfants.sublist(debut, fin);
      rangees.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < colonnes; i++) ...[
                if (i > 0) const SizedBox(width: espacement),
                Expanded(
                  child: i < rangee.length
                      ? rangee[i]
                      : const SizedBox(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < rangees.length; i++) ...[
          if (i > 0) const SizedBox(height: espacement),
          rangees[i],
        ],
      ],
    );
  }
}

/// Une action rapide (maquette, point 14) : carte blanche,
/// icône 16 px dans une pastille 36 px colorée par action,
/// libellé 11 px centré. Toute la carte est cliquable.
class _ActionRapide extends StatelessWidget {
  final String icone;
  final String titre;
  final Color couleur;
  final Color couleurPastille;
  final VoidCallback onTap;

  const _ActionRapide({
    required this.icone,
    required this.titre,
    required this.couleur,
    required this.couleurPastille,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: couleurPastille,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: IconeLucide(
                    nom: icone, couleur: couleur, taille: 16),
              ),
              const SizedBox(height: 6),
              Text(
                titre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: AppFontSizes.s11,
                  fontWeight: FontWeight.w600,
                  color: PaletteAdmin.texte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une cellule de la synthèse financière (maquette, point 14) :
/// libellé 11 px, valeur en mono, fond et bordure colorés par
/// sens (vert pour les entrées, rose pour les sorties). Toute la
/// cellule est cliquable : elle ouvre l'onglet Finances.
class _CelluleSynthese extends StatelessWidget {
  final String libelle;
  final String valeur;
  final Color couleurLibelle;
  final Color couleurValeur;
  final Color couleurFond;
  final Color couleurBordure;
  final double tailleValeur;
  final VoidCallback onTap;

  const _CelluleSynthese({
    required this.libelle,
    required this.valeur,
    required this.couleurLibelle,
    required this.couleurValeur,
    required this.couleurFond,
    required this.couleurBordure,
    this.tailleValeur = 14,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: couleurFond,
          border: Border.all(
              color: couleurBordure.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSizes.s11,
                color: couleurLibelle,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valeur,
                maxLines: 1,
                style: AppTheme.styleCode.copyWith(
                  fontSize: tailleValeur,
                  fontWeight: FontWeight.bold,
                  color: couleurValeur,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mini-stat dans la carte « Aujourd'hui » (maquette, écrans 19 et
/// 36) : libellé en capitales, valeur en grand, sur fond blanc.
class _MiniStatJour extends StatelessWidget {
  final String libelle;
  final String valeur;

  const _MiniStatJour({required this.libelle, required this.valeur});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            libelle.toUpperCase(),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: AppFontSizes.s10,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            valeur,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
          ),
        ],
      ),
    );
  }
}

/// Rangée horizontale « Activités à venir » (maquette) : défilement de
/// gauche à droite, aimantation par carte, sans barre de défilement
/// visible, carte 85 % de la largeur sur mobile et 320 px sur grand
/// écran, avec un aperçu de la suivante. La vue reste une liste
/// verticale complète.
class _RangeeActivitesAVenir extends StatefulWidget {
  const _RangeeActivitesAVenir({required this.activites});

  final List<Activite> activites;

  @override
  State<_RangeeActivitesAVenir> createState() =>
      _RangeeActivitesAVenirState();
}

class _RangeeActivitesAVenirState extends State<_RangeeActivitesAVenir> {
  PageController? _controleur;
  double? _fraction;

  @override
  void dispose() {
    _controleur?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final largeur = contraintes.maxWidth;
        final fraction = largeur > 600 ? 320 / largeur : 0.85;
        if (_controleur == null || _fraction != fraction) {
          // L'ancien contrôleur est libéré après le cadre en cours :
          // le détruire ici couperait la vue en cours de reconstruction.
          final ancien = _controleur;
          if (ancien != null) {
            WidgetsBinding.instance
                .addPostFrameCallback((_) => ancien.dispose());
          }
          _fraction = fraction;
          _controleur = PageController(viewportFraction: fraction);
        }
        final api = context.read<AppState>().api;
        final maintenant = DateTime.now();
        Activite? prochaine;
        for (final a in widget.activites) {
          final d = a.date;
          if (d == null || d.isBefore(maintenant)) continue;
          prochaine = a;
          break;
        }
        // Hauteur de la rangée : la carte grandit avec le texte (à
        // Très grand, 1,3, le contenu demande ~415 px) ; sans cette
        // marge, la colonne de la carte déborde de 95 px.
        final echelle = MediaQuery.textScalerOf(context).scale(1);
        final hauteur = 320 * echelle + 12;
        return SizedBox(
          height: hauteur,
          child: PageView.builder(
            controller: _controleur,
            padEnds: false,
            itemCount: widget.activites.length,
            itemBuilder: (context, index) {
              final activite = widget.activites[index];
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: CarteProgramme(
                  activite: activite,
                  avecCompteARebours: identical(activite, prochaine),
                  urlPhoto: activite.photos.isNotEmpty
                      ? api.urlPhotoActivite(activite.photos.first)
                      : null,
                ),
              );
            },
          ),
        );
      },
    );
  }
}
