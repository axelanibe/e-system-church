import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'package:provider/provider.dart';

import '../models/abonnement.dart';
import '../models/church.dart';
import '../models/cultes.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/logo_app.dart';
import '../widgets/soft_button.dart';
import '../widgets/soft_card.dart';
import 'mon_eglise_screen.dart';
import 'pastoral_screen.dart';
import 'prieres_screen.dart';
import 'rapports_mere_screen.dart';
import 'rapports_recus_screen.dart';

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
  final debut = jour.subtract(Duration(days: duree - 1));
  final finPrec = debut.subtract(const Duration(days: 1));
  final debutPrec = finPrec.subtract(Duration(days: duree - 1));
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

/// Libellé de la période sous l'indicateur Présences (maquette,
/// 29 novembre 2026) : « Aujourd’hui », « 7 derniers jours »,
/// « 30 derniers jours ».
String _libellePeriodeKpi(PeriodeTableauBord periode) {
  switch (periode) {
    case PeriodeTableauBord.aujourdHui:
      return 'Aujourd’hui';
    case PeriodeTableauBord.septJours:
      return '7 derniers jours';
    case PeriodeTableauBord.trenteJours:
      return '30 derniers jours';
  }
}

class _DashboardData {
  final int membresTotal;
  final int presencesJour;
  final int visiteursJour;
  final int nouveauxMembres;
  /// Vrai quand le mois précédent a eu des mouvements de caisse et
  /// aucune clôture : signal d'attention, jamais deviné sans données.
  final bool caisseMoisPrecedentNonCloturee;
  /// Entrées : total des contributions non annulées, hors dépenses
  /// (formule exacte du JS de la maquette, 29 novembre 2026).
  final int entrees;
  /// Sorties : total réel des dépenses (contributions de type dépense
  /// confirmées + dépenses du module Budget & caisse non refusées,
  /// total serveur, + dépenses en attente de la page lue).
  final int sorties;
  /// « Cotisations du mois » de la maquette : somme des dîmes non
  /// annulées, SANS filtre de date — c'est la formule exacte du JS
  /// de la maquette (`updateFinanceKPIs`), à signaler : côté
  /// serveur, la cotisation est un type distinct, la maquette
  /// confond cotisations et dîmes.
  final int cotisationsMois;
  /// Caisse : Entrées − Sorties (formule de la maquette).
  final int caisse;
  final int prieresEnAttente;
  final int liaisonsEnAttente;
  final int rapportsRecus;
  final int transfertsRattachements;
  final int absencesASuivre;
  final int anniversairesJour;
  /// Actifs de tout le réseau (rapport consolidé), null quand le
  /// rapport n'est pas lisible : le sous-libellé est alors omis,
  /// jamais inventé.
  final int? membresActifsReseau;
  final String? mereNom;
  final String? mereCode;
  final List<Culte> cultes;

  const _DashboardData({
    required this.membresTotal,
    required this.presencesJour,
    required this.visiteursJour,
    required this.nouveauxMembres,
    required this.caisseMoisPrecedentNonCloturee,
    required this.entrees,
    required this.sorties,
    required this.cotisationsMois,
    required this.caisse,
    required this.prieresEnAttente,
    required this.liaisonsEnAttente,
    required this.rapportsRecus,
    required this.transfertsRattachements,
    required this.absencesASuivre,
    required this.anniversairesJour,
    required this.membresActifsReseau,
    required this.mereNom,
    required this.mereCode,
    required this.cultes,
  });
}

