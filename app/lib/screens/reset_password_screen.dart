import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'login_plateforme_screen.dart';
import 'login_screen.dart';

/// Mode de l'écran, réinitialisation ou initialisation.
enum ResetMode { reinitialisation, initialisation }

/// Nouveau mot de passe par lien, modèle Connexion maquette.
/// Fond blanc pur, Retour en mot, logo, carte en haut,
/// bouton juste sous la carte, aucun œil.
/// Jeton du lien jamais affiché en clair. Lien collé masqué.
class ResetPasswordScreen extends StatefulWidget {
  final String initialToken;
  final String emailInitial;
  final ResetMode mode;

  const ResetPasswordScreen({
    super.key,
    this.initialToken = '',
    this.emailInitial = '',
    this.mode = ResetMode.reinitialisation,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tokenController;
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _done = false;
  bool _age13Plus = false;

  bool get _isInitialisation => widget.mode == ResetMode.initialisation;
  bool get _lienReconnu => widget.initialToken.trim().isNotEmpty;
  String get _titre =>
      _isInitialisation ? 'Choisir un mot de passe' : 'Nouveau mot de passe';

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController(text: widget.initialToken);
    _emailController = TextEditingController(text: widget.emailInitial);
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String _extraireJeton(String saisi) {
    final texte = saisi.trim();
    final match = RegExp(r'[?&]token=([^&\s]+)').firstMatch(texte);
    return match?.group(1) ?? texte;
  }

  Future<void> _submit() async {
    if (_isInitialisation && !_age13Plus) {
      setState(() => _error = 'Compte réservé aux 13 ans et plus.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = _extraireJeton(_tokenController.text);
      final api = context.read<AppState>().api;
      if (_isInitialisation) {
        await api.initPassword(
          token: token,
          password: _passwordController.text,
          age13Plus: _age13Plus,
        );
      } else if (!_lienReconnu && _codeController.text.trim().isNotEmpty) {
        await api.resetPasswordCode(
          email: _emailController.text.trim(),
          code: _codeController.text.trim(),
          password: _passwordController.text,
        );
      } else {
        await api.resetPassword(
          token: token,
          password: _passwordController.text,
        );
      }
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = messageErreurConnexion(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _retourConnexion() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(formulaireInitial: true),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: Column(
          children: [
            BarreRetourConnexion(titre: _titre, onRetour: _retourConnexion),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _done ? _vueTermine() : _vueFormulaire(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vueFormulaire() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EnteteConnexionMaquette(),
          CarteConnexionMaquette(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_lienReconnu)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(2, 0, 2, 12),
                    child: Text(
                      'Lien reconnu.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  )
                else ...[
                  if (!_isInitialisation) ...[
                    ChampTexteConnexion(
                      controller: _emailController,
                      libelle: 'Courriel',
                      aide: 'courriel@exemple.ci',
                      clavier: TextInputType.emailAddress,
                      action: TextInputAction.next,
                      autofill: const [AutofillHints.email],
                      validateur: (v) {
                        if (_codeController.text.trim().isEmpty) return null;
                        final texte = (v ?? '').trim();
                        if (!RegExp(
                          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                        ).hasMatch(texte)) {
                          return 'Vérifie ton courriel.';
                        }
                        return null;
                      },
                    ),
                    ChampTexteConnexion(
                      controller: _codeController,
                      libelle: 'Code reçu par courriel',
                      aide: 'Code 6 chiffres',
                      clavier: TextInputType.number,
                      action: TextInputAction.next,
                      autofill: const [AutofillHints.oneTimeCode],
                      validateur: (v) {
                        final texte = (v ?? '').trim();
                        if (texte.isEmpty &&
                            _tokenController.text.trim().isNotEmpty) {
                          return null;
                        }
                        if (!RegExp(r'^\d{6}$').hasMatch(texte)) {
                          return 'Code 6 chiffres requis.';
                        }
                        return null;
                      },
                    ),
                  ],
                  ChampTexteConnexion(
                    controller: _tokenController,
                    libelle: 'Ou colle le lien reçu',
                    aide: 'Lien reçu par courriel',
                    masque: true,
                    action: TextInputAction.next,
                    validateur: (v) {
                      if (!_isInitialisation &&
                          _codeController.text.trim().isNotEmpty) {
                        return null;
                      }
                      if (v == null || v.trim().isEmpty) {
                        return 'Colle le lien reçu.';
                      }
                      return null;
                    },
                  ),
                ],
                ChampTexteConnexion(
                  controller: _passwordController,
                  libelle: 'Nouveau mot de passe',
                  aide: '8 caractères minimum',
                  masque: true,
                  action: TextInputAction.next,
                  autofill: const [AutofillHints.newPassword],
                  validateur: (v) {
                    if (v == null || v.length < 8) {
                      return '8 caractères minimum.';
                    }
                    return null;
                  },
                ),
                ChampTexteConnexion(
                  controller: _confirmController,
                  libelle: 'Confirmer le mot de passe',
                  aide: 'Confirmer le mot de passe',
                  masque: true,
                  action: TextInputAction.done,
                  autofill: const [AutofillHints.newPassword],
                  onSubmitted: (_) => _submit(),
                  validateur: (v) {
                    if (v != _passwordController.text) {
                      return 'Les deux mots de passe diffèrent.';
                    }
                    return null;
                  },
                ),
                if (_isInitialisation)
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
                if (_error != null) ErreurConnexionMaquette(message: _error!),
              ],
            ),
          ),
          BoutonConnexionMaquette(
            libelle: _loading ? 'Validation…' : 'Valider',
            onPressed: _loading ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _vueTermine() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EnteteConnexionMaquette(),
        CarteConnexionMaquette(
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.only(top: 8, bottom: 16),
                decoration: const BoxDecoration(
                  color: PaletteEsc.bleuPale,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: IconeLucide(
                    nom: 'check',
                    taille: 34,
                    couleur: PaletteEsc.bleu,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Mot de passe enregistré.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
            ],
          ),
        ),
        BoutonConnexionMaquette(
          libelle: 'Retour à la connexion',
          onPressed: _retourConnexion,
        ),
      ],
    );
  }
}
