import 'dart:async';

import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'package:provider/provider.dart';

import '../models/annexe.dart';
import '../models/contribution.dart';
import '../models/finances.dart';
import '../models/rapport_annexe.dart';
import '../models/suppression_eglise.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import 'annexes_screen.dart';

/// Détail d'une annexe, vu par sa mère : chiffres, compteurs, état
/// des modules, membres en nominatif et finances en détail.
/// Membres et finances sont en lecture seule : la mère voit, elle
/// n'écrit jamais dans l'annexe.
class AnnexeDetailScreen extends StatefulWidget {
  final String annexeId;

  const AnnexeDetailScreen({super.key, required this.annexeId});

  @override
  State<AnnexeDetailScreen> createState() => _AnnexeDetailScreenState();
}

class _AnnexeDetailScreenState extends State<AnnexeDetailScreen> {
  late Future _future;

  /// Rapports reçus de toutes les annexes, filtrés par nom
  /// d'église expéditrice dans la section Rapports reçus.
  late Future<List<RapportAnnexe>> _rapportsFuture;
  bool _actionEnCours = false;

  // Membres de l'annexe (lecture seule), recherche et pagination
  // côté serveur : la liste s'allonge par « Afficher plus ».
  final TextEditingController _rechercheMembres = TextEditingController();
  Timer? _rechercheTimer;
  List<AnnexeMembre> _membres = const [];
  int _membresTotal = 0;
  int? _membresNextOffset;
  bool _membresChargement = true;
  String? _membresErreur;
  int _membresGeneration = 0;

