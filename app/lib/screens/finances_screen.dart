import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/contribution.dart';
import '../models/corrections.dart';
import '../models/finances.dart';
import '../models/us_restantes.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../utils/modeles_financiers.dart';
import '../utils/sycebnl_excel.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/finances_periode_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import 'contribution_form_screen.dart';
import 'fonctions_replacees_screen.dart';
import 'finances_complement_screen.dart';
import 'nouvelle_depense_screen.dart';
import 'receipt_screen.dart';
import 'recus_screen.dart';
import 'sycebnl_screen.dart';

/// Finances, maquette. Historique, Caisse, Dépenses, Rapports.
/// Entête plus seul, enregistrer et imprimer en trois points.
/// Serveur branché dessous, aucun montant inventé.
class FinancesScreen extends StatefulWidget {
  final int? sectionInitiale;
  final bool afficheRetour;
  final ValueChanged<int>? onSegmentChanged;

  const FinancesScreen({
    super.key,
    this.sectionInitiale,
    this.afficheRetour = false,
    this.onSegmentChanged,
  });

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  static int? _derniereSection;
  late int _section;

  final ValueNotifier<int> _signalCaisse = ValueNotifier(0);
  final ValueNotifier<int> _signalDepenses = ValueNotifier(0);
  final ValueNotifier<int> _signalRafraichir = ValueNotifier(0);
  int _serieSignal = 0;

  @override
  void initState() {
    super.initState();
    _section = (widget.sectionInitiale ?? _derniereSection ?? 3).clamp(0, 3);
  }

