import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'login_plateforme_screen.dart';
import 'reset_password_screen.dart';

/// Mot de passe oublié, modèle Connexion maquette.
/// Fond blanc pur, Retour en mot, logo, carte en haut,
/// bouton juste sous la carte, écriture courte.
/// Courriel seulement, seule voie du serveur actuel.
/// Réponse générique, aucun compte révélé.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.emailInitial});

  final String? emailInitial;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _loading = false;
  String? _error;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.emailInitial ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<AppState>().api.forgotPassword(
        email: _emailController.text.trim(),
      );
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = messageErreurConnexion(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: Column(
          children: [
            const BarreRetourConnexion(titre: 'Mot de passe oublié'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _sent ? _vueEnvoye() : _vueFormulaire(),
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
                ChampTexteConnexion(
                  controller: _emailController,
                  libelle: 'Courriel',
                  aide: 'courriel@exemple.ci',
                  clavier: TextInputType.emailAddress,
                  action: TextInputAction.done,
                  autofill: const [AutofillHints.email],
                  onSubmitted: (_) => _submit(),
                  validateur: (v) {
                    final texte = (v ?? '').trim();
                    if (!RegExp(
                      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                    ).hasMatch(texte)) {
                      return 'Vérifie ton courriel.';
                    }
                    return null;
                  },
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
                  child: Text(
                    'Lien et code valables 1 heure.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
                if (_error != null) ErreurConnexionMaquette(message: _error!),
              ],
            ),
          ),
          BoutonConnexionMaquette(
            libelle: _loading ? 'Envoi…' : 'Envoyer le lien',
            onPressed: _loading ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _vueEnvoye() {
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
              const Text(
                'Si le compte existe, lien et code envoyés.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 6),
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Vérifie ton courriel. Code visible, lien inclus.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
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
        BoutonConnexionMaquette(
          libelle: 'Saisir le code',
          onPressed:
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder:
                      (_) => ResetPasswordScreen(
                        emailInitial: _emailController.text.trim(),
                      ),
                ),
              ),
        ),
        BoutonConnexionMaquette(
          libelle: 'Retour à la connexion',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
