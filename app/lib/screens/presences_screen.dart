import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/corrections.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/presences.dart';
import '../models/rsvp.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import 'qr_scan_screen.dart';

/// Présences, lot 4. Segment Présences de l'onglet Cultes.
/// Choix du culte, recherche de
/// membre, pointage par matricule, scanner existant gardé,
/// confirmations « Je serai présent », liste des présences avec
/// compte exact et pagination honnête par pages de 100, l'API ne
/// pagine pas les présences. Lecture seule, aucun pointage.
/// Contenu des présences, sans barre de titre, pour le segment.
class ContenuPresences extends StatefulWidget {
  const ContenuPresences({super.key, this.demandeScanner});

  /// Série scanner demandée depuis Accueil ou en-tête.
  /// Culte du jour choisi, caméra ouverte ensuite.
  final ValueNotifier<int>? demandeScanner;

  @override
  State<ContenuPresences> createState() => _ContenuPresencesState();
}

class _ContenuPresencesState extends State<ContenuPresences> {
  static const int _page = 100;

  final _matriculeController = TextEditingController();
  final _rechercheMembreController = TextEditingController();
  final _recherchePresenceController = TextEditingController();
  String _requeteMembre = '';
  String _requetePresence = '';
  String? _culteId;
  String _filtrePresence = 'tous';
  int _affichees = _page;
  bool _pointageEnCours = false;
  int _scannerTraite = 0;

  late Future<PresenceStats> _statsFuture;
  late Future<List<Culte>> _cultesFuture;
  late Future<List<Member>> _membresFuture;
  Future<List<Presence>>? _presencesFuture;
  Future<RsvpListe>? _rsvpFuture;
  Future<Map<String, dynamic>>? _rapportFuture;

  @override
  void initState() {
    super.initState();
    _matriculeController.addListener(() {
      if (mounted) setState(() {});
    });
    final api = context.read<AppState>().api;
    _statsFuture = api.getPresenceStats();
    _cultesFuture = api.getCultes();
    _membresFuture = chargerTousMembres(api);
    widget.demandeScanner?.addListener(_appliquerScanner);
    WidgetsBinding.instance.addPostFrameCallback((_) => _appliquerScanner());
  }

  @override
  void dispose() {
    widget.demandeScanner?.removeListener(_appliquerScanner);
    _matriculeController.dispose();
    _rechercheMembreController.dispose();
    _recherchePresenceController.dispose();
    super.dispose();
  }