  @override
  void didUpdateWidget(covariant FinancesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sectionInitiale != widget.sectionInitiale &&
        widget.sectionInitiale != null) {
      _section = widget.sectionInitiale!.clamp(0, 3);
      _derniereSection = _section;
    }
  }

  @override
  void dispose() {
    _signalCaisse.dispose();
    _signalDepenses.dispose();
    _signalRafraichir.dispose();
    super.dispose();
  }

  void _allerSection(int section) {
    setState(() {
      _section = section;
      _derniereSection = section;
    });
    widget.onSegmentChanged?.call(section);
  }

  void _rafraichirSections() {
    _signalRafraichir.value = ++_serieSignal;
  }

  Future<void> _ouvrirContribution(String type) async {
    final cree = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ContributionFormScreen(initialType: type),
      ),
    );
    if (cree != null && mounted) {
      showSuccess(context, '${Contribution.labelForType(cree)} enregistré');
      _allerSection(0);
      _rafraichirSections();
    }
  }

  Future<void> _ouvrirNouvelleDepense() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NouvelleDepenseScreen()));
    if (mounted) _rafraichirSections();
  }

  void _plus() {
    switch (_section) {
      case 1:
        _signalCaisse.value = 0;
        _signalCaisse.value = 1;
      case 2:
        _ouvrirNouvelleDepense();
      default:
        _ouvrirContribution('dime');
    }
  }

  String get _tooltipPlus {
    return switch (_section) {
      1 => 'Nouveau mouvement',
      2 => 'Nouvelle dépense',
      _ => 'Enregistrer une contribution',
    };
  }

  Future<void> _enregistrerEntete() async {
    _rafraichirSections();
    if (mounted) showSuccess(context, 'Enregistré');
  }

  Future<void> _partagerPdf(
    Future<dynamic> Function() charger,
    String nom,
    String sujet,
  ) async {
    try {
      final bytes = await charger();
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: nom, mimeType: 'application/pdf'),
          ],
          subject: sujet,
        ),
      );
      if (mounted) showSuccess(context, 'Export partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _imprimer() async {
    final api = context.read<AppState>().api;
    final maintenant = DateTime.now();
    final state = context.read<AppState>();
    final modele = modeleFinancierParCode(
      RapportVerrouilleMaquette.codeModelePourPays(
        state.church?.paysRapportIso,
        state.church?.modeleFinancier,
      ),
    );
    final lignes =
        _section == 3
        ? [
            ('pdf', 'PDF, ${modele.nomCourt}', 'file-text'),
            ('excel', 'Excel, ${modele.nomCourt}', 'table'),
          ]
        : const [
            ('rapport', 'Rapport', 'file-text'),
            ('historique', 'Historique', 'clock'),
            ('recus', 'Reçus', 'receipt'),
          ];
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Imprimer',
      builder:
          (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < lignes.length; i++)
            LigneMaquette(
              icone: lignes[i].$3,
              titre: lignes[i].$2,
              separateur: i < lignes.length - 1,
              onTap: () => Navigator.of(sheetContext).pop(lignes[i].$1),
            ),
        ],
      ),
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'rapport':
        _allerSection(3);
      case 'historique':
        await _partagerPdf(
          api.exporterFinancesDetailPdf,
          'finances-historique.pdf',
          'Historique des contributions',
        );
      case 'recus':
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const RecusScreen()));
        if (mounted) _rafraichirSections();
      case 'pdf':
        await _partagerPdf(
          () => api.exporterSycebnlPdf(etat: 'bilan', annee: maintenant.year),
          '${modele.code}-bilan-${maintenant.year}.pdf',
          'Bilan ${modele.nomCourt} ${maintenant.year}',
        );
      case 'excel':
        try {
          final etats = await api.getDonneesSycebnl(annee: maintenant.year);
          final bytes = construireClasseurSycebnl(
            etats,
            nomModele: modele.nomCourt,
            devise: state.devise,
          );
          await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(
                  Uint8List.fromList(bytes),
                  name: '${modele.code}-${maintenant.year}.xlsx',
                  mimeType:
                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                ),
              ],
              subject: 'États financiers ${modele.nomCourt} ${maintenant.year}',
            ),
          );
          if (mounted) showSuccess(context, 'Export partagé.');
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
    }
  }

  /// Surplus en trois points. Enregistrer et Imprimer rangés.
  Future<void> _menuEntete(bool gestion) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Finances',
      builder:
          (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (gestion)
            LigneMaquette(
              icone: 'save',
              titre: 'Enregistrer',
              onTap: () => Navigator.of(sheetContext).pop('enregistrer'),
            ),
          LigneMaquette(
            icone: 'printer',
            titre: 'Imprimer',
            separateur: false,
            onTap: () => Navigator.of(sheetContext).pop('imprimer'),
          ),
        ],
      ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'enregistrer') {
      await _enregistrerEntete();
    } else {
      await _imprimer();
    }
  }

  Widget _titreFinances(bool gestion) {
    return Row(
      children: [
        if (widget.afficheRetour) ...[
          const RetourMotMaquette(),
          const SizedBox(width: 4),
        ],
        const Expanded(
          child: Text(
            'Finances',
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.48,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        if (gestion && _section != 2) ...[
          const SizedBox(width: 8),
          BoutonIconeEnteteMaquette(
            icone: 'plus',
            tooltip: _tooltipPlus,
            fondBlanc: true,
            onPressed: _plus,
          ),
        ],
        const SizedBox(width: 8),
        BoutonIconeEnteteMaquette(
          icone: 'more-horizontal',
          tooltip: 'Plus d’actions',
          fondBlanc: true,
          onPressed: () => _menuEntete(gestion),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.canReadFinances) {
      return Scaffold(
        backgroundColor: PaletteEsc.blanc,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titreFinances(false),
              const SizedBox(height: 12),
              EtatVideMaquette(
                message:
                    state.church?.organisation.libelleFinancesAcces ??
                    'Votre rôle ne donne pas accès aux finances de l’église.',
              ),
            ],
          ),
        ),
      );
    }
    final gestion = state.canManageFinances;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titreFinances(gestion),
                const SizedBox(height: 10),
                SegmentsMaquette(
                  libelles: const [
                    'Historique',
                    'Caisse',
                    'Dépenses',
                    'Rapports',
                  ],
                  index: _section,
                  onChanged: _allerSection,
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_section) {
              1 => SectionCaisseFinances(
                signalAction: _signalCaisse,
                signalRafraichir: _signalRafraichir,
              ),
              2 => SectionDepensesFinances(
                signalAction: _signalDepenses,
                signalRafraichir: _signalRafraichir,
              ),
              3 => _RapportsFinances(estMere: state.church?.isMere ?? false),
              _ => _VueEnsembleFinances(signalRafraichir: _signalRafraichir),
            },
          ),
        ],
      ),
    );
  }
}

class _ChiffresVue {
  final int cotisationsMoisFcfa;
  final CaisseSolde solde;
  final int entreesJour;
  final int sortiesJour;

  const _ChiffresVue({
    required this.cotisationsMoisFcfa,
    required this.solde,
    required this.entreesJour,
    required this.sortiesJour,
  });
}

class _DonneesVue {
  final _ChiffresVue chiffres;
  final ContributionPage page;
  final List<Contribution> toutes;
  final List<Promesse> promesses;
  final List<String> periodes;

