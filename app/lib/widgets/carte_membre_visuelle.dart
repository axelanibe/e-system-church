import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'common_widgets.dart';

/// Visuel de la carte de membre, mise en page horizontale de la
/// maquette (écran 38) : photo, nom et matricule en haut à gauche,
/// pastille ESC à droite, lignes Église, Annexe et Membre depuis,
/// puis QR à gauche et code de vérification à droite. Couleurs
/// e-System : dégradé violet, barre or. Rien d'autre. Réutilisé par
/// la fiche membre, par la page Carte seule et par l'impression
/// des cartes.
class CarteMembreVisuelle extends StatelessWidget {
  /// Bleu profond du recto fidèle, maquette. Le QR reste noir
  /// sur blanc, lisible par le scanner.
  static const Color bleuProfond = Color(0xFF0B2A5B);
  static const Color bleuProfondClair = Color(0xFF1463CC);

  final Member member;
  final String qrData;

  /// Pastille de statut sous « Membre depuis » (fiche complète
  /// seulement, jamais sur la page Carte ni à l'impression).
  final bool avecStatut;
  final Color couleurStatut;

  /// Format pass vertical centré (maquette de refonte, onglet Carte
  /// du fidèle) : tête en dégradé, lignes, QR haute définition sur
  /// fond blanc, code de vérification. Faux par défaut : la fiche
  /// membre et l'impression gardent la mise en page horizontale.
  final bool vertical;

  /// Statut cotisation réel du fidèle (tranche serveur fidèle),
  /// affiché seulement quand le serveur le renvoie.
  final String? statutCotisation;

  /// Ligne statut vivante du membre, page Carte fidèle seulement.
  /// Jamais à l'impression ni sur la fiche par défaut.
  final String? ligneStatut;

  /// Recto fidèle paysage bleu profond, maquette point 86.
  /// Sans ce drapeau, une ligne statut non vide choisit le
  /// recto paysage vivant, même bleu profond.
  final bool fidele;
  const CarteMembreVisuelle({
    super.key,
    required this.member,
    required this.qrData,
    this.avecStatut = false,
    this.couleurStatut = Colors.grey,
    this.vertical = false,
    this.statutCotisation,
    this.ligneStatut,
    this.fidele = false,
  });

  /// Deux initiales (prénom + nom), comme le héros et la maquette.
  String _initiales(String nom) {
    final mots = nom.trim().split(RegExp(r'\s+'));
    final lettres = mots.where((m) => m.isNotEmpty).take(2).map((m) => m[0]);
    final initiales = lettres.join().toUpperCase();
    return initiales.isEmpty ? '?' : initiales;
  }

