import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Feuille basse de formulaire, téléphone et logiciel.
/// Contenu défilant, actions toujours visibles en bas, clavier
/// pris en compte : aucun champ coupé, saisie toujours visible.
Future<bool?> montrerFeuilleFormulaire(
  BuildContext context, {
  required String titre,
  required List<Widget> Function(StateSetter setLocal) champs,
  required String valider,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: PaletteEsc.blanc,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (feuille) {
      return StatefulBuilder(
        builder: (feuille, setLocal) {
          final clavier = MediaQuery.viewInsetsOf(feuille).bottom;
          final hauteurMax = MediaQuery.sizeOf(feuille).height * 0.92;
          return Padding(
            padding: EdgeInsets.only(bottom: clavier),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: hauteurMax),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: PaletteEsc.ligne,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          titre,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: champs(setLocal),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(feuille).pop(false),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          child: const Text('Annuler'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => Navigator.of(feuille).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: PaletteEsc.bleu,
                            minimumSize: const Size(0, 48),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 22),
                          ),
                          child: Text(valider),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Champ de formulaire : étiquette au-dessus, jamais flottante,
/// saisie 16 px toujours visible, focus défilé dans la feuille.
Widget champFormulaire(
  TextEditingController controleur,
  String etiquette, {
  String? indice,
  TextInputType? clavier,
  bool autofocus = false,
  TextInputAction action = TextInputAction.next,
  int maxLines = 1,
}) {
  return Builder(
    builder: (context) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiquette,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controleur,
            keyboardType: clavier,
            autofocus: autofocus,
            textInputAction: action,
            maxLines: maxLines,
            style: const TextStyle(fontSize: 16, color: PaletteEsc.texte),
            onTap: () {
              Future<void>.delayed(const Duration(milliseconds: 320), () {
                if (context.mounted) {
                  Scrollable.ensureVisible(
                    context,
                    alignment: 0.25,
                    duration: const Duration(milliseconds: 220),
                  );
                }
              });
            },
            decoration: InputDecoration(
              hintText: indice,
              hintStyle: const TextStyle(
                fontSize: 16,
                color: PaletteEsc.texteSecondaire,
              ),
              floatingLabelBehavior: FloatingLabelBehavior.never,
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
                borderSide:
                    const BorderSide(color: PaletteEsc.bleu, width: 1.5),
              ),
            ),
          ),
        ],
      );
    },
  );
}
