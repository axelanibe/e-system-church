import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/suppression_eglise.dart';
import '../models/acces_plateforme.dart';
import '../models/nettoyage_test.dart';
import '../models/plateforme.dart';
import '../models/reglages_plateforme.dart';
import '../models/abonnement.dart';
import '../services/route_fragment.dart';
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
import 'a_propos_screen.dart';
import 'langue_donnees_screen.dart';
import 'verrouillage_screen.dart';

/// Chiffres globaux de la plateforme e-System Church, accès Plateforme
/// seulement (admin ou aide, `GET /plateforme/chiffres`). Chiffres
/// seulement : aucun détail nominatif, aucune liste de membres, aucune
/// gestion des membres au jour le jour. La plateforme ne gère pas les
/// membres, elle voit seulement les chiffres de toutes les églises
/// mères ensemble. Le super_admin y ajoute aussi les personnes qui
/// l'aident (droits limités, révocables).

/// Période partagée accueil et factures, jours inclus.
/// Revenus serveur et filtre factures client, même bornes.
class _PeriodePlateforme {
  const _PeriodePlateforme({
    required this.cle,
    required this.debut,
    required this.fin,
  });

  final String cle;
  final DateTime debut;
  final DateTime fin;

  static DateTime _jour(DateTime d) => DateTime(d.year, d.month, d.day);

  static _PeriodePlateforme preset(String cle) {
    final aujourdhui = _jour(DateTime.now());
    final recul = switch (cle) {
      'aujourdhui' => 0,
      '7_jours' => 6,
      '30_jours' => 29,
      _ => 364,
    };
    return _PeriodePlateforme(
      cle: cle,
      debut: aujourdhui.subtract(Duration(days: recul)),
      fin: aujourdhui,
    );
  }

  factory _PeriodePlateforme.personnalisee(DateTimeRange plage) =>
      _PeriodePlateforme(
        cle: 'personnalise',
        debut: _jour(plage.start),
        fin: _jour(plage.end),
      );

  String get libelle => switch (cle) {
    'aujourdhui' => "Aujourd'hui",
    '7_jours' => '7 jours',
    '30_jours' => '30 jours',
    'personnalise' =>
      '${_dateFrPlateforme(debut.toIso8601String())} au '
          '${_dateFrPlateforme(fin.toIso8601String())}',
    _ => '12 mois',
  };

  String get libelleRevenus => switch (cle) {
    'aujourdhui' => "Revenus, aujourd'hui",
    'personnalise' => 'Revenus, $libelle',
    _ => 'Revenus, $libelle',
  };

  bool contient(DateTime date) =>
      !date.isBefore(debut) && date.isBefore(fin.add(const Duration(days: 1)));
}

/// Sélection période compacte, sous le titre, accueil et factures.
class _SelecteurPeriodePlateforme extends StatelessWidget {
  const _SelecteurPeriodePlateforme({
    required this.periode,
    required this.onChanged,
  });

  final _PeriodePlateforme periode;
  final ValueChanged<_PeriodePlateforme> onChanged;

  Future<void> _personnalise(BuildContext context) async {
    final aujourdhui = DateTime.now();
    final plage = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: aujourdhui,
      initialDateRange: DateTimeRange(start: periode.debut, end: periode.fin),
      helpText: 'Période',
      saveText: 'Choisir',
    );
    if (plage != null) onChanged(_PeriodePlateforme.personnalisee(plage));
  }

  Widget _chip(BuildContext context, String cle, String libelle) {
    final actif = periode.cle == cle;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: actif ? MaquetteTokens.bleu : MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey('periode-$cle'),
          borderRadius: BorderRadius.circular(999),
          onTap:
              () =>
                  cle == 'personnalise'
                      ? _personnalise(context)
                      : onChanged(_PeriodePlateforme.preset(cle)),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Text(
              libelle,
              maxLines: 1,
              style: MaquetteTokens.texte(
                taille: 11.5,
                poids: FontWeight.w700,
                couleur: actif ? MaquetteTokens.blanc : MaquetteTokens.gris,
                hauteur: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _chip(context, 'aujourdhui', "Aujourd'hui"),
          _chip(context, '7_jours', '7 jours'),
          _chip(context, '30_jours', '30 jours'),
          _chip(context, '12_mois', '12 mois'),
          _chip(
            context,
            'personnalise',
            periode.cle == 'personnalise' ? periode.libelle : 'Personnalisé',
          ),
        ],
      ),
    );
  }
}

/// Chargement squelette, fond blanc, barres claires, jamais gris.
class _ChargementSquelettePlateforme extends StatelessWidget {
  const _ChargementSquelettePlateforme();

  @override
  Widget build(BuildContext context) {
    Widget barre(double fraction) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: Container(
        height: 14,
        margin: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF0F3),
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
    return Container(
      key: const ValueKey('chargement-squelette-plateforme'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [barre(0.55), barre(0.85), barre(0.70)],
      ),
    );
  }
}

/// Vide compact, titre et phrase courte, aucun immense vide.
class _VideCompactPlateforme extends StatelessWidget {
  const _VideCompactPlateforme({required this.titre, this.message});

