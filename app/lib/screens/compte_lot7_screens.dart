import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/auth.dart';
import '../models/messagerie.dart';
import '../state/app_state.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Écrans du compte, lot 7 : profil modifiable réel, suppression
/// du compte, utilisateurs bloqués. Un seul bleu par écran, le
/// bouton principal du bas. Retour visible par la barre du haut.

/// Modifier mon profil : nom, e-mail, téléphone. La photo n'est
/// pas modifiable, aucun stockage durable côté serveur, dit
/// honnêtement. Rend true si le profil a changé.
class ModifierProfilScreen extends StatefulWidget {
  final AppUser user;

  const ModifierProfilScreen({super.key, required this.user});

  @override
  State<ModifierProfilScreen> createState() => _ModifierProfilScreenState();
}

class _ModifierProfilScreenState extends State<ModifierProfilScreen> {
  late final TextEditingController _nom;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  bool _enCours = false;
  Uint8List? _photoBytes;
  String? _photoName;
  DateTime? _naissance;
  bool _anneeVisible = true;

  @override
  void initState() {
    super.initState();
    _nom = TextEditingController(text: widget.user.fullName);
    _email = TextEditingController(text: widget.user.email ?? '');
    _phone = TextEditingController(text: widget.user.phone ?? '');
  }

  @override
  void dispose() {
    _nom.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    if (_enCours) return;
    setState(() => _enCours = true);
    try {
      final api = context.read<AppState>().api;
      await api.modifierProfil(
        fullName: _nom.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        birthDate:
            _naissance == null
                ? null
                : '${_naissance!.year.toString().padLeft(4, '0')}-${_naissance!.month.toString().padLeft(2, '0')}-${_naissance!.day.toString().padLeft(2, '0')}',
        anneeNaissanceVisible: _anneeVisible,
      );
      if (_photoBytes != null) {
        await api.televerserMaPhoto(
          bytes: _photoBytes!,
          filename: _photoName ?? 'photo.jpg',
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profil mis à jour.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _enCours = false);
      showApiError(context, e);
    }
  }

  Future<void> _choisirPhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;
    if (file.size > 2 * 1024 * 1024) {
      if (mounted) showApiError(context, 'Photo 2 Mo maximum.');
      return;
    }
    setState(() {
      _photoBytes = file.bytes;
      _photoName = file.name;
    });
  }

  Future<void> _choisirNaissance() async {
    final now = DateTime.now();
    final choisie = await showDatePicker(
      context: context,
      initialDate: _naissance ?? DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date de naissance',
    );
    if (choisie != null) setState(() => _naissance = choisie);
  }

  @override
  Widget build(BuildContext context) {
    final initiales =
        widget.user.fullName
            .trim()
            .split(RegExp(r'\s+'))
            .where((m) => m.isNotEmpty)
            .take(2)
            .map((m) => m[0].toUpperCase())
            .join();
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        title: const Text('Modifier mon profil'),
        actions: [
          BoutonEnregistrerPetit(onPressed: _enCours ? null : _enregistrer),
          const SizedBox(width: 14),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          Center(
            child: GestureDetector(
              onTap: _choisirPhoto,
              child: CircleAvatar(
                radius: 40,
                backgroundColor: PaletteEsc.bleuPale,
                backgroundImage:
                    _photoBytes != null
                        ? MemoryImage(_photoBytes!)
                        : (widget.user.photoUrl != null
                            ? NetworkImage(widget.user.photoUrl!)
                            : null),
                child:
                    _photoBytes == null && widget.user.photoUrl == null
                        ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              initiales,
                              maxLines: 1,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                                color: PaletteEsc.bleu,
                              ),
                            ),
                          ),
                        )
                        : null,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: BoutonSmartFidele(
              icone: 'image',
              label: 'Photo',
              style: BoutonSmartStyle.secondaire,
              pleinLargeur: false,
              onPressed: _choisirPhoto,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nom,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Courriel'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Téléphone'),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 44,
            title: const Text('Date de naissance'),
            subtitle: Text(
              _naissance == null
                  ? 'Non renseignée'
                  : '${_naissance!.day}/${_naissance!.month}/${_naissance!.year}',
            ),
            onTap: _choisirNaissance,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Année de naissance visible'),
            value: _anneeVisible,
            onChanged: (v) => setState(() => _anneeVisible = v),
          ),
          const SizedBox(height: 16),
          BoutonSmartFidele(
            icone: 'save',
            label: 'Enregistrer',
            chargement: _enCours,
            onPressed: _enCours ? null : _enregistrer,
          ),
        ],
      ),
    );
  }
}

