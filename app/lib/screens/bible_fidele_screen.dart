import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/bible.dart';
import '../services/api_service.dart';
import '../services/lecture_audio_bible.dart';
import '../services/preferences_locales.dart';
import '../services/verset_du_jour.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import 'concordance_screen.dart';
import 'dictionnaire_screen.dart';
import 'ecole_biblique_screen.dart';
import 'notes_predication_screen.dart';
import 'quiz_biblique_screen.dart';

/// Ma Bible (tranches P1 + T9, refonte design écran 40) : la carte
/// Lecture porte seule la lecture, le chapitre du jour est chargé
/// seul au départ (position mémorisée, sinon chapitre du verset du
/// jour, sinon Genèse 1). Recherche de passages à un seul métier,
/// sélecteurs Livre et Chapitre côte à côte, texte du chapitre dans
/// la même carte avec précédent et suivant. Strong et Dictionnaire
/// s'ouvrent en tiroir, sans quitter le chapitre. Le texte vient de
/// l'API (mode réel) ou des assets bundlés (mode démo) ; il n'est
/// jamais inventé.
class BibleFideleScreen extends StatefulWidget {
  const BibleFideleScreen({
    super.key,
    this.codeInitial,
    this.chapitreInitial,
    this.versetInitial,
    this.lecteurAudio,
  });

  /// Position demandée, par exemple depuis la recherche globale.
  /// Le chapitre s'ouvre et le verset est surligné.
  final String? codeInitial;
  final int? chapitreInitial;
  final int? versetInitial;

  /// Voix du téléphone, injectable en test. Aucune voix réelle
  /// n'est exigée par les tests.
  final LecteurAudioBible? lecteurAudio;

  @override
  State<BibleFideleScreen> createState() => _BibleFideleScreenState();
}

