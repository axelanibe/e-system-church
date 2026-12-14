import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

import 'package:provider/provider.dart';

import '../models/acces_plateforme.dart';
import '../models/nettoyage_test.dart';
import '../models/plateforme.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/devise_abonnement.dart';
import '../widgets/app_bottom_bar.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/logo_app.dart';
import '../widgets/vitrine_esc.dart';
import 'verrouillage_screen.dart';

/// Chiffres globaux de la plateforme e-System Church, accès Plateforme
/// seulement (admin ou aide, `GET /plateforme/chiffres`). Chiffres
/// seulement : aucun détail nominatif, aucune liste de membres, aucune
/// gestion des membres au jour le jour. La plateforme ne gère pas les
/// membres, elle voit seulement les chiffres de toutes les églises
/// mères ensemble. Le super_admin y ajoute aussi les personnes qui
/// l'aident (droits limités, révocables).
class PlateformeScreen extends StatefulWidget {
  const PlateformeScreen({super.key});

  @override
  State<PlateformeScreen> createState() => _PlateformeScreenState();
}

class _PlateformeScreenState extends State<PlateformeScreen> {
  late Future<ChiffresPlateforme> _future;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getPlateforme();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    if (!state.isPlateforme) {
      return const Scaffold(
        appBar: AppBarMaquette(title: Text('Plateforme')),
        body: EmptyState(
          icon: Icons.lock_outline,
          message: 'Accès Plateforme seulement.',
        ),
      );
    }

    final superAdmin = state.isSuperAdmin;
    return DefaultTabController(
      length: superAdmin ? 5 : 1,
      child: Scaffold(
        extendBody: true,
        appBar: const AppBarMaquette(
          title: Row(
            children: [
              LogoApp(taille: 38),
              SizedBox(width: 9),
              Text('Plateforme'),
            ],
          ),
        ),
        bottomNavigationBar: Builder(
          builder:
              (context) => BarreDuBas(
                destinations: [
                  const NavigationDestination(
                    icon: IconeLucide(nom: 'home', taille: 23),
                    label: 'Accueil',
                  ),
                  if (superAdmin) ...[
                    const NavigationDestination(
                      icon: IconeLucide(nom: 'church', taille: 23),
                      label: 'Églises',
                    ),
                    const NavigationDestination(
                      icon: IconeLucide(nom: 'ticket', taille: 23),
                      label: 'Codes promo',
                    ),
                    const NavigationDestination(
                      icon: IconeLucide(nom: 'receipt', taille: 23),
                      label: 'Factures',
                    ),
                    const NavigationDestination(
                      icon: IconeLucide(nom: 'trash-2', taille: 23),
                      label: 'Nettoyage',
                    ),
                  ],
                  const NavigationDestination(
                    icon: IconeLucide(nom: 'user', taille: 23),
                    label: 'Menu',
                  ),
                ],
                selectedIndex: _index,
                avatarMenu: AvatarMenuBarre(
                  nom: state.user?.fullName ?? 'Plateforme',
                ),
                onDestinationSelected: (i) {
                  if (i < (superAdmin ? 5 : 1)) {
                    setState(() => _index = i);
                    DefaultTabController.of(context).animateTo(i);
                  } else {
                    showModalBottomSheet<void>(
                      context: context,
                      builder:
                          (context) => SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  leading: const IconeLucide(
                                    nom: 'shield',
                                    taille: 22,
                                    couleur: PaletteEsc.bleu,
                                  ),
                                  title: const Text('Verrouillage de sécurité'),
                                  onTap: () {
                                    final service =
                                        this.context
                                            .read<VerrouillageSecurite?>();
                                    Navigator.of(context).pop();
                                    Navigator.of(this.context).push(
                                      MaterialPageRoute<void>(
                                        builder:
                                            (_) => ecranReglagesVerrouillage(
                                              service,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                                ListTile(
                                  leading: const IconeLucide(
                                    nom: 'log-out',
                                    taille: 22,
                                    couleur: PaletteEsc.bleu,
                                  ),
                                  title: const Text('Se déconnecter'),
                                  onTap:
                                      () =>
                                          this.context
                                              .read<AppState>()
                                              .logout(),
                                ),
                              ],
                            ),
                          ),
                    );
                  }
                },
              ),
        ),
        body: TabBarView(
          children: [
            FutureBuilder<ChiffresPlateforme>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoading();
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry:
                        () => setState(
                          () =>
                              _future =
                                  context.read<AppState>().api.getPlateforme(),
                        ),
                  );
                }
                final chiffres = snapshot.data!;
                return RefreshIndicator(
                  onRefresh:
                      () async => setState(
                        () =>
                            _future =
                                context.read<AppState>().api.getPlateforme(),
                      ),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionTitle(title: 'Églises'),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final crossAxisCount =
                                    constraints.maxWidth > 600 ? 3 : 2;
                                return GridView.count(
                                  crossAxisCount: crossAxisCount,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 1.25,
                                  children: [
                                    _PlatStat(
                                      label: 'Églises mères',
                                      value: '${chiffres.eglisesMeres}',
                                      icone: 'church',
                                    ),
                                    _PlatStat(
                                      label: 'Branches',
                                      value: '${chiffres.branches}',
                                      icone: 'network',
                                    ),
                                    _PlatStat(
                                      label: 'Églises',
                                      value: '${chiffres.eglisesTotal}',
                                      icone: 'building-2',
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 16),
                            const SectionTitle(
                              title: 'Membres et contributions',
                            ),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final crossAxisCount =
                                    constraints.maxWidth > 600 ? 3 : 2;
                                return GridView.count(
                                  crossAxisCount: crossAxisCount,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 1.25,
                                  children: [
                                    _PlatStat(
                                      label: 'Membres actifs',
                                      value: '${chiffres.membresActifs}',
                                      icone: 'users',
                                    ),
                                    _PlatStat(
                                      label: 'Contributions confirmées',
                                      value: '${chiffres.nombreContributions}',
                                      icone: 'receipt',
                                    ),
                                    _PlatStat(
                                      label: 'Total des contributions',
                                      value: formatFcfa(
                                        chiffres.totalContributionsFcfa,
                                      ),
                                      icone: 'trending-up',
                                    ),
                                    _PlatStat(
                                      label: 'Dépenses confirmées',
                                      value: formatFcfa(chiffres.depensesFcfa),
                                      icone: 'trending-down',
                                    ),
                                  ],
                                );
                              },
                            ),
                            if (state.isSuperAdmin) ...[
                              const SizedBox(height: 16),
                              const _AccesPlateformeSection(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            if (superAdmin) ...[
              const _CreationEgliseMereSection(),
              const _CodesPromoSection(),
              const _FacturesPlateformeSection(),
              const _NettoyageTestSection(),
            ],
          ],
        ),
      ),
    );
  }
}

/// Chiffre Plateforme, maquette exacte. Rond bleu pâle 38,
/// icône Lucide 22 entière, valeur 17,5, libellé 13.
class _PlatStat extends StatelessWidget {
  final String label;
  final String value;
  final String icone;

