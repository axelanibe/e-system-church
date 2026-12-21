import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../utils/modeles_financiers.dart';
import '../utils/villes_pays.dart';

/// Modèle de rapport verrouillé par le pays d'inscription.
///
/// Un seul modèle, aucun choix, aucun menu. Le pays stocké à
/// l'inscription décide, comme la maquette exacte. Le libellé
/// Verrouillé reste visible.
class RapportVerrouilleMaquette extends StatelessWidget {
  /// Code ISO du pays d'inscription stocké, par exemple CI.
  final String? paysIso;

  /// Modèle stocké serveur, repli si une ancienne réponse a
  /// perdu le pays. Pays connu reste prioritaire.
  final String? modeleCode;

  const RapportVerrouilleMaquette({
    super.key,
    required this.paysIso,
    this.modeleCode,
  });

  /// Code du seul modèle permis pour ce pays.
  static String codeModelePourPays(String? paysIso, [String? modeleCode]) {
    final code = modeleFinancierPropose(paysIso);
    if (code != 'generique') return code;
    final stocke = (modeleCode ?? '').trim();
    return modelesFinanciers.any((m) => m.code == stocke)
        ? stocke
        : 'generique';
  }

  static String nomPays(String? paysIso) {
    return switch ((paysIso ?? '').trim().toUpperCase()) {
      'CI' => 'Côte d’Ivoire',
      'CA' => 'Canada',
      'FR' => 'France',
      'GB' => 'Royaume-Uni',
      'US' => 'États-Unis',
      'SN' => 'Sénégal',
      'ML' => 'Mali',
      'BF' => 'Burkina Faso',
      'NE' => 'Niger',
      'TG' => 'Togo',
      'BJ' => 'Bénin',
      'GW' => 'Guinée-Bissau',
      _ => 'Pays d’inscription',
    };
  }

  @override
  Widget build(BuildContext context) {
    final code = codeModelePourPays(paysIso, modeleCode);
    final modele = modeleFinancierParCode(code);
    final iso =
        (paysIso ?? '').trim().isEmpty
            ? modele.paysIso
            : (paysIso ?? '').trim().toUpperCase();
    final titre = code == 'sycebnl' ? '${nomPays(iso)}, SYCEBNL' : modele.titre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
          child: Text(
            'Modèle de rapport',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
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
                child: Center(
                  child: Text(
                    drapeauPays(iso).isEmpty ? '🏳' : drapeauPays(iso),
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    const Text(
                      'Pays d’inscription',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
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
                      'Verrouillé',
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
        if (modele.autorite.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
            child: Text(
              '${modele.type} · ${modele.autorite}\n'
              'Échéance, ${modele.echeance}\n'
              'Conditions, ${modele.conditions}\n'
              'Champs, ${modele.champs}\n'
              'Dépôt officiel par l’église.',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                height: 1.35,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
      ],
    );
  }
}
