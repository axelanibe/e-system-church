import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/maquette.dart';
import '../models/annexe.dart';
import '../models/code_tutelle.dart';
import '../models/rattachement.dart';
import '../state/app_state.dart';
import '../widgets/code_copiable_esc.dart';
import '../widgets/common_widgets.dart';
import 'annexe_detail_screen.dart';
import 'tree_screen.dart';

/// Mes annexes, composant neuf depuis la maquette.
/// Demandes de rattachement en attente, Accepter, Refuser.
/// Liste des annexes. Bouton Nouvelle annexe fixe visible.
class AnnexesScreen extends StatefulWidget {
  const AnnexesScreen({super.key});

  @override
  State<AnnexesScreen> createState() => _AnnexesScreenState();
}

class _AnnexesScreenState extends State<AnnexesScreen> {
  late Future<List<Annexe>> _annexes;
  late Future<RattachementsResult> _demandes;
  late Future<List<CodeTutelle>> _codesTutelle;
  bool _traitement = false;
  bool _codeEnCours = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final state = context.read<AppState>();
    if (state.church?.peutAvoirAnnexes == false) {
      _annexes = Future.value(const []);
      _demandes = Future.value(
        const RattachementsResult(recues: [], emises: []),
      );
      _codesTutelle = Future.value(const []);
      return;
    }
    final api = state.api;
    _annexes = api.getAnnexes();
    _demandes = api.getRattachements();
    _codesTutelle = api.getCodesTutelle();
  }

  Future<void> _decider(Rattachement demande, bool accepter) async {
    setState(() => _traitement = true);
    try {
      await context.read<AppState>().api.decideRattachement(
        demande.id,
        accept: accepter,
      );
      if (!mounted) return;
      if (accepter) {
        try {
          await context.read<AppState>().refreshMe();
        } catch (_) {}
        if (!mounted) return;
      }
      setState(_charger);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _traitement = false);
    }
  }

  Future<void> _creer() async {
    final creee = await demanderCreationAnnexe(context);
    if (creee && mounted) {
      try {
        await context.read<AppState>().refreshMe();
      } catch (_) {}
      if (mounted) setState(_charger);
    }
  }

  Future<void> _genererCodeTutelle() async {
    setState(() => _codeEnCours = true);
    try {
      final code = await context.read<AppState>().api.createCodeTutelle();
      if (!mounted) return;
      setState(() {
        _codesTutelle = context.read<AppState>().api.getCodesTutelle();
      });
      showSuccess(context, 'Code de tutelle créé : ${code.code}');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _codeEnCours = false);
    }
  }

  Future<void> _annulerCodeTutelle(CodeTutelle code) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text(
              'Annuler ce code ?',
              style: TextStyle(fontSize: 17),
            ),
            content: Text('${code.code} ne pourra plus être utilisé.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Garder', style: TextStyle(fontSize: 16)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text(
                  'Annuler le code',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await context.read<AppState>().api.annulerCodeTutelle(code.id);
      if (!mounted) return;
      setState(() {
        _codesTutelle = context.read<AppState>().api.getCodesTutelle();
      });
      showSuccess(context, 'Code annulé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Code de tutelle à usage unique, copiable et partageable.
  /// À donner à une église qui veut se rattacher à la mère.
  /// La mère valide ensuite la demande, le code seul ne rattache pas.
  Widget _sectionCodeTutelle() {
    final organisation = context.read<AppState>().church?.organisation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                'Code de tutelle',
                style: MaquetteTokens.texte(
                  taille: 16.5,
                  poids: FontWeight.w700,
                ),
              ),
            ),
            Material(
              color: MaquetteTokens.surface,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _codeEnCours ? null : _genererCodeTutelle,
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const IconeLucide(
                          nom: 'plus',
                          taille: 18,
                          couleur: MaquetteTokens.bleu,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Générer un code',
                          maxLines: 1,
                          style: MaquetteTokens.texte(
                            taille: 14,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.bleu,
                            hauteur: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          organisation?.estEglise ?? true
              ? 'Usage unique. À donner à une église qui veut se rattacher.'
              : 'Usage unique. À donner à un satellite qui veut se rattacher.',
          style: MaquetteTokens.texte(taille: 13, couleur: MaquetteTokens.gris),
        ),
        FutureBuilder<List<CodeTutelle>>(
          future: _codesTutelle,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: AppLoading(),
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Codes de tutelle indisponibles.',
                  style: MaquetteTokens.texte(
                    taille: 14,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
              );
            }
            final actifs =
                (snapshot.data ?? const <CodeTutelle>[])
                    .where((c) => c.estActif)
                    .toList();
            if (actifs.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Aucun code actif.',
                  style: MaquetteTokens.texte(
                    taille: 14,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final code in actifs) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: MaquetteTokens.blanc,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CodeCopiableEsc(
                          libelle: 'Code de tutelle actif',
                          code: code.code,
                          textePartage:
                              'Code de tutelle e-System Church : ${code.code}',
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => _annulerCodeTutelle(code),
                            child: const Text('Annuler ce code'),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _demande(Rattachement demande) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const MaquetteLogo(taille: 40),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      demande.egliseNom,
                      style: MaquetteTokens.texte(
                        taille: 15.5,
                        poids: FontWeight.w700,
                        hauteur: 1.3,
                      ),
                    ),
                    Text(
                      [
                        if ((demande.egliseVille ?? '').isNotEmpty)
                          demande.egliseVille!,
                        demande.egliseCode,
                        '${demande.membres} membres',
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
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed:
                        _traitement ? null : () => _decider(demande, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MaquetteTokens.bleu,
                      side: const BorderSide(color: MaquetteTokens.ligne),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: Text(
                      'Refuser',
                      style: MaquetteTokens.texte(
                        taille: 15,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.bleu,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed:
                        _traitement ? null : () => _decider(demande, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: MaquetteTokens.bleu,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: Text(
                      'Accepter',
                      style: MaquetteTokens.texte(
                        taille: 15,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.blanc,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ligne(Annexe annexe) {
    return Material(
      color: MaquetteTokens.blanc,
      child: InkWell(
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AnnexeDetailScreen(annexeId: annexe.egliseId),
              ),
            ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const MaquetteLogo(taille: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      annexe.egliseNom,
                      style: MaquetteTokens.texte(
                        taille: 15.5,
                        poids: FontWeight.w600,
                        hauteur: 1.28,
                      ),
                    ),
                    Text(
                      [
                        if ((annexe.egliseVille ?? '').isNotEmpty)
                          annexe.egliseVille!,
                        annexe.egliseCode,
                        '${annexe.membresActifs} membres',
                      ].join(', '),
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.gris,
                        hauteur: 1.28,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final organisation = context.watch<AppState>().church?.organisation;
    if (context.watch<AppState>().church?.peutAvoirAnnexes == false) {
      return Theme(
        data: AppTheme.themeAdmin(Theme.of(context)),
        child: Scaffold(
          backgroundColor: MaquetteTokens.surface,
          body: Column(
            children: [
              MaquetteBarreRetour(
                titre: organisation?.libelleSatellites ?? 'Mes annexes',
                onRetour: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      organisation?.estEglise ?? true
                          ? 'Église sous tutelle autonome. Aucune annexe sous elle.'
                          : 'Satellite autonome. Aucun satellite sous lui.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: MaquetteTokens.surface,
        body: Stack(
          children: [
            Column(
              children: [
                MaquetteBarreRetour(
                  titre: organisation?.libelleSatellites ?? 'Mes annexes',
                  onRetour: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: FutureBuilder(
                    future: Future.wait([_annexes, _demandes]),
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
                      final annexes = snapshot.data![0] as List<Annexe>;
                      final resultat = snapshot.data![1] as RattachementsResult;
                      final demandes =
                          resultat.recues
                              .where((d) => d.status == 'en_attente')
                              .toList();
                      return ListView(
                        padding: EdgeInsets.fromLTRB(
                          14,
                          14,
                          14,
                          96 + MediaQuery.of(context).padding.bottom,
                        ),
                        children: [
                          if (demandes.isNotEmpty) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Demandes de rattachement',
                                    style: MaquetteTokens.texte(
                                      taille: 16.5,
                                      poids: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                MaquettePastille(valeur: demandes.length),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ...demandes.map(_demande),
                            Text(
                              organisation?.libelleSatellites ?? 'Mes annexes',
                              style: MaquetteTokens.texte(
                                taille: 16.5,
                                poids: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (annexes.isNotEmpty)
                            Container(
                              decoration: BoxDecoration(
                                color: MaquetteTokens.blanc,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (var i = 0; i < annexes.length; i++) ...[
                                    if (i > 0)
                                      const Divider(
                                        height: 1,
                                        color: MaquetteTokens.ligne,
                                      ),
                                    _ligne(annexes[i]),
                                  ],
                                ],
                              ),
                            ),
                          if (annexes.isEmpty && demandes.isEmpty)
                            Text(
                              organisation?.libelleAucunSatellite ??
                              'Aucune annexe.',
                              style: MaquetteTokens.texte(
                                taille: 14,
                                couleur: MaquetteTokens.gris,
                              ),
                            ),
                          _sectionCodeTutelle(),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
            Positioned(
              right: 15,
              bottom: 18 + MediaQuery.of(context).padding.bottom,
              child: Material(
                color: MaquetteTokens.bleu,
                borderRadius: BorderRadius.circular(999),
                elevation: 6,
                shadowColor: MaquetteTokens.bleu.withValues(alpha: 0.34),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _creer,
                  child: SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const IconeLucide(
                            nom: 'plus',
                            taille: 22,
                            couleur: MaquetteTokens.blanc,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            organisation?.libelleNouveauSatellite ??
                            'Nouvelle annexe',
                            maxLines: 1,
                            style: MaquetteTokens.texte(
                              taille: 15,
                              poids: FontWeight.w700,
                              couleur: MaquetteTokens.blanc,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
