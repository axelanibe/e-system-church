import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/composants.dart';
import '../maquette/cultes_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../models/corrections.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/presences.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/membres_esc.dart';
import 'cultes_screen.dart';
import 'qr_scan_screen.dart';

/// Présences, segment de Cultes, maquette exacte.
/// Filtre déroulant Filtrer, Tous, Présents, Absents,
/// recherche Rechercher une présence dans le filtre.
/// Choix du culte, prochain par défaut. Membres réels,
/// avatar, nom une ligne, état, crayon admin, interrupteur
/// 52 par 32 bleu actif. Scanner principal collé au dessus
/// de la pilule, scanner existant, file hors ligne gardée
/// dans le scanner. Aucun chiffre, aucun matricule,
/// aucune recherche hors filtre.
class ContenuPresences extends StatefulWidget {
  const ContenuPresences({super.key, this.demandeScanner});

  /// Série scanner demandée depuis Accueil ou en-tête.
  /// Culte du jour choisi, caméra ouverte ensuite.
  final ValueNotifier<int>? demandeScanner;

  @override
  State<ContenuPresences> createState() => _ContenuPresencesState();
}

class _ContenuPresencesState extends State<ContenuPresences> {
  String _filtre = 'tous';
  String? _culteId;
  bool _chargement = true;
  String? _erreur;
  List<Culte> _cultes = const [];
  List<Member> _membres = const [];
  Map<String, Presence> _presences = const {};
  final Set<String> _enCours = {};
  final _recherche = TextEditingController();
  String _requete = '';
  int _scannerTraite = 0;
  bool _scannerEnAttente = false;

  bool get _peutPointer {
    final state = context.read<AppState>();
    return !state.lectureSeule &&
        (state.isAdmin ||
            state.role == 'responsable_culte' ||
            state.role == 'accueil_culte');
  }

  @override
  void initState() {
    super.initState();
    widget.demandeScanner?.addListener(_appliquerScanner);
    _charger();
  }

  @override
  void dispose() {
    widget.demandeScanner?.removeListener(_appliquerScanner);
    _recherche.dispose();
    super.dispose();
  }

  /// Prochain culte futur, sinon dernier passé, sinon aucun.
  Culte? _culteParDefaut(List<Culte> cultes) {
    if (cultes.isEmpty) return null;
    final maintenant = maintenantMural();
    for (final culte in cultes) {
      final date = dateMuraleCulte(culte.dateHeure);
      if (date != null && !date.isBefore(maintenant)) return culte;
    }
    return cultes.last;
  }

