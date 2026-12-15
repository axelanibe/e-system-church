import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../config/icones_lucide.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../utils/organes_eglise.dart';
import '../widgets/vitrine_esc.dart';
import 'register_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Inscription membre par code fidèle : « Rejoindre mon église »
/// (maquette, écran 27). Le code fait foi : aucune validation par
/// l'administrateur, le matricule est attribué automatiquement, la
/// fiche membre et la carte sont créées tout de suite. Le code fidèle
/// (ESC-F-…) désigne une seule église, sans ambiguïté — le code de
/// tutelle (ESC-…) ne sert qu'aux églises qui se rattachent à une mère.
/// Champs hors maquette retirés (date de naissance, sexe, département,
/// fonction) : tous facultatifs côté serveur (`inscriptionMembreSchema`
/// dans server/src/auth.ts), ils n'entrent que dans le matricule ou
/// la fiche, jamais dans l'obligation d'inscription.
/// Un seul contact suffit (e-mail OU téléphone) : le serveur accepte
/// l'un ou l'autre depuis la migration 050, l'écran découpe le champ
/// « Téléphone ou e-mail » comme la connexion (indicatif préfixé au
/// numéro, ignoré pour un e-mail).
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
  bool _obscurePassword = true;
  bool _envoi = false;

  /// Deux étapes, maquette. Étape 1, le code seul. Étape 2,
  /// le compte. Une invitation ouvre directement l'étape 2.
  int _etape = 1;
  String? _erreur;
  // Indicatif du champ « Téléphone ou e-mail » : Côte d’Ivoire au
  // départ. L’indicatif est préfixé au numéro, ignoré pour un e-mail,
  // comme sur la connexion.
  String _indicatifIso = 'CI';
  bool _estTelephone = true;
  DateTime? _naissance;
  bool _anneeVisible = true;
  Uint8List? _photoBytes;
  String? _photoName;

  @override
  void dispose() {
    _nomController.dispose();
    _contactController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Envoie vraiment l'inscription : nom + prénom combinés (prénom
  /// d'abord, nom de famille en dernier mot, comme le matricule
  /// l'attend), contact découpé (e-mail s'il contient @, sinon
  /// téléphone avec l'indicatif choisi), mot de passe, code fidèle.
  /// En cas de succès, la session est appliquée par AppState et
  /// l'accueil membre s'affiche, comme après une connexion. En cas
  /// d'ApiException, le message du serveur s'affiche.
  Map<String, dynamic>? _invitation;
  @override
  void initState() {
    super.initState();
    _contactController.addListener(() {
      final estTel = estNumeroTelephone(_contactController.text);
      if (estTel != _estTelephone) {
        setState(() => _estTelephone = estTel);
      }
    });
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
            if (mounted) setState(() => _erreur = messageErreurSimple(e));
          });
    }
  }

  /// Étape 1 vers étape 2. Le type de code est vérifié ici,
  /// comme à l'envoi, aucune fonction perdue.
  Future<void> _continuer() async {
    if (!_formKey.currentState!.validate()) return;
    final type = typeCodeEntree(_codeController.text);
    if (type == TypeCodeEntree.annexe) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder:
            (_) => RegisterScreen(
              codeTutelleInitial: _codeController.text.trim().toUpperCase(),
            )));
      return;
    }
    if (type == TypeCodeEntree.eglise) {
      setState(() => _erreur = 'Code église, utilisez Connexion.');
      return;
    }
    if (type == TypeCodeEntree.inconnu) {
      setState(() => _erreur = 'Code inconnu.');
      return;
    }
    setState(() {
      _erreur = null;
      _etape = 2;
    });
  }

  Future<void> _submit() async {
    final type =
        widget.invitationCode != null
            ? TypeCodeEntree.fidele
            : typeCodeEntree(_codeController.text);
    if (type == TypeCodeEntree.annexe) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder:
            (_) => RegisterScreen(
              codeTutelleInitial: _codeController.text.trim().toUpperCase(),
            )));
      return;
    }
    if (type == TypeCodeEntree.eglise) {
      setState(() => _erreur = 'Code église, utilisez Connexion.');
      return;
    }
    if (type == TypeCodeEntree.inconnu) {
      setState(() => _erreur = 'Code inconnu.');
      return;
    }
    if (!_formKey.currentState!.validate() || _envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final contact = _contactController.text.trim();
      final estEmail = contact.contains('@');
      await context.read<AppState>().registerMembreParCode(
        nomPrenom: _nomController.text.trim(),
        email: estEmail ? contact : null,
        telephone:
            estEmail
                ? null
                : composerTelephoneAvecIndicatif(
                  indicatifParIso(_indicatifIso).indicatif,
                  contact,
                ),
        password: _passwordController.text,
        codeEglise:
            widget.invitationCode == null
                ? _codeController.text.trim().toUpperCase()
                : null,
        invitationCode: widget.invitationCode,
        birthDate: _naissance?.toIso8601String().substring(0, 10),
        anneeNaissanceVisible: _anneeVisible,
      );
      if (_photoBytes != null && mounted) {
        try {
          await context.read<AppState>().api.televerserMaPhoto(
            bytes: _photoBytes!,
            filename: _photoName ?? 'photo.jpg',
          );
        } catch (_) {
          // Inscription réussie, photo à compléter plus tard.
        }
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(
          onPressed:
              _etape == 2 && widget.invitationCode == null
                  ? () => setState(() => _etape = 1)
                  : null,
        ),
        title: Text(
          _etape == 1 ? 'Rejoindre avec un code' : 'Créer mon compte',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _etape == 1
                        ? 'Étape 1 sur 2. Entrez le code reçu de votre église.'
                        : 'Étape 2 sur 2. Créez votre compte membre.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_invitation != null) ...[
                    Text(
                      '${_invitation!['eglise_nom'] ?? ''} · ${_invitation!['nom_groupe'] ?? ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_etape == 1 && widget.invitationCode == null)
                    ChampEsc(
                      controller: _codeController,
                      libelle: 'Code reçu',
                      aide: 'ESC-0000',
                      capitalisation: TextCapitalization.characters,
                      formateurs: const [],
                      action: TextInputAction.next,
                      alignement: TextAlign.center,
                      styleSaisie: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                        color: PaletteEsc.texte,
                      ),
                      validateur: (v) {
                        if (v == null || v.trim().length < 4) {
                          return 'Saisis le code reçu.';
                        }
                        return null;
                      },
                    ),
                  if (_etape == 2) ...[
                    const SizedBox(height: 16),
                    ChampEsc(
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
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _contactController,
                      libelle: 'Courriel ou téléphone',
                      aide: 'Courriel ou +225 07 00 00 00 00',
                      clavier: TextInputType.text,
                      action: TextInputAction.next,
                      prefixe:
                          _estTelephone
                              ? SelecteurIndicatifPays(
                                iso: _indicatifIso,
                                onChanged:
                                    (iso) =>
                                        setState(() => _indicatifIso = iso),
                              )
                              : null,
                      validateur: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Écris ton courriel ou ton téléphone.';
                        }
                        if (v.contains('@')) {
                          if (!v.contains('.')) return 'E-mail invalide.';
                        } else {
                          final chiffres = v.replaceAll(RegExp(r'[^0-9]'), '');
                          if (chiffres.length < 8) {
                            return 'Courriel ou numéro incomplet, vérifie doucement.';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _passwordController,
                      libelle: 'Mot de passe',
                      aide: '8 caractères minimum',
                      masque: _obscurePassword,
                      action: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      suffixe: OeilMotDePasseEsc(
                        masque: _obscurePassword,
                        onTap:
                            () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                      ),
                      validateur: (v) {
                        if (v == null || v.length < 8) {
                          return '8 caractères minimum.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const IconeLucide(
                        nom: 'cake',
                        taille: 22,
                        couleur: PaletteEsc.bleu,
                      ),
                      title: const Text('Date de naissance, facultatif'),
                      subtitle: Text(
                        _naissance == null
                            ? 'Pour les rappels d’anniversaire, âge jamais affiché'
                            : '${_naissance!.day}/${_naissance!.month}/${_naissance!.year}',
                      ),
                      trailing: const IconeLucide(
                        nom: 'calendar',
                        taille: 22,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now().subtract(
                            const Duration(days: 365 * 25),
                          ),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (d != null) setState(() => _naissance = d);
                      },
                    ),
                    if (_naissance != null)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Afficher l’année de naissance'),
                        value: _anneeVisible,
                        onChanged: (v) => setState(() => _anneeVisible = v),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 22,
                        backgroundImage:
                            _photoBytes == null
                                ? null
                                : MemoryImage(_photoBytes!),
                        child:
                            _photoBytes == null
                                ? const IconeLucide(
                                  nom: 'user',
                                  taille: 22,
                                  couleur: PaletteEsc.bleu,
                                )
                                : null,
                      ),
                      title: const Text('Photo de profil, facultatif'),
                      subtitle: Text(_photoName ?? 'PNG ou JPG, 2 Mo maximum'),
                      trailing: const IconeLucide(
                        nom: 'image',
                        taille: 22,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                      onTap: () async {
                        final result = await FilePicker.platform.pickFiles(
                          type: FileType.image,
                          withData: true,
                        );
                        final file = result?.files.single;
                        if (file == null || file.bytes == null) return;
                        if (file.size > 2 * 1024 * 1024) {
                          setState(
                            () =>
                                _erreur =
                                    'La photo doit peser 2 Mo au maximum.',
                          );
                          return;
                        }
                        setState(() {
                          _photoBytes = file.bytes;
                          _photoName = file.name;
                        });
                      },
                    ),
                  ],
                  if (_erreur != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _erreur!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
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
      bottomNavigationBar: BoutonPrincipalBas(
        label: _etape == 1 ? 'Continuer' : (_envoi ? 'Création…' : 'Rejoindre'),
        onPressed: _envoi ? null : (_etape == 1 ? _continuer : _submit),
      ),
    );
  }
}
