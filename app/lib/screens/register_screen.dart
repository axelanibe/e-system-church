import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';

import 'package:provider/provider.dart';

import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/vitrine_esc.dart';

/// Validation du téléphone facultatif : vide accepté, sinon au moins
/// 8 caractères. L’indicatif choisi est préfixé à l’envoi, le serveur
/// normalise ensuite le numéro.
String? validerTelephoneFacultatif(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  if (v.trim().length < 8) return 'Téléphone invalide (8 caractères minimum).';
  return null;
}

/// Inscription église, lot 2. Même standard que la connexion,
/// champs alignés, essai de 30 jours sans carte, bouton bleu bas
/// Créer mon église. Deux choix réels, créer une église mère, ou
/// rejoindre une église mère avec son code d'invitation, demande
/// en attente jusqu'à acceptation. Logique et API inchangées.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _joinMother = false;
  int? _packCapaciteGo;

  final _churchNameController = TextEditingController();
  final _cityController = TextEditingController();
  final _churchPhoneController = TextEditingController();
  final _parentCodeController = TextEditingController();
  final _adminNameController = TextEditingController();
  final _adminEmailController = TextEditingController();
  final _adminPhoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();

  bool _loading = false;
  String? _error;
  bool _obscurePassword = true;
  bool _obscurePasswordConfirm = true;
  // Indicatifs des deux téléphones : Côte d’Ivoire au départ,
  // l’utilisateur peut choisir un autre pays pour chacun.
  String _indicatifEgliseIso = 'CI';
  String _indicatifAdminIso = 'CI';
  String _paysIso = 'CI';
  final _deviseController = TextEditingController(text: 'FCFA');
  // Logo choisi à l'inscription (facultatif) : téléversé après la création
  // de l'église, comme dans Mon église. Sans logo, les initiales de
  // l'église s'affichent sur fond gris.
  Uint8List? _logoBytes;
  String? _logoName;

  @override
  void dispose() {
    _churchNameController.dispose();
    _cityController.dispose();
    _churchPhoneController.dispose();
    _parentCodeController.dispose();
    _adminNameController.dispose();
    _adminEmailController.dispose();
    _adminPhoneController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
    _deviseController.dispose();
    super.dispose();
  }

  /// Choix du logo (PNG/JPG, max 2 Mo), avec aperçu. Facultatif.
  Future<void> _choisirLogo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = result?.files.single;
      if (file == null) return;
      if (file.size > 2 * 1024 * 1024) {
        if (mounted) {
          setState(() => _error = 'Le logo doit peser 2 Mo au maximum.');
        }
        return;
      }
      if (file.bytes == null) {
        if (mounted) {
          setState(() => _error = 'Impossible de lire ce fichier.');
        }
        return;
      }
      setState(() {
        _logoBytes = file.bytes;
        _logoName = file.name;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    if (_cityController.text.trim().length < 2) {
      setState(() => _error = 'Commune ou ville requise.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final etat = context.read<AppState>();
      final result = await etat.register(
        churchName: _churchNameController.text.trim(),
        city: _cityController.text.trim(),
        churchPhone: _churchPhoneController.text.trim().isEmpty
            ? null
            : composerTelephoneAvecIndicatif(
                indicatifParIso(_indicatifEgliseIso).indicatif,
                _churchPhoneController.text.trim(),
              ),
        adminName: _adminNameController.text.trim(),
        adminEmail: _adminEmailController.text.trim(),
        adminPhone: _adminPhoneController.text.trim().isEmpty
            ? null
            : composerTelephoneAvecIndicatif(
                indicatifParIso(_indicatifAdminIso).indicatif,
                _adminPhoneController.text.trim(),
              ),
        password: _passwordController.text,
        parentCode: _joinMother
            ? _parentCodeController.text.trim().toUpperCase()
            : null,
        logoBase64: _logoBytes == null ? null : base64Encode(_logoBytes!),
        logoFilename: _logoName,
        packCapaciteGo: _joinMother ? null : _packCapaciteGo,
      );
      try {
        await etat.api.updateProfil(
          churchId: result.church.id,
          commune: _cityController.text.trim(),
          paysIso: _paysIso,
          country: indicatifParIso(_paysIso).nom,
          devise: _deviseController.text.trim().isEmpty
              ? null
              : _deviseController.text.trim().toUpperCase(),
        );
      } catch (_) {
        // Compte créé, identité à compléter dans Identité du temple.
      }
      if (!mounted) return;
      if (result.rattachement != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Église créée. Demande de tutelle en attente. Votre compte reste isolé jusqu’à acceptation.',
            ),
          ),
        );
      }
      // La connexion est automatique : l'écran d'accueil prend le relais
      // (AppState notifie, MaterialApp bascule sur HomeScreen).
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _choix({
    required String titre,
    required String icone,
    required VoidCallback onTap,
    bool separateur = true,
  }) {
    return LignePlateEsc(
      icone: icone,
      titre: titre,
      separateur: separateur,
      onTap: onTap,
      fin: Radio<bool>(value: titre.contains('tutelle')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Inscription église'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: RadioGroup<bool>(
                groupValue: _joinMother,
                onChanged: (value) {
                  if (value != null) setState(() => _joinMother = value);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const EnTeteMarqueEsc(),
                    const SizedBox(height: 24),
                    _choix(
                      titre: 'Église autonome, essai 30 jours',
                      icone: 'church',
                      onTap: () => setState(() => _joinMother = false),
                    ),
                    _choix(
                      titre: 'Église sous tutelle d’une mère',
                      icone: 'users',
                      separateur: false,
                      onTap: () => setState(() => _joinMother = true),
                    ),
                    const TitreSectionEsc(titre: 'Votre église'),
                    ChampEsc(
                      controller: _churchNameController,
                      libelle: 'Nom de l’église',
                      action: TextInputAction.next,
                      validateur: (v) => (v == null || v.trim().length < 2)
                          ? 'Nom requis (2 caractères minimum).'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    ChampsPaysVilleDevise(
                      paysIso: _paysIso,
                      villeController: _cityController,
                      deviseController: _deviseController,
                      onPaysChanged: (iso) => setState(() {
                        _paysIso = iso;
                        _indicatifEgliseIso = iso;
                        _indicatifAdminIso = iso;
                      }),
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _churchPhoneController,
                      libelle: 'Téléphone de l’église',
                      aide: 'Ex. 07 00 00 00',
                      clavier: TextInputType.phone,
                      action: TextInputAction.next,
                      prefixe: SelecteurIndicatifPays(
                        iso: _indicatifEgliseIso,
                        onChanged: (iso) =>
                            setState(() => _indicatifEgliseIso = iso),
                      ),
                    ),
                    if (_joinMother) ...[
                      const SizedBox(height: 16),
                      ChampEsc(
                        controller: _parentCodeController,
                        libelle: 'Code de tutelle ou code de l’église mère',
                        aide: 'Ex. ESC-T-AB12CD ou ESC-1234.',
                        capitalisation: TextCapitalization.characters,
                        action: TextInputAction.next,
                        validateur: (v) =>
                            (_joinMother && (v == null || v.trim().length < 4))
                            ? 'Code de tutelle requis.'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Validation de la mère requise.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                    if (!_joinMother) ...[
                      const TitreSectionEsc(
                        titre: 'Espace enseignements, optionnel',
                      ),
                      const Text(
                        'Base 2 Go partagée avec vos annexes. '
                        'Pack capacité en plus, au choix. '
                        'Total figé au paiement seulement.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final choix in <int?>[null, 5, 10, 25])
                            ChoiceChip(
                              label: Text(
                                choix == null ? 'Aucun pack' : 'Pack $choix Go',
                              ),
                              selected: _packCapaciteGo == choix,
                              onSelected:
                                  (_) =>
                                      setState(() => _packCapaciteGo = choix),
                              labelStyle: TextStyle(
                                color:
                                    _packCapaciteGo == choix
                                        ? PaletteEsc.blanc
                                        : PaletteEsc.texte,
                              ),
                              selectedColor: PaletteEsc.bleu,
                              backgroundColor: PaletteEsc.surface,
                              side: const BorderSide(color: PaletteEsc.bordure),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const TitreSectionEsc(titre: 'Logo de l’église, optionnel'),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: PaletteEsc.boutonSecondaire,
                          backgroundImage: _logoBytes == null
                              ? null
                              : MemoryImage(_logoBytes!),
                          child: _logoBytes == null
                              ? const IconeLucide(
                                  nom: 'church',
                                  taille: 28,
                                  couleur: PaletteEsc.texteSecondaire,
                                )
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              OutlinedButton(
                                onPressed: _choisirLogo,
                                child: const Text('Choisir un logo'),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'PNG ou JPG, 2 Mo maximum.',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    ChampEsc(
                      controller: _adminNameController,
                      libelle: 'Pasteur Principal',
                      action: TextInputAction.next,
                      validateur: (v) => (v == null || v.trim().length < 2)
                          ? 'Nom requis.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _adminEmailController,
                      libelle: 'E-mail',
                      clavier: TextInputType.emailAddress,
                      action: TextInputAction.next,
                      validateur: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'E-mail requis.';
                        }
                        if (!v.contains('@')) return 'E-mail invalide.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _adminPhoneController,
                      libelle: 'Ton téléphone',
                      aide: 'Ex. 07 00 00 00',
                      clavier: TextInputType.phone,
                      action: TextInputAction.next,
                      prefixe: SelecteurIndicatifPays(
                        iso: _indicatifAdminIso,
                        onChanged: (iso) =>
                            setState(() => _indicatifAdminIso = iso),
                      ),
                      validateur: validerTelephoneFacultatif,
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _passwordController,
                      libelle: 'Mot de passe, 8 caractères minimum',
                      masque: _obscurePassword,
                      action: TextInputAction.next,
                      suffixe: OeilMotDePasseEsc(
                        masque: _obscurePassword,
                        onTap: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      validateur: (v) => (v == null || v.length < 8)
                          ? 'Mot de passe trop court (8 caractères minimum).'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    ChampEsc(
                      controller: _passwordConfirmController,
                      libelle: 'Confirmer le mot de passe',
                      masque: _obscurePasswordConfirm,
                      action: TextInputAction.done,
                      onSubmitted: (_) => _register(),
                      suffixe: OeilMotDePasseEsc(
                        masque: _obscurePasswordConfirm,
                        onTap: () => setState(
                          () => _obscurePasswordConfirm =
                              !_obscurePasswordConfirm,
                        ),
                      ),
                      validateur: (v) => v != _passwordController.text
                          ? 'Les mots de passe ne correspondent pas.'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Essai de 30 jours, sans carte bancaire.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: PaletteEsc.texteSecondaire,
                      ),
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
        label: _loading ? 'Création…' : 'Créer mon église',
        onPressed: _loading ? null : _register,
      ),
    );
  }
}
