import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Invitation ciblée département, famille, tribu ou cellule.
/// Lien résolu côté serveur, inscription seule, arrivée
/// automatique dans l'église et le groupe, carte et matricule
/// immédiats. Inscription manuelle gardée ailleurs.
class InvitationGroupeScreen extends StatefulWidget {
  final String typeGroupe;
  final String nomGroupe;
  final String? groupeId;
  const InvitationGroupeScreen({
    super.key,
    required this.typeGroupe,
    required this.nomGroupe,
    this.groupeId,
  });
  @override
  State<InvitationGroupeScreen> createState() => _InvitationGroupeScreenState();
}

class _InvitationGroupeScreenState extends State<InvitationGroupeScreen> {
  late Future<Map<String, dynamic>> _future;
  Future<Map<String, dynamic>> _charger() =>
      context.read<AppState>().api.creerInvitationGroupe(
        typeGroupe: widget.typeGroupe,
        nomGroupe: widget.nomGroupe,
        groupeId: widget.groupeId,
      );
  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  String _lien(Map<String, dynamic> inv) =>
      'https://e-system-church-web.onrender.com${inv['lien'] ?? '/app/i/${inv['code']}'}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        title: const Text('Invitation'),
        actions: [
          FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) => IconButton(
              tooltip: 'Partager',
              icon: const Icon(Icons.share_outlined, size: 22),
              onPressed: snap.hasData
                  ? () => SharePlus.instance.share(
                      ShareParams(
                        text: _lien(snap.data!),
                        subject: 'Invitation ${widget.nomGroupe}',
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError || !snap.hasData) {
            return AppError(
              message: 'Impossible de créer le lien d’invitation.',
              onRetry: () => setState(() => _future = _charger()),
            );
          }
          final lien = _lien(snap.data!);
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
            children: [
              Text(
                widget.nomGroupe,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.white,
                  child: QrImageView(data: lien, size: 220),
                ),
              ),
              const SizedBox(height: 16),
              SelectableText(lien, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: lien));
                  if (context.mounted) showSuccess(context, 'Lien copié.');
                },
                icon: const Icon(Icons.copy, size: 20),
                label: const Text('Copier le lien'),
                style: FilledButton.styleFrom(
                  backgroundColor: PaletteEsc.bleu,
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
