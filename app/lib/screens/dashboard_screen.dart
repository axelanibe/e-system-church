import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/abonnement.dart';
import '../models/activites.dart';
import '../models/cultes.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/mode_dimanche.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'activites_screen.dart';
import 'cultes_direct_screen.dart';
import 'cultes_screen.dart';
import 'diffuser_annonce_dialog.dart';
import 'member_form_screen.dart';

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
  required int demandesNotifications,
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
  if (demandesNotifications > 0) {
    signaux.add(
      '$demandesNotifications ${demandesNotifications == 1 ? 'notification' : 'notifications'}.',
    );
  }
  if (caisseMoisPrecedentNonCloturee) {
    signaux.add('Caisse de $moisPrecedent non clôturée.');
  }
  return signaux;
}

class _DashboardData {
  final String? mereNom;
  final String? mereCode;
  final List<Culte> cultes;
  final List<Activite> activites;

  const _DashboardData({
    required this.mereNom,
    required this.mereCode,
    required this.cultes,
    required this.activites,
  });
}

/// Accueil admin et annexe, lot 1. Culte du jour, actions
/// concrètes sans doublon avec les onglets ni le Menu,
/// activités en cartes à glissement horizontal. Aucune cellule
/// chiffres, aucun gros bouton scanner, les compteurs vivent
/// sur les pastilles des icônes. Dimanche, ordre du culte en
/// tête, thème, orateur et dirigeant si les données existent,
/// puis scan, présences, Écodim et offrande.
class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onAller;
  final ValueChanged<int>? onAllerMembres;
  final ValueChanged<int>? onAllerCultes;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  const DashboardScreen({
    super.key,
    required this.onAller,
    this.onAllerMembres,
    this.onAllerCultes,
    this.maintenant,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _future;

  DateTime get _maintenant => widget.maintenant ?? DateTime.now();
  bool get _dimanche => estDimanche(_maintenant);

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DashboardData> _load() async {
    final state = context.read<AppState>();
    final api = state.api;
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
      cultes = [];
    }
    List<Activite> activites = [];
    try {
      activites = await api.getActivites();
    } catch (_) {
      activites = [];
    }
    return _DashboardData(
      mereNom: mereNom,
      mereCode: mereCode,
      cultes: cultes,
      activites: activites,
    );
  }

  Culte? _culteDuJour(List<Culte> cultes) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    final duJour =
        cultes.where((c) {
            final d = c.date;
            return d != null && DateTime(d.year, d.month, d.day) == jour;
          }).toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    return duJour.isEmpty ? null : duJour.first;
  }

  List<Activite> _activitesAVenir(List<Activite> activites) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    final liste =
        activites.where((a) {
            if (!a.publiee) return false;
            final d = a.date;
            return d == null ||
                !DateTime(d.year, d.month, d.day).isBefore(jour);
          }).toList()
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
    return liste;
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }

  void _allerCultes(int segment) {
    final aller = widget.onAllerCultes;
    if (aller != null) {
      aller(segment);
    } else {
      _ouvrir(CultesScreen(segmentInitial: segment, afficheRetour: true));
    }
  }

  Widget _carteCulte(BuildContext context, Culte? culte, AppState state) {
    return BlocGrisEsc(
      onTap: () {
        if (culte != null) {
          _ouvrir(const CultesDirectScreen());
        } else if (state.canManageMembers) {
          ouvrirNouveauCulte(context);
        }
      },
      enfant:
          culte == null
              ? const Text(
                'Aucun culte programmé aujourd’hui',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              )
              : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NomUneLigne(
                    texte: culte.titre,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      formatDateTimeSansDecalage(culte.date),
                      if (culte.lieu != null && culte.lieu!.isNotEmpty)
                        culte.lieu!,
                    ].join(' · '),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _ordreDimanche(Culte? culte) {
    final lignes = <(String, String)>[
      if (culte?.theme != null && culte!.theme!.trim().isNotEmpty)
        ('Thème', culte.theme!.trim()),
      if (culte?.orateur != null && culte!.orateur!.trim().isNotEmpty)
        ('Orateur', culte.orateur!.trim()),
      if (culte?.moderateur != null && culte!.moderateur!.trim().isNotEmpty)
        ('Dirigeant', culte.moderateur!.trim()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreSectionEsc(titre: 'Ordre du culte'),
        if (lignes.isEmpty)
          const EtatVideEsc(message: 'Ordre du culte à renseigner.')
        else
          for (var i = 0; i < lignes.length; i++)
            LignePlateEsc(
              titre: lignes[i].$1,
              sousTitre: lignes[i].$2,
              separateur: i < lignes.length - 1,
            ),
        const SizedBox(height: 8),
        LignePlateEsc(
          icone: 'scan-line',
          titre: 'Scanner',
          onTap: () => _allerCultes(1),
        ),
        LignePlateEsc(
          icone: 'calendar-check',
          titre: 'Présences',
          onTap: () => _allerCultes(1),
        ),
        LignePlateEsc(
          icone: 'baby',
          titre: 'Écodim',
          onTap: () => _allerCultes(2),
        ),
        LignePlateEsc(
          icone: 'wallet',
          titre: 'Offrande',
          onTap: () => widget.onAller(3),
          separateur: false,
        ),
      ],
    );
  }

  Widget _activites(List<Activite> activites) {
    if (activites.isEmpty) {
      return const EtatVideEsc(message: 'Aucune activité à venir.');
    }
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: activites.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final activite = activites[i];
          return InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ActiviteDetailScreen(activite: activite))),
            borderRadius: BorderRadius.circular(12),
            child: Container(
            width: 240,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: PaletteEsc.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NomUneLigne(
                  texte: activite.titre,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    formatDateTimeSansDecalage(activite.date),
                    if (activite.lieu != null && activite.lieu!.isNotEmpty)
                      activite.lieu!,
                  ].join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final estMere = state.church?.isMere ?? false;
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _future = _load());
        await _future;
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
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
                final culte = _culteDuJour(data.cultes);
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
                    _carteCulte(context, culte, state),
                    if (_dimanche)
                      _ordreDimanche(culte)
                    else ...[
                      const TitreSectionEsc(titre: 'Actions'),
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
                              onTap: () => _ouvrir(const MemberFormScreen()),
                            ),
                        ],
                      ),
                    ],
                    const TitreSectionEsc(titre: 'Activités à venir'),
                    _activites(_activitesAVenir(data.activites)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
