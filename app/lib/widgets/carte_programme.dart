// Carte programme (maquette Charismatic OS, « Activités à venir ») :
// carte violet profond, photo en haut quand elle existe, titre, date
// et heure au format court français, lieu, description, et sur le
// prochain programme l'encadré doré « Prochaine activité dans » avec
// le décompte animé chaque seconde. Partagée par la vue Activités à
// venir et la section d'accueil du tableau de bord.
import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../models/activites.dart';

/// « ven. 11 déc. » : jours et mois courts français, champs de la date
/// directement, jamais `.toLocal()` (l'heure saisie est l'heure murale
/// de l'église, lue en UTC côté serveur).
String dateCourteProgramme(DateTime d) {
  const jours = ['dim.', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.'];
  const mois = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  return '${jours[d.weekday % 7]} ${d.day} ${mois[d.month - 1]}';
}

/// « 19h00 ».
String heureCourteProgramme(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';

/// « ven. 11 déc. · 19h00 », « — » sans date exploitable.
String ligneDateProgramme(DateTime? d) =>
    d == null ? '—' : '${dateCourteProgramme(d)} · ${heureCourteProgramme(d)}';

/// « X j XX h XX min XX s », sans « 0 j » quand moins d'un jour.
String formatDureeProgramme(Duration d) {
  final jours = d.inDays;
  final heures = (d.inHours % 24).toString().padLeft(2, '0');
  final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
  final secondes = (d.inSeconds % 60).toString().padLeft(2, '0');
  return jours > 0
      ? '$jours j $heures h $minutes min $secondes s'
      : '$heures h $minutes min $secondes s';
}

/// Compte à rebours « Prochaine activité dans », animé chaque seconde
/// (patron CP `_CompteARebours`, `activites_venir.dart`) : le temps
/// restant est recalculé depuis `DateTime.now()` à chaque tick, le
/// minuteur est annulé dans `dispose`. La cible atteinte, « En cours ».
class CompteAReboursProgramme extends StatefulWidget {
  const CompteAReboursProgramme({super.key, required this.cible});

  final DateTime cible;

  @override
  State<CompteAReboursProgramme> createState() =>
      _CompteAReboursProgrammeState();
}

class _CompteAReboursProgrammeState extends State<CompteAReboursProgramme> {
  Timer? _timer;
  late Duration _restant;

  @override
  void initState() {
    super.initState();
    _restant = widget.cible.difference(DateTime.now());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _restant = widget.cible.difference(DateTime.now()));
    });
  }

  @override
  void didUpdateWidget(covariant CompteAReboursProgramme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cible != widget.cible) {
      _restant = widget.cible.difference(DateTime.now());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restant = _restant;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: PaletteAdmin.or.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PaletteAdmin.or.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Prochaine activité dans',
            style: TextStyle(
              color: PaletteAdmin.or,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            restant <= Duration.zero
                ? 'En cours'
                : formatDureeProgramme(restant),
            key: const ValueKey('compteAReboursValeur'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte d'un programme : violet profond, photo en haut quand elle
/// existe, titre, date et heure, lieu, description. [urlPhoto] est
/// l'URL complète de la première photo, déjà résolue par l'appelant
/// (`ApiService.urlPhotoActivite`) ; sans elle, pas de photo, jamais
/// d'image inventée.
class CarteProgramme extends StatelessWidget {
  const CarteProgramme({
    super.key,
    required this.activite,
    this.avecCompteARebours = false,
    this.urlPhoto,
  });

  final Activite activite;

  /// Encadré doré avec le décompte, sur le prochain programme seulement.
  final bool avecCompteARebours;

  /// URL complète de la première photo, ou null.
  final String? urlPhoto;

  @override
  Widget build(BuildContext context) {
    final date = activite.date;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PaletteAdmin.violetFonce,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (urlPhoto != null && urlPhoto!.isNotEmpty)
            SizedBox(
              height: 80,
              width: double.infinity,
              child: Image.network(
                urlPhoto!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Center(
                  child: IconeAdmin(
                    nom: 'image',
                    taille: 24,
                    couleur: Colors.white24,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activite.titre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const IconeAdmin(
                      nom: 'calendar',
                      taille: 14,
                      couleur: Colors.white70,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ligneDateProgramme(date),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                if (activite.lieu != null && activite.lieu!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const IconeAdmin(
                        nom: 'map-pin',
                        taille: 14,
                        couleur: Colors.white70,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          activite.lieu!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (activite.description != null &&
                    activite.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    activite.description!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (avecCompteARebours && date != null) ...[
                  const SizedBox(height: 10),
                  CompteAReboursProgramme(cible: date),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
