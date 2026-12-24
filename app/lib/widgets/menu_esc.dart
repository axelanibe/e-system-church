import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'en_tete_esc.dart';

/// Une entrée du Menu. Chaque entrée n'apparaît qu'une fois.
class EntreeMenuEsc {
  final String icone;
  final String titre;
  final String? sousTitre;
  final int? compteur;
  final bool destructif;
  final VoidCallback onTap;

  const EntreeMenuEsc({
    required this.icone,
    required this.titre,
    this.sousTitre,
    this.compteur,
    this.destructif = false,
    required this.onTap,
  });
}

/// Groupe du Menu aéré, façon Facebook. Titre petit et gris,
/// espacement généreux. En mode cartes, raccourcis du quotidien
/// en deux colonnes. En liste, lignes plates hautes, repliées
/// après quatre entrées avec Voir tout, premier regard léger.
class GroupeMenuEsc extends StatefulWidget {
  final String? titre;
  final List<EntreeMenuEsc> entrees;

  /// Raccourcis en cartes deux colonnes au lieu de la liste.
  final bool cartes;

  /// Entrées visibles avant Voir tout. Null, tout visible.
  final int? limite;

  /// Sous-titres explicatifs en liste. Faux dans le Menu, titre
  /// seul. Vrai là où le sous-titre porte une information.
  final bool sousTitres;

  const GroupeMenuEsc({
    super.key,
    this.titre,
    required this.entrees,
    this.cartes = false,
    this.limite = 4,
    this.sousTitres = true,
  });

  @override
  State<GroupeMenuEsc> createState() => _GroupeMenuEscState();
}

class _GroupeMenuEscState extends State<GroupeMenuEsc> {
  bool _tout = false;

