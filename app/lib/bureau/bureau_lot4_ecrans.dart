import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/bible_hors_ligne_service.dart';
import '../screens/projection_tablette_screen.dart'
    show MediaProjectionTablette;
import 'package:desktop_drop/desktop_drop.dart';

import 'bureau_animations_culte.dart';
import 'bureau_medias_culte.dart';
import 'bureau_app.dart' show BureauCouleurs;
import 'bureau_projection_modele.dart';
import 'bureau_reference_bible_champ.dart';
import 'bureau_mise_a_jour.dart' show versionBureau;
import 'bureau_import.dart';
import 'bureau_bibliotheque.dart';
import 'bureau_palette_eglise.dart';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'bureau_direct_commande.dart';
import 'bureau_direct_ffmpeg.dart';
import 'bureau_sortie.dart';

/// Régie projection lot 4, module secondaire bureau.
/// Bible Louis Segond 1910 exacte hors ligne, chants de
/// l'église, file programme, aperçu, direct, sortie
/// télévision double écran. Aucune écriture base en lecture.

const _bleuClair = Color(0xFF7FB2FF);

Color _fondSortie(BureauReglagesProjection r) => switch (r.fond) {
  BureauFondProjection.nuit => paletteEglise(r).fondProfond,
  BureauFondProjection.blanc => Colors.white,
  BureauFondProjection.bleu => paletteEglise(r).fond,
};

List<Color> _degradeMoment(BureauReglagesProjection r) {
  final palette = paletteEglise(r);
  return [palette.fond, palette.fondProfond];
}

Color _accentReference(BureauReglagesProjection r) =>
    r.fond == BureauFondProjection.blanc
        ? paletteEglise(r).accent
        : paletteEglise(r).accentClair;

Color _texteSortie(BureauReglagesProjection r) => switch (r.contraste) {
  BureauContrasteProjection.blancSurNuit =>
    r.fond == BureauFondProjection.blanc ? BureauCouleurs.texte : Colors.white,
  BureauContrasteProjection.nuitSurBlanc => BureauCouleurs.texte,
  BureauContrasteProjection.bleuSurNuit => paletteEglise(r).accentClair,
};

/// Rendu télévision plein écran, aperçu et sortie partagés.
class BureauRenduDiapo extends StatelessWidget {
  const BureauRenduDiapo({
    super.key,
    required this.diapo,
    required this.reglages,
    required this.eglise,
    this.compact = false,
    this.finMinuteurEpochMs = 0,
    this.heureFixe,
    this.fondTransparent = false,
  });

  final BureauDiapo diapo;
  final BureauReglagesProjection reglages;
  final String eglise;
  final bool compact;
  final int finMinuteurEpochMs;
  final DateTime? heureFixe;
  final bool fondTransparent;

