import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/icones_admin.dart';
import '../state/app_state.dart';
import '../widgets/code_input_formatter.dart';
import '../widgets/common_widgets.dart';
import '../widgets/selecteur_indicatif_pays.dart';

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
  const RegisterFideleScreen({super.key});

  @override
  State<RegisterFideleScreen> createState() => _RegisterFideleScreenState();
}

class _RegisterFideleScreenState extends State<RegisterFideleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _prenomController = TextEditingController();
  final _contactController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _envoi = false;
  String? _erreur;
  // Indicatif du champ « Téléphone ou e-mail » : Côte d’Ivoire au
  // départ. L’indicatif est préfixé au numéro, ignoré pour un e-mail,
  // comme sur la connexion.
  String _indicatifIso = 'CI';

  @override
  void dispose() {
    _nomController.dispose();
    _prenomController.dispose();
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
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final contact = _contactController.text.trim();
      final estEmail = contact.contains('@');
      await context.read<AppState>().registerMembreParCode(
            nomPrenom:
                '${_prenomController.text.trim()} ${_nomController.text.trim()}',
            email: estEmail ? contact : null,
            telephone: estEmail
                ? null
                : composerTelephoneAvecIndicatif(
                    indicatifParIso(_indicatifIso).indicatif,
                    contact,
                  ),
            password: _passwordController.text,
            codeEglise: _codeController.text.trim().toUpperCase(),
          );
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rejoindre mon église')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Avec le code reçu de votre église, créez votre '
                    'compte membre.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  // Tranche Formulaires (21 nov. 2026) : mention des
                  // champs obligatoires, comme sur les autres formulaires.
                  const Text(
                    '(*) Champs obligatoires',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _codeController,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      CodeInputFormatter(expectedPrefix: 'ESC-F-'),
                    ],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Code de l’église *',
                      helperText: 'Ex. ESC-F-1234 — code reçu de votre église',
                      helperStyle: TextStyle(fontSize: 13.5),
                      helperMaxLines: 2,
                      prefixIcon: IconeAdmin(nom: 'cle', taille: 20),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 4) {
                        return 'Saisissez le code de votre église.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nomController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nom *',
                      helperText: 'Nom de famille',
                      helperStyle: TextStyle(fontSize: 13.5),
                      prefixIcon: Icon(Icons.person_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Saisissez votre nom.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _prenomController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Prénom *',
                      helperText: 'Prénom',
                      helperStyle: TextStyle(fontSize: 13.5),
                      prefixIcon: Icon(Icons.person_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Saisissez votre prénom.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _contactController,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Téléphone ou e-mail *',
                      helperText: 'Votre contact',
                      helperStyle: const TextStyle(fontSize: 13.5),
                      prefixIcon:
                          const IconeAdmin(nom: 'message', taille: 20),
                      prefix: SelecteurIndicatifPays(
                        iso: _indicatifIso,
                        onChanged: (iso) =>
                            setState(() => _indicatifIso = iso),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Saisissez votre téléphone ou votre e-mail.';
                      }
                      if (v.contains('@')) {
                        if (!v.contains('.')) return 'E-mail invalide.';
                      } else {
                        final chiffres =
                            v.replaceAll(RegExp(r'[^0-9]'), '');
                        if (chiffres.length < 8) {
                          return 'Téléphone ou e-mail invalide.';
                        }
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Mot de passe *',
                      helperText: '••••••••',
                      helperStyle: const TextStyle(fontSize: 13.5),
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(() =>
                            _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.length < 8) {
                        return '8 caractères minimum.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Le code est vérifié avant la création ; le matricule '
                    'et la carte de membre sont délivrés immédiatement.',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  const SizedBox(height: 24),
                  if (_erreur != null) ...[
                    Text(
                      _erreur!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: _envoi ? null : _submit,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: Text('Créer mon compte', style: TextStyle(fontSize: 13.5)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('← Retour à la connexion',
                        style: TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
