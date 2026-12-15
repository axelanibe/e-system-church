import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/abonnement.dart';
import '../models/acces_plateforme.dart';
import '../models/nettoyage_test.dart';
import '../models/plateforme.dart';
import '../services/verrouillage_securite.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/devise_abonnement.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/code_copiable_esc.dart';
import '../widgets/common_widgets.dart';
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
  ChiffresPlateforme? _chiffres;
  int _index = 0;
  String _filtreEglises = 'toutes';

  @override
  void initState() {
    super.initState();
    _future = _demanderChiffres();
  }

  Future<ChiffresPlateforme> _demanderChiffres() {
    final futur = context.read<AppState>().api.getPlateforme();
    futur.then<void>((chiffres) {
      if (mounted) setState(() => _chiffres = chiffres);
    }, onError: (_) {});
    return futur;
  }

  void _rechargerChiffres() {
    if (!mounted) return;
    setState(() => _future = _demanderChiffres());
  }

  void _accueil() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _index = 0);
  }

  void _allerOnglet(int index) {
    setState(() => _index = index);
  }

  Future<void> _ouvrirNotifications() async {
    final chiffres = _chiffres;
    final assistance = chiffres?.assistanceOuvertes ?? 0;
    final expirations = chiffres?.expirationsProches ?? 0;
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: MaquetteTokens.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Notifications',
                    style: MaquetteTokens.texte(
                      taille: 20,
                      poids: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _LigneNotificationPlateforme(
                    icone: 'message-circle',
                    titre: 'Assistance',
                    sousTitre:
                        assistance == 0
                            ? 'Aucun nouveau message'
                            : assistance == 1
                            ? '1 nouveau message'
                            : '$assistance nouveaux messages',
                    badge: assistance,
                    onTap: () => Navigator.of(sheetContext).pop('assistance'),
                  ),
                  const Divider(height: 1, indent: 58),
                  _LigneNotificationPlateforme(
                    icone: 'clock',
                    titre: 'Expirations proches',
                    sousTitre:
                        expirations == 1
                            ? '1 église, 30 jours ou moins'
                            : '$expirations églises, 30 jours ou moins',
                    badge: expirations,
                    onTap: () => Navigator.of(sheetContext).pop('expirations'),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'assistance') {
      setState(() => _index = 4);
    } else {
      setState(() {
        _filtreEglises = 'expiration_proche';
        _index = 1;
      });
    }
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
    final assistance = _chiffres?.assistanceOuvertes ?? 0;
    final expirations = _chiffres?.expirationsProches ?? 0;
    final onglets = <MaquetteOnglet>[
      const MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
      if (superAdmin) ...[
        MaquetteOnglet(icone: 'church', libelle: 'Églises', badge: expirations),
        const MaquetteOnglet(icone: 'tag', libelle: 'Codes promo'),
        const MaquetteOnglet(icone: 'receipt', libelle: 'Factures'),
        MaquetteOnglet(
          icone: 'message-circle',
          libelle: 'Assistance',
          badge: assistance,
        ),
      ],
    ];
    final indexMenu = onglets.length;
    final courant = _index.clamp(0, indexMenu);
    return Scaffold(
      extendBody: true,
      backgroundColor: MaquetteTokens.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            LogoAccueilMaquette(
              onTap: _accueil,
              child: const LogoApp(taille: 38),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  MaquetteNomUneLigne(
                    texte: 'e-System Church',
                    style: MaquetteTokens.texte(
                      taille: 16,
                      poids: FontWeight.w800,
                      hauteur: 1.1,
                    ),
                  ),
                  Text(
                    superAdmin
                        ? 'Plateforme · Super admin'
                        : 'Plateforme · Aide',
                    maxLines: 1,
                    style: MaquetteTokens.texte(
                      taille: 12,
                      couleur: MaquetteTokens.gris,
                      hauteur: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (superAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: MaquetteBoutonEntete(
                key: const ValueKey('cloche-plateforme'),
                action: MaquetteActionEntete(
                  icone: 'bell',
                  libelle: 'Notifications',
                  badge: assistance + expirations,
                  onTap: _ouvrirNotifications,
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: MaquettePilule(
        onglets: onglets,
        indexActif: courant,
        onTap: _allerOnglet,
        avatarNom: state.user?.fullName ?? 'Plateforme',
        avatarPhotoUrl: state.user?.photoUrl,
      ),
      body: IndexedStack(
        index: courant,
        children: [
          FutureBuilder<ChiffresPlateforme>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  _chiffres == null) {
                return const AppLoading();
              }
              if (snapshot.hasError && _chiffres == null) {
                return AppError(
                  message: snapshot.error.toString(),
                  onRetry: _rechargerChiffres,
                );
              }
              final chiffres = snapshot.data ?? _chiffres!;
              return RefreshIndicator(
                onRefresh: () async {
                  _rechargerChiffres();
                  try {
                    await _future;
                  } catch (_) {}
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _bonjourPlateforme(state.user?.fullName),
                            style: MaquetteTokens.texte(
                              taille: 28,
                              poids: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _ChiffresAccueilPlateforme(chiffres: chiffres),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (superAdmin) ...[
            _EglisesPlateformeSection(
              filtre: _filtreEglises,
              onFiltreChanged:
                  (valeur) => setState(() => _filtreEglises = valeur),
              onChangement: _rechargerChiffres,
            ),
            const _CodesPromoSection(),
            const _FacturesPlateformeSection(),
            _SupportPlateformeSection(onChangement: _rechargerChiffres),
          ],
          _MenuPlateformeSection(superAdmin: superAdmin),
        ],
      ),
    );
  }
}

class _LigneNotificationPlateforme extends StatelessWidget {
  const _LigneNotificationPlateforme({
    required this.icone,
    required this.titre,
    required this.sousTitre,
    required this.badge,
    required this.onTap,
  });

  final String icone;
  final String titre;
  final String sousTitre;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaquetteTokens.blanc,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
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
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre,
                      style: MaquetteTokens.texte(
                        taille: 16,
                        poids: FontWeight.w700,
                      ),
                    ),
                    Text(
                      sousTitre,
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge > 0) MaquettePastille(valeur: badge, bordure: false),
            ],
          ),
        ),
      ),
    );
  }
}

String _bonjourPlateforme(String? nomComplet) {
  final prenom = (nomComplet ?? '').trim().split(RegExp(r'\s+')).first;
  return prenom.isEmpty ? 'Bonjour' : 'Bonjour $prenom';
}

/// Chiffres réels de l'accueil Plateforme.
/// Quatre cartes blanches, deux par deux, fond gris doux.
class _ChiffresAccueilPlateforme extends StatelessWidget {
  final ChiffresPlateforme chiffres;

  const _ChiffresAccueilPlateforme({required this.chiffres});

  @override
  Widget build(BuildContext context) {
    final cartes = <(String, String, String)>[
      ('church', '${chiffres.eglisesClientes}', 'Églises clientes'),
      ('clock', '${chiffres.essaisEnCours}', 'Essais en cours'),
      ('circle-check', '${chiffres.abonnementsActifs}', 'Abonnements actifs'),
      ('wallet', formatFcfa(chiffres.revenus12MoisFcfa), 'Revenus, 12 mois'),
    ];
    return LayoutBuilder(
      builder: (context, contraintes) {
        final colonnes = contraintes.maxWidth < 340 ? 1 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cartes.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: colonnes,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 136,
          ),
          itemBuilder: (context, index) {
            final carte = cartes[index];
            return Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 14, 14),
              decoration: BoxDecoration(
                color: MaquetteTokens.blanc,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.bleuPale,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: carte.$1,
                        taille: 22,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      carte.$2,
                      maxLines: 1,
                      style: MaquetteTokens.texte(
                        taille: 24,
                        poids: FontWeight.w800,
                        hauteur: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      carte.$3,
                      maxLines: 1,
                      style: MaquetteTokens.texte(
                        taille: 15,
                        couleur: MaquetteTokens.gris,
                        hauteur: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Carte blanche vide, rangée en haut de l'écran.
class _VideCartePlateforme extends StatelessWidget {
  const _VideCartePlateforme({required this.icone, required this.message});

  final String icone;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: MaquetteTokens.surface,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: IconeLucide(
                nom: icone,
                taille: 21,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: MaquetteTokens.texte(
                taille: 15,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pastille statut maquette, couleurs douces seulement.
class _PastilleStatutPlateforme extends StatelessWidget {
  const _PastilleStatutPlateforme({required this.texte});

  final String texte;

  @override
  Widget build(BuildContext context) {
    final (fond, couleur) = switch (texte) {
      'Actif' => (PaletteEsc.bleuPale, PaletteEsc.bleuFonce),
      'Essai' => (const Color(0xFFE6F4EA), const Color(0xFF137333)),
      'Suspendue' ||
      'Expiré' ||
      'Expirée' => (const Color(0xFFFCE8E6), const Color(0xFFB3261E)),
      _ => (MaquetteTokens.surface, MaquetteTokens.gris),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        maxLines: 1,
        style: MaquetteTokens.texte(
          taille: 13,
          poids: FontWeight.w700,
          couleur: couleur,
          hauteur: 1,
        ),
      ),
    );
  }
}

String _nomEglisePlateforme(Map<String, dynamic> eglise) =>
    '${eglise['nom_temple'] ?? eglise['nom'] ?? ''}';

int? _joursRestantsPlateforme(Map<String, dynamic> eglise) =>
    (eglise['jours_restants'] as num?)?.toInt();

String _dateFrPlateforme(Object? valeur) {
  final brut = '${valeur ?? ''}';
  if (brut.length < 10) return brut;
  final jour = brut.substring(8, 10);
  final mois = brut.substring(5, 7);
  final annee = brut.substring(0, 4);
  return '$jour/$mois/$annee';
}

String _libelleExpirationPlateforme(Map<String, dynamic> eglise) {
  final jours = _joursRestantsPlateforme(eglise);
  final date = _dateFrPlateforme(eglise['date_expiration']);
  final suffixe = date.isEmpty ? '' : ', le $date';
  if (jours == null) return 'Expiration non renseignée';
  if (jours < 0) return 'Expiré depuis ${-jours} jour(s)$suffixe';
  if (jours == 0) return 'Expire aujourd’hui$suffixe';
  return 'Expire dans $jours jour(s)$suffixe';
}

/// Réponse Assistance plateforme, onglet Assistance seulement.
/// Renvoie vrai quand la réponse est envoyée au serveur.
Future<bool> _repondreSupportPlateforme(
  BuildContext context,
  Map<String, dynamic> demande,
) async {
  final controller = TextEditingController(text: '${demande['reponse'] ?? ''}');
  final reponse = await showDialog<String>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text('${demande['sujet'] ?? 'Assistance'}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${demande['message'] ?? ''}'),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                minLines: 3,
                maxLines: 6,
                style: const TextStyle(fontSize: 16),
                decoration: const InputDecoration(
                  labelText: 'Réponse',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed:
                  () => Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Répondre'),
            ),
          ],
        ),
  );
  controller.dispose();
  if (reponse == null || reponse.length < 2 || !context.mounted) return false;
  try {
    await context.read<AppState>().api.repondreSupportPlateforme(
      '${demande['id']}',
      reponse,
    );
    if (context.mounted) showSuccess(context, 'Réponse envoyée.');
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Ligne facture plateforme, onglet Factures et détail église.
Widget _ligneFacturePlateforme(
  Map<String, dynamic> facture, {
  bool avecEglise = true,
}) {
  return Material(
    color: Colors.transparent,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const IconeLucide(
        nom: 'receipt',
        taille: 22,
        couleur: PaletteEsc.bleu,
      ),
      title: Text(
        avecEglise
            ? '${facture['numero']} · ${facture['eglise_nom'] ?? ''}'
            : '${facture['numero']}',
      ),
      subtitle: Text(
        [
          '${facture['duree_annees']} an(s) · ${facture['statut']}',
          if (ligneFactureDevise(facture) != null)
            'Base ${formatFcfa((facture['montant_fcfa'] as num).toInt())}',
          if (ligneRecuCad(facture) != null) ligneRecuCad(facture)!,
        ].join('\n'),
      ),
      trailing: Text(
        ligneFactureDevise(facture) ??
            formatFcfa((facture['montant_fcfa'] as num).toInt()),
      ),
    ),
  );
}

/// Détail d'une église cliente, super admin seulement.
/// Codes copiables et partageables, factures de cette église,
/// réglages abonnement et statut. Messages en Assistance seulement.
/// Isolation gardée, aucune donnée d'une autre église affichée.
class _DetailEglisePlateformeScreen extends StatefulWidget {
  final Map<String, dynamic> eglise;

  const _DetailEglisePlateformeScreen({required this.eglise});

  @override
  State<_DetailEglisePlateformeScreen> createState() =>
      _DetailEglisePlateformeScreenState();
}

class _DetailEglisePlateformeScreenState
    extends State<_DetailEglisePlateformeScreen> {
  late Map<String, dynamic> _eglise;
  late Future<List<Map<String, dynamic>>> _factures;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _eglise = Map<String, dynamic>.of(widget.eglise);
    final api = context.read<AppState>().api;
    _factures = api.getFacturesPlateforme();
  }

  Future<void> _modifier({String? statut, int? prolongerJours}) async {
    setState(() => _envoi = true);
    try {
      final resultat = await context
          .read<AppState>()
          .api
          .modifierEglisePlateforme(
            '${_eglise['id']}',
            statut: statut,
            prolongerJours: prolongerJours,
          );
      if (!mounted) return;
      final maj = resultat['eglise'];
      setState(() {
        if (maj is Map) {
          _eglise = {..._eglise, ...Map<String, dynamic>.from(maj)};
        }
      });
      showSuccess(context, 'Église mise à jour.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _kv(String libelle, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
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

  bool _estFactureEglise(Map<String, dynamic> facture) {
    final code = '${_eglise['code'] ?? ''}';
    if (code.isNotEmpty && '${facture['eglise_code'] ?? ''}' == code) {
      return true;
    }
    return '${facture['church_id'] ?? ''}' == '${_eglise['id']}';
  }

  @override
  Widget build(BuildContext context) {
    final nom = _nomEglisePlateforme(_eglise);
    final code = '${_eglise['code'] ?? ''}';
    final codeFidele = '${_eglise['code_fidele'] ?? ''}';
    final lieu = [
      _eglise['commune'] ?? _eglise['ville'],
      _eglise['pays'] ?? _eglise['country'],
    ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' · ');
    final suspendue = _eglise['statut'] != 'active';
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Église'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MaquetteNomUneLigne(
                    texte: nom,
                    style: MaquetteTokens.texte(
                      taille: 22,
                      poids: FontWeight.w800,
                    ),
                  ),
                  if (lieu.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      lieu,
                      style: MaquetteTokens.texte(
                        taille: 14,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                  ],
                  const SectionTitle(title: 'Codes'),
                  if (code.isNotEmpty)
                    CodeCopiableEsc(
                      libelle: 'Code de l’église',
                      code: code,
                      textePartage: 'Code de l’église $nom : $code',
                    ),
                  if (codeFidele.isNotEmpty) ...[
                    const Divider(height: 1, color: MaquetteTokens.ligne),
                    CodeCopiableEsc(
                      libelle: 'Code fidèle',
                      code: codeFidele,
                      textePartage: 'Code fidèle $nom : $codeFidele',
                    ),
                  ],
                  const SectionTitle(title: 'Factures'),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _factures,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const AppLoading();
                      }
                      if (snapshot.hasError) {
                        return const Text('Factures indisponibles.');
                      }
                      final factures =
                          (snapshot.data ?? const <Map<String, dynamic>>[])
                              .where(_estFactureEglise)
                              .toList();
                      if (factures.isEmpty) {
                        return const Text('Aucune facture pour cette église.');
                      }
                      return Column(
                        children: [
                          for (final facture in factures)
                            _ligneFacturePlateforme(facture, avecEglise: false),
                        ],
                      );
                    },
                  ),
                  const SectionTitle(title: 'Abonnement'),
                  _kv('Statut', '${_eglise['statut'] ?? ''}'),
                  _kv(
                    'Abonnement',
                    '${_eglise['abonnement_statut'] ?? 'Non renseigné'}',
                  ),
                  _kv('Expiration', _libelleExpirationPlateforme(_eglise)),
                  _kv('Annexes', '${_eglise['annexes'] ?? 0}'),
                  _kv('Membres actifs', '${_eglise['membres_actifs'] ?? 0}'),
                  if ('${_eglise['telephone'] ?? ''}'.isNotEmpty)
                    _kv('Téléphone', '${_eglise['telephone']}'),
                  if ('${_eglise['email'] ?? ''}'.isNotEmpty)
                    _kv('Courriel', '${_eglise['email']}'),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed:
                            _envoi
                                ? null
                                : () => _modifier(prolongerJours: 365),
                        child: const Text('Prolonger 1 an'),
                      ),
                      OutlinedButton(
                        onPressed:
                            _envoi
                                ? null
                                : () => _modifier(
                                  statut: suspendue ? 'active' : 'suspendue',
                                ),
                        child: Text(suspendue ? 'Activer' : 'Suspendre'),
                      ),
                    ],
                  ),
                ],
              ),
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
  const _AccesPlateformeSection({this.afficherTitre = true});

  final bool afficherTitre;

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
  final _pasteurController = TextEditingController();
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
    _pasteurController.dispose();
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
        _pasteurController.clear();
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
        if (widget.afficherTitre) const SectionTitle(title: 'Accès Plateforme'),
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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

/// Création d'une église mère, route Plateforme dédiée.
/// Nom, ville, téléphone, courriel facultatif, codes générés.
class _CreationEgliseMereSection extends StatefulWidget {
  const _CreationEgliseMereSection({this.onCreee});
  final VoidCallback? onCreee;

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
  final _pasteurController = TextEditingController();

  @override
  void dispose() {
    _nomController.dispose();
    _villeController.dispose();
    _telephoneController.dispose();
    _emailController.dispose();
    _pasteurController.dispose();
    super.dispose();
  }

  bool _envoi = false;
  Map<String, dynamic>? _egliseCreee;
  String? _lienInvitation;

  Future<void> _creer() async {
    if (_nomController.text.trim().length < 2 ||
        _villeController.text.trim().length < 2 ||
        _telephoneController.text.trim().length < 8 ||
        _pasteurController.text.trim().length < 2 ||
        !_emailController.text.contains('@')) {
      showApiError(
        context,
        'Nom, ville, téléphone, Pasteur Principal et courriel sont obligatoires.',
      );
      return;
    }
    setState(() => _envoi = true);
    try {
      final resultat = await context.read<AppState>().api.creerEglisePlateforme(
        nom: _nomController.text.trim(),
        ville: _villeController.text.trim(),
        telephone: _telephoneController.text.trim(),
        email: _emailController.text.trim(),
        pasteurNom: _pasteurController.text.trim(),
      );
      if (!mounted) return;
      final eglise = resultat['eglise'] as Map?;
      setState(() {
        _egliseCreee =
            eglise == null ? null : Map<String, dynamic>.from(eglise);
        _lienInvitation = resultat['lien_invitation'] as String?;
      });
      showSuccess(context, 'Église créée.');
      _nomController.clear();
      _villeController.clear();
      _telephoneController.clear();
      _emailController.clear();
      _pasteurController.clear();
      widget.onCreee?.call();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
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
                controller: _pasteurController,
                libelle: 'Pasteur Principal',
                action: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ChampEsc(
                controller: _emailController,
                libelle: 'Courriel du Pasteur Principal',
                clavier: TextInputType.emailAddress,
                action: TextInputAction.done,
              ),
              const SizedBox(height: 16),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _envoi ? null : _creer,
                child: const Text(
                  'Créer l’église mère',
                  style: TextStyle(fontSize: 16),
                ),
              ),
              if (_egliseCreee != null) ...[
                const SectionTitle(title: 'Église créée'),
                if ('${_egliseCreee!['code'] ?? ''}'.isNotEmpty)
                  CodeCopiableEsc(
                    libelle: 'Code de l’église',
                    code: '${_egliseCreee!['code']}',
                    textePartage:
                        'Code de l’église ${_egliseCreee!['nom'] ?? ''} : ${_egliseCreee!['code']}',
                  ),
                if ('${_egliseCreee!['code_fidele'] ?? ''}'.isNotEmpty)
                  CodeCopiableEsc(
                    libelle: 'Code fidèle',
                    code: '${_egliseCreee!['code_fidele']}',
                    textePartage:
                        'Code fidèle ${_egliseCreee!['nom'] ?? ''} : ${_egliseCreee!['code_fidele']}',
                  ),
                if ((_lienInvitation ?? '').isNotEmpty)
                  CodeCopiableEsc(
                    libelle: 'Lien invitation Pasteur Principal',
                    code: _lienInvitation!,
                    textePartage: _lienInvitation!,
                  ),
              ],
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

  Future<void> _actionsCode(
    Map<String, dynamic> promo, {
    required bool actif,
    required bool expire,
  }) async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: MaquetteTokens.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${promo['code']}',
                    style: MaquetteTokens.texte(
                      taille: 20,
                      poids: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const IconeLucide(nom: 'copy', taille: 22),
                    title: const Text('Copier'),
                    onTap: () => Navigator.of(sheetContext).pop('copier'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const IconeLucide(nom: 'send', taille: 22),
                    title: const Text('Partager'),
                    onTap: () => Navigator.of(sheetContext).pop('partager'),
                  ),
                  if (!expire)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: IconeLucide(
                        nom: actif ? 'circle-alert' : 'circle-check',
                        taille: 22,
                      ),
                      title: Text(actif ? 'Désactiver' : 'Activer'),
                      onTap: () => Navigator.of(sheetContext).pop('statut'),
                    ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'copier') {
      await Clipboard.setData(ClipboardData(text: '${promo['code']}'));
      if (mounted) showSuccess(context, 'Code copié.');
    } else if (choix == 'partager') {
      try {
        await SharePlus.instance.share(
          ShareParams(text: '${promo['code']}', subject: 'Code promo'),
        );
      } catch (e) {
        if (mounted) showApiError(context, e);
      }
    } else if (choix == 'statut') {
      await context.read<AppState>().api.setCodePromoActif(
        '${promo['id']}',
        !actif,
      );
      _refresh();
    }
  }

  Widget _formulaireCode() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date de fin *'),
              subtitle: Text(
                _dateFin == null
                    ? 'Obligatoire'
                    : '${_dateFin!.day.toString().padLeft(2, '0')}/${_dateFin!.month.toString().padLeft(2, '0')}/${_dateFin!.year}',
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
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _envoi ? null : _creer,
            child: const Text('Créer le code promo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        Container(
          color: MaquetteTokens.blanc,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              const Expanded(child: MaquetteTitreEcran(titre: 'Codes promo')),
              PopupMenuButton<String>(
                tooltip: 'Filtrer les codes promo',
                onSelected: (v) => setState(() => _statut = v),
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(value: 'tous', child: Text('Tous')),
                      PopupMenuItem(value: 'actif', child: Text('Actif')),
                      PopupMenuItem(value: 'expire', child: Text('Expiré')),
                      PopupMenuItem(
                        value: 'desactive',
                        child: Text('Désactivé'),
                      ),
                    ],
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: MaquetteTokens.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: IconeLucide(nom: 'more-horizontal', taille: 22),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                    final expire =
                        fin.isNotEmpty && fin.compareTo(aujourdhui) < 0;
                    if (expire) return 'expire';
                    return promo['actif'] == true ? 'actif' : 'desactive';
                  }

                  final codes =
                      (snap.data ?? const <Map<String, dynamic>>[])
                          .where(
                            (promo) =>
                                _statut == 'tous' ||
                                statutCode(promo) == _statut,
                          )
                          .toList();
                  if (codes.isEmpty) {
                    return const _VideCartePlateforme(
                      icone: 'tag',
                      message: 'Aucun code promo',
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: MaquetteTokens.blanc,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < codes.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 84),
                          Builder(
                            builder: (context) {
                              final promo = codes[i];
                              final brut = (promo['date_fin'] ?? '').toString();
                              final fin = brut.substring(
                                0,
                                brut.length.clamp(0, 10),
                              );
                              final expire =
                                  fin.isNotEmpty &&
                                  fin.compareTo(aujourdhui) < 0;
                              final actif = promo['actif'] == true && !expire;
                              final statut =
                                  expire
                                      ? 'Expiré'
                                      : actif
                                      ? 'Actif'
                                      : 'Désactivé';
                              final reduction =
                                  promo['type_reduction'] == 'pourcentage'
                                      ? '−${promo['valeur']} %'
                                      : '−${formatFcfa((promo['valeur'] as num?)?.toInt() ?? 0)}';
                              final utilisations =
                                  '${promo['utilisations'] ?? 0}'
                                  '${promo['utilisations_max'] == null ? '' : '/${promo['utilisations_max']}'}';
                              return Material(
                                color: MaquetteTokens.blanc,
                                child: InkWell(
                                  onTap:
                                      () => _actionsCode(
                                        promo,
                                        actif: actif,
                                        expire: expire,
                                      ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 46,
                                          height: 46,
                                          decoration: const BoxDecoration(
                                            color: MaquetteTokens.surface,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Center(
                                            child: IconeLucide(
                                              nom: 'tag',
                                              taille: 22,
                                              couleur: PaletteEsc.bleu,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${promo['code']}',
                                                maxLines: 1,
                                                style: MaquetteTokens.texte(
                                                  taille: 16,
                                                  poids: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '$reduction, fin ${_dateFrPlateforme(fin)}, $utilisations',
                                                style: MaquetteTokens.texte(
                                                  taille: 13.5,
                                                  couleur: MaquetteTokens.gris,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        _PastilleStatutPlateforme(
                                          texte: statut,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed:
                    () =>
                        setState(() => _formulaireOuvert = !_formulaireOuvert),
                icon: const IconeLucide(
                  nom: 'tag',
                  taille: 21,
                  couleur: PaletteEsc.blanc,
                ),
                label: const Text('Créer un code promo'),
              ),
              if (_formulaireOuvert) ...[
                const SizedBox(height: 12),
                _formulaireCode(),
              ],
            ],
          ),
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
        final factures = snap.data ?? const <Map<String, dynamic>>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
          children: [
            const MaquetteTitreEcran(titre: 'Factures'),
            if (snap.hasError)
              const _VideCartePlateforme(
                icone: 'receipt',
                message: 'Factures indisponibles',
              )
            else if (factures.isEmpty)
              const _VideCartePlateforme(
                icone: 'receipt',
                message: 'Aucune facture',
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: MaquetteTokens.blanc,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < factures.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _ligneFacturePlateforme(factures[i]),
                    ],
                  ],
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
/// Branché sur l'API NettoyageTest existante.
/// Admin église et super admin, périmètre session seulement.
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const SectionTitle(
                title: 'Nettoyage des comptes TEST',
                taille: 12.5,
              ),
              Card(
                color: PaletteEsc.rouge.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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

/// Églises clientes, liste réelle, recherche, filtre expirations.
/// Création mère dans le même onglet, aucun doublon.
class _EglisesPlateformeSection extends StatefulWidget {
  const _EglisesPlateformeSection({
    required this.filtre,
    required this.onFiltreChanged,
    required this.onChangement,
  });

  final String filtre;
  final ValueChanged<String> onFiltreChanged;
  final VoidCallback onChangement;

  @override
  State<_EglisesPlateformeSection> createState() =>
      _EglisesPlateformeSectionState();
}

class _EglisesPlateformeSectionState extends State<_EglisesPlateformeSection> {
  late Future<List<Map<String, dynamic>>> _future;
  String _requete = '';
  bool _creationOuverte = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getEglisesPlateforme();
  }

  void _refresh() {
    setState(
      () => _future = context.read<AppState>().api.getEglisesPlateforme(),
    );
    widget.onChangement();
  }

  Future<void> _detail(Map<String, dynamic> eglise) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _DetailEglisePlateformeScreen(eglise: eglise),
      ),
    );
    if (mounted) _refresh();
  }

  bool _correspondFiltre(Map<String, dynamic> eglise) {
    final jours = _joursRestantsPlateforme(eglise);
    return switch (widget.filtre) {
      'expirees' => jours != null && jours < 0,
      'expiration_proche' => jours != null && jours <= 30,
      'a_jour' => jours != null && jours > 30,
      'sans_date' => jours == null,
      'actif' => _statutEglise(eglise) == 'Actif',
      'essai' => _statutEglise(eglise) == 'Essai',
      'suspendue' => _statutEglise(eglise) == 'Suspendue',
      _ => true,
    };
  }

  String _statutEglise(Map<String, dynamic> eglise) {
    final statut = '${eglise['statut'] ?? ''}';
    final abonnement = '${eglise['abonnement_statut'] ?? ''}';
    final jours = _joursRestantsPlateforme(eglise);
    if (statut == 'suspendue') return 'Suspendue';
    if (jours != null && jours < 0) return 'Expirée';
    if (abonnement == 'essai') return 'Essai';
    if (abonnement == 'actif' || statut == 'active') return 'Actif';
    if (statut == 'en_attente') return 'En attente';
    return statut.isEmpty ? 'En attente' : statut;
  }

  String _sousTitreEglise(Map<String, dynamic> eglise) {
    final ville = '${eglise['commune'] ?? eglise['ville'] ?? ''}'.trim();
    final code = '${eglise['code'] ?? ''}'.trim();
    final membres = (eglise['membres_actifs'] as num?)?.toInt() ?? 0;
    final duree = (eglise['abonnement_duree_annees'] as num?)?.toInt();
    final statut = _statutEglise(eglise);
    final detail =
        statut == 'Essai'
            ? 'Essai gratuit'
            : duree != null && duree > 0
            ? duree == 1
                ? '1 an'
                : '$duree ans'
            : membres == 1
            ? '1 membre'
            : '$membres membres';
    return [
      if (ville.isNotEmpty) ville,
      if (code.isNotEmpty) code,
      detail,
      if (duree != null && duree > 0)
        membres == 1 ? '1 membre' : '$membres membres',
    ].join(' · ');
  }

  Widget _initialesEglise(Map<String, dynamic> eglise) {
    final nom = _nomEglisePlateforme(eglise);
    const couleurs = <Color>[
      Color(0xFF0B3D91),
      Color(0xFF137333),
      Color(0xFF7B1FA2),
      Color(0xFFB3261E),
      Color(0xFFE65100),
      Color(0xFF00695C),
    ];
    final somme = nom.codeUnits.fold<int>(0, (total, c) => total + c);
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: couleurs[somme % couleurs.length],
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Text(
          maquetteInitiales(nom),
          style: MaquetteTokens.texte(
            taille: 17,
            poids: FontWeight.w800,
            couleur: MaquetteTokens.blanc,
            hauteur: 1,
          ),
        ),
      ),
    );
  }

  Widget _finEglise(Map<String, dynamic> eglise) {
    final jours = _joursRestantsPlateforme(eglise);
    final alerte =
        jours != null &&
        (jours < 0 ||
            jours <= 7 ||
            widget.filtre == 'expiration_proche' ||
            widget.filtre == 'expirees');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _PastilleStatutPlateforme(texte: _statutEglise(eglise)),
        if (alerte) ...[
          const SizedBox(height: 5),
          Text(
            jours < 0 ? 'Expirée' : '$jours j',
            style: MaquetteTokens.texte(
              taille: 12,
              poids: FontWeight.w700,
              couleur: PaletteEsc.rouge,
              hauteur: 1,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(message: '${snapshot.error}', onRetry: _refresh);
        }
        final toutes = snapshot.data ?? const [];
        int compter(String filtre) {
          // Compte local sans changer le filtre affiché.
          return toutes.where((eglise) {
            final jours = _joursRestantsPlateforme(eglise);
            return switch (filtre) {
              'expirees' => jours != null && jours < 0,
              'expiration_proche' => jours != null && jours <= 30,
              'a_jour' => jours != null && jours > 30,
              'sans_date' => jours == null,
              'actif' => _statutEglise(eglise) == 'Actif',
              'essai' => _statutEglise(eglise) == 'Essai',
              'suspendue' => _statutEglise(eglise) == 'Suspendue',
              _ => true,
            };
          }).length;
        }

        final q = normaliserSansAccentsMaquette(_requete.trim());
        final eglises =
            toutes.where((e) {
              if (!_correspondFiltre(e)) return false;
              if (q.isEmpty) return true;
              final texte =
                  '${e['nom']} ${e['nom_temple']} ${e['code']} '
                  '${e['ville']} ${e['commune']} ${e['pays']}';
              return normaliserSansAccentsMaquette(texte).contains(q);
            }).toList();
        if (widget.filtre == 'expiration_proche' ||
            widget.filtre == 'expirees') {
          eglises.sort((a, b) {
            final ja = _joursRestantsPlateforme(a) ?? 999999;
            final jb = _joursRestantsPlateforme(b) ?? 999999;
            return ja.compareTo(jb);
          });
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _requete = v),
                    style: const TextStyle(fontSize: 16),
                    decoration: const InputDecoration(
                      hintText: 'Rechercher',
                      prefixIcon: Icon(Icons.search),
                      filled: true,
                      fillColor: MaquetteTokens.blanc,
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: MaquetteTokens.blanc,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: IconButton(
                    tooltip: 'Créer une église mère',
                    onPressed:
                        () => setState(
                          () => _creationOuverte = !_creationOuverte,
                        ),
                    icon: const IconeLucide(nom: 'plus', taille: 24),
                  ),
                ),
              ],
            ),
            if (_creationOuverte) ...[
              const SizedBox(height: 12),
              _CreationEgliseMereSection(onCreee: _refresh),
            ],
            const SizedBox(height: 12),
            FiltreDeroulantMaquette<String>(
              fondBlanc: true,
              descripteur: DescripteurFiltreMaquette<String>(
                libelle: 'Statut',
                hintRecherche: 'Rechercher un statut',
                valeur: widget.filtre,
                valeurParDefaut: 'toutes',
                options: [
                  OptionFiltreMaquette<String>(
                    valeur: 'toutes',
                    libelle: 'Tous',
                    badge: compter('toutes'),
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'actif',
                    libelle: 'Actif',
                    badge: compter('actif'),
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'essai',
                    libelle: 'Essai',
                    badge: compter('essai'),
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'suspendue',
                    libelle: 'Suspendue',
                    badge: compter('suspendue'),
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'expiration_proche',
                    libelle: 'Expiration proche',
                    badge: compter('expiration_proche'),
                  ),
                  OptionFiltreMaquette<String>(
                    valeur: 'expirees',
                    libelle: 'Expirées',
                    badge: compter('expirees'),
                  ),
                ],
                onChanged: widget.onFiltreChanged,
              ),
            ),
            const SizedBox(height: 14),
            if (eglises.isEmpty)
              const _VideCartePlateforme(
                icone: 'church',
                message: 'Aucune église',
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: MaquetteTokens.blanc,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < eglises.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 84),
                      Material(
                        color: MaquetteTokens.blanc,
                        child: InkWell(
                          onTap: () => _detail(eglises[i]),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                            child: Row(
                              children: [
                                _initialesEglise(eglises[i]),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MaquetteNomUneLigne(
                                        texte: _nomEglisePlateforme(eglises[i]),
                                        style: MaquetteTokens.texte(
                                          taille: 16,
                                          poids: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _sousTitreEglise(eglises[i]),
                                        style: MaquetteTokens.texte(
                                          taille: 13.5,
                                          couleur: MaquetteTokens.gris,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _finEglise(eglises[i]),
                              ],
                            ),
                          ),
                        ),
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
}

/// Assistance plateforme, demandes réelles, réponse écrite.
/// Messages ici seulement. Aucun message dans le détail église.
class _SupportPlateformeSection extends StatefulWidget {
  const _SupportPlateformeSection({required this.onChangement});
  final VoidCallback onChangement;
  @override
  State<_SupportPlateformeSection> createState() =>
      _SupportPlateformeSectionState();
}

class _SupportPlateformeSectionState extends State<_SupportPlateformeSection> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getSupportPlateforme();
  }

  void _refresh() {
    setState(
      () => _future = context.read<AppState>().api.getSupportPlateforme(),
    );
    widget.onChangement();
  }

  Future<void> _repondre(Map<String, dynamic> demande) async {
    final envoye = await _repondreSupportPlateforme(context, demande);
    if (envoye && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(message: '${snapshot.error}', onRetry: _refresh);
        }
        final demandes = snapshot.data ?? const [];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
          children: [
            const MaquetteTitreEcran(titre: 'Assistance'),
            if (demandes.isEmpty)
              const _VideCartePlateforme(
                icone: 'message-circle',
                message: 'Aucune demande',
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: MaquetteTokens.blanc,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < demandes.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 70),
                      Material(
                        color: MaquetteTokens.blanc,
                        child: InkWell(
                          onTap: () => _repondre(demandes[i]),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: const BoxDecoration(
                                    color: PaletteEsc.bleuPale,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: IconeLucide(
                                      nom: 'message-circle',
                                      taille: 21,
                                      couleur: PaletteEsc.bleu,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${demandes[i]['sujet'] ?? ''}',
                                        style: MaquetteTokens.texte(
                                          taille: 15.5,
                                          poids: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${demandes[i]['eglise_nom'] ?? ''} · '
                                        '${demandes[i]['statut'] == 'repondue' ? 'Répondu' : 'Ouverte'}',
                                        style: MaquetteTokens.texte(
                                          taille: 13,
                                          couleur: MaquetteTokens.gris,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${demandes[i]['message'] ?? ''}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: MaquetteTokens.texte(
                                          taille: 14,
                                          couleur: MaquetteTokens.gris,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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
}

/// Menu avatar plateforme. Une porte Paramètres seulement.
class _MenuPlateformeSection extends StatelessWidget {
  const _MenuPlateformeSection({required this.superAdmin});
  final bool superAdmin;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        const MaquetteTitreEcran(titre: 'Menu'),
        MaquetteGroupeMenu(
          icone: 'settings',
          titre: 'Compte',
          lignes: [
            MaquetteLigneMenu(
              icone: 'settings',
              titre: 'Paramètres',
              onTap:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => _ParametresPlateformeScreen(
                            superAdmin: superAdmin,
                          ),
                    ),
                  ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Paramètres Plateforme. Sécurité, rôles, réglages, déconnexion.
/// Aucune porte doublée dans le Menu.
class _ParametresPlateformeScreen extends StatelessWidget {
  const _ParametresPlateformeScreen({required this.superAdmin});

  final bool superAdmin;

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Paramètres'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          MaquetteGroupeMenu(
            icone: 'settings',
            titre: 'Plateforme',
            lignes: [
              MaquetteLigneMenu(
                icone: 'shield',
                titre: 'Sécurité',
                etiquette:
                    (verrouillage?.actif ?? false) ? 'Activé' : 'Désactivé',
                onTap:
                    () => _ouvrir(
                      context,
                      ecranReglagesVerrouillage(verrouillage),
                    ),
              ),
              MaquetteLigneMenu(
                icone: 'users-round',
                titre: 'Rôles et responsables',
                etiquette: superAdmin ? 'Super admin' : 'Aide',
                onTap:
                    () => _ouvrir(
                      context,
                      Scaffold(
                        appBar: const AppBarMaquette(
                          automaticallyImplyLeading: false,
                          leadingWidth: 84,
                          leading: RetourMotMaquette(),
                          title: Text('Rôles et responsables'),
                        ),
                        body:
                            superAdmin
                                ? const SingleChildScrollView(
                                  padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
                                  child: _AccesPlateformeSection(
                                    afficherTitre: false,
                                  ),
                                )
                                : const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text(
                                    'Aide Plateforme, lecture seule.',
                                  ),
                                ),
                      ),
                    ),
              ),
              MaquetteLigneMenu(
                icone: 'settings',
                titre: 'Réglages plateforme',
                onTap:
                    () => _ouvrir(
                      context,
                      _ReglagesPlateformeScreen(superAdmin: superAdmin),
                    ),
              ),
              MaquetteLigneMenu(
                icone: 'log-out',
                titre: 'Se déconnecter',
                onTap: () => state.logout(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Réglages plateforme lus sur les valeurs serveur actuelles.
/// Aucun enregistrement simulé sans API dédiée.
class _ReglagesPlateformeScreen extends StatelessWidget {
  const _ReglagesPlateformeScreen({required this.superAdmin});

  final bool superAdmin;

  Widget _ligne(String titre, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titre,
              style: MaquetteTokens.texte(
                taille: 15,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
          Text(
            valeur,
            style: MaquetteTokens.texte(taille: 15, poids: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Réglages plateforme'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _ligne('Offre 1 an', formatFcfa(tarifsAbonnement[1]!)),
          const Divider(height: 1),
          _ligne('Offre 3 ans', formatFcfa(tarifsAbonnement[3]!)),
          const Divider(height: 1),
          _ligne('Offre 10 ans', formatFcfa(tarifsAbonnement[10]!)),
          const Divider(height: 1),
          _ligne('Essai gratuit', '30 jours'),
          const Divider(height: 1),
          _ligne('Grâce lecture seule', '30 jours'),
          if (superAdmin) ...[
            const SizedBox(height: 24),
            const MaquetteTitreSection(titre: 'Nettoyage'),
            MaquetteGroupeMenu(
              icone: 'trash-2',
              titre: 'Comptes TEST',
              lignes: [
                MaquetteLigneMenu(
                  icone: 'trash-2',
                  titre: 'Nettoyage',
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder:
                              (_) => const Scaffold(
                                appBar: AppBarMaquette(
                                  automaticallyImplyLeading: false,
                                  leadingWidth: 84,
                                  leading: RetourMotMaquette(),
                                  title: Text('Nettoyage'),
                                ),
                                body: _NettoyageTestSection(),
                              ),
                        ),
                      ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
