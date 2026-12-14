import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../widgets/vitrine_esc.dart';
import 'forgot_password_screen.dart';
import 'login_plateforme_screen.dart';
import 'register_fidele_screen.dart';
import 'register_screen.dart';
import 'visiteur_public_screen.dart';

/// Validation de l'identifiant de connexion : e-mail (contient @) ou
/// numéro de téléphone (au moins 8 chiffres). Le serveur normalise le
/// téléphone et met l'e-mail en minuscules.
String? validerIdentifiant(String? v) {
  if (v == null || v.trim().isEmpty) {
    return 'Saisissez votre e-mail ou votre téléphone.';
  }
  final s = v.trim();
  if (s.contains('@')) {
    if (!s.contains('.')) return 'E-mail invalide.';
    return null;
  }
  final chiffres = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (chiffres.length < 8) return 'E-mail ou numéro invalide.';
  return null;
}

/// Connexion et entrées, lot 2. Monogramme ESC bleu centré, nom
/// e-System Church, slogan existant, trois entrées plates,
/// Connexion, Créer une église, Rejoindre mon église, mot de
/// passe oublié, Découvrir visiteur public. Formulaire aligné, saisie de 16 px minimum,
/// mot de passe masqué, lien oublié à droite, bouton bleu bas
/// Se connecter. Logique réelle préservée, e-mail ou téléphone
/// avec indicatif, code à 6 chiffres quand le serveur le demande,
/// accès plateforme discret en pied. Un seul bouton bleu.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantController = TextEditingController();
  final _passwordController = TextEditingController();
  final _code2faController = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _demande2fa = false;
  // Faux, les trois entrées. Vrai, le formulaire de connexion.
  bool _formulaire = false;

  @override
  void dispose() {
    _identifiantController.dispose();
    _passwordController.dispose();
    _code2faController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // E-mail : l’indicatif est ignoré. Numéro : l’indicatif choisi
      // est préfixé, le serveur normalise ensuite.
      final identifiant = composerTelephoneAvecIndicatif(
        indicatifParIso('CI').indicatif,
        _identifiantController.text.trim(),
      );
      await context.read<AppState>().login(
        identifiant: identifiant,
        password: _passwordController.text,
        code2fa: _demande2fa ? _code2faController.text.trim() : null,
      );
    } catch (e) {
      if (mounted) {
        // 2FA active : le serveur demande le code, on affiche le champ.
        if (e is ApiException && e.code == 'code_2fa_requis') {
          setState(() {
            _demande2fa = true;
            _error = 'Saisissez votre code à 6 chiffres.';
          });
        } else {
          setState(() => _error = messageErreurConnexion(e));
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: PaletteEsc.blanc,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar:
            _formulaire
                ? AppBarMaquette(
                  automaticallyImplyLeading: false,
                  leadingWidth: 82,
                  backgroundColor: PaletteEsc.blanc,
                  leading: RetourMotMaquette(
                    onPressed:
                        _loading
                            ? null
                            : () => setState(() => _formulaire = false),
                  ),
                  title: const Text(
                    'Connexion',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                )
                : null,
        body: SafeArea(
          child: Align(
            alignment: _formulaire ? Alignment.topCenter : Alignment.center,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(14, 14, 14, _formulaire ? 96 : 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _formulaire ? _vueFormulaire() : _vueEntrees(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Entrée vitrine, maquette exacte. Logo pro transparent,
  /// badge essai, entrées plates, Connexion en bleu plein.
  /// Mot de passe oublié vit dans le formulaire seulement,
  /// aucun doublon ici. Accès plateforme discret en pied.
  Widget _vueEntrees() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EnTeteMarqueEsc(avecBadgeEssai: true),
        const SizedBox(height: 24),
        BoutonEntreeEsc(
          icone: 'key',
          titre: 'Connexion',
          sousTitre: 'Courriel ou téléphone',
          principal: true,
          onTap: () => setState(() => _formulaire = true),
        ),
        const SizedBox(height: 10),
        BoutonEntreeEsc(
          icone: 'church',
          titre: 'Créer une église',
          sousTitre: 'Essai gratuit, sans carte',
          onTap:
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
        ),
        const SizedBox(height: 10),
        BoutonEntreeEsc(
          icone: 'qr-code',
          titre: 'Rejoindre avec un code',
          sousTitre: 'Fidèle ou annexe, selon le code',
          onTap:
              () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RegisterFideleScreen()),
              ),
        ),
        const SizedBox(height: 10),
        BoutonEntreeEsc(
          icone: 'eye',
          titre: 'Découvrir',
          sousTitre: 'Activités et enseignements publics',
          onTap:
              () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const VisiteurPublicScreen()),
              ),
        ),
        const SizedBox(height: 18),
        Center(
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: PaletteEsc.texteSecondaire,
            ),
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LoginPlateformeScreen(),
                  ),
                ),
            child: const Text(
              'Plateforme',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  /// Formulaire Connexion, maquette exacte. Carte ancrée en
  /// haut, bouton dans le flux juste dessous, aucun œil.
  Widget _vueFormulaire() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ChampConnexion(
                  controller: _identifiantController,
                  libelle: 'Courriel ou téléphone',
                  aide: 'Courriel ou +225 07 00 00 00 00',
                  clavier: TextInputType.text,
                  action: TextInputAction.next,
                  validateur: validerIdentifiant,
                ),
                _ChampConnexion(
                  controller: _passwordController,
                  libelle: 'Mot de passe',
                  aide: 'Mot de passe',
                  masque: true,
                  action: TextInputAction.done,
                  onSubmitted: (_) => _login(),
                  validateur: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Saisissez votre mot de passe.';
                    }
                    return null;
                  },
                ),
                if (_demande2fa)
                  _ChampConnexion(
                    controller: _code2faController,
                    libelle: 'Code à 6 chiffres',
                    clavier: TextInputType.number,
                    action: TextInputAction.done,
                    onSubmitted: (_) => _login(),
                    validateur: (v) {
                      if (v == null || v.trim().length != 6) {
                        return 'Le code compte 6 chiffres.';
                      }
                      return null;
                    },
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 8,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: PaletteEsc.bleu,
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed:
                          _loading
                              ? null
                              : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              ),
                      child: const Text('Mot de passe oublié'),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 54,
            child: FilledButton(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith(
                  (etats) =>
                      etats.contains(WidgetState.pressed)
                          ? const Color(0xFF1463CC)
                          : PaletteEsc.bleu,
                ),
                foregroundColor: const WidgetStatePropertyAll(PaletteEsc.blanc),
                elevation: const WidgetStatePropertyAll(0),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              onPressed: _loading ? null : _login,
              child: Text(_loading ? 'Connexion…' : 'Se connecter'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Champ Connexion, mesures maquette. Libellé 13, écart 6,
/// saisie rayon 12, padding 13 et 14, marge basse 12.
class _ChampConnexion extends StatelessWidget {
  final TextEditingController controller;
  final String libelle;
  final String? aide;
  final bool masque;
  final TextInputType? clavier;
  final TextInputAction? action;
  final void Function(String)? onSubmitted;
  final String? Function(String?)? validateur;

  const _ChampConnexion({
    required this.controller,
    required this.libelle,
    this.aide,
    this.masque = false,
    this.clavier,
    this.action,
    this.onSubmitted,
    this.validateur,
  });

  @override
  Widget build(BuildContext context) {
    final bordure = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PaletteEsc.ligne),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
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
          TextFormField(
            controller: controller,
            obscureText: masque,
            keyboardType: clavier,
            textInputAction: action,
            textCapitalization: TextCapitalization.none,
            onFieldSubmitted: onSubmitted,
            validator: validateur,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              color: PaletteEsc.texte,
            ),
            decoration: InputDecoration(
              hintText: aide,
              hintStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: PaletteEsc.texteSecondaire,
              ),
              filled: true,
              fillColor: PaletteEsc.blanc,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
              border: bordure,
              enabledBorder: bordure,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: PaletteEsc.bleu,
                  width: 1.5,
                ),
              ),
              errorStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.rouge,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
