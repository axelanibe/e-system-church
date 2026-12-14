
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/church.dart';
import '../models/fidele.dart';
import '../models/member.dart';
import '../models/parametres.dart';
import '../models/profil.dart';
import '../state/app_state.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flux_logo.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/mere_badge.dart';
import 'identite_temple_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Module 13 — « Mon église » : identité publique de l'église active
/// (logo, nom, code, description, horaires, contacts, pasteur principal,
/// antennes) et édition du profil. Les contacts viennent des paramètres
/// de l'église (l'entité Church ne porte pas adresse / téléphone / e-mail).
class MonEgliseScreen extends StatefulWidget {
  const MonEgliseScreen({super.key, this.sansAppBar = false});

  /// Sans barre de titre, intégré à l'écran fusionné du lot 5.
  final bool sansAppBar;

  @override
  State<MonEgliseScreen> createState() => _MonEgliseScreenState();
}

class _MonEgliseScreenState extends State<MonEgliseScreen> {
  late Future<ProfilEglise> _future;
  late Future<EgliseParametres> _parametresFuture;
  Future<List<DemandeLiaison>>? _demandesFuture;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _parametresFuture = context.read<AppState>().api.getParametres();
    if (context.read<AppState>().isAdmin) {
      _demandesFuture = context.read<AppState>().api.getDemandesLiaison();
    }
  }

  Future<ProfilEglise> _load() {
    final state = context.read<AppState>();
    return state.api.getPresentation(state.church!.code);
  }

  void _refresh() {
    setState(() {
      _future = _load();
      _parametresFuture = context.read<AppState>().api.getParametres();
      _refreshDemandes();
    });
  }

  void _refreshDemandes() {
    if (context.read<AppState>().isAdmin) {
      _demandesFuture = context.read<AppState>().api.getDemandesLiaison();
    }
  }

  /// Valide ou refuse une demande de liaison (admin).
  Future<void> _decider(DemandeLiaison demande, bool accepter) async {
    try {
      await context
          .read<AppState>()
          .api
          .decideDemandeLiaison(demande.id, accept: accepter);
      if (mounted) {
        showSuccess(
            context,
            accepter
                ? 'Liaison validée : le fidèle peut se connecter.'
                : 'Demande refusée.');
      }
      setState(_refreshDemandes);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Invitation par l'admin : le dialogue ne fait que saisir les données ;
  /// l'appel API a lieu ici (contexte de l'écran), puis le lien est affiché
  /// à transmettre (WhatsApp, SMS, etc.). Le lien expire dans 7 jours ;
  /// le jeton n'est exposé nulle part ailleurs.
  Future<void> _inviter() async {
    final emailController = TextEditingController();
    final nomController = TextEditingController();
    String role = 'membre';
    // Membres de la base, pour « choisir ou créer » la fiche membre
    // à lier (Tranche Formulaires P0, report tutelle 21/11/2026).
    // Sans eux, l'ID restait un texte libre à deviner.
    final api = context.read<AppState>().api;
    List<Member> membres = [];
    try {
      membres = (await api.getMembers(limit: 100)).membres;
    } catch (_) {
      // La liste est facultative : l'invitation sans fiche liée
      // reste possible.
    }
    if (!mounted) return;
    String? memberId;
    final saisie = await showDialog<_InviteSaisie>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Inviter une personne'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                mentionChampsObligatoires,
                dialogTextField(
                  controller: emailController,
                  label: 'E-mail *',
                  keyboardType: TextInputType.emailAddress,
                  aide: 'Ex. membre@eglise.ci',
                ),
                dialogDropdown<String>(
                  value: role,
                  label: 'Rôle dans l’église',
                  aide: 'Le rôle donne ses droits dans l’église.',
                  options: const {
                    'membre': 'Membre (fidèle)',
                    'tresorier': 'Trésorier',
                    'responsable_culte': 'Responsable de culte',
                    'admin_eglise': 'Admin d’église',
                  },
                  onChanged: (v) {
                    if (v != null) setDialogState(() => role = v);
                  },
                ),
                ChampMembreChoisirCreer(
                  membres: membres,
                  valeur: memberId,
                  onChanged: (v) => memberId = v,
                  onCreerMembre: creerMembreSurPlace(api),
                  onMembreCree: (m) => membres.add(m),
                  label: 'Fiche membre à lier',
                  aide: 'Choisissez un membre de la base, ou créez-le '
                      'sur place, pour lier le compte à sa fiche.',
                ),
                const SizedBox(height: 12),
                dialogTextField(
                  controller: nomController,
                  label: 'Nom complet (optionnel)',
                  aide: 'Nom complet de la personne invitée.',
                ),
                const Text(
                  'Le compte est créé sans mot de passe : la personne '
                  'l’initialise avec le lien (valable 7 jours).',
                  style: TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
            ),
            FilledButton(
              onPressed: () {
                if (emailController.text.trim().isEmpty ||
                    !emailController.text.contains('@')) {
                  // Tranche Formulaires : jamais de refus silencieux.
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Entrez un e-mail valide '
                        '(ex. membre@eglise.ci).',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(_InviteSaisie(
                  email: emailController.text.trim(),
                  role: role,
                  memberId: memberId,
                  fullName: nomController.text.trim().isEmpty
                      ? null
                      : nomController.text.trim(),
                ));
              },
              child: const Text('Créer l’invitation', style: TextStyle(fontSize: 13.5)),
            ),
          ],
        ),
      ),
    );
    if (saisie == null) return;
    if (!mounted) return;
    try {
      final lien = await context.read<AppState>().api.inviter(
            email: saisie.email,
            role: saisie.role,
            memberId: saisie.memberId,
            fullName: saisie.fullName,
          );
      if (!mounted) return;
      _afficherLienInvitation(lien);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Lien de réinitialisation généré par l'admin (sans SMTP) : la
  /// personne choisit un nouveau mot de passe avec le lien (valable
  /// 24 h, usage unique). L'e-mail est saisi ici ; l'appel API a lieu
  /// dans l'écran, puis le lien est affiché à transmettre.
  Future<void> _lienReinitialisation() async {
    final emailController = TextEditingController();
    final saisie = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Lien de réinitialisation'),
        content: dialogTextField(
          controller: emailController,
          label: 'E-mail du compte *',
          keyboardType: TextInputType.emailAddress,
          hintText: 'Ex. membre@eglise.ci',
          aide: 'L’e-mail du compte qui doit choisir un nouveau '
              'mot de passe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
          ),
          FilledButton(
            onPressed: () {
              final email = emailController.text.trim();
              if (email.isEmpty || !email.contains('@')) {
                // Tranche Formulaires : jamais de refus silencieux —
                // dire ce qui manque.
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Entrez l’e-mail du compte '
                      '(ex. membre@eglise.ci).',
                    ),
                  ),
                );
                return;
              }
              Navigator.of(dialogContext).pop(email);
            },
            child: const Text('Générer le lien', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    );
    if (saisie == null) return;
    if (!mounted) return;
    try {
      final lien =
          await context.read<AppState>().api.adminResetLink(email: saisie);
      if (!mounted) return;
      _afficherLienReinitialisation(lien);
    } catch (e) {
      if (mounted) {
        showApiError(
            context,
            'Impossible de générer le lien : ${e.toString()} '
            '(vérifiez que l’e-mail correspond à un compte existant).');
      }
    }
  }

  /// Affiche le lien de réinitialisation à copier et transmettre.
  void _afficherLienReinitialisation(String lien) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Lien de réinitialisation'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Transmettez ce lien à la personne (WhatsApp, SMS, e-mail). '
              'Il permet de choisir un nouveau mot de passe et expire '
              'dans 24 heures (usage unique).',
            ),
            const SizedBox(height: 12),
            SelectableText(lien),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: lien));
              Navigator.of(dialogContext).pop();
              showSuccess(context, 'Lien copié.');
            },
            child: const Text('Copier le lien', style: TextStyle(fontSize: 13.5)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    );
  }

  /// Affiche le lien d'invitation à copier et transmettre.
  void _afficherLienInvitation(String lien) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invitation créée'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Transmettez ce lien à la personne (WhatsApp, SMS, e-mail). '
              'Il expire dans 7 jours.',
            ),
            const SizedBox(height: 12),
            SelectableText(lien),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: lien));
              Navigator.of(dialogContext).pop();
              showSuccess(context, 'Lien copié.');
            },
            child: const Text('Copier le lien', style: TextStyle(fontSize: 13.5)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    );
  }

  /// Copie un code d'invitation dans le presse-papiers (code fidèle ou
  /// code de tutelle, à transmettre à un membre ou à une église).
  void _copierCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    showSuccess(context, 'Code copié : $code');
  }

  /// Régénère le code de tutelle : confirmation d'abord — l'ancien code
  /// cesse de fonctionner immédiatement, et le lien de présentation
  /// publique partagé avec l'ancien code ne fonctionne plus non plus.
  /// Après régénération, l'église est rechargée (nouveau code affiché)
  /// et la présentation aussi (elle se charge par le code de tutelle).
  /// Le code fidèle, lui, ne se régénère jamais.
  Future<void> _regenererCodeTutelle() async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Régénérer le code de tutelle ?'),
        content: const Text(
          'L’ancien code de tutelle cessera de fonctionner '
          'immédiatement : les églises qui l’utilisent pour se '
          'rattacher à la vôtre devront utiliser le nouveau, et '
          'le lien de présentation publique partagé avec '
          'l’ancien code ne fonctionnera plus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Régénérer', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    );
    if (confirmer != true) return;
    if (!mounted) return;
    try {
      final state = context.read<AppState>();
      final nouveau = await state.api.regenererCode(type: 'tutelle');
      await state.refreshMe();
      if (!mounted) return;
      _refresh();
      showSuccess(context, 'Nouveau code de tutelle : $nouveau');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Module 13 — choisit un logo (PNG/JPG, max 25 Mo, rognage puis
  /// compression), le téléverse et remplit le champ URL du logo
  /// avec l'URL renvoyée. Le champ URL reste disponible en repli.
  Future<void> _choisirLogo(
      TextEditingController logoUrlController, String churchId) async {
    final api = context.read<AppState>().api;
    try {
      final url = await choisirEtTeleverserLogo(
        context,
        api: api,
        churchId: churchId,
      );
      if (url == null) return;
      logoUrlController.text = url;
      if (mounted) showSuccess(context, 'Logo téléversé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _editProfil(
      ProfilEglise profil, EgliseParametres parametres) async {
    final eglise = profil.eglise;
    final nomController = TextEditingController(text: eglise.name);
    final descriptionController =
        TextEditingController(text: eglise.description ?? '');
    final couleurController =
        TextEditingController(text: eglise.couleurPrincipale ?? '');
    final deviseController =
        TextEditingController(text: eglise.devise ?? '');
    final fuseauController =
        TextEditingController(text: eglise.fuseauHoraire ?? '');
    final horairesController = TextEditingController(
      text: eglise.horairesCultes
          .map((h) =>
              '${h.jour} ${h.heure}${h.titre.isNotEmpty ? ' — ${h.titre}' : ''}')
          .join('\n'),
    );
    final addressController =
        TextEditingController(text: parametres.adresse ?? '');
    final phoneController =
        TextEditingController(text: parametres.telephone ?? '');
    final emailController =
        TextEditingController(text: parametres.email ?? '');
    final cityController = TextEditingController(text: eglise.city ?? '');
    final logoUrlController = TextEditingController(
        text: parametres.logoUrl ?? eglise.logoUrl ?? '');
    await showCreateDialog(
      context: context,
      title: 'Modifier le profil de l’église',
      saveLabel: 'Enregistrer',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: nomController,
          label: 'Nom de l’église *',
          aide: 'Ex. Église Évangélique de Cocody',
        ),
        const Text(
          'Les matricules et les cartes ne changent jamais.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
          aide: 'Ce que les visiteurs doivent savoir.',
          maxLines: 3,
        ),
        dialogTextField(
            controller: logoUrlController,
            label: 'URL du logo',
            aide: 'Adresse web du logo (PNG ou JPG).'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FilledButton.tonalIcon(
            onPressed: () => _choisirLogo(logoUrlController, eglise.id),
            icon: const Icon(Icons.image_outlined),
            label: const Text('Choisir un logo (PNG/JPG, max 25 Mo)', style: TextStyle(fontSize: 13)),
          ),
        ),
        // Couleurs prédéfinies avec aperçu, au lieu d'un champ hex libre
        // qu'un débutant ne sait pas remplir (« or », « doré »…).
        _ChoixCouleur(
          controller: couleurController,
          nomEglise: eglise.name,
        ),
        dialogTextField(
            controller: deviseController,
            label: 'Devise',
            aide: 'Ex. FCFA'),
        dialogTextField(
            controller: fuseauController,
            label: 'Fuseau horaire',
            aide: 'Ex. Africa/Abidjan'),
        dialogTextField(
          controller: horairesController,
          label: 'Horaires des cultes',
          aide: 'Un horaire par ligne : jour, heure, puis titre.',
          maxLines: 4,
        ),
        const Text(
          'Un horaire par ligne : jour, heure, puis titre.',
          style: TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 12),
        dialogTextField(
            controller: addressController,
            label: 'Adresse',
            aide: 'Ex. Cocody, rue des Jardins'),
        dialogTextField(
          controller: phoneController,
          label: 'Téléphone',
          keyboardType: TextInputType.phone,
          aide: 'Ex. 07 07 07 07 07',
        ),
        dialogTextField(
          controller: emailController,
          label: 'E-mail',
          keyboardType: TextInputType.emailAddress,
          aide: 'Ex. contact@eglise.ci',
        ),
        dialogTextField(
            controller: cityController,
            label: 'Ville',
            aide: 'Ex. Abidjan'),
      ],
      isValid: () => nomController.text.trim().length >= 2,
      messageInvalide:
          'Entrez le nom de l’église (2 lettres au minimum).',
      onSave: () async {
        final horaires = <HoraireCulte>[];
        for (final line in horairesController.text.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final parts = trimmed.split(RegExp(r'\s+'));
          if (parts.length < 2) continue;
          final jour = parts[0];
          final heure = parts[1];
          final titre = parts.length > 2
              ? parts.sublist(2).join(' ').replaceFirst(
                  RegExp(r'^[—\-]\s*'), '')
              : '';
          horaires.add(HoraireCulte(
            jour: jour,
            heure: heure,
            titre: titre,
          ));
        }
        final appState = context.read<AppState>();
        final api = appState.api;
        try {
          await api.updateProfil(
                churchId: eglise.id,
                name: nomController.text.trim(),
                description: descriptionController.text.trim().isEmpty
                    ? null
                    : descriptionController.text.trim(),
                horaires: horaires,
                couleurPrincipale: couleurController.text.trim().isEmpty
                    ? null
                    : couleurController.text.trim(),
                devise: deviseController.text.trim().isEmpty
                    ? null
                    : deviseController.text.trim(),
                fuseauHoraire: fuseauController.text.trim().isEmpty
                    ? null
                    : fuseauController.text.trim(),
                address: addressController.text.trim().isEmpty
                    ? null
                    : addressController.text.trim(),
                phone: phoneController.text.trim().isEmpty
                    ? null
                    : phoneController.text.trim(),
                email: emailController.text.trim().isEmpty
                    ? null
                    : emailController.text.trim(),
                city: cityController.text.trim().isEmpty
                    ? null
                    : cityController.text.trim(),
              );
          // L'URL du logo n'entre pas dans updateProfil : elle est
          // enregistrée dans les paramètres de l'église.
          final logoUrl = logoUrlController.text.trim();
          if (logoUrl.isNotEmpty &&
              logoUrl != (parametres.logoUrl ?? eglise.logoUrl ?? '')) {
            await api.saveParametres(
                  logoUrl: logoUrl,
                );
          }
          if (mounted) showSuccess(context, 'Profil mis à jour.');
          await appState.refreshMe();
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      appBar: widget.sansAppBar ? null : const AppBarMaquette(title: Text('Mon église')),
      body: FutureBuilder<ProfilEglise>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError) {
            return AppError(
              message: snapshot.error.toString(),
              onRetry: _refresh,
            );
          }
          final profil = snapshot.data!;
          final eglise = profil.eglise;
          final horaires = eglise.horairesCultes;
          return FutureBuilder<EgliseParametres>(
            future: _parametresFuture,
            builder: (context, paramSnapshot) {
              final parametres = paramSnapshot.data;
              return RefreshIndicator(
                onRefresh: () async => _refresh(),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            ChurchAvatar(church: eglise, radius: 40),
                            const SizedBox(height: 12),
                            Text(
                              eglise.nomAffiche,
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            if (eglise.isMere) ...[
                              const SizedBox(height: 8),
                              const MereBadge(),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'Code : ${eglise.code}'
                              '${eglise.city != null ? ' · ${eglise.city}' : ''}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            if (eglise.description != null &&
                                eglise.description!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                eglise.description!,
                                textAlign: TextAlign.center,
                              ),
                            ],
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(builder: (_) => const IdentiteTempleScreen())),
                              icon: const Icon(Icons.church_outlined, size: 20),
                              label: const Text('Identité du temple', style: TextStyle(fontSize: 13.5)),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: parametres == null
                                  ? null
                                  : () => _editProfil(profil, parametres),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Modifier le profil', style: TextStyle(fontSize: 13.5)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SectionTitle(title: 'Horaires des cultes'),
                    Card(
                      child: Column(
                        children: [
                          if (horaires.isEmpty)
                            const EmptyState(
                              icon: Icons.schedule_outlined,
                              message:
                                  'Aucun horaire de culte.',
                            )
                          else
                            ...horaires.map((h) => ListTile(
                                  leading:
                                      const Icon(Icons.schedule_outlined),
                                  title: Text(
                                      h.titre.isEmpty ? 'Culte' : h.titre, style: const TextStyle(fontSize: 13.5)),
                                  subtitle: Text('${h.jour} à ${h.heure}', style: const TextStyle(fontSize: 11.5)),
                                )),
                        ],
                      ),
                    ),
                    const SectionTitle(title: 'Contacts'),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.phone_outlined),
                            title: Text(parametres?.telephone ??
                                'Aucun téléphone renseigné', style: const TextStyle(fontSize: 13.5)),
                          ),
                          ListTile(
                            leading: const Icon(Icons.email_outlined),
                            title: Text(parametres?.email ??
                                'Aucun e-mail renseigné', style: const TextStyle(fontSize: 13.5)),
                          ),
                          ListTile(
                            leading:
                                const Icon(Icons.location_on_outlined),
                            title: Text(parametres?.adresse ??
                                'Aucune adresse renseignée', style: const TextStyle(fontSize: 13.5)),
                          ),
                          if (eglise.devise != null)
                            ListTile(
                              leading:
                                  const Icon(Icons.attach_money_outlined),
                              title: Text('Devise : ${eglise.devise}', style: const TextStyle(fontSize: 13.5)),
                              subtitle: eglise.fuseauHoraire == null
                                  ? null
                                  : Text(
                                      'Fuseau horaire : ${eglise.fuseauHoraire}', style: const TextStyle(fontSize: 11.5)),
                            ),
                        ],
                      ),
                    ),
                    const SectionTitle(title: 'Pasteur principal'),
                    Card(
                      child: Column(
                        children: [
                          if (profil.pasteurPrincipal == null)
                            const EmptyState(
                              icon: Icons.person_outline,
                              message:
                                  'Aucun pasteur principal.',
                            )
                          else
                            ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.person_outline),
                              ),
                              title: Text(profil.pasteurPrincipal!, style: const TextStyle(fontSize: 13.5)),
                            ),
                        ],
                      ),
                    ),
                    const SectionTitle(title: 'Antennes'),
                    Card(
                      child: Column(
                        children: [
                          if (profil.antennes.isEmpty)
                            const EmptyState(
                              icon: Icons.account_tree_outlined,
                              message:
                                  'Aucune antenne rattachée.',
                            )
                          else
                            ...profil.antennes.map((a) => ListTile(
                                  leading:
                                      ChurchAvatar(church: a, radius: 20),
                                  title: Text(a.name, style: const TextStyle(fontSize: 13.5)),
                                  subtitle: Text(
                                      '${a.code}${a.city != null ? ' · ${a.city}' : ''}', style: const TextStyle(fontSize: 11.5)),
                                )),
                        ],
                      ),
                    ),
                    if (state.isAdmin) ...[
                      const SectionTitle(title: 'Codes d’invitation'),
                      const Text(
                        'Code fidèle : inscription des membres. Code de tutelle : rattachement d’une église.',
                      ),
                      const SizedBox(height: 8),
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.key_outlined),
                              title: const Text('Code fidèle', style: TextStyle(fontSize: 13.5)),
                              subtitle: Text(
                                state.church?.codeFidele ??
                                    'Disponible après la prochaine connexion.',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: state.church?.codeFidele == null
                                  ? null
                                  : IconButton(
                                      icon:
                                          const Icon(Icons.copy_outlined),
                                      tooltip: 'Copier le code fidèle',
                                      onPressed: () => _copierCode(
                                          state.church!.codeFidele!),
                                    ),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              leading:
                                  const Icon(Icons.key_outlined),
                              title: const Text('Code de tutelle', style: TextStyle(fontSize: 13.5)),
                              subtitle: Text(state.church?.code ?? '', style: const TextStyle(fontSize: 11.5)),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon:
                                        const Icon(Icons.refresh_outlined),
                                    tooltip:
                                        'Régénérer le code de tutelle',
                                    onPressed: _regenererCodeTutelle,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.copy_outlined),
                                    tooltip: 'Copier le code de tutelle',
                                    onPressed: () =>
                                        _copierCode(state.church!.code),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const SectionTitle(title: 'Demandes de liaison'),
                      FilledButton.icon(
                        onPressed: _inviter,
                        icon: const Icon(Icons.person_add_outlined),
                        label: const Text('Inviter une personne', style: TextStyle(fontSize: 13.5)),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _lienReinitialisation,
                        icon: const Icon(Icons.link_outlined),
                        label: const Text('Lien de réinitialisation', style: TextStyle(fontSize: 13.5)),
                      ),
                      const SizedBox(height: 12),
                      FutureBuilder<List<DemandeLiaison>>(
                        future: _demandesFuture,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const AppLoading();
                          }
                          if (snapshot.hasError) {
                            return AppError(
                              message: snapshot.error.toString(),
                              onRetry: () =>
                                  setState(_refreshDemandes),
                            );
                          }
                          final demandes = snapshot.data ?? [];
                          if (demandes.isEmpty) {
                            return const EmptyState(
                              icon: Icons.link_outlined,
                              message:
                                  'Aucune demande de liaison en attente.',
                            );
                          }
                          return Column(
                            children: demandes
                                .map((d) => Card(
                                      child: ListTile(
                                        leading: const CircleAvatar(
                                          child:
                                              Icon(Icons.person_outline),
                                        ),
                                        title: Text(d.membreNom, style: const TextStyle(fontSize: 13.5)),
                                        subtitle: Text(
                                            '${d.matricule} · ${d.userEmail}', style: const TextStyle(fontSize: 11.5)),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.check,
                                                  color: PaletteAdmin.violet),
                                              tooltip: 'Valider',
                                              onPressed: () =>
                                                  _decider(d, true),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.close,
                                                  color: PaletteAdmin.rouge),
                                              tooltip: 'Refuser',
                                              onPressed: () =>
                                                  _decider(d, false),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ))
                                .toList(),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ));
  }
}

