import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/icones_lucide.dart';
import 'tokens.dart';

/// Nom entier sur une seule ligne. La taille baisse si besoin.
/// Le texte n'est jamais coupé.
class MaquetteNomUneLigne extends StatelessWidget {
  const MaquetteNomUneLigne({
    super.key,
    required this.texte,
    required this.style,
    this.alignement = Alignment.centerLeft,
  });

  final String texte;
  final TextStyle style;
  final Alignment alignement;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignement,
      child: Text(texte, maxLines: 1, softWrap: false, style: style),
    );
  }
}

/// Pastille compteur bleue, texte blanc, plafond 99+.
class MaquettePastille extends StatelessWidget {
  const MaquettePastille({
    super.key,
    required this.valeur,
    this.bordure = true,
  });

  final int valeur;
  final bool bordure;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(99),
        border: bordure
            ? Border.all(color: MaquetteTokens.blanc, width: 2)
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        maquetteBadge(valeur),
        style: MaquetteTokens.texte(
          taille: 11,
          poids: FontWeight.w700,
          couleur: MaquetteTokens.blanc,
          hauteur: 1,
        ),
      ),
    );
  }
}

/// Action d'en-tête. Touche 44, icône 22, cercle surface.
class MaquetteActionEntete {
  const MaquetteActionEntete({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.badge = 0,
  });

  final String icone;
  final String libelle;
  final VoidCallback onTap;
  final int badge;
}

class MaquetteBoutonEntete extends StatelessWidget {
  const MaquetteBoutonEntete({super.key, required this.action});

  final MaquetteActionEntete action;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: action.badge > 0
              ? '${action.libelle}, ${maquetteBadge(action.badge)}'
              : action.libelle,
      child: Tooltip(
        message: action.libelle,
        child: SizedBox(
          width: MaquetteTokens.touche,
          height: MaquetteTokens.touche,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: MaquetteTokens.surface,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: action.onTap,
                  child: Center(
                    child: IconeLucide(
                      nom: action.icone,
                      taille: MaquetteTokens.iconeEntete,
                      couleur: MaquetteTokens.encre,
                    ),
                  ),
                ),
              ),
              if (action.badge > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: MaquettePastille(valeur: action.badge),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Logo transparent de la structure, posé sans fond ajouté.
class MaquetteLogo extends StatelessWidget {
  const MaquetteLogo({super.key, this.taille = 40, this.surBleu = false});

  final double taille;
  final bool surBleu;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      MaquetteTokens.logoAsset,
      width: taille,
      height: taille,
      fit: BoxFit.contain,
      errorBuilder: (context, error, trace) {
        return SizedBox(
          width: taille,
          height: taille,
          child: Center(
            child: Text(
              'ESC',
              style: MaquetteTokens.texte(
                taille: 11,
                poids: FontWeight.w800,
                couleur: surBleu ? MaquetteTokens.blanc : MaquetteTokens.bleu,
              ),
            ),
          ),
        );
      },
    );
    if (!surBleu) return image;
    return Container(
      width: taille,
      height: taille,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(11),
      ),
      child: image,
    );
  }
}

/// Logo église, règle deux niveaux point 88.
/// Niveau église, en-tête, Menu, profil, publications,
/// carte. Logo réel église si présent, sinon logo pro
/// e-System. Niveau marque, entrée, Plateforme, logo
/// e-System seul. Jamais cercle vide, erreur réseau
/// comprise, repli logo pro puis icône église.
class MaquetteLogoEglise extends StatelessWidget {
  const MaquetteLogoEglise({
    super.key,
    this.logoUrl,
    this.baseUrl,
    this.taille = 40,
  });

  final String? logoUrl;
  final String? baseUrl;
  final double taille;

  String get _url {
    final brut = (logoUrl ?? '').trim();
    if (brut.isEmpty || brut.startsWith('http')) return brut;
    final base = (baseUrl ?? '').trim();
    return base.isEmpty ? brut : '$base$brut';
  }

