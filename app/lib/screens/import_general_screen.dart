import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../services/ocr_recu.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/quota_avertissement.dart';
import 'import_membres_screen.dart';

/// Import général : Membres, Groupes, Finances, Reçus, Cultes, Annexes.
/// Même écran téléphone et logiciel, même compte, données synchronisées
/// par le serveur. Modèles CSV et XLSX, correspondance des colonnes,
/// aperçu erreurs doublons totaux sans écriture, confirmation,
/// rapport, historique, annulation du lot.
/// Membres garde l'écran existant, sans régression.
class ImportGeneralScreen extends StatelessWidget {
  const ImportGeneralScreen({super.key, this.embarque = false});

  /// Vrai dans le logiciel : pas de barre d'application, le cadre
  /// bureau fournit déjà l'en-tête.
  final bool embarque;

  static const _types = <(String, String, String, IconData)>[
    ('membres', 'Membres', 'Fidèles CSV ou XLSX', Icons.people_outline),
    (
      'groupes',
      'Groupes',
      'Départements, familles, cellules, tribus',
      Icons.groups_outlined,
    ),
    (
      'finances',
      'Finances',
      'Recettes, dépenses, soldes d’ouverture',
      Icons.account_balance_wallet_outlined,
    ),
    (
      'recus',
      'Reçus',
      'PDF ou image, champs relus',
      Icons.receipt_long_outlined,
    ),
    ('cultes', 'Cultes', 'Cultes et présences', Icons.event_outlined),
    (
      'annexes',
      'Annexes',
      'Temples annexes, validation mère',
      Icons.church_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final peutAvoirAnnexes =
        context.watch<AppState>().church?.peutAvoirAnnexes ?? false;
    final types = _types.where((t) => peutAvoirAnnexes || t.$1 != 'annexes');
    final large = MediaQuery.sizeOf(context).width >= 900;
    final contenu = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (embarque) ...[
          const Text(
            'Import général',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
        ],
        const Text(
          'Aperçu avant tout import. Rien n’est écrit sans confirmation.',
          style: TextStyle(color: PaletteEsc.texteSecondaire),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: large ? 3 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: large ? 3.6 : 1.32,
          children: [
            for (final t in types)
              Card(
                margin: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _ouvrir(context, t.$1),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(t.$4, color: PaletteEsc.bleu, size: 26),
                        const SizedBox(height: 8),
                        Text(
                          t.$2,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.$3,
                          style: const TextStyle(
                            color: PaletteEsc.texteSecondaire,
                            fontSize: 12,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed:
                  () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const _HistoriqueImportGeneral(),
                    ),
                  ),
              icon: const Icon(Icons.history_outlined, size: 18),
              label: const Text('Historique'),
            ),
            if (peutAvoirAnnexes)
              OutlinedButton.icon(
                onPressed:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const _AnnexesEnAttente(),
                      ),
                    ),
                icon: const Icon(Icons.how_to_reg_outlined, size: 18),
                label: const Text('Annexes en attente'),
              ),
          ],
        ),
      ],
    );
    if (embarque) return Material(color: PaletteEsc.blanc, child: contenu);
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Import général')),
      body: contenu,
    );
  }

  void _ouvrir(BuildContext context, String type) {
    final page = switch (type) {
      'membres' => const ImportMembresScreen(),
      'recus' => const _ImportRecuScreen(),
      _ => _ImportListeScreen(type: type),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

/// Champs par type, miroir des définitions serveur.
const Map<String, Map<String, String>> _champsParType = {
  'groupes': {
    'type_groupe': 'Type (departement, famille, cellule, tribu)',
    'nom': 'Nom',
    'description': 'Description',
    'responsable': 'Responsable (nom du membre)',
    'quartier': 'Quartier',
    'jour_reunion': 'Jour de réunion',
    'heure_reunion': 'Heure de réunion',
    'adresse': 'Adresse',
    'telephone': 'Téléphone',
    'membres': 'Membres (noms séparés par |)',
  },
  'finances': {
    'sens': 'Sens (recette, depense, solde_ouverture)',
    'date': 'Date (AAAA-MM-JJ)',
    'montant': 'Montant FCFA',
    'categorie': 'Catégorie',
    'membre': 'Membre (nom)',
    'mode_paiement': 'Mode de paiement',
    'reference': 'Référence',
    'motif': 'Motif / note',
  },
  'cultes': {
    'titre': 'Titre',
    'date': 'Date (AAAA-MM-JJ)',
    'heure_debut': 'Heure début (HH:MM)',
    'heure_fin': 'Heure fin (HH:MM)',
    'lieu': 'Lieu',
    'orateur': 'Orateur',
    'theme': 'Thème',
    'presents': 'Présents (noms séparés par |)',
  },
  'annexes': {
    'nom': 'Nom du temple annexe',
    'ville': 'Ville',
    'pays': 'Pays',
    'adresse': 'Adresse',
    'telephone': 'Téléphone',
    'email': 'E-mail',
    'responsable': 'Responsable (nom)',
  },
};

const Map<String, String> _titres = {
  'groupes': 'Importer des groupes',
  'finances': 'Importer des finances',
  'cultes': 'Importer des cultes',
  'annexes': 'Importer des annexes',
};

String _normaliserEntete(String h) => h
    .toLowerCase()
    .replaceAll(RegExp('[àáâä]'), 'a')
    .replaceAll(RegExp('[èéêë]'), 'e')
    .replaceAll(RegExp('[ìíîï]'), 'i')
    .replaceAll(RegExp('[òóôö]'), 'o')
    .replaceAll(RegExp('[ùúûü]'), 'u')
    .replaceAll('ç', 'c')
    .trim()
    .replaceAll(RegExp(r'[\s-]+'), '_');

String _celluleEnTexte(Data? cellule) {
  final v = cellule?.value;
  if (v == null) return '';
  if (v is TextCellValue) return v.value.text ?? '';
  if (v is DateCellValue) {
    final d = v.asDateTimeUtc();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
  if (v is IntCellValue) return v.value.toString();
  if (v is DoubleCellValue) {
    return v.value == v.value.truncateToDouble()
        ? v.value.truncate().toString()
        : v.value.toString();
  }
  if (v is BoolCellValue) return v.value.toString();
  return v.toString();
}

class _ImportListeScreen extends StatefulWidget {
  const _ImportListeScreen({required this.type});
  final String type;

  @override
  State<_ImportListeScreen> createState() => _ImportListeScreenState();
}

class _ImportListeScreenState extends State<_ImportListeScreen> {
  String? _nomFichier;
  String? _contenuCsv;
  List<Map<String, String>>? _lignesXlsx;
  List<String> _colonnes = [];
  Map<String, String> _mapping = {};
  Map<String, dynamic>? _apercu;
  Map<String, dynamic>? _rapport;
  bool _enCours = false;

  Map<String, String> get _champs => _champsParType[widget.type]!;
  Map<String, String> get _mappingUtile => {
    for (final e in _mapping.entries)
      if (e.value.isNotEmpty) e.key: e.value,
  };

  Future<void> _modeleCsv() async {
    setState(() => _enCours = true);
    try {
      final bytes = await context
          .read<AppState>()
          .api
          .telechargerModeleImportGeneral(widget.type);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: 'modele-import-${widget.type}.csv',
              mimeType: 'text/csv',
            ),
          ],
          subject: 'Modèle import ${widget.type}',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _modeleXlsx() async {
    try {
      final excel = Excel.createExcel();
      final feuille = excel[excel.getDefaultSheet() ?? 'Sheet1'];
      feuille.appendRow([
        for (final champ in _champs.keys) TextCellValue(champ),
      ]);
      final octets = excel.encode();
      if (octets == null) throw 'Modèle XLSX impossible à créer.';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(octets),
              name: 'modele-import-${widget.type}.xlsx',
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          subject: 'Modèle import ${widget.type}',
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _choisirFichier() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final fichier = result.files.single;
    final bytes = fichier.bytes;
    if (bytes == null) {
      if (mounted) {
        showApiError(
          context,
          'Impossible de lire ce fichier sur cet appareil.',
        );
      }
      return;
    }
    try {
      if (fichier.name.toLowerCase().endsWith('.xlsx')) {
        final lignes = _lireXlsx(bytes);
        if (lignes.isEmpty) throw 'Le fichier XLSX est vide.';
        setState(() {
          _nomFichier = fichier.name;
          _contenuCsv = null;
          _lignesXlsx = lignes;
          _colonnes = lignes.first.keys.toList();
          _mapping = _mappingAuto(_colonnes);
          _apercu = null;
          _rapport = null;
        });
      } else {
        final texte = utf8.decode(bytes).replaceAll('﻿', '');
        final premiere = texte
            .split(RegExp(r'\r\n|\n|\r'))
            .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
        if (premiere.isEmpty) throw 'Le fichier CSV est vide.';
        final sep = premiere.contains(';') ? ';' : ',';
        final colonnes = premiere.split(sep).map((c) => c.trim()).toList();
        setState(() {
          _nomFichier = fichier.name;
          _contenuCsv = texte;
          _lignesXlsx = null;
          _colonnes = colonnes;
          _mapping = _mappingAuto(colonnes);
          _apercu = null;
          _rapport = null;
        });
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  List<Map<String, String>> _lireXlsx(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw 'Le fichier XLSX ne contient aucune feuille.';
    }
    final lignes = excel.tables.values.first.rows;
    final debut = lignes.indexWhere(
      (r) => r.any((c) => _celluleEnTexte(c).trim().isNotEmpty),
    );
    if (debut < 0) throw 'Le fichier XLSX est vide.';
    final entetes =
        lignes[debut].map((c) => _celluleEnTexte(c).trim()).toList();
    final sorties = <Map<String, String>>[];
    for (var i = debut + 1; i < lignes.length; i++) {
      final ligne = <String, String>{};
      var vide = true;
      for (var j = 0; j < entetes.length; j++) {
        final valeur =
            j < lignes[i].length ? _celluleEnTexte(lignes[i][j]).trim() : '';
        if (valeur.isNotEmpty) vide = false;
        if (entetes[j].isNotEmpty) ligne[entetes[j]] = valeur;
      }
      if (!vide) sorties.add(ligne);
    }
    return sorties;
  }

  Map<String, String> _mappingAuto(List<String> colonnes) => {
    for (final colonne in colonnes)
      colonne:
          _champs.containsKey(_normaliserEntete(colonne))
              ? _normaliserEntete(colonne)
              : '',
  };

  Future<void> _voirApercu() async {
    setState(() => _enCours = true);
    try {
      final apercu = await context.read<AppState>().api.apercuImportGeneral(
        type: widget.type,
        contenuCsv: _contenuCsv,
        lignes: _lignesXlsx,
        mapping: _mappingUtile,
        nomFichier: _nomFichier,
      );
      setState(() => _apercu = apercu);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _confirmer() async {
    final valides = (_apercu?['valides'] as num?)?.toInt() ?? 0;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Vérifiez avant d’importer'),
            content: Text(
              '$valides ligne${valides == 1 ? '' : 's'} '
              '${valides == 1 ? 'sera créée' : 'seront créées'}. '
              'Doublons ignorés, erreurs non créées. Annulation possible ensuite.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Importer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    try {
      final rapport = await context.read<AppState>().api.confirmerImportGeneral(
        type: widget.type,
        contenuCsv: _contenuCsv,
        lignes: _lignesXlsx,
        mapping: _mappingUtile,
        nomFichier: _nomFichier,
      );
      setState(() => _rapport = rapport);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _recommencer() => setState(() {
    _nomFichier = null;
    _contenuCsv = null;
    _lignesXlsx = null;
    _colonnes = [];
    _mapping = {};
    _apercu = null;
    _rapport = null;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(title: Text(_titres[widget.type] ?? 'Import')),
      body:
          _enCours
              ? const AppLoading()
              : _rapport != null
              ? _buildRapport()
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _modeleCsv,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Modèle CSV'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _modeleXlsx,
                        icon: const Icon(Icons.table_view_outlined, size: 18),
                        label: const Text('Modèle XLSX'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _choisirFichier,
                        icon: const Icon(Icons.upload_outlined, size: 18),
                        label: const Text('Choisir un fichier'),
                      ),
                    ],
                  ),
                  if (_nomFichier != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(_nomFichier!),
                        subtitle: Text(
                          _lignesXlsx != null
                              ? '${_lignesXlsx!.length} lignes lues du fichier Excel'
                              : 'Fichier CSV',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Retirer le fichier',
                          onPressed: _recommencer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Correspondance des colonnes',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._colonnes.map(
                      (colonne) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: DropdownButtonFormField<String>(
                          initialValue: _mapping[colonne] ?? '',
                          decoration: InputDecoration(
                            labelText: colonne,
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Ignorer'),
                            ),
                            for (final e in _champs.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged:
                              (v) =>
                                  setState(() => _mapping[colonne] = v ?? ''),
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _voirApercu,
                      icon: const Icon(Icons.preview_outlined, size: 18),
                      label: const Text('Voir l’aperçu'),
                    ),
                  ],
                  if (_apercu != null) ...[
                    const SizedBox(height: 24),
                    _buildApercu(),
                  ],
                ],
              ),
    );
  }

  Widget _buildApercu() {
    final apercu = _apercu!;
    final lignes =
        (apercu['lignes'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final valides = (apercu['valides'] as num?)?.toInt() ?? 0;
    final totaux = (apercu['totaux'] as Map<String, dynamic>? ?? {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Aperçu, rien n’est encore écrit',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        QuotaAvertissement(
          quota: apercu['quota_annexes'] as Map<String, dynamic>?,
          type: 'annexes',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text('${apercu['total_lignes']} lignes')),
            Chip(label: Text('$valides à créer')),
            Chip(label: Text('${apercu['doublons']} doublons ignorés')),
            Chip(label: Text('${apercu['invalides']} en erreur')),
            for (final e in totaux.entries)
              Chip(label: Text('${e.key} : ${e.value} FCFA')),
          ],
        ),
        const SizedBox(height: 8),
        ...lignes.map((l) {
          final erreurs =
              (l['erreurs'] as List<dynamic>? ?? [])
                  .map((e) => e.toString())
                  .toList();
          final avertissements =
              (l['avertissements'] as List<dynamic>? ?? [])
                  .map((e) => e.toString())
                  .toList();
          final doublon = l['doublon'] == true;
          final valide = l['valide'] == true;
          return Card(
            child: ListTile(
              leading: Icon(
                valide
                    ? Icons.check_circle_outline
                    : doublon
                    ? Icons.copy_outlined
                    : Icons.error_outline,
                color:
                    valide
                        ? PaletteEsc.bleu
                        : doublon
                        ? PaletteEsc.texteSecondaire
                        : PaletteEsc.rouge,
              ),
              title: Text(l['libelle']?.toString() ?? 'Ligne ${l['ligne']}'),
              subtitle: Text(
                [
                  if (valide) 'Sera créé',
                  if (doublon) 'Doublon : ne sera pas créé',
                  ...erreurs,
                  ...avertissements,
                ].join(' '),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              valides > 0 && (apercu['quota_annexes'] as Map?)?['plein'] != true
                  ? _confirmer
                  : null,
          icon: const Icon(Icons.check_outlined, size: 18),
          label: const Text('Confirmer l’import'),
        ),
      ],
    );
  }

  Widget _buildRapport() {
    final rapport = _rapport!;
    final erreurs =
        (rapport['erreurs'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Import terminé',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text('${rapport['total_lignes']} lignes')),
            Chip(label: Text('${rapport['crees']} créés')),
            Chip(label: Text('${rapport['ignores']} doublons ignorés')),
            Chip(label: Text('${rapport['invalides']} en erreur')),
          ],
        ),
        if (widget.type == 'annexes') ...[
          const SizedBox(height: 12),
          const Text(
            'Annexes en attente de validation par la mère. Aucun compte créé.',
          ),
        ],
        const SizedBox(height: 12),
        ...erreurs.map(
          (e) => ListTile(
            leading: const Icon(Icons.error_outline, color: PaletteEsc.rouge),
            title: Text('Ligne ${e['ligne']}'),
            subtitle: Text(
              ((e['erreurs'] as List<dynamic>? ?? [])
                  .map((x) => x.toString())
                  .join(' ')),
            ),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Terminer'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _recommencer,
          child: const Text('Importer un autre fichier'),
        ),
      ],
    );
  }
}

/// Reçu PDF ou image : empreinte du fichier, texte lu quand le PDF en
/// contient, puis relecture champ par champ avant toute écriture.
class _ImportRecuScreen extends StatefulWidget {
  const _ImportRecuScreen();

  @override
  State<_ImportRecuScreen> createState() => _ImportRecuScreenState();
}

class _ImportRecuScreenState extends State<_ImportRecuScreen> {
  String? _nomFichier;
  String? _empreinte;
  Map<String, dynamic>? _apercu;
  bool _enCours = false;
  bool _lectureEnCours = false;
  String? _messageLecture;
  String _sens = 'recette';

  final _reference = TextEditingController();
  final _montant = TextEditingController();
  final _date = TextEditingController();
  final _membre = TextEditingController();
  final _categorie = TextEditingController();
  final _mode = TextEditingController(text: 'especes');

  @override
  void dispose() {
    for (final c in [_reference, _montant, _date, _membre, _categorie, _mode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choisir() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final fichier = result.files.single;
    final bytes = fichier.bytes;
    if (bytes == null) {
      if (mounted) showApiError(context, 'Impossible de lire ce fichier.');
      return;
    }
    final estPdf = fichier.name.toLowerCase().endsWith('.pdf');
    setState(() {
      _nomFichier = fichier.name;
      _empreinte = sha256.convert(bytes).toString();
      _apercu = null;
      _messageLecture = null;
      // Nouveau document, champs lus repartent de zéro.
      _reference.clear();
      _montant.clear();
      _date.clear();
    });
    if (estPdf) {
      final texte = _textePdf(bytes);
      setState(() {
        if (texte.trim().isEmpty) {
          _messageLecture =
              'PDF sans texte lisible. Saisie manuelle des champs.';
        } else {
          _preRemplir(texte);
          _messageLecture =
              'Champs lus dans le PDF. Relisez avant confirmation.';
        }
      });
      return;
    }
    await _lireImage(bytes, fichier.name);
  }

  /// Lecture image sur l'appareil seulement, jamais envoyée.
  /// Mobile ML Kit latin, bureau Tesseract français du système,
  /// web saisie manuelle. Aucune écriture avant confirmation.
  Future<void> _lireImage(Uint8List bytes, String nomFichier) async {
    setState(() => _lectureEnCours = true);
    try {
      final resultat = await lireTexteImageLocale(
        bytes,
        nomFichier: nomFichier,
      );
      if (!mounted) return;
      setState(() {
        if (!resultat.disponible) {
          _messageLecture = resultat.message;
        } else if (resultat.champs.vide) {
          _messageLecture =
              'Aucun champ lu dans l’image. Saisie manuelle des champs.';
        } else {
          _preRemplir(resultat.texte);
          _messageLecture =
              'Champs lus sur l’appareil. Relisez avant confirmation.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _messageLecture =
              'Lecture image impossible. Saisie manuelle des champs.';
        });
      }
    } finally {
      if (mounted) setState(() => _lectureEnCours = false);
    }
  }

  /// Texte embarqué d’un PDF simple. PDF scanné sans texte,
  /// saisie manuelle, aucune page envoyée nulle part.
  String _textePdf(Uint8List bytes) {
    final brut = latin1.decode(bytes, allowInvalid: true);
    final morceaux =
        RegExp(
          r'\(([^()]{2,})\)\s*Tj',
        ).allMatches(brut).map((m) => m.group(1) ?? '').toList();
    return morceaux.join(' ');
  }

  void _preRemplir(String texte) {
    final champs = extraireChampsRecu(texte);
    if (champs.montant != null && _montant.text.isEmpty) {
      _montant.text = '${champs.montant}';
    }
    if (champs.dateIso != null && _date.text.isEmpty) {
      _date.text = champs.dateIso!;
    }
    if (champs.reference != null && _reference.text.isEmpty) {
      _reference.text = champs.reference!;
    }
  }

  Map<String, dynamic> _champs() => {
    'nom_fichier': _nomFichier,
    'empreinte': _empreinte,
    if (_reference.text.trim().isNotEmpty) 'reference': _reference.text.trim(),
    if (int.tryParse(_montant.text.trim()) != null)
      'montant': int.parse(_montant.text.trim()),
    if (_date.text.trim().isNotEmpty) 'date': _date.text.trim(),
    if (_membre.text.trim().isNotEmpty) 'membre': _membre.text.trim(),
    'sens': _sens,
    if (_categorie.text.trim().isNotEmpty) 'categorie': _categorie.text.trim(),
    if (_mode.text.trim().isNotEmpty) 'mode_paiement': _mode.text.trim(),
  };

  Future<void> _voirApercu() async {
    setState(() => _enCours = true);
    try {
      final apercu = await context.read<AppState>().api.apercuRecuImport(
        _champs(),
      );
      setState(() => _apercu = apercu);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _confirmer(String action, [Map<String, dynamic>? cible]) async {
    setState(() => _enCours = true);
    try {
      await context.read<AppState>().api.confirmerRecuImport({
        ..._champs(),
        'action': action,
        if (cible != null) 'cible_type': cible['cible_type'],
        if (cible != null) 'cible_id': cible['id'],
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(switch (action) {
              'rattacher' => 'Justificatif rattaché.',
              'creer' => 'Écriture créée avec justificatif.',
              _ => 'Reçu ignoré, trace gardée.',
            }),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _champ(
    String libelle,
    TextEditingController controleur, {
    TextInputType? clavier,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controleur,
        keyboardType: clavier,
        decoration: InputDecoration(
          labelText: libelle,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final candidats =
        (_apercu?['candidats'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Importer un reçu')),
      body:
          _enCours
              ? const AppLoading()
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  FilledButton.icon(
                    onPressed: _choisir,
                    icon: const Icon(Icons.upload_outlined, size: 18),
                    label: const Text('Choisir PDF ou image'),
                  ),
                  if (_nomFichier != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(_nomFichier!),
                        subtitle: Text(
                          _lectureEnCours
                              ? 'Lecture locale en cours sur l’appareil.'
                              : _messageLecture ??
                                  'Relisez chaque champ avant confirmation.',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'recette', label: Text('Recette')),
                        ButtonSegment(value: 'depense', label: Text('Dépense')),
                      ],
                      selected: {_sens},
                      onSelectionChanged:
                          (s) => setState(() => _sens = s.first),
                    ),
                    const SizedBox(height: 12),
                    _champ('Référence', _reference),
                    _champ(
                      'Montant FCFA',
                      _montant,
                      clavier: TextInputType.number,
                    ),
                    _champ('Date (AAAA-MM-JJ)', _date),
                    _champ('Membre (nom)', _membre),
                    _champ('Catégorie', _categorie),
                    _champ('Mode de paiement', _mode),
                    FilledButton.icon(
                      onPressed: _lectureEnCours ? null : _voirApercu,
                      icon: const Icon(Icons.preview_outlined, size: 18),
                      label: const Text('Vérifier les doublons'),
                    ),
                  ],
                  if (_apercu != null) ...[
                    const SizedBox(height: 16),
                    if (_apercu!['doublon_empreinte'] == true)
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.copy_outlined),
                          title: Text('Fichier déjà importé'),
                          subtitle: Text('Empreinte identique, import refusé.'),
                        ),
                      )
                    else ...[
                      if (candidats.isNotEmpty) ...[
                        const Text(
                          'Écritures proches, rattacher le justificatif',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        ...candidats.map(
                          (c) => Card(
                            child: ListTile(
                              title: Text(
                                '${c['montant']} FCFA, ${c['reference'] ?? c['type'] ?? ''}',
                              ),
                              subtitle: Text(
                                '${c['date'] ?? ''} ${c['membre'] ?? ''}'
                                    .trim(),
                              ),
                              trailing: FilledButton(
                                onPressed: () => _confirmer('rattacher', c),
                                child: const Text('Rattacher'),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _confirmer('creer'),
                            icon: const Icon(Icons.add_outlined, size: 18),
                            label: const Text('Créer l’écriture'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _confirmer('ignorer'),
                            icon: const Icon(Icons.block_outlined, size: 18),
                            label: const Text('Ignorer'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
    );
  }
}

class _HistoriqueImportGeneral extends StatefulWidget {
  const _HistoriqueImportGeneral();

  @override
  State<_HistoriqueImportGeneral> createState() =>
      _HistoriqueImportGeneralState();
}

class _HistoriqueImportGeneralState extends State<_HistoriqueImportGeneral> {
  late Future<List<Map<String, dynamic>>> _futur;

  @override
  void initState() {
    super.initState();
    _futur = context.read<AppState>().api.historiqueImportsGeneraux();
  }

  Future<void> _annuler(Map<String, dynamic> import_) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Annuler ce lot ?'),
            content: const Text(
              'Seules les lignes créées par ce lot seront supprimées.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Non'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Annuler le lot'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await context.read<AppState>().api.annulerImportGeneral(
        import_['id'] as String,
      );
      setState(() {
        _futur = context.read<AppState>().api.historiqueImportsGeneraux();
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Historique des imports')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futur,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          final imports = snapshot.data ?? [];
          if (imports.isEmpty) {
            return const Center(child: Text('Aucun import pour le moment.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: imports.length,
            itemBuilder: (context, i) {
              final imp = imports[i];
              final annule = imp['statut'] == 'annule';
              return Card(
                child: ListTile(
                  leading: Icon(
                    annule ? Icons.undo_outlined : Icons.check_circle_outline,
                    color:
                        annule ? PaletteEsc.texteSecondaire : PaletteEsc.bleu,
                  ),
                  title: Text('${imp['type']} · ${imp['nom_fichier']}'),
                  subtitle: Text(
                    '${imp['crees']} créés, ${imp['ignores']} ignorés, '
                    '${imp['statut']}',
                  ),
                  trailing:
                      annule
                          ? null
                          : TextButton(
                            onPressed: () => _annuler(imp),
                            child: const Text('Annuler'),
                          ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AnnexesEnAttente extends StatefulWidget {
  const _AnnexesEnAttente();

  @override
  State<_AnnexesEnAttente> createState() => _AnnexesEnAttenteState();
}

class _AnnexesEnAttenteState extends State<_AnnexesEnAttente> {
  late Future<List<Map<String, dynamic>>> _futur;

  @override
  void initState() {
    super.initState();
    _futur = context.read<AppState>().api.annexesImportEnAttente();
  }

  Future<void> _decider(Map<String, dynamic> annexe, String decision) async {
    try {
      await context.read<AppState>().api.validerAnnexeImport(
        annexe['id'] as String,
        decision,
      );
      setState(() {
        _futur = context.read<AppState>().api.annexesImportEnAttente();
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Annexes en attente')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futur,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          final annexes = snapshot.data ?? [];
          if (annexes.isEmpty) {
            return const Center(
              child: Text('Aucune annexe en attente de validation.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: annexes.length,
            itemBuilder: (context, i) {
              final a = annexes[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.church_outlined),
                  title: Text(a['name']?.toString() ?? ''),
                  subtitle: Text(
                    [a['city'], a['country'], a['phone']]
                        .where((v) => v != null && v.toString().isNotEmpty)
                        .join(' · '),
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: () => _decider(a, 'refuser'),
                        child: const Text('Refuser'),
                      ),
                      FilledButton(
                        onPressed: () => _decider(a, 'accepter'),
                        child: const Text('Valider'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
