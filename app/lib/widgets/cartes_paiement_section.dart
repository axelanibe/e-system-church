import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import 'common_widgets.dart';

/// Carte de crédit enregistrée chez le prestataire sécurisé.
/// Saisie sur page hébergée Stripe seulement. Application et
/// serveur ne reçoivent jamais numéro complet ni CVC.
/// Affichage quatre derniers chiffres, suppression possible.
class CartesPaiementSection extends StatefulWidget {
  const CartesPaiementSection({super.key});

  @override
  State<CartesPaiementSection> createState() => _CartesPaiementSectionState();
}

class _CartesPaiementSectionState extends State<CartesPaiementSection> {
  List<Map<String, dynamic>> _cartes = const [];
  bool _configure = false;
  bool _charge = false;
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
        _configure = data['prestataire_configure'] == true;
        _cartes = (data['items'] as List<dynamic>? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _charge = true;
      });
    } catch (_) {
      if (mounted) setState(() => _charge = true);
    }
  }

  Future<void> _ajouter() async {
    setState(() => _enCours = true);
    try {
      final data = await context
          .read<AppState>()
          .api
          .ajouterCartePaiement();
      final url = data['url_prestataire'] as String?;
      if (url == null || url.isEmpty) {
        throw Exception('Page prestataire indisponible.');
      }
      final ouvert = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ouvert && mounted) {
        showApiError(context, 'Page prestataire impossible à ouvrir.');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _synchroniser() async {
    setState(() => _enCours = true);
    try {
      final data = await context
          .read<AppState>()
          .api
          .synchroniserCartesPaiement();
      if (!mounted) return;
      setState(() {
        _cartes = (data['items'] as List<dynamic>? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _supprimer(Map<String, dynamic> carte) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cette carte ?'),
        content: Text(
          '${carte['marque']} •••• ${carte['derniers_quatre']} sera retirée chez le prestataire.',
        ),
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
      await context
          .read<AppState>()
          .api
          .supprimerCartePaiement('${carte['id']}');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Carte de crédit',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Enregistrée chez le prestataire sécurisé seulement. Aucun numéro complet, aucun CVC, dans l’application ni sur le serveur.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 12),
        if (!_charge)
          const Center(child: CircularProgressIndicator())
        else if (_cartes.isEmpty)
          const Text(
            'Aucune carte enregistrée.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          )
        else
          for (final carte in _cartes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PaletteEsc.ligne),
              ),
              child: Row(
                children: [
                  const Icon(Icons.credit_card_outlined, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${carte['marque']} •••• ${carte['derniers_quatre']}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        Text(
                          'Expire ${carte['exp_mois']}/${carte['exp_annee']}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Supprimer la carte',
                    iconSize: 22,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: _enCours ? null : () => _supprimer(carte),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _enCours ? null : _ajouter,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Ajouter une carte'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _enCours ? null : _synchroniser,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Actualiser'),
              ),
            ),
          ],
        ),
        if (_charge && !_configure) ...[
          const SizedBox(height: 8),
          const Text(
            'Prestataire carte non configuré pour le moment. Aucune carte ne peut être enregistrée.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ],
    );
  }
}
