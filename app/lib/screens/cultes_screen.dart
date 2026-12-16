import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/cultes_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/presences.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/membres_esc.dart';
import 'presences_screen.dart';
import 'rapports_culte_activite_screen.dart';
import 'visiteurs_screen.dart';

/// Demande de segment pour CultesScreen, segment cible et numéro
/// de série. 0 Culte, 1 Présences, 2 Visiteurs.
typedef DemandeSegmentCultes = ({int segment, int serie, bool scanner});

/// Types de culte du formulaire, maquette exacte.
const List<String> typesCulteMaquette = [
  'Culte de dimanche',
  'Veillée de prière',
  'Culte de semaine',
  'Culte de jeunesse',
  'Culte des récoltes',
];

bool _peutGererCultes(AppState state) =>
    !state.lectureSeule && (state.isAdmin || state.role == 'responsable_culte');

String? _texteOuNull(String valeur) {
  final texte = valeur.trim();
  return texte.isEmpty ? null : texte;
}

String _isoMural(DateTime date, TimeOfDay heure) {
  String deux(int v) => v.toString().padLeft(2, '0');
  return '${date.year}-${deux(date.month)}-${deux(date.day)} '
      '${deux(heure.hour)}:${deux(heure.minute)}';
}

/// Cultes, maquette exacte. Titre Cultes à la racine, aucun
/// retour, plus bleu, enregistrer, imprimer bleu en entête.
/// Segments Culte, Présences, Visiteurs admin seulement,
/// fidèle Culte et Présences. Carte prochain culte bleue,
/// bloc journée, programme trié, rapport admin.
class CultesScreen extends StatefulWidget {
  final int segmentInitial;
  final bool afficheRetour;
  final ValueNotifier<DemandeSegmentCultes?>? demandeSegment;

  const CultesScreen({
    super.key,
    this.segmentInitial = 0,
    this.afficheRetour = false,
    this.demandeSegment,
  });

  @override
  State<CultesScreen> createState() => _CultesScreenState();
}

