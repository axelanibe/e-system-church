import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../screens/login_plateforme_screen.dart';
import '../state/app_state.dart';
import '../utils/organisation_config.dart';
import 'common_widgets.dart';

/// Recherche smart église puis temple, maquette exacte.
/// Un seul champ Nom ou code, un seul bouton Continuer.
/// Ministère touché, même champ recherche le temple.
class RechercheEgliseSmart extends StatefulWidget {
  const RechercheEgliseSmart({
    super.key,
    required this.onTemple,
    this.libelle = 'Nom ou code',
    this.boutonPrincipal = true,
  });

  final void Function(
    Map<String, dynamic> ministere,
    Map<String, dynamic> temple,
  )
  onTemple;
  final String libelle;
  final bool boutonPrincipal;

  @override
  State<RechercheEgliseSmart> createState() => _RechercheEgliseSmartState();
}

class _RechercheEgliseSmartState extends State<RechercheEgliseSmart> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _ministeres = const [];
  Map<String, dynamic>? _ministere;
  bool _recherche = false;
  bool _cherche = false;
  String? _erreur;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _temples {
    final liste = _ministere?['temples'];
    if (liste is! List) return const [];
    final q = _controller.text.trim().toLowerCase();
    return liste
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where(
          (t) =>
              q.isEmpty ||
              '${t['nom']} ${t['ville'] ?? ''} ${t['code'] ?? ''}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
  }

  Future<void> _continuer() async {
    if (_recherche) return;
    if (_ministere != null) {
      setState(() {});
      return;
    }
    final q = _controller.text.trim();
    if (q.length < 2) {
      setState(() => _erreur = 'Écris le nom ou le code.');
      return;
    }
    setState(() {
      _recherche = true;
      _erreur = null;
    });
    try {
      final resultats = await context.read<AppState>().api.rechercherEglises(q);
      if (!mounted) return;
      setState(() {
        _ministeres = resultats;
        _cherche = true;
        if (resultats.isEmpty) {
          _erreur = 'Aucune organisation trouvée.';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurConnexion(e));
    } finally {
      if (mounted) setState(() => _recherche = false);
    }
  }

  Widget _ligne({
    required String titre,
    String? sousTitre,
    required VoidCallback onTap,
  }) {
    return Material(
      color: PaletteEsc.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: PaletteEsc.bleu,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'church',
                    taille: 22,
                    couleur: PaletteEsc.blanc,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    if (sousTitre != null && sousTitre.trim().isNotEmpty)
                      Text(
                        sousTitre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                  ],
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
    final ministere = _ministere;
    final organisation = organisationConfig(
      ministere?['type_organisation'] as String? ??
          (_temples.isEmpty
              ? null
              : _temples.first['type_organisation'] as String?),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ministere != null) ...[
          _ligne(
            titre: '${ministere['nom'] ?? ''}',
            onTap:
                () => setState(() {
                  _ministere = null;
                  _controller.clear();
                }),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          ministere == null ? widget.libelle : organisation.libelleLieu,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          onChanged: (_) {
            if (_ministere != null) setState(() {});
          },
          onSubmitted: (_) => _continuer(),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            hintText: ministere == null ? 'Nom ou code' : organisation.nomLieu,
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
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_erreur != null) ErreurConnexionMaquette(message: _erreur!),
        if (ministere == null && _cherche)
          for (final m in _ministeres) ...[
            _ligne(
              titre: '${m['nom'] ?? ''}',
              sousTitre:
                  [
                    if (m['temples'] is List)
                      '${(m['temples'] as List).length} ${organisationConfig(m['type_organisation'] as String?).estEglise ? 'temple' : 'satellite'}${(m['temples'] as List).length > 1 ? 's' : ''}',
                  ].join(),
              onTap:
                  () => setState(() {
                    _ministere = m;
                    _controller.clear();
                    _erreur = null;
                  }),
            ),
            const SizedBox(height: 8),
          ],
        if (ministere != null)
          for (final t in _temples) ...[
            _ligne(
              titre: '${t['nom'] ?? ''}',
              sousTitre: [
                t['ville'],
                t['pays'],
              ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' · '),
              onTap: () => widget.onTemple(ministere, t),
            ),
            const SizedBox(height: 8),
          ],
        if (widget.boutonPrincipal)
          BoutonConnexionMaquette(
            libelle: _recherche ? 'Recherche…' : 'Continuer',
            onPressed: _recherche ? null : _continuer,
          )
        else
          SizedBox(
            height: 52,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: PaletteEsc.blanc,
                foregroundColor: PaletteEsc.bleu,
                side: const BorderSide(color: PaletteEsc.ligne),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: _recherche ? null : _continuer,
              child: Text(_recherche ? 'Recherche…' : 'Continuer'),
            ),
          ),
      ],
    );
  }
}