  Widget _repli() {
    return Image.asset(
      MaquetteTokens.logoAsset,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Center(
            child: IconeLucide(
              nom: 'church',
              taille: 20,
              couleur: MaquetteTokens.bleu,
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    return Container(
      key: const Key('logo-eglise'),
      width: taille,
      height: taille,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isEmpty
              ? _repli()
              : Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => _repli(),
              ),
    );
  }
}

/// Logo d'en-tête touchable. Cible 44 minimum, retour accueil
/// du rôle actif, pile nettoyée, session gardée.
class LogoAccueilMaquette extends StatelessWidget {
  const LogoAccueilMaquette({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Retour à l’accueil',
      child: Tooltip(
        message: 'Retour à l’accueil',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap:
                onTap ??
                () => Navigator.of(context).popUntil((route) => route.isFirst),
            child: Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Recherche basse, sous la rangée du nom, dans l'en-tête fixe.
class MaquetteRecherche extends StatelessWidget {
  const MaquetteRecherche({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Rechercher',
      child: Material(
        color: MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            height: 48,
            padding: const EdgeInsets.only(left: 13, right: 12),
            child: Row(
              children: [
                const IconeLucide(
                  nom: 'search',
                  taille: MaquetteTokens.iconeEntete,
                  couleur: MaquetteTokens.gris,
                ),
                const SizedBox(width: 8),
                Text(
                  'Rechercher',
                  style: MaquetteTokens.texte(
                    taille: 15,
                    couleur: MaquetteTokens.gris,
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

/// En-tête fixe blanc. Nom entier une ligne. Quatre actions au plus.
/// Recherche basse, sous le nom.
class MaquetteEntete extends StatelessWidget {
  const MaquetteEntete({
    super.key,
    required this.nom,
    required this.sousTitre,
    required this.actions,
    required this.onRecherche,
    this.afficherRecherche = true,
    this.logoUrl,
    this.logoBaseUrl,
    this.onLogo,
  }) : assert(actions.length <= 4);

  final String nom;
  final String sousTitre;
  final List<MaquetteActionEntete> actions;
  final VoidCallback onRecherche;
  final bool afficherRecherche;
  final String? logoUrl;
  final String? logoBaseUrl;
  final VoidCallback? onLogo;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(
          bottom: BorderSide(color: MaquetteTokens.ligne, width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  LogoAccueilMaquette(
                    onTap: onLogo,
                    child: MaquetteLogoEglise(
                      logoUrl: logoUrl,
                      baseUrl: logoBaseUrl,
                      taille: 40,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MaquetteNomUneLigne(
                          texte: nom,
                          style: MaquetteTokens.texte(
                            taille: 15,
                            poids: FontWeight.w700,
                            hauteur: 1.15,
                          ),
                        ),
                        if (sousTitre.isNotEmpty)
                          Text(
                            sousTitre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 12,
                              couleur: MaquetteTokens.gris,
                              hauteur: 1.2,
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < actions.length; i++) ...[
                    const SizedBox(width: 8),
                    MaquetteBoutonEntete(action: actions[i]),
                  ],
                ],
              ),
              if (afficherRecherche) ...[
                const SizedBox(height: 10),
                MaquetteRecherche(onTap: onRecherche),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Avatar rond, photo si elle existe, sinon deux lettres.
class MaquetteAvatar extends StatelessWidget {
  const MaquetteAvatar({
    super.key,
    required this.nom,
    this.photoUrl,
    this.taille = 38,
    this.actif = false,
    this.surBleu = false,
  });

  final String nom;
  final String? photoUrl;
  final double taille;
  final bool actif;
  final bool surBleu;

  @override
  Widget build(BuildContext context) {
    final photo = photoUrl;
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: surBleu
                ? MaquetteTokens.blanc.withValues(alpha: 0.18)
                : MaquetteTokens.bleu.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: actif
                  ? MaquetteTokens.bleu
                  : MaquetteTokens.blanc.withValues(alpha: 0.8),
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: photo != null && photo.isNotEmpty
              ? Image.network(
                photo,
                width: taille,
                height: taille,
                fit: BoxFit.cover,
                errorBuilder: (context, error, trace) => _lettres(),
              )
              : _lettres(),
    );
  }

  Widget _lettres() {
    return Text(
      maquetteInitiales(nom),
      style: MaquetteTokens.texte(
        taille: 13,
        poids: FontWeight.w800,
        couleur: surBleu ? MaquetteTokens.blanc : MaquetteTokens.bleu,
        hauteur: 1,
      ),
    );
  }
}

/// Onglet de la pilule basse, icône seule.
class MaquetteOnglet {
  const MaquetteOnglet({
    required this.icone,
    required this.libelle,
    this.badge = 0,
  });

  final String icone;
  final String libelle;
  final int badge;
}

/// Pilule basse fixe, même disposition tous rôles,
/// fidèle comme églises, point 87. Hauteur identique
/// partout, aucun changement selon écran ou badge.
/// Verre transparent seulement.
/// Aucun fond gris derrière. Aucun second arrière plan.
/// Le contenu reste visible derrière le verre.
/// Ombre douce. Actif bleu. Avatar rond en dernier.
class MaquettePilule extends StatelessWidget {
  const MaquettePilule({
    super.key,
    required this.onglets,
    required this.indexActif,
    required this.onTap,
    required this.avatarNom,
    this.avatarPhotoUrl,
    this.avatarBadge = 0,
  });

  /// Onglets icônes, hors Menu. Le Menu est l'avatar, en dernier.
  final List<MaquetteOnglet> onglets;

  /// Index actif. La valeur onglets.length désigne le Menu avatar.
  final int indexActif;
  final ValueChanged<int> onTap;
  final String avatarNom;
  final String? avatarPhotoUrl;

  /// Badge total à voir du Menu, sur l'avatar (maquette §0.1),
  /// plafonné à 99+ par [MaquettePastille], masqué à zéro.
  final int avatarBadge;

  @override
  Widget build(BuildContext context) {
    final menuActif = indexActif == onglets.length;
    return Container(
      key: const Key('pilule-fixe'),
      color: Colors.transparent,
      child: Padding(
        // Pilule verrouillée bas, clavier sans effet.
        padding: EdgeInsets.fromLTRB(
          14,
          6,
          14,
          8 +
              (MediaQuery.of(context).viewPadding.bottom >
                      MediaQuery.of(context).padding.bottom
                  ? MediaQuery.of(context).viewPadding.bottom
                  : MediaQuery.of(context).padding.bottom),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x24050505),
                blurRadius: 34,
                offset: Offset(0, 14),
              ),
              BoxShadow(
                color: Color(0x12050505),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 60,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: MaquetteTokens.blanc.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: MaquetteTokens.blanc.withValues(alpha: 0.65),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < onglets.length; i++)
                      Expanded(child: _onglet(i)),
                    Expanded(
                      child: _zone(
                        cle: 'onglet-Menu',
                        libelle: avatarBadge > 0
                                ? 'Menu, ${maquetteBadge(avatarBadge)}'
                                : 'Menu',
                        actif: menuActif,
                        onTap: () => onTap(onglets.length),
                        enfant: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            MaquetteAvatar(
                              nom: avatarNom,
                              photoUrl: avatarPhotoUrl,
                              taille: 36,
                              actif: menuActif,
                            ),
                            if (avatarBadge > 0)
                              Positioned(
                                top: -11,
                                right: -16,
                                child: MaquettePastille(valeur: avatarBadge),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _onglet(int index) {
    final onglet = onglets[index];
    final actif = indexActif == index;
    return _zone(
      cle: 'onglet-${onglet.libelle}',
      libelle: onglet.badge > 0
              ? '${onglet.libelle}, ${onglet.badge}'
              : onglet.libelle,
      actif: actif,
      onTap: () => onTap(index),
      enfant: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          IconeLucide(
            nom: onglet.icone,
            taille: 24,
            couleur: actif ? MaquetteTokens.bleu : MaquetteTokens.gris,
          ),
          if (onglet.badge > 0)
            Positioned(
              top: -11,
              right: -16,
              child: MaquettePastille(valeur: onglet.badge),
            ),
        ],
      ),
    );
  }

  Widget _zone({
    required String cle,
    required String libelle,
    required bool actif,
    required VoidCallback onTap,
    required Widget enfant,
  }) {
    return Semantics(
      button: true,
      selected: actif,
      label: libelle,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey(cle),
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: SizedBox(
            height: 50,
            child: Center(
              child: Container(
                width: 58,
                height: 50,
                decoration: BoxDecoration(
                  color: actif
                          ? MaquetteTokens.bleu.withValues(alpha: 0.16)
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Center(child: enfant),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titre d'écran, 24, gras, une ligne.
class MaquetteTitreEcran extends StatelessWidget {
  const MaquetteTitreEcran({super.key, required this.titre});

  final String titre;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
      child: Text(
        titre,
        maxLines: 1,
        style: MaquetteTokens.texte(
          taille: 23,
          poids: FontWeight.w800,
          hauteur: 1.15,
        ),
      ),
    );
  }
}

/// Titre de section, 17, gras.
class MaquetteTitreSection extends StatelessWidget {
  const MaquetteTitreSection({super.key, required this.titre});

  final String titre;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
      child: Text(
        titre,
        style: MaquetteTokens.texte(taille: 17, poids: FontWeight.w700),
      ),
    );
  }
}

/// Carte blanche, rayon 16, marge basse 12.
class MaquetteCarte extends StatelessWidget {
  const MaquetteCarte({
    super.key,
    required this.enfant,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(vertical: 12),
  });

  final Widget enfant;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: MaquetteTokens.ligne)),
      ),
      child: Material(
        color: MaquetteTokens.blanc,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: enfant),
        ),
      ),
    );
  }
}

/// Tuile action de l'accueil. Cercle 44, icône 24, libellé 13.
class MaquetteActionTuile {
  const MaquetteActionTuile({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.badge = 0,
  });

  final String icone;
  final String libelle;
  final VoidCallback onTap;
  final int badge;
}

class MaquetteGrilleActions extends StatelessWidget {
  const MaquetteGrilleActions({
    super.key,
    required this.actions,
    this.colonnes = 3,
    this.hauteur = 110,
  });

  final List<MaquetteActionTuile> actions;
  final int colonnes;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: colonnes,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: hauteur,
      ),
      itemBuilder: (context, index) => _tuile(actions[index]),
    );
  }

  Widget _tuile(MaquetteActionTuile action) {
    return Semantics(
      button: true,
      label: action.badge > 0
              ? '${action.libelle}, ${maquetteBadge(action.badge)}'
              : action.libelle,
      child: Material(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        child: InkWell(
          borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
          onTap: action.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: MaquetteTokens.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: action.icone,
                          taille: 23,
                          couleur: MaquetteTokens.bleu,
                        ),
                      ),
                    ),
                    if (action.badge > 0)
                      Positioned(
                        top: -5,
                        right: -9,
                        child: MaquettePastille(valeur: action.badge),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  action.libelle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w600,
                    hauteur: 1.25,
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

/// Ligne du Menu. Titre seul. Aucun sous-titre.
/// Aucun signe de navigation à droite.
class MaquetteLigneMenu extends StatelessWidget {
  const MaquetteLigneMenu({
    super.key,
    required this.icone,
    required this.titre,
    required this.onTap,
    this.badgeTexte,
    this.etiquette,
    this.favori,
    this.onFavori,
  });

  final String icone;
  final String titre;
  final VoidCallback onTap;

  /// Pastille bleue à droite, par exemple les jours restants.
  final String? badgeTexte;

  /// Étiquette surface à droite, par exemple Lecture seule.
  final String? etiquette;

  /// Étoile à droite (Menu fidèle) : pleine et bleue si la
  /// porte est en favori, contour gris sinon. Null : pas
  /// d'étoile sur cette ligne.
  final bool? favori;
  final VoidCallback? onFavori;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaquetteTokens.blanc,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: EdgeInsets.fromLTRB(16, 8, favori != null ? 4 : 16, 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: MaquetteTokens.surface,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: icone,
                    taille: 20,
                    couleur: MaquetteTokens.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  titre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MaquetteTokens.texte(
                    taille: 15.5,
                    poids: FontWeight.w600,
                  ),
                ),
              ),
              if (badgeTexte != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: MaquetteTokens.bleu,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    badgeTexte!,
                    style: MaquetteTokens.texte(
                      taille: 12,
                      poids: FontWeight.w700,
                      couleur: MaquetteTokens.blanc,
                      hauteur: 1,
                    ),
                  ),
                ),
              if (etiquette != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: MaquetteTokens.surface,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const IconeLucide(
                        nom: 'lock',
                        taille: 14,
                        couleur: MaquetteTokens.gris,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        etiquette!,
                        style: MaquetteTokens.texte(
                          taille: 11.5,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.gris,
                          hauteur: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              if (favori != null)
                Semantics(
                  button: true,
                  label: favori!
                          ? 'Retirer $titre des favoris'
                          : 'Ajouter $titre aux favoris',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onFavori,
                      borderRadius: BorderRadius.circular(99),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: IconeLucide(
                            nom: favori! ? 'star-pleine' : 'star',
                            taille: 20,
                            couleur: favori!
                                    ? MaquetteTokens.bleu
                                    : MaquetteTokens.gris,
                          ),
                        ),
                      ),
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

/// Groupe du Menu. En-tête 52, lignes titre seul dessous.
/// Le toucher de l'en-tête ouvre ou ferme le groupe.
class MaquetteGroupeMenu extends StatefulWidget {
  const MaquetteGroupeMenu({
    super.key,
    required this.icone,
    required this.titre,
    required this.lignes,
    this.compteur,
    this.badge = 0,
    this.fixe = false,
  });

  final String icone;
  final String titre;
  final List<MaquetteLigneMenu> lignes;

  /// Nombre de portes restantes du groupe, pastille surface
  /// à droite de l'en-tête, même groupe fermé. Null : pas
  /// de pastille (Favoris et Récents portent leur compte
  /// dans le titre).
  final int? compteur;

  /// Badge total des portes du groupe, visible même fermé
  /// (maquette §5), plafonné à 99+, masqué à zéro.
  final int badge;

  /// Groupe figé, toujours ouvert, en-tête non pliable.
  final bool fixe;

  @override
  State<MaquetteGroupeMenu> createState() => _MaquetteGroupeMenuState();
}

class _MaquetteGroupeMenuState extends State<MaquetteGroupeMenu> {
  bool _ouvert = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            button: !widget.fixe,
            expanded: widget.fixe ? null : _ouvert,
            label: widget.titre,
            child: Material(
            color: MaquetteTokens.blanc,
            child: InkWell(
                onTap: widget.fixe
                    ? null
                    : () => setState(() => _ouvert = !_ouvert),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    IconeLucide(
                      nom: widget.icone,
                      taille: 20,
                      couleur: MaquetteTokens.bleu,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.titre,
                        style: MaquetteTokens.texte(
                          taille: 15,
                          poids: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.compteur != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: MaquetteTokens.surface,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${widget.compteur}',
                          style: MaquetteTokens.texte(
                            taille: 12.5,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.bleu,
                            hauteur: 1,
                          ),
                        ),
                      ),
                    if (widget.compteur != null && widget.badge > 0)
                      const SizedBox(width: 8),
                    if (widget.badge > 0)
                      MaquettePastille(valeur: widget.badge, bordure: false),
                      if (!widget.fixe) ...[
                        const SizedBox(width: 8),
                        Icon(
                          _ouvert
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 22,
                          color: MaquetteTokens.gris,
                        ),
                      ],
                  ],
                ),
              ),
            ),
          ),
          ),
          if (widget.fixe || _ouvert)
            for (var i = 0; i < widget.lignes.length; i++) ...[
              const Divider(
                height: 1,
                thickness: 1,
                color: MaquetteTokens.ligne,
              ),
              widget.lignes[i],
            ],
        ],
      ),
    );
  }
}

/// Barre de retour des écrans poussés. Le mot Retour seul.
/// Aucune icône de retour.
class MaquetteBarreRetour extends StatelessWidget {
  const MaquetteBarreRetour({
    super.key,
    required this.titre,
    required this.onRetour,
  });

  final String titre;
  final VoidCallback onRetour;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border(
          bottom: BorderSide(color: MaquetteTokens.ligne, width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            children: [
              TextButton(
                onPressed: onRetour,
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(
                  'Retour',
                  style: MaquetteTokens.texte(
                    taille: 15,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MaquetteNomUneLigne(
                  texte: titre,
                  style: MaquetteTokens.texte(
                    taille: 19,
                    poids: FontWeight.w700,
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

/// Carte activité de la rangée horizontale de l'accueil.
class MaquetteActiviteCarte {
  const MaquetteActiviteCarte({
    required this.titre,
    required this.ligneDate,
    required this.ligneLieu,
    required this.onTap,
  });

  final String titre;
  final String ligneDate;
  final String ligneLieu;
  final VoidCallback onTap;
}

/// Activités horizontales. Carte 82 pour cent de la largeur utile.
/// Glissement avec accrochage. Points dessous. Toucher ouvre la lecture.
class MaquetteActivitesHorizontales extends StatefulWidget {
  const MaquetteActivitesHorizontales({super.key, required this.activites});

  final List<MaquetteActiviteCarte> activites;

  @override
  State<MaquetteActivitesHorizontales> createState() =>
      _MaquetteActivitesHorizontalesState();
}

class _MaquetteActivitesHorizontalesState
    extends State<MaquetteActivitesHorizontales> {
  int _page = 0;
  PageController? _controleur;
  double _fraction = 0;

  @override
  void dispose() {
    _controleur?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.activites.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Aucune activité à venir.',
            style: MaquetteTokens.texte(
              taille: 14,
              couleur: MaquetteTokens.gris,
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: SizedBox(
            height: 176,
            child: LayoutBuilder(
              builder: (context, contraintes) {
                final largeurUtile = contraintes.maxWidth;
                final largeurCarte = (largeurUtile - 16) * 0.82 + 12;
                final fraction = largeurUtile > 0
                        ? (largeurCarte / largeurUtile).clamp(0.5, 1.0)
                        : 0.82;
                if (_controleur == null ||
                    (_fraction - fraction).abs() > 0.001) {
                  _controleur?.dispose();
                  _fraction = fraction;
                  _controleur = PageController(
                    viewportFraction: fraction,
                    initialPage: _page,
                  );
                }
                return PageView.builder(
                  controller: _controleur,
                  padEnds: false,
                  itemCount: widget.activites.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, index) {
                    final activite = widget.activites[index];
                    return Padding(
                      padding: const EdgeInsets.only(right: 12, bottom: 8),
                      child: Material(
                        color: MaquetteTokens.blanc,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: activite.onTap,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: const BoxDecoration(
                                    color: MaquetteTokens.surface,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: IconeLucide(
                                      nom: 'calendar',
                                      taille: 22,
                                      couleur: MaquetteTokens.bleu,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  activite.titre,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: MaquetteTokens.texte(
                                    taille: 16.5,
                                    poids: FontWeight.w700,
                                    hauteur: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  activite.ligneDate,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MaquetteTokens.texte(
                                    taille: 13.5,
                                    couleur: MaquetteTokens.gris,
                                  ),
                                ),
                                if (activite.ligneLieu.isNotEmpty)
                                  Text(
                                    activite.ligneLieu,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: MaquetteTokens.texte(
                                      taille: 13.5,
                                      couleur: MaquetteTokens.gris,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.activites.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == _page
                      ? MaquetteTokens.bleu
                      : MaquetteTokens.ligne,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Pastille blanche translucide sur la carte culte bleue.
class MaquettePastilleCulte extends StatelessWidget {
  const MaquettePastilleCulte({
    super.key,
    required this.icone,
    required this.texte,
  });

  final String icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconeLucide(nom: icone, taille: 16, couleur: MaquetteTokens.blanc),
          const SizedBox(width: 6),
          Text(
            texte,
            style: MaquetteTokens.texte(
              taille: 13,
              poids: FontWeight.w600,
              couleur: MaquetteTokens.blanc,
              hauteur: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte culte bleue de l'accueil. Rayon 20, marge interne 18.
class MaquetteCarteCulte extends StatelessWidget {
  const MaquetteCarteCulte({
    super.key,
    required this.nomEglise,
    required this.etiquette,
    required this.titre,
    required this.details,
    required this.pastilles,
    required this.onTap,
  });

  final String nomEglise;
  final String etiquette;
  final String titre;
  final List<String> details;
  final List<MaquettePastilleCulte> pastilles;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const MaquetteLogo(taille: 32, surBleu: true),
                    const SizedBox(width: 9),
                    Expanded(
                      child: MaquetteNomUneLigne(
                        texte: nomEglise,
                        style: MaquetteTokens.texte(
                          taille: 15,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.blanc,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  etiquette.toUpperCase(),
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  titre,
                  style: MaquetteTokens.texte(
                    taille: 21,
                    poids: FontWeight.w800,
                    couleur: MaquetteTokens.blanc,
                    hauteur: 1.2,
                  ),
                ),
                for (final detail in details) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: MaquetteTokens.texte(
                      taille: 14.5,
                      couleur: MaquetteTokens.blanc.withValues(alpha: 0.92),
                      hauteur: 1.45,
                    ),
                  ),
                ],
                if (pastilles.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: pastilles),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Entrée de la barre fixe à trois entrées.
class MaquetteEntree {
  const MaquetteEntree({required this.icone, required this.libelle});

  final String icone;
  final String libelle;
}

/// Barre fixe à trois entrées claires, hauteur 48.
/// Fond blanc, rayon 12, actif bleu texte blanc, inactif gris.
/// Elle reste visible au dessus du contenu qui défile.
/// Jamais en fin de liste. Jamais derrière la pilule.
class MaquetteBarreEntrees extends StatelessWidget {
  const MaquetteBarreEntrees({
    super.key,
    required this.entrees,
    required this.indexActif,
    required this.onTap,
  }) : assert(entrees.length == 3);

  final List<MaquetteEntree> entrees;
  final int indexActif;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (var i = 0; i < entrees.length; i++) Expanded(child: _entree(i)),
        ],
      ),
    );
  }

  Widget _entree(int index) {
    final entree = entrees[index];
    final actif = indexActif == index;
    final couleur = actif ? MaquetteTokens.blanc : MaquetteTokens.gris;
    return Semantics(
      button: true,
      selected: actif,
      label: entree.libelle,
      child: Material(
        color: actif ? MaquetteTokens.bleu : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => onTap(index),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconeLucide(nom: entree.icone, taille: 18, couleur: couleur),
                  const SizedBox(width: 6),
                  Text(
                    entree.libelle,
                    maxLines: 1,
                    style: MaquetteTokens.texte(
                      taille: 13.5,
                      poids: FontWeight.w700,
                      couleur: couleur,
                      hauteur: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton d'action clair, hauteur 48, aligné sur la barre d'entrées.
/// Bleu plein, texte blanc, taille raisonnable, contraste net.
class MaquetteBoutonAction extends StatelessWidget {
  const MaquetteBoutonAction({
    super.key,
    required this.icone,
    required this.libelle,
    required this.onTap,
  });

  final String icone;
  final String libelle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: MaquetteTokens.bleu,
          foregroundColor: MaquetteTokens.blanc,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: IconeLucide(
          nom: icone,
          taille: 18,
          couleur: MaquetteTokens.blanc,
        ),
        label: Text(
          libelle,
          style: MaquetteTokens.texte(
            taille: 14.5,
            poids: FontWeight.w700,
            couleur: MaquetteTokens.blanc,
            hauteur: 1,
          ),
        ),
      ),
    );
  }
}
