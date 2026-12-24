import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/maquette.dart';
import '../models/annexe.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/code_copiable_esc.dart';
import '../widgets/common_widgets.dart';

/// Annexe ouverte, composant neuf depuis la maquette.
/// Trois colonnes rangées, Tableau de bord, Finances, Membres.
/// Supervision mère, révocation fonctions seulement.
/// Aucune nomination, quotidien tutelle autonome.
class AnnexeDetailScreen extends StatefulWidget {
  final String annexeId;

  const AnnexeDetailScreen({super.key, required this.annexeId});

  @override
  State<AnnexeDetailScreen> createState() => _AnnexeDetailScreenState();
}

class _AnnexeDetailScreenState extends State<AnnexeDetailScreen> {
  late Future<AnnexeDetail> _detail;
  late Future<AnnexeFinances> _finances;
  late Future<AnnexeMembresPage> _membres;
  late Future<List<Map<String, dynamic>>> _revocations;
  int _entree = 0;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _detail = api.getAnnexeDetail(widget.annexeId);
    _finances = api.getAnnexeFinances(widget.annexeId);
    _membres = api.getAnnexeMembres(widget.annexeId);
    _revocations = api.getRevocationsFonctionsAnnexe(widget.annexeId);
  }

  Future<void> _releverFonctions(AnnexeMembre membre) async {
    final motif = TextEditingController();
    final confirmation = TextEditingController();
    var urgence = false;
    final valide = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: const Text('Relever de ses fonctions'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(membre.fullName),
                        const SizedBox(height: 8),
                        const Text(
                          'Effet immédiat. Notification, audit, contestation possibles.',
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Suspension urgence'),
                          value: urgence,
                          onChanged: (v) => setDialogState(() => urgence = v),
                        ),
                        TextField(
                          controller: motif,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Motif obligatoire',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: confirmation,
                          decoration: InputDecoration(
                            labelText:
                                urgence ? 'Saisir URGENCE' : 'Saisir RELEVER',
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Retour'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Confirmer'),
                    ),
                  ],
                ),
          ),
    );
    if (valide != true || !mounted) return;
    try {
      await context.read<AppState>().api.releverFonctionsTutelle(
        widget.annexeId,
        membre.id,
        motif: motif.text.trim(),
        mode: urgence ? 'urgence' : 'definitive',
        confirmation: confirmation.text.trim(),
      );
      if (!mounted) return;
      setState(_charger);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fonctions relevées, effet immédiat.')),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _deciderContestation(
    Map<String, dynamic> revocation,
    String decision,
  ) async {
    final motif = TextEditingController();
    final confirmation = TextEditingController();
    final valide = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              decision == 'annuler'
                  ? 'Annuler la révocation'
                  : 'Maintenir la révocation',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: motif,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Motif obligatoire',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmation,
                  decoration: const InputDecoration(
                    labelText: 'Saisir DECIDER',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Retour'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirmer'),
              ),
            ],
          ),
    );
    if (valide != true || !mounted) return;
    try {
      await context.read<AppState>().api.deciderContestationRevocation(
        widget.annexeId,
        '${revocation['id']}',
        decision: decision,
        motif: motif.text.trim(),
        confirmation: confirmation.text.trim(),
      );
      if (!mounted) return;
      setState(_charger);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Décision enregistrée et notifiée.')),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _historiqueRevocations() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _revocations,
      builder: (context, snapshot) {
        final lignes = snapshot.data ?? const [];
        if (lignes.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            MaquetteCarte(
              enfant: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Historique révocations',
                    style: MaquetteTokens.texte(
                      taille: 15,
                      poids: FontWeight.w700,
                    ),
                  ),
                  for (final r in lignes) ...[
                    const Divider(height: 18, color: MaquetteTokens.ligne),
                    Text(
                      '${r['membre_nom'] ?? ''} · ${r['statut'] ?? ''}',
                      style: MaquetteTokens.texte(
                        taille: 14,
                        poids: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${r['mode'] ?? ''} · ${r['motif'] ?? ''}',
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                    if (r['statut'] == 'contestee')
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  () => _deciderContestation(r, 'maintenir'),
                              child: const Text('Maintenir'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed:
                                  () => _deciderContestation(r, 'annuler'),
                              child: const Text('Annuler'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _kv(String libelle, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: MaquetteTokens.texte(
                taille: 14,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valeur,
              textAlign: TextAlign.right,
              style: MaquetteTokens.texte(taille: 14, poids: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _solde(AnnexeFinances f) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text(
            'Solde',
            style: MaquetteTokens.texte(
              taille: 15,
              poids: FontWeight.w700,
              couleur: MaquetteTokens.blanc,
            ),
          ),
          const Spacer(),
          Text(
            formatFcfa(f.soldeCaisseFcfa),
            style: MaquetteTokens.texte(
              taille: 17,
              poids: FontWeight.w800,
              couleur: MaquetteTokens.blanc,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String valeur, String libelle) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                valeur,
                maxLines: 1,
                style: MaquetteTokens.texte(
                  taille: 19,
                  poids: FontWeight.w800,
                  hauteur: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              libelle,
              textAlign: TextAlign.center,
              style: MaquetteTokens.texte(
                taille: 11.5,
                couleur: MaquetteTokens.gris,
                hauteur: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _sansFcfa(int montant) => formatFcfa(montant).replaceAll(' FCFA', '');

  Widget _tableau(AnnexeDetail d, AnnexeFinances f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _stat('${d.membresActifs}', 'Membres'),
            const SizedBox(width: 8),
            _stat(_sansFcfa(f.dimesFcfa), 'Dîmes, FCFA'),
            const SizedBox(width: 8),
            _stat(_sansFcfa(f.offrandesFcfa), 'Offrandes, FCFA'),
          ],
        ),
        const SizedBox(height: 12),
        _solde(f),
        MaquetteCarte(
          enfant: Column(
            children: [
              _kv('Commune ou ville', d.city ?? ''),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Devise', 'XOF, FCFA'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Cultes', '${d.cultes}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Présences', '${d.presences}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Accès', 'Supervision, révocation seulement'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        MaquetteCarte(
          enfant: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Projection et Direct',
                style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                context.read<AppState>().church?.organisation.estEglise ?? true
                    ? 'Supervision mère, lecture seule. Autonomie annexe intacte.'
                    : 'Supervision racine, lecture seule. Autonomie satellite intacte.',
                style: MaquetteTokens.texte(
                  taille: 13,
                  couleur: MaquetteTokens.gris,
                ),
              ),
              const SizedBox(height: 8),
              _kv('Demandes, 30 jours', '${d.projection.demandes}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('En attente', '${d.projection.enAttente}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Projetées', '${d.projection.projetees}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Directes', '${d.projection.directes}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Locales', '${d.projection.locales}'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv(
                'Sessions tablette actives',
                '${d.projection.sessionsActives}',
              ),
              if (d.projection.recentes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Récentes',
                  style: MaquetteTokens.texte(
                    taille: 14,
                    poids: FontWeight.w700,
                  ),
                ),
                for (final recente in d.projection.recentes.take(5))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recente.titre,
                          style: MaquetteTokens.texte(
                            taille: 14,
                            poids: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            recente.type,
                            recente.statut,
                            recente.transport,
                            if (recente.direct) 'direct',
                            if (recente.envoyeurNom.isNotEmpty)
                              recente.envoyeurNom,
                          ].join(' · '),
                          style: MaquetteTokens.texte(
                            taille: 12.5,
                            couleur: MaquetteTokens.gris,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        CodeCopiableEsc(
          libelle:
              context
                  .read<AppState>()
                  .church
                  ?.organisation
                  .libelleCodeSatellite ??
              'Code de l’annexe',
          code: d.code,
          textePartage:
              '${context.read<AppState>().church?.organisation.libelleCodeSatellite ?? 'Code de l’annexe'} ${d.name} : ${d.code}',
        ),
      ],
    );
  }

  Widget _financesVue(AnnexeFinances f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MaquetteCarte(
          enfant: Column(
            children: [
              _kv('Dîmes', formatFcfa(f.dimesFcfa)),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Offrandes', formatFcfa(f.offrandesFcfa)),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv(
                'Contributions confirmées',
                formatFcfa(f.totalContributionsConfirmeesFcfa),
              ),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Dépenses', formatFcfa(f.totalDepensesFcfa)),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Devise', 'XOF, FCFA'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _solde(f),
      ],
    );
  }

  Widget _membresVue(AnnexeDetail d, AnnexeMembresPage page) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MaquetteCarte(
          enfant: Column(
            children: [
              _kv('Total', '${d.membresActifs} membres'),
              const Divider(height: 1, color: MaquetteTokens.ligne),
              _kv('Accès', 'Supervision, révocation seulement'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (page.membres.isEmpty)
          Text(
            'Aucun membre affiché.',
            style: MaquetteTokens.texte(
              taille: 14,
              couleur: MaquetteTokens.gris,
            ),
          ),
        if (page.membres.isNotEmpty)
          MaquetteCarte(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            enfant: Column(
              children: [
                for (var i = 0; i < page.membres.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, color: MaquetteTokens.ligne),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: MaquetteAvatar(nom: page.membres[i].fullName),
                    title: MaquetteNomUneLigne(
                      texte: page.membres[i].fullName,
                      style: MaquetteTokens.texte(
                        taille: 15,
                        poids: FontWeight.w600,
                      ),
                    ),
                    subtitle:
                        (page.membres[i].fonction ?? '').isEmpty
                            ? null
                            : Text(
                              page.membres[i].fonction!,
                              style: MaquetteTokens.texte(
                                taille: 13,
                                couleur: MaquetteTokens.gris,
                              ),
                            ),
                    trailing:
                        ((page.membres[i].fonction ?? '').isNotEmpty ||
                                (page.membres[i].roleAcces != null &&
                                    page.membres[i].roleAcces != 'membre'))
                            ? IconButton(
                              tooltip: 'Relever de ses fonctions',
                              icon: const IconeLucide(
                                nom: 'x',
                                taille: 21,
                                couleur: PaletteEsc.rouge,
                              ),
                              onPressed:
                                  () => _releverFonctions(page.membres[i]),
                            )
                            : null,
                  ),
                ],
              ],
            ),
          ),
        _historiqueRevocations(),
      ],
    );
  }

  Widget _colonne(int index, String icone, String libelle, String chiffre) {
    final actif = _entree == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: actif,
        label: '$libelle, $chiffre',
        child: Material(
          color: actif ? MaquetteTokens.bleu : MaquetteTokens.surface,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _entree = index),
            child: Container(
              constraints: const BoxConstraints(minHeight: 112),
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color:
                          actif
                              ? MaquetteTokens.blanc.withValues(alpha: 0.20)
                              : MaquetteTokens.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: icone,
                        taille: 22,
                        couleur:
                            actif ? MaquetteTokens.blanc : MaquetteTokens.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 33),
                    child: Text(
                      libelle,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: MaquetteTokens.texte(
                        taille: 13.5,
                        poids: FontWeight.w700,
                        couleur:
                            actif ? MaquetteTokens.blanc : MaquetteTokens.encre,
                        hauteur: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    chiffre,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: MaquetteTokens.texte(
                      taille: 12.5,
                      poids: FontWeight.w700,
                      couleur:
                          actif
                              ? MaquetteTokens.blanc.withValues(alpha: 0.92)
                              : MaquetteTokens.gris,
                      hauteur: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: MaquetteTokens.blanc,
        body: Column(
          children: [
            MaquetteBarreRetour(
              titre:
                  context
                      .read<AppState>()
                      .church
                      ?.organisation
                      .libelleSatellite ??
                  'Annexe',
              onRetour: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: FutureBuilder(
                future: Future.wait([_detail, _finances, _membres]),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: MaquetteTokens.bleu,
                      ),
                    );
                  }
                  if (snapshot.hasError || snapshot.data == null) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: AppError(
                        message: snapshot.error.toString(),
                        onRetry: () => setState(_charger),
                      ),
                    );
                  }
                  final d = snapshot.data![0] as AnnexeDetail;
                  final f = snapshot.data![1] as AnnexeFinances;
                  final page = snapshot.data![2] as AnnexeMembresPage;
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  const MaquetteLogo(taille: 40),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          d.name,
                                          style: MaquetteTokens.texte(
                                            taille: 15.5,
                                            poids: FontWeight.w700,
                                            hauteur: 1.3,
                                          ),
                                        ),
                                        Text(
                                          [
                                            if ((d.city ?? '').isNotEmpty)
                                              d.city!,
                                            d.code,
                                          ].join(' · '),
                                          style: MaquetteTokens.texte(
                                            taille: 12.5,
                                            couleur: MaquetteTokens.gris,
                                            hauteur: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MaquetteTokens.surface,
                                      borderRadius: BorderRadius.circular(999),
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
                                          maxLines: 1,
                                          style: MaquetteTokens.texte(
                                            taille: 11.5,
                                            poids: FontWeight.w700,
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
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _colonne(
                                  0,
                                  'layout-dashboard',
                                  'Tableau de bord',
                                  d.city ?? d.code,
                                ),
                                const SizedBox(width: 8),
                                _colonne(
                                  1,
                                  'wallet',
                                  'Finances',
                                  formatFcfa(f.soldeCaisseFcfa),
                                ),
                                const SizedBox(width: 8),
                                _colonne(
                                  2,
                                  'users',
                                  'Membres',
                                  '${d.membresActifs} membres',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            14,
                            4,
                            14,
                            24 + MediaQuery.of(context).padding.bottom,
                          ),
                          children: [
                            if (_entree == 0)
                              _tableau(d, f)
                            else if (_entree == 1)
                              _financesVue(f)
                            else
                              _membresVue(d, page),
                          ],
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