/// Données saisies dans le dialogue d'invitation (avant l'appel API).
class _InviteSaisie {
  final String email;
  final String role;
  final String? memberId;
  final String? fullName;

  const _InviteSaisie({
    required this.email,
    required this.role,
    this.memberId,
    this.fullName,
  });
}

/// Choix de la couleur principale de l'église : couleurs prédéfinies
/// avec aperçu de l'avatar, au lieu d'un champ hex libre qu'un débutant
/// ne sait pas remplir. La couleur choisie est écrite dans [controller]
/// au format hex. Une couleur déjà enregistrée hors de la liste est
/// gardée comme « Couleur actuelle ».
class _ChoixCouleur extends StatefulWidget {
  final TextEditingController controller;
  final String nomEglise;

  const _ChoixCouleur({required this.controller, required this.nomEglise});

  @override
  State<_ChoixCouleur> createState() => _ChoixCouleurState();
}

class _ChoixCouleurState extends State<_ChoixCouleur> {
  static const _choix = <String, String>{
    'Bleu nuit': '#0B1F3A',
    'Bleu nuit profond': '#12294D',
    'Or': '#D4A72C',
    'Or foncé': '#8A6A12',
    'Bleu': '#2563EB',
    'Violet': '#6B4C7A',
    'Rouge': '#B3261E',
  };

