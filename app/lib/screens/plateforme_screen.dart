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
import 'pare_feu_screen.dart';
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
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
    'À': 'A',
    'Á': 'A',
    'Â': 'A',
    'Ã': 'A',
    'Ä': 'A',
    'Å': 'A',
    'È': 'E',
    'É': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'Ì': 'I',
    'Í': 'I',
    'Î': 'I',
    'Ï': 'I',
    'Ò': 'O',
    'Ó': 'O',
    'Ô': 'O',
    'Õ': 'O',
    'Ö': 'O',
    'Ù': 'U',
    'Ú': 'U',
    'Û': 'U',
    'Ü': 'U',
    'Ý': 'Y',
    'Ÿ': 'Y',
    'Ç': 'C',
    'Ñ': 'N',
    'Æ': 'AE',
    'Œ': 'OE',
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
        toutes.where((e) => e['parent_church_id'] == null).toList()..sort(
          (a, b) =>
              '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'),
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
                                  cle: const ValueKey('accueil-pare-feu'),
                                  libelle: 'Pare-feu',
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const PlateformePareFeuScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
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
      'Programmé' => (const Color(0xFFFFF3CD), const Color(0xFF8A6D00)),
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

/// Codes promo programmés, espace smart compact.
/// Essentiel visible, détails repliés, petits boutons 44.
String _clePromo(Object? valeur) => _normaliserCodePromo(
  '${valeur ?? ''}',
).toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

DateTime? _datePromo(Object? valeur, {bool finJour = false}) {
  final brut = '${valeur ?? ''}'.trim();
  if (brut.isEmpty) return null;
  final date = DateTime.tryParse(brut);
  if (date == null) return null;
  final locale = date.toLocal();
  if (finJour && brut.length == 10) {
    return DateTime(locale.year, locale.month, locale.day, 23, 59, 59);
  }
  return locale;
}

DateTime _anneeSuivantePromo(DateTime date) {
  final dernier = DateTime(date.year + 1, date.month + 1, 0).day;
  return DateTime(
    date.year + 1,
    date.month,
    date.day.clamp(1, dernier),
    date.hour,
    date.minute,
    date.second,
  );
}

/// Période du cycle, serveur d'abord, calcul local en repli.
(DateTime?, DateTime?) _periodePromo(Map<String, dynamic> promo) {
  var debut =
      _datePromo(promo['cycle_debut']) ??
      _datePromo(promo['debut_at']) ??
      _datePromo(promo['date_debut']);
  var fin =
      _datePromo(promo['cycle_fin']) ??
      _datePromo(promo['fin_at']) ??
      _datePromo(promo['date_fin'], finJour: true);
  // Repli local seulement, cycle serveur absent et répétition.
  if (promo['cycle_debut'] == null &&
      promo['repetition_annuelle'] == true &&
      debut != null &&
      fin != null) {
    final maintenant = DateTime.now();
    while (fin!.isBefore(maintenant)) {
      debut = _anneeSuivantePromo(debut!);
      fin = _anneeSuivantePromo(fin);
    }
  }
  return (debut, fin);
}

/// État serveur reconnu, sinon calcul local complet.
String _etatCodePromo(Map<String, dynamic> promo) {
  final serveur = switch (_clePromo(promo['etat'])) {
    'programme' || 'programmee' || 'a_venir' => 'programme',
    'actif' || 'active' || 'en_cours' => 'actif',
    'pause' || 'en_pause' || 'desactive' || 'desactivee' => 'pause',
    'termine' || 'terminee' || 'expire' || 'expiree' => 'termine',
    'archive' || 'archivee' => 'archive',
    _ => null,
  };
  if (serveur != null) return serveur;
  if (promo['archive_at'] != null) return 'archive';
  if (promo['actif'] != true) return 'pause';
  final (debut, fin) = _periodePromo(promo);
  final maintenant = DateTime.now();
  if (debut != null && maintenant.isBefore(debut)) return 'programme';
  if (fin != null && maintenant.isAfter(fin)) return 'termine';
  return 'actif';
}

String _libelleEtatPromo(String etat) => switch (etat) {
  'programme' => 'Programmé',
  'actif' => 'Actif',
  'pause' => 'En pause',
  'termine' => 'Terminé',
  'archive' => 'Archivé',
  _ => etat,
};

String _dateCourtePromo(DateTime? date, {bool heure = false}) {
  if (date == null) return 'à choisir';
  const mois = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  final jour = '${date.day} ${mois[date.month - 1]} ${date.year}';
  if (!heure) return jour;
  final h = date.hour.toString().padLeft(2, '0');
  final m = date.minute.toString().padLeft(2, '0');
  return '$jour, $h h $m';
}

String _periodeCourtePromo(Map<String, dynamic> promo) {
  final (debut, fin) = _periodePromo(promo);
  if (debut == null && fin == null) return 'Période non définie';
  if (debut == null) return "Jusqu'au ${_dateCourtePromo(fin)}";
  if (fin == null) return 'Dès le ${_dateCourtePromo(debut)}';
  return '${_dateCourtePromo(debut)} au ${_dateCourtePromo(fin)}';
}

String _reductionPromo(Map<String, dynamic> promo) =>
    promo['type_reduction'] == 'pourcentage'
        ? '−${promo['valeur']} %'
        : '−${formatFcfa((promo['valeur'] as num?)?.toInt() ?? 0)}';