  Future<void> _appliquerScanner() async {
    final serie = widget.demandeScanner?.value ?? 0;
    if (serie == 0 || serie == _scannerTraite || !mounted) return;
    _scannerTraite = serie;
    try {
      final cultes = await _cultesFuture;
      if (!mounted) return;
      final maintenant = DateTime.now();
      Culte? culteDuJour;
      for (final culte in cultes) {
        final date = culte.date;
        if (date != null &&
            date.year == maintenant.year &&
            date.month == maintenant.month &&
            date.day == maintenant.day) {
          culteDuJour = culte;
          break;
        }
      }
      if (culteDuJour == null) {
        showApiError(context, 'Aucun culte aujourd’hui.');
        return;
      }
      _choisirCulte(culteDuJour.id);
      await _scanner();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _statsFuture = api.getPresenceStats();
      _cultesFuture = api.getCultes();
      _membresFuture = chargerTousMembres(api);
      if (_culteId != null) {
        _presencesFuture = api.getPresences(culteId: _culteId);
        _rsvpFuture = api.getRsvpCulte(_culteId!);
        _rapportFuture = api.getRapportPresencesCulte(_culteId!);
      }
    });
  }

  void _choisirCulte(String? value) {
    final api = context.read<AppState>().api;
    setState(() {
      _culteId = value;
      _affichees = _page;
      _presencesFuture =
          value == null ? null : api.getPresences(culteId: value);
      _rsvpFuture = value == null ? null : api.getRsvpCulte(value);
      _rapportFuture =
          value == null ? null : api.getRapportPresencesCulte(value);
    });
  }

  Future<void> _pointer({
    String? matricule,
    String? memberId,
    String? nomExact,
  }) async {
    if (context.read<AppState>().lectureSeule) {
      showApiError(
        context,
        'Lecture seule, le pointage est bloqué pendant l’essai expiré.',
      );
      return;
    }
    if (_culteId == null) {
      showApiError(context, 'Choisissez d’abord un culte.');
      return;
    }
    final code = matricule?.trim() ?? '';
    if (code.isEmpty && memberId == null) {
      showApiError(context, 'Choisissez un culte et saisissez un matricule.');
      return;
    }
    setState(() => _pointageEnCours = true);
    try {
      await context.read<AppState>().api.pointerPresence(
        matricule: code.isEmpty ? null : code,
        memberId: memberId,
        culteId: _culteId,
        statut: 'present',
        mode: 'manuel',
      );
      if (!mounted) return;
      showSuccess(
        context,
        nomExact == null
            ? 'Présence pointée, $code.'
            : 'Présence pointée, $nomExact.',
      );
      _matriculeController.clear();
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _pointageEnCours = false);
    }
  }

  Future<void> _scanner() async {
    if (context.read<AppState>().lectureSeule) {
      showApiError(
        context,
        'Lecture seule, le pointage est bloqué pendant l’essai expiré.',
      );
      return;
    }
    if (_culteId == null) {
      showApiError(context, 'Choisissez d’abord un culte.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => QrScanScreen(culteId: _culteId!),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lectureSeule = state.lectureSeule;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                FutureBuilder<PresenceStats>(
                  future: _statsFuture,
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
                    final stats = snapshot.data!;
                    final taux =
                        stats.total > 0
                            ? '${((stats.presents / stats.total) * 100).round()} %'
                            : 'Non calculé';
                    return ListeMaquette(
                      enfants: [
                        LigneMaquette(
                          icone: 'users',
                          titre: 'Pointages',
                          valeur: '${stats.total}',
                        ),
                        LigneMaquette(
                          icone: 'user-check',
                          titre: 'Présents',
                          valeur: '${stats.presents}',
                        ),
                        LigneMaquette(
                          icone: 'x',
                          titre: 'Absents',
                          valeur: '${stats.absents}',
                        ),
                        LigneMaquette(
                          icone: 'trending-up',
                          titre: 'Taux',
                          valeur: taux,
                          separateur: false,
                        ),
                      ],
                    );
                  },
                ),
                const TitreSectionMaquette(titre: 'Culte', haut: 8),
                FutureBuilder<List<Culte>>(
                  future: _cultesFuture,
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
                    final cultes = snapshot.data!;
                    if (cultes.isEmpty) {
                      return const EtatVideMaquette(
                        message: 'Aucun culte planifié.',
                      );
                    }
                    return FiltreDeroulantMaquette<String?>(
                      descripteur: DescripteurFiltreMaquette<String?>(
                        libelle: 'Culte',
                        hintRecherche: 'Rechercher un culte',
                        valeur: _culteId,
                        valeurParDefaut: null,
                        options: [
                          const OptionFiltreMaquette<String?>(
                            valeur: null,
                            libelle: 'Choisir un culte',
                          ),
                          for (final c in cultes)
                            OptionFiltreMaquette<String?>(
                              valeur: c.id,
                              libelle:
                                  '${c.titre} · ${afficherDateTimeSansDecalage(c.dateHeure)}',
                            ),
                        ],
                        onChanged: _choisirCulte,
                      ),
                    );
                  },
                ),
                const TitreSectionMaquette(titre: 'Pointer un membre', haut: 8),
                if (lectureSeule)
                  const EtatVideMaquette(
                    message:
                        'Lecture seule, le pointage est bloqué pendant '
                        'l’essai expiré.',
                  )
                else ...[
                  RechercheMaquette(
                    controller: _rechercheMembreController,
                    libelleAccessible: 'Rechercher un membre',
                    onChanged:
                        (v) => setState(
                          () => _requeteMembre = v.trim().toLowerCase(),
                        ),
                  ),
                  if (_requeteMembre.isNotEmpty)
                    FutureBuilder<List<Member>>(
                      future: _membresFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: AppLoading(),
                          );
                        }
                        if (snapshot.hasError) {
                          return AppError(
                            message: snapshot.error.toString(),
                            onRetry: _refresh,
                          );
                        }
                        final membres =
                            snapshot.data!
                                .where(
                                  (m) =>
                                      m.fullName.toLowerCase().contains(
                                        _requeteMembre,
                                      ) ||
                                      m.matricule.toLowerCase().contains(
                                        _requeteMembre,
                                      ),
                                )
                                .toList();
                        if (membres.isEmpty) {
                          return const EtatVideMaquette(
                            message:
                                'Aucun membre ne correspond à la recherche.',
                          );
                        }
                        final affiches = membres.take(_page).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TitreSectionMaquette(
                              titre: 'Membres',
                              etiquette: pluriel(membres.length, 'membre'),
                              haut: 8,
                            ),
                            ListeMaquette(
                              enfants: [
                                for (var i = 0; i < affiches.length; i++)
                                  LigneMaquette(
                                    icone: 'user-check',
                                    titre: affiches[i].fullName,
                                    sousTitre: affiches[i].matricule,
                                    separateur: i < affiches.length - 1,
                                    onTap:
                                        _pointageEnCours || _culteId == null
                                            ? null
                                            : () => _pointer(
                                              memberId: affiches[i].id,
                                              nomExact:
                                                  '${affiches[i].fullName}, ${affiches[i].matricule}',
                                            ),
                                  ),
                              ],
                            ),
                            if (membres.length > _page)
                              const EtatVideMaquette(
                                message:
                                    'Affichage des 100 premiers résultats, '
                                    'précisez la recherche.',
                              ),
                          ],
                        );
                      },
                    ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _matriculeController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (v) => _pointer(matricule: v),
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            labelText: 'Matricule du membre',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      BoutonRondGris(
                        icone: 'qr-code',
                        tooltip: 'Scanner une carte',
                        onPressed: _scanner,
                      ),
                    ],
                  ),
                ],
                if (_culteId != null && _rsvpFuture != null) ...[
                  const TitreSectionMaquette(
                    titre: 'Confirmations « Je serai présent »',
                    haut: 8,
                  ),
                  FutureBuilder<RsvpListe>(
                    future: _rsvpFuture,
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
                      final rsvp = snapshot.data!;
                      if (rsvp.confirmes.isEmpty) {
                        return const EtatVideMaquette(
                          message: 'Aucune confirmation pour ce culte.',
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TitreSectionMaquette(
                            titre: 'Confirmés',
                            etiquette: pluriel(
                              rsvp.total,
                              'membre confirmé',
                              'membres confirmés',
                            ),
                            haut: 8,
                          ),
                          ListeMaquette(
                            enfants: [
                              for (var i = 0; i < rsvp.confirmes.length; i++)
                                LigneMaquette(
                                  icone: 'user-check',
                                  titre: rsvp.confirmes[i].membreNom,
                                  sousTitre: [
                                    if (rsvp.confirmes[i].membreMatricule !=
                                        null)
                                      rsvp.confirmes[i].membreMatricule!,
                                    if (rsvp.confirmes[i].createdAt != null)
                                      afficherDateTime(
                                        rsvp.confirmes[i].createdAt,
                                      ),
                                  ].join(', '),
                                  separateur: i < rsvp.confirmes.length - 1,
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ],
                if (_rapportFuture != null)
                  FutureBuilder<Map<String, dynamic>>(
                    future: _rapportFuture,
                    builder: (context, snap) {
                      final r = snap.data ?? const {};
                      LigneMaquette compteur(
                        String libelle,
                        Object? valeur, {
                        bool separateur = true,
                      }) => LigneMaquette(
                        icone: 'users',
                        titre: libelle,
                        valeur: '${valeur ?? 0}',
                        separateur: separateur,
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TitreSectionMaquette(
                            titre: 'Rapport du culte',
                            haut: 8,
                          ),
                          ListeMaquette(
                            enfants: [
                              compteur('Adultes', r['adultes']),
                              compteur('Enfants', r['enfants']),
                              compteur('Visiteurs', r['visiteurs']),
                              compteur('Total', r['total'], separateur: false),
                            ],
                          ),
                          ListeMaquette(
                            enfants: [
                              LigneMaquette(
                                icone: 'user-check',
                                titre: 'Visiteur',
                                sousTitre: 'Ajouter un visiteur au culte',
                                separateur: false,
                                onTap:
                                    lectureSeule || _culteId == null
                                        ? null
                                        : () async {
                                          await context
                                              .read<AppState>()
                                              .api
                                              .ajouterVisiteurCulte(_culteId!);
                                          if (mounted) _refresh();
                                        },
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                const TitreSectionMaquette(
                  titre: 'Présences du culte',
                  haut: 8,
                ),
                if (_presencesFuture == null)
                  const EtatVideMaquette(message: 'Aucun culte choisi.')
                else ...[
                  FiltreDeroulantMaquette<String>(
                    descripteur: DescripteurFiltreMaquette<String>(
                      libelle: 'Filtrer',
                      hintRecherche: 'Rechercher une présence',
                      valeur: _filtrePresence,
                      valeurParDefaut: 'tous',
                      options: const [
                        OptionFiltreMaquette<String>(
                          valeur: 'tous',
                          libelle: 'Tous',
                        ),
                        OptionFiltreMaquette<String>(
                          valeur: 'present',
                          libelle: 'Présents',
                        ),
                        OptionFiltreMaquette<String>(
                          valeur: 'absent',
                          libelle: 'Absents',
                        ),
                      ],
                      onChanged:
                          (v) => setState(() {
                            _filtrePresence = v;
                            _affichees = _page;
                          }),
                    ),
                  ),
                  const SizedBox(height: 12),
                  RechercheMaquette(
                    controller: _recherchePresenceController,
                    libelleAccessible: 'Rechercher un présent',
                    onChanged:
                        (v) => setState(() {
                          _requetePresence = v.trim().toLowerCase();
                          _affichees = _page;
                        }),
                  ),
                  FutureBuilder<List<Presence>>(
                    future: _presencesFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: AppLoading(),
                        );
                      }
                      if (snapshot.hasError) {
                        return AppError(
                          message: snapshot.error.toString(),
                          onRetry: _refresh,
                        );
                      }
                      final toutes = snapshot.data!;
                      final items =
                          toutes
                              .where(
                                (p) =>
                                    (_filtrePresence == 'tous' ||
                                        p.statut == _filtrePresence) &&
                                    (_requetePresence.isEmpty ||
                                        (p.membreNom ?? '')
                                            .toLowerCase()
                                            .contains(_requetePresence) ||
                                        p.memberId.toLowerCase().contains(
                                          _requetePresence,
                                        )),
                              )
                              .toList();
                      if (items.isEmpty) {
                        return EtatVideMaquette(
                          message:
                              toutes.isEmpty
                                  ? 'Aucune présence pour ce culte.'
                                  : 'Aucune présence ne correspond à la recherche.',
                        );
                      }
                      final affichees = items.take(_affichees).toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TitreSectionMaquette(
                            titre: 'Présences',
                            etiquette: pluriel(items.length, 'présence'),
                            haut: 8,
                          ),
                          ListeMaquette(
                            enfants: [
                              for (var i = 0; i < affichees.length; i++)
                                _lignePresence(
                                  affichees[i],
                                  lectureSeule,
                                  separateur: i < affichees.length - 1,
                                ),
                            ],
                          ),
                          PaginationEsc(
                            affichees: affichees.length,
                            total: items.length,
                            onPlus: () => setState(() => _affichees += _page),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        if (!lectureSeule)
          BoutonPrincipalBas(
            label: 'Pointer',
            onPressed:
                _pointageEnCours ||
                        _culteId == null ||
                        _matriculeController.text.trim().isEmpty
                    ? null
                    : () => _pointer(matricule: _matriculeController.text),
          ),
      ],
    );
  }

  /// Ligne présence maquette. Menu corriger, historique et
  /// supprimer gardé, lecture seule sans menu.
  Widget _lignePresence(
    Presence p,
    bool lectureSeule, {
    required bool separateur,
  }) {
    return LigneMaquette(
      icone: 'user-check',
      titre: p.membreNom ?? p.memberId,
      sousTitre: afficherDateTime(p.pointeAt),
      separateur: separateur,
      fin:
          lectureSeule
              ? null
              : PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.more_vert, size: 22),
                onSelected: (v) async {
                  if (v == choixCorrigerErreur) {
                    final fait = await ouvrirCorrectionErreur(
                      context,
                      entite: EntiteCorrection.presence,
                      id: p.id,
                      titre: 'Corriger la présence',
                      champs: [
                        ChampCorrection(
                          cle: 'statut',
                          label: 'Statut',
                          valeur: p.statut,
                          choix: const {
                            'present': 'Présent',
                            'absent': 'Absent',
                            'excuse': 'Excusé',
                          },
                        ),
                        ChampCorrection(
                          cle: 'mode',
                          label: 'Mode de pointage',
                          valeur: p.mode,
                          choix: const {
                            'manuel': 'Manuel',
                            'liste': 'Liste',
                            'scan_qr': 'Scan QR',
                          },
                        ),
                      ],
                    );
                    if (fait && mounted) _refresh();
                  } else if (v == choixHistoriqueCorrection) {
                    await ouvrirHistoriqueCorrection(
                      context,
                      entite: EntiteCorrection.presence,
                      id: p.id,
                      titre: 'Historique de la présence',
                    );
                  } else if (v == choixSupprimerErreur) {
                    final fait = await ouvrirSuppressionCorrection(
                      context,
                      entite: EntiteCorrection.presence,
                      id: p.id,
                      titre: 'Supprimer la présence',
                      message:
                          'Supprimer la présence de '
                          '${p.membreNom ?? 'ce membre'} '
                          'pour ce culte ?',
                    );
                    if (fait && mounted) _refresh();
                  }
                },
                itemBuilder:
                    (context) => itemsCorrectionMenu(
                      admin: context.read<AppState>().isAdmin,
                    ),
              ),
    );
  }
}