class _CultesScreenState extends State<CultesScreen> {
  late int _segment;
  final ValueNotifier<int> _demandeScanner = ValueNotifier(0);
  List<Culte> _cultes = const [];
  final _recherche = TextEditingController();
  String _requete = '';
  String _filtre = 'tous';
  bool _chargement = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _segment = widget.segmentInitial.clamp(0, 2);
    widget.demandeSegment?.addListener(_appliquerDemande);
    _appliquerDemande();
    _charger();
  }

  @override
  void dispose() {
    widget.demandeSegment?.removeListener(_appliquerDemande);
    _demandeScanner.dispose();
    _recherche.dispose();
    super.dispose();
  }

  void _appliquerDemande() {
    final demande = widget.demandeSegment?.value;
    if (demande == null) return;
    final segment = demande.segment.clamp(0, 2);
    if (segment != _segment && mounted) {
      setState(() => _segment = segment);
    } else {
      _segment = segment;
    }
    if (demande.scanner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _demandeScanner.value = demande.serie + 1;
      });
    }
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final cultes = await context.read<AppState>().api.getCultes();
      if (!mounted) return;
      final tries = [...cultes]..sort((a, b) {
        final da = dateMuraleCulte(a.dateHeure);
        final db = dateMuraleCulte(b.dateHeure);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
      setState(() {
        _cultes = tries;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  Future<void> _enregistrerEntete() async {
    await _charger();
    if (mounted) showSuccess(context, 'Enregistré');
  }

  Future<void> _nouveauCulte() async {
    final cree = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const FormulaireCulteScreen()),
    );
    if (cree == true && mounted) {
      showSuccess(context, 'Enregistré');
      await _charger();
    }
  }

  Future<void> _modifierCulte(Culte culte) async {
    final modifie = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => FormulaireCulteScreen(culte: culte)),
    );
    if (modifie == true && mounted) {
      showSuccess(context, 'Enregistré');
      await _charger();
    }
  }

  Future<void> _ouvrirDetail(Culte culte) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => CulteDetailScreen(culte: culte)));
    if (mounted) await _charger();
  }

  Future<void> _supprimerCulte(Culte culte) async {
    final confirme = await confirmDelete(
      context,
      'Supprimer le culte « ${culte.titre} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteCulte(culte.id);
      if (!mounted) return;
      showSuccess(context, 'Culte supprimé.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _pointsCulte(Culte culte) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: culte.titre,
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'pencil',
                titre: 'Modifier',
                onTap: () => Navigator.of(sheetContext).pop('modifier'),
              ),
              LigneMaquette(
                icone: 'file-text',
                titre: 'Rapport',
                onTap: () => Navigator.of(sheetContext).pop('rapport'),
              ),
              LigneMaquette(
                icone: 'trash-2',
                titre: 'Supprimer',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('supprimer'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'modifier':
        await _modifierCulte(culte);
      case 'rapport':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder:
                (_) => NouveauRapportCulteActiviteScreen(
                  cultePreselectionne: culte,
                ),
          ),
        );
      case 'supprimer':
        await _supprimerCulte(culte);
    }
  }

  Future<void> _surplusEntete(bool peutGerer) async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Cultes',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'printer',
                titre: 'Imprimer',
                onTap: () => Navigator.of(sheetContext).pop('imprimer'),
              ),
              if (peutGerer)
                LigneMaquette(
                  icone: 'file-text',
                  titre: 'Rapport',
                  onTap: () => Navigator.of(sheetContext).pop('rapport'),
                ),
              LigneMaquette(
                icone: 'refresh-cw',
                titre: 'Actualiser',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('actualiser'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'imprimer') await _imprimer();
    if (choix == 'rapport' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const RapportsCulteActiviteScreen()),
      );
    }
    if (choix == 'actualiser') await _enregistrerEntete();
  }

  Future<void> _imprimer() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Imprimer',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'printer',
                titre: 'Présences',
                onTap: () => Navigator.of(sheetContext).pop('presences'),
              ),
              LigneMaquette(
                icone: 'file-text',
                titre: 'Rapport du culte',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('rapport'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'rapport') {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const RapportsCulteActiviteScreen()),
      );
      return;
    }
    try {
      final bytes = await context.read<AppState>().api.exporterCultesPdf();
      final nomFichier =
          'presences-${DateTime.now().toIso8601String().substring(0, 10)}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: nomFichier,
              mimeType: 'application/pdf',
            ),
          ],
          subject: 'Présences',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final admin = state.isAdmin;
    final segment = _segment == 2 && !admin ? 1 : _segment;
    const titre = 'Cultes';
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (widget.afficheRetour) const RetourMotMaquette(),
                    const Expanded(
                      child: MaquetteNomUneLigne(
                        texte: titre,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    BoutonSurplusCompact(
                      onTap: () => _surplusEntete(_peutGererCultes(state)),
                    ),
                    if (_peutGererCultes(state)) ...[
                      const SizedBox(width: 8),
                      BoutonSmartCompact(
                        libelle: 'Culte',
                        tooltip: 'Programmer un culte',
                        onTap: _nouveauCulte,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                SegmentsMaquette(
                  libelles:
                      admin
                          ? const ['Culte', 'Présences', 'Visiteurs']
                          : const ['Culte', 'Présences'],
                  index: segment,
                  onChanged: (i) => setState(() => _segment = i),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (segment) {
              1 => ContenuPresences(demandeScanner: _demandeScanner),
              2 => const ContenuVisiteursMaquette(),
              _ => _segmentCulte(state),
            },
          ),
        ],
      ),
    );
  }

  Widget _segmentCulte(AppState state) {
    if (_chargement) return const AppLoading();
    if (_erreur != null) {
      return AppError(message: _erreur!, onRetry: _charger);
    }
    if (_cultes.isEmpty) {
      return RefreshIndicator(
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
          children: const [EtatVideMaquette(message: 'Aucun culte')],
        ),
      );
    }
    final maintenant = maintenantMural();
    Culte? prochain;
    for (final culte in _cultes) {
      final date = dateMuraleCulte(culte.dateHeure);
      if (date != null && !date.isBefore(maintenant)) {
        prochain = culte;
        break;
      }
    }
    final affiche = prochain ?? _cultes.last;
    bool aVenir(Culte culte) {
      final date = dateMuraleCulte(culte.dateHeure);
      return date != null && !date.isBefore(maintenant);
    }

    final requete = normaliserSansAccentsMaquette(_requete.trim());
    final visibles =
        _cultes.where((culte) {
          if (_filtre == 'avenir' && !aVenir(culte)) return false;
          if (_filtre == 'passes' && aVenir(culte)) return false;
          if (_filtre == 'conflits' && !culteEnConflit(culte, _cultes)) {
            return false;
          }
          if (requete.isEmpty) return true;
          return normaliserSansAccentsMaquette(
            '${culte.titre} ${culte.theme ?? ''} ${culte.orateur ?? ''} '
            '${dirigeantCulte(culte) ?? ''} ${culte.lieu ?? ''}',
          ).contains(requete);
        }).toList();
    final peutGerer = _peutGererCultes(state);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
        children: [
          CarteProchainCulte(
            culte: affiche,
            nomTemple: state.church?.nomAffiche ?? '',
            prochain: prochain != null,
            onTap: () => _ouvrirDetail(affiche),
          ),
          const SizedBox(height: 12),
          RechercheMaquette(
            controller: _recherche,
            libelleAccessible: 'Rechercher un culte',
            onChanged: (v) => setState(() => _requete = v),
          ),
          const SizedBox(height: 10),
          FiltreDeroulantMaquette<String>(
            descripteur: DescripteurFiltreMaquette<String>(
              libelle: 'Filtrer',
              hintRecherche: 'Rechercher un filtre',
              valeur: _filtre,
              valeurParDefaut: 'tous',
              options: const [
                OptionFiltreMaquette<String>(
                  valeur: 'avenir',
                  libelle: 'À venir',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'passes',
                  libelle: 'Passés',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'conflits',
                  libelle: 'Conflits',
                ),
              ],
              onChanged: (v) => setState(() => _filtre = v),
            ),
          ),
          const SizedBox(height: 10),
          CartesChiffresCompactes(
            chiffres: [
              ChiffreCompact(
                valeur: '${_cultes.length}',
                libelle: 'Total',
                icone: 'calendar',
                actif: _filtre == 'tous',
                onTap: () => setState(() => _filtre = 'tous'),
              ),
              ChiffreCompact(
                valeur: '${_cultes.where(aVenir).length}',
                libelle: 'À venir',
                icone: 'clock',
                actif: _filtre == 'avenir',
                onTap: () => setState(() => _filtre = 'avenir'),
              ),
              ChiffreCompact(
                valeur: '${_cultes.where((c) => !aVenir(c)).length}',
                libelle: 'Passés',
                icone: 'check',
                actif: _filtre == 'passes',
                onTap: () => setState(() => _filtre = 'passes'),
              ),
              ChiffreCompact(
                valeur: '${visibles.length}',
                libelle: 'Affichés',
                icone: 'search',
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visibles.isEmpty)
            const EtatVideMaquette(message: 'Aucun culte')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < visibles.length; i++)
                  LigneProgrammeCulte(
                    culte: visibles[i],
                    conflit: culteEnConflit(visibles[i], _cultes),
                    separateur: i < visibles.length - 1,
                    onTap: () => _ouvrirDetail(visibles[i]),
                    onPoints:
                        peutGerer ? () => _pointsCulte(visibles[i]) : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Ouvre le formulaire Programmer un culte. Entrée gardée
/// pour l'accueil.
Future<void> ouvrirNouveauCulte(
  BuildContext context, {
  VoidCallback? onCree,
}) async {
  if (!_peutGererCultes(context.read<AppState>())) {
    showApiError(context, 'Lecture seule, la création est bloquée.');
    return;
  }
  final cree = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const FormulaireCulteScreen()),
  );
  if (cree == true) {
    if (context.mounted) showSuccess(context, 'Enregistré');
    onCree?.call();
  }
}

/// Formulaire Programmer un culte, maquette exacte.
/// Retour en mot, champs directs fond surface, durée
/// calculée, erreur de fin rouge, type en liste,
/// programmation, bouton collé. Conflits vérifiés avant
/// enregistrement, dialogue Annuler ou Programmer quand même.
/// Aucun texte d'exemple, valeurs réelles ou vides, défauts
/// titre, type et horaires de la maquette seulement.
class FormulaireCulteScreen extends StatefulWidget {
  final Culte? culte;

  const FormulaireCulteScreen({super.key, this.culte});

  @override
  State<FormulaireCulteScreen> createState() => _FormulaireCulteScreenState();
}

class _FormulaireCulteScreenState extends State<FormulaireCulteScreen> {
  final _titre = TextEditingController();
  final _theme = TextEditingController();
  final _orateur = TextEditingController();
  final _dirigeant = TextEditingController();
  final _lieu = TextEditingController();
  late DateTime _date;
  late TimeOfDay _debut;
  late TimeOfDay _fin;
  String? _type;
  String _programmation = 'date';
  bool _envoi = false;

  bool get _edition => widget.culte != null;

  int get _minutesDebut => _debut.hour * 60 + _debut.minute;
  int get _minutesFin => _fin.hour * 60 + _fin.minute;
  bool get _finValide => _minutesFin > _minutesDebut;

  @override
  void initState() {
    super.initState();
    final culte = widget.culte;
    if (culte == null) {
      final maintenant = DateTime.now();
      final joursDimanche = (7 - maintenant.weekday) % 7;
      _date = DateTime(
        maintenant.year,
        maintenant.month,
        maintenant.day + joursDimanche,
      );
      _debut = const TimeOfDay(hour: 9, minute: 0);
      _fin = const TimeOfDay(hour: 11, minute: 0);
      _titre.text = 'Culte de dimanche';
      _type = 'Culte de dimanche';
      _programmation = 'recurrent';
    } else {
      final debut = dateMuraleCulte(culte.dateHeure);
      final fin = dateMuraleCulte(culte.dateHeureFin);
      final maintenant = DateTime.now();
      _date =
          debut == null
              ? DateTime(maintenant.year, maintenant.month, maintenant.day)
              : DateTime(debut.year, debut.month, debut.day);
      _debut =
          debut == null
              ? const TimeOfDay(hour: 9, minute: 0)
              : TimeOfDay(hour: debut.hour, minute: debut.minute);
      _fin =
          fin == null
              ? TimeOfDay(
                hour: (_debut.hour + 2).clamp(0, 23),
                minute: _debut.minute,
              )
              : TimeOfDay(hour: fin.hour, minute: fin.minute);
      _titre.text = culte.titre;
      _theme.text = culte.theme ?? '';
      _orateur.text = culte.orateur ?? '';
      _dirigeant.text = dirigeantCulte(culte) ?? '';
      _lieu.text = culte.lieu ?? '';
      final typeLibelle = culte.typeLibelle?.trim() ?? '';
      _type =
          typesCulteMaquette.contains(typeLibelle)
              ? typeLibelle
              : typesCulteMaquette.contains(culte.titre)
              ? culte.titre
              : null;
      _programmation = estRecurrentCulte(culte) ? 'recurrent' : 'date';
    }
    _titre.addListener(_rafraichir);
  }

  @override
  void dispose() {
    _titre.removeListener(_rafraichir);
    _titre.dispose();
    _theme.dispose();
    _orateur.dispose();
    _dirigeant.dispose();
    _lieu.dispose();
    super.dispose();
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  String _heureTexte(TimeOfDay heure) =>
      '${heure.hour.toString().padLeft(2, '0')}:'
      '${heure.minute.toString().padLeft(2, '0')}';

  Future<void> _choisirDate() async {
    final choisie = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('fr'),
      helpText: 'Choisir une date',
    );
    if (choisie != null && mounted) setState(() => _date = choisie);
  }

  Future<void> _choisirHeure(bool debut) async {
    final choisie = await showTimePicker(
      context: context,
      initialTime: debut ? _debut : _fin,
      helpText: debut ? 'Heure de début' : 'Heure de fin',
    );
    if (choisie == null || !mounted) return;
    setState(() {
      if (debut) {
        _debut = choisie;
      } else {
        _fin = choisie;
      }
    });
  }

  Future<void> _choisirType() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Type',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < typesCulteMaquette.length; i++)
                LigneMaquette(
                  icone: 'church',
                  titre: typesCulteMaquette[i],
                  separateur: i < typesCulteMaquette.length - 1,
                  fin:
                      _type == typesCulteMaquette[i]
                          ? const IconeLucide(
                            nom: 'check',
                            taille: 22,
                            couleur: PaletteEsc.bleu,
                          )
                          : null,
                  onTap:
                      () =>
                          Navigator.of(sheetContext).pop(typesCulteMaquette[i]),
                ),
            ],
          ),
    );
    if (choix != null && mounted) setState(() => _type = choix);
  }

  Future<void> _choisirProgrammation() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Programmation',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'calendar',
                titre: 'Récurrent, chaque semaine',
                fin:
                    _programmation == 'recurrent'
                        ? const IconeLucide(
                          nom: 'check',
                          taille: 22,
                          couleur: PaletteEsc.bleu,
                        )
                        : null,
                onTap: () => Navigator.of(sheetContext).pop('recurrent'),
              ),
              LigneMaquette(
                icone: 'calendar',
                titre: 'Daté, une seule fois',
                separateur: false,
                fin:
                    _programmation == 'date'
                        ? const IconeLucide(
                          nom: 'check',
                          taille: 22,
                          couleur: PaletteEsc.bleu,
                        )
                        : null,
                onTap: () => Navigator.of(sheetContext).pop('date'),
              ),
            ],
          ),
    );
    if (choix != null && mounted) {
      setState(() => _programmation = choix);
    }
  }

  Future<bool> _confirmerConflits(List<ConflitCulte> conflits) async {
    final choix = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            backgroundColor: PaletteEsc.blanc,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Conflit',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: couleurConflit,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chevauchement avec un autre programme.',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  for (final conflit in conflits) ...[
                    Text(
                      conflit.titre,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        heureCulte(dateMuraleCulte(conflit.dateHeure)),
                        if (conflit.dateHeureFin != null)
                          'à ${heureCulte(dateMuraleCulte(conflit.dateHeureFin))}',
                        if ((conflit.lieu ?? '').trim().isNotEmpty)
                          conflit.lieu!.trim(),
                        if ((conflit.dirigeant ?? '').trim().isNotEmpty)
                          conflit.dirigeant!.trim(),
                      ].join(', '),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    if (conflit.raisons.isNotEmpty)
                      Text(
                        conflit.raisons.map(raisonConflitLibelle).join(', '),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: couleurConflit,
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Programmer quand même'),
              ),
            ],
          ),
    );
    return choix ?? false;
  }

  Future<void> _enregistrer() async {
    if (_envoi || !_finValide) return;
    if (_titre.text.trim().isEmpty) {
      showApiError(context, 'Entrez un titre.');
      return;
    }
    if (_type == null) {
      showApiError(context, 'Choisissez un type.');
      return;
    }
    setState(() => _envoi = true);
    try {
      final api = context.read<AppState>().api;
      final debut = _isoMural(_date, _debut);
      final fin = _isoMural(_date, _fin);
      final conflits = await api.getConflitsCulte(
        debut: debut,
        fin: fin,
        lieu: _texteOuNull(_lieu.text),
        dirigeant: _texteOuNull(_dirigeant.text),
        exclureId: widget.culte?.id,
      );
      if (!mounted) return;
      if (conflits.isNotEmpty) {
        final quandMeme = await _confirmerConflits(conflits);
        if (!mounted) return;
        if (!quandMeme) {
          setState(() => _envoi = false);
          return;
        }
      }
      if (_edition) {
        await api.updateCulte(
          widget.culte!.id,
          titre: _titre.text.trim(),
          dateHeure: debut,
          dateHeureFin: fin,
          lieu: _lieu.text.trim(),
          orateur: _orateur.text.trim(),
          theme: _theme.text.trim(),
          dirigeant: _dirigeant.text.trim(),
          programmation: _programmation,
          typeLibelle: _type,
        );
      } else {
        await api.createCulte(
          titre: _titre.text.trim(),
          dateHeure: debut,
          dateHeureFin: fin,
          lieu: _texteOuNull(_lieu.text),
          orateur: _texteOuNull(_orateur.text),
          theme: _texteOuNull(_theme.text),
          dirigeant: _texteOuNull(_dirigeant.text),
          programmation: _programmation,
          typeLibelle: _type,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MaquetteBarreRetour(
            titre: _edition ? 'Modifier le culte' : 'Programmer un culte',
            onRetour: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                ChampCulteMaquette(libelle: 'Titre', controller: _titre),
                ChampCulteMaquette(
                  libelle: 'Date',
                  valeur: dateLongueCulte(
                    DateTime.utc(_date.year, _date.month, _date.day),
                  ),
                  onTap: _choisirDate,
                ),
                ChampCulteMaquette(
                  libelle: 'Heure de début',
                  valeur: _heureTexte(_debut),
                  onTap: () => _choisirHeure(true),
                ),
                ChampCulteMaquette(
                  libelle: 'Heure de fin',
                  valeur: _heureTexte(_fin),
                  onTap: () => _choisirHeure(false),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child:
                      _finValide
                          ? Text(
                            'Durée, ${dureeMinutes(_minutesFin - _minutesDebut)}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          )
                          : const Text(
                            'Heure de fin après heure de début',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.rouge,
                            ),
                          ),
                ),
                ChampCulteMaquette(
                  libelle: 'Type',
                  valeur: _type ?? '',
                  onTap: _choisirType,
                ),
                ChampCulteMaquette(libelle: 'Thème', controller: _theme),
                ChampCulteMaquette(
                  libelle: 'Orateur',
                  controller: _orateur,
                  textCapitalization: TextCapitalization.words,
                ),
                ChampCulteMaquette(
                  libelle: 'Dirigeant',
                  controller: _dirigeant,
                  textCapitalization: TextCapitalization.words,
                ),
                ChampCulteMaquette(libelle: 'Lieu', controller: _lieu),
                ChampCulteMaquette(
                  libelle: 'Programmation',
                  valeur:
                      _programmation == 'recurrent'
                          ? 'Récurrent, chaque semaine'
                          : 'Daté, une seule fois',
                  onTap: _choisirProgrammation,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, bas + 12),
            child: MaquetteBoutonAction(
              icone: 'check',
              libelle:
                  _edition ? 'Enregistrer modification' : 'Programmer le culte',
              onTap:
                  _envoi || !_finValide || _titre.text.trim().isEmpty
                      ? null
                      : _enregistrer,
            ),
          ),
        ],
      ),
    );
  }
}

