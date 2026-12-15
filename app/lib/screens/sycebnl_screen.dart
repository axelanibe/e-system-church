import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/finances.dart';
import '../models/gouvernance.dart';
import '../models/sycebnl.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/finances_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../utils/sycebnl_excel.dart';
import 'depot_sycebnl_screen.dart';
import 'finances_screen.dart';
import 'registres_sycebnl_screen.dart';

/// Ancien écran États financiers SYCEBNL, lot 4. Débranché, il
/// redirige vers la section Comptabilité SYCEBNL des finances
/// unifiées.
class SycebnlScreen extends StatelessWidget {
  const SycebnlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FinancesScreen(sectionInitiale: 3, afficheRetour: true);
  }
}

/// Rapports SYCEBNL, maquette. Modèle pays verrouillé,
/// états réels chargés, détail au toucher, impression réelle.
class ContenuSycebnl extends StatefulWidget {
  final List<Widget> enfantsApres;
  const ContenuSycebnl({super.key, this.enfantsApres = const []});

  @override
  State<ContenuSycebnl> createState() => _ContenuSycebnlState();
}

class _ContenuSycebnlState extends State<ContenuSycebnl> {
  final _anneeController = TextEditingController(
    text: '${DateTime.now().year}',
  );
  bool _chargement = true;
  EtatsSycebnl? _etats;
  RapportFinancier? _rapport;
  RapportPlanComptable? _plan;
  List<BienPatrimoine> _biens = const [];
  int _nombreRecus = 0;
  int _nombreFactures = 0;
  String? _erreur;
  final _detailsVisibles = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generer());
  }

  @override
  void dispose() {
    _anneeController.dispose();
    super.dispose();
  }

  int get _annee =>
      int.tryParse(_anneeController.text.trim()) ?? DateTime.now().year;

  Future<void> _generer() async {
    final annee = _annee;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final etats = await api.getDonneesSycebnl(annee: annee);
      RapportFinancier? rapport;
      RapportPlanComptable? plan;
      var biens = const <BienPatrimoine>[];
      var nombreRecus = 0;
      var nombreFactures = 0;
      try {
        rapport = await api.getRapportFinancier(annee: annee);
      } catch (_) {}
      try {
        plan = await api.getRapportPlanComptable(annee: annee);
      } catch (_) {}
      try {
        biens = await api.getBiensPatrimoine();
      } catch (_) {}
      try {
        final page = await api.getContributions(status: 'confirme');
        nombreRecus = page.totaux.entries
            .where((e) => e.key != 'depense')
            .fold<int>(0, (total, e) => total + e.value.nombre);
      } catch (_) {}
      try {
        nombreFactures = (await api.getFacturesAbonnement()).length;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _etats = etats;
        _rapport = rapport;
        _plan = plan;
        _biens = biens;
        _nombreRecus = nombreRecus;
        _nombreFactures = nombreFactures;
        _detailsVisibles.clear();
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = e.toString();
      });
    }
  }

  Future<void> _imprimer(String etat, String titre) async {
    final annee = _annee;
    try {
      final bytes = await context.read<AppState>().api.exporterSycebnlPdf(
        etat: etat,
        annee: annee,
      );
      final nom = 'sycebnl-$etat-$annee.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: nom, mimeType: 'application/pdf'),
          ],
          subject: '$titre SYCEBNL $annee',
        ),
      );
      if (mounted) showSuccess(context, 'Export PDF partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _exporterExcel() async {
    final etats = _etats;
    if (etats == null) return;
    final annee = _annee;
    final bytes = construireClasseurSycebnl(etats);
    final nom = 'sycebnl-$annee.xlsx';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: nom,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'États financiers SYCEBNL $annee',
      ),
    );
    if (mounted) showSuccess(context, 'Export Excel partagé.');
  }

  Future<void> _ouvrir(Widget ecran) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (context) => Theme(
              data: AppTheme.themeAdmin(Theme.of(context)),
              child: ecran,
            ),
      ),
    );
  }

  Widget _etat({
    required String id,
    required String titre,
    required String sousTitre,
    required List<(String, String)> resume,
    required List<(String, String)> detail,
  }) {
    final visible = _detailsVisibles.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreSectionMaquette(titre: titre, haut: 8),
        ListeMaquette(
          enfants: [
            for (var i = 0; i < resume.length; i++)
              LigneMaquette(
                titre: resume[i].$1,
                valeur: resume[i].$2,
                separateur: i < resume.length - 1 || visible,
              ),
            if (visible)
              for (var i = 0; i < detail.length; i++)
                LigneMaquette(
                  titre: detail[i].$1,
                  valeur: detail[i].$2.isEmpty ? null : detail[i].$2,
                  separateur: i < detail.length - 1,
                ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: BoutonSecondaireEsc(
                label: visible ? 'Masquer' : 'Voir',
                onPressed: () {
                  setState(() {
                    if (visible) {
                      _detailsVisibles.remove(id);
                    } else {
                      _detailsVisibles.add(id);
                    }
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: BoutonSecondaireEsc(
                label: 'Imprimer',
                onPressed: () => _imprimer(id, titre),
              ),
            ),
          ],
        ),
      ],
    );
  }

  int _totalType(String type) {
    var total = 0;
    for (final ligne in _rapport?.parMois ?? const []) {
      if (ligne['type'] == type) {
        total += (ligne['total_fcfa'] as num?)?.toInt() ?? 0;
      }
    }
    return total;
  }

  Widget _titreRapport(String titre) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
      child: Text(
        titre,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.bleuFonce,
        ),
      ),
    );
  }

  Widget _ligneRapport(String libelle, String valeur, bool separateur) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border:
            separateur
                ? const Border(bottom: BorderSide(color: PaletteEsc.ligne))
                : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            valeur,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ],
      ),
    );
  }

  Widget _feuilleRapport(BuildContext context) {
    final state = context.watch<AppState>();
    final eglise = state.church;
    final devise = state.devise;
    final donsAppels = _totalType('don') + _totalType('appel_fonds');
    final recettes = [
      ('Dîmes', _totalType('dime')),
      ('Offrandes', _totalType('offrande')),
      ('Dons et appels de fonds', donsAppels),
      ('Cotisations', _totalType('cotisation')),
    ];
    final totalRecettes = recettes.fold<int>(0, (t, l) => t + l.$2);
    final depenses = groupesDepensesMaquette(
      (_plan?.parCategories ?? const []).map(
        (ligne) => (code: ligne.categorieCode, montant: ligne.reelFcfa),
      ),
    );
    final totalDepenses = depenses.fold<int>(0, (t, l) => t + l.$2);
    final equipements =
        _biens.where((bien) => bien.categorie == 'equipement').toList();
    final valeurEquipements = equipements.fold<int>(
      0,
      (total, bien) => total + (bien.valeurFcfa ?? 0),
    );
    final pays = RapportVerrouilleMaquette.nomPays(eglise?.paysIso);
    final sousTitre = [
      if ((eglise?.nomTemple ?? '').trim().isNotEmpty) eglise!.nomTemple!,
      if ((eglise?.commune ?? '').trim().isNotEmpty) eglise!.commune!,
      pays,
    ].join(', ');
    final sycebnl =
        RapportVerrouilleMaquette.codeModelePourPays(eglise?.paysIso) ==
        'sycebnl';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 14),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: PaletteEsc.bleu, width: 2),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleuProfond,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child:
                      (eglise?.logoUrl ?? '').trim().isEmpty
                          ? Center(
                            child: Text(
                              eglise?.initiales ?? '',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: PaletteEsc.blanc,
                              ),
                            ),
                          )
                          : Image.network(
                            eglise!.logoUrl!,
                            fit: BoxFit.cover,
                            errorBuilder:
                                (_, _, _) => Center(
                                  child: Text(
                                    eglise.initiales,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: PaletteEsc.blanc,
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
                          eglise?.name ?? '',
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                      Text(
                        sousTitre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            sycebnl ? 'Rapport financier, SYCEBNL' : 'Rapport financier',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          Text(
            'Exercice $_annee',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          _titreRapport('Recettes'),
          for (var i = 0; i < recettes.length; i++)
            _ligneRapport(
              recettes[i].$1,
              formatMontant(recettes[i].$2, devise),
              true,
            ),
          _ligneRapport(
            'Total recettes',
            formatMontant(totalRecettes, devise),
            false,
          ),
          _titreRapport('Dépenses'),
          for (var i = 0; i < depenses.length; i++)
            _ligneRapport(
              depenses[i].$1,
              formatMontant(depenses[i].$2, devise),
              true,
            ),
          _ligneRapport(
            'Total dépenses',
            formatMontant(totalDepenses, devise),
            false,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: PaletteEsc.bleuPale,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Solde',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleuFonce,
                    ),
                  ),
                ),
                Text(
                  formatMontant(totalRecettes - totalDepenses, devise),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleuFonce,
                  ),
                ),
              ],
            ),
          ),
          _titreRapport('Inventaire'),
          _ligneRapport('Équipements', '${equipements.length}', true),
          _ligneRapport(
            'Valeur estimée',
            formatMontant(valeurEquipements, devise),
            false,
          ),
          _titreRapport('Pièces'),
          _ligneRapport('Reçus', '$_nombreRecus', true),
          _ligneRapport('Factures', '$_nombreFactures', true),
          _ligneRapport('Relevés', '—', false),
          _titreRapport(pays),
          _ligneRapport(
            sycebnl ? 'États SYCEBNL' : 'Rapport',
            _etats == null ? '—' : 'Prêts',
            false,
          ),
          if (sycebnl) ...[
            const SizedBox(height: 10),
            const Text(
              'Source, SYCEBNL, référentiel OHADA des entités à but non '
              'lucratif. Vérifié le 13 décembre 2026.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final etats = _etats;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        Builder(
          builder: (context) {
            final eglise = context.watch<AppState>().church;
            return RapportVerrouilleMaquette(paysIso: eglise?.paysIso);
          },
        ),
        if (etats != null) _feuilleRapport(context),
        const TitreSectionMaquette(titre: 'Dépôt et registres', haut: 8),
        LigneValeurEsc(
          icone: 'send',
          titre: 'Dépôt SYCEBNL',
          onTap: () => _ouvrir(const DepotSycebnlScreen()),
        ),
        LigneValeurEsc(
          icone: 'file-text',
          titre: 'Registres SYCEBNL',
          separateur: false,
          onTap: () => _ouvrir(const RegistresSycebnlScreen()),
        ),
        const TitreSectionMaquette(titre: 'États financiers', haut: 8),
        TextField(
          controller: _anneeController,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(labelText: 'Année'),
          onSubmitted: (_) => _generer(),
          onChanged: (v) {
            if (v.trim().length == 4) _generer();
          },
        ),
        if (_chargement) const AppLoading(),
        if (_erreur != null) AppError(message: _erreur!, onRetry: _generer),
        if (etats != null) ...[
          const TitreSectionMaquette(titre: 'États', haut: 8),
          BoutonSecondaireEsc(
            label: 'Exporter en Excel',
            onPressed: _exporterExcel,
          ),
          _etat(
            id: 'bilan',
            titre: 'Bilan',
            sousTitre:
                'L’actif et le passif de votre église à la clôture '
                'de l’exercice.',
            resume: [
              ('Total de l’actif', formatFcfa(etats.totalActif)),
              ('Total du passif', formatFcfa(etats.totalPassif)),
            ],
            detail: [
              ('Actif immobilisé', formatFcfa(etats.actifImmobilise)),
              ('Actif circulant', formatFcfa(etats.actifCirculant)),
              ('Trésorerie actif', formatFcfa(etats.tresorerieActif)),
              ('Fonds propres', formatFcfa(etats.fondsPropres)),
              ('Dettes', formatFcfa(etats.dettes)),
              ('Trésorerie passif', formatFcfa(etats.tresoreriePassif)),
            ],
          ),
          _etat(
            id: 'compte_resultat',
            titre: 'Compte de résultat',
            sousTitre:
                'Les produits et les charges de l’exercice, et le '
                'résultat qui en découle.',
            resume: [
              ('Total des produits', formatFcfa(etats.totalProduits)),
              ('Total des charges', formatFcfa(etats.totalCharges)),
              ('Résultat de l’exercice', formatFcfa(etats.resultatExercice)),
            ],
            detail: [
              (
                'Produits d’exploitation',
                formatFcfa(etats.produitsExploitation),
              ),
              ('Charges d’exploitation', formatFcfa(etats.chargesExploitation)),
              ('Produits financiers', formatFcfa(etats.produitsFinanciers)),
              ('Charges financières', formatFcfa(etats.chargesFinancieres)),
              ('Résultat net', formatFcfa(etats.resultatExercice)),
            ],
          ),
          _etat(
            id: 'flux',
            titre: 'Tableau des flux de trésorerie',
            sousTitre:
                'Les entrées et les sorties de trésorerie de '
                'l’exercice.',
            resume: [
              (
                'Flux des activités opérationnelles',
                formatFcfa(etats.fluxOperationnelles),
              ),
              (
                'Flux des activités d’investissement',
                formatFcfa(etats.fluxInvestissement),
              ),
              (
                'Flux des activités de financement',
                formatFcfa(etats.fluxFinancement),
              ),
              (
                'Variation de trésorerie',
                formatFcfa(etats.variationTresorerie),
              ),
            ],
            detail: [
              (
                'Trésorerie à l’ouverture',
                formatFcfa(etats.tresorerieOuverture),
              ),
              ('Trésorerie à la clôture', formatFcfa(etats.tresorerieCloture)),
            ],
          ),
          _etat(
            id: 'notes',
            titre: 'Notes annexes',
            sousTitre:
                'Les informations qui complètent et expliquent les '
                'trois autres états.',
            resume: [
              ('Notes rédigées', '${etats.notesRedigees}'),
              ('Montants rattachés', formatFcfa(etats.montantsRattaches)),
            ],
            detail: [('Aucune note', '')],
          ),
        ],
        ...widget.enfantsApres,
      ],
    );
  }
}
