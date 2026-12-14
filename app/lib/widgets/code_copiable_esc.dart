import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../config/icones_lucide.dart';
import '../maquette/tokens.dart';
import 'common_widgets.dart';

/// Code copiable et partageable, maquette exacte.
/// Libellé gris, code une ligne sélectionnable, Copier et Partager
/// en pilules douces. Le partage envoie le code seul, ou le texte
/// complet fourni par l'écran appelant.
class CodeCopiableEsc extends StatelessWidget {
  final String libelle;
  final String code;
  final String? textePartage;

  const CodeCopiableEsc({
    super.key,
    required this.libelle,
    required this.code,
    this.textePartage,
  });

  Future<void> _copier(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (context.mounted) showSuccess(context, 'Code copié.');
  }

  Future<void> _partager(BuildContext context) async {
    try {
      await SharePlus.instance.share(
        ShareParams(text: textePartage ?? code, subject: libelle),
      );
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  Widget _bouton(
    BuildContext context, {
    required String icone,
    required String texte,
    required VoidCallback onTap,
  }) {
    return Material(
      color: MaquetteTokens.surface,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeLucide(
                  nom: icone,
                  taille: 18,
                  couleur: MaquetteTokens.bleu,
                ),
                const SizedBox(width: 7),
                Text(
                  texte,
                  maxLines: 1,
                  style: MaquetteTokens.texte(
                    taille: 14,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.bleu,
                    hauteur: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            libelle,
            style: MaquetteTokens.texte(
              taille: 13,
              poids: FontWeight.w700,
              couleur: MaquetteTokens.gris,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            code,
            maxLines: 1,
            style: MaquetteTokens.texte(
              taille: 17,
              poids: FontWeight.w800,
              hauteur: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _bouton(
                context,
                icone: 'copy',
                texte: 'Copier',
                onTap: () => _copier(context),
              ),
              _bouton(
                context,
                icone: 'send',
                texte: 'Partager',
                onTap: () => _partager(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
