import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/corrections.dart';
import '../models/frequentation.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/carte_membre_visuelle.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/membres_esc.dart';
import 'member_form_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

/// Fiche membre, lot 3. Liste plate, marges de 20 px, départements
/// en pastilles, ajout à un département depuis la fiche, carte du
/// membre en accès, retour visible, une action principale bleue
/// en bas au maximum, secondaire en trois points. En lecture
/// seule, aucune modification. En carte seule, seul le visuel.
class MemberDetailScreen extends StatefulWidget {
  final Member member;
  final bool lectureSeule;
  final bool carteSeule;

  const MemberDetailScreen({
    super.key,
    required this.member,
    this.lectureSeule = false,
    this.carteSeule = false,
  });

  @override
  State<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends State<MemberDetailScreen> {
  late Member _member;
  late Future<Map<String, dynamic>> _completFuture;
  Future<Frequentation>? _frequentationFuture;

  @override
  void initState() {
    super.initState();
    _member = widget.member;
    if (!widget.carteSeule) {
      _completFuture = context.read<AppState>().api.getMembreComplet(
        widget.member.id,
      );
      if (!widget.lectureSeule) {
        _frequentationFuture = context.read<AppState>().api.getFrequentation(
          widget.member.id,
        );
      }
    }
  }

  void _refresh() {
    if (widget.carteSeule) return;
    setState(() {
      _completFuture = context.read<AppState>().api.getMembreComplet(
        widget.member.id,
      );
      if (!widget.lectureSeule) {
        _frequentationFuture = context.read<AppState>().api.getFrequentation(
          widget.member.id,
        );
      }
    });
  }

  Future<void> _reloadMember() async {
    try {
      final membre = await context.read<AppState>().api.getMember(
        widget.member.id,
      );
      if (mounted) setState(() => _member = membre);
    } catch (_) {}
  }

  Future<void> _modifier() async {
    final change = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => MemberFormScreen(member: _member)),
    );
    if (change == true && mounted) {
      await _reloadMember();
      _refresh();
    }
  }

  /// Lot 8 : corriger une erreur de fiche, motif obligatoire,
  /// avant après dans l'historique admin.
  Future<void> _corrigerErreur() async {
    final fait = await ouvrirCorrectionErreur(
      context,
      entite: EntiteCorrection.membre,
      id: _member.id,
      titre: 'Corriger le membre',
      champs: [
        ChampCorrection(
          cle: 'full_name',
          label: 'Nom',
          valeur: _member.fullName,
        ),
        ChampCorrection(
          cle: 'phone',
          label: 'Téléphone',
          valeur: _member.phone ?? '',
        ),
        ChampCorrection(
          cle: 'email',
          label: 'Courriel',
          valeur: _member.email ?? '',
        ),
        ChampCorrection(
          cle: 'birth_date',
          label: 'Date de naissance, AAAA-MM-JJ',
          valeur: _member.birthDate ?? '',
        ),
        ChampCorrection(
          cle: 'department',
          label: 'Département',
          valeur: _member.department ?? '',
        ),
        ChampCorrection(
          cle: 'fonction',
          label: 'Fonction',
          valeur: _member.fonction ?? '',
        ),
        ChampCorrection(
          cle: 'cell_group',
          label: 'Cellule',
          valeur: _member.cellGroup ?? '',
        ),
      ],
    );
    if (fait && mounted) {
      await _reloadMember();
      _refresh();
    }
  }

  /// Lot 8 : suppression avec motif et confirmation obligatoires.
  Future<void> _deleteMember() async {
    final fait = await ouvrirSuppressionCorrection(
      context,
      entite: EntiteCorrection.membre,
      id: _member.id,
      titre: 'Supprimer le membre',
      message:
          'Supprimer définitivement le membre « ${_member.fullName} » '
          '(${_member.matricule}) ? Son historique de correction reste '
          'visible par l’admin.',
    );
    if (fait && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _changerStatut() async {
    var statut = 'membre';
    final motifController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Changer de statut',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDropdown<String>(
          value: statut,
          label: 'Nouveau statut',
          options: const {
            'membre': 'Membre',
            'sympathisant': 'Sympathisant',
            'nouveau_converti': 'Nouveau converti',
            'en_formation': 'En formation',
            'suspendu': 'Suspendu',
            'parti': 'Parti',
            'ancien': 'Ancien',
          },
          onChanged: (v) => statut = v ?? 'membre',
        ),
        dialogTextField(controller: motifController, label: 'Motif'),
      ],
      isValid: () => true,
      onSave: () async {
        try {
          await context.read<AppState>().api.changerStatutMembre(
            _member.id,
            statut: statut,
            motif:
                motifController.text.trim().isEmpty
                    ? null
                    : motifController.text.trim(),
          );
          if (mounted) showSuccess(context, 'Statut mis à jour.');
          await _reloadMember();
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _ajouterBapteme() async {
    final dateController = TextEditingController();
    final lieuController = TextEditingController();
    final pasteurController = TextEditingController();
    final certificatController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Ajouter un baptême',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDateField(
          context: context,
          controller: dateController,
          label: 'Date du baptême',
        ),
        dialogTextField(controller: lieuController, label: 'Lieu'),
        dialogTextField(controller: pasteurController, label: 'Pasteur'),
        dialogTextField(
          controller: certificatController,
          label: 'N° de certificat',
        ),
      ],
      isValid: () => dateController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createBapteme(
            memberId: _member.id,
            dateBapteme: dateController.text.trim(),
            lieu:
                lieuController.text.trim().isEmpty
                    ? null
                    : lieuController.text.trim(),
            pasteur:
                pasteurController.text.trim().isEmpty
                    ? null
                    : pasteurController.text.trim(),
            certificatNumero:
                certificatController.text.trim().isEmpty
                    ? null
                    : certificatController.text.trim(),
          );
          if (mounted) showSuccess(context, 'Baptême enregistré.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _modifierDatesParcours() async {
    final conversionController = TextEditingController(
      text: _member.dateConversion ?? '',
    );
    final mariageController = TextEditingController(
      text: _member.dateMariage ?? '',
    );
    await showCreateDialog(
      context: context,
      title: 'Dates du parcours',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDateField(
          context: context,
          controller: conversionController,
          label: 'Date de conversion',
        ),
        dialogDateField(
          context: context,
          controller: mariageController,
          label: 'Date de mariage',
        ),
      ],
      isValid: () => true,
      onSave: () async {
        try {
          final maj = await context.read<AppState>().api.updateMember(
            _member.id,
            fullName: _member.fullName,
            phone: _member.phone,
            email: _member.email,
            birthDate: _member.birthDate,
            sexe: _member.sexe,
            department: _member.department,
            fonction: _member.fonction,
            poste: _member.poste,
            cellGroup: _member.cellGroup,
            status: _member.status,
            dateConversion:
                conversionController.text.trim().isEmpty
                    ? null
                    : conversionController.text.trim(),
            dateMariage:
                mariageController.text.trim().isEmpty
                    ? null
                    : mariageController.text.trim(),
          );
          if (mounted) {
            setState(() => _member = maj);
            showSuccess(context, 'Dates du parcours enregistrées.');
          }
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  /// Ajout à un département depuis la fiche, feuille de choix,
  /// un toucher. Les départements déjà portés ne sont pas proposés.
  Future<void> _ajouterDepartement(List<String> dejaPortes) async {
    final api = context.read<AppState>().api;
    List<Departement> reels;
    try {
      reels = await api.getDepartements();
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted) return;
    final vues =
        departementsFusionnes(
          reels,
        ).where((vue) => !dejaPortes.contains(vue.nom)).toList();
    final choisie = await montrerFeuilleEsc<DepartementVue>(
      context: context,
      titre: 'Ajouter à un département',
      builder: (sheetContext) {
        if (vues.isEmpty) {
          return const EtatVideMaquette(
            message: 'Ce membre est déjà dans tous les départements.',
          );
        }
        return ListeMaquette(
          bas: 0,
          enfants: [
            for (var i = 0; i < vues.length; i++)
              LigneMaquette(
                icone: 'users-round',
                titre: vues[i].nom,
                sousTitre: vues[i].pole,
                separateur: i < vues.length - 1,
                onTap: () => Navigator.of(sheetContext).pop(vues[i]),
              ),
          ],
        );
      },
    );
    if (choisie == null || !mounted) return;
    try {
      var departementId = choisie.id;
      if (departementId == null) {
        final cree = await api.createDepartement(
          nom: choisie.nom,
          description: 'Pôle : ${choisie.pole}',
        );
        departementId = cree.id;
      }
      await api.ajouterMembreDepartement(
        memberId: _member.id,
        departementId: departementId,
      );
      if (!mounted) return;
      showSuccess(context, '${_member.fullName} ajouté à ${choisie.nom}.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  String? _dateAffichee(String? iso) {
    if (iso == null) return null;
    return formatDate(DateTime.tryParse(iso));
  }

  Widget _kv(String libelle, String? valeur, {bool premier = false}) {
    final texte = (valeur ?? '').trim();
    final long = texte.length > 24 || libelle == 'Courriel' || libelle == 'Église';
    final bordure = premier
        ? null
        : const BoxDecoration(
            border: Border(top: BorderSide(color: PaletteEsc.ligne)),
          );
    if (long) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: bordure,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              texte,
              softWrap: true,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: bordure,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              texte,
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _carteInfos(List<({String libelle, String? valeur})> lignes) {
    final visibles =
        lignes
            .where((l) => (l.valeur ?? '').trim().isNotEmpty && l.valeur != '—')
            .toList();
    if (visibles.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < visibles.length; i++)
            _kv(visibles[i].libelle, visibles[i].valeur, premier: i == 0),
        ],
      ),
    );
  }

  Widget _avatarFiche() {
    final photo = _member.photoUrl?.trim() ?? '';
    Widget initiales() => Center(
      child: Text(
        initialesMembre(_member.fullName),
        maxLines: 1,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 23,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.bleu,
        ),
      ),
    );
    return Semantics(
      image: photo.isNotEmpty,
      label: photo.isNotEmpty ? 'Photo de ${_member.fullName}' : null,
      child: Container(
        width: 72,
        height: 72,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        clipBehavior: Clip.antiAlias,
        child:
            photo.isEmpty
                ? initiales()
                : Image.network(
                  photo,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => initiales(),
                ),
      ),
    );
  }

  Widget _teteFiche({required bool peutModifier}) {
    final fonction = _member.fonction?.trim() ?? '';
    final montrerFonction = fonction.isNotEmpty && fonction != 'Aucun';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _avatarFiche(),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Semantics(
                  button: peutModifier,
                  label: _member.fullName,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: peutModifier ? _modifier : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _member.fullName,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.18,
                              height: 1.25,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (montrerFonction)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      fonction,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        height: 1.3,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pastille(String libelle, {VoidCallback? onTap, bool action = false}) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (action) ...[
            const IconeLucide(
              nom: 'plus',
              taille: 18,
              couleur: PaletteEsc.bleu,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              libelle,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: action ? PaletteEsc.bleu : PaletteEsc.texte,
              ),
            ),
          ),
        ],
      ),
    );
    return Material(
      color: PaletteEsc.surface,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? contenu : InkWell(onTap: onTap, child: contenu),
    );
  }

  Widget _cartePastilles(List<String> noms, {Widget? action}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final nom in noms) _pastille(nom),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _carteQr(String qrData) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              border: Border.all(color: PaletteEsc.ligne),
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(data: qrData, size: 112),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Code QR',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _member.matricule,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final codeEglise = context.read<AppState>().church?.code;
    final qrData =
        codeEglise != null && codeEglise.isNotEmpty
            ? '$codeEglise:${_member.matricule}'
            : _member.matricule;
    if (widget.carteSeule) {
      return ColoredBox(
        color: PaletteEsc.surface,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: _carteVisuelle(qrData),
            ),
          ),
        ),
      );
    }
    // Fiche modifiable par l'admin de son église seulement.
    // Le membre corrige par son nom dans le Menu.
    // Isolation église côté serveur, church_id de session.
    final etat = context.watch<AppState>();
    final peutModifier =
        !widget.lectureSeule && !etat.lectureSeule && etat.isAdmin;
    final eglise = etat.church;
    final lieuEglise = (eglise?.commune ?? eglise?.city ?? '').trim();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        backgroundColor: PaletteEsc.blanc,
        foregroundColor: PaletteEsc.texte,
        title: const Text(
          'Fiche membre',
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.18,
            color: PaletteEsc.texte,
          ),
        ),
        actions: [
          if (peutModifier)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Container(
                  width: 44,
                  height: 44,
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
                onSelected: (choix) {
                  switch (choix) {
                    case choixCorrigerErreur:
                      _corrigerErreur();
                    case choixHistoriqueCorrection:
                      ouvrirHistoriqueCorrection(
                        context,
                        entite: EntiteCorrection.membre,
                        id: _member.id,
                        titre: 'Historique du membre',
                      );
                    case choixSupprimerErreur:
                      _deleteMember();
                    case 'statut':
                      _changerStatut();
                    case 'bapteme':
                      _ajouterBapteme();
                    case 'dates':
                      _modifierDatesParcours();
                  }
                },
                itemBuilder:
                    (context) => [
                      ...itemsCorrectionMenu(
                        admin: context.read<AppState>().isAdmin,
                      ),
                      const PopupMenuItem(
                        value: 'statut',
                        height: 44,
                        child: Text('Changer de statut'),
                      ),
                      const PopupMenuItem(
                        value: 'bapteme',
                        height: 44,
                        child: Text('Ajouter un baptême'),
                      ),
                      const PopupMenuItem(
                        value: 'dates',
                        height: 44,
                        child: Text('Modifier les dates du parcours'),
                      ),
                    ],
              ),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: peutModifier
          ? Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom,
              ),
              child: BoutonFlottantMaquette(
                tooltip: 'Modifier',
                icone: 'pencil',
                onPressed: _modifier,
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          _teteFiche(peutModifier: peutModifier),
          _carteQr(qrData),
          _carteInfos([
            (libelle: 'Poste', valeur: _member.poste),
            (libelle: 'Statut', valeur: _member.statutAffiche),
            (
              libelle: 'Anniversaire',
              valeur:
                  _member.birthDate == null
                      ? null
                      : _member.anniversaireAffiche,
            ),
            (libelle: 'Téléphone', valeur: _member.phone),
            (libelle: 'Courriel', valeur: _member.email),
            (libelle: 'Matricule', valeur: _member.matricule),
            (
              libelle: 'Église',
              valeur:
                  eglise == null
                      ? null
                      : lieuEglise.isEmpty
                      ? eglise.nomAffiche
                      : '${eglise.nomAffiche}, $lieuEglise',
            ),
            (
              libelle: 'Membre depuis',
              valeur:
                  _member.createdAt == null
                      ? null
                      : formatDate(_member.createdAt),
            ),
          ]),
          FutureBuilder<Map<String, dynamic>>(
            future: _completFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: AppLoading(),
                );
              }
              if (snapshot.hasError) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }
              final data = snapshot.data!;
              final statuts =
                  (data['historique_statuts'] as List? ?? const [])
                      .map(
                        (e) => MembreStatut.fromJson(e as Map<String, dynamic>),
                      )
                      .toList();
              final bapteme =
                  data['bapteme'] == null
                      ? null
                      : Bapteme.fromJson(
                        data['bapteme'] as Map<String, dynamic>,
                      );
              final departements =
                  (data['departements'] as List? ?? const [])
                      .map(
                        (e) => Departement.fromJson(e as Map<String, dynamic>),
                      )
                      .toList();
              final cellules =
                  (data['cellules'] as List? ?? const [])
                      .map((e) => Cellule.fromJson(e as Map<String, dynamic>))
                      .toList();
              final enfants =
                  (data['enfants'] as List? ?? const [])
                      .map(
                        (e) => LienParentEnfant.fromJson(
                          e as Map<String, dynamic>,
                        ),
                      )
                      .toList();
              final parents =
                  (data['parents'] as List? ?? const [])
                      .map(
                        (e) => LienParentEnfant.fromJson(
                          e as Map<String, dynamic>,
                        ),
                      )
                      .toList();
              final nomsDepartements =
                  <String>{
                      if ((_member.department ?? '').trim().isNotEmpty)
                        _member.department!.trim(),
                      for (final d in departements) d.nom,
                    }.toList()
                    ..sort();
              final parcours = <({String libelle, String? valeur})>[
                (
                  libelle: 'Conversion',
                  valeur: _dateAffichee(_member.dateConversion),
                ),
                (
                  libelle: 'Baptême',
                  valeur:
                      bapteme == null
                          ? null
                          : afficherDate(bapteme.dateBapteme),
                ),
                if (bapteme != null)
                  (
                    libelle: 'Lieu du baptême',
                    valeur: [
                      if ((bapteme.lieu ?? '').trim().isNotEmpty)
                        bapteme.lieu!.trim(),
                      if ((bapteme.pasteur ?? '').trim().isNotEmpty)
                        bapteme.pasteur!.trim(),
                      if (bapteme.certificatNumero != null)
                        'Certificat ${bapteme.certificatNumero}',
                    ].join(', '),
                  ),
                (
                  libelle: 'Mariage',
                  valeur: _dateAffichee(_member.dateMariage),
                ),
              ];
              final parcoursVisible = parcours.any(
                (l) => (l.valeur ?? '').trim().isNotEmpty && l.valeur != '—',
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TitreSectionMaquette(titre: 'Départements', haut: 8),
                  if (nomsDepartements.isEmpty && !peutModifier)
                    const EtatVideMaquette(message: 'Aucun département')
                  else
                    _cartePastilles(
                      nomsDepartements,
                      action:
                          peutModifier
                              ? _pastille(
                                'Ajouter à un département',
                                action: true,
                                onTap:
                                    () => _ajouterDepartement(nomsDepartements),
                              )
                              : null,
                    ),
                  const TitreSectionMaquette(titre: 'Cellules', haut: 8),
                  if (cellules.isEmpty)
                    const EtatVideMaquette(message: 'Aucune cellule')
                  else
                    _cartePastilles([
                      for (final cellule in cellules) cellule.nom,
                    ]),
                  if (parcoursVisible) ...[
                    const TitreSectionMaquette(titre: 'Parcours', haut: 8),
                    _carteInfos(parcours),
                  ],
                  if (statuts.isNotEmpty) ...[
                    const TitreSectionMaquette(
                      titre: 'Historique des statuts',
                      haut: 8,
                    ),
                    ListeMaquette(
                      enfants: [
                        for (var i = 0; i < statuts.length; i++)
                          LigneMaquette(
                            icone: 'refresh-cw',
                            titre: statuts[i].statutLabel,
                            sousTitre: [
                              if (statuts[i].ancienStatut != null)
                                'Depuis ${MembreStatut.labelForStatut(statuts[i].ancienStatut!)}',
                              if ((statuts[i].motif ?? '').trim().isNotEmpty)
                                statuts[i].motif!.trim(),
                              afficherDate(statuts[i].createdAt),
                            ].join(', '),
                            separateur: i < statuts.length - 1,
                          ),
                      ],
                    ),
                  ],
                  if (enfants.isNotEmpty || parents.isNotEmpty) ...[
                    const TitreSectionMaquette(
                      titre: 'Liens parent enfant',
                      haut: 8,
                    ),
                    ListeMaquette(
                      enfants: [
                        for (final lien in enfants)
                          LigneMaquette(
                            icone: 'baby',
                            titre: 'Enfant : ${lien.enfantMemberId}',
                            sousTitre:
                                'Lien : ${lien.lienLabel}, '
                                '${lien.statut == 'valide'
                                    ? 'Validé'
                                    : lien.statut == 'refuse'
                                    ? 'Refusé'
                                    : 'En attente'}',
                          ),
                        for (var i = 0; i < parents.length; i++)
                          LigneMaquette(
                            icone: 'user',
                            titre: 'Parent : ${parents[i].parentMemberId}',
                            sousTitre:
                                'Lien : ${parents[i].lienLabel}, '
                                '${parents[i].statut == 'valide'
                                    ? 'Validé'
                                    : parents[i].statut == 'refuse'
                                    ? 'Refusé'
                                    : 'En attente'}',
                            separateur: i < parents.length - 1,
                          ),
                      ],
                    ),
                  ],
                  if (peutModifier) _frequentation(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _carteVisuelle(String qrData) {
    if (widget.carteSeule) {
      return CarteMembreRectoVerso(member: _member, qrData: qrData);
    }
    return CarteMembreVisuelle(
      member: _member,
      qrData: qrData,
      avecStatut: true,
      couleurStatut: PaletteEsc.texteSecondaire,
    );
  }

  Widget _frequentation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreSectionMaquette(titre: 'Fréquentation', haut: 8),
        FutureBuilder<Frequentation>(
          future: _frequentationFuture,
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
            final frequentation = snapshot.data!;
            if (frequentation.items.isEmpty) {
              return const EtatVideMaquette(message: 'Aucune présence');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                  child: Text(
                    '${frequentation.presents} présents sur '
                    '${frequentation.total} pointages.',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
                ListeMaquette(
                  enfants: [
                    for (var i = 0; i < frequentation.items.length; i++)
                      LigneMaquette(
                        icone: 'calendar-check',
                        titre: frequentation.items[i].titre ?? 'Sans titre',
                        sousTitre: [
                          if (frequentation.items[i].dateEvenement != null)
                            afficherDate(frequentation.items[i].dateEvenement),
                          frequentation.items[i].type == 'culte'
                              ? 'Culte'
                              : 'Événement',
                          frequentation.items[i].statutLabel,
                        ].join(', '),
                        separateur: i < frequentation.items.length - 1,
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
