import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../models/qr_presence.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';

/// QR intelligent, téléphone membre connecté.
/// Invitation, scan du QR affiché, compte reconnu serveur,
/// présence pointée, doublon refusé avec message clair.
/// Aucun pointage automatique, le scan reste le geste.
class QrPresenceScanScreen extends StatefulWidget {
  const QrPresenceScanScreen({super.key});

  @override
  State<QrPresenceScanScreen> createState() => _QrPresenceScanScreenState();
}

class _QrPresenceScanScreenState extends State<QrPresenceScanScreen> {
  late final MobileScannerController _controller;
  bool _enCours = false;
  bool _torche = false;
  String? _message;
  bool _succes = false;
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
    if (!estQrSessionPresence(brut)) {
      _afficher(
        'QR de présence attendu. Scannez le code affiché à l’entrée ou sur l’écran.',
        succes: false,
      );
      return;
    }
    setState(() => _enCours = true);
    try {
      final reponse = await context.read<AppState>().api.scannerQrPresence(
        brut,
      );
      if (!mounted) return;
      final nom = reponse['membre_nom'] as String? ?? '';
      _afficher(
        nom.isEmpty
            ? 'Présence pointée. Bon culte.'
            : 'Présence pointée, $nom. Bon culte.',
        succes: true,
      );
    } on ApiException catch (e) {
      _afficher(e.message, succes: e.code == 'deja_pointe');
    } catch (_) {
      _afficher(
        'Scan non envoyé. Vérifiez la connexion, puis réessayez.',
        succes: false,
      );
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _afficher(String message, {required bool succes}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _succes = succes;
    });
  }

  void _basculerTorche() {
    setState(() => _torche = !_torche);
    _controller.toggleTorch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        title: const Text('Pointer ma présence'),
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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bienvenue',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                ),
                SizedBox(height: 4),
                Text(
                  'Scannez le QR affiché à l’entrée ou sur l’écran. '
                  'Votre compte fera le reste.',
                  style: TextStyle(
                    color: PaletteEsc.texteSecondaire,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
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
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          refuse
                              ? 'Autorisez l’appareil photo pour scanner le QR, '
                                  'ou voyez l’accueil à l’entrée.'
                              : 'La caméra n’a pas pu démarrer sur ce téléphone. '
                                  'Voyez l’accueil à l’entrée.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  },
                ),
                Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: PaletteEsc.texte,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              children: [
                if (_succes)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: Color(0xFF1877F2),
                      child: Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                Text(
                  _message ?? 'QR renouvelé toutes les 30 secondes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color:
                        _message == null || _succes
                            ? Colors.white
                            : Colors.red.shade200,
                    fontWeight:
                        _message == null ? FontWeight.normal : FontWeight.bold,
                    height: 1.4,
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