/// Détail programme, maquette exacte. Titre Détail, Retour,
/// carte blanche, lignes réelles, alerte conflit, Qui gère
/// admin, programme ordre du culte, participants pointés.
/// Aucune écriture explicative.
class CulteDetailScreen extends StatefulWidget {
  final Culte culte;

  const CulteDetailScreen({super.key, required this.culte});

  @override
  State<CulteDetailScreen> createState() => _CulteDetailScreenState();
}

class _CulteDetailScreenState extends State<CulteDetailScreen> {
  late Culte _culte;
  List<OrdreCulteItem> _programme = const [];
  List<Presence> _participants = const [];
  List<String> _conflits = const [];
  bool _chargement = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _culte = widget.culte;
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final programme = await api.getOrdreCulte(_culte.id);
      final participants = await api.getPresences(culteId: _culte.id);
      final conflits = await _lignesConflits();
      if (!mounted) return;
      programme.sort((a, b) => a.ordre.compareTo(b.ordre));
      setState(() {
        _programme = programme;
        _participants = participants;
        _conflits = conflits;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  Future<List<String>> _lignesConflits() async {
    final api = context.read<AppState>().api;
    try {
      final conflits = await api.getConflitsCulte(
        debut: _culte.dateHeure,
        fin: _culte.dateHeureFin ?? _culte.dateHeure,
        lieu: _texteOuNull(_culte.lieu ?? ''),
        dirigeant: dirigeantCulte(_culte),
        exclureId: _culte.id,
      );
      return [
        for (final conflit in conflits)
          [
            conflit.titre,
            [
              heureCulte(dateMuraleCulte(conflit.dateHeure)),
              if (conflit.dateHeureFin != null)
                'à ${heureCulte(dateMuraleCulte(conflit.dateHeureFin))}',
            ].join(' '),
            ...conflit.raisons.map(raisonConflitLibelle),
          ].where((e) => e.trim().isNotEmpty).join(', '),
      ];
    } catch (_) {
      final tous = await api.getCultes();
      return [
        for (final autre in tous)
          if (raisonsConflitCulte(_culte, autre).isNotEmpty)
            [
              autre.titre,
              horaireCulte(autre),
              ...raisonsConflitCulte(_culte, autre),
            ].where((e) => e.trim().isNotEmpty).join(', '),
      ];
    }
  }

  Future<void> _rechargerCulte() async {
    final tous = await context.read<AppState>().api.getCultes();
    if (!mounted) return;
    for (final culte in tous) {
      if (culte.id == _culte.id) {
        setState(() => _culte = culte);
        break;
      }
    }
    await _charger();
  }

  Future<void> _nommerDirigeant() async {
    final api = context.read<AppState>().api;
    List<Member> membres;
    try {
      membres = await chargerTousMembres(api);
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted) return;
    membres.sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Nommer une personne',
      membres: membres,
    );
    if (membre == null || !mounted) return;
    try {
      await api.updateCulte(_culte.id, dirigeant: membre.fullName);
      if (!mounted) return;
      showSuccess(context, 'Enregistré');
      await _rechargerCulte();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquerDirigeant() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            backgroundColor: PaletteEsc.blanc,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Révoquer',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              dirigeantCulte(_culte) ?? '',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'Inter', fontSize: 15),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Révoquer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await context.read<AppState>().api.updateCulte(_culte.id, dirigeant: '');
      if (!mounted) return;
      showSuccess(context, 'Enregistré');
      await _rechargerCulte();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ajouterElement() async {
    final titre = TextEditingController();
    final intervenant = TextEditingController();
    final duree = TextEditingController();
    final description = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Ajouter un élément',
      saveLabel: 'Ajouter',
      fields: [
        dialogTextField(controller: titre, label: 'Titre'),
        dialogTextField(controller: intervenant, label: 'Intervenant'),
        dialogTextField(
          controller: duree,
          label: 'Durée en minutes',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: description, label: 'Description'),
      ],
      isValid: () => titre.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createOrdreCulteItem(
            culteId: _culte.id,
            titre: titre.text.trim(),
            ordre: _programme.length + 1,
            description: _texteOuNull(description.text),
            intervenant: _texteOuNull(intervenant.text),
            dureeMinutes: int.tryParse(duree.text.trim()),
          );
          if (mounted) showSuccess(context, 'Enregistré');
          await _charger();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final peutGerer = _peutGererCultes(state);
    final debut = dateMuraleCulte(_culte.dateHeure);
    final fin = dateMuraleCulte(_culte.dateHeureFin);
    final dirigeant = dirigeantCulte(_culte);
    final lignes = <Widget>[
      LigneDetailCulte(libelle: 'Date', valeur: dateLongueCulte(debut)),
      LigneDetailCulte(libelle: 'Horaire', valeur: horaireCulte(_culte)),
      LigneDetailCulte(
        libelle: 'Début',
        valeur: '${dateCourteCulte(debut)}, ${heureCulte(debut)}'.trim(),
      ),
      if (fin != null)
        LigneDetailCulte(
          libelle: 'Fin',
          valeur: '${dateCourteCulte(fin)}, ${heureCulte(fin)}',
        ),
      LigneDetailCulte(
        libelle: 'Programmation',
        valeur: programmationCulte(_culte),
      ),
      if ((_culte.lieu ?? '').trim().isNotEmpty)
        LigneDetailCulte(libelle: 'Lieu', valeur: _culte.lieu!.trim()),
      if ((_culte.theme ?? '').trim().isNotEmpty)
        LigneDetailCulte(libelle: 'Thème', valeur: _culte.theme!.trim()),
      if ((_culte.orateur ?? '').trim().isNotEmpty)
        LigneDetailCulte(libelle: 'Orateur', valeur: _culte.orateur!.trim()),
      if (dirigeant != null)
        LigneDetailCulte(
          libelle: 'Dirigeant',
          valeur: dirigeant,
          separateur: false,
        )
      else
        const LigneDetailCulte(
          libelle: 'Dirigeant',
          valeur: 'Responsable absent',
          couleurValeur: couleurAbsent,
          separateur: false,
        ),
    ];
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MaquetteBarreRetour(
            titre: 'Détail',
            onRetour: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child:
                _chargement
                    ? const AppLoading()
                    : _erreur != null
                    ? AppError(message: _erreur!, onRetry: _charger)
                    : RefreshIndicator(
                      onRefresh: _charger,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: PaletteEsc.blanc,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    12,
                                  ),
                                  child: MaquetteNomUneLigne(
                                    texte: _culte.titre,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: PaletteEsc.texte,
                                    ),
                                  ),
                                ),
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: PaletteEsc.ligne,
                                ),
                                ...lignes,
                              ],
                            ),
                          ),
                          if (_conflits.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            AlerteConflitCulte(lignes: _conflits),
                          ],
                          if (peutGerer)
                            QuiGereMaquette(
                              entiteNom: _culte.titre,
                              responsableNom: dirigeant,
                              roleLibelle: 'Dirigeant',
                              peutGerer: true,
                              onNommer: _nommerDirigeant,
                              onRemplacer: _nommerDirigeant,
                              onRevoquer:
                                  dirigeant == null ? null : _revoquerDirigeant,
                            ),
                          const TitreSectionMaquette(
                            titre: 'Programme',
                            haut: 20,
                          ),
                          if (_programme.isEmpty)
                            const EtatVideMaquette(message: 'Aucun élément')
                          else
                            ListeMaquette(
                              enfants: [
                                for (var i = 0; i < _programme.length; i++)
                                  LigneMaquette(
                                    icone: 'calendar',
                                    titre:
                                        '${_programme[i].ordre}. '
                                        '${_programme[i].titre}',
                                    sousTitre: [
                                      if ((_programme[i].intervenant ?? '')
                                          .trim()
                                          .isNotEmpty)
                                        _programme[i].intervenant!.trim(),
                                      if (_programme[i].dureeMinutes != null)
                                        dureeMinutes(
                                          _programme[i].dureeMinutes!,
                                        ),
                                      if ((_programme[i].description ?? '')
                                          .trim()
                                          .isNotEmpty)
                                        _programme[i].description!.trim(),
                                    ].join(', '),
                                    separateur: i < _programme.length - 1,
                                  ),
                              ],
                            ),
                          if (peutGerer)
                            ListeMaquette(
                              enfants: [
                                LigneMaquette(
                                  icone: 'plus',
                                  titre: 'Ajouter un élément',
                                  separateur: false,
                                  onTap: _ajouterElement,
                                ),
                              ],
                            ),
                          const TitreSectionMaquette(
                            titre: 'Participants pointés',
                            haut: 20,
                          ),
                          if (_participants.isEmpty)
                            const EtatVideMaquette(
                              message: 'Aucun participant pointé',
                            )
                          else
                            ListeMaquette(
                              enfants: [
                                for (var i = 0; i < _participants.length; i++)
                                  LigneMaquette(
                                    debut: MaquetteAvatar(
                                      nom: _participants[i].membreNom ?? '',
                                      taille: 40,
                                    ),
                                    titre: _participants[i].membreNom ?? '',
                                    valeur: _participants[i].statutLabel,
                                    separateur: i < _participants.length - 1,
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}