List<String> _listePromo(Object? valeur) {
  if (valeur is List) {
    return valeur
        .map(
          (e) =>
              e is Map
                  ? '${e['nom'] ?? e['nom_temple'] ?? e['id'] ?? ''}'
                  : '$e',
        )
        .where((e) => e.trim().isNotEmpty)
        .toList();
  }
  if (valeur is String && valeur.trim().isNotEmpty) {
    return valeur.split(',').map((e) => e.trim()).toList();
  }
  return const [];
}

const _plansPromo = <(String, String)>[
  ('mission', 'Mission'),
  ('base', 'Base'),
  ('croissance', 'Croissance'),
  ('grande', 'Grande'),
  ('reseau', 'Réseau'),
  ('gratuit', 'Gratuit'),
];

String _libellePlanPromo(String plan) {
  final cle = _clePromo(plan);
  for (final (valeur, libelle) in _plansPromo) {
    if (valeur == cle) return libelle;
  }
  return plan;
}

String _plansLibellePromo(Map<String, dynamic> promo) {
  final plans = _listePromo(promo['plans_cibles']);
  if (plans.isEmpty) return 'Tous les plans';
  return plans.map(_libellePlanPromo).join(', ');
}

String _cibleLibellePromo(Object? cible) => switch (_clePromo(cible)) {
  '' || 'toutes' || 'toutes_eglises' => 'Toutes les églises',
  'nouvelles' => 'Nouvelles églises',
  'essai' || 'en_essai' => 'Églises en essai',
  'abonnees' || 'abonne' => 'Églises abonnées',
  'choisir' || 'selection' || 'choisies' => 'Églises choisies',
  _ => '$cible',
};

String _usagesPromo(Map<String, dynamic> promo) {
  final cycle =
      (promo['utilisations_cycle'] as num?)?.toInt() ??
      (promo['utilisations'] as num?)?.toInt() ??
      0;
  final max = promo['utilisations_max'];
  return max == null ? '$cycle usages' : '$cycle sur $max usages';
}

/// Petit bouton compact, zone tactile 44 minimum.
class _PetitBoutonPromo extends StatelessWidget {
  const _PetitBoutonPromo({
    required this.libelle,
    required this.onTap,
    this.cle,
    this.principal = false,
    this.danger = false,
    this.icone,
    this.hauteur = 44,
  });

