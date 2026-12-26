import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../utils/organisation_config.dart';
import '../utils/organes_eglise.dart';
import '../widgets/common_widgets.dart';
import '../widgets/recherche_eglise.dart';
import 'login_plateforme_screen.dart';
import 'login_screen.dart';
import 'register_screen.dart';

/// Extrait un code ESC d’un texte scanné, code seul ou lien qui le
/// contient. Null si aucun code lisible.
String? extraireCodeScanne(String brut) {
  final m = RegExp(
    r'ESC-?[FT]?-?[A-Z0-9]{4,}',
  ).firstMatch(brut.trim().toUpperCase());
  if (m == null) return null;
  return normaliserCodeEntree(m.group(0)!);
}

/// Rejoindre avec un code, maquette exacte. Un seul champ, aucun
/// rôle à choisir. ESC-F, inscription fidèle. ESC-T, inscription
/// annexe. ESC seul, code église vérifié au serveur, identité
/// affichée, Connexion admin. Autre texte, erreur simple, code
/// gardé pour corriger. Scan QR réel, saisie manuelle gardée.
/// Bienvenue après inscription, matricule affiché.
class RegisterFideleScreen extends StatefulWidget {
  const RegisterFideleScreen({super.key, this.invitationCode});
  final String? invitationCode;

  @override
  State<RegisterFideleScreen> createState() => _RegisterFideleScreenState();
}

