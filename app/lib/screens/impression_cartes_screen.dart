import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/impression.dart';
import '../widgets/carte_membre_visuelle.dart';
import '../widgets/en_tete_esc.dart';

/// Aperçu impression, maquette. Liste des membres ou cartes
/// recto verso. Bouton Imprimer bas, feuille seule pendant
/// impression web. Aucune écriture explicative.
class ImpressionCartesScreen extends StatefulWidget {
  final List<Member> membres;

  /// liste ou cartes.
  final String mode;

  const ImpressionCartesScreen({
    super.key,
    required this.membres,
    this.mode = 'cartes',
  });

  @override
  State<ImpressionCartesScreen> createState() => _ImpressionCartesScreenState();
}

class _ImpressionCartesScreenState extends State<ImpressionCartesScreen> {
  bool _impressionEnCours = false;

  void _imprimer() {
    if (!impressionWebDisponible) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('L’impression des cartes est disponible sur le web.'),
        ),
      );
      return;
    }
    setState(() => _impressionEnCours = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      imprimerPage();
      if (mounted) setState(() => _impressionEnCours = false);
    });
  }

  String _qrData(Member membre) {
    final code = context.read<AppState>().church?.code;
    return code != null && code.isNotEmpty
        ? '$code:${membre.matricule}'
        : membre.matricule;
  }

  @override
  Widget build(BuildContext context) {
    if (_impressionEnCours) {
      return ColoredBox(color: PaletteEsc.blanc, child: _contenu());
    }
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        title: Text(
          widget.mode == 'liste' ? 'Liste des membres' : 'Cartes de membres',
        ),
      ),
      body: _contenu(),
      bottomNavigationBar: BoutonPrincipalBas(
        label: 'Imprimer',
        onPressed: _imprimer,
      ),
    );
  }

  Widget _contenu() {
    if (widget.mode == 'liste') return _liste();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      itemCount: widget.membres.length,
      separatorBuilder: (_, _) => const SizedBox(height: 24),
      itemBuilder: (context, i) {
        final membre = widget.membres[i];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: CarteMembreRectoVerso(
              member: membre,
              qrData: _qrData(membre),
            ),
          ),
        );
      },
    );
  }

  Widget _liste() {
    final eglise = context.read<AppState>().church;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      children: [
        TitreSectionMaquette(
          titre: eglise?.nomAffiche ?? 'Membres',
          etiquette: pluriel(widget.membres.length, 'membre'),
          haut: 0,
        ),
        ListeMaquette(
          enfants: [
            for (var i = 0; i < widget.membres.length; i++)
              LigneMaquette(
                titre: widget.membres[i].fullName,
                sousTitre: [
                  if ((widget.membres[i].fonction ?? '').trim().isNotEmpty &&
                      widget.membres[i].fonction!.trim() != 'Aucun')
                    widget.membres[i].fonction!.trim(),
                  if ((widget.membres[i].department ?? '').trim().isNotEmpty)
                    widget.membres[i].department!.trim(),
                  widget.membres[i].matricule,
                ].join(', '),
                separateur: i < widget.membres.length - 1,
              ),
          ],
        ),
      ],
    );
  }
}
