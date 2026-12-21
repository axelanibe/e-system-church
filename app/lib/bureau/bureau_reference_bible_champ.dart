import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/bible_hors_ligne_service.dart';
import 'bureau_projection_modele.dart';

/// Champ référence Bible intelligent, partagé régie, mélangeur,
/// recherche globale et Prédication.
///
/// Frappe libre, aucun clic requis. « 1 J » propose « 1 Jean »,
/// espace ou Entrée complète le livre. Référence complète
/// reconnue dans tous les formats usuels, canonisée et
/// signalée automatiquement après une courte pause.
/// Ambiguïté affichée sans bloquer la saisie.
class BureauChampReferenceBible extends StatefulWidget {
  const BureauChampReferenceBible({
    super.key,
    required this.controller,
    this.labelText,
    this.hintText,
    this.livres,
    this.anglais = false,
    this.autofocus = false,
    this.prefixIcon,
    this.onChanged,
    this.onSubmitted,
    this.onReferenceComplete,
    this.textFieldKey,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? hintText;

  /// Livres de la version choisie. Null, français et anglais
  /// chargés hors ligne, langue explicite reconnue.
  final List<BureauLivreReference>? livres;
  final bool anglais;
  final bool autofocus;
  final Widget? prefixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Référence complète et nette, saisie canonique transmise.
  /// Régie affiche alors le texte en aperçu automatiquement.
  final ValueChanged<String>? onReferenceComplete;
  final Key? textFieldKey;

  @override
  State<BureauChampReferenceBible> createState() =>
      _BureauChampReferenceBibleState();
}

class _BureauChampReferenceBibleState extends State<BureauChampReferenceBible> {
  final _focus = FocusNode();
  List<BureauLivreReference> _livresFr = const [];
  List<BureauLivreReference> _livresEn = const [];
  List<BureauSuggestionReference> _suggestions = const [];
  BureauCompletionReference? _completion;
  int _active = 0;
  Timer? _delai;
  String _precedent = '';
  String _derniereComplete = '';

  bool get _anglaisAffiche =>
      widget.livres != null ? widget.anglais : _completionAnglais;

  bool _completionAnglais = false;

  List<BureauLivreReference> get _livresChoisis {
    if (widget.livres != null) return widget.livres!;
    return _completionAnglais ? _livresEn : _livresFr;
  }

  @override
  void initState() {
    super.initState();
    _precedent = widget.controller.text;
    HardwareKeyboard.instance.addHandler(_clavier);
    if (widget.livres == null) {
      unawaited(_chargerLivres());
    } else if (widget.controller.text.trim().isNotEmpty) {
      _analyser(widget.controller.text, automatique: false);
    }
  }

  @override
  void didUpdateWidget(BureauChampReferenceBible ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.livres != widget.livres &&
        widget.controller.text.trim().isNotEmpty) {
      _analyser(widget.controller.text, automatique: false);
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_clavier);
    _delai?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _chargerLivres() async {
    try {
      final bible = BibleHorsLigneService();
      final fr = await bible.getLivresBible();
      final en = await bible.getLivresBible(version: 'kjv');
      if (!mounted) return;
      setState(() {
        _livresFr = [
          for (final l in fr) BureauLivreReference(l.code, l.nomCourt, l.nom),
        ];
        _livresEn = [
          for (final l in en) BureauLivreReference(l.code, l.nomCourt, l.nom),
        ];
      });
      if (widget.controller.text.trim().isNotEmpty) {
        _analyser(widget.controller.text, automatique: false);
      }
    } catch (_) {
      // Bible hors ligne indisponible, saisie libre gardée.
    }
  }

  bool _sembleAnglais(String saisie) {
    final texte = normaliserProjection(saisie);
    return RegExp(
      r'\b(john|genesis|exodus|leviticus|numbers|deuteronomy|joshua|judges|'
      r'samuel|kings|chronicles|ezra|nehemiah|esther|psalms?|proverbs|'
      r'ecclesiastes|isaiah|jeremiah|lamentations|ezekiel|hosea|obadiah|'
      r'jonah|micah|nahum|habakkuk|zephaniah|haggai|zechariah|malachi|'
      r'matthew|mark|luke|acts|romans|corinthians|galatians|ephesians|'
      r'philippians|colossians|thessalonians|timothy|titus|philemon|'
      r'hebrews|james|peter|revelation|chapter|verses?)\b',
    ).hasMatch(texte);
  }

  BureauCompletionReference? _completionPour(String saisie) {
    if (widget.livres != null) {
      return completionReference(saisie, widget.livres!);
    }
    final fr = completionReference(saisie, _livresFr);
    final en = completionReference(saisie, _livresEn);
    if (_sembleAnglais(saisie) && en != null) {
      _completionAnglais = true;
      return en;
    }
    if (fr != null && fr.ambigu && en != null && !en.ambigu) {
      _completionAnglais = true;
      return en;
    }
    _completionAnglais = false;
    return fr;
  }

  List<BureauSuggestionReference> _suggestionsPour(String saisie) {
    if (widget.livres != null) {
      return suggestionsReferences(saisie, widget.livres!);
    }
    return suggestionsReferences(saisie, _livresChoisis);
  }

  void _poserTexte(String texte) {
    widget.controller.value = TextEditingValue(
      text: texte,
      selection: TextSelection.collapsed(offset: texte.length),
    );
    _precedent = texte;
  }

  void _planifierComplete(String saisie) {
    if (widget.onReferenceComplete == null) return;
    if (saisie == _derniereComplete) return;
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      if (widget.controller.text.trim() != saisie.trim()) return;
      _derniereComplete = saisie;
      widget.onReferenceComplete!(saisie);
    });
  }