class _RegisterFideleScreenState extends State<RegisterFideleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _contactController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _envoi = false;
  late final ControleurPaysConnexion _pays;
  bool _verification = false;

  /// 1 code seul, 2 compte fidèle, 3 code église reconnu,
  /// 4 bienvenue.
  int _etape = 1;
  String? _erreur;
  DateTime? _naissance;
  bool _masquerAnnee = false;
  bool _age13Plus = false;
  Uint8List? _photoBytes;
  String? _photoName;
  Map<String, dynamic>? _invitation;
  Map<String, dynamic>? _egliseReconnue;
  Map<String, dynamic>? _templeChoisi;
  String? _matricule;
  String? _organisationReconnue;
  String? _photoAvertissement;

  @override
  void initState() {
    super.initState();
    _pays = ControleurPaysConnexion(
      baseUrl: baseUrlPaysDepuisContexte(context),
    );
    _pays.charger();
    if (widget.invitationCode != null) _etape = 2;
    final code = widget.invitationCode;
    if (code != null && code.isNotEmpty) {
      context
          .read<AppState>()
          .api
          .resoudreInvitationGroupe(code)
          .then((inv) {
            if (mounted) setState(() => _invitation = inv);
          })
          .catchError((e) {
            if (mounted) setState(() => _erreur = messageErreurConnexion(e));
          });
    }
  }

  @override
  void dispose() {
    _nomController.dispose();
    _contactController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _pays.dispose();
    super.dispose();
  }

  Future<void> _scanner() async {
    final code = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const _ScanCodeEntree()));
    if (code == null || !mounted) return;
    _codeController.text = code;
    await _continuer();
  }

  /// Étape 1. Type reconnu ici. Code église vérifié au serveur
  /// public, identité affichée avant Connexion admin. Code
  /// fidèle et code tutelle vérifiés par le serveur à l’envoi,
  /// aucun endpoint public de résolution pour eux.
  Future<void> _continuer() async {
    if (_verification) return;
    final code = normaliserCodeEntree(_codeController.text);
    _codeController.text = code;
    if (code.isEmpty) {
      setState(() => _erreur = 'Écris le code reçu.');
      return;
    }
    final type = typeCodeEntree(code);
    switch (type) {
      case TypeCodeEntree.annexe:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RegisterScreen(codeTutelleInitial: code),
          ),
        );
      case TypeCodeEntree.fidele:
        setState(() {
          _erreur = null;
          _etape = 2;
        });
      case TypeCodeEntree.eglise:
        setState(() {
          _verification = true;
          _erreur = null;
        });
        try {
          final donnees = await context.read<AppState>().api.getVisiteurPublic(
            code,
          );
          if (!mounted) return;
          final eglise = donnees['eglise'];
          setState(() {
            _egliseReconnue =
                eglise is Map
                    ? Map<String, dynamic>.from(eglise)
                    : <String, dynamic>{'code': code};
            _etape = 3;
          });
        } catch (_) {
          if (mounted) {
            setState(() => _erreur = 'Code inconnu, vérifie le code reçu.');
          }
        } finally {
          if (mounted) setState(() => _verification = false);
        }
      case TypeCodeEntree.inconnu:
        setState(() => _erreur = 'Code inconnu, vérifie le code reçu.');
    }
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
        setState(() => _erreur = 'La photo doit peser 2 Mo au maximum.');
        return;
      }
      if (file.bytes == null) {
        setState(() => _erreur = 'Impossible de lire cette photo.');
        return;
      }
      setState(() {
        _photoBytes = file.bytes;
        _photoName = file.name;
        _erreur = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de choisir cette photo.');
      }
    }
  }

  Future<void> _submit() async {
    if (widget.invitationCode == null && _templeChoisi == null) {
      final type = typeCodeEntree(normaliserCodeEntree(_codeController.text));
      if (type != TypeCodeEntree.fidele) {
        setState(() => _etape = 1);
        await _continuer();
        return;
      }
    }
    if (!_age13Plus) {
      setState(() => _erreur = 'Compte réservé aux 13 ans et plus.');
      return;
    }
    if (_naissance != null) {
      final maintenant = DateTime.now();
      final limite = DateTime(
        maintenant.year - 13,
        maintenant.month,
        maintenant.day,
      );
      if (_naissance!.isAfter(limite)) {
        setState(() => _erreur = 'Compte réservé aux 13 ans et plus.');
        return;
      }
    }
    if (!_formKey.currentState!.validate() || _envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
      _photoAvertissement = null;
    });
    try {
      final contact = _contactController.text.trim();
      final estEmail =
          modeIdentifiantConnexion(contact) ==
          ModeIdentifiantConnexion.courriel;
      final result = await context.read<AppState>().registerMembreParCode(
        nomPrenom: _nomController.text.trim(),
        email: estEmail ? contact : null,
        telephone:
            estEmail ? null : identifiantConnexionCompose(_pays.iso, contact),
        password: _passwordController.text,
        codeEglise:
            widget.invitationCode == null && _templeChoisi == null
                ? normaliserCodeEntree(_codeController.text)
                : null,
        egliseId: _templeChoisi?['id'] as String?,
        invitationCode: widget.invitationCode,
        birthDate: _naissance?.toIso8601String().substring(0, 10),
        anneeNaissanceVisible: !_masquerAnnee,
        age13Plus: _age13Plus,
      );
      await _pays.marquerSucces(contact);
      String? avertissement;
      if (_photoBytes != null && mounted) {
        try {
          await context.read<AppState>().api.televerserMaPhoto(
            bytes: _photoBytes!,
            filename: _photoName ?? 'photo.jpg',
          );
        } catch (_) {
          avertissement =
              'Photo non enregistrée. Ajoute-la plus tard dans ton profil.';
        }
      }
      if (!mounted) return;
      setState(() {
        _matricule = result.matricule;
        // Code unique reconnu, type et niveau satellite compris.
        final organisation = result.auth?.church;
        _organisationReconnue =
            organisation == null
                ? null
                : '${organisation.organisation.libelle} · '
                    '${organisation.organisation.libelleNiveau(organisation.niveauOrganisation)}';
        _photoAvertissement = avertissement;
        _etape = 4;
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurConnexion(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  String get _titre => switch (_etape) {
    1 => 'Rejoindre',
    2 => 'Inscription membre',
    3 =>
      organisationConfig(
        _egliseReconnue?['type_organisation'] as String?,
      ).libelleCode,
    _ => 'Bienvenue',
  };

  Widget _vueBienvenue() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteConnexionMaquette(
          auth: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: PaletteEsc.bleuPale,
                  child: IconeLucide(
                    nom: 'check',
                    taille: 30,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: CircleAvatar(
                  radius: 34,
                  backgroundColor: PaletteEsc.bleuPale,
                  backgroundImage:
                      _photoBytes == null ? null : MemoryImage(_photoBytes!),
                  child:
                      _photoBytes == null
                          ? const IconeLucide(
                            nom: 'user',
                            taille: 32,
                            couleur: PaletteEsc.bleu,
                          )
                          : null,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _nomController.text.trim(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: PaletteEsc.texte,
                ),
              ),
              if (_matricule != null && _matricule!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Matricule $_matricule',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
              if (_organisationReconnue != null) ...[
                const SizedBox(height: 6),
                Text(
                  _organisationReconnue!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleu,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'Compte créé. Ta carte membre est prête.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              if (_photoAvertissement != null) ...[
                const SizedBox(height: 14),
                Text(
                  _photoAvertissement!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.rouge,
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoutonConnexionMaquette(
          libelle: 'Ouvrir mon espace',
          onPressed:
              () => Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ],
    );
  }

  Widget _bandeauCode() {
    final invitation = _invitation;
    final reconnue = _egliseReconnue;
    final titre =
        _templeChoisi != null
            ? '${_templeChoisi!['nom'] ?? ''}'
            : reconnue != null
            ? '${reconnue['nom'] ?? organisationConfig(reconnue['type_organisation'] as String?).libelleCode}'
            : invitation == null
            ? 'Code membre'
            : '${invitation['eglise_nom'] ?? 'Code membre'}';
    final sousTitre =
        _templeChoisi != null
            ? [
              if (_templeChoisi!['type_organisation'] != null)
                '${libelleTypeOrganisation(_templeChoisi!['type_organisation'] as String?)} · '
                    '${libelleNiveauOrganisation(_templeChoisi!['type_organisation'] as String?, _templeChoisi!['niveau_organisation'] as String?)}',
              _templeChoisi!['ville'],
              _templeChoisi!['pays'],
            ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' · ')
            : reconnue != null
            ? [
              if (reconnue['type_organisation'] != null)
                '${libelleTypeOrganisation(reconnue['type_organisation'] as String?)} · '
                    '${libelleNiveauOrganisation(reconnue['type_organisation'] as String?, reconnue['niveau_organisation'] as String?)}',
              reconnue['ville'],
              reconnue['pays'],
              reconnue['code'] ?? _codeController.text.trim().toUpperCase(),
            ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' · ')
            : invitation == null
            ? _codeController.text.trim().toUpperCase()
            : '${invitation['nom_groupe'] ?? ''}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: PaletteEsc.bleu,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Center(
              child: IconeLucide(
                nom: 'church',
                taille: 22,
                couleur: PaletteEsc.blanc,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                if (sousTitre.trim().isNotEmpty)
                  Text(
                    sousTitre,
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
    );
  }

  Widget _vueCode() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteConnexionMaquette(
          auth: false,
          child: RechercheEgliseSmart(
            onTemple: (ministere, temple) {
              final codeTutelle = ministere['code_tutelle'] as String?;
              if (codeTutelle != null && codeTutelle.isNotEmpty) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder:
                        (_) => RegisterScreen(codeTutelleInitial: codeTutelle),
                  ),
                );
                return;
              }
              setState(() {
                _templeChoisi = temple;
                _erreur = null;
                _etape = 2;
              });
            },
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: PaletteEsc.blanc,
              foregroundColor: PaletteEsc.bleu,
              side: const BorderSide(color: PaletteEsc.ligne),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: _verification ? null : _scanner,
            child: const Text('Scanner le code'),
          ),
        ),
      ],
    );
  }

  Widget _vueCodeEglise() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteConnexionMaquette(
          auth: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bandeauCode(),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${organisationConfig(_egliseReconnue?['type_organisation'] as String?).libelleCode}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoutonConnexionMaquette(
          libelle: 'Connexion admin',
          onPressed:
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LoginScreen(formulaireInitial: true),
                ),
              ),
        ),
      ],
    );
  }

  Widget _vueCompte() {
    final naissance = _naissance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarteConnexionMaquette(
          auth: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bandeauCode(),
              ChampTexteConnexion(
                controller: _nomController,
                libelle: 'Ton nom',
                aide: 'Nom et prénom',
                action: TextInputAction.next,
                validateur: (v) {
                  if (v == null || v.trim().length < 2) {
                    return 'Écris ton nom.';
                  }
                  return null;
                },
              ),
              ChampIdentifiantConnexion(
                controller: _contactController,
                pays: _pays,
              ),
              ChampTexteConnexion(
                controller: _passwordController,
                libelle: 'Mot de passe',
                aide: '8 caractères minimum',
                masque: true,
                action: TextInputAction.done,
                autofill: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
                validateur: (v) {
                  if (v == null || v.length < 8) {
                    return '8 caractères minimum.';
                  }
                  return null;
                },
              ),
              Material(
                color: PaletteEsc.surface,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _choisirPhoto,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          clipBehavior: Clip.antiAlias,
                          decoration: const BoxDecoration(
                            color: PaletteEsc.bleuPale,
                            shape: BoxShape.circle,
                          ),
                          child:
                              _photoBytes == null
                                  ? const Center(
                                    child: IconeLucide(
                                      nom: 'user',
                                      taille: 22,
                                      couleur: PaletteEsc.bleu,
                                    ),
                                  )
                                  : Image.memory(
                                    _photoBytes!,
                                    fit: BoxFit.cover,
                                  ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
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
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Date de naissance',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Material(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate:
                              naissance ??
                              DateTime.now().subtract(
                                const Duration(days: 365 * 25),
                              ),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (d != null) setState(() => _naissance = d);
                      },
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
                          naissance == null
                              ? 'Choisir une date'
                              : '${naissance.day.toString().padLeft(2, '0')}/${naissance.month.toString().padLeft(2, '0')}/${naissance.year}',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            color:
                                naissance == null
                                    ? PaletteEsc.texteSecondaire
                                    : PaletteEsc.texte,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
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
              ),
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  key: const Key('age_13_plus'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _age13Plus,
                  onChanged: (v) => setState(() => _age13Plus = v ?? false),
                  title: const Text('J’ai 13 ans ou plus'),
                ),
              ),
              if (_erreur != null) ErreurConnexionMaquette(message: _erreur!),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoutonConnexionMaquette(
          libelle: _envoi ? 'Création…' : 'Rejoindre',
          onPressed: _envoi ? null : _submit,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      body: SafeArea(
        child: Column(
          children: [
            BarreRetourConnexion(
              titre: _titre,
              onRetour: () {
                if (_etape == 2 && widget.invitationCode == null) {
                  setState(() => _etape = 1);
                } else if (_etape == 3) {
                  setState(() => _etape = 1);
                } else if (_etape == 4) {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Form(
                      key: _formKey,
                      child: switch (_etape) {
                        1 => _vueCode(),
                        3 => _vueCodeEglise(),
                        4 => _vueBienvenue(),
                        _ => _vueCompte(),
                      },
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

/// Scan QR du code d'entrée, saisie manuelle toujours gardée.
class _ScanCodeEntree extends StatefulWidget {
  const _ScanCodeEntree();

  @override
  State<_ScanCodeEntree> createState() => _ScanCodeEntreeState();
}

class _ScanCodeEntreeState extends State<_ScanCodeEntree> {
  bool _trouve = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: Column(
          children: [
            const BarreRetourConnexion(titre: 'Scanner le code'),
            Expanded(
              child: MobileScanner(
                onDetect: (capture) {
                  if (_trouve) return;
                  for (final code in capture.barcodes) {
                    final extrait = extraireCodeScanne(code.rawValue ?? '');
                    if (extrait != null) {
                      _trouve = true;
                      Navigator.of(context).pop(extrait);
                      return;
                    }
                  }
                },
                errorBuilder:
                    (context, erreur) => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Caméra indisponible. Écris le code reçu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texteSecondaire,
                          ),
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
