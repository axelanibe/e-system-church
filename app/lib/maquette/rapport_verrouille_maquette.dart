import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../utils/modeles_financiers.dart';
import '../utils/villes_pays.dart';

/// Modèle de rapport verrouillé par le pays d'inscription.
///
/// Un seul modèle, aucun choix, aucun menu. Le pays stocké à
/// l'inscription décide, comme la maquette exacte. Le libellé
/// Verrouillé reste visible.
class RapportVerrouilleMaquette extends StatelessWidget {
  /// Code ISO du pays d'inscription stocké, par exemple CI.
  final String? paysIso;

  /// Modèle stocké serveur, repli si une ancienne réponse a
  /// perdu le pays. Pays connu reste prioritaire.
  final String? modeleCode;

  /// Exercice choisi dans Rapports, pour le décompte de dépôt.
  final int? exercice;

  /// Jour courant injectable pour les tests du décompte.
  final DateTime? aujourdHui;

  /// Rapport marqué déposé, décompte arrêté.
  final bool rapportDepose;

  /// Date de dépôt AAAA-MM-JJ, affichée quand déposé.
  final String? deposeLe;

  const RapportVerrouilleMaquette({
    super.key,
    required this.paysIso,
    this.modeleCode,
    this.exercice,
    this.aujourdHui,
    this.rapportDepose = false,
    this.deposeLe,
  });

  /// Code du seul modèle permis pour ce pays.
  static String codeModelePourPays(String? paysIso, [String? modeleCode]) {
    final iso = (paysIso ?? '').trim().toUpperCase();
    // Pays connu prioritaire, même générique. Un modèle stocké
    // périmé, SYCEBNL hors UEMOA par exemple, ne revient jamais.
    if (iso.isNotEmpty) return modeleFinancierPropose(iso);
    final stocke = (modeleCode ?? '').trim();
    return modelesFinanciers.any((m) => m.code == stocke)
        ? stocke
        : 'generique';
  }

  static const _mois = [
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

  /// Décompte seul, date et jours. Null sans date déterministe.
  String? _decompte(ModeleFinancier modele, String iso) {
    final echeance = modele.echeanceDepot(
      exercice ?? DateTime.now().year,
      paysIso: iso,
    );
    if (echeance == null) return null;
    final jour = aujourdHui ?? DateTime.now();
    final aujourdhui = DateTime(jour.year, jour.month, jour.day);
    final jours = echeance.difference(aujourdhui).inDays;
    final date =
        '${echeance.day} ${_mois[echeance.month - 1]} ${echeance.year}';
    if (jours > 1) return 'Dépôt avant $date · $jours jours';
    if (jours == 1) return 'Dépôt avant $date · 1 jour';
    if (jours == 0) return 'Dépôt aujourd’hui, $date';
    final retard = -jours;
    return 'Échéance $date · échue depuis $retard ${retard == 1 ? 'jour' : 'jours'}';
  }

  String _libelleDepose() {
    final brut = (deposeLe ?? '').trim();
    final date = DateTime.tryParse(brut);
    if (date == null) return 'Rapport déposé';
    return 'Rapport déposé le ${date.day} ${_mois[date.month - 1]} ${date.year}';
  }

  static String nomPays(String? paysIso) {
    return switch ((paysIso ?? '').trim().toUpperCase()) {
      'CI' => 'Côte d’Ivoire',
      'CA' => 'Canada',
      'FR' => 'France',
      'GB' => 'Royaume-Uni',
      'US' => 'États-Unis',
      'SN' => 'Sénégal',
      'ML' => 'Mali',
      'BF' => 'Burkina Faso',
      'NE' => 'Niger',
      'TG' => 'Togo',
      'BJ' => 'Bénin',
      'GW' => 'Guinée-Bissau',
      _ => 'Pays d’inscription',
    };
  }

  @override
  Widget build(BuildContext context) {
    final code = codeModelePourPays(paysIso, modeleCode);
    final modele = modeleFinancierParCode(code);
    final iso =
        (paysIso ?? '').trim().isEmpty
            ? modele.paysIso
            : (paysIso ?? '').trim().toUpperCase();
    final titre = code == 'sycebnl' ? '${nomPays(iso)}, SYCEBNL' : modele.titre;
    final decompte = rapportDepose ? _libelleDepose() : _decompte(modele, iso);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
          child: Text(
            'Modèle de rapport',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    drapeauPays(iso).isEmpty ? '🏳' : drapeauPays(iso),
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        titre,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    if (decompte != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          decompte,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.bleuFonce,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: PaletteEsc.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconeLucide(
                      nom: 'lock',
                      taille: 14,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Verrouillé',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bouton direct Rapport déposé, annulation si erreur.
class BoutonRapportDepose extends StatelessWidget {
  final bool depose;
  final bool enCours;
  final VoidCallback onDepose;
  final VoidCallback onAnnuler;
  const BoutonRapportDepose({
    super.key,
    required this.depose,
    required this.enCours,
    required this.onDepose,
    required this.onAnnuler,
  });

  @override
  Widget build(BuildContext context) {
    if (depose) {
      return OutlinedButton(
        onPressed: enCours ? null : onAnnuler,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 52),
          foregroundColor: PaletteEsc.bleu,
        ),
        child: const Text('Annuler le dépôt'),
      );
    }
    return FilledButton(
      onPressed: enCours ? null : onDepose,
      style: FilledButton.styleFrom(
        backgroundColor: PaletteEsc.bleu,
        foregroundColor: PaletteEsc.blanc,
        minimumSize: const Size(44, 52),
      ),
      child: Text(enCours ? 'Enregistrement' : 'Rapport déposé'),
    );
  }
}