  Future<void> _charger() async {
    final api = context.read<AppState>().api;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final cultes = await api.getCultes();
      final membres = await chargerTousMembres(api);
      if (!mounted) return;
      final tries = [...cultes]..sort((a, b) {
        final da = dateMuraleCulte(a.dateHeure);
        final db = dateMuraleCulte(b.dateHeure);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
      membres.sort((a, b) => a.fullName.compareTo(b.fullName));
      final garde =
          _culteId != null && tries.any((c) => c.id == _culteId)
              ? _culteId
              : _culteParDefaut(tries)?.id;
      setState(() {
        _cultes = tries;
        _membres = membres;
        _culteId = garde;
      });
      await _chargerPresences();
      if (!mounted) return;
      setState(() => _chargement = false);
      if (_scannerEnAttente) {
        _scannerEnAttente = false;
        await _ouvrirScannerDemande();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  Future<void> _chargerPresences() async {
    final culteId = _culteId;
    if (culteId == null) {
      if (mounted) setState(() => _presences = const {});
      return;
    }
    final presences = await context.read<AppState>().api.getPresences(
      culteId: culteId,
    );
    if (!mounted || _culteId != culteId) return;
    setState(() {
      _presences = {for (final p in presences) p.memberId: p};
    });
  }

  Future<void> _choisirCulte(String? culteId) async {
    setState(() {
      _culteId = culteId;
      _presences = const {};
    });
    try {
      await _chargerPresences();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _appliquerScanner() async {
    final serie = widget.demandeScanner?.value ?? 0;
    if (serie == 0 || serie == _scannerTraite || !mounted) return;
    _scannerTraite = serie;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Ouverture du scanner…'),
        duration: Duration(seconds: 2),
      ),
    );
    if (_chargement) {
      _scannerEnAttente = true;
      return;
    }
    await _ouvrirScannerDemande();
  }

  Future<void> _ouvrirScannerDemande() async {
    if (!mounted) return;
    final maintenant = maintenantMural();
    Culte? culteDuJour;
    for (final culte in _cultes) {
      final date = dateMuraleCulte(culte.dateHeure);
      if (date != null &&
          date.year == maintenant.year &&
          date.month == maintenant.month &&
          date.day == maintenant.day) {
        culteDuJour = culte;
        break;
      }
    }
    if (culteDuJour == null) {
      await _feuilleSansCulte();
      return;
    }
    if (_culteId != culteDuJour.id) await _choisirCulte(culteDuJour.id);
    if (mounted) await _scanner();
  }

  Future<void> _feuilleSansCulte() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Scanner',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EtatVideMaquette(
                message: 'Choisissez le culte à pointer.',
                compact: true,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop('creer'),
                style: FilledButton.styleFrom(
                  backgroundColor: PaletteEsc.bleu,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Créer un culte'),
              ),
              for (final culte in _cultes) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed:
                      () => Navigator.of(sheetContext).pop('culte:${culte.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'Choisir, ${dateCourteCulte(dateMuraleCulte(culte.dateHeure))} '
                    '${horaireCulte(culte)}',
                  ),
                ),
              ],
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'creer') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const FormulaireCulteScreen()),
      );
      if (mounted) await _charger();
    } else if (choix.startsWith('culte:')) {
      await _choisirCulte(choix.substring(6));
      if (mounted) await _scanner();
    }
  }

  Future<void> _scanner() async {
    if (!_peutPointer) {
      showApiError(context, 'Scan réservé accueil et responsables.');
      return;
    }
    if (_culteId == null) {
      await _feuilleSansCulte();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => QrScanScreen(culteId: _culteId!),
      ),
    );
    if (!mounted) return;
    try {
      await _chargerPresences();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _basculer(Member membre) async {
    if (!_peutPointer || _culteId == null || _enCours.contains(membre.id)) {
      return;
    }
    final presence = _presences[membre.id];
    setState(() => _enCours.add(membre.id));
    try {
      final api = context.read<AppState>().api;
      if (presence != null && presence.statut == 'present') {
        await api.retirerPresence(presence.id);
        if (!mounted) return;
        setState(() {
          _presences = {..._presences}..remove(membre.id);
        });
      } else {
        final creee = await api.pointerPresence(
          memberId: membre.id,
          culteId: _culteId,
          statut: 'present',
          mode: 'manuel',
        );
        if (!mounted) return;
        setState(() {
          _presences = {..._presences, membre.id: creee};
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409) {
        showApiError(context, 'Déjà pointé');
        try {
          await _chargerPresences();
        } catch (_) {
          // Le message Déjà pointé reste affiché.
        }
      } else {
        showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours.remove(membre.id));
    }
  }

  Future<void> _actionsPresence(Member membre, Presence presence) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: membre.fullName,
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'pencil',
                titre: 'Corriger',
                onTap: () => Navigator.of(sheetContext).pop('corriger'),
              ),
              LigneMaquette(
                icone: 'clock',
                titre: 'Historique',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('historique'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'corriger') {
      final fait = await ouvrirCorrectionErreur(
        context,
        entite: EntiteCorrection.presence,
        id: presence.id,
        titre: 'Corriger la présence',
        champs: [
          ChampCorrection(
            cle: 'statut',
            label: 'Statut',
            valeur: presence.statut,
            choix: const {
              'present': 'Présent',
              'absent': 'Absent',
              'excuse': 'Excusé',
            },
          ),
          ChampCorrection(
            cle: 'mode',
            label: 'Mode de pointage',
            valeur: presence.mode,
            choix: const {
              'manuel': 'Manuel',
              'liste': 'Liste',
              'scan_qr': 'Scan QR',
            },
          ),
        ],
      );
      if (fait && mounted) {
        try {
          await _chargerPresences();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      }
    } else if (choix == 'historique') {
      await ouvrirHistoriqueCorrection(
        context,
        entite: EntiteCorrection.presence,
        id: presence.id,
        titre: 'Historique de la présence',
      );
    }
  }

  List<Member> get _membresFiltres {
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    return _membres.where((membre) {
      if (requete.isNotEmpty &&
          !normaliserSansAccentsMaquette(
            '${membre.fullName} ${membre.matricule}',
          ).contains(requete)) {
        return false;
      }
      final statut = _presences[membre.id]?.statut;
      return switch (_filtre) {
        'present' => statut == 'present',
        'absent' => statut == 'absent',
        'non_pointe' => statut == null,
        _ => true,
      };
    }).toList();
  }

  int _compteStatut(String? statut) =>
      _membres.where((m) => _presences[m.id]?.statut == statut).length;

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final peutPointer = _peutPointer;
    final bas = MediaQuery.of(context).padding.bottom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RechercheMaquette(
                controller: _recherche,
                libelleAccessible: 'Rechercher une présence',
                onChanged: (v) => setState(() => _requete = v),
              ),
              const SizedBox(height: 10),
              CartesChiffresCompactes(
                chiffres: [
                  ChiffreCompact(
                    valeur: '${_compteStatut('present')}',
                    libelle: 'Présents',
                    icone: 'check',
                    actif: _filtre == 'present',
                    onTap: () => setState(() => _filtre = 'present'),
                  ),
                  ChiffreCompact(
                    valeur: '${_compteStatut('absent')}',
                    libelle: 'Absents',
                    icone: 'x',
                    actif: _filtre == 'absent',
                    onTap: () => setState(() => _filtre = 'absent'),
                  ),
                  ChiffreCompact(
                    valeur: '${_compteStatut(null)}',
                    libelle: 'Restants',
                    icone: 'clock',
                    actif: _filtre == 'non_pointe',
                    onTap: () => setState(() => _filtre = 'non_pointe'),
                  ),
                  ChiffreCompact(
                    valeur: '${_membres.length}',
                    libelle: 'Total',
                    icone: 'users',
                    actif: _filtre == 'tous',
                    onTap: () => setState(() => _filtre = 'tous'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_cultes.isNotEmpty)
                PaireFiltresDeroulantsMaquette<String, String?>(
                  premier: DescripteurFiltreMaquette<String>(
                    libelle: 'Filtrer',
                    hintRecherche: 'Rechercher un filtre',
                    valeur: _filtre,
                    valeurParDefaut: 'tous',
                    options: const [
                      OptionFiltreMaquette<String>(
                        valeur: 'present',
                        libelle: 'Présents',
                      ),
                      OptionFiltreMaquette<String>(
                        valeur: 'absent',
                        libelle: 'Absents',
                      ),
                      OptionFiltreMaquette<String>(
                        valeur: 'non_pointe',
                        libelle: 'Restants',
                      ),
                    ],
                    onChanged: (v) => setState(() => _filtre = v),
                  ),
                  second: DescripteurFiltreMaquette<String?>(
                    libelle: 'Culte',
                    hintRecherche: 'Rechercher un culte',
                    valeur: _culteId,
                    valeurParDefaut: _culteParDefaut(_cultes)?.id,
                    options: [
                      for (final culte in _cultes)
                        OptionFiltreMaquette<String?>(
                          valeur: culte.id,
                          libelle:
                              '${dateCourteCulte(dateMuraleCulte(culte.dateHeure))} '
                              '${horaireCulte(culte)}',
                        ),
                    ],
                    onChanged: _choisirCulte,
                  ),
                )
              else
                FiltreDeroulantMaquette<String>(
                  descripteur: DescripteurFiltreMaquette<String>(
                    libelle: 'Filtrer',
                    hintRecherche: 'Rechercher un filtre',
                    valeur: _filtre,
                    valeurParDefaut: 'tous',
                    options: const [
                      OptionFiltreMaquette<String>(
                        valeur: 'present',
                        libelle: 'Présents',
                      ),
                      OptionFiltreMaquette<String>(
                        valeur: 'absent',
                        libelle: 'Absents',
                      ),
                      OptionFiltreMaquette<String>(
                        valeur: 'non_pointe',
                        libelle: 'Restants',
                      ),
                    ],
                    onChanged: (v) => setState(() => _filtre = v),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _liste(peutPointer)),
        if (peutPointer)
          Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, bas + 92),
            child: Center(
              child: BoutonSmartCompact(
                icone: 'scan-line',
                libelle: 'Scanner',
                onTap: _scanner,
              ),
            ),
          ),
      ],
    );
  }

  Widget _liste(bool peutPointer) {
    if (_chargement) return const AppLoading();
    if (_erreur != null) {
      return AppError(message: _erreur!, onRetry: _charger);
    }
    if (_culteId == null) {
      return const EtatVideMaquette(message: 'Aucun culte planifié.');
    }
    final membres = _membresFiltres;
    if (membres.isEmpty) {
      return RefreshIndicator(
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: const [EtatVideMaquette(message: 'Aucun membre')],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        itemCount: membres.length,
        itemBuilder: (context, index) {
          return _ligneMembre(
            membres[index],
            peutPointer: peutPointer,
            premier: index == 0,
            dernier: index == membres.length - 1,
          );
        },
      ),
    );
  }

  Widget _ligneMembre(
    Member membre, {
    required bool peutPointer,
    required bool premier,
    required bool dernier,
  }) {
    final presence = _presences[membre.id];
    final statut = presence?.statut;
    final etat = switch (statut) {
      'present' => 'Présent',
      'absent' => 'Absent',
      'excuse' => 'Excusé',
      _ => null,
    };
    final actif = statut == 'present';
    final rayon = BorderRadius.vertical(
      top: premier ? const Radius.circular(16) : Radius.zero,
      bottom: dernier ? const Radius.circular(16) : Radius.zero,
    );
    return Container(
      decoration: BoxDecoration(color: PaletteEsc.blanc, borderRadius: rayon),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                AvatarMembreEsc(membre: membre, rayon: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MaquetteNomUneLigne(
                        texte: membre.fullName,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          height: 1.28,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      if (etat != null)
                        Text(
                          etat,
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            height: 1.28,
                            color:
                                statut == 'absent'
                                    ? couleurAbsent
                                    : PaletteEsc.texteSecondaire,
                            fontWeight:
                                statut == 'absent'
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
                if (peutPointer && presence != null)
                  BoutonSurplusCompact(
                    tooltip: 'Plus d’actions, ${membre.fullName}',
                    fondSurface: true,
                    onTap: () => _actionsPresence(membre, presence),
                  ),
                if (peutPointer)
                  InterrupteurPresence(
                    actif: actif,
                    enabled: !_enCours.contains(membre.id),
                    libelle:
                        actif
                            ? 'Retirer la présence de ${membre.fullName}'
                            : 'Pointer ${membre.fullName}',
                    onTap: () => _basculer(membre),
                  ),
              ],
            ),
          ),
          if (!dernier)
            const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
        ],
      ),
    );
  }
}
