import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'composants.dart';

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
  final int badge;

  const OptionFiltreMaquette({
    required this.valeur,
    required this.libelle,
    this.badge = 0,
  });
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
    String court(String libelle) =>
        libelle == 'Toutes les périodes' ? 'Toutes' : libelle;
    for (final option in options) {
      if (option.valeur == valeur) return court(option.libelle);
    }
    for (final option in options) {
      if (option.valeur == valeurParDefaut) return court(option.libelle);
    }
    return '';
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

/// Recherche de la maquette. Barre blanche basse, rayon 14,
/// loupe grise à gauche, texte 15, fond surface derrière.
class RechercheMaquette extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final String libelleAccessible;

  const RechercheMaquette({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Rechercher',
    required this.libelleAccessible,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(13, 3, 5, 3),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const IconeLucide(
            nom: 'search',
            taille: 22,
            couleur: PaletteEsc.texteSecondaire,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              textField: true,
              label: libelleAccessible,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  color: PaletteEsc.texte,
                ),
                decoration: InputDecoration(
                  hintText: hint,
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
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Segments de la maquette. Contenant blanc, rayon 12, intérieur
/// 4, écart 2, bouton 44, rayon 9, texte 12,5 jamais réduit.
/// Une seule ligne lisible à 390 px.
class SegmentsMaquette extends StatelessWidget {
  final List<String> libelles;
  final int index;
  final ValueChanged<int> onChanged;
  final List<int> rangees;

  const SegmentsMaquette({
    super.key,
    required this.libelles,
    required this.index,
    required this.onChanged,
    this.rangees = const [],
  });

  @override
  Widget build(BuildContext context) {
    if (rangees.isNotEmpty) {
      var debut = 0;
      final lignes = <Widget>[];
      for (final nombre in rangees) {
        final fin = (debut + nombre).clamp(0, libelles.length);
        lignes.add(
          Row(
            children: [
              for (var i = debut; i < fin; i++) ...[
                if (i > debut) const SizedBox(width: 2),
                Expanded(child: _bouton(i)),
              ],
            ],
          ),
        );
        debut = fin;
      }
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            for (var i = 0; i < lignes.length; i++) ...[
              if (i > 0) const SizedBox(height: 2),
              lignes[i],
            ],
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (var i = 0; i < libelles.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(child: _bouton(i)),
          ],
        ],
      ),
    );
  }

  Widget _bouton(int i) {
    final actif = i == index;
    return Semantics(
      button: true,
      selected: actif,
      label: libelles[i],
      child: Material(
        color: actif ? PaletteEsc.bleu : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(i),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
            alignment: Alignment.center,
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  libelles[i],
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color:
                        actif ? PaletteEsc.blanc : PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titre de section de la maquette, 17 gras, étiquette facultative.
class TitreSectionMaquette extends StatelessWidget {
  final String titre;
  final String? etiquette;
  final double haut;

  const TitreSectionMaquette({
    super.key,
    required this.titre,
    this.etiquette,
    this.haut = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(2, haut, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              titre,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.17,
                color: PaletteEsc.texte,
              ),
            ),
          ),
          if (etiquette != null) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                etiquette!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Liste blanche de la maquette, rayon 16, lignes séparées par
/// les lignes elles mêmes.
class ListeMaquette extends StatelessWidget {
  final List<Widget> enfants;
  final double bas;

  const ListeMaquette({super.key, required this.enfants, this.bas = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: bas),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: enfants,
      ),
    );
  }
}

/// Ligne de liste de la maquette. Cercle 40 surface, icône bleue
/// 22 entière, titre 15,5, sous titre 13 seulement si utile,
/// valeur 14 à droite, hauteur 60, intérieur 13 et 16.
class LigneMaquette extends StatelessWidget {
  final String? icone;
  final Widget? debut;
  final String titre;
  final String? sousTitre;
  final String? valeur;
  final Widget? fin;
  final VoidCallback? onTap;
  final bool separateur;
  final bool danger;

  const LigneMaquette({
    super.key,
    this.icone,
    this.debut,
    required this.titre,
    this.sousTitre,
    this.valeur,
    this.fin,
    this.onTap,
    this.separateur = true,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          if (debut != null) ...[debut!, const SizedBox(width: 12)],
          if (icone != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color:
                    danger
                        ? PaletteEsc.rouge.withValues(alpha: 0.10)
                        : PaletteEsc.surface,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: IconeLucide(
                  nom: icone!,
                  taille: 22,
                  couleur: danger ? PaletteEsc.rouge : PaletteEsc.bleu,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    titre,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                      color: danger ? PaletteEsc.rouge : PaletteEsc.texte,
                    ),
                  ),
                ),
                if (sousTitre != null && sousTitre!.trim().isNotEmpty)
                  Text(
                    sousTitre!,
                    maxLines: 2,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      height: 1.28,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
              ],
            ),
          ),
          if (valeur != null) ...[
            const SizedBox(width: 12),
            Text(
              valeur!,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: PaletteEsc.texte,
              ),
            ),
          ],
          if (fin != null) ...[const SizedBox(width: 12), fin!],
        ],
      ),
    );
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child:
              onTap == null ? contenu : InkWell(onTap: onTap, child: contenu),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

