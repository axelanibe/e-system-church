import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/us_restantes.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';

/// Visiteurs du culte, maquette. Nom, contact, lieu
/// d'habitation, suivi facultatif. Salué et suivi par puces.
/// Devenir membre seulement avec accord coché.
class VisiteursScreen extends StatelessWidget {
  const VisiteursScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
      ),
      body: ContenuVisiteursMaquette(),
    );
  }
}

/// Contenu Visiteurs sans barre de titre, réutilisé en segment
/// dans l'écran Cultes.
class ContenuVisiteursMaquette extends StatefulWidget {
  const ContenuVisiteursMaquette({super.key});

  @override
  State<ContenuVisiteursMaquette> createState() =>
      _ContenuVisiteursMaquetteState();
}

const _suivis = <String, String>{
  'aucun': 'Aucun suivi',
  'appel': 'Appel',
  'message': 'Message',
  'visite': 'Visite',
};

class _ContenuVisiteursMaquetteState extends State<ContenuVisiteursMaquette> {
  final _nom = TextEditingController();
  final _contact = TextEditingController();
  final _lieu = TextEditingController();
  String _suivi = 'aucun';
  final _recherche = TextEditingController();
  String _requete = '';
  String _filtre = 'tous';

  bool _chargement = true;
  bool _envoi = false;
  String? _erreur;
  List<Visiteur> _visiteurs = const [];
  List<Member> _membres = const [];
  Culte? _culte;
  String? _responsableChoisiId;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _nom.dispose();
    _contact.dispose();
    _lieu.dispose();
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final cultes = await api.getCultes();
      final maintenant = DateTime.now();
      final futurs =
          cultes.where((c) {
              final date = c.date;
              return date != null && date.isAfter(maintenant);
            }).toList()
            ..sort((a, b) => a.date!.compareTo(b.date!));
      final culte = futurs.isEmpty ? null : futurs.first;
      final visiteurs = await api.getVisiteurs(culteId: culte?.id);
      var membres = const <Member>[];
      try {
        membres = await chargerTousMembres(api);
      } catch (_) {
        membres = const [];
      }
      if (!mounted) return;
      setState(() {
        _culte = culte;
        _visiteurs = visiteurs;
        _membres = membres;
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

  String? get _responsableId {
    if (_responsableChoisiId != null) return _responsableChoisiId;
    for (final v in _visiteurs) {
      if (v.responsableMemberId != null) return v.responsableMemberId;
    }
    return null;
  }

  String? get _responsableNom {
    final id = _responsableId;
    if (id == null) return null;
    for (final m in _membres) {
      if (m.id == id) return m.fullName;
    }
    return null;
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _ajouter() async {
    if (_nom.text.trim().length < 2) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nom du visiteur requis.')));
      return;
    }
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.createVisiteur(
        nom: _nom.text.trim(),
        telephone: _opt(_contact),
        lieuHabitation: _opt(_lieu),
        suivi: _suivi,
        culteId: _culte?.id,
        responsableMemberId: _responsableId,
      );
      _nom.clear();
      _contact.clear();
      _lieu.clear();
      if (!mounted) return;
      setState(() {
        _suivi = 'aucun';
        _envoi = false;
      });
      showSuccess(context, 'Visiteur ajouté.');
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() => _envoi = false);
      showApiError(context, e);
    }
  }

