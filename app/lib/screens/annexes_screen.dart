import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../config/icones_lucide.dart';

import 'package:provider/provider.dart';

import '../models/annexe.dart';
import '../models/code_tutelle.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import 'rattachements_screen.dart';
import 'transferts_screen.dart';
import 'tree_screen.dart';
import 'alertes_mere_screen.dart';
import 'annexe_detail_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mes annexes : les églises sous tutelle de mon église mère, avec leurs
/// chiffres. La mère voit directement ce qui s'y passe, sans changer
/// d'église. Recherche par nom, code ou ville.
class AnnexesScreen extends StatefulWidget {
  const AnnexesScreen({super.key});

  @override
  State<AnnexesScreen> createState() => _AnnexesScreenState();
}

class _AnnexesScreenState extends State<AnnexesScreen> {
  final _recherche = TextEditingController();
  Timer? _debounce;
  List<Annexe> _annexes = [];
  bool _loading = true;
  String? _error;
  // Clé de l’arbre : après une création d’annexe, une nouvelle clé
  // force ArbreReseau à recharger son réseau.
  Key _arbreKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _load({String? q}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<AppState>().api.getAnnexes(q: q);
      if (!mounted) return;
      setState(() {
        _annexes = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Recherche en direct, comme sur Membres : temporisation de 400 ms
  /// puis appel serveur avec la recherche.
  void _onRechercheChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => _load(q: value.trim()),
    );
  }

  /// Création d’une annexe par le bouton flottant étiqueté : le même flux que
  /// le gros bouton retirait (tree_screen, demanderCreationAnnexe).
  /// Après création, la liste des annexes et l’arbre se rechargent.
  Future<void> _creerAnnexe() async {
    final creee = await demanderCreationAnnexe(context);
    if (creee && mounted) {
      _load(q: _recherche.text.trim());
      setState(() => _arbreKey = UniqueKey());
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
        appBar: const AppBarMaquette(title: Text('Mes annexes')),
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: () async => _load(q: _recherche.text.trim()),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  14,
                  14,
                  14,
                  162 + MediaQuery.of(context).padding.bottom,
                ),
                children: [
                  TextField(
                    controller: _recherche,
                    decoration: InputDecoration(
                      hintText: 'Rechercher une annexe',
                      hintStyle: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        color: PaletteEsc.texteSecondaire,
                      ),
                      filled: true,
                      fillColor: PaletteEsc.surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      // Conteneur fixe 48 px (correction web27) : le
                      // préfixe impose 48 px minimum à son enfant, ce qui
                      // gonflait la loupe à 48 px. Le conteneur recentre
                      // le SVG à 16 px.
                      prefixIcon: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: IconeLucide(nom: 'search', taille: 16),
                        ),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: PaletteEsc.bleu),
                      ),
                    ),
                    onChanged: _onRechercheChanged,
                    onSubmitted: (value) {
                      _debounce?.cancel();
                      _load(q: value.trim());
                    },
                  ),
                  const SizedBox(height: 16),
                  // Une seule carte « Mon réseau » (maquette, vue Réseau,
                  // 6 déc. 2026) : arbre, lignes d’annexes, code de
                  // tutelle, transfert compact, rattachements et alertes.
                  // Le bandeau doré (doublon du sous-titre de l’en-tête)
                  // et la carte « Annexes » séparée ont disparu.
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _EnTeteMonReseau(),
                          const SizedBox(height: 12),
                          ArbreReseau(key: _arbreKey),
                          const SizedBox(height: 12),
                          if (_loading)
                            const AppLoading()
                          else if (_error != null)
                            AppError(
                              message: _error!,
                              onRetry: () => _load(q: _recherche.text.trim()),
                            )
                          else if (_annexes.isEmpty)
                            // Carte vide retirée (correction web27) : quand il n'y
                            // a pas d'annexe, rien ne s'affiche au milieu. Pour
                            // une recherche sans résultat, une simple ligne de
                            // texte suffit, pas une carte.
                            if (_recherche.text.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  'Aucune annexe ne correspond à « ${_recherche.text.trim()} ».',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              )
                            else
                              const SizedBox.shrink()
                          else
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    border: Border.all(color: PaletteEsc.ligne),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: [
                                      for (
                                        var i = 0;
                                        i < _annexes.length;
                                        i++
                                      ) ...[
                                        if (i > 0)
                                          const Divider(
                                            height: 1,
                                            color: PaletteEsc.ligne,
                                          ),
                                        _ligneAnnexe(_annexes[i]),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Total du réseau : ${pluriel(_totalMembres, 'membre')} · ${formatFcfa(_totalFcfa)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PaletteAdmin.texteAttenue,
                                  ),
                                ),
                              ],
                            ),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          const _TransfertCompact(),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          // Demandes de rattachement et alertes des annexes ne
                          // sont joignables nulle part ailleurs (ni tiroir, ni
                          // Services, ni tableau de bord qui n’en montre qu’un
                          // compteur) : elles restent, en lignes compactes dans
                          // cette même carte, sans jamais disparaître.
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.group_add_outlined),
                            title: const Text(
                              'Demandes de rattachement',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const RattachementsScreen(),
                                ),
                              );
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.warning_amber_outlined),
                            title: const Text(
                              'Alertes des annexes',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AlertesMereScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 15,
              bottom: 92 + MediaQuery.of(context).padding.bottom,
              child: Material(
                color: PaletteEsc.bleu,
                borderRadius: BorderRadius.circular(999),
                elevation: 6,
                shadowColor: PaletteEsc.bleu.withValues(alpha: 0.34),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _creerAnnexe,
                  child: const SizedBox(
                    height: 52,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconeLucide(
                            nom: 'plus',
                            taille: 22,
                            couleur: PaletteEsc.blanc,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Nouvelle annexe',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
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
          ],
        ),
      ),
    );
  }

  int get _totalMembres =>
      _annexes.fold(0, (total, a) => total + a.membresActifs);
  int get _totalFcfa => _annexes.fold(0, (total, a) => total + a.totalFcfa);

  /// Ligne annexe, proportions maquette. Logo 40, nom entier,
  /// ville, code et membres dessous, touche entière vers le
  /// détail en trois colonnes, lecture seule.
  Widget _ligneAnnexe(Annexe a) {
    final mots = a.egliseNom.trim().split(RegExp(r'\s+'))
      ..removeWhere((m) => m.isEmpty);
    final initiales =
        mots.isEmpty ? '?' : mots.take(2).map((m) => m[0].toUpperCase()).join();
    final sousTitre = [
      if ((a.egliseVille ?? '').trim().isNotEmpty) a.egliseVille!.trim(),
      a.egliseCode,
      '${a.membresActifs} membres',
    ].join(', ');
    return Material(
      color: PaletteEsc.blanc,
      child: InkWell(
        onTap: () async {
          final supprimee = await Navigator.of(context).push(
            MaterialPageRoute<bool>(
              builder: (_) => AnnexeDetailScreen(annexeId: a.egliseId),
            ),
          );
          if (supprimee == true && mounted) {
            showSuccess(context, 'Annexe supprimée.');
            _load(q: _recherche.text.trim());
          }
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: PaletteEsc.bleuPale,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      initiales,
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.egliseNom,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texte,
                        height: 1.28,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      sousTitre,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                        height: 1.28,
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
}

/// En-tête de la carte Mon réseau (maquette, vue Réseau, 6 déc.
/// 2026) : titre à gauche, code de tutelle à droite (libellé, valeur
/// mono gras violet, Copier et Régénérer en petites icônes 28 px).
/// La ligne séparée a disparu. Réutilise l'API de codes de tutelle
/// existante (`GET /codes-tutelle`, création puis annulation de
/// l'ancien), garde la confirmation avant régénération et le message
/// de succès.
class _EnTeteMonReseau extends StatefulWidget {
  const _EnTeteMonReseau();

  @override
  State<_EnTeteMonReseau> createState() => _EnTeteMonReseauState();
}

class _EnTeteMonReseauState extends State<_EnTeteMonReseau> {
  late Future<List<CodeTutelle>> _future;
  bool _traitement = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getCodesTutelle();
  }

  void _refresh() =>
      setState(() => _future = context.read<AppState>().api.getCodesTutelle());

  Future<void> _regenerer(CodeTutelle? actif) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text(
              'Régénérer le code ?',
              style: TextStyle(fontSize: 17),
            ),
            content: const Text(
              'Ce code sert aux demandes de rattachement des annexes. '
              'Le régénérer arrête immédiatement l’ancien code.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Annuler', style: TextStyle(fontSize: 13.5)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(
                  'Régénérer le code',
                  style: TextStyle(fontSize: 13.5),
                ),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _traitement = true);
    try {
      final api = context.read<AppState>().api;
      if (actif != null) await api.annulerCodeTutelle(actif.id);
      final code = await api.createCodeTutelle();
      if (!mounted) return;
      showSuccess(
        context,
        'Nouveau code ${code.code} créé. Donnez-le à l’église à rattacher.',
      );
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _traitement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Seule une église mère génère un code : une annexe ne peut pas
    // avoir d'annexe (règle du 11/11/2026).
    final estMere = context.watch<AppState>().church?.isMere ?? false;
    return FutureBuilder<List<CodeTutelle>>(
      future: _future,
      builder: (context, snapshot) {
        // La ligne de droite (libellé + valeur + icônes) ne tient
        // pas sur un téléphone étroit : le libellé disparaît sous
        // 340 px de largeur d’en-tête, la valeur et les icônes
        // restent, le libellé complet reste dans les infobulles.
        Widget ligneFin(bool avecLibelle) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          if (snapshot.hasError) {
            return _icone28(
              icone: 'refresh-cw',
              info: 'Réessayer',
              onPressed: _refresh,
            );
          }
          final codes = snapshot.data ?? const <CodeTutelle>[];
          final actif = codes.where((c) => c.estActif).firstOrNull;
          return Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (avecLibelle) ...[
                const Text(
                  'Code de tutelle',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: PaletteAdmin.texteAttenue,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  actif?.code ?? 'Aucun code généré pour l’instant',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: PaletteAdmin.violet,
                  ),
                ),
              ),
              if (actif != null) ...[
                const SizedBox(width: 4),
                _icone28(
                  icone: 'copy',
                  info: 'Copier le code de tutelle',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: actif.code));
                    showSuccess(context, 'Code copié.');
                  },
                ),
              ],
              if (estMere) ...[
                const SizedBox(width: 4),
                _icone28(
                  icone: 'refresh-cw',
                  info: 'Régénérer le code de tutelle',
                  onPressed: _traitement ? null : () => _regenerer(actif),
                ),
              ],
            ],
          );
        }

        return LayoutBuilder(
          builder:
              (context, contraintes) => Row(
                children: [
                  const Text(
                    'Mon réseau',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: ligneFin(contraintes.maxWidth >= 340),
                    ),
                  ),
                ],
              ),
        );
      },
    );
  }

  /// Petite icône 28 px, comme dans la maquette (SVG Lucide, voir
  /// [IconesAdmin]).
  Widget _icone28({
    required String icone,
    required String info,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 28,
      height: 28,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 14,
        tooltip: info,
        icon: IconeAdmin(nom: icone, taille: 14),
        onPressed: onPressed,
      ),
    );
  }
}

