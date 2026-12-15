import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'filtre_deroulant_maquette.dart';

/// Composants Membres de la maquette validée.
/// Entête selon onglet actif, aucun flottant dans les listes,
/// Qui gère avec responsable nommé, remplacé ou révoqué.

/// Bouton création entête. Pilule bleue 44, plus et nom court.
class BoutonCreationEnteteMaquette extends StatelessWidget {
  final String libelleCourt;
  final String tooltip;
  final VoidCallback? onPressed;

  const BoutonCreationEnteteMaquette({
    super.key,
    required this.libelleCourt,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: PaletteEsc.bleu,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '+',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      height: 1,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    libelleCourt,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: PaletteEsc.blanc,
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

/// Bouton icône entête. Cercle 44, surface ou bleu plein.
class BoutonIconeEnteteMaquette extends StatelessWidget {
  final String icone;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool bleu;
  final bool fondBlanc;

  const BoutonIconeEnteteMaquette({
    super.key,
    required this.icone,
    required this.tooltip,
    required this.onPressed,
    this.bleu = false,
    this.fondBlanc = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: bleu ? PaletteEsc.bleu : (fondBlanc ? PaletteEsc.blanc : PaletteEsc.surface),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: IconeLucide(
                  nom: icone,
                  taille: 22,
                  couleur: bleu ? PaletteEsc.blanc : PaletteEsc.texte,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Section Qui gère. Responsable réel ou absent dit honnêtement.
/// Nommer, remplacer, révoquer et historique par toucher.
/// Accès limité affiché, périmètre serveur dit en rapport.
class QuiGereMaquette extends StatelessWidget {
  final String entiteNom;
  final String? responsableNom;
  final String roleLibelle;
  final bool peutGerer;
  final VoidCallback? onNommer;
  final VoidCallback? onRemplacer;
  final VoidCallback? onRevoquer;
  final VoidCallback? onHistorique;

  const QuiGereMaquette({
    super.key,
    required this.entiteNom,
    required this.responsableNom,
    required this.roleLibelle,
    required this.peutGerer,
    this.onNommer,
    this.onRemplacer,
    this.onRevoquer,
    this.onHistorique,
  });

  Future<void> _actions(BuildContext context) async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    responsableNom ?? entiteNom,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                if (peutGerer && onRemplacer != null)
                  LigneMaquette(
                    icone: 'flag',
                    titre: 'Remplacer',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('remplacer'),
                  ),
                if (peutGerer && onRevoquer != null)
                  LigneMaquette(
                    icone: 'x',
                    titre: 'Révoquer',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('revoquer'),
                  ),
                if (onHistorique != null)
                  LigneMaquette(
                    icone: 'clock',
                    titre: 'Historique',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('historique'),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (choix == 'remplacer') onRemplacer?.call();
    if (choix == 'revoquer') onRevoquer?.call();
    if (choix == 'historique') onHistorique?.call();
  }

  @override
  Widget build(BuildContext context) {
    final absent = responsableNom == null || responsableNom!.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Qui gère',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.17,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: PaletteEsc.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconeLucide(
                      nom: 'lock',
                      taille: 14,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Accès limité',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (absent) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: PaletteEsc.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'flag',
                      taille: 22,
                      couleur: PaletteEsc.bleu,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Responsable absent',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      Text(
                        '$entiteNom doit avoir un responsable nommé.',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const EtatVideMaquette(message: 'Personne nommée'),
        ] else
          ListeMaquette(
            bas: 0,
            enfants: [
              LigneMaquette(
                icone: 'user-check',
                titre: responsableNom!,
                sousTitre: roleLibelle,
                separateur: false,
                onTap: () => _actions(context),
              ),
            ],
          ),
        if (peutGerer && onNommer != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Material(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onNommer,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const IconeLucide(
                        nom: 'flag',
                        taille: 20,
                        couleur: PaletteEsc.bleu,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          absent
                              ? 'Nommer un responsable'
                              : 'Nommer une personne',
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.bleu,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
