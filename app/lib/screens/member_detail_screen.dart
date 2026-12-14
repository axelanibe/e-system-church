import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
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
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'member_form_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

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
          return const EtatVideEsc(
            message: 'Ce membre est déjà dans tous les départements.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final vue in vues)
              LignePlateEsc(
                icone: 'users-round',
                titre: vue.nom,
                sousTitre: vue.pole,
                onTap: () => Navigator.of(sheetContext).pop(vue),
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

  Widget _ligneInfo(String libelle, String? valeur) {
    final texte = (valeur ?? '').trim();
    return LignePlateEsc(
      titre: libelle,
      sousTitre: texte.isEmpty ? 'Non renseigné' : texte,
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
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _carteVisuelle(qrData),
          ),
        ),
      );
    }
    // Fiche modifiable par l'admin de son église seulement.
    // Le membre modifie son profil personnel dans ses réglages.
    // Isolation église côté serveur, church_id de session.
    final etat = context.watch<AppState>();
    final peutModifier =
        !widget.lectureSeule && !etat.lectureSeule && etat.isAdmin;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        actions: [
          if (peutModifier) ...[
            BoutonRondGris(
              icone: 'pencil',
              tooltip: 'Modifier',
              onPressed: _modifier,
            ),
            const SizedBox(width: 6),
          ],
          if (peutModifier)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                icon: const IgnorePointer(
                  child: BoutonPointsSecondaire(onPressed: null),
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: [
          Column(
            children: [
              AvatarMembreEsc(membre: _member, rayon: 40),
              const SizedBox(height: 10),
              NomUneLigne(
                texte: _member.fullName,
                alignment: Alignment.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  _member.fonctionAffichee,
                  _member.statutAffiche,
                  _member.matricule,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LignePlateEsc(
            icone: 'id-card',
            titre: 'Membre',
            sousTitre: 'Voir la carte et son code QR',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder:
                      (_) => Scaffold(
                        backgroundColor: PaletteEsc.blanc,
                        appBar: const AppBarMaquette(title: Text('Membre')),
                        body: MemberDetailScreen(
                          member: _member,
                          lectureSeule: true,
                          carteSeule: true,
                        ),
                      ),
                ),
              );
            },
          ),
          const TitreSectionEsc(titre: 'Informations'),
          _ligneInfo('Matricule', _member.matricule),
          _ligneInfo('Téléphone', _member.phone),
          _ligneInfo('E-mail', _member.email),
          _ligneInfo('Anniversaire', _member.anniversaireAffiche),
          _ligneInfo('Fonction', _member.fonctionAffichee),
          _ligneInfo('Poste', _member.poste),
          _ligneInfo('Cellule', _member.cellGroup),
          _ligneInfo('Membre depuis', formatDate(_member.createdAt)),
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
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TitreSectionEsc(titre: 'Départements'),
                  if (nomsDepartements.isEmpty)
                    const EtatVideEsc(
                      message: 'Ce membre n’appartient à aucun département.',
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final nom in nomsDepartements)
                          PastilleEsc(libelle: nom),
                      ],
                    ),
                  if (peutModifier) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PastilleEsc(
                        libelle: 'Ajouter à un département',
                        onTap: () => _ajouterDepartement(nomsDepartements),
                      ),
                    ),
                  ],
                  const TitreSectionEsc(titre: 'Cellules'),
                  if (cellules.isEmpty)
                    const EtatVideEsc(
                      message: 'Ce membre n’appartient à aucune cellule.',
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cellule in cellules)
                          PastilleEsc(libelle: cellule.nom),
                      ],
                    ),
                  const TitreSectionEsc(titre: 'Parcours'),
                  _ligneInfo(
                    'Conversion',
                    _dateAffichee(_member.dateConversion),
                  ),
                  _ligneInfo(
                    'Baptême',
                    bapteme == null ? null : afficherDate(bapteme.dateBapteme),
                  ),
                  if (bapteme != null)
                    _ligneInfo(
                      'Lieu du baptême',
                      '${bapteme.lieu ?? '—'} · ${bapteme.pasteur ?? '—'}'
                          '${bapteme.certificatNumero != null ? ' · Certificat ${bapteme.certificatNumero}' : ''}',
                    ),
                  _ligneInfo('Mariage', _dateAffichee(_member.dateMariage)),
                  const TitreSectionEsc(titre: 'Historique des statuts'),
                  if (statuts.isEmpty)
                    const EtatVideEsc(
                      message: 'Aucun changement de statut enregistré.',
                    )
                  else
                    for (final statut in statuts)
                      LignePlateEsc(
                        icone: 'refresh-cw',
                        titre: statut.statutLabel,
                        sousTitre: [
                          if (statut.ancienStatut != null)
                            'Depuis ${MembreStatut.labelForStatut(statut.ancienStatut!)}',
                          if ((statut.motif ?? '').trim().isNotEmpty)
                            statut.motif!.trim(),
                          afficherDate(statut.createdAt),
                        ].join(' · '),
                      ),
                  const TitreSectionEsc(titre: 'Liens parent enfant'),
                  if (enfants.isEmpty && parents.isEmpty)
                    const EtatVideEsc(
                      message: 'Aucun lien parent enfant enregistré.',
                    )
                  else ...[
                    for (final lien in enfants)
                      LignePlateEsc(
                        icone: 'baby',
                        titre: 'Enfant : ${lien.enfantMemberId}',
                        sousTitre:
                            'Lien : ${lien.lienLabel} · '
                            '${lien.statut == 'valide'
                                ? 'Validé'
                                : lien.statut == 'refuse'
                                ? 'Refusé'
                                : 'En attente'}',
                      ),
                    for (final lien in parents)
                      LignePlateEsc(
                        icone: 'user',
                        titre: 'Parent : ${lien.parentMemberId}',
                        sousTitre:
                            'Lien : ${lien.lienLabel} · '
                            '${lien.statut == 'valide'
                                ? 'Validé'
                                : lien.statut == 'refuse'
                                ? 'Refusé'
                                : 'En attente'}',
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
    return CarteMembreVisuelle(
      member: _member,
      qrData: qrData,
      avecStatut: !widget.carteSeule,
      couleurStatut: PaletteEsc.texteSecondaire,
    );
  }

  Widget _frequentation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreSectionEsc(titre: 'Fréquentation'),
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
              return const EtatVideEsc(message: 'Aucune présence enregistrée.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${frequentation.presents} présents sur '
                  '${frequentation.total} pointages.',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 8),
                for (final presence in frequentation.items)
                  LignePlateEsc(
                    icone: 'calendar-check',
                    titre: presence.titre ?? 'Sans titre',
                    sousTitre: [
                      presence.dateEvenement == null
                          ? '—'
                          : afficherDate(presence.dateEvenement),
                      presence.type == 'culte' ? 'Culte' : 'Événement',
                      presence.statutLabel,
                    ].join(' · '),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
