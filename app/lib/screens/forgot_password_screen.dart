import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mot de passe oublié : l'utilisateur saisit son e-mail. La réponse de
/// l'API est volontairement générique (pas d'énumération) : le message
/// affiché est le même, que le compte existe ou non.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _sent = false;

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
      if (mounted) setState(() => _error = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Mot de passe oublié')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child:
                _sent
                    ? const Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        EnTeteMarqueEsc(),
                        SizedBox(height: 32),
                        Center(
                          child: IconeLucide(
                            nom: 'mail',
                            taille: 48,
                            couleur: PaletteEsc.texteSecondaire,
                          ),
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Si cet e-mail correspond à un compte, un lien '
                          'de réinitialisation a été envoyé. Le lien est '
                          'valable 24 heures. Sans e-mail reçu, demandez '
                          'le lien à l’administrateur de votre église.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    )
                    : Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const EnTeteMarqueEsc(),
                          const SizedBox(height: 32),
                          const Text(
                            'Entrez l’e-mail de votre compte. Vous '
                            'recevrez un lien pour choisir un nouveau '
                            'mot de passe.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                          const SizedBox(height: 24),
                          ChampEsc(
                            controller: _emailController,
                            libelle: 'E-mail',
                            aide: 'L’e-mail du compte',
                            clavier: TextInputType.emailAddress,
                            action: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            validateur: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Saisissez votre e-mail.';
                              }
                              if (!v.contains('@')) {
                                return 'E-mail invalide.';
                              }
                              return null;
                            },
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                color: PaletteEsc.rouge,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          const Text(
                            'La confirmation s’affiche de la même façon, '
                            'que l’e-mail existe ou non. Elle ne révèle '
                            'aucun compte.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ],
                      ),
                    ),
          ),
        ),
      ),
      bottomNavigationBar:
          _sent
              ? BoutonPrincipalBas(
                label: 'Retour à la connexion',
                onPressed: () => Navigator.of(context).pop(),
              )
              : BoutonPrincipalBas(
                label: _loading ? 'Envoi…' : 'Envoyer le lien',
                onPressed: _loading ? null : _submit,
              ),
    );
  }
}
