import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../state/app_state.dart';
import '../utils/impression.dart';
import '../widgets/carte_membre_visuelle.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Onglet Membre, carte membre vivante, maquette refonte point 86.
/// Format organisme paysage, toucher retourne la carte, verso QR
/// grand et coordonnées réelles. Quatre boutons smart seulement :
/// Retourner, Scanner, Partager, Imprimer. Aucun sous-titre.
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

class _CarteMembreSeule extends StatefulWidget {
  const _CarteMembreSeule();

  @override
  State<_CarteMembreSeule> createState() => _CarteMembreSeuleState();
}

class _CarteMembreSeuleState extends State<_CarteMembreSeule> {
  late Future<MaCarte> _future;
  final GlobalKey _cleCarte = GlobalKey();
  bool _enCours = false;
  bool _verso = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaCarte();
  }

  String _qrData(String? codeEglise, String matricule) =>
      codeEglise != null && codeEglise.isNotEmpty
          ? '$codeEglise:$matricule'
          : matricule;

  Future<void> _partager() async {
    if (_enCours) return;
    setState(() => _enCours = true);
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
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _imprimer() {
    if (impressionWebDisponible) {
      imprimerPage();
    } else {
      _partager();
    }
  }

  void _scanner(MaCarte carte, String qrData) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              backgroundColor: MaquetteTokens.blanc,
              appBar: const AppBarMaquette(title: Text('Scanner')),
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
                        backgroundColor: MaquetteTokens.blanc,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        carte.member.fullName,
                        textAlign: TextAlign.center,
                        style: MaquetteTokens.texte(
                          taille: 17,
                          poids: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        carte.member.matricule,
                        style: MaquetteTokens.texte(
                          taille: 14,
                          couleur: MaquetteTokens.gris,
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

  Widget _bouton(String icone, String libelle, VoidCallback? onTap) {
    return Expanded(
      child: Material(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeLucide(
                  nom: icone,
                  taille: 22,
                  couleur: MaquetteTokens.bleu,
                ),
                const SizedBox(height: 6),
                Text(
                  libelle,
                  maxLines: 1,
                  style: MaquetteTokens.texte(
                    taille: 12.5,
                    poids: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
        final face =
            _verso
                ? _VersoCarte(carte: carte, qrData: qrData)
                : CarteMembreVisuelle(
                  member: carte.member,
                  qrData: qrData,
                  statutCotisation:
                      carte.cotisation != null && carte.cotisation!.configuree
                          ? carte.cotisation!.statutLabel
                          : null,
                );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TitreListeEsc(titre: 'Membre'),
                  const SizedBox(height: 16),
                  Semantics(
                    button: true,
                    label: _verso ? 'Retourner, recto' : 'Retourner, verso',
                    child: InkWell(
                      onTap: () => setState(() => _verso = !_verso),
                      borderRadius: BorderRadius.circular(24),
                      child: RepaintBoundary(key: _cleCarte, child: face),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _bouton(
                        'refresh-cw',
                        'Retourner',
                        () => setState(() => _verso = !_verso),
                      ),
                      const SizedBox(width: 8),
                      _bouton(
                        'scan-line',
                        'Scanner',
                        () => _scanner(carte, qrData),
                      ),
                      const SizedBox(width: 8),
                      _bouton('send', 'Partager', _enCours ? null : _partager),
                      const SizedBox(width: 8),
                      _bouton('printer', 'Imprimer', _imprimer),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Verso de la carte : QR grand, coordonnées réelles seulement.
/// Une coordonnée absente ne s'affiche pas, rien n'est inventé.
class _VersoCarte extends StatelessWidget {
  const _VersoCarte({required this.carte, required this.qrData});

  final MaCarte carte;
  final String qrData;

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
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              titre,
              style: MaquetteTokens.texte(
                taille: 13,
                couleur: MaquetteTokens.gris,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                valeur.trim(),
                textAlign: TextAlign.right,
                style: MaquetteTokens.texte(taille: 13, poids: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('carte-verso-coordonnees'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        border: Border.all(color: MaquetteTokens.ligne),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: QrImageView(
              data: qrData,
              version: QrVersions.auto,
              size: 220,
              backgroundColor: MaquetteTokens.blanc,
            ),
          ),
          const SizedBox(height: 12),
          NomUneLigne(
            texte: membre.fullName,
            alignment: Alignment.center,
            style: MaquetteTokens.texte(taille: 17, poids: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ligne('Matricule', membre.matricule),
          ligne('Fonction', membre.fonctionAffichee),
          if (carte.cotisation != null && carte.cotisation!.configuree)
            ligne('Cotisation', carte.cotisation!.statutLabel),
          ligne('Téléphone', membre.phone),
          ligne('Courriel', membre.email),
          ligne('Église', eglise.name),
          ligne('Code église', eglise.code),
          ligne('Adresse', lieu),
          ligne('Téléphone de l’église', eglise.phone),
          ligne('Courriel de l’église', eglise.email),
        ],
      ),
    );
  }
}
