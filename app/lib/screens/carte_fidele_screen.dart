import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../widgets/carte_membre_visuelle.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Page Carte seule (tranche P1, refonte 24 novembre 2026) : seul le
/// visuel de la carte, sans titre, sans paiement ni modification.
/// Format pass vertical centré (maquette), QR réel
/// (CODE_EGLISE:MATRICULE), actions « Télécharger ma carte » (PNG,
/// capture de la carte à 3x) et « Copier mon code » (le code de
/// vérification, pas l'image du QR).
class CarteFideleScreen extends StatefulWidget {
  const CarteFideleScreen({super.key});

  @override
  State<CarteFideleScreen> createState() => _CarteFideleScreenState();
}

class _CarteFideleScreenState extends State<CarteFideleScreen> {
  late Future<void> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<void> _charger() async {
    // La carte est chargée par _CarteMembreSeule. Ici, on vérifie
    // seulement que le compte est lié à un membre.
    final profil = await context.read<AppState>().api.getMoi();
    if (profil.memberId == null) {
      throw Exception('Aucun membre lié à ce compte.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: () => setState(() => _future = _charger()),
          );
        }
        return const _CarteMembreSeule();
      },
    );
  }
}

/// Carte du fidèle, chargée depuis le serveur puis affichée seule,
/// en format pass vertical centré.
class _CarteMembreSeule extends StatefulWidget {
  const _CarteMembreSeule();

  @override
  State<_CarteMembreSeule> createState() => _CarteMembreSeuleState();
}

class _CarteMembreSeuleState extends State<_CarteMembreSeule> {
  late Future<MaCarte> _future;
  final GlobalKey _cleCarte = GlobalKey();
  bool _telechargementEnCours = false;
  bool _verso = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaCarte();
  }

  /// QR de la carte : CODE_EGLISE:MATRICULE, même règle que la
  /// fiche membre. Le lecteur accepte aussi les anciennes cartes,
  /// matricule seul.
  String _qrData(String? codeEglise, String matricule) =>
      codeEglise != null && codeEglise.isNotEmpty
          ? '$codeEglise:$matricule'
          : matricule;

  Future<void> _telecharger() async {
    if (_telechargementEnCours) return;
    setState(() => _telechargementEnCours = true);
    try {
      final boundary =
          _cleCarte.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final octets = await image.toByteData(format: ui.ImageByteFormat.png);
      final png = octets?.buffer.asUint8List();
      if (png == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              png,
              name: 'ma-carte-e-system-church.png',
              mimeType: 'image/png',
            ),
          ],
          subject: 'Membre — e-System Church',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _telechargementEnCours = false);
    }
  }

  Future<void> _copierCode(String qrData) async {
    await Clipboard.setData(ClipboardData(text: qrData));
    if (mounted) showSuccess(context, 'Code copié.');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MaCarte>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry:
                () => setState(
                  () => _future = context.read<AppState>().api.getMaCarte(),
                ),
          );
        }
        final carte = snapshot.data!;
        final qrData = _qrData(
          context.read<AppState>().church?.code,
          carte.member.matricule,
        );
        // La carte visuelle seule, en pass vertical, avec ses deux
        // actions et la note de la projection en dessous : les
        // modifications se font depuis le profil.
        final recto = RepaintBoundary(
          key: _cleCarte,
          child: CarteMembreVisuelle(
            member: carte.member,
            qrData: qrData,
            vertical: true,
          ),
        );
        final verso = _VersoCarte(carte: carte, qrData: qrData);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TitreListeEsc(titre: 'Membre'),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _BoutonFace(
                          label: 'Recto',
                          actif: !_verso,
                          onTap: () => setState(() => _verso = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _BoutonFace(
                          label: 'Verso',
                          actif: _verso,
                          onTap: () => setState(() => _verso = true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _verso ? verso : recto,
                  const SizedBox(height: 16),
                  LignePlateEsc(
                    icone: 'download',
                    titre: 'Télécharger ma carte',
                    sousTitre: 'Image PNG de ma carte',
                    onTap: _telechargementEnCours ? null : _telecharger,
                  ),
                  LignePlateEsc(
                    icone: 'copy',
                    titre: 'Copier mon code',
                    sousTitre: qrData,
                    onTap: () => _copierCode(qrData),
                  ),
                  LignePlateEsc(
                    icone: 'eye',
                    titre: 'Plein écran',
                    sousTitre: 'Afficher ma carte en grand',
                    separateur: false,
                    onTap: () => _pleinEcran(carte, qrData),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _pleinEcran(MaCarte carte, String qrData) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              backgroundColor: PaletteEsc.blanc,
              appBar: const AppBarMaquette(title: Text('Membre')),
              body: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child:
                        _verso
                            ? _VersoCarte(carte: carte, qrData: qrData)
                            : CarteMembreVisuelle(
                              member: carte.member,
                              qrData: qrData,
                              vertical: true,
                            ),
                  ),
                ),
              ),
            ),
      ),
    );
  }
}

/// Face de la carte, bouton gris sobre, cible de 48 px.
class _BoutonFace extends StatelessWidget {
  final String label;
  final bool actif;
  final VoidCallback onTap;

  const _BoutonFace({
    required this.label,
    required this.actif,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor:
              actif ? PaletteEsc.boutonSecondaire : PaletteEsc.surface,
          foregroundColor: PaletteEsc.texte,
          side: BorderSide(
            color: actif ? PaletteEsc.texte : PaletteEsc.bordure,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Verso de la carte, maquette. Coordonnées réelles de l'église
/// et du membre, renvoyées par GET /moi/carte. Une coordonnée
/// absente ne s'affiche pas, rien n'est inventé.
class _VersoCarte extends StatelessWidget {
  final MaCarte carte;
  final String qrData;

  const _VersoCarte({required this.carte, required this.qrData});

  @override
  Widget build(BuildContext context) {
    final membre = carte.member;
    final eglise = carte.church;
    final lieu = [
      eglise.commune,
      eglise.city,
      eglise.country,
    ].where((v) => v != null && v.trim().isNotEmpty).join(', ');
    Widget ligne(String titre, String? valeur) {
      if (valeur == null || valeur.trim().isEmpty) {
        return const SizedBox.shrink();
      }
      return LignePlateEsc(titre: titre, sousTitre: valeur.trim());
    }

    return Container(
      key: const Key('carte-verso-coordonnees'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.bordure),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ESC',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.bleu,
            ),
          ),
          const SizedBox(height: 16),
          NomUneLigne(
            texte: membre.fullName,
            alignment: Alignment.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 12),
          ligne('Matricule', membre.matricule),
          ligne('Téléphone', membre.phone),
          ligne('Courriel', membre.email),
          const SizedBox(height: 8),
          const TitreSectionEsc(titre: 'Mon église'),
          ligne('Église', eglise.name),
          ligne('Code église', eglise.code),
          ligne('Adresse', lieu),
          ligne('Téléphone de l’église', eglise.phone),
          ligne('Courriel de l’église', eglise.email),
          ligne('Code de vérification', qrData),
        ],
      ),
    );
  }
}
