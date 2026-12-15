import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/tokens.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/logo_app.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../widgets/vitrine_esc.dart';

/// Connexion Plateforme, maquette exacte. Logo 88, titre
/// Plateforme, Super admin seulement, carte blanche, bouton
/// juste sous la carte, aucun œil. Retour en mot visible,
/// écran interne poussé depuis l'entrée.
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
  String _indicatifIso = 'CI';

  @override
  void initState() {
    super.initState();
    _identifiantController.addListener(_rafraichirIndicatif);
  }

  void _rafraichirIndicatif() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _identifiantController.removeListener(_rafraichirIndicatif);
    _identifiantController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _courriel {
    final texte = _identifiantController.text.trim();
    return texte.contains('@') || RegExp(r'^[A-Za-zÀ-ÖØ-öø-ÿ]').hasMatch(texte);
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final identifiant = composerTelephoneAvecIndicatif(
        indicatifParIso(_indicatifIso).indicatif,
        _identifiantController.text.trim(),
      );
      await context.read<AppState>().login(
        identifiant: identifiant,
        password: _passwordController.text,
        plateforme: true,
      );
      if (!mounted) return;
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: RetourMotMaquette(),
                    ),
                    const SizedBox(height: 2),
                    const Center(child: LogoApp(taille: 88, anime: true)),
                    const SizedBox(height: 16),
                    Text(
                      'Plateforme',
                      textAlign: TextAlign.center,
                      style: MaquetteTokens.texte(
                        taille: 28,
                        poids: FontWeight.w700,
                        hauteur: 1.15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Super admin seulement',
                      textAlign: TextAlign.center,
                      style: MaquetteTokens.texte(
                        taille: 14.5,
                        poids: FontWeight.w600,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                      decoration: BoxDecoration(
                        color: PaletteEsc.blanc,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PaletteEsc.ligne),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0F050505),
                            blurRadius: 28,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ChampEsc(
                            controller: _identifiantController,
                            libelle: 'Courriel ou téléphone',
                            aide: _courriel ? 'Courriel' : '07 00 00 00 00',
                            clavier: TextInputType.text,
                            action: TextInputAction.next,
                            prefixe:
                                _courriel
                                    ? null
                                    : SelecteurIndicatifPays(
                                      iso: _indicatifIso,
                                      onChanged:
                                          (iso) => setState(
                                            () => _indicatifIso = iso,
                                          ),
                                    ),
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
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: PaletteEsc.rouge,
                              ),
                            ),
                            const SizedBox(height: 2),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x471877F2),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          backgroundColor: MaquetteTokens.bleu,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: MaquetteTokens.texte(
                            taille: 16,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.blanc,
                            hauteur: 1,
                          ),
                        ),
                        onPressed: _loading ? null : _login,
                        child: Text(_loading ? 'Connexion…' : 'Se connecter'),
                      ),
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
