import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/icones_lucide.dart';
import '../models/campagne.dart';
import '../models/cultes.dart';
import '../models/membres_complement.dart';
import '../models/member.dart';
import '../models/paiements.dart';
import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/organes_eglise.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../config/app_theme.dart';

/// Formulaire d'enregistrement d'une contribution (dîme, offrande, don
/// ou cotisation). Les dépenses passent uniquement par l'écran
/// « Nouvelle dépense » : le type « Dépense » n'est plus proposé ici.
/// Ouvert depuis Finances, le type est « cotisation » et figé ; le
/// montant d'une cotisation est verrouillé selon le tarif serveur.
///
/// Quand l'église a configuré des moyens de paiement actifs (« Mon église
/// → Paiements »), le don est exécuté par le serveur via ce moyen :
/// Wave ouvre sa page de paiement, virement / espèces enregistrent la
/// contribution en attente de confirmation par le pasteur. Sans moyen
/// configuré, on retombe sur l'enregistrement manuel avec référence.
/// Une cotisation est toujours saisie à la main, pour un membre précis.
class ContributionFormScreen extends StatefulWidget {
  final String? initialType;
  final DateTime? dateInitiale;

  const ContributionFormScreen({
    super.key,
    this.initialType,
    this.dateInitiale,
  });

  @override
  State<ContributionFormScreen> createState() => _ContributionFormScreenState();
}

