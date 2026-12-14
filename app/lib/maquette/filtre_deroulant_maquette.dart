import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Filtre qui se déroule, composant neuf de la maquette exacte.
///
/// Champ fermé en pilule blanche, libellé et choix affiché, rond
/// à droite. Panneau ouvert sous le champ, bordure bleue, coins
/// très arrondis, recherche en pilule en haut avec rond bleu,
/// liste dessous. Recherche accents ignorés. Croix bleue pour
/// retirer le filtre quand un choix actif est fermé.
///
/// Aucun ancien rendu de filtre n'est repris ici.
class OptionFiltreMaquette<T> {
  final T valeur;
  final String libelle;

  const OptionFiltreMaquette({required this.valeur, required this.libelle});
}

/// Description d'un filtre, utilisée seule ou en paire.
class DescripteurFiltreMaquette<T> {
  final String libelle;
  final List<OptionFiltreMaquette<T>> options;
  final T valeur;
  final T valeurParDefaut;
  final ValueChanged<T> onChanged;
  final String hintRecherche;

  const DescripteurFiltreMaquette({
    required this.libelle,
    required this.options,
    required this.valeur,
    required this.valeurParDefaut,
    required this.onChanged,
    this.hintRecherche = 'Rechercher',
  });

  bool get actif => valeur != valeurParDefaut;

  String get libelleChoisi {
    for (final option in options) {
      if (option.valeur == valeur) return option.libelle;
    }
    for (final option in options) {
      if (option.valeur == valeurParDefaut) return option.libelle;
    }
    return options.isEmpty ? '' : options.first.libelle;
  }
}

/// Minuscules et accents retirés, pour la recherche du panneau.
/// Couvre les lettres accentuées du français, comme la maquette.
String normaliserSansAccentsMaquette(String texte) {
  const remplacements = <String, String>{
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'æ': 'ae',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'œ': 'oe',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
  };
  final buffer = StringBuffer();
  for (final caractere in texte.toLowerCase().split('')) {
    buffer.write(remplacements[caractere] ?? caractere);
  }
  return buffer.toString();
}

const Color _bleuFonceMaquette = Color(0xFF1463CC);

/// Un seul filtre déroulant, pleine largeur.
class FiltreDeroulantMaquette<T> extends StatefulWidget {
  final DescripteurFiltreMaquette<T> descripteur;

  const FiltreDeroulantMaquette({super.key, required this.descripteur});

  @override
  State<FiltreDeroulantMaquette<T>> createState() =>
      _FiltreDeroulantMaquetteState<T>();
}

class _FiltreDeroulantMaquetteState<T>
    extends State<FiltreDeroulantMaquette<T>> {
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final descripteur = widget.descripteur;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChampFiltreMaquette<T>(
          descripteur: descripteur,
          ouvert: _ouvert,
          onBasculer: () => setState(() => _ouvert = !_ouvert),
          onRetirer: () {
            setState(() => _ouvert = false);
            descripteur.onChanged(descripteur.valeurParDefaut);
          },
        ),
        if (_ouvert)
          _PanneauFiltreMaquette<T>(
            descripteur: descripteur,
            onChoisir: (valeur) {
              setState(() => _ouvert = false);
              descripteur.onChanged(valeur);
            },
          ),
      ],
    );
  }
}

/// Deux filtres côte à côte, panneaux pleine largeur dessous,
/// comme la paire Type et Mois / Année des finances.
class PaireFiltresDeroulantsMaquette<A, B> extends StatefulWidget {
  final DescripteurFiltreMaquette<A> premier;
  final DescripteurFiltreMaquette<B> second;

  const PaireFiltresDeroulantsMaquette({
    super.key,
    required this.premier,
    required this.second,
  });

  @override
  State<PaireFiltresDeroulantsMaquette<A, B>> createState() =>
      _PaireFiltresDeroulantsMaquetteState<A, B>();
}