  final String libelle;
  final VoidCallback? onTap;
  final Key? cle;
  final bool principal;
  final bool danger;
  final String? icone;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    final fond =
        principal
            ? MaquetteTokens.bleu
            : danger
            ? const Color(0xFFFEE2E2)
            : PaletteEsc.bleuPale;
    final couleur =
        principal
            ? MaquetteTokens.blanc
            : danger
            ? const Color(0xFF991B1B)
            : MaquetteTokens.bleuFonce;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: IntrinsicWidth(
        child: Material(
          color: fond,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            key: cle,
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Container(
              height: hauteur,
              constraints: const BoxConstraints(minWidth: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icone != null) ...[
                    IconeLucide(nom: icone!, taille: 17, couleur: couleur),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      libelle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(
                        taille: 13,
                        poids: FontWeight.w700,
                        couleur: couleur,
                        hauteur: 1,
                      ),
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
}

/// Chip compact sélectionnable, hauteur 44.
class _ChipPromo extends StatelessWidget {
  const _ChipPromo({
    required this.libelle,
    required this.actif,
    required this.onTap,
    this.cle,
  });

  final String libelle;
  final bool actif;
  final VoidCallback onTap;
  final Key? cle;

  @override
  Widget build(BuildContext context) {
    return IntrinsicWidth(
      child: Material(
        color: actif ? MaquetteTokens.bleu : MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: cle,
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            height: 44,
            constraints: const BoxConstraints(minWidth: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Text(
              libelle,
              maxLines: 1,
              style: MaquetteTokens.texte(
                taille: 13,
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
}

/// Section repliable compacte, résumé visible, détail au toucher.
class _SectionRepliablePromo extends StatelessWidget {
  const _SectionRepliablePromo({
    required this.titre,
    required this.resume,
    required this.ouvert,
    required this.onBasculer,
    required this.child,
    this.cle,
    this.erreur = false,
  });

  final String titre;
  final String resume;
  final bool ouvert;
  final VoidCallback onBasculer;
  final Widget child;
  final Key? cle;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: MaquetteTokens.blanc,
            child: InkWell(
              key: cle,
              onTap: onBasculer,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            titre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 14,
                              poids: FontWeight.w700,
                              hauteur: 1.15,
                            ),
                          ),
                          Text(
                            resume,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 12,
                              couleur:
                                  erreur
                                      ? PaletteEsc.rouge
                                      : MaquetteTokens.gris,
                              hauteur: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconeLucide(
                      nom: ouvert ? 'chevron-up' : 'chevron-down',
                      taille: 20,
                      couleur: MaquetteTokens.gris,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (ouvert)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

class _CodesPromoSection extends StatefulWidget {
  const _CodesPromoSection({super.key});
  @override
  State<_CodesPromoSection> createState() => _CodesPromoSectionState();
}

class _CodesPromoSectionState extends State<_CodesPromoSection> {
  late Future<List<Map<String, dynamic>>> _future;
  String _requete = '';
  String _filtre = 'tous';
  final Set<String> _actionsEnCours = {};

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  }

  void _refresh() => setState(() {
    _future = context.read<AppState>().api.getCodesPromoPlateforme();
  });

  Future<void> _ouvrirDetail(Map<String, dynamic> promo) async {
    final change = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _DetailCodePromoScreen(promo: promo),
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

  Future<void> _action(Map<String, dynamic> promo, String action) async {
    final id = '${promo['id']}';
    setState(() => _actionsEnCours.add(id));
    try {
      await context.read<AppState>().api.actionCodePromoPlateforme(id, action);
      if (!mounted) return;
      showSuccess(context, switch (action) {
        'pause' => 'Code mis en pause.',
        'reprendre' => 'Code repris.',
        'dupliquer' => 'Copie créée.',
        'archiver' => 'Code archivé.',
        _ => 'Code mis à jour.',
      });
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _actionsEnCours.remove(id));
    }
  }

  Widget _carte(Map<String, dynamic> promo) {
    final etat = _etatCodePromo(promo);
    final id = '${promo['id']}';
    final occupe = _actionsEnCours.contains(id);
    return Container(
      key: ValueKey('promo-carte-$id'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('promo-ouvrir-$id'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => _ouvrirDetail(promo),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: PaletteEsc.bleuPale,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: IconeLucide(
                          nom: 'tag',
                          taille: 19,
                          couleur: MaquetteTokens.bleu,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${promo['code'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 15,
                              poids: FontWeight.w800,
                              hauteur: 1.2,
                            ),
                          ),
                          Text(
                            '${_reductionPromo(promo)}, ${_periodeCourtePromo(promo)}',
                            maxLines: 2,
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              couleur: MaquetteTokens.gris,
                              hauteur: 1.25,
                            ),
                          ),
                          Text(
                            '${_usagesPromo(promo)}'
                            '${promo['repetition_annuelle'] == true ? ', chaque année' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              couleur: MaquetteTokens.gris,
                              hauteur: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PastilleStatutPlateforme(texte: _libelleEtatPromo(etat)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (etat == 'pause')
                _PetitBoutonPromo(
                  cle: ValueKey('promo-reprendre-$id'),
                  libelle: 'Reprendre',
                  onTap: occupe ? null : () => _action(promo, 'reprendre'),
                )
              else if (etat == 'actif' || etat == 'programme')
                _PetitBoutonPromo(
                  cle: ValueKey('promo-pause-$id'),
                  libelle: 'Pause',
                  onTap: occupe ? null : () => _action(promo, 'pause'),
                ),
              _PetitBoutonPromo(
                cle: ValueKey('promo-dupliquer-$id'),
                libelle: 'Dupliquer',
                onTap: occupe ? null : () => _action(promo, 'dupliquer'),
              ),
              if (etat != 'archive')
                _PetitBoutonPromo(
                  cle: ValueKey('promo-archiver-$id'),
                  libelle: 'Archiver',
                  danger: true,
                  onTap: occupe ? null : () => _action(promo, 'archiver'),
                ),
            ],
          ),
        ],
      ),
    );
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
            final requete = _requete.trim().toLowerCase();
            final codes =
                tous.where((promo) {
                  final etat = _etatCodePromo(promo);
                  final filtreOk = switch (_filtre) {
                    'programmes' => etat == 'programme',
                    'actifs' => etat == 'actif',
                    'pause' => etat == 'pause',
                    'termines' => etat == 'termine',
                    'archives' => etat == 'archive',
                    _ => true,
                  };
                  if (!filtreOk) return false;
                  return requete.isEmpty ||
                      '${promo['code']}'.toLowerCase().contains(requete);
                }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Codes promo (${codes.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MaquetteTokens.texte(
                          taille: 20,
                          poids: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PetitBoutonPromo(
                      cle: const ValueKey('codes-nouveau-code-promo'),
                      libelle: 'Programmer',
                      icone: 'plus',
                      principal: true,
                      onTap: _ouvrirNouveau,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('promo-recherche'),
                  onChanged: (v) => setState(() => _requete = v),
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher un code',
                    prefixIcon: Icon(Icons.search),
                    filled: true,
                    fillColor: MaquetteTokens.blanc,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (valeur, libelle) in const [
                      ('tous', 'Tous'),
                      ('programmes', 'Programmés'),
                      ('actifs', 'Actifs'),
                      ('pause', 'En pause'),
                      ('termines', 'Terminés'),
                      ('archives', 'Archivés'),
                    ])
                      _ChipPromo(
                        cle: ValueKey('promo-filtre-$valeur'),
                        libelle: libelle,
                        actif: _filtre == valeur,
                        onTap: () => setState(() => _filtre = valeur),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (codes.isEmpty)
                  const _VideCompactPlateforme(
                    titre: 'Aucun code promo',
                    message: 'Programmez un code avec le bouton Programmer.',
                  )
                else
                  for (final promo in codes) _carte(promo),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Détail compact, essentiel visible, sections repliées.
class _DetailCodePromoScreen extends StatefulWidget {
  const _DetailCodePromoScreen({required this.promo});

  final Map<String, dynamic> promo;

  @override
  State<_DetailCodePromoScreen> createState() => _DetailCodePromoScreenState();
}

class _DetailCodePromoScreenState extends State<_DetailCodePromoScreen> {
  late Map<String, dynamic> _promo = Map<String, dynamic>.of(widget.promo);
  bool _envoi = false;
  bool _change = false;
  final Set<String> _ouvertes = {};

  String get _code => '${_promo['code'] ?? ''}';
  String get _etat => _etatCodePromo(_promo);

  Widget _ligne(String libelle, String valeur) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              libelle,
              style: MaquetteTokens.texte(
                taille: 13,
                couleur: MaquetteTokens.gris,
                hauteur: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              valeur,
              textAlign: TextAlign.right,
              style: MaquetteTokens.texte(
                taille: 13.5,
                poids: FontWeight.w600,
                hauteur: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String cle, String titre, String resume, Widget child) {
    return _SectionRepliablePromo(
      cle: ValueKey('promo-section-$cle'),
      titre: titre,
      resume: resume,
      ouvert: _ouvertes.contains(cle),
      onBasculer:
          () => setState(() {
            _ouvertes.contains(cle)
                ? _ouvertes.remove(cle)
                : _ouvertes.add(cle);
          }),
      child: child,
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

  void _ajouterHistoriqueLocal(String action) {
    final brut = _promo['historique'];
    final liste =
        brut is List
            ? brut
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
    liste.insert(0, {
      'action': action,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'details': '',
    });
    _promo['historique'] = liste;
  }

  Future<void> _action(String action) async {
    setState(() => _envoi = true);
    try {
      final reponse = await context
          .read<AppState>()
          .api
          .actionCodePromoPlateforme('${_promo['id']}', action);
      if (!mounted) return;
      setState(() {
        _change = true;
        if (action != 'dupliquer') {
          final item = reponse['item'] ?? reponse['promo'] ?? reponse;
          if (item is Map && item['id'] != null) {
            _promo = {..._promo, ...Map<String, dynamic>.from(item)};
          } else {
            if (action == 'pause') {
              _promo['actif'] = false;
              _promo['etat'] = 'pause';
            } else if (action == 'reprendre') {
              _promo['actif'] = true;
              _promo.remove('etat');
            } else if (action == 'archiver') {
              _promo['actif'] = false;
              _promo['etat'] = 'archive';
              _promo['archive_at'] = DateTime.now().toUtc().toIso8601String();
            }
            _ajouterHistoriqueLocal(action);
          }
        }
      });
      showSuccess(context, switch (action) {
        'pause' => 'Code mis en pause.',
        'reprendre' => 'Code repris.',
        'dupliquer' => 'Copie créée.',
        'archiver' => 'Code archivé.',
        _ => 'Code mis à jour.',
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  String _historiqueLibelle(Object? action) => switch (_clePromo(action)) {
    'creation' || 'cree' || 'programme' => 'Création',
    'pause' => 'Pause',
    'reprendre' || 'reprise' => 'Reprise',
    'dupliquer' || 'duplication' => 'Duplication',
    'archiver' || 'archivage' => 'Archivage',
    _ => '$action',
  };

  @override
  Widget build(BuildContext context) {
    final (debut, fin) = _periodePromo(_promo);
    final eglises = _listePromo(_promo['eglises_cibles']);
    final historiqueBrut = _promo['historique'];
    final historique =
        historiqueBrut is List
            ? historiqueBrut.whereType<Map>().toList()
            : const <Map>[];
    final notification = _promo['notification_active'] == true;
    final avantJours =
        (_promo['notification_avant_jours'] as num?)?.toInt() ?? 0;
    final moment = avantJours == 0 ? 'au début' : '$avantJours jours avant';
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_change);
      },
      child: Scaffold(
        backgroundColor: MaquetteTokens.surface,
        appBar: _barreRetourPlateforme('Code promo'),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                color: MaquetteTokens.blanc,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MaquetteTokens.texte(
                                taille: 19,
                                poids: FontWeight.w800,
                                hauteur: 1.15,
                              ),
                            ),
                            Text(
                              '${_reductionPromo(_promo)}, '
                              '${_periodeCourtePromo(_promo)}',
                              style: MaquetteTokens.texte(
                                taille: 13,
                                couleur: MaquetteTokens.gris,
                                hauteur: 1.3,
                              ),
                            ),
                            Text(
                              _usagesPromo(_promo),
                              style: MaquetteTokens.texte(
                                taille: 13,
                                couleur: MaquetteTokens.gris,
                                hauteur: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _PastilleStatutPlateforme(
                        texte: _libelleEtatPromo(_etat),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _PetitBoutonPromo(
                        cle: const ValueKey('promo-detail-copier'),
                        libelle: 'Copier',
                        icone: 'copy',
                        onTap: _copier,
                      ),
                      _PetitBoutonPromo(
                        cle: const ValueKey('promo-detail-partager'),
                        libelle: 'Partager',
                        icone: 'send',
                        onTap: _partager,
                      ),
                      if (_etat == 'pause')
                        _PetitBoutonPromo(
                          cle: const ValueKey('promo-detail-reprendre'),
                          libelle: 'Reprendre',
                          onTap: _envoi ? null : () => _action('reprendre'),
                        )
                      else if (_etat == 'actif' || _etat == 'programme')
                        _PetitBoutonPromo(
                          cle: const ValueKey('promo-detail-pause'),
                          libelle: 'Pause',
                          onTap: _envoi ? null : () => _action('pause'),
                        ),
                      _PetitBoutonPromo(
                        cle: const ValueKey('promo-detail-dupliquer'),
                        libelle: 'Dupliquer',
                        onTap: _envoi ? null : () => _action('dupliquer'),
                      ),
                      if (_etat != 'archive')
                        _PetitBoutonPromo(
                          cle: const ValueKey('promo-detail-archiver'),
                          libelle: 'Archiver',
                          danger: true,
                          onTap: _envoi ? null : () => _action('archiver'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _section(
              'periode',
              'Période',
              _periodeCourtePromo(_promo),
              Column(
                children: [
                  _ligne('Début', _dateCourtePromo(debut, heure: true)),
                  _ligne('Fin', _dateCourtePromo(fin, heure: true)),
                  _ligne('État', _libelleEtatPromo(_etat)),
                ],
              ),
            ),
            _section(
              'ciblage',
              'Ciblage',
              '${_plansLibellePromo(_promo)}, '
                  '${_cibleLibellePromo(_promo['cible_eglises'])}',
              Column(
                children: [
                  _ligne('Plans', _plansLibellePromo(_promo)),
                  _ligne(
                    'Églises',
                    _cibleLibellePromo(_promo['cible_eglises']),
                  ),
                  if (eglises.isNotEmpty)
                    _ligne(
                      'Choisies',
                      eglises.length <= 3
                          ? eglises.join(', ')
                          : '${eglises.length} églises',
                    ),
                ],
              ),
            ),
            _section(
              'plafonds',
              'Plafonds',
              '${_usagesPromo(_promo)}, '
                  '${_promo['utilisations_max_par_eglise'] ?? '∞'} par église',
              Column(
                children: [
                  _ligne(
                    'Cycle',
                    '${(_promo['utilisations_cycle'] as num?)?.toInt() ?? (_promo['utilisations'] as num?)?.toInt() ?? 0}'
                        ' sur ${_promo['utilisations_max'] ?? '∞'}',
                  ),
                  _ligne(
                    'Total',
                    '${(_promo['utilisations'] as num?)?.toInt() ?? 0} usages',
                  ),
                  _ligne(
                    'Par église',
                    '${_promo['utilisations_max_par_eglise'] ?? '∞'}',
                  ),
                ],
              ),
            ),
            _section(
              'repetition',
              'Répétition et notification',
              '${_promo['repetition_annuelle'] == true ? 'Chaque année' : 'Une fois'}, '
                  '${notification ? 'notification $moment' : 'sans notification'}',
              Column(
                children: [
                  _ligne(
                    'Répétition',
                    _promo['repetition_annuelle'] == true
                        ? 'Chaque année'
                        : 'Une fois',
                  ),
                  _ligne('Notification', notification ? 'Oui, $moment' : 'Non'),
                ],
              ),
            ),
            _section(
              'historique',
              'Historique',
              historique.isEmpty
                  ? 'Aucun événement'
                  : '${historique.length} événement${historique.length > 1 ? 's' : ''}',
              historique.isEmpty
                  ? Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Aucun historique.',
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                  )
                  : Column(
                    children: [
                      for (final entree in historique)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _historiqueLibelle(entree['action']),
                                      style: MaquetteTokens.texte(
                                        taille: 13.5,
                                        poids: FontWeight.w700,
                                        hauteur: 1.25,
                                      ),
                                    ),
                                    if ('${entree['details'] ?? ''}'
                                        .trim()
                                        .isNotEmpty)
                                      Text(
                                        entree['details'] is Map
                                            ? (entree['details'] as Map).values
                                                .join(', ')
                                            : '${entree['details']}',
                                        style: MaquetteTokens.texte(
                                          taille: 12.5,
                                          couleur: MaquetteTokens.gris,
                                          hauteur: 1.3,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _dateCourtePromo(
                                  _datePromo(entree['created_at']),
                                  heure: true,
                                ),
                                textAlign: TextAlign.right,
                                style: MaquetteTokens.texte(
                                  taille: 12,
                                  couleur: MaquetteTokens.gris,
                                  hauteur: 1.3,
                                ),
                              ),
                            ],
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
}

/// Programmer un code, essentiel visible, sections repliées.
class _NouveauCodePromoScreen extends StatefulWidget {
  const _NouveauCodePromoScreen();

  @override
  State<_NouveauCodePromoScreen> createState() =>
      _NouveauCodePromoScreenState();
}

class _NouveauCodePromoScreenState extends State<_NouveauCodePromoScreen> {
  final _code = TextEditingController();
  final _valeur = TextEditingController();
  final _utilisations = TextEditingController(text: '50');
  final _parEglise = TextEditingController(text: '1');
  final _rechercheEglise = TextEditingController();
  String _type = 'pourcentage';
  late DateTime _debut;
  late DateTime _fin;
  final Set<String> _plans = {'mission', 'base'};
  String _cible = 'toutes';
  final Set<String> _eglisesChoisies = {};
  bool _repetition = true;
  bool _notification = false;
  int _avantJours = 0;
  bool _envoi = false;
  bool _tente = false;
  final Set<String> _ouvertes = {'periode'};
  Future<List<Map<String, dynamic>>>? _eglisesFuture;

  @override
  void initState() {
    super.initState();
    final demain = DateTime.now().add(const Duration(days: 1));
    _debut = DateTime(demain.year, demain.month, demain.day);
    final fin = _debut.add(const Duration(days: 30));
    _fin = DateTime(fin.year, fin.month, fin.day, 23, 59);
    for (final controleur in [
      _code,
      _valeur,
      _utilisations,
      _parEglise,
      _rechercheEglise,
    ]) {
      controleur.addListener(_rafraichir);
    }
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controleur in [
      _code,
      _valeur,
      _utilisations,
      _parEglise,
      _rechercheEglise,
    ]) {
      controleur.removeListener(_rafraichir);
      controleur.dispose();
    }
    super.dispose();
  }

  String get _codeNormalise => _normaliserCodePromo(_code.text);
  int? get _valeurNombre => int.tryParse(_valeur.text.trim());
  int? get _utilisationsNombre => int.tryParse(_utilisations.text.trim());
  int? get _parEgliseNombre => int.tryParse(_parEglise.text.trim());
  bool get _pourcentage => _type == 'pourcentage';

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

  String? get _erreurPeriode {
    if (!_fin.isAfter(_debut)) return 'Fin après début obligatoire.';
    if (!_fin.isAfter(DateTime.now())) return 'Fin déjà passée.';
    return null;
  }

  String? get _erreurPlans =>
      _plans.isEmpty ? 'Choisissez au moins un plan.' : null;

  String? get _erreurCible =>
      _cible == 'choisir' && _eglisesChoisies.isEmpty
          ? 'Choisissez au moins une église.'
          : null;

  String? get _erreurUtilisations {
    if (_utilisations.text.trim().isEmpty) return null;
    final nombre = _utilisationsNombre;
    if (nombre == null) return 'Utilisations, nombre entier seulement.';
    if (nombre < 1) return 'Utilisations, 1 minimum.';
    return null;
  }

  String? get _erreurParEglise {
    if (_parEglise.text.trim().isEmpty) return null;
    final nombre = _parEgliseNombre;
    if (nombre == null) return 'Par église, nombre entier seulement.';
    if (nombre < 1) return 'Par église, 1 minimum.';
    final total = _utilisationsNombre;
    if (total != null && nombre > total) {
      return 'Par église, plafond total maximum.';
    }
    return null;
  }

  bool get _valide =>
      _erreurCode == null &&
      _erreurValeur == null &&
      _erreurPeriode == null &&
      _erreurPlans == null &&
      _erreurCible == null &&
      _erreurUtilisations == null &&
      _erreurParEglise == null;

  Widget _texteChamp(String texte, {bool erreur = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        texte,
        style: MaquetteTokens.texte(
          taille: 12.5,
          poids: FontWeight.w600,
          couleur: erreur ? PaletteEsc.rouge : const Color(0xFF137333),
          hauteur: 1.3,
        ),
      ),
    );
  }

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

  Widget? _erreurChamp(String? erreur, bool rempli) =>
      erreur != null && (_tente || rempli)
          ? _texteChamp(erreur, erreur: true)
          : null;

  void _basculerSection(String cle) {
    setState(() {
      _ouvertes.contains(cle) ? _ouvertes.remove(cle) : _ouvertes.add(cle);
    });
  }

  Widget _section(
    String cle,
    String titre,
    String resume,
    Widget child, {
    bool erreur = false,
  }) {
    return _SectionRepliablePromo(
      cle: ValueKey('promo-form-section-$cle'),
      titre: titre,
      resume: resume,
      ouvert: _ouvertes.contains(cle),
      onBasculer: () => _basculerSection(cle),
      erreur: erreur,
      child: child,
    );
  }

  Future<void> _choisirDateHeure(bool debut) async {
    final actuel = debut ? _debut : _fin;
    final date = await showDatePicker(
      context: context,
      initialDate: actuel,
      firstDate: DateTime.now().subtract(const Duration(days: 366)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 4)),
      helpText: debut ? 'Début' : 'Fin',
    );
    if (date == null || !mounted) return;
    final heure = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(actuel),
      helpText: debut ? 'Heure de début' : 'Heure de fin',
    );
    if (!mounted) return;
    final choisi = DateTime(
      date.year,
      date.month,
      date.day,
      heure?.hour ?? actuel.hour,
      heure?.minute ?? actuel.minute,
    );
    setState(() {
      if (debut) {
        _debut = choisi;
      } else {
        _fin = choisi;
      }
    });
  }

  Widget _champDate(String libelle, DateTime date, bool debut) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          libelle,
          style: MaquetteTokens.texte(
            taille: 13,
            poids: FontWeight.w700,
            couleur: MaquetteTokens.gris,
          ),
        ),
        const SizedBox(height: 5),
        Material(
          color: MaquetteTokens.blanc,
          child: InkWell(
            key: ValueKey(debut ? 'promo-debut' : 'promo-fin'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _choisirDateHeure(debut),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                border: Border.all(color: MaquetteTokens.ligne),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _dateCourtePromo(date, heure: true),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MaquetteTokens.texte(taille: 14.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const IconeLucide(
                    nom: 'calendar',
                    taille: 20,
                    couleur: MaquetteTokens.gris,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _chargerEglises() {
    _eglisesFuture ??= context.read<AppState>().api.getEglisesPlateforme();
  }

  Widget _choixEglises() {
    _chargerEglises();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('promo-recherche-eglise'),
          controller: _rechercheEglise,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'Rechercher une église',
            prefixIcon: Icon(Icons.search),
            filled: true,
            fillColor: MaquetteTokens.surface,
            contentPadding: EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _eglisesFuture,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Chargement des églises…',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
              );
            }
            if (snap.hasError) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      'Églises indisponibles.',
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: PaletteEsc.rouge,
                      ),
                    ),
                  ),
                  _PetitBoutonPromo(
                    libelle: 'Réessayer',
                    onTap:
                        () => setState(() {
                          _eglisesFuture = null;
                          _chargerEglises();
                        }),
                  ),
                ],
              );
            }
            final racines =
                (snap.data ?? const <Map<String, dynamic>>[])
                    .where((e) => e['parent_church_id'] == null)
                    .toList();
            final q = _rechercheEglise.text.trim().toLowerCase();
            final visibles =
                racines.where((e) {
                  if (q.isEmpty) return true;
                  return '${_nomEglisePlateforme(e)} ${e['ville'] ?? ''} '
                          '${e['commune'] ?? ''} ${e['code'] ?? ''}'
                      .toLowerCase()
                      .contains(q);
                }).toList();
            if (visibles.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'Aucune église racine.',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
              );
            }
            final hauteur = (visibles.length * 48.0).clamp(48.0, 240.0);
            return SizedBox(
              height: hauteur,
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: visibles.length,
                itemBuilder: (context, index) {
                  final eglise = visibles[index];
                  final id = '${eglise['id']}';
                  final choisi = _eglisesChoisies.contains(id);
                  final ville =
                      '${eglise['ville'] ?? eglise['commune'] ?? ''}'.trim();
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('promo-eglise-$id'),
                      borderRadius: BorderRadius.circular(10),
                      onTap:
                          () => setState(() {
                            choisi
                                ? _eglisesChoisies.remove(id)
                                : _eglisesChoisies.add(id);
                          }),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          children: [
                            Checkbox(
                              value: choisi,
                              onChanged:
                                  (_) => setState(() {
                                    choisi
                                        ? _eglisesChoisies.remove(id)
                                        : _eglisesChoisies.add(id);
                                  }),
                            ),
                            Expanded(
                              child: Text(
                                ville.isEmpty
                                    ? _nomEglisePlateforme(eglise)
                                    : '${_nomEglisePlateforme(eglise)}, $ville',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 13.5,
                                  poids: FontWeight.w600,
                                  hauteur: 1.25,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        if (_erreurChamp(_erreurCible, false) != null)
          _erreurChamp(_erreurCible, false)!,
      ],
    );
  }

  Widget _interrupteur({
    required String titre,
    required String resume,
    required bool valeur,
    required ValueChanged<bool> onChanged,
    required Key cle,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  titre,
                  style: MaquetteTokens.texte(
                    taille: 14,
                    poids: FontWeight.w700,
                    hauteur: 1.2,
                  ),
                ),
                Text(
                  resume,
                  style: MaquetteTokens.texte(
                    taille: 12,
                    couleur: MaquetteTokens.gris,
                    hauteur: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(key: cle, value: valeur, onChanged: onChanged),
        ],
      ),
    );
  }

  String get _plansResume {
    if (_plans.isEmpty) return 'Aucun plan';
    return _plansPromo
        .where((plan) => _plans.contains(plan.$1))
        .map((plan) => plan.$2)
        .join(', ');
  }

  String get _cibleResume =>
      _cible == 'choisir'
          ? '${_eglisesChoisies.length} église${_eglisesChoisies.length > 1 ? 's' : ''} choisie${_eglisesChoisies.length > 1 ? 's' : ''}'
          : _cibleLibellePromo(_cible);

  Widget _apercu() {
    final code = _codeNormalise.isEmpty ? 'CODE' : _codeNormalise;
    final valeur = _valeurNombre;
    final reduction =
        valeur == null
            ? 'réduction à saisir'
            : _pourcentage
            ? '$valeur %'
            : formatFcfa(valeur);
    final etat =
        DateTime.now().isBefore(_debut) ? 'Programmé' : 'Actif au départ';
    final moment = _avantJours == 0 ? 'au début' : '$_avantJours jours avant';
    return Container(
      key: const ValueKey('apercu-code-promo'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PaletteEsc.bleuPale,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'Aperçu, $code, $reduction, $etat. '
        '${_dateCourtePromo(_debut, heure: true)} au '
        '${_dateCourtePromo(_fin, heure: true)}. '
        'Plans, $_plansResume. Églises, $_cibleResume. '
        'Plafond ${_utilisationsNombre ?? '∞'}, '
        '${_parEgliseNombre ?? '∞'} par église. '
        '${_repetition ? 'Chaque année' : 'Une fois'}'
        '${_notification ? ', notification $moment' : ''}.',
        style: MaquetteTokens.texte(
          taille: 13,
          poids: FontWeight.w600,
          hauteur: 1.4,
        ),
      ),
    );
  }

  Future<void> _creer() async {
    setState(() {
      _tente = true;
      if (_erreurPeriode != null) _ouvertes.add('periode');
      if (_erreurPlans != null || _erreurCible != null) {
        _ouvertes.add('ciblage');
      }
      if (_erreurUtilisations != null || _erreurParEglise != null) {
        _ouvertes.add('plafonds');
      }
    });
    if (!_valide) return;
    setState(() => _envoi = true);
    try {
      await context.read<AppState>().api.creerCodePromoPlateforme(
        code: _codeNormalise,
        typeReduction: _type,
        valeur: _valeurNombre!,
        dateFin:
            '${_fin.year}-${_fin.month.toString().padLeft(2, '0')}-'
            '${_fin.day.toString().padLeft(2, '0')}',
        utilisationsMax: _utilisationsNombre,
        debutAt: _debut,
        finAt: _fin,
        plansCibles:
            _plansPromo.map((plan) => plan.$1).where(_plans.contains).toList(),
        cibleEglises: _cible,
        eglisesCibles:
            _cible == 'choisir' ? _eglisesChoisies.toList() : const [],
        utilisationsMaxParEglise: _parEgliseNombre,
        repetitionAnnuelle: _repetition,
        notificationActive: _notification,
        notificationAvantJours: _avantJours,
      );
      if (!mounted) return;
      showSuccess(context, 'Code $_codeNormalise programmé.');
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
          key: ValueKey('promo-segment-$valeur'),
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => _type = valeur),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
            child: Text(
              libelle,
              maxLines: 1,
              style: MaquetteTokens.texte(
                taille: 13.5,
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

  Widget _libelleSection(String texte) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        texte,
        style: MaquetteTokens.texte(
          taille: 13,
          poids: FontWeight.w700,
          couleur: MaquetteTokens.gris,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: _barreRetourPlateforme('Programmer un code'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 8),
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
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(14),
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
                const SizedBox(height: 10),
                ChampEsc(
                  controller: _valeur,
                  libelle:
                      _pourcentage ? 'Réduction, pour cent' : 'Réduction, FCFA',
                  aide: _pourcentage ? '10' : '10000',
                  clavier: TextInputType.number,
                  action: TextInputAction.next,
                ),
                if (_erreurChamp(
                      _erreurValeur,
                      _valeur.text.trim().isNotEmpty,
                    ) !=
                    null)
                  _erreurChamp(_erreurValeur, _valeur.text.trim().isNotEmpty)!,
              ],
            ),
          ),
          _section(
            'periode',
            'Période',
            '${_dateCourtePromo(_debut)} au ${_dateCourtePromo(_fin)}',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _champDate('Début', _debut, true),
                const SizedBox(height: 10),
                _champDate('Fin', _fin, false),
                if (_erreurChamp(_erreurPeriode, false) != null)
                  _erreurChamp(_erreurPeriode, false)!,
              ],
            ),
            erreur: _tente && _erreurPeriode != null,
          ),
          _section(
            'ciblage',
            'Ciblage',
            '$_plansResume, $_cibleResume',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _libelleSection('Plans concernés'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (valeur, libelle) in _plansPromo.take(5))
                      _ChipPromo(
                        cle: ValueKey('promo-plan-$valeur'),
                        libelle: libelle,
                        actif: _plans.contains(valeur),
                        onTap:
                            () => setState(() {
                              _plans.contains(valeur)
                                  ? _plans.remove(valeur)
                                  : _plans.add(valeur);
                            }),
                      ),
                  ],
                ),
                if (_erreurChamp(_erreurPlans, false) != null)
                  _erreurChamp(_erreurPlans, false)!,
                const SizedBox(height: 12),
                _libelleSection('Églises ciblées'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (valeur, libelle) in const [
                      ('toutes', 'Toutes'),
                      ('nouvelles', 'Nouvelles'),
                      ('essai', 'En essai'),
                      ('abonnees', 'Abonnées'),
                      ('choisir', 'Choisir'),
                    ])
                      _ChipPromo(
                        cle: ValueKey('promo-cible-$valeur'),
                        libelle: libelle,
                        actif: _cible == valeur,
                        onTap: () => setState(() => _cible = valeur),
                      ),
                  ],
                ),
                if (_cible == 'choisir') _choixEglises(),
              ],
            ),
            erreur: _tente && (_erreurPlans != null || _erreurCible != null),
          ),
          _section(
            'plafonds',
            'Plafonds',
            '${_utilisationsNombre ?? '∞'} usages, '
                '${_parEgliseNombre ?? '∞'} par église',
            LayoutBuilder(
              builder: (context, contraintes) {
                final total = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChampEsc(
                      controller: _utilisations,
                      libelle: 'Utilisations maximum',
                      aide: '50, vide illimité',
                      clavier: TextInputType.number,
                      action: TextInputAction.next,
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
                );
                final parEglise = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChampEsc(
                      controller: _parEglise,
                      libelle: 'Par église',
                      aide: '1, vide illimité',
                      clavier: TextInputType.number,
                      action: TextInputAction.done,
                    ),
                    if (_erreurChamp(
                          _erreurParEglise,
                          _parEglise.text.trim().isNotEmpty,
                        ) !=
                        null)
                      _erreurChamp(
                        _erreurParEglise,
                        _parEglise.text.trim().isNotEmpty,
                      )!,
                  ],
                );
                if (contraintes.maxWidth < 300) {
                  return Column(
                    children: [total, const SizedBox(height: 10), parEglise],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: total),
                    const SizedBox(width: 10),
                    Expanded(child: parEglise),
                  ],
                );
              },
            ),
            erreur:
                _tente &&
                (_erreurUtilisations != null || _erreurParEglise != null),
          ),
          _section(
            'repetition',
            'Répétition et notification',
            '${_repetition ? 'Chaque année' : 'Une fois'}, '
                '${_notification ? 'notification ${_avantJours == 0 ? 'au début' : '$_avantJours jours avant'}' : 'sans notification'}',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _interrupteur(
                  cle: const ValueKey('promo-repetition'),
                  titre: 'Répéter chaque année',
                  resume: 'Mêmes dates, réactivation automatique',
                  valeur: _repetition,
                  onChanged: (v) => setState(() => _repetition = v),
                ),
                _interrupteur(
                  cle: const ValueKey('promo-notification'),
                  titre: 'Notifier les églises',
                  resume: 'Notification avant ou au début',
                  valeur: _notification,
                  onChanged: (v) => setState(() => _notification = v),
                ),
                if (_notification) ...[
                  const SizedBox(height: 8),
                  _libelleSection('Moment de la notification'),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (jours, libelle) in const [
                        (0, 'Au début'),
                        (3, '3 jours avant'),
                        (7, '7 jours avant'),
                      ])
                        _ChipPromo(
                          cle: ValueKey('promo-notification-$jours'),
                          libelle: libelle,
                          actif: _avantJours == jours,
                          onTap: () => setState(() => _avantJours = jours),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          _apercu(),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Opacity(
              opacity: _valide ? 1 : 0.65,
              child: _PetitBoutonPromo(
                cle: const ValueKey('promo-programmer'),
                libelle: _envoi ? 'Programmation…' : 'Programmer le code',
                icone: 'tag',
                principal: true,
                hauteur: 48,
                onTap: _envoi ? null : _creer,
              ),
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
        ('Programmer un code promo', 'Codes promo', () => widget.onOnglet(2)),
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
