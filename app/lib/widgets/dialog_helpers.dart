import 'package:flutter/material.dart';

import '../utils/format.dart';

/// Champ de saisie standard pour les dialogues de création des modules.
/// [aide] : aide concrète sous le libellé (exemple plutôt que règle,
/// inspiration e-justice.ci — Tranche Formulaires P0, 21/11/2026).
Widget dialogTextField({
  required TextEditingController controller,
  required String label,
  TextInputType keyboardType = TextInputType.text,
  String? hintText,
  String? aide,
  int maxLines = 1,
  bool obscureText = false,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        helperText: aide,
        helperMaxLines: 2,
        isDense: true,
      ),
    ),
  );
}

/// Mention en tête de formulaire : « (*) Champs obligatoires »
/// (inspiration e-justice.ci, Tranche Formulaires P0).
const Widget mentionChampsObligatoires = Padding(
  padding: EdgeInsets.only(bottom: 12),
  child: Text(
    '(*) Champs obligatoires',
    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
  ),
);

/// Champ de date avec bouton calendrier qui remplit le champ.
/// Le champ affiche la date en français (jj/mm/aaaa) ; le [controller]
/// garde la valeur ISO (AAAA-MM-JJ) attendue par l'API et par les
/// validations qui comparent les dates entre elles.
Widget dialogDateField({
  required BuildContext context,
  required TextEditingController controller,
  required String label,
}) {
  return _DialogDateField(controller: controller, label: label);
}

class _DialogDateField extends StatefulWidget {
  const _DialogDateField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  State<_DialogDateField> createState() => _DialogDateFieldState();
}

class _DialogDateFieldState extends State<_DialogDateField> {
  late final TextEditingController _displayController;

  @override
  void initState() {
    super.initState();
    _displayController = TextEditingController(
      text: _versFrancais(widget.controller.text),
    );
  }

  @override
  void dispose() {
    _displayController.dispose();
    super.dispose();
  }

  /// « 2026-11-11 » → « 11/11/2026 » (texte déjà français ou vide inchangé).
  static String _versFrancais(String iso) {
    if (iso.isEmpty) return iso;
    final parsed = parseDate(iso);
    return parsed == null ? iso : formatDateSeule(parsed);
  }

  static String _versIso(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _displayController,
        keyboardType: TextInputType.datetime,
        readOnly: true,
        decoration: InputDecoration(
          labelText: widget.label,
          isDense: true,
          suffixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        onTap: () async {
          final initial = parseDate(widget.controller.text) ?? DateTime.now();
          final initialDate =
              initial.isBefore(DateTime(2000))
                  ? DateTime(2000)
                  : initial.isAfter(DateTime(2100))
                  ? DateTime(2100)
                  : initial;
          final picked = await showDatePicker(
            context: context,
            initialDate: initialDate,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            locale: const Locale('fr'),
            helpText: 'Choisir une date',
          );
          if (picked != null) {
            widget.controller.text = _versIso(picked);
            _displayController.text = formatDateSeule(picked);
          }
        },
      ),
    );
  }
}

/// Champ d'heure avec sélecteur, comme [dialogDateField] pour la date :
/// le [controller] garde « HH:mm », l'affichage suit le sélecteur.
Widget dialogTimeField({
  required TextEditingController controller,
  required String label,
}) {
  return _DialogTimeField(controller: controller, label: label);
}

class _DialogTimeField extends StatefulWidget {
  const _DialogTimeField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  State<_DialogTimeField> createState() => _DialogTimeFieldState();
}

class _DialogTimeFieldState extends State<_DialogTimeField> {
  late final TextEditingController _displayController;

  @override
  void initState() {
    super.initState();
    _displayController = TextEditingController(text: widget.controller.text);
  }

  @override
  void dispose() {
    _displayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _displayController,
        readOnly: true,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'Choisir l’heure',
          isDense: true,
          suffixIcon: const Icon(Icons.access_time_outlined),
        ),
        onTap: () async {
          final maintenant = TimeOfDay.now();
          final choisi = await showTimePicker(
            context: context,
            initialTime: maintenant,
            helpText: 'Choisir l’heure',
          );
          if (choisi != null) {
            final hhmm =
                '${choisi.hour.toString().padLeft(2, '0')}:${choisi.minute.toString().padLeft(2, '0')}';
            widget.controller.text = hhmm;
            _displayController.text = hhmm;
          }
        },
      ),
    );
  }
}

