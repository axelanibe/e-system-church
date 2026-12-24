import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import 'forgot_password_screen.dart';
import 'login_plateforme_screen.dart';
import 'register_fidele_screen.dart';
import 'register_screen.dart';
import 'visiteur_public_screen.dart';

/// Validation de l'identifiant de connexion.
/// Courriel complet ou numéro de 8 à 15 chiffres.
String? validerIdentifiant(String? v) => validerIdentifiantConnexion(v);

/// Entrée et Connexion église, maquette exacte.
/// Entrée vitrine ancrée en haut sur surface, logo, nom, slogan,
/// badge essai une seule fois, entrées plates, Plateforme en pied.
/// Connexion fond blanc pur, Retour en mot, logo, carte en haut,
/// bouton juste sous la carte, aucun œil.
/// Même Connexion mère, tutelle et fidèle.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.paysInitial,
    this.formulaireInitial = false,
  });

  final String? paysInitial;
  final bool formulaireInitial;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantController = TextEditingController();
  final _passwordController = TextEditingController();
  final _code2faController = TextEditingController();
  late final ControleurPaysConnexion _pays;
  bool _loading = false;
  String? _error;
  String? _attente;
  bool _demande2fa = false;
  late bool _formulaire;

  @override
  void initState() {
    super.initState();
    _formulaire = widget.formulaireInitial;
    _pays = ControleurPaysConnexion(
      isoInitial: widget.paysInitial,
      baseUrl: baseUrlPaysDepuisContexte(context),
    );
    _pays.charger();
    // Réveil serveur pendant la saisie, échec silencieux.
    context.read<AppState>().reveillerServeur();
  }

  @override
  void dispose() {
    _identifiantController.dispose();
    _passwordController.dispose();
    _code2faController.dispose();
    _pays.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _attente = null;
    });
    try {
      final saisie = _identifiantController.text.trim();
      await context.read<AppState>().login(
        identifiant: identifiantConnexionCompose(_pays.iso, saisie),
        password: _passwordController.text,
        code2fa: _demande2fa ? _code2faController.text.trim() : null,
        onMessageAttente: (message) {
          if (mounted) setState(() => _attente = message);
        },
      );
      await _pays.marquerSucces(saisie);
    } catch (e) {
      if (mounted) {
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
      if (mounted) {
        setState(() {
          _loading = false;
          _attente = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: _formulaire ? PaletteEsc.blanc : PaletteEsc.surface,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: _formulaire ? PaletteEsc.blanc : PaletteEsc.surface,
        body: SafeArea(child: _formulaire ? _vueFormulaire() : _vueEntrees()),
      ),
    );
  }

  /// Entrée vitrine maquette. Contenu ancré en haut, badge essai
  /// une seule fois, aucun doublon sous Créer une organisation.
  /// Plateforme discret en pied de l'écran.
  Widget _vueEntrees() {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final hauteur = contraintes.maxHeight < 660
            ? 660.0
            : contraintes.maxHeight;
        return SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SizedBox(
                height: hauteur,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EnTeteMarqueEsc(avecBadgeEssai: true),
                      const SizedBox(height: 14),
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
                        titre: 'Créer une organisation',
                        sousTitre: 'Église, Mouvement, Cellule, Association',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const RegisterScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      BoutonEntreeEsc(
                        icone: 'qr-code',
                        titre: 'Rejoindre avec un code',
                        sousTitre: 'Membre ou satellite, selon le code',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const RegisterFideleScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      BoutonEntreeEsc(
                        icone: 'eye',
                        titre: 'Découvrir',
                        sousTitre: 'Activités et enseignements publics',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const VisiteurPublicScreen(),
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 18),
                      Center(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: PaletteEsc.texteSecondaire,
                            textStyle: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LoginPlateformeScreen(),
                            ),
                          ),
                          child: const Text('Plateforme'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Formulaire Connexion maquette. Retour et titre en barre
  /// haute, logo, carte ancrée en haut, bouton juste dessous.
  Widget _vueFormulaire() {
    return Column(
      children: [
        BarreRetourConnexion(
          titre: 'Connexion',
          onRetour: _loading
              ? () {}
              : () {
                  if (widget.formulaireInitial &&
                      Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() => _formulaire = false);
                  }
                },
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EnteteConnexionMaquette(),
                      CarteConnexionMaquette(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ChampIdentifiantConnexion(
                              controller: _identifiantController,
                              pays: _pays,
                            ),
                            ChampTexteConnexion(
                              controller: _passwordController,
                              libelle: 'Mot de passe',
                              aide: 'Mot de passe',
                              masque: true,
                              action: TextInputAction.done,
                              autofill: const [AutofillHints.password],
                              onSubmitted: (_) => _login(),
                              validateur: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Écris ton mot de passe.';
                                }
                                return null;
                              },
                            ),
                            if (_demande2fa)
                              ChampTexteConnexion(
                                controller: _code2faController,
                                libelle: 'Code à 6 chiffres',
                                aide: '000000',
                                clavier: TextInputType.number,
                                action: TextInputAction.done,
                                autofill: const [AutofillHints.oneTimeCode],
                                onSubmitted: (_) => _login(),
                                validateur: (v) {
                                  if (v == null ||
                                      !RegExp(r'^\d{6}$').hasMatch(v.trim())) {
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
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    foregroundColor: PaletteEsc.bleu,
                                    textStyle: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed: _loading
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => ForgotPasswordScreen(
                                              emailInitial:
                                                  modeIdentifiantConnexion(
                                                        _identifiantController
                                                            .text,
                                                      ) ==
                                                      ModeIdentifiantConnexion
                                                          .courriel
                                                  ? _identifiantController.text
                                                        .trim()
                                                  : null,
                                            ),
                                          ),
                                        ),
                                  child: const Text('Mot de passe oublié'),
                                ),
                              ),
                            ),
                            if (_error != null)
                              ErreurConnexionMaquette(message: _error!),
                          ],
                        ),
                      ),
                      BoutonConnexionMaquette(
                        libelle: _loading ? 'Connexion…' : 'Se connecter',
                        onPressed: _loading ? null : _login,
                      ),
                      MessageAttenteConnexion(message: _attente),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