  @override
  Widget build(BuildContext context) {
    final eglise = context.read<AppState>().church;
    final nomEglise = eglise?.name;
    // Le membre appartient à une annexe quand son église a une mère :
    // la ligne « Annexe » s'affiche alors, sans migration.
    final estAnnexe = eglise?.parentChurchId != null;
    if (fidele) {
      // Même recto bleu profond point 86, deux clés gardées :
      // carte-recto-fidele dedans, bleu profond dehors.
      return KeyedSubtree(
        key: const Key('carte-recto-bleu-profond'),
        child: _rectoFidele(
          context,
          nomEglise,
          eglise?.commune ?? eglise?.city,
        ),
      );
    }
    if (vertical) {
      return _passVertical(context, nomEglise, eglise?.codeFidele);
    }
    if ((ligneStatut ?? '').isNotEmpty) {
      return _rectoPaysageVivant(context, nomEglise, estAnnexe);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          border: Border.all(color: PaletteEsc.bordure),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // En-tête horizontal (maquette, écran 38) : photo,
                  // nom et matricule à gauche, pastille ESC à droite.
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: PaletteEsc.boutonSecondaire,
                        backgroundImage:
                            member.photoUrl != null
                                ? NetworkImage(member.photoUrl!)
                                : null,
                        child:
                            member.photoUrl == null
                                ? Text(
                                  member.fullName.isNotEmpty
                                      ? member.fullName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontSize: 23,
                                    color: PaletteEsc.texte,
                                  ),
                                )
                                : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                member.fullName,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  color: PaletteEsc.texte,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            const Text(
                              'Tu es un don de Dieu',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Matricule : ${member.matricule}',
                              style: AppTheme.styleCode.copyWith(
                                color: PaletteEsc.texteSecondaire,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: PaletteEsc.surface,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Text(
                          'ESC',
                          style: TextStyle(
                            color: PaletteEsc.bleu,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  if (nomEglise != null)
                    Text(
                      'Église : $nomEglise',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 12.5,
                      ),
                    ),
                  if (estAnnexe)
                    Text(
                      'Annexe : $nomEglise',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 12.5,
                      ),
                    ),
                  Text(
                    'Fonction : ${member.fonctionAffichee}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: PaletteEsc.texteSecondaire,
                      fontSize: 12.5,
                    ),
                  ),
                  if (statutCotisation != null)
                    Text(
                      'Cotisation : $statutCotisation',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 12.5,
                      ),
                    ),
                  Text(
                    'Fonction : ${member.fonctionAffichee}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: PaletteEsc.texteSecondaire,
                      fontSize: 12.5,
                    ),
                  ),
                  if (statutCotisation != null)
                    Text(
                      'Cotisation : $statutCotisation',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 12.5,
                      ),
                    ),
                  if (member.createdAt != null)
                    Text(
                      'Membre depuis : ${formatDate(member.createdAt)}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PaletteEsc.texteSecondaire,
                        fontSize: 12.5,
                      ),
                    ),
                  if (avecStatut) ...[
                    const SizedBox(height: 8),
                    StatusChip(
                      label: member.statutAffiche,
                      color: couleurStatut,
                    ),
                  ],
                  const SizedBox(height: 14),
                  // QR à gauche, code de vérification à droite
                  // (maquette, écran 38).
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: PaletteEsc.blanc,
                          border: Border.all(color: PaletteEsc.bordure),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: QrImageView(
                          data: qrData,
                          version: QrVersions.auto,
                          size: 104,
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Code de vérification : ',
                                style: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.copyWith(
                                  color: PaletteEsc.texteSecondaire,
                                  fontSize: 11.5,
                                ),
                              ),
                              TextSpan(
                                text: member.matricule,
                                style: AppTheme.styleCode.copyWith(
                                  color: PaletteEsc.texte,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(height: 1, color: PaletteEsc.bordure),
          ],
        ),
      ),
    );
  }

  /// Recto paysage vivant, point 86. Bleu profond contraste fort,
  /// logo, église, photo, nom, matricule, fonction, statut,
  /// cotisation réelle si le serveur la renvoie, QR noir sur blanc.
  Widget _rectoPaysageVivant(
    BuildContext context,
    String? nomEglise,
    bool estAnnexe,
  ) {
    final church = context.read<AppState>().church;
    const blancDoux = Color(0xFFD6E4F8);
    return Container(
      key: const Key('carte-recto-bleu-profond'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bleuProfond, bleuProfondClair],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: bleuProfond.withValues(alpha: 0.32),
            blurRadius: 36,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                              color: bleuProfond,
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
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          nomEglise ?? 'e-System Church',
                          maxLines: 1,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ),
                      const Text(
                        'Carte de membre',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: blancDoux,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: PaletteEsc.blanc, width: 2.5),
                    color: PaletteEsc.blanc.withValues(alpha: 0.16),
                    image:
                        member.photoUrl != null
                            ? DecorationImage(
                              image: NetworkImage(member.photoUrl!),
                              fit: BoxFit.cover,
                            )
                            : null,
                  ),
                  alignment: Alignment.center,
                  child:
                      member.photoUrl == null
                          ? Text(
                            _initiales(member.fullName),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 21,
                              color: PaletteEsc.blanc,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                          : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          member.fullName,
                          maxLines: 1,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            color: PaletteEsc.blanc,
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${member.matricule}'
                        '${church?.isMere == true ? ' · Église mère' : ''}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          color: blancDoux,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (nomEglise != null) _lignePass(context, 'Église', nomEglise),
            if (estAnnexe && nomEglise != null)
              _lignePass(context, 'Annexe', '$nomEglise · ${church!.code}'),
            _lignePass(context, 'Fonction', member.fonctionAffichee),
            _lignePass(context, 'Statut', ligneStatut!),
            if (statutCotisation != null)
              _lignePass(context, 'Cotisation', statutCotisation!),
            if (member.createdAt != null)
              _lignePass(
                context,
                'Membre depuis',
                formatDate(member.createdAt),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: qrData,
                    version: QrVersions.auto,
                    size: 104,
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
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Code de vérification\n$qrData',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      color: PaletteEsc.blanc,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Recto fidèle, maquette. Bleu profond plein, logo et nom de
  /// l'église, photo, nom une ligne, matricule, lignes réelles,
  /// QR noir sur tuile blanche, code de vérification en blanc.
  Widget _rectoFidele(
    BuildContext context,
    String? nomEglise,
    String? commune,
  ) {
    final enRetard = (statutCotisation ?? '').toLowerCase().contains('retard');
    Widget pastille(String texte, Color point) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: PaletteEsc.blanc.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: point, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              texte,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: PaletteEsc.blanc,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('carte-recto-fidele'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bleuProfond, bleuProfondClair],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nomEglise ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                    if ((commune ?? '').isNotEmpty)
                      Text(
                        commune!,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: PaletteEsc.blanc.withValues(alpha: 0.85),
                        ),
                      ),
                  ],
                ),
              ),
              const Text(
                'Carte de membre',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.blanc,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        enRetard
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF22C55E),
                    width: 3,
                  ),
                ),
                child: CircleAvatar(
                  radius: 34,
                  backgroundColor: PaletteEsc.blanc.withValues(alpha: 0.2),
                  backgroundImage:
                      member.photoUrl != null
                          ? NetworkImage(member.photoUrl!)
                          : null,
                  child:
                      member.photoUrl == null
                          ? Text(
                            _initiales(member.fullName),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: PaletteEsc.blanc,
                            ),
                          )
                          : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      maxLines: 2,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                    Text(
                      member.fonctionAffichee,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        color: PaletteEsc.blanc.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Matricule',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        color: PaletteEsc.blanc.withValues(alpha: 0.75),
                      ),
                    ),
                    Text(
                      member.matricule,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(
                  data: qrData,
                  version: QrVersions.auto,
                  size: 92,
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
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (statutCotisation != null)
                pastille(
                  enRetard ? 'Cotisation en retard' : 'Cotisation à jour',
                  enRetard ? const Color(0xFFF59E0B) : const Color(0xFF22C55E),
                ),
              if ((ligneStatut ?? '').isNotEmpty)
                pastille(ligneStatut!, PaletteEsc.blanc),
              pastille('Valide hors ligne', PaletteEsc.blanc),
            ],
          ),
        ],
      ),
    );
  }

  Widget _passVertical(
    BuildContext context,
    String? nomEglise,
    String? codeEglise,
  ) {
    final church = context.read<AppState>().church;
    const blancDoux = Color(0xFFD6E4F8);
    return Container(
      key: const Key('carte-recto-bleu-profond'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bleuProfond, bleuProfondClair],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: bleuProfond.withValues(alpha: 0.32),
            blurRadius: 36,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(11),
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
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: bleuProfond,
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
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          nomEglise ?? 'e-System Church',
                          maxLines: 1,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ),
                      const Text(
                        'Carte de membre',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: blancDoux,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: PaletteEsc.blanc, width: 2.5),
                color: PaletteEsc.blanc.withValues(alpha: 0.16),
                image:
                    member.photoUrl != null
                        ? DecorationImage(
                          image: NetworkImage(member.photoUrl!),
                          fit: BoxFit.cover,
                        )
                        : null,
              ),
              alignment: Alignment.center,
              child:
                  member.photoUrl == null
                      ? Text(
                        _initiales(member.fullName),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 23,
                          color: PaletteEsc.blanc,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                      : null,
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                member.fullName,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  color: PaletteEsc.blanc,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${member.matricule}'
              '${church?.isMere == true ? ' · Église mère' : ''}',
              style: const TextStyle(
                fontFamily: 'Inter',
                color: blancDoux,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            if (church != null && church.code.isNotEmpty)
              _lignePass(context, 'Code église', church.code),
            if (codeEglise != null && codeEglise.isNotEmpty)
              _lignePass(context, 'Code fidèle', codeEglise),
            _lignePass(context, 'Fonction', member.fonctionAffichee),
            if ((ligneStatut ?? '').isNotEmpty)
              _lignePass(context, 'Statut', ligneStatut!),
            if (statutCotisation != null)
              _lignePass(context, 'Cotisation', statutCotisation!),
            if (member.createdAt != null)
              _lignePass(
                context,
                'Membre depuis',
                formatDate(member.createdAt),
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 188,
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
            const SizedBox(height: 10),
            Text(
              'Matricule\n${member.matricule}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                color: blancDoux,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lignePass(BuildContext context, String label, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFFD6E4F8),
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valeur,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: PaletteEsc.blanc,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Verso carte membre, maquette. Logo pro, église, coordonnées
/// réelles seulement. Aucune coordonnée inventée.
class CarteMembreVerso extends StatelessWidget {
  final Member member;

  const CarteMembreVerso({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final eglise = context.read<AppState>().church;
    final lieu = [
      if ((eglise?.commune ?? '').trim().isNotEmpty) eglise!.commune!.trim(),
      if ((eglise?.city ?? '').trim().isNotEmpty &&
          eglise!.city!.trim() != (eglise.commune ?? '').trim())
        eglise.city!.trim(),
    ].join(', ');
    final lignes = <(String, String)>[
      if (lieu.isNotEmpty) ('Lieu', lieu),
      if ((eglise?.phone ?? '').trim().isNotEmpty)
        ('Téléphone', eglise!.phone!.trim()),
      if ((eglise?.email ?? '').trim().isNotEmpty)
        ('Courriel', eglise!.email!.trim()),
      if ((eglise?.codeFidele ?? '').trim().isNotEmpty)
        ('Code fidèle', eglise!.codeFidele!.trim()),
      ('Matricule', member.matricule),
    ];
    return Container(
      key: const Key('carte-verso-coordonnees-impression'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.bordure),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset(
                'assets/logo-e-system-pro-transparent.png',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
                errorBuilder:
                    (context, error, trace) => const SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: Text(
                          'ESC',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            color: PaletteEsc.bleu,
                          ),
                        ),
                      ),
                    ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    eglise?.nomAffiche ?? 'e-System Church',
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final ligne in lignes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Text(
                    ligne.$1,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      ligne.$2,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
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
}

/// Recto puis verso, impression cartes membres.
class CarteMembreRectoVerso extends StatelessWidget {
  final Member member;
  final String qrData;

  const CarteMembreRectoVerso({
    super.key,
    required this.member,
    required this.qrData,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteMembreVisuelle(member: member, qrData: qrData, vertical: true),
        const SizedBox(height: 16),
        CarteMembreVerso(member: member),
      ],
    );
  }
}
