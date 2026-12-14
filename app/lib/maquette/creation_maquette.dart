import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'bouton_flottant_maquette.dart';

/// Écran de création de la maquette exacte.
///
/// Retour en mot, champs en liste, petit bouton flottant bas
/// droite avec la coche pour enregistrer, au dessus de la
/// pilule. Il remplace le bouton d'enregistrement du dialogue.
class EcranCreationMaquette extends StatefulWidget {
  final String titre;
  final String libelleEnregistrer;
  final List<Widget> champs;
  final bool Function() estValide;
  final String messageInvalide;
  final Future<void> Function() onEnregistrer;
  final bool fermerApresEnregistrement;

  const EcranCreationMaquette({
    super.key,
    required this.titre,
    required this.libelleEnregistrer,
    required this.champs,
    required this.estValide,
    required this.messageInvalide,
    required this.onEnregistrer,
    this.fermerApresEnregistrement = true,
  });

  @override
  State<EcranCreationMaquette> createState() => _EcranCreationMaquetteState();
}

class _EcranCreationMaquetteState extends State<EcranCreationMaquette> {
  bool _envoi = false;

  Future<void> _enregistrer() async {
    if (_envoi) return;
    if (!widget.estValide()) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.messageInvalide)));
      return;
    }
    setState(() => _envoi = true);
    await widget.onEnregistrer();
    if (mounted) {
      setState(() => _envoi = false);
      if (widget.fermerApresEnregistrement) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: Text(widget.titre),
      ),
      body: ZoneBoutonFlottantMaquette(
        tooltip: widget.libelleEnregistrer,
        icone: 'check',
        onPressed: _envoi ? null : _enregistrer,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
          children: widget.champs,
        ),
      ),
    );
  }
}

/// Ouvre un écran de création maquette, champs réels gardés.
Future<void> ouvrirCreationMaquette({
  required BuildContext context,
  required String titre,
  required String libelleEnregistrer,
  required List<Widget> champs,
  required bool Function() estValide,
  required String messageInvalide,
  required Future<void> Function() onEnregistrer,
  bool fermerApresEnregistrement = true,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder:
          (_) => EcranCreationMaquette(
            titre: titre,
            libelleEnregistrer: libelleEnregistrer,
            champs: champs,
            estValide: estValide,
            messageInvalide: messageInvalide,
            onEnregistrer: onEnregistrer,
            fermerApresEnregistrement: fermerApresEnregistrement,
          ),
    ),
  );
}