/// Dialogue de confirmation de suppression. Renvoie vrai si confirmé.
Future<bool> confirmDelete(BuildContext context, String message) async {
  final result = await showDialog<bool>(
    context: context,
    builder:
        (context) => AlertDialog(
          // Maquette : titre de dialogue 17 px (.dialog h4).
          title: const Text('Supprimer ?', style: TextStyle(fontSize: 17)),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB3261E),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Supprimer'),
            ),
          ],
        ),
  );
  return result ?? false;
}

/// Petit menu déroulant de choix simple (valeur → libellé).
/// [aide] : aide concrète sous le libellé (Tranche Formulaires P0).
/// Réservé aux courtes listes (2 à 7 choix) : pour les longues listes
/// (membres…), utiliser le sélecteur avec recherche.
Widget dialogDropdown<T>({
  required T? value,
  required String label,
  required Map<T, String> options,
  required ValueChanged<T?> onChanged,
  String? aide,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      initialValue: value,
      // Pleine largeur du dialogue : le menu s'ouvre alors aligné sur
      // le champ, sans dépasser sur le champ voisin (photo 3).
      isExpanded: true,
      menuMaxHeight: 300,
      decoration: InputDecoration(
        labelText: label,
        helperText: aide,
        helperMaxLines: 2,
        isDense: true,
      ),
      items:
          options.entries
              .map(
                (e) => DropdownMenuItem<T>(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // Maquette : valeur de champ 13,5 px (.fld .val).
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 15.5),
                  ),
                ),
              )
              .toList(),
      onChanged: onChanged,
    ),
  );
}

/// Champ de recherche standard en tête de liste.
///
/// [iconePrefixe] remplace la loupe Material par défaut : les vues
/// admin passent le SVG recherche de la maquette ESC (T2 icônes),
/// les autres vues gardent Icons.search. L'icône de recherche est à
/// 16 px par défaut (point 4).
/// Champ de recherche (maquette : dans une carte blanche, bordure
/// #E7E1F2, rayon 16). [dansCarte] enlève la marge externe du
/// champ, l'appelant fournit la carte.
Widget searchField({
  required TextEditingController controller,
  required ValueChanged<String> onChanged,
  String label = 'Rechercher',
  Widget? iconePrefixe,
  bool dansCarte = false,
}) {
  return Padding(
    padding:
        dansCarte ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        // Conteneur fixe 48 px (correction web27) : le préfixe
        // impose 48 px minimum à son enfant, ce qui gonflait la
        // loupe SVG à 48 px. Le conteneur recentre le SVG à 16 px.
        prefixIcon:
            iconePrefixe == null
                ? const Icon(Icons.search, size: 16)
                : SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(child: iconePrefixe),
                ),
      ),
    ),
  );
}

/// Affiche un dialogue de création/édition : [fields] puis Annuler/Valider.
/// [onSave] n'est appelé que si [isValid] est vrai.
/// [messageInvalide] : message précis affiché quand [isValid] est faux
/// (« Entrez un nom de famille… »), au lieu du générique par défaut
/// (Tranche Formulaires P0 : messages d'erreur précis, pas génériques).
///
/// Mise en page (photo 3) : largeur limitée à 520 px sur tablette et
/// ordinateur, pleine largeur sur téléphone, champs empilés un par ligne
/// dans une zone défilante, boutons côte à côte en bas, 48 px de haut.
/// Les boutons ne passent plus par `actions` : sur un dialogue étroit,
/// la barre d'actions les empilait à la verticale.
Future<void> showCreateDialog({
  required BuildContext context,
  required String title,
  required String saveLabel,
  required List<Widget> fields,
  required bool Function() isValid,
  required Future<void> Function() onSave,
  String? messageInvalide,
}) async {
  await showDialog<void>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          // Maquette : titre de dialogue 17 px (.dialog h4).
          title: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: fields,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Annuler'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          if (!isValid()) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              SnackBar(
                                content: Text(
                                  messageInvalide ??
                                      'Vérifiez les champs du formulaire.',
                                ),
                              ),
                            );
                            return;
                          }
                          Navigator.of(dialogContext).pop();
                          await onSave();
                        },
                        child: Text(saveLabel),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
  );
}