/// Transfert inter-annexes, version compacte (maquette, vue Réseau) :
/// champ matricule + Vérifier, sans paragraphe d’explication. La
/// vérification reprend la logique de TransfertsScreen (membre
/// retrouvé par matricule exacte) ; le transfert complet (code
/// d’arrivée, motif, envoi) reste dans TransfertsScreen, ouvert avec
/// le membre pré-rempli. Aucun membre inventé : le résultat affiché
/// vient de l’API.
class _TransfertCompact extends StatefulWidget {
  const _TransfertCompact();

  @override
  State<_TransfertCompact> createState() => _TransfertCompactState();
}

class _TransfertCompactState extends State<_TransfertCompact> {
  final _matricule = TextEditingController();
  bool _verificationEnCours = false;
  Member? _membreVerifie;
  String? _membreIntrouvable;

  @override
  void dispose() {
    _matricule.dispose();
    super.dispose();
  }

  /// La saisie a changé depuis la vérification : le résultat affiché
  /// ne vaut plus.
  void _invalider() {
    if (_membreVerifie != null || _membreIntrouvable != null) {
      setState(() {
        _membreVerifie = null;
        _membreIntrouvable = null;
      });
    }
  }

  Future<void> _verifier() async {
    final matricule = _matricule.text.trim().toUpperCase();
    if (matricule.isEmpty) {
      showApiError(context, 'Saisissez le matricule du membre.');
      return;
    }
    setState(() {
      _verificationEnCours = true;
      _membreVerifie = null;
      _membreIntrouvable = null;
    });
    Member? membre;
    try {
      final page = await context.read<AppState>().api.getMembers(q: matricule);
      membre =
          page.membres
              .where((m) => m.matricule.toUpperCase() == matricule)
              .firstOrNull;
    } catch (_) {
      membre = null;
    }
    if (!mounted) return;
    setState(() {
      _verificationEnCours = false;
      _membreVerifie = membre;
      _membreIntrouvable =
          membre == null ? 'Membre introuvable pour ce matricule.' : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Transfert inter-annexes',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _matricule,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Matricule du membre',
                  hintStyle: TextStyle(fontSize: 12),
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onChanged: (_) => _invalider(),
                onSubmitted: (_) => _verifier(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _verificationEnCours ? null : _verifier,
              child:
                  _verificationEnCours
                      ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Text(
                        'Vérifier',
                        style: TextStyle(fontSize: 13.5),
                      ),
            ),
          ],
        ),
        if (_membreVerifie != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const IconeAdmin(
                nom: 'check',
                couleur: PaletteAdmin.violet,
                taille: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_membreVerifie!.fullName} (${_membreVerifie!.matricule})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: PaletteAdmin.violet,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder:
                          (_) => TransfertsScreen(
                            initialMatricule:
                                _matricule.text.trim().toUpperCase(),
                          ),
                    ),
                  );
                },
                child: const Text(
                  'Ouvrir le transfert',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
        if (_membreIntrouvable != null) ...[
          const SizedBox(height: 8),
          Text(
            _membreIntrouvable!,
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// Petite carte de chiffres, réutilisée par le détail d'annexe.
class StatMini extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const StatMini({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color ?? PaletteAdmin.violet),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}
