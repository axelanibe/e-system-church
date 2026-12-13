import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/auth.dart';
import '../models/messagerie.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';

/// Écrans du compte, lot 7 : profil modifiable réel, suppression
/// du compte, utilisateurs bloqués. Un seul bleu par écran, le
/// bouton principal du bas. Retour visible par la barre du haut.

const _texteSecondaire = TextStyle(
  fontFamily: 'Inter',
  fontSize: 14,
  color: PaletteEsc.texteSecondaire,
);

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
      await context.read<AppState>().api.modifierProfil(
        fullName: _nom.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
      );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Modifier mon profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const TitreListeEsc(titre: 'Modifier mon profil'),
          TextField(
            controller: _nom,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nom complet'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-mail'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Téléphone'),
          ),
          const SizedBox(height: 16),
          const Text(
            'Gardez au moins un e-mail ou un téléphone pour vous '
            'connecter. La photo de profil n’est pas modifiable pour '
            'le moment, le serveur n’a pas encore de stockage durable '
            'pour les photos.',
            style: _texteSecondaire,
          ),
        ],
      ),
      bottomNavigationBar: BoutonPrincipalBas(
        label: _enCours ? 'Enregistrement…' : 'Enregistrer',
        onPressed: _enCours ? null : _enregistrer,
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
    return Scaffold(
      appBar: AppBar(title: const Text('Supprimer mon compte')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const TitreListeEsc(titre: 'Supprimer mon compte'),
          const Text(
            'Votre nom, votre e-mail, votre téléphone et votre fiche '
            'membre sont effacés. Vos messages et vos témoignages '
            'sont supprimés. Vos contributions restent dans la '
            'comptabilité de l’église, sans votre nom. Vous serez '
            'déconnecté partout.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _motDePasse,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Votre mot de passe'),
          ),
        ],
      ),
      bottomNavigationBar: BoutonPrincipalBas(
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
      appBar: AppBar(title: const Text('Utilisateurs bloqués')),
      body: FutureBuilder<List<UtilisateurBloque>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: snapshot.error.toString(),
              onRetry: _recharger,
            );
          }
          final bloques = snapshot.data ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const TitreListeEsc(titre: 'Utilisateurs bloqués'),
              const Text(
                'Une personne bloquée ne peut plus vous écrire en '
                'conversation directe. Ses messages de groupe sont '
                'masqués chez vous. Elle n’est pas avertie.',
                style: _texteSecondaire,
              ),
              const SizedBox(height: 12),
              if (bloques.isEmpty)
                const EtatVideEsc(
                  message:
                      'Aucun utilisateur bloqué. Vous n’avez bloqué personne.',
                )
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