  const _DonneesVue({
    required this.chiffres,
    required this.page,
    required this.toutes,
    required this.promesses,
    this.periodes = const [],
  });
}

class _EntreeHistorique {
  final Contribution? contribution;
  final Promesse? promesse;
  final DateTime? date;

  const _EntreeHistorique.contribution(Contribution c)
    : contribution = c,
      promesse = null,
      date = null;

  const _EntreeHistorique.promesse(Promesse p, this.date)
    : contribution = null,
      promesse = p;

  DateTime? get dateAffichee => contribution?.dateAffichee ?? date;
}

/// Vue d'ensemble, lot 4. Quatre chiffres réels, cotisations du
/// mois, caisse, entrées et sorties du jour, historique des
/// contributions avec filtres et recherche, outils et suivis en
/// lignes plates, chaque fonction une seule fois.
class _VueEnsembleFinances extends StatefulWidget {
  final ValueNotifier<int> signalRafraichir;

  const _VueEnsembleFinances({required this.signalRafraichir});

  @override
  State<_VueEnsembleFinances> createState() => _VueEnsembleFinancesState();
}

class _VueEnsembleFinancesState extends State<_VueEnsembleFinances> {
  static const int _limiteHistorique = 20;

  String? _typeFilter;
  String? _statusFilter;
  String _periode = periodeToutesMaquette;
  final _rechercheController = TextEditingController();
  String _requete = '';
  int _historiqueAffiche = _limiteHistorique;
  late Future<_DonneesVue> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
    widget.signalRafraichir.addListener(_surRafraichir);
  }

  @override
  void dispose() {
    widget.signalRafraichir.removeListener(_surRafraichir);
    _rechercheController.dispose();
    super.dispose();
  }

  void _surRafraichir() {
    if (mounted) _refresh();
  }

  Future<_DonneesVue> _charger() async {
    final api = context.read<AppState>().api;
    final maintenant = DateTime.now();
    // Cotisations du mois calculées depuis les contributions
    // confirmées du mois, sans dépendre du suivi des cotisations.
    // Si ce suivi échoue, la vue d’ensemble reste utilisable.
    final bornes = bornesPeriodeFinancesMaquette(_periode);
    final results = await Future.wait<dynamic>([
      api.getContributions(),
      api.getCaisseSolde(),
      api.getCaisseMouvements(),
      api.getContributions(
        type: _typeFilter,
        status: _statusFilter,
        from: bornes.from,
        to: bornes.to,
        toutesPages: true,
      ),
      _promessesOuVide(api.getPromesses()),
    ]);
    final toutes = (results[0] as ContributionPage).contributions;
    var cotisationsMois = 0;
    for (final contribution in toutes) {
      final date = contribution.createdAt?.toLocal();
      if (contribution.type == 'cotisation' &&
          contribution.status == 'confirme' &&
          date != null &&
          date.year == maintenant.year &&
          date.month == maintenant.month) {
        cotisationsMois += contribution.amountFcfa;
      }
    }
    final mouvements = results[2] as List<CaisseMouvement>;
    var entreesJour = 0;
    var sortiesJour = 0;
    for (final m in mouvements) {
      final date = m.createdAt?.toLocal();
      if (date == null) continue;
      if (date.year == maintenant.year &&
          date.month == maintenant.month &&
          date.day == maintenant.day) {
        if (m.type == 'entree') {
          entreesJour += m.montantFcfa;
        } else {
          sortiesJour += m.montantFcfa;
        }
      }
    }
    return _DonneesVue(
      chiffres: _ChiffresVue(
        cotisationsMoisFcfa: cotisationsMois,
        solde: results[1] as CaisseSolde,
        entreesJour: entreesJour,
        sortiesJour: sortiesJour,
      ),
      page: results[3] as ContributionPage,
      toutes: toutes,
      promesses: results[4] as List<Promesse>,
      periodes: (results[0] as ContributionPage).periodes,
    );
  }

  Future<List<Promesse>> _promessesOuVide(Future<List<Promesse>> appel) async {
    try {
      return await appel;
    } catch (_) {
      return const [];
    }
  }

  static const _types = <String, String?>{
    'Tous': null,
    'Dîme': 'dime',
    'Offrande': 'offrande',
    'Don': 'don',
    'Engagement': 'engagement',
    'Appel de fonds': 'appel_fonds',
    'Cotisation': 'cotisation',
    'Don en nature': 'don_nature',
  };

  void _refresh() => setState(() => _future = _charger());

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
    if (mounted) _refresh();
  }

  String _moisLibelle(DateTime? date) {
    if (date == null) return 'Sans date';
    final d = date.toLocal();
    return '${nomsMoisFr[d.month - 1]} ${d.year}';
  }

  String _dateLongue(DateTime? date) {
    if (date == null) return 'Sans date';
    final d = date.toLocal();
    return '${d.day} ${nomsMoisFr[d.month - 1].toLowerCase()}';
  }

  String _iconeType(String type) {
    return switch (type) {
      'dime' => 'coins',
      'offrande' => 'hand',
      'don' => 'heart',
      'engagement' => 'flag',
      'appel_fonds' => 'megaphone',
      'cotisation' => 'wallet',
      'don_nature' => 'briefcase',
      'depense' => 'trending-down',
      _ => 'wallet',
    };
  }

  Widget _ligneValeur(String libelle, String valeur, bool separateur) {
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
                fontSize: 14.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          Text(
            valeur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ],
      ),
    );
  }

  Widget _resume(String titre, int ecritures, String total) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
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
          _ligneValeur('Écritures', '$ecritures', true),
          _ligneValeur('Total', total, false),
        ],
      ),
    );
  }

  Widget _resumeEngagement(int promis, int verse, int reste, String devise) {
    final cartes = [('Promis', promis), ('Versé', verse), ('Reste', reste)];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          for (var i = 0; i < cartes.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatMontant(cartes[i].$2, devise),
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      cartes[i].$1,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _boutonCorriger(VoidCallback onPressed) {
    return Semantics(
      button: true,
      label: 'Corriger',
      child: Material(
        color: PaletteEsc.surface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: IconeLucide(
                nom: 'pencil',
                taille: 21,
                couleur: PaletteEsc.texte,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _corriger(Contribution c) async {
    final fait = await ouvrirCorrectionErreur(
      context,
      entite: EntiteCorrection.contribution,
      id: c.id,
      titre: 'Corriger',
      champs: [
        ChampCorrection(
          cle: 'type',
          label: 'Type',
          valeur: c.type,
          choix: const {
            'dime': 'Dîme',
            'offrande': 'Offrande',
            'don': 'Don',
            'engagement': 'Engagement',
            'appel_fonds': 'Appel de fonds',
            'cotisation': 'Cotisation',
            'don_nature': 'Don en nature',
          },
        ),
        ChampCorrection(
          cle: 'amount_fcfa',
          label: 'Montant',
          valeur: '${c.amountFcfa}',
          nombre: true,
        ),
        ChampCorrection(
          cle: 'payment_method',
          label: 'Mode',
          valeur: c.paymentMethod,
          choix: const {
            'especes': 'Espèces',
            'wave': 'Wave',
            'orange_money': 'Orange Money',
            'mtn_momo': 'MTN MoMo',
            'virement': 'Virement',
          },
        ),
        ChampCorrection(
          cle: 'date_contribution',
          label: 'Date, AAAA-MM-JJ',
          valeur:
              c.dateContribution ??
              (c.createdAt == null
                  ? ''
                  : '${c.createdAt!.year}-${c.createdAt!.month.toString().padLeft(2, '0')}-${c.createdAt!.day.toString().padLeft(2, '0')}'),
        ),
        ChampCorrection(
          cle: 'lieu_collecte',
          label: 'Lieu',
          valeur: c.lieuCollecte ?? 'culte',
          choix: const {
            'culte': 'Culte',
            'cellule': 'Cellule',
            'campagne': 'Campagne d’évangélisation',
            'bureau': 'Bureau',
            'autre': 'Autre',
          },
        ),
        ChampCorrection(cle: 'note', label: 'Note', valeur: c.note ?? ''),
      ],
    );
    if (fait && mounted) _refresh();
  }

  List<Widget> _groupes(List<_EntreeHistorique> affichees, String devise) {
    final groupes = <String, List<_EntreeHistorique>>{};
    for (final e in affichees) {
      groupes.putIfAbsent(_moisLibelle(e.dateAffichee), () => []).add(e);
    }
    return [
      for (final entree in groupes.entries) ...[
        TitreSectionMaquette(
          titre: entree.key,
          etiquette: '${entree.value.length}',
          haut: 8,
        ),
        ListeMaquette(
          enfants: [
            for (var i = 0; i < entree.value.length; i++)
              entree.value[i].promesse != null
                  ? _lignePromesse(
                      entree.value[i].promesse!,
                      entree.value[i].dateAffichee,
                      devise,
                      separateur: i < entree.value.length - 1,
                    )
                  : _ligneContribution(
                      entree.value[i].contribution!,
                      devise,
                      separateur: i < entree.value.length - 1,
                    ),
          ],
        ),
      ],
    ];
  }

  Widget _ligneContribution(
    Contribution c,
    String devise, {
    required bool separateur,
  }) {
    final membre = (c.membreNom ?? '').trim();
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: () => _ouvrir(ReceiptScreen(contributionId: c.id)),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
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
                      child: IconeLucide(
                        nom: _iconeType(c.type),
                        taille: 22,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${c.typeLabel}, ${membre.isEmpty ? 'Collecte collective' : membre}',
                          maxLines: 2,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            height: 1.28,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        Text(
                          [
                            _dateLongue(c.dateAffichee),
                            if (c.lieuLabel.isNotEmpty) c.lieuLabel,
                            c.paymentLabel,
                            if (c.status != 'confirme') c.statusLabel,
                          ].join(', '),
                          maxLines: 2,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            height: 1.28,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    formatMontant(c.amountFcfa, devise),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _boutonCorriger(() => _corriger(c)),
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

  Widget _lignePromesse(
    Promesse promesse,
    DateTime? date,
    String devise, {
    required bool separateur,
  }) {
    final membre = (promesse.membreNom ?? '').trim();
    final pourcentage = (promesse.progression.clamp(0, 1) * 100).round();
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: () => _ouvrir(const PromessesDonScreen()),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: PaletteEsc.surface,
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: IconeLucide(
                            nom: 'flag',
                            taille: 22,
                            couleur: PaletteEsc.bleu,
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
                                'Engagement, ${membre.isEmpty ? 'Collecte collective' : membre}',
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
                            Text(
                              _dateLongue(date),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: PaletteEsc.texteSecondaire,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatMontant(promesse.montantTotalFcfa, devise),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _boutonCorriger(
                        () => _ouvrir(const PromessesDonScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Promis ${formatMontant(promesse.montantTotalFcfa, devise)}, '
                    'versé ${formatMontant(promesse.recuFcfa, devise)}, '
                    'reste ${formatMontant(promesse.resteFcfa, devise)}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: promesse.progression.clamp(0, 1),
                            minHeight: 6,
                            backgroundColor: PaletteEsc.blanc,
                            valueColor: const AlwaysStoppedAnimation(
                              PaletteEsc.bleu,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$pourcentage %',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ],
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<_DonneesVue>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const AppLoading();
        }
        if (snapshot.hasError && !snapshot.hasData) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        final chargement = snapshot.connectionState == ConnectionState.waiting;
        final d = snapshot.data!;
        final requete = normaliserSansAccentsMaquette(_requete.trim());
        final optionsPeriode = optionsPeriodeFinancesMaquette(
          d.toutes,
          periodesReelles: d.periodes,
        );
        bool dansPeriode(DateTime? date) {
          if (_periode == periodeToutesMaquette) return true;
          if (date == null) return false;
          final locale = date.toLocal();
          if (_periode.startsWith('y')) {
            return '${locale.year}' == _periode.substring(1);
          }
          if (_periode.startsWith('m')) {
            return '${locale.year}-${locale.month.toString().padLeft(2, '0')}' ==
                _periode.substring(1);
          }
          return true;
        }

        final contributions =
            d.page.contributions.where((c) {
          if (_typeFilter == null && c.promesseId != null) return false;
          if (!dansPeriode(c.dateAffichee)) return false;
          if (requete.isEmpty) return true;
          return normaliserSansAccentsMaquette(
            '${c.typeLabel} ${c.membreNom ?? 'Collecte collective'} '
            '${c.membreMatricule ?? ''} ${c.paymentLabel} ${c.lieuLabel} '
            '${c.statusLabel} ${c.note ?? ''} '
            '${_moisLibelle(c.dateAffichee)}',
          ).contains(requete);
        }).toList();
        final promesses =
            (_typeFilter == null || _typeFilter == 'engagement')
            ? d.promesses.where((promesse) {
                final date = DateTime.tryParse(promesse.dateDebut);
                if (!dansPeriode(date)) return false;
                if (requete.isEmpty) return true;
                return normaliserSansAccentsMaquette(
                  'Engagement ${promesse.membreNom ?? 'Collecte collective'} '
                  '${_moisLibelle(date)}',
                ).contains(requete);
              }).toList()
            : const <Promesse>[];
        final historique = <_EntreeHistorique>[
              for (final c in contributions) _EntreeHistorique.contribution(c),
              for (final promesse in promesses)
                _EntreeHistorique.promesse(
                  promesse,
                  DateTime.tryParse(promesse.dateDebut),
                ),
            ]..sort((a, b) {
              final da = a.dateAffichee;
              final db = b.dateAffichee;
              if (da == null && db == null) return 0;
              if (da == null) return 1;
              if (db == null) return -1;
              return db.compareTo(da);
            });
        final directEngagement = contributions
            .where((c) => c.type == 'engagement')
            .fold<int>(0, (total, c) => total + c.amountFcfa);
        final promis =
            promesses.fold<int>(0, (total, p) => total + p.montantTotalFcfa) +
            directEngagement;
        final verse = promesses.fold<int>(0, (total, p) => total + p.recuFcfa);
        final reste =
            promesses.fold<int>(0, (total, p) => total + p.resteFcfa) +
            directEngagement;
        final totalPeriode =
            contributions
                .where((c) => c.type != 'engagement')
                .fold<int>(0, (total, c) => total + c.amountFcfa) +
            verse;
        final libelleType =
            _types.entries.firstWhere((e) => e.value == _typeFilter).key;
        final libellePeriode = libellePeriodeFinancesMaquette(
          _periode,
          optionsPeriode,
        );
        final affichees = historique.take(_historiqueAffiche).toList();
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 104),
            children: [
              RechercheMaquette(
                controller: _rechercheController,
                libelleAccessible: 'Rechercher dans l’historique',
                onChanged:
                    (v) => setState(() {
                  _requete = v.trim();
                  _historiqueAffiche = _limiteHistorique;
                }),
              ),
              const SizedBox(height: 12),
              PaireFiltresDeroulantsMaquette<String?, String>(
                fondBlanc: true,
                premier: DescripteurFiltreMaquette<String?>(
                  libelle: 'Type',
                  hintRecherche: 'Rechercher un type',
                  valeur: _typeFilter,
                  valeurParDefaut: null,
                  options: [
                    for (final entree in _types.entries)
                      OptionFiltreMaquette<String?>(
                        valeur: entree.value,
                        libelle: entree.key,
                      ),
                  ],
                  onChanged:
                      (v) => setState(() {
                    _typeFilter = v;
                    _historiqueAffiche = _limiteHistorique;
                    _future = _charger();
                  }),
                ),
                second: DescripteurFiltreMaquette<String>(
                  libelle: 'Mois / Année',
                  hintRecherche: 'Rechercher un mois ou une année',
                  valeur: _periode,
                  valeurParDefaut: periodeToutesMaquette,
                  options: optionsPeriode,
                  onChanged:
                      (v) => setState(() {
                    _periode = v;
                    _historiqueAffiche = _limiteHistorique;
                    _future = _charger();
                  }),
                ),
              ),
              if (chargement) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(minHeight: 3),
              ],
              if (snapshot.hasError) ...[
                const SizedBox(height: 10),
                AppError(message: snapshot.error.toString(), onRetry: _refresh),
              ],
              const SizedBox(height: 12),
              if (historique.isNotEmpty && _typeFilter == 'engagement')
                _resumeEngagement(promis, verse, reste, state.devise)
              else
                _resume(
                  _periode == periodeToutesMaquette
                      ? (_typeFilter == null ? 'Contributions' : libelleType)
                      : '${_typeFilter == null ? 'Contributions' : libelleType}, $libellePeriode',
                  historique.length,
                  formatMontant(totalPeriode, state.devise),
                ),
              if (historique.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    'Rien ici',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                )
              else ...[
                ..._groupes(affichees, state.devise),
                PaginationEsc(
                  affichees: affichees.length,
                  total: historique.length,
                  onPlus:
                      () => setState(
                        () => _historiqueAffiche += _limiteHistorique,
                      ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Rapports, maquette. Modèle pays verrouillé, SYCEBNL,
/// rapport financier, promesses, dons en nature, factures.
class _RapportsFinances extends StatelessWidget {
  final bool estMere;
  const _RapportsFinances({required this.estMere});

  @override
  Widget build(BuildContext context) {
    return const ContenuSycebnl();
  }
}
