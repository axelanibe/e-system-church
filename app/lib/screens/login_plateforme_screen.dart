import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/logo_app.dart';
import '../widgets/vitrine_esc.dart';

/// Connexion Plateforme, maquette exacte. Logo pro transparent
/// intact en 88 px, Plateforme, Super admin seulement, champs
/// entiers alignés, bouton bleu en bas. Aucune écriture superflue.
class LoginPlateformeScreen extends StatefulWidget {
  const LoginPlateformeScreen({super.key});

  @override
  State<LoginPlateformeScreen> createState() => _LoginPlateformeScreenState();
}

class _LoginPlateformeScreenState extends State<LoginPlateformeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _identifiantController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<AppState>().login(
            identifiant: _identifiantController.text.trim(),
            password: _passwordController.text,
            plateforme: true,
          );
    } catch (e) {
      if (mounted) {
        setState(() => _error = messageErreurSimple(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Plateforme'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: LogoApp(taille: 88, anime: true)),
                    const SizedBox(height: 16),
                    const Text(
                      'Plateforme',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.7,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Super admin seulement',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.bleuFonce,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ChampEsc(
                      controller: _identifiantController,
                      libelle: 'Courriel ou téléphone',
                      aide: 'Courriel ou +225 07 00 00 00 00',
                      clavier: TextInputType.text,
                      action: TextInputAction.next,
                      validateur: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Écris ton courriel ou ton téléphone.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _passwordController,
                      libelle: 'Mot de passe',
                      aide: 'Mot de passe',
                      masque: _obscurePassword,
                      action: TextInputAction.done,
                      onSubmitted: (_) => _login(),
                      suffixe: OeilMotDePasseEsc(
                        masque: _obscurePassword,
                        onTap: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      validateur: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Saisissez votre mot de passe.';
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: BoutonPrincipalBas(
        label: _loading ? 'Connexion…' : 'Se connecter',
        onPressed: _loading ? null : _login,
      ),
    );
  }
}
