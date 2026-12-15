import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/confiance.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../models/paiements.dart';
import '../models/parametres.dart';
import '../models/suppression_eglise.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import 'a_propos_screen.dart';
import 'audit_screen.dart';
import 'compte_lot7_screens.dart';
import 'deux_fa_screen.dart';
import 'file_hors_ligne_screen.dart';
import 'langue_donnees_screen.dart';
import 'listes_configurables_screen.dart';
import 'paiements_screen.dart';
import 'sauvegarde_screen.dart';
import 'verrouillage_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/cartes_paiement_section.dart';

/// Réglages et confidentialité (fusion E-CF4 + E-RG1, modèle projection,
/// écran « Réglages et confidentialité ») : un seul parcours, en 5 onglets
/// de la maquette Charismatic (mise en service, 6 déc. 2026). Sécurité : les 3 entrées Confiance (double
/// authentification avec son état réel, journal d'audit, mot de passe),
/// biens & listes configurables, accès sensibles & sauvegardes. Église :
/// le formulaire des paramètres (coordonnées, devise, fuseau horaire,
/// signataires, enregistrer). Clés API : clés marchandes (Wave, Orange
/// Money, MTN) et clé du fournisseur de notifications, en accordéons
/// fermés par défaut. Rôles : recherche et liste des rôles, zone
/// critique de suppression (église TEST), application et version, langue
/// et données, et URL de l'API réelle (super-admin). Outils : les 5
/// fonctionnalités sorties du tiroir (Paiements automatiques, File hors
/// ligne, Qualité et bascule, Sauvegarde et Drive, Mon abonnement).
/// Les clés marchandes se saisissent uniquement ici, masquées et
/// chiffrées, jamais affichées en clair ni pré-remplies, vidées après
/// enregistrement. Le Journal d'audit ouvre l'écran Audit, qui montre
/// les mêmes données que l'ancien onglet Journal des paramètres. Les
/// anciens supprimés, jamais gardés en doublon.
class SettingsScreen extends StatefulWidget {
  /// Onglet ouvert au départ (0 Sécurité, 1 Église, 2 Clés API,
  /// 3 Rôles, 4 Outils) : le bouton « Aller aux Clés marchandes
  /// & API » de Paiements automatiques ouvre l'onglet Clés API.
  final int ongletInitial;

  const SettingsScreen({super.key, this.ongletInitial = 0});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  late int _onglet = widget.ongletInitial.clamp(0, 4);
  bool _savingUrl = false;
  bool _suppressionEnCours = false;

  // Paramètres de l'église (ancien écran Paramètres, formulaire en ligne).
  final _adresseController = TextEditingController();
  final _villeController = TextEditingController();
  final _telephoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _logoUrlController = TextEditingController();
  final _deviseController = TextEditingController();
  final _fuseauController = TextEditingController();
  // T10 : signataires configurables, vides par défaut (règle non tranchée).
  final _signataireNominationsController = TextEditingController();
  final _signataireProcesVerbauxController = TextEditingController();
  bool _savingParametres = false;
  // Le formulaire se remplit une fois, à la première réponse du
  // serveur : sans ce garde-fou, chaque recherche tapée dans une
  // autre section reconstruirait l'écran et effacerait la saisie.
  bool _parametresCharges = false;

  // Une recherche propre à chaque liste : l'ancien écran partageait
  // un seul champ entre les onglets.
  final _rechercheRolesController = TextEditingController();
  String _queryRoles = '';

  late Future<EgliseParametres> _parametresFuture;
  late Future<List<RoleEglise>> _rolesFuture;

