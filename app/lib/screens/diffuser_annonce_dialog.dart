import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/cultes_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../models/cultes.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';

/// Publier, trois chemins distincts, aucun mélange.
/// Culte, serveur cultes, Prochain culte et Cultes.
/// Activité, serveur activités, Activités accueil fidèle.
/// Annonce, serveur annonces, annonces et notifications.
/// Même écran mère et tutelle, aucune écriture explicative.
const List<String> typesCultePublier = [
  'Culte de dimanche',
  'Veillée de prière',
  'Culte de semaine',
  'Culte de jeunesse',
  'Culte des récoltes',
];
const List<String> typesActivitePublier = [
  'Campagne',
  'Jeunesse',
  'Cellule',
  'Formation',
  'Musical',
  'Social',
  'Programme',
  'Activité',
];

/// Ancien nom gardé pour les tests existants.
const List<String> typesPublierMaquette = typesActivitePublier;

Future<void> diffuserAnnonce(BuildContext context) async {
  await Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const PublierScreen()));
}

class PublierScreen extends StatefulWidget {
  const PublierScreen({super.key});

  @override
  State<PublierScreen> createState() => _PublierScreenState();
}

class _PublierScreenState extends State<PublierScreen> {
  final _titre = TextEditingController();
  final _theme = TextEditingController();
  final _orateur = TextEditingController();
  final _dirigeant = TextEditingController();
  final _lieu = TextEditingController();
  final _titreAnnonce = TextEditingController();
  final _message = TextEditingController();
  int _onglet = 0;
  String _destinataires = 'eglise';
  String _typeCulte = 'Culte de dimanche';
  String _typeActivite = 'Activité';
  String get _type => _onglet == 0 ? _typeCulte : _typeActivite;
  DateTime? _date;
  TimeOfDay _debut = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _fin = const TimeOfDay(hour: 11, minute: 0);
  String _programmation = 'date';
  bool _envoi = false;
  String? _erreur;

  int get _minutesDebut => _debut.hour * 60 + _debut.minute;
  int get _minutesFin => _fin.hour * 60 + _fin.minute;
  bool get _finValide => _onglet == 1 || _minutesFin > _minutesDebut;

  @override
  void dispose() {
    _titre.dispose();
    _theme.dispose();
    _orateur.dispose();
    _dirigeant.dispose();
    _lieu.dispose();
    _titreAnnonce.dispose();
    _message.dispose();
    super.dispose();
  }

  String _deux(int v) => v.toString().padLeft(2, '0');

  String _heureTexte(TimeOfDay heure) =>
      '${_deux(heure.hour)}:${_deux(heure.minute)}';

  String _isoMural(DateTime date, TimeOfDay heure) =>
      '${date.year}-${_deux(date.month)}-${_deux(date.day)} '
      '${_heureTexte(heure)}';

  String? _texteOuNull(String valeur) {
    final texte = valeur.trim();
    return texte.isEmpty ? null : texte;
  }

  Widget _cocheBleue() => Container(
    width: 34,
    height: 34,
    decoration: const BoxDecoration(
      color: PaletteEsc.bleu,
      shape: BoxShape.circle,
    ),
    child: const Center(
      child: IconeLucide(nom: 'check', taille: 20, couleur: PaletteEsc.blanc),
    ),
  );