/// Supprimer mon compte : explication claire, mot de passe,
/// confirmation. Après suppression, déconnexion complète.
class SupprimerCompteScreen extends StatefulWidget {
  const SupprimerCompteScreen({super.key});

  @override
  State<SupprimerCompteScreen> createState() => _SupprimerCompteScreenState();
}

class _SupprimerCompteScreenState extends State<SupprimerCompteScreen> {
  final TextEditingController _motDePasse = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _supprimer() async {
    if (_enCours) return;
    if (_motDePasse.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Entrez votre mot de passe.')),
      );
      return;
    }
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Supprimer définitivement ?'),
            content: const Text('Cette action ne peut pas être annulée.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enCours = true);
    final etat = context.read<AppState>();
    try {
      await etat.api.supprimerCompte(motDePasse: _motDePasse.text);
      await etat.logout();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      setState(() => _enCours = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final estAdminEglise = context.watch<AppState>().role == 'admin_eglise';
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Supprimer mon compte')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const Text(
            'Compte personnel distinct. Quitter une église ne supprime pas votre compte. Supprimer votre compte ne supprime pas l’église.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              color: PaletteEsc.texte,
            ),
          ),
          if (estAdminEglise) ...[
            const SizedBox(height: 12),
            const Text(
              'Seul administrateur, nommez un autre administrateur ou supprimez l’église d’abord.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.rouge,
              ),
            ),
          ],
          const SizedBox(height: 20),
          TextField(
            controller: _motDePasse,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Mot de passe'),
          ),
        ],
      ),
      bottomNavigationBar: BoutonPrincipalBas(
        danger: true,
        label: _enCours ? 'Suppression…' : 'Supprimer mon compte',
        onPressed: _enCours ? null : _supprimer,
      ),
    );
  }
}

/// Utilisateurs bloqués : liste réelle, déblocage un par un.
class UtilisateursBloquesScreen extends StatefulWidget {
  const UtilisateursBloquesScreen({super.key});

  @override
  State<UtilisateursBloquesScreen> createState() =>
      _UtilisateursBloquesScreenState();
}

class _UtilisateursBloquesScreenState extends State<UtilisateursBloquesScreen> {
  late Future<List<UtilisateurBloque>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getUtilisateursBloques();
  }

  void _recharger() {
    setState(() {
      _future = context.read<AppState>().api.getUtilisateursBloques();
    });
  }

  Future<void> _debloquer(UtilisateurBloque bloque) async {
    try {
      await context.read<AppState>().api.debloquerMembre(bloque.memberId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${bloque.fullName} est débloqué.')),
      );
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Utilisateurs bloqués')),
      body: FutureBuilder<List<UtilisateurBloque>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: messageErreurSimple(snapshot.error!),
              onRetry: _recharger,
            );
          }
          final bloques = snapshot.data ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              if (bloques.isEmpty)
                const EtatVideEsc(message: 'Aucun utilisateur bloqué')
              else
                for (final bloque in bloques)
                  LignePlateEsc(
                    icone: 'circle-alert',
                    titre: bloque.fullName,
                    separateur: bloque != bloques.last,
                    fin: TextButton(
                      onPressed: () => _debloquer(bloque),
                      child: const Text('Débloquer'),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
