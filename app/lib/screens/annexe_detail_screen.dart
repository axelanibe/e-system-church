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
import '../maquette/maquette.dart';

/// Détail d'une annexe, vu par sa mère, maquette exacte.
/// Trois colonnes fixes, Tableau de bord, Finances, Membres.
/// Chaque entrée porte son contenu complet, zéro doublon.
/// Bouton Modifier fixe, aligné à droite des trois colonnes, admin seul.
/// Aucun bouton flottant. Membres et finances en lecture seule.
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

  /// Entrée affichée. 0 Tableau de bord, 1 Finances, 2 Membres.
  int _entree = 0;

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
            style: const TextStyle(fontSize: 13.5, color: MaquetteTokens.gris),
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
      color: MaquetteTokens.blanc,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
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
                  color: MaquetteTokens.gris,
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
      color: MaquetteTokens.blanc,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      child: ListTile(
        leading: const IconeLucide(
          nom: 'users',
          taille: 20,
          couleur: MaquetteTokens.bleu,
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
        TextField(
          controller: _rechercheMembres,
          onChanged: _rechercheMembresChangee,
          decoration: InputDecoration(
            filled: true,
            fillColor: MaquetteTokens.blanc,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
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
            style: const TextStyle(fontSize: 12.5, color: MaquetteTokens.gris),
          ),
          const SizedBox(height: 4),
          ..._membres.map(_carteMembre),
          if (_membresNextOffset != null)
            _boutonPlus(
              libelle: 'Afficher plus de membres',
              chargement: _membresChargement,
              onTap: () => _chargerMembres(suite: true),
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
          color: MaquetteTokens.bleu,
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
          color: MaquetteTokens.encre,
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
        if (_financesErreur != null)
          AppError(message: _financesErreur!, onRetry: () => _chargerFinances())
        else if (f == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          Card(
            color: MaquetteTokens.blanc,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _ligneInfo('Solde de caisse', formatFcfa(f.soldeCaisseFcfa)),
                  const Divider(color: MaquetteTokens.ligne),
                  _ligneInfo(
                    'Entrées de caisse',
                    formatFcfa(f.entreesCaisseFcfa),
                  ),
                  const Divider(color: MaquetteTokens.ligne),
                  _ligneInfo(
                    'Sorties de caisse',
                    formatFcfa(f.sortiesCaisseFcfa),
                  ),
                  const Divider(color: MaquetteTokens.ligne),
                  _ligneInfo(
                    'Contributions confirmées '
                    '(${f.nombreContributionsConfirmees})',
                    formatFcfa(f.totalContributionsConfirmeesFcfa),
                  ),
                  const Divider(color: MaquetteTokens.ligne),
                  _ligneInfo('Dépenses', formatFcfa(f.totalDepensesFcfa)),
                  if (f.depensesContributionsConfirmeesFcfa > 0) ...[
                    const Divider(color: MaquetteTokens.ligne),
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
            MaquetteCarte(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              enfant: Column(
                children: [
                  for (var i = 0; i < _contributions.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: MaquetteTokens.ligne),
                    _ligneContribution(_contributions[i]),
                  ],
                ],
              ),
            ),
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
            MaquetteCarte(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              enfant: Column(
                children: [
                  for (var i = 0; i < _depenses.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: MaquetteTokens.ligne),
                    _ligneDepense(_depenses[i]),
                  ],
                ],
              ),
            ),
          if (_contributionsNextOffset != null || _depensesNextOffset != null)
            _boutonPlus(
              libelle: 'Afficher plus de mouvements',
              chargement: _financesChargement,
              onTap: () => _chargerFinances(suite: true),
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

  /// Feuille Modifier et Supprimer, admin de la mère seulement.
  /// Ouverte par le bouton Modifier fixe, aligné sur les colonnes.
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
                  leading: const IconeLucide(
                    nom: 'pencil',
                    taille: 20,
                    couleur: MaquetteTokens.bleu,
                  ),
                  title: const Text('Modifier l’annexe'),
                  onTap: () => Navigator.of(ctx).pop('modifier'),
                ),
                ListTile(
                  leading: const IconeLucide(
                    nom: 'trash-2',
                    taille: 20,
                    couleur: MaquetteTokens.encre,
                  ),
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

  /// Bouton de suite, pleine largeur, hauteur 48, contraste clair.
  /// Dans son entrée, jamais flottant, jamais derrière la pilule.
  Widget _boutonPlus({
    required String libelle,
    required bool chargement,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 48,
        width: double.infinity,
        child: OutlinedButton(
          onPressed: chargement ? null : onTap,
          style: OutlinedButton.styleFrom(
            backgroundColor: MaquetteTokens.blanc,
            foregroundColor: MaquetteTokens.bleu,
            side: const BorderSide(color: MaquetteTokens.ligne),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            chargement ? 'Chargement…' : libelle,
            style: MaquetteTokens.texte(
              taille: 14.5,
              poids: FontWeight.w700,
              couleur: MaquetteTokens.bleu,
              hauteur: 1,
            ),
          ),
        ),
      ),
    );
  }

  /// Chiffre du tableau de bord, carte blanche, valeur puis libellé.
  Widget _chiffreTableau(String valeur, String libelle) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        decoration: BoxDecoration(
          color: MaquetteTokens.blanc,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              valeur,
              style: MaquetteTokens.texte(
                taille: 19,
                poids: FontWeight.w800,
                hauteur: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              libelle,
              textAlign: TextAlign.center,
              style: MaquetteTokens.texte(
                taille: 11,
                couleur: MaquetteTokens.gris,
                hauteur: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Colonne Tableau de bord. Informations, rapports, chiffres de
  /// vie, modules. Aucun chiffre membres ou finances ici.
  Widget _sectionTableau(AnnexeDetail d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MaquetteCarte(
          enfant: Column(
            children: [_ligneInfo('Statut', _libelleStatut(d.status))],
          ),
        ),
        const MaquetteTitreSection(titre: 'Rapports reçus'),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
          child: Text(
            'Les rapports envoyés par cette annexe arrivent ici, '
            'et aussi par e-mail.',
            style: MaquetteTokens.texte(
              taille: 13,
              couleur: MaquetteTokens.gris,
            ),
          ),
        ),
        FutureBuilder<List<RapportAnnexe>>(
          future: _rapportsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: CircularProgressIndicator(color: MaquetteTokens.bleu),
                ),
              );
            }
            if (snapshot.hasError) {
              return AppError(
                message: snapshot.error.toString(),
                onRetry:
                    () => setState(
                      () =>
                          _rapportsFuture =
                              context.read<AppState>().api.getRapportsRecus(),
                    ),
              );
            }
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
              children: rapports.map((r) => _carteRapport(r)).toList(),
            );
          },
        ),
        const MaquetteTitreSection(titre: 'Chiffres'),
        Row(
          children: [
            _chiffreTableau('${d.cultes}', 'Cultes'),
            const SizedBox(width: 8),
            _chiffreTableau('${d.presences}', 'Présences'),
            const SizedBox(width: 8),
            _chiffreTableau('${d.annonces}', 'Annonces'),
          ],
        ),
        const MaquetteTitreSection(titre: 'Modules de l’annexe'),
        if (d.modules.isEmpty)
          const EmptyState(
            icon: Icons.extension_outlined,
            message: 'Aucun module.',
          )
        else
          MaquetteCarte(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            enfant: Column(
              children: [
                for (var i = 0; i < d.modules.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, color: MaquetteTokens.ligne),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const IconeLucide(
                      nom: 'check',
                      taille: 20,
                      couleur: MaquetteTokens.bleu,
                    ),
                    title: Text(
                      d.modules[i].label,
                      style: MaquetteTokens.texte(
                        taille: 15,
                        poids: FontWeight.w600,
                      ),
                    ),
                    subtitle:
                        d.modules[i].noyau
                            ? Text(
                              'Noyau',
                              style: MaquetteTokens.texte(
                                taille: 12.5,
                                couleur: MaquetteTokens.gris,
                              ),
                            )
                            : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  /// Zone fixe en haut de l'annexe. Identité, bouton Modifier
  /// aligné à droite, puis trois colonnes pleine largeur, 48.
  /// Toujours visible. Jamais en fin de liste. Jamais noyé.
  Widget _zoneFixe(AnnexeDetail d, bool admin) {
    final sousTitre = [
      if ((d.city ?? '').trim().isNotEmpty) d.city!.trim(),
      d.code,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
            ),
            child: Row(
              children: [
                const MaquetteLogo(taille: 40),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: d.name,
                        style: MaquetteTokens.texte(
                          taille: 15.5,
                          poids: FontWeight.w700,
                          hauteur: 1.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        sousTitre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MaquetteTokens.texte(
                          taille: 12.5,
                          couleur: MaquetteTokens.gris,
                          hauteur: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: MaquetteTokens.blanc,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const IconeLucide(
                      nom: 'lock',
                      taille: 14,
                      couleur: MaquetteTokens.gris,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Lecture seule',
                      style: MaquetteTokens.texte(
                        taille: 11.5,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.gris,
                        hauteur: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (admin)
                MaquetteBoutonAction(
                  icone: 'pencil',
                  libelle: 'Modifier',
                  onTap: _actionEnCours ? null : _menuAnnexe,
                ),
            ],
          ),
          const SizedBox(height: 12),
          MaquetteBarreEntrees(
            entrees: const [
              MaquetteEntree(
                icone: 'layout-dashboard',
                libelle: 'Tableau de bord',
              ),
              MaquetteEntree(icone: 'wallet', libelle: 'Finances'),
              MaquetteEntree(icone: 'users', libelle: 'Membres'),
            ],
            indexActif: _entree,
            onTap: (index) => setState(() => _entree = index),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AppState>().isAdmin;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: MaquetteTokens.surface,
        body: Column(
          children: [
            MaquetteBarreRetour(
              titre: 'Annexe',
              onRetour: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: FutureBuilder(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: MaquetteTokens.bleu,
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: AppError(
                        message: snapshot.error.toString(),
                        onRetry:
                            () => setState(
                              () =>
                                  _future = context
                                      .read<AppState>()
                                      .api
                                      .getAnnexeDetail(widget.annexeId),
                            ),
                      ),
                    );
                  }
                  final d = snapshot.data! as AnnexeDetail;
                  return Column(
                    children: [
                      _zoneFixe(d, admin),
                      Expanded(
                        child: RefreshIndicator(
                          color: MaquetteTokens.bleu,
                          onRefresh: () async {
                            _refresh();
                            await _future;
                          },
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 102),
                            children: [
                              if (_entree == 0)
                                _sectionTableau(d)
                              else if (_entree == 1)
                                _sectionFinances()
                              else
                                _sectionMembres(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
