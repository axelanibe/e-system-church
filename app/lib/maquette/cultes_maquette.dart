import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/cultes.dart';
import 'composants.dart';
import 'tokens.dart';

/// Composants Cultes et Présences de la maquette exacte.
/// Carte prochain culte bleue, lignes programme et journée,
/// badge date, alerte conflit, interrupteur de présence,
/// champs directs du formulaire. Données réelles seulement.

const Color couleurConflit = Color(0xFF92400E);
const Color fondConflit = Color(0xFFFEF3C7);
const Color couleurAbsent = Color(0xFFEA580C);

const List<String> _jours = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

const List<String> _mois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

const List<String> _moisCourts = [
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

/// Date murale du culte, composants tels que saisis, sans
/// décalage de fuseau. Comparaisons entre cultes et avec
/// maintenant en heure murale de l'appareil.
DateTime? dateMuraleCulte(String? valeur) {
  if (valeur == null || valeur.trim().isEmpty) return null;
  final brut = valeur.trim().replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(brut);
  if (parsed == null) return null;
  final d = parsed.isUtc ? parsed.toUtc() : parsed;
  return DateTime.utc(d.year, d.month, d.day, d.hour, d.minute);
}

/// Maintenant en heure murale, même base que [dateMuraleCulte].
DateTime maintenantMural() {
  final n = DateTime.now();
  return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
}

String _deux(int valeur) => valeur.toString().padLeft(2, '0');

/// Heure murale, 09:00.
String heureCulte(DateTime? date) =>
    date == null ? '' : '${_deux(date.hour)}:${_deux(date.minute)}';

/// Date longue, Dimanche 21 décembre 2026.
String dateLongueCulte(DateTime? date) {
  if (date == null) return '';
  return '${_jours[date.weekday - 1]} ${date.day} '
      '${_mois[date.month - 1]} ${date.year}';
}

/// Date courte, 21/12/2026.
String dateCourteCulte(DateTime? date) =>
    date == null ? '' : '${_deux(date.day)}/${_deux(date.month)}/${date.year}';

/// Horaire début à fin, ou début seul sans fin réelle.
String horaireCulte(Culte culte) {
  final debut = dateMuraleCulte(culte.dateHeure);
  final fin = dateMuraleCulte(culte.dateHeureFin);
  if (debut == null) return '';
  if (fin == null) return heureCulte(debut);
  return '${heureCulte(debut)} à ${heureCulte(fin)}';
}

/// Durée réelle entre début et fin, 2 h, 1 h 30, 45 min.
String? dureeCulte(Culte culte) {
  final debut = dateMuraleCulte(culte.dateHeure);
  final fin = dateMuraleCulte(culte.dateHeureFin);
  if (debut == null || fin == null) return null;
  final minutes = fin.difference(debut).inMinutes;
  if (minutes <= 0) return null;
  return dureeMinutes(minutes);
}

String dureeMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final heures = minutes ~/ 60;
  final reste = minutes % 60;
  if (reste == 0) return '$heures h';
  return '$heures h ${_deux(reste)}';
}

/// Dirigeant réel. Repli modérateur des anciens cultes.
String? dirigeantCulte(Culte culte) {
  final dirigeant = culte.dirigeant?.trim() ?? '';
  if (dirigeant.isNotEmpty) return dirigeant;
  final moderateur = culte.moderateur?.trim() ?? '';
  return moderateur.isEmpty ? null : moderateur;
}

/// Programmation récurrente. Lecture tolérante des valeurs
/// serveur, repli type récurrent lié, sinon daté.
bool estRecurrentCulte(Culte culte) {
  final valeur = culte.programmation.trim().toLowerCase();
  if (valeur.isNotEmpty) {
    return valeur.contains('recurr') ||
        valeur.contains('récurr') ||
        valeur.contains('chaque') ||
        valeur.contains('hebdo');
  }
  return culte.culteTypeId != null;
}

String programmationCulte(Culte culte) =>
    estRecurrentCulte(culte) ? 'Récurrent, chaque semaine' : 'Daté';

String programmationCourteCulte(Culte culte) =>
    estRecurrentCulte(culte) ? 'Récurrent chaque semaine' : 'Daté';

