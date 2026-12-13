import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/code_input_formatter.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../widgets/vitrine_esc.dart';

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
        telephone:
            estEmail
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const EnTeteMarqueEsc(),
                  const SizedBox(height: 24),
                  const Text(
                    'Avec le code reçu de votre église, créez votre '
                    'compte membre.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ChampEsc(
                    controller: _codeController,
                    libelle: 'Code de l’église',
                    aide: 'ESC-F-1234',
                    capitalisation: TextCapitalization.characters,
                    formateurs: [CodeInputFormatter(expectedPrefix: 'ESC-F-')],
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
                        return 'Saisissez le code de votre église.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _nomController,
                    libelle: 'Nom',
                    aide: 'Nom de famille',
                    action: TextInputAction.next,
                    validateur: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Saisissez votre nom.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _prenomController,
                    libelle: 'Prénom',
                    action: TextInputAction.next,
                    validateur: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Saisissez votre prénom.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _contactController,
                    libelle: 'Téléphone ou e-mail',
                    aide: 'Votre contact',
                    clavier: TextInputType.text,
                    action: TextInputAction.next,
                    prefixe: SelecteurIndicatifPays(
                      iso: _indicatifIso,
                      onChanged: (iso) => setState(() => _indicatifIso = iso),
                    ),
                    validateur: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Saisissez votre téléphone ou votre e-mail.';
                      }
                      if (v.contains('@')) {
                        if (!v.contains('.')) return 'E-mail invalide.';
                      } else {
                        final chiffres = v.replaceAll(RegExp(r'[^0-9]'), '');
                        if (chiffres.length < 8) {
                          return 'Téléphone ou e-mail invalide.';
                        }
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _passwordController,
                    libelle: 'Mot de passe, 8 caractères minimum',
                    aide: '••••••••',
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
                  const SizedBox(height: 20),
                  const Text(
                    'Le code est vérifié avant la création. '
                    'Le matricule et la carte de membre sont '
                    'délivrés immédiatement.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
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
        label: _envoi ? 'Création…' : 'Rejoindre',
        onPressed: _envoi ? null : _submit,
      ),
    );
  }
}
