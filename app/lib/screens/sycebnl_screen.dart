import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/depot_sycebnl.dart';
import '../models/finances.dart';
import '../models/gouvernance.dart';
import '../models/sycebnl.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/logo_eglise.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/finances_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/lot4_esc.dart';
import '../config/icones_lucide.dart';
import '../utils/modeles_financiers.dart';
import '../utils/sycebnl_excel.dart';
import 'depot_rapport_pays_screen.dart';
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

/// Rapports SYCEBNL compacts. Exercice en filtre, modèle pays
/// verrouillé en une ligne, avion papier flottant gardé.
class ContenuSycebnl extends StatefulWidget {
  final List<Widget> enfantsApres;
  const ContenuSycebnl({super.key, this.enfantsApres = const []});

  @override
  State<ContenuSycebnl> createState() => _ContenuSycebnlState();
}

class _ContenuSycebnlState extends State<ContenuSycebnl> {
  int _annee = DateTime.now().year;
  int? _mois;
  bool _chargement = false;
  List<int> _anneesReelles = [DateTime.now().year];
  EtatsSycebnl? _etats;
  RapportFinancier? _rapport;
  RapportPlanComptable? _plan;
  List<BienPatrimoine> _biens = const [];
  int _nombreRecus = 0;
  int _nombreFactures = 0;
  String? _erreur;
  SuiviDepotSycebnl? _suiviDepot;
  bool _depotEnCours = false;
  final _detailsVisibles = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generer());
  }

  List<int> get _annees => _anneesReelles;

  Future<void> _generer() async {
    final annee = _annee;
    setState(() {
      _erreur = null;
      _chargement = true;
    });
    try {
      final api = context.read<AppState>().api;
      final suiviFuture = api
          .getDepotSycebnl(annee: annee)
          .then((d) => d.suivi)
          .catchError((_) => null);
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
        // Exercices calendaires récents toujours ouvrables, même sans
        // contribution cette année-là. Les années plus anciennes
        // viennent des périodes réelles ci-dessous et restent gardées.
        final annees = <int>{
          DateTime.now().year - 2,
          DateTime.now().year - 1,
          DateTime.now().year,
          annee,
        };
        for (final periode in page.periodes) {
          final anneePeriode = int.tryParse(periode.substring(0, 4));
          if (anneePeriode != null) annees.add(anneePeriode);
        }
        for (final c in page.contributions) {
          final date = c.dateAffichee?.toLocal();
          if (date != null) annees.add(date.year);
        }
        _anneesReelles = annees.toList()..sort();
        nombreRecus = page.totaux.entries
            .where((e) => e.key != 'depense')
            .fold<int>(0, (total, e) => total + e.value.nombre);
      } catch (_) {}
      try {
        nombreFactures = (await api.getFacturesAbonnement()).length;
      } catch (_) {}
      final suiviDepot = await suiviFuture;
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _etats = etats;
        _rapport = rapport;
        _plan = plan;
        _biens = biens;
        _nombreRecus = nombreRecus;
        _nombreFactures = nombreFactures;
        _suiviDepot = suiviDepot;
        _detailsVisibles.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = e.toString();
      });
    }
  }

  Future<void> _exporterExcel() async {
    final etats = _etats;
    if (etats == null) return;
    final annee = _annee;
    final state = context.read<AppState>();
    final modele = modeleFinancierParCode(
      RapportVerrouilleMaquette.codeModelePourPays(
        state.church?.paysRapportIso,
        state.church?.modeleFinancier,
      ),
    );
    final bytes = construireClasseurSycebnl(
      etats,
      nomModele: modele.nomCourt,
      devise: state.devise,
    );
    final nom = '${modele.code}-$annee.xlsx';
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
        subject: 'États financiers ${modele.nomCourt} $annee',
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
    if (mounted) _generer();
  }

  String get _aujourdhui {
    final j = DateTime.now();
    return '${j.year}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
  }

  Future<void> _marquerRapportDepose() async {
    setState(() => _depotEnCours = true);
    try {
      await context.read<AppState>().api.updateDepotSycebnl(
        annee: _annee,
        statut: 'depose',
        dateDepot: _aujourdhui,
        reference: _suiviDepot?.reference,
      );
      if (mounted) showSuccess(context, 'Rapport déposé, décompte arrêté.');
      await _generer();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _depotEnCours = false);
    }
  }

  Future<void> _annulerRapportDepose() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Annuler le dépôt'),
            content: const Text('Le décompte reprendra pour cet exercice.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Garder'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Annuler le dépôt'),
              ),
            ],
          ),
    );
    if (ok != true || !mounted) return;
    setState(() => _depotEnCours = true);
    try {
      await context.read<AppState>().api.updateDepotSycebnl(
        annee: _annee,
        statut: 'a_preparer',
      );
      if (mounted) showSuccess(context, 'Dépôt annulé, décompte repris.');
      await _generer();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _depotEnCours = false);
    }
  }

  int _totalType(String type) {
    var total = 0;
    for (final ligne in _rapport?.parMois ?? const []) {
      final moisLigne = '${ligne['mois'] ?? ''}';
      final moisChoisi =
          _mois == null ? null : '$_annee-${_mois.toString().padLeft(2, '0')}';
      if (ligne['type'] == type &&
          (moisChoisi == null || moisLigne == moisChoisi)) {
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
    final depenses =
        _mois == null
            ? groupesDepensesMaquette(
              (_plan?.parCategories ?? const []).map(
                (ligne) => (code: ligne.categorieCode, montant: ligne.reelFcfa),
              ),
            )
            : [('Dépenses du mois', _totalType('depense'))];
    final totalDepenses = depenses.fold<int>(0, (t, l) => t + l.$2);
    final equipements =
        _biens.where((bien) => bien.categorie == 'equipement').toList();
    final valeurEquipements = equipements.fold<int>(
      0,
      (total, bien) => total + (bien.valeurFcfa ?? 0),
    );
    final modele = modeleFinancierParCode(
      RapportVerrouilleMaquette.codeModelePourPays(
        eglise?.paysRapportIso,
        eglise?.modeleFinancier,
      ),
    );
    final pays =
        modele.code == 'sycebnl'
            ? '${RapportVerrouilleMaquette.nomPays(eglise?.paysRapportIso)}, SYCEBNL'
            : modele.titre;
    final sousTitre = [
      if ((eglise?.nomTemple ?? '').trim().isNotEmpty) eglise!.nomTemple!,
      if ((eglise?.commune ?? '').trim().isNotEmpty) eglise!.commune!,
    ].join(', ');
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
                            resoudreUrlLogoEglise(
                              eglise!.logoUrl,
                              baseUrl: context.watch<AppState>().apiBaseUrl,
                            )!,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Exercice $_annee',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              const IconeLucide(
                nom: 'lock',
                taille: 16,
                couleur: PaletteEsc.bleu,
              ),
              const SizedBox(width: 5),
              Text(
                pays,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.bleuFonce,
                ),
              ),
            ],
          ),
          if (totalRecettes == 0 && totalDepenses == 0)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text(
                'Rien ici',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final etats = _etats;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 176),
          children: [
            SegmentsMaquette(
              libelles: [for (final a in _annees) '$a'],
              index: _annees.indexOf(_annee).clamp(0, _annees.length - 1),
              onChanged: (i) {
                setState(() => _annee = _annees[i]);
                _generer();
              },
            ),
            const SizedBox(height: 8),
            SegmentsMaquette(
              libelles: const [
                'Tous',
                'Jan',
                'Fév',
                'Mar',
                'Avr',
                'Mai',
                'Juin',
                'Juil',
                'Août',
                'Sep',
                'Oct',
                'Nov',
                'Déc',
              ],
              rangees: const [7, 6],
              index: _mois ?? 0,
              onChanged: (i) => setState(() => _mois = i == 0 ? null : i),
            ),
            if (_chargement) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(minHeight: 3),
            ],
            RapportVerrouilleMaquette(
              paysIso: context.watch<AppState>().church?.paysRapportIso,
              modeleCode: context.watch<AppState>().church?.modeleFinancier,
              exercice: _annee,
              rapportDepose: _suiviDepot?.estDepose ?? false,
              deposeLe: _suiviDepot?.dateDepot,
            ),
            const SizedBox(height: 12),
            BoutonRapportDepose(
              depose: _suiviDepot?.estDepose ?? false,
              enCours: _depotEnCours,
              onDepose: _marquerRapportDepose,
              onAnnuler: _annulerRapportDepose,
            ),
            const SizedBox(height: 12),
            if (_erreur != null) AppError(message: _erreur!, onRetry: _generer),
            if (etats != null) _feuilleRapport(context),
            const TitreSectionMaquette(titre: 'Dépôt et registres', haut: 8),
            Builder(
              builder: (context) {
                final eglise = context.watch<AppState>().church;
                final modele = modeleFinancierParCode(
                  RapportVerrouilleMaquette.codeModelePourPays(
                    eglise?.paysRapportIso,
                    eglise?.modeleFinancier,
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LigneValeurEsc(
                      icone: 'scroll-text',
                      titre: 'Dépôt ${modele.nomCourt}',
                      onTap:
                          () => _ouvrir(
                            modele.code == 'sycebnl'
                                ? const DepotSycebnlScreen()
                                : DepotRapportPaysScreen(
                                  exerciceInitial: _annee,
                                ),
                          ),
                    ),
                    LigneValeurEsc(
                      icone: 'folder',
                      titre: 'Registres ${modele.nomCourt}',
                      separateur: false,
                      onTap:
                          () => _ouvrir(
                            RegistresSycebnlScreen(nomModele: modele.nomCourt),
                          ),
                    ),
                  ],
                );
              },
            ),
            ...widget.enfantsApres,
          ],
        ),
        Positioned(
          right: 15,
          bottom: MediaQuery.of(context).padding.bottom + 104,
          child: Semantics(
            button: true,
            label: 'Envoyer par mail',
            child: Tooltip(
              message: 'Envoyer par mail',
              child: Material(
                color: PaletteEsc.bleuPale,
                shape: const CircleBorder(),
                elevation: 6,
                shadowColor: PaletteEsc.bleu.withValues(alpha: 0.28),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _etats == null ? null : _exporterExcel,
                  child: const SizedBox(
                    width: 56,
                    height: 56,
                    child: Center(
                      child: IconeLucide(
                        nom: 'send',
                        taille: 26,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
