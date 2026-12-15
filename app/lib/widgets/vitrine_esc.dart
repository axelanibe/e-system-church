import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/composants.dart';
import 'en_tete_esc.dart';
import 'logo_app.dart';

/// Composants vitrine du lot 2. Accueils mère, annexe et fidèle,
/// connexion et inscriptions. Même grille partout, marges de 20 px,
/// listes plates, séparateurs fins, icônes Lucide grises, un seul
/// bouton bleu par écran, en bas.

/// Titre de section sobre, texte noir, 17 px gras.
class TitreSectionEsc extends StatelessWidget {
  final String titre;

  const TitreSectionEsc({super.key, required this.titre});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
      child: Text(
        titre,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: PaletteEsc.texte,
        ),
      ),
    );
  }
}

/// Bloc de mise en avant maquette. Carte blanche, rayon 16,
/// intérieur 16 px. Aucun carré ancien.
class BlocGrisEsc extends StatelessWidget {
  final Widget enfant;
  final VoidCallback? onTap;

  const BlocGrisEsc({super.key, required this.enfant, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: enfant),
        ),
      ),
    );
  }
}

/// Ligne plate de liste. Icône Lucide grise, titre entier sur une
/// ligne, sous titre gris facultatif, chevron si la ligne s'ouvre,
/// séparateur fin en bas sauf demande contraire. Cible 56 px min.
class LignePlateEsc extends StatelessWidget {
  final String? icone;
  final String titre;
  final String? sousTitre;
  final VoidCallback? onTap;
  final bool separateur;
  final Widget? fin;