/// État vide de la maquette, texte seul, aucune carte.
class EtatVideMaquette extends StatelessWidget {
  final String message;

  /// Vide compact, une ligne courte sans grande zone morte.
  final bool compact;

  const EtatVideMaquette({
    super.key,
    required this.message,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: compact ? 10 : 22,
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: compact ? 14 : 14.5,
          height: compact ? 1.3 : 1.5,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
    );
  }
}

/// Un seul filtre déroulant, pleine largeur.
class FiltreDeroulantMaquette<T> extends StatefulWidget {
  final DescripteurFiltreMaquette<T> descripteur;
  final bool fondBlanc;

  const FiltreDeroulantMaquette({
    super.key,
    required this.descripteur,
    this.fondBlanc = false,
  });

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
          fondBlanc: widget.fondBlanc,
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
  final bool fondBlanc;

  /// Filtres compacts alignés, hauteur réduite.
  final bool compact;

  const PaireFiltresDeroulantsMaquette({
    super.key,
    required this.premier,
    required this.second,
    this.fondBlanc = false,
    this.compact = false,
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
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ChampFiltreMaquette<A>(
                  descripteur: widget.premier,
                  fondBlanc: widget.fondBlanc,
                  compact: widget.compact,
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
                  fondBlanc: widget.fondBlanc,
                  compact: widget.compact,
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

/// Trois filtres compacts sur une seule ligne alignée.
/// Aucun filtre pleine largeur seul. Panneau pleine largeur
/// dessous, un seul ouvert à la fois.
class TrioFiltresDeroulantsMaquette<A, B, C> extends StatefulWidget {
  final DescripteurFiltreMaquette<A> premier;
  final DescripteurFiltreMaquette<B> second;
  final DescripteurFiltreMaquette<C> troisieme;
  final bool fondBlanc;

  const TrioFiltresDeroulantsMaquette({
    super.key,
    required this.premier,
    required this.second,
    required this.troisieme,
    this.fondBlanc = false,
  });

  @override
  State<TrioFiltresDeroulantsMaquette<A, B, C>> createState() =>
      _TrioFiltresDeroulantsMaquetteState<A, B, C>();
}

class _TrioFiltresDeroulantsMaquetteState<A, B, C>
    extends State<TrioFiltresDeroulantsMaquette<A, B, C>> {
  int? _ouvert;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ChampFiltreMaquette<A>(
                  descripteur: widget.premier,
                  fondBlanc: widget.fondBlanc,
                  compact: true,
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
                  fondBlanc: widget.fondBlanc,
                  compact: true,
                  ouvert: _ouvert == 1,
                  onBasculer:
                      () => setState(() => _ouvert = _ouvert == 1 ? null : 1),
                  onRetirer: () {
                    setState(() => _ouvert = null);
                    widget.second.onChanged(widget.second.valeurParDefaut);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ChampFiltreMaquette<C>(
                  descripteur: widget.troisieme,
                  fondBlanc: widget.fondBlanc,
                  compact: true,
                  ouvert: _ouvert == 2,
                  onBasculer:
                      () => setState(() => _ouvert = _ouvert == 2 ? null : 2),
                  onRetirer: () {
                    setState(() => _ouvert = null);
                    widget.troisieme.onChanged(
                      widget.troisieme.valeurParDefaut,
                    );
                  },
                ),
              ),
            ],
          ),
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
        if (_ouvert == 2)
          _PanneauFiltreMaquette<C>(
            descripteur: widget.troisieme,
            onChoisir: (valeur) {
              setState(() => _ouvert = null);
              widget.troisieme.onChanged(valeur);
            },
          ),
      ],
    );
  }
}

