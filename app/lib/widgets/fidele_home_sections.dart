import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/announcement.dart';
import '../models/chaine_priere.dart';
import '../models/cultes.dart';
import '../models/fidele.dart';
import '../screens/activites_screen.dart';
import '../screens/chaine_priere_screen.dart';
import '../screens/cotisations_screen.dart';
import '../screens/notes_predication_screen.dart';
import '../screens/quiz_biblique_screen.dart';
import '../screens/culte_detail_fidele_screen.dart';
import '../services/verset_du_jour.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/mode_dimanche.dart';
import '../widgets/common_widgets.dart';
import '../widgets/compte_rebours.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Accueil membre, lot 1. Salutation, « Tu es un don de Dieu »
/// en haut, prochain culte, verset du jour, actions cotisation
/// et quiz biblique, Bible et Carte dans les onglets
/// seuls, activités en cartes à glissement horizontal, chaîne
/// de prière en carte bleu profond. Dimanche, message en haut,
/// carte prête, culte, verset, cotisation. Aucun bouton
/// flottant, aucune écriture superflue.
class FideleHomeContenu extends StatefulWidget {
  final String titreOutils;
  final ValueChanged<int>? onAllerOnglet;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  const FideleHomeContenu({
    super.key,
    required this.titreOutils,
    this.onAllerOnglet,
    this.maintenant,
  });

  @override
  State<FideleHomeContenu> createState() => _FideleHomeContenuState();
}