class _BibleFideleScreenState extends State<BibleFideleScreen>
    with SingleTickerProviderStateMixin {
  int _testament = 0; // 0 = Ancien, 1 = Nouveau (filtre du sélecteur seul)
  int? _versetSurligne;
  late final LecteurAudioBible _lecteurAudio;
  bool _lectureAudio = false;
  bool _pauseAudio = false;
  int? _versetLu;
  int _totalVersetsLus = 0;
  List<VersetBible> _versetsAudio = const [];
  int _indexAudio = 0;
  String _version = 'lsg1910';
  String _rechercheTexte = '';
  LivreBible? _livreChoisi;
  int _chapitreChoisi = 1;
  bool _modeRecherche = false;
  String? _outilActif;
  double _vitesseAudio = 1;
  List<VersetBible> _versetsChapitre = const [];

  /// Tiroir Outils d'étude (Concordance Strong, Dictionnaire) : il
  /// s'ouvre par-dessus le chapitre, sans quitter la lecture.
  final _cleEchafaudage = GlobalKey<ScaffoldState>();
  late final TabController _controleurOutils;

  final _rechercheTexteController = TextEditingController();
  final _defilement = ScrollController();
  final _cleTexte = GlobalKey();

  late Future<List<VersionBible>> _versionsFuture;
  late Future<List<LivreBible>> _livresFuture;
  Future<ChapitreBible>? _chapitreFuture;
  Future<List<ResultatRechercheBible>>? _resultatsFuture;
  late Future<VersetDuJour> _versetFuture;

  @override
  void initState() {
    super.initState();
    _controleurOutils = TabController(length: 2, vsync: this);
    _lecteurAudio = widget.lecteurAudio ?? VoixTelephoneBible();
    _versetSurligne = widget.versetInitial;
    final api = context.read<AppState>().api;
    _versionsFuture = api.getVersionsBible();
    _livresFuture = _chargerLivres();
    _versetFuture = chargerVersetDuJour(api, version: _version);
    // Chapitre chargé seul au départ : position mémorisée d'abord,
    // sinon chapitre du verset du jour, sinon Genèse 1. Plus
    // jamais « Aucun texte chargé ».
    _chargerChapitreInitial();
  }

  /// Chapitre initial : la position mémorisée quand elle existe,
  /// sinon le chapitre du verset du jour, sinon Genèse 1.
  Future<void> _chargerChapitreInitial() async {
    List<LivreBible> livres;
    try {
      livres = await _livresFuture;
    } catch (_) {
      return;
    }
    if (!mounted || livres.isEmpty) return;
    if (widget.codeInitial != null) {
      LivreBible? livreTrouve;
      for (final l in livres) {
        if (l.code == widget.codeInitial) livreTrouve = l;
      }
      if (livreTrouve != null) {
        final livre = livreTrouve;
        final chapitre = (widget.chapitreInitial ?? 1).clamp(
          1,
          livre.chapitres,
        );
        setState(() {
          _livreChoisi = livre;
          _chapitreChoisi = chapitre;
          _chapitreFuture = _api.getChapitreBible(
            code: livre.code,
            chapitre: chapitre,
            version: _version,
          );
        });
        _defilerVersVerset();
        return;
      }
    }
    final position = context.read<PreferencesLocales>().derniereLecture;
    if (position != null) {
      LivreBible? livreTrouve;
      for (final l in livres) {
        if (l.code == position.code) livreTrouve = l;
      }
      if (livreTrouve != null) {
        final livre = livreTrouve;
        final chapitre = position.chapitre.clamp(1, livre.chapitres);
        setState(() {
          _version = position.version;
          _livreChoisi = livre;
          _chapitreChoisi = chapitre;
          _chapitreFuture = _api.getChapitreBible(
            code: livre.code,
            chapitre: chapitre,
            version: _version,
          );
        });
        return;
      }
    }
    VersetDuJour? verset;
    try {
      verset = await _versetFuture;
    } catch (_) {
      verset = null;
    }
    if (!mounted) return;
    LivreBible? livreTrouve;
    if (verset != null) {
      for (final l in livres) {
        if (l.code == verset.code) livreTrouve = l;
      }
    }
    final livre = livreTrouve ?? livres.first;
    final chapitre =
        livreTrouve == null ? 1 : verset!.chapitre.clamp(1, livre.chapitres);
    setState(() {
      _livreChoisi = livre;
      _chapitreChoisi = chapitre;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: chapitre,
        version: _version,
      );
    });
    // Le chapitre par défaut (verset du jour ou Genèse 1) n'est
    // pas une position de lecture : « Reprendre ma lecture » reste
    // absente tant que rien n'a été lu, elle ne mémorise que les
    // chapitres ouverts par le fidèle.
  }

  Future<List<LivreBible>> _chargerLivres() =>
      context.read<AppState>().api.getLivresBible(version: _version);

  @override
  void dispose() {
    if (_lectureAudio || _pauseAudio) _lecteurAudio.arreter();
    _controleurOutils.dispose();
    _rechercheTexteController.dispose();
    _defilement.dispose();
    super.dispose();
  }

  ApiService get _api => context.read<AppState>().api;

  /// Mémorise la position de lecture en cours pour la carte
  /// « Reprendre ma lecture ». Sans livre ouvert, rien à mémoriser.
  void _memoriserLecture() {
    final livre = _livreChoisi;
    if (livre == null) return;
    context.read<PreferencesLocales>().definirLecture(
      code: livre.code,
      chapitre: _chapitreChoisi,
      version: _version,
    );
  }

  /// Changer de version garde le livre et le chapitre quand le canon
  /// est le même (les deux versions ont les 66 livres) : la position
  /// de lecture est conservée, seul le texte est rechargé.
  void _choisirVersion(String version) {
    if (version == _version) return;
    _arreterAudio();
    final code = _livreChoisi?.code;
    final chapitre = _chapitreChoisi;
    setState(() {
      _version = version;
      _livresFuture = _chargerLivres();
    });
    if (code == null) return;
    _livresFuture.then((livres) {
      if (!mounted) return;
      LivreBible? livreTrouve;
      for (final l in livres) {
        if (l.code == code) livreTrouve = l;
      }
      if (livreTrouve == null) return;
      final livre = livreTrouve;
      final chapitreGarde = chapitre.clamp(1, livre.chapitres);
      setState(() {
        _livreChoisi = livre;
        _chapitreChoisi = chapitreGarde;
        _chapitreFuture = _api.getChapitreBible(
          code: livre.code,
          chapitre: chapitreGarde,
          version: _version,
        );
      });
      _memoriserLecture();
      _defilerVersTexte();
    });
  }

  void _choisirLivre(LivreBible livre) {
    _arreterAudio();
    setState(() {
      _livreChoisi = livre;
      _chapitreChoisi = 1;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: 1,
        version: _version,
      );
    });
    _memoriserLecture();
    _defilerVersTexte();
  }

  void _choisirChapitre(int chapitre, {bool defiler = true}) {
    _arreterAudio();
    final livre = _livreChoisi;
    if (livre == null) return;
    final garde = chapitre.clamp(1, livre.chapitres);
    setState(() {
      _chapitreChoisi = garde;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: garde,
        version: _version,
      );
    });
    _memoriserLecture();
    // Précédent, Suivant et grille ne défilent pas : le membre est
    // déjà en train de lire ce passage, un défilement animé à chaque
    // changement avalerait le tap suivant. Le défilement reste pour
    // les choix par dialogue (livre, numéro de chapitre).
    if (defiler) _defilerVersTexte();
  }

  /// Reprendre la dernière position lue : la version mémorisée est
  /// restaurée avec le livre et le chapitre, puis le texte est
  /// rechargé dans cette version.
  Future<void> _reprendreLecture(PositionLecture position) async {
    setState(() {
      _version = position.version;
      _livresFuture = _chargerLivres();
    });
    final livres = await _livresFuture;
    if (!mounted) return;
    LivreBible? livreTrouve;
    for (final l in livres) {
      if (l.code == position.code) livreTrouve = l;
    }
    if (livreTrouve == null) return;
    final livre = livreTrouve;
    final chapitreGarde = position.chapitre.clamp(1, livre.chapitres);
    setState(() {
      _livreChoisi = livre;
      _chapitreChoisi = chapitreGarde;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: chapitreGarde,
        version: _version,
      );
    });
    _memoriserLecture();
    _defilerVersTexte();
  }

  void _defilerVersVerset() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final verset = _versetSurligne ?? _versetLu;
      if (verset == null || !mounted) return;
      final contexte = _clesVersets[verset]?.currentContext;
      if (contexte != null) {
        Scrollable.ensureVisible(
          contexte,
          duration: const Duration(milliseconds: 300),
          alignment: 0.2,
        );
      }
    });
  }

  final _clesVersets = <int, GlobalKey>{};

  GlobalKey _cleVerset(int numero) =>
      _clesVersets.putIfAbsent(numero, () => GlobalKey());

  /// Un seul bouton Écouter et Arrêter. La voix du téléphone lit
  /// le texte réel, verset par verset, avec suivi du verset lu.
  /// À la fin du chapitre, le chapitre suivant démarre seul.
  /// Bouton smart unique. Lecture, pause au verset courant,
  /// reprise au même verset. Arrêt séparé dans la pilule.
  Future<void> _basculerAudio(
    List<VersetBible> versets, {
    int depuis = 0,
  }) async {
    if (_lectureAudio) {
      await _lecteurAudio.arreter();
      if (!mounted) return;
      setState(() {
        _lectureAudio = false;
        _pauseAudio = true;
      });
      return;
    }
    if (_pauseAudio && _versetsAudio.isNotEmpty) {
      setState(() {
        _lectureAudio = true;
        _pauseAudio = false;
      });
      _lireVersetAudio();
      return;
    }
    if (versets.isEmpty) return;
    setState(() {
      _lectureAudio = true;
      _pauseAudio = false;
      _versetsAudio = versets;
      _totalVersetsLus = versets.length;
      _indexAudio = depuis.clamp(0, versets.length - 1);
    });
    _lireVersetAudio();
  }

  Future<void> _arreterAudio() async {
    if (!_lectureAudio && !_pauseAudio && _versetLu == null) return;
    await _lecteurAudio.arreter();
    if (!mounted) return;
    setState(() {
      _lectureAudio = false;
      _pauseAudio = false;
      _versetLu = null;
      _indexAudio = 0;
    });
  }

  void _lireVersetAudio() {
    if (!_lectureAudio || !mounted) return;
    if (_indexAudio >= _versetsAudio.length) {
      final livre = _livreChoisi;
      if (livre != null && _chapitreChoisi < livre.chapitres) {
        _chapitreSuivantAudio();
      } else {
        _arreterAudio();
      }
      return;
    }
    final verset = _versetsAudio[_indexAudio];
    setState(() {
      _versetLu = verset.numero;
      _versetSurligne = verset.numero;
    });
    _defilerVersVerset();
    _lecteurAudio.parler(
      verset.texte,
      vitesse: _vitesseAudio,
      langue: _version == 'kjv' ? 'en-US' : 'fr-FR',
      onFin: () {
        if (!_lectureAudio || !mounted) return;
        _indexAudio++;
        _lireVersetAudio();
      },
    );
  }

  Future<void> _chapitreSuivantAudio() async {
    final livre = _livreChoisi;
    if (livre == null) return;
    final suivant = _chapitreChoisi + 1;
    setState(() {
      _chapitreChoisi = suivant;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: suivant,
        version: _version,
      );
    });
    _memoriserLecture();
    try {
      final chapitre = await _chapitreFuture;
      if (!mounted || !_lectureAudio || chapitre == null) return;
      setState(() {
        _versetsAudio = chapitre.versets;
        _totalVersetsLus = chapitre.versets.length;
        _indexAudio = 0;
      });
      _lireVersetAudio();
    } catch (_) {
      await _arreterAudio();
    }
  }

  /// Toucher un verset : favori local, ou écoute depuis ce verset.
  Future<void> _menuVerset(
    VersetBible verset,
    List<VersetBible> versets,
  ) async {
    final livre = _livreChoisi;
    if (livre == null) return;
    final preferences = context.read<PreferencesLocales>();
    final favori = VersetFavori(
      code: livre.code,
      chapitre: _chapitreChoisi,
      verset: verset.numero,
      version: _version,
    );
    final estFavori = preferences.estFavori(favori);
    final choix = await showModalBottomSheet<String>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LigneRetour(onPressed: () => Navigator.of(ctx).pop()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Text(
                    '${livre.nom} $_chapitreChoisi:${verset.numero}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ListTile(
                  leading: const IconeLucide(nom: 'book-open'),
                  title: Text(
                    estFavori ? 'Retirer des favoris' : 'Ajouter aux favoris',
                  ),
                  onTap: () => Navigator.of(ctx).pop('favori'),
                ),
                ListTile(
                  leading: const IconeLucide(nom: 'circle-play'),
                  title: const Text('Écouter depuis ce verset'),
                  onTap: () => Navigator.of(ctx).pop('ecouter'),
                ),
              ],
            ),
          ),
    );
    if (!mounted) return;
    if (choix == 'favori') {
      final ajoute = await preferences.basculerFavori(favori);
      if (mounted) {
        showSuccess(
          context,
          ajoute ? 'Verset ajouté aux favoris.' : 'Favori retiré.',
        );
      }
    } else if (choix == 'ecouter') {
      await _arreterAudio();
      final index = versets.indexWhere((v) => v.numero == verset.numero);
      await _basculerAudio(versets, depuis: index < 0 ? 0 : index);
    }
  }

  /// Ouvre le tiroir Outils d'étude sur l'onglet demandé (0 :
  /// Concordance Strong, 1 : Dictionnaire), sans quitter le
  /// chapitre : le tiroir se referme sur la lecture en cours.
  void _ouvrirOutil(int onglet) {
    _controleurOutils.index = onglet;
    _cleEchafaudage.currentState?.openEndDrawer();
  }

  void _chapitrePrecedent() =>
      _choisirChapitre(_chapitreChoisi - 1, defiler: false);

  void _chapitreSuivant() =>
      _choisirChapitre(_chapitreChoisi + 1, defiler: false);

  void _defilerVersTexte() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final contexte = _cleTexte.currentContext;
      if (contexte != null && mounted) {
        Scrollable.ensureVisible(
          contexte,
          duration: const Duration(milliseconds: 300),
          alignment: 0.0,
        );
      }
    });
  }

  void _lancerRechercheTexte() {
    final q = _rechercheTexte.trim();
    if (q.length < 2) return;
    setState(() {
      _modeRecherche = true;
      _resultatsFuture = _api.rechercherBible(q, version: _version);
    });
  }

  /// Langue du dictionnaire : celle de la version choisie.
  String get _langueDictionnaire => _version == 'kjv' ? 'eng' : 'fra';

  Future<void> _ouvrirResultat(ResultatRechercheBible resultat) async {
    final livres = await _livresFuture;
    LivreBible? livre;
    for (final l in livres) {
      if (l.code == resultat.code) livre = l;
    }
    livre ??= LivreBible(
      code: resultat.code,
      nom: resultat.livre,
      testament: '',
      chapitres: 0,
    );
    if (!mounted) return;
    setState(() {
      _livreChoisi = livre;
      _chapitreChoisi = resultat.chapitre;
      _versetSurligne = resultat.verset;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: resultat.code,
        chapitre: resultat.chapitre,
        version: _version,
      );
    });
    _memoriserLecture();
    _defilerVersVerset();
  }

  List<LivreBible> _livresParTestament(List<LivreBible> livres, int testament) {
    final code = testament == 0 ? 'ancien' : 'nouveau';
    return livres.where((l) => l.testament == code).toList();
  }

  /// Sélecteur de livre, feuille basse maquette. Blanc, titre,
  /// filtre Ancien et Nouveau en pilules, liste plate des 66
  /// livres du testament choisi, coche bleue sur le livre lu.
  Future<void> _ouvrirSelecteurLivre(List<LivreBible> livres) async {
    var testament =
        _livreChoisi == null
            ? _testament
            : (_livreChoisi!.testament == 'nouveau' ? 1 : 0);
    final choix = await showModalBottomSheet<LivreBible>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setStateFeuille) => SafeArea(
                  child: SizedBox(
                    height: MediaQuery.of(context).size.height * 0.78,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                          child: Text(
                            'Livre',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              for (final (valeur, libelle) in const [
                                (0, 'Ancien'),
                                (1, 'Nouveau'),
                              ]) ...[
                                Expanded(
                                  child: _PiluleTestament(
                                    libelle: libelle,
                                    actif: testament == valeur,
                                    onTap:
                                        () => setStateFeuille(
                                          () => testament = valeur,
                                        ),
                                  ),
                                ),
                                if (valeur == 0) const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.only(bottom: 16),
                            children: [
                              for (final livre in _livresParTestament(
                                livres,
                                testament,
                              ))
                                ListTile(
                                  minTileHeight: 56,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  title: Text(
                                    livre.nom,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      fontWeight:
                                          _livreChoisi?.code == livre.code
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                      color: PaletteEsc.texte,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${livre.chapitres} chapitres',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      color: PaletteEsc.texteSecondaire,
                                    ),
                                  ),
                                  trailing:
                                      _livreChoisi?.code == livre.code
                                          ? const IconeLucide(
                                            nom: 'check',
                                            taille: 20,
                                            couleur: PaletteEsc.bleu,
                                          )
                                          : null,
                                  onTap: () => Navigator.of(context).pop(livre),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ),
    );
    if (choix != null) {
      setState(() => _testament = choix.testament == 'nouveau' ? 1 : 0);
      _choisirLivre(choix);
    }
  }

  /// Sélecteur de chapitre, feuille basse maquette. Saisie du
  /// numéro, bouton Aller bleu, liste plate par dizaines.
  Future<void> _ouvrirSelecteurChapitre() async {
    final livre = _livreChoisi;
    if (livre == null) return;
    final numeroController = TextEditingController(text: '$_chapitreChoisi');
    final choix = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (context) => SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.78,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Text(
                      '${livre.nom} : chapitre',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('numero-chapitre'),
                            controller: numeroController,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(fontSize: 16),
                            decoration: const InputDecoration(
                              labelText: 'Numéro du chapitre',
                              hintText: '1',
                            ),
                            textInputAction: TextInputAction.done,
                            onSubmitted:
                                (v) => Navigator.of(
                                  context,
                                ).pop(int.tryParse(v.trim())),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: PaletteEsc.bleu,
                            foregroundColor: PaletteEsc.blanc,
                            minimumSize: const Size(72, 48),
                          ),
                          onPressed:
                              () => Navigator.of(
                                context,
                              ).pop(int.tryParse(numeroController.text.trim())),
                          child: const Text('Aller'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        for (
                          var debut = 1;
                          debut <= livre.chapitres;
                          debut += 10
                        ) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                            child: Text(
                              'Chapitres $debut à '
                              '${(debut + 9).clamp(1, livre.chapitres)}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ),
                          for (
                            var n = debut;
                            n < debut + 10 && n <= livre.chapitres;
                            n++
                          )
                            ListTile(
                              minTileHeight: 52,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              title: Text(
                                'Chapitre $n',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 16,
                                  fontWeight:
                                      _chapitreChoisi == n
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                              trailing:
                                  _chapitreChoisi == n
                                      ? const IconeLucide(
                                        nom: 'check',
                                        taille: 20,
                                        couleur: PaletteEsc.bleu,
                                      )
                                      : null,
                              onTap: () => Navigator.of(context).pop(n),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
    if (choix != null) _choisirChapitre(choix);
  }

  @override
  Widget build(BuildContext context) {
    final largeurTiroir = math.min(
      420.0,
      MediaQuery.of(context).size.width * 0.92,
    );
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      key: _cleEchafaudage,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _piluleAudioFlottante(),
      endDrawer: Drawer(
        width: largeurTiroir,
        child: Column(
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: PaletteEsc.blanc),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Outils d’étude',
                  style: TextStyle(
                    color: PaletteEsc.texte,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            TabBar(
              controller: _controleurOutils,
              labelColor: PaletteEsc.texte,
              unselectedLabelColor: PaletteEsc.texteSecondaire,
              indicatorColor: PaletteEsc.texte,
              tabs: const [
                Tab(text: 'Concordance Strong'),
                Tab(text: 'Dictionnaire'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _controleurOutils,
                children: [
                  const ConcordanceScreen(avecBarre: false),
                  DictionnaireScreen(
                    langue: _langueDictionnaire,
                    avecBarre: false,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            controller: _defilement,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 176),
            children: [_carteReprendre(), _carteLecture()],
          ),
        ),
      ),
    );
  }

  /// Pilule audio flottante smart unique. Lecture et pause au
  /// même bouton, progression verset sur total, arrêt à droite
  /// seulement pendant lecture ou pause.
  Widget _piluleAudioFlottante() {
    final actif = _lectureAudio || _pauseAudio;
    final total = actif ? _totalVersetsLus : _versetsChapitre.length;
    final courant = _versetLu ?? 0;
    final progression = total <= 0 ? 0.0 : (courant / total).clamp(0.0, 1.0);
    final libelle =
        _lectureAudio
            ? 'Pause'
            : _pauseAudio
            ? 'Reprendre'
            : 'Écouter';
    return Container(
      key: const Key('audio-flottant-bible'),
      margin: const EdgeInsets.symmetric(horizontal: 14),
      constraints: const BoxConstraints(maxWidth: 560, minHeight: 68),
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuProfond,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: PaletteEsc.bleu.withValues(alpha: 0.32),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: libelle,
            child: Material(
              color: PaletteEsc.blanc,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('bouton-audio-bible'),
                customBorder: const CircleBorder(),
                onTap: () => _basculerAudio(_versetsChapitre),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: IconeLucide(
                      nom: _lectureAudio ? 'pause' : 'play',
                      taille: 24,
                      couleur: PaletteEsc.bleuProfond,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  libelle,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.blanc,
                  ),
                ),
                const SizedBox(height: 4),
                if (actif && total > 0) ...[
                  SizedBox(
                    width: 150,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progression,
                        minHeight: 5,
                        backgroundColor: Colors.white.withValues(alpha: 0.28),
                        valueColor: const AlwaysStoppedAnimation(
                          PaletteEsc.blanc,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Verset $courant sur $total',
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: PaletteEsc.blanc.withValues(alpha: 0.9),
                    ),
                  ),
                ] else if (total > 0)
                  Text(
                    '$total versets',
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: PaletteEsc.blanc.withValues(alpha: 0.9),
                    ),
                  ),
              ],
            ),
          ),
          if (actif) ...[
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Arrêter',
              child: Material(
                color: Colors.white.withValues(alpha: 0.16),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('arreter-audio-bible'),
                  customBorder: const CircleBorder(),
                  onTap: _arreterAudio,
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: IconeLucide(
                        nom: 'x',
                        taille: 20,
                        couleur: PaletteEsc.blanc,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Reprendre ma lecture : carte distincte de la Progression de
  /// l'École biblique, absente tant que rien n'a été lu. La
  /// progression est la position réelle dans le livre en cours
  /// (« Chapitre X sur N »), jamais un chiffre inventé : N vient
  /// du canon chargé, la carte disparaît si le livre est introuvable.
  Widget _carteReprendre() {
    return Consumer<PreferencesLocales>(
      builder: (context, preferences, _) {
        final position = preferences.derniereLecture;
        if (position == null) return const SizedBox.shrink();
        return FutureBuilder<List<LivreBible>>(
          future: _livresFuture,
          builder: (context, snapshot) {
            final livres = snapshot.data ?? const <LivreBible>[];
            LivreBible? livre;
            for (final l in livres) {
              if (l.code == position.code) livre = l;
            }
            if (livre == null) return const SizedBox.shrink();
            final chapitre = position.chapitre.clamp(1, livre.chapitres);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TitreSectionEsc(titre: 'Reprendre ma lecture'),
                LignePlateEsc(
                  icone: 'book-open',
                  titre:
                      '${livre.nom} — Chapitre $chapitre '
                      'sur ${livre.chapitres}',
                  sousTitre: 'Reprendre',
                  onTap: () => _reprendreLecture(position),
                  separateur: false,
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Bible, maquette exacte. Livre à gauche, Chapitre à droite,
  /// proportions 1,35 contre 1. Six outils en icônes, Recherche,
  /// Favoris, Plan, Strong, Dictionnaire, École biblique.
  /// Audio en pilule flottante smart unique, hors grille.
  /// libellés entiers jamais tronqués. Aucun titre,
  /// aucune recherche permanente, aucune écriture superflue.
  /// La référence du chapitre porte la version, toucher change.
  Widget _carteLecture() {
    return FutureBuilder<List<LivreBible>>(
      future: _livresFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const EmptyState(
            icone: IconeLucide(nom: 'book-open', taille: 26),
            message: 'Impossible de charger la Bible. Réessayez.',
          );
        }
        final livres = snapshot.data ?? const <LivreBible>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 135,
                  child: _BoutonSelecteur(
                    key: const Key('selecteur-livre'),
                    libelle: 'Livre',
                    valeur: _livreChoisi?.nom ?? 'Choisir',
                    onTap: () => _ouvrirSelecteurLivre(livres),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 100,
                  child: _BoutonSelecteur(
                    key: const Key('selecteur-chapitre'),
                    libelle: 'Chapitre',
                    valeur:
                        _livreChoisi == null ? 'Choisir' : '$_chapitreChoisi',
                    onTap:
                        _livreChoisi == null ? null : _ouvrirSelecteurChapitre,
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: 'Recherche',
                  child: Material(
                    color:
                        _outilActif == 'recherche'
                            ? PaletteEsc.bleu
                            : PaletteEsc.surface,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('outil-bible-recherche'),
                      customBorder: const CircleBorder(),
                      onTap:
                          () => setState(
                            () =>
                                _outilActif =
                                    _outilActif == 'recherche'
                                        ? null
                                        : 'recherche',
                          ),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Center(
                          child: IconeLucide(
                            nom: 'search',
                            taille: 22,
                            couleur:
                                _outilActif == 'recherche'
                                    ? PaletteEsc.blanc
                                    : PaletteEsc.bleu,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _outils(),
            if (_outilActif != null) ...[
              const SizedBox(height: 12),
              _panneauOutil(),
            ],
            const SizedBox(height: 12),
            Container(
              key: _cleTexte,
              child:
                  _livreChoisi == null
                      ? const Center(child: CircularProgressIndicator())
                      : _lectureChapitre(),
            ),
          ],
        );
      },
    );
  }

  Widget _outils() {
    Widget outil(
      String cle,
      String icone,
      String libelle,
      VoidCallback onTap, {
      bool actif = false,
    }) {
      return Expanded(
        child: Semantics(
          button: true,
          label: libelle,
          child: InkWell(
            key: Key('outil-bible-$cle'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: actif ? PaletteEsc.bleu : PaletteEsc.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: icone,
                        taille: 22,
                        couleur: actif ? PaletteEsc.blanc : PaletteEsc.bleu,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    void basculer(String cle) =>
        setState(() => _outilActif = _outilActif == cle ? null : cle);

    // Maquette §2 : une rangée, 5 icônes seules.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          outil(
            'audio',
            'headphones',
            'Audio',
            () => basculer('audio'),
            actif: _outilActif == 'audio',
          ),
          outil('dico', 'book', 'Dictionnaire', () => _ouvrirOutil(1)),
          outil(
            'ecole',
            'graduation-cap',
            'École',
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const EcoleBibliqueScreen(),
              ),
            ),
          ),
          outil(
            'quiz',
            'message-circle-question',
            'Quiz',
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const QuizBibliqueScreen(),
              ),
            ),
          ),
          outil(
            'notes',
            'note',
            'Notes',
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NotesPredicationScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panneauOutil() {
    final Widget contenu = switch (_outilActif) {
      'audio' => Row(
        children: [
          for (final v in const [0.75, 1.0, 1.25, 1.5]) ...[
            Expanded(
              child: Semantics(
                button: true,
                label: 'Vitesse $v',
                child: InkWell(
                  onTap: () => setState(() => _vitesseAudio = v),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                          _vitesseAudio == v
                              ? PaletteEsc.bleu
                              : PaletteEsc.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${v.toString().replaceAll('.', ',').replaceAll(',0', '')}×',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        color:
                            _vitesseAudio == v
                                ? PaletteEsc.blanc
                                : PaletteEsc.texte,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (v != 1.5) const SizedBox(width: 8),
          ],
        ],
      ),
      'recherche' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChampRechercheEsc(
            key: const Key('recherche-passages'),
            controller: _rechercheTexteController,
            aide: 'Rechercher',
            onChanged: (v) => _rechercheTexte = v,
            onSubmitted: (_) => _lancerRechercheTexte(),
          ),
          if (_modeRecherche) _resultatsRecherche(),
        ],
      ),
      'favoris' => _favoris(),
      'plan' => FutureBuilder(
        future: _api.getPlansLecture(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final plans = snapshot.data ?? const [];
          if (plans.isEmpty) {
            return const EtatVideEsc(
              message: 'Aucun plan de lecture publié par votre église.',
            );
          }
          return Column(
            children: [
              for (var i = 0; i < plans.length; i++)
                LignePlateEsc(
                  icone: 'calendar',
                  titre: plans[i].nom,
                  sousTitre:
                      plans[i].dureeJours == null
                          ? plans[i].description
                          : '${plans[i].dureeJours} jours',
                  separateur: i < plans.length - 1,
                ),
            ],
          );
        },
      ),
      _ => const SizedBox.shrink(),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: contenu,
    );
  }

  /// Version discrète en haut, feuille de choix sobre. Louis
  /// Segond en français, King James en anglais, choix manuel gardé.
  void _ouvrirSelecteurVersion(List<VersionBible> versions) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      builder:
          (feuilleContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Version',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                for (final version in versions)
                  ListTile(
                    title: Text(version.nom),
                    trailing:
                        version.id == _version
                            ? const IconeLucide(
                              nom: 'check',
                              taille: 20,
                              couleur: PaletteEsc.bleu,
                            )
                            : null,
                    onTap: () {
                      Navigator.of(feuilleContext).pop();
                      _choisirVersion(version.id);
                    },
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
  }

  /// Favoris locaux, lignes plates. Le texte se relit dans le
  /// chapitre réel, rien n'est copié ni inventé.
  Widget _favoris() {
    return Consumer<PreferencesLocales>(
      builder: (context, preferences, _) {
        final favoris = preferences.favorisBible;
        if (favoris.isEmpty) {
          return const EtatVideEsc(
            message:
                'Aucun verset favori. Touchez un verset pour '
                'l’ajouter.',
          );
        }
        return FutureBuilder<List<LivreBible>>(
          future: _livresFuture,
          builder: (context, snapshot) {
            final livres = snapshot.data ?? const <LivreBible>[];
            String nomLivre(String code) {
              for (final l in livres) {
                if (l.code == code) return l.nom;
              }
              return code;
            }

            return Column(
              children: [
                for (var i = 0; i < favoris.length; i++)
                  LignePlateEsc(
                    icone: 'book-open',
                    titre:
                        '${nomLivre(favoris[i].code)} '
                        '${favoris[i].chapitre}:${favoris[i].verset}',
                    sousTitre:
                        favoris[i].version == 'kjv'
                            ? 'King James Version'
                            : 'Louis Segond 1910',
                    separateur: i < favoris.length - 1,
                    onTap: () => _ouvrirFavori(favoris[i]),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _ouvrirFavori(VersetFavori favori) async {
    await _arreterAudio();
    if (favori.version != _version) {
      setState(() {
        _version = favori.version;
        _livresFuture = _chargerLivres();
      });
    }
    final livres = await _livresFuture;
    if (!mounted) return;
    LivreBible? livreTrouve;
    for (final l in livres) {
      if (l.code == favori.code) livreTrouve = l;
    }
    if (livreTrouve == null) return;
    final livre = livreTrouve;
    final chapitre = favori.chapitre.clamp(1, livre.chapitres);
    setState(() {
      _livreChoisi = livre;
      _chapitreChoisi = chapitre;
      _versetSurligne = favori.verset;
      _modeRecherche = false;
      _chapitreFuture = _api.getChapitreBible(
        code: livre.code,
        chapitre: chapitre,
        version: _version,
      );
    });
    _memoriserLecture();
    _defilerVersVerset();
  }

  /// Texte, puis Précédent et Suivant en mots seuls, aucune
  /// flèche, pilules blanches aux deux bouts, touche 44.
  Widget _lectureChapitre() {
    final livre = _livreChoisi!;
    Widget nav(String mot, VoidCallback? onTap, Key cle) {
      return Material(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: cle,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              mot,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color:
                    onTap == null
                        ? PaletteEsc.texteSecondaire.withValues(alpha: 0.45)
                        : PaletteEsc.bleu,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _chapitre(),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            nav(
              'Précédent',
              _chapitreChoisi > 1 ? _chapitrePrecedent : null,
              const Key('chapitre-precedent'),
            ),
            nav(
              'Suivant',
              _chapitreChoisi < livre.chapitres ? _chapitreSuivant : null,
              const Key('chapitre-suivant'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _resultatsRecherche() {
    return FutureBuilder<List<ResultatRechercheBible>>(
      future: _resultatsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const EmptyState(
            icone: IconeLucide(nom: 'search', taille: 26),
            message: 'Recherche impossible. Réessayez.',
          );
        }
        final resultats = snapshot.data ?? [];
        if (resultats.isEmpty) {
          return const EmptyState(
            icone: IconeLucide(nom: 'search', taille: 26),
            message: 'Aucun passage trouvé.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: SectionTitle(
                    title: '${resultats.length} passage(s) trouvé(s)',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _modeRecherche = false),
                  child: const Text('Retour à la lecture'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...resultats.map(
              (r) => Material(
                type: MaterialType.transparency,
                child: ListTile(
                  title: Text(
                    r.texte,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    r.reference,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  onTap: () => _ouvrirResultat(r),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _chapitre() {
    final future = _chapitreFuture;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<ChapitreBible>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const EmptyState(
            icone: IconeLucide(nom: 'book-open', taille: 26),
            message: 'Impossible de charger ce chapitre. Réessayez.',
          );
        }
        final chapitre = snapshot.data;
        if (chapitre == null) {
          return const EmptyState(
            icone: IconeLucide(nom: 'book-open', taille: 26),
            message: 'Chapitre introuvable.',
          );
        }
        _versetsChapitre = chapitre.versets;
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: const Key('selecteur-version'),
                onTap: () async {
                  final versions = await _versionsFuture;
                  if (mounted && versions.isNotEmpty) {
                    _ouvrirSelecteurVersion(versions);
                  }
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _version == 'kjv'
                        ? 'King James Version'
                        : 'Louis Segond 1910',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
              ),
              ...chapitre.versets.map((v) {
                final surligne =
                    v.numero == _versetLu || v.numero == _versetSurligne;
                return InkWell(
                  key: _cleVerset(v.numero),
                  onTap: () => _menuVerset(v, chapitre.versets),
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: surligne ? PaletteEsc.surface : PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              '${v.numero}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.bleu,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            v.texte,
                            style: const TextStyle(
                              fontFamily: 'Georgia',
                              fontSize: 17.5,
                              height: 1.65,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

/// Pilule de testament, feuille du sélecteur de livre.
/// Actif bleu texte blanc, sinon surface, touche 44.
class _PiluleTestament extends StatelessWidget {
  final String libelle;
  final bool actif;
  final VoidCallback onTap;

  const _PiluleTestament({
    required this.libelle,
    required this.actif,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: actif ? PaletteEsc.bleu : PaletteEsc.surface,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: Text(
            libelle,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: actif ? PaletteEsc.blanc : PaletteEsc.texte,
            ),
          ),
        ),
      ),
    );
  }
}

/// Sélecteur Bible, maquette exacte. Blanc, rayon 14,
/// hauteur 58, libellé majuscules 11, valeur 16,5 gras,
/// aucun chevron. Livre à gauche, Chapitre à droite.
class _BoutonSelecteur extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback? onTap;

  const _BoutonSelecteur({
    super.key,
    required this.libelle,
    required this.valeur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final desactive = onTap == null;
    return Material(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PaletteEsc.bordure),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                libelle.toUpperCase(),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.7,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              Text(
                valeur,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color:
                      desactive ? PaletteEsc.texteSecondaire : PaletteEsc.texte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton numéroté de la grille des chapitres : le chapitre en cours
/// est plein, les autres ont une bordure. Taille fixe, 44 px de large
/// minimum pour rester touchable.
