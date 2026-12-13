import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/announcement.dart';
import '../models/cultes.dart';
import '../models/fidele.dart';
import '../screens/a_traiter_screen.dart';
import '../screens/bible_fidele_screen.dart';
import '../screens/chaine_priere_screen.dart';
import '../screens/cotisations_screen.dart';
import '../screens/culte_detail_fidele_screen.dart';
import '../screens/journal_screen.dart';
import '../screens/rendez_vous_screen.dart';
import '../screens/temoignages_screen.dart';
import '../services/verset_du_jour.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/compte_rebours.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Accueil vitrine fidèle, lot 2. Salutation, « Tu es un don de
/// Dieu » en gris, prochain culte, verset du jour depuis la source
/// réelle existante, actions rapides Prière du jour, Mon journal,
/// Rendez-vous, Témoignages, activités à venir, Mon parcours, Mon
/// église sur une ligne, annonces, ligne discrète À traiter si
/// réelle, bouton bleu bas Donner ma cotisation. Aucun texte de
/// prière inventé, état vide honnête. Doublons Ma Bible et
/// Messagerie retirés, ils vivent dans les onglets et l'en-tête.
/// Contenu seul, la coquille fidèle fournit l'écran et la barre.
/// Un seul bouton bleu, aucun flottant, aucun hamburger.
class FideleHomeContenu extends StatefulWidget {
  /// Titre de la section outils, gardé pour les appelants.
  final String titreOutils;

  const FideleHomeContenu({super.key, required this.titreOutils});

  @override
  State<FideleHomeContenu> createState() => _FideleHomeContenuState();
}

class _FideleHomeContenuState extends State<FideleHomeContenu> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte?> _carteFuture;
  late Future<List<Culte>> _cultesFuture;
  late Future<List<Activite>> _activitesFuture;
  late Future<List<Announcement>> _annoncesFuture;
  late Future<VersetDuJour> _versetFuture;

  /// Annonces non lues, compteur réel de la ligne À traiter.
  int _annoncesNonLues = 0;

  final Map<String, bool> _rsvpParCulte = {};
  final Map<String, bool> _rsvpParActivite = {};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api.getMaCarte();
    _cultesFuture = api.getMesCultes().then((cultes) {
      final now = DateTime.now();
      final aujourdHui = DateTime(now.year, now.month, now.day);
      return cultes.where((c) {
        final date = c.date;
        if (date == null) return true;
        final jour = DateTime(date.year, date.month, date.day);
        return !jour.isBefore(aujourdHui);
      }).toList();
    });
    _activitesFuture = api.getMesActivites();
    _annoncesFuture = api.getMesAnnonces();
    _versetFuture = chargerVersetDuJour(api);
    _chargerNonLues();
  }

  Future<void> _chargerNonLues() async {
    try {
      final nonLues = await context.read<AppState>().api.getAnnoncesNonLues();
      if (mounted) setState(() => _annoncesNonLues = nonLues);
    } catch (_) {
      // Sans compteur lisible, pas de ligne À traiter.
    }
  }

  Future<void> _refresh() async {
    setState(_charger);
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
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Salutation(profilFuture: _profilFuture),
                        const TitreSectionEsc(titre: 'Prochain culte'),
                        _ProchainCulte(
                          future: _cultesFuture,
                          rsvpParCulte: _rsvpParCulte,
                          onBasculerPresence: _basculerPresence,
                          onDetail:
                              (culte) => _ouvrir(
                                CulteDetailFideleScreen(culte: culte),
                              ),
                        ),
                        const TitreSectionEsc(titre: 'Verset du jour'),
                        _VersetDuJour(
                          future: _versetFuture,
                          onLireChapitre:
                              () => _ouvrir(
                                const Scaffold(body: BibleFideleScreen()),
                              ),
                        ),
                        const SizedBox(height: 16),
                        const _PriereDuJour(),
                        TitreSectionEsc(titre: widget.titreOutils),
                        ActionsRapidesEsc(
                          actions: [
                            (
                              icone: 'heart-handshake',
                              libelle: 'Prière du jour',
                              onTap: () => _ouvrir(const ChainePriereScreen()),
                            ),
                            (
                              icone: 'pencil',
                              libelle: 'Mon journal',
                              onTap: () => _ouvrir(const JournalScreen()),
                            ),
                            (
                              icone: 'calendar-clock',
                              libelle: 'Rendez-vous',
                              onTap: () => _ouvrir(const RendezVousScreen()),
                            ),
                            (
                              icone: 'mic',
                              libelle: 'Témoignages',
                              onTap: () => _ouvrir(const TemoignagesScreen()),
                            ),
                          ],
                        ),
                        const TitreSectionEsc(titre: 'Activités à venir'),
                        _ActivitesAVenir(
                          future: _activitesFuture,
                          rsvpParActivite: _rsvpParActivite,
                          onBasculerPresence: _basculerPresenceActivite,
                        ),
                        const TitreSectionEsc(titre: 'Mon parcours'),
                        _Parcours(future: _carteFuture),
                        const SizedBox(height: 16),
                        _MonEglise(profilFuture: _profilFuture),
                        const TitreSectionEsc(titre: 'Annonces'),
                        _Annonces(future: _annoncesFuture),
                        if (_annoncesNonLues > 0) ...[
                          const SizedBox(height: 12),
                          LignePlateEsc(
                            icone: 'circle-alert',
                            titre: 'À traiter',
                            sousTitre:
                                _annoncesNonLues == 1
                                    ? '1 annonce non lue.'
                                    : '$_annoncesNonLues annonces non lues.',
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
                                '$_annoncesNonLues',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: PaletteEsc.blanc,
                                ),
                              ),
                            ),
                            onTap: () => _ouvrir(const ATraiterScreen()),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        BoutonPrincipalBas(
          label: 'Donner ma cotisation',
          onPressed: () => _ouvrir(const CotisationsScreen()),
        ),
      ],
    );
  }
}