  // Finances de l'annexe (lecture seule) : soldes, contributions et
  // dépenses récentes, chacune paginée côté serveur.
  AnnexeFinances? _finances;
  List<AnnexeContributionRecente> _contributions = const [];
  List<AnnexeDepenseRecente> _depenses = const [];
  int? _contributionsNextOffset;
  int? _depensesNextOffset;
  bool _financesChargement = true;
  String? _financesErreur;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getAnnexeDetail(widget.annexeId);
    _rapportsFuture = context.read<AppState>().api.getRapportsRecus();
    _chargerMembres();
    _chargerFinances();
  }

  @override
  void dispose() {
    _rechercheTimer?.cancel();
    _rechercheMembres.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() {
      _future = context.read<AppState>().api.getAnnexeDetail(widget.annexeId);
      _rapportsFuture = context.read<AppState>().api.getRapportsRecus();
    });
    _chargerMembres();
    _chargerFinances();
  }

  Future<void> _chargerMembres({bool suite = false}) async {
    final generation = ++_membresGeneration;
    final q = _rechercheMembres.text.trim();
    setState(() {
      _membresChargement = true;
      _membresErreur = null;
      if (!suite) {
        _membres = const [];
        _membresNextOffset = null;
      }
    });
    try {
      final page = await context.read<AppState>().api.getAnnexeMembres(
        widget.annexeId,
        q: q.isEmpty ? null : q,
        offset: suite ? (_membresNextOffset ?? 0) : 0,
      );
      if (!mounted || generation != _membresGeneration) return;
      setState(() {
        _membres = suite ? [..._membres, ...page.membres] : page.membres;
        _membresTotal = page.total;
        _membresNextOffset = page.nextOffset;
        _membresChargement = false;
      });
    } catch (e) {
      if (!mounted || generation != _membresGeneration) return;
      setState(() {
        _membresChargement = false;
        _membresErreur = e.toString();
      });
    }
  }

  void _rechercheMembresChangee(String _) {
    _rechercheTimer?.cancel();
    _rechercheTimer = Timer(
      const Duration(milliseconds: 350),
      () => _chargerMembres(),
    );
  }

  Future<void> _chargerFinances({bool suite = false}) async {
    setState(() {
      _financesChargement = true;
      _financesErreur = null;
    });
    try {
      final f = await context.read<AppState>().api.getAnnexeFinances(
        widget.annexeId,
        contributionsOffset:
            suite ? (_contributionsNextOffset ?? _contributions.length) : 0,
        depensesOffset: suite ? (_depensesNextOffset ?? _depenses.length) : 0,
      );
      if (!mounted) return;
      setState(() {
        _finances = f;
        _contributions =
            suite
                ? [..._contributions, ...f.contributionsRecentes]
                : f.contributionsRecentes;
        _depenses =
            suite ? [..._depenses, ...f.depensesRecentes] : f.depensesRecentes;
        _contributionsNextOffset = f.contributionsNextOffset;
        _depensesNextOffset = f.depensesNextOffset;
        _financesChargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _financesChargement = false;
        _financesErreur = e.toString();
      });
    }
  }

  /// Libellé du statut : une annexe active est « Connectée »
  /// (maquette), tout autre statut s'affiche tel quel.
  String _libelleStatut(String statut) =>
      statut == 'active' ? 'Connectée' : statut;

  /// Une ligne d'information : libellé à gauche, valeur à droite.
  Widget _ligneInfo(String libelle, String valeur, {bool mono = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            libelle,
            style: const TextStyle(
              fontSize: 13.5,
              color: PaletteAdmin.texteAttenue,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            valeur,
            textAlign: TextAlign.right,
            style:
                mono
                    ? AppTheme.styleCode.copyWith(fontSize: 13.5)
                    : const TextStyle(fontSize: 13.5),
          ),
        ),
      ],
    );
  }

  /// Une carte de rapport reçu : type, date, chiffres et message
  /// éventuel. Même contenu que l'ancienne vue autonome, sans le
  /// nom de l'église expéditrice : c'est cette annexe.
  Widget _carteRapport(RapportAnnexe r) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.typeLibelle,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (r.creeLe != null) ...[
              const SizedBox(height: 4),
              Text(
                formatDate(r.creeLe),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PaletteAdmin.texteAttenue,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Membres ${r.membres} · Recettes '
              '${formatFcfa(r.recettesFcfa)} · Dépenses '
              '${formatFcfa(r.depensesFcfa)} · Solde '
              '${formatFcfa(r.soldeFcfa)}',
              style: const TextStyle(fontSize: 12.5),
            ),
            if (r.message != null && r.message!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(r.message!, style: const TextStyle(fontSize: 13.5)),
            ],
          ],
        ),
      ),
    );
  }

  /// Bandeau lecture seule des sections Membres et Finances.
  Widget _bandeauLectureSeule() {
    return const Card(
      color: PaletteAdmin.surfaceDouce,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            IconeLucide(nom: 'lock', taille: 18, couleur: PaletteAdmin.violet),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Lecture seule. Vous voyez les membres et les finances '
                'de cette annexe, sans pouvoir y écrire.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _libelleStatutMembre(String statut) {
    switch (statut) {
      case 'actif':
        return 'Actif';
      case 'nouveau_converti':
        return 'Nouveau converti';
      case 'inactif':
        return 'Inactif';
      default:
        return statut;
    }
  }

  Widget _carteMembre(AnnexeMembre m) {
    final details = [
      m.matricule,
      if (m.fonction != null && m.fonction!.isNotEmpty) m.fonction!,
      if (m.department != null && m.department!.isNotEmpty) m.department!,
    ].join(' · ');
    return Card(
      child: ListTile(
        leading: const IconeLucide(
          nom: 'users',
          taille: 20,
          couleur: PaletteAdmin.violet,
        ),
        // Nom entier sur une ligne, la police se réduit au besoin.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            m.fullName,
            maxLines: 1,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
        subtitle: Text(
          [
            details,
            if (m.contact != null) m.contact!,
            if (m.status != 'actif') _libelleStatutMembre(m.status),
          ].join('\n'),
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }

  /// Section Membres : recherche serveur, liste nominative, suite
  /// par « Afficher plus ». Aucun bouton d'écriture.
  Widget _sectionMembres() {
    final recherche = _rechercheMembres.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(title: 'Membres'),
        TextField(
          controller: _rechercheMembres,
          onChanged: _rechercheMembresChangee,
          decoration: InputDecoration(
            hintText: 'Rechercher un membre',
            prefixIcon: const Padding(
              padding: EdgeInsets.all(12),
              child: IconeLucide(nom: 'search', taille: 18),
            ),
            suffixIcon:
                recherche.isEmpty
                    ? null
                    : IconButton(
                      icon: const IconeLucide(nom: 'x', taille: 18),
                      tooltip: 'Effacer la recherche',
                      onPressed: () {
                        _rechercheMembres.clear();
                        _chargerMembres();
                      },
                    ),
          ),
        ),
        const SizedBox(height: 8),
        if (_membresErreur != null)
          AppError(message: _membresErreur!, onRetry: () => _chargerMembres())
        else if (_membresChargement && _membres.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_membres.isEmpty)
          EmptyState(
            icone: const IconeLucide(nom: 'users', taille: 40),
            message:
                recherche.isEmpty
                    ? 'Aucun membre dans cette annexe.'
                    : 'Aucun membre ne correspond à cette recherche.',
          )
        else ...[
          Text(
            pluriel(_membresTotal, 'membre'),
            style: const TextStyle(
              fontSize: 12.5,
              color: PaletteAdmin.texteAttenue,
            ),
          ),
          const SizedBox(height: 4),
          ..._membres.map(_carteMembre),
          if (_membresNextOffset != null)
            Center(
              child: TextButton(
                onPressed:
                    _membresChargement
                        ? null
                        : () => _chargerMembres(suite: true),
                child: Text(
                  _membresChargement
                      ? 'Chargement…'
                      : 'Afficher plus de membres',
                ),
              ),
            ),
        ],
      ],
    );
  }

  String _libelleStatutFinance(String statut) {
    switch (statut) {
      case 'confirme':
        return 'Confirmée';
      case 'en_attente':
        return 'En attente';
      case 'annule':
        return 'Annulée';
      case 'payee':
        return 'Payée';
      case 'soumise':
        return 'Soumise';
      case 'validee_tresorier':
        return 'Validée par le trésorier';
      case 'validee_pasteur':
        return 'Validée par le pasteur';
      case 'refusee':
        return 'Refusée';
      default:
        return statut;
    }
  }

  Widget _ligneContribution(AnnexeContributionRecente c) {
    final titre = [
      Contribution.labelForType(c.type),
      if (c.membreNom != null && c.membreNom!.isNotEmpty) c.membreNom!,
    ].join(' · ');
    final details = [
      formatDate(c.createdAt),
      Contribution.labelForPayment(c.paymentMethod),
      _libelleStatutFinance(c.status),
      if (c.recuNumero != null && c.recuNumero!.isNotEmpty) c.recuNumero!,
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(titre, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(details, style: const TextStyle(fontSize: 12)),
      trailing: Text(
        formatFcfa(c.amountFcfa),
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: PaletteAdmin.vert,
        ),
      ),
    );
  }

  Widget _ligneDepense(AnnexeDepenseRecente d) {
    final details = [
      formatDateSeule(d.dateDepense ?? d.createdAt),
      _libelleStatutFinance(d.statut),
      if (d.modePaiement != null && d.modePaiement!.isNotEmpty)
        labelCanal(d.modePaiement == 'mtn_money' ? 'mtn_momo' : d.modePaiement),
      if (d.reference != null && d.reference!.isNotEmpty) d.reference!,
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(d.libelle, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(details, style: const TextStyle(fontSize: 12)),
      trailing: Text(
        '- ${formatFcfa(d.montantFcfa)}',
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: PaletteAdmin.rouge,
        ),
      ),
    );
  }

  /// Section Finances : soldes, contributions et dépenses récentes.
  /// Aucun bouton d'écriture.
  Widget _sectionFinances() {
    final f = _finances;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(title: 'Finances'),
        if (_financesErreur != null)
          AppError(message: _financesErreur!, onRetry: () => _chargerFinances())
        else if (f == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _ligneInfo('Solde de caisse', formatFcfa(f.soldeCaisseFcfa)),
                  const Divider(color: PaletteAdmin.bordure),
                  _ligneInfo(
                    'Entrées de caisse',
                    formatFcfa(f.entreesCaisseFcfa),
                  ),
                  const Divider(color: PaletteAdmin.bordure),
                  _ligneInfo(
                    'Sorties de caisse',
                    formatFcfa(f.sortiesCaisseFcfa),
                  ),
                  const Divider(color: PaletteAdmin.bordure),
                  _ligneInfo(
                    'Contributions confirmées '
                    '(${f.nombreContributionsConfirmees})',
                    formatFcfa(f.totalContributionsConfirmeesFcfa),
                  ),
                  const Divider(color: PaletteAdmin.bordure),
                  _ligneInfo('Dépenses', formatFcfa(f.totalDepensesFcfa)),
                  if (f.depensesContributionsConfirmeesFcfa > 0) ...[
                    const Divider(color: PaletteAdmin.bordure),
                    _ligneInfo(
                      'Dépenses payées (${f.nombreDepensesPayees})',
                      formatFcfa(f.depensesPayeesFcfa),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Contributions récentes',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          if (_contributions.isEmpty)
            const EmptyState(
              icone: IconeLucide(nom: 'wallet', taille: 40),
              message: 'Aucune contribution dans cette annexe.',
            )
          else
            ..._contributions.map(_ligneContribution),
          const SizedBox(height: 12),
          const Text(
            'Dépenses récentes',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          if (_depenses.isEmpty)
            const EmptyState(
              icone: IconeLucide(nom: 'wallet', taille: 40),
              message: 'Aucune dépense dans cette annexe.',
            )
          else
            ..._depenses.map(_ligneDepense),
          if (_contributionsNextOffset != null || _depensesNextOffset != null)
            Center(
              child: TextButton(
                onPressed:
                    _financesChargement
                        ? null
                        : () => _chargerFinances(suite: true),
                child: Text(
                  _financesChargement
                      ? 'Chargement…'
                      : 'Afficher plus de mouvements',
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// Modification d'une annexe par sa mère : nom, ville, téléphone,
  /// e-mail, adresse. Les champs vides ne sont pas modifiés. Même route
  /// PATCH que le profil de sa propre église.
  Future<void> _modifierAnnexe(AnnexeDetail d) async {
    final nomController = TextEditingController(text: d.name);
    final villeController = TextEditingController(text: d.city ?? '');
    final telephoneController = TextEditingController();
    final emailController = TextEditingController();
    final adresseController = TextEditingController();
    String? valeur(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    await showCreateDialog(
      context: context,
      title: 'Modifier l\u2019annexe',
      saveLabel: 'Enregistrer',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: nomController,
          label: 'Nom de l\u2019église *',
          aide: 'Ex. Église Annexe de Yopougon',
        ),
        dialogTextField(
          controller: villeController,
          label: 'Ville',
          aide: 'Ex. Yopougon',
        ),
        dialogTextField(
          controller: telephoneController,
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
          controller: adresseController,
          label: 'Adresse',
          aide: 'Ex. Rue des Jardins, Yopougon',
        ),
      ],
      isValid: () => nomController.text.trim().length >= 2,
      messageInvalide: 'Entrez le nom de l’église (2 lettres au minimum).',
      onSave: () async {
        try {
          await context.read<AppState>().api.updateProfil(
            churchId: widget.annexeId,
            name: nomController.text.trim(),
            city: valeur(villeController),
            phone: valeur(telephoneController),
            email: valeur(emailController),
            address: valeur(adresseController),
          );
          if (mounted) showSuccess(context, 'Annexe mise à jour.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  /// Suppression d'une annexe par sa mère : aperçu, puis confirmation
  /// nommant ce qui sera supprimé. Une vraie annexe peut contenir de
  /// vrais membres : l'aperçu les montre. Retour à la liste ensuite.
  Future<void> _supprimerAnnexe(AnnexeDetail d) async {
    final api = context.read<AppState>().api;
    setState(() => _actionEnCours = true);
    SuppressionEgliseApercu apercu;
    try {
      apercu = await api.getSuppressionEgliseApercu(egliseId: widget.annexeId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionEnCours = false);
      showApiError(context, e);
      return;
    }
    if (!mounted) return;
    setState(() => _actionEnCours = false);
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Supprimer cette annexe ?'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${apercu.eglise.nom} (${apercu.eglise.code}) sera supprimée définitivement, avec tout ce qu\u2019elle contient :',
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
                              '• Comptes utilisateurs supprimés : ${apercu.utilisateursSupprimes}',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Cette annexe peut contenir de vrais membres : vérifiez les chiffres ci-dessus.',
                    style: TextStyle(fontSize: 14),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(
                  'Supprimer définitivement',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _actionEnCours = true);
    try {
      await api.executerSuppressionEglise(egliseId: widget.annexeId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionEnCours = false);
      showApiError(context, e);
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  /// Trois points secondaire, admin de la mère seulement (lot 7) :
  /// Modifier et Supprimer cette annexe, logique existante gardée,
  /// jamais en évidence dans l'écran lecture seule.
  Future<void> _menuAnnexe() async {
    final d = await context.read<AppState>().api.getAnnexeDetail(
      widget.annexeId,
    );
    if (!mounted) return;
    final choix = await showModalBottomSheet<String>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Modifier l’annexe'),
                  onTap: () => Navigator.of(ctx).pop('modifier'),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined),
                  title: const Text('Supprimer cette annexe'),
                  onTap: () => Navigator.of(ctx).pop('supprimer'),
                ),
              ],
            ),
          ),
    );
    if (!mounted || _actionEnCours) return;
    if (choix == 'modifier') {
      await _modifierAnnexe(d);
    } else if (choix == 'supprimer') {
      await _supprimerAnnexe(d);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Détail de l’annexe'),
          actions: [
            if (context.watch<AppState>().isAdmin)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: BoutonPointsSecondaire(
                  tooltip: 'Plus d’actions',
                  onPressed: _actionEnCours ? null : _menuAnnexe,
                ),
              ),
          ],
        ),
        body: FutureBuilder(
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
                          _future = context
                              .read<AppState>()
                              .api
                              .getAnnexeDetail(widget.annexeId),
                    ),
              );
            }
            final d = snapshot.data!;
            return RefreshIndicator(
              onRefresh: () async {
                setState(
                  () =>
                      _future = context.read<AppState>().api.getAnnexeDetail(
                        widget.annexeId,
                      ),
                );
                _chargerMembres();
                _chargerFinances();
                await _future;
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Nom d'église entier sur une ligne.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              d.name,
                              maxLines: 1,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('${d.code} · ${d.city ?? ''}'),
                          const SizedBox(height: 4),
                          Text('Modules : ${d.modules.length}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _bandeauLectureSeule(),
                  // Maquette Charismatic, 6 déc. 2026 : les rapports
                  // vivent dans la fiche de l'annexe. Informations
                  // (code, membres, statut) puis Rapports reçus.
                  const SectionTitle(title: 'Informations'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _ligneInfo('Code', d.code, mono: true),
                          const Divider(color: PaletteAdmin.bordure),
                          _ligneInfo(
                            'Membres',
                            pluriel(d.membresActifs, 'membre'),
                          ),
                          const Divider(color: PaletteAdmin.bordure),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Statut',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: PaletteAdmin.texteAttenue,
                                ),
                              ),
                              Text(
                                _libelleStatut(d.status),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      d.status == 'active'
                                          ? PaletteAdmin.vert
                                          : PaletteAdmin.ambre,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  _sectionMembres(),
                  _sectionFinances(),
                  const SectionTitle(title: 'Rapports reçus'),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Les rapports envoyés par cette annexe arrivent ici, '
                      'et aussi par e-mail.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                  FutureBuilder<List<RapportAnnexe>>(
                    future: _rapportsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return AppError(
                          message: snapshot.error.toString(),
                          onRetry:
                              () => setState(
                                () =>
                                    _rapportsFuture =
                                        context
                                            .read<AppState>()
                                            .api
                                            .getRapportsRecus(),
                              ),
                        );
                      }
                      // Le serveur ne renvoie que le nom de l'église
                      // expéditrice, pas son identifiant : le filtre
                      // se fait sur le nom exact.
                      final rapports =
                          (snapshot.data ?? [])
                              .where((r) => r.egliseNom == d.name)
                              .toList();
                      if (rapports.isEmpty) {
                        return const EmptyState(
                          icon: Icons.inbox_outlined,
                          message:
                              'Aucun rapport reçu.\n'
                              'Les bilans envoyés par cette annexe '
                              'apparaîtront ici.',
                        );
                      }
                      return Column(
                        children:
                            rapports.map((r) => _carteRapport(r)).toList(),
                      );
                    },
                  ),
                  const SectionTitle(title: 'Chiffres'),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.45,
                    children: [
                      StatMini(
                        label: 'Membres actifs',
                        value: '${d.membresActifs}',
                        icon: Icons.people_outline,
                      ),
                      StatMini(
                        label: 'Entrées confirmées',
                        value: formatFcfa(d.totalFcfa),
                        icon: Icons.trending_up,
                        color: PaletteAdmin.violet,
                      ),
                      StatMini(
                        label: 'Dépenses confirmées',
                        value: formatFcfa(d.depensesFcfa),
                        icon: Icons.trending_down,
                        color: PaletteAdmin.rouge,
                      ),
                      StatMini(
                        label: 'Contributions',
                        value: '${d.nombreContributions}',
                        icon: Icons.volunteer_activism_outlined,
                      ),
                      StatMini(
                        label: 'Cultes',
                        value: '${d.cultes}',
                        icon: Icons.event_outlined,
                      ),
                      StatMini(
                        label: 'Présences',
                        value: '${d.presences}',
                        icon: Icons.how_to_reg_outlined,
                      ),
                      StatMini(
                        label: 'Annonces',
                        value: '${d.annonces}',
                        icon: Icons.campaign_outlined,
                      ),
                    ],
                  ),
                  const SectionTitle(title: 'Modules de l’annexe'),
                  if (d.modules.isEmpty)
                    const EmptyState(
                      icon: Icons.extension_outlined,
                      message: 'Aucun module.',
                    )
                  else
                    ...d.modules.map(
                      (m) => ListTile(
                        leading: const Icon(
                          Icons.check_circle_outlined,
                          color: PaletteAdmin.violet,
                        ),
                        title: Text(m.label),
                        subtitle: m.noyau ? const Text('Noyau') : null,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