  const LignePlateEsc({
    super.key,
    this.icone,
    required this.titre,
    this.sousTitre,
    this.onTap,
    this.separateur = true,
    this.fin,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Container(
              color: Colors.transparent,
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  if (icone != null) ...[
                    IconeLucide(
                      nom: icone!,
                      taille: 22,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NomUneLigne(
                          texte: titre,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (sousTitre != null)
                          Text(
                            sousTitre!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (fin != null) ...[const SizedBox(width: 12), fin!],
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.surface),
      ],
    );
  }
}

/// Un chiffre réel, valeur et libellé.
typedef ChiffreEsc = ({String valeur, String libelle, VoidCallback? onTap});

/// Chiffres en cartes maquette. Carte blanche, rayon 16,
/// valeur noire grasse, libellé gris. Aucun carré ancien.
class ChiffresEsc extends StatelessWidget {
  final List<ChiffreEsc> chiffres;

  const ChiffresEsc({super.key, required this.chiffres});

  Widget _cellule(ChiffreEsc chiffre) {
    return Material(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: chiffre.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NomUneLigne(
                texte: chiffre.valeur,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                chiffre.libelle,
                maxLines: 2,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  height: 1.2,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final colonnes =
            chiffres.length > 3 && contraintes.maxWidth < 560
                ? 2
                : chiffres.length;
        if (colonnes <= 0) return const SizedBox.shrink();
        return Column(
          children: [
            for (var debut = 0; debut < chiffres.length; debut += colonnes) ...[
              if (debut > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = debut; i < debut + colonnes; i++) ...[
                      if (i > debut) const SizedBox(width: 8),
                      Expanded(
                        child:
                            i < chiffres.length
                                ? _cellule(chiffres[i])
                                : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Une action rapide, icône Lucide grise et libellé entier.
typedef ActionRapideEsc = ({String icone, String libelle, VoidCallback onTap});

/// Actions rapides en tuiles plates égales. Icône grise dans un
/// rond gris, libellé noir sur une ligne, cible de 48 px minimum.
class ActionsRapidesEsc extends StatelessWidget {
  final List<ActionRapideEsc> actions;

  const ActionsRapidesEsc({super.key, required this.actions});

  Widget _action(ActionRapideEsc action) {
    return Material(
      color: PaletteEsc.blanc,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PaletteEsc.ligne),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: PaletteEsc.bleuPale,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: action.icone,
                    taille: 22,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              NomUneLigne(
                texte: action.libelle,
                alignment: Alignment.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Grille sobre, quatre accès par rangée au maximum, pour
    // garder des libellés lisibles à 390 px.
    final rangees = <List<ActionRapideEsc>>[];
    for (var i = 0; i < actions.length; i += 4) {
      rangees.add(actions.skip(i).take(4).toList());
    }
    return Column(
      children: [
        for (var r = 0; r < rangees.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child:
                      i < rangees[r].length
                          ? _action(rangees[r][i])
                          : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Bouton secondaire gris pleine largeur. Jamais bleu, le bleu
/// reste au bouton du bas.
class BoutonSecondaireEsc extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const BoutonSecondaireEsc({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(onPressed: onPressed, child: Text(label)),
    );
  }
}

/// État vide honnête, une ligne grise. Rien d'inventé.
class EtatVideEsc extends StatelessWidget {
  final String message;

  const EtatVideEsc({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
    );
  }
}

/// Entrée vitrine, maquette exacte. Logo pro transparent intact
/// en 88 px, nom 27, slogan bleu foncé, badge essai sur l'entrée
/// seulement. Aucune pastille, aucune écriture superflue.
class EnTeteMarqueEsc extends StatelessWidget {
  final bool avecBadgeEssai;
  final VoidCallback? onLogo;

  const EnTeteMarqueEsc({super.key, this.avecBadgeEssai = false, this.onLogo});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -215,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 330,
                height: 330,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFDCE9FD),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -150,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFDCE9FD),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
            child: Column(
              children: [
                LogoAccueilMaquette(
                  onTap: onLogo,
                  child: const LogoApp(taille: 88, anime: true),
                ),
                const SizedBox(height: 16),
                const Text(
                  'e-System Church',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.7,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'L’église sans frontière',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.bleuFonce,
                  ),
                ),
                if (avecBadgeEssai) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: PaletteEsc.bleuPale,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconeLucide(
                          nom: 'check',
                          taille: 16,
                          couleur: PaletteEsc.bleuFonce,
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Essai gratuit, 30 jours, sans carte',
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: PaletteEsc.bleuFonce,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton d'entrée plat, maquette exacte. Hauteur 64, rayon 16,
/// icône 22 dans un rond 42, titre 16 gras, sous titre 13.
/// Connexion en bleu plein, les autres en blanc bordé fin.
class BoutonEntreeEsc extends StatelessWidget {
  final String icone;
  final String titre;
  final String sousTitre;
  final bool principal;
  final VoidCallback onTap;

  const BoutonEntreeEsc({
    super.key,
    required this.icone,
    required this.titre,
    required this.sousTitre,
    this.principal = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final avant = principal ? PaletteEsc.blanc : PaletteEsc.texte;
    return Material(
      color: principal ? PaletteEsc.bleu : PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: null,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color:
                      principal
                          ? PaletteEsc.blanc.withValues(alpha: 0.18)
                          : PaletteEsc.bleuPale,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: icone,
                    taille: 22,
                    couleur: principal ? PaletteEsc.blanc : PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: avant,
                      ),
                    ),
                    Text(
                      sousTitre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color:
                            principal
                                ? PaletteEsc.blanc.withValues(alpha: 0.86)
                                : PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Champ de formulaire aligné. Libellé noir au dessus, saisie de
/// 16 px minimum par le thème, même hauteur partout.
class ChampEsc extends StatelessWidget {
  final TextEditingController controller;
  final String libelle;
  final String? aide;
  final bool masque;
  final Widget? prefixe;
  final Widget? suffixe;
  final TextInputType? clavier;
  final TextInputAction? action;
  final TextCapitalization capitalisation;
  final List<TextInputFormatter>? formateurs;
  final TextAlign alignement;
  final TextStyle? styleSaisie;
  final void Function(String)? onSubmitted;
  final String? Function(String?)? validateur;

  const ChampEsc({
    super.key,
    required this.controller,
    required this.libelle,
    this.aide,
    this.masque = false,
    this.prefixe,
    this.suffixe,
    this.clavier,
    this.action,
    this.capitalisation = TextCapitalization.none,
    this.formateurs,
    this.alignement = TextAlign.start,
    this.styleSaisie,
    this.onSubmitted,
    this.validateur,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          obscureText: masque,
          keyboardType: clavier,
          textInputAction: action,
          textCapitalization: capitalisation,
          inputFormatters: formateurs,
          textAlign: alignement,
          style: styleSaisie,
          onFieldSubmitted: onSubmitted,
          validator: validateur,
          decoration: InputDecoration(
            hintText: aide,
            prefix: prefixe,
            suffixIcon: suffixe,
            filled: true,
            fillColor: PaletteEsc.blanc,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.rouge),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.rouge, width: 1.5),
            ),
            errorStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.rouge,
            ),
          ),
        ),
      ],
    );
  }
}

/// Œil du mot de passe, gris, cible de 48 px.
class OeilMotDePasseEsc extends StatelessWidget {
  final bool masque;
  final VoidCallback onTap;

  const OeilMotDePasseEsc({
    super.key,
    required this.masque,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: masque ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
      icon: IconeLucide(
        nom: masque ? 'eye' : 'eye-off',
        couleur: PaletteEsc.texteSecondaire,
        taille: 22,
      ),
    );
  }
}

/// Recherche pilule des listes, lot 6. Surface grise, loupe
/// Lucide grise, saisie de 16 px, cible de 48 px.
class ChampRechercheEsc extends StatelessWidget {
  final TextEditingController controller;
  final String aide;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const ChampRechercheEsc({
    super.key,
    required this.controller,
    required this.aide,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 16,
        color: PaletteEsc.texte,
      ),
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        hintText: aide,
        filled: true,
        fillColor: PaletteEsc.surface,
        prefixIcon: const SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: IconeLucide(
              nom: 'search',
              taille: 20,
              couleur: PaletteEsc.texteSecondaire,
            ),
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: PaletteEsc.bleu),
        ),
      ),
    );
  }
}

/// Titre de liste avec action à droite, plus gris ou trois
/// points. Titre entier sur une ligne.
class TitreListeEsc extends StatelessWidget {
  final String titre;
  final Widget? action;

  const TitreListeEsc({super.key, required this.titre, this.action});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: NomUneLigne(
            texte: titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}
