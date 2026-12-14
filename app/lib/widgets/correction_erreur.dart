import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/corrections.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'common_widgets.dart';

/// Lot 8, correction des erreurs par l'église.
/// Trois points, Corriger, Supprimer, Historique pour l'admin.
/// Motif obligatoire pour corriger et pour supprimer.
/// Confirmation explicite avant suppression.
/// Fond blanc, bleu seul accent, boutons de 44 pixels au minimum,
/// aucune flèche.

const String choixCorrigerErreur = 'corriger_erreur';
const String choixSupprimerErreur = 'supprimer_erreur';
const String choixHistoriqueCorrection = 'historique_correction';

/// Entrées des trois points, à insérer dans le menu existant de
/// l'écran. Historique seulement pour l'admin de l'église, le
/// serveur refuse aussi les autres rôles.
List<PopupMenuItem<String>> itemsCorrectionMenu({required bool admin}) => [
  const PopupMenuItem(
    value: choixCorrigerErreur,
    height: 44,
    child: Text('Corriger'),
  ),
  if (admin)
    const PopupMenuItem(
      value: choixHistoriqueCorrection,
      height: 44,
      child: Text('Historique'),
    ),
  const PopupMenuItem(
    value: choixSupprimerErreur,
    height: 44,
    child: Text('Supprimer'),
  ),
];

/// Un champ corrigeable dans le dialogue Corriger.
class ChampCorrection {
  final String cle;
  final String label;
  final String valeur;
  final bool nombre;

  /// Choix fermés, valeur vers libellé. Vide pour un champ libre.
  final Map<String, String> choix;

  const ChampCorrection({
    required this.cle,
    required this.label,
    required this.valeur,
    this.nombre = false,
    this.choix = const {},
  });
}

ButtonStyle _boutonBleu() => FilledButton.styleFrom(
  backgroundColor: PaletteEsc.bleu,
  foregroundColor: PaletteEsc.blanc,
  minimumSize: const Size(88, 44),
);

ButtonStyle _boutonTexte() => TextButton.styleFrom(
  foregroundColor: PaletteEsc.texte,
  minimumSize: const Size(88, 44),
);

/// Dialogue Corriger. Seuls les champs changés partent au serveur,
/// avec le motif. Renvoie vrai si la correction est enregistrée.
Future<bool> ouvrirCorrectionErreur(
  BuildContext context, {
  required String entite,
  required String id,
  required String titre,
  required List<ChampCorrection> champs,
}) async {
  final controleurs = {
    for (final c in champs) c.cle: TextEditingController(text: c.valeur),
  };
  final choixActuels = {
    for (final c in champs.where((c) => c.choix.isNotEmpty)) c.cle: c.valeur,
  };
  final motifControleur = TextEditingController();
  var motifTouche = false;
  var enCours = false;
  String? erreur;

  final fait = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final motifValide = motifControleur.text.trim().length >= 2;
        return AlertDialog(
          backgroundColor: PaletteEsc.blanc,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(titre, style: const TextStyle(fontSize: 17)),
          content: SizedBox(
            width: 358,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final champ in champs) ...[
                    if (champ.choix.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: choixActuels[champ.cle],
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: champ.label,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: champ.choix.entries
                            .map(
                              (e) => DropdownMenuItem<String>(
                                value: e.key,
                                child: Text(
                                  e.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setDialogState(
                          () => choixActuels[champ.cle] = v ?? champ.valeur,
                        ),
                      )
                    else
                      TextField(
                        controller: controleurs[champ.cle],
                        keyboardType: champ.nombre
                            ? TextInputType.number
                            : TextInputType.text,
                        decoration: InputDecoration(
                          labelText: champ.label,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    key: const Key('correction-motif'),
                    controller: motifControleur,
                    maxLines: 2,
                    maxLength: 500,
                    onChanged: (_) => setDialogState(() => motifTouche = true),
                    decoration: InputDecoration(
                      labelText: 'Motif obligatoire',
                      hintText: 'Pourquoi cette correction',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      errorText: motifTouche && !motifValide
                          ? 'Motif obligatoire, 2 caractères au minimum.'
                          : null,
                    ),
                  ),
                  if (erreur != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      erreur!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              style: _boutonTexte(),
              onPressed: enCours ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const Key('correction-confirmer'),
              style: _boutonBleu(),
              onPressed: !motifValide || enCours
                  ? null
                  : () async {
                      final envoi = <String, dynamic>{};
                      for (final champ in champs) {
                        final nouvelle = champ.choix.isNotEmpty
                            ? (choixActuels[champ.cle] ?? champ.valeur)
                            : controleurs[champ.cle]!.text.trim();
                        if (nouvelle == champ.valeur.trim()) continue;
                        if (champ.nombre) {
                          final nombre = int.tryParse(
                            nouvelle.replaceAll(' ', ''),
                          );
                          if (nombre == null || nombre <= 0) {
                            setDialogState(
                              () =>
                                  erreur = '${champ.label} : montant invalide.',
                            );
                            return;
                          }
                          envoi[champ.cle] = nombre;
                        } else {
                          envoi[champ.cle] = nouvelle.isEmpty ? null : nouvelle;
                        }
                      }
                      if (envoi.isEmpty) {
                        setDialogState(
                          () => erreur = 'Aucune valeur ne change.',
                        );
                        return;
                      }
                      setDialogState(() {
                        enCours = true;
                        erreur = null;
                      });
                      try {
                        await ctx.read<AppState>().api.corrigerEntite(
                          entite,
                          id,
                          motif: motifControleur.text.trim(),
                          champs: envoi,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            enCours = false;
                            erreur = messageErreurSimple(e);
                          });
                        }
                      }
                    },
              child: Text(enCours ? 'Correction en cours' : 'Confirmer'),
            ),
          ],
        );
      },
    ),
  );
  // Libération après l'animation de sortie du dialogue, sinon le
  // champ encore affiché utilise un contrôleur libéré.
  unawaited(
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      for (final c in controleurs.values) {
        c.dispose();
      }
      motifControleur.dispose();
    }),
  );
  if (fait == true && context.mounted) {
    showSuccess(context, 'Correction enregistrée.');
  }
  return fait ?? false;
}