  final String titre;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            titre,
            textAlign: TextAlign.center,
            style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w700),
          ),
          if (message != null) ...[
            const SizedBox(height: 5),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: MaquetteTokens.texte(
                taille: 13.5,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bouton pilule près d'un titre, création à sa place utile.
class _BoutonActionPlateforme extends StatelessWidget {
  const _BoutonActionPlateforme({
    required this.libelle,
    required this.onTap,
    this.cle,
  });

  final String libelle;
  final VoidCallback onTap;
  final Key? cle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaquetteTokens.bleu,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: cle,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconeLucide(
                nom: 'plus',
                taille: 18,
                couleur: MaquetteTokens.blanc,
              ),
              const SizedBox(width: 5),
              Text(
                libelle,
                maxLines: 1,
                style: MaquetteTokens.texte(
                  taille: 14,
                  poids: FontWeight.w700,
                  couleur: MaquetteTokens.blanc,
                  hauteur: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton icône rond près d'un titre, imprimer factures.
class _BoutonIconePlateforme extends StatelessWidget {
  const _BoutonIconePlateforme({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.cle,
  });

  final String icone;
  final String libelle;
  final VoidCallback? onTap;
  final Key? cle;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: libelle,
      child: Material(
        color: PaletteEsc.bleuPale,
        shape: const CircleBorder(),
        child: InkWell(
          key: cle,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(
              child: IconeLucide(
                nom: icone,
                taille: 21,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Statut église affiché, accueil récentes et onglet églises.
String _statutEglisePlateforme(Map<String, dynamic> eglise) {
  final statut = '${eglise['statut'] ?? ''}';
  final abonnement = '${eglise['abonnement_statut'] ?? ''}';
  final jours = (eglise['jours_restants'] as num?)?.toInt();
  if (statut == 'suspendue') return 'Suspendue';
  if (jours != null && jours < 0) return 'Expirée';
  if (abonnement == 'essai') return 'Essai';
  if (abonnement == 'actif' || statut == 'active') return 'Actif';
  if (statut == 'en_attente') return 'En attente';
  return statut.isEmpty ? 'En attente' : statut;
}

/// Code promo normalisé, accents retirés, NOËL devient NOEL.
String _normaliserCodePromo(String brut) {
  const accents = {
    'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A',
    'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E',
    'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I',
    'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
    'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U',
    'Ý': 'Y', 'Ÿ': 'Y', 'Ç': 'C', 'Ñ': 'N',
    'Æ': 'AE', 'Œ': 'OE',
  };
  final majuscules = brut.trim().toUpperCase();
  final tampon = StringBuffer();
  for (final rune in majuscules.runes) {
    final caractere = String.fromCharCode(rune);
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    tampon.write(accents[caractere] ?? caractere);
  }
  return tampon.toString();
}

class PlateformeScreen extends StatefulWidget {
  const PlateformeScreen({super.key, this.pontRoute});

  final PontRouteFragment? pontRoute;

  @override
  State<PlateformeScreen> createState() => _PlateformeScreenState();
}

class _PlateformeScreenState extends State<PlateformeScreen> {
  late Future<ChiffresPlateforme> _future;
  ChiffresPlateforme? _chiffres;
  late final PontRouteFragment _pont;
  void Function()? _arreterEcoute;
  final _cleMenu = GlobalKey<_MenuPlateformeSectionState>();
  final _cleCodes = GlobalKey<_CodesPromoSectionState>();
  _PeriodePlateforme _periode = _PeriodePlateforme.preset('12_mois');
  Future<List<Map<String, dynamic>>>? _eglisesRecentes;
  bool _applicationFragment = false;
  bool _ignorerEcritureMenu = false;
  String? _ecranMenu;
  int _index = 0;
  String _filtreEglises = 'toutes';

  bool get _superAdmin => context.read<AppState>().isSuperAdmin;
  int get _indexMenu => _superAdmin ? 5 : 1;
  int get _ongletCanonique => _index == _indexMenu ? 5 : _index;

  @override
  void initState() {
    super.initState();
    _pont = widget.pontRoute ?? pontRouteFragment;
    final route = RouteFragment.analyser(_pont.lire());
    if (route != null && route.role == RoleRouteFragment.plateforme) {
      if (_superAdmin || route.onglet == 0 || route.onglet == 5) {
        _index = route.onglet == 5 ? _indexMenu : route.onglet;
        _ecranMenu = route.ecranMenu;
      }
    }
    _arreterEcoute = _pont.ecouter(_surFragment);
    _future = _demanderChiffres();
    if (_superAdmin) _eglisesRecentes = _demanderEglisesRecentes();
  }

  @override
  void dispose() {
    _arreterEcoute?.call();
    super.dispose();
  }

  RouteFragment get _routeActuelle => RouteFragment(
    role: RoleRouteFragment.plateforme,
    onglet: _ongletCanonique,
    ecranMenu: _index == _indexMenu ? _ecranMenu : null,
  );

  void _ecrireRoute() {
    if (_applicationFragment) return;
    // Écriture URL jamais bloquante pour la navigation.
    try {
      _pont.ecrire(_routeActuelle);
    } catch (_) {}
  }

  void _surFragment(String fragment) {
    final route = RouteFragment.analyser(fragment);
    if (!mounted ||
        route == null ||
        route.role != RoleRouteFragment.plateforme) {
      return;
    }
    if (!_superAdmin && route.onglet != 0 && route.onglet != 5) return;
    if (route == _routeActuelle) return;
    _applicationFragment = true;
    try {
      final precedent = _ecranMenu;
      setState(() {
        _index = route.onglet == 5 ? _indexMenu : route.onglet;
        _ecranMenu = route.ecranMenu;
      });
      if (precedent != null &&
          route.ecranMenu == 'parametres' &&
          precedent.startsWith('parametres/')) {
        _ignorerEcritureMenu = true;
        Navigator.of(context).maybePop();
      } else if (route.onglet == 5 && route.ecranMenu != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _cleMenu.currentState?.ouvrirRoute(
              route.ecranMenu!,
              notifier: false,
            );
          }
        });
      } else if (precedent != null) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } finally {
      _applicationFragment = false;
    }
  }

  Future<ChiffresPlateforme> _demanderChiffres() {
    final futur = context.read<AppState>().api.getPlateforme(
      debut: _periode.debut,
      fin: _periode.fin,
    );
    futur.then<void>((chiffres) {
      if (mounted) setState(() => _chiffres = chiffres);
    }, onError: (_) {});
    return futur;
  }

  void _rechargerChiffres() {
    if (!mounted) return;
    setState(() {
      _future = _demanderChiffres();
      if (_superAdmin) _eglisesRecentes = _demanderEglisesRecentes();
    });
  }

  /// Églises clientes récentes, tri création décroissant, trois.
  Future<List<Map<String, dynamic>>> _demanderEglisesRecentes() async {
    final toutes = await context.read<AppState>().api.getEglisesPlateforme();
    final meres =
        toutes.where((e) => e['parent_church_id'] == null).toList()
          ..sort(
            (a, b) => '${b['created_at'] ?? ''}'.compareTo(
              '${a['created_at'] ?? ''}',
            ),
          );
    return meres.take(3).toList();
  }

  /// Période partagée, accueil et factures, revenus rechargés.
  void _changerPeriode(_PeriodePlateforme periode) {
    if (!mounted) return;
    setState(() {
      _periode = periode;
      _future = _demanderChiffres();
    });
  }

  /// Bouton accueil, nouveau code direct, liste codes rafraîchie.
  Future<void> _ouvrirNouveauCode() async {
    final cree = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const _NouveauCodePromoScreen()),
    );
    if (cree == true && mounted) _cleCodes.currentState?._refresh();
  }

  void _accueil() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _allerOnglet(0);
  }

  void _allerOnglet(int index, {bool ecrire = true}) {
    setState(() {
      _index = index;
      if (index != _indexMenu || ecrire) _ecranMenu = null;
    });
    if (ecrire) _ecrireRoute();
  }

  void _definirOnglet(int index, {String? filtre}) {
    setState(() {
      if (filtre != null) _filtreEglises = filtre;
      _index = index;
      _ecranMenu = null;
    });
    _ecrireRoute();
  }

  /// Églises récentes réelles, touche ouvre onglet églises.
  Widget _eglisesRecentesWidget() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 9),
          child: Text(
            'Églises récentes',
            style: MaquetteTokens.texte(taille: 16.5, poids: FontWeight.w700),
          ),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _eglisesRecentes,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return const _ChargementSquelettePlateforme();
            }
            if (snap.hasError) {
              return const _VideCompactPlateforme(
                titre: 'Églises indisponibles',
                message: 'Tirez pour actualiser.',
              );
            }
            final eglises = snap.data ?? const <Map<String, dynamic>>[];
            if (eglises.isEmpty) {
              return const _VideCompactPlateforme(
                titre: 'Aucune église',
                message: 'Les églises clientes apparaîtront ici.',
              );
            }
            return _CarteListePlateforme(
              lignes: [
                for (final eglise in eglises)
                  _LigneListePlateforme(
                    icone: 'church',
                    titre: _nomEglisePlateforme(eglise),
                    sousTitre: [
                      _statutEglisePlateforme(eglise),
                      if ('${eglise['ville'] ?? eglise['commune'] ?? ''}'
                          .trim()
                          .isNotEmpty)
                        '${eglise['ville'] ?? eglise['commune']}'.trim(),
                    ].join(', '),
                    trailing: const IconeLucide(
                      nom: 'chevron-right',
                      taille: 20,
                      couleur: MaquetteTokens.gris,
                    ),
                    onTap: () => _definirOnglet(1, filtre: 'toutes'),
                  ),
              ],
            );
          },
        ),
      ],
    );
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
      _definirOnglet(4);
    } else {
      _definirOnglet(1, filtre: 'expiration_proche');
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
      resizeToAvoidBottomInset: false,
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
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: _ChargementSquelettePlateforme(),
                );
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
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  _bonjourPlateforme(state.user?.fullName),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MaquetteTokens.texte(
                                    taille: 26,
                                    poids: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (superAdmin) ...[
                                const SizedBox(width: 10),
                                _BoutonActionPlateforme(
                                  cle: const ValueKey(
                                    'accueil-nouveau-code-promo',
                                  ),
                                  libelle: 'Code promo',
                                  onTap: _ouvrirNouveauCode,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          _SelecteurPeriodePlateforme(
                            periode: _periode,
                            onChanged: _changerPeriode,
                          ),
                          const SizedBox(height: 12),
                          _ChiffresAccueilPlateforme(
                            chiffres: chiffres,
                            libelleRevenus: _periode.libelleRevenus,
                            onCarte:
                                superAdmin
                                    ? (carte) {
                                      switch (carte) {
                                        case 0:
                                          _definirOnglet(1, filtre: 'toutes');
                                        case 1:
                                          _definirOnglet(1, filtre: 'essai');
                                        case 2:
                                          _definirOnglet(1, filtre: 'actif');
                                        default:
                                          _definirOnglet(3);
                                      }
                                    }
                                    : null,
                          ),
                          if (superAdmin) _eglisesRecentesWidget(),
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
            _CodesPromoSection(key: _cleCodes),
            _FacturesPlateformeSection(
              periode: _periode,
              onPeriodeChanged: _changerPeriode,
            ),
            _SupportPlateformeSection(onChangement: _rechargerChiffres),
          ],
          _MenuPlateformeSection(
            key: _cleMenu,
            superAdmin: superAdmin,
            ecranInitial: _ecranMenu,
            onOuvrirEcran: (ecran) {
              _ecranMenu = ecran;
              if (_ignorerEcritureMenu) {
                _ignorerEcritureMenu = false;
                return;
              }
              _ecrireRoute();
            },
            onFermerEcran: () {
              if (_ignorerEcritureMenu) {
                _ignorerEcritureMenu = false;
                return;
              }
              if (_applicationFragment) return;
              _ecranMenu = null;
              _ecrireRoute();
            },
            onOnglet: _allerOnglet,
            onNotifications: _ouvrirNotifications,
            onExpirations: () => _definirOnglet(1, filtre: 'expiration_proche'),
          ),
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

/// Chiffres réels accueil Plateforme, KPI compacts horizontaux.
/// Icône et chiffre même ligne, hauteur 76, deux par deux.
class _ChiffresAccueilPlateforme extends StatelessWidget {
  final ChiffresPlateforme chiffres;
  final String libelleRevenus;

  /// Chaque carte ouvre le contenu dessous, aucune carte morte.
  final ValueChanged<int>? onCarte;

  const _ChiffresAccueilPlateforme({
    required this.chiffres,
    this.libelleRevenus = 'Revenus, 12 mois',
    this.onCarte,
  });

  @override
  Widget build(BuildContext context) {
    final cartes = <(String, String, String)>[
      ('church', '${chiffres.eglisesClientes}', 'Églises clientes'),
      ('clock', '${chiffres.essaisEnCours}', 'Essais en cours'),
      ('circle-check', '${chiffres.abonnementsActifs}', 'Abonnements actifs'),
      ('wallet', formatFcfa(chiffres.revenusPeriode), libelleRevenus),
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
            mainAxisExtent: 76,
          ),
          itemBuilder: (context, index) {
            final carte = cartes[index];
            return Material(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('carte-accueil-$index'),
                onTap: onCarte == null ? null : () => onCarte!(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  child: Row(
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
                            nom: carte.$1,
                            taille: 21,
                            couleur: PaletteEsc.bleu,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                carte.$2,
                                maxLines: 1,
                                style: MaquetteTokens.texte(
                                  taille: 19,
                                  poids: FontWeight.w800,
                                  hauteur: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              carte.$3,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: MaquetteTokens.texte(
                                taille: 12.5,
                                couleur: MaquetteTokens.gris,
                                hauteur: 1.15,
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
      'Actif' ||
      'Répondu' ||
      'Payée' => (const Color(0xFFEAF2FE), MaquetteTokens.bleuFonce),
      'Essai' ||
      'Nouveau' => (const Color(0xFFE6F4EA), const Color(0xFF137333)),
      'Suspendue' ||
      'Expiré' ||
      'Expirée' ||
      'Désactivé' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
      _ => (MaquetteTokens.surface, MaquetteTokens.gris),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        maxLines: 1,
        style: MaquetteTokens.texte(
          taille: 12,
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

/// Prolongation compte église, porte visible, durée au choix,
/// confirmation, serveur réel, état retourné, erreur exacte
/// dans la feuille. Aucune donnée protégée touchée ici.
Future<Map<String, dynamic>?> _prolongerEglisePlateforme(
  BuildContext context,
  Map<String, dynamic> eglise,
) async {
  var jours = 365;
  var envoi = false;
  String? erreur;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MaquetteTokens.blanc,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> confirmer() async {
            setSheetState(() {
              envoi = true;
              erreur = null;
            });
            try {
              final resultat = await context
                  .read<AppState>()
                  .api
                  .modifierEglisePlateforme(
                    '${eglise['id']}',
                    prolongerJours: jours,
                  );
              if (!sheetContext.mounted) return;
              final maj = resultat['eglise'];
              Navigator.of(sheetContext).pop(
                maj is Map
                    ? Map<String, dynamic>.from(maj)
                    : Map<String, dynamic>.of(eglise),
              );
            } catch (e) {
              if (sheetContext.mounted) {
                setSheetState(() => erreur = messageErreurSimple(e));
              }
            } finally {
              if (sheetContext.mounted) {
                setSheetState(() => envoi = false);
              }
            }
          }

          Widget choix(int valeur, String libelle) {
            final actif = jours == valeur;
            return _LigneListePlateforme(
              icone: 'clock',
              titre: libelle,
              trailing:
                  actif
                      ? Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: MaquetteTokens.bleu,
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: IconeLucide(
                            nom: 'check',
                            taille: 16,
                            couleur: MaquetteTokens.blanc,
                          ),
                        ),
                      )
                      : null,
              onTap: envoi ? null : () => setSheetState(() => jours = valeur),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Prolonger',
                    style: MaquetteTokens.texte(
                      taille: 20,
                      poids: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _nomEglisePlateforme(eglise),
                    style: MaquetteTokens.texte(
                      taille: 14.5,
                      couleur: MaquetteTokens.gris,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _CarteListePlateforme(
                    lignes: [
                      choix(30, '30 jours'),
                      choix(365, '1 an'),
                      choix(365 * 3, '3 ans'),
                      choix(365 * 10, '10 ans'),
                    ],
                  ),
                  if (erreur != null) ...[
                    Text(
                      erreur!,
                      style: MaquetteTokens.texte(
                        taille: 13.5,
                        poids: FontWeight.w600,
                        couleur: PaletteEsc.rouge,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _BoutonPrimairePlateforme(
                    icone: 'clock',
                    libelle: envoi ? 'Prolongation…' : 'Confirmer',
                    onTap: envoi ? null : confirmer,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed:
                        envoi ? null : () => Navigator.of(sheetContext).pop(),
                    child: const Text('Annuler'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Détail d'une église cliente, super admin seulement.
/// Codes copiables et partageables, factures de cette église,
/// réglages abonnement et statut. Messages en Assistance seulement.
/// Isolation gardée, aucune donnée d'une autre église affichée.

/// Recherche et filtres compacts avant une liste Plateforme.
/// Chiffre total en titre, aucun doublon.
class _RechercheFiltresPlateforme extends StatelessWidget {
  final String titre;
  final int total;
  final ValueChanged<String> onRecherche;
  final List<(String, String)> filtres;
  final String filtre;
  final ValueChanged<String> onFiltre;

  /// Bouton près du titre, haut droite, créer ou imprimer.
  final Widget? action;

  /// Rangée sous le titre, sélecteur période factures.
  final Widget? sousTitre;

  const _RechercheFiltresPlateforme({
    required this.titre,
    required this.total,
    required this.onRecherche,
    required this.filtres,
    required this.filtre,
    required this.onFiltre,
    this.action,
    this.sousTitre,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$titre ($total)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MaquetteTokens.texte(taille: 20, poids: FontWeight.w800),
              ),
            ),
            if (action != null) ...[const SizedBox(width: 10), action!],
          ],
        ),
        if (sousTitre != null) ...[const SizedBox(height: 10), sousTitre!],
        const SizedBox(height: 10),
        TextField(
          onChanged: onRecherche,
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
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (valeur, libelle) in filtres)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(libelle),
                    selected: filtre == valeur,
                    onSelected: (_) => onFiltre(valeur),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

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

  Future<void> _prolongerDetail() async {
    final maj = await _prolongerEglisePlateforme(context, _eglise);
    if (maj != null && mounted) {
      setState(() => _eglise = {..._eglise, ...maj});
      showSuccess(context, 'Compte prolongé.');
    }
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

  /// Suppression complète, annexe seulement. Le serveur refuse
  /// une église mère pour le super admin, aucune porte fausse.
  /// Aperçu serveur, code retapé, suppression en transaction.
  Future<void> _supprimerCompletement() async {
    final api = context.read<AppState>().api;
    final id = '${_eglise['id']}';
    SuppressionEgliseApercu apercu;
    try {
      apercu = await api.getSuppressionEgliseApercu(egliseId: id);
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted) return;
    final controleur = TextEditingController();
    var codeOk = false;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AlertDialog(
                  title: const Text('Supprimer complètement ?'),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${apercu.eglise.nom} (${apercu.eglise.code})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text('${apercu.total} éléments supprimés.'),
                          for (final ligne in apercu.lignesComptes) Text(ligne),
                          const SizedBox(height: 12),
                          TextField(
                            controller: controleur,
                            onChanged:
                                (v) => setDialogState(
                                  () =>
                                      codeOk =
                                          v.trim().toUpperCase() ==
                                          apercu.eglise.code.toUpperCase(),
                                ),
                            decoration: InputDecoration(
                              labelText:
                                  'Retaper le code ${apercu.eglise.code}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed:
                          codeOk ? () => Navigator.of(ctx).pop(true) : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: PaletteEsc.rouge,
                      ),
                      child: const Text('Supprimer'),
                    ),
                  ],
                ),
          ),
    );
    if (confirme != true || !mounted) return;
    try {
      await api.executerSuppressionEglise(egliseId: id);
      if (!mounted) return;
      showSuccess(context, 'Église supprimée.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  bool _estFactureEglise(Map<String, dynamic> facture) {
    final code = '${_eglise['code'] ?? ''}';
    if (code.isNotEmpty && '${facture['eglise_code'] ?? ''}' == code) {
      return true;
    }
    return '${facture['church_id'] ?? ''}' == '${_eglise['id']}';
  }

  Widget _ligneDetail(String libelle, Widget valeur) {
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: MaquetteTokens.texte(
                taille: 14.5,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: Align(alignment: Alignment.centerRight, child: valeur),
          ),
        ],
      ),
    );
  }

  Widget _valeurDetail(String valeur) {
    return Text(
      valeur,
      textAlign: TextAlign.right,
      style: MaquetteTokens.texte(taille: 14.5, poids: FontWeight.w600),
    );
  }

  String get _statutDetail {
    if (_eglise['statut'] == 'suspendue') return 'Suspendue';
    if (_eglise['abonnement_statut'] == 'essai') return 'Essai';
    if (_eglise['abonnement_statut'] == 'actif' ||
        _eglise['statut'] == 'active') {
      return 'Actif';
    }
    return '${_eglise['statut'] ?? 'Non renseigné'}';
  }

  String get _planDetail {
    const noms = {
      'gratuit': 'Gratuit',
      'mission': 'Mission',
      'base': 'Base',
      'croissance': 'Croissance',
      'grande': 'Grande église',
      'reseau': 'Réseau',
      'sur_mesure': 'Sur mesure',
    };
    return noms[_eglise['abonnement_plan_code']] ?? 'Gratuit';
  }

  void _ouvrirSecondaire(String titre, Widget contenu) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MaquetteTokens.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      titre,
                      style: MaquetteTokens.texte(
                        taille: 20,
                        poids: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    contenu,
                  ],
                ),
              ),
            ),
          ),
    );
  }

  void _menuDetail(bool suspendue) {
    final nom = _nomEglisePlateforme(_eglise);
    final code = '${_eglise['code'] ?? ''}';
    final codeFidele = '${_eglise['code_fidele'] ?? ''}';
    _ouvrirSecondaire(
      nom,
      _CarteListePlateforme(
        lignes: [
          _LigneListePlateforme(
            icone: 'qr-code',
            titre: 'Codes',
            onTap: () {
              Navigator.of(context).pop();
              _ouvrirSecondaire(
                'Codes',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (code.isNotEmpty)
                      CodeCopiableEsc(
                        libelle: "Code de l'église",
                        code: code,
                        textePartage: "Code de l'église $nom : $code",
                      ),
                    if (codeFidele.isNotEmpty) ...[
                      const Divider(height: 1, color: MaquetteTokens.ligne),
                      CodeCopiableEsc(
                        libelle: 'Code fidèle',
                        code: codeFidele,
                        textePartage: 'Code fidèle $nom : $codeFidele',
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          _LigneListePlateforme(
            icone: 'receipt',
            titre: 'Factures',
            onTap: () {
              Navigator.of(context).pop();
              _ouvrirSecondaire(
                'Factures',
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
                      return const Text('Aucune facture.');
                    }
                    return Column(
                      children: [
                        for (final facture in factures)
                          _ligneFacturePlateforme(facture, avecEglise: false),
                      ],
                    );
                  },
                ),
              );
            },
          ),
          _LigneListePlateforme(
            icone: suspendue ? 'check' : 'circle-alert',
            titre: suspendue ? 'Activer' : 'Suspendre',
            onTap:
                _envoi
                    ? null
                    : () {
                      Navigator.of(context).pop();
                      _modifier(statut: suspendue ? 'active' : 'suspendue');
                    },
          ),
          if (_eglise['parent_church_id'] != null)
            _LigneListePlateforme(
              icone: 'trash-2',
              titre: 'Supprimer complètement',
              onTap: () {
                Navigator.of(context).pop();
                _supprimerCompletement();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nom = _nomEglisePlateforme(_eglise);
    final commune = '${_eglise['commune'] ?? _eglise['ville'] ?? ''}';
    final jours = _joursRestantsPlateforme(_eglise);
    final echeance = _dateFrPlateforme(_eglise['date_expiration']);
    final code = '${_eglise['code'] ?? ''}';
    final clienteDepuis = _dateFrPlateforme(_eglise['created_at']);
    final suspendue = _eglise['statut'] != 'active';
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme(
        nom,
        actions: [
          IconButton(
            icon: const IconeLucide(
              nom: 'more-horizontal',
              taille: 22,
              couleur: MaquetteTokens.encre,
            ),
            tooltip: 'Plus',
            onPressed: () => _menuDetail(suspendue),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CarteListePlateforme(
                    lignes: [
                      _ligneDetail('Nom du temple', _valeurDetail(nom)),
                      _ligneDetail(
                        'Commune',
                        _valeurDetail(
                          commune.isEmpty ? 'Non renseignée' : commune,
                        ),
                      ),
                      _ligneDetail(
                        'Statut',
                        _PastilleStatutPlateforme(texte: _statutDetail),
                      ),
                      _ligneDetail('Plan', _valeurDetail(_planDetail)),
                      _ligneDetail(
                        'Membres',
                        _valeurDetail(
                          '${_eglise['membres_actifs'] ?? 0} / ${_eglise['membres_max'] ?? 50}',
                        ),
                      ),
                      _ligneDetail(
                        'Annexes maximum',
                        _valeurDetail('${_eglise['annexes_max'] ?? 0}'),
                      ),
                      _ligneDetail(
                        'Jours restants',
                        _valeurDetail(
                          jours == null ? 'Non renseigné' : '$jours',
                        ),
                      ),
                      _ligneDetail(
                        'Échéance',
                        _valeurDetail(
                          echeance.isEmpty ? 'Non renseignée' : echeance,
                        ),
                      ),
                      _ligneDetail(
                        'Code',
                        _valeurDetail(code.isEmpty ? 'Non renseigné' : code),
                      ),
                      _ligneDetail(
                        'Annexes',
                        _valeurDetail('${_eglise['annexes'] ?? 0}'),
                      ),
                      _ligneDetail(
                        'Cliente depuis',
                        _valeurDetail(
                          clienteDepuis.isEmpty
                              ? 'Non renseignée'
                              : clienteDepuis,
                        ),
                      ),
                    ],
                  ),
                  _BoutonPrimairePlateforme(
                    icone: 'clock',
                    libelle: _envoi ? 'Envoi…' : 'Prolonger',
                    onTap: _envoi ? null : _prolongerDetail,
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
  static const _droitsProposables = ['chiffres', 'facturation', 'assistance'];

  late Future<List<AccesPlateforme>> _future;
  final _emailController = TextEditingController();
  final _pasteurController = TextEditingController();
  final _nomController = TextEditingController();
  final _droits = <String>{'chiffres'};
  bool _creation = false;
  bool _formulaireOuvert = false;
  String _requete = '';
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
        TextField(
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
          ),
        ),
        const SizedBox(height: 12),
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
            final q = _requete.trim().toLowerCase();
            final acces =
                snapshot.data!
                    .where(
                      (a) =>
                          q.isEmpty ||
                          '${a.nom} ${a.email}'.toLowerCase().contains(q),
                    )
                    .toList();
            if (acces.isEmpty) {
              return const EmptyState(
                icon: Icons.admin_panel_settings_outlined,
                message: 'Aucun accès.',
              );
            }
            Widget ligneRole(AccesPlateforme a, String icone, String titre) {
              return _LigneListePlateforme(
                icone: icone,
                titre: titre,
                sousTitre: a.nom,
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
              );
            }

            return _CarteListePlateforme(
              lignes: [
                for (final a in acces)
                  if (a.estSuperAdmin)
                    ligneRole(a, 'sun', 'Super admin')
                  else ...[
                    if (a.droits.contains('facturation'))
                      ligneRole(a, 'wallet', 'Facturation'),
                    if (a.droits.contains('assistance'))
                      ligneRole(a, 'message-circle', 'Assistance'),
                    if (!a.droits.contains('facturation') &&
                        !a.droits.contains('assistance'))
                      ligneRole(a, 'trending-up', 'Chiffres'),
                  ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _BoutonPrimairePlateforme(
          icone: 'plus',
          libelle: 'Nommer une personne',
          onTap: () => setState(() => _formulaireOuvert = !_formulaireOuvert),
        ),
        if (_formulaireOuvert) ...[
          const SizedBox(height: 12),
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
        ],
        if (_dernierCree?.lienInvitation != null) ...[
          const SizedBox(height: 12),
          Card(
            color: PaletteEsc.bleuPale,
            child: Padding(
              padding: const EdgeInsets.all(16),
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
/// Codes promo, maquette exacte. Liste blanche, lignes 60,
/// pastille statut, bouton Créer un code promo dessous.
/// Détail et nouveau code en écrans internes, Retour visible.
/// Copie, partage, activation, désactivation gardés.
class _CodesPromoSection extends StatefulWidget {
  const _CodesPromoSection({super.key});
  @override
  State<_CodesPromoSection> createState() => _CodesPromoSectionState();
}

class _CodesPromoSectionState extends State<_CodesPromoSection> {
  late Future<List<Map<String, dynamic>>> _future;
  String _requete = '';
  String _filtre = 'tous';

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  });

  Future<void> _ouvrirDetail(
    Map<String, dynamic> promo, {
    required bool actif,
    required bool expire,
  }) async {
    final change = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _DetailCodePromoScreen(
              promo: promo,
              actif: actif,
              expire: expire,
            ),
      ),
    );
    if (change == true && mounted) _refresh();
  }

  Future<void> _ouvrirNouveau() async {
    final cree = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const _NouveauCodePromoScreen()),
    );
    if (cree == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      children: [
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return const _ChargementSquelettePlateforme();
            }
            if (snap.hasError) {
              return AppError(
                message: 'Codes promo indisponibles.',
                onRetry: _refresh,
              );
            }
            final tous = snap.data ?? const <Map<String, dynamic>>[];
            final aujourdhui0 = DateTime.now().toIso8601String().substring(
              0,
              10,
            );
            bool estExpire(Map<String, dynamic> promo) {
              final fin = '${promo['date_fin'] ?? ''}';
              return fin.length >= 10 &&
                  fin.substring(0, 10).compareTo(aujourdhui0) < 0;
            }

            final codes =
                tous.where((promo) {
                  final expire = estExpire(promo);
                  final actif = promo['actif'] == true && !expire;
                  if (_filtre == 'actifs' && !actif) return false;
                  if (_filtre == 'expires' && !expire) return false;
                  if (_filtre == 'desactives' && (actif || expire)) {
                    return false;
                  }
                  return '${promo['code']}'.toLowerCase().contains(
                    _requete.trim().toLowerCase(),
                  );
                }).toList();
            final entete = _RechercheFiltresPlateforme(
              titre: 'Codes promo',
              total: codes.length,
              action: _BoutonActionPlateforme(
                cle: const ValueKey('codes-nouveau-code-promo'),
                libelle: 'Créer',
                onTap: _ouvrirNouveau,
              ),
              onRecherche: (v) => setState(() => _requete = v),
              filtres: const [
                ('tous', 'Tous'),
                ('actifs', 'Actifs'),
                ('expires', 'Expirés'),
                ('desactives', 'Désactivés'),
              ],
              filtre: _filtre,
              onFiltre: (v) => setState(() => _filtre = v),
            );
            if (codes.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  entete,
                  const _VideCompactPlateforme(
                    titre: 'Aucun code promo',
                    message: 'Créez un code avec le bouton Créer.',
                  ),
                ],
              );
            }
            final aujourdhui = DateTime.now().toIso8601String().substring(
              0,
              10,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                entete,
                _CarteListePlateforme(
                  lignes: [
                    for (final promo in codes)
                      Builder(
                        builder: (context) {
                          final brut = (promo['date_fin'] ?? '').toString();
                          final fin = brut.substring(
                            0,
                            brut.length.clamp(0, 10),
                          );
                          final expire =
                              fin.isNotEmpty && fin.compareTo(aujourdhui) < 0;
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
                              '/${promo['utilisations_max'] ?? '∞'}';
                          return _LigneListePlateforme(
                            icone: 'tag',
                            titre: '${promo['code']}',
                            sousTitre:
                                '$reduction, fin ${_dateFrPlateforme(fin)}, $utilisations',
                            trailing: _PastilleStatutPlateforme(texte: statut),
                            onTap:
                                () => _ouvrirDetail(
                                  promo,
                                  actif: actif,
                                  expire: expire,
                                ),
                          );
                        },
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

/// Détail code promo, maquette exacte. Carte clé valeur,
/// bouton Copier, partage et statut gardés dessous.
class _DetailCodePromoScreen extends StatefulWidget {
  const _DetailCodePromoScreen({
    required this.promo,
    required this.actif,
    required this.expire,
  });

  final Map<String, dynamic> promo;
  final bool actif;
  final bool expire;

  @override
  State<_DetailCodePromoScreen> createState() => _DetailCodePromoScreenState();
}

class _DetailCodePromoScreenState extends State<_DetailCodePromoScreen> {
  late bool _actif = widget.actif;
  bool _envoi = false;

  String get _code => '${widget.promo['code']}';

  String get _reduction =>
      widget.promo['type_reduction'] == 'pourcentage'
          ? '−${widget.promo['valeur']} %'
          : '−${formatFcfa((widget.promo['valeur'] as num?)?.toInt() ?? 0)}';

  String get _statut =>
      widget.expire
          ? 'Expiré'
          : _actif
          ? 'Actif'
          : 'Désactivé';

  Widget _kv(String libelle, Widget valeur, {bool premier = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration:
          premier
              ? null
              : const BoxDecoration(
                border: Border(top: BorderSide(color: MaquetteTokens.ligne)),
              ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: MaquetteTokens.texte(
                taille: 14.5,
                couleur: MaquetteTokens.gris,
              ),
            ),
          ),
          const SizedBox(width: 14),
          valeur,
        ],
      ),
    );
  }

  Widget _valeur(String texte) {
    return Text(
      texte,
      textAlign: TextAlign.right,
      style: MaquetteTokens.texte(taille: 14.5, poids: FontWeight.w600),
    );
  }

  Future<void> _copier() async {
    await Clipboard.setData(ClipboardData(text: _code));
    if (mounted) showSuccess(context, 'Code copié.');
  }

  Future<void> _partager() async {
    try {
      await SharePlus.instance.share(
        ShareParams(text: _code, subject: 'Code promo'),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _basculerStatut() async {
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.setCodePromoActif(
        '${widget.promo['id']}',
        !_actif,
      );
      if (!mounted) return;
      setState(() => _actif = !_actif);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brut = (widget.promo['date_fin'] ?? '').toString();
    final fin = brut.substring(0, brut.length.clamp(0, 10));
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Code promo'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
            ),
            child: Column(
              children: [
                _kv('Code', _valeur(_code), premier: true),
                _kv('Réduction', _valeur(_reduction)),
                _kv('Date de fin', _valeur(_dateFrPlateforme(fin))),
                _kv(
                  'Utilisations',
                  _valeur(
                    '${widget.promo['utilisations'] ?? 0} sur ${widget.promo['utilisations_max'] ?? '∞'}',
                  ),
                ),
                _kv('Statut', _PastilleStatutPlateforme(texte: _statut)),
              ],
            ),
          ),
          _BoutonPrimairePlateforme(
            icone: 'copy',
            libelle: 'Copier',
            onTap: _copier,
          ),
          const SizedBox(height: 12),
          _CarteListePlateforme(
            lignes: [
              _LigneListePlateforme(
                icone: 'send',
                titre: 'Partager',
                onTap: _partager,
              ),
              if (!widget.expire)
                _LigneListePlateforme(
                  icone: _actif ? 'circle-alert' : 'circle-check',
                  titre: _actif ? 'Désactiver' : 'Activer',
                  onTap: _envoi ? null : _basculerStatut,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Nouveau code promo, maquette exacte. Segments, carte
/// formulaire, bouton Créer le code, Retour visible.
class _NouveauCodePromoScreen extends StatefulWidget {
  const _NouveauCodePromoScreen();

  @override
  State<_NouveauCodePromoScreen> createState() =>
      _NouveauCodePromoScreenState();
}

class _NouveauCodePromoScreenState extends State<_NouveauCodePromoScreen> {
  final _code = TextEditingController();
  final _valeur = TextEditingController();
  final _utilisations = TextEditingController();
  String _type = 'pourcentage';
  DateTime? _dateFin;
  bool _envoi = false;
  bool _tente = false;

  @override
  void initState() {
    super.initState();
    for (final controleur in [_code, _valeur, _utilisations]) {
      controleur.addListener(_rafraichir);
    }
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controleur in [_code, _valeur, _utilisations]) {
      controleur.removeListener(_rafraichir);
      controleur.dispose();
    }
    super.dispose();
  }

  String get _codeNormalise => _normaliserCodePromo(_code.text);
  int? get _valeurNombre => int.tryParse(_valeur.text.trim());
  int? get _utilisationsNombre => int.tryParse(_utilisations.text.trim());
  bool get _pourcentage => _type == 'pourcentage';

  /// Erreurs précises, une par champ, validation locale complète.
  String? get _erreurCode {
    if (_code.text.trim().isEmpty) return 'Code obligatoire.';
    if (!RegExp(r'^[A-Z0-9-]{3,40}$').hasMatch(_codeNormalise)) {
      return 'Code, 3 à 40 caractères, lettres, chiffres et tiret.';
    }
    return null;
  }

  String? get _erreurValeur {
    final valeur = _valeurNombre;
    if (_valeur.text.trim().isEmpty) return 'Réduction obligatoire.';
    if (valeur == null) return 'Réduction, nombre entier seulement.';
    if (_pourcentage && (valeur < 1 || valeur > 100)) {
      return 'Pourcentage, 1 à 100.';
    }
    if (!_pourcentage && valeur <= 0) return 'Montant supérieur à 0 FCFA.';
    return null;
  }

  String? get _erreurDate {
    if (_dateFin == null) return 'Date de fin obligatoire.';
    final aujourdhui = DateTime.now();
    final jour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
    if (_dateFin!.isBefore(jour)) return 'Date de fin passée.';
    return null;
  }

  String? get _erreurUtilisations {
    if (_utilisations.text.trim().isEmpty) return null;
    final nombre = _utilisationsNombre;
    if (nombre == null) return 'Utilisations, nombre entier seulement.';
    if (nombre < 1) return 'Utilisations, 1 minimum.';
    return null;
  }

  bool get _valide =>
      _erreurCode == null &&
      _erreurValeur == null &&
      _erreurDate == null &&
      _erreurUtilisations == null;

  /// Hint code, accents acceptés, forme enregistrée annoncée.
  Widget? _hintCode() {
    if (_erreurCode != null) {
      return _tente || _code.text.trim().isNotEmpty
          ? _texteChamp(_erreurCode!, erreur: true)
          : null;
    }
    final brut = _code.text.trim().toUpperCase();
    return _texteChamp(
      brut == _codeNormalise
          ? 'Code valide.'
          : 'Accepté, enregistré comme $_codeNormalise.',
    );
  }

  Widget _texteChamp(String texte, {bool erreur = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        texte,
        style: MaquetteTokens.texte(
          taille: 13,
          poids: FontWeight.w600,
          couleur: erreur ? PaletteEsc.rouge : const Color(0xFF137333),
        ),
      ),
    );
  }

  Widget? _erreurChamp(String? erreur, bool rempli) =>
      erreur != null && (_tente || rempli)
          ? _texteChamp(erreur, erreur: true)
          : null;

  Future<void> _creer() async {
    setState(() => _tente = true);
    if (!_valide) return;
    setState(() => _envoi = true);
    try {
      final d = _dateFin!;
      await context.read<AppState>().api.creerCodePromoPlateforme(
        code: _codeNormalise,
        typeReduction: _type,
        valeur: _valeurNombre!,
        dateFin:
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        utilisationsMax: _utilisationsNombre,
      );
      if (!mounted) return;
      showSuccess(context, 'Code $_codeNormalise créé.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _segment(String valeur, String libelle) {
    final actif = _type == valeur;
    return Expanded(
      child: Material(
        color: actif ? MaquetteTokens.bleu : MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => _type = valeur),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 9),
            child: Text(
              libelle,
              maxLines: 1,
              style: MaquetteTokens.texte(
                taille: 13.5,
                poids: FontWeight.w600,
                couleur: actif ? MaquetteTokens.blanc : MaquetteTokens.gris,
                hauteur: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Aperçu avant création, valeurs réelles saisies seulement.
  Widget _apercu() {
    final code = _codeNormalise.isEmpty ? 'CODE' : _codeNormalise;
    final valeur = _valeurNombre;
    final reduction =
        valeur == null
            ? 'réduction à saisir'
            : _pourcentage
            ? '$valeur % de réduction'
            : '${formatFcfa(valeur)} de réduction';
    final date =
        _dateFin == null
            ? 'date de fin à choisir'
            : "jusqu'au ${_dateFrPlateforme(_dateFin!.toIso8601String())}";
    final utilisations =
        _utilisationsNombre == null
            ? 'utilisations illimitées'
            : '$_utilisationsNombre utilisations maximum';
    return Container(
      key: const ValueKey('apercu-code-promo'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '$code, $reduction, $date, $utilisations.',
        style: MaquetteTokens.texte(taille: 14, poids: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pourcentage = _pourcentage;
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Nouveau code'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _segment('pourcentage', 'Pourcentage'),
                const SizedBox(width: 2),
                _segment('montant', 'Montant'),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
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
                  aide: 'NOËL',
                  capitalisation: TextCapitalization.characters,
                  action: TextInputAction.next,
                ),
                if (_hintCode() != null) _hintCode()!,
                const SizedBox(height: 12),
                ChampEsc(
                  controller: _valeur,
                  libelle:
                      pourcentage ? 'Réduction, pour cent' : 'Réduction, FCFA',
                  aide: pourcentage ? '10' : '10000',
                  clavier: TextInputType.number,
                  action: TextInputAction.next,
                ),
                if (_erreurChamp(
                      _erreurValeur,
                      _valeur.text.trim().isNotEmpty,
                    ) !=
                    null)
                  _erreurChamp(_erreurValeur, _valeur.text.trim().isNotEmpty)!,
                const SizedBox(height: 12),
                Text(
                  'Date de fin',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
                const SizedBox(height: 6),
                Material(
                  color: MaquetteTokens.blanc,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate:
                            _dateFin ??
                            DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(
                          const Duration(days: 365 * 3),
                        ),
                      );
                      if (d != null) setState(() => _dateFin = d);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: MaquetteTokens.ligne),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _dateFin == null
                                  ? 'jj/mm/aaaa'
                                  : _dateFrPlateforme(
                                    _dateFin!.toIso8601String(),
                                  ),
                              style: MaquetteTokens.texte(
                                taille: 15,
                                couleur:
                                    _dateFin == null
                                        ? MaquetteTokens.gris
                                        : MaquetteTokens.encre,
                              ),
                            ),
                          ),
                          const IconeLucide(
                            nom: 'calendar',
                            taille: 22,
                            couleur: MaquetteTokens.gris,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_erreurChamp(_erreurDate, false) != null)
                  _erreurChamp(_erreurDate, false)!,
                const SizedBox(height: 12),
                ChampEsc(
                  controller: _utilisations,
                  libelle: 'Utilisations maximum',
                  aide: '50, vide illimité',
                  clavier: TextInputType.number,
                  action: TextInputAction.done,
                ),
                if (_erreurChamp(
                      _erreurUtilisations,
                      _utilisations.text.trim().isNotEmpty,
                    ) !=
                    null)
                  _erreurChamp(
                    _erreurUtilisations,
                    _utilisations.text.trim().isNotEmpty,
                  )!,
              ],
            ),
          ),
          _apercu(),
          const SizedBox(height: 12),
          Opacity(
            opacity: _valide ? 1 : 0.55,
            child: _BoutonPrimairePlateforme(
              icone: 'tag',
              libelle: _envoi ? 'Création…' : 'Créer le code',
              onTap: _envoi ? null : _creer,
            ),
          ),
        ],
      ),
    );
  }
}

/// Factures plateforme, devise pays verrouillée, total figé au
/// paiement, reçu CAD PayPal quand le serveur le stocke.
/// Abonnements et factures, maquette exacte. Titre exact,
/// imprimer en en-tête, onglets 30 jours, 12 mois, Tout,
/// cartes Revenus et Factures émises, liste montant et statut.
/// Données réelles seulement, aucun EXEMPLE.
class _FacturesPlateformeSection extends StatefulWidget {
  const _FacturesPlateformeSection({
    required this.periode,
    required this.onPeriodeChanged,
  });

  /// Période partagée avec accueil, même état parent.
  final _PeriodePlateforme periode;
  final ValueChanged<_PeriodePlateforme> onPeriodeChanged;

  @override
  State<_FacturesPlateformeSection> createState() =>
      _FacturesPlateformeSectionState();
}

class _FacturesPlateformeSectionState
    extends State<_FacturesPlateformeSection> {
  late Future<List<Map<String, dynamic>>> _future;
  String _requete = '';
  String _filtreStatut = 'toutes';

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getFacturesPlateforme();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getFacturesPlateforme();
  });

  /// Date facture dans période partagée, paiement sinon création.
  bool _dansPeriode(Map<String, dynamic> facture) {
    final brut =
        '${facture['payee_at'] ?? facture['created_at'] ?? facture['date'] ?? ''}';
    final date = DateTime.tryParse(brut);
    if (date == null) return false;
    return widget.periode.contient(date);
  }

  bool _payee(Map<String, dynamic> facture) {
    final statut = '${facture['statut'] ?? ''}'.toLowerCase();
    return statut == 'payee' ||
        statut == 'payée' ||
        statut == 'paye' ||
        statut == 'paid';
  }

  String _statutFacture(Map<String, dynamic> facture) {
    if (_payee(facture)) return 'Payée';
    final statut = '${facture['statut'] ?? ''}'.trim();
    if (statut.isEmpty) return 'En attente';
    return statut[0].toUpperCase() + statut.substring(1);
  }

  String _montantFacture(Map<String, dynamic> facture) {
    return ligneFactureDevise(facture) ??
        formatFcfa((facture['montant_fcfa'] as num?)?.toInt() ?? 0);
  }

  Future<void> _imprimer(
    List<Map<String, dynamic>> factures,
    int revenus,
  ) async {
    final libellePeriode = widget.periode.libelle;
    final lignes = <String>[
      'Factures',
      'Période, $libellePeriode',
      'Revenus, ${formatFcfa(revenus)}',
      'Factures émises, ${factures.length}',
      '',
      for (final f in factures)
        '${f['numero'] ?? ''}, ${f['eglise_nom'] ?? ''}, '
            '${_dateFrPlateforme('${f['created_at'] ?? ''}')}, '
            '${_montantFacture(f)}, ${_statutFacture(f)}',
    ];
    try {
      await SharePlus.instance.share(
        ShareParams(text: lignes.join('\n'), subject: 'Factures'),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// KPI compact horizontal, icône et chiffre, hauteur 76.
  Widget _carteChiffre(String icone, String valeur, String libelle) {
    return Expanded(
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: MaquetteTokens.blanc,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF2FE),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: IconeLucide(
                  nom: icone,
                  taille: 21,
                  couleur: MaquetteTokens.bleu,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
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
                  const SizedBox(height: 2),
                  Text(
                    libelle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: MaquetteTokens.texte(
                      taille: 12.5,
                      couleur: MaquetteTokens.gris,
                      hauteur: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        final chargement =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final toutes = snap.data ?? const <Map<String, dynamic>>[];
        final factures =
            toutes.where(_dansPeriode).where((f) {
              if (_filtreStatut == 'payees' && !_payee(f)) return false;
              if (_filtreStatut == 'attente' && _payee(f)) return false;
              final q = _requete.trim().toLowerCase();
              if (q.isEmpty) return true;
              return '${f['numero']} ${f['eglise_nom']}'.toLowerCase().contains(
                q,
              );
            }).toList();
        final revenus = factures
            .where(_payee)
            .fold<int>(
              0,
              (total, f) => total + ((f['montant_fcfa'] as num?)?.toInt() ?? 0),
            );
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
          children: [
            _RechercheFiltresPlateforme(
              titre: 'Factures',
              total: factures.length,
              action: _BoutonIconePlateforme(
                cle: const ValueKey('factures-imprimer'),
                icone: 'printer',
                libelle: 'Imprimer',
                onTap:
                    chargement || snap.hasError
                        ? null
                        : () => _imprimer(factures, revenus),
              ),
              sousTitre: _SelecteurPeriodePlateforme(
                periode: widget.periode,
                onChanged: widget.onPeriodeChanged,
              ),
              onRecherche: (v) => setState(() => _requete = v),
              filtres: const [
                ('toutes', 'Toutes'),
                ('payees', 'Payées'),
                ('attente', 'En attente'),
              ],
              filtre: _filtreStatut,
              onFiltre: (v) => setState(() => _filtreStatut = v),
            ),
            if (chargement)
              const _ChargementSquelettePlateforme()
            else if (snap.hasError)
              AppError(message: 'Factures indisponibles.', onRetry: _refresh)
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _carteChiffre(
                    'wallet',
                    formatFcfa(revenus),
                    widget.periode.libelleRevenus,
                  ),
                  const SizedBox(width: 10),
                  _carteChiffre(
                    'file-text',
                    '${factures.length}',
                    'Factures émises',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (factures.isEmpty)
                const _VideCompactPlateforme(
                  titre: 'Aucune facture',
                  message:
                      'Les factures payées et en attente apparaîtront ici.',
                )
              else
                _CarteListePlateforme(
                  lignes: [
                    for (final facture in factures)
                      _LigneListePlateforme(
                        icone: 'file-text',
                        titre: '${facture['numero'] ?? ''}',
                        sousTitre:
                            '${facture['eglise_nom'] ?? ''}, '
                            '${_dateFrPlateforme('${facture['created_at'] ?? ''}')}, '
                            '${facture['duree_annees'] ?? 1} an${(facture['duree_annees'] as num?) == 1 ? '' : 's'}'
                            '${ligneRecuCad(facture) == null ? '' : ', ${ligneRecuCad(facture)}'}',
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _montantFacture(facture),
                              maxLines: 1,
                              style: MaquetteTokens.texte(
                                taille: 15,
                                poids: FontWeight.w700,
                                hauteur: 1,
                              ),
                            ),
                            const SizedBox(height: 5),
                            _PastilleStatutPlateforme(
                              texte: _statutFacture(facture),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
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

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getNettoyageTestApercu();
  });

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
            padding: const EdgeInsets.all(16),
            children: [
              const SectionTitle(
                title: 'Nettoyage des comptes TEST',
                taille: 12.5,
              ),
              Card(
                color: PaletteEsc.rouge.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
    setState(() {
      _future = context.read<AppState>().api.getEglisesPlateforme();
    });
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

  String _statutEglise(Map<String, dynamic> eglise) =>
      _statutEglisePlateforme(eglise);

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
            Text(
              'Églises (${eglises.length})',
              style: MaquetteTokens.texte(taille: 17, poids: FontWeight.w800),
            ),
            const SizedBox(height: 10),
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
/// Assistance, maquette exacte. Qui gère, responsable réel,
/// Nommer une personne, demandes Nouveau et Répondu.
/// Détail en écran interne, Retour visible, réponse réelle.
class _SupportPlateformeSection extends StatefulWidget {
  const _SupportPlateformeSection({required this.onChangement});
  final VoidCallback onChangement;
  @override
  State<_SupportPlateformeSection> createState() =>
      _SupportPlateformeSectionState();
}

class _SupportPlateformeSectionState extends State<_SupportPlateformeSection> {
  late Future<List<Map<String, dynamic>>> _future;
  late Future<List<AccesPlateforme>> _accesFuture;
  String _requete = '';
  String _filtre = 'toutes';

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _future = api.getSupportPlateforme();
    _accesFuture = api.listerAccesPlateforme();
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      _future = api.getSupportPlateforme();
      _accesFuture = api.listerAccesPlateforme();
    });
    widget.onChangement();
  }

  Future<void> _ouvrirDemande(Map<String, dynamic> demande) async {
    final envoye = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _DetailAssistancePlateformeScreen(demande: demande),
      ),
    );
    if (envoye == true && mounted) _refresh();
  }

  Future<void> _nommer() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const _RolesPlateformeScreen(superAdmin: true),
      ),
    );
    if (mounted) _refresh();
  }

  Widget _titreSection(String titre, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titre,
              style: MaquetteTokens.texte(taille: 16.5, poids: FontWeight.w700),
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _quiGere() {
    return FutureBuilder<List<AccesPlateforme>>(
      future: _accesFuture,
      builder: (context, snapshot) {
        final acces = snapshot.data ?? const <AccesPlateforme>[];
        final responsables =
            acces
                .where(
                  (a) =>
                      a.estSuperAdmin ||
                      a.droits.contains('acces') ||
                      a.droits.contains('chiffres'),
                )
                .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _titreSection(
              'Qui gère',
              action: _BoutonActionPlateforme(
                cle: const ValueKey('assistance-nommer'),
                libelle: 'Nommer',
                onTap: _nommer,
              ),
            ),
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData)
              const _ChargementSquelettePlateforme()
            else if (responsables.isEmpty)
              const _VideCompactPlateforme(
                titre: 'Personne nommée',
                message: 'Nommez une personne pour aider.',
              )
            else
              _CarteListePlateforme(
                lignes: [
                  for (final a in responsables)
                    _LigneListePlateforme(
                      icone: a.estSuperAdmin ? 'settings' : 'users',
                      titre: a.nom,
                      sousTitre:
                          '${a.roleLabel}, Assistance, '
                          '${a.estSuperAdmin ? 'accès complet' : 'accès limité'}',
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        final chargement =
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final toutes = snapshot.data ?? const <Map<String, dynamic>>[];
        final demandes =
            toutes.where((d) {
              final repondue = d['statut'] == 'repondue';
              if (_filtre == 'nouvelles' && repondue) return false;
              if (_filtre == 'repondues' && !repondue) return false;
              final q = _requete.trim().toLowerCase();
              if (q.isEmpty) return true;
              return '${d['sujet']} ${d['eglise_nom']}'.toLowerCase().contains(
                q,
              );
            }).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
          children: [
            _RechercheFiltresPlateforme(
              titre: 'Assistance',
              total: demandes.length,
              onRecherche: (v) => setState(() => _requete = v),
              filtres: const [
                ('toutes', 'Toutes'),
                ('nouvelles', 'Nouvelles'),
                ('repondues', 'Répondues'),
              ],
              filtre: _filtre,
              onFiltre: (v) => setState(() => _filtre = v),
            ),
            if (chargement)
              const _ChargementSquelettePlateforme()
            else if (snapshot.hasError)
              AppError(message: '${snapshot.error}', onRetry: _refresh)
            else if (demandes.isEmpty)
              const _VideCompactPlateforme(
                titre: 'Aucune demande',
                message: 'Les demandes des églises apparaîtront ici.',
              )
            else
              _CarteListePlateforme(
                lignes: [
                  for (final demande in demandes)
                    _LigneListePlateforme(
                      icone: 'message-circle',
                      titre: '${demande['sujet'] ?? ''}',
                      sousTitre: '${demande['eglise_nom'] ?? ''}',
                      trailing: _PastilleStatutPlateforme(
                        texte:
                            demande['statut'] == 'repondue'
                                ? 'Répondu'
                                : 'Nouveau',
                      ),
                      onTap: () => _ouvrirDemande(demande),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            _quiGere(),
          ],
        );
      },
    );
  }
}

/// Détail demande Assistance, maquette exacte. Carte sujet,
/// formulaire Réponse, bouton Répondre, Retour visible.
class _DetailAssistancePlateformeScreen extends StatefulWidget {
  const _DetailAssistancePlateformeScreen({required this.demande});

  final Map<String, dynamic> demande;

  @override
  State<_DetailAssistancePlateformeScreen> createState() =>
      _DetailAssistancePlateformeScreenState();
}

class _DetailAssistancePlateformeScreenState
    extends State<_DetailAssistancePlateformeScreen> {
  late final TextEditingController _reponse = TextEditingController(
    text: '${widget.demande['reponse'] ?? ''}',
  );
  bool _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    _reponse.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    if (_reponse.text.trim().length < 2) {
      setState(() => _erreur = 'Écris ta réponse.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().api.repondreSupportPlateforme(
        '${widget.demande['id']}',
        _reponse.text.trim(),
      );
      if (!mounted) return;
      showSuccess(context, 'Réponse envoyée.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demande = widget.demande;
    final reponseExistante = '${demande['reponse'] ?? ''}'.trim();
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Demande'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${demande['sujet'] ?? ''}',
                  style: MaquetteTokens.texte(
                    taille: 16,
                    poids: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${demande['eglise_nom'] ?? ''}, '
                  '${_dateFrPlateforme('${demande['created_at'] ?? ''}')}',
                  style: MaquetteTokens.texte(
                    taille: 14.5,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${demande['message'] ?? ''}',
                  style: MaquetteTokens.texte(taille: 15),
                ),
                if (reponseExistante.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Réponse, ',
                          style: MaquetteTokens.texte(
                            taille: 15,
                            poids: FontWeight.w700,
                          ),
                        ),
                        TextSpan(
                          text: reponseExistante,
                          style: MaquetteTokens.texte(taille: 15),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Réponse',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _reponse,
                  minLines: 4,
                  maxLines: 6,
                  style: MaquetteTokens.texte(taille: 15),
                  decoration: InputDecoration(
                    hintText: 'Écris ta réponse',
                    hintStyle: MaquetteTokens.texte(
                      taille: 15,
                      couleur: MaquetteTokens.gris,
                    ),
                    filled: true,
                    fillColor: MaquetteTokens.blanc,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: MaquetteTokens.ligne),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: MaquetteTokens.ligne),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: MaquetteTokens.bleu,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                if (_erreur != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _erreur!,
                    style: MaquetteTokens.texte(
                      taille: 13,
                      poids: FontWeight.w600,
                      couleur: PaletteEsc.rouge,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
          _BoutonPrimairePlateforme(
            icone: 'send',
            libelle: _envoi ? 'Envoi…' : 'Répondre',
            onTap: _envoi ? null : _envoyer,
          ),
        ],
      ),
    );
  }
}

/// Ligne de liste maquette. Hauteur 60, cercle 40, icône 22.
/// Titre 15,5, sous-titre 13 gris, aucun signe à droite.
class _LigneListePlateforme extends StatelessWidget {
  const _LigneListePlateforme({
    required this.icone,
    required this.titre,
    this.sousTitre,
    this.trailing,
    this.onTap,
  });

  final String icone;
  final String titre;
  final String? sousTitre;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaquetteTokens.blanc,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: MaquetteTokens.surface,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: icone,
                    taille: 22,
                    couleur: MaquetteTokens.bleu,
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
                        taille: 15.5,
                        poids: FontWeight.w600,
                        hauteur: 1.28,
                      ),
                    ),
                    if (sousTitre != null && sousTitre!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          sousTitre!,
                          style: MaquetteTokens.texte(
                            taille: 13,
                            couleur: MaquetteTokens.gris,
                            hauteur: 1.28,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte liste maquette. Blanche, rayon 16, séparateurs pleine
/// largeur, marge basse 12.
class _CarteListePlateforme extends StatelessWidget {
  const _CarteListePlateforme({required this.lignes});

  final List<Widget> lignes;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < lignes.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: MaquetteTokens.ligne,
              ),
            lignes[i],
          ],
        ],
      ),
    );
  }
}

/// Bouton principal maquette. Hauteur 54, rayon 14, icône et
/// libellé centrés, ombre bleue douce.
class _BoutonPrimairePlateforme extends StatelessWidget {
  const _BoutonPrimairePlateforme({
    this.icone,
    required this.libelle,
    required this.onTap,
  });

  final String? icone;
  final String libelle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x471877F2),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          backgroundColor: MaquetteTokens.bleu,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: MaquetteTokens.texte(
            taille: 16,
            poids: FontWeight.w700,
            couleur: MaquetteTokens.blanc,
            hauteur: 1,
          ),
        ),
        onPressed: onTap,
        icon:
            icone == null
                ? null
                : IconeLucide(
                  nom: icone!,
                  taille: 22,
                  couleur: MaquetteTokens.blanc,
                ),
        label: Text(libelle),
      ),
    );
  }
}

/// Barre haute des écrans internes Plateforme. Retour en mot
/// visible, titre 18, aucun retour à la racine des onglets.
AppBarMaquette _barreRetourPlateforme(String titre, {List<Widget>? actions}) {
  return AppBarMaquette(
    automaticallyImplyLeading: false,
    leadingWidth: 76,
    leading: const RetourMotMaquette(),
    actions: actions,
    title: Text(
      titre,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: MaquetteTokens.texte(taille: 18, poids: FontWeight.w700),
    ),
  );
}

/// Menu avatar plateforme, maquette exacte. Titre Menu,
/// recherche, groupe Compte ouvert, Paramètres seulement.
class _MenuPlateformeSection extends StatefulWidget {
  const _MenuPlateformeSection({
    super.key,
    required this.superAdmin,
    required this.onOnglet,
    required this.onNotifications,
    required this.onExpirations,
    this.ecranInitial,
    this.onOuvrirEcran,
    this.onFermerEcran,
  });

  final bool superAdmin;
  final ValueChanged<int> onOnglet;
  final VoidCallback onNotifications;
  final VoidCallback onExpirations;
  final String? ecranInitial;
  final ValueChanged<String>? onOuvrirEcran;
  final VoidCallback? onFermerEcran;

  @override
  State<_MenuPlateformeSection> createState() => _MenuPlateformeSectionState();
}

class _MenuPlateformeSectionState extends State<_MenuPlateformeSection> {
  final _recherche = TextEditingController();
  final _cleParametres = GlobalKey<_ParametresPlateformeScreenState>();
  String _requete = '';
  String? _ecranOuvert;
  bool _ouvertureInitialeFaite = false;

  @override
  void initState() {
    super.initState();
    _ouvrirInitial();
  }

  @override
  void didUpdateWidget(covariant _MenuPlateformeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ecranInitial != widget.ecranInitial &&
        widget.ecranInitial != null &&
        _ecranOuvert == null) {
      _ouvertureInitialeFaite = false;
      _ouvrirInitial();
    }
  }

  void _ouvrirInitial() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _ouvertureInitialeFaite) return;
      _ouvertureInitialeFaite = true;
      final ecran = widget.ecranInitial;
      if (ecran != null) ouvrirRoute(ecran, notifier: false);
    });
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  bool ouvrirRoute(String route, {bool notifier = true}) {
    if (_ecranOuvert == route) return true;
    if (route == 'parametres') {
      _ouvrirParametres(notifier: notifier);
      return true;
    }
    if (route.startsWith('parametres/')) {
      final sousEcran = route.substring('parametres/'.length);
      if (_ecranOuvert == 'parametres') {
        return _cleParametres.currentState?.ouvrirRoute(
              sousEcran,
              notifier: notifier,
            ) ??
            false;
      }
      _ouvrirParametres(sousEcran: sousEcran, notifier: notifier);
      return true;
    }
    return false;
  }

  void _ouvrir(Widget ecran, {String? route, bool notifier = true}) {
    if (route != null) {
      _ecranOuvert = route;
      if (notifier) widget.onOuvrirEcran?.call(route);
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: route == null ? null : '/plateforme/menu/$route',
            ),
            builder: (_) => ecran,
          ),
        )
        .then((_) {
          if (!mounted || route == null) return;
          if (_ecranOuvert == route || _ecranOuvert == 'parametres') {
            _ecranOuvert = null;
            widget.onFermerEcran?.call();
          }
        });
  }

  void _ouvrirParametres({String? sousEcran, bool notifier = true}) {
    final route = sousEcran == null ? 'parametres' : 'parametres/$sousEcran';
    _ouvrir(
      _ParametresPlateformeScreen(
        key: _cleParametres,
        superAdmin: widget.superAdmin,
        ecranInitial: sousEcran,
        onOuvrirEcran: (sous) {
          _ecranOuvert = 'parametres/$sous';
          widget.onOuvrirEcran?.call(_ecranOuvert!);
        },
        onFermerEcran: () {
          _ecranOuvert = 'parametres';
          widget.onOuvrirEcran?.call('parametres');
        },
      ),
      route: route,
      notifier: notifier,
    );
  }

  List<(String, String, VoidCallback)> _entreesRecherche() {
    final entrees = <(String, String, VoidCallback)>[
      if (widget.superAdmin) ...[
        ('Églises clientes', 'Plateforme', () => widget.onOnglet(1)),
        ('Essais en cours', 'Plateforme', () => widget.onOnglet(1)),
        ('Expirations proches', 'Plateforme', widget.onExpirations),
        ('Codes promo', 'Plateforme', () => widget.onOnglet(2)),
        ('Créer un code promo', 'Codes promo', () => widget.onOnglet(2)),
        ('Factures', 'Plateforme', () => widget.onOnglet(3)),
        ('Revenus', 'Plateforme', () => widget.onOnglet(3)),
        ('Assistance', 'Plateforme', () => widget.onOnglet(4)),
        ('Notifications', 'Cloche', widget.onNotifications),
      ],
      ('Paramètres', 'Menu', _ouvrirParametres),
      (
        'Sécurité',
        'Paramètres',
        () => _ouvrirParametres(sousEcran: 'securite'),
      ),
      ('Face ID', 'Paramètres', () => _ouvrirParametres(sousEcran: 'securite')),
      (
        'Code PIN',
        'Paramètres',
        () => _ouvrirParametres(sousEcran: 'securite'),
      ),
      (
        'Rôles et responsables',
        'Paramètres',
        () => _ouvrirParametres(sousEcran: 'roles'),
      ),
      (
        'Réglages plateforme',
        'Paramètres',
        () => _ouvrirParametres(sousEcran: 'reglages'),
      ),
      (
        'Prix des offres',
        'Menu',
        () => _ouvrirParametres(sousEcran: 'reglages'),
      ),
    ];
    final q = _requete.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return entrees
        .where((e) => '${e.$1} ${e.$2}'.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final resultats = _entreesRecherche();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
          child: Text(
            'Menu',
            maxLines: 1,
            style: MaquetteTokens.texte(
              taille: 24,
              poids: FontWeight.w700,
              hauteur: 1.2,
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: MaquetteTokens.blanc,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const SizedBox(width: 13),
              const IconeLucide(
                nom: 'search',
                taille: 22,
                couleur: MaquetteTokens.gris,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _recherche,
                  onChanged: (v) => setState(() => _requete = v),
                  style: MaquetteTokens.texte(taille: 15),
                  decoration: InputDecoration(
                    hintText: 'Rechercher',
                    hintStyle: MaquetteTokens.texte(
                      taille: 15,
                      couleur: MaquetteTokens.gris,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_requete.trim().isNotEmpty)
          if (resultats.isEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
              decoration: BoxDecoration(
                color: MaquetteTokens.blanc,
                borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
              ),
              child: Text(
                'Rien trouvé',
                textAlign: TextAlign.center,
                style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w700),
              ),
            )
          else
            _CarteListePlateforme(
              lignes: [
                for (final entree in resultats)
                  _LigneListePlateforme(
                    icone: 'search',
                    titre: entree.$1,
                    sousTitre: entree.$2,
                    onTap: entree.$3,
                  ),
              ],
            ),
        MaquetteGroupeMenu(
          icone: 'wallet',
          titre: 'Compte',
          lignes: [
            MaquetteLigneMenu(
              icone: 'settings',
              titre: 'Paramètres',
              onTap: _ouvrirParametres,
            ),
          ],
        ),
      ],
    );
  }
}

/// Paramètres Plateforme, maquette exacte. Liste blanche,
/// Sécurité, Rôles, Réglages, déconnexion. Retour visible.
class _ParametresPlateformeScreen extends StatefulWidget {
  const _ParametresPlateformeScreen({
    super.key,
    required this.superAdmin,
    this.ecranInitial,
    this.onOuvrirEcran,
    this.onFermerEcran,
  });

  final bool superAdmin;
  final String? ecranInitial;
  final ValueChanged<String>? onOuvrirEcran;
  final VoidCallback? onFermerEcran;

  @override
  State<_ParametresPlateformeScreen> createState() =>
      _ParametresPlateformeScreenState();
}

class _ParametresPlateformeScreenState
    extends State<_ParametresPlateformeScreen> {
  String? _ecranOuvert;
  bool _ouvertureInitialeFaite = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _ouvertureInitialeFaite) return;
      _ouvertureInitialeFaite = true;
      final ecran = widget.ecranInitial;
      if (ecran != null) ouvrirRoute(ecran, notifier: false);
    });
  }

  bool ouvrirRoute(String route, {bool notifier = true}) {
    if (_ecranOuvert == route) return true;
    final verrouillage = context.read<VerrouillageSecurite?>();
    final ecran = switch (route) {
      'securite' => ecranReglagesVerrouillage(verrouillage),
      'roles' => _RolesPlateformeScreen(superAdmin: widget.superAdmin),
      'reglages' => _ReglagesPlateformeScreen(superAdmin: widget.superAdmin),
      'a-propos' => const AProposScreen(),
      'langue' => const LangueDonneesScreen(),
      _ => null,
    };
    if (ecran == null) return false;
    _ouvrir(context, ecran, route: route, notifier: notifier);
    return true;
  }

  void _ouvrir(
    BuildContext context,
    Widget ecran, {
    String? route,
    bool notifier = true,
  }) {
    if (route != null) {
      _ecranOuvert = route;
      if (notifier) widget.onOuvrirEcran?.call(route);
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: route == null ? null : '/plateforme/menu/parametres/$route',
            ),
            builder: (_) => ecran,
          ),
        )
        .then((_) {
          if (!mounted || route == null || _ecranOuvert != route) return;
          _ecranOuvert = null;
          widget.onFermerEcran?.call();
        });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final verrouillage = context.watch<VerrouillageSecurite?>();
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Paramètres'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          _CarteListePlateforme(
            lignes: [
              _LigneListePlateforme(
                icone: 'lock',
                titre: 'Sécurité',
                sousTitre: sousTitreVerrouillage(verrouillage),
                onTap:
                    () => _ouvrir(
                      context,
                      ecranReglagesVerrouillage(verrouillage),
                      route: 'securite',
                    ),
              ),
              _LigneListePlateforme(
                icone: 'users',
                titre: 'Rôles et responsables',
                onTap:
                    () => _ouvrir(
                      context,
                      _RolesPlateformeScreen(superAdmin: widget.superAdmin),
                      route: 'roles',
                    ),
              ),
              _LigneListePlateforme(
                icone: 'sliders-horizontal',
                titre: 'Réglages plateforme',
                onTap:
                    () => _ouvrir(
                      context,
                      _ReglagesPlateformeScreen(superAdmin: widget.superAdmin),
                      route: 'reglages',
                    ),
              ),
              _LigneListePlateforme(
                icone: 'church',
                titre: 'À propos',
                onTap:
                    () => _ouvrir(
                      context,
                      const AProposScreen(),
                      route: 'a-propos',
                    ),
              ),
              _LigneListePlateforme(
                icone: 'book-open',
                titre: 'Langue',
                sousTitre: 'Français, English',
                onTap:
                    () => _ouvrir(
                      context,
                      const LangueDonneesScreen(),
                      route: 'langue',
                    ),
              ),
              _LigneListePlateforme(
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

/// Rôles et responsables Plateforme. Accès réels gardés,
/// ajout et révocation branchés, Retour visible.
class _RolesPlateformeScreen extends StatelessWidget {
  const _RolesPlateformeScreen({required this.superAdmin});

  final bool superAdmin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Rôles et responsables'),
      body:
          superAdmin
              ? const SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(14, 14, 14, 96),
                child: _AccesPlateformeSection(afficherTitre: false),
              )
              : const Padding(
                padding: EdgeInsets.fromLTRB(14, 14, 14, 96),
                child: _CarteListePlateforme(
                  lignes: [
                    _LigneListePlateforme(
                      icone: 'users',
                      titre: 'Aide Plateforme',
                      sousTitre: 'Lecture seule',
                    ),
                  ],
                ),
              ),
    );
  }
}

/// Réglages plateforme, maquette exacte. Valeurs serveur réelles,
/// Enregistrer réel, aucun faux bouton.
class _ReglagesPlateformeScreen extends StatefulWidget {
  const _ReglagesPlateformeScreen({required this.superAdmin});

  final bool superAdmin;

  @override
  State<_ReglagesPlateformeScreen> createState() =>
      _ReglagesPlateformeScreenState();
}

class _ReglagesPlateformeScreenState extends State<_ReglagesPlateformeScreen> {
  final _offre1 = TextEditingController();
  final _offre3 = TextEditingController();
  final _offre10 = TextEditingController();
  final _essai = TextEditingController();
  final _grace = TextEditingController();
  final _pack5 = TextEditingController();
  final _pack10 = TextEditingController();
  final _pack25 = TextEditingController();
  List<PlanAbonnement> _plans = [];
  final Map<String, TextEditingController> _prixPlans = {};
  final Map<String, TextEditingController> _membresPlans = {};
  bool _chargement = true;
  bool _envoi = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _offre1.dispose();
    _offre3.dispose();
    _offre10.dispose();
    _essai.dispose();
    _grace.dispose();
    _pack5.dispose();
    _pack10.dispose();
    _pack25.dispose();
    for (final c in _prixPlans.values) {
      c.dispose();
    }
    for (final c in _membresPlans.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _montant(int valeur) {
    final brut = '$valeur';
    final buffer = StringBuffer();
    for (var i = 0; i < brut.length; i++) {
      if (i > 0 && (brut.length - i) % 3 == 0) buffer.write(' ');
      buffer.write(brut[i]);
    }
    return buffer.toString();
  }

  void _remplir(ReglagesPlateforme r) {
    _offre1.text = _montant(r.offre1AnFcfa);
    _offre3.text = _montant(r.offre3AnsFcfa);
    _offre10.text = _montant(r.offre10AnsFcfa);
    _essai.text = '${r.essaiJours}';
    _grace.text = '5';
    _pack5.text = _montant(r.pack5GoFcfa);
    _pack10.text = _montant(r.pack10GoFcfa);
    _pack25.text = _montant(r.pack25GoFcfa);
    _plans = r.plans;
    for (final plan in r.plans) {
      (_prixPlans[plan.code] ??= TextEditingController()).text = _montant(
        plan.prixAnnuelFcfa,
      );
      (_membresPlans[plan.code] ??= TextEditingController()).text =
          plan.membresMax == null ? '' : _montant(plan.membresMax!);
    }
  }

  Future<void> _charger() async {
    try {
      final r = await context.read<AppState>().api.getReglagesPlateforme();
      if (!mounted) return;
      setState(() {
        _remplir(r);
        _chargement = false;
        _erreur = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = messageErreurSimple(e);
      });
    }
  }

  int? _nombre(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), ''));

  Future<void> _enregistrer() async {
    final offre1 = _nombre(_offre1);
    final offre3 = _nombre(_offre3);
    final offre10 = _nombre(_offre10);
    final essai = _nombre(_essai);
    final grace = _nombre(_grace);
    final pack5 = _nombre(_pack5);
    final pack10 = _nombre(_pack10);
    final pack25 = _nombre(_pack25);
    if (offre1 == null ||
        offre3 == null ||
        offre10 == null ||
        essai == null ||
        grace == null ||
        pack5 == null ||
        pack10 == null ||
        pack25 == null ||
        offre1 < 1000 ||
        offre3 < 1000 ||
        offre10 < 1000 ||
        essai > 365 ||
        grace != 5) {
      setState(() => _erreur = 'Valeurs invalides.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final r = await context
          .read<AppState>()
          .api
          .enregistrerReglagesPlateforme(
            ReglagesPlateforme(
              offre1AnFcfa: offre1,
              offre3AnsFcfa: offre3,
              offre10AnsFcfa: offre10,
              essaiJours: essai,
              graceJours: 5,
              pack5GoFcfa: pack5,
              pack10GoFcfa: pack10,
              pack25GoFcfa: pack25,
              plans: [
                for (final plan in _plans)
                  PlanAbonnement(
                    code: plan.code,
                    nom: plan.nom,
                    membresMax:
                        plan.membresMax == null
                            ? null
                            : _nombre(_membresPlans[plan.code]!),
                    annexesMax: plan.annexesMax,
                    stockageOctets: plan.stockageOctets,
                    prixAnnuelFcfa:
                        _nombre(_prixPlans[plan.code]!) ?? plan.prixAnnuelFcfa,
                    publicationEnseignements: plan.publicationEnseignements,
                  ),
              ],
            ),
          );
      if (!mounted) return;
      setState(() => _remplir(r));
      showSuccess(context, 'Réglages enregistrés.');
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _champ(String libelle, TextEditingController controleur) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            libelle,
            style: MaquetteTokens.texte(
              taille: 13.5,
              poids: FontWeight.w600,
              couleur: MaquetteTokens.gris,
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            controller: controleur,
            enabled: widget.superAdmin && !_envoi,
            keyboardType: TextInputType.number,
            style: MaquetteTokens.texte(taille: 16),
            decoration: InputDecoration(
              filled: true,
              fillColor: MaquetteTokens.blanc,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 15,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: MaquetteTokens.ligne),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: MaquetteTokens.ligne),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: MaquetteTokens.bleu),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Réglages plateforme'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          if (_chargement)
            const AppLoading()
          else ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              decoration: BoxDecoration(
                color: MaquetteTokens.blanc,
                borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final plan in _plans) ...[
                    Text(
                      plan.nom,
                      style: MaquetteTokens.texte(
                        taille: 16,
                        poids: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (plan.membresMax != null)
                      _champ('Membres maximum', _membresPlans[plan.code]!),
                    _champ('Prix annuel, FCFA', _prixPlans[plan.code]!),
                  ],
                  Text(
                    'Packs d’espace',
                    style: MaquetteTokens.texte(
                      taille: 16,
                      poids: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _champ('Pack 5 Go, FCFA par an', _pack5),
                  _champ('Pack 10 Go, FCFA par an', _pack10),
                  _champ('Pack 25 Go, FCFA par an', _pack25),
                  _champ('Grâce non renouvellement, jours', _grace),
                ],
              ),
            ),
            if (_erreur != null) ...[
              Text(
                _erreur!,
                style: MaquetteTokens.texte(
                  taille: 13.5,
                  poids: FontWeight.w600,
                  couleur: PaletteEsc.rouge,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.superAdmin)
              _BoutonPrimairePlateforme(
                libelle: _envoi ? 'Enregistrement…' : 'Enregistrer',
                onTap: _envoi ? null : _enregistrer,
              ),
            if (widget.superAdmin) ...[
              const SizedBox(height: 18),
              MaquetteGroupeMenu(
                icone: 'trash-2',
                titre: 'Comptes TEST',
                lignes: [
                  MaquetteLigneMenu(
                    icone: 'trash-2',
                    titre: 'Nettoyage des comptes TEST',
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder:
                                (_) => Scaffold(
                                  backgroundColor: MaquetteTokens.surface,
                                  appBar: _barreRetourPlateforme('Nettoyage'),
                                  body: const SingleChildScrollView(
                                    padding: EdgeInsets.fromLTRB(
                                      14,
                                      14,
                                      14,
                                      96,
                                    ),
                                    child: _NettoyageTestSection(),
                                  ),
                                ),
                          ),
                        ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
