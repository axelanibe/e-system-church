import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/qr_presence.dart';
import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/qr_carte.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Scan réel de la carte de membre par la caméra.
///
/// Le QR de la carte contient le matricule seul (aucun code de
/// tutelle encodé, écart E-01). Les anciennes cartes
/// `CODE_EGLISE:MATRICULE` restent lues : leur code est vérifié ici
/// avant l'appel, puis le serveur vérifie à nouveau que le membre
/// appartient à l'église de la session. Une carte d'une autre
/// église est refusée avec un message clair, jamais pointée.
///
/// Après chaque pointage réussi, le scan reprend tout seul pour la
/// personne suivante, sans quitter l'écran : c'est ce qui sert à l'entrée
/// du culte. La saisie manuelle par matricule reste le repli, depuis
/// l'écran Présences, quand la caméra est refusée ou absente.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, required this.culteId});

  final String culteId;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  late final MobileScannerController _controller;
  bool _enCours = false;
  bool _torche = false;
  String? _message;
  bool _succes = false;
  int _pointes = 0;
  String? _dernierCode;
  DateTime? _dernierInstant;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.normal,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _traiterCode(String brut) async {
    if (_enCours) return;
    final maintenant = DateTime.now();
    if (_dernierCode == brut &&
        _dernierInstant != null &&
        maintenant.difference(_dernierInstant!).inSeconds < 3) {
      return;
    }
    _dernierCode = brut;
    _dernierInstant = maintenant;
    _enCours = true;

    final state = context.read<AppState>();
    // QR de session affiché, pas une carte : le compte connecté
    // est reconnu serveur, sa présence est pointée, doublon refusé.
    if (estQrSessionPresence(brut)) {
      try {
        final reponse = await state.api.scannerQrPresence(brut);
        if (!mounted) return;
        setState(() => _pointes++);
        _afficher(
          'Présence pointée : ${reponse['membre_nom'] ?? ''}.',
          succes: true,
        );
      } on ApiException catch (e) {
        _afficher(e.message, succes: e.code == 'deja_pointe');
      } catch (e) {
        _afficher(e.toString(), succes: false);
      }
      return;
    }
    final lecture = lireQrCarte(brut, codeEglise: state.church?.code);
    if (!lecture.ok) {
      _afficher(lecture.erreur!, succes: false);
      return;
    }
    try {
      final presence = await state.api.pointerPresence(
        matricule: lecture.matricule,
        culteId: widget.culteId,
        statut: 'present',
        mode: 'scan_qr',
      );
      if (!mounted) return;
      setState(() => _pointes++);
      _afficher(
        'Présence pointée : ${presence.membreNom ?? lecture.matricule}.',
        succes: true,
      );
    } on ApiException catch (e) {
      // Hors ligne : le pointage est mis en file sur l'appareil,
      // il sera rejoué à la reconnexion, sans doublon.
      if (e.code == 'hors_ligne' && state.user != null) {
        await FileHorsLigneService().ajouter(
          state.user!.id,
          typeAction: 'presence.pointer',
          charge: {
            'matricule': lecture.matricule,
            'culte_id': widget.culteId,
            'statut': 'present',
            'mode': 'scan_qr',
          },
        );
        if (!mounted) return;
        setState(() => _pointes++);
        _afficher(
          'Hors ligne : présence enregistrée, elle sera envoyée à la reconnexion.',
          succes: true,
        );
        return;
      }
      _afficher(e.toString(), succes: false);
    } catch (e) {
      _afficher(e.toString(), succes: false);
    }
  }

  void _afficher(String message, {required bool succes}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _succes = succes;
    });
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _enCours = false);
    });
  }

  Future<void> _saisieManuelle() async {
    final controleur = TextEditingController();
    final matricule = await showDialog<String>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Saisir le matricule'),
            content: TextField(
              controller: controleur,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Matricule'),
              onSubmitted: (v) => Navigator.of(dialogContext).pop(v.trim()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed:
                    () => Navigator.of(dialogContext).pop(
                      controleur.text.trim(),
                    ),
                child: const Text('Pointer'),
              ),
            ],
          ),
    );
    controleur.dispose();
    if (matricule != null && matricule.isNotEmpty && mounted) {
      _dernierCode = null;
      await _traiterCode(matricule);
    }
  }

  void _basculerTorche() {
    setState(() => _torche = !_torche);
    _controller.toggleTorch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        title: const Text('Scanner une carte'),
        actions: [
          IconButton(
            onPressed: _basculerTorche,
            icon: Icon(_torche ? Icons.flash_on : Icons.flash_off),
            tooltip: 'Lampe torche',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    for (final code in capture.barcodes) {
                      final valeur = code.rawValue;
                      if (valeur != null && valeur.isNotEmpty) {
                        _traiterCode(valeur);
                        break;
                      }
                    }
                  },
                  errorBuilder: (context, error) {
                    final refuse =
                        error.errorCode ==
                        MobileScannerErrorCode.permissionDenied;
                    return _ErreurCamera(
                      refuse: refuse,
                      onManuel: _saisieManuelle,
                    );
                  },
                ),
                Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: PaletteEsc.texteSecondaire,
                        width: 3,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: PaletteEsc.texte,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _message ?? 'Placez le QR de la carte dans le cadre.',
                  style: TextStyle(
                    color: _message == null
                        ? Colors.white
                        : (_succes ? Colors.white : Colors.red.shade200),
                    fontWeight:
                        _message == null ? FontWeight.normal : FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                if (_pointes > 0)
                  Text(
                    '${pluriel(_pointes, 'présence pointée', 'présences pointées')} pendant ce scan.',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _saisieManuelle,
                  icon: const Icon(Icons.keyboard_outlined),
                  label: const Text('Saisir le matricule à la main'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Panneau affiché quand la caméra ne démarre pas.
class _ErreurCamera extends StatelessWidget {
  const _ErreurCamera({required this.refuse, required this.onManuel});

  final bool refuse;
  final VoidCallback onManuel;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PaletteEsc.surface,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.no_photography_outlined,
            size: 64,
            color: PaletteEsc.texte,
          ),
          const SizedBox(height: 16),
          Text(
            refuse
                ? 'L’appareil photo est nécessaire pour scanner une carte. '
                    'Autorisez l’appareil photo dans les réglages du '
                    'téléphone, ou saisissez le matricule à la main.'
                : 'La caméra n’a pas pu démarrer sur ce téléphone.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onManuel,
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('Saisir le matricule à la main'),
          ),
        ],
      ),
    );
  }
}
