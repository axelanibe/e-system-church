import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../screens/mes_eglises_screen.dart';
import '../state/app_state.dart';

/// Libellé « code · ville » de l'église active (maquette Charismatic
/// OS, en-tête) : code seul quand la ville est absente ou vide,
/// jamais inventée. Nom, code et ville viennent des données réelles
/// de l'église, comme les écrans existants le font.
String libelleCodeVilleEglise({required String code, String? ville}) {
  final v = ville?.trim() ?? '';
  if (v.isEmpty) return code;
  return '$code · $v';
}

/// Sélecteur d'église mère et annexe dans l'en-tête admin (maquette
/// Charismatic OS, en-tête) : nom de l'église active, code et ville
/// réels, chevron. Toucher ouvre « Mes églises », le sélecteur
/// existant (paginé, cherchable, tiroir), qui fait la bascule : rien
/// n'est dupliqué ici, et le bouton Messagerie en en-tête n'est pas
/// touché. Sans église connectée, rien ne s'affiche.
class SelecteurEgliseEnTete extends StatelessWidget {
  const SelecteurEgliseEnTete({super.key});

  @override
  Widget build(BuildContext context) {
    final church = context.watch<AppState>().church;
    if (church == null) return const SizedBox.shrink();
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MesEglisesScreen()),
      ),
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Tooltip(
        message: 'Changer d’église',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconeLucide(
                nom: 'church',
                taille: 16,
                couleur: PaletteAdmin.violet,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Nom long sur une seule ligne : la police se
                    // réduit jusqu'à ce que le nom entier tienne
                    // (FittedBox, maquette 6 déc. 2026).
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        church.name,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: AppFontSizes.s13,
                          fontWeight: FontWeight.bold,
                          color: PaletteAdmin.violet,
                        ),
                      ),
                    ),
                    Text(
                      libelleCodeVilleEglise(
                          code: church.code, ville: church.city),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppFontSizes.s11_5,
                        color: PaletteAdmin.texteAttenue,
                      ),
                    ),
                  ],
                ),
              ),
              const IconeLucide(
                nom: 'chevron-down',
                taille: 18,
                couleur: PaletteAdmin.violet,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
