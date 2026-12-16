import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../models/contribution.dart';
import '../utils/format.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/carte_membre_visuelle.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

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
  late Future<List<Contribution>> _cotisations;
  final GlobalKey _cleRecto = GlobalKey();
  final GlobalKey _cleVerso = GlobalKey();
  bool _enCours = false;
  bool _verso = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaCarte();
    _cotisations = context
        .read<AppState>()
        .api
        .getMesContributions()
        .catchError((_) => <Contribution>[]);
  }

  /// Statut cotisation vivant, données serveur seulement.
  /// Dernière cotisation confirmée, jamais un état inventé.
  String _statutCotisation(List<Contribution> liste) {
    final confirmees =
        liste
            .where((c) => c.type == 'cotisation' && c.status == 'confirme')
            .toList()
          ..sort(
            (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
              a.createdAt ?? DateTime(2000),
            ),
          );
    if (confirmees.isEmpty) return 'Aucune cotisation confirmée';
    return 'Cotisation ${formatDate(confirmees.first.createdAt)}';
  }

  /// QR de la carte : CODE_EGLISE:MATRICULE, même règle que la
  /// fiche membre. Le lecteur accepte aussi les anciennes cartes,
  /// matricule seul.
  String _qrData(String? codeEglise, String matricule) =>
      codeEglise != null && codeEglise.isNotEmpty
          ? '$codeEglise:$matricule'
          : matricule;

  Future<XFile?> _capturer(GlobalKey cle, String nom) async {
    final boundary =
        cle.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final octets = await image.toByteData(format: ui.ImageByteFormat.png);
    final png = octets?.buffer.asUint8List();
    if (png == null) return null;
    return XFile.fromData(png, name: nom, mimeType: 'image/png');
  }

  /// Partage et impression passent par la feuille système, recto
  /// et verso en PNG haute définition. Aucune imprimante directe
  /// dans l'application, le système propose Imprimer.
  Future<void> _partager({required bool impression}) async {
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      final recto = await _capturer(_cleRecto, 'carte-recto.png');
      final verso = await _capturer(_cleVerso, 'carte-verso.png');
      final fichiers = <XFile>[
        if (recto != null) recto,
        if (verso != null) verso,
      ];
      if (fichiers.isEmpty) return;
      await SharePlus.instance.share(
        ShareParams(
          files: fichiers,
          subject:
              impression
                  ? 'Imprimer ma carte, recto et verso'
                  : 'Ma carte de membre',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  /// Scanner, QR plein écran contraste fort à présenter.
  /// Le scan caméra reste côté église, pointage des présences.
  void _scanner(MaCarte carte, String qrData) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              backgroundColor: PaletteEsc.blanc,
              appBar: AppBar(
                backgroundColor: PaletteEsc.blanc,
                foregroundColor: PaletteEsc.texte,
                elevation: 0,
                title: const Text('Scanner'),
              ),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QrImageView(
                        data: qrData,
                        version: QrVersions.auto,
                        size: 300,
                        backgroundColor: PaletteEsc.blanc,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: PaletteEsc.texte,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        carte.member.fullName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      Text(
                        qrData,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ),
    );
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
        return FutureBuilder<List<Contribution>>(
          future: _cotisations,
          builder: (context, cotisSnapshot) {
            final statut =
                '${carte.member.statutAffiche} · '
                '${_statutCotisation(cotisSnapshot.data ?? const [])}';
            final recto = CarteMembreVisuelle(
              member: carte.member,
              qrData: qrData,
              vertical: true,
              ligneStatut: statut,
            );
            final verso = _VersoCarte(
              carte: carte,
              statut: statut,
              qrData: qrData,
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TitreListeEsc(titre: 'Carte'),
                      const SizedBox(height: 16),
                      // Toucher la carte la retourne, recto et verso.
                      Semantics(
                        button: true,
                        label: _verso ? 'Voir le recto' : 'Voir le verso',
                        child: GestureDetector(
                          key: const Key('carte-retournement'),
                          onTap: () => setState(() => _verso = !_verso),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            transitionBuilder:
                                (enfant, animation) => RotationYTransition(
                                  animation: animation,
                                  child: enfant,
                                ),
                            child: KeyedSubtree(
                              key: ValueKey(_verso),
                              child: _verso ? verso : recto,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: BoutonSmartFidele(
                              icone: 'refresh-cw',
                              label: 'Retourner',
                              style: BoutonSmartStyle.secondaire,
                              onPressed: () => setState(() => _verso = !_verso),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: BoutonSmartFidele(
                              icone: 'scan-line',
                              label: 'Scanner',
                              onPressed: () => _scanner(carte, qrData),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: BoutonSmartFidele(
                              icone: 'send',
                              label: 'Partager',
                              chargement: _enCours,
                              onPressed:
                                  _enCours
                                      ? null
                                      : () => _partager(impression: false),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: BoutonSmartFidele(
                              icone: 'printer',
                              label: 'Imprimer',
                              style: BoutonSmartStyle.secondaire,
                              chargement: _enCours,
                              onPressed:
                                  _enCours
                                      ? null
                                      : () => _partager(impression: true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      BoutonSmartFidele(
                        icone: 'copy',
                        label: 'Copier mon code',
                        style: BoutonSmartStyle.secondaire,
                        onPressed: () => _copierCode(qrData),
                      ),
                      // Copies hors écran, capture recto et verso
                      // même quand une seule face est visible.
                      Offstage(
                        child: Column(
                          children: [
                            RepaintBoundary(key: _cleRecto, child: recto),
                            RepaintBoundary(key: _cleVerso, child: verso),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Verso net, contraste fort, maquette point 86.
/// Bleu profond, logo sur tuile blanche, QR noir sur blanc,
/// coordonnées blanches grasses. Rien d'inventé.
class _VersoCarte extends StatelessWidget {
  final MaCarte carte;
  final String statut;
  final String qrData;

  const _VersoCarte({
    required this.carte,
    required this.statut,
    required this.qrData,
  });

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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 118,
              child: Text(
                titre,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFD6E4F8),
                ),
              ),
            ),
            Expanded(
              child: Text(
                valeur.trim(),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: PaletteEsc.blanc,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('carte-verso-coordonnees'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B2A5B), Color(0xFF1463CC)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Image.asset(
                  'assets/logo-e-system-pro-transparent.png',
                  fit: BoxFit.contain,
                  errorBuilder:
                      (context, error, trace) => const Center(
                        child: Text(
                          'ESC',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0B2A5B),
                          ),
                        ),
                      ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NomUneLigne(
                      texte: eglise.name,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                    const Text(
                      'Carte de membre',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFD6E4F8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(18),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 196,
                backgroundColor: PaletteEsc.blanc,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: PaletteEsc.texte,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            qrData,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.blanc,
            ),
          ),
          const SizedBox(height: 14),
          NomUneLigne(
            texte: membre.fullName,
            alignment: Alignment.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.blanc,
            ),
          ),
          const SizedBox(height: 8),
          ligne('Matricule', membre.matricule),
          ligne('Statut', statut),
          ligne('Téléphone', membre.phone),
          ligne('Courriel', membre.email),
          ligne('Adresse', lieu),
          ligne('Téléphone église', eglise.phone),
          ligne('Courriel église', eglise.email),
        ],
      ),
    );
  }
}

/// Retournement de carte, rotation horizontale douce.
class RotationYTransition extends AnimatedWidget {
  final Widget child;

  const RotationYTransition({
    super.key,
    required Animation<double> animation,
    required this.child,
  }) : super(listenable: animation);

  @override
  Widget build(BuildContext context) {
    final animation = listenable as Animation<double>;
    final angle = (1 - animation.value) * 1.5708;
    return Transform(
      alignment: Alignment.center,
      transform:
          Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle),
      child: child,
    );
  }
}