class _FideleHomeContenuState extends State<FideleHomeContenu> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte?> _carteFuture;
  late Future<List<Culte>> _cultesFuture;
  late Future<List<Activite>> _activitesFuture;
  late Future<VersetDuJour> _versetFuture;
  late Future<List<Announcement>> _annoncesFuture;

  final Map<String, bool> _rsvpParCulte = {};
  final Map<String, bool> _rsvpParActivite = {};

  DateTime get _maintenant => widget.maintenant ?? DateTime.now();
  bool get _dimanche => estDimanche(_maintenant);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api
        .getMaCarte()
        .then<MaCarte?>((carte) => carte)
        .catchError((_) => null);
    _cultesFuture = api.getMesCultes().then((cultes) {
      final jour = DateTime(
        _maintenant.year,
        _maintenant.month,
        _maintenant.day,
      );
      return cultes.where((c) {
        final date = c.date;
        if (date == null) return true;
        return !DateTime(date.year, date.month, date.day).isBefore(jour);
      }).toList();
    });
    _activitesFuture = api.getMesActivites();
    _versetFuture = chargerVersetDuJour(api);
    _annoncesFuture = api.getMesAnnonces();
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  Future<void> _basculerPresence(Culte culte, bool confirme) async {
    try {
      if (confirme) {
        await context.read<AppState>().api.confirmerPresenceCulte(culte.id);
      } else {
        await context.read<AppState>().api.annulerPresenceCulte(culte.id);
      }
      if (mounted) setState(() => _rsvpParCulte[culte.id] = confirme);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _basculerPresenceActivite(
    Activite activite,
    bool confirme,
  ) async {
    try {
      if (confirme) {
        await context.read<AppState>().api.confirmerPresenceActivite(
          activite.id,
        );
      } else {
        await context.read<AppState>().api.annulerPresenceActivite(activite.id);
      }
      if (mounted) {
        setState(() => _rsvpParActivite[activite.id] = confirme);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => setState(_charger),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Salutation(profilFuture: _profilFuture, dimanche: _dimanche),
                  if (_dimanche)
                    _CartePrete(
                      future: _carteFuture,
                      onAllerOnglet: widget.onAllerOnglet,
                    ),
                  // Accès rapides place fixe visible, juste après la
                  // salutation, jamais noyés en fin de liste.
                  TitreSectionEsc(titre: widget.titreOutils),
                  ActionsRapidesEsc(
                    actions: [
                      (
                        icone: 'id-card',
                        libelle: 'Membre',
                        onTap: () => widget.onAllerOnglet?.call(2),
                      ),
                      (
                        icone: 'pencil',
                        libelle: 'Notes',
                        onTap: () => _ouvrir(const NotesPredicationScreen()),
                      ),
                      (
                        icone: 'wallet',
                        libelle: 'Cotisation',
                        onTap: () => _ouvrir(const CotisationsScreen()),
                      ),
                      (
                        icone: 'message-circle-question',
                        libelle: 'Quiz biblique',
                        onTap: () => _ouvrir(const QuizBibliqueScreen()),
                      ),
                    ],
                  ),
                  const TitreSectionEsc(titre: 'Prochain culte'),
                  _ProchainCulte(
                    future: _cultesFuture,
                    rsvpParCulte: _rsvpParCulte,
                    onBasculerPresence: _basculerPresence,
                    onDetail: (culte) =>
                        _ouvrir(CulteDetailFideleScreen(culte: culte)),
                  ),
                  const TitreSectionEsc(titre: 'Verset du jour'),
                  _VersetDuJour(future: _versetFuture),
                  const TitreSectionEsc(titre: 'Activités à venir'),
                  _Activites(
                    future: _activitesFuture,
                    rsvpParActivite: _rsvpParActivite,
                    onBasculerPresence: _basculerPresenceActivite,
                  ),
                  const SizedBox(height: 20),
                  _CarteChainePriere(
                    onTap: () => _ouvrir(const ChainePriereScreen()),
                  ),
                  const SizedBox(height: 20),
                  const _PriereDuJour(),
                  const TitreSectionEsc(titre: 'Mon parcours'),
                  _Parcours(future: _carteFuture),
                  const SizedBox(height: 16),
                  _MonEglise(profilFuture: _profilFuture),
                  const TitreSectionEsc(titre: 'Annonces'),
                  _Annonces(future: _annoncesFuture),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Salutation extends StatelessWidget {
  final Future<FideleProfil> profilFuture;
  final bool dimanche;

  const _Salutation({required this.profilFuture, required this.dimanche});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FideleProfil>(
      future: profilFuture,
      builder: (context, snapshot) {
        final prenom = (snapshot.data?.user.fullName ?? '')
            .trim()
            .split(' ')
            .firstWhere((e) => e.isNotEmpty, orElse: () => '');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NomUneLigne(
              texte: dimanche
                  ? 'Bon dimanche${prenom.isEmpty ? '' : ', $prenom'}'
                  : 'Bonjour${prenom.isEmpty ? '' : ', $prenom'}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tu es un don de Dieu',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Dimanche, carte membre prête pour le scan à l'entrée.
/// Ouvre l'onglet Carte, aucune seconde copie de la carte.
class _CartePrete extends StatelessWidget {
  final Future<MaCarte?> future;
  final ValueChanged<int>? onAllerOnglet;

  const _CartePrete({required this.future, required this.onAllerOnglet});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MaCarte?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.data == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: LignePlateEsc(
            icone: 'id-card',
            titre: 'Membre prêt',
            onTap: onAllerOnglet == null ? null : () => onAllerOnglet!(2),
            separateur: false,
          ),
        );
      },
    );
  }
}

class _PresenceConfirmee extends StatelessWidget {
  final VoidCallback onAnnuler;

  const _PresenceConfirmee({required this.onAnnuler});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const IconeLucide(
          nom: 'circle-check',
          taille: 20,
          couleur: PaletteEsc.texteSecondaire,
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Présence confirmée',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        TextButton(onPressed: onAnnuler, child: const Text('Annuler')),
      ],
    );
  }
}

class _ProchainCulte extends StatelessWidget {
  final Future<List<Culte>> future;
  final Map<String, bool> rsvpParCulte;
  final Future<void> Function(Culte culte, bool confirme) onBasculerPresence;
  final void Function(Culte culte) onDetail;

  const _ProchainCulte({
    required this.future,
    required this.rsvpParCulte,
    required this.onBasculerPresence,
    required this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Culte>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(message: snapshot.error.toString(), onRetry: null);
        }
        final cultes = [...(snapshot.data ?? [])]
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
        final dates = cultes.where((c) => c.date != null).toList();
        final culte = dates.isEmpty ? null : dates.first;
        if (culte == null) {
          return const EtatVideEsc(message: 'Aucun culte à venir.');
        }
        final confirme = rsvpParCulte[culte.id] ?? culte.seraiPresent;
        return BlocGrisEsc(
          onTap: () => onDetail(culte),
          enfant: Column(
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
                  if (culte.lieu != null && culte.lieu!.isNotEmpty) culte.lieu!,
                  if (culte.orateur != null && culte.orateur!.isNotEmpty)
                    culte.orateur!,
                ].join(' · '),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              const SizedBox(height: 12),
              CompteRebours(date: culte.date),
              const SizedBox(height: 12),
              if (confirme)
                _PresenceConfirmee(
                  onAnnuler: () => onBasculerPresence(culte, false),
                )
              else
                BoutonSecondaireEsc(
                  label: 'Je serai présent',
                  onPressed: () => onBasculerPresence(culte, true),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Verset du jour, source réelle existante, texte jamais
/// inventé. Lecture dans l'onglet Bible seul.
class _VersetDuJour extends StatelessWidget {
  final Future<VersetDuJour> future;

  const _VersetDuJour({required this.future});

  @override
  Widget build(BuildContext context) {
    return BlocGrisEsc(
      enfant: FutureBuilder<VersetDuJour>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final verset = snapshot.data;
          if (verset == null) {
            return const EtatVideEsc(
              message: 'Verset du jour indisponible pour le moment.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '« ${verset.texte} »',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${verset.reference} · Louis Segond 1910',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Activités en cartes à glissement horizontal, présence
/// confirmable sur chaque carte.
class _Activites extends StatelessWidget {
  final Future<List<Activite>> future;
  final Map<String, bool> rsvpParActivite;
  final Future<void> Function(Activite activite, bool confirme)
  onBasculerPresence;

  const _Activites({
    required this.future,
    required this.rsvpParActivite,
    required this.onBasculerPresence,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Activite>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        final activites = [...(snapshot.data ?? const <Activite>[])]
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
        if (activites.isEmpty) {
          return const EtatVideEsc(message: 'Aucune activité à venir.');
        }
        return SizedBox(
          height: 176,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: activites.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final activite = activites[i];
              final confirme =
                  rsvpParActivite[activite.id] ?? activite.seraiPresent;
              return InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ActiviteDetailScreen(activite: activite),
                  ),
                ),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 260,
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
                      Expanded(
                        child: Text(
                          [
                            formatDateTimeSansDecalage(activite.date),
                            if (activite.lieu != null) activite.lieu!,
                            if (activite.responsable != null)
                              'Avec ${activite.responsable}',
                          ].join(' · '),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ),
                      if (confirme)
                        _PresenceConfirmee(
                          onAnnuler: () => onBasculerPresence(activite, false),
                        )
                      else
                        BoutonSecondaireEsc(
                          label: 'Je serai présent',
                          onPressed: () => onBasculerPresence(activite, true),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Chaîne de prière, carte bleu profond #0B3D91. Thème du jour
/// et couverts quand un programme est publié, sinon titre seul.
class _CarteChainePriere extends StatefulWidget {
  final VoidCallback onTap;
  const _CarteChainePriere({required this.onTap});
  @override
  State<_CarteChainePriere> createState() => _CarteChainePriereState();
}

class _CarteChainePriereState extends State<_CarteChainePriere> {
  ChainePriereJour? _jour;
  @override
  void initState() {
    super.initState();
    context
        .read<AppState>()
        .api
        .getChainePriere()
        .then((j) {
          if (mounted) setState(() => _jour = j);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final programme = _jour?.programme;
    return Material(
      color: PaletteEsc.bleuProfond,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const IconeLucide(
                nom: 'flame',
                taille: 24,
                couleur: PaletteEsc.blanc,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Chaîne de prière',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                    if (programme != null)
                      Text(
                        '${programme.theme} · ${_jour!.heuresCouvertes}/${_jour!.totalCreneaux} couverts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                  ],
                ),
              ),
              if (_jour != null && _jour!.trous > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_jour!.trous}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.bleuProfond,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriereDuJour extends StatelessWidget {
  const _PriereDuJour();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Prière du jour',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Un moment calme pour commencer la journée. '
          'Texte à confirmer par la structure.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 14,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ],
    );
  }
}

/// Activités à venir en lignes plates, présence en gris.

class _Parcours extends StatelessWidget {
  final Future<MaCarte?> future;

  const _Parcours({required this.future});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MaCarte?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        final membre = snapshot.data?.member;
        final inscriptionFaite = membre != null;
        final baptemeFait =
            membre?.baptemeDate != null && membre!.baptemeDate!.isNotEmpty;
        final faites = [
          inscriptionFaite,
          baptemeFait,
          false,
          false,
        ].where((e) => e).length;
        final pourcentage = (faites * 100 / 4).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$pourcentage %',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: PaletteEsc.surface,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: faites / 4,
                  child: Container(
                    decoration: BoxDecoration(
                      color: PaletteEsc.texteSecondaire,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _EtapeParcours(
              numero: 1,
              titre: 'Inscription',
              faite: inscriptionFaite,
            ),
            _EtapeParcours(numero: 2, titre: 'Baptême', faite: baptemeFait),
            const _EtapeParcours(numero: 3, titre: 'Intégration', faite: false),
            const _EtapeParcours(
              numero: 4,
              titre: 'Service',
              faite: false,
              separateur: false,
            ),
          ],
        );
      },
    );
  }
}

class _EtapeParcours extends StatelessWidget {
  final int numero;
  final String titre;
  final bool faite;
  final bool separateur;

  const _EtapeParcours({
    required this.numero,
    required this.titre,
    required this.faite,
    this.separateur = true,
  });

  @override
  Widget build(BuildContext context) {
    return LignePlateEsc(
      titre: titre,
      sousTitre: faite ? 'Fait' : 'Étape à venir',
      separateur: separateur,
      fin: CircleAvatar(
        radius: 14,
        backgroundColor: PaletteEsc.boutonSecondaire,
        child: faite
            ? const IconeLucide(
                nom: 'check',
                taille: 16,
                couleur: PaletteEsc.texteSecondaire,
              )
            : Text(
                '$numero',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
      ),
    );
  }
}

/// Mon église sur une ligne, lecture seule, nom entier.
class _MonEglise extends StatelessWidget {
  final Future<FideleProfil> profilFuture;

  const _MonEglise({required this.profilFuture});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FideleProfil>(
      future: profilFuture,
      builder: (context, snapshot) {
        final nom = snapshot.data?.church.name;
        return LignePlateEsc(
          icone: 'church',
          titre: 'Mon église',
          sousTitre: nom ?? 'Chargement',
        );
      },
    );
  }
}

/// Annonces de mon église, trois dernières, lignes plates.
class _Annonces extends StatelessWidget {
  final Future<List<Announcement>> future;

  const _Annonces({required this.future});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Announcement>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        final annonces = (snapshot.data ?? const <Announcement>[])
            .take(3)
            .toList();
        if (annonces.isEmpty) {
          return const EtatVideEsc(message: 'Aucune annonce de mon église.');
        }
        return Column(
          children: [
            for (var i = 0; i < annonces.length; i++)
              LignePlateEsc(
                icone: 'megaphone',
                titre: annonces[i].title,
                sousTitre: annonces[i].body,
                separateur: i < annonces.length - 1,
              ),
          ],
        );
      },
    );
  }
}
