import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/logo_app.dart';
import '../widgets/vitrine_esc.dart';

/// Connexion Plateforme, maquette exacte. Carte en haut,
/// bouton juste sous la carte, aucun œil, titre unique.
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
      if (!mounted) return;
      // La racine devient PlateformeScreen après la notification de
      // session. Fermer cette route poussée révèle cette racine.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) {
        setState(() => _error = messageErreurConnexion(e));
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
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
                      decoration: BoxDecoration(
                        color: PaletteEsc.blanc,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PaletteEsc.ligne),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: LogoApp(taille: 64, anime: true)),
                          const SizedBox(height: 14),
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
                          const SizedBox(height: 12),
                          ChampEsc(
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
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                color: PaletteEsc.rouge,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _loading ? null : _login,
                      child: Text(_loading ? 'Connexion…' : 'Se connecter'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
