import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/sycebnl.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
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

/// Section Comptabilité SYCEBNL des finances unifiées, lot 4.
/// Les quatre états du système normal, générés depuis la vraie
/// comptabilité. L'application prépare et exporte, le dépôt se
/// fait par l'église, textes honnêtes gardés. Les états restent
/// masqués tant que Générer n'a pas été touché, chaque détail
/// reste masqué jusqu'à son bouton Voir. Un seul bouton bleu,
/// en bas, pour générer.
class ContenuSycebnl extends StatefulWidget {
  const ContenuSycebnl({super.key});

  @override
  State<ContenuSycebnl> createState() => _ContenuSycebnlState();
}

class _ContenuSycebnlState extends State<ContenuSycebnl> {
  final _anneeController = TextEditingController(
    text: '${DateTime.now().year}',
  );
  bool _chargement = false;
  EtatsSycebnl? _etats;
  final _detailsVisibles = <String>{};

  @override
  void dispose() {
    _anneeController.dispose();
    super.dispose();
  }

  int get _annee =>
      int.tryParse(_anneeController.text.trim()) ?? DateTime.now().year;

  Future<void> _generer() async {
    final annee = _annee;
    setState(() => _chargement = true);
    try {
      final etats = await context.read<AppState>().api.getDonneesSycebnl(
        annee: annee,
      );
      if (!mounted) return;
      setState(() {
        _etats = etats;
        _detailsVisibles.clear();
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _chargement = false);
      showApiError(context, e);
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

  @override
  Widget build(BuildContext context) {
    final etats = _etats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: [
              Builder(
                builder: (context) {
                  final eglise = context.watch<AppState>().church;
                  return RapportVerrouilleMaquette(paysIso: eglise?.paysIso);
                },
              ),
              const TitreSectionMaquette(titre: 'Dépôt et registres', haut: 8),
              LigneValeurEsc(
                icone: 'send',
                titre: 'Dépôt SYCEBNL',
                sousTitre: 'Seuil, échéance et suivi du dépôt',
                onTap: () => _ouvrir(const DepotSycebnlScreen()),
              ),
              LigneValeurEsc(
                icone: 'file-text',
                titre: 'Registres SYCEBNL',
                sousTitre: 'Immobilisations, dettes, créances, notes',
                separateur: false,
                onTap: () => _ouvrir(const RegistresSycebnlScreen()),
              ),
              const TitreSectionMaquette(titre: 'États financiers', haut: 8),
              TextField(
                controller: _anneeController,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 16),
                decoration: const InputDecoration(labelText: 'Année'),
              ),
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
                    (
                      'Résultat de l’exercice',
                      formatFcfa(etats.resultatExercice),
                    ),
                  ],
                  detail: [
                    (
                      'Produits d’exploitation',
                      formatFcfa(etats.produitsExploitation),
                    ),
                    (
                      'Charges d’exploitation',
                      formatFcfa(etats.chargesExploitation),
                    ),
                    (
                      'Produits financiers',
                      formatFcfa(etats.produitsFinanciers),
                    ),
                    (
                      'Charges financières',
                      formatFcfa(etats.chargesFinancieres),
                    ),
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
                    (
                      'Trésorerie à la clôture',
                      formatFcfa(etats.tresorerieCloture),
                    ),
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
                  detail: [
                    (
                      'Aucune note pour le moment. Vos notes annexes '
                          's’écriront ici, à partir des chiffres de votre '
                          'comptabilité.',
                      '',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        BoutonPrincipalBas(
          label:
              _chargement
                  ? 'Génération en cours'
                  : 'Générer mes états financiers',
          onPressed: _chargement ? null : _generer,
        ),
      ],
    );
  }
}