/// Dialogue Supprimer. Motif obligatoire et case de confirmation
/// obligatoire. Renvoie vrai si la suppression est enregistrée.
Future<bool> ouvrirSuppressionCorrection(
  BuildContext context, {
  required String entite,
  required String id,
  required String titre,
  required String message,
}) async {
  final motifControleur = TextEditingController();
  var confirme = false;
  var motifTouche = false;
  var enCours = false;
  String? erreur;

  final fait = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final motifValide = motifControleur.text.trim().length >= 2;
        return AlertDialog(
          backgroundColor: PaletteEsc.blanc,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(titre, style: const TextStyle(fontSize: 17)),
          content: SizedBox(
            width: 358,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(message, style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('suppression-motif'),
                    controller: motifControleur,
                    maxLines: 2,
                    maxLength: 500,
                    onChanged: (_) => setDialogState(() => motifTouche = true),
                    decoration: InputDecoration(
                      labelText: 'Motif obligatoire',
                      hintText: 'Pourquoi cette suppression',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      errorText: motifTouche && !motifValide
                          ? 'Motif obligatoire, 2 caractères au minimum.'
                          : null,
                    ),
                  ),
                  CheckboxListTile(
                    key: const Key('suppression-confirmation'),
                    value: confirme,
                    onChanged: (v) =>
                        setDialogState(() => confirme = v ?? false),
                    title: const Text(
                      'Je confirme la suppression',
                      style: TextStyle(fontSize: 14),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: PaletteEsc.bleu,
                  ),
                  if (erreur != null)
                    Text(
                      erreur!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              style: _boutonTexte(),
              onPressed: enCours ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const Key('suppression-confirmer'),
              style: _boutonBleu(),
              onPressed: !motifValide || !confirme || enCours
                  ? null
                  : () async {
                      setDialogState(() {
                        enCours = true;
                        erreur = null;
                      });
                      try {
                        await ctx
                            .read<AppState>()
                            .api
                            .supprimerEntiteCorrigeable(
                              entite,
                              id,
                              motif: motifControleur.text.trim(),
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            enCours = false;
                            erreur = messageErreurSimple(e);
                          });
                        }
                      }
                    },
              child: Text(enCours ? 'Suppression en cours' : 'Supprimer'),
            ),
          ],
        );
      },
    ),
  );
  unawaited(
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      motifControleur.dispose,
    ),
  );
  if (fait == true && context.mounted) {
    showSuccess(context, 'Suppression enregistrée.');
  }
  return fait ?? false;
}

String _valeurLisible(dynamic valeur) {
  if (valeur == null) return 'vide';
  if (valeur is bool) return valeur ? 'oui' : 'non';
  final texte = valeur.toString();
  return texte.isEmpty ? 'vide' : texte;
}

/// Historique avant après, motif, auteur et date. Admin seulement,
/// le serveur filtre aussi par église.
Future<void> ouvrirHistoriqueCorrection(
  BuildContext context, {
  required String entite,
  required String id,
  required String titre,
}) async {
  List<HistoriqueCorrection> items;
  try {
    items = await context.read<AppState>().api.getHistoriqueCorrection(
      entite,
      id,
    );
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return;
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: PaletteEsc.blanc,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                titre,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
            Flexible(
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Text(
                        'Aucune correction dans l’historique.',
                        style: TextStyle(fontSize: 14),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const Divider(color: PaletteEsc.surface, height: 1),
                      itemBuilder: (_, index) {
                        final h = items[index];
                        final cles = <String>{
                          ...?h.avant?.keys,
                          ...?h.apres?.keys,
                        };
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                h.libelle,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: PaletteEsc.texte,
                                ),
                              ),
                              Text(
                                '${h.auteur ?? 'Auteur inconnu'} · '
                                '${formatDateTime(h.date)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                              if (h.motif != null && h.motif!.isNotEmpty)
                                Text(
                                  'Motif : ${h.motif}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              for (final cle in cles)
                                Text(
                                  '${libelleChampCorrection(cle)} : '
                                  'avant ${_valeurLisible(h.avant?[cle])}, '
                                  'après ${_valeurLisible(h.apres?[cle])}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: FilledButton(
                style: _boutonBleu(),
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Fermer'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