  /// État réel de la double authentification (null tant qu'il n'est
  /// pas chargé, ou si le rôle ne peut pas le lire).
  bool? _deuxFaActif;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: context.read<AppState>().apiBaseUrl,
    );
    final api = context.read<AppState>().api;
    _parametresFuture = api.getParametres();
    _rolesFuture = api.getRoles();
    _chargerDeuxFa();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _adresseController.dispose();
    _villeController.dispose();
    _telephoneController.dispose();
    _emailController.dispose();
    _logoUrlController.dispose();
    _deviseController.dispose();
    _fuseauController.dispose();
    _signataireNominationsController.dispose();
    _signataireProcesVerbauxController.dispose();
    _rechercheRolesController.dispose();
    super.dispose();
  }

  Future<void> _chargerDeuxFa() async {
    try {
      final actif = await context.read<AppState>().api.getEtat2fa();
      if (mounted) setState(() => _deuxFaActif = actif);
    } catch (_) {
      // Rôle non éligible ou erreur : pas de pastille, l'écran
      // DeuxFaScreen reste joignable et montre l'état réel.
    }
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _parametresFuture = api.getParametres();
      _rolesFuture = api.getRoles();
    });
    _chargerDeuxFa();
  }

  bool _matches(String text, String query) =>
      query.isEmpty || text.toLowerCase().contains(query.toLowerCase());

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }

  /// « Accès sensibles & sauvegardes », lot 5. Consultations
  /// débranchées, il reste les sauvegardes, technique en Réglages.
  Future<void> _choisirAccesSensible() async {
    _ouvrir(context, const SauvegardeScreen());
  }

  Future<void> _saveUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      showApiError(
        context,
        'URL invalide (doit commencer par http:// ou https://).',
      );
      return;
    }
    setState(() => _savingUrl = true);
    await context.read<AppState>().setApiBaseUrl(url);
    if (!mounted) return;
    setState(() => _savingUrl = false);
    showSuccess(
      context,
      'URL de l’API enregistrée. Vous avez été déconnecté(e) : reconnectez-vous.',
    );
  }

  /// Suppression de sa propre église TEST : aperçu, puis confirmation
  /// nommant ce qui sera supprimé, puis suppression. Admin d'église
  /// seulement, église dont le nom commence par TEST seulement. Après
  /// la suppression, la session quitte l'église supprimée.
  Future<void> _supprimerEglise() async {
    final api = context.read<AppState>().api;
    setState(() => _suppressionEnCours = true);
    SuppressionEgliseApercu apercu;
    try {
      apercu = await api.getSuppressionEgliseApercu();
    } catch (e) {
      if (!mounted) return;
      setState(() => _suppressionEnCours = false);
      showApiError(context, e);
      return;
    }
    if (!mounted) return;
    setState(() => _suppressionEnCours = false);
    final confirmationController = TextEditingController();
    var nomConfirme = false;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AlertDialog(
                  title: const Text(
                    'Supprimer cette église ?',
                    style: TextStyle(fontSize: 17),
                  ),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${apercu.eglise.nom} (${apercu.eglise.code}) sera supprimée définitivement, avec tout ce qu’elle contient :',
                          style: const TextStyle(fontSize: 14),
                        ),
                        const SizedBox(height: 12),
                        Flexible(
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              for (final a in apercu.annexes)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• Annexe ${a.nom} (${a.code})',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              for (final ligne in apercu.lignesComptes)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• $ligne',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              if (apercu.utilisateursSupprimes > 0)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• Comptes utilisateurs TEST supprimés : ${apercu.utilisateursSupprimes}',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Membres, contributions, campagnes, attestations et transferts partent avec elle. Cette action est définitive.',
                          style: TextStyle(fontSize: 14),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: confirmationController,
                          decoration: const InputDecoration(
                            labelText:
                                'Tapez le nom de l’église pour confirmer',
                            border: OutlineInputBorder(),
                          ),
                          onChanged:
                              (v) => setDialogState(
                                () =>
                                    nomConfirme = v.trim() == apercu.eglise.nom,
                              ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text(
                        'Annuler',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                    TextButton(
                      onPressed:
                          nomConfirme
                              ? () => Navigator.of(ctx).pop(true)
                              : null,
                      child: Text(
                        'Supprimer définitivement',
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _suppressionEnCours = true);
    try {
      await api.executerSuppressionEglise();
      if (!mounted) return;
      setState(() => _suppressionEnCours = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _suppressionEnCours = false);
      showApiError(context, e);
      return;
    }
    // L'église n'existe plus : la session la quitte.
    final partir = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text(
              'Église supprimée',
              style: TextStyle(fontSize: 17),
            ),
            content: Text(
              '${apercu.eglise.nom} n’existe plus. Vous allez être déconnecté(e).',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('OK', style: TextStyle(fontSize: 13.5)),
              ),
            ],
          ),
    );
    if (partir == true && mounted) {
      await context.read<AppState>().logout();
    }
  }

  Future<void> _saveParametres() async {
    setState(() => _savingParametres = true);
    try {
      await context.read<AppState>().api.saveParametres(
        adresse: _opt(_adresseController),
        ville: _opt(_villeController),
        telephone: _opt(_telephoneController),
        email: _opt(_emailController),
        logoUrl: _opt(_logoUrlController),
        devise: _opt(_deviseController),
        fuseauHoraire: _opt(_fuseauController),
        signataireNominations: _opt(_signataireNominationsController),
        signataireProcesVerbaux: _opt(_signataireProcesVerbauxController),
      );
      if (mounted) showSuccess(context, 'Paramètres enregistrés.');
      _parametresCharges = false;
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _savingParametres = false);
    }
  }

  Widget _ligneConfiance({
    required BuildContext context,
    required String icone,
    required String titre,
    required String sousTitre,
    Widget? ecran,
    VoidCallback? onTap,
    Widget? pastille,
    bool separateur = true,
  }) {
    return LigneMaquette(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      fin: pastille,
      separateur: separateur,
      onTap: onTap ?? (ecran == null ? null : () => _ouvrir(context, ecran)),
    );
  }

  /// Pastille d'état (ex. « Actif » de la double authentification,
  /// maquette, onglet Sécurité).
  Widget _pastilleEtat(bool actif) {
    final couleur = actif ? PaletteEsc.bleuFonce : PaletteEsc.texteSecondaire;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: actif ? PaletteEsc.bleuPale : PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        actif ? 'Actif' : 'Inactif',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: couleur,
        ),
      ),
    );
  }

  Widget _formulaireParametres() {
    return FutureBuilder<EgliseParametres>(
      future: _parametresFuture,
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
        final p = snapshot.data!;
        if (!_parametresCharges) {
          _adresseController.text = p.adresse ?? '';
          _villeController.text = p.ville ?? '';
          _telephoneController.text = p.telephone ?? '';
          _emailController.text = p.email ?? '';
          _logoUrlController.text = p.logoUrl ?? '';
          _deviseController.text = p.devise ?? '';
          _fuseauController.text = p.fuseauHoraire ?? '';
          _signataireNominationsController.text = p.signataireNominations ?? '';
          _signataireProcesVerbauxController.text =
              p.signataireProcesVerbaux ?? '';
          _parametresCharges = true;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitreSectionMaquette(titre: 'Coordonnées'),
            dialogTextField(controller: _adresseController, label: 'Adresse'),
            dialogTextField(controller: _villeController, label: 'Ville'),
            dialogTextField(
              controller: _telephoneController,
              label: 'Téléphone',
              keyboardType: TextInputType.phone,
            ),
            dialogTextField(
              controller: _emailController,
              label: 'E-mail',
              keyboardType: TextInputType.emailAddress,
            ),
            dialogTextField(
              controller: _logoUrlController,
              label: 'URL du logo',
            ),
            const TitreSectionMaquette(titre: 'Préférences'),
            dialogTextField(controller: _deviseController, label: 'Devise'),
            dialogTextField(
              controller: _fuseauController,
              label: 'Fuseau horaire',
            ),
            const TitreSectionMaquette(titre: 'Gouvernance'),
            dialogTextField(
              controller: _signataireNominationsController,
              label: 'Signataire des nominations',
            ),
            dialogTextField(
              controller: _signataireProcesVerbauxController,
              label: 'Signataire des procès-verbaux',
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _savingParametres ? null : _saveParametres,
                child: const Text(
                  'Enregistrer les paramètres',
                  style: TextStyle(fontSize: 13.5),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionRoles() {
    return Column(
      children: [
        searchField(
          controller: _rechercheRolesController,
          onChanged: (v) => setState(() => _queryRoles = v.trim()),
          label: 'Rechercher un utilisateur',
          // Maquette ESC (T2 icônes) : SVG recherche, 16 px.
          iconePrefixe: const IconeLucide(nom: 'search', taille: 16),
        ),
        FutureBuilder<List<RoleEglise>>(
          future: _rolesFuture,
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
            final items =
                snapshot.data!
                    .where(
                      (r) =>
                          _matches(r.fullName ?? '', _queryRoles) ||
                          _matches(r.email ?? '', _queryRoles),
                    )
                    .toList();
            if (items.isEmpty) {
              return const EmptyState(
                icon: Icons.manage_accounts_outlined,
                message: 'Aucun utilisateur.',
              );
            }
            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final r = items[index];
                // Nom et rôle sur deux lignes : le menu déroulant en
                // trailing d'un ListTile débordait à 390 px, la largeur
                // du menu dépassant la place restante dans la tuile.
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CircleAvatar(child: Icon(Icons.person_outline)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.fullName ?? 'Utilisateur sans nom',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              r.email ?? '',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            const SizedBox(height: 4),
                            DropdownButton<String>(
                              value: r.role,
                              isExpanded: true,
                              items: const [
                                DropdownMenuItem(
                                  value: 'admin_eglise',
                                  child: Text(
                                    'Admin d’église',
                                    style: TextStyle(fontSize: 13.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'tresorier',
                                  child: Text(
                                    'Trésorier',
                                    style: TextStyle(fontSize: 13.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'responsable_culte',
                                  child: Text(
                                    'Responsable de culte',
                                    style: TextStyle(fontSize: 13.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'membre',
                                  child: Text(
                                    'Membre',
                                    style: TextStyle(fontSize: 13.5),
                                  ),
                                ),
                              ],
                              onChanged: (value) async {
                                if (value == null || value == r.role) {
                                  return;
                                }
                                try {
                                  await context.read<AppState>().api.setRole(
                                    r.userId,
                                    value,
                                  );
                                  if (context.mounted) {
                                    showSuccess(context, 'Rôle mis à jour.');
                                  }
                                  _refresh();
                                } catch (e) {
                                  if (context.mounted) {
                                    showApiError(context, e);
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final estEgliseTest =
        state.isAdmin && (state.church?.name.startsWith('TEST') ?? false);
    // Poussé depuis le tiroir : une route poussée n'hérite pas du
    // thème local de la coquille, l'écran s'enveloppe lui-même.
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: const AppBarMaquette(title: Text('Paramètres')),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: SegmentsMaquette(
                    libelles: const [
                      'Sécurité',
                      'Église',
                      'Clés API',
                      'Rôles et responsables',
                      'Outils',
                    ],
                    rangees: const [3, 2],
                    index: _onglet,
                    onChanged: (i) => setState(() => _onglet = i),
                  ),
                ),
              ),
            ),
            Expanded(
              child: switch (_onglet) {
                1 => _ongletEglise(),
                2 => _ongletCles(state),
                3 => _ongletRoles(context, state, estEgliseTest),
                4 => _ongletOutils(context),
                _ => _ongletSecurite(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Cadre d'un onglet : défilement, largeur limitée à 560 px,
  /// rafraîchissement par glisser.
  Widget _cadreOnglet({required List<Widget> enfants}) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: enfants,
            ),
          ),
        ),
      ),
    );
  }

  /// Onglet Sécurité (maquette, vue 7) : confiance, biens & listes,
  /// accès sensibles & sauvegardes.
  Widget _ongletSecurite(BuildContext context) {
    return _cadreOnglet(
      enfants: [
        const TitreSectionMaquette(titre: 'Confiance'),
        // Maquette, écran 14 : les 3 entrées Confiance dans
        // une seule carte, pas 3 cartes séparées.
        ListeMaquette(
          enfants: [
            _ligneConfiance(
              context: context,
              icone: 'shield',
              titre: 'Double authentification',
              sousTitre:
                  'Un code supplémentaire protège les comptes sensibles.',
              ecran: const DeuxFaScreen(),
              pastille:
                  _deuxFaActif == null ? null : _pastilleEtat(_deuxFaActif!),
            ),
            _ligneConfiance(
              context: context,
              icone: 'file-text',
              titre: 'Journal d’audit',
              sousTitre:
                  'Actions sensibles tracées, avec auteur et horodatage.',
              ecran: const AuditScreen(),
            ),
            _ligneConfiance(
              context: context,
              icone: 'lock',
              titre: 'Mot de passe',
              sousTitre:
                  'Vérifie l’ancien mot de passe. Les autres sessions sont déconnectées.',
              onTap: () => showChangePasswordDialog(context),
            ),
            Builder(
              builder: (context) {
                final verrouillage = context.watch<VerrouillageSecurite?>();
                return _ligneConfiance(
                  context: context,
                  icone: 'shield',
                  titre: 'Verrouillage de sécurité',
                  sousTitre: '${sousTitreVerrouillage(verrouillage)}.',
                  ecran: ecranReglagesVerrouillage(verrouillage),
                  pastille: _pastilleEtat(verrouillage?.actif ?? false),
                );
              },
            ),
          ],
        ),
        const TitreSectionMaquette(titre: 'Mon compte'),
        ListeMaquette(
          enfants: [
            _ligneConfiance(
              context: context,
              icone: 'circle-alert',
              titre: 'Utilisateurs bloqués',
              sousTitre: 'Voir et débloquer.',
              ecran: const UtilisateursBloquesScreen(),
            ),
            _ligneConfiance(
              context: context,
              icone: 'trash-2',
              titre: 'Supprimer mon compte',
              sousTitre: 'Efface vos données personnelles.',
              ecran: const SupprimerCompteScreen(),
            ),
          ],
        ),
        const TitreSectionMaquette(titre: 'Paiement'),
        ListeMaquette(
          enfants: [
            _ligneConfiance(
              context: context,
              icone: 'credit-card',
              titre: 'Carte de paiement',
              sousTitre: 'Quatre derniers chiffres seulement.',
              separateur: false,
              onTap:
                  () => _ouvrir(
                    context,
                    const Scaffold(
                      backgroundColor: PaletteEsc.surface,
                      appBar: AppBarMaquette(title: Text('Carte de paiement')),
                      body: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(14, 14, 14, 104),
                        child: CartesPaiementSection(),
                      ),
                    ),
                  ),
            ),
          ],
        ),
        const TitreSectionMaquette(titre: 'Listes configurables'),
        ListeMaquette(
          enfants: [
            LigneMaquette(
              icone: 'settings',
              titre: 'Listes configurables',
              separateur: false,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ListesConfigurablesScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        const TitreSectionMaquette(titre: 'Accès sensibles & sauvegardes'),
        ListeMaquette(
          enfants: [
            LigneMaquette(
              icone: 'eye',
              titre: 'Accès sensibles & sauvegardes',
              sousTitre: 'Consultations sensibles et sauvegardes.',
              separateur: false,
              onTap: _choisirAccesSensible,
            ),
          ],
        ),
        const TitreSectionMaquette(titre: 'Aide'),
        ListeMaquette(
          enfants: [
            _ligneConfiance(
              context: context,
              icone: 'info',
              titre: 'À propos',
              sousTitre: 'À propos de e-System Church.',
              ecran: const AProposScreen(),
            ),
          ],
        ),
      ],
    );
  }

  /// Onglet Église (maquette, vue 7) : le formulaire des paramètres.
  Widget _ongletEglise() {
    return _cadreOnglet(
      enfants: [
        const TitreSectionMaquette(titre: 'Paramètres de l’église'),
        _formulaireParametres(),
      ],
    );
  }

  /// Onglet Clés API (maquette, vue 7) : clés marchandes et clé du
  /// fournisseur de notifications, en accordéons fermés par défaut.
  Widget _ongletCles(AppState state) {
    return _cadreOnglet(
      enfants: [
        const TitreSectionMaquette(titre: 'Clés marchandes et API'),
        if (state.church != null)
          _ClesMarchandesSection(churchId: state.church!.id),
      ],
    );
  }

  /// Onglet Outils (maquette Charismatic, mise en service,
  /// 6 déc. 2026) : les 5 fonctionnalités sorties du tiroir, un
  /// seul accès chacune. Paiements automatiques, File hors ligne,
  /// Qualité et bascule et Mon abonnement s'enveloppent eux-mêmes
  /// dans le thème admin ; Sauvegarde et Drive ne le fait pas, il
  /// est enveloppé ici.
  Widget _ongletOutils(BuildContext context) {
    return _cadreOnglet(
      enfants: [
        const TitreSectionMaquette(titre: 'Outils'),
        ListeMaquette(
          enfants: [
            _ligneConfiance(
              context: context,
              icone: 'calendar-clock',
              titre: 'Paiements automatiques',
              sousTitre: 'Échéances programmées.',
              ecran: const PaiementsScreen(),
            ),
            _ligneConfiance(
              context: context,
              icone: 'wifi-off',
              titre: 'File hors ligne',
              sousTitre: 'Actions en attente de synchronisation.',
              ecran: const FileHorsLigneScreen(),
            ),
            _ligneConfiance(
              context: context,
              icone: 'hard-drive',
              titre: 'Sauvegarde et Drive',
              sousTitre: 'Sauvegarde locale et Google Drive.',
              ecran: Theme(
                data: AppTheme.themeAdmin(Theme.of(context)),
                child: const SauvegardeScreen(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Onglet Rôles (maquette, vue 7) : rôles, zone critique,
  /// application, langue et données, URL de l'API réelle (super-admin).
  Widget _ongletRoles(
    BuildContext context,
    AppState state,
    bool estEgliseTest,
  ) {
    return _cadreOnglet(
      enfants: [
        const TitreSectionMaquette(titre: 'Rôles et responsables'),
        _sectionRoles(),
        const TitreSectionMaquette(titre: 'Responsables de groupes'),
        const _ResponsablesGroupesSection(),
        if (estEgliseTest || state.isSuperAdmin)
          const TitreSectionMaquette(titre: 'Avertissements'),
        if (estEgliseTest) ...[
          const TitreSectionMaquette(titre: 'Supprimer cette église'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      'Supprimer cette église',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: const Text(
                      'Supprime définitivement votre église TEST, ses annexes et tout ce qu’elles contiennent. L’aperçu s’affiche avant toute suppression.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    trailing:
                        _suppressionEnCours
                            ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : null,
                    onTap: _suppressionEnCours ? null : _supprimerEglise,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (state.isSuperAdmin) ...[
          const TitreSectionMaquette(titre: 'API réelle'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL de l’API',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _savingUrl ? null : _saveUrl,
                      child: const Text(
                        'Enregistrer l’URL',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Changer l’URL déconnecte la session en cours : reconnectez-vous ensuite avec votre compte réel.',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ],
        const TitreSectionMaquette(titre: 'Application'),
        ListeMaquette(
          enfants: [
            const LigneMaquette(
              icone: 'info',
              titre: AppConfig.appName,
              sousTitre: 'Version ${AppConfig.appVersion}',
            ),
            LigneMaquette(
              icone: 'languages',
              titre: 'Langue et données',
              separateur: false,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LangueDonneesScreen(),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Responsables département, famille, cellule.
/// Nommer, remplacer, révoquer depuis Paramètres.
/// Accès limité au périmètre, historique audit serveur.
class _ResponsablesGroupesSection extends StatefulWidget {
  const _ResponsablesGroupesSection();

  @override
  State<_ResponsablesGroupesSection> createState() =>
      _ResponsablesGroupesSectionState();
}

class _ResponsablesGroupesSectionState
    extends State<_ResponsablesGroupesSection> {
  late Future<
    ({
      List<Departement> departements,
      List<Famille> familles,
      List<Cellule> cellules,
      List<Member> membres,
    })
  >
  _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<
    ({
      List<Departement> departements,
      List<Famille> familles,
      List<Cellule> cellules,
      List<Member> membres,
    })
  >
  _charger() async {
    final api = context.read<AppState>().api;
    final resultats = await Future.wait<Object>([
      api.getDepartements(),
      api.getFamilles(),
      api.getCellules(),
      api.getMembers(limit: 100),
    ]);
    return (
      departements: resultats[0] as List<Departement>,
      familles: resultats[1] as List<Famille>,
      cellules: resultats[2] as List<Cellule>,
      membres: (resultats[3] as MemberPage).membres,
    );
  }

  void _recharger() {
    setState(() => _future = _charger());
  }

  String _nomMembre(List<Member> membres, String? id) {
    if (id == null) return 'Sans responsable';
    for (final membre in membres) {
      if (membre.id == id) return membre.fullName;
    }
    return 'Responsable désigné';
  }

  Future<Member?> _choisirMembre(
    List<Member> membres, {
    required bool peutRevoquer,
  }) async {
    return showModalBottomSheet<Member>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              children: [
                const TitreSectionMaquette(titre: 'Choisir un responsable'),
                if (peutRevoquer)
                  LigneMaquette(
                    icone: 'x',
                    titre: 'Révoquer le responsable',
                    onTap:
                        () => Navigator.of(sheetContext).pop(
                          const Member(
                            id: '__revoquer__',
                            matricule: '',
                            fullName: '',
                            status: 'actif',
                          ),
                        ),
                  ),
                for (final membre in membres)
                  LigneMaquette(
                    icone: 'user',
                    titre: membre.fullName,
                    sousTitre: membre.matricule,
                    onTap: () => Navigator.of(sheetContext).pop(membre),
                  ),
              ],
            ),
          ),
    );
  }

  Future<void> _modifierDepartement(
    Departement departement,
    List<Member> membres,
  ) async {
    final choix = await _choisirMembre(
      membres,
      peutRevoquer: departement.responsableMemberId != null,
    );
    if (choix == null || !mounted) return;
    try {
      await context.read<AppState>().api.updateDepartement(
        departement.id,
        nom: departement.nom,
        responsableMemberId: choix.id == '__revoquer__' ? null : choix.id,
        effacerResponsable: choix.id == '__revoquer__',
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable mis à jour.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _modifierFamille(Famille famille, List<Member> membres) async {
    final choix = await _choisirMembre(
      membres,
      peutRevoquer: famille.chefFamilleId != null,
    );
    if (choix == null || !mounted) return;
    try {
      await context.read<AppState>().api.updateFamille(
        famille.id,
        nom: famille.nom,
        chefFamilleId: choix.id == '__revoquer__' ? null : choix.id,
        effacerChef: choix.id == '__revoquer__',
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable mis à jour.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _modifierCellule(Cellule cellule, List<Member> membres) async {
    final choix = await _choisirMembre(
      membres,
      peutRevoquer: cellule.responsableMemberId != null,
    );
    if (choix == null || !mounted) return;
    try {
      await context.read<AppState>().api.updateCellule(
        cellule.id,
        nom: cellule.nom,
        responsableMemberId: choix.id == '__revoquer__' ? null : choix.id,
        effacerResponsable: choix.id == '__revoquer__',
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable mis à jour.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<
      ({
        List<Departement> departements,
        List<Famille> familles,
        List<Cellule> cellules,
        List<Member> membres,
      })
    >(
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
        final data = snapshot.data!;
        if (data.departements.isEmpty &&
            data.familles.isEmpty &&
            data.cellules.isEmpty) {
          return const EtatVideMaquette(message: 'Aucun groupe.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data.departements.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Départements'),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < data.departements.length; i++)
                    LigneMaquette(
                      icone: 'users-round',
                      titre: data.departements[i].nom,
                      sousTitre: _nomMembre(
                        data.membres,
                        data.departements[i].responsableMemberId,
                      ),
                      separateur: i < data.departements.length - 1,
                      onTap:
                          () => _modifierDepartement(
                            data.departements[i],
                            data.membres,
                          ),
                    ),
                ],
              ),
            ],
            if (data.familles.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Familles'),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < data.familles.length; i++)
                    LigneMaquette(
                      icone: 'users',
                      titre: data.familles[i].nom,
                      sousTitre: _nomMembre(
                        data.membres,
                        data.familles[i].chefFamilleId,
                      ),
                      separateur: i < data.familles.length - 1,
                      onTap:
                          () =>
                              _modifierFamille(data.familles[i], data.membres),
                    ),
                ],
              ),
            ],
            if (data.cellules.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Cellules'),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < data.cellules.length; i++)
                    LigneMaquette(
                      icone: 'users-round',
                      titre: data.cellules[i].nom,
                      sousTitre: _nomMembre(
                        data.membres,
                        data.cellules[i].responsableMemberId,
                      ),
                      separateur: i < data.cellules.length - 1,
                      onTap:
                          () =>
                              _modifierCellule(data.cellules[i], data.membres),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Clés marchandes et API (maquette, écran 14) : le seul endroit où
/// se saisissent les clés Wave, Orange Money, MTN et celle du
/// fournisseur de notifications. Les champs sont masqués à la saisie,
/// jamais pré-remplis (l'API ne renvoie aucune valeur), et vidés après
/// enregistrement. L'état affiché est seulement « •••••••• —
/// chiffrée, jamais affichée en clair » ou « Aucune clé enregistrée ».
class _ClesMarchandesSection extends StatefulWidget {
  final String churchId;

  const _ClesMarchandesSection({required this.churchId});

  @override
  State<_ClesMarchandesSection> createState() => _ClesMarchandesSectionState();
}

class _ClesMarchandesSectionState extends State<_ClesMarchandesSection> {
  static const _codesMarchands = {'wave', 'orange_money', 'mtn_momo'};

  List<FournisseurPaiement> _fournisseurs = [];
  List<EglisePaiement> _configs = [];
  ParametresConfiance? _confiance;
  EgliseParametres? _parametres;
  bool _chargement = true;
  bool _enregistrement = false;

  /// Contrôleurs par fournisseur puis par champ, créés après le
  /// chargement du catalogue (les champs viennent du serveur).
  final Map<String, Map<String, TextEditingController>> _cles = {};

  /// Numéros marchands, un champ par fournisseur : jamais pré-remplis
  /// depuis le serveur, l'état affiché est seulement « Aucun numéro
  /// enregistré » ou le numéro enregistré. Enregistrés par le seul
  /// bouton « Enregistrer les clés ».
  final Map<String, TextEditingController> _numeros = {};
  final _cleNotificationController = TextEditingController();

  /// Libellé du numéro marchand par code fournisseur.
  static const _labelsNumero = {
    'wave': 'Wave',
    'orange_money': 'Orange Money',
    'mtn_momo': 'MTN Mobile Money',
  };

  /// Ordre de la maquette, onglet Clés API : MTN, Orange, Wave.
  static const _ordreMaquette = {'mtn_momo': 0, 'orange_money': 1, 'wave': 2};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    for (final parChamp in _cles.values) {
      for (final c in parChamp.values) {
        c.dispose();
      }
    }
    for (final c in _numeros.values) {
      c.dispose();
    }
    _cleNotificationController.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() => _chargement = true);
    try {
      final api = context.read<AppState>().api;
      final fournisseurs = await api.getFournisseursPaiement();
      final configs = await api.getMesPaiements(widget.churchId);
      final confiance = await api.getParametresConfiance();
      final parametres = await api.getParametres();
      if (!mounted) return;
      setState(() {
        _fournisseurs =
            fournisseurs.where((f) => _codesMarchands.contains(f.code)).toList()
              ..sort(
                (a, b) =>
                    (_ordreMaquette[a.code] ?? 99) -
                    (_ordreMaquette[b.code] ?? 99),
              );
        _configs = configs;
        _confiance = confiance;
        _parametres = parametres;
        for (final f in _fournisseurs) {
          _cles[f.code] ??= {
            for (final champ in f.champsRequis)
              champ.nom: TextEditingController(),
          };
          _numeros[f.code] ??= TextEditingController();
        }
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _chargement = false);
      showApiError(context, e);
    }
  }

  EglisePaiement? _configPour(String code) =>
      _configs.where((c) => c.fournisseurCode == code).firstOrNull;

  /// Numéro marchand enregistré pour ce fournisseur, ou null.
  String? _numeroPour(String code) => switch (code) {
    'wave' => _parametres?.waveNumero,
    'orange_money' => _parametres?.orangeNumero,
    'mtn_momo' => _parametres?.mtnNumero,
    _ => null,
  };

  void _vider() {
    for (final parChamp in _cles.values) {
      for (final c in parChamp.values) {
        c.clear();
      }
    }
    for (final c in _numeros.values) {
      c.clear();
    }
    _cleNotificationController.clear();
  }

  Future<void> _enregistrer() async {
    final api = context.read<AppState>().api;
    setState(() => _enregistrement = true);
    try {
      var nbEnregistres = 0;
      for (final f in _fournisseurs) {
        final parChamp = _cles[f.code] ?? {};
        final secrets = <Map<String, String>>[];
        for (final champ in f.champsRequis) {
          final valeur = parChamp[champ.nom]?.text.trim() ?? '';
          if (valeur.isNotEmpty) {
            secrets.add({'nom_champ': champ.nom, 'valeur': valeur});
          }
        }
        if (secrets.isEmpty) continue;
        final config = _configPour(f.code);
        if (config == null) {
          final manquants =
              f.champsRequis
                  .where(
                    (c) =>
                        !c.optionnel &&
                        !secrets.any((s) => s['nom_champ'] == c.nom),
                  )
                  .map((c) => c.label)
                  .toList();
          if (manquants.isNotEmpty) {
            if (!mounted) return;
            showApiError(
              context,
              'Champs obligatoires manquants pour ${f.nom} : ${manquants.join(', ')}.',
            );
            return;
          }
        }
        await api.configurerPaiement(
          churchId: widget.churchId,
          fournisseurCode: f.code,
          pays: config?.pays ?? f.pays.first,
          secrets: secrets,
        );
        nbEnregistres++;
      }
      final cleNotification = _cleNotificationController.text.trim();
      if (cleNotification.isNotEmpty) {
        await api.patchParametresConfiance(notificationCle: cleNotification);
        nbEnregistres++;
      }
      // Numéros marchands : seuls les champs remplis partent, par le
      // même bouton « Enregistrer les clés ».
      final numeros = <String, String>{
        for (final f in _fournisseurs)
          if ((_numeros[f.code]?.text.trim() ?? '').isNotEmpty)
            f.code: _numeros[f.code]!.text.trim(),
      };
      if (numeros.isNotEmpty) {
        await api.saveParametres(
          waveNumero: numeros['wave'],
          orangeNumero: numeros['orange_money'],
          mtnNumero: numeros['mtn_momo'],
        );
        nbEnregistres++;
      }
      if (nbEnregistres == 0) {
        if (!mounted) return;
        showApiError(context, 'Saisissez au moins un numéro ou une clé.');
        return;
      }
      _vider();
      if (mounted) {
        showSuccess(
          context,
          'Clés enregistrées. Elles ne sont jamais affichées.',
        );
      }
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return const AppLoading();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Tout ce qui se rapporte à la sécurité se saisit ici, dans Paramètres, nulle part ailleurs. Les clés restent chiffrées et masquées : elles ne s’affichent jamais en clair.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 16),
        for (final f in _fournisseurs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        f.nom,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    _pastilleCle(_configPour(f.code) != null),
                  ],
                ),
                subtitle: Text(
                  _numeroPour(f.code) == null || _numeroPour(f.code)!.isEmpty
                      ? 'Aucun numéro enregistré'
                      : 'Numéro ${_labelsNumero[f.code] ?? f.nom} enregistré',
                  style: const TextStyle(fontSize: 12),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _champsFournisseur(f),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Fournisseur de notifications',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  _pastilleCle(_confiance?.notificationsConfigurees == true),
                ],
              ),
              subtitle: Text(
                _confiance?.notificationsConfigurees == true
                    ? 'Clé enregistrée'
                    : 'Aucune clé enregistrée',
                style: const TextStyle(fontSize: 12),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _champsNotification(),
                ),
              ],
            ),
          ),
        ),
        // Maquette, écran 14 : les paiements automatiques
        // réutilisent ces comptes, aucune clé ne se ressaisit
        // dans leur écran.
        const Text(
          'Les paiements automatiques utilisent ces mêmes comptes marchands : aucune clé ne se ressaisit dans leur écran.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _enregistrement ? null : _enregistrer,
            child: const Text(
              'Enregistrer les clés',
              style: TextStyle(fontSize: 13.5),
            ),
          ),
        ),
      ],
    );
  }

  /// Pastille « Configuré » / « Non configuré » d'un accordéon.
  Widget _pastilleCle(bool configure) {
    final couleur =
        configure
            ? PaletteEsc.bleuFonce
            : Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: configure ? PaletteEsc.bleuPale : PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        configure ? 'Configuré' : 'Non configuré',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: couleur,
        ),
      ),
    );
  }

  /// Champs d'un fournisseur marchand : numéro, état des clés,
  /// saisie des clés (jamais pré-remplies).
  Widget _champsFournisseur(FournisseurPaiement f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Builder(
          builder: (context) {
            final numero = _numeroPour(f.code);
            final sansNumero = numero == null || numero.isEmpty;
            // « Aucun numéro enregistré » est un état vide
            // atténué (gris), pas une valeur.
            return Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text:
                        '${_labelsNumero[f.code] ?? f.nom} — '
                        'numéro marchand : ',
                    style: const TextStyle(fontSize: 10.5),
                  ),
                  TextSpan(
                    text: sansNumero ? 'Aucun numéro enregistré' : numero,
                    style:
                        sansNumero
                            ? TextStyle(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                              fontSize: 12.5,
                            )
                            : const TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _numeros[f.code]!,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Numéro ${_labelsNumero[f.code] ?? f.nom}',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (context) {
            final config = _configPour(f.code);
            if (config == null) {
              return const Text(
                'Aucune clé enregistrée.',
                style: TextStyle(fontSize: 12.5),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '•••••••• — chiffrée, jamais affichée en clair.',
                  style: TextStyle(fontSize: 12.5),
                ),
                for (final champ in config.champs)
                  Text(
                    '${champ.label} : ${champ.configure ? 'configuré' : 'non configuré'}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        for (final champ in f.champsRequis) ...[
          TextField(
            controller: _cles[f.code]![champ.nom]!,
            obscureText: champ.secret,
            enableSuggestions: !champ.secret,
            autocorrect: !champ.secret,
            decoration: InputDecoration(
              labelText:
                  champ.optionnel ? '${champ.label} (facultatif)' : champ.label,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  /// Champ de la clé du fournisseur de notifications.
  Widget _champsNotification() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _confiance?.notificationsConfigurees == true
              ? '•••••••• — chiffrée, jamais affichée en clair.'
              : 'Aucune clé enregistrée.',
          style: const TextStyle(fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _cleNotificationController,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Clé du fournisseur de notifications',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