  void _analyser(String saisie, {required bool automatique}) {
    final completion = _completionPour(saisie);
    var texte = saisie;
    final curseurFin =
        widget.controller.selection.baseOffset >= saisie.trimRight().length;
    final espaceValide =
        automatique &&
        saisie.endsWith(' ') &&
        saisie.length > _precedent.length &&
        completion != null &&
        !completion.complete &&
        !completion.ambigu;
    if (espaceValide) {
      texte = completion.suggestion.saisie;
      _poserTexte(texte);
    } else if (automatique &&
        completion != null &&
        completion.complete &&
        !completion.ambigu &&
        curseurFin &&
        saisie.trim() != completion.suggestion.saisie.trim()) {
      texte = completion.suggestion.saisie;
      _poserTexte(texte);
    } else {
      _precedent = saisie;
    }
    final completionFinale =
        texte == saisie ? completion : _completionPour(texte);
    if (!mounted) return;
    setState(() {
      _completion = completionFinale;
      _suggestions =
          completionFinale != null &&
                  completionFinale.complete &&
                  !completionFinale.ambigu
              ? const []
              : _suggestionsPour(texte);
      _active = 0;
    });
    if (completionFinale != null &&
        completionFinale.complete &&
        !completionFinale.ambigu) {
      _planifierComplete(completionFinale.suggestion.saisie);
    } else {
      _delai?.cancel();
      if (completionFinale == null || !completionFinale.complete) {
        _derniereComplete = '';
      }
    }
    widget.onChanged?.call(texte);
  }

  void _appliquer(BureauSuggestionReference suggestion) {
    _poserTexte(suggestion.saisie);
    _focus.requestFocus();
    _analyser(suggestion.saisie, automatique: false);
    final completion = _completion;
    if (completion != null && completion.complete && !completion.ambigu) {
      _delai?.cancel();
      _derniereComplete = completion.suggestion.saisie;
      widget.onReferenceComplete?.call(completion.suggestion.saisie);
    }
  }

  bool _clavier(KeyEvent evenement) {
    if (!_focus.hasFocus || evenement is! KeyDownEvent) return false;
    final touche = evenement.logicalKey;
    if (_suggestions.isNotEmpty &&
        (touche == LogicalKeyboardKey.arrowDown ||
            touche == LogicalKeyboardKey.arrowUp)) {
      setState(() {
        final pas = touche == LogicalKeyboardKey.arrowDown ? 1 : -1;
        _active = (_active + pas).clamp(0, _suggestions.length - 1);
      });
      return true;
    }
    if (touche == LogicalKeyboardKey.escape && _suggestions.isNotEmpty) {
      setState(() => _suggestions = const []);
      return true;
    }
    if (touche == LogicalKeyboardKey.enter ||
        touche == LogicalKeyboardKey.numpadEnter) {
      final completion = _completion;
      if (completion != null && !completion.complete) {
        if (completion.ambigu && _suggestions.isNotEmpty) {
          _appliquer(_suggestions[_active]);
        } else if (!completion.ambigu) {
          _appliquer(completion.suggestion);
        }
        return true;
      }
      if (completion != null && completion.complete && completion.ambigu) {
        if (_suggestions.isNotEmpty) _appliquer(_suggestions[_active]);
        return true;
      }
      // Référence complète nette ou recherche par mot,
      // Entrée garde son rôle habituel du champ.
      return false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final ambigu = _completion?.ambigu == true && _suggestions.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: widget.textFieldKey,
          controller: widget.controller,
          focusNode: _focus,
          autofocus: widget.autofocus,
          decoration: InputDecoration(
            isDense: true,
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon,
            border: const OutlineInputBorder(),
          ),
          onChanged: (v) => _analyser(v, automatique: true),
          onSubmitted: (v) {
            final completion = _completion;
            if (completion != null &&
                completion.complete &&
                !completion.ambigu) {
              _delai?.cancel();
              _derniereComplete = completion.suggestion.saisie;
              widget.onReferenceComplete?.call(completion.suggestion.saisie);
            }
            widget.onSubmitted?.call(widget.controller.text);
          },
        ),
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: couleurs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ambigu)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                      child: Text(
                        _anglaisAffiche
                            ? 'Several books possible, keep typing or use arrows.'
                            : 'Plusieurs livres possibles, continuer ou flèches.',
                        key: const ValueKey('reference-bible-ambiguite'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: couleurs.primary,
                        ),
                      ),
                    ),
                  for (var i = 0; i < _suggestions.length; i++)
                    InkWell(
                      onTap: () => _appliquer(_suggestions[i]),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        color:
                            i == _active
                                ? couleurs.primaryContainer
                                : Colors.transparent,
                        child: Text(
                          _suggestions[i].libelle,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