String _normaliser(String? valeur) =>
    (valeur ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Raisons de conflit entre deux cultes. Chevauchement réel
/// et même lieu ou même responsable. Liste vide sans conflit.
List<String> raisonsConflitCulte(Culte a, Culte b) {
  if (a.id == b.id) return const [];
  final debutA = dateMuraleCulte(a.dateHeure);
  final debutB = dateMuraleCulte(b.dateHeure);
  if (debutA == null || debutB == null) return const [];
  final finA = dateMuraleCulte(a.dateHeureFin) ?? debutA;
  final finB = dateMuraleCulte(b.dateHeureFin) ?? debutB;
  final chevauche =
      debutA.isBefore(finB) && debutB.isBefore(finA) ||
      debutA.isAtSameMomentAs(debutB);
  if (!chevauche) return const [];
  final raisons = <String>[];
  final lieuA = _normaliser(a.lieu);
  if (lieuA.isNotEmpty && lieuA == _normaliser(b.lieu)) {
    raisons.add('Même lieu');
  }
  final dirigeantA = _normaliser(dirigeantCulte(a));
  if (dirigeantA.isNotEmpty && dirigeantA == _normaliser(dirigeantCulte(b))) {
    raisons.add('Même responsable');
  }
  return raisons;
}

/// Libellé lisible d'une raison de conflit serveur.
String raisonConflitLibelle(String raison) {
  return switch (raison.trim().toLowerCase()) {
    'chevauchement' => 'Chevauchement',
    'meme_lieu' => 'Même lieu',
    'meme_responsable' => 'Même responsable',
    _ => raison,
  };
}

/// Vrai si le culte entre en conflit avec un autre de la liste.
bool culteEnConflit(Culte culte, List<Culte> tous) =>
    tous.any((autre) => raisonsConflitCulte(culte, autre).isNotEmpty);

/// Badge date, jour et mois court, fond surface.
class BadgeDateCulte extends StatelessWidget {
  final DateTime? date;

  const BadgeDateCulte({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            date == null ? '' : '${date!.day}',
            style: MaquetteTokens.texte(
              taille: 16,
              poids: FontWeight.w800,
              couleur: PaletteEsc.bleu,
              hauteur: 1.1,
            ),
          ),
          Text(
            date == null ? '' : _moisCourts[date!.month - 1],
            style: MaquetteTokens.texte(
              taille: 11,
              poids: FontWeight.w700,
              couleur: PaletteEsc.texteSecondaire,
              hauteur: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte prochain culte. Bleu 1877F2, rayon 18, intérieur 16,
/// logo petit, nom du temple, étiquette, titre 20, détails,
/// pastilles translucides.
class CarteProchainCulte extends StatelessWidget {
  final Culte culte;
  final String nomTemple;
  final bool prochain;
  final VoidCallback onTap;

  const CarteProchainCulte({
    super.key,
    required this.culte,
    required this.nomTemple,
    required this.prochain,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final debut = dateMuraleCulte(culte.dateHeure);
    final duree = dureeCulte(culte);
    final dirigeant = dirigeantCulte(culte);
    final details = <String>[
      if (debut != null) dateLongueCulte(debut),
      if ((culte.theme ?? '').trim().isNotEmpty)
        'Thème, ${culte.theme!.trim()}',
      if ((culte.orateur ?? '').trim().isNotEmpty)
        'Orateur, ${culte.orateur!.trim()}',
      if (dirigeant != null) 'Dirigeant, $dirigeant',
    ];
    return Material(
      color: const Color(0xFF1877F2),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const MaquetteLogo(taille: 32, surBleu: true),
                  if (nomTemple.trim().isNotEmpty) ...[
                    const SizedBox(width: 9),
                    Expanded(
                      child: MaquetteNomUneLigne(
                        texte: nomTemple.trim(),
                        style: MaquetteTokens.texte(
                          taille: 15,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.blanc,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Text(
                prochain ? 'PROCHAIN CULTE' : 'DERNIER CULTE',
                style: MaquetteTokens.texte(
                  taille: 13,
                  poids: FontWeight.w700,
                  couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                culte.titre,
                style: MaquetteTokens.texte(
                  taille: 20,
                  poids: FontWeight.w800,
                  couleur: MaquetteTokens.blanc,
                  hauteur: 1.2,
                ),
              ),
              for (final detail in details) ...[
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: MaquetteTokens.texte(
                    taille: 14.5,
                    couleur: MaquetteTokens.blanc.withValues(alpha: 0.92),
                    hauteur: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (horaireCulte(culte).isNotEmpty)
                    MaquettePastilleCulte(
                      icone: 'clock',
                      texte: horaireCulte(culte),
                    ),
                  if (duree != null)
                    MaquettePastilleCulte(icone: 'clock', texte: duree),
                  MaquettePastilleCulte(
                    icone: 'calendar',
                    texte: programmationCourteCulte(culte),
                  ),
                  if ((culte.lieu ?? '').trim().isNotEmpty)
                    MaquettePastilleCulte(
                      icone: 'map-pin',
                      texte: culte.lieu!.trim(),
                    ),
                  const MaquettePastilleCulte(
                    icone: 'users',
                    texte: 'Présences ouvertes',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ligne programme. Badge jour mois, titre une ligne, horaire
/// lieu, programmation, conflit, thème, orateur, dirigeant ou
/// responsable absent orange, trois points facultatifs.
class LigneProgrammeCulte extends StatelessWidget {
  final Culte culte;
  final bool conflit;
  final bool separateur;
  final VoidCallback onTap;
  final VoidCallback? onPoints;

  const LigneProgrammeCulte({
    super.key,
    required this.culte,
    required this.conflit,
    required this.separateur,
    required this.onTap,
    this.onPoints,
  });

  @override
  Widget build(BuildContext context) {
    final dirigeant = dirigeantCulte(culte);
    final lignes = <Widget>[
      _sousLigne(
        [
          horaireCulte(culte),
          if ((culte.lieu ?? '').trim().isNotEmpty) culte.lieu!.trim(),
        ].where((e) => e.isNotEmpty).join(', '),
      ),
      _sousLigne(programmationCourteCulte(culte)),
      if (conflit) _sousLigne('Conflit', couleur: couleurConflit, gras: true),
      if ((culte.theme ?? '').trim().isNotEmpty)
        _sousLigne('Thème, ${culte.theme!.trim()}'),
      if ((culte.orateur ?? '').trim().isNotEmpty)
        _sousLigne('Orateur, ${culte.orateur!.trim()}'),
      if (dirigeant != null)
        _sousLigne('Dirigeant, $dirigeant')
      else
        _sousLigne('Responsable absent', couleur: couleurAbsent, gras: true),
    ];
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 8, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BadgeDateCulte(date: dateMuraleCulte(culte.dateHeure)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MaquetteNomUneLigne(
                          texte: culte.titre,
                          style: MaquetteTokens.texte(
                            taille: 15.5,
                            poids: FontWeight.w600,
                            hauteur: 1.28,
                          ),
                        ),
                        const SizedBox(height: 2),
                        ...lignes,
                      ],
                    ),
                  ),
                  if (onPoints != null)
                    IconButton(
                      tooltip: 'Plus d’actions',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: const IconeLucide(
                        nom: 'more-horizontal',
                        taille: 22,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                      onPressed: onPoints,
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  Widget _sousLigne(String texte, {Color? couleur, bool gras = false}) {
    if (texte.isEmpty) return const SizedBox.shrink();
    return Text(
      texte,
      maxLines: 2,
      softWrap: true,
      overflow: TextOverflow.ellipsis,
      style: MaquetteTokens.texte(
        taille: 13,
        poids: gras ? FontWeight.w700 : FontWeight.w400,
        couleur: couleur ?? PaletteEsc.texteSecondaire,
        hauteur: 1.35,
      ),
    );
  }
}

/// Ligne journée. Badge date, titre, horaire lieu dirigeant,
/// conflit en 92400E.
class LigneJourneeCulte extends StatelessWidget {
  final Culte culte;
  final bool conflit;
  final bool separateur;
  final VoidCallback onTap;

  const LigneJourneeCulte({
    super.key,
    required this.culte,
    required this.conflit,
    required this.separateur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dirigeant = dirigeantCulte(culte);
    final sousTitre = [
      horaireCulte(culte),
      if ((culte.lieu ?? '').trim().isNotEmpty) culte.lieu!.trim(),
      if (dirigeant != null) dirigeant,
    ].where((e) => e.isNotEmpty).join(', ');
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BadgeDateCulte(date: dateMuraleCulte(culte.dateHeure)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MaquetteNomUneLigne(
                          texte: culte.titre,
                          style: MaquetteTokens.texte(
                            taille: 15.5,
                            poids: FontWeight.w600,
                            hauteur: 1.28,
                          ),
                        ),
                        if (sousTitre.isNotEmpty)
                          Text(
                            sousTitre,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 13,
                              couleur: PaletteEsc.texteSecondaire,
                              hauteur: 1.35,
                            ),
                          ),
                        if (conflit)
                          Text(
                            'Conflit',
                            style: MaquetteTokens.texte(
                              taille: 13,
                              poids: FontWeight.w700,
                              couleur: couleurConflit,
                              hauteur: 1.35,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

/// Alerte conflit, fond FEF3C7, texte 92400E.
class AlerteConflitCulte extends StatelessWidget {
  final List<String> lignes;

  const AlerteConflitCulte({super.key, required this.lignes});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: fondConflit,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconeLucide(
            nom: 'circle-alert',
            taille: 20,
            couleur: couleurConflit,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Conflit',
                  style: MaquetteTokens.texte(
                    taille: 15,
                    poids: FontWeight.w700,
                    couleur: couleurConflit,
                  ),
                ),
                for (final ligne in lignes)
                  Text(
                    ligne,
                    style: MaquetteTokens.texte(
                      taille: 13.5,
                      couleur: couleurConflit,
                      hauteur: 1.4,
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

/// Ligne détail, libellé gris, valeur encre, une ligne.
class LigneDetailCulte extends StatelessWidget {
  final String libelle;
  final String valeur;
  final Color? couleurValeur;
  final bool separateur;

  const LigneDetailCulte({
    super.key,
    required this.libelle,
    required this.valeur,
    this.couleurValeur,
    this.separateur = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 118,
                child: Text(
                  libelle,
                  style: MaquetteTokens.texte(
                    taille: 14,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  valeur,
                  style: MaquetteTokens.texte(
                    taille: 15,
                    poids:
                        couleurValeur == null
                            ? FontWeight.w500
                            : FontWeight.w700,
                    couleur: couleurValeur ?? PaletteEsc.texte,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

/// Interrupteur présence 52 par 32, bleu actif.
class InterrupteurPresence extends StatelessWidget {
  final bool actif;
  final bool enabled;
  final String libelle;
  final VoidCallback? onTap;

  const InterrupteurPresence({
    super.key,
    required this.actif,
    required this.enabled,
    required this.libelle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: actif,
      enabled: enabled,
      label: libelle,
      child: Tooltip(
        message: libelle,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: enabled ? onTap : null,
            child: Container(
              width: 52,
              height: 44,
              alignment: Alignment.center,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 52,
                height: 32,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: actif ? PaletteEsc.bleu : PaletteEsc.boutonSecondaire,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 160),
                  alignment:
                      actif ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.blanc,
                      shape: BoxShape.circle,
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

/// Champ direct du formulaire, fond surface, libellé dessus.
class ChampCulteMaquette extends StatelessWidget {
  final String libelle;
  final TextEditingController? controller;
  final String? valeur;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  const ChampCulteMaquette({
    super.key,
    required this.libelle,
    this.controller,
    this.valeur,
    this.onTap,
    this.onChanged,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.sentences,
  });

  @override
  Widget build(BuildContext context) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child:
                controller != null
                    ? TextField(
                      controller: controller,
                      onChanged: onChanged,
                      keyboardType: keyboardType,
                      textCapitalization: textCapitalization,
                      style: MaquetteTokens.texte(taille: 15.5),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    )
                    : Text(
                      valeur ?? '',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(taille: 15.5),
                    ),
          ),
          if (onTap != null)
            const IconeLucide(
              nom: 'chevron-down',
              taille: 20,
              couleur: PaletteEsc.texteSecondaire,
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            libelle,
            style: MaquetteTokens.texte(
              taille: 13,
              poids: FontWeight.w700,
              couleur: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 7),
          if (onTap == null)
            contenu
          else
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: onTap, child: contenu),
            ),
        ],
      ),
    );
  }
}