class _ContributionFormScreenState extends State<ContributionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  final _detailController = TextEditingController();
  String _type = 'dime';
  late DateTime _date;
  String _lieuCollecte = 'culte';
  String _paymentMethod = 'especes';
  String _fournisseurMobile = 'wave';
  bool _typeOuvert = false;
  bool _lieuOuvert = false;
  String _membreChoix = 'collecte';
  String? _detailId;
  List<Culte> _cultes = [];
  List<Cellule> _cellules = [];
  String? _moyenCode;
  List<EglisePaiement> _moyens = [];
  List<Member> _members = [];
  String? _campagneId;
  List<Campagne> _campagnes = [];
  bool _loading = false;
  String? _error;
  String? _message;

  /// Tarif de cotisation du serveur, quand il est configuré : le
  /// montant est alors affiché et verrouillé, jamais saisi librement.
  int? _tarifCotisation;

  @override
  void initState() {
    super.initState();
    _date = widget.dateInitiale ?? DateTime.now();
    if (widget.initialType != null &&
        typesContribution.keys.toList().contains(widget.initialType)) {
      _type = widget.initialType!;
    }
    if (_type == 'don_nature') _paymentMethod = 'en_nature';
    _loadMembers();
    _loadMoyens();
    _loadCampagnes();
    _loadLieux();
    if (_type == 'cotisation') _loadTarif();
  }

  /// Tarif de cotisation configuré côté serveur : il verrouille le
  /// montant du champ. Sans tarif configuré, le montant reste libre.
  Future<void> _loadTarif() async {
    try {
      final config = await context.read<AppState>().api.getCotisationsConfig();
      if (mounted && config != null) {
        setState(() {
          _tarifCotisation = config.montantFcfa;
          _amountController.text = '${config.montantFcfa}';
        });
      }
    } catch (_) {
      // Sans tarif, le montant reste saisissable.
    }
  }

  /// Campagnes actives de l'église, pour affecter ce don (US2). Une
  /// dépense n'est jamais affectée, et un don payé par un moyen configuré
  /// ne passe pas par ici : le choix n'est proposé qu'en saisie manuelle.
  Future<void> _loadCampagnes() async {
    try {
      final campagnes = await context.read<AppState>().api.getCampagnes();
      if (mounted) {
        setState(
          () =>
              _campagnes =
                  campagnes.where((c) => c.statut == 'active').toList(),
        );
      }
    } catch (_) {
      // La campagne est facultative pour le formulaire.
    }
  }

  Future<void> _loadLieux() async {
    final api = context.read<AppState>().api;
    try {
      final cultes = await api.getCultes();
      if (mounted) setState(() => _cultes = cultes);
    } catch (_) {}
    try {
      final cellules = await api.getCellules();
      if (mounted) setState(() => _cellules = cellules);
    } catch (_) {}
  }

  Future<void> _loadMembers() async {
    try {
      final page = await context.read<AppState>().api.getMembers();
      if (mounted) setState(() => _members = page.membres);
    } catch (_) {
      // La liste des membres est optionnelle pour le formulaire.
    }
  }

  /// Moyens de paiement configurés et actifs de l'église (module 14).
  Future<void> _loadMoyens() async {
    try {
      final state = context.read<AppState>();
      final moyens = await state.api.getMesPaiements(state.church!.id);
      final actifs = moyens.where((m) => m.actif).toList();
      if (mounted) {
        setState(() {
          _moyens = actifs;
          _moyenCode ??= actifs.isEmpty ? null : actifs.first.fournisseurCode;
          if (_moyenCode != null) _fournisseurMobile = _moyenCode!;
        });
      }
    } catch (_) {
      // Sans moyen configuré, le formulaire garde la saisie manuelle.
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refController.dispose();
    _noteController.dispose();
    _detailController.dispose();
    super.dispose();
  }

  /// Devise au format ISO 421 (3 lettres) exigé par l'API de paiement :
  /// « FCFA » devient « XOF ».
  String get _devisePaiement {
    final devise = context.read<AppState>().devise;
    if (devise == 'FCFA') return 'XOF';
    if (RegExp(r'^[A-Z]{3}$').hasMatch(devise)) return devise;
    return 'XOF';
  }

  String? get _memberIdReel =>
      _membreChoix == 'collecte' || _membreChoix == 'anonyme'
          ? null
          : _membreChoix;

  String get _modeServeur => switch (_paymentMethod) {
    'mobile_money' => _fournisseurMobile,
    _ => _paymentMethod,
  };

  /// Vrai quand le don passe par un moyen configuré de l'église.
  /// Mobile money seulement, cotisation et engagement exclus.
  bool get _viaMoyenConfigure =>
      _paymentMethod == 'mobile_money' &&
      _moyens.any((m) => m.fournisseurCode == _fournisseurMobile) &&
      _type != 'cotisation' &&
      _type != 'engagement' &&
      _type != 'don_nature';

  String get _dateIso =>
      '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  String? get _noteComplete {
    final morceaux =
        <String>[
          if (_membreChoix == 'anonyme') 'Anonyme',
          if (_lieuCollecte == 'campagne' &&
              _detailController.text.trim().isNotEmpty)
            'Campagne, ${_detailController.text.trim()}',
          if (_lieuCollecte == 'bureau' && _detailId != null)
            'Reçu par, ${_members.where((m) => m.id == _detailId).firstOrNull?.fullName ?? ''}',
          if (_lieuCollecte == 'autre' &&
              _detailController.text.trim().isNotEmpty)
            'Lieu, ${_detailController.text.trim()}',
          if (_noteController.text.trim().isNotEmpty)
            _noteController.text.trim(),
        ].where((m) => m.trim().isNotEmpty).toList();
    return morceaux.isEmpty ? null : morceaux.join(', ');
  }

  String? get _campagneIdReel {
    if (_lieuCollecte != 'campagne') return _campagneId;
    final texte = _detailController.text.trim().toLowerCase();
    return _campagnes
        .where((c) => c.nom.trim().toLowerCase() == texte)
        .firstOrNull
        ?.id;
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Montant requis');
      return;
    }
    final maintenant = DateTime.now();
    if (_date.isAfter(
      DateTime(maintenant.year, maintenant.month, maintenant.day),
    )) {
      setState(() => _error = 'Date invalide');
      return;
    }
    if (_type == 'cotisation' && _memberIdReel == null) {
      setState(() => _error = 'Membre requis');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      if (_type == 'engagement' && _memberIdReel != null) {
        await state.api.createPromesse(
          memberId: _memberIdReel!,
          montantTotalFcfa: amount,
          dateDebut: _dateIso,
          nbVersements: 1,
        );
        if (mounted) Navigator.of(context).pop(_type);
        return;
      }
      if (_viaMoyenConfigure) {
        _moyenCode = _fournisseurMobile;
        await _executerPaiement(amount);
      } else {
        try {
          await state.api.createContribution(
            type: _type,
            amountFcfa: amount,
            paymentMethod: _modeServeur,
            paymentRef:
                _refController.text.trim().isEmpty
                    ? null
                    : _refController.text.trim(),
            memberId: _memberIdReel,
            campagneId: _campagneIdReel,
            note: _noteComplete,
            dateContribution: _dateIso,
            lieuCollecte: _lieuCollecte,
            lieuCollecteId:
                _lieuCollecte == 'culte' || _lieuCollecte == 'cellule'
                    ? _detailId
                    : null,
          );
        } on ApiException catch (e) {
          if (e.code == 'hors_ligne' && state.user != null) {
            await FileHorsLigneService().ajouter(
              state.user!.id,
              typeAction: 'contribution.creer',
              charge: {
                'type': _type,
                'amount_fcfa': amount,
                'payment_method': _modeServeur,
                if (_refController.text.trim().isNotEmpty)
                  'payment_ref': _refController.text.trim(),
                if (_memberIdReel != null) 'member_id': _memberIdReel,
                if (_campagneIdReel != null) 'campagne_id': _campagneIdReel,
                if (_noteComplete != null) 'note': _noteComplete,
                'date_contribution': _dateIso,
                'lieu_collecte': _lieuCollecte,
                if ((_lieuCollecte == 'culte' || _lieuCollecte == 'cellule') &&
                    _detailId != null)
                  'lieu_collecte_id': _detailId,
              },
            );
            if (mounted) {
              setState(() {
                _message =
                    'Hors ligne, contribution enregistrée sur l’appareil.';
              });
            }
            return;
          }
          rethrow;
        }
        if (mounted) Navigator.of(context).pop(_type);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Exécute le don côté serveur avec le moyen choisi, puis guide le
  /// donateur (page Wave, ou confirmation manuelle pour virement/espèces).
  Future<void> _executerPaiement(int amount) async {
    final state = context.read<AppState>();
    final apiBaseUrl = state.apiBaseUrl;
    final result = await state.api.executerPaiement(
      fournisseurCode: _moyenCode!,
      type: _type,
      montant: amount,
      devise: _devisePaiement,
      memberId: _memberIdReel,
      // Pas de page de retour dédiée côté serveur pour l'instant :
      // ces URL renvoient la 404 de l'API.
      successUrl: '$apiBaseUrl/paiement/succes',
      errorUrl: '$apiBaseUrl/paiement/echec',
      note:
          _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
    );
    if (!mounted) return;
    final launchUrl = result['launch_url'] as String?;
    final moyen =
        _moyens.where((m) => m.fournisseurCode == _moyenCode).firstOrNull;
    final moyenNom = moyen?.fournisseurNom ?? _moyenCode!;
    if (launchUrl != null) {
      final ouvert = await _ouvrirLien(launchUrl);
      if (!mounted) return;
      await _showPaiementDialog(
        title: 'Paiement $moyenNom',
        message:
            'La ${_type == 'depense' ? 'dépense' : 'contribution'} de ${formatMontant(amount, state.devise)} est '
            'enregistrée en attente de confirmation.\n\n'
            '${ouvert ? 'La page de paiement est ouverte dans le navigateur.' : 'Le lien de paiement n’a pas pu s’ouvrir automatiquement : copiez-le ci-dessous.'}',
        launchUrl: ouvert ? null : launchUrl,
      );
    } else {
      await _showPaiementDialog(
        title:
            _type == 'depense'
                ? 'Dépense enregistrée'
                : 'Contribution enregistrée',
        message:
            'La ${_type == 'depense' ? 'dépense' : 'contribution'} de ${formatMontant(amount, state.devise)} par '
            '$moyenNom est enregistrée en attente : seul le pasteur peut la confirmer.',
      );
    }
    if (mounted) Navigator.of(context).pop(_type);
  }

  /// Ouvre le lien dans le navigateur externe. Faux si impossible.
  Future<bool> _ouvrirLien(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Dialogue de fin de paiement, avec le lien à copier si besoin.
  Future<void> _showPaiementDialog({
    required String title,
    required String message,
    String? launchUrl,
  }) async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                if (launchUrl != null) ...[
                  const SizedBox(height: 12),
                  SelectableText(launchUrl),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: launchUrl));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Lien copié.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text(
                      'Copier le lien',
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK', style: TextStyle(fontSize: 13.5)),
              ),
            ],
          ),
    );
  }

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      hintText: hint ?? label,
      filled: true,
      fillColor: PaletteEsc.blanc,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PaletteEsc.ligne),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PaletteEsc.ligne),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PaletteEsc.bleu, width: 2),
      ),
    );
  }

  String _iconeType(String type) => switch (type) {
    'dime' => 'coins',
    'offrande' => 'hand',
    'don' => 'heart',
    'engagement' => 'flag',
    'appel_fonds' => 'megaphone',
    'cotisation' => 'wallet',
    'don_nature' => 'briefcase',
    _ => 'wallet',
  };

  String _iconeLieu(String lieu) => switch (lieu) {
    'culte' => 'church',
    'cellule' => 'users',
    'campagne' => 'megaphone',
    'bureau' => 'building-2',
    _ => 'map-pin',
  };

  Widget _titre(String titre) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
      child: Text(
        titre,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.texte,
        ),
      ),
    );
  }

  Widget _libelle(String libelle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 7),
      child: Text(
        libelle,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
    );
  }

  Widget _ligneChoix({
    required String icone,
    required String libelle,
    required bool selectionne,
    required bool ouverte,
    required VoidCallback onTap,
    bool separateur = false,
  }) {
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.surface,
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
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      libelle,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  if (ouverte)
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color:
                            selectionne ? PaletteEsc.bleu : PaletteEsc.surface,
                        shape: BoxShape.circle,
                      ),
                      child:
                          selectionne
                              ? const Center(
                                child: IconeLucide(
                                  nom: 'check',
                                  taille: 17,
                                  couleur: PaletteEsc.blanc,
                                ),
                              )
                              : null,
                    )
                  else
                    const Text(
                      'Changer',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Divider(height: 1, thickness: 1, color: PaletteEsc.ligne),
      ],
    );
  }

  Widget _choix({
    required Map<String, String> options,
    required String valeur,
    required bool ouvert,
    required String Function(String) icone,
    required ValueChanged<String> onChanged,
    required VoidCallback onOuvrir,
  }) {
    if (!ouvert) {
      return Container(
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: _ligneChoix(
          icone: icone(valeur),
          libelle: options[valeur] ?? valeur,
          selectionne: true,
          ouverte: false,
          onTap: onOuvrir,
        ),
      );
    }
    final entrees = options.entries.toList();
    return Container(
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < entrees.length; i++)
            _ligneChoix(
              icone: icone(entrees[i].key),
              libelle: entrees[i].value,
              selectionne: entrees[i].key == valeur,
              ouverte: true,
              separateur: i < entrees.length - 1,
              onTap: () => onChanged(entrees[i].key),
            ),
        ],
      ),
    );
  }

  Widget _detailLieu() {
    switch (_lieuCollecte) {
      case 'culte':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _libelle('Culte'),
            DropdownButtonFormField<String?>(
              initialValue: _detailId,
              isExpanded: true,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                color: PaletteEsc.texte,
              ),
              decoration: _decoration('Culte'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Culte')),
                for (final culte in _cultes)
                  DropdownMenuItem(
                    value: culte.id,
                    child: Text(
                      culte.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _detailId = v),
            ),
          ],
        );
      case 'cellule':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _libelle('Cellule'),
            DropdownButtonFormField<String?>(
              initialValue: _detailId,
              isExpanded: true,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                color: PaletteEsc.texte,
              ),
              decoration: _decoration('Cellule'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Cellule')),
                for (final cellule in _cellules)
                  DropdownMenuItem(value: cellule.id, child: Text(cellule.nom)),
              ],
              onChanged: (v) => setState(() => _detailId = v),
            ),
          ],
        );
      case 'bureau':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _libelle('Reçu par'),
            DropdownButtonFormField<String?>(
              initialValue: _detailId,
              isExpanded: true,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                color: PaletteEsc.texte,
              ),
              decoration: _decoration('Reçu par'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Reçu par')),
                for (final membre in _members)
                  DropdownMenuItem(
                    value: membre.id,
                    child: Text(membre.fullName),
                  ),
              ],
              onChanged: (v) => setState(() => _detailId = v),
            ),
          ],
        );
      case 'campagne':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _libelle('Campagne'),
            TextFormField(
              controller: _detailController,
              style: const TextStyle(fontSize: 16),
              decoration: _decoration('Campagne'),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _libelle('Lieu'),
            TextFormField(
              controller: _detailController,
              style: const TextStyle(fontSize: 16),
              decoration: _decoration('Lieu'),
            ),
          ],
        );
    }
  }

  Future<void> _nouveauMembre() async {
    final nom = TextEditingController();
    final telephone = TextEditingController();
    final courriel = TextEditingController();
    final cree = await showDialog<Member>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            backgroundColor: PaletteEsc.blanc,
            title: const Text('Nouveau membre'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nom,
                  style: const TextStyle(fontSize: 16),
                  decoration: _decoration('Nom complet'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: telephone,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(fontSize: 16),
                  decoration: _decoration('Téléphone'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: courriel,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(fontSize: 16),
                  decoration: _decoration('Courriel'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    final membre = await creerMembreSurPlace(
                      context.read<AppState>().api,
                    )(
                      fullName: nom.text.trim(),
                      phone:
                          telephone.text.trim().isEmpty
                              ? null
                              : telephone.text.trim(),
                      email:
                          courriel.text.trim().isEmpty
                              ? null
                              : courriel.text.trim(),
                    );
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(membre);
                    }
                  } catch (e) {
                    if (mounted) setState(() => _error = e.toString());
                  }
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
    );
    nom.dispose();
    telephone.dispose();
    courriel.dispose();
    if (cree != null && mounted) {
      setState(() {
        _members.add(cree);
        _membreChoix = cree.id;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final devise = context.watch<AppState>().devise;
    final libelleMontant = switch (_type) {
      'engagement' => 'Promis, $devise',
      'don_nature' => 'Valeur, $devise',
      _ => 'Montant, $devise',
    };
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Contribution')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _titre('Type'),
                  _choix(
                    options: typesContribution,
                    valeur: _type,
                    ouvert: _typeOuvert,
                    icone: _iconeType,
                    onOuvrir: () => setState(() => _typeOuvert = true),
                    onChanged:
                        (v) => setState(() {
                          _type = v;
                          _typeOuvert = false;
                          if (_type == 'don_nature') {
                            _paymentMethod = 'en_nature';
                          } else if (_paymentMethod == 'en_nature') {
                            _paymentMethod = 'especes';
                          }
                          if (_type == 'cotisation') _loadTarif();
                        }),
                  ),
                  _titre('Lieu'),
                  _choix(
                    options: lieuxCollecte,
                    valeur: _lieuCollecte,
                    ouvert: _lieuOuvert,
                    icone: _iconeLieu,
                    onOuvrir: () => setState(() => _lieuOuvert = true),
                    onChanged:
                        (v) => setState(() {
                          _lieuCollecte = v;
                          _lieuOuvert = false;
                          _detailId = null;
                          _detailController.clear();
                        }),
                  ),
                  _detailLieu(),
                  _libelle('Membre'),
                  DropdownButtonFormField<String>(
                    initialValue: _membreChoix,
                    isExpanded: true,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: PaletteEsc.texte,
                    ),
                    decoration: _decoration('Membre'),
                    items: [
                      const DropdownMenuItem(
                        value: 'collecte',
                        child: Text('Collecte collective'),
                      ),
                      const DropdownMenuItem(
                        value: 'anonyme',
                        child: Text('Anonyme'),
                      ),
                      for (final membre in _members)
                        DropdownMenuItem(
                          value: membre.id,
                          child: Text(
                            membre.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged:
                        (v) => setState(() => _membreChoix = v ?? 'collecte'),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _nouveauMembre,
                      child: const Text('Nouveau membre'),
                    ),
                  ),
                  _libelle(libelleMontant),
                  TextFormField(
                    controller: _amountController,
                    enabled: _type != 'cotisation' || _tarifCotisation == null,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 16),
                    decoration: _decoration(libelleMontant),
                  ),
                  _libelle('Mode'),
                  DropdownButtonFormField<String>(
                    initialValue: _paymentMethod,
                    isExpanded: true,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: PaletteEsc.texte,
                    ),
                    decoration: _decoration('Mode'),
                    items: const [
                      DropdownMenuItem(
                        value: 'especes',
                        child: Text('Espèces'),
                      ),
                      DropdownMenuItem(
                        value: 'mobile_money',
                        child: Text('Mobile money'),
                      ),
                      DropdownMenuItem(
                        value: 'virement',
                        child: Text('Virement'),
                      ),
                      DropdownMenuItem(value: 'cheque', child: Text('Chèque')),
                      DropdownMenuItem(
                        value: 'en_nature',
                        child: Text('En nature'),
                      ),
                    ],
                    onChanged:
                        (v) => setState(() => _paymentMethod = v ?? 'especes'),
                  ),
                  if (_paymentMethod == 'mobile_money') ...[
                    _libelle('Fournisseur'),
                    DropdownButtonFormField<String>(
                      initialValue: _fournisseurMobile,
                      isExpanded: true,
                      style: const TextStyle(
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                      decoration: _decoration('Fournisseur'),
                      items: [
                        if (_moyens.isEmpty) ...const [
                          DropdownMenuItem(value: 'wave', child: Text('Wave')),
                          DropdownMenuItem(
                            value: 'orange_money',
                            child: Text('Orange Money'),
                          ),
                          DropdownMenuItem(
                            value: 'mtn_momo',
                            child: Text('MTN MoMo'),
                          ),
                        ] else
                          for (final moyen in _moyens)
                            DropdownMenuItem(
                              value: moyen.fournisseurCode,
                              child: Text(moyen.fournisseurNom),
                            ),
                      ],
                      onChanged:
                          (v) =>
                              setState(() => _fournisseurMobile = v ?? 'wave'),
                    ),
                  ],
                  _libelle('Date'),
                  Material(
                    color: PaletteEsc.blanc,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (d != null) setState(() => _date = d);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: PaletteEsc.ligne),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_date.day}/${_date.month}/${_date.year}',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ),
                  ),
                  _libelle('Référence'),
                  TextFormField(
                    controller: _refController,
                    style: const TextStyle(fontSize: 16),
                    decoration: _decoration('Référence'),
                  ),
                  _libelle('Note'),
                  TextFormField(
                    controller: _noteController,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 16),
                    decoration: _decoration('Note'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(color: PaletteEsc.rouge),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _message!,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Material(
            color: PaletteEsc.bleu,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _loading ? null : _submit,
              child: Container(
                height: 54,
                constraints: const BoxConstraints(minHeight: 54),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const IconeLucide(
                      nom: 'check',
                      taille: 22,
                      couleur: PaletteEsc.blanc,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _loading ? 'Enregistrement' : 'Enregistrer',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
