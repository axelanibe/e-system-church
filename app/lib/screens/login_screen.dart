import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../widgets/vitrine_esc.dart';
import 'forgot_password_screen.dart';
import 'login_plateforme_screen.dart';
import 'register_fidele_screen.dart';
import 'register_screen.dart';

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
/// passe oublié. Formulaire aligné, saisie de 16 px minimum,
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
  bool _obscurePassword = true;
  bool _demande2fa = false;
  // Indicatif du champ « E-mail ou téléphone » : Côte d’Ivoire au
  // départ, l’utilisateur peut choisir un autre pays.
  String _indicatifIso = 'CI';
  // L’indicatif ne s’affiche que pour un numéro de téléphone. Dès
  // que la saisie ressemble à un e-mail (lettres ou @), il se
  // cache : un e-mail n’a pas d’indicatif pays.
  bool _estTelephone = true;
  // Faux, les trois entrées. Vrai, le formulaire de connexion.
  bool _formulaire = false;

  @override
  void initState() {
    super.initState();
    _identifiantController.addListener(() {
      final estTel = estNumeroTelephone(_identifiantController.text);
      if (estTel != _estTelephone) {
        setState(() => _estTelephone = estTel);
      }
    });
  }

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
        indicatifParIso(_indicatifIso).indicatif,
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
          setState(() => _error = messageErreurSimple(e));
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
        backgroundColor: PaletteEsc.blanc,
        appBar:
            _formulaire
                ? AppBar(
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Retour',
                    onPressed:
                        _loading
                            ? null
                            : () => setState(() => _formulaire = false),
                  ),
                  title: const Text('Connexion'),
                )
                : null,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _formulaire ? _vueFormulaire() : _vueEntrees(),
              ),
            ),
          ),
        ),
        bottomNavigationBar:
            _formulaire
                ? BoutonPrincipalBas(
                  label: _loading ? 'Connexion…' : 'Se connecter',
                  onPressed: _loading ? null : _login,
                )
                : null,
      ),
    );
  }

  /// Les trois entrées plates, mot de passe oublié en dessous.
  Widget _vueEntrees() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EnTeteMarqueEsc(),
        const SizedBox(height: 32),
        LignePlateEsc(
          icone: 'user',
          titre: 'Connexion',
          sousTitre: 'Retrouver mon église',
          onTap: () => setState(() => _formulaire = true),
        ),
        LignePlateEsc(
          icone: 'church',
          titre: 'Créer une église',
          sousTitre: 'Inscrire mon église',
          onTap:
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
        ),
        LignePlateEsc(
          icone: 'users',
          titre: 'Rejoindre mon église',
          sousTitre: 'Avec le code reçu de mon église',
          separateur: false,
          onTap:
              () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RegisterFideleScreen()),
              ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ForgotPasswordScreen(),
                  ),
                ),
            child: const Text('Mot de passe oublié'),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: TextButton(
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LoginPlateformeScreen(),
                  ),
                ),
            child: const Text(
              'Accès administrateur de la plateforme',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }

  /// Formulaire de connexion aligné, lien oublié à droite.
  Widget _vueFormulaire() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EnTeteMarqueEsc(),
          const SizedBox(height: 32),
          ChampEsc(
            controller: _identifiantController,
            libelle: 'E-mail ou téléphone',
            aide: 'E-mail ou numéro de téléphone',
            prefixe:
                _estTelephone
                    ? SelecteurIndicatifPays(
                      iso: _indicatifIso,
                      onChanged: (iso) => setState(() => _indicatifIso = iso),
                    )
                    : null,
            clavier: TextInputType.text,
            action: TextInputAction.next,
            validateur: validerIdentifiant,
          ),
          const SizedBox(height: 16),
          ChampEsc(
            controller: _passwordController,
            libelle: 'Mot de passe',
            aide: '••••••••',
            masque: _obscurePassword,
            action: TextInputAction.done,
            onSubmitted: (_) => _login(),
            suffixe: OeilMotDePasseEsc(
              masque: _obscurePassword,
              onTap: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            validateur: (v) {
              if (v == null || v.isEmpty) {
                return 'Saisissez votre mot de passe.';
              }
              return null;
            },
          ),
          if (_demande2fa) ...[
            const SizedBox(height: 16),
            ChampEsc(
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
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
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
          if (_error != null) ...[
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: PaletteEsc.rouge,
              ),
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'Après 5 mots de passe incorrects, la connexion se '
            'verrouille pendant 15 minutes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}
