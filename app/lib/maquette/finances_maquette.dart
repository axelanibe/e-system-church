import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/corrections.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/membres_esc.dart';
import 'membres_maquette.dart';

/// Composants Finances de la maquette validée.
/// Qui gère réel, bouton dépense compact aligné à droite.

class _DonneesResponsableFinances {
  final Departement? departement;
  final List<Member> membres;

  const _DonneesResponsableFinances({
    required this.departement,
    required this.membres,
  });
}

/// Qui gère les finances. Responsable du département financier,
/// nommé, remplacé, révoqué, historique réel.
class QuiGereFinancesMaquette extends StatefulWidget {
  final List<Departement>? departementsInitiaux;
  final List<Member>? membresInitiaux;

  const QuiGereFinancesMaquette({
    super.key,
    this.departementsInitiaux,
    this.membresInitiaux,
  });

  @override
  State<QuiGereFinancesMaquette> createState() =>
      _QuiGereFinancesMaquetteState();
}

class _QuiGereFinancesMaquetteState extends State<QuiGereFinancesMaquette> {
  late Future<_DonneesResponsableFinances> _future;
  _DonneesResponsableFinances? _initiales;

  @override
  void initState() {
    super.initState();
    final departements = widget.departementsInitiaux;
    final membres = widget.membresInitiaux;
    if (departements != null && membres != null) {
      _initiales = _depuis(departements, membres);
      _future = Future.value(_initiales);
    } else {
      _future = _charger();
    }
  }

  _DonneesResponsableFinances _depuis(
    List<Departement> departements,
    List<Member> membres,
  ) {
    Departement? financier;
    for (final departement in departements) {
      if (departement.nom.trim().toLowerCase() == 'département financier') {
        financier = departement;
        break;
      }
    }
    financier ??=
        departements
            .where((d) => d.nom.toLowerCase().contains('financier'))
            .firstOrNull;
    return _DonneesResponsableFinances(
      departement: financier,
      membres: membres,
    );
  }

  Future<_DonneesResponsableFinances> _charger() async {
    final api = context.read<AppState>().api;
    final resultats = await Future.wait<dynamic>([
      api.getDepartements(),
      api.getMembers(),
    ]);
    return _depuis(
      resultats[0] as List<Departement>,
      (resultats[1] as MemberPage).membres,
    );
  }

  void _rafraichir() => setState(() {
    _initiales = null;
    _future = _charger();
  });

