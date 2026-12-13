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
  int? _versetLu;
  int _totalVersetsLus = 0;
  List<VersetBible> _versetsAudio = const [];
  int _indexAudio = 0;
  String _version = 'lsg1910';
  String _rechercheTexte = '';
  LivreBible? _livreChoisi;
  int _chapitreChoisi = 1;
  bool _modeRecherche = false;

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
    _lecteurAudio.arreter();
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
  Future<void> _basculerAudio(
    List<VersetBible> versets, {
    int depuis = 0,
  }) async {
    if (_lectureAudio) {
      await _arreterAudio();
      return;
    }
    if (versets.isEmpty) return;
    setState(() {
      _lectureAudio = true;
      _versetsAudio = versets;
      _totalVersetsLus = versets.length;
      _indexAudio = depuis.clamp(0, versets.length - 1);
    });
    _lireVersetAudio();
  }

  Future<void> _arreterAudio() async {
    if (!_lectureAudio && _versetLu == null) return;
    await _lecteurAudio.arreter();
    if (!mounted) return;
    setState(() {
      _lectureAudio = false;
      _versetLu = null;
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

  /// Sélecteur de livre : liste uniforme, une ligne par livre, nom
  /// entier et nombre de chapitres en seconde ligne fixe. Le
  /// testament n'est qu'un filtre de cette liste : il n'efface jamais
  /// le livre en cours de lecture.
  Future<void> _ouvrirSelecteurLivre(List<LivreBible> livres) async {
    var testament =
        _livreChoisi == null
            ? _testament
            : (_livreChoisi!.testament == 'nouveau' ? 1 : 0);
    final choix = await showDialog<LivreBible>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setStateDialog) => AlertDialog(
                  title: const Text('Livre'),
                  content: SizedBox(
                    width: double.maxFinite,
                    height: 400,
                    child: Column(
                      children: [
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(value: 0, label: Text('Ancien')),
                            ButtonSegment(value: 1, label: Text('Nouveau')),
                          ],
                          selected: {testament},
                          onSelectionChanged:
                              (s) => setStateDialog(() {
                                testament = s.first;
                              }),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView(
                            children:
                                _livresParTestament(livres, testament)
                                    .map(
                                      (livre) => ListTile(
                                        title: Text(livre.nom),
                                        subtitle: Text(
                                          '${livre.chapitres} chapitres',
                                        ),
                                        trailing:
                                            _livreChoisi?.code == livre.code
                                                ? const IconeLucide(
                                                  nom: 'check',
                                                )
                                                : null,
                                        onTap:
                                            () => Navigator.of(
                                              context,
                                            ).pop(livre),
                                      ),
                                    )
                                    .toList(),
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

  /// Sélecteur de chapitre : saisie du numéro, ou liste déroulante
  /// uniforme regroupée par dizaines. Aucune pastille étalée.
  Future<void> _ouvrirSelecteurChapitre() async {
    final livre = _livreChoisi;
    if (livre == null) return;
    final numeroController = TextEditingController(text: '$_chapitreChoisi');
    final choix = await showDialog<int>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('${livre.nom} : chapitre'),
            content: SizedBox(
              width: double.maxFinite,
              height: 400,
              child: Column(
                children: [
                  TextField(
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
                        (v) =>
                            Navigator.of(context).pop(int.tryParse(v.trim())),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed:
                          () => Navigator.of(
                            context,
                          ).pop(int.tryParse(numeroController.text.trim())),
                      child: const Text('Aller'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (
                          var debut = 1;
                          debut <= livre.chapitres;
                          debut += 10
                        ) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              'Chapitres $debut à '
                              '${(debut + 9).clamp(1, livre.chapitres)}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.texte,
                              ),
                            ),
                          ),
                          for (
                            var n = debut;
                            n < debut + 10 && n <= livre.chapitres;
                            n++
                          )
                            ListTile(
                              title: Text('Chapitre $n'),
                              trailing:
                                  _chapitreChoisi == n
                                      ? const IconeLucide(nom: 'check')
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
      key: _cleEchafaudage,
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
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
            children: [_carteReprendre(), _carteLecture()],
          ),
        ),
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

  /// Carte Lecture (maquette, écran 40) : un seul état de chargement
  /// pour le canon, recherche de passages à un seul métier, Livre et
  /// Chapitre côte à côte, texte dans la même carte.
  Widget _carteLecture() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: TitreListeEsc(titre: 'Bible')),
            FutureBuilder<List<VersionBible>>(
              future: _versionsFuture,
              builder: (context, snapshot) {
                final versions = snapshot.data ?? const <VersionBible>[];
                if (versions.isEmpty) return const SizedBox.shrink();
                return TextButton(
                  key: const Key('selecteur-version'),
                  onPressed: () => _ouvrirSelecteurVersion(versions),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _version == 'kjv' ? 'King James' : 'Louis Segond',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                      const IconeLucide(
                        nom: 'chevron-down',
                        taille: 16,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                    ],
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('outils-bible'),
              tooltip: 'Outils d’étude',
              onPressed: _ouvrirFeuilleOutils,
              icon: const IconeLucide(
                nom: 'sliders-horizontal',
                taille: 22,
                couleur: PaletteEsc.texte,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ChampRechercheEsc(
          key: const Key('recherche-passages'),
          controller: _rechercheTexteController,
          aide: 'Rechercher dans la Bible',
          onChanged: (v) => _rechercheTexte = v,
          onSubmitted: (_) => _lancerRechercheTexte(),
        ),
        const SizedBox(height: 12),
        if (_modeRecherche) _resultatsRecherche(),
        if (!_modeRecherche)
          FutureBuilder<List<LivreBible>>(
            future: _livresFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return EmptyState(
                  icone: const IconeLucide(nom: 'book-open', taille: 26),
                  message: 'Impossible de charger la Bible : ${snapshot.error}',
                );
              }
              final livres = snapshot.data ?? const <LivreBible>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _BoutonSelecteur(
                          key: const Key('selecteur-livre'),
                          libelle: 'Livre',
                          valeur: _livreChoisi?.nom ?? 'Choisir',
                          onTap: () => _ouvrirSelecteurLivre(livres),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _BoutonSelecteur(
                          key: const Key('selecteur-chapitre'),
                          libelle: 'Chapitre',
                          valeur:
                              _livreChoisi == null
                                  ? 'Choisir'
                                  : '$_chapitreChoisi / ${_livreChoisi!.chapitres}',
                          onTap:
                              _livreChoisi == null
                                  ? null
                                  : _ouvrirSelecteurChapitre,
                        ),
                      ),
                    ],
                  ),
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
          ),
      ],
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

  /// Outils rangés en feuille discrète, jamais de rangée nouée.
  /// Favoris, Concordance Strong, Dictionnaire, Personnages.
  /// École biblique reste une entrée séparée du Menu.
  void _ouvrirFeuilleOutils() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      isScrollControlled: true,
      builder:
          (feuilleContext) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(feuilleContext).size.height * 0.8,
              ),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 20),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
                    child: Text(
                      'Outils d’étude',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const TitreSectionEsc(titre: 'Mes favoris'),
                  _favoris(),
                  const TitreSectionEsc(titre: 'Étudier'),
                  LignePlateEsc(
                    icone: 'languages',
                    titre: 'Concordance Strong',
                    sousTitre: 'Lexique hébreu et grec',
                    onTap: () {
                      Navigator.of(feuilleContext).pop();
                      _ouvrirOutil(0);
                    },
                  ),
                  LignePlateEsc(
                    icone: 'book',
                    titre: 'Dictionnaire',
                    sousTitre: 'Articles du dictionnaire biblique',
                    onTap: () {
                      Navigator.of(feuilleContext).pop();
                      _ouvrirOutil(1);
                    },
                  ),
                  LignePlateEsc(
                    icone: 'users',
                    titre: 'Personnages',
                    sousTitre: 'Personnages de la Bible',
                    separateur: false,
                    onTap: () {
                      Navigator.of(feuilleContext).pop();
                      _ouvrirPersonnages();
                    },
                  ),
                ],
              ),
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

  /// Personnages : aucune liste fournie dans les données de
  /// l'application. État honnête, dictionnaire réel en secours.
  void _ouvrirPersonnages() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              appBar: AppBar(title: const Text('Personnages')),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
                children: [
                  const EtatVideEsc(
                    message:
                        'Aucune liste de personnages n’est fournie '
                        'dans l’application pour le moment.',
                  ),
                  const TitreSectionEsc(titre: 'Chercher un personnage'),
                  LignePlateEsc(
                    icone: 'book',
                    titre: 'Dictionnaire biblique',
                    sousTitre: 'Articles réels du dictionnaire',
                    separateur: false,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder:
                              (_) => DictionnaireScreen(
                                langue: _langueDictionnaire,
                              ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
      ),
    );
  }

  /// Titre du chapitre, précédent et suivant, grille des chapitres,
  /// puis texte. La grille garde Précédent et Suivant, elle ajoute
  /// le saut direct par numéro.
  Widget _lectureChapitre() {
    final livre = _livreChoisi!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _chapitre(),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _chapitreChoisi > 1 ? _chapitrePrecedent : null,
                icon: const IconeLucide(nom: 'chevron-left'),
                label: const Text('Précédent'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    _chapitreChoisi < livre.chapitres ? _chapitreSuivant : null,
                icon: const IconeLucide(nom: 'chevron-right'),
                label: const Text('Suivant'),
              ),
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
          return EmptyState(
            icone: const IconeLucide(nom: 'search', taille: 26),
            message: 'Recherche impossible : ${snapshot.error}',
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
              (r) => ListTile(
                title: Text(
                  r.texte,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  r.reference,
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const IconeLucide(nom: 'chevron-right'),
                onTap: () => _ouvrirResultat(r),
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
    final livre = _livreChoisi!;
    return FutureBuilder<ChapitreBible>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return EmptyState(
            icone: const IconeLucide(nom: 'book-open', taille: 26),
            message: 'Impossible de charger ce chapitre : ${snapshot.error}',
          );
        }
        final chapitre = snapshot.data;
        if (chapitre == null) {
          return const EmptyState(
            icone: IconeLucide(nom: 'book-open', taille: 26),
            message: 'Chapitre introuvable.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${livre.nom} — chapitre $_chapitreChoisi',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              _version == 'kjv' ? 'King James Version' : 'Louis Segond 1910',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child:
                  _lectureAudio
                      ? OutlinedButton.icon(
                        onPressed: () => _basculerAudio(chapitre.versets),
                        icon: const IconeLucide(nom: 'x'),
                        label: const Text('Arrêter'),
                      )
                      : FilledButton.icon(
                        onPressed: () => _basculerAudio(chapitre.versets),
                        icon: const IconeLucide(nom: 'circle-play'),
                        label: const Text('Écouter'),
                      ),
            ),
            if (_lectureAudio && _versetLu != null) ...[
              const SizedBox(height: 8),
              Text(
                'Verset $_versetLu sur $_totalVersetsLus',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
            const SizedBox(height: 16),
            ...chapitre.versets.map((v) {
              final surligne =
                  v.numero == _versetLu || v.numero == _versetSurligne;
              return InkWell(
                key: _cleVerset(v.numero),
                onTap: () => _menuVerset(v, chapitre.versets),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: surligne ? PaletteEsc.surface : PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        height: 1.5,
                        color: PaletteEsc.texte,
                      ),
                      children: [
                        TextSpan(
                          text: '${v.numero} ',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                        TextSpan(text: v.texte),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

/// Sélecteur compact, comme la maquette : libellé et valeur, bordure,
/// chevron. Hauteur et structure identiques pour Livre et Chapitre.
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: PaletteEsc.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(libelle, style: Theme.of(context).textTheme.bodySmall),
                  Text(
                    valeur,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color:
                          desactive
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : null,
                    ),
                  ),
                ],
              ),
            ),
            const IconeLucide(nom: 'chevron-down', taille: 16),
          ],
        ),
      ),
    );
  }
}

/// Bouton numéroté de la grille des chapitres : le chapitre en cours
/// est plein, les autres ont une bordure. Taille fixe, 44 px de large
/// minimum pour rester touchable.