  late String _choisie;

  @override
  void initState() {
    super.initState();
    _choisie = widget.controller.text.trim().toUpperCase();
    if (_choisie.isEmpty) {
      // Pas de couleur : le bleu nuit, comme l'avatar par défaut.
      _choisie = '#0B1F3A';
      widget.controller.text = _choisie;
    }
  }

  Color _couleur(String hex) {
    final nettoye = hex.replaceFirst('#', '');
    final valeur = int.tryParse('FF$nettoye', radix: 16);
    return valeur == null ? PaletteAdmin.violet : Color(valeur);
  }

  @override
  Widget build(BuildContext context) {
    final entrees = Map<String, String>.of(_choix);
    if (!entrees.containsValue(_choisie)) {
      entrees['Couleur actuelle'] = _choisie;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Couleur principale', style: TextStyle(fontSize: 10.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              ChurchAvatar(
                church: Church(
                  id: '',
                  code: '',
                  name: widget.nomEglise,
                  status: 'active',
                  couleurPrincipale: _choisie,
                ),
                radius: 20,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entree in entrees.entries)
                ChoiceChip(
                  label: Text(entree.key, style: const TextStyle(fontSize: 12.5)),
                  selected: _choisie == entree.value,
                  avatar: CircleAvatar(
                    backgroundColor: _couleur(entree.value),
                    radius: 10,
                  ),
                  onSelected: (_) {
                    setState(() => _choisie = entree.value);
                    widget.controller.text = entree.value;
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
