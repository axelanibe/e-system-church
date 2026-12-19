import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../models/qr_presence.dart';
import '../services/api_service.dart';
import '../services/invitation_presence_service.dart';
import '../state/app_state.dart';

/// QR intelligent, téléphone membre connecté.
/// Invitation GPS et Bluetooth après toucher, scan du QR affiché,
/// compte reconnu serveur, présence pointée, doublon refusé.
/// Aucun pointage automatique, le scan reste seul geste et preuve.
/// Position membre locale, jamais envoyée, aucun suivi.
class QrPresenceScanScreen extends StatefulWidget {
  const QrPresenceScanScreen({super.key, this.culteId, this.invitation});

  final String? culteId;
  final InvitationPresenceService? invitation;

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
  late final InvitationPresenceService _invitation;
  InvitationPresence? _config;
  bool _scanVisible = false;
  bool _verification = false;
  String? _messageInvitation;
  bool _invitationPositive = false;

  @override
  void initState() {
    super.initState();
    _invitation = widget.invitation ?? InvitationPresenceService();
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.normal,
    );
    _chargerConfig();
  }

  /// Réglages église seulement, aucune position demandée ici.
  Future<void> _chargerConfig() async {
    final culteId = widget.culteId;
    if (culteId == null) return;
    try {
      final config = await context.read<AppState>().api.invitationPresence(
        culteId,
      );
      if (mounted) setState(() => _config = config);
      await _invitation.mettreEnCache(config);
    } catch (_) {
      final cache = await _invitation.lireCache(culteId);
      if (mounted && cache != null) setState(() => _config = cache);
    }
  }

  Future<void> _verifierZone() async {
    final config = _config;
    if (config == null || _verification) return;
    setState(() {
      _verification = true;
      _messageInvitation = 'Position unique en cours, calcul local.';
      _invitationPositive = false;
    });
    final reponse = await _invitation.verifierZone(config);
    if (!mounted) return;
    setState(() {
      _verification = false;
      _invitationPositive = reponse.resultat == ResultatInvitation.dansZone;
      _messageInvitation = switch (reponse.resultat) {
        ResultatInvitation.dansZone =>
          'Vous êtes près de l’église. Scannez le QR affiché.',
        ResultatInvitation.horsZone =>
          'Zone non confirmée. Scannez le QR affiché à l’entrée.',
        ResultatInvitation.refus =>
          'Position refusée. Scannez le QR affiché, sans attente.',
        ResultatInvitation.nonConfigure =>
          'Zone église non réglée. Scannez le QR affiché.',
        _ => 'Position indisponible. Scannez le QR affiché.',
      };
    });
  }

  Future<void> _chercherBalise() async {
    final config = _config;
    if (config == null || _verification) return;
    setState(() {
      _verification = true;
      _messageInvitation = 'Recherche balise entrée en cours.';
      _invitationPositive = false;
    });
    final reponse = await _invitation.chercherBalise(config);
    if (!mounted) return;
    setState(() {
      _verification = false;
      _invitationPositive =
          reponse.resultat == ResultatInvitation.baliseTrouvee;
      _messageInvitation = switch (reponse.resultat) {
        ResultatInvitation.baliseTrouvee =>
          'Balise entrée trouvée. Scannez le QR affiché.',
        ResultatInvitation.baliseAbsente =>
          'Balise non trouvée. Scannez le QR affiché à l’entrée.',
        ResultatInvitation.refus =>
          'Bluetooth refusé. Scannez le QR affiché, sans attente.',
        ResultatInvitation.nonConfigure =>
          'Balise non réglée. Scannez le QR affiché.',
        _ => 'Bluetooth indisponible. Scannez le QR affiché.',
      };
    });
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
          if (_scanVisible)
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
                  'Vérifiez la zone ou la balise, puis scannez le QR. '
                  'Le QR seul pointe votre présence.',
                  style: TextStyle(
                    color: PaletteEsc.texteSecondaire,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          _panneauInvitation(),
          Expanded(
            child:
                !_scanVisible
                    ? _accueilScan()
                    : Stack(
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

  Widget _panneauInvitation() {
    final config = _config;
    final gpsActif = config != null && config.invitationZone;
    final baliseActive = config != null && config.baliseEntree;
    if (widget.culteId == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F6FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD6E6FF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Invitation arrivée',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'Après votre toucher seulement. Aucun suivi, position locale.',
              style: TextStyle(color: PaletteEsc.texteSecondaire, height: 1.35),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        gpsActif && !_verification ? _verifierZone : null,
                    icon: const Icon(Icons.my_location_rounded),
                    label: const Text('Vérifier ma zone'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        baliseActive && !_verification ? _chercherBalise : null,
                    icon: const Icon(Icons.bluetooth_rounded),
                    label: const Text('Chercher la balise'),
                  ),
                ),
              ],
            ),
            if (_verification) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (_messageInvitation != null) ...[
              const SizedBox(height: 10),
              Text(
                _messageInvitation!,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color:
                      _invitationPositive
                          ? Colors.green.shade800
                          : PaletteEsc.texte,
                ),
              ),
            ],
            if (config != null && !config.sessionOuverte) ...[
              const SizedBox(height: 8),
              const Text('Session QR non ouverte. Voyez l’accueil à l’entrée.'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _accueilScan() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.qr_code_scanner_rounded,
              size: 64,
              color: Color(0xFF1877F2),
            ),
            const SizedBox(height: 14),
            const Text(
              'QR affiché à l’entrée ou sur l’écran.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Refus zone ou balise, scan direct possible.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => setState(() => _scanVisible = true),
              icon: const Icon(Icons.qr_code_rounded),
              label: const Text('Scanner le QR'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1877F2),
                minimumSize: const Size(0, 54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