  @override
  Widget build(BuildContext context) {
    // Échelle texte système neutralisée sur la sortie.
    // La taille vient des réglages régie seulement, la mesure
    // automatique et le rendu restent donc identiques.
    // Aperçu régie et télévision montrent la même image.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Builder(
        builder: (context) {
          final contenu = _contenu(context);
          if (reglages.filtreImage == 'aucun' ||
              diapo.type == BureauDiapoType.noir) {
            return contenu;
          }
          // Filtre réel aperçu et sortie, clair ou contraste.
          final matrice =
              reglages.filtreImage == 'clair'
                  ? const <double>[
                    1.06,
                    0,
                    0,
                    0,
                    18,
                    0,
                    1.06,
                    0,
                    0,
                    18,
                    0,
                    0,
                    1.06,
                    0,
                    22,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]
                  : const <double>[
                    1.18,
                    0,
                    0,
                    0,
                    -23,
                    0,
                    1.18,
                    0,
                    0,
                    -23,
                    0,
                    0,
                    1.18,
                    0,
                    -18,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ];
          return ColorFiltered(
            key: ValueKey('filtre-image-${reglages.filtreImage}'),
            colorFilter: ColorFilter.matrix(matrice),
            child: contenu,
          );
        },
      ),
    );
  }

  List<Widget> _surcouches() {
    if (diapo.type == BureauDiapoType.noir) return const [];
    final palette = paletteEglise(reglages);
    Widget bandeau(Key cle, String titre, String texte, double bas) {
      return Positioned(
        left: compact ? 12 : 48,
        bottom: bas,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 260 : 720),
          child: DecoratedBox(
            key: cle,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              border: Border(left: BorderSide(color: palette.accent, width: 5)),
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Color(0x260D3B7A), blurRadius: 12),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 9 : 18,
                vertical: compact ? 5 : 10,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: compact ? 11 : 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (texte.isNotEmpty)
                    Text(
                      texte,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: BureauCouleurs.texte,
                        fontSize: compact ? 10 : 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final verset = diapo.type == BureauDiapoType.verset;
    return [
      if (reglages.bandeauVisible)
        bandeau(
          const ValueKey('bandeau-sortie'),
          eglise,
          reglages.moment,
          reglages.versetBasVisible && verset
              ? (compact ? 58 : 112)
              : (compact ? 12 : 36),
        ),
      if (reglages.versetBasVisible && verset)
        bandeau(
          const ValueKey('verset-bas-sortie'),
          diapo.version.isEmpty
              ? diapo.titre
              : '${diapo.titre} · ${diapo.version}',
          '',
          compact ? 12 : 36,
        ),
    ];
  }

  Widget _contenu(BuildContext context) {
    if (diapo.type == BureauDiapoType.noir) {
      return const ColoredBox(color: Colors.black);
    }
    if (diapo.estMedia) {
      return Stack(
        children: [
          Positioned.fill(
            child: BureauRenduMedia(diapo: diapo, qualite: reglages.qualite),
          ),
          ..._surcouches(),
          if (reglages.horloge)
            _HorlogeDiscret(
              finMinuteurEpochMs: finMinuteurEpochMs,
              heureFixe: heureFixe,
            ),
        ],
      );
    }
    if (diapo.type == BureauDiapoType.logo) {
      // Pause et logo direct, fond blanc pur toujours.
      // Noir seulement par choix explicite de la régie.
      return Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              key: const ValueKey('logo-pause-fond-blanc'),
              color: Colors.white,
              child: LayoutBuilder(
                builder: (context, contraintes) {
                  final base =
                      (contraintes.maxHeight / (compact ? 9.5 : 11)) *
                      reglages.taille;
                  return _LogoPauseAnime(
                    eglise: eglise,
                    hauteur: contraintes.maxHeight,
                    largeur: contraintes.maxWidth,
                    tailleTexte: base.clamp(13.0, 520.0),
                    compact: compact,
                  );
                },
              ),
            ),
          ),
          ..._surcouches(),
          if (reglages.horloge)
            _HorlogeDiscret(
              finMinuteurEpochMs: finMinuteurEpochMs,
              heureFixe: heureFixe,
              sombre: true,
            ),
        ],
      );
    }
    final fond = _fondSortie(reglages);
    final texte =
        reglages.moment.isEmpty
            ? _texteSortie(reglages)
            : paletteEglise(reglages).texte;
    final alignement = reglages.centre ? TextAlign.center : TextAlign.left;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors:
                    fondTransparent
                        ? const [Colors.transparent, Colors.transparent]
                        : reglages.moment.isEmpty
                        ? [fond, fond]
                        : _degradeMoment(reglages),
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                if (reglages.fondMediaChemin.isNotEmpty &&
                    !fondTransparent) ...[
                  Positioned.fill(
                    child: BureauRenduMedia(
                      diapo: BureauDiapo(
                        type: BureauDiapoType.photo,
                        titre: 'Fond',
                        cheminMedia: reglages.fondMediaChemin,
                      ),
                      qualite: reglages.qualite,
                    ),
                  ),
                  // Voile lisibilité, contraste texte gardé.
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0x73071B38)),
                  ),
                ],
                if (reglages.moment.isNotEmpty && !fondTransparent)
                  Positioned.fill(
                    child: BureauAnimationMoment(
                      moment: reglages.moment,
                      lecture: reglages.animationLecture,
                      douce: reglages.animationDouce,
                      fondAnime: reglages.fondAnime,
                      rejouer: reglages.animationRejouer,
                      reglages: reglages,
                    ),
                  ),
                LayoutBuilder(
                  builder: (context, contraintes) {
                    final deuxVersions =
                        diapo.texteSecondaire.trim().isNotEmpty;
                    // Deux colonnes, chaque texte dispose de moitié
                    // largeur. Plafond relevé, ajustement exact ensuite.
                    // Texte vectoriel natif, 720p à 8K selon écran réel.
                    final base =
                        (contraintes.maxHeight /
                            (deuxVersions
                                ? (compact ? 6.8 : 8.0)
                                : (compact ? 9.5 : 11))) *
                        reglages.taille;
                    final tailleTexte = base.clamp(13.0, 650.0);
                    // Zone sûre symétrique, calculée sur la taille
                    // réelle reçue par LayoutBuilder. Même marge à
                    // gauche et à droite, centre exact de la zone
                    // égal au centre de la fenêtre, toute résolution.
                    // Petit moniteur, marges proportionnelles.
                    // Référence et texte gardent toute la place.
                    final margeH =
                        deuxVersions
                            ? math.min(
                              contraintes.maxWidth * 0.12,
                              math.max(
                                compact ? 10.0 : 24.0,
                                contraintes.maxWidth *
                                    (compact ? 0.045 : 0.055),
                              ),
                            )
                            : math.min(
                              contraintes.maxWidth * 0.18,
                              math.max(
                                compact ? 10.0 : 24.0,
                                contraintes.maxWidth * (compact ? 0.06 : 0.08),
                              ),
                            );
                    final margeV = math.min(
                      contraintes.maxHeight * 0.18,
                      math.max(
                        compact ? 6.0 : 18.0,
                        contraintes.maxHeight * 0.08,
                      ),
                    );
                    // Deux versions remontées. Bas réservé horloge
                    // et logo, aucun recouvrement possible.
                    final margeHautDeux = math.max(
                      compact ? 10.0 : 28.0,
                      contraintes.maxHeight * (compact ? 0.035 : 0.045),
                    );
                    final margeBasDeux = math.max(
                      reglages.moment.isNotEmpty
                          ? (compact ? 38.0 : 80.0)
                          : (compact ? 32.0 : 56.0),
                      contraintes.maxHeight * (compact ? 0.16 : 0.065),
                    );
                    return Padding(
                      key: const ValueKey('sortie-zone-sure'),
                      padding: EdgeInsets.fromLTRB(
                        margeH,
                        deuxVersions
                            ? margeHautDeux
                            : reglages.moment.isEmpty
                            ? margeV
                            : contraintes.maxHeight *
                                (compact &&
                                        (reglages.moment == 'Témoignage' ||
                                            reglages.moment == 'Bienvenue') &&
                                        reglages.afficherNomTemoignage &&
                                        reglages.nomTemoignage.trim().isNotEmpty
                                    ? 0.31
                                    : (compact ? 0.43 : 0.47)),
                        margeH,
                        deuxVersions
                            ? margeBasDeux
                            : math.max(
                              margeV,
                              reglages.horloge || reglages.moment.isNotEmpty
                                  ? (compact
                                      ? math.min(
                                        18.0,
                                        contraintes.maxHeight * 0.14,
                                      )
                                      : 72.0)
                                  : 0.0,
                            ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (diapo.section.isNotEmpty)
                            Text(
                              diapo.section.toUpperCase(),
                              textAlign: alignement,
                              style: TextStyle(
                                color: _accentReference(reglages),
                                fontSize: tailleTexte * 0.42,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.6,
                              ),
                            ),
                          if (reglages.moment.isNotEmpty &&
                              diapo.texte.trim().isEmpty) ...[
                            Text(
                              reglages.moment,
                              key: const ValueKey('sortie-moment-titre'),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: tailleTexte * 1.18,
                                fontWeight: FontWeight.w700,
                                height: 1.02,
                                shadows: const [
                                  Shadow(
                                    color: Color(0xFF07162E),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: contraintes.maxHeight * 0.025),
                            Center(
                              child: Container(
                                width: contraintes.maxWidth * 0.12,
                                height: 3,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      paletteEglise(reglages).accentClair,
                                      Colors.transparent,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                            SizedBox(height: contraintes.maxHeight * 0.025),
                            Center(
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: contraintes.maxWidth * 0.018,
                                  vertical: contraintes.maxHeight * 0.012,
                                ),
                                decoration: BoxDecoration(
                                  color: paletteEglise(
                                    reglages,
                                  ).fondProfond.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  sousTitreMomentCulte(reglages.moment),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: paletteEglise(reglages).texteDoux,
                                    fontSize: math.max(
                                      12.0,
                                      tailleTexte * 0.42,
                                    ),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            if ((reglages.moment == 'Témoignage' ||
                                    reglages.moment == 'Bienvenue') &&
                                reglages.afficherNomTemoignage &&
                                reglages.nomTemoignage.trim().isNotEmpty) ...[
                              SizedBox(height: contraintes.maxHeight * 0.022),
                              Center(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: contraintes.maxWidth * 0.72,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      reglages.nomTemoignage.trim(),
                                      key: const ValueKey(
                                        'sortie-nom-temoignage',
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: math.max(
                                          compact ? 11.0 : 20.0,
                                          tailleTexte * 0.52,
                                        ),
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.4,
                                        shadows: const [
                                          Shadow(
                                            color: Color(0xFF07162E),
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ] else if (diapo.type ==
                              BureauDiapoType.minuteur) ...[
                            _MinuteurTexte(
                              diapo: diapo,
                              taille: tailleTexte * 2.2,
                              couleur: texte,
                              alignement: alignement,
                            ),
                            if (diapo.titre.isNotEmpty)
                              Text(
                                diapo.titre,
                                textAlign: alignement,
                                style: TextStyle(
                                  color: texte,
                                  fontSize: tailleTexte * 0.7,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ] else if (diapo.texteSecondaire
                              .trim()
                              .isNotEmpty) ...[
                            Expanded(
                              child: _DeuxVersionsAjustees(
                                diapo: diapo,
                                tailleMax: tailleTexte,
                                couleur: texte,
                                couleurReference: _accentReference(reglages),
                                compact: compact,
                              ),
                            ),
                          ] else ...[
                            Flexible(
                              child: _TexteAjuste(
                                texte: diapo.texte,
                                tailleMax: tailleTexte,
                                couleur: texte,
                                alignement: alignement,
                              ),
                            ),
                            if (diapo.texteSecondaire.trim().isEmpty) ...[
                              SizedBox(
                                height:
                                    compact ? 4 : contraintes.maxHeight * 0.045,
                              ),
                              Text(
                                diapo.type == BureauDiapoType.verset &&
                                        diapo.version.isNotEmpty &&
                                        !diapo.titre.contains(diapo.version)
                                    ? '${diapo.titre} · ${diapo.version}'
                                    : diapo.titre,
                                textAlign: alignement,
                                softWrap: true,
                                style: TextStyle(
                                  color: _accentReference(reglages),
                                  // Référence complète, retour ligne,
                                  // taille selon hauteur moniteur.
                                  fontSize:
                                      compact
                                          ? (contraintes.maxHeight * 0.075)
                                              .clamp(8.0, 13.0)
                                          : math.max(18.0, tailleTexte * 0.52),
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        if (reglages.moment.isNotEmpty && !compact && !fondTransparent)
          Positioned(
            left: 88,
            bottom: 24,
            child: Text(
              'e-System Church',
              style: TextStyle(
                color: paletteEglise(
                  reglages,
                ).texteDoux.withValues(alpha: 0.75),
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.8,
              ),
            ),
          ),
        if (reglages.moment.isNotEmpty && !fondTransparent)
          Positioned(
            right: compact ? 12 : 88,
            bottom: compact ? 10 : 18,
            child: Image.asset(
              'assets/logo-e-system-pro-transparent.png',
              width: compact ? 26 : 54,
              height: compact ? 26 : 54,
              fit: BoxFit.contain,
              semanticLabel: 'Logo e-System Church',
            ),
          ),
        ..._surcouches(),
        if (reglages.horloge)
          _HorlogeDiscret(
            finMinuteurEpochMs: finMinuteurEpochMs,
            heureFixe: heureFixe,
            sombre: reglages.fond == BureauFondProjection.blanc,
          ),
      ],
    );
  }
}

/// Composition mélangeur, base plus calques ordonnés.
/// Aperçu éditable, programme et télévision même rendu.
/// Fondu seulement quand la séquence d'envoi change.
class BureauRenduComposition extends StatelessWidget {
  const BureauRenduComposition({
    super.key,
    required this.diapo,
    required this.calques,
    required this.reglages,
    required this.eglise,
    this.compact = false,
    this.finMinuteurEpochMs = 0,
    this.heureFixe,
    this.transition = BureauTransitionMelangeur.couper,
    this.dureeFonduMs = 800,
    this.sequence = 0,
    this.calqueChoisi,
    this.onChoisirCalque,
    this.onDeplacerCalque,
    this.onRedimensionnerCalque,
    this.onDebutGeste,
  });

  final BureauDiapo diapo;
  final List<BureauCalqueMelangeur> calques;
  final BureauReglagesProjection reglages;
  final String eglise;
  final bool compact;
  final int finMinuteurEpochMs;
  final DateTime? heureFixe;
  final BureauTransitionMelangeur transition;
  final int dureeFonduMs;
  final int sequence;
  final String? calqueChoisi;
  final ValueChanged<String>? onChoisirCalque;
  final void Function(String id, double dx, double dy)? onDeplacerCalque;
  final void Function(String id, double dx, double dy)? onRedimensionnerCalque;
  final VoidCallback? onDebutGeste;

  Widget _calque(
    BuildContext context,
    BureauCalqueMelangeur calque,
    Size scene,
  ) {
    final largeur = scene.width * calque.largeur;
    final hauteur = scene.height * calque.hauteur;
    final visibleLargeur = 1 - calque.recadrageGauche - calque.recadrageDroite;
    final visibleHauteur = 1 - calque.recadrageHaut - calque.recadrageBas;
    final contenu = ClipRect(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: -largeur * calque.recadrageGauche / visibleLargeur,
            top: -hauteur * calque.recadrageHaut / visibleHauteur,
            width: largeur / visibleLargeur,
            height: hauteur / visibleHauteur,
            child: BureauRenduDiapo(
              diapo: calque.diapo,
              reglages: reglages.copie(horloge: false, moment: ''),
              eglise: eglise,
              compact: true,
              heureFixe: heureFixe,
              fondTransparent:
                  !calque.diapo.estMedia &&
                  calque.diapo.type != BureauDiapoType.logo &&
                  calque.diapo.type != BureauDiapoType.noir,
            ),
          ),
        ],
      ),
    );
    final choisi = calque.id == calqueChoisi;
    final editable = onChoisirCalque != null;
    return Positioned(
      left: scene.width * calque.x,
      top: scene.height * calque.y,
      width: largeur,
      height: hauteur,
      child: Opacity(
        opacity: calque.opacite,
        child: GestureDetector(
          key: ValueKey('calque-melangeur-${calque.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: editable ? () => onChoisirCalque!(calque.id) : null,
          onPanStart:
              editable && !calque.verrouille
                  ? (_) {
                    onChoisirCalque!(calque.id);
                    onDebutGeste?.call();
                  }
                  : null,
          onPanUpdate:
              editable && !calque.verrouille
                  ? (d) => onDeplacerCalque?.call(
                    calque.id,
                    d.delta.dx / scene.width,
                    d.delta.dy / scene.height,
                  )
                  : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: contenu),
              if (editable)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color:
                            choisi
                                ? paletteEglise(reglages).accent
                                : Colors.white.withValues(alpha: 0.35),
                        width: choisi ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
              if (editable && choisi && !calque.verrouille)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Listener(
                    key: ValueKey('poignee-calque-${calque.id}'),
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) => onDebutGeste?.call(),
                    onPointerMove:
                        (d) => onRedimensionnerCalque?.call(
                          calque.id,
                          d.delta.dx / scene.width,
                          d.delta.dy / scene.height,
                        ),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: paletteEglise(reglages).accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.open_in_full_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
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
    final scene = LayoutBuilder(
      builder:
          (context, contraintes) => Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: BureauRenduDiapo(
                  diapo: diapo,
                  reglages: reglages,
                  eglise: eglise,
                  compact: compact,
                  finMinuteurEpochMs: finMinuteurEpochMs,
                  heureFixe: heureFixe,
                ),
              ),
              for (final calque in calques)
                if (calque.visible)
                  _calque(
                    context,
                    calque,
                    Size(contraintes.maxWidth, contraintes.maxHeight),
                  ),
            ],
          ),
    );
    if (transition == BureauTransitionMelangeur.couper || sequence == 0) {
      return scene;
    }
    return AnimatedSwitcher(
      duration: Duration(milliseconds: dureeFonduMs.clamp(100, 3000)),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder:
          (courant, precedents) => Stack(
            fit: StackFit.expand,
            children: [...precedents, if (courant != null) courant],
          ),
      child: KeyedSubtree(key: ValueKey('composition-$sequence'), child: scene),
    );
  }
}

/// Horloge discrète télévision, heure réelle et compte rebours.
class _HorlogeDiscret extends StatefulWidget {
  const _HorlogeDiscret({
    required this.finMinuteurEpochMs,
    this.heureFixe,
    this.sombre = false,
  });
  final int finMinuteurEpochMs;
  final DateTime? heureFixe;
  final bool sombre;
  @override
  State<_HorlogeDiscret> createState() => _HorlogeDiscretState();
}

class _HorlogeDiscretState extends State<_HorlogeDiscret> {
  Timer? _tic;
  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maintenant = widget.heureFixe ?? DateTime.now();
    final heure =
        '${maintenant.hour.toString().padLeft(2, '0')}:${maintenant.minute.toString().padLeft(2, '0')}';
    final reste = widget.finMinuteurEpochMs - maintenant.millisecondsSinceEpoch;
    final compte =
        reste > 0
            ? ' · ${(reste ~/ 60000)}:${((reste ~/ 1000) % 60).toString().padLeft(2, '0')}'
            : '';
    return Positioned(
      right: 18,
      bottom: 12,
      child: Text(
        '$heure$compte',
        key: const ValueKey('horloge-television'),
        style: TextStyle(
          color: (widget.sombre ? BureauCouleurs.texte : Colors.white)
              .withValues(alpha: 0.72),
          fontSize: 16,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Taille automatique. Le texte entier tient dans la zone,
/// jamais coupé, jamais défilement caché sur la télévision.
/// Pagination en régie pour les versets très longs.

double _tailleTexteQuiTient(
  String texte,
  double tailleMax,
  double largeur,
  double hauteur,
  TextScaler echelle,
) {
  var bas = 8.0;
  var haut = tailleMax;
  bool tient(double taille) {
    final peintre = TextPainter(
      text: TextSpan(
        text: texte,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: taille,
          height: 1.32,
          fontWeight: FontWeight.w600,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: echelle,
    )..layout(maxWidth: largeur);
    return peintre.height <= hauteur && peintre.width <= largeur;
  }

  if (tient(haut)) return haut;
  for (var i = 0; i < 18; i++) {
    final milieu = (bas + haut) / 2;
    if (tient(milieu)) {
      bas = milieu;
    } else {
      haut = milieu;
    }
  }
  return bas;
}

/// Deux versions Bible, colonnes strictement égales.
/// Gauche principale, droite deuxième, séparateur discret.
/// Même taille automatique des deux côtés, aucun texte coupé.
class _DeuxVersionsAjustees extends StatelessWidget {
  const _DeuxVersionsAjustees({
    required this.diapo,
    required this.tailleMax,
    required this.couleur,
    required this.couleurReference,
    required this.compact,
  });

  final BureauDiapo diapo;
  final double tailleMax;
  final Color couleur;
  final Color couleurReference;
  final bool compact;

  String _entete(String titre, String version) =>
      version.isEmpty ? titre : '$titre · $version';

  double _hauteurEntete(
    String texte,
    double tailleReference,
    double largeur,
    TextScaler echelle,
  ) {
    final peintre = TextPainter(
      text: TextSpan(
        text: texte,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: tailleReference,
          fontWeight: FontWeight.w800,
          height: 1.12,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: echelle,
      maxLines: 3,
    )..layout(maxWidth: largeur);
    return peintre.height;
  }

  Widget _colonne(
    String titre,
    String version,
    String texte,
    double taille,
    double tailleReference,
    double hauteurEntete,
    double ecart,
    Key cle,
    Key cleTexte,
  ) {
    return Column(
      key: cle,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: hauteurEntete,
          child: Align(
            alignment: Alignment.topCenter,
            child: Text(
              _entete(titre, version),
              textAlign: TextAlign.center,
              maxLines: 3,
              softWrap: true,
              style: TextStyle(
                fontFamily: 'Inter',
                color: couleurReference,
                fontSize: tailleReference,
                fontWeight: FontWeight.w800,
                height: 1.12,
              ),
            ),
          ),
        ),
        SizedBox(height: ecart),
        Expanded(
          // Bloc remonté, surtout versets courts. Texte long
          // remplit zone, pagination synchronisée en amont.
          child: Align(
            alignment: Alignment.topCenter,
            child: Text(
              texte,
              key: cleTexte,
              textAlign: TextAlign.center,
              softWrap: true,
              style: TextStyle(
                fontFamily: 'Inter',
                color: couleur,
                fontSize: taille,
                height: 1.28,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final separateur = math.max(
          compact ? 12.0 : 18.0,
          contraintes.maxWidth * 0.028,
        );
        final largeurColonne = (contraintes.maxWidth - separateur) / 2;
        final echelle = MediaQuery.textScalerOf(context);
        // Référence lisible mais compacte, place au verset.
        final tailleReference = math.min(
          (tailleMax * 0.3).clamp(compact ? 7.5 : 16.0, compact ? 10.0 : 38.0),
          math.max(7.5, contraintes.maxHeight * (compact ? 0.085 : 0.052)),
        );
        final titreSecondaire =
            diapo.titreSecondaire.isEmpty ? diapo.titre : diapo.titreSecondaire;
        final hauteurEntete =
            math.max(
                  _hauteurEntete(
                    _entete(diapo.titre, diapo.version),
                    tailleReference,
                    largeurColonne,
                    echelle,
                  ),
                  _hauteurEntete(
                    _entete(titreSecondaire, diapo.versionSecondaire),
                    tailleReference,
                    largeurColonne,
                    echelle,
                  ),
                ) *
                1.08 +
            4;
        final ecart = (contraintes.maxHeight * 0.035).clamp(
          compact ? 5.0 : 12.0,
          compact ? 10.0 : 30.0,
        );
        final hauteurTexte = math.max(
          32.0,
          contraintes.maxHeight - hauteurEntete - ecart,
        );
        // Marge mesure 1,5 pour cent, arrondis jamais coupés.
        final largeurMesure = largeurColonne * 0.985;
        final hauteurMesure = hauteurTexte * 0.985;
        final taille = math.min(
          _tailleTexteQuiTient(
            diapo.texte,
            tailleMax,
            largeurMesure,
            hauteurMesure,
            echelle,
          ),
          _tailleTexteQuiTient(
            diapo.texteSecondaire,
            tailleMax,
            largeurMesure,
            hauteurMesure,
            echelle,
          ),
        );
        return Row(
          key: const ValueKey('sortie-deux-versions'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _colonne(
                diapo.titre,
                diapo.version,
                diapo.texte,
                taille,
                tailleReference,
                hauteurEntete,
                ecart,
                const ValueKey('version-principale-colonne'),
                const ValueKey('version-principale-texte'),
              ),
            ),
            SizedBox(
              width: separateur,
              child: Padding(
                padding: EdgeInsets.only(top: hauteurEntete + ecart),
                child: Center(
                  child: Container(
                    width: 1.5,
                    color: couleurReference.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _colonne(
                titreSecondaire,
                diapo.versionSecondaire,
                diapo.texteSecondaire,
                taille,
                tailleReference,
                hauteurEntete,
                ecart,
                const ValueKey('version-secondaire-colonne'),
                const ValueKey('version-secondaire-texte'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TexteAjuste extends StatelessWidget {
  const _TexteAjuste({
    required this.texte,
    required this.tailleMax,
    required this.couleur,
    required this.alignement,
  });

  final String texte;
  final double tailleMax;
  final Color couleur;
  final TextAlign alignement;

  double _tailleQuiTient(double largeur, double hauteur, TextScaler echelle) {
    var bas = 6.0;
    var haut = tailleMax;
    bool tient(double taille) {
      final peintre = TextPainter(
        text: TextSpan(
          text: texte,
          style: TextStyle(
            fontSize: taille,
            height: 1.32,
            fontWeight: FontWeight.w600,
          ),
        ),
        textAlign: alignement,
        textDirection: TextDirection.ltr,
        // Même échelle que le rendu, mesure jamais faussée.
        textScaler: echelle,
      )..layout(maxWidth: largeur);
      return peintre.height <= hauteur && peintre.width <= largeur;
    }

    if (tient(haut)) return haut;
    for (var i = 0; i < 18; i++) {
      final milieu = (bas + haut) / 2;
      if (tient(milieu)) {
        bas = milieu;
      } else {
        haut = milieu;
      }
    }
    return bas;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final taille = _tailleQuiTient(
          contraintes.maxWidth,
          contraintes.maxHeight,
          MediaQuery.textScalerOf(context),
        );
        // Largeur réelle entière de la zone sûre, texte centré
        // sur cette largeur, jamais sur une largeur héritée.
        return SizedBox(
          width: contraintes.maxWidth,
          height: contraintes.maxHeight,
          child: Center(
            child: Text(
              texte,
              key: const ValueKey('sortie-texte-principal'),
              textAlign: alignement,
              softWrap: true,
              style: TextStyle(
                color: couleur,
                fontSize: taille,
                height: 1.32,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Logo pro intact, grand centré, fond blanc pur.
/// Fondu entrée, pulsation légère, arcs discrets, boucle calme.
class _LogoPauseAnime extends StatefulWidget {
  const _LogoPauseAnime({
    required this.eglise,
    required this.hauteur,
    required this.largeur,
    required this.tailleTexte,
    required this.compact,
  });

  final String eglise;
  final double hauteur;
  final double largeur;
  final double tailleTexte;
  final bool compact;

  @override
  State<_LogoPauseAnime> createState() => _LogoPauseAnimeState();
}

class _LogoPauseAnimeState extends State<_LogoPauseAnime>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controleur;

  @override
  void initState() {
    super.initState();
    _controleur = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animationsReduites =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final hauteurLogo = widget.hauteur * (widget.compact ? 0.56 : 0.62);
    final largeurLogo = math.min(hauteurLogo, widget.largeur * 0.72);
    return AnimatedBuilder(
      animation: _controleur,
      builder: (context, _) {
        final phase = animationsReduites ? 0.5 : _controleur.value;
        final fondu =
            animationsReduites
                ? 1.0
                : Curves.easeOut.transform((phase / 0.07).clamp(0.0, 1.0));
        final pulsation =
            animationsReduites
                ? 1.0
                : 1 + math.sin(phase * math.pi * 2) * 0.012;
        return Opacity(
          key: const ValueKey('logo-pause-blanc-anime'),
          opacity: fondu,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.largeur * 0.06,
                vertical: widget.hauteur * 0.035,
              ),
              // Largeur entière de la zone sûre symétrique.
              // Logo et nom centrés sur cette largeur réelle.
              child: SizedBox(
                width: widget.largeur * 0.88,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: largeurLogo * 1.18,
                      height: hauteurLogo * 1.08,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: Size(largeurLogo * 1.14, hauteurLogo * 1.04),
                            painter: _ArcsLogoPainter(
                              phase: phase,
                              animationsReduites: animationsReduites,
                            ),
                          ),
                          Transform.scale(
                            scale: pulsation,
                            child: Image.asset(
                              'assets/logo-e-system-pro-transparent.png',
                              width: largeurLogo,
                              height: hauteurLogo,
                              fit: BoxFit.contain,
                              semanticLabel: 'Logo e-System Church',
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: widget.hauteur * 0.025),
                    SizedBox(
                      width: double.infinity,
                      child: Text(
                        widget.eglise,
                        key: const ValueKey('sortie-nom-eglise'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: BureauCouleurs.texte,
                          fontSize: widget.tailleTexte * 0.78,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArcsLogoPainter extends CustomPainter {
  const _ArcsLogoPainter({
    required this.phase,
    required this.animationsReduites,
  });

  final double phase;
  final bool animationsReduites;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final rayon = math.min(size.width, size.height) * 0.48;
    final rotation = animationsReduites ? 0.0 : phase * math.pi * 2;
    final arcs = <(Color, double, double, double)>[
      (BureauCouleurs.bleu, 0.34, rotation, 1.15),
      (_bleuClair, 0.28, -rotation * 0.72 + 2.2, 0.82),
      (BureauCouleurs.nuit2, 0.18, rotation * 0.55 + 4.1, 0.58),
    ];
    for (final (couleur, opacite, debut, balayage) in arcs) {
      final pinceau =
          Paint()
            ..color = couleur.withValues(alpha: opacite)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.4, rayon * 0.018)
            ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: rayon),
        debut,
        balayage,
        false,
        pinceau,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcsLogoPainter ancien) =>
      ancien.phase != phase || ancien.animationsReduites != animationsReduites;
}

class _MinuteurTexte extends StatefulWidget {
  const _MinuteurTexte({
    required this.diapo,
    required this.taille,
    required this.couleur,
    required this.alignement,
  });
  final BureauDiapo diapo;
  final double taille;
  final Color couleur;
  final TextAlign alignement;

  @override
  State<_MinuteurTexte> createState() => _MinuteurTexteState();
}

class _MinuteurTexteState extends State<_MinuteurTexte> {
  Timer? _tic;

  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reste = widget.diapo.resteSecondes(DateTime.now());
    final minutes = reste ~/ 60;
    final secondes = (reste % 60).toString().padLeft(2, '0');
    return Text(
      '$minutes:$secondes',
      textAlign: widget.alignement,
      style: TextStyle(
        color: widget.couleur,
        fontSize: widget.taille,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Application de la fenêtre télévision, second écran.
class BureauSortieApp extends StatelessWidget {
  const BureauSortieApp({super.key, required this.etat});
  final ValueListenable<BureauEtatSortie> etat;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        // Sortie télévision, curseur toujours masqué, aucun focus,
        // aucun clic. La régie garde son curseur normal.
        body: MouseRegion(
          key: const ValueKey('sortie-curseur-masque'),
          opaque: true,
          cursor: SystemMouseCursors.none,
          child: ExcludeFocus(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder:
                    (context, contraintes) => SizedBox(
                      width: contraintes.maxWidth,
                      height: contraintes.maxHeight,
                      child: ValueListenableBuilder<BureauEtatSortie>(
                        valueListenable: etat,
                        builder:
                            (context, valeur, _) => BureauRenduComposition(
                              diapo: valeur.diapo,
                              calques: valeur.calques,
                              reglages: valeur.reglages,
                              eglise: valeur.eglise,
                              finMinuteurEpochMs: valeur.finMinuteurEpochMs,
                              transition: valeur.transition,
                              dureeFonduMs: valeur.dureeFonduMs,
                              sequence: valeur.sequence,
                            ),
                      ),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HorlogeRegie extends StatefulWidget {
  const _HorlogeRegie({this.heureFixe});
  final DateTime? heureFixe;
  @override
  State<_HorlogeRegie> createState() => _HorlogeRegieState();
}

class _HorlogeRegieState extends State<_HorlogeRegie> {
  Timer? _tic;
  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.heureFixe ?? DateTime.now();
    return Text(
      '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}:${n.second.toString().padLeft(2, '0')}',
      key: const ValueKey('horloge-regie'),
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Deux espaces séparés, même moteur.
/// Projection, culte classique dimanche.
/// Mélangeur, direct en ligne seulement.
enum BureauModeRegie { projection, melangeur }

class BureauRegieProjection extends StatefulWidget {
  const BureauRegieProjection({
    super.key,
    required this.eglise,
    required this.cleCache,
    this.bible,
    this.heureFixe,
    this.importerChants,
    this.importerBible,
    this.chargerChants,
    this.nomsMembres = const [],
    this.nomInitial = '',
    this.afficherNomInitial = false,
    this.momentInitial = '',
    this.mediaTablette,
    this.actif = true,
    this.mode = BureauModeRegie.projection,
    this.onOuvrirTablette,
  });

  final String eglise;

  /// Clé cache local par église, programme et chants hors ligne.
  final String cleCache;
  final BibleHorsLigneService? bible;
  final DateTime? heureFixe;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  importerChants;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  importerBible;
  final Future<Map<String, dynamic>> Function()? chargerChants;

  /// Noms seulement, aucun contact exposé régie.
  final List<String> nomsMembres;

  /// Nom validé Centre Accueil, aucun contact ni motif.
  final String nomInitial;
  final bool afficherNomInitial;
  final String momentInitial;
  final MediaProjectionTablette? mediaTablette;
  final BureauModeRegie mode;
  final VoidCallback? onOuvrirTablette;

  /// Faux, régie permanente masquée, réception TV gardées,
  /// clavier et focus laissés au module visible.
  final bool actif;

  @override
  State<BureauRegieProjection> createState() => _BureauRegieProjectionState();
}

class _BureauRegieProjectionState extends State<BureauRegieProjection> {
  final _stockage = const FlutterSecureStorage();
  late final BibleHorsLigneService _bible =
      widget.bible ?? BibleHorsLigneService();
  final _recherche = TextEditingController();
  final _chantTitre = TextEditingController();
  final _chantParoles = TextEditingController();
  final _annonceTitre = TextEditingController();
  final _annonceTexte = TextEditingController();
  final _focus = FocusNode();

  int _onglet = 0;
  bool _chargementBible = true;
  String _message = '';
  List<BureauDiapo> _resultats = const [];
  List<BureauDiapo> _programme = const [BureauDiapo.logo];
  List<BureauDiapo> _recents = const [];
  List<BureauChant> _chants = const [];
  BureauDiapo _apercu = BureauDiapo.logo;
  BureauDiapo _direct = BureauDiapo.logo;
  int _indexDirect = 0;
  bool _pause = false;
  bool _projectionActive = false;
  BureauReglagesProjection _reglages = const BureauReglagesProjection();
  List<BureauEcranSortie> _ecrans = const [];
  BureauEcranSortie? _ecranChoisi;
  BureauFenetreSortie? _fenetre;
  int _minutes = 5;
  List<BureauLivreReference> _livres = const [];
  List<BureauDiapo> _pagesDirect = const [];
  int _pageDirect = 0;
  bool _navigationVersets = true;
  // Plage explicite fermée, navigation bornée début et fin.
  bool _intervalleVersetsFerme = false;
  String _livreActuelCode = 'GEN';
  String _livreActuelNom = 'Genèse';
  int _chapitreActuel = 1;
  Timer? _renvoiSortie;
  List<BureauVersionBibleImportee> _versionsImportees = const [];
  String _versionChoisie = 'lsg1910';
  String _versionParallele = '';
  final Map<String, Map<int, String>> _cacheChapitresVersions = {};
  bool _telechargementDeuxiemeVersion = false;
  List<Map<String, dynamic>> _lotsEnAttente = const [];
  final Map<String, double> _progressions = {};
  final _rechercheBibliotheque = TextEditingController();
  final _rechercheCommune = TextEditingController();
  final _defilementDroiteDirect = ScrollController();
  final _calqueTitre = TextEditingController();
  final _calqueTexte = TextEditingController();
  final _defilementBibliotheque = ScrollController();
  int _finMinuteurEpochMs = 0;
  List<BureauMediaLocal> _medias = const [];
  bool _glisserMedia = false;
  String _groupeAnimation = 'Début';
  Timer? _diaporama;
  bool _ouvertureSortieEnCours = false;
  int _sequenceMediaTablette = -1;
  Timer? _reessaiSortie;
  int _essaisSortieAuto = 0;
  bool _envoiSortieEnCours = false;
  bool _envoiSortieEnAttente = false;
  final ValueNotifier<BureauEtatSortie?> _sortieLocale = ValueNotifier(null);
  int _ongletMelangeur = 0;
  List<BureauCalqueMelangeur> _calquesApercu = const [];
  List<BureauCalqueMelangeur> _calquesDirect = const [];
  String? _calqueChoisi;
  BureauTransitionMelangeur _transition = BureauTransitionMelangeur.fondu;
  double _dureeFondu = 0.8;
  int _sequenceDirect = 0;
  bool _directVerrouille = false;
  String _sceneActuelle = '';
  Map<String, BureauSceneMelangeur> _scenes = const {};
  final List<String> _historiqueAnnuler = [];
  final List<String> _historiqueRetablir = [];
  int _compteurCalque = 0;
  final _couleurHex = TextEditingController();
  final _nomTemoignage = TextEditingController();
  String _plateformeDirect = 'YouTube';
  final _directTitre = TextEditingController();
  final _directServeur = TextEditingController(
    text: 'rtmps://a.rtmps.youtube.com/live2',
  );
  final _directCle = TextEditingController();
  final _directCleApi = TextEditingController();
  bool _cleDirectVisible = false;
  String _statutDirect = '';
  final _moteurDirect = BureauMoteurDirect();
  BureauSourceDirect _sourceDirect = BureauSourceDirect.programme;
  BureauQualiteDirect _qualiteDirect = BureauQualiteDirect.hd720;
  BureauAppareilsDirect _appareilsDirect = const BureauAppareilsDirect();
  String _cameraDirect = '';
  String _microDirect = '';
  bool _diffuserYoutube = true;
  bool _diffuserFacebook = false;
  final Map<String, String> _serveursDirect = {
    'YouTube': 'rtmps://a.rtmps.youtube.com/live2',
    'Facebook': 'rtmps://live-api-s.facebook.com:443/rtmp/',
  };
  final Map<String, String> _clesDirect = {'YouTube': '', 'Facebook': ''};
  final Map<String, String> _clesApiDirect = {'YouTube': '', 'Facebook': ''};
  BureauFenetreSortie? _fenetreProgrammeDirect;
  bool _demarrageDirect = false;
  // Sas validation tablette, gardé disposition classique.
  final List<MediaProjectionTablette> _sasTablette = [];
  bool _sasVerrouille = false;
  // Panneaux latéraux repliables, centre prioritaire.
  bool _gaucheReplie = false;
  bool _droiteReplie = false;
  bool? _sortieOuverte;
  // Disposition mémorisée cache sécurisé existant.
  double? _largeurGauche;
  double? _largeurDroite;
  int _ongletDroiteDirect = 0;
  // Ancienne projection version 2, onglet centre Aperçu ou Projection.
  bool _moniteurProjectionV2 = false;
  int _cameraEmplacement = 1;
  double _volumeMicro = 1;
  double _volumeSortie = 1;
  double _volumeMedia = 0.8;
  // Identité e-System bleu blanc seulement, aucun mode sombre.

  bool get _estProjection => widget.mode == BureauModeRegie.projection;

  /// Cache séparé, calques et scènes jamais restaurés en Projection.
  String get _cleCacheMode =>
      _estProjection ? widget.cleCache : '${widget.cleCache}_melangeur';

  BureauPaletteEgliseSpec get _palette => paletteEglise(_reglages);

  void _preparerSuivante() {
    if (!mounted) return;
    final candidates = <BureauDiapo>[
      _apercu,
      if (_indexDirect + 1 < _programme.length) _programme[_indexDirect + 1],
      if (_pagesDirect.length > _pageDirect + 1) _pagesDirect[_pageDirect + 1],
    ];
    for (final diapo in candidates) {
      unawaited(preparerImageProjection(context, diapo));
    }
  }

  void _synchroniserNomTemoignage() {
    if (_nomTemoignage.text != _reglages.nomTemoignage) {
      _nomTemoignage.text = _reglages.nomTemoignage;
    }
  }

  bool _logoPrecharge = false;
  bool _demarre = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.actif) _prechargerLogo();
  }

  void _prechargerLogo() {
    if (_logoPrecharge) return;
    _logoPrecharge = true;
    unawaited(
      precacheImage(
        const AssetImage('assets/logo-e-system-pro-transparent.png'),
        context,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_clavierGlobal);
    _appliquerNomInitial();
    _appliquerMediaTablette();
    if (widget.actif) {
      _demarre = true;
      _demarrer();
    }
    if (widget.mediaTablette != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _apresMediaTablette();
      });
    }
  }

  @override
  void didUpdateWidget(BureauRegieProjection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.actif && !_demarre) {
      _demarre = true;
      _prechargerLogo();
      _demarrer();
    }
    if (widget.actif && !oldWidget.actif && !_enSaisie) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.actif) _focus.requestFocus();
      });
    }
    if (widget.nomInitial != oldWidget.nomInitial ||
        widget.momentInitial != oldWidget.momentInitial ||
        widget.afficherNomInitial != oldWidget.afficherNomInitial) {
      _appliquerNomInitial();
      _envoyerFenetre();
    }
    final media = widget.mediaTablette;
    if (media != null &&
        (media.sequence != oldWidget.mediaTablette?.sequence ||
            media.sequence != _sequenceMediaTablette)) {
      _appliquerMediaTablette();
      _apresMediaTablette();
    }
  }

  void _apresMediaTablette() {
    final media = widget.mediaTablette;
    if (media == null || !_mediaDirect(media)) return;
    _sequenceDirect++;
    _pause = false;
    _envoyerFenetre();
    unawaited(_sauverCache());
    _programmerDiaporama();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _preparerSuivante();
      unawaited(_ouvrirSortieAutomatique());
    });
  }

  void _appliquerNomInitial() {
    if (widget.nomInitial.trim().isEmpty && widget.momentInitial.isEmpty) {
      return;
    }
    _reglages = _reglages.copie(
      moment:
          widget.momentInitial.isEmpty
              ? _reglages.moment
              : widget.momentInitial,
      nomTemoignage: widget.nomInitial.trim(),
      afficherNomTemoignage: widget.afficherNomInitial,
    );
    _groupeAnimation = _groupePourMoment(_reglages.moment);
    _synchroniserNomTemoignage();
  }

  bool _mediaDirect(MediaProjectionTablette media) =>
      media.direct ||
      media.statut == 'validee' ||
      media.statut == 'projetee' ||
      media.type == 'noir';

  @override
  void dispose() {
    _reessaiSortie?.cancel();
    unawaited(_fenetre?.fermer() ?? Future<void>.value());
    unawaited(_moteurDirect.arreter());
    unawaited(_fenetreProgrammeDirect?.fermer() ?? Future<void>.value());
    HardwareKeyboard.instance.removeHandler(_clavierGlobal);
    _renvoiSortie?.cancel();
    _diaporama?.cancel();
    _recherche.dispose();
    _chantTitre.dispose();
    _chantParoles.dispose();
    _annonceTitre.dispose();
    _annonceTexte.dispose();
    _rechercheBibliotheque.dispose();
    _rechercheCommune.dispose();
    _defilementDroiteDirect.dispose();
    _calqueTitre.dispose();
    _calqueTexte.dispose();
    _couleurHex.dispose();
    _nomTemoignage.dispose();
    _directTitre.dispose();
    _directServeur.dispose();
    _directCle.dispose();
    _directCleApi.dispose();
    _defilementBibliotheque.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _appliquerMediaTablette() {
    final media = widget.mediaTablette;
    if (media == null || media.sequence == _sequenceMediaTablette) return;
    _sequenceMediaTablette = media.sequence;
    // Sas validation, aucun média tablette télévision sans régie.
    // Direct pasteur gardé, sauf verrouillage sas actif.
    if (_estProjection &&
        media.type != 'noir' &&
        (!_mediaDirect(media) || _sasVerrouille)) {
      void ranger() {
        if (!_sasTablette.any((m) => m.sequence == media.sequence)) {
          _sasTablette.add(media);
        }
        _message = 'Sas tablette · validation régie requise';
      }

      if (mounted) {
        setState(ranger);
      } else {
        ranger();
      }
      return;
    }
    final diapo = switch (media.type) {
      'noir' => BureauDiapo.noir,
      'video' => BureauDiapo(
        type: BureauDiapoType.video,
        titre: media.titre,
        cheminMedia: media.chemin,
      ),
      'presentation' => BureauDiapo(
        type: BureauDiapoType.annonce,
        titre: media.titre,
        texte: media.texte.isEmpty ? media.titre : media.texte,
      ),
      _ => BureauDiapo(
        type: BureauDiapoType.photo,
        titre: media.titre,
        cheminMedia: media.chemin,
        dureeSecondes: 0,
      ),
    };
    final direct = _mediaDirect(media);
    void appliquer() {
      // Programme automatique, même média jamais doublé.
      final existe = _programme.any(
        (d) =>
            d.titre == diapo.titre &&
            d.cheminMedia == diapo.cheminMedia &&
            d.texte == diapo.texte,
      );
      if (!existe && media.type != 'noir') {
        final position = (_indexDirect + 1).clamp(0, _programme.length);
        _programme = [..._programme]..insert(position, diapo);
      }
      if (_estProjection) {
        _apercu = diapo;
        if (direct) {
          _direct = diapo;
          _pagesDirect = paginerDiapo(diapo);
          _pageDirect = 0;
          _pause = false;
          _sequenceDirect++;
        }
        _calquesApercu = const [];
        if (direct) _calquesDirect = const [];
        _calqueChoisi = null;
      } else {
        _apercu = BureauDiapo.noir;
        if (direct) _direct = BureauDiapo.noir;
        final (x, y, largeur, hauteur) = switch (media.place) {
          'bas_ecran' => (0.08, 0.62, 0.84, 0.32),
          'cote_droit' => (0.58, 0.08, 0.38, 0.84),
          _ => (0.0, 0.0, 1.0, 1.0),
        };
        final calque = BureauCalqueMelangeur(
          id: 'tablette-${media.demandeId}-${media.sequence}',
          diapo: diapo,
          nom: media.titre,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
        );
        _calquesApercu = [calque];
        if (direct) _calquesDirect = [calque];
        _calqueChoisi = calque.id;
      }
      _message =
          direct
              ? 'Reçu · télévision automatique'
              : 'Reçu · aperçu prêt, validation régie';
    }

    if (mounted) {
      setState(appliquer);
    } else {
      appliquer();
    }
    if (direct) _envoyerFenetre();
    unawaited(_sauverCache());
    _preparerSuivante();
  }

  Future<void> _demarrer() async {
    // Cache et Bible en parallèle. Si la version église arrive après,
    // programme, direct, calques et scènes sont convertis sans mélange.
    unawaited(_lireCache());
    unawaited(_chargerEcrans());
    unawaited(_chargerClesDirect());
    await _chargerLivres();
    await _versetDemarrage();
  }

  Future<void> _chargerClesDirect() async {
    try {
      for (final plateforme in ['YouTube', 'Facebook']) {
        final base = '${widget.cleCache}_direct_${plateforme.toLowerCase()}';
        _clesDirect[plateforme] =
            await _stockage.read(key: '${base}_cle') ?? '';
        _clesApiDirect[plateforme] =
            await _stockage.read(key: '${base}_api') ?? '';
        final serveur = await _stockage.read(key: '${base}_serveur');
        if (serveur != null && serveur.isNotEmpty) {
          _serveursDirect[plateforme] = serveur;
        }
      }
      if (!mounted) return;
      setState(() {
        _directCle.text = _clesDirect[_plateformeDirect] ?? '';
        _directCleApi.text = _clesApiDirect[_plateformeDirect] ?? '';
        _directServeur.text = _serveursDirect[_plateformeDirect] ?? '';
      });
    } catch (_) {}
  }

  Future<void> _sauverClesDirect() async {
    // Coffre sécurisé seulement, jamais cache programme,
    // jamais journal, jamais affichage après saisie.
    _clesDirect[_plateformeDirect] = _directCle.text.trim();
    _clesApiDirect[_plateformeDirect] = _directCleApi.text.trim();
    _serveursDirect[_plateformeDirect] = _directServeur.text.trim();
    try {
      for (final plateforme in ['YouTube', 'Facebook']) {
        final base = '${widget.cleCache}_direct_${plateforme.toLowerCase()}';
        await _stockage.write(
          key: '${base}_cle',
          value: _clesDirect[plateforme] ?? '',
        );
        await _stockage.write(
          key: '${base}_api',
          value: _clesApiDirect[plateforme] ?? '',
        );
        await _stockage.write(
          key: '${base}_serveur',
          value: _serveursDirect[plateforme] ?? '',
        );
      }
    } catch (_) {}
  }

  Future<void> _lireCache() async {
    try {
      final versionAvant = _versionChoisie;
      var brut = await _stockage.read(key: _cleCacheMode);
      if ((brut == null || brut.isEmpty) && !_estProjection) {
        // Migration ancien cache commun, mélangeur seulement.
        brut = await _stockage.read(key: widget.cleCache);
      }
      if (brut == null || brut.isEmpty) return;
      final json = jsonDecode(brut) as Map<String, dynamic>;
      List<BureauDiapo> diapos(String cle) => [
        for (final e in (json[cle] as List? ?? const []))
          BureauDiapo.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
      if (!mounted) return;
      setState(() {
        final programme = diapos('programme');
        if (programme.isNotEmpty) _programme = programme;
        _recents = diapos('recents');
        _chants = [
          for (final e in (json['chants'] as List? ?? const []))
            BureauChant.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        if (json['reglages'] is Map) {
          _reglages = BureauReglagesProjection.fromJson(
            Map<String, dynamic>.from(json['reglages'] as Map),
          );
        }
        _lotsEnAttente = [
          for (final e in (json['lots_en_attente'] as List? ?? const []))
            Map<String, dynamic>.from(e as Map),
        ];
        _medias =
            [
              for (final e in (json['medias'] as List? ?? const []))
                BureauMediaLocal.fromJson(Map<String, dynamic>.from(e as Map)),
            ].where((m) => m.chemin.isNotEmpty).toList();
        List<BureauCalqueMelangeur> calques(String cle) => [
          for (final e in (json[cle] as List? ?? const []))
            BureauCalqueMelangeur.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        if (_estProjection) {
          _calquesApercu = const [];
          _calquesDirect = const [];
          _calqueChoisi = null;
          _transition = BureauTransitionMelangeur.couper;
          _directVerrouille = false;
          _sceneActuelle = '';
          _scenes = const {};
        } else {
          _calquesApercu = calques('calques_apercu');
          _calquesDirect = calques('calques_direct');
          _calqueChoisi = _calquesApercu.lastOrNull?.id;
          _transition =
              json['transition_melangeur'] == 'couper'
                  ? BureauTransitionMelangeur.couper
                  : BureauTransitionMelangeur.fondu;
          _dureeFondu = ((json['duree_fondu'] as num?)?.toDouble() ?? 0.8)
              .clamp(0.1, 3.0);
          _directVerrouille = json['direct_verrouille'] == true;
          _sceneActuelle = json['scene_actuelle']?.toString() ?? '';
          _scenes = {
            for (final e
                in (json['scenes_melangeur'] as Map? ?? const {}).entries)
              e.key.toString(): BureauSceneMelangeur.fromJson(
                Map<String, dynamic>.from(e.value as Map),
              ),
          };
        }
        _onglet = ((json['tiroir_bibliotheque'] as num?)?.toInt() ?? 0).clamp(
          0,
          5,
        );
        _largeurGauche = (json['largeur_gauche'] as num?)?.toDouble();
        _largeurDroite = (json['largeur_droite'] as num?)?.toDouble();
        _cameraEmplacement =
            ((json['camera_emplacement'] as num?)?.toInt() ?? 1).clamp(1, 5);
        _volumeMicro = ((json['volume_micro'] as num?)?.toDouble() ?? 1).clamp(
          0,
          1.5,
        );
        _volumeSortie = ((json['volume_sortie'] as num?)?.toDouble() ?? 1)
            .clamp(0, 1.5);
        _volumeMedia = ((json['volume_media'] as num?)?.toDouble() ?? 0.8)
            .clamp(0, 1);
        _groupeAnimation = _groupePourMoment(_reglages.moment);
        _synchroniserNomTemoignage();
        _appliquerNomInitial();
        _versionChoisie = json['version_choisie']?.toString() ?? 'lsg1910';
        _versionParallele = json['version_parallele']?.toString() ?? '';
        _apercu = _programme.first;
        _direct = _programme.first;
        _sequenceMediaTablette = -1;
        _appliquerMediaTablette();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _preparerSuivante();
      });
      if (_versionChoisie != versionAvant) {
        await _changerVersionBible(_versionChoisie);
      }
    } catch (_) {
      // Cache absent ou illisible, régie neuve sans perte.
    }
    try {
      final brutVersions = await _stockage.read(
        key: '${widget.cleCache}_versions',
      );
      if (brutVersions != null && brutVersions.isNotEmpty && mounted) {
        final liste = jsonDecode(brutVersions) as List;
        setState(() {
          _versionsImportees = [
            for (final e in liste)
              _versionDepuisJson(Map<String, dynamic>.from(e as Map)),
          ];
        });
      }
    } catch (_) {}
    unawaited(_chargerDistant());
    unawaited(_rejouerLots());
  }

  Future<void> _sauverCache() async {
    try {
      await _stockage.write(
        key: _cleCacheMode,
        value: jsonEncode({
          'programme': [for (final d in _programme) d.toJson()],
          'recents': [for (final d in _recents) d.toJson()],
          'chants': [for (final c in _chants) c.toJson()],
          'reglages': _reglages.toJson(),
          'lots_en_attente': _lotsEnAttente,
          'version_choisie': _versionChoisie,
          'version_parallele': _versionParallele,
          'medias': [for (final m in _medias) m.toJson()],
          'tiroir_bibliotheque': _onglet,
          'largeur_gauche': _largeurGauche,
          'largeur_droite': _largeurDroite,
          'camera_emplacement': _cameraEmplacement,
          'volume_micro': _volumeMicro,
          'volume_sortie': _volumeSortie,
          'volume_media': _volumeMedia,
          if (!_estProjection) ...{
            'calques_apercu': [for (final c in _calquesApercu) c.toJson()],
            'calques_direct': [for (final c in _calquesDirect) c.toJson()],
            'transition_melangeur': _transition.name,
            'duree_fondu': _dureeFondu,
            'direct_verrouille': _directVerrouille,
            'scene_actuelle': _sceneActuelle,
            'scenes_melangeur': {
              for (final e in _scenes.entries) e.key: e.value.toJson(),
            },
          },
        }),
      );
    } catch (_) {
      // Hors ligne local indisponible, régie continue.
    }
  }

  BureauVersionBibleImportee _versionDepuisJson(Map<String, dynamic> j) =>
      BureauVersionBibleImportee(
        code: j['code']?.toString() ?? '',
        nom: j['nom']?.toString() ?? '',
        langue: j['langue']?.toString() ?? '',
        licence: j['licence']?.toString() ?? '',
        versets: {
          for (final e in (j['versets'] as Map? ?? const {}).entries)
            e.key.toString(): e.value.toString(),
        },
      );

  Map<String, dynamic> _versionVersJson(BureauVersionBibleImportee v) => {
    'code': v.code,
    'nom': v.nom,
    'langue': v.langue,
    'licence': v.licence,
    'versets': v.versets,
  };

  Future<void> _sauverVersions() async {
    try {
      await _stockage.write(
        key: '${widget.cleCache}_versions',
        value: jsonEncode([
          for (final v in _versionsImportees) _versionVersJson(v),
        ]),
      );
    } catch (_) {}
  }

  Future<void> _chargerDistant() async {
    final charger = widget.chargerChants;
    if (charger == null) return;
    try {
      final data = await charger();
      final items = (data['items'] as List? ?? const []);
      if (!mounted || items.isEmpty) return;
      final distants = [
        for (final e in items)
          BureauChant.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
      setState(() {
        final titres = _chants.map((c) => c.titre.toLowerCase()).toSet();
        _chants = [
          ..._chants,
          for (final c in distants)
            if (!titres.contains(c.titre.toLowerCase())) c,
        ];
      });
      unawaited(_sauverCache());
    } catch (_) {
      // Hors ligne, cache local seulement.
    }
  }

  Future<void> _rejouerLots() async {
    if (_lotsEnAttente.isEmpty) return;
    final restants = <Map<String, dynamic>>[];
    for (final lot in _lotsEnAttente) {
      try {
        if (lot['type'] == 'chants') {
          await widget.importerChants?.call(
            Map<String, dynamic>.from(lot['charge'] as Map),
          );
        } else {
          await widget.importerBible?.call(
            Map<String, dynamic>.from(lot['charge'] as Map),
          );
        }
      } catch (_) {
        restants.add(lot);
      }
    }
    if (!mounted) return;
    setState(() => _lotsEnAttente = restants);
    unawaited(_sauverCache());
  }

  Future<void> _envoyerLot(String type, Map<String, dynamic> charge) async {
    try {
      if (type == 'chants') {
        await widget.importerChants?.call(charge);
      } else {
        await widget.importerBible?.call(charge);
      }
    } catch (_) {
      // Hors ligne, lot gardé, rejeu automatique ensuite.
      if (!mounted) return;
      setState(
        () =>
            _lotsEnAttente = [
              ..._lotsEnAttente,
              {'type': type, 'charge': charge},
            ],
      );
      unawaited(_sauverCache());
    }
  }

  bool get _anglaisBible {
    if (_versionChoisie == 'kjv') return true;
    if (_versionChoisie == 'lsg1910') return false;
    final langue =
        _versionsImportees
            .where((v) => v.code == _versionChoisie)
            .firstOrNull
            ?.langue
            .toLowerCase() ??
        '';
    return langue.contains('english') ||
        langue.contains('anglais') ||
        langue == 'en';
  }

  String get _versionBibleBase => _anglaisBible ? 'kjv' : 'lsg1910';

  String _nomVersion(String code) => switch (code) {
    'lsg1910' || 'fraLSG' => 'Louis Segond 1910',
    'kjv' || 'eng-kjv' => 'King James Version',
    _ =>
      _versionsImportees.where((v) => v.code == code).firstOrNull?.nom ??
          catalogueBibliotheque.where((e) => e.id == code).firstOrNull?.titre ??
          code,
  };

  String get _nomVersionChoisie => _nomVersion(_versionChoisie);

  String get _nomDeuxiemeVersion =>
      _versionParallele.isEmpty ? '' : _nomVersion(_versionParallele);

  String _codeEquivalent(String code) => switch (code) {
    'fraLSG' => 'lsg1910',
    'eng-kjv' => 'kjv',
    _ => code,
  };

  bool _versionAnglaise(String code) {
    if (_codeEquivalent(code) == 'kjv') return true;
    if (_codeEquivalent(code) == 'lsg1910') return false;
    final langue =
        (_versionsImportees.where((v) => v.code == code).firstOrNull?.langue ??
                catalogueBibliotheque
                    .where((e) => e.id == code)
                    .firstOrNull
                    ?.langue ??
                '')
            .toLowerCase();
    return langue.contains('english') ||
        langue.contains('anglais') ||
        langue == 'en';
  }

  /// Versions réellement utilisables ou téléchargeables depuis
  /// la bibliothèque intégrée. Aucune version inventée.
  List<({String code, String nom, bool aTelecharger})>
  get _optionsDeuxiemeVersion {
    final options = <({String code, String nom, bool aTelecharger})>[];
    final codes = <String>{};
    void ajouter(String code, String nom, bool aTelecharger) {
      final equivalent = _codeEquivalent(code);
      if (equivalent == _codeEquivalent(_versionChoisie) ||
          !codes.add(equivalent)) {
        return;
      }
      options.add((code: code, nom: nom, aTelecharger: aTelecharger));
    }

    ajouter('lsg1910', 'Louis Segond 1910', false);
    ajouter('kjv', 'King James Version', false);
    for (final v in _versionsImportees) {
      ajouter(v.code, v.nom, false);
    }
    for (final e in catalogueBibliotheque.where(
      (e) => e.type == BureauTypeBibliotheque.bible,
    )) {
      ajouter(e.id, e.titre, true);
    }
    // Choix restauré avant chargement des versions importées.
    if (_versionParallele.isNotEmpty &&
        !options.any((o) => o.code == _versionParallele)) {
      ajouter(
        _versionParallele,
        _nomVersion(_versionParallele),
        catalogueBibliotheque.any((e) => e.id == _versionParallele),
      );
    }
    return options;
  }

  String? _texteVersion(
    String codeVersion,
    String livre,
    int chapitre,
    int verset,
  ) {
    final version =
        _versionsImportees.where((v) => v.code == codeVersion).firstOrNull;
    return version?.versets['$livre.$chapitre.$verset'];
  }

  Future<String?> _texteVersionComplet(
    String codeVersion,
    String livre,
    int chapitre,
    int verset,
  ) async {
    final importe = _texteVersion(codeVersion, livre, chapitre, verset);
    if (importe != null) return importe;
    final code = _codeEquivalent(codeVersion);
    if (code != 'lsg1910' && code != 'kjv') return null;
    final cle = '$code.$livre.$chapitre';
    var versets = _cacheChapitresVersions[cle];
    if (versets == null) {
      final charge = await _bible.getChapitreBible(
        code: livre,
        chapitre: chapitre,
        version: code,
      );
      versets = {for (final v in charge.versets) v.numero: v.texte};
      _cacheChapitresVersions[cle] = versets;
    }
    return versets[verset];
  }

  Future<String> _titreVersion(
    String codeVersion,
    String livre,
    int chapitre,
    int verset,
    int? versetFin,
  ) async {
    final livres = await _bible.getLivresBible(
      version: _versionAnglaise(codeVersion) ? 'kjv' : 'lsg1910',
    );
    final nom =
        livres.where((l) => l.code == livre).firstOrNull?.nomCourt ?? livre;
    final suffixe =
        versetFin == null || versetFin == verset ? '' : '-$versetFin';
    return '$nom $chapitre:$verset$suffixe';
  }

  Future<BureauDiapo> _diapoVersetsVersions({
    required String livre,
    required int chapitre,
    required List<int> versets,
    String textePrincipalRepli = '',
  }) async {
    final debut = versets.first;
    final fin = versets.last;
    final principaux = <String>[];
    final secondaires = <String>[];
    for (final verset in versets) {
      principaux.add(
        await _texteVersionComplet(_versionChoisie, livre, chapitre, verset) ??
            (versets.length == 1 ? textePrincipalRepli : ''),
      );
      if (_versionParallele.isNotEmpty) {
        secondaires.add(
          await _texteVersionComplet(
                _versionParallele,
                livre,
                chapitre,
                verset,
              ) ??
              '',
        );
      }
    }
    final titre = await _titreVersion(
      _versionChoisie,
      livre,
      chapitre,
      debut,
      fin,
    );
    final titreSecondaire =
        _versionParallele.isEmpty
            ? ''
            : await _titreVersion(
              _versionParallele,
              livre,
              chapitre,
              debut,
              fin,
            );
    return BureauDiapo(
      type: BureauDiapoType.verset,
      titre: titre,
      version: _nomVersionChoisie,
      texte: principaux.where((t) => t.isNotEmpty).join(' '),
      titreSecondaire: titreSecondaire,
      texteSecondaire: secondaires.where((t) => t.isNotEmpty).join(' '),
      versionSecondaire: _nomDeuxiemeVersion,
    );
  }

  Future<void> _appliquerChants(
    List<BureauChantImporte> importes, {
    required String recueil,
    required bool partage,
    required String choixDoublons,
  }) async {
    final lotId = 'lot-${DateTime.now().millisecondsSinceEpoch}';
    final nouveaux = <BureauChant>[];
    for (final c in importes) {
      if (c.titre.isEmpty || c.paroles.isEmpty) continue;
      final existe = _chants.any(
        (e) => normaliserProjection(e.titre) == normaliserProjection(c.titre),
      );
      var titre = c.titre;
      if (existe && choixDoublons == 'garder') continue;
      if (existe && choixDoublons == 'copie') titre = '${c.titre} (copie)';
      nouveaux.add(
        BureauChant(
          titre: titre,
          paroles: c.paroles,
          auteur: c.auteur,
          copyright: c.copyright,
          ccli: c.ccli,
          recueil: recueil.isEmpty ? c.recueil : recueil,
          langue: c.langue,
          tonalite: c.tonalite,
          source: c.source,
          partageAnnexes: partage,
          lotId: lotId,
        ),
      );
    }
    setState(() {
      final titres = nouveaux.map((c) => normaliserProjection(c.titre)).toSet();
      _chants = [
        ...nouveaux,
        for (final c in _chants)
          if (!titres.contains(normaliserProjection(c.titre))) c,
      ];
      _message = '${nouveaux.length} chant(s) importé(s).';
    });
    unawaited(_sauverCache());
    await _envoyerLot('chants', {
      'lot_id': lotId,
      'choix_doublons': choixDoublons,
      'partage_annexes': partage,
      'chants': [
        for (final c in nouveaux)
          {
            ...c.toJson(),
            'cle_client': '$lotId-${normaliserProjection(c.titre)}',
          },
      ],
    });
  }

  Future<void> _appliquerBible(
    BureauVersionBibleImportee version, {
    required bool partage,
    bool choisirCommePrincipale = true,
  }) async {
    final lotId = 'lot-${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _versionsImportees = [
        version,
        for (final v in _versionsImportees)
          if (v.code != version.code) v,
      ];
      if (choisirCommePrincipale) _versionChoisie = version.code;
      _message = '${version.nom} · ${version.totalVersets} versets hors ligne.';
    });
    unawaited(_sauverVersions());
    unawaited(_sauverCache());
    await _envoyerLot('bible', {
      'lot_id': lotId,
      'partage_annexes': partage,
      'code': version.code,
      'nom': version.nom,
      'langue': version.langue,
      'licence': version.licence,
      'cle_client': '$lotId-${version.code}',
      'versets': [
        for (final e in version.versets.entries)
          {
            'livre': e.key.split('.')[0],
            'chapitre': int.tryParse(e.key.split('.')[1]) ?? 1,
            'verset': int.tryParse(e.key.split('.')[2]) ?? 1,
            'texte': e.value,
          },
      ],
    });
  }

  Future<void> _confirmerImport({
    required String titre,
    required List<String> lignes,
    required List<String> erreurs,
  }) async {
    // Aperçu, licence, recueil, partage, doublons. Autosave choix cache.
    final recueil = TextEditingController();
    var partage = false;
    var atteste = false;
    var choix = 'garder';
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, maj) => AlertDialog(
                  title: Text(titre),
                  content: SizedBox(
                    width: 560,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final l in lignes.take(30))
                            Text(l, style: const TextStyle(fontSize: 13)),
                          if (lignes.length > 30)
                            Text('… ${lignes.length - 30} de plus'),
                          if (erreurs.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            for (final e in erreurs.take(10))
                              Text(
                                e,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: BureauCouleurs.rouge,
                                ),
                              ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: recueil,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Recueil',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final c in ['garder', 'remplacer', 'copie'])
                                ChoiceChip(
                                  label: Text('Doublons, $c'),
                                  selected: choix == c,
                                  onSelected: (_) => maj(() => choix = c),
                                ),
                            ],
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Partager aux annexes'),
                            value: partage,
                            onChanged: (v) => maj(() => partage = v ?? false),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Droit d’usage confirmé par l’église',
                            ),
                            value: atteste,
                            onChanged: (v) => maj(() => atteste = v ?? false),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          atteste ? () => Navigator.pop(context, true) : null,
                      child: const Text('Importer'),
                    ),
                  ],
                ),
          ),
    );
    if (confirme == true && mounted) {
      _dernierRecueil = recueil.text.trim();
      _dernierPartage = partage;
      _dernierChoixDoublons = choix;
    }
    recueil.dispose();
    if (confirme != true) throw const FormatException('Import annulé.');
  }

  String _dernierRecueil = '';
  bool _dernierPartage = false;
  String _dernierChoixDoublons = 'garder';

  Future<void> _importerFichier(bool bible) async {
    final resultat = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: const [
        'txt',
        'cho',
        'chordpro',
        'pro',
        'xml',
        'osis',
        'usfm',
        'sfm',
        'csv',
        'json',
        'zip',
        'abc',
        'usr',
      ],
    );
    if (resultat == null || !mounted) return;
    try {
      for (final fichier in resultat.files) {
        final octets = fichier.bytes;
        if (octets == null) continue;
        if (bible) {
          final analyse = analyserBibleOctets(octets, fichier.name);
          for (final version in analyse.versions) {
            await _confirmerImport(
              titre: 'Importer ${version.nom}',
              lignes: [
                '${version.livres.length} livres · ${version.totalVersets} versets',
                'Licence, ${version.licence.isEmpty ? 'à confirmer' : version.licence}',
              ],
              erreurs: [...analyse.erreurs, ...version.erreurs],
            );
            await _appliquerBible(version, partage: _dernierPartage);
          }
          if (analyse.versions.isEmpty) {
            setState(
              () =>
                  _message =
                      analyse.erreurs.firstOrNull ?? 'Aucune version lue.',
            );
          }
        } else {
          final analyse = analyserParolesOctets(octets, fichier.name);
          await _confirmerImport(
            titre: 'Importer les paroles',
            lignes: [
              for (final c in analyse.chants)
                '${c.titre} · ${c.auteur} · ${c.copyright}',
            ],
            erreurs: [
              ...analyse.erreurs,
              for (final c in analyse.chants) ...c.erreurs,
            ],
          );
          await _appliquerChants(
            analyse.chants,
            recueil: _dernierRecueil,
            partage: _dernierPartage,
            choixDoublons: _dernierChoixDoublons,
          );
        }
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _message = e.message);
    }
  }

  Future<bool> _telechargerBibliotheque(
    BureauEntreeBibliotheque entree, {
    bool choisirCommePrincipale = true,
  }) async {
    setState(() => _progressions[entree.id] = 0);
    try {
      final client = http.Client();
      final reponse = await client.send(
        http.Request('GET', Uri.parse(entree.url)),
      );
      final total = reponse.contentLength ?? 0;
      final octets = <int>[];
      await for (final morceau in reponse.stream) {
        octets.addAll(morceau);
        if (mounted && total > 0) {
          setState(() => _progressions[entree.id] = octets.length / total);
        }
      }
      client.close();
      if (!mounted) return false;
      if (entree.type == BureauTypeBibliotheque.bible) {
        final analyse = analyserBibleOctets(octets, entree.nomFichier);
        final version = analyse.version;
        if (version == null) throw const FormatException('Version illisible.');
        await _appliquerBible(
          choisirCommePrincipale: choisirCommePrincipale,
          BureauVersionBibleImportee(
            code: entree.id,
            nom: entree.titre,
            langue: entree.langue,
            licence: entree.licence,
            versets: version.versets,
            erreurs: version.erreurs,
          ),
          partage: false,
        );
      } else {
        final analyse = analyserParolesOctets(octets, entree.nomFichier);
        await _appliquerChants(
          analyse.chants,
          recueil: entree.titre,
          partage: false,
          choixDoublons: 'garder',
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        setState(
          () => _message = 'Téléchargement impossible, réessayer en ligne.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _progressions.remove(entree.id));
    }
  }

  Future<void> _chargerEcrans() async {
    try {
      final ecrans = await ecransSortie();
      if (!mounted) return;
      setState(() {
        _ecrans = ecrans;
        _ecranChoisi =
            ecrans.where((e) => !e.principal).firstOrNull ?? ecrans.firstOrNull;
      });
    } catch (_) {
      if (mounted) setState(() => _ecrans = const []);
    }
  }

  Future<void> _chargerLivres() async {
    final versionBase = _versionBibleBase;
    try {
      final livres = await _bible.getLivresBible(version: versionBase);
      if (!mounted || versionBase != _versionBibleBase) return;
      setState(() {
        _livres = [
          for (final l in livres)
            BureauLivreReference(l.code, l.nomCourt, l.nom),
        ];
      });
    } catch (_) {
      // Suggestions absentes, recherche exacte gardée.
    }
  }

  Future<void> _versetDemarrage() async {
    final versionChoisie = _versionChoisie;
    final versionParallele = _versionParallele;
    final anglais = _anglaisBible;
    try {
      final verset = await _diapoVersetsVersions(
        livre: 'GEN',
        chapitre: 1,
        versets: const [1],
      );
      final resultats = <BureauDiapo>[];
      for (var numero = 1; numero <= 12; numero++) {
        resultats.add(
          await _diapoVersetsVersions(
            livre: 'GEN',
            chapitre: 1,
            versets: [numero],
          ),
        );
      }
      if (!mounted ||
          versionChoisie != _versionChoisie ||
          versionParallele != _versionParallele) {
        return;
      }
      _livreActuelCode = 'GEN';
      _livreActuelNom = anglais ? 'Genesis' : 'Genèse';
      _chapitreActuel = 1;
      setState(() {
        _resultats = resultats;
        final programmeDefaut =
            _programme.length == 1 &&
            _programme.first.type == BureauDiapoType.logo;
        if (programmeDefaut) {
          _programme = [BureauDiapo.logo, verset];
          // Média tablette ou programme restauré jamais écrasé.
          if (widget.mediaTablette == null) _apercu = verset;
        }
        _intervalleVersetsFerme = false;
        _chargementBible = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _chargementBible = false;
          _message =
              _anglaisBible
                  ? 'Offline Bible unavailable.'
                  : 'Bible hors ligne indisponible.';
        });
      }
    }
  }

  Future<void> _chercher() async {
    final saisie = _recherche.text.trim();
    if (saisie.isEmpty) return;
    setState(() {
      _chargementBible = true;
      _message = '';
    });
    try {
      final reference =
          analyserReference(saisie) ??
          analyserPlageSeule(saisie, _livreActuelNom);
      if (reference != null) {
        final livres = await _bible.getLivresBible(version: _versionBibleBase);
        _livres = [
          for (final l in livres)
            BureauLivreReference(l.code, l.nomCourt, l.nom),
        ];
        final resolu = resoudreLivreReference(reference.livre, _livres);
        final livre =
            resolu == null
                ? null
                : livres.where((l) => l.code == resolu.code).firstOrNull;
        if (livre == null) {
          throw FormatException(
            _anglaisBible ? 'Book not found.' : 'Livre introuvable.',
          );
        }
        final chapitre = await _bible.getChapitreBible(
          code: livre.code,
          chapitre: reference.chapitre,
          version: _versionBibleBase,
        );
        final fin = reference.versetFin ?? reference.verset;
        final versets =
            reference.verset == null
                ? chapitre.versets
                : chapitre.versets
                    .where(
                      (v) =>
                          v.numero >= reference.verset! &&
                          v.numero <= (fin ?? reference.verset!),
                    )
                    .toList();
        if (versets.isEmpty) {
          throw FormatException(
            _anglaisBible ? 'Verse not found.' : 'Verset introuvable.',
          );
        }
        final resultats = <BureauDiapo>[];
        for (final v in versets) {
          resultats.add(
            await _diapoVersetsVersions(
              livre: livre.code,
              chapitre: reference.chapitre,
              versets: [v.numero],
              textePrincipalRepli: v.texte,
            ),
          );
        }
        if (!mounted) return;
        setState(() {
          _resultats = resultats;
          _apercu = _resultats.first;
          _navigationVersets = true;
          _intervalleVersetsFerme =
              reference.verset != null && reference.versetFin != null;
          _livreActuelCode = livre.code;
          _livreActuelNom = livre.nomCourt;
          _chapitreActuel = reference.chapitre;
          _chargementBible = false;
        });
        if (_estProjection && _projectionActive) {
          _mettreDirect(_resultats.first);
        }
        return;
      }
      final trouves = await _bible.rechercherBible(
        saisie,
        version: _versionBibleBase,
      );
      final resultats = <BureauDiapo>[];
      for (final r in trouves.take(30)) {
        resultats.add(
          await _diapoVersetsVersions(
            livre: r.code,
            chapitre: r.chapitre,
            versets: [r.verset],
            textePrincipalRepli: r.texte,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _resultats = resultats;
        _intervalleVersetsFerme = false;
        if (_resultats.isNotEmpty) _apercu = _resultats.first;
        _message =
            _resultats.isEmpty
                ? (_anglaisBible ? 'No verse found.' : 'Aucun verset trouvé.')
                : '';
        _chargementBible = false;
      });
      if (_estProjection && _projectionActive && _resultats.isNotEmpty) {
        _mettreDirect(_resultats.first);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargementBible = false;
        _message =
            e is FormatException
                ? e.message
                : (_anglaisBible
                    ? 'Search unavailable.'
                    : 'Recherche impossible.');
      });
    }
  }

  /// Pause, logo e-System Church affiché, jamais noir vide.
  /// Le direct dessous est gardé, reprise exacte au retour.
  /// Noir seulement choix explicite régie.
  BureauDiapo get _diapoAffichee => _pause ? BureauDiapo.logo : _direct;

  BureauEtatSortie get _etatSortie => BureauEtatSortie(
    diapo: _diapoAffichee,
    reglages: _reglages,
    eglise: widget.eglise,
    finMinuteurEpochMs: _finMinuteurEpochMs,
    calques: _pause || _estProjection ? const [] : _calquesDirect,
    transition: _estProjection ? BureauTransitionMelangeur.couper : _transition,
    dureeFonduMs: (_dureeFondu * 1000).round(),
    sequence: _sequenceDirect,
  );

  void _envoyerFenetre() {
    _sortieLocale.value = _etatSortie;
    final programmeDirect = _fenetreProgrammeDirect;
    if (programmeDirect != null) {
      unawaited(programmeDirect.envoyer(_etatSortie));
    }
    final fenetre = _fenetre;
    if (fenetre == null) return;
    if (_envoiSortieEnCours) {
      _envoiSortieEnAttente = true;
      return;
    }
    _envoiSortieEnCours = true;
    unawaited(() async {
      try {
        await fenetre.envoyer(_etatSortie);
      } catch (_) {
      } finally {
        _envoiSortieEnCours = false;
        if (_envoiSortieEnAttente && mounted) {
          _envoiSortieEnAttente = false;
          _envoyerFenetre();
        }
      }
    }());
  }

  void _choisirContenu(BureauDiapo diapo, {int? index}) {
    setState(() => _apercu = diapo);
    if (_estProjection && _projectionActive) {
      _mettreDirect(diapo, index: index);
    }
  }

  void _mettreDirect(BureauDiapo diapo, {int? index}) {
    if (!_estProjection && _directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    _empilerHistorique();
    // Texte long paginé, aucun mot coupé sur la télévision.
    final pages = paginerDiapo(diapo);
    final pret =
        pages.first.type == BureauDiapoType.minuteur
            ? pages.first.demarrerMinuteur(widget.heureFixe ?? DateTime.now())
            : pages.first;
    setState(() {
      _pagesDirect = pages;
      _pageDirect = 0;
      _direct = pret;
      if (pret.type == BureauDiapoType.minuteur) {
        _finMinuteurEpochMs = pret.debutEpochMs + pret.dureeSecondes * 1000;
      }
      _apercu = pages.first;
      _calquesDirect = const [];
      _sequenceDirect++;
      _pause = false;
      if (index != null) {
        _indexDirect = index;
        _navigationVersets = false;
      } else if (diapo.type == BureauDiapoType.verset) {
        _navigationVersets = true;
      }
      _recents =
          [
            diapo,
            ..._recents.where(
              (d) => d.titre != diapo.titre || d.texte != diapo.texte,
            ),
          ].take(12).toList();
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
    _programmerDiaporama();
    _preparerSuivante();
  }

  /// Photo au direct, avance programme après durée choisie.
  void _programmerDiaporama() {
    _diaporama?.cancel();
    if (_direct.type != BureauDiapoType.photo ||
        _direct.dureeSecondes <= 0 ||
        _indexDirect >= _programme.length - 1) {
      return;
    }
    _diaporama = Timer(Duration(seconds: _direct.dureeSecondes), () {
      if (mounted && !_pause) _suivant(1);
    });
  }

  String _instantaneMelangeur() => jsonEncode({
    'apercu': _apercu.toJson(),
    'direct': _direct.toJson(),
    'calques_apercu': [for (final c in _calquesApercu) c.toJson()],
    'calques_direct': [for (final c in _calquesDirect) c.toJson()],
    'reglages': _reglages.toJson(),
    'scene': _sceneActuelle,
    'pause': _pause,
  });

  void _empilerHistorique() {
    _historiqueAnnuler.add(_instantaneMelangeur());
    if (_historiqueAnnuler.length > 40) _historiqueAnnuler.removeAt(0);
    _historiqueRetablir.clear();
  }

  void _restaurerMelangeur(String brut) {
    final json = jsonDecode(brut) as Map<String, dynamic>;
    List<BureauCalqueMelangeur> calques(String cle) => [
      for (final e in (json[cle] as List? ?? const []))
        BureauCalqueMelangeur.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
    setState(() {
      _apercu = BureauDiapo.fromJson(
        Map<String, dynamic>.from(json['apercu'] as Map),
      );
      _direct = BureauDiapo.fromJson(
        Map<String, dynamic>.from(json['direct'] as Map),
      );
      _calquesApercu = calques('calques_apercu');
      _calquesDirect = calques('calques_direct');
      _reglages = BureauReglagesProjection.fromJson(
        Map<String, dynamic>.from(json['reglages'] as Map),
      );
      _sceneActuelle = json['scene']?.toString() ?? '';
      _pause = json['pause'] == true;
      _calqueChoisi = _calquesApercu.lastOrNull?.id;
      _sequenceDirect++;
      _synchroniserTexteCalque();
      _synchroniserNomTemoignage();
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  void _annulerMelangeur() {
    if (_estProjection) return;
    if (_historiqueAnnuler.isEmpty) {
      setState(() => _message = 'Rien à annuler.');
      return;
    }
    if (_directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    _historiqueRetablir.add(_instantaneMelangeur());
    _restaurerMelangeur(_historiqueAnnuler.removeLast());
    setState(() => _message = 'Annulé.');
  }

  void _retablirMelangeur() {
    if (_estProjection) return;
    if (_historiqueRetablir.isEmpty) {
      setState(() => _message = 'Rien à rétablir.');
      return;
    }
    if (_directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    _historiqueAnnuler.add(_instantaneMelangeur());
    _restaurerMelangeur(_historiqueRetablir.removeLast());
    setState(() => _message = 'Rétabli.');
  }

  BureauCalqueMelangeur? get _calqueSelectionne =>
      _calquesApercu.where((c) => c.id == _calqueChoisi).firstOrNull;

  void _synchroniserTexteCalque() {
    final calque = _calqueSelectionne;
    _calqueTitre.text = calque?.diapo.titre ?? '';
    _calqueTexte.text = calque?.diapo.texte ?? '';
  }

  void _choisirCalque(String id) {
    setState(() {
      _calqueChoisi = id;
      _synchroniserTexteCalque();
    });
  }

  void _ajouterCalque(BureauDiapo diapo, {String nom = ''}) {
    if (_estProjection) {
      setState(() => _message = 'Calques réservés au mélangeur direct.');
      return;
    }
    _empilerHistorique();
    final decalage = (_calquesApercu.length % 5) * 0.025;
    final calque = BureauCalqueMelangeur(
      id: 'calque-${DateTime.now().microsecondsSinceEpoch}-${_compteurCalque++}',
      diapo: diapo,
      nom: nom,
      x: 0.08 + decalage,
      y: 0.08 + decalage,
      largeur: diapo.estMedia ? 0.72 : 0.84,
      hauteur: diapo.estMedia ? 0.72 : 0.84,
    );
    setState(() {
      _calquesApercu = [..._calquesApercu, calque];
      _calqueChoisi = calque.id;
      _ongletMelangeur = 1;
      _synchroniserTexteCalque();
      _message = 'Calque ajouté en aperçu.';
    });
    unawaited(_sauverCache());
  }

  void _majCalque(
    String id,
    BureauCalqueMelangeur Function(BureauCalqueMelangeur) maj, {
    bool historique = false,
  }) {
    final actuel = _calquesApercu.where((c) => c.id == id).firstOrNull;
    if (actuel == null || actuel.verrouille) return;
    if (historique) _empilerHistorique();
    setState(() {
      _calquesApercu = [
        for (final c in _calquesApercu) c.id == id ? maj(c) : c,
      ];
    });
    unawaited(_sauverCache());
  }

  Future<bool> _confirmerMelangeur(String titre, String texte) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(titre),
            content: Text(texte),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Retour'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirmer'),
              ),
            ],
          ),
    );
    return ok == true;
  }

  Future<void> _envoyerMelangeur() async {
    if (_estProjection) {
      _mettreDirect(_apercu);
      return;
    }
    if (_directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    if (_apercu.type == BureauDiapoType.noir &&
        !await _confirmerMelangeur(
          'Envoyer écran noir ?',
          'La télévision passera au noir.',
        )) {
      return;
    }
    _empilerHistorique();
    final pages = paginerDiapo(_apercu);
    final pret =
        pages.first.type == BureauDiapoType.minuteur
            ? pages.first.demarrerMinuteur(widget.heureFixe ?? DateTime.now())
            : pages.first;
    setState(() {
      _pagesDirect = pages;
      _pageDirect = 0;
      _direct = pret;
      if (pret.type == BureauDiapoType.minuteur) {
        _finMinuteurEpochMs = pret.debutEpochMs + pret.dureeSecondes * 1000;
      }
      _calquesDirect = _calquesApercu;
      _pause = false;
      _sequenceDirect++;
      _message = 'En direct.';
      _recents =
          [
            _apercu,
            ..._recents.where(
              (d) => d.titre != _apercu.titre || d.texte != _apercu.texte,
            ),
          ].take(12).toList();
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
    _programmerDiaporama();
  }

  Future<void> _echangerMelangeur() async {
    if (_estProjection) return;
    if (_directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    if (!await _confirmerMelangeur(
      'Échanger aperçu et programme ?',
      'Le direct changera immédiatement.',
    )) {
      return;
    }
    _empilerHistorique();
    setState(() {
      final diapo = _apercu;
      final calques = _calquesApercu;
      _apercu = _direct;
      _calquesApercu = _calquesDirect;
      _direct = diapo;
      _calquesDirect = calques;
      _pause = false;
      _sequenceDirect++;
      _calqueChoisi = _calquesApercu.lastOrNull?.id;
      _synchroniserTexteCalque();
      _message = 'Échange fait.';
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  void _chargerScene(String moment) {
    if (_estProjection) return;
    _empilerHistorique();
    final scene = _scenes[moment];
    setState(() {
      _sceneActuelle = moment;
      _groupeAnimation = _groupePourMoment(moment);
      if (scene == null) {
        _apercu = const BureauDiapo(
          type: BureauDiapoType.annonce,
          titre: '',
          texte: '',
        );
        _calquesApercu = const [];
        _reglages = _reglages.copie(moment: moment);
      } else {
        _apercu = scene.diapo;
        _calquesApercu = scene.calques;
        _reglages = scene.reglages.copie(moment: moment);
      }
      _calqueChoisi = _calquesApercu.lastOrNull?.id;
      _synchroniserTexteCalque();
      _synchroniserNomTemoignage();
      _message = 'Scène $moment en aperçu.';
    });
    unawaited(_sauverCache());
  }

  void _enregistrerScene() {
    if (_estProjection) return;
    final moment = _sceneActuelle.isEmpty ? _reglages.moment : _sceneActuelle;
    if (moment.isEmpty) {
      setState(() => _message = 'Choisis une scène.');
      return;
    }
    setState(() {
      _sceneActuelle = moment;
      _scenes = {
        ..._scenes,
        moment: BureauSceneMelangeur(
          moment: moment,
          diapo: _apercu,
          reglages: _reglages.copie(moment: moment),
          calques: _calquesApercu,
        ),
      };
      _message = 'Scène $moment enregistrée.';
    });
    unawaited(_sauverCache());
  }

  void _ajouterProgramme(BureauDiapo diapo) {
    setState(() => _programme = [..._programme, diapo]);
    unawaited(_sauverCache());
    _preparerSuivante();
  }

  void _suivant(int pas) {
    if (_pause) {
      setState(() => _message = 'Pause logo active. Reprendre pour avancer.');
      return;
    }
    if (!_estProjection && _directVerrouille) {
      setState(() => _message = 'Direct verrouillé.');
      return;
    }
    // Page suivante du texte long d'abord.
    if (_pagesDirect.length > 1) {
      final page = _pageDirect + pas;
      if (page >= 0 && page < _pagesDirect.length) {
        setState(() {
          _pageDirect = page;
          _direct = _pagesDirect[page];
          _apercu = _pagesDirect[page];
        });
        _envoyerFenetre();
        return;
      }
    }
    // Versets, flèches comme les logiciels de projection.
    if (_navigationVersets && _resultats.isNotEmpty) {
      final actuel = _resultats.indexWhere(
        (d) =>
            d.titre == _apercu.titre.split(' · ').first ||
            d.titre == _direct.titre.split(' · ').first,
      );
      if (actuel >= 0) {
        final cible = actuel + pas;
        if (cible >= 0 && cible < _resultats.length) {
          _mettreDirect(_resultats[cible]);
          return;
        }
        if (_intervalleVersetsFerme) {
          setState(
            () =>
                _message =
                    pas > 0
                        ? (_anglaisBible
                            ? 'End of selected range.'
                            : 'Fin de l’intervalle choisi.')
                        : (_anglaisBible
                            ? 'Start of selected range.'
                            : 'Début de l’intervalle choisi.'),
          );
          return;
        }
        unawaited(_chapitreSuivant(pas));
        return;
      }
    }
    if (_programme.isEmpty) return;
    final index = (_indexDirect + pas).clamp(0, _programme.length - 1);
    _mettreDirect(_programme[index], index: index);
  }

  /// Fin de chapitre, chapitre suivant ou précédent chargé.
  Future<void> _chapitreSuivant(int pas) async {
    final chapitre = _chapitreActuel + pas;
    if (chapitre < 1) return;
    try {
      final charge = await _bible.getChapitreBible(
        code: _livreActuelCode,
        chapitre: chapitre,
        version: _versionBibleBase,
      );
      if (!mounted || charge.versets.isEmpty) return;
      final resultats = <BureauDiapo>[];
      for (final v in charge.versets) {
        resultats.add(
          await _diapoVersetsVersions(
            livre: _livreActuelCode,
            chapitre: chapitre,
            versets: [v.numero],
            textePrincipalRepli: v.texte,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _chapitreActuel = chapitre;
        _intervalleVersetsFerme = false;
        _resultats = resultats;
      });
      _mettreDirect(pas > 0 ? _resultats.first : _resultats.last);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _anglaisBible ? 'End of book.' : 'Fin du livre.',
        );
      }
    }
  }

  Future<void> _ouvrirSortieAutomatique() async {
    if (_fenetre != null) {
      _envoyerFenetre();
      return;
    }
    await _ouvrirSortie(silencieux: true, directApercu: false);
    if (mounted && _fenetre == null && _essaisSortieAuto++ < 20) {
      _reessaiSortie?.cancel();
      _reessaiSortie = Timer(const Duration(seconds: 3), () {
        if (mounted) unawaited(_ouvrirSortieAutomatique());
      });
    }
  }

  Future<void> _ouvrirSortie({
    bool silencieux = false,
    bool directApercu = true,
  }) async {
    if (_ouvertureSortieEnCours) return;
    if (_fenetre != null) {
      _envoyerFenetre();
      return;
    }
    _ouvertureSortieEnCours = true;
    try {
      await _ouvrirSortieInterne(
        silencieux: silencieux,
        directApercu: directApercu,
      );
    } finally {
      _ouvertureSortieEnCours = false;
    }
  }

  Future<void> _ouvrirSortieInterne({
    bool silencieux = false,
    bool directApercu = true,
  }) async {
    await _chargerEcrans();
    if (!mounted) return;
    final secondaire = _ecrans.where((e) => !e.principal).firstOrNull;
    if (secondaire == null) {
      if (!silencieux) {
        setState(
          () =>
              _message =
                  'Un seul écran détecté. Branche la télévision, '
                  'puis Win + P, Étendre. Plein écran local possible.',
        );
      }
      return;
    }
    final ecran = _ecranChoisi?.principal == false ? _ecranChoisi! : secondaire;
    // Bouton manuel, aperçu en direct. Automatique, direct déjà posé,
    // aucun média en attente ne contourne validation régie.
    if (directApercu) _mettreDirect(_apercu);
    try {
      final fenetre = await ouvrirFenetreSortie(ecran, _etatSortie);
      if (!mounted) {
        await fenetre.fermer();
        return;
      }
      setState(() {
        _ecranChoisi = ecran;
        _fenetre = fenetre;
        // Aucune écriture technique bornes dpr à l'écran.
        // Détail gardé journal diagnostic exportable seulement.
        _message =
            fenetre.diagnostic.contains('non confirmé')
                ? 'Sortie télévision visible, plein écran à vérifier.'
                : 'Sortie télévision ouverte.';
      });
      _envoyerFenetre();
      // Renvoi régulier, état direct toujours synchronisé.
      _renvoiSortie?.cancel();
      _programmerDiaporama();
      _renvoiSortie = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _envoyerFenetre(),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Sortie double écran, logiciel natif seulement.',
        );
      }
    }
  }

  Future<void> _fermerSortie() async {
    _reessaiSortie?.cancel();
    _renvoiSortie?.cancel();
    _diaporama?.cancel();
    await _fenetre?.fermer();
    if (mounted) setState(() => _fenetre = null);
  }

  void _pleinEcranLocal() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (context) => _SortieLocale(
              etat: _sortieLocale,
              etatInitial: _etatSortie,
              suivant: () => _suivant(1),
              precedent: () => _suivant(-1),
              noir: () => _mettreDirect(BureauDiapo.noir),
            ),
      ),
    );
  }

  bool get _enSaisie {
    final contexte = FocusManager.instance.primaryFocus?.context;
    return contexte?.widget is EditableText;
  }

  /// Clavier global régie. Flèches, espace, Entrée marchent
  /// même après un clic bouton, focus jamais perdu.
  bool _clavierGlobal(KeyEvent evenement) {
    if (evenement is! KeyDownEvent && evenement is! KeyRepeatEvent) {
      return false;
    }
    if (!mounted || !widget.actif) return false;
    final touche = evenement.logicalKey;
    if (_enSaisie) {
      if (touche == LogicalKeyboardKey.escape) {
        _focus.requestFocus();
        return true;
      }
      return false;
    }
    if (touche == LogicalKeyboardKey.arrowRight ||
        touche == LogicalKeyboardKey.arrowDown ||
        touche == LogicalKeyboardKey.space ||
        touche == LogicalKeyboardKey.pageDown) {
      _suivant(1);
      return true;
    }
    if (touche == LogicalKeyboardKey.arrowLeft ||
        touche == LogicalKeyboardKey.arrowUp ||
        touche == LogicalKeyboardKey.pageUp) {
      _suivant(-1);
      return true;
    }
    if (evenement is! KeyDownEvent) return false;
    if (touche == LogicalKeyboardKey.escape ||
        touche == LogicalKeyboardKey.keyB) {
      _mettreDirect(BureauDiapo.noir);
      return true;
    }
    if (touche == LogicalKeyboardKey.keyP) {
      if (!_estProjection && _directVerrouille) {
        setState(() => _message = 'Direct verrouillé.');
        return true;
      }
      setState(() => _pause = !_pause);
      _envoyerFenetre();
      return true;
    }
    if (touche == LogicalKeyboardKey.keyL) {
      _mettreDirect(BureauDiapo.logo);
      return true;
    }
    if (touche == LogicalKeyboardKey.enter) {
      unawaited(_envoyerMelangeur());
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.light,
        colorScheme: Theme.of(context).colorScheme.copyWith(
          brightness: Brightness.light,
          surface: Colors.white,
          onSurface: BureauCouleurs.texte,
          primary: _palette.accent,
          primaryContainer: _palette.accentDoux,
          onPrimaryContainer: _palette.accent,
          secondary: _palette.accent,
          secondaryContainer: _palette.accentDoux,
          onSecondaryContainer: _palette.accent,
          tertiary: _palette.accentClair,
        ),
        focusColor: _palette.accentDoux,
        highlightColor: _palette.accentDoux,
        splashColor: _palette.accentDoux,
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: _palette.accent),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: _palette.accent),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (etats) =>
                etats.contains(WidgetState.selected)
                    ? _palette.accent
                    : BureauCouleurs.attenue,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (etats) =>
                etats.contains(WidgetState.selected)
                    ? _palette.accentDoux
                    : BureauCouleurs.bordure,
          ),
        ),
        inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: _palette.accent, width: 1.6),
          ),
          labelStyle: TextStyle(color: _palette.accent),
        ),
        chipTheme: Theme.of(context).chipTheme.copyWith(
          selectedColor: _palette.accentDoux,
          checkmarkColor: _palette.accent,
        ),
        sliderTheme: Theme.of(context).sliderTheme.copyWith(
          activeTrackColor: _palette.accent,
          thumbColor: _palette.accent,
          inactiveTrackColor: _palette.accentDoux,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _palette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _palette.accent,
            side: const BorderSide(color: BureauCouleurs.bordure),
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      child: MouseRegion(
        key: const ValueKey('regie-curseur-visible'),
        opaque: false,
        cursor: SystemMouseCursors.basic,
        child: Focus(
          focusNode: _focus,
          autofocus: widget.actif,
          child: LayoutBuilder(
            builder: (context, contraintes) {
              // 1280x720 dpr 1,5, logique environ 853x480.
              // Entête compacte, panneaux resserrés, rien coupé.
              final petit =
                  contraintes.maxWidth < 980 || contraintes.maxHeight < 560;
              final compact = contraintes.maxWidth < 1080;
              final petitV2 =
                  contraintes.maxWidth < 980 || contraintes.maxHeight < 760;
              final total = contraintes.maxWidth;
              final maxDroite = math.min(
                410.0,
                math.max(200.0, total - 220 - 320 - 20),
              );
              final droite = (_largeurDroite ??
                      (petit
                          ? 208.0
                          : (compact
                              ? 256.0
                              : (_estProjection ? 304.0 : 276.0))))
                  .clamp(200.0, maxDroite);
              final maxGauche = math.min(
                430.0,
                math.max(220.0, total - droite - 320 - 20),
              );
              final gauche = (_largeurGauche ??
                      (petit
                          ? 228.0
                          : (compact
                              ? 272.0
                              : (_estProjection ? 300.0 : 292.0))))
                  .clamp(220.0, maxGauche);
              final espace = Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_estProjection && _gaucheReplie)
                    _railReplie(
                      'Bibliothèque',
                      Icons.library_books_rounded,
                      const ValueKey('deplier-contenu'),
                      () => setState(() => _gaucheReplie = false),
                    )
                  else ...[
                    SizedBox(
                      width: gauche,
                      child:
                          _estProjection
                              ? _panneauContenuProjection(
                                petit: petitV2,
                                tresPetit: petit,
                              )
                              : _panneauMelangeur(),
                    ),
                    _separateur(
                      cle: const ValueKey('separateur-gauche'),
                      largeur: gauche,
                      minimum: 220,
                      maximum: maxGauche,
                      gauche: true,
                    ),
                  ],
                  Expanded(
                    child:
                        _estProjection
                            ? _centreProjectionV2()
                            : _panneauMoniteurs(),
                  ),
                  if (_estProjection && _droiteReplie) ...[
                    const SizedBox(width: 8),
                    _railReplie(
                      'Programme',
                      Icons.playlist_play_rounded,
                      const ValueKey('deplier-programme'),
                      () => setState(() => _droiteReplie = false),
                    ),
                  ] else ...[
                    _separateur(
                      cle: const ValueKey('separateur-droite'),
                      largeur: droite,
                      minimum: 200,
                      maximum: maxDroite,
                      gauche: false,
                    ),
                    SizedBox(
                      width: droite,
                      child:
                          _estProjection
                              ? _listeDiffusionV2(
                                petit: petitV2,
                                tresPetit: petit,
                              )
                              : _panneauDroiteDirect(),
                    ),
                  ],
                ],
              );
              if (!_estProjection) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _enteteModulaire(),
                    const SizedBox(height: 8),
                    Expanded(child: espace),
                  ],
                );
              }
              // Ancienne projection version 2, bleu blanc.
              // Contenus gauche, aperçu centre, liste droite,
              // vignettes bas, pied état. Aucun défilement principal.
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!petit) ...[
                    _enteteModulaire(),
                    const SizedBox(height: 8),
                  ],
                  _barreProjectionV2(petit: petitV2),
                  SizedBox(height: petit ? 4 : 8),
                  Expanded(child: espace),
                  SizedBox(height: petit ? 4 : 8),
                  _vignettesV2(petit: petitV2, tresPetit: petit),
                  if (!petitV2) _piedProjectionV2(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _panneau(String titre, Widget enfant, {Widget? action, Color? fond}) {
    return Material(
      color: fond ?? Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: BureauCouleurs.fondDoux,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Text(
                        titre,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: BureauCouleurs.texte,
                        ),
                      ),
                    ),
                  ),
                  if (action != null) action,
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(child: enfant),
        ],
      ),
    );
  }

  Widget _segment(String libelle, bool actif, VoidCallback onTap, {Key? cle}) {
    return Material(
      color: actif ? _palette.accentDoux : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(
          color: actif ? _palette.accent : BureauCouleurs.bordure,
        ),
      ),
      child: InkWell(
        key: cle,
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(
          height: 32,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                libelle,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: actif ? _palette.accent : BureauCouleurs.attenue,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _allerSource(int projection, int streaming) {
    setState(() {
      _gaucheReplie = false;
      if (_estProjection) {
        _onglet = projection;
      } else {
        _ongletMelangeur = 0;
        _onglet = streaming;
      }
    });
    unawaited(_sauverCache());
  }

  void _allerSon() {
    if (_estProjection) {
      _allerSource(2, 2);
      setState(() => _message = 'Son média, volume dans Médias.');
      return;
    }
    setState(() {
      _ongletDroiteDirect = 0;
      _message = 'Table de son à droite.';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_defilementDroiteDirect.hasClients) {
        _defilementDroiteDirect.animateTo(
          _defilementDroiteDirect.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _ouvrirCameras() async {
    await _sonderAppareilsDirect();
    if (!mounted) return;
    if (!_estProjection) {
      setState(() {
        _message =
            _appareilsDirect.cameras.isEmpty
                ? 'Caméras non détectées, emplacements 1 à 5 prêts.'
                : '${_appareilsDirect.cameras.length} caméra(s) détectée(s).';
      });
      return;
    }
    await showDialog<void>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Caméras'),
            content: Text(
              _appareilsDirect.cameras.isEmpty
                  ? 'Aucune caméra détectée.'
                  : _appareilsDirect.cameras.join('\n'),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogue),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  Future<void> _ouvrirEcrans() async {
    await _chargerEcrans();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Écrans'),
            content: SizedBox(
              width: 420,
              child:
                  _ecrans.isEmpty
                      ? const Text('Aucun écran détecté.')
                      : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final ecran in _ecrans)
                            ListTile(
                              leading: Icon(
                                ecran.principal
                                    ? Icons.monitor_rounded
                                    : Icons.tv_rounded,
                                color: _palette.accent,
                              ),
                              title: Text(ecran.libelle),
                              subtitle: Text(
                                ecran.principal ? 'Principal' : 'Sortie',
                              ),
                              trailing:
                                  _ecranChoisi == ecran
                                      ? Icon(
                                        Icons.check_circle_rounded,
                                        color: _palette.accent,
                                      )
                                      : null,
                              onTap: () {
                                setState(() {
                                  _ecranChoisi = ecran;
                                  _droiteReplie = false;
                                  _sortieOuverte = true;
                                  if (!_estProjection) {
                                    _sourceDirect = BureauSourceDirect.ecran;
                                    _ongletDroiteDirect = 0;
                                  }
                                  _message = 'Écran choisi, ${ecran.libelle}';
                                });
                                Navigator.pop(dialogue);
                              },
                            ),
                        ],
                      ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogue),
                child: const Text('Retour'),
              ),
            ],
          ),
    );
  }

  Widget _separateur({
    required Key cle,
    required double largeur,
    required double minimum,
    required double maximum,
    required bool gauche,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        key: cle,
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (detail) {
          final cible = (largeur +
                  (gauche ? detail.delta.dx : -detail.delta.dx))
              .clamp(minimum, maximum);
          setState(() {
            if (gauche) {
              _largeurGauche = cible;
            } else {
              _largeurDroite = cible;
            }
          });
        },
        onHorizontalDragEnd: (_) => unawaited(_sauverCache()),
        child: SizedBox(
          width: 10,
          child: Center(
            child: Container(
              width: 3,
              height: 54,
              decoration: BoxDecoration(
                color: _palette.accent.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _enteteModulaire() {
    void message(String texte) => setState(() => _message = texte);
    final actions = <(String, IconData, String, bool, VoidCallback)>[
      (
        'Télécharger Bible',
        Icons.download_rounded,
        'entete-telecharger-bible',
        _onglet == (_estProjection ? 5 : 3),
        () {
          _rechercheBibliotheque.text = 'Bible';
          _allerSource(5, 3);
        },
      ),
      (
        'Recueils',
        Icons.menu_book_rounded,
        'entete-recueils',
        _onglet == 1,
        () => _allerSource(1, 1),
      ),
      (
        'Médias',
        Icons.perm_media_rounded,
        'entete-medias',
        _onglet == 2,
        () => _allerSource(2, 2),
      ),
      ('Fonds', Icons.wallpaper_rounded, 'entete-fonds', false, _ouvrirFond),
      (
        'Bandeau',
        Icons.view_agenda_rounded,
        'entete-bandeau',
        _reglages.bandeauVisible,
        () {
          final actif = !_reglages.bandeauVisible;
          _majReglages(_reglages.copie(bandeauVisible: actif));
          message(actif ? 'Bandeau affiché.' : 'Bandeau masqué.');
        },
      ),
      (
        'Verset bas',
        Icons.subtitles_rounded,
        'entete-verset-bas',
        _reglages.versetBasVisible,
        () {
          final actif = !_reglages.versetBasVisible;
          _majReglages(_reglages.copie(versetBasVisible: actif));
          if (actif && _apercu.type != BureauDiapoType.verset) {
            _allerSource(0, 0);
          }
          message(actif ? 'Verset bas affiché.' : 'Verset bas masqué.');
        },
      ),
      (
        'Logo',
        Icons.church_rounded,
        'entete-logo',
        _apercu.type == BureauDiapoType.logo,
        () {
          if (_estProjection) {
            setState(() {
              _apercu = BureauDiapo.logo;
              _message = 'Logo en préparation.';
            });
          } else {
            final existant =
                _calquesApercu
                    .where((c) => c.diapo.type == BureauDiapoType.logo)
                    .firstOrNull;
            if (existant == null) {
              _ajouterCalque(BureauDiapo.logo, nom: 'Logo');
            } else {
              setState(() {
                _ongletMelangeur = 1;
                _calqueChoisi = existant.id;
                _message = 'Logo choisi en aperçu.';
              });
            }
          }
        },
      ),
      (
        'Annonce',
        Icons.campaign_rounded,
        'entete-annonce',
        _onglet == (_estProjection ? 3 : 4),
        () => _allerSource(3, 4),
      ),
      (
        'Caméras',
        Icons.videocam_rounded,
        'entete-cameras',
        _sourceDirect == BureauSourceDirect.camera,
        () => unawaited(_ouvrirCameras()),
      ),
      ('Son', Icons.volume_up_rounded, 'entete-son', false, _allerSon),
      (
        'Filtres',
        Icons.filter_alt_rounded,
        'entete-filtres',
        _reglages.filtreImage != 'aucun',
        () {
          final suivant = switch (_reglages.filtreImage) {
            'aucun' => 'clair',
            'clair' => 'contraste',
            _ => 'aucun',
          };
          _majReglages(_reglages.copie(filtreImage: suivant));
          message(
            suivant == 'aucun' ? 'Filtre retiré.' : 'Filtre $suivant appliqué.',
          );
        },
      ),
      (
        'Écrans',
        Icons.monitor_rounded,
        'entete-ecrans',
        _ecranChoisi != null,
        () => unawaited(_ouvrirEcrans()),
      ),
      (
        'Paramètres',
        Icons.tune_rounded,
        'entete-parametres',
        false,
        () {
          if (_estProjection) {
            _ouvrirFond();
          } else {
            setState(() => _ongletMelangeur = 2);
          }
        },
      ),
      (
        'Disposition',
        Icons.restart_alt_rounded,
        'entete-disposition',
        false,
        () {
          setState(() {
            _largeurGauche = null;
            _largeurDroite = null;
            _gaucheReplie = false;
            _droiteReplie = false;
            _ongletDroiteDirect = 0;
            _message = 'Disposition réinitialisée.';
          });
          unawaited(_sauverCache());
        },
      ),
    ];
    return Material(
      key: const ValueKey('entete-modulaire'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 44,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          child: Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                Builder(
                  builder: (context) {
                    final (libelle, icone, cle, actif, action) = actions[i];
                    const style = ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      minimumSize: WidgetStatePropertyAll(Size(0, 32)),
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 9),
                      ),
                      textStyle: WidgetStatePropertyAll(
                        TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                    return actif
                        ? FilledButton.icon(
                          key: ValueKey(cle),
                          style: style,
                          onPressed: action,
                          icon: Icon(icone, size: 16),
                          label: Text(libelle, maxLines: 1, softWrap: false),
                        )
                        : OutlinedButton.icon(
                          key: ValueKey(cle),
                          style: style,
                          onPressed: action,
                          icon: Icon(icone, size: 16),
                          label: Text(libelle, maxLines: 1, softWrap: false),
                        );
                  },
                ),
                if (i < actions.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _panneauSources({bool projection = false}) {
    const onglets = [
      'Bible',
      'Chants',
      'Médias',
      'Bibliothèque',
      'Annonces',
      'Récents',
    ];
    Widget rangee(int debut) => Row(
      children: [
        for (var i = debut; i < debut + 3; i++) ...[
          Expanded(
            child: _segment(onglets[i], _onglet == i, () {
              setState(() => _onglet = i);
            }),
          ),
          if (i < debut + 2) const SizedBox(width: 6),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Column(
            children: [
              rangee(0),
              const SizedBox(height: 6),
              rangee(3),
              if (!projection) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('ajouter-calque-apercu'),
                        onPressed: () => _ajouterCalque(_apercu),
                        icon: const Icon(Icons.layers_rounded, size: 17),
                        label: const Text('Ajouter calque'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      tooltip: 'Logo en calque',
                      onPressed:
                          () => _ajouterCalque(BureauDiapo.logo, nom: 'Logo'),
                      icon: const Icon(Icons.church_rounded, size: 18),
                    ),
                    IconButton.outlined(
                      tooltip: 'Noir en calque',
                      onPressed:
                          () => _ajouterCalque(BureauDiapo.noir, nom: 'Noir'),
                      icon: const Icon(Icons.tv_off_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: switch (_onglet) {
            0 => _sourceBible(),
            1 => _sourceChants(),
            2 => _sourceMedias(),
            3 => _sourceBibliotheque(),
            4 => _sourceAnnonces(),
            _ => _listeDiapos(_recents, vide: 'Aucun récent.'),
          },
        ),
      ],
    );
  }

  /// Projection, Bibliothèque tiroirs, un seul ouvert.
  /// Bible, Recueils, Médias, accès Annonces Temps Bibliothèque.
  Widget _panneauContenuProjection({
    bool petit = false,
    bool tresPetit = false,
  }) {
    final compteurs = <int>[
      _livres.isEmpty ? 2 + _versionsImportees.length : _livres.length,
      _chants.length,
      _medias.length,
      _programme.where((d) => d.type == BureauDiapoType.annonce).length,
      _groupesAnimation.values.fold(
        0,
        (total, moments) => total + moments.length,
      ),
      chercherBibliotheque('').length,
    ];
    Widget badge(int section, {bool compact = false}) => Container(
      key: ValueKey('badge-bibliotheque-$section'),
      constraints: BoxConstraints(minWidth: compact ? 19 : 24),
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6, vertical: 2),
      decoration: BoxDecoration(
        color: _palette.accentDoux,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        '${compteurs[section]}',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w800,
          color: _palette.accent,
        ),
      ),
    );
    Widget contenu(int section) => switch (section) {
      0 => _sourceBible(masquerRecherche: true),
      1 => _sourceChants(),
      2 => _sourceMedias(),
      3 => _sourceAnnonces(),
      4 => _sourceTemps(),
      _ => _sourceBibliotheque(masquerRecherche: true),
    };
    Widget tiroir(int section, String libelle, IconData icone) {
      final ouvert = _onglet == section;
      final colonne = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: ouvert ? _palette.accentDoux : Colors.white,
            child: InkWell(
              key: ValueKey('tiroir-bibliotheque-$section'),
              onTap: () {
                setState(() => _onglet = section);
                unawaited(_sauverCache());
              },
              child: SizedBox(
                height: tresPetit ? 27 : (petit ? 30 : 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Icon(icone, size: 18, color: _palette.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          libelle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      badge(section),
                      const SizedBox(width: 4),
                      Icon(
                        ouvert
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: _palette.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          if (ouvert) Expanded(child: contenu(section)),
        ],
      );
      return ouvert ? Expanded(child: colonne) : colonne;
    }

    void chercherCommune(String saisie) {
      final requete = saisie.trim();
      switch (_onglet) {
        case 0:
          _recherche.text = requete;
          unawaited(_chercher());
        case 3:
          _annonceTitre.text = requete;
          setState(() => _message = 'Annonce prête à compléter.');
        case 4:
          final cherche = requete.toLowerCase();
          for (final groupe in _groupesAnimation.entries) {
            final moment =
                groupe.value
                    .where((m) => m.toLowerCase().contains(cherche))
                    .firstOrNull;
            if (moment != null) {
              _groupeAnimation = groupe.key;
              _majAnimation(_reglages.copie(moment: moment));
              break;
            }
          }
        case 5:
          _rechercheBibliotheque.text = requete;
          setState(() {});
        default:
          setState(() {});
      }
    }

    return _panneau(
      'Contenus',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: BureauChampReferenceBible(
                    key: const ValueKey('recherche-commune-bibliotheque'),
                    controller: _rechercheCommune,
                    livres: _livres,
                    anglais: _anglaisBible,
                    hintText: 'Rechercher un chant, un verset...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    onChanged: (valeur) {
                      if (_onglet == 5) _rechercheBibliotheque.text = valeur;
                      if (_onglet == 0) return;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() {});
                      });
                    },
                    onSubmitted: chercherCommune,
                    onReferenceComplete: (valeur) {
                      if (_onglet == 0) chercherCommune(valeur);
                    },
                  ),
                ),
                if (_onglet == 0 && !tresPetit) ...[
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed:
                        _chargementBible
                            ? null
                            : () => chercherCommune(_rechercheCommune.text),
                    child: Text(
                      _anglaisBible ? 'Search' : 'Chercher',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ],
            ),
          ),
          tiroir(0, 'Bible', Icons.book_rounded),
          tiroir(1, 'Recueils', Icons.menu_book_rounded),
          tiroir(2, 'Médias', Icons.perm_media_rounded),
          Padding(
            padding: EdgeInsets.fromLTRB(
              8,
              tresPetit ? 3 : 7,
              8,
              tresPetit ? 3 : 7,
            ),
            child: Row(
              children: [
                for (final (section, libelle) in [
                  (3, 'Annonces'),
                  (4, 'Temps'),
                  (5, 'Bibliothèque'),
                ]) ...[
                  Expanded(
                    flex: section == 5 ? 4 : (section == 3 ? 3 : 2),
                    child: Material(
                      color:
                          _onglet == section
                              ? _palette.accentDoux
                              : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                        side: BorderSide(
                          color:
                              _onglet == section
                                  ? _palette.accent
                                  : BureauCouleurs.bordure,
                        ),
                      ),
                      child: InkWell(
                        key: ValueKey('acces-bibliotheque-$section'),
                        borderRadius: BorderRadius.circular(9),
                        onTap: () {
                          setState(() => _onglet = section);
                          unawaited(_sauverCache());
                        },
                        child: SizedBox(
                          height: tresPetit ? 28 : 34,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  libelle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              badge(section, compact: true),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (section < 5) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          if (_onglet >= 3) Expanded(child: contenu(_onglet)),
          if (!petit) const Divider(height: 1, color: BureauCouleurs.bordure),
          if (!petit)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('contenus-ajouter'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          _onglet = 1;
                          _message = 'Ajouter un chant, recueils ouverts.';
                        });
                        unawaited(_sauverCache());
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text(
                        'Ajouter',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('contenus-gerer'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: _ouvrirFond,
                      icon: const Icon(Icons.settings_rounded, size: 16),
                      label: const Text('Gérer', maxLines: 1, softWrap: false),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('contenus-importer'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          _onglet = 2;
                          _message = 'Importer image ou vidéo, médias ouverts.';
                        });
                        unawaited(_sauverCache());
                      },
                      icon: const Icon(Icons.upload_rounded, size: 16),
                      label: const Text(
                        'Importer',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _HorlogeRegie(heureFixe: widget.heureFixe),
          IconButton(
            key: const ValueKey('replier-contenu'),
            tooltip: 'Replier la bibliothèque',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _gaucheReplie = true),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 19,
              color: _palette.accent,
            ),
          ),
        ],
      ),
    );
  }

  /// Temps du culte, animations et nom seulement.
  Widget _sourceTemps() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      children: [
        _selecteurAnimations(),
        const SizedBox(height: 10),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: BureauRenduDiapo(
              diapo: BureauDiapo(
                type: BureauDiapoType.annonce,
                titre: _reglages.moment,
                texte:
                    _reglages.moment.isEmpty
                        ? 'Texte lisible sur le fond choisi.'
                        : '',
              ),
              reglages: _reglages.copie(horloge: false),
              eglise: widget.eglise,
              compact: true,
              heureFixe: widget.heureFixe,
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('projeter-temps'),
          onPressed: () {
            final d = BureauDiapo(
              type: BureauDiapoType.annonce,
              titre: _reglages.moment,
              texte: '',
            );
            setState(() => _apercu = d);
          },
          icon: const Icon(Icons.slideshow_rounded, size: 18),
          label: const Text('Préparer en aperçu'),
        ),
      ],
    );
  }

  Future<void> _sonderAppareilsDirect() async {
    final appareils = await _moteurDirect.appareils();
    if (!mounted) return;
    setState(() {
      _appareilsDirect = appareils;
      if (_cameraDirect.isEmpty && appareils.cameras.isNotEmpty) {
        _cameraDirect = appareils.cameras.first;
      }
      if (_microDirect.isEmpty && appareils.micros.isNotEmpty) {
        _microDirect = appareils.micros.first;
      }
      _statutDirect =
          appareils.cameras.isEmpty && appareils.micros.isEmpty
              ? 'Aucun appareil détecté. Moteur ou caméra à vérifier.'
              : '${appareils.cameras.length} caméra(s), '
                  '${appareils.micros.length} micro(s) détectés.';
    });
  }

  Future<void> _basculerDirectEnLigne() async {
    if (_moteurDirect.enCours) {
      await _moteurDirect.arreter();
      if (mounted) setState(() => _statutDirect = 'Direct arrêté.');
      return;
    }
    if (_demarrageDirect) return;
    await _sauverClesDirect();
    final destinations = <BureauDestinationDirect>[
      if (_diffuserYoutube)
        BureauDestinationDirect(
          plateforme: 'YouTube',
          serveur: _serveursDirect['YouTube'] ?? '',
          cle: _clesDirect['YouTube'] ?? '',
        ),
      if (_diffuserFacebook)
        BureauDestinationDirect(
          plateforme: 'Facebook',
          serveur: _serveursDirect['Facebook'] ?? '',
          cle: _clesDirect['Facebook'] ?? '',
        ),
    ];
    if (destinations.isEmpty || destinations.any((d) => !d.valide)) {
      setState(
        () => _statutDirect = 'Plateforme et clé RTMPS valide requises.',
      );
      return;
    }
    if (_microDirect.trim().isEmpty ||
        (_sourceDirect == BureauSourceDirect.camera &&
            _cameraDirect.trim().isEmpty)) {
      await _sonderAppareilsDirect();
      if (_sourceDirect == BureauSourceDirect.camera &&
          _cameraDirect.trim().isEmpty) {
        return;
      }
    }
    setState(() {
      _demarrageDirect = true;
      _statutDirect = 'Direct en démarrage…';
    });
    try {
      if (_sourceDirect == BureauSourceDirect.programme &&
          _fenetreProgrammeDirect == null) {
        _fenetreProgrammeDirect = await ouvrirFenetreProgrammeDirect(
          _etatSortie,
        );
      }
      await _moteurDirect.demarrer(
        BureauConfigDirect(
          source: _sourceDirect,
          qualite: _qualiteDirect,
          destinations: destinations,
          camera: _cameraDirect,
          micro: _microDirect,
          volumeMicro: _volumeMicro,
          volumeSortie: _volumeSortie,
        ),
        surStatut: (statut) {
          if (mounted) setState(() => _statutDirect = statut);
        },
      );
      final preuve = _moteurDirect.progression;
      if (mounted && preuve != null && preuve.preuveEnvoi) {
        setState(
          () =>
              _statutDirect =
                  'Direct en cours · '
                  '${destinations.map((d) => d.plateforme).join(' + ')} · '
                  '${preuve.debitKbps.round()} kbit/s · '
                  '${(preuve.octets / 1024).round()} Kio envoyés',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _statutDirect = e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _demarrageDirect = false);
    }
  }

  /// Direct en ligne, Facebook et YouTube.
  /// Clés coffre sécurisé, jamais clair journal.
  Widget _panneauDirectEnLigne({bool integre = false}) {
    Widget champ(
      TextEditingController controleur,
      String libelle, {
      bool secret = false,
      String? aide,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: BureauCouleurs.attenue,
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              key: ValueKey('direct-$libelle'),
              controller: controleur,
              obscureText: secret && !_cleDirectVisible,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: BureauCouleurs.fondDoux,
                hintText: aide,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                suffixIcon:
                    secret
                        ? IconButton(
                          tooltip: _cleDirectVisible ? 'Masquer' : 'Afficher',
                          onPressed:
                              () => setState(
                                () => _cleDirectVisible = !_cleDirectVisible,
                              ),
                          icon: Icon(
                            _cleDirectVisible
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 18,
                          ),
                        )
                        : null,
              ),
              onChanged: (_) {
                setState(() {});
                unawaited(_sauverClesDirect());
              },
            ),
          ],
        ),
      );
    }

    Widget choixSource(
      BureauSourceDirect source,
      String libelle,
      IconData icone,
    ) {
      return Expanded(
        child: _segment(
          libelle,
          _sourceDirect == source,
          () => setState(() => _sourceDirect = source),
        ),
      );
    }

    final enfants = <Widget>[
      Row(
        children: [
          for (final plateforme in ['YouTube', 'Facebook']) ...[
            Expanded(
              child: _segment(plateforme, _plateformeDirect == plateforme, () {
                unawaited(_sauverClesDirect());
                setState(() {
                  _plateformeDirect = plateforme;
                  _directServeur.text = _serveursDirect[plateforme] ?? '';
                  _directCle.text = _clesDirect[plateforme] ?? '';
                  _directCleApi.text = _clesApiDirect[plateforme] ?? '';
                });
              }),
            ),
            if (plateforme == 'YouTube') const SizedBox(width: 6),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('YouTube', style: TextStyle(fontSize: 12)),
              value: _diffuserYoutube,
              onChanged:
                  _moteurDirect.enCours
                      ? null
                      : (v) => setState(() => _diffuserYoutube = v == true),
            ),
          ),
          Expanded(
            child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Facebook', style: TextStyle(fontSize: 12)),
              value: _diffuserFacebook,
              onChanged:
                  _moteurDirect.enCours
                      ? null
                      : (v) => setState(() => _diffuserFacebook = v == true),
            ),
          ),
        ],
      ),
      champ(_directTitre, 'Titre du direct', aide: 'Culte du dimanche'),
      champ(_directServeur, 'Serveur RTMPS'),
      champ(
        _directCle,
        'Clé de diffusion',
        secret: true,
        aide: 'Clé plateforme',
      ),
      champ(_directCleApi, 'Clé API', secret: true, aide: 'Optionnelle'),
      const Text(
        'Source',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          choixSource(
            BureauSourceDirect.programme,
            'Programme',
            Icons.slideshow_rounded,
          ),
          const SizedBox(width: 6),
          choixSource(
            BureauSourceDirect.camera,
            'Caméra',
            Icons.videocam_rounded,
          ),
          const SizedBox(width: 6),
          choixSource(
            BureauSourceDirect.ecran,
            'Écran',
            Icons.screen_share_rounded,
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final qualite in BureauQualiteDirect.values) ...[
            Expanded(
              child: _segment(
                qualite.libelle,
                _qualiteDirect == qualite,
                () => setState(() => _qualiteDirect = qualite),
              ),
            ),
            if (qualite == BureauQualiteDirect.hd720) const SizedBox(width: 6),
          ],
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('detecter-appareils-direct'),
        onPressed: _sonderAppareilsDirect,
        icon: const Icon(Icons.videocam_rounded, size: 18),
        label: const Text('Détecter caméra et micro'),
      ),
      if (_appareilsDirect.cameras.isNotEmpty) ...[
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue:
              _appareilsDirect.cameras.contains(_cameraDirect)
                  ? _cameraDirect
                  : _appareilsDirect.cameras.first,
          isDense: true,
          decoration: const InputDecoration(
            labelText: 'Caméra',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final camera in _appareilsDirect.cameras)
              DropdownMenuItem(
                value: camera,
                child: Text(
                  camera,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => _cameraDirect = v ?? ''),
        ),
      ],
      if (_appareilsDirect.micros.isNotEmpty) ...[
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue:
              _appareilsDirect.micros.contains(_microDirect)
                  ? _microDirect
                  : _appareilsDirect.micros.first,
          isDense: true,
          decoration: const InputDecoration(
            labelText: 'Micro',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final micro in _appareilsDirect.micros)
              DropdownMenuItem(
                value: micro,
                child: Text(
                  micro,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => _microDirect = v ?? ''),
        ),
      ],
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () {
          _ajouterCalque(
            BureauDiapo(
              type: BureauDiapoType.annonce,
              titre: widget.eglise,
              texte: _reglages.moment,
            ),
            nom: 'Bandeau nom',
          );
          setState(() => _sourceDirect = BureauSourceDirect.programme);
        },
        icon: const Icon(Icons.badge_rounded, size: 18),
        label: const Text('Bandeau nom au programme'),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        key: const ValueKey('connecter-direct'),
        onPressed: _demarrageDirect ? null : _basculerDirectEnLigne,
        icon: Icon(
          _moteurDirect.enCours ? Icons.stop_rounded : Icons.live_tv_rounded,
          size: 18,
        ),
        label: Text(
          _moteurDirect.enCours ? 'Arrêter le direct' : 'Démarrer le direct',
        ),
      ),
      if (_statutDirect.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          _statutDirect,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _palette.accent,
          ),
        ),
      ],
    ];
    if (integre) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: enfants,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      children: enfants,
    );
  }

  Widget _tableSon() {
    Widget curseur(
      String libelle,
      String cle,
      double valeur,
      double maximum,
      ValueChanged<double> onChanged,
    ) {
      return Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              libelle,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child: Slider(
              key: ValueKey(cle),
              value: valeur.clamp(0, maximum),
              min: 0,
              max: maximum,
              divisions: 30,
              onChanged: onChanged,
              onChangeEnd: (_) => unawaited(_sauverCache()),
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              '${(valeur * 100).round()} %',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }

    return Column(
      key: const ValueKey('table-son'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.tune_rounded, size: 18),
            SizedBox(width: 7),
            Text(
              'Table de son',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 4),
        curseur('Micro', 'volume-micro', _volumeMicro, 1.5, (v) {
          setState(() {
            _volumeMicro = v;
            if (_moteurDirect.enCours) {
              _statutDirect = 'Volume micro appliqué au prochain démarrage.';
            }
          });
        }),
        curseur('Média', 'volume-media', _volumeMedia, 1, (v) {
          setState(() {
            _volumeMedia = v;
            if (_apercu.type == BureauDiapoType.video) {
              _apercu = _apercu.copieMedia(mediaVolume: v);
            }
            if (_direct.type == BureauDiapoType.video) {
              _direct = _direct.copieMedia(mediaVolume: v);
            }
            _programme = [
              for (final d in _programme)
                d.type == BureauDiapoType.video
                    ? d.copieMedia(mediaVolume: v)
                    : d,
            ];
          });
          _envoyerFenetre();
        }),
        curseur('Sortie', 'volume-sortie', _volumeSortie, 1.5, (v) {
          setState(() {
            _volumeSortie = v;
            if (_moteurDirect.enCours) {
              _statutDirect = 'Volume sortie appliqué au prochain démarrage.';
            }
          });
        }),
        Text(
          _microDirect.isEmpty
              ? 'Micro non détecté, réglage gardé pour le direct.'
              : 'Micro, $_microDirect',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: BureauCouleurs.attenue),
        ),
      ],
    );
  }

  Widget _panneauDroiteDirect() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _segment(
                'Réseaux et son',
                _ongletDroiteDirect == 0,
                () => setState(() => _ongletDroiteDirect = 0),
                cle: const ValueKey('droite-reseaux-son'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _segment(
                'Programme',
                _ongletDroiteDirect == 1,
                () => setState(() => _ongletDroiteDirect = 1),
                cle: const ValueKey('droite-programme'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child:
              _ongletDroiteDirect == 1
                  ? _panneauProgramme()
                  : _panneau(
                    'Réseaux sociaux',
                    ListView(
                      key: const ValueKey('defilement-droite-direct'),
                      controller: _defilementDroiteDirect,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      children: [
                        _panneauDirectEnLigne(integre: true),
                        const Divider(height: 24),
                        _tableSon(),
                        const SizedBox(height: 8),
                        _etatDirect(),
                      ],
                    ),
                  ),
        ),
      ],
    );
  }

  Widget _panneauMelangeur() {
    const onglets = ['Sources', 'Calques', 'Réglages', 'Scènes'];
    return _panneau(
      'Régie direct',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: Column(
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 2; i++) ...[
                      Expanded(
                        child: _segment(onglets[i], _ongletMelangeur == i, () {
                          setState(() => _ongletMelangeur = i);
                        }),
                      ),
                      if (i < 1) const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 2; i < onglets.length; i++) ...[
                      Expanded(
                        child: _segment(onglets[i], _ongletMelangeur == i, () {
                          setState(() => _ongletMelangeur = i);
                        }),
                      ),
                      if (i < onglets.length - 1) const SizedBox(width: 6),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_ongletMelangeur) {
              0 => _panneauSources(),
              1 => _panneauCalques(),
              2 => _panneauReglagesCalque(),
              _ => _panneauScenes(),
            },
          ),
        ],
      ),
      action: _HorlogeRegie(heureFixe: widget.heureFixe),
    );
  }

  Widget _panneauCalques() {
    if (_calquesApercu.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Aucun calque.',
              style: TextStyle(color: BureauCouleurs.attenue),
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              key: const ValueKey('ajouter-source-calques'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 34),
              ),
              onPressed: () => setState(() => _ongletMelangeur = 0),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Ajouter une source'),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      itemCount: _calquesApercu.length,
      itemBuilder: (context, i) {
        final index = _calquesApercu.length - 1 - i;
        final calque = _calquesApercu[index];
        final choisi = calque.id == _calqueChoisi;
        return Material(
          color: choisi ? _palette.accentDoux : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => _choisirCalque(calque.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 2, 7),
              child: Row(
                children: [
                  Icon(
                    calque.diapo.estMedia
                        ? Icons.perm_media_rounded
                        : Icons.text_fields_rounded,
                    size: 18,
                    color: _palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      calque.libelle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: calque.visible ? 'Masquer' : 'Afficher',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _empilerHistorique();
                      setState(() {
                        _calquesApercu = [
                          for (final c in _calquesApercu)
                            c.id == calque.id
                                ? c.copie(visible: !c.visible)
                                : c,
                        ];
                      });
                      unawaited(_sauverCache());
                    },
                    icon: Icon(
                      calque.visible
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: 17,
                    ),
                  ),
                  IconButton(
                    tooltip:
                        calque.verrouille ? 'Déverrouiller' : 'Verrouiller',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _empilerHistorique();
                      setState(() {
                        _calquesApercu = [
                          for (final c in _calquesApercu)
                            c.id == calque.id
                                ? c.copie(verrouille: !c.verrouille)
                                : c,
                        ];
                      });
                      unawaited(_sauverCache());
                    },
                    icon: Icon(
                      calque.verrouille
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      size: 17,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _curseurCalque(
    String libelle,
    double valeur,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    bool actif = true,
    String suffixe = '%',
  }) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(libelle, style: const TextStyle(fontSize: 12)),
        ),
        Expanded(
          child: Slider(
            value: valeur.clamp(min, max),
            min: min,
            max: max,
            onChangeStart: actif ? (_) => _empilerHistorique() : null,
            onChanged: actif ? onChanged : null,
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(
            '${(valeur * 100).round()}$suffixe',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _reglagesTransitionAudio() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Transition',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: const Text('Couper'),
                selected: _transition == BureauTransitionMelangeur.couper,
                onSelected: (_) {
                  setState(
                    () => _transition = BureauTransitionMelangeur.couper,
                  );
                  unawaited(_sauverCache());
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ChoiceChip(
                label: const Text('Fondu'),
                selected: _transition == BureauTransitionMelangeur.fondu,
                onSelected: (_) {
                  setState(() => _transition = BureauTransitionMelangeur.fondu);
                  unawaited(_sauverCache());
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Audio du direct',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        if (_appareilsDirect.micros.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue:
                _appareilsDirect.micros.contains(_microDirect)
                    ? _microDirect
                    : _appareilsDirect.micros.first,
            isDense: true,
            decoration: const InputDecoration(
              labelText: 'Micro',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final micro in _appareilsDirect.micros)
                DropdownMenuItem(
                  value: micro,
                  child: Text(
                    micro,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _microDirect = v ?? ''),
          )
        else
          OutlinedButton.icon(
            key: const ValueKey('detecter-micro-reglages'),
            onPressed: () {
              unawaited(_sonderAppareilsDirect());
              _allerSon();
            },
            icon: const Icon(Icons.mic_rounded, size: 18),
            label: const Text('Détecter le micro'),
          ),
      ],
    );
  }

  Widget _panneauReglagesCalque() {
    final calque = _calqueSelectionne;
    if (calque == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        children: [
          Icon(Icons.tune_rounded, size: 34, color: _palette.accent),
          const SizedBox(height: 8),
          const Text(
            'Aucun calque choisi.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Position, taille, opacité, recadrage, transition et audio '
            'apparaissent dès qu’un calque est choisi.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
          if (_calquesApercu.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Choisir un calque',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            for (final c in _calquesApercu)
              ListTile(
                dense: true,
                leading: Icon(
                  c.diapo.estMedia
                      ? Icons.perm_media_rounded
                      : Icons.text_fields_rounded,
                  size: 18,
                  color: _palette.accent,
                ),
                title: Text(
                  c.libelle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                onTap: () => _choisirCalque(c.id),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('ajouter-source-reglages'),
            onPressed: () => setState(() => _ongletMelangeur = 0),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Ajouter une source'),
          ),
          const SizedBox(height: 14),
          _reglagesTransitionAudio(),
        ],
      );
    }
    final actif = !calque.verrouille;
    void maj(BureauCalqueMelangeur Function(BureauCalqueMelangeur) f) =>
        _majCalque(calque.id, f);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      children: [
        Text(
          calque.libelle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _calqueTitre,
          enabled: actif,
          decoration: const InputDecoration(
            labelText: 'Titre affiché',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) {
            _empilerHistorique();
            maj((c) => c.copie(diapo: c.diapo.avecTexte(v, c.diapo.texte)));
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _calqueTexte,
          enabled: actif,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Texte du calque',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) {
            _empilerHistorique();
            maj((c) => c.copie(diapo: c.diapo.avecTexte(c.diapo.titre, v)));
          },
        ),
        const SizedBox(height: 8),
        _curseurCalque(
          'Position X',
          calque.x,
          -0.25,
          0.92,
          (v) => maj((c) => c.copie(x: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Position Y',
          calque.y,
          -0.25,
          0.92,
          (v) => maj((c) => c.copie(y: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Largeur',
          calque.largeur,
          0.08,
          1,
          (v) => maj((c) => c.copie(largeur: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Hauteur',
          calque.hauteur,
          0.08,
          1,
          (v) => maj((c) => c.copie(hauteur: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Opacité',
          calque.opacite,
          0.05,
          1,
          (v) => maj((c) => c.copie(opacite: v)),
          actif: actif,
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6, bottom: 2),
          child: Text(
            'Recadrage par côté',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
        _curseurCalque(
          'Gauche',
          calque.recadrageGauche,
          0,
          0.45,
          (v) => maj((c) => c.copie(recadrageGauche: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Droite',
          calque.recadrageDroite,
          0,
          0.45,
          (v) => maj((c) => c.copie(recadrageDroite: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Haut',
          calque.recadrageHaut,
          0,
          0.45,
          (v) => maj((c) => c.copie(recadrageHaut: v)),
          actif: actif,
        ),
        _curseurCalque(
          'Bas',
          calque.recadrageBas,
          0,
          0.45,
          (v) => maj((c) => c.copie(recadrageBas: v)),
          actif: actif,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            OutlinedButton(
              onPressed:
                  actif
                      ? () {
                        _empilerHistorique();
                        maj(
                          (c) => c.copie(
                            x: (1 - c.largeur) / 2,
                            y: (1 - c.hauteur) / 2,
                          ),
                        );
                      }
                      : null,
              child: const Text('Centrer'),
            ),
            OutlinedButton(
              onPressed:
                  actif
                      ? () {
                        _empilerHistorique();
                        maj((c) => c.copie(x: 0, y: 0, largeur: 1, hauteur: 1));
                      }
                      : null,
              child: const Text('Plein écran'),
            ),
            OutlinedButton(
              onPressed:
                  actif
                      ? () {
                        _empilerHistorique();
                        final index = _calquesApercu.indexWhere(
                          (c) => c.id == calque.id,
                        );
                        if (index < _calquesApercu.length - 1) {
                          setState(() {
                            final liste = [..._calquesApercu];
                            final item = liste.removeAt(index);
                            liste.insert(index + 1, item);
                            _calquesApercu = liste;
                          });
                          unawaited(_sauverCache());
                        }
                      }
                      : null,
              child: const Text('Avancer'),
            ),
            OutlinedButton(
              onPressed:
                  actif
                      ? () {
                        _empilerHistorique();
                        final index = _calquesApercu.indexWhere(
                          (c) => c.id == calque.id,
                        );
                        if (index > 0) {
                          setState(() {
                            final liste = [..._calquesApercu];
                            final item = liste.removeAt(index);
                            liste.insert(index - 1, item);
                            _calquesApercu = liste;
                          });
                          unawaited(_sauverCache());
                        }
                      }
                      : null,
              child: const Text('Reculer'),
            ),
            OutlinedButton(
              onPressed:
                  actif
                      ? () => _ajouterCalque(calque.diapo, nom: calque.nom)
                      : null,
              child: const Text('Dupliquer'),
            ),
            OutlinedButton(
              onPressed:
                  actif
                      ? () {
                        _empilerHistorique();
                        setState(() {
                          _calquesApercu =
                              _calquesApercu
                                  .where((c) => c.id != calque.id)
                                  .toList();
                          _calqueChoisi = _calquesApercu.lastOrNull?.id;
                          _synchroniserTexteCalque();
                        });
                        unawaited(_sauverCache());
                      }
                      : null,
              child: const Text('Supprimer'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _reglagesTransitionAudio(),
      ],
    );
  }

  Widget _panneauScenes() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      children: [
        const Text(
          'Une scène charge l’aperçu seulement.',
          style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
        ),
        const SizedBox(height: 8),
        for (final groupe in _groupesAnimation.entries) ...[
          Text(
            groupe.key,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: _palette.accent,
            ),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final moment in groupe.value)
                ChoiceChip(
                  label: Text(moment),
                  selected: _sceneActuelle == moment,
                  onSelected: (_) => _chargerScene(moment),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          key: const ValueKey('enregistrer-scene-melangeur'),
          onPressed: _enregistrerScene,
          icon: const Icon(Icons.save_rounded, size: 17),
          label: const Text('Enregistrer dans la scène'),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed:
              _sceneActuelle.isEmpty
                  ? null
                  : () {
                    _empilerHistorique();
                    setState(() {
                      _scenes = {..._scenes}..remove(_sceneActuelle);
                      _calquesApercu = const [];
                      _calqueChoisi = null;
                      _message = 'Scène réinitialisée.';
                    });
                    unawaited(_sauverCache());
                  },
          child: const Text('Réinitialiser la scène'),
        ),
        if (_scenes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Enregistrées, ${_scenes.keys.join(', ')}',
            style: const TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
        ],
      ],
    );
  }

  Future<BureauDiapo?> _convertirDiapoVersion(BureauDiapo diapo) async {
    if (diapo.type != BureauDiapoType.verset) return diapo;
    final titreSansPage = diapo.titre.split(' · ').first;
    final reference = analyserReference(titreSansPage);
    if (reference == null || reference.verset == null) return null;
    try {
      final livresFr = await _bible.getLivresBible();
      final livresEn = await _bible.getLivresBible(version: 'kjv');
      final references = [
        for (final l in [...livresFr, ...livresEn])
          BureauLivreReference(l.code, l.nomCourt, l.nom),
      ];
      final resolu = resoudreLivreReference(reference.livre, references);
      if (resolu == null) return null;
      final fin = reference.versetFin ?? reference.verset!;
      final convertie = await _diapoVersetsVersions(
        livre: resolu.code,
        chapitre: reference.chapitre,
        versets: [
          for (var verset = reference.verset!; verset <= fin; verset++) verset,
        ],
      );
      return convertie.texte.isEmpty ? null : convertie;
    } catch (_) {
      return null;
    }
  }

  Future<List<BureauDiapo>> _convertirDiaposVersion(
    List<BureauDiapo> diapos,
  ) async {
    final converties = <BureauDiapo>[];
    for (final diapo in diapos) {
      final convertie = await _convertirDiapoVersion(diapo);
      if (convertie != null) converties.add(convertie);
    }
    return converties;
  }

  Future<List<BureauCalqueMelangeur>> _convertirCalquesVersion(
    List<BureauCalqueMelangeur> calques,
  ) async {
    final convertis = <BureauCalqueMelangeur>[];
    for (final calque in calques) {
      final diapo = await _convertirDiapoVersion(calque.diapo);
      if (diapo != null) {
        convertis.add(
          calque.copie(
            diapo: diapo,
            nom:
                calque.diapo.type == BureauDiapoType.verset
                    ? diapo.titre
                    : calque.nom,
          ),
        );
      }
    }
    return convertis;
  }

  Future<void> _changerVersionBible(String version) async {
    setState(() {
      _versionChoisie = version;
      if (_codeEquivalent(_versionParallele) == _codeEquivalent(version)) {
        _versionParallele = '';
      }
      _resultats = const [];
      _recherche.clear();
      _message = '';
      _chargementBible = true;
    });
    await _chargerLivres();
    final programme = await _convertirDiaposVersion(_programme);
    final recents = await _convertirDiaposVersion(_recents);
    final apercu = await _convertirDiapoVersion(_apercu);
    final direct = await _convertirDiapoVersion(_direct);
    final calquesApercu = await _convertirCalquesVersion(_calquesApercu);
    final calquesDirect = await _convertirCalquesVersion(_calquesDirect);
    final scenes = <String, BureauSceneMelangeur>{};
    for (final entree in _scenes.entries) {
      final diapo = await _convertirDiapoVersion(entree.value.diapo);
      scenes[entree.key] = BureauSceneMelangeur(
        moment: entree.value.moment,
        diapo: diapo ?? BureauDiapo.logo,
        reglages: entree.value.reglages,
        calques: await _convertirCalquesVersion(entree.value.calques),
      );
    }
    if (!mounted) return;
    setState(() {
      _programme = programme.isEmpty ? [BureauDiapo.logo] : programme;
      _recents = recents;
      _apercu = apercu ?? BureauDiapo.logo;
      _direct = direct ?? BureauDiapo.logo;
      _calquesApercu = calquesApercu;
      _calquesDirect = calquesDirect;
      _scenes = scenes;
    });
    _envoyerFenetre();
    await _versetDemarrage();
    unawaited(_sauverCache());
  }

  Future<void> _rafraichirDeuxiemeVersion() async {
    final resultats = await _convertirDiaposVersion(_resultats);
    final programme = await _convertirDiaposVersion(_programme);
    final recents = await _convertirDiaposVersion(_recents);
    final apercu = await _convertirDiapoVersion(_apercu);
    final direct = await _convertirDiapoVersion(_direct);
    final calquesApercu = await _convertirCalquesVersion(_calquesApercu);
    final calquesDirect = await _convertirCalquesVersion(_calquesDirect);
    final scenes = <String, BureauSceneMelangeur>{};
    for (final entree in _scenes.entries) {
      final diapo = await _convertirDiapoVersion(entree.value.diapo);
      scenes[entree.key] = BureauSceneMelangeur(
        moment: entree.value.moment,
        diapo: diapo ?? entree.value.diapo,
        reglages: entree.value.reglages,
        calques: await _convertirCalquesVersion(entree.value.calques),
      );
    }
    if (!mounted) return;
    setState(() {
      if (resultats.isNotEmpty) _resultats = resultats;
      if (programme.isNotEmpty) _programme = programme;
      _recents = recents;
      if (apercu != null) _apercu = apercu;
      if (direct != null) {
        _direct = direct;
        _pagesDirect = paginerDiapo(direct);
        _pageDirect = 0;
        _sequenceDirect++;
      }
      _calquesApercu = calquesApercu;
      _calquesDirect = calquesDirect;
      _scenes = scenes;
      _message = '';
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  Future<void> _changerDeuxiemeVersion(String? code) async {
    final choix = code ?? '';
    if (choix == _versionParallele || _telechargementDeuxiemeVersion) return;
    if (choix.isNotEmpty &&
        !_versionsImportees.any((v) => v.code == choix) &&
        _codeEquivalent(choix) != 'lsg1910' &&
        _codeEquivalent(choix) != 'kjv') {
      final entree =
          catalogueBibliotheque
              .where(
                (e) => e.id == choix && e.type == BureauTypeBibliotheque.bible,
              )
              .firstOrNull;
      if (entree == null) return;
      setState(() {
        _telechargementDeuxiemeVersion = true;
        _message =
            _anglaisBible
                ? 'Downloading ${entree.titre}…'
                : 'Téléchargement ${entree.titre}…';
      });
      final ok = await _telechargerBibliotheque(
        entree,
        choisirCommePrincipale: false,
      );
      if (!mounted) return;
      setState(() => _telechargementDeuxiemeVersion = false);
      if (!ok) return;
    }
    if (!mounted) return;
    setState(() => _versionParallele = choix);
    await _sauverCache();
    await _rafraichirDeuxiemeVersion();
  }

  Widget _boutonTelechargement(String libelle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: OutlinedButton.icon(
        onPressed: () {
          _rechercheBibliotheque.text = switch (libelle) {
            'Télécharger une Bible' => 'Bible',
            'Télécharger un recueil' => 'Open Hymnal',
            _ => '',
          };
          setState(() => _onglet = _estProjection ? 5 : 3);
          unawaited(_sauverCache());
        },
        icon: const Icon(Icons.download_rounded, size: 17),
        label: Text(libelle),
      ),
    );
  }

  Widget _sourceBible({bool masquerRecherche = false}) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final petit = contraintes.maxHeight < 380;
        final contenu = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _boutonTelechargement('Télécharger une Bible'),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: BureauCouleurs.texte,
                      ),
                      value: _versionChoisie,
                      items: [
                        const DropdownMenuItem(
                          value: 'lsg1910',
                          child: Text(
                            'Louis Segond 1910',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const DropdownMenuItem(
                          value: 'kjv',
                          child: Text(
                            'King James Version',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final v in _versionsImportees)
                          DropdownMenuItem(
                            value: v.code,
                            child: Text(v.nom, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null || v == _versionChoisie) return;
                        unawaited(_changerVersionBible(v));
                      },
                    ),
                  ),
                  IconButton(
                    tooltip:
                        _anglaisBible
                            ? 'Import a Bible version'
                            : 'Importer une version Bible',
                    onPressed: () => _importerFichier(true),
                    icon: const Icon(Icons.file_upload_rounded, size: 19),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: DropdownButton<String>(
                key: const ValueKey('deuxieme-version-bible'),
                isExpanded: true,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: BureauCouleurs.texte,
                ),
                value: _versionParallele,
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(
                      _anglaisBible ? 'No second version' : 'Aucune 2e version',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final option in _optionsDeuxiemeVersion)
                    DropdownMenuItem(
                      value: option.code,
                      child: Text(
                        '${_anglaisBible ? 'Second version' : 'Deuxième version'}, '
                        '${option.nom}'
                        '${option.aTelecharger ? (_anglaisBible ? ' · download' : ' · télécharger') : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged:
                    _telechargementDeuxiemeVersion
                        ? null
                        : (v) => unawaited(_changerDeuxiemeVersion(v)),
              ),
            ),
            if (!masquerRecherche)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: LayoutBuilder(
                  builder: (context, contraintes) {
                    // Panneau étroit, recherche pleine largeur non coupée,
                    // bouton dessous. Large, rangée habituelle gardée.
                    final champ = BureauChampReferenceBible(
                      controller: _recherche,
                      livres: _livres,
                      anglais: _anglaisBible,
                      hintText: _anglaisBible ? '1 John 1:9' : '1 Jean 1:9',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      onSubmitted: (_) => _chercher(),
                      onReferenceComplete: (_) => _chercher(),
                    );
                    final bouton = FilledButton(
                      onPressed: _chargementBible ? null : _chercher,
                      child: Text(
                        _anglaisBible ? 'Search' : 'Chercher',
                        softWrap: true,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    );
                    if (contraintes.maxWidth < 280) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [champ, const SizedBox(height: 8), bouton],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: champ),
                        const SizedBox(width: 8),
                        SizedBox(width: 96, child: bouton),
                      ],
                    );
                  },
                ),
              ),
            if (_message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Text(
                  _message,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.rouge,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (petit)
              SizedBox(
                height: 230,
                child:
                    _chargementBible
                        ? _chargementBibleCompact()
                        : _listeDiapos(_resultats, vide: 'Aucun verset.'),
              )
            else
              Expanded(
                child:
                    _chargementBible
                        ? _chargementBibleCompact()
                        : _listeDiapos(_resultats, vide: 'Aucun verset.'),
              ),
          ],
        );
        // Petit écran, versions recherche résultats défilent.
        return petit ? SingleChildScrollView(child: contenu) : contenu;
      },
    );
  }

  Widget _chargementBibleCompact() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      children: [
        Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: _palette.accent,
              ),
            ),
            const SizedBox(width: 9),
            const Text(
              'Bible hors ligne',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 7; i++) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: BureauCouleurs.fondDoux,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 92,
                    height: 10,
                    decoration: BoxDecoration(
                      color: BureauCouleurs.bordure,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    height: 8,
                    decoration: BoxDecoration(
                      color: BureauCouleurs.bordure.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 150,
                    height: 8,
                    decoration: BoxDecoration(
                      color: BureauCouleurs.bordure.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _listeDiapos(List<BureauDiapo> diapos, {required String vide}) {
    if (diapos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          vide,
          style: const TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      itemCount: diapos.length,
      itemBuilder: (context, i) {
        final d = diapos[i];
        final actif = d.titre == _apercu.titre && d.texte == _apercu.texte;
        return Material(
          color: actif ? _palette.accentDoux : Colors.transparent,
          child: InkWell(
            onTap: () => _choisirContenu(d),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.section.isEmpty
                              ? d.libelle
                              : '${d.libelle} · ${d.section}',
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: BureauCouleurs.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          d.texte,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: BureauCouleurs.attenue,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip:
                        _anglaisBible && d.type == BureauDiapoType.verset
                            ? 'Add to programme'
                            : 'Ajouter au programme',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _ajouterProgramme(d),
                    icon: const Icon(Icons.playlist_add_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip:
                        _anglaisBible && d.type == BureauDiapoType.verset
                            ? 'Send live'
                            : 'Envoyer en direct',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _mettreDirect(d),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      size: 19,
                      color: _palette.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sourceChants() {
    final requete =
        _estProjection ? _rechercheCommune.text.trim().toLowerCase() : '';
    final chants =
        requete.isEmpty
            ? _chants
            : _chants
                .where(
                  (c) =>
                      c.titre.toLowerCase().contains(requete) ||
                      c.paroles.toLowerCase().contains(requete) ||
                      c.recueil.toLowerCase().contains(requete),
                )
                .toList();
    return SingleChildScrollView(
      key: const ValueKey('source-recueils-defilement'),
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _boutonTelechargement('Télécharger un recueil'),
          FilledButton.icon(
            onPressed: () => _importerFichier(false),
            icon: const Icon(Icons.file_upload_rounded, size: 18),
            label: const Text('Importer des paroles'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _chantTitre,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Titre du chant',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _chantParoles,
            minLines: 5,
            maxLines: 7,
            decoration: const InputDecoration(
              labelText: 'Paroles, ligne vide entre sections',
              hintText: 'Couplet 1\n…\n\nRefrain\n…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _enregistrerChant,
                  child: const Text('Enregistrer'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    final diapos = sectionsChant(
                      _chantTitre.text.trim(),
                      _chantParoles.text,
                    );
                    if (diapos.isEmpty) {
                      setState(() => _message = 'Titre et paroles requis.');
                      return;
                    }
                    for (final d in diapos) {
                      _ajouterProgramme(d);
                    }
                    setState(() {
                      _apercu = diapos.first;
                      _message = '${diapos.length} section(s) au programme.';
                    });
                  },
                  child: const Text('Au programme'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final chant in chants) ...[
            Text(
              chant.titre,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            for (final d in chant.diapos)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(d.section, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    d.texte,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: IconButton(
                    tooltip: 'Ajouter au programme',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _ajouterProgramme(d),
                    icon: const Icon(Icons.playlist_add_rounded, size: 18),
                  ),
                  onTap: () => _choisirContenu(d),
                ),
              ),
            const Divider(height: 18),
          ],
          if (chants.isEmpty)
            Text(
              _chants.isEmpty
                  ? 'Aucun chant enregistré.'
                  : 'Aucun recueil trouvé.',
              style: const TextStyle(
                color: BureauCouleurs.attenue,
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }

  void _enregistrerChant() {
    final titre = _chantTitre.text.trim();
    final paroles = _chantParoles.text.trim();
    if (titre.isEmpty || paroles.isEmpty) {
      setState(() => _message = 'Titre et paroles requis.');
      return;
    }
    setState(() {
      _chants = [
        BureauChant(titre: titre, paroles: paroles),
        ..._chants.where((c) => c.titre != titre),
      ];
      _message = '';
    });
    unawaited(_sauverCache());
  }

  void _majAnimation(BureauReglagesProjection reglages) {
    setState(() => _reglages = reglages);
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  void _ajouterMedias(Iterable<String> chemins) {
    final nouveaux = <BureauMediaLocal>[];
    for (final chemin in chemins) {
      if (!estMediaAccepte(chemin)) continue;
      if (_medias.any((m) => m.chemin == chemin)) continue;
      if (nouveaux.any((m) => m.chemin == chemin)) continue;
      nouveaux.add(BureauMediaLocal(chemin: chemin));
    }
    if (nouveaux.isEmpty) {
      setState(
        () =>
            _message =
                'Formats acceptés, photo JPG PNG WebP GIF, vidéo MP4 MOV WebM MKV.',
      );
      return;
    }
    setState(() {
      _medias = [..._medias, ...nouveaux];
      _apercu = nouveaux.first.versDiapo();
      _message = '${nouveaux.length} média(s) local(aux) ajouté(s).';
    });
    unawaited(_sauverCache());
  }

  Future<void> _importerMedias() async {
    final resultat = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [...extensionsPhoto, ...extensionsVideo],
    );
    if (resultat == null) return;
    _ajouterMedias([
      for (final f in resultat.files)
        if (f.path != null) f.path!,
    ]);
  }

  void _majMediaDiapo(BureauDiapo diapo) {
    setState(() {
      _apercu = diapo;
      if (_direct.cheminMedia == diapo.cheminMedia &&
          _direct.type == diapo.type) {
        _direct = diapo;
      }
      _programme = [
        for (final d in _programme)
          if (d.cheminMedia == diapo.cheminMedia && d.type == diapo.type)
            diapo
          else
            d,
      ];
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
    _programmerDiaporama();
  }

  Widget _sourceMedias() {
    final selection = _apercu.estMedia ? _apercu : null;
    final requete =
        _estProjection ? _rechercheCommune.text.trim().toLowerCase() : '';
    final medias =
        requete.isEmpty
            ? _medias
            : _medias
                .where((m) => m.nom.toLowerCase().contains(requete))
                .toList();
    void deplacerMedia(BureauMediaLocal media, int pas) {
      final index = _medias.indexWhere((m) => m.chemin == media.chemin);
      final cible = index + pas;
      if (index < 0 || cible < 0 || cible >= _medias.length) return;
      setState(() {
        final liste = [..._medias];
        final item = liste.removeAt(index);
        liste.insert(cible, item);
        _medias = liste;
        _message = 'Ordre des médias mis à jour.';
      });
      unawaited(_sauverCache());
    }

    return DropTarget(
      onDragEntered: (_) => setState(() => _glisserMedia = true),
      onDragExited: (_) => setState(() => _glisserMedia = false),
      onDragDone: (detail) {
        setState(() => _glisserMedia = false);
        _ajouterMedias([for (final f in detail.files) f.path]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
        children: [
          _boutonTelechargement('Télécharger un parcours'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color:
                  _glisserMedia ? _palette.accentDoux : BureauCouleurs.fondDoux,
              border: Border.all(
                color: _glisserMedia ? _palette.accent : BureauCouleurs.bordure,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.perm_media_rounded,
                  color: _palette.accent,
                  size: 30,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Glisser photos et vidéos ici',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Local hors ligne, aucun envoi serveur.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _importerMedias,
                  icon: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('Importer'),
                ),
              ],
            ),
          ),
          if (_message.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _message,
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.attenue,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_medias.isNotEmpty) ...[
            OutlinedButton.icon(
              key: const ValueKey('medias-ordre-programme'),
              onPressed: () {
                for (final media in medias) {
                  _ajouterProgramme(media.versDiapo());
                }
                setState(
                  () =>
                      _message =
                          '${medias.length} média(s) au programme, ordre gardé.',
                );
              },
              icon: const Icon(Icons.playlist_add_rounded, size: 17),
              label: const Text('+ Ordre'),
            ),
            const SizedBox(height: 8),
          ],
          if (medias.isEmpty)
            Text(
              _medias.isEmpty ? 'Aucun média importé.' : 'Aucun média trouvé.',
              style: const TextStyle(
                color: BureauCouleurs.attenue,
                fontSize: 13,
              ),
            ),
          for (final media in medias)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                media.video ? Icons.movie_rounded : Icons.image_rounded,
                color: _palette.accent,
              ),
              title: Text(
                media.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(media.video ? 'Vidéo' : 'Photo'),
              selected: selection?.cheminMedia == media.chemin,
              onTap: () => _choisirContenu(media.versDiapo()),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey('ordre-media-monter-${media.chemin}'),
                    tooltip: 'Ordre, monter',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        _medias.first.chemin == media.chemin
                            ? null
                            : () => deplacerMedia(media, -1),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                  ),
                  IconButton(
                    key: ValueKey('ordre-media-descendre-${media.chemin}'),
                    tooltip: 'Ordre, descendre',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        _medias.last.chemin == media.chemin
                            ? null
                            : () => deplacerMedia(media, 1),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                  ),
                  IconButton(
                    tooltip: 'Ajouter au programme',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _ajouterProgramme(media.versDiapo()),
                    icon: const Icon(Icons.playlist_add_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Projeter',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _mettreDirect(media.versDiapo()),
                    icon: const Icon(Icons.cast_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Retirer de la bibliothèque',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(
                        () =>
                            _medias =
                                _medias
                                    .where((m) => m.chemin != media.chemin)
                                    .toList(),
                      );
                      unawaited(_sauverCache());
                    },
                    icon: const Icon(Icons.close_rounded, size: 16),
                  ),
                ],
              ),
            ),
          if (selection != null) ...[
            const Divider(height: 24),
            Text(
              selection.titre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: BureauRenduDiapo(
                  diapo: selection,
                  reglages: _reglages,
                  eglise: widget.eglise,
                  compact: true,
                  heureFixe: widget.heureFixe,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (selection.type == BureauDiapoType.video) ...[
              Row(
                children: [
                  Expanded(
                    child: _segment(
                      'Lecture',
                      selection.mediaLecture,
                      () => _majMediaDiapo(
                        selection.copieMedia(mediaLecture: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _segment(
                      'Pause',
                      !selection.mediaLecture,
                      () => _majMediaDiapo(
                        selection.copieMedia(mediaLecture: false),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _segment(
                      'Boucle',
                      selection.mediaBoucle,
                      () => _majMediaDiapo(
                        selection.copieMedia(
                          mediaBoucle: !selection.mediaBoucle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.volume_up_rounded, size: 18),
                  Expanded(
                    child: Slider(
                      value: selection.mediaVolume,
                      onChanged:
                          (v) => _majMediaDiapo(
                            selection.copieMedia(mediaVolume: v),
                          ),
                    ),
                  ),
                  Text('${(selection.mediaVolume * 100).round()} %'),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  const Text(
                    'Durée diaporama',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  Expanded(
                    child: Slider(
                      value: selection.dureeSecondes.clamp(3, 30).toDouble(),
                      min: 3,
                      max: 30,
                      divisions: 27,
                      onChanged:
                          (v) => _majMediaDiapo(
                            selection.copieMedia(dureeSecondes: v.round()),
                          ),
                    ),
                  ),
                  Text('${selection.dureeSecondes} s'),
                ],
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _ajouterProgramme(selection),
                    icon: const Icon(Icons.playlist_add_rounded, size: 17),
                    label: const Text('Programme'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _mettreDirect(selection),
                    icon: const Icon(Icons.cast_rounded, size: 17),
                    label: const Text('Projeter'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static const _groupesAnimation = <String, List<String>>{
    'Début': ['Bienvenue', 'Louange', 'Adoration'],
    'Parole': ['Lecture', 'Prédication', 'Témoignage'],
    'Réponse': ['Prière', 'Offrande', 'Sainte Cène', 'Baptême'],
    'Clôture': ['Annonces', 'Bénédiction', 'Au revoir'],
  };

  String _groupePourMoment(String moment) {
    for (final groupe in _groupesAnimation.entries) {
      if (groupe.value.contains(moment)) return groupe.key;
    }
    return 'Début';
  }

  void _majNomTemoignage({String? nom, bool? afficher}) {
    setState(
      () =>
          _reglages = _reglages.copie(
            nomTemoignage: nom,
            afficherNomTemoignage: afficher,
          ),
    );
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  Widget _champNomTemoignage() {
    final requete = _nomTemoignage.text.trim().toLowerCase();
    final suggestions =
        requete.length < 2
            ? const <String>[]
            : widget.nomsMembres
                .where(
                  (nom) =>
                      nom.trim().toLowerCase().contains(requete) &&
                      nom.trim().toLowerCase() != requete,
                )
                .take(5)
                .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('nom-temoignage'),
          controller: _nomTemoignage,
          maxLength: 80,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            isDense: true,
            labelText: 'Nom de la personne, optionnel',
            hintText: 'Rechercher membre ou écrire',
            prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
            suffixIcon:
                _nomTemoignage.text.isEmpty
                    ? null
                    : IconButton(
                      key: const ValueKey('effacer-nom-temoignage'),
                      tooltip: 'Effacer le nom',
                      onPressed: () {
                        _nomTemoignage.clear();
                        _majNomTemoignage(nom: '', afficher: false);
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            counterText: '',
            border: const OutlineInputBorder(),
          ),
          onChanged:
              (valeur) => _majNomTemoignage(nom: valeur, afficher: false),
        ),
        for (final nom in suggestions)
          ListTile(
            key: ValueKey('membre-temoignage-$nom'),
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Icon(Icons.person_rounded, size: 17),
            title: Text(
              nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            onTap: () {
              _nomTemoignage.text = nom;
              _majNomTemoignage(nom: nom, afficher: false);
            },
          ),
        SwitchListTile(
          key: const ValueKey('afficher-nom-temoignage'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
          title: const Text(
            'Afficher le nom, avec consentement',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          activeThumbColor: _palette.accent,
          activeTrackColor: _palette.accentDoux,
          value: _reglages.afficherNomTemoignage,
          onChanged:
              _reglages.nomTemoignage.trim().isEmpty
                  ? null
                  : (valeur) => _majNomTemoignage(afficher: valeur),
        ),
      ],
    );
  }

  Widget _selecteurAnimations() {
    final moments = _groupesAnimation[_groupeAnimation]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Animations',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _palette.accentDoux,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                _reglages.moment.isEmpty ? 'Aucune' : _reglages.moment,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _palette.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final groupe in _groupesAnimation.keys) ...[
              Expanded(
                child: _segment(
                  groupe,
                  _groupeAnimation == groupe,
                  () => setState(() => _groupeAnimation = groupe),
                ),
              ),
              if (groupe != _groupesAnimation.keys.last)
                const SizedBox(width: 5),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: BureauCouleurs.bordure),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              for (var i = 0; i < moments.length; i++) ...[
                Material(
                  color:
                      _reglages.moment == moments[i]
                          ? _palette.accentDoux
                          : Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: i == 0 ? const Radius.circular(9) : Radius.zero,
                    bottom:
                        i == moments.length - 1
                            ? const Radius.circular(9)
                            : Radius.zero,
                  ),
                  child: InkWell(
                    onTap: () {
                      final moment = moments[i];
                      setState(
                        () =>
                            _reglages = _reglages.copie(
                              moment: _reglages.moment == moment ? '' : moment,
                            ),
                      );
                      _envoyerFenetre();
                      unawaited(_sauverCache());
                    },
                    child: SizedBox(
                      height: 34,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Icon(
                              _reglages.moment == moments[i]
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              size: 17,
                              color:
                                  _reglages.moment == moments[i]
                                      ? _palette.accent
                                      : BureauCouleurs.bordure,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                moments[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      _reglages.moment == moments[i]
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                  color: BureauCouleurs.texte,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (i < moments.length - 1)
                  const Divider(height: 1, color: BureauCouleurs.bordure),
              ],
            ],
          ),
        ),
        if ((_reglages.moment == 'Témoignage' ||
            _reglages.moment == 'Bienvenue')) ...[
          const SizedBox(height: 8),
          _champNomTemoignage(),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _segment(
                'Lecture',
                _reglages.animationLecture && _reglages.fondAnime,
                () => _majAnimation(
                  _reglages.copie(animationLecture: true, fondAnime: true),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _segment(
                'Pause',
                !_reglages.animationLecture && _reglages.fondAnime,
                () => _majAnimation(_reglages.copie(animationLecture: false)),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _segment(
                'Rejouer',
                false,
                () => _majAnimation(
                  _reglages.copie(
                    animationLecture: true,
                    fondAnime: true,
                    animationRejouer: _reglages.animationRejouer + 1,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              child: _segment(
                'Douce',
                _reglages.animationDouce,
                () => _majAnimation(_reglages.copie(animationDouce: true)),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _segment(
                'Normale',
                !_reglages.animationDouce,
                () => _majAnimation(_reglages.copie(animationDouce: false)),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _segment(
                'Animé',
                _reglages.fondAnime,
                () => _majAnimation(_reglages.copie(fondAnime: true)),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _segment(
                'Fixe',
                !_reglages.fondAnime,
                () => _majAnimation(_reglages.copie(fondAnime: false)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _majPalette(BureauReglagesProjection reglages) {
    setState(() => _reglages = reglages);
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  Widget _selecteurCouleursEglise() {
    final palette = _palette;
    final personnalisee = Color(_reglages.couleurPersonnalisee);
    final hsv = HSVColor.fromColor(personnalisee);
    if (_couleurHex.text.isEmpty) {
      _couleurHex.text = hexCouleur(personnalisee);
    }
    void majHsv(HSVColor valeur) {
      final couleur = valeur.toColor();
      _couleurHex.text = hexCouleur(couleur);
      _majPalette(
        _reglages.copie(
          palette: BureauPaletteEglise.personnalisee,
          couleurPersonnalisee: couleur.toARGB32(),
        ),
      );
    }

    return Column(
      key: const ValueKey('couleurs-eglise'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Couleurs église',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Régie, scènes et animations. Logo intact.',
          style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final choix in BureauPaletteEglise.values)
              ChoiceChip(
                key: ValueKey('palette-${choix.name}'),
                avatar: CircleAvatar(
                  radius: 7,
                  backgroundColor:
                      paletteEglise(_reglages.copie(palette: choix)).accent,
                ),
                label: Text(choix.libelle),
                selected: _reglages.palette == choix,
                onSelected: (_) => _majPalette(_reglages.copie(palette: choix)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: personnalisee,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: BureauCouleurs.bordure),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _couleurHex,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Couleur libre, hexadécimal',
                  hintText: '#1463D8',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (v) {
                  final couleur = analyserHexCouleur(v);
                  if (couleur == null) {
                    setState(() => _message = 'Couleur hexadécimale invalide.');
                    return;
                  }
                  _majPalette(
                    _reglages.copie(
                      palette: BureauPaletteEglise.personnalisee,
                      couleurPersonnalisee: couleur,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        Row(
          children: [
            const SizedBox(width: 58, child: Text('Teinte')),
            Expanded(
              child: Slider(
                value: hsv.hue,
                min: 0,
                max: 360,
                onChanged: (v) => majHsv(hsv.withHue(v)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            const SizedBox(
              width: 66,
              child: Text('Intensité', maxLines: 1, softWrap: false),
            ),
            Expanded(
              child: Slider(
                value: hsv.saturation,
                onChanged: (v) => majHsv(hsv.withSaturation(v)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            const SizedBox(width: 58, child: Text('Clarté')),
            Expanded(
              child: Slider(
                value: hsv.value,
                onChanged: (v) => majHsv(hsv.withValue(v)),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: palette.fondProfond,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                palette.lisible
                    ? Icons.check_circle_rounded
                    : Icons.warning_rounded,
                color: palette.accentClair,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Contraste texte ${palette.contrasteTexte.toStringAsFixed(1)}:1 · '
                  'bouton ${palette.contrasteBouton.toStringAsFixed(1)}:1 · '
                  '${palette.lisible ? 'Lisible' : 'Corrigé automatiquement'}',
                  style: TextStyle(
                    color: palette.texte,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sourceBibliotheque({bool masquerRecherche = false}) {
    final entrees = chercherBibliotheque(_rechercheBibliotheque.text);
    return Scrollbar(
      key: const ValueKey('sources-bibliotheque-defilement'),
      controller: _defilementBibliotheque,
      thumbVisibility: true,
      trackVisibility: true,
      child: ListView(
        controller: _defilementBibliotheque,
        padding: const EdgeInsets.fromLTRB(12, 10, 18, 12),
        children: [
          if (_lotsEnAttente.isNotEmpty)
            Text(
              '${_lotsEnAttente.length} lot(s) en attente de synchro.',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          const Text(
            'Bibliothèque téléchargeable',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (!masquerRecherche)
            TextField(
              controller: _rechercheBibliotheque,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Rechercher version, recueil',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                border: OutlineInputBorder(),
              ),
            ),
          const SizedBox(height: 10),
          for (final e in entrees) ...[
            Text(
              e.titre,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            Text(
              '${e.langue} · ${e.licence} · ${e.taille}',
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.attenue,
              ),
            ),
            Text(e.apercu, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            if (_progressions.containsKey(e.id))
              LinearProgressIndicator(value: _progressions[e.id])
            else
              FilledButton.icon(
                onPressed: () => _telechargerBibliotheque(e),
                icon: const Icon(Icons.download_rounded, size: 17),
                label: const Text('Télécharger'),
              ),
            const Divider(height: 20),
          ],
        ],
      ),
    );
  }

  Widget _sourceAnnonces() {
    return ListView(
      key: const ValueKey('source-annonces-defilement'),
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      children: [
        TextField(
          controller: _annonceTitre,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Titre annonce',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _annonceTexte,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Texte annonce',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () {
                  final d = BureauDiapo(
                    type: BureauDiapoType.annonce,
                    titre: _annonceTitre.text.trim(),
                    texte: _annonceTexte.text.trim(),
                  );
                  if (d.texte.isEmpty) {
                    setState(() => _message = 'Texte annonce requis.');
                    return;
                  }
                  _ajouterProgramme(d);
                  setState(() => _apercu = d);
                },
                child: const Text('Au programme'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  final d = BureauDiapo(
                    type: BureauDiapoType.annonce,
                    titre: _annonceTitre.text.trim(),
                    texte: _annonceTexte.text.trim(),
                  );
                  if (d.texte.isEmpty) {
                    setState(() => _message = 'Texte annonce requis.');
                  } else {
                    _mettreDirect(d);
                  }
                },
                child: const Text('Direct'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'Minuteur',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final minutes in [2, 5, 10, 15]) ...[
              Expanded(
                child: ChoiceChip(
                  label: Text('$minutes min'),
                  selected: _minutes == minutes,
                  selectedColor: _palette.accentDoux,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _minutes = minutes),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () {
            final d = BureauDiapo(
              type: BureauDiapoType.minuteur,
              titre:
                  _annonceTitre.text.trim().isEmpty
                      ? 'Le culte commence bientôt'
                      : _annonceTitre.text.trim(),
              dureeSecondes: _minutes * 60,
            );
            _ajouterProgramme(d);
            setState(() => _apercu = d);
          },
          icon: const Icon(Icons.timer_rounded, size: 18),
          label: const Text('Minuteur au programme'),
        ),
      ],
    );
  }

  Widget _moniteur(
    String libelle,
    BureauDiapo diapo,
    Color pastille, {
    List<BureauCalqueMelangeur> calques = const [],
    bool editable = false,
    bool programme = false,
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: pastille,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            if (!compact && (programme || libelle == 'Préparation')) ...[
              Chip(
                label: Text(programme ? 'EN DIRECT' : 'SUIVANT'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              flex: 2,
              child: Text(
                libelle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: BureauCouleurs.texte,
                  height: 1.15,
                ),
              ),
            ),
            if (!compact) const SizedBox(width: 6),
            if (!compact)
              Expanded(
                flex: 3,
                child: Text(
                  diapo.libelle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BureauCouleurs.attenue,
                    height: 1.15,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _palette.accent.withValues(alpha: 0.35)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F0D1B2E),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: BureauRenduComposition(
                  diapo: diapo,
                  calques: calques,
                  reglages: _reglages,
                  eglise: widget.eglise,
                  compact: true,
                  finMinuteurEpochMs: _finMinuteurEpochMs,
                  heureFixe: widget.heureFixe,
                  transition:
                      programme
                          ? _transition
                          : BureauTransitionMelangeur.couper,
                  dureeFonduMs: (_dureeFondu * 1000).round(),
                  sequence: programme ? _sequenceDirect : 0,
                  calqueChoisi: editable ? _calqueChoisi : null,
                  onChoisirCalque: editable ? _choisirCalque : null,
                  onDebutGeste: editable ? _empilerHistorique : null,
                  onDeplacerCalque:
                      editable
                          ? (id, dx, dy) => _majCalque(
                            id,
                            (c) => c.copie(x: c.x + dx, y: c.y + dy),
                          )
                          : null,
                  onRedimensionnerCalque:
                      editable
                          ? (id, dx, dy) => _majCalque(
                            id,
                            (c) => c.copie(
                              largeur: c.largeur + dx,
                              hauteur: c.hauteur + dy,
                            ),
                          )
                          : null,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _plusRegie() {
    return PopupMenuButton<String>(
      key: const ValueKey('plus-regie'),
      tooltip: 'Plus',
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (choix) {
        switch (choix) {
          case 'echanger':
            unawaited(_echangerMelangeur());
          case 'verrouiller':
            if (!_estProjection) {
              setState(() => _directVerrouille = !_directVerrouille);
              unawaited(_sauverCache());
            }
          case 'precedent':
            _suivant(-1);
          case 'suivant':
            _suivant(1);
          case 'pause':
            if (!_estProjection && _directVerrouille) {
              setState(() => _message = 'Direct verrouillé.');
              break;
            }
            _empilerHistorique();
            setState(() {
              _pause = !_pause;
              _sequenceDirect++;
            });
            _envoyerFenetre();
          case 'noir':
            _mettreDirect(BureauDiapo.noir);
          case 'logo':
            _mettreDirect(BureauDiapo.logo);
          case 'couper':
            if (!_estProjection) {
              setState(() => _transition = BureauTransitionMelangeur.couper);
              unawaited(_sauverCache());
            }
          case 'fondu':
            if (!_estProjection) {
              setState(() => _transition = BureauTransitionMelangeur.fondu);
              unawaited(_sauverCache());
            }
          case 'annuler':
            _annulerMelangeur();
          case 'retablir':
            _retablirMelangeur();
        }
      },
      itemBuilder:
          (context) => [
            const PopupMenuItem(
              value: 'suivant',
              child: Text('Suivant · espace'),
            ),
            const PopupMenuItem(value: 'precedent', child: Text('Précédent')),
            PopupMenuItem(
              value: 'pause',
              child: Text(_pause ? 'Reprendre' : 'Pause logo'),
            ),
            const PopupMenuItem(value: 'noir', child: Text('Écran noir')),
            const PopupMenuItem(value: 'logo', child: Text('Logo église')),
            if (!_estProjection) ...[
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'echanger',
                child: Text('Échanger aperçu et programme'),
              ),
              PopupMenuItem(
                value: 'verrouiller',
                child: Text(
                  _directVerrouille ? 'Déverrouiller' : 'Verrouiller',
                ),
              ),
              const PopupMenuItem(value: 'annuler', child: Text('Annuler')),
              const PopupMenuItem(value: 'retablir', child: Text('Rétablir')),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'couper',
                child: Text(
                  _transition == BureauTransitionMelangeur.couper
                      ? '✓ Couper'
                      : 'Couper',
                ),
              ),
              PopupMenuItem(
                value: 'fondu',
                child: Text(
                  _transition == BureauTransitionMelangeur.fondu
                      ? '✓ Fondu'
                      : 'Fondu',
                ),
              ),
            ],
          ],
    );
  }

  /// Bouton smart unique, action selon état réel.
  /// Secondaires repliés sous Plus, aucun doublon envoi.
  Widget _boutonSmart({bool compact = false}) {
    final (libelle, icone, action) = switch ((
      !_estProjection && _directVerrouille,
      _pause,
      _diapoAffichee.type,
    )) {
      (true, _, _) => (
        'Déverrouiller',
        Icons.lock_open_rounded,
        () {
          setState(() => _directVerrouille = false);
          unawaited(_sauverCache());
        },
      ),
      (_, true, _) => (
        'Reprendre',
        Icons.play_arrow_rounded,
        () {
          _empilerHistorique();
          setState(() {
            _pause = false;
            _sequenceDirect++;
          });
          _envoyerFenetre();
        },
      ),
      (_, _, BureauDiapoType.noir) => (
        'Revenir au logo',
        Icons.church_rounded,
        () => _mettreDirect(BureauDiapo.logo),
      ),
      _ => (
        _estProjection
            ? (_projectionActive ? 'Projection activée' : 'Activer projection')
            : 'Envoyer au programme',
        _projectionActive ? Icons.tv_rounded : Icons.play_arrow_rounded,
        () {
          if (!_estProjection) {
            unawaited(_envoyerMelangeur());
            return;
          }
          setState(() => _projectionActive = !_projectionActive);
          if (_projectionActive) _mettreDirect(_apercu);
        },
      ),
    };
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey('envoyer-melangeur'),
            style:
                compact
                    ? FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    )
                    : null,
            onPressed: action,
            icon: Icon(icone, size: 19),
            label: Text(libelle, maxLines: 1, softWrap: false),
          ),
        ),
        const SizedBox(width: 8),
        _plusRegie(),
      ],
    );
  }

  void _majReglages(BureauReglagesProjection reglages) {
    setState(() => _reglages = reglages);
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  Widget _panneauFond() {
    final fond = _fondSortie(_reglages);
    final texte = _texteSortie(_reglages);
    final ratio = contrasteCouleurs(texte, fond);
    final ok = _reglages.fondMediaChemin.isNotEmpty || ratio >= 3;
    return _panneau(
      'Fond et texte',
      SingleChildScrollView(
        key: const ValueKey('tiroir-plus-scroll'),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Fond couleur',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in BureauFondProjection.values)
                  ChoiceChip(
                    label: Text(switch (f) {
                      BureauFondProjection.nuit => 'Nuit',
                      BureauFondProjection.blanc => 'Blanc',
                      BureauFondProjection.bleu => 'Bleu',
                    }),
                    selected:
                        _reglages.fond == f &&
                        _reglages.fondMediaChemin.isEmpty,
                    onSelected:
                        (_) => _majReglages(
                          _reglages.copie(
                            fond: f,
                            fondMediaChemin: '',
                            contraste:
                                f == BureauFondProjection.blanc
                                    ? BureauContrasteProjection.nuitSurBlanc
                                    : BureauContrasteProjection.blancSurNuit,
                          ),
                        ),
                  ),
                ChoiceChip(
                  label: const Text('Bleu clair'),
                  selected:
                      _reglages.contraste ==
                      BureauContrasteProjection.bleuSurNuit,
                  onSelected:
                      (_) => _majReglages(
                        _reglages.copie(
                          fond: BureauFondProjection.nuit,
                          fondMediaChemin: '',
                          contraste: BureauContrasteProjection.bleuSurNuit,
                        ),
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Fond image ou vidéo locale',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            if (_medias.isEmpty)
              const Text(
                'Aucun média local. Ajouter depuis Bibliothèque, Médias.',
                style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final media in _medias.take(12))
                    ChoiceChip(
                      label: Text(media.nom),
                      selected: _reglages.fondMediaChemin == media.chemin,
                      onSelected:
                          (_) => _majReglages(
                            _reglages.copie(fondMediaChemin: media.chemin),
                          ),
                    ),
                ],
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Fond vidéo animé'),
              value: _reglages.fondAnime,
              onChanged: (v) => _majReglages(_reglages.copie(fondAnime: v)),
            ),
            _selecteurCouleursEglise(),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'Taille texte',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Expanded(
                  child: Slider(
                    value: _reglages.taille,
                    min: 0.7,
                    max: 1.6,
                    divisions: 18,
                    onChanged:
                        (v) => setState(
                          () => _reglages = _reglages.copie(taille: v),
                        ),
                    onChangeEnd: (_) => _majReglages(_reglages),
                  ),
                ),
                Text('${(_reglages.taille * 100).round()} %'),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Centré'),
                  selected: _reglages.centre,
                  onSelected:
                      (_) => _majReglages(_reglages.copie(centre: true)),
                ),
                ChoiceChip(
                  label: const Text('Gauche'),
                  selected: !_reglages.centre,
                  onSelected:
                      (_) => _majReglages(_reglages.copie(centre: false)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Qualité projection',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final q in BureauQualiteProjection.values)
                  ChoiceChip(
                    label: Text(q.libelle),
                    selected: _reglages.qualite == q,
                    onSelected:
                        (_) => _majReglages(_reglages.copie(qualite: q)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Source média gardée, aucun faux natif.',
              style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Horloge télévision'),
              value: _reglages.horloge,
              onChanged: (v) => _majReglages(_reglages.copie(horloge: v)),
            ),
            SwitchListTile(
              key: const ValueKey('reglage-bandeau'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Bandeau église'),
              value: _reglages.bandeauVisible,
              onChanged:
                  (v) => _majReglages(_reglages.copie(bandeauVisible: v)),
            ),
            SwitchListTile(
              key: const ValueKey('reglage-verset-bas'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Verset bas'),
              value: _reglages.versetBasVisible,
              onChanged:
                  (v) => _majReglages(_reglages.copie(versetBasVisible: v)),
            ),
            const Text(
              'Filtre image',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final filtre in ['aucun', 'clair', 'contraste'])
                  ChoiceChip(
                    key: ValueKey('reglage-filtre-$filtre'),
                    label: Text(
                      filtre == 'aucun'
                          ? 'Aucun'
                          : filtre == 'clair'
                          ? 'Clair'
                          : 'Contraste',
                    ),
                    selected: _reglages.filtreImage == filtre,
                    onSelected:
                        (_) =>
                            _majReglages(_reglages.copie(filtreImage: filtre)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                color: ok ? const Color(0xFFE7F7EE) : const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ok
                            ? 'Contraste vérifié ${ratio.toStringAsFixed(1)}:1'
                            : 'Contraste insuffisant ${ratio.toStringAsFixed(1)}:1, envoi déconseillé',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (!ok)
                      FilledButton(
                        onPressed:
                            () => _majReglages(
                              _reglages.copie(
                                contraste:
                                    _reglages.fond == BureauFondProjection.blanc
                                        ? BureauContrasteProjection.nuitSurBlanc
                                        : BureauContrasteProjection
                                            .blancSurNuit,
                              ),
                            ),
                        child: const Text('Corriger automatiquement'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      action: IconButton(
        tooltip: 'Fermer',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded, size: 18),
      ),
    );
  }

  BureauDiapo _diapoSas(MediaProjectionTablette media) => switch (media.type) {
    'video' => BureauDiapo(
      type: BureauDiapoType.video,
      titre: media.titre,
      cheminMedia: media.chemin,
    ),
    'presentation' => BureauDiapo(
      type: BureauDiapoType.annonce,
      titre: media.titre,
      texte: media.texte.isEmpty ? media.titre : media.texte,
    ),
    _ => BureauDiapo(
      type: BureauDiapoType.photo,
      titre: media.titre,
      cheminMedia: media.chemin,
      dureeSecondes: 0,
    ),
  };

  /// Rail panneau replié, déplier au toucher, centre élargi.
  Widget _railReplie(
    String libelle,
    IconData icone,
    Key cle,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      child: SizedBox(
        width: 44,
        child: Column(
          children: [
            IconButton(
              key: cle,
              tooltip: 'Déplier $libelle',
              onPressed: onTap,
              icon: Icon(icone, size: 19, color: _palette.accent),
            ),
            Expanded(
              child: RotatedBox(
                quarterTurns: 3,
                child: Center(
                  child: Text(
                    libelle,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _ouvrirFond() {
    showDialog<void>(
      context: context,
      builder:
          (dialogue) => Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
              child: StatefulBuilder(builder: (context, _) => _panneauFond()),
            ),
          ),
    );
  }

  /// Sas tablette compact droite, validation avant télévision.
  Widget _sasCompact() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sas tablette ${_sasTablette.length}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ChoiceChip(
                label: Text(_sasVerrouille ? 'LOCK ACTIF' : 'Verrouiller'),
                selected: _sasVerrouille,
                visualDensity: VisualDensity.compact,
                onSelected: (v) {
                  setState(() {
                    _sasVerrouille = v;
                    if (v) _sasTablette.clear();
                    _message =
                        v
                            ? 'Sas verrouillé, aucun envoi direct'
                            : 'Sas déverrouillé, validation gardée';
                  });
                  _envoyerFenetre();
                },
              ),
            ],
          ),
          if (_sasTablette.isEmpty && MediaQuery.sizeOf(context).height >= 560)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'File vide. Validation avant télévision.',
                style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 132),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final media in [..._sasTablette]) ...[
                    Text(
                      media.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              final diapo = _diapoSas(media);
                              setState(() {
                                _sasTablette.remove(media);
                                _programme = [..._programme, diapo];
                                _apercu = diapo;
                                _message = 'Sas validé, préparation télévision';
                              });
                              _envoyerFenetre();
                              unawaited(_sauverCache());
                            },
                            child: const Text('Préparation'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton(
                            onPressed:
                                () => setState(() {
                                  _sasTablette.remove(media);
                                  _message = 'Sas rejeté, jamais affiché';
                                }),
                            child: const Text('Rejeter'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _choisirCamera(int emplacement) async {
    setState(() {
      _cameraEmplacement = emplacement;
      _sourceDirect = BureauSourceDirect.camera;
      _ongletDroiteDirect = 0;
    });
    if (_appareilsDirect.cameras.length < emplacement) {
      await _sonderAppareilsDirect();
    }
    if (!mounted) return;
    setState(() {
      if (_appareilsDirect.cameras.length >= emplacement) {
        _cameraDirect = _appareilsDirect.cameras[emplacement - 1];
        _message = 'Caméra $emplacement en aperçu, $_cameraDirect';
      } else {
        _message = 'Caméra $emplacement non détectée.';
      }
    });
    unawaited(_sauverCache());
  }

  Widget _rangeeCameras() {
    return Row(
      key: const ValueKey('rangee-cameras'),
      children: [
        for (var i = 1; i <= 5; i++) ...[
          Expanded(
            child: Material(
              color:
                  _cameraEmplacement == i ? _palette.accentDoux : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color:
                      _cameraEmplacement == i
                          ? _palette.accent
                          : BureauCouleurs.bordure,
                  width: _cameraEmplacement == i ? 1.6 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('camera-emplacement-$i'),
                onTap: () => unawaited(_choisirCamera(i)),
                child: SizedBox(
                  height: 62,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 5,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _appareilsDirect.cameras.length >= i
                              ? Icons.videocam_rounded
                              : Icons.videocam_off_rounded,
                          size: 18,
                          color: _palette.accent,
                        ),
                        Text(
                          'Caméra $i',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          _appareilsDirect.cameras.length >= i
                              ? _appareilsDirect.cameras[i - 1]
                              : 'Non détectée',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: BureauCouleurs.attenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (i < 5) const SizedBox(width: 6),
        ],
      ],
    );
  }

  Widget _transitionDirect() {
    return Row(
      children: [
        Expanded(
          child: _segment(
            'CUT',
            _transition == BureauTransitionMelangeur.couper,
            () {
              setState(() => _transition = BureauTransitionMelangeur.couper);
              unawaited(_sauverCache());
            },
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _segment(
            'Fondu',
            _transition == BureauTransitionMelangeur.fondu,
            () {
              setState(() => _transition = BureauTransitionMelangeur.fondu);
              unawaited(_sauverCache());
            },
          ),
        ),
        if (_transition == BureauTransitionMelangeur.fondu) ...[
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Expanded(
                  child: Slider(
                    key: const ValueKey('duree-fondu'),
                    value: _dureeFondu.clamp(0.1, 3),
                    min: 0.1,
                    max: 3,
                    divisions: 29,
                    onChanged: (v) => setState(() => _dureeFondu = v),
                    onChangeEnd: (_) => unawaited(_sauverCache()),
                  ),
                ),
                Text(
                  '${_dureeFondu.toStringAsFixed(1).replaceAll('.', ',')} s',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Moniteurs centre, tout visible, aucun défilement principal.
  /// Ancienne projection version 2, barre écran et activation.
  Widget _barreProjectionV2({required bool petit}) {
    final ecran = _ecranChoisi?.libelle ?? 'Écran principal';
    return Material(
      key: const ValueKey('barre-projection-v2'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: petit ? 38 : 50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              if (!petit)
                const Text(
                  'Écran sélectionné :',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              if (!petit) const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('ecran-selectionne-v2'),
                onPressed: () => unawaited(_ouvrirEcrans()),
                icon: const Icon(Icons.monitor_rounded, size: 17),
                label: Text(
                  ecran,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color:
                      _projectionActive
                          ? BureauCouleurs.vert
                          : BureauCouleurs.attenue,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                _projectionActive ? 'Projection active' : 'Projection inactive',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                key: const ValueKey('envoyer-melangeur'),
                onPressed: () {
                  if (_diapoAffichee.type == BureauDiapoType.noir) {
                    _mettreDirect(BureauDiapo.logo);
                    return;
                  }
                  setState(() => _projectionActive = !_projectionActive);
                  if (_projectionActive) {
                    _mettreDirect(_apercu);
                    setState(() {
                      _moniteurProjectionV2 = true;
                      _message = 'Projection activée, aperçu envoyé.';
                    });
                  } else {
                    setState(() => _message = 'Projection désactivée.');
                  }
                },
                icon: Icon(
                  _projectionActive
                      ? Icons.tv_rounded
                      : Icons.play_arrow_rounded,
                  size: 18,
                ),
                label: Text(
                  _diapoAffichee.type == BureauDiapoType.noir
                      ? 'Revenir au logo'
                      : _projectionActive
                      ? 'Projection activée'
                      : 'Activer projection',
                ),
              ),
              if (!petit) ...[
                const SizedBox(width: 14),
                Text(
                  widget.eglise,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w700,
                    color: _palette.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniDiapo(BureauDiapo diapo) {
    // Rendu 320x180 réduit, aucun texte coupé en vignette.
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: 320,
          height: 180,
          child: BureauRenduComposition(
            diapo: diapo,
            calques: const [],
            reglages: _reglages,
            eglise: widget.eglise,
            compact: true,
            heureFixe: widget.heureFixe,
          ),
        ),
      ),
    );
  }

  /// Centre version 2, onglets Aperçu et Projection, grand aperçu.
  Widget _centreProjectionV2() {
    final diapo = _moniteurProjectionV2 ? _diapoAffichee : _apercu;
    Widget onglet(String libelle, IconData icone, bool actif, Key cle) {
      return Material(
        color: actif ? _palette.accent : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(
            color: actif ? _palette.accent : BureauCouleurs.bordure,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: cle,
          onTap:
              () => setState(
                () => _moniteurProjectionV2 = libelle == 'Projection',
              ),
          child: SizedBox(
            height: 34,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icone,
                    size: 17,
                    color: actif ? Colors.white : _palette.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    libelle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: actif ? Colors.white : BureauCouleurs.texte,
                    ),
                  ),
                  if (libelle == 'Projection' && _projectionActive) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: BureauCouleurs.vert,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      key: const ValueKey('centre-projection-v2'),
      color: BureauCouleurs.fondDoux,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                onglet(
                  'Aperçu',
                  Icons.visibility_rounded,
                  !_moniteurProjectionV2,
                  const ValueKey('onglet-apercu-v2'),
                ),
                const SizedBox(width: 6),
                onglet(
                  'Projection',
                  Icons.monitor_rounded,
                  _moniteurProjectionV2,
                  const ValueKey('onglet-projection-v2'),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    _pause ? 'Programme · pause logo' : 'Programme télévision',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('projection-fond'),
                  tooltip: 'Fond, contraste, qualité',
                  visualDensity: VisualDensity.compact,
                  onPressed: _ouvrirFond,
                  icon: Icon(
                    Icons.wallpaper_rounded,
                    size: 18,
                    color: _palette.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _palette.accent.withValues(alpha: 0.45),
                        width: 1.6,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F0D1B2E),
                          blurRadius: 14,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: BureauRenduComposition(
                              diapo: diapo,
                              calques: const [],
                              reglages: _reglages,
                              eglise: widget.eglise,
                              compact: true,
                              finMinuteurEpochMs: _finMinuteurEpochMs,
                              heureFixe: widget.heureFixe,
                            ),
                          ),
                          if ((_reglages.moment == 'Témoignage' ||
                                  _reglages.moment == 'Bienvenue') &&
                              _reglages.afficherNomTemoignage &&
                              _reglages.nomTemoignage.trim().isNotEmpty &&
                              diapo.texte.trim().isNotEmpty)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 34,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _palette.accentDoux,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    _reglages.nomTemoignage.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _palette.accent,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Chip(
                  label: Text(_moniteurProjectionV2 ? 'EN DIRECT' : 'SUIVANT'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Préparation',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: BureauCouleurs.attenue,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _message.isEmpty ? _apercu.libelle : _message,
                    key: const ValueKey('statut-melangeur'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _palette.accent,
                    ),
                  ),
                ),
                if (_pause)
                  FilledButton(
                    key: const ValueKey('reprendre-v2'),
                    onPressed: () {
                      _empilerHistorique();
                      setState(() {
                        _pause = false;
                        _sequenceDirect++;
                        _message = 'Projection reprise.';
                      });
                      _envoyerFenetre();
                    },
                    child: const Text('Reprendre'),
                  ),
                _plusRegie(),
                _HorlogeRegie(heureFixe: widget.heureFixe),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _retirerProgrammeV2(int i) {
    if (i < 0 || i >= _programme.length) return;
    setState(() {
      _programme = [..._programme]..removeAt(i);
      if (i < _indexDirect) {
        _indexDirect--;
      } else if (i == _indexDirect) {
        _indexDirect =
            _programme.isEmpty ? 0 : i.clamp(0, _programme.length - 1);
        _message = 'Élément direct retiré de la liste.';
      }
      if (_indexDirect >= _programme.length) {
        _indexDirect = _programme.isEmpty ? 0 : _programme.length - 1;
      }
    });
    unawaited(_sauverCache());
  }

  void _ouvrirSasV2() {
    showDialog<void>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Sas tablette'),
            content: SizedBox(
              width: 440,
              child: ListenableBuilder(
                listenable: _sortieLocale,
                builder: (context, _) => _sasCompact(),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogue),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  void _ouvrirSortieV2() {
    showDialog<void>(
      context: context,
      builder:
          (dialogue) => Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Sortie HDMI',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Fermer',
                          onPressed: () => Navigator.pop(dialogue),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      child: ListenableBuilder(
                        listenable: _sortieLocale,
                        builder: (context, _) => _reglagesSortie(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  /// Droite version 2, liste de diffusion avec vignettes.
  Widget _listeDiffusionV2({bool petit = false, bool tresPetit = false}) {
    final suivant =
        _indexDirect + 1 < _programme.length
            ? _programme[_indexDirect + 1]
            : null;
    String duree(BureauDiapo d) {
      if (d.dureeSecondes <= 0) return '';
      final m = d.dureeSecondes ~/ 60;
      final s = (d.dureeSecondes % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    String type(BureauDiapo d) => switch (d.type) {
      BureauDiapoType.verset => 'Bible',
      BureauDiapoType.chant => 'Chant',
      BureauDiapoType.annonce => 'Annonce',
      BureauDiapoType.minuteur => 'Minuteur',
      BureauDiapoType.logo => 'Pause',
      BureauDiapoType.noir => 'Noir',
      BureauDiapoType.photo => 'Photo',
      BureauDiapoType.video => 'Vidéo',
    };

    return Material(
      key: const ValueKey('liste-diffusion-v2'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Liste de diffusion',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  key: const ValueKey('liste-monter-v2'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 29,
                    height: 36,
                  ),
                  tooltip: 'Monter',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _indexDirect <= 0
                          ? null
                          : () => _deplacer(_indexDirect, -1),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                ),
                IconButton(
                  key: const ValueKey('liste-descendre-v2'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 29,
                    height: 36,
                  ),
                  tooltip: 'Descendre',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _indexDirect >= _programme.length - 1
                          ? null
                          : () => _deplacer(_indexDirect, 1),
                  icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                ),
                IconButton(
                  key: const ValueKey('liste-retirer-v2'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 29,
                    height: 36,
                  ),
                  tooltip: 'Retirer',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _programme.isEmpty
                          ? null
                          : () => _retirerProgrammeV2(_indexDirect),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                ),
                IconButton(
                  key: const ValueKey('replier-programme'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 29,
                    height: 36,
                  ),
                  tooltip: 'Replier la liste',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _droiteReplie = true),
                  icon: Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: _palette.accent,
                  ),
                ),
              ],
            ),
          ),
          if (!tresPetit)
            Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, petit ? 2 : 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Programme du culte',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                  ),
                  if (_programme.isNotEmpty)
                    Text(
                      '${_programme.length} élément(s) · ${_indexDirect + 1} / ${_programme.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _palette.accent,
                      ),
                    ),
                ],
              ),
            ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(
            child:
                _programme.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Liste vide. Ajouter depuis Contenus.',
                        style: TextStyle(color: BureauCouleurs.attenue),
                      ),
                    )
                    : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                      itemCount: _programme.length,
                      itemBuilder: (context, i) {
                        final d = _programme[i];
                        final direct = i == _indexDirect;
                        final choisi =
                            d.titre == _apercu.titre &&
                            d.texte == _apercu.texte;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Material(
                            color:
                                direct
                                    ? _palette.accentDoux
                                    : BureauCouleurs.fondDoux,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color:
                                    direct
                                        ? _palette.accent
                                        : BureauCouleurs.bordure,
                                width: direct ? 1.6 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('liste-diffusion-item-$i'),
                              onTap: () => _choisirContenu(d, index: i),
                              onDoubleTap: () => _mettreDirect(d, index: i),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                                child: Row(
                                  children: [
                                    Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            direct
                                                ? _palette.accent
                                                : BureauCouleurs.attenue,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 64,
                                      height: 36,
                                      child: _miniDiapo(d),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d.libelle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            [
                                              type(d),
                                              if (direct) 'DIRECT',
                                              if (!direct && choisi) 'PRÉPA',
                                            ].join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: BureauCouleurs.attenue,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (duree(d).isNotEmpty)
                                      Text(
                                        duree(d),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: BureauCouleurs.attenue,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
          ),
          if (_sasTablette.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: Text(
                'Sas, ${_sasTablette.first.titre}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ),
          if (suivant != null && !petit)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: Text(
                'À suivre, ${suivant.libelle}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: BureauCouleurs.attenue,
                ),
              ),
            ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Padding(
            padding: EdgeInsets.fromLTRB(10, tresPetit ? 4 : 8, 10, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('liste-precedent-v2'),
                    onPressed: () => _suivant(-1),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Précédent', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('liste-suivant-v2'),
                    onPressed: () => _suivant(1),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Suivant', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10, tresPetit ? 4 : 8, 10, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('liste-noir-v2'),
                    onPressed: () => _mettreDirect(BureauDiapo.noir),
                    icon: const Icon(Icons.nightlight_round, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Écran noir', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('liste-logo-v2'),
                    onPressed: () => _mettreDirect(BureauDiapo.logo),
                    icon: const Icon(Icons.star_rounded, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Logo', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              10,
              tresPetit ? 4 : 8,
              10,
              tresPetit ? 6 : 10,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('ouvrir-sas-v2'),
                    onPressed: _ouvrirSasV2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Sas tablette ${_sasTablette.length}',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
                if (widget.onOuvrirTablette != null) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('ouvrir-projection-tablette'),
                      onPressed: widget.onOuvrirTablette,
                      icon: const Icon(Icons.qr_code_rounded, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('QR', maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('ouvrir-sortie-v2'),
                    onPressed: _ouvrirSortieV2,
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Sortie HDMI', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Bas version 2, vignettes de diaporama pleine largeur.
  Widget _vignettesV2({required bool petit, bool tresPetit = false}) {
    final hauteur = tresPetit ? 56.0 : (petit ? 76.0 : 118.0);
    final largeur = (hauteur - 26) * 16 / 9;
    return Material(
      key: const ValueKey('vignettes-v2'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: hauteur,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!tresPetit)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                child: Text(
                  'Vignettes de diaporama',
                  style: TextStyle(
                    fontSize: petit ? 11 : 12.5,
                    fontWeight: FontWeight.w800,
                    color: _palette.accent,
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                itemCount: _programme.length + 1,
                itemBuilder: (context, i) {
                  if (i == _programme.length) {
                    return SizedBox(
                      width: largeur,
                      child: Material(
                        color: BureauCouleurs.fondDoux,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: BureauCouleurs.bordure),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const ValueKey('vignette-ajouter-v2'),
                          onTap: () {
                            setState(() {
                              _gaucheReplie = false;
                              _onglet = 2;
                              _message =
                                  'Ajouter une diapo, médias ouverts à gauche.';
                            });
                            unawaited(_sauverCache());
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 22,
                                color: _palette.accent,
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Ajouter une diapo',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  final d = _programme[i];
                  final direct = i == _indexDirect;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: largeur,
                      child: Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color:
                                direct
                                    ? _palette.accent
                                    : BureauCouleurs.bordure,
                            width: direct ? 2.4 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('vignette-v2-$i'),
                          onTap: () => _choisirContenu(d, index: i),
                          onDoubleTap: () => _mettreDirect(d, index: i),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(3),
                                child: _miniDiapo(d),
                              ),
                              Positioned(
                                top: 5,
                                right: 5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        direct ? _palette.accent : Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: BureauCouleurs.bordure,
                                    ),
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          direct
                                              ? Colors.white
                                              : BureauCouleurs.texte,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _piedProjectionV2() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 7, 4, 0),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 16,
            color:
                _projectionActive
                    ? BureauCouleurs.vert
                    : BureauCouleurs.attenue,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _projectionActive
                  ? 'Projection active'
                  : 'Prêt pour la projection',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: BureauCouleurs.attenue,
              ),
            ),
          ),
          const Text(
            'Résolution : 1920 x 1080',
            style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
          const SizedBox(width: 16),
          Icon(Icons.palette_rounded, size: 15, color: _palette.accent),
          const SizedBox(width: 5),
          const Text(
            'Thème : Bleu et Blanc',
            style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
          ),
        ],
      ),
    );
  }

  Widget _panneauMoniteurs() {
    return _panneau(
      _estProjection ? 'Télévision maintenant' : 'Direct',
      LayoutBuilder(
        builder: (context, contraintes) {
          final largeurDisponible = math.max(40.0, contraintes.maxWidth - 24);
          final tresPetit = contraintes.maxHeight < 430;
          final coteACote = !_estProjection && contraintes.maxHeight < 620;
          final reserve =
              (_estProjection ? (tresPetit ? 150.0 : 190.0) : 326.0) +
              (_message.isEmpty ? 0.0 : 24.0);
          final hauteurImage = math.max(
            12.0,
            (contraintes.maxHeight - reserve) / 2,
          );
          final largeurMoniteur = (hauteurImage * 16 / 9 + 14).clamp(
            40.0,
            largeurDisponible,
          );
          final programme = _moniteur(
            tresPetit && _estProjection && !_pause
                ? 'Télévision'
                : _pause
                ? 'Programme · pause logo'
                : _estProjection
                ? 'Programme télévision'
                : 'Programme direct',
            _diapoAffichee,
            BureauCouleurs.rouge,
            calques: _pause || _estProjection ? const [] : _calquesDirect,
            programme: true,
            compact: tresPetit || coteACote,
          );
          final apercu = _moniteur(
            _estProjection ? 'Préparation' : 'Prévisualisation',
            _apercu,
            _palette.accentClair,
            calques: _estProjection ? const [] : _calquesApercu,
            editable: !_estProjection,
            compact: tresPetit || coteACote,
          );
          final contenu = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (coteACote)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: programme),
                    const SizedBox(width: 10),
                    Expanded(child: apercu),
                  ],
                )
              else ...[
                Center(
                  child: SizedBox(width: largeurMoniteur, child: programme),
                ),
                const SizedBox(height: 8),
                _boutonSmart(compact: tresPetit),
                if (_message.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _message,
                    key: const ValueKey('statut-melangeur'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _palette.accent,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Center(child: SizedBox(width: largeurMoniteur, child: apercu)),
              ],
              if (coteACote) ...[
                const SizedBox(height: 8),
                _boutonSmart(compact: true),
                if (_message.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _message,
                    key: const ValueKey('statut-melangeur'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _palette.accent,
                    ),
                  ),
                ],
              ],
              if (!_estProjection) ...[
                const SizedBox(height: 8),
                _transitionDirect(),
                const SizedBox(height: 8),
                _rangeeCameras(),
                const SizedBox(height: 6),
                Text(
                  '${_sceneActuelle.isEmpty ? 'Scènes du culte' : 'Scène, $_sceneActuelle'}'
                  ' · Aperçu ${_calquesApercu.length}'
                  ' · Prog. ${_calquesDirect.length}'
                  ' · ${_directVerrouille ? 'Direct verrouillé' : 'Direct libre'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: BureauCouleurs.attenue,
                  ),
                ),
              ],
            ],
          );
          return ColoredBox(
            color: const Color(0xFFE7EDF6),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                tresPetit ? 6 : 10,
                12,
                tresPetit ? 6 : 10,
              ),
              child: contenu,
            ),
          );
        },
      ),
      action:
          _estProjection
              ? IconButton(
                key: const ValueKey('projection-fond'),
                tooltip: 'Fond, contraste, qualité',
                visualDensity: VisualDensity.compact,
                onPressed: _ouvrirFond,
                icon: Icon(
                  Icons.wallpaper_rounded,
                  size: 18,
                  color: _palette.accent,
                ),
              )
              : null,
    );
  }

  Widget _ligneResume(String libelle, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.attenue,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              valeur,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panneauProgramme() {
    return _panneau(
      _estProjection ? 'Programme du culte' : 'Programme',
      LayoutBuilder(
        builder: (context, contraintes) {
          final compact = contraintes.maxHeight < 760;
          final sortieOuverte = _sortieOuverte ?? contraintes.maxHeight >= 700;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_programme.length} élément(s)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: BureauCouleurs.attenue,
                        ),
                      ),
                    ),
                    if (_programme.isNotEmpty)
                      Text(
                        '${_indexDirect + 1} / ${_programme.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _palette.accent,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height:
                            _programme.isEmpty
                                ? 44
                                : (_programme.length * 60.0 + 8).clamp(
                                  68.0,
                                  compact ? 148.0 : 214.0,
                                ),
                        child:
                            _programme.isEmpty
                                ? const Padding(
                                  padding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                                  child: Text(
                                    'Programme vide. Ajouter depuis Bibliothèque.',
                                    style: TextStyle(
                                      color: BureauCouleurs.attenue,
                                    ),
                                  ),
                                )
                                : ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    2,
                                    8,
                                    6,
                                  ),
                                  itemCount: _programme.length,
                                  itemBuilder: (context, i) {
                                    final d = _programme[i];
                                    final direct = i == _indexDirect;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Material(
                                        color:
                                            direct
                                                ? _palette.accentDoux
                                                : BureauCouleurs.fondDoux,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          side: BorderSide(
                                            color:
                                                direct
                                                    ? _palette.accent
                                                    : BureauCouleurs.bordure,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap:
                                              () =>
                                                  _choisirContenu(d, index: i),
                                          onDoubleTap:
                                              () => _mettreDirect(d, index: i),
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              10,
                                              7,
                                              4,
                                              7,
                                            ),
                                            child: Row(
                                              children: [
                                                CircleAvatar(
                                                  radius: 12,
                                                  backgroundColor:
                                                      direct
                                                          ? _palette.accent
                                                          : BureauCouleurs
                                                              .bordure,
                                                  child: Text(
                                                    '${i + 1}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color:
                                                          direct
                                                              ? Colors.white
                                                              : BureauCouleurs
                                                                  .texte,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 9),
                                                if (MediaQuery.sizeOf(
                                                          context,
                                                        ).width >=
                                                        1000 &&
                                                    (direct ||
                                                        d.titre ==
                                                                _apercu.titre &&
                                                            d.texte ==
                                                                _apercu.texte))
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          right: 6,
                                                        ),
                                                    child: Chip(
                                                      label: Text(
                                                        direct
                                                            ? 'DIRECT'
                                                            : 'PRÉPA',
                                                        style: const TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                      ),
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      materialTapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                  ),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        d.libelle,
                                                        softWrap: true,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                      ),
                                                      Text(
                                                        switch (d.type) {
                                                          BureauDiapoType
                                                              .verset =>
                                                            'Bible',
                                                          BureauDiapoType
                                                              .chant =>
                                                            'Chant',
                                                          BureauDiapoType
                                                              .annonce =>
                                                            'Annonce',
                                                          BureauDiapoType
                                                              .minuteur =>
                                                            'Minuteur',
                                                          BureauDiapoType
                                                              .logo =>
                                                            'Pause',
                                                          BureauDiapoType
                                                              .noir =>
                                                            'Noir',
                                                          BureauDiapoType
                                                              .photo =>
                                                            'Photo',
                                                          BureauDiapoType
                                                              .video =>
                                                            'Vidéo',
                                                        },
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow
                                                                .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              BureauCouleurs
                                                                  .attenue,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (MediaQuery.sizeOf(
                                                      context,
                                                    ).width >=
                                                    1600)
                                                  IconButton(
                                                    tooltip: 'Monter',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    onPressed:
                                                        i == 0
                                                            ? null
                                                            : () => _deplacer(
                                                              i,
                                                              -1,
                                                            ),
                                                    icon: const Icon(
                                                      Icons
                                                          .arrow_upward_rounded,
                                                      size: 16,
                                                    ),
                                                  ),
                                                if (MediaQuery.sizeOf(
                                                      context,
                                                    ).width >=
                                                    1600)
                                                  IconButton(
                                                    tooltip: 'Descendre',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    onPressed:
                                                        i ==
                                                                _programme
                                                                        .length -
                                                                    1
                                                            ? null
                                                            : () =>
                                                                _deplacer(i, 1),
                                                    icon: const Icon(
                                                      Icons
                                                          .arrow_downward_rounded,
                                                      size: 16,
                                                    ),
                                                  ),
                                                IconButton(
                                                  tooltip: 'Retirer',
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  onPressed: () {
                                                    setState(() {
                                                      _programme = [
                                                        ..._programme,
                                                      ]..removeAt(i);
                                                      if (i < _indexDirect) {
                                                        _indexDirect--;
                                                      } else if (i ==
                                                          _indexDirect) {
                                                        _indexDirect =
                                                            _programme.isEmpty
                                                                ? 0
                                                                : i.clamp(
                                                                  0,
                                                                  _programme
                                                                          .length -
                                                                      1,
                                                                );
                                                        _message =
                                                            'Élément direct retiré du programme.';
                                                      }
                                                      if (_indexDirect >=
                                                          _programme.length) {
                                                        _indexDirect =
                                                            _programme.isEmpty
                                                                ? 0
                                                                : _programme
                                                                        .length -
                                                                    1;
                                                      }
                                                    });
                                                    unawaited(_sauverCache());
                                                  },
                                                  icon: const Icon(
                                                    Icons.close_rounded,
                                                    size: 16,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                      ),
                      _programmeUtile(compact: true),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: BureauCouleurs.bordure),
              if (_estProjection) _sasCompact(),
              if (_estProjection && widget.onOuvrirTablette != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: OutlinedButton.icon(
                    key: const ValueKey('ouvrir-projection-tablette'),
                    onPressed: widget.onOuvrirTablette,
                    icon: const Icon(Icons.tablet_rounded, size: 18),
                    label: const Text('Télécommande QR'),
                  ),
                ),
              if (_estProjection)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _ecrans.any((e) => !e.principal)
                              ? 'Sortie HDMI prête'
                              : 'Sortie HDMI · Secours',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('replier-sortie'),
                        tooltip:
                            sortieOuverte
                                ? 'Replier la sortie'
                                : 'Déplier la sortie',
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            () =>
                                setState(() => _sortieOuverte = !sortieOuverte),
                        icon: Icon(
                          sortieOuverte
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 19,
                          color: _palette.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!_estProjection || sortieOuverte)
                Flexible(
                  child: SingleChildScrollView(
                    child: _estProjection ? _reglagesSortie() : _etatDirect(),
                  ),
                ),
            ],
          );
        },
      ),
      action:
          _estProjection
              ? IconButton(
                key: const ValueKey('replier-programme'),
                tooltip: 'Replier le programme',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _droiteReplie = true),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: _palette.accent,
                ),
              )
              : null,
    );
  }

  Widget _programmeUtile({bool compact = false}) {
    final suivant =
        _indexDirect + 1 < _programme.length
            ? _programme[_indexDirect + 1]
            : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: BureauCouleurs.fondDoux,
              border: Border.all(color: BureauCouleurs.bordure),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'À suivre',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    suivant?.libelle ?? 'Fin du programme',
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (suivant != null)
                    Text(
                      suivant.texte,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: BureauCouleurs.attenue,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 12),
            const Text(
              'Récents',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            if (_recents.isEmpty)
              const Text(
                'Aucun récent.',
                style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
              )
            else
              for (final d in _recents.take(compact ? 1 : 3))
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _choisirContenu(d),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: _palette.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              d.libelle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: BureauCouleurs.attenue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
          if (!compact) ...[
            const SizedBox(height: 14),
            const Text(
              'Enchaînement',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('programme-precedent'),
                    onPressed: _programme.isEmpty ? null : () => _suivant(-1),
                    icon: const Icon(Icons.skip_previous_rounded, size: 17),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Précédent', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('programme-suivant'),
                    onPressed: _programme.isEmpty ? null : () => _suivant(1),
                    icon: const Icon(Icons.skip_next_rounded, size: 17),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Suivant', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Préparation',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            _ligneResume(
              _estProjection ? 'Sortie télévision' : 'Source direct',
              _estProjection
                  ? (_fenetre == null ? 'À ouvrir' : 'Ouverte')
                  : switch (_sourceDirect) {
                    BureauSourceDirect.programme => 'Programme',
                    BureauSourceDirect.camera => 'Caméra',
                    BureauSourceDirect.ecran => 'Écran',
                    BureauSourceDirect.test => 'Test',
                  },
            ),
            _ligneResume(
              'Image suivante',
              suivant == null ? 'Aucune' : 'Préparée',
            ),
            _ligneResume('Horloge', _reglages.horloge ? 'Visible' : 'Masquée'),
            _ligneResume('Pause logo', _pause ? 'Active' : 'Inactive'),
          ],
        ],
      ),
    );
  }

  Widget _etatDirect() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BureauCouleurs.fondDoux,
          border: Border.all(color: BureauCouleurs.bordure),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'État du direct',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              _ligneResume(
                'Destinations',
                [
                  if (_diffuserYoutube) 'YouTube',
                  if (_diffuserFacebook) 'Facebook',
                ].join(' + '),
              ),
              _ligneResume(
                'Clés diffusion',
                (_clesDirect.values.every((c) => c.isEmpty))
                    ? 'À saisir'
                    : 'Au coffre',
              ),
              _ligneResume(
                'Moteur RTMPS',
                _moteurDirect.enCours ? 'En cours' : 'Prêt',
              ),
              if (_statutDirect.isNotEmpty)
                _ligneResume('Statut', _statutDirect),
            ],
          ),
        ),
      ),
    );
  }

  void _deplacer(int index, int pas) {
    setState(() {
      final liste = [..._programme];
      final item = liste.removeAt(index);
      liste.insert(index + pas, item);
      _programme = liste;
      if (_indexDirect == index) {
        _indexDirect = index + pas;
      } else if (_indexDirect == index + pas) {
        _indexDirect = index;
      }
    });
    unawaited(_sauverCache());
  }

  Widget _reglagesSortie() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 248),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Sortie télévision',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Redétecter les écrans',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => unawaited(_chargerEcrans()),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_ecrans.isEmpty)
              const Text(
                'Aucun second écran détecté. Branche la télévision, Win + P, Étendre.',
                style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
              )
            else
              DropdownButtonFormField<BureauEcranSortie>(
                initialValue: _ecranChoisi,
                isDense: true,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  labelText: 'Écran de sortie',
                ),
                items: [
                  for (final e in _ecrans)
                    DropdownMenuItem(
                      value: e,
                      child: Text(
                        e.libelle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (e) async {
                  setState(() => _ecranChoisi = e);
                  if (_fenetre != null && e != null && !e.principal) {
                    await _fermerSortie();
                    await _ouvrirSortie();
                  }
                },
              ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, contraintes) {
                final boutons = <Widget>[
                  FilledButton.icon(
                    onPressed: _fenetre == null ? _ouvrirSortie : _fermerSortie,
                    icon: Icon(
                      _fenetre == null
                          ? Icons.tv_rounded
                          : Icons.tv_off_rounded,
                      size: 18,
                    ),
                    label: Text(_fenetre == null ? 'Sortie' : 'Fermer'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pleinEcranLocal,
                    icon: const Icon(Icons.fullscreen_rounded, size: 18),
                    label: const Text('Plein écran', softWrap: true),
                  ),
                ];
                if (contraintes.maxWidth < 280) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      boutons[0],
                      const SizedBox(height: 8),
                      boutons[1],
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: boutons[0]),
                    const SizedBox(width: 8),
                    Expanded(child: boutons[1]),
                  ],
                );
              },
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Plus',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              children: [
                _selecteurCouleursEglise(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Horloge télévision'),
                  value: _reglages.horloge,
                  onChanged: (v) {
                    setState(() => _reglages = _reglages.copie(horloge: v));
                    _envoyerFenetre();
                    unawaited(_sauverCache());
                  },
                ),
                ValueListenableBuilder<List<String>>(
                  valueListenable: BureauJournalSortie.instance.entrees,
                  builder:
                      (context, entrees, _) => Material(
                        type: MaterialType.transparency,
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Diagnostic · Version $versionBureau',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Copier le diagnostic',
                            visualDensity: VisualDensity.compact,
                            onPressed:
                                () => Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        'e-System Church $versionBureau\n'
                                        '${BureauJournalSortie.instance.texte}',
                                  ),
                                ),
                            icon: const Icon(Icons.copy_rounded, size: 16),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: SelectableText(
                                entrees.isEmpty
                                    ? 'Aucun événement.'
                                    : entrees.reversed.take(8).join('\n'),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      'Taille',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        activeColor: _palette.accent,
                        thumbColor: _palette.accent,
                        value: _reglages.taille,
                        min: 0.7,
                        max: 1.6,
                        divisions: 18,
                        onChanged: (v) {
                          setState(
                            () => _reglages = _reglages.copie(taille: v),
                          );
                          _envoyerFenetre();
                        },
                        onChangeEnd: (_) => unawaited(_sauverCache()),
                      ),
                    ),
                    Text(
                      '${(_reglages.taille * 100).round()} %',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Qualité',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final qualite in BureauQualiteProjection.values)
                            SizedBox(
                              width: 58,
                              child: _segment(
                                qualite.libelle,
                                _reglages.qualite == qualite,
                                () {
                                  setState(
                                    () =>
                                        _reglages = _reglages.copie(
                                          qualite: qualite,
                                        ),
                                  );
                                  _envoyerFenetre();
                                  unawaited(_sauverCache());
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: Text(
                    _ecranChoisi == null
                        ? 'Auto, résolution réelle détectée à l’ouverture.\n'
                            'Source média gardée, aucun faux natif.'
                        : 'Écran ${_ecranChoisi!.resolutionPhysique.largeur} × '
                            '${_ecranChoisi!.resolutionPhysique.hauteur} · '
                            '${_ecranChoisi!.classeResolution}.\n'
                            'Texte vectoriel, source média gardée.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: BureauCouleurs.attenue,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final fond in BureauFondProjection.values) ...[
                      Expanded(
                        child: _segment(
                          switch (fond) {
                            BureauFondProjection.nuit => 'Nuit',
                            BureauFondProjection.blanc => 'Blanc',
                            BureauFondProjection.bleu => 'Bleu',
                          },
                          _reglages.fond == fond &&
                              _reglages.contraste !=
                                  BureauContrasteProjection.bleuSurNuit,
                          () {
                            setState(
                              () =>
                                  _reglages = _reglages.copie(
                                    fond: fond,
                                    contraste:
                                        fond == BureauFondProjection.blanc
                                            ? BureauContrasteProjection
                                                .nuitSurBlanc
                                            : BureauContrasteProjection
                                                .blancSurNuit,
                                  ),
                            );
                            _envoyerFenetre();
                            unawaited(_sauverCache());
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: _segment(
                        'Bleu clair',
                        _reglages.contraste ==
                            BureauContrasteProjection.bleuSurNuit,
                        () {
                          setState(
                            () =>
                                _reglages = _reglages.copie(
                                  fond: BureauFondProjection.nuit,
                                  contraste:
                                      BureauContrasteProjection.bleuSurNuit,
                                ),
                          );
                          _envoyerFenetre();
                          unawaited(_sauverCache());
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Sortie plein écran sur cet écran, Échap pour revenir.
class _SortieLocale extends StatefulWidget {
  const _SortieLocale({
    required this.etat,
    required this.etatInitial,
    required this.suivant,
    required this.precedent,
    required this.noir,
  });
  final ValueNotifier<BureauEtatSortie?> etat;
  final BureauEtatSortie etatInitial;
  final VoidCallback suivant;
  final VoidCallback precedent;
  final VoidCallback noir;

  @override
  State<_SortieLocale> createState() => _SortieLocaleState();
}

class _SortieLocaleState extends State<_SortieLocale> {
  bool _noirLocal = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, evenement) {
          if (evenement is! KeyDownEvent) return KeyEventResult.ignored;
          final touche = evenement.logicalKey;
          if (touche == LogicalKeyboardKey.escape) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.arrowRight ||
              touche == LogicalKeyboardKey.space) {
            widget.suivant();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.arrowLeft) {
            widget.precedent();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.keyB) {
            setState(() => _noirLocal = true);
            widget.noir();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          opaque: true,
          cursor: SystemMouseCursors.none,
          child: GestureDetector(
            onTap: widget.suivant,
            child: ValueListenableBuilder<BureauEtatSortie?>(
              valueListenable: widget.etat,
              builder: (context, valeur, _) {
                final etat = valeur ?? widget.etatInitial;
                return BureauRenduComposition(
                  diapo: _noirLocal ? BureauDiapo.noir : etat.diapo,
                  calques: _noirLocal ? const [] : etat.calques,
                  reglages: etat.reglages,
                  eglise: etat.eglise,
                  transition: etat.transition,
                  dureeFonduMs: etat.dureeFonduMs,
                  sequence: etat.sequence,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
