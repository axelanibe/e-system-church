import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/composants.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/interieurs_a_maquette.dart';
import '../models/church.dart';
import '../models/fidele.dart';
import '../models/member.dart';
import '../models/parametres.dart';
import '../models/profil.dart';
import '../models/transfert.dart';
import '../services/membres_pagination.dart';
import '../state/app_state.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../utils/logo_eglise.dart';
import '../utils/villes_pays.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/flux_logo.dart';
import '../widgets/membres_esc.dart';
import '../widgets/selecteur_indicatif_pays.dart';
import 'identite_institutionnelle_screen.dart';
import 'identite_temple_screen.dart';
import 'ma_cellule_transfert_screen.dart';
import 'reglage_bienvenue_adresse_screen.dart';
import 'settings_screen.dart';

/// Mon église, maquette exacte. Fidèle en lecture seule avec
/// transfert, calendrier dans le Menu seulement. Côté église,
/// identité réelle, codes et QR, horaires et contacts visibles,
/// invitations et rôles et responsables dans le surplus.
/// Aucune écriture explicative.
class MonEgliseScreen extends StatefulWidget {
  const MonEgliseScreen({super.key, this.sansAppBar = false});

  /// Sans barre de titre, intégré à Mon église identité.
  final bool sansAppBar;

  @override
  State<MonEgliseScreen> createState() => _MonEgliseScreenState();
}