class _ChampFiltreMaquette<T> extends StatelessWidget {
  final DescripteurFiltreMaquette<T> descripteur;
  final bool fondBlanc;
  final bool compact;
  final bool ouvert;
  final VoidCallback onBasculer;
  final VoidCallback onRetirer;

  const _ChampFiltreMaquette({
    required this.descripteur,
    this.fondBlanc = false,
    this.compact = false,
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
            color: fondBlanc ? PaletteEsc.blanc : PaletteEsc.bleuPale,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onBasculer,
              child: Container(
                constraints: BoxConstraints(minHeight: compact ? 48 : 56),
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 18,
                  compact ? 4 : 6,
                  6,
                  compact ? 4 : 6,
                ),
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
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: compact ? 11 : 12.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                          Text(
                            choisi,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: compact ? 13.5 : 15,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color:
                                  actif ? _bleuFonceMaquette : PaletteEsc.texte,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: compact ? 4 : 10),
                    Container(
                      width: compact ? 32 : 42,
                      height: compact ? 32 : 42,
                      decoration: BoxDecoration(
                        color:
                            ouvert
                                ? PaletteEsc.bleu
                                : (fondBlanc
                                    ? PaletteEsc.surface
                                    : PaletteEsc.blanc),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: 'sliders-horizontal',
                          taille: compact ? 16 : 18,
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
                      child: SizedBox(
                        width: compact ? 32 : 42,
                        height: compact ? 32 : 42,
                        child: Center(
                          child: IconeLucide(
                            nom: 'x',
                            taille: compact ? 16 : 19,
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
    final panneau = Container(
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
                            if (option.badge > 0) ...[
                              MaquettePastille(
                                valeur: option.badge,
                                bordure: false,
                              ),
                              const SizedBox(width: 8),
                            ],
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
    if (MediaQuery.of(context).disableAnimations) return panneau;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder:
          (context, valeur, enfant) => Opacity(
            opacity: valeur,
            child: Transform.translate(
              offset: Offset(0, -8 * (1 - valeur)),
              child: enfant,
            ),
          ),
      child: panneau,
    );
  }
}

/// Qui gère compact, une seule ligne basse. Nom réel si connu,
/// rôle sinon, aucun nom inventé. Valeur utile à droite, par
/// exemple le total du patrimoine, sans carte compteur séparée.
class QuiGereCompactMaquette extends StatelessWidget {
  final String responsable;
  final String? valeur;

  const QuiGereCompactMaquette({
    super.key,
    required this.responsable,
    this.valeur,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: PaletteEsc.surface,
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: IconeLucide(
                nom: 'user-check',
                taille: 18,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Qui gère',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              responsable,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (valeur != null) ...[
            const SizedBox(width: 8),
            Text(
              valeur!,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: PaletteEsc.bleu,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
