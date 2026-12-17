import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/paypal_card_fields.dart';
import '../state/app_state.dart';
import 'carte_paiement_visuel.dart';
import 'common_widgets.dart';
import 'paiement_paypal_sheet.dart';

/// Carte de paiement Paramètres, maquette exacte. Carte
/// blanche, carte enregistrée sur surface, Statut Enregistrée,
/// Supprimer la carte rouge pâle pleine largeur. Aucune carte,
/// ajout par feuille vault PayPal seulement. Aucun numéro
/// complet ni CVC dans Flutter.
class CartesPaiementSection extends StatefulWidget {
  final PaypalCardFieldsController? champsTest;
  const CartesPaiementSection({super.key, this.champsTest});

  @override
  State<CartesPaiementSection> createState() => _CartesPaiementSectionState();
}

class _CartesPaiementSectionState extends State<CartesPaiementSection> {
  List<CartePaiementInfo> _cartes = const [];
  bool _configure = false;
  bool _charge = false;
  bool _erreur = false;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final data = await context.read<AppState>().api.getCartesPaiement();
      if (!mounted) return;
      setState(() {
        _configure =
            data['prestataire_configure'] == true ||
            (data['client_id'] as String?)?.isNotEmpty == true;
        _cartes =
            (data['items'] as List<dynamic>? ?? const [])
                .whereType<Map>()
                .map(
                  (e) => CartePaiementInfo.depuisJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .where((carte) => carte.id.isNotEmpty)
                .toList();
        _charge = true;
        _erreur = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _charge = true;
        _erreur = true;
      });
    }
  }

  Future<void> _ajouter() async {
    final ajoute = await montrerAjoutCartePaypalSheet(
      context,
      champsTest: widget.champsTest,
    );
    if (ajoute && mounted) await _charger();
  }

  Future<void> _supprimer(CartePaiementInfo carte) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Supprimer cette carte ?'),
            content: Text('${carte.libelle} sera retirée.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.supprimerCartePaiement(carte.id);
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('cartes-paiement-section'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child:
          !_charge
              ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: CircularProgressIndicator()),
              )
              : _cartes.isEmpty
              ? _aucuneCarte()
              : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _cartes.length; i++) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _carteEnregistree(_cartes[i]),
                  ],
                ],
              ),
    );
  }

  Widget _aucuneCarte() {
    if (_erreur || !_configure) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Indisponible pour le moment.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 14,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Aucune carte',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('ajouter-carte-paypal'),
          onPressed: _enCours ? null : _ajouter,
          style: FilledButton.styleFrom(
            backgroundColor: PaletteEsc.bleu,
            foregroundColor: PaletteEsc.blanc,
            minimumSize: const Size(44, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Ajouter une carte',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _carteEnregistree(CartePaiementInfo carte) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CartePaiementLigne(carte: carte, fond: PaletteEsc.surface),
        const SizedBox(height: 12),
        const Row(
          children: [
            Expanded(
              child: Text(
                'Statut',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ),
            Text(
              'Enregistrée',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: PaletteEsc.texte,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: Key('supprimer-carte-${carte.id}'),
          onPressed: _enCours ? null : () => _supprimer(carte),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFDECEA),
            foregroundColor: PaletteEsc.rouge,
            minimumSize: const Size(44, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Supprimer la carte',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
