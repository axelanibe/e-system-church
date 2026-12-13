import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'en_tete_esc.dart';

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

/// Bloc gris de mise en avant. Surface grise, rayon 12, intérieur
/// 16 px. Culte du jour, prochain culte, verset du jour.
class BlocGrisEsc extends StatelessWidget {
  final Widget enfant;
  final VoidCallback? onTap;

  const BlocGrisEsc({super.key, required this.enfant, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PaletteEsc.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: enfant),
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
                      taille: 24,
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
                  if (fin != null) ...[
                    const SizedBox(width: 12),
                    fin!,
                  ] else if (onTap != null) ...[
                    const SizedBox(width: 12),
                    const IconeLucide(
                      nom: 'chevron-right',
                      taille: 20,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                  ],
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

/// Quatre cellules égales sur une rangée. Valeur noire grasse,
/// libellé gris sur une ligne. Aucune pastille, aucune couleur.
class ChiffresEsc extends StatelessWidget {
  final List<ChiffreEsc> chiffres;

  const ChiffresEsc({super.key, required this.chiffres});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < chiffres.length; i++) ...[
            if (i > 0)
              const VerticalDivider(
                width: 1,
                thickness: 1,
                color: PaletteEsc.surface,
              ),
            Expanded(
              child: Material(
                color: PaletteEsc.blanc,
                child: InkWell(
                  onTap: chiffres[i].onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NomUneLigne(
                          texte: chiffres[i].valeur,
                          alignment: Alignment.center,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        NomUneLigne(
                          texte: chiffres[i].libelle,
                          alignment: Alignment.center,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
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
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: PaletteEsc.boutonSecondaire,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: action.icone,
                    taille: 22,
                    couleur: PaletteEsc.texte,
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

/// Monogramme ESC bleu centré, nom et slogan existant. En tête de
/// la connexion et des inscriptions.
class EnTeteMarqueEsc extends StatelessWidget {
  const EnTeteMarqueEsc({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        CircleAvatar(
          radius: 36,
          backgroundColor: PaletteEsc.bleu,
          child: Text(
            'ESC',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.blanc,
            ),
          ),
        ),
        SizedBox(height: 16),
        Text(
          'e-System Church',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'L’église sans frontières',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ],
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
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: PaletteEsc.texte,
          ),
        ),
        const SizedBox(height: 8),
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
      icon: Icon(
        masque ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: PaletteEsc.texteSecondaire,
        size: 22,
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