  Future<void> _choisirType() async {
    final types = _onglet == 0 ? typesCultePublier : typesActivitePublier;
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Type',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < types.length; i++)
                LigneMaquette(
                  icone: 'calendar',
                  titre: types[i],
                  separateur: i < types.length - 1,
                  fin: _type == types[i] ? _cocheBleue() : null,
                  onTap: () => Navigator.of(sheetContext).pop(types[i]),
                ),
            ],
          ),
    );
    if (choix != null && mounted) {
      setState(() {
        if (_onglet == 0) {
          _typeCulte = choix;
        } else {
          _typeActivite = choix;
        }
      });
    }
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
                titre: 'Daté, une seule fois',
                fin: _programmation == 'date' ? _cocheBleue() : null,
                onTap: () => Navigator.of(sheetContext).pop('date'),
              ),
              LigneMaquette(
                icone: 'calendar',
                titre: 'Récurrent, chaque semaine',
                separateur: false,
                fin: _programmation == 'recurrent' ? _cocheBleue() : null,
                onTap: () => Navigator.of(sheetContext).pop('recurrent'),
              ),
            ],
          ),
    );
    if (choix != null && mounted) {
      setState(() => _programmation = choix);
    }
  }

  Future<void> _choisirDate() async {
    final maintenant = DateTime.now();
    final choisie = await showDatePicker(
      context: context,
      initialDate: _date ?? maintenant,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('fr'),
      helpText: 'Date',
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

  Future<bool> _confirmerConflits(List<ConflitCulte> conflits) async {
    final choix = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Conflit'),
            content: Text(
              conflits
                  .map(
                    (conflit) =>
                        '${conflit.titre}, '
                        '${conflit.raisons.map(raisonConflitLibelle).join(', ')}',
                  )
                  .join('\n'),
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

  Future<void> _choisirDestinataires() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Destinataires',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'church',
                titre:
                    context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libellePossessif ??
                    'Mon église',
                fin: _destinataires == 'eglise' ? _cocheBleue() : null,
                onTap: () => Navigator.of(sheetContext).pop('eglise'),
              ),
              LigneMaquette(
                icone: 'users',
                titre:
                    context
                        .read<AppState>()
                        .church
                        ?.organisation
                        .libelleSousTutellePluriel ??
                    'Églises sous tutelle',
                separateur: false,
                fin: _destinataires == 'reseau' ? _cocheBleue() : null,
                onTap: () => Navigator.of(sheetContext).pop('reseau'),
              ),
            ],
          ),
    );
    if (choix != null && mounted) {
      setState(() => _destinataires = choix);
    }
  }

  Future<void> _publierAnnonce() async {
    if (_envoi) return;
    if (_titreAnnonce.text.trim().length < 2 ||
        _message.text.trim().length < 2) {
      setState(() {
        _erreur =
            _titreAnnonce.text.trim().length < 2
                ? 'Titre requis.'
                : 'Message requis.';
      });
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().api.createAnnonce(
        title: _titreAnnonce.text.trim(),
        body: _message.text.trim(),
        broadcast: _destinataires == 'reseau',
      );
      if (!mounted) return;
      showSuccess(context, 'Publié.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _publier() async {
    if (_onglet == 2) {
      await _publierAnnonce();
      return;
    }
    if (_envoi) return;
    if (_titre.text.trim().isEmpty || _date == null || !_finValide) {
      setState(() {
        _erreur =
            _titre.text.trim().isEmpty
                ? 'Titre requis.'
                : _date == null
                ? 'Date requise.'
                : 'Heure de fin après heure de début.';
      });
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final debut = _isoMural(_date!, _debut);
      if (_onglet == 1) {
        // Activité seulement, jamais un culte.
        await api.createActivite(
          titre: _titre.text.trim(),
          description: _texteOuNull(_theme.text),
          dateHeure: debut,
          lieu: _texteOuNull(_lieu.text),
          responsable: _texteOuNull(_dirigeant.text),
          type: _typeActivite,
          statut: 'publié',
          visibilite: 'membres',
        );
        if (!mounted) return;
        showSuccess(context, 'Publié.');
        Navigator.of(context).pop(true);
        return;
      }
      final fin = _isoMural(_date!, _fin);
      final conflits = await api.getConflitsCulte(
        debut: debut,
        fin: fin,
        lieu: _texteOuNull(_lieu.text),
        dirigeant: _texteOuNull(_dirigeant.text),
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
      await api.createCulte(
        titre: _titre.text.trim(),
        dateHeure: debut,
        dateHeureFin: fin,
        lieu: _texteOuNull(_lieu.text),
        orateur: _texteOuNull(_orateur.text),
        theme: _texteOuNull(_theme.text),
        dirigeant: _texteOuNull(_dirigeant.text),
        programmation: _programmation,
        typeLibelle: _typeCulte,
      );
      if (!mounted) return;
      showSuccess(context, 'Publié.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _champ({
    required String libelle,
    TextEditingController? controller,
    String? valeur,
    VoidCallback? onTap,
    bool centre = false,
    int lignes = 1,
    TextCapitalization textCapitalization = TextCapitalization.sentences,
  }) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PaletteEsc.ligne),
      ),
      child: Center(
        child:
            controller != null
                ? TextField(
                  controller: controller,
                  minLines: lignes,
                  maxLines: lignes == 1 ? 1 : null,
                  textCapitalization: textCapitalization,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: PaletteEsc.texte,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                  ),
                )
                : SizedBox(
                  width: double.infinity,
                  child: Text(
                    valeur ?? '',
                    maxLines: 1,
                    textAlign: centre ? TextAlign.center : TextAlign.left,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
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

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).padding.bottom;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: const AppBarMaquette(title: Text('Publier')),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: [
                  SegmentsMaquette(
                    libelles: const ['Culte', 'Activité', 'Annonce'],
                    index: _onglet,
                    onChanged:
                        (i) => setState(() {
                          _onglet = i;
                          _erreur = null;
                        }),
                  ),
                  const SizedBox(height: 14),
                  if (_onglet == 2) ...[
                    _champ(libelle: 'Titre', controller: _titreAnnonce),
                    _champ(libelle: 'Message', controller: _message, lignes: 5),
                    _champ(
                      libelle: 'Destinataires',
                      valeur:
                          _destinataires == 'reseau'
                              ? (context
                                      .read<AppState>()
                                      .church
                                      ?.organisation
                                      .libelleSousTutellePluriel ??
                                  'Églises sous tutelle')
                              : (context
                                      .read<AppState>()
                                      .church
                                      ?.organisation
                                      .libellePossessif ??
                                  'Mon église'),
                      onTap: _choisirDestinataires,
                    ),
                  ] else ...[
                    ListeMaquette(
                      enfants: [
                        LigneMaquette(
                          icone: 'calendar',
                          titre: _type,
                          separateur: false,
                          fin: const Text(
                            'Changer',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.bleu,
                            ),
                          ),
                          onTap: _choisirType,
                        ),
                      ],
                    ),
                    _champ(libelle: 'Titre', controller: _titre),
                    _champ(
                      libelle: 'Date',
                      valeur:
                          _date == null
                              ? ''
                              : '${_deux(_date!.day)}/${_deux(_date!.month)}/${_date!.year}',
                      onTap: _choisirDate,
                    ),
                    _champ(
                      libelle: 'Heure de début',
                      valeur: _heureTexte(_debut),
                      centre: true,
                      onTap: () => _choisirHeure(true),
                    ),
                    if (_onglet == 0)
                      _champ(
                        libelle: 'Heure de fin',
                        valeur: _heureTexte(_fin),
                        centre: true,
                        onTap: () => _choisirHeure(false),
                      ),
                    if (!_finValide)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Heure de fin après heure de début.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: PaletteEsc.rouge,
                          ),
                        ),
                      ),
                    if (_onglet == 0)
                      _champ(
                        libelle: 'Programmation',
                      valeur:
                          _programmation == 'recurrent'
                              ? 'Récurrent, chaque semaine'
                              : 'Daté, une seule fois',
                        onTap: _choisirProgrammation,
                      ),
                    _champ(
                      libelle: _onglet == 0 ? 'Thème' : 'Description',
                      controller: _theme,
                      lignes: _onglet == 0 ? 1 : 3,
                    ),
                    if (_onglet == 0)
                      _champ(
                        libelle: 'Orateur',
                        controller: _orateur,
                        textCapitalization: TextCapitalization.words,
                      ),
                    _champ(
                      libelle: _onglet == 0 ? 'Dirigeant' : 'Responsable',
                      controller: _dirigeant,
                      textCapitalization: TextCapitalization.words,
                    ),
                    _champ(libelle: 'Lieu', controller: _lieu),
                  ],
                  if (_erreur != null)
                    Text(
                      _erreur!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, 10, 14, bas + 12),
              child: Material(
                color: PaletteEsc.bleu,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _envoi ? null : _publier,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    alignment: Alignment.center,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconeLucide(
                          nom: 'check',
                          taille: 22,
                          couleur: PaletteEsc.blanc,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Publier',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.blanc,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