class _MonEgliseScreenState extends State<MonEgliseScreen> {
  late Future<ProfilEglise> _future;
  late Future<EgliseParametres> _parametresFuture;
  Future<List<DemandeLiaison>>? _demandesFuture;
  Future<FideleProfil?>? _moiFuture;
  Future<TransfertMembre?>? _transfertFuture;
  Future<List<Map<String, dynamic>>>? _revocationsFuture;
  bool _annulationTransfert = false;
  bool _logoEnvoi = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _future = _load();
    _parametresFuture = state.api.getParametres();
    if (state.isAdmin) {
      _demandesFuture = state.api.getDemandesLiaison();
      if (state.church?.parentChurchId != null) {
        _revocationsFuture = state.api.getMesRevocationsFonctions();
      }
    }
    if (state.isMembre) {
      _moiFuture = state.api.getMoi();
      _transfertFuture = state.api.getMonTransfert();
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
      _refreshFidele();
    });
  }

  void _refreshDemandes() {
    final state = context.read<AppState>();
    if (state.isAdmin) {
      _demandesFuture = state.api.getDemandesLiaison();
      if (state.church?.parentChurchId != null) {
        _revocationsFuture = state.api.getMesRevocationsFonctions();
      }
    }
  }

  Future<void> _contesterRevocation(Map<String, dynamic> revocation) async {
    final motif = TextEditingController();
    final valide = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Contester la révocation'),
            content: TextField(
              controller: motif,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Motif contestation',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Retour'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Envoyer'),
              ),
            ],
          ),
    );
    if (valide != true || !mounted) return;
    try {
      await context.read<AppState>().api.contesterRevocationFonctions(
        '${revocation['id']}',
        motif: motif.text.trim(),
      );
      if (!mounted) return;
      showSuccess(
        context,
        context.read<AppState>().church?.organisation.estEglise ?? true
            ? 'Contestation envoyée à l’église mère.'
            : 'Contestation envoyée à la racine.',
      );
      setState(_refreshDemandes);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _carteRevocationsTutelle() {
    final future = _revocationsFuture;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snapshot) {
        final lignes = snapshot.data ?? const [];
        if (lignes.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _titreCompact('Révocations fonctions'),
            _carteValeurs([
              for (final r in lignes.take(5))
                (
                  '${r['membre_nom'] ?? ''}',
                  '${r['statut'] ?? ''} · ${r['motif'] ?? ''}',
                ),
            ]),
            for (final r in lignes.where((r) => r['statut'] == 'active'))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: () => _contesterRevocation(r),
                  child: Text('Contester, ${r['membre_nom'] ?? ''}'),
                ),
              ),
          ],
        );
      },
    );
  }

  void _refreshFidele() {
    final state = context.read<AppState>();
    if (!state.isMembre) return;
    _moiFuture = state.api.getMoi();
    _transfertFuture = state.api.getMonTransfert();
  }

  /// Valide ou refuse une demande de liaison (admin).
  Future<void> _decider(DemandeLiaison demande, bool accepter) async {
    try {
      await context.read<AppState>().api.decideDemandeLiaison(
        demande.id,
        accept: accepter,
      );
      if (mounted) {
        showSuccess(
          context,
          accepter
              ? (context.read<AppState>().church?.organisation.estEglise ??
                      true
              ? 'Liaison validée : le fidèle peut se connecter.'
                  : 'Liaison validée : le membre peut se connecter.')
              : 'Demande refusée.',
        );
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
      // Tous les membres, page par page : aucun plafond à 100.
      membres = await chargerTousLesMembres(api);
    } catch (e) {
      // La liste est facultative : l'invitation sans fiche liée
      // reste possible, mais l'échec est dit, pas avalé.
      if (mounted) {
        showApiError(
          context,
          'Membres indisponibles. ${messageErreurSimple(e)}',
        );
      }
    }
    if (!mounted) return;
    String? memberId;
    final saisie = await showDialog<_InviteSaisie>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: const Text('Inviter une personne'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        dialogTextField(
                          controller: emailController,
                          label: 'E-mail *',
                          keyboardType: TextInputType.emailAddress,
                          aide: 'Ex. membre@eglise.ci',
                        ),
                        dialogDropdown<String>(
                          value: role,
                          label:
                              context
                                  .read<AppState>()
                                  .church
                                  ?.organisation
                                  .libelleRoleDans ??
                              'Rôle dans l’église',
                          options: {
                            'membre':
                                context
                                            .read<AppState>()
                                            .church
                                            ?.organisation
                                            .estEglise ??
                                        true
                                    ? 'Membre (fidèle)'
                                    : 'Membre',
                            'tresorier': 'Trésorier',
                            'responsable_culte': 'Responsable de culte',
                            'admin_eglise':
                                context
                                    .read<AppState>()
                                    .church
                                    ?.organisation
                                    .libelleAdmin ??
                                'Admin d’église',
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
                        ),
                        const SizedBox(height: 12),
                        dialogTextField(
                          controller: nomController,
                          label: 'Nom complet (optionnel)',
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text(
                        'Annuler',
                        style: TextStyle(fontSize: 13.5),
                      ),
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
                        Navigator.of(dialogContext).pop(
                          _InviteSaisie(
                            email: emailController.text.trim(),
                            role: role,
                            memberId: memberId,
                            fullName:
                                nomController.text.trim().isEmpty
                                    ? null
                                    : nomController.text.trim(),
                          ),
                        );
                      },
                      child: const Text(
                        'Créer l’invitation',
                        style: TextStyle(fontSize: 13.5),
                      ),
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
  /// 1 heure, usage unique). L'e-mail est saisi ici ; l'appel API a lieu
  /// dans l'écran, puis le lien est affiché à transmettre.
  Future<void> _lienReinitialisation() async {
    final emailController = TextEditingController();
    final saisie = await showDialog<String>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Lien de réinitialisation'),
            content: dialogTextField(
              controller: emailController,
              label: 'E-mail du compte *',
              keyboardType: TextInputType.emailAddress,
              hintText: 'Ex. membre@eglise.ci',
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
                child: const Text(
                  'Envoyer le lien',
                  style: TextStyle(fontSize: 13.5),
                ),
              ),
            ],
          ),
    );
    if (saisie == null) return;
    if (!mounted) return;
    try {
      final message = await context.read<AppState>().api.adminResetLink(
        email: saisie,
      );
      if (!mounted) return;
      showSuccess(context, message);
    } catch (e) {
      if (mounted) {
        showApiError(
          context,
          'Impossible d’envoyer le lien : ${e.toString()} '
          '(vérifiez que l’e-mail correspond à un compte existant).',
        );
      }
    }
  }

  /// Affiche le lien d'invitation à copier et transmettre.
  void _afficherLienInvitation(String lien) {
    showDialog<void>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Invitation créée'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Expire dans 7 jours.'),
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
                child: const Text(
                  'Copier le lien',
                  style: TextStyle(fontSize: 13.5),
                ),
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
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Régénérer le code de tutelle ?'),
            content: const Text('L’ancien code cessera de fonctionner.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text(
                  'Régénérer',
                  style: TextStyle(fontSize: 13.5),
                ),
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
    TextEditingController logoUrlController,
    String churchId, {
    ValueChanged<bool>? onEnvoi,
  }) async {
    if (_logoEnvoi) return;
    final state = context.read<AppState>();
    try {
      final url = await choisirEtTeleverserLogo(
        context,
        api: state.api,
        churchId: churchId,
        envoyer: (base64) => state.changerLogoEglise(churchId, base64),
        onEnvoi: (envoi) {
          _logoEnvoi = envoi;
          onEnvoi?.call(envoi);
        },
      );
      if (url == null) return;
      logoUrlController.text = url;
      if (mounted) {
        _refresh();
        showSuccess(context, 'Logo mis à jour partout.');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      _logoEnvoi = false;
      onEnvoi?.call(false);
    }
  }

  Future<void> _editProfil(
    ProfilEglise profil,
    EgliseParametres parametres,
  ) async {
    final eglise = profil.eglise;
    final nomController = TextEditingController(text: eglise.name);
    final descriptionController = TextEditingController(
      text: eglise.description ?? '',
    );
    final couleurController = TextEditingController(
      text: eglise.couleurPrincipale ?? '',
    );
    final deviseController = TextEditingController(text: eglise.devise ?? '');
    final fuseauController = TextEditingController(
      text: eglise.fuseauHoraire ?? '',
    );
    final horairesController = TextEditingController(
      text: eglise.horairesCultes
          .map(
            (h) =>
                '${h.jour} ${h.heure}${h.titre.isNotEmpty ? ' — ${h.titre}' : ''}',
          )
          .join('\n'),
    );
    final phoneController = TextEditingController(
      text: parametres.telephone ?? '',
    );
    final emailController = TextEditingController(text: parametres.email ?? '');
    final logoUrlController = TextEditingController(
      text: parametres.logoUrl ?? eglise.logoUrl ?? '',
    );
    await showCreateDialog(
      context: context,
      title: eglise.organisation.libelleProfil,
      saveLabel: 'Enregistrer',
      fields: [
        dialogTextField(
          controller: nomController,
          label: eglise.organisation.libelleNom,
          aide:
              eglise.organisation.estEglise
                  ? 'Ex. Église Évangélique de Cocody'
                  : 'Ex. Organisation de Cocody',
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
          maxLines: 3,
        ),
        dialogTextField(controller: logoUrlController, label: 'URL du logo'),
        _ChampLogoProfil(
          controller: logoUrlController,
          onChoisir:
              (onEnvoi) =>
                  _choisirLogo(logoUrlController, eglise.id, onEnvoi: onEnvoi),
        ),
        // Couleurs prédéfinies avec aperçu, au lieu d'un champ hex libre
        // qu'un débutant ne sait pas remplir (« or », « doré »…).
        _ChoixCouleur(controller: couleurController, nomEglise: eglise.name),
        dialogTextField(
          controller: deviseController,
          label: 'Devise',
          aide: 'Ex. FCFA',
        ),
        dialogTextField(
          controller: fuseauController,
          label: 'Fuseau horaire',
          aide: 'Ex. Africa/Abidjan',
        ),
        dialogTextField(
          controller: horairesController,
          label: 'Horaires des cultes',
          maxLines: 4,
        ),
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
      ],
      isValid: () => nomController.text.trim().length >= 2,
      messageInvalide:
          eglise.organisation.estEglise
              ? 'Entrez le nom de l’église (2 lettres au minimum).'
              : 'Entrez le nom de l’organisation (2 lettres au minimum).',
      onSave: () async {
        final horaires = <HoraireCulte>[];
        for (final line in horairesController.text.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final parts = trimmed.split(RegExp(r'\s+'));
          if (parts.length < 2) continue;
          final jour = parts[0];
          final heure = parts[1];
          final titre =
              parts.length > 2
                  ? parts
                      .sublist(2)
                      .join(' ')
                      .replaceFirst(RegExp(r'^[—\-]\s*'), '')
                  : '';
          horaires.add(HoraireCulte(jour: jour, heure: heure, titre: titre));
        }
        final appState = context.read<AppState>();
        final api = appState.api;
        try {
          await api.updateProfil(
            churchId: eglise.id,
            name: nomController.text.trim(),
            description:
                descriptionController.text.trim().isEmpty
                    ? null
                    : descriptionController.text.trim(),
            horaires: horaires,
            couleurPrincipale:
                couleurController.text.trim().isEmpty
                    ? null
                    : couleurController.text.trim(),
            devise:
                deviseController.text.trim().isEmpty
                    ? null
                    : deviseController.text.trim(),
            fuseauHoraire:
                fuseauController.text.trim().isEmpty
                    ? null
                    : fuseauController.text.trim(),
            phone:
                phoneController.text.trim().isEmpty
                    ? null
                    : phoneController.text.trim(),
            email:
                emailController.text.trim().isEmpty
                    ? null
                    : emailController.text.trim(),
          );
          // L'URL du logo n'entre pas dans updateProfil : elle est
          // enregistrée dans les paramètres de l'église.
          final logoUrl = logoUrlController.text.trim();
          if (logoUrl.isNotEmpty &&
              logoUrl != (parametres.logoUrl ?? eglise.logoUrl ?? '')) {
            await api.saveParametres(logoUrl: logoUrl);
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

  String _temple(Church eglise) {
    final temple = (eglise.nomTemple ?? '').trim();
    return temple.isNotEmpty ? temple : eglise.nomAffiche;
  }

  String _commune(Church eglise) {
    final commune = (eglise.commune ?? '').trim();
    if (commune.isNotEmpty) return commune;
    return (eglise.city ?? '').trim();
  }

  String _pays(Church eglise) {
    final iso = (eglise.paysIso ?? '').trim().toUpperCase();
    final nom = (eglise.country ?? '').trim();
    final libelle =
        nom.isNotEmpty ? nom : (iso.isEmpty ? '' : indicatifParIso(iso).nom);
    if (libelle.isEmpty) return '';
    final drapeau = iso.isEmpty ? '' : drapeauPays(iso);
    return drapeau.isEmpty ? libelle : '$drapeau $libelle';
  }

  Widget _logo(Church eglise, {double taille = 44, bool surBleu = false}) {
    final url = resoudreUrlLogoEglise(
      eglise.logoUrl,
      baseUrl: context.watch<AppState>().apiBaseUrl,
    );
    if (url == null) return MaquetteLogo(taille: taille, surBleu: surBleu);
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: Image.network(
        url,
        width: taille,
        height: taille,
        fit: BoxFit.contain,
        errorBuilder:
            (_, _, _) => MaquetteLogo(taille: taille, surBleu: surBleu),
      ),
    );
    if (!surBleu) return image;
    return Container(
      width: taille,
      height: taille,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(11),
      ),
      child: image,
    );
  }

  Widget _bandeauIdentite(Church eglise) {
    final sousTitre = _commune(eglise);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _logo(eglise),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MaquetteNomUneLigne(
                  texte: _temple(eglise),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                if (sousTitre.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    sousTitre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ligneValeur(String libelle, String valeur, {bool separateur = true}) {
    final pleineLargeur =
        libelle == 'Nom complet' ||
        libelle == 'Pasteur principal' ||
        libelle == 'Leader' ||
        libelle == 'Président';
    return Column(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child:
              pleineLargeur
                  ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        libelle,
                        softWrap: true,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        valeur,
                        softWrap: true,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ],
                  )
                  : Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          libelle,
                          softWrap: true,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 3,
                        child: Text(
                          valeur,
                          softWrap: true,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                      ),
                    ],
                  ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  Widget _carteValeurs(List<(String, String)> lignes) {
    final visibles = lignes.where((l) => l.$2.trim().isNotEmpty).toList();
    if (visibles.isEmpty) return const SizedBox.shrink();
    return ListeMaquette(
      enfants: [
        for (var i = 0; i < visibles.length; i++)
          _ligneValeur(
            visibles[i].$1,
            visibles[i].$2,
            separateur: i < visibles.length - 1,
          ),
      ],
    );
  }

  Future<void> _annulerTransfert(TransfertMembre transfert) async {
    if (_annulationTransfert) return;
    setState(() => _annulationTransfert = true);
    try {
      await context.read<AppState>().api.annulerMonTransfert(transfert.id);
      if (!mounted) return;
      showSuccess(context, 'Demande annulée.');
      setState(_refreshFidele);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _annulationTransfert = false);
    }
  }

  Widget _ligneErreurSimple(String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            message,
            style: const TextStyle(color: PaletteEsc.texteSecondaire),
          ),
          const SizedBox(height: 8),
          BoutonSmartFidele(
            icone: 'refresh-cw',
            label: 'Réessayer',
            style: BoutonSmartStyle.secondaire,
            onPressed: () => setState(_refreshFidele),
          ),
        ],
      ),
    );
  }

  Widget _vueFidele(
    AppState state,
    ProfilEglise profil,
    EgliseParametres? parametres,
  ) {
    final eglise = profil.eglise;
    return FutureBuilder<FideleProfil?>(
      future: _moiFuture,
      builder: (context, moiSnapshot) {
        return FutureBuilder<TransfertMembre?>(
          future: _transfertFuture,
          builder: (context, transfertSnapshot) {
            final transfert = transfertSnapshot.data;
            final enAttente = transfert?.status == 'en_attente';
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  _bandeauIdentite(eglise),
                  if (moiSnapshot.hasError)
                    _ligneErreurSimple(
                      'Profil indisponible. '
                      '${messageErreurSimple(moiSnapshot.error!)}',
                    ),
                  if (transfertSnapshot.hasError)
                    _ligneErreurSimple(
                      'Transfert indisponible. '
                      '${messageErreurSimple(transfertSnapshot.error!)}',
                    ),
                  _carteValeurs([
                    ('Nom complet', eglise.name),
                    (eglise.organisation.nomLieu, _temple(eglise)),
                    ('Commune ou ville', _commune(eglise)),
                    ('Pays', _pays(eglise)),
                    ('Devise', state.devise),
                    (
                      eglise.organisation.libelleCodeMembre,
                      eglise.codeFidele ?? '',
                    ),
                  ]),
                  if (enAttente) ...[
                    const MaquetteTitreSection(titre: 'Transfert en attente'),
                    _carteValeurs([
                      ('État', 'En attente d’acceptation'),
                      ('Destination', transfert!.egliseArriveeNom),
                      ('Rôle', state.roleLabel),
                      ('Motif', transfert.motif ?? ''),
                    ]),
                    BoutonSmartFidele(
                      icone: 'x',
                      label: 'Annuler la demande',
                      style: BoutonSmartStyle.secondaire,
                      chargement: _annulationTransfert,
                      onPressed:
                          _annulationTransfert
                              ? null
                              : () => _annulerTransfert(transfert),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!enAttente)
                    ListeMaquette(
                      enfants: [
                        LigneMaquette(
                          icone: 'send',
                          titre: 'Demander un transfert',
                          separateur: false,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const DemanderTransfertScreen(),
                              ),
                            );
                            if (mounted) setState(_refreshFidele);
                          },
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _carteCodeQr(AppState state, Church eglise) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.bleu,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: PaletteEsc.bleu,
        child: InkWell(
          onTap:
              state.isAdmin
                  ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const IdentiteTempleScreen(),
                    ),
                  )
                  : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                _logo(eglise, taille: 38, surBleu: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: _temple(eglise),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                      if (_commune(eglise).isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          _commune(eglise),
                          softWrap: true,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.blanc.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (state.isAdmin)
                  const IconeLucide(
                    nom: 'pencil',
                    taille: 19,
                    couleur: PaletteEsc.blanc,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _titreCompact(String titre, {Widget? fin}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titre,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PaletteEsc.texte,
              ),
            ),
          ),
          if (fin != null) fin,
        ],
      ),
    );
  }

  Widget _codesQrCompacts(AppState state, Church eglise) {
    final code = eglise.code.trim();
    final codeFidele =
        (state.church?.codeFidele ?? eglise.codeFidele ?? '').trim();
    final qrData = codeFidele.isNotEmpty ? codeFidele : code;
    if (qrData.isEmpty && code.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titreCompact('Codes et QR'),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              if (qrData.isNotEmpty)
                Tooltip(
                  message: 'Codes et QR',
                  child: Material(
                    color: PaletteEsc.surface,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _feuilleCodes(state, eglise),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: QrImageView(data: qrData, size: 56),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (codeFidele.isNotEmpty)
                      _ligneCodeCompact(
                        eglise.organisation.libelleCodeMembre,
                        codeFidele,
                        separateur: code.isNotEmpty,
                      ),
                    if (code.isNotEmpty)
                      _ligneCodeCompact(
                        'Code de tutelle',
                        code,
                        separateur: false,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _ligneCodeCompact(
    String libelle,
    String code, {
    required bool separateur,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: () => _copierCode(code),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        libelle,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                      Text(
                        code,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ],
                  ),
                ),
                const IconeLucide(
                  nom: 'copy',
                  taille: 19,
                  couleur: PaletteEsc.bleu,
                ),
              ],
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  Future<void> _surplusEglise() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre:
          context.read<AppState>().church?.organisation.libellePossessif ??
          'Mon église',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FutureBuilder<List<DemandeLiaison>>(
                future: _demandesFuture,
                builder:
                    (context, snapshot) => LigneMaquette(
                      icone: 'user-plus',
                      titre: 'Invitations',
                      valeur:
                          snapshot.hasData ? '${snapshot.data!.length}' : null,
                      onTap:
                          () => Navigator.of(sheetContext).pop('invitations'),
                    ),
              ),
              LigneMaquette(
                icone: 'users-round',
                titre: 'Rôles et responsables',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('roles'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'invitations') await _feuilleInvitations();
    if (choix == 'roles' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const SettingsScreen(ongletInitial: 3),
        ),
      );
    }
  }

  Future<void> _feuilleCodes(AppState state, Church eglise) async {
    final code = eglise.code.trim();
    final codeFidele =
        (state.church?.codeFidele ?? eglise.codeFidele ?? '').trim();
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Codes',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (codeFidele.isNotEmpty) ...[
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: PaletteEsc.blanc,
                      border: Border.all(color: PaletteEsc.ligne),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: QrImageView(data: codeFidele, size: 180),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              ListeMaquette(
                bas: 0,
                enfants: [
                  if (codeFidele.isNotEmpty)
                    LigneMaquette(
                      icone: 'qr-code',
                      titre: eglise.organisation.libelleCodeMembre,
                      sousTitre: codeFidele,
                      fin: const IconeLucide(
                        nom: 'copy',
                        taille: 20,
                        couleur: PaletteEsc.bleu,
                      ),
                      onTap: () => _copierCode(codeFidele),
                    ),
                  if (state.isAdmin &&
                      (state.church?.isMere ?? true) &&
                      code.isNotEmpty)
                    LigneMaquette(
                      icone: 'key',
                      titre: 'Code de tutelle',
                      sousTitre: code,
                      separateur: state.isAdmin,
                      fin: const IconeLucide(
                        nom: 'copy',
                        taille: 20,
                        couleur: PaletteEsc.bleu,
                      ),
                      onTap: () => _copierCode(code),
                    ),
                  if (state.isAdmin && (state.church?.isMere ?? true))
                    LigneMaquette(
                      icone: 'refresh-cw',
                      titre: 'Régénérer le code de tutelle',
                      separateur: false,
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        await _regenererCodeTutelle();
                      },
                    ),
                ],
              ),
            ],
          ),
    );
  }

  Future<void> _feuilleHoraires(
    AppState state,
    ProfilEglise profil,
    EgliseParametres? parametres,
  ) async {
    final horaires = profil.eglise.horairesCultes;
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Horaires',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (horaires.isEmpty)
                const EtatVideMaquette(message: 'Aucun horaire.')
              else
                ListeMaquette(
                  bas: 0,
                  enfants: [
                    for (var i = 0; i < horaires.length; i++)
                      LigneMaquette(
                        icone: 'clock',
                        titre:
                            horaires[i].titre.isEmpty
                                ? 'Culte'
                                : horaires[i].titre,
                        sousTitre: '${horaires[i].jour} à ${horaires[i].heure}',
                        separateur: i < horaires.length - 1,
                      ),
                  ],
                ),
              if (state.isAdmin && parametres != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await _editProfil(profil, parametres);
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Modifier'),
                ),
              ],
            ],
          ),
    );
  }

  Future<void> _feuilleContacts(
    AppState state,
    ProfilEglise profil,
    EgliseParametres? parametres,
  ) async {
    final eglise = profil.eglise;
    final telephone = (parametres?.telephone ?? eglise.phone ?? '').trim();
    final email = (parametres?.email ?? eglise.email ?? '').trim();
    final adresse = (parametres?.adresse ?? '').trim();
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Contacts',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (telephone.isEmpty && email.isEmpty && adresse.isEmpty)
                const EtatVideMaquette(message: 'Aucun contact.')
              else
                ListeMaquette(
                  bas: 0,
                  enfants: [
                    if (telephone.isNotEmpty)
                      LigneMaquette(
                        icone: 'phone',
                        titre: telephone,
                        separateur: email.isNotEmpty || adresse.isNotEmpty,
                      ),
                    if (email.isNotEmpty)
                      LigneMaquette(
                        icone: 'mail',
                        titre: email,
                        separateur: adresse.isNotEmpty,
                      ),
                    if (adresse.isNotEmpty)
                      LigneMaquette(
                        icone: 'map-pin',
                        titre: adresse,
                        separateur: false,
                      ),
                  ],
                ),
              if (state.isAdmin && parametres != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await _editProfil(profil, parametres);
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Modifier'),
                ),
              ],
            ],
          ),
    );
  }

  Future<void> _feuilleInvitations() async {
    await montrerFeuilleEsc<void>(
      context: context,
      titre: 'Invitations',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListeMaquette(
                bas: 12,
                enfants: [
                  LigneMaquette(
                    icone: 'user-plus',
                    titre: 'Inviter une personne',
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _inviter();
                    },
                  ),
                  LigneMaquette(
                    icone: 'key',
                    titre: 'Lien de réinitialisation',
                    separateur: false,
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _lienReinitialisation();
                    },
                  ),
                ],
              ),
              FutureBuilder<List<DemandeLiaison>>(
                future: _demandesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: PaletteEsc.bleu,
                        ),
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return EtatVideMaquette(
                      message: messageErreurSimple(snapshot.error!),
                    );
                  }
                  final demandes = snapshot.data ?? const <DemandeLiaison>[];
                  if (demandes.isEmpty) {
                    return const EtatVideMaquette(
                      message: 'Aucune demande de liaison.',
                    );
                  }
                  return ListeMaquette(
                    bas: 0,
                    enfants: [
                      for (var i = 0; i < demandes.length; i++)
                        LigneMaquette(
                          icone: 'user',
                          titre: demandes[i].membreNom,
                          sousTitre:
                              '${demandes[i].matricule} · ${demandes[i].userEmail}',
                          separateur: i < demandes.length - 1,
                          fin: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const IconeLucide(
                                  nom: 'check',
                                  taille: 20,
                                  couleur: PaletteEsc.bleu,
                                ),
                                tooltip: 'Valider',
                                onPressed: () async {
                                  Navigator.of(sheetContext).pop();
                                  await _decider(demandes[i], true);
                                },
                              ),
                              IconButton(
                                icon: const IconeLucide(
                                  nom: 'x',
                                  taille: 20,
                                  couleur: PaletteEsc.rouge,
                                ),
                                tooltip: 'Refuser',
                                onPressed: () async {
                                  Navigator.of(sheetContext).pop();
                                  await _decider(demandes[i], false);
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
    );
  }

  Widget _vueEglise(
    AppState state,
    ProfilEglise profil,
    EgliseParametres? parametres,
  ) {
    final eglise = profil.eglise;
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
        children: [
          _carteCodeQr(state, eglise),
          _titreCompact(
            'Informations',
            fin:
                state.isAdmin
                    ? BoutonSurplusCompact(onTap: _surplusEglise)
                    : null,
          ),
          _carteValeurs([
            if (eglise.name.trim() != _temple(eglise))
              ('Nom complet', eglise.name),
            ('Commune ou ville', _commune(eglise)),
            ('Pays', _pays(eglise)),
            ('Devise', state.devise),
            (eglise.organisation.dirigeant, profil.pasteurPrincipal ?? ''),
          ]),
          ListeMaquette(
            enfants: [
              if (state.isAdmin && parametres != null)
                LigneMaquette(
                  icone: 'pencil',
                  titre: 'Modifier',
                  onTap: () => _editProfil(profil, parametres),
                ),
              LigneMaquette(
                icone: 'clock',
                titre: 'Horaires',
                valeur: '${eglise.horairesCultes.length}',
                onTap: () => _feuilleHoraires(state, profil, parametres),
              ),
              LigneMaquette(
                icone: 'phone',
                titre: 'Contacts',
                valeur:
                    '${[parametres?.telephone ?? eglise.phone, parametres?.email ?? eglise.email, parametres?.adresse].where((v) => (v ?? '').trim().isNotEmpty).length}',
                separateur: state.isAdmin,
                onTap: () => _feuilleContacts(state, profil, parametres),
              ),
              if (state.isAdmin)
                LigneMaquette(
                  icone: 'map-pin',
                  titre: 'Réglage Bienvenue',
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ReglageBienvenueAdresseScreen(),
                        ),
                      ),
                ),
              if (state.isAdmin)
                LigneMaquette(
                  icone: 'file-text',
                  titre: 'Identité institutionnelle',
                  separateur: false,
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder:
                              (_) => const IdentiteInstitutionnelleScreen(),
                        ),
                      ),
                ),
            ],
          ),
          _carteRevocationsTutelle(),
          _codesQrCompacts(state, eglise),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Theme(
      data:
          state.isMembre
              ? AppTheme.themeMembre(Theme.of(context))
              : AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar:
            widget.sansAppBar
                ? null
                : AppBarMaquette(
                  automaticallyImplyLeading: false,
                  leadingWidth: 84,
                  leading: const RetourMotMaquette(),
                  title: Text(
                    state.church?.organisation.libellePossessif ?? 'Mon église',
                  ),
                ),
        body: FutureBuilder<ProfilEglise>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError || snapshot.data == null) {
              return AppError(
                message:
                    snapshot.hasError
                        ? messageErreurSimple(snapshot.error!)
                        : '${state.church?.organisation.libellePossessif ?? 'Mon église'} non lisible.',
                onRetry: _refresh,
              );
            }
            final profil = snapshot.data!;
            return FutureBuilder<EgliseParametres>(
              future: _parametresFuture,
              builder: (context, paramSnapshot) {
                final parametres = paramSnapshot.data;
                return state.isMembre
                    ? _vueFidele(state, profil, parametres)
                    : _vueEglise(state, profil, parametres);
              },
            );
          },
        ),
      ),
    );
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
    return valeur == null ? PaletteEsc.bleu : Color(valeur);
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
                  label: Text(
                    entree.key,
                    style: const TextStyle(fontSize: 12.5),
                  ),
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