  Future<void> _nommer(_DonneesResponsableFinances donnees) async {
    final actuel = donnees.departement?.responsableMemberId;
    final candidats =
        donnees.membres.where((m) => m.id != actuel).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: actuel == null ? 'Nommer un responsable' : 'Remplacer',
      membres: candidats,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    try {
      final api = context.read<AppState>().api;
      final departement = donnees.departement;
      if (departement == null) {
        await api.createDepartement(
          nom: 'Département financier',
          responsableMemberId: membre.id,
        );
      } else {
        await api.updateDepartement(
          departement.id,
          nom: departement.nom,
          responsableMemberId: membre.id,
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Responsable nommé.');
      _rafraichir();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquer(_DonneesResponsableFinances donnees) async {
    final departement = donnees.departement;
    if (departement == null) return;
    try {
      await context.read<AppState>().api.updateDepartement(
        departement.id,
        nom: departement.nom,
        effacerResponsable: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable révoqué.');
      _rafraichir();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final initiales = _initiales;
    if (initiales != null) {
      final responsableId = initiales.departement?.responsableMemberId;
      final responsable =
          initiales.membres.where((m) => m.id == responsableId).firstOrNull;
      return QuiGereMaquette(
        entiteNom: 'Département financier',
        responsableNom: responsable?.fullName,
        roleLibelle: 'Responsable, Caisse, Dépenses, Rapports',
        peutGerer: state.canManageMembers && !state.lectureSeule,
        onNommer: () => _nommer(initiales),
        onRemplacer: () => _nommer(initiales),
        onRevoquer: () => _revoquer(initiales),
        onHistorique:
            initiales.departement == null
                ? null
                : () => ouvrirHistoriqueCorrection(
                  context,
                  entite: EntiteCorrection.departement,
                  id: initiales.departement!.id,
                  titre: 'Historique, Département financier',
                ),
      );
    }
    return FutureBuilder<_DonneesResponsableFinances>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // Titre déjà là, aucun saut quand le responsable arrive.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
                child: Text(
                  'Qui gère',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.17,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              Container(
                height: 68,
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ],
          );
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _rafraichir,
          );
        }
        final donnees = snapshot.data!;
        final responsableId = donnees.departement?.responsableMemberId;
        final responsable =
            donnees.membres.where((m) => m.id == responsableId).firstOrNull;
        return QuiGereMaquette(
          entiteNom: 'Département financier',
          responsableNom: responsable?.fullName,
          roleLibelle: 'Responsable, Caisse, Dépenses, Rapports',
          peutGerer: state.canManageMembers && !state.lectureSeule,
          onNommer: () => _nommer(donnees),
          onRemplacer: () => _nommer(donnees),
          onRevoquer: () => _revoquer(donnees),
          onHistorique:
              donnees.departement == null
                  ? null
                  : () => ouvrirHistoriqueCorrection(
                    context,
                    entite: EntiteCorrection.departement,
                    id: donnees.departement!.id,
                    titre: 'Historique, Département financier',
                  ),
        );
      },
    );
  }
}

/// Nouvelle dépense, pilule compacte 186 sur 44, alignée à droite.
class BoutonNouvelleDepenseMaquette extends StatelessWidget {
  final VoidCallback? onPressed;

  const BoutonNouvelleDepenseMaquette({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Semantics(
        button: true,
        label: 'Nouvelle dépense',
        child: Material(
          color: PaletteEsc.bleu,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: const SizedBox(
              width: 186,
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconeLucide(
                    nom: 'plus',
                    taille: 20,
                    couleur: PaletteEsc.blanc,
                  ),
                  SizedBox(width: 7),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Nouvelle dépense',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.blanc,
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
    );
  }
}

/// Carte blanche de valeurs, titre 16, lignes 14,5, intérieur 16.
/// Caisse, Dépenses et résumé Historique de la maquette.
class CarteValeursFinancesMaquette extends StatelessWidget {
  final String titre;
  final List<(String, String)> lignes;
  final Widget? action;

  const CarteValeursFinancesMaquette({
    super.key,
    required this.titre,
    required this.lignes,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.fromLTRB(16, titre.isEmpty ? 8 : 14, 16, 4),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Titre vide, aucun doublon avec l'onglet déjà choisi.
          if (titre.isNotEmpty || action != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    titre,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          for (var i = 0; i < lignes.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border:
                    i < lignes.length - 1
                        ? const Border(
                          bottom: BorderSide(color: PaletteEsc.ligne),
                        )
                        : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lignes[i].$1,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.5,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    lignes[i].$2,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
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

/// Quatre groupes Dépenses de la maquette, sommes réelles des
/// dix catégories comptables, aucun montant inventé.
List<(String, int)> groupesDepensesMaquette(
  Iterable<({String? code, int montant})> lignes,
) {
  var temple = 0;
  var social = 0;
  var transport = 0;
  var materiel = 0;
  for (final ligne in lignes) {
    switch (ligne.code) {
      case '08':
        social += ligne.montant;
      case '07':
        transport += ligne.montant;
      case '05':
      case '06':
        materiel += ligne.montant;
      default:
        temple += ligne.montant;
    }
  }
  return [
    ('Charges du temple', temple),
    ('Action sociale', social),
    ('Transport et visites', transport),
    ('Matériel Écodim et jeunesse', materiel),
  ];
}