  Future<void> _basculerSalue(Visiteur v) async {
    try {
      await context.read<AppState>().api.updateVisiteur(v.id, salue: !v.salue);
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<String?> _choisirSuivi(String actuel) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Suivi facultatif',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                for (final entree in _suivis.entries)
                  LigneMaquette(
                    titre: entree.value,
                    separateur: false,
                    fin:
                        entree.key == actuel
                            ? const IconeLucide(
                              nom: 'check',
                              taille: 22,
                              couleur: PaletteEsc.bleu,
                            )
                            : null,
                    onTap: () => Navigator.of(sheetContext).pop(entree.key),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
  }

  Future<void> _changerSuivi(Visiteur v) async {
    final choix = await _choisirSuivi(v.suivi);
    if (choix == null || choix == v.suivi || !mounted) return;
    try {
      await context.read<AppState>().api.updateVisiteur(v.id, suivi: choix);
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _nommerResponsable() async {
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Nommer une personne',
      membres: _membres,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    setState(() => _responsableChoisiId = membre.id);
    try {
      final api = context.read<AppState>().api;
      for (final v in _visiteurs) {
        if (v.responsableMemberId != membre.id) {
          await api.updateVisiteur(v.id, responsableMemberId: membre.id);
        }
      }
      if (!mounted) return;
      showSuccess(context, 'Responsable nommé.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _devenirMembre(Visiteur v) async {
    Member? membre;
    var accord = false;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: const Text('Devenir membre'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MaquetteNomUneLigne(
                        texte: v.nom,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ChampListeMaquette(
                        libelle: 'Membre existant',
                        valeur: membre?.fullName ?? 'Choisir un membre',
                        onTap: () async {
                          final choisi = await choisirMembreEsc(
                            context: dialogContext,
                            titre: 'Choisir un membre',
                            membres: _membres,
                            messageVide: 'Aucun membre.',
                          );
                          if (choisi != null) {
                            setDialogState(() => membre = choisi);
                          }
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: accord,
                        onChanged:
                            (valeur) =>
                                setDialogState(() => accord = valeur ?? false),
                        title: const Text(
                          'Aucun compte membre créé sans accord',
                          style: TextStyle(fontFamily: 'Inter', fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          accord && membre != null
                              ? () => Navigator.of(dialogContext).pop(true)
                              : null,
                      child: const Text('Confirmer'),
                    ),
                  ],
                ),
          ),
    );
    if (confirme != true || membre == null || !mounted) return;
    try {
      await context.read<AppState>().api.devenirMembre(
        v.id,
        membre!.id,
        accord: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Visiteur devenu membre.');
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _actionsVisiteur(Visiteur v) async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: MaquetteNomUneLigne(
                    texte: v.nom,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                if (v.statut != 'devenu_membre')
                  LigneMaquette(
                    icone: 'user-check',
                    titre: 'Devenir membre',
                    separateur: false,
                    onTap: () => Navigator.of(sheetContext).pop('membre'),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (choix == 'membre' && mounted) await _devenirMembre(v);
  }

  Future<void> _ouvrirFormulaire(AppState state) async {
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Visiteur',
      builder:
          (sheetContext) => StatefulBuilder(
            builder:
                (context, setSheetState) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ChampMaquette(
                      libelle: 'Nom du visiteur',
                      controller: _nom,
                      action: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _ChampMaquette(
                      libelle: 'Contact',
                      controller: _contact,
                      clavier: TextInputType.phone,
                      action: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _ChampMaquette(
                      libelle: "Lieu d'habitation",
                      controller: _lieu,
                      action: TextInputAction.done,
                    ),
                    const SizedBox(height: 12),
                    _ChampListeMaquette(
                      libelle: 'Suivi facultatif',
                      valeur: _suivis[_suivi]!,
                      onTap: () async {
                        final choix = await _choisirSuivi(_suivi);
                        if (choix != null && mounted) {
                          setState(() => _suivi = choix);
                          setSheetState(() {});
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: BoutonSmartCompact(
                        icone: 'user-plus',
                        libelle: 'Ajouter',
                        tooltip: 'Ajouter le visiteur',
                        onTap:
                            _envoi || state.lectureSeule
                                ? null
                                : () async {
                                  await _ajouter();
                                  if (sheetContext.mounted &&
                                      _nom.text.trim().isEmpty) {
                                    Navigator.of(sheetContext).pop();
                                  }
                                },
                      ),
                    ),
                  ],
                ),
          ),
    );
  }

  Future<void> _surplusVisiteurs() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: _responsableNom ?? 'Visiteurs',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'flag',
                titre:
                    _responsableNom == null
                        ? 'Nommer le responsable'
                        : 'Remplacer le responsable',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('responsable'),
              ),
            ],
          ),
    );
    if (choix == 'responsable' && mounted) await _nommerResponsable();
  }

  List<Visiteur> get _visibles {
    final requete = normaliserSansAccentsMaquette(_requete.trim());
    return _visiteurs.where((v) {
      if (_filtre == 'a_saluer' && v.salue) return false;
      if (_filtre == 'salues' && !v.salue) return false;
      if (_filtre == 'suivi' && v.suivi == 'aucun') return false;
      if (_filtre == 'membres' && v.statut != 'devenu_membre') return false;
      if (requete.isEmpty) return true;
      return normaliserSansAccentsMaquette(
        '${v.nom} ${v.telephone ?? ''} ${v.lieuHabitation ?? ''}',
      ).contains(requete);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (_chargement) return const AppLoading();
    if (_erreur != null) {
      return AppError(message: _erreur!, onRetry: _charger);
    }
    final aSaluer = _visiteurs.where((v) => !v.salue).length;
    final visibles = _visibles;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          RechercheMaquette(
            controller: _recherche,
            libelleAccessible: 'Rechercher un visiteur',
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
                  valeur: 'a_saluer',
                  libelle: 'À saluer',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'salues',
                  libelle: 'Salués',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'suivi',
                  libelle: 'Avec suivi',
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'membres',
                  libelle: 'Devenus membres',
                ),
              ],
              onChanged: (v) => setState(() => _filtre = v),
            ),
          ),
          const SizedBox(height: 10),
          CartesChiffresCompactes(
            chiffres: [
              ChiffreCompact(
                valeur: '${_visiteurs.length}',
                libelle: 'Total',
                icone: 'users',
                actif: _filtre == 'tous',
                onTap: () => setState(() => _filtre = 'tous'),
              ),
              ChiffreCompact(
                valeur: '$aSaluer',
                libelle: 'À saluer',
                icone: 'hand',
                actif: _filtre == 'a_saluer',
                onTap: () => setState(() => _filtre = 'a_saluer'),
              ),
              ChiffreCompact(
                valeur: '${_visiteurs.length - aSaluer}',
                libelle: 'Salués',
                icone: 'check',
                actif: _filtre == 'salues',
                onTap: () => setState(() => _filtre = 'salues'),
              ),
              ChiffreCompact(
                valeur: '${visibles.length}',
                libelle: 'Affichés',
                icone: 'search',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Spacer(),
              BoutonSurplusCompact(onTap: _surplusVisiteurs),
              const SizedBox(width: 8),
              BoutonSmartCompact(
                libelle: 'Visiteur',
                tooltip: 'Ajouter le visiteur',
                onTap:
                    state.lectureSeule ? null : () => _ouvrirFormulaire(state),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visibles.isEmpty)
            const EtatVideMaquette(message: 'Aucun visiteur')
          else
            ListeMaquette(
              bas: 0,
              enfants: [
                for (var i = 0; i < visibles.length; i++)
                  _ligneVisiteur(visibles[i], i, visibles.length),
              ],
            ),
        ],
      ),
    );
  }

  Widget _ligneVisiteur(Visiteur v, int index, int total) {
    final suivi = v.suivi;
    final dessous = [
      if (suivi != 'aucun') _suivis[suivi] ?? suivi,
      if ((v.telephone ?? '').trim().isNotEmpty) v.telephone!.trim(),
      if ((v.lieuHabitation ?? '').trim().isNotEmpty) v.lieuHabitation!.trim(),
    ].join(' · ');
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MaquetteNomUneLigne(
                      texte: v.nom,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dessous,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _PuceMaquette(
                          libelle: 'Salué',
                          icone: v.salue ? 'check' : null,
                          bleu: !v.salue,
                          onTap: () => _basculerSalue(v),
                        ),
                        _PuceMaquette(
                          libelle:
                              suivi == 'aucun'
                                  ? 'Suivi'
                                  : 'Suivi · ${_suivis[suivi] ?? suivi}',
                          bleu: false,
                          onTap: () => _changerSuivi(v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              BoutonSurplusCompact(
                tooltip: 'Plus d’actions, ${v.nom}',
                fondSurface: true,
                onTap: () => _actionsVisiteur(v),
              ),
            ],
          ),
        ),
        if (index < total - 1)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }
}

class _PuceMaquette extends StatelessWidget {
  final String libelle;
  final String? icone;
  final bool bleu;
  final VoidCallback onTap;

  const _PuceMaquette({
    required this.libelle,
    required this.bleu,
    required this.onTap,
    this.icone,
  });

  @override
  Widget build(BuildContext context) {
    final couleurTexte = bleu ? PaletteEsc.blanc : PaletteEsc.texteSecondaire;
    return Semantics(
      button: true,
      label: libelle,
      child: Material(
        color: bleu ? PaletteEsc.bleu : PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icone != null) ...[
                  IconeLucide(nom: icone!, taille: 15, couleur: couleurTexte),
                  const SizedBox(width: 5),
                ],
                Text(
                  libelle,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: couleurTexte,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChampMaquette extends StatelessWidget {
  final String libelle;
  final TextEditingController controller;
  final TextInputType? clavier;
  final TextInputAction? action;

  const _ChampMaquette({
    required this.libelle,
    required this.controller,
    this.clavier,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: clavier,
          textInputAction: action,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15.5,
            color: PaletteEsc.texte,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: PaletteEsc.blanc,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.ligne),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PaletteEsc.bleu, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChampListeMaquette extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback onTap;

  const _ChampListeMaquette({
    required this.libelle,
    required this.valeur,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: PaletteEsc.surface,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      valeur,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const IconeLucide(
                    nom: 'chevron-down',
                    taille: 20,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