/// Aperçu logo, chargement envoi, bouton désactivé pendant envoi.
class _ChampLogoProfil extends StatefulWidget {
  final TextEditingController controller;
  final Future<void> Function(ValueChanged<bool> onEnvoi) onChoisir;

  const _ChampLogoProfil({required this.controller, required this.onChoisir});

  @override
  State<_ChampLogoProfil> createState() => _ChampLogoProfilState();
}

class _ChampLogoProfilState extends State<_ChampLogoProfil> {
  bool _envoi = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, valeur, _) {
          final url = resoudreUrlLogoEglise(
            valeur.text,
            baseUrl: context.watch<AppState>().apiBaseUrl,
          );
          return Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child:
                    url == null
                        ? const MaquetteLogo(taille: 52)
                        : ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.network(
                            url,
                            fit: BoxFit.contain,
                            errorBuilder:
                                (_, _, _) => const MaquetteLogo(taille: 52),
                          ),
                        ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed:
                      _envoi
                          ? null
                          : () => widget.onChoisir((envoi) {
                            if (mounted) setState(() => _envoi = envoi);
                          }),
                  icon:
                      _envoi
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(Icons.image_outlined),
                  label: Text(
                    _envoi
                        ? 'Envoi du logo…'
                        : 'Choisir un logo (PNG/JPG, max 25 Mo)',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
