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
  const RegisterScreen({super.key, this.codeTutelleInitial});

  /// Code ESC-T transmis depuis Rejoindre avec un code.
  final String? codeTutelleInitial;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _churchNameController = TextEditingController();
  final _cityController = TextEditingController();
  final _ministereController = TextEditingController();
  final _parentCodeController = TextEditingController();
  final _adminNameController = TextEditingController();
  final _adminEmailController = TextEditingController();
  final _adminPhoneController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _loading = false;
  String? _error;
  bool _obscurePassword = true;
  // Indicatifs des deux téléphones : Côte d’Ivoire au départ,
  // l’utilisateur peut choisir un autre pays pour chacun.
  String _indicatifAdminIso = 'CI';
  String _paysIso = 'CI';
  final _deviseController = TextEditingController(text: 'FCFA');
  // Logo choisi à l'inscription (facultatif) : téléversé après la création
  // de l'église, comme dans Mon église. Sans logo, les initiales de
  // l'église s'affichent sur fond gris.
  Uint8List? _logoBytes;
  String? _logoName;

  @override
  void initState() {
    super.initState();
    final code = widget.codeTutelleInitial?.trim().toUpperCase();
    if (code != null && code.isNotEmpty) {
      _parentCodeController.text = code;
    }
    _churchNameController.addListener(_rafraichirApercu);
    _cityController.addListener(_rafraichirApercu);
  }

  void _rafraichirApercu() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _churchNameController.removeListener(_rafraichirApercu);
    _cityController.removeListener(_rafraichirApercu);
    _churchNameController.dispose();
    _cityController.dispose();
    _ministereController.dispose();
    _parentCodeController.dispose();
    _adminNameController.dispose();
    _adminEmailController.dispose();
    _adminPhoneController.dispose();
    _passwordController.dispose();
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
        churchPhone: null,
        adminName: _adminNameController.text.trim(),
        adminEmail: _adminEmailController.text.trim(),
        adminPhone:
            _adminPhoneController.text.trim().isEmpty
                ? null
                : composerTelephoneAvecIndicatif(
                  indicatifParIso(_indicatifAdminIso).indicatif,
                  _adminPhoneController.text.trim(),
                ),
        password: _passwordController.text,
        parentCode:
            _parentCodeController.text.trim().isEmpty
                ? null
                : _parentCodeController.text.trim().toUpperCase(),
        logoBase64: _logoBytes == null ? null : base64Encode(_logoBytes!),
        logoFilename: _logoName,
        packCapaciteGo: null,
      );
      try {
        await etat.api.updateProfil(
          churchId: result.church.id,
          name:
              _ministereController.text.trim().isEmpty
                  ? null
                  : _ministereController.text.trim(),
          nomTemple: _churchNameController.text.trim(),
          commune: _cityController.text.trim(),
          paysIso: _paysIso,
          country: indicatifParIso(_paysIso).nom,
          devise:
              _deviseController.text.trim().isEmpty
                  ? null
                  : _deviseController.text.trim().toUpperCase(),
        );
      } catch (_) {
        // Compte créé, identité à compléter dans Identité du temple.
      }
      if (!mounted) return;
      if (result.rattachement != null) {
        final mere = result.rattachement!['parent_nom'] as String?;
        await showDialog<void>(
          context: context,
          builder:
              (dialogContext) => AlertDialog(
                title: const Text('Demande envoyée'),
                content: Text(
                  mere == null || mere.isEmpty
                      ? 'En attente d’acceptation. Votre église reste isolée.'
                      : 'En attente d’acceptation par $mere. Votre église reste isolée.',
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Ouvrir mon église'),
                  ),
                ],
              ),
        );
        if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final nomApercu = _churchNameController.text.trim();
    final villeApercu = _cityController.text.trim();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Créer une église'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: PaletteEsc.bleuPale,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Essai gratuit, 30 jours, sans carte',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.bleuFonce,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: PaletteEsc.bleuPale,
                        backgroundImage:
                            _logoBytes == null
                                ? null
                                : MemoryImage(_logoBytes!),
                        child:
                            _logoBytes == null
                                ? const IconeLucide(
                                  nom: 'church',
                                  taille: 22,
                                  couleur: PaletteEsc.bleu,
                                )
                                : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nomApercu.isEmpty ? 'Mon église' : nomApercu,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.texte,
                              ),
                            ),
                            Text(
                              villeApercu.isEmpty ? 'Aperçu' : villeApercu,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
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
                  const SizedBox(height: 14),
                  Material(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _choisirLogo,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: PaletteEsc.ligne),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: PaletteEsc.bleuPale,
                              backgroundImage:
                                  _logoBytes == null
                                      ? null
                                      : MemoryImage(_logoBytes!),
                              child:
                                  _logoBytes == null
                                      ? const IconeLucide(
                                        nom: 'church',
                                        taille: 20,
                                        couleur: PaletteEsc.bleu,
                                      )
                                      : null,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'Logo',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: PaletteEsc.texte,
                                    ),
                                  ),
                                  Text(
                                    'Choisir une image',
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
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _ministereController,
                    libelle: 'Nom complet du ministère',
                    aide: 'Ministère, nom officiel',
                    action: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _churchNameController,
                    libelle: 'Nom du temple',
                    aide: 'Temple Shalom',
                    action: TextInputAction.next,
                    validateur:
                        (v) =>
                            (v == null || v.trim().length < 2)
                                ? 'Nom requis (2 caractères minimum).'
                                : null,
                  ),
                  const SizedBox(height: 16),
                  ChampsPaysVilleDevise(
                    paysIso: _paysIso,
                    villeController: _cityController,
                    deviseController: _deviseController,
                    onPaysChanged:
                        (iso) => setState(() {
                          _paysIso = iso;
                          _indicatifAdminIso = iso;
                        }),
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _adminNameController,
                    libelle: 'Pasteur Principal',
                    aide: 'Nom du Pasteur Principal',
                    action: TextInputAction.next,
                    validateur:
                        (v) =>
                            (v == null || v.trim().length < 2)
                                ? 'Écris le nom du Pasteur Principal.'
                                : null,
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _adminEmailController,
                    libelle: 'Courriel',
                    aide: 'courriel@exemple.ci',
                    clavier: TextInputType.emailAddress,
                    action: TextInputAction.next,
                    validateur: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Courriel requis.';
                      }
                      if (!v.contains('@')) return 'Courriel invalide.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _adminPhoneController,
                    libelle: 'Téléphone',
                    aide: '07 00 00 00 00',
                    clavier: TextInputType.phone,
                    action: TextInputAction.next,
                    prefixe: SelecteurIndicatifPays(
                      iso: _indicatifAdminIso,
                      onChanged:
                          (iso) => setState(() => _indicatifAdminIso = iso),
                    ),
                    validateur: validerTelephoneFacultatif,
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _passwordController,
                    libelle: 'Mot de passe',
                    aide: '8 caractères minimum',
                    masque: _obscurePassword,
                    action: TextInputAction.next,
                    suffixe: OeilMotDePasseEsc(
                      masque: _obscurePassword,
                      onTap:
                          () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                    ),
                    validateur:
                        (v) =>
                            (v == null || v.length < 8)
                                ? 'Mot de passe trop court (8 caractères minimum).'
                                : null,
                  ),
                  const SizedBox(height: 16),
                  ChampEsc(
                    controller: _parentCodeController,
                    libelle: 'Code de tutelle, facultatif',
                    aide: 'ESC-T-0000',
                    capitalisation: TextCapitalization.characters,
                    action: TextInputAction.done,
                    onSubmitted: (_) => _register(),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Sans code, ton église reste seule. '
                    'Tu pourras le saisir plus tard, dans le Menu.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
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
      bottomNavigationBar: BoutonPrincipalBas(
        label: _loading ? 'Création…' : 'Créer mon église',
        onPressed: _loading ? null : _register,
      ),
    );
  }
}