  @override
  Widget build(BuildContext context) {
    final entrees = widget.entrees;
    if (entrees.isEmpty) return const SizedBox.shrink();
    final limite = widget.limite;
    final replie = !widget.cartes && limite != null && entrees.length > limite;
    final visibles = replie && !_tout ? entrees.take(limite).toList() : entrees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.titre != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
            child: Text(
              widget.titre!,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
        if (widget.cartes)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (context, contraintes) {
                final largeur = (contraintes.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final entree in entrees)
                      SizedBox(
                        width: largeur,
                        child: _CarteRaccourci(entree: entree),
                      ),
                  ],
                );
              },
            ),
          )
        else ...[
          for (var i = 0; i < visibles.length; i++) ...[
            if (i > 0)
              const Divider(
                color: PaletteEsc.surface,
                thickness: 1,
                height: 1,
                indent: 70,
                endIndent: 20,
              ),
            _LigneMenu(entree: visibles[i], sousTitre: widget.sousTitres),
          ],
          if (replie)
            InkWell(
              onTap: () => setState(() => _tout = !_tout),
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    const SizedBox(width: 20),
                    IconeLucide(
                      nom: _tout ? 'minus' : 'plus',
                      taille: 20,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _tout
                          ? 'Voir moins'
                          : 'Voir tout (${entrees.length - limite})',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Carte raccourci du Menu, deux colonnes, icône en cercle gris
/// clair, titre entier, compteur réel en pastille bleue.
class _CarteRaccourci extends StatelessWidget {
  final EntreeMenuEsc entree;

  const _CarteRaccourci({required this.entree});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: entree.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: PaletteEsc.bordure),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.boutonSecondaire,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: entree.icone,
                        taille: 22,
                        couleur: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (entree.compteur != null && entree.compteur! > 0)
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: PaletteEsc.bleu,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        texteCompteurBadge(entree.compteur!),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                entree.titre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texte,
                ),
              ),
              if (entree.sousTitre != null) ...[
                const SizedBox(height: 2),
                Text(
                  entree.sousTitre!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LigneMenu extends StatelessWidget {
  final EntreeMenuEsc entree;
  final bool sousTitre;

  const _LigneMenu({required this.entree, this.sousTitre = true});

  @override
  Widget build(BuildContext context) {
    final couleur = entree.destructif ? PaletteEsc.rouge : PaletteEsc.texte;
    return InkWell(
      onTap: entree.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.boutonSecondaire,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: entree.icone,
                    taille: 20,
                    couleur: couleur,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      entree.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color:
                            entree.destructif
                                ? PaletteEsc.rouge
                                : PaletteEsc.texte,
                      ),
                    ),
                    if (sousTitre && entree.sousTitre != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        entree.sousTitre!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (entree.compteur != null && entree.compteur! > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleu,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    texteCompteurBadge(entree.compteur!),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte en tête du Menu. Église ou fidèle, nom entier sur une ligne.
class CarteEnteteMenu extends StatelessWidget {
  final Widget avatar;
  final String nom;
  final String? sousTitre;
  final String? badge;

  /// Ouvre Identité pour l'admin, Profil pour le fidèle.
  final VoidCallback? onTap;

  /// Libellé à côté du chevron, Identité ou Profil.
  final String? action;

  const CarteEnteteMenu({
    super.key,
    required this.avatar,
    required this.nom,
    this.sousTitre,
    this.badge,
    this.onTap,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 2),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.bordure),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: PaletteEsc.blanc,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                avatar,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NomUneLigne(
                        texte: nom,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      if (sousTitre != null &&
                          sousTitre!.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          sousTitre!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                      if (badge != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: PaletteEsc.surface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.bleu,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Code église en carte compacte, tête du Menu. Code réel,
/// copie en un toucher. Rien affiché sans code.
class CarteCodeEglise extends StatelessWidget {
  final String? code;
  final String libelle;

  const CarteCodeEglise({
    super.key,
    required this.code,
    this.libelle = 'Code église',
  });

  @override
  Widget build(BuildContext context) {
    final valeur = (code ?? '').trim();
    if (valeur.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 2),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            const IconeLucide(
              nom: 'qr-code',
              taille: 20,
              couleur: PaletteEsc.texteSecondaire,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    libelle,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  NomUneLigne(
                    texte: valeur,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copier le code',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: valeur));
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Code copié')));
                }
              },
              icon: const IconeLucide(
                nom: 'copy',
                taille: 20,
                couleur: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ligne du Menu église, maquette exacte. Icône bleue 20 dans
/// un cercle gris 36, titre seul, badge bleu à droite. Le
/// sous-titre reste réservé aux lignes nommées par la maquette.
class LigneMenuExactEsc extends StatelessWidget {
  final String icone;
  final String titre;
  final String? sousTitre;
  final String? badgeTexte;
  final String? etiquette;
  final VoidCallback onTap;

  const LigneMenuExactEsc({
    super.key,
    required this.icone,
    required this.titre,
    this.sousTitre,
    this.badgeTexte,
    this.etiquette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PaletteEsc.blanc,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: icone,
                    taille: 20,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    if (sousTitre != null && sousTitre!.trim().isNotEmpty)
                      Text(
                        sousTitre!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                  ],
                ),
              ),
              if (badgeTexte != null && badgeTexte!.trim().isNotEmpty) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleu,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeTexte!,
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                ),
              ],
              if (etiquette != null && etiquette!.trim().isNotEmpty) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const IconeLucide(
                        nom: 'lock',
                        taille: 14,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        etiquette!,
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Groupe du Menu église, maquette exacte. Toujours ouvert,
/// en-tête blanc, icône bleue, titre gras, aucun chevron.
class GroupeMenuExactEsc extends StatelessWidget {
  final String icone;
  final String titre;
  final List<LigneMenuExactEsc> lignes;

  const GroupeMenuExactEsc({
    super.key,
    required this.icone,
    required this.titre,
    required this.lignes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                IconeLucide(nom: icone, taille: 20, couleur: PaletteEsc.bleu),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final ligne in lignes) ...[
            const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
            ligne,
          ],
        ],
      ),
    );
  }
}