/// Tableau de bord (maquette interactive du 29 novembre 2026, vue
/// Accueil administrateur, appliquée exactement sur ordre de Bouf) :
/// carte église + badge « Prochain culte », pastilles de période,
/// « Culte du jour » + indicateurs, « Résumé financier »,
/// « En attente & À suivre », actions rapides (+ Nouveau culte,
/// + Nouvelle annonce). « Mes annexes », « Rapports reçus » et
/// « Annonces récentes » ont déménagé dans le tiroir (tranche F).
/// Rien d'inventé : que des données réelles, et des états vides
/// quand il n'y a rien. L'espace fidèle ne s'ouvre pas depuis
/// l'admin (périmètres étanches) : pas d'aperçu fidèle ici. La
/// Plateforme (super admin) ne s'ouvre pas depuis une église
/// (maquette, écran 33 : « Rien ici ne s'ouvre depuis une
/// église ») : aucune carte « Toute la plateforme » ici.
class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onAller;

  const DashboardScreen({super.key, required this.onAller});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _future;
  var _periode = PeriodeTableauBord.aujourdHui;

  /// Type de culte créé depuis cet écran pendant cette session :
  /// un type n'a pas de date, il ne devient donc pas un culte daté
  /// (le tableau ne charge que les cultes datés) ; la maquette
  /// affiche pourtant « Programmé » dès l'enregistrement, on
  /// l'affiche donc ici, avec son intitulé et son lieu réels,
  /// jusqu'au prochain rechargement de l'écran.
  ({String nom, String? lieu})? _culteProgramme;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DashboardData> _load() async {
    final state = context.read<AppState>();
    final api = state.api;
    final membres = await api.getMembers();
    final maintenant = DateTime.now();
    final fenetres = fenetresPeriodeTableauBord(_periode, maintenant);
    final debut = _aaaammjj(fenetres.debut);
    final fin = _aaaammjj(fenetres.fin);
    // Présences de la période (GET /presences/stats, lecture seule,
    // fenêtres arbitraires).
    int presencesJour = 0;
    try {
      final stats = await api.getPresenceStats(from: debut, to: fin);
      presencesJour = stats.presents;
    } catch (_) {
      presencesJour = 0; // Sans statistiques lisibles, la carte reste à 0.
    }
    // Nouveaux membres : créés dans la période (GET /membres,
    // created_from / created_to, lecture seule, seul le total sert).
    int nouveauxMembres = 0;
    try {
      nouveauxMembres = (await api.getMembers(
              limit: 1, createdFrom: debut, createdTo: fin))
          .total;
    } catch (_) {
      nouveauxMembres = 0;
    }
    // Tableau du jour : visiteurs, demandes, membres à suivre,
    // rapports reçus. Chaque compteur vient d'une vraie lecture
    // serveur ; un échec ne bloque pas le tableau, le compteur
    // reste à 0.
    int visiteursJour = 0;
    int entrees = 0;
    int sorties = 0;
    int cotisationsMois = 0;
    bool caisseMoisPrecedentNonCloturee = false;
    int prieresEnAttente = 0;
    int liaisonsEnAttente = 0;
    int rapportsRecus = 0;
    int transfertsRattachements = 0;
    int absencesASuivre = 0;
    int anniversairesJour = 0;
    int? membresActifsReseau;
    if (state.canReadFinances) {
      try {
        // Résumé financier, formule exacte du JS de la maquette
        // (`updateFinanceKPIs`) : ne comptent que les contributions
        // non annulées (confirmées + en attente), sans filtre de
        // date. Limite connue : GET /contributions renvoie 50
        // lignes par défaut (100 maximum), sans pagination côté
        // Dart — au-delà de 50 contributions, Entrées et
        // « Cotisations du mois » sont celles des 50 plus récentes ;
        // un total serveur « non annulées » serait nécessaire pour
        // l'exactitude au-delà.
        final page = await api.getContributions();
        var depensesEnAttente = 0;
        for (final c in page.contributions) {
          if (c.status == 'annule') continue;
          if (c.type == 'depense') {
            if (c.status == 'en_attente') {
              depensesEnAttente += c.amountFcfa;
            }
            continue;
          }
          entrees += c.amountFcfa;
          if (c.type == 'dime') cotisationsMois += c.amountFcfa;
        }
        // Sorties : total serveur des dépenses (contributions de
        // type dépense confirmées + dépenses du module Budget &
        // caisse non refusées, sans pagination) + dépenses en
        // attente de la page lue, non comptées par le serveur.
        sorties = (page.totaux['depense']?.totalFcfa ?? 0) +
            depensesEnAttente;
      } catch (_) {
        entrees = 0;
        sorties = 0;
        cotisationsMois = 0;
      }
      try {
        final mouvements = await api.getCaisseMouvements();
        // Dernier mois terminé, pour le signal « caisse non
        // clôturée » : il ne se déclenche que s'il y a eu des
        // mouvements ce mois-là.
        final moisPrecedent = dernierMoisTermine(maintenant);
        var mouvementsMoisPrecedent = 0;
        for (final m in mouvements) {
          final date = m.createdAt?.toLocal();
          if (date == null) continue;
          if (periodeMois(date) == moisPrecedent) {
            mouvementsMoisPrecedent++;
          }
        }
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
        caisseMoisPrecedentNonCloturee = false;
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
      try {
        // Actifs de tout le réseau, pour le sous-libellé du
        // compteur Membres. Une sous-église admin n'a pas de
        // réseau : on ignore, le sous-libellé est omis.
        membresActifsReseau =
            (await api.getRapport()).totauxReseau.membresActifs;
      } catch (_) {
        membresActifsReseau = null;
      }
    }
    if (state.canManageMembers) {
      try {
        // Les 100 visiteurs les plus récents (date_venue
        // décroissante côté serveur).
        final visiteurs = await api.getVisiteurs(limit: 100);
        bool dansFenetre(String date, DateTime debutF, DateTime finF) =>
            date.compareTo(_aaaammjj(debutF)) >= 0 &&
            date.compareTo(_aaaammjj(finF)) <= 0;
        visiteursJour = visiteurs
            .where(
                (v) => dansFenetre(v.dateVenue, fenetres.debut, fenetres.fin))
            .length;
      } catch (_) {
        visiteursJour = 0;
      }
      try {
        final demandes = await api.getDemandesPriere();
        prieresEnAttente = demandes
            .where((d) => d.statut == 'nouvelle' || d.statut == 'en_cours')
            .length;
      } catch (_) {
        prieresEnAttente = 0;
      }
      try {
        final radar = await api.getRadarAbsences();
        absencesASuivre = radar.length;
      } catch (_) {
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
    List<Culte> cultes = [];
    try {
      cultes = await api.getCultes();
    } catch (_) {
      cultes = []; // Sans culte lisible, la carte « Culte du jour » reste vide.
    }
    return _DashboardData(
      membresTotal: membres.total,
      presencesJour: presencesJour,
      visiteursJour: visiteursJour,
      nouveauxMembres: nouveauxMembres,
      caisseMoisPrecedentNonCloturee: caisseMoisPrecedentNonCloturee,
      entrees: entrees,
      sorties: sorties,
      cotisationsMois: cotisationsMois,
      caisse: entrees - sorties,
      prieresEnAttente: prieresEnAttente,
      liaisonsEnAttente: liaisonsEnAttente,
      rapportsRecus: rapportsRecus,
      transfertsRattachements: transfertsRattachements,
      absencesASuivre: absencesASuivre,
      anniversairesJour: anniversairesJour,
      membresActifsReseau: membresActifsReseau,
      mereNom: mereNom,
      mereCode: mereCode,
      cultes: cultes,
    );
  }

  /// Prochain culte : le premier dont la date n'est pas passée.
  Culte? _prochainCulte(List<Culte> cultes) {
    final maintenant = DateTime.now();
    final futurs = cultes.where((c) {
      final d = c.date;
      return d != null && !d.isBefore(maintenant);
    }).toList();
    futurs.sort((a, b) => a.date!.compareTo(b.date!));
    return futurs.isEmpty ? null : futurs.first;
  }

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ecran),
    );
  }

  /// Modale « Nouveau culte » de la maquette (29 novembre 2026) :
  /// 2 champs exactement, « Intitulé et horaire » et « Lieu ».
  /// Côté serveur (POST /culte-types), seul `nom` est requis,
  /// jour_semaine, heure_debut et duree_minutes sont optionnels :
  /// on envoie `nom` = l'intitulé verbatim et `lieu`, rien
  /// d'autre. À l'enregistrement : badge « Programmé »,
  /// description « titre — lieu », toast « Culte programmé ».
  Future<void> _ouvrirNouveauCulteMaquette(BuildContext context) async {
    final api = context.read<AppState>().api;
    final titreController = TextEditingController();
    final lieuController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouveau culte',
      saveLabel: 'Enregistrer le culte',
      fields: [
        dialogTextField(
          controller: titreController,
          label: 'Intitulé et horaire',
          hintText: 'Ex. Culte dominical · 09h00',
        ),
        dialogTextField(
          controller: lieuController,
          label: 'Lieu',
          hintText: 'Ex. Temple principal',
        ),
      ],
      isValid: () =>
          titreController.text.trim().length >= 2 &&
          titreController.text.trim().length <= 120 &&
          lieuController.text.trim().length <= 200,
      messageInvalide:
          'Donnez un intitulé de 2 à 120 caractères (lieu : 200 maximum).',
      onSave: () async {
        try {
          final nom = titreController.text.trim();
          final lieu = lieuController.text.trim();
          await api.createCulteType(
            nom: nom,
            lieu: lieu.isEmpty ? null : lieu,
          );
          if (context.mounted) {
            // Pas de rechargement du tableau : un type de culte n'a
            // pas de date, il ne change aucune donnée affichée ici
            // (ni cultes datés, ni chiffres) ; le badge « Programmé »
            // vient de _culteProgramme et s'affiche sans flash.
            setState(() {
              _culteProgramme =
                  (nom: nom, lieu: lieu.isEmpty ? null : lieu);
            });
            showSuccess(context, 'Culte programmé');
          }
        } catch (e) {
          if (context.mounted) showApiError(context, e);
        }
      },
    );
  }

  /// Modale « Nouvelle annonce » de la maquette (29 novembre 2026) :
  /// 1 champ exactement, « Message de l'annonce ». Le serveur
  /// exige title + body (POST /annonces, title 200 caractères
  /// maximum) : title = message tronqué à 200 caractères
  /// (verbatim), body = message intégral, broadcast = false.
  /// À l'enregistrement : toast « Annonce publiée (dans le menu ☰) ».
  Future<void> _ouvrirNouvelleAnnonceMaquette(
      BuildContext context) async {
    final api = context.read<AppState>().api;
    final messageController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouvelle annonce',
      saveLabel: 'Publier l’annonce',
      fields: [
        dialogTextField(
          controller: messageController,
          label: 'Message de l’annonce',
          hintText: 'Ex. Réunion de prière vendredi à 18h30',
          maxLines: 3,
        ),
      ],
      isValid: () =>
          messageController.text.trim().length >= 2 &&
          messageController.text.trim().length <= 5000,
      messageInvalide:
          'Écrivez le message de l’annonce (2 à 5000 caractères).',
      onSave: () async {
        try {
          final message = messageController.text.trim();
          final titre = message.runes.length <= 200
              ? message
              : String.fromCharCodes(message.runes.take(200));
          await api.createAnnonce(
            title: titre,
            body: message,
            broadcast: false,
          );
          if (context.mounted) {
            showSuccess(context, 'Annonce publiée (dans le menu ☰)');
          }
        } catch (e) {
          if (context.mounted) showApiError(context, e);
        }
      },
    );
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
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Carte église (maquette, 29 novembre 2026) : avatar
                // avec les initiales (ou le logo), nom réel de
                // l'église + « Église mère » ou « Annexe », code
                // réel + rôle de la session — jamais « TEST » en dur.
                // Badge or « Prochain culte » : ouvre la modale culte.
                if (church == null)
                  const EnteteMarque()
                else
                  _CarteEglise(
                    eglise: church,
                    roleLabel: state.roleLabel,
                    peutCreerCulte: state.canManageMembers,
                    onProchainCulte: () =>
                        _ouvrirNouveauCulteMaquette(context),
                  ),
                const SizedBox(height: 14),
                // Sélecteur de période (pastilles, modèle Facebook) :
                // il pilote les chiffres.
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
                const SizedBox(height: 14),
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
                    final prochain = _prochainCulte(data.cultes);
                    // Signaux d'attention, uniquement à partir de
                    // données déjà chargées : la carte ne s'affiche
                    // que s'il y en a au moins un. Absente de la
                    // maquette, gardée : c'est le seul signal visible
                    // d'un abonnement expiré (lecture seule) ou d'une
                    // caisse non clôturée.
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
                    // Culte affiché : le prochain culte daté, sinon
                    // le type créé depuis cet écran pendant cette
                    // session (voir _culteProgramme).
                    final culteNom =
                        prochain?.titre ?? _culteProgramme?.nom;
                    final culteLieu =
                        prochain?.lieu ?? _culteProgramme?.lieu;
                    final culteProgramme = culteNom != null;
                    final culteDescription = culteProgramme
                        ? '$culteNom'
                            '${culteLieu == null || culteLieu.isEmpty ? '' : ' — $culteLieu'}'
                        : 'Aucun culte programmé aujourd’hui. Le culte '
                            's’affichera ici dès sa création avec l’heure '
                            'et le lieu.';
                    // Total « En attente & À suivre » : seulement les
                    // lignes affichées pour ce rôle.
                    var totalAttente = 0;
                    if (state.canManageMembers) {
                      totalAttente += data.prieresEnAttente;
                    }
                    if (state.isAdmin) {
                      totalAttente += data.liaisonsEnAttente;
                    }
                    if (state.isAdmin && (church?.isMere ?? false)) {
                      totalAttente += data.rapportsRecus +
                          data.transfertsRattachements;
                    }
                    if (state.canManageMembers) {
                      totalAttente += data.absencesASuivre +
                          data.anniversairesJour +
                          data.nouveauxMembres;
                    }
                    final absencesTotal = data.absencesASuivre +
                        data.anniversairesJour +
                        data.nouveauxMembres;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (signaux.isNotEmpty) ...[
                          _CarteAttention(signaux: signaux),
                          const SizedBox(height: 14),
                        ],
                        // Culte du jour + indicateurs (maquette,
                        // 29 novembre 2026) : badge « Aucun culte »
                        // ou « Programmé », description réelle, 4
                        // indicateurs avec les vraies données.
                        SoftCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Culte du jour',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'PlusJakartaSans',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.textePrincipal,
                                      ),
                                    ),
                                  ),
                                  _Pastille(
                                    texte: culteProgramme
                                        ? 'Programmé'
                                        : 'Aucun culte',
                                    fond: culteProgramme
                                        ? AppTheme.fondSucces
                                        : AppTheme.fondDoux,
                                    couleur: culteProgramme
                                        ? AppTheme.texteSucces
                                        : AppTheme.texteSecondaire,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                culteDescription,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: AppTheme.texteSecondaire,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'INDICATEURS',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.6,
                                  color: AppTheme.texteSecondaire,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _GrilleCartes(
                                colonnes: 2,
                                enfants: [
                                  _TuileIndicateur(
                                    libelle: 'Membres',
                                    valeur: '${data.membresTotal}',
                                    sousLibelle:
                                        data.membresActifsReseau == null
                                            ? null
                                            : '${data.membresActifsReseau} actifs toutes églises',
                                  ),
                                  _TuileIndicateur(
                                    libelle: 'Présences',
                                    valeur: '${data.presencesJour}',
                                    sousLibelle:
                                        _libellePeriodeKpi(_periode),
                                  ),
                                  _TuileIndicateur(
                                    libelle: 'Visiteurs',
                                    valeur: '${data.visiteursJour}',
                                    sousLibelle: 'Accueil & orientation',
                                  ),
                                  _TuileIndicateur(
                                    libelle: 'Nouveaux',
                                    valeur: '${data.nouveauxMembres}',
                                    sousLibelle: data.nouveauxMembres == 0
                                        ? 'Aucun nouveau membre'
                                        : pluriel(
                                            data.nouveauxMembres,
                                            'nouveau membre',
                                            'nouveaux membres'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Résumé financier (maquette, 29 novembre
                        // 2026) : Entrées, Sorties, Cotisations du
                        // mois, Caisse — valeurs réelles.
                        if (state.canReadFinances) ...[
                          SoftCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Résumé financier',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.textePrincipal,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(0, 0),
                                        tapTargetSize: MaterialTapTargetSize
                                            .shrinkWrap,
                                      ),
                                      onPressed: () => widget.onAller(2),
                                      child: const Text(
                                        'Voir Finances →',
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.violetProfond,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                _LigneChiffre(
                                  titre: 'Entrées',
                                  valeur: formatFcfa(data.entrees),
                                  tailleValeur: 13.5,
                                ),
                                const Divider(color: AppTheme.bordure),
                                _LigneChiffre(
                                  titre: 'Sorties',
                                  valeur: formatFcfa(data.sorties),
                                  tailleValeur: 13.5,
                                ),
                                const Divider(color: AppTheme.bordure),
                                _LigneChiffre(
                                  titre: 'Cotisations du mois',
                                  valeur:
                                      formatFcfa(data.cotisationsMois),
                                  tailleValeur: 13.5,
                                ),
                                const Divider(color: AppTheme.bordure),
                                _LigneChiffre(
                                  titre: 'Caisse',
                                  valeur: formatFcfa(data.caisse),
                                  tailleValeur: 13.5,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        // En attente & À suivre (maquette, 29 novembre
                        // 2026) : 4 lignes avec les vrais compteurs,
                        // badge « Tout à jour » quand tout est à 0.
                        if (state.isAdmin || state.canManageMembers) ...[
                          SoftCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'En attente & À suivre',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.textePrincipal,
                                        ),
                                      ),
                                    ),
                                    _Pastille(
                                      texte: totalAttente == 0
                                          ? 'Tout à jour'
                                          : '$totalAttente à traiter',
                                      fond: totalAttente == 0
                                          ? AppTheme.fondSucces
                                          : AppTheme.fondAlerte,
                                      couleur: totalAttente == 0
                                          ? AppTheme.texteSucces
                                          : AppTheme.texteAlerte,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                if (state.canManageMembers)
                                  _LigneAttente(
                                    titre: 'Demandes de prière',
                                    sousTitre:
                                        'Reçues des membres, à traiter',
                                    valeur: data.prieresEnAttente,
                                    onTap: () => _ouvrir(
                                        context, const PrieresScreen()),
                                  ),
                                if (state.canManageMembers &&
                                    state.isAdmin)
                                  const Divider(color: AppTheme.bordure),
                                if (state.isAdmin)
                                  _LigneAttente(
                                    titre: 'Demandes d’adhésion',
                                    sousTitre:
                                        'Visiteurs et nouveaux à valider',
                                    valeur: data.liaisonsEnAttente,
                                    onTap: () => _ouvrir(
                                        context, const MonEgliseScreen()),
                                  ),
                                if (state.isAdmin &&
                                    (church?.isMere ?? false)) ...[
                                  const Divider(color: AppTheme.bordure),
                                  _LigneAttente(
                                    titre:
                                        'Rapports d’annexe & transferts',
                                    sousTitre:
                                        'Bilans annexes et rattachements',
                                    valeur: data.rapportsRecus +
                                        data.transfertsRattachements,
                                    onTap: () => _ouvrir(context,
                                        const RapportsRecusScreen()),
                                  ),
                                ],
                                if (state.canManageMembers) ...[
                                  const Divider(color: AppTheme.bordure),
                                  _LigneAttente(
                                    titre:
                                        'Absences, anniversaires & nouveaux',
                                    sousTitre: absencesTotal == 0
                                        ? 'Aucune relance ni anniversaire aujourd’hui'
                                        : null,
                                    valeur: absencesTotal,
                                    onTap: () => _ouvrir(
                                        context, const PastoralScreen()),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        // Actions rapides (maquette, 29 novembre
                        // 2026) : + Nouveau culte et + Nouvelle
                        // annonce seulement. Seulement celles que le
                        // rôle permet ; sans aucune action permise,
                        // rien ne s'affiche.
                        if (state.canManageMembers || state.isAdmin) ...[
                          SoftCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ACTIONS RAPIDES',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.6,
                                    color: AppTheme.texteSecondaire,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Builder(
                                  builder: (context) {
                                    final boutons = <Widget>[];
                                    if (state.canManageMembers) {
                                      boutons.add(FilledButton(
                                        onPressed: () =>
                                            _ouvrirNouveauCulteMaquette(
                                                context),
                                        child: const Text(
                                          '+ Nouveau culte',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ));
                                    }
                                    if (state.isAdmin) {
                                      boutons.add(OutlinedButton(
                                        onPressed: () =>
                                            _ouvrirNouvelleAnnonceMaquette(
                                                context),
                                        child: const Text(
                                          '+ Nouvelle annonce',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ));
                                    }
                                    if (boutons.length == 1) {
                                      return SizedBox(
                                        width: double.infinity,
                                        child: boutons.first,
                                      );
                                    }
                                    return Row(
                                      children: [
                                        Expanded(child: boutons[0]),
                                        const SizedBox(width: 10),
                                        Expanded(child: boutons[1]),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        // Mon église mère (annexe, maquette, écran
                        // 36) : nom et code de la mère, bouton
                        // d'envoi du rapport. Pour une mère, rien
                        // ici : les annexes sont dans le tiroir
                        // (tranche F).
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
                                        color: AppTheme.orClair,
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.md),
                                      ),
                                      child: Text(
                                        'Code ${data.mereCode}',
                                        style: const TextStyle(
                                          fontSize: AppFontSizes.s13,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.violetProfond,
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
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte église de l'accueil (maquette, 29 novembre 2026) : avatar,
/// nom réel + « Église mère » ou « Annexe », code réel + rôle de
/// la session, badge or « Prochain culte ».
class _CarteEglise extends StatelessWidget {
  final Church eglise;
  final String roleLabel;
  final bool peutCreerCulte;
  final VoidCallback onProchainCulte;

  const _CarteEglise({
    required this.eglise,
    required this.roleLabel,
    required this.peutCreerCulte,
    required this.onProchainCulte,
  });

  @override
  Widget build(BuildContext context) {
    final sousTitre = [eglise.code, roleLabel]
        .where((v) => v.isNotEmpty)
        .join(' · ');
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.or,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: const Text(
        'Prochain culte',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: AppTheme.texteSurOr,
        ),
      ),
    );
    return SoftCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ChurchAvatar(church: eglise, radius: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${eglise.name} · ${eglise.isMere ? 'Église mère' : 'Annexe'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textePrincipal,
                  ),
                ),
                if (sousTitre.isNotEmpty)
                  Text(
                    sousTitre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: AppTheme.texteSecondaire,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (peutCreerCulte)
            InkWell(
              onTap: onProchainCulte,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: badge,
            )
          else
            badge,
        ],
      ),
    );
  }
}

/// Pastilles de sélection de la période (maquette, 29 novembre
/// 2026) : la pastille choisie est violet profond, texte blanc ;
/// les autres sont blanches, texte atténué, bordure claire.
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
                  horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: p == periode
                    ? AppTheme.violetProfond
                    : Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(
                  color: p == periode
                      ? AppTheme.violetProfond
                      : AppTheme.bordure,
                ),
              ),
              child: Text(
                libellePeriodeTableauBord(p),
                style: TextStyle(
                  fontSize: AppFontSizes.s12_5,
                  fontWeight:
                      p == periode ? FontWeight.bold : FontWeight.normal,
                  color: p == periode
                      ? Colors.white
                      : AppTheme.texteSecondaire,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pastille de statut (maquette, 29 novembre 2026) : fond et texte
/// donnés, 11 px gras, coins arrondis.
class _Pastille extends StatelessWidget {
  final String texte;
  final Color fond;
  final Color couleur;

  const _Pastille({
    required this.texte,
    required this.fond,
    required this.couleur,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        texte,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: couleur,
        ),
      ),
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
        color: AppTheme.orClair,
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
                color: AppTheme.orFonce,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'À surveiller',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: AppFontSizes.s13_5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.violetProfond,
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

/// Une tuile d'indicateur (maquette, 29 novembre 2026) : libellé en
/// capitales, valeur en grand, sous-libellé facultatif — omis
/// quand il n'y a rien à afficher, jamais inventé.
class _TuileIndicateur extends StatelessWidget {
  final String libelle;
  final String valeur;
  final String? sousLibelle;

  const _TuileIndicateur({
    required this.libelle,
    required this.valeur,
    this.sousLibelle,
  });

  @override
  Widget build(BuildContext context) {
    final sousLibelle = this.sousLibelle;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.fondPapier,
        border: Border.all(color: AppTheme.bordure),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            libelle.toUpperCase(),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppTheme.texteSecondaire,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            valeur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.textePrincipal,
            ),
          ),
          if (sousLibelle != null) ...[
            const SizedBox(height: 2),
            Text(
              sousLibelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: AppTheme.texteSecondaire,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Une ligne de montant du résumé financier (maquette, 29 novembre
/// 2026) : titre à gauche, montant à droite.
class _LigneChiffre extends StatelessWidget {
  final String titre;
  final String valeur;
  // Maquette : montants 13,5 px.
  final double tailleValeur;

  const _LigneChiffre({
    required this.titre,
    required this.valeur,
    this.tailleValeur = 11.5,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        titre,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: AppFontSizes.s13_5),
      ),
      trailing: Text(
        valeur,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.styleCode.copyWith(
          fontSize: tailleValeur,
          fontWeight: FontWeight.bold,
          color: AppTheme.violetProfond,
        ),
      ),
    );
  }
}

/// Une ligne « En attente & À suivre » (maquette, 29 novembre
/// 2026) : titre, sous-titre facultatif et compteur en pastille
/// douce à droite, cliquable quand un écran la détaille.
class _LigneAttente extends StatelessWidget {
  final String titre;
  final String? sousTitre;
  final int valeur;
  final VoidCallback? onTap;

  const _LigneAttente({
    required this.titre,
    this.sousTitre,
    required this.valeur,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sousTitre = this.sousTitre;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        titre,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
            fontWeight: FontWeight.bold, fontSize: AppFontSizes.s13_5),
      ),
      subtitle: sousTitre == null
          ? null
          : Text(
              sousTitre,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppFontSizes.s12,
                color: AppTheme.texteSecondaire,
              ),
            ),
      trailing: _Pastille(
        texte: '$valeur',
        fond: AppTheme.fondDoux,
        couleur: AppTheme.texteSecondaire,
      ),
      onTap: onTap,
    );
  }
}