class _PaireFiltresDeroulantsMaquetteState<A, B>
    extends State<PaireFiltresDeroulantsMaquette<A, B>> {
  int? _ouvert;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ChampFiltreMaquette<A>(
                descripteur: widget.premier,
                ouvert: _ouvert == 0,
                onBasculer:
                    () => setState(() => _ouvert = _ouvert == 0 ? null : 0),
                onRetirer: () {
                  setState(() => _ouvert = null);
                  widget.premier.onChanged(widget.premier.valeurParDefaut);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ChampFiltreMaquette<B>(
                descripteur: widget.second,
                ouvert: _ouvert == 1,
                onBasculer:
                    () => setState(() => _ouvert = _ouvert == 1 ? null : 1),
                onRetirer: () {
                  setState(() => _ouvert = null);
                  widget.second.onChanged(widget.second.valeurParDefaut);
                },
              ),
            ),
          ],
        ),
        if (_ouvert == 0)
          _PanneauFiltreMaquette<A>(
            descripteur: widget.premier,
            onChoisir: (valeur) {
              setState(() => _ouvert = null);
              widget.premier.onChanged(valeur);
            },
          ),
        if (_ouvert == 1)
          _PanneauFiltreMaquette<B>(
            descripteur: widget.second,
            onChoisir: (valeur) {
              setState(() => _ouvert = null);
              widget.second.onChanged(valeur);
            },
          ),
      ],
    );
  }
}

class _ChampFiltreMaquette<T> extends StatelessWidget {
  final DescripteurFiltreMaquette<T> descripteur;
  final bool ouvert;
  final VoidCallback onBasculer;
  final VoidCallback onRetirer;

  const _ChampFiltreMaquette({
    required this.descripteur,
    required this.ouvert,
    required this.onBasculer,
    required this.onRetirer,
  });

  @override
  Widget build(BuildContext context) {
    final actif = descripteur.actif;
    final choisi = descripteur.libelleChoisi;
    return Stack(
      children: [
        Semantics(
          button: true,
          expanded: ouvert,
          label: '${descripteur.libelle}, $choisi',
          child: Material(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onBasculer,
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: ouvert ? PaletteEsc.bleu : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            descripteur.libelle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                          Text(
                            choisi,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color:
                                  actif ? _bleuFonceMaquette : PaletteEsc.texte,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: ouvert ? PaletteEsc.bleu : PaletteEsc.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: 'sliders-horizontal',
                          taille: 18,
                          couleur: ouvert ? PaletteEsc.blanc : PaletteEsc.bleu,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (actif && !ouvert)
          Positioned(
            right: 6,
            top: 0,
            bottom: 0,
            child: Center(
              child: Tooltip(
                message: 'Retirer le filtre $choisi',
                child: Semantics(
                  button: true,
                  label: 'Retirer le filtre $choisi',
                  child: Material(
                    color: PaletteEsc.bleu,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onRetirer,
                      child: const SizedBox(
                        width: 42,
                        height: 42,
                        child: Center(
                          child: IconeLucide(
                            nom: 'x',
                            taille: 19,
                            couleur: PaletteEsc.blanc,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PanneauFiltreMaquette<T> extends StatefulWidget {
  final DescripteurFiltreMaquette<T> descripteur;
  final ValueChanged<T> onChoisir;

  const _PanneauFiltreMaquette({
    required this.descripteur,
    required this.onChoisir,
  });

  @override
  State<_PanneauFiltreMaquette<T>> createState() =>
      _PanneauFiltreMaquetteState<T>();
}

class _PanneauFiltreMaquetteState<T> extends State<_PanneauFiltreMaquette<T>> {
  final _recherche = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final descripteur = widget.descripteur;
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    final visibles =
        descripteur.options.where((option) {
          if (requete.isEmpty) return true;
          return normaliserSansAccentsMaquette(
            option.libelle,
          ).contains(requete);
        }).toList();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: PaletteEsc.bleu.withValues(alpha: 0.45),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24050505),
            blurRadius: 40,
            offset: Offset(0, 18),
          ),
          BoxShadow(
            color: Color(0x0F050505),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 4, 4, 4),
            decoration: BoxDecoration(
              color: PaletteEsc.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: PaletteEsc.bleu, width: 2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _recherche,
                    onChanged: (v) => setState(() => _requete = v),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texte,
                    ),
                    decoration: InputDecoration(
                      hintText: descripteur.hintRecherche,
                      hintStyle: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        color: PaletteEsc.texteSecondaire,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: PaletteEsc.bleu,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'search',
                      taille: 22,
                      couleur: PaletteEsc.blanc,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (visibles.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Aucun résultat',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 308),
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: visibles.length,
                itemBuilder: (context, index) {
                  final option = visibles[index];
                  final choisie = option.valeur == descripteur.valeur;
                  return Material(
                    color:
                        choisie
                            ? PaletteEsc.bleu.withValues(alpha: 0.10)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => widget.onChoisir(option.valeur),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 54),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                option.libelle,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      choisie
                                          ? _bleuFonceMaquette
                                          : PaletteEsc.texte,
                                ),
                              ),
                            ),
                            if (choisie)
                              const IconeLucide(
                                nom: 'check',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
