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
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import 'a_propos_screen.dart';
import 'compte_lot7_screens.dart';
import 'deux_fa_screen.dart';
import 'file_hors_ligne_screen.dart';
import 'langue_donnees_screen.dart';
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

  String? _filtreRole;

  Widget _sectionRoles() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RechercheMaquette(
          controller: _rechercheRolesController,
          hint: 'Rechercher',
          libelleAccessible: 'Rechercher un utilisateur',
          onChanged: (v) => setState(() => _queryRoles = v.trim()),
        ),
        const SizedBox(height: 8),
        FiltreDeroulantMaquette<String?>(
          descripteur: DescripteurFiltreMaquette<String?>(
            libelle: 'Rôle',
            hintRecherche: 'Rechercher un rôle',
            valeur: _filtreRole,
            valeurParDefaut: null,
            options: const [
              OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
              OptionFiltreMaquette<String?>(
                valeur: 'admin_eglise',
                libelle: 'Admin d’église',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'tresorier',
                libelle: 'Trésorier',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'responsable_culte',
                libelle: 'Responsable de culte',
              ),
              OptionFiltreMaquette<String?>(
                valeur: 'membre',
                libelle: 'Membre',
              ),
            ],
            onChanged: (v) => setState(() => _filtreRole = v),
          ),
        ),
        const SizedBox(height: 12),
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
                          (_filtreRole == null || r.role == _filtreRole) &&
                          (_matches(r.fullName ?? '', _queryRoles) ||
                              _matches(r.email ?? '', _queryRoles)),
                    )
                    .toList();
            if (items.isEmpty) {
              return const EtatVideMaquette(message: 'Aucun utilisateur.');
            }
            String libelleRole(String role) => switch (role) {
              'admin_eglise' => 'Admin d’église',
              'tresorier' => 'Trésorier',
              'responsable_culte' => 'Responsable de culte',
              _ => 'Membre',
            };
            Future<void> changerRole(RoleEglise r, String value) async {
              if (value == r.role) return;
              try {
                await context.read<AppState>().api.setRole(r.userId, value);
                if (context.mounted) {
                  showSuccess(context, 'Rôle mis à jour.');
                }
                _refresh();
              } catch (e) {
                if (context.mounted) showApiError(context, e);
              }
            }

            return ListeMaquette(
              enfants: [
                for (var i = 0; i < items.length; i++)
                  LigneMaquette(
                    icone: 'user',
                    titre: items[i].fullName ?? 'Utilisateur sans nom',
                    sousTitre: items[i].email,
                    valeur: libelleRole(items[i].role),
                    separateur: i < items.length - 1,
                    fin: _TroisPointsC(
                      actions: const [
                        ('admin_eglise', 'Admin d’église'),
                        ('tresorier', 'Trésorier'),
                        ('responsable_culte', 'Responsable de culte'),
                        ('membre', 'Membre'),
                      ],
                      onChoix: (choix) => changerRole(items[i], choix),
                    ),
                  ),
              ],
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
    // Accès direct historique, hors Paramètres : Clés API depuis
    // Paiements automatiques. Aucune entrée Église, Rôle,
    // Responsable ou Outils dans Paramètres.
    if (widget.ongletInitial != 0) {
      final titre = switch (widget.ongletInitial) {
        1 => 'Église',
        2 => 'Clés API',
        3 => 'Rôles et responsables',
        _ => 'Outils',
      };
      return Theme(
        data: AppTheme.themeAdmin(Theme.of(context)),
        child: Scaffold(
          backgroundColor: PaletteEsc.surface,
          appBar: AppBarMaquette(title: Text(titre)),
          body: switch (widget.ongletInitial) {
            1 => _ongletEglise(),
            2 => _ongletCles(state),
            3 => _ongletRoles(context, state, estEgliseTest),
            _ => _ongletOutils(context),
          },
        ),
      );
    }
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: const AppBarMaquette(title: Text('Paramètres')),
        body: _ongletSecurite(context),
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
        ListeMaquette(
          enfants: [
            Builder(
              builder: (context) {
                final verrouillage = context.watch<VerrouillageSecurite?>();
                return _ligneConfiance(
                  context: context,
                  icone: 'shield',
                  titre: 'Verrouillage de sécurité',
                  sousTitre: sousTitreVerrouillage(verrouillage),
                  ecran: ecranReglagesVerrouillage(verrouillage),
                  pastille: _pastilleEtat(verrouillage?.actif ?? false),
                );
              },
            ),
            _ligneConfiance(
              context: context,
              icone: 'fingerprint',
              titre: 'Double authentification',
              sousTitre: '',
              ecran: const DeuxFaScreen(),
              pastille:
                  _deuxFaActif == null ? null : _pastilleEtat(_deuxFaActif!),
            ),
            _ligneConfiance(
              context: context,
              icone: 'credit-card',
              titre: 'Carte de paiement',
              sousTitre: '',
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
            _ligneConfiance(
              context: context,
              icone: 'hard-drive',
              titre: 'Sauvegarde',
              sousTitre: '',
              ecran: Theme(
                data: AppTheme.themeAdmin(Theme.of(context)),
                child: const SauvegardeScreen(),
              ),
            ),
            _ligneConfiance(
              context: context,
              icone: 'info',
              titre: 'À propos',
              sousTitre: '',
              pastille: const Text(
                AppConfig.appVersion,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
              ecran: const AProposScreen(),
            ),
            _ligneConfiance(
              context: context,
              icone: 'trash-2',
              titre: 'Supprimer mon compte',
              sousTitre: '',
              separateur: false,
              ecran: const SupprimerCompteScreen(),
            ),
          ],
        ),
        ListeMaquette(
          enfants: [
            LigneMaquette(
              icone: 'log-out',
              titre: 'Se déconnecter',
              separateur: false,
              onTap: () => context.read<AppState>().logout(),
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
          ListeMaquette(
            enfants: [
              LigneMaquette(
                icone: 'trash-2',
                titre: 'Supprimer cette église',
                separateur: false,
                onTap: _suppressionEnCours ? null : _supprimerEglise,
              ),
            ],
          ),
        ],
        if (state.isSuperAdmin) ...[
          const TitreSectionMaquette(titre: 'API réelle'),
          Container(
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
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
  final _recherche = TextEditingController();
  String _requete = '';
  String? _typeGroupe;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  bool _correspond(String texte) =>
      _requete.isEmpty ||
      normaliserSansAccentsMaquette(
        texte,
      ).contains(normaliserSansAccentsMaquette(_requete));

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
        final departements =
            _typeGroupe != null && _typeGroupe != 'departement'
                ? const <Departement>[]
                : data.departements
                    .where(
                      (d) => _correspond(
                        '${d.nom} ${_nomMembre(data.membres, d.responsableMemberId)}',
                      ),
                    )
                    .toList();
        final familles =
            _typeGroupe != null && _typeGroupe != 'famille'
                ? const <Famille>[]
                : data.familles
                    .where(
                      (f) => _correspond(
                        '${f.nom} ${_nomMembre(data.membres, f.chefFamilleId)}',
                      ),
                    )
                    .toList();
        final cellules =
            _typeGroupe != null && _typeGroupe != 'cellule'
                ? const <Cellule>[]
                : data.cellules
                    .where(
                      (c) => _correspond(
                        '${c.nom} ${_nomMembre(data.membres, c.responsableMemberId)}',
                      ),
                    )
                    .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ChiffresC([
              ('${data.departements.length}', 'Départements'),
              ('${data.familles.length}', 'Familles'),
              ('${data.cellules.length}', 'Cellules'),
            ]),
            const SizedBox(height: 12),
            RechercheMaquette(
              controller: _recherche,
              hint: 'Rechercher',
              libelleAccessible: 'Rechercher un groupe',
              onChanged: (v) => setState(() => _requete = v.trim()),
            ),
            const SizedBox(height: 8),
            FiltreDeroulantMaquette<String?>(
              descripteur: DescripteurFiltreMaquette<String?>(
                libelle: 'Type',
                hintRecherche: 'Rechercher un type',
                valeur: _typeGroupe,
                valeurParDefaut: null,
                options: const [
                  OptionFiltreMaquette<String?>(valeur: null, libelle: 'Tous'),
                  OptionFiltreMaquette<String?>(
                    valeur: 'departement',
                    libelle: 'Départements',
                  ),
                  OptionFiltreMaquette<String?>(
                    valeur: 'famille',
                    libelle: 'Familles',
                  ),
                  OptionFiltreMaquette<String?>(
                    valeur: 'cellule',
                    libelle: 'Cellules',
                  ),
                ],
                onChanged: (v) => setState(() => _typeGroupe = v),
              ),
            ),
            const SizedBox(height: 12),
            if (departements.isEmpty && familles.isEmpty && cellules.isEmpty)
              const EtatVideMaquette(message: 'Aucun groupe.'),
            if (departements.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Départements', haut: 0),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < departements.length; i++)
                    LigneMaquette(
                      icone: 'users-round',
                      titre: departements[i].nom,
                      sousTitre:
                          'Qui gère · ${_nomMembre(data.membres, departements[i].responsableMemberId)}',
                      separateur: i < departements.length - 1,
                      fin: _TroisPointsC(
                        actions: [
                          (
                            'modifier',
                            departements[i].responsableMemberId == null
                                ? 'Nommer'
                                : 'Remplacer',
                          ),
                        ],
                        onChoix:
                            (_) => _modifierDepartement(
                              departements[i],
                              data.membres,
                            ),
                      ),
                      onTap:
                          () => _modifierDepartement(
                            departements[i],
                            data.membres,
                          ),
                    ),
                ],
              ),
            ],
            if (familles.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Familles'),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < familles.length; i++)
                    LigneMaquette(
                      icone: 'users',
                      titre: familles[i].nom,
                      sousTitre:
                          'Qui gère · ${_nomMembre(data.membres, familles[i].chefFamilleId)}',
                      separateur: i < familles.length - 1,
                      fin: _TroisPointsC(
                        actions: [
                          (
                            'modifier',
                            familles[i].chefFamilleId == null
                                ? 'Nommer'
                                : 'Remplacer',
                          ),
                        ],
                        onChoix:
                            (_) => _modifierFamille(familles[i], data.membres),
                      ),
                      onTap: () => _modifierFamille(familles[i], data.membres),
                    ),
                ],
              ),
            ],
            if (cellules.isNotEmpty) ...[
              const TitreSectionMaquette(titre: 'Cellules'),
              ListeMaquette(
                enfants: [
                  for (var i = 0; i < cellules.length; i++)
                    LigneMaquette(
                      icone: 'home',
                      titre: cellules[i].nom,
                      sousTitre:
                          'Qui gère · ${_nomMembre(data.membres, cellules[i].responsableMemberId)}',
                      separateur: i < cellules.length - 1,
                      fin: _TroisPointsC(
                        actions: [
                          (
                            'modifier',
                            cellules[i].responsableMemberId == null
                                ? 'Nommer'
                                : 'Remplacer',
                          ),
                        ],
                        onChoix:
                            (_) => _modifierCellule(cellules[i], data.membres),
                      ),
                      onTap: () => _modifierCellule(cellules[i], data.membres),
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

/// Chiffres compacts du groupe C. Trois cartes blanches au plus,
/// chiffre d'abord, libellé court dessous. Aide locale, aucun
/// composant partagé créé sans accord.
class _ChiffresC extends StatelessWidget {
  const _ChiffresC(this.entrees);

  final List<(String, String)> entrees;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$1,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$2,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Trois points du groupe C. Surplus d'actions seulement,
/// action principale visible hors du menu.
class _TroisPointsC extends StatelessWidget {
  const _TroisPointsC({required this.actions, required this.onChoix});

  final List<(String, String)> actions;
  final ValueChanged<String> onChoix;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Plus d’actions',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: IconeLucide(
            nom: 'more-horizontal',
            taille: 22,
            couleur: PaletteEsc.texte,
          ),
        ),
      ),
      onSelected: onChoix,
      itemBuilder:
          (context) => [
            for (final action in actions)
              PopupMenuItem<String>(value: action.$1, child: Text(action.$2)),
          ],
    );
  }
}