  const _PlatStat({
    required this.label,
    required this.value,
    required this.icone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.ligne),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: PaletteEsc.bleuPale,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: IconeLucide(
                nom: icone,
                taille: 22,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17.5,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}

/// Accès Plateforme (super_admin seulement) : liste des accès, ajout
/// d'une personne pour aider (droits limités, révocable), révocation.
class _AccesPlateformeSection extends StatefulWidget {
  const _AccesPlateformeSection();

  @override
  State<_AccesPlateformeSection> createState() =>
      _AccesPlateformeSectionState();
}

class _AccesPlateformeSectionState extends State<_AccesPlateformeSection> {
  /// Droits proposables à la création : le serveur n'accepte que
  /// ceux-là aujourd'hui.
  static const _droitsProposables = ['chiffres'];

  late Future<List<AccesPlateforme>> _future;
  final _emailController = TextEditingController();
  final _nomController = TextEditingController();
  final _droits = <String>{'chiffres'};
  bool _creation = false;
  String? _erreurCreation;
  AccesPlateformeCree? _dernierCree;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.listerAccesPlateforme();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nomController.dispose();
    super.dispose();
  }

  void _recharger() {
    setState(
      () => _future = context.read<AppState>().api.listerAccesPlateforme(),
    );
  }

  Future<void> _creer() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _erreurCreation = 'Saisissez un e-mail valide.');
      return;
    }
    if (_droits.isEmpty) {
      setState(() => _erreurCreation = 'Choisissez au moins un droit.');
      return;
    }
    setState(() {
      _creation = true;
      _erreurCreation = null;
    });
    try {
      final cree = await context.read<AppState>().api.creerAccesPlateforme(
        email: email,
        nom:
            _nomController.text.trim().isEmpty
                ? null
                : _nomController.text.trim(),
        droits: _droits.toList(),
      );
      if (!mounted) return;
      setState(() {
        _dernierCree = cree;
        _emailController.clear();
        _nomController.clear();
      });
      _recharger();
      if (cree.lienInvitation == null) {
        showSuccess(
          context,
          'Accès ajouté : la personne se connecte avec son mot de passe existant.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _erreurCreation = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _creation = false);
    }
  }

  Future<void> _revoquer(AccesPlateforme acces) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text(
              'Révoquer cet accès ?',
              style: TextStyle(fontSize: 17),
            ),
            content: Text(
              '${acces.nom} (${acces.email}) ne pourra plus se connecter à la Plateforme.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Annuler', style: TextStyle(fontSize: 16)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Révoquer', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await context.read<AppState>().api.revoquerAccesPlateforme(acces.userId);
      if (!mounted) return;
      showSuccess(context, 'Accès révoqué.');
      _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(title: 'Accès Plateforme'),
        FutureBuilder<List<AccesPlateforme>>(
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
            final acces = snapshot.data!;
            if (acces.isEmpty) {
              return const EmptyState(
                icon: Icons.admin_panel_settings_outlined,
                message: 'Aucun accès.',
              );
            }
            return Column(
              children: [
                for (final a in acces)
                  Card(
                    child: ListTile(
                      leading: IconeLucide(
                        nom: a.estSuperAdmin ? 'shield' : 'user',
                        taille: 22,
                        couleur: PaletteEsc.bleu,
                      ),
                      title: Text(a.nom, style: const TextStyle(fontSize: 16)),
                      subtitle: Text(
                        '${a.email} · ${a.roleLabel} · ${a.droits.map((d) => libellesDroitsPlateforme[d] ?? d).join(', ')}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      trailing:
                          a.estSuperAdmin
                              ? null
                              : IconButton(
                                icon: const IconeLucide(
                                  nom: 'trash-2',
                                  taille: 22,
                                  couleur: PaletteEsc.rouge,
                                ),
                                tooltip: 'Révoquer cet accès',
                                onPressed: () => _revoquer(a),
                              ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        const SectionTitle(title: 'Ajouter une personne pour aider'),
        ChampEsc(
          controller: _emailController,
          libelle: 'Courriel',
          clavier: TextInputType.emailAddress,
          action: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        ChampEsc(
          controller: _nomController,
          libelle: 'Nom, facultatif',
          capitalisation: TextCapitalization.words,
          action: TextInputAction.done,
        ),
        const SizedBox(height: 8),
        for (final droit in _droitsProposables)
          CheckboxListTile(
            title: Text(
              libellesDroitsPlateforme[droit] ?? droit,
              style: const TextStyle(fontSize: 16),
            ),
            value: _droits.contains(droit),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _droits.add(droit);
                } else {
                  _droits.remove(droit);
                }
              });
            },
          ),
        if (_erreurCreation != null) ...[
          const SizedBox(height: 8),
          Text(
            _erreurCreation!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _creation ? null : _creer,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child:
                _creation
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Text(
                      'Ajouter cet accès',
                      style: TextStyle(fontSize: 16),
                    ),
          ),
        ),
        if (_dernierCree?.lienInvitation != null) ...[
          const SizedBox(height: 12),
          Card(
            color: PaletteEsc.bleuPale,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Envoyez ce lien à la personne.'),
                  const SizedBox(height: 8),
                  SelectableText(_dernierCree!.lienInvitation!),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _dernierCree!.lienInvitation!),
                      );
                      if (context.mounted) {
                        showSuccess(context, 'Lien copié.');
                      }
                    },
                    icon: const IconeLucide(
                      nom: 'copy',
                      taille: 22,
                      couleur: PaletteEsc.bleu,
                    ),
                    label: const Text(
                      'Copier le lien',
                      style: TextStyle(fontSize: 16),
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

/// Création d'une église mère (maquette, écran 33) : Nom, Ville,
/// Téléphone, E-mail facultatif, code généré à la création.
/// Non branchée sur l'inscription existante : `POST /auth/register`
/// crée l'église avec son compte admin et renvoie des jetons qui
/// remplaceraient la session Plateforme, et exige nom, e-mail et mot
/// de passe d'un admin que le formulaire maquette ne demande pas.
/// La création par la Plateforme attend une route serveur dédiée
/// (super_admin) ; le bouton l'explique au lieu d'envoyer une
/// inscription incomplète.
class _CreationEgliseMereSection extends StatefulWidget {
  const _CreationEgliseMereSection();

  @override
  State<_CreationEgliseMereSection> createState() =>
      _CreationEgliseMereSectionState();
}

class _CreationEgliseMereSectionState
    extends State<_CreationEgliseMereSection> {
  final _nomController = TextEditingController();
  final _villeController = TextEditingController();
  final _telephoneController = TextEditingController();
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _nomController.dispose();
    _villeController.dispose();
    _telephoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _creer() {
    if (_nomController.text.trim().length < 2 ||
        _villeController.text.trim().length < 2 ||
        _telephoneController.text.trim().length < 8) {
      showApiError(context, 'Nom, ville et téléphone sont obligatoires.');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Création impossible pour l’instant : la création d’une '
          'église mère par la Plateforme nécessite une route serveur '
          'dédiée. Aucune église n’a été créée.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(title: 'Créer une église mère'),
              ChampEsc(
                controller: _nomController,
                libelle: 'Nom de l’église mère',
                action: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ChampEsc(
                controller: _villeController,
                libelle: 'Ville',
                action: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ChampEsc(
                controller: _telephoneController,
                libelle: 'Téléphone',
                clavier: TextInputType.phone,
                action: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ChampEsc(
                controller: _emailController,
                libelle: 'Courriel, facultatif',
                clavier: TextInputType.emailAddress,
                action: TextInputAction.done,
              ),
              const SizedBox(height: 16),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _creer,
                child: const Text(
                  'Créer l’église mère',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Codes promo plateforme, branchés sur les routes existantes.
/// Créer avec réduction et date de fin obligatoire, utilisations,
/// liste actif ou expiré, copier, désactiver.
class _CodesPromoSection extends StatefulWidget {
  const _CodesPromoSection();
  @override
  State<_CodesPromoSection> createState() => _CodesPromoSectionState();
}

class _CodesPromoSectionState extends State<_CodesPromoSection> {
  final _code = TextEditingController();
  final _valeur = TextEditingController();
  final _utilisations = TextEditingController();
  String _type = 'pourcentage';
  String _statut = 'tous';
  DateTime? _dateFin;
  late Future<List<Map<String, dynamic>>> _future;
  bool _envoi = false;
  bool _formulaireOuvert = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  }

  @override
  void dispose() {
    _code.dispose();
    _valeur.dispose();
    _utilisations.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  });

  Future<void> _creer() async {
    final valeur = int.tryParse(_valeur.text.trim());
    if (_code.text.trim().length < 3 || valeur == null || valeur <= 0) {
      showApiError(context, 'Code et réduction obligatoires.');
      return;
    }
    if (_type == 'pourcentage' && valeur > 100) {
      showApiError(context, 'Pourcentage de 100 maximum.');
      return;
    }
    if (_dateFin == null) {
      showApiError(context, 'Date de fin obligatoire.');
      return;
    }
    setState(() => _envoi = true);
    try {
      final d = _dateFin!;
      await context.read<AppState>().api.creerCodePromoPlateforme(
        code: _code.text.trim(),
        typeReduction: _type,
        valeur: valeur,
        dateFin:
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        utilisationsMax: int.tryParse(_utilisations.text.trim()),
      );
      if (mounted) showSuccess(context, 'Code promo créé.');
      _code.clear();
      _valeur.clear();
      _utilisations.clear();
      _formulaireOuvert = false;
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      children: [
        TitreListeEsc(
          titre: 'Codes promo',
          action: BoutonCreationPlus(
            tooltip: 'Créer un code promo',
            onPressed:
                () => setState(() => _formulaireOuvert = !_formulaireOuvert),
          ),
        ),
        const SizedBox(height: 12),
        if (_formulaireOuvert) ...[
          ChampEsc(
            controller: _code,
            libelle: 'Code',
            aide: 'Code promo',
            capitalisation: TextCapitalization.characters,
            action: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pourcentage', label: Text('Pourcentage')),
              ButtonSegment(value: 'montant', label: Text('Montant FCFA')),
            ],
            selected: {_type},
            onSelectionChanged: (v) => setState(() => _type = v.first),
          ),
          const SizedBox(height: 12),
          ChampEsc(
            controller: _valeur,
            libelle:
                _type == 'pourcentage'
                    ? 'Réduction, pour cent'
                    : 'Réduction, FCFA',
            clavier: TextInputType.number,
            action: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Date de fin *'),
            subtitle: Text(
              _dateFin == null
                  ? 'Obligatoire'
                  : '${_dateFin!.day}/${_dateFin!.month}/${_dateFin!.year}',
            ),
            trailing: const IconeLucide(
              nom: 'calendar',
              taille: 22,
              couleur: PaletteEsc.texteSecondaire,
            ),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: DateTime.now().add(const Duration(days: 30)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
              );
              if (d != null) setState(() => _dateFin = d);
            },
          ),
          ChampEsc(
            controller: _utilisations,
            libelle: 'Utilisations maximum',
            clavier: TextInputType.number,
            action: TextInputAction.done,
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: _envoi ? null : _creer,
            child: const Text('Créer le code promo'),
          ),
        ],
        const SizedBox(height: 20),
        FiltreDeroulantMaquette<String>(
          descripteur: DescripteurFiltreMaquette<String>(
            libelle: 'Statut',
            hintRecherche: 'Rechercher un statut',
            valeur: _statut,
            valeurParDefaut: 'tous',
            options: const [
              OptionFiltreMaquette<String>(valeur: 'tous', libelle: 'Tous'),
              OptionFiltreMaquette<String>(valeur: 'actif', libelle: 'Actif'),
              OptionFiltreMaquette<String>(valeur: 'expire', libelle: 'Expiré'),
              OptionFiltreMaquette<String>(
                valeur: 'desactive',
                libelle: 'Désactivé',
              ),
            ],
            onChanged: (v) => setState(() => _statut = v),
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snap.hasError) {
              return AppError(
                message: 'Codes promo indisponibles.',
                onRetry: _refresh,
              );
            }
            final aujourdhui = DateTime.now().toIso8601String().substring(
              0,
              10,
            );
            String statutCode(Map<String, dynamic> promo) {
              final brut = (promo['date_fin'] ?? '').toString();
              final fin = brut.substring(0, brut.length.clamp(0, 10));
              final expire = fin.isNotEmpty && fin.compareTo(aujourdhui) < 0;
              if (expire) return 'expire';
              return promo['actif'] == true ? 'actif' : 'desactive';
            }

            final codes =
                (snap.data ?? const <Map<String, dynamic>>[])
                    .where(
                      (promo) =>
                          _statut == 'tous' || statutCode(promo) == _statut,
                    )
                    .toList();
            if (codes.isEmpty) {
              return const EmptyState(
                icon: Icons.local_offer_outlined,
                message: 'Aucun code promo.',
              );
            }
            return Column(
              children: [
                for (final promo in codes)
                  Builder(
                    builder: (context) {
                      final fin = (promo['date_fin'] ?? '')
                          .toString()
                          .substring(
                            0,
                            (promo['date_fin'] ?? '').toString().length.clamp(
                              0,
                              10,
                            ),
                          );
                      final expire =
                          fin.isNotEmpty && fin.compareTo(aujourdhui) < 0;
                      final actif = promo['actif'] == true && !expire;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${promo['code']}'),
                        subtitle: Text(
                          '${promo['type_reduction'] == 'pourcentage' ? '${promo['valeur']} %' : '${promo['valeur']} FCFA'} · fin $fin · ${promo['utilisations'] ?? 0}${promo['utilisations_max'] == null ? '' : '/${promo['utilisations_max']}'} utilisations',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              expire
                                  ? 'Expiré'
                                  : actif
                                  ? 'Actif'
                                  : 'Désactivé',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color:
                                    actif
                                        ? PaletteEsc.bleu
                                        : PaletteEsc.texteSecondaire,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copier',
                              icon: const IconeLucide(
                                nom: 'copy',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: '${promo['code']}'),
                                );
                                if (context.mounted) {
                                  showSuccess(context, 'Code copié.');
                                }
                              },
                            ),
                            IconButton(
                              tooltip: actif ? 'Désactiver' : 'Activer',
                              icon: IconeLucide(
                                nom: actif ? 'circle-alert' : 'circle-check',
                                taille: 22,
                                couleur: PaletteEsc.bleu,
                              ),
                              onPressed:
                                  expire
                                      ? null
                                      : () async {
                                        await context
                                            .read<AppState>()
                                            .api
                                            .setCodePromoActif(
                                              '${promo['id']}',
                                              !actif,
                                            );
                                        _refresh();
                                      },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Factures plateforme, devise pays verrouillée, total figé au
/// paiement, reçu CAD PayPal quand le serveur le stocke.
class _FacturesPlateformeSection extends StatelessWidget {
  const _FacturesPlateformeSection();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: context.read<AppState>().api.getFacturesPlateforme(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snap.hasError) {
          return const Center(child: Text('Factures indisponibles.'));
        }
        final factures = snap.data ?? const [];
        if (factures.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            message: 'Aucune facture.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
          children: [
            for (final f in factures)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const IconeLucide(
                  nom: 'receipt',
                  taille: 22,
                  couleur: PaletteEsc.bleu,
                ),
                title: Text('${f['numero']} · ${f['eglise_nom'] ?? ''}'),
                subtitle: Text(
                  [
                    '${f['duree_annees']} an(s) · ${f['statut']}',
                    if (ligneFactureDevise(f) != null)
                      'Base ${formatFcfa((f['montant_fcfa'] as num).toInt())}',
                    if (ligneRecuCad(f) != null) ligneRecuCad(f)!,
                  ].join('\n'),
                ),
                trailing: Text(
                  ligneFactureDevise(f) ??
                      formatFcfa((f['montant_fcfa'] as num).toInt()),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Nettoyage des comptes TEST (maquette, écran 33) : aperçu puis
/// suppression en une seule transaction, après confirmation.
/// Branché sur l'API NettoyageTest existante
/// (`POST /admin/nettoyage-test`). Attention : la route serveur
/// exige aujourd'hui le rôle admin_eglise, une session Plateforme
/// (super_admin) y reçoit un 403 tant que le serveur ne l'ouvre pas
/// à ce rôle.
class _NettoyageTestSection extends StatefulWidget {
  const _NettoyageTestSection();

  @override
  State<_NettoyageTestSection> createState() => _NettoyageTestSectionState();
}

class _NettoyageTestSectionState extends State<_NettoyageTestSection> {
  late Future<NettoyageTestApercu> _future;
  bool _nettoyage = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getNettoyageTestApercu();
  }

  void _refresh() => setState(
    () => _future = context.read<AppState>().api.getNettoyageTestApercu(),
  );

  Future<void> _nettoyer(int total) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text(
              'Nettoyer les comptes TEST ?',
              style: TextStyle(fontSize: 17),
            ),
            content: Text(
              '$total élément(s) TEST seront supprimés en une seule transaction. '
              'Cette action est définitive.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Annuler', style: TextStyle(fontSize: 16)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Nettoyer', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _nettoyage = true);
    try {
      final resultat =
          await context.read<AppState>().api.executerNettoyageTest();
      if (!mounted) return;
      showSuccess(context, '${resultat.total} élément(s) TEST supprimé(s).');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _nettoyage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<NettoyageTestApercu>(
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
        final apercu = snapshot.data!;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
            children: [
              const SectionTitle(
                title: 'Nettoyage des comptes TEST',
                taille: 12.5,
              ),
              Card(
                color: PaletteEsc.rouge.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aperçu : ${apercu.total} élément(s) TEST détecté(s).',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'La suppression se fait en une seule transaction, après confirmation.',
                        style: TextStyle(fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (apercu.elements.isEmpty)
                const EmptyState(
                  icon: Icons.cleaning_services_outlined,
                  message: 'Aucun élément TEST détecté.',
                )
              else
                for (final e in apercu.elements)
                  Card(
                    child: ListTile(
                      leading: const IconeLucide(
                        nom: 'trash-2',
                        taille: 22,
                        couleur: PaletteEsc.rouge,
                      ),
                      title: Text(
                        e.label,
                        style: const TextStyle(fontSize: 16),
                      ),
                      subtitle: Text(
                        e.type,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed:
                    _nettoyage || apercu.total == 0
                        ? null
                        : () => _nettoyer(apercu.total),
                child: const Text(
                  'Nettoyer les comptes TEST',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