/// Salutation, prénom réel, « Tu es un don de Dieu » en gris.
class _Salutation extends StatelessWidget {
  final Future<FideleProfil> profilFuture;

  const _Salutation({required this.profilFuture});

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
              texte: 'Bonjour${prenom.isEmpty ? '' : ', $prenom'}',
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

/// Présence confirmée en gris, annulation en texte gris.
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

/// Prochain culte en bloc gris, compte à rebours réel, présence
/// en bouton secondaire gris. Sans culte, état vide honnête.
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
        final cultes = [...(snapshot.data ?? [])]..sort((a, b) {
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
                '${formatDateTimeSansDecalage(culte.date)}'
                '${culte.lieu == null || culte.lieu!.isEmpty ? '' : ' · ${culte.lieu}'}'
                '${culte.orateur == null || culte.orateur!.isEmpty ? '' : ' · ${culte.orateur}'}',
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

/// Verset du jour, source réelle existante, texte jamais inventé.
/// Sans verset lisible, état vide honnête.
class _VersetDuJour extends StatelessWidget {
  final Future<VersetDuJour> future;
  final VoidCallback onLireChapitre;

  const _VersetDuJour({required this.future, required this.onLireChapitre});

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
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onLireChapitre,
                  child: const Text('Lire le chapitre'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Prière du jour, aucun texte inventé. Le vrai texte est
/// toujours attendu de la structure, dit honnêtement.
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
class _ActivitesAVenir extends StatelessWidget {
  final Future<List<Activite>> future;
  final Map<String, bool> rsvpParActivite;
  final Future<void> Function(Activite activite, bool confirme)
  onBasculerPresence;

  const _ActivitesAVenir({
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
        return Column(
          children: [
            for (var i = 0; i < activites.length; i++) ...[
              _LigneActivite(
                activite: activites[i],
                confirme:
                    rsvpParActivite[activites[i].id] ??
                    activites[i].seraiPresent,
                onBasculerPresence: onBasculerPresence,
                separateur: i < activites.length - 1,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _LigneActivite extends StatelessWidget {
  final Activite activite;
  final bool confirme;
  final Future<void> Function(Activite activite, bool confirme)
  onBasculerPresence;
  final bool separateur;

  const _LigneActivite({
    required this.activite,
    required this.confirme,
    required this.onBasculerPresence,
    required this.separateur,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LignePlateEsc(
          icone: 'calendar',
          titre: activite.titre,
          sousTitre: [
            formatDateTimeSansDecalage(activite.date),
            if (activite.lieu != null) activite.lieu,
            if (activite.responsable != null) 'Avec ${activite.responsable}',
          ].join(' · '),
          separateur: false,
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
        const SizedBox(height: 12),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.surface),
      ],
    );
  }
}

/// Mon parcours, quatre étapes, rien d'inventé. Inscription faite
/// dès que le membre existe, baptême fait quand une date est
/// enregistrée, intégration et service restent à venir.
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
        final faites =
            [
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
        child:
            faite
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
        final annonces =
            (snapshot.data ?? const <Announcement>[]).take(3).toList();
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
