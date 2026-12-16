import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/validation.dart';

/// Nouveau membre, maquette exacte. Même écran mère et tutelle.
/// Nom complet dans Nom. Photo et date obligatoires.
/// Modification : même disposition, valeurs hors écran gardées.
class MemberFormScreen extends StatefulWidget {
  final Member? member;

  const MemberFormScreen({super.key, this.member});

  @override
  State<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends State<MemberFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _fonctionController = TextEditingController();
  final _posteController = TextEditingController();
  String? _sexe;
  String _statut = 'actif';
  DateTime? _dateConversion;
  DateTime? _dateMariage;
  DateTime? _birthDate;
  bool _masquerAnnee = false;
  Uint8List? _photoBytes;
  String? _photoName;
  bool _photoManquante = false;
  bool _dateManquante = false;
  List<String> _departements = const [];
  List<({String id, String nom})> _familles = const [];
  List<({String id, String nom})> _cellules = const [];
  String? _departement;
  String? _familleId;
  String? _celluleId;
  bool _celluleTouchee = false;
  bool _loading = false;
  String? _error;

  bool get _isEditing => widget.member != null;
  bool get _aPhoto => _photoBytes != null || widget.member?.photoUrl != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    if (member != null) {
      _nomController.text = member.fullName;
      _phoneController.text = member.phone ?? '';
      _birthDate = DateTime.tryParse(member.birthDate ?? '');
      _masquerAnnee = !member.anneeNaissanceVisible;
      _departement = member.department;
      _emailController.text = member.email ?? '';
      _fonctionController.text = member.fonction ?? '';
      _posteController.text = member.poste ?? '';
      _sexe = member.sexe;
      _statut = member.status;
      _dateConversion = DateTime.tryParse(member.dateConversion ?? '');
      _dateMariage = DateTime.tryParse(member.dateMariage ?? '');
    }
    final api = context.read<AppState>().api;
    api
        .getDepartements()
        .then((ds) {
          if (mounted) {
            setState(() => _departements = ds.map((d) => d.nom).toList());
          }
        })
        .catchError((_) {});
    api
        .getFamilles()
        .then((fs) {
          if (mounted) {
            setState(() => _familles = fs.map((f) => (id: f.id, nom: f.nom)).toList());
          }
        })
        .catchError((_) {});
    api
        .getCellules()
        .then((cs) {
          if (!mounted) return;
          setState(() {
            _cellules = cs.map((c) => (id: c.id, nom: c.nom)).toList();
            final actuel = member?.cellGroup;
            if (actuel != null) {
              for (final c in _cellules) {
                if (c.nom == actuel) _celluleId = c.id;
              }
            }
          });
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _nomController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _fonctionController.dispose();
    _posteController.dispose();
    super.dispose();
  }

  String get _initiales {
    final mots = _nomController.text.trim().split(RegExp(r'\s+'))
      ..removeWhere((m) => m.isEmpty);
    if (mots.isEmpty) return '';
    return mots.take(2).map((m) => m[0].toUpperCase()).join();
  }

  ImageProvider? get _photoAffichee {
    if (_photoBytes != null) return MemoryImage(_photoBytes!);
    final url = widget.member?.photoUrl;
    return url == null ? null : NetworkImage(url);
  }

  Future<void> _choisirPhoto() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = result?.files.single;
      if (file == null) return;
      if (file.size > 2 * 1024 * 1024) {
        if (mounted) {
          setState(() => _error = 'La photo doit peser 2 Mo au maximum.');
        }
        return;
      }
      if (file.bytes == null) {
        if (mounted) setState(() => _error = 'Impossible de lire ce fichier.');
        return;
      }
      setState(() {
        _photoBytes = file.bytes;
        _photoName = file.name;
        _photoManquante = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _choisirDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 30, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date de naissance',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked != null) {
      setState(() {
        _birthDate = picked;
        _dateManquante = false;
      });
    }
  }

  Future<DateTime?> _choisirDateLibre(DateTime? initiale) async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initiale ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 5),
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
  }

  String? _iso(DateTime? d) {
    if (d == null) return null;
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String? get _celluleNom {
    for (final c in _cellules) {
      if (c.id == _celluleId) return c.nom;
    }
    return _celluleTouchee ? null : widget.member?.cellGroup;
  }

  Future<void> _submit() async {
    final valide = _formKey.currentState!.validate();
    setState(() {
      _photoManquante = !_aPhoto;
      _dateManquante = _birthDate == null;
    });
    if (!valide || _photoManquante || _dateManquante) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<AppState>().api;
    final member = widget.member;
    try {
      final Member membreMaj;
      if (member != null) {
        membreMaj = await api.updateMember(
          member.id,
          fullName: _nomController.text.trim(),
          phone: _phoneController.text.trim(),
          email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
          birthDate: _iso(_birthDate),
          anneeNaissanceVisible: !_masquerAnnee,
          sexe: _sexe,
          department: _departement,
          fonction: _fonctionController.text.trim().isEmpty ? null : _fonctionController.text.trim(),
          poste: _posteController.text.trim().isEmpty ? null : _posteController.text.trim(),
          cellGroup: _celluleNom,
          status: _statut,
          dateMariage: _iso(_dateMariage),
          dateConversion: _iso(_dateConversion),
        );
      } else {
        membreMaj = await api.createMember(
          fullName: _nomController.text.trim(),
          phone: _phoneController.text.trim(),
          birthDate: _iso(_birthDate),
          anneeNaissanceVisible: !_masquerAnnee,
          department: _departement,
          cellGroup: _celluleNom,
          status: 'actif',
        );
      }
      if (_celluleId != null) {
        try {
          await api.ajouterMembreCellule(
            memberId: membreMaj.id,
            celluleId: _celluleId!,
          );
        } catch (_) {
          // Lien déjà présent en modification. Nom gardé sur la fiche.
        }
      }
      if (_familleId != null) {
        try {
          await api.ajouterMembreFamille(
            memberId: membreMaj.id,
            familleId: _familleId!,
          );
        } catch (_) {
          // Lien déjà présent en modification.
        }
      }
      if (_photoBytes != null) {
        await api.televerserPhotoMembre(
          membreMaj.id,
          bytes: _photoBytes!,
          filename: _photoName ?? 'photo.jpg',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _libelle(String texte) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      texte,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: PaletteEsc.texteSecondaire,
      ),
    ),
  );

  InputDecoration _decoration() {
    OutlineInputBorder bordure(Color couleur, [double largeur = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: couleur, width: largeur),
        );
    return InputDecoration(
      filled: true,
      fillColor: PaletteEsc.blanc,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: bordure(PaletteEsc.ligne),
      enabledBorder: bordure(PaletteEsc.ligne),
      focusedBorder: bordure(PaletteEsc.bleu, 1.5),
      errorBorder: bordure(PaletteEsc.rouge),
      focusedErrorBorder: bordure(PaletteEsc.rouge, 1.5),
      errorStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: PaletteEsc.rouge,
      ),
    );
  }

  Widget _champTexte({
    required String libelle,
    required TextEditingController controller,
    TextInputType? clavier,
    String? Function(String?)? validateur,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _libelle(libelle),
        TextFormField(
          controller: controller,
          keyboardType: clavier,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          validator: validateur,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          decoration: _decoration(),
        ),
      ],
    );
  }

  Widget _choix({
    required String libelle,
    required String aucun,
    required String? valeur,
    required List<DropdownMenuItem<String?>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _libelle(libelle),
        DropdownButtonFormField<String?>(
          initialValue: valeur,
          decoration: _decoration(),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texte,
          ),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(aucun)),
            ...items,
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _erreurSous(String texte) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      texte,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: PaletteEsc.rouge,
      ),
    ),
  );

  Widget _champDate(String libelle, DateTime? valeur, ValueChanged<DateTime?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _libelle(libelle),
        Material(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              final choisie = await _choisirDateLibre(valeur);
              if (choisie != null) onChanged(choisie);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                border: Border.all(color: PaletteEsc.ligne),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                valeur == null ? 'Choisir une date' : formatDate(valeur),
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  color: valeur == null ? PaletteEsc.texteSecondaire : PaletteEsc.texte,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _carteQr() {
    final member = widget.member!;
    final codeEglise = context.read<AppState>().church?.code;
    final qrData = codeEglise != null && codeEglise.isNotEmpty
        ? '$codeEglise:${member.matricule}'
        : member.matricule;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              border: Border.all(color: PaletteEsc.ligne),
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(data: qrData, size: 112),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _nomController.text.trim().isEmpty ? member.fullName : _nomController.text.trim(),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  member.matricule,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final departements =
        <String>{
          if (_departement != null) _departement!,
          ..._departements,
        }.toList();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        title: Text(_isEditing ? 'Modifier le membre' : 'Nouveau membre'),
      ),
      body: ZoneBoutonFlottantMaquette(
        tooltip: _isEditing ? 'Enregistrer' : 'Inscrire le membre',
        icone: 'check',
        onPressed: _loading ? null : _submit,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 176),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isEditing) ...[
                      _carteQr(),
                      const SizedBox(height: 14),
                    ],
                    _champTexte(
                      libelle: 'Nom',
                      controller: _nomController,
                      validateur:
                          (v) =>
                              (v == null || v.trim().length < 2)
                                  ? 'Entrez un nom de 2 lettres au minimum.'
                                  : null,
                    ),
                    const SizedBox(height: 14),
                    _champTexte(
                      libelle: 'Téléphone',
                      controller: _phoneController,
                      clavier: TextInputType.phone,
                      validateur: validerTelephoneCI,
                    ),
                    const SizedBox(height: 14),
                    _champTexte(
                      libelle: 'Courriel',
                      controller: _emailController,
                      clavier: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 14),
                    _choix(
                      libelle: 'Sexe',
                      aucun: 'Non précisé',
                      valeur: _sexe,
                      items: const [
                        DropdownMenuItem<String?>(value: 'M', child: Text('Homme')),
                        DropdownMenuItem<String?>(value: 'F', child: Text('Femme')),
                      ],
                      onChanged: (v) => setState(() => _sexe = v),
                    ),
                    const SizedBox(height: 14),
                    _champTexte(libelle: 'Fonction', controller: _fonctionController),
                    const SizedBox(height: 14),
                    _champTexte(libelle: 'Poste', controller: _posteController),
                    const SizedBox(height: 14),
                    _choix(
                      libelle: 'Statut',
                      aucun: 'Actif',
                      valeur: _statut,
                      items: const [
                        DropdownMenuItem<String?>(value: 'actif', child: Text('Actif')),
                        DropdownMenuItem<String?>(value: 'nouveau_converti', child: Text('Nouveau converti')),
                        DropdownMenuItem<String?>(value: 'inactif', child: Text('Inactif')),
                        DropdownMenuItem<String?>(value: 'ancien', child: Text('Ancien')),
                      ],
                      onChanged: (v) => setState(() => _statut = v ?? 'actif'),
                    ),
                    const SizedBox(height: 14),
                    Material(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _choisirPhoto,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: PaletteEsc.ligne),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 26,
                                backgroundColor: PaletteEsc.bleuPale,
                                backgroundImage: _photoAffichee,
                                child:
                                    _photoAffichee == null
                                        ? Text(
                                          _initiales,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: PaletteEsc.bleu,
                                          ),
                                        )
                                        : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Photo de profil',
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: PaletteEsc.texte,
                                      ),
                                    ),
                                    Text(
                                      _photoName ?? 'Choisir une image',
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
                      ),
                    ),
                    if (_photoManquante)
                      _erreurSous('Ajoute ta photo de profil'),
                    const SizedBox(height: 14),
                    _libelle('Date de naissance'),
                    Material(
                      color: PaletteEsc.blanc,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _choisirDate,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: PaletteEsc.ligne),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _birthDate == null
                                ? 'Choisir une date'
                                : formatDate(_birthDate!),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              color:
                                  _birthDate == null
                                      ? PaletteEsc.texteSecondaire
                                      : PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_dateManquante)
                      _erreurSous('Choisis ta date de naissance'),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Masquer l’année',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                        Switch(
                          value: _masquerAnnee,
                          activeTrackColor: PaletteEsc.bleu,
                          onChanged: (v) => setState(() => _masquerAnnee = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _choix(
                      libelle: 'Département',
                      aucun: 'Aucun',
                      valeur: _departement,
                      items:
                          departements
                              .map(
                                (d) => DropdownMenuItem<String?>(
                                  value: d,
                                  child: Text(d),
                                ),
                              )
                              .toList(),
                      onChanged: (v) => setState(() => _departement = v),
                    ),
                    const SizedBox(height: 14),
                    _choix(
                      libelle: 'Famille',
                      aucun: 'Aucun',
                      valeur: _familleId,
                      items:
                          _familles
                              .map(
                                (f) => DropdownMenuItem<String?>(
                                  value: f.id,
                                  child: Text(f.nom),
                                ),
                              )
                              .toList(),
                      onChanged: (v) => setState(() => _familleId = v),
                    ),
                    const SizedBox(height: 14),
                    _choix(
                      libelle: 'Cellule',
                      aucun: 'Aucune',
                      valeur: _celluleId,
                      items:
                          _cellules
                              .map(
                                (c) => DropdownMenuItem<String?>(
                                  value: c.id,
                                  child: Text(c.nom),
                                ),
                              )
                              .toList(),
                      onChanged:
                          (v) => setState(() {
                            _celluleId = v;
                            _celluleTouchee = true;
                          }),
                    ),
                    const SizedBox(height: 14),
                    _champDate('Date de conversion', _dateConversion, (v) => setState(() => _dateConversion = v)),
                    const SizedBox(height: 14),
                    _champDate('Date de mariage', _dateMariage, (v) => setState(() => _dateMariage = v)),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.rouge,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
