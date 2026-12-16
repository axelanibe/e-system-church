import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../state/app_state.dart';
import 'bureau_modele.dart';
import 'bureau_source.dart';

/// Couleurs maquette validée logiciel ordinateur.
abstract final class BureauCouleurs {
  static const fond = Color(0xFFE8EDF6);
  static const fondDoux = Color(0xFFF4F7FC);
  static const texte = Color(0xFF0D1B2E);
  static const attenue = Color(0xFF5A6B84);
  static const bordure = Color(0xFFDFE7F2);
  static const bleu = Color(0xFF0A6CFF);
  static const bleuFonce = Color(0xFF0757D6);
  static const bleuDoux = Color(0xFFE8F1FF);
  static const nuit1 = Color(0xFF0A1F42);
  static const nuit2 = Color(0xFF0D2C5C);
  static const navTexte = Color(0xFFC7D7F2);
  static const navGroupe = Color(0xFF8FA8CC);
  static const vert = Color(0xFF0B8A5F);
  static const rouge = Color(0xFFD92D20);
  static const dore = Color(0xFFB77908);
}

/// Racine du logiciel ordinateur. Entrée distincte du mobile.
/// Même compte église, même API, mêmes données.
class BureauApp extends StatelessWidget {
  const BureauApp({super.key, this.source});

  final BureauSource? source;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: MaterialApp(
        title: 'e-System Church',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'Inter',
          scaffoldBackgroundColor: BureauCouleurs.fond,
          colorScheme: ColorScheme.fromSeed(seedColor: BureauCouleurs.bleu),
        ),
        home: BureauRacine(source: source ?? BureauSourceApi()),
      ),
    );
  }
}

class BureauRacine extends StatelessWidget {
  const BureauRacine({super.key, required this.source});
  final BureauSource source;

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    if (!etat.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!etat.isLoggedIn) return const BureauConnexion();
    if (!roleBureauAutorise(etat.role)) return const BureauAccesReserve();
    return BureauCoquille(source: source);
  }
}

class BureauConnexion extends StatefulWidget {
  const BureauConnexion({super.key});

  @override
  State<BureauConnexion> createState() => _BureauConnexionState();
}

class _BureauConnexionState extends State<BureauConnexion> {
  final _identifiant = TextEditingController();
  final _motDePasse = TextEditingController();
  bool _enCours = false;
  bool _visible = false;
  String? _erreur;

  @override
  void dispose() {
    _identifiant.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _connecter() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await context.read<AppState>().login(
        identifiant: _identifiant.text.trim(),
        password: _motDePasse.text,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Connexion impossible. Vérifiez le réseau.');
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: BureauCouleurs.bordure),
            ),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/logo-e-system-pro-transparent.png', height: 72),
                  const SizedBox(height: 16),
                  const Text(
                    'e-System Church',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                    ),
                  ),
                  const Text(
                    'Logiciel administratif, bureau et régie',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: BureauCouleurs.attenue),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _identifiant,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'E-mail ou téléphone',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _connecter(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _motDePasse,
                    obscureText: !_visible,
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _visible ? 'Masquer' : 'Afficher',
                        onPressed: () => setState(() => _visible = !_visible),
                        icon: Icon(
                          _visible ? Icons.visibility_off : Icons.visibility,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => _connecter(),
                  ),
                  if (_erreur != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _erreur!,
                      style: const TextStyle(color: BureauCouleurs.rouge),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _enCours ? null : _connecter,
                    style: FilledButton.styleFrom(
                      backgroundColor: BureauCouleurs.bleu,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(_enCours ? 'Connexion…' : 'Se connecter'),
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

class BureauAccesReserve extends StatelessWidget {
  const BureauAccesReserve({super.key});

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    return Scaffold(
      body: Center(
        child: Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_rounded,
                  size: 44,
                  color: BureauCouleurs.bleu,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Accès réservé au bureau',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Rôle actuel : ${etat.roleLabel}. Pasteur, secrétariat, trésorerie et régie seulement.',
                  style: const TextStyle(color: BureauCouleurs.attenue),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => etat.logout(),
                  child: const Text('Se déconnecter'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BureauCoquille extends StatefulWidget {
  const BureauCoquille({super.key, required this.source});
  final BureauSource source;

  @override
  State<BureauCoquille> createState() => _BureauCoquilleState();
}

class _BureauCoquilleState extends State<BureauCoquille> {
  BureauModule _module = BureauModule.tableauBord;
  bool _projection = false;
  BureauDonnees _donnees = const BureauDonnees();
  bool _chargement = true;
  Timer? _horloge;
  DateTime _maintenant = DateTime.now();
  String? _egliseChargee;

  @override
  void initState() {
    super.initState();
    _horloge = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _maintenant = DateTime.now());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = context.read<AppState>().church?.id;
    if (id != null && id != _egliseChargee) {
      _egliseChargee = id;
      _charger();
    }
  }

  @override
  void dispose() {
    _horloge?.cancel();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() => _chargement = true);
    final donnees = await widget.source.charger(context.read<AppState>());
    if (!mounted) return;
    setState(() {
      _donnees = donnees;
      _chargement = false;
    });
  }

  Future<void> _recherche() async {
    final module = await showDialog<BureauModule>(
      context: context,
      builder: (_) => _RechercheGlobale(source: widget.source),
    );
    if (module != null && mounted) {
      setState(() {
        _module = module;
        _projection = false;
      });
    }
  }

  Future<void> _changerEglise(String id) async {
    final etat = context.read<AppState>();
    if (id == etat.church?.id) return;
    try {
      await etat.switchChurch(id);
      _egliseChargee = null;
      if (mounted) {
        setState(() => _module = BureauModule.tableauBord);
        await _charger();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  String get _heure {
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(_maintenant.hour)}:${deux(_maintenant.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final modules = modulesPourRole(etat.role);
    if (!modules.contains(_module)) _module = BureauModule.tableauBord;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _recherche,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _recherche,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): _charger,
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): _charger,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: BureauCouleurs.fond,
          body: Column(
            children: [
              _barreTitre(etat),
              _basculeMode(),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _navigation(etat, modules),
                    Expanded(child: _contenu(etat)),
                  ],
                ),
              ),
              _barreEtat(etat),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barreTitre(AppState etat) {
    final eglise = etat.church;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          Image.asset('assets/logo-e-system-pro-transparent.png', height: 42),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'e-System Church',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              Text(
                'Logiciel administratif, bureau et régie',
                style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
              ),
            ],
          ),
          const SizedBox(width: 24),
          Flexible(
            child: PopupMenuButton<String>(
              tooltip: 'Changer d’église',
              onSelected: _changerEglise,
              itemBuilder:
                  (_) => [
                    for (final m in etat.eglises)
                      PopupMenuItem(
                        value: m.church.id,
                        child: Text(
                          '${m.church.isMere ? 'Église mère' : 'Annexe'} · ${m.church.nomAffiche}',
                        ),
                      ),
                    if (_donnees.annexes.isNotEmpty) const PopupMenuDivider(),
                    for (final a in _donnees.annexes)
                      PopupMenuItem(
                        value: 'annexe:${a.titre}',
                        enabled: false,
                        child: Text('Annexe visible · ${a.titre}'),
                      ),
                  ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: BureauCouleurs.fondDoux,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: BureauCouleurs.bordure),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.church_rounded,
                      size: 18,
                      color: BureauCouleurs.bleu,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        eglise == null
                            ? 'Église'
                            : '${eglise.isMere ? 'Église mère' : 'Annexe'} · ${eglise.nomAffiche}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          OutlinedButton.icon(
            onPressed: _recherche,
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('Rechercher, agir  Ctrl K'),
          ),
          const SizedBox(width: 14),
          Text(_heure, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 12),
          Chip(
            label: Text(_donnees.horsLigne ? 'HORS LIGNE' : 'PRÊT'),
            backgroundColor:
                _donnees.horsLigne
                    ? const Color(0xFFFFE8E5)
                    : const Color(0xFFE4F6EE),
            side: BorderSide.none,
            labelStyle: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color:
                  _donnees.horsLigne
                      ? BureauCouleurs.rouge
                      : BureauCouleurs.vert,
            ),
          ),
          IconButton(
            tooltip: 'Notifications à traiter',
            onPressed: _notifications,
            icon: Badge(
              isLabelVisible: _donnees.alertes > 0,
              label: Text('${_donnees.alertes}'),
              child: const Icon(Icons.notifications_rounded),
            ),
          ),
          CircleAvatar(
            backgroundColor: BureauCouleurs.bleu,
            child: Text(
              _initiales(etat.user?.fullName ?? ''),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: () => etat.logout(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
    );
  }

  String _initiales(String nom) {
    final mots = nom
        .trim()
        .split(RegExp(r'\s+'))
        .where((m) => m.isNotEmpty)
        .take(2);
    final lettres = mots.map((m) => m[0].toUpperCase()).join();
    return lettres.isEmpty ? 'BU' : lettres;
  }

  Widget _basculeMode() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Row(
        children: [
          SegmentedButton<bool>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: BureauCouleurs.bleu,
              selectedForegroundColor: Colors.white,
            ),
            segments: const [
              ButtonSegment(value: false, label: Text('Administration')),
              ButtonSegment(value: true, label: Text('Module projection')),
            ],
            selected: {_projection},
            onSelectionChanged: (s) => setState(() => _projection = s.first),
          ),
          const SizedBox(width: 16),
          const Flexible(
            child: Text(
              'Réservé au bureau. Pasteur, secrétariat, trésorerie et régie.',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: BureauCouleurs.attenue),
            ),
          ),
          const Spacer(),
          Icon(
            Icons.circle,
            size: 10,
            color:
                _donnees.horsLigne
                    ? BureauCouleurs.rouge
                    : const Color(0xFF22C07A),
          ),
          const SizedBox(width: 6),
          Text(
            _donnees.horsLigne
                ? (_donnees.depuisCache
                    ? 'Hors ligne, données locales'
                    : 'Hors ligne')
                : 'Synchronisé à l’instant',
            style: const TextStyle(color: BureauCouleurs.attenue),
          ),
        ],
      ),
    );
  }

  Widget _navigation(AppState etat, List<BureauModule> modules) {
    final groupes = <String, List<BureauModule>>{};
    for (final m in modules) {
      groupes.putIfAbsent(m.groupe, () => []).add(m);
    }
    return Container(
      width: 268,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BureauCouleurs.nuit1, BureauCouleurs.nuit2],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Text(
              'NAVIGATION',
              style: TextStyle(
                color: BureauCouleurs.navGroupe,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final groupe in groupes.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
                    child: Text(
                      groupe.key.toUpperCase(),
                      style: const TextStyle(
                        color: BureauCouleurs.navGroupe,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  for (final m in groupe.value) _entreeNav(m),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _encadreNav(
                  'Accès par rôle',
                  '${etat.roleLabel} · ${etat.church?.isMere == true ? 'Église mère' : 'Annexe sous tutelle'}',
                ),
                const SizedBox(height: 10),
                _encadreNav(
                  _donnees.horsLigne
                      ? 'Hors ligne prêt'
                      : 'Synchronisation active',
                  'Même compte église, même API, mêmes données.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _entreeNav(BureauModule m) {
    final actif = !_projection && _module == m;
    final compteur = _donnees.compteurs[m];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: actif ? BureauCouleurs.bleu : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          dense: true,
          visualDensity: const VisualDensity(vertical: -2),
          minTileHeight: 36,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: Icon(
            m.icone,
            color: actif ? Colors.white : BureauCouleurs.navTexte,
            size: 20,
          ),
          title: Text(
            m.libelle,
            style: TextStyle(
              color: actif ? Colors.white : BureauCouleurs.navTexte,
              fontWeight: actif ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          trailing:
              compteur == null
                  ? null
                  : Chip(
                    label: Text('$compteur'),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                    color: const WidgetStatePropertyAll(Color(0xFF1D4E89)),
                    labelStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                    ),
                  ),
          onTap:
              () => setState(() {
                _module = m;
                _projection = false;
              }),
        ),
      ),
    );
  }

  Widget _encadreNav(String titre, String texte) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            texte,
            style: const TextStyle(
              color: BureauCouleurs.navTexte,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _contenu(AppState etat) {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_projection) return _pageProjection();
    if (_module == BureauModule.tableauBord) return _tableauBord(etat);
    return _pageModule(etat, _module);
  }

  Widget _entetePage(String titre, String groupe) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Administration  ›  $titre',
                style: const TextStyle(
                  color: BureauCouleurs.bleu,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                titre,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                groupe,
                style: const TextStyle(color: BureauCouleurs.attenue),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Actualiser  Ctrl R',
          onPressed: _charger,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _tableauBord(AppState etat) {
    return ListView(
      padding: const EdgeInsets.all(26),
      children: [
        _entetePage('Tableau de bord', 'Chiffres réels de l’église active.'),
        const SizedBox(height: 20),
        Row(
          children: [
            _carteChiffre('${_donnees.membresActifs}', 'Membres actifs'),
            const SizedBox(width: 16),
            _carteChiffre('${_donnees.presencesMois}', 'Présences du mois'),
            const SizedBox(width: 16),
            _carteChiffre('${_donnees.alertes}', 'Alertes à traiter'),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: _carteLignes(
                'À traiter maintenant',
                _donnees.notifications,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 4,
              child: _carteLignes('Prochains cultes et événements', [
                ...?_donnees.lignes[BureauModule.cultes]?.take(4),
                ...?_donnees.lignes[BureauModule.evenements]?.take(3),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(flex: 4, child: _carteComptabilite(etat)),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _raccourci(BureauModule.membres, 'Membres', 'Lecture du registre'),
            _raccourci(
              BureauModule.comptabilite,
              'Comptabilité',
              'Chiffres du mois',
            ),
            _raccourci(BureauModule.cultes, 'Cultes', 'Présences et programme'),
            _raccourci(BureauModule.rapports, 'Rapports', 'Vue consolidée'),
          ],
        ),
      ],
    );
  }

  Widget _carteChiffre(String valeur, String libelle) {
    return Expanded(
      child: Card(
        color: Colors.white,
        elevation: 0,
        shape: _formeCarte(),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                valeur,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                libelle,
                style: const TextStyle(color: BureauCouleurs.attenue),
              ),
            ],
          ),
        ),
      ),
    );
  }

  RoundedRectangleBorder _formeCarte() => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: const BorderSide(color: BureauCouleurs.bordure),
  );

  Widget _carteLignes(String titre, List<BureauLigne> lignes) {
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: _formeCarte(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titre,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (lignes.isEmpty)
              const Text(
                'Rien à traiter.',
                style: TextStyle(color: BureauCouleurs.attenue),
              )
            else
              for (final l in lignes.take(6)) _ligne(l),
          ],
        ),
      ),
    );
  }

  Widget _ligne(BureauLigne l) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          const Icon(Icons.circle, size: 9, color: BureauCouleurs.bleu),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.titre,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (l.detail.isNotEmpty)
                  Text(
                    l.detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: BureauCouleurs.attenue,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (l.valeur.isNotEmpty)
            Text(l.valeur, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _carteComptabilite(AppState etat) {
    if (!etat.canReadFinances) {
      return _carteLignes('Comptabilité', const [
        BureauLigne('Accès réservé', 'Trésorerie et administration.'),
      ]);
    }
    final max = [
      _donnees.recettesMois.abs(),
      _donnees.depensesMois.abs(),
      _donnees.soldeMois.abs(),
      1,
    ].reduce((a, b) => a > b ? a : b);
    Widget barre(String libelle, int valeur, Color couleur) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(libelle)),
                Text(
                  '$valeur FCFA',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: valeur.abs() / max,
              minHeight: 9,
              borderRadius: BorderRadius.circular(99),
              color: couleur,
              backgroundColor: BureauCouleurs.fondDoux,
            ),
          ],
        ),
      );
    }

    return Card(
      color: Colors.white,
      elevation: 0,
      shape: _formeCarte(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Comptabilité, mois en cours',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            barre('Recettes', _donnees.recettesMois, BureauCouleurs.bleu),
            barre('Dépenses', _donnees.depensesMois, const Color(0xFFE8A33D)),
            barre('Solde', _donnees.soldeMois, BureauCouleurs.vert),
          ],
        ),
      ),
    );
  }

  Widget _raccourci(BureauModule module, String titre, String detail) {
    final autorise = modulesPourRole(
      context.read<AppState>().role,
    ).contains(module);
    if (!autorise) return const SizedBox.shrink();
    return SizedBox(
      width: 230,
      child: Card(
        color: Colors.white,
        elevation: 0,
        shape: _formeCarte(),
        child: ListTile(
          leading: Icon(module.icone, color: BureauCouleurs.bleu),
          title: Text(
            titre,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(detail),
          onTap: () => setState(() => _module = module),
        ),
      ),
    );
  }

  Widget _pageModule(AppState etat, BureauModule module) {
    final lignes = _donnees.lignes[module] ?? const <BureauLigne>[];
    final lot = switch (module) {
      BureauModule.membres ||
      BureauModule.cultes ||
      BureauModule.visiteurs ||
      BureauModule.departements ||
      BureauModule.evenements => 'Lot 2',
      BureauModule.comptabilite || BureauModule.rapports => 'Lot 3',
      _ => 'Lot suivant',
    };
    return ListView(
      padding: const EdgeInsets.all(26),
      children: [
        _entetePage(
          module.libelle,
          '${module.groupe} · lecture réelle, gestion au $lot.',
        ),
        const SizedBox(height: 20),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: _formeCarte(),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                lignes.isEmpty
                    ? const Text(
                      'Aucune donnée à afficher pour ce périmètre.',
                      style: TextStyle(color: BureauCouleurs.attenue),
                    )
                    : Column(children: [for (final l in lignes) _ligne(l)]),
          ),
        ),
      ],
    );
  }

  Widget _pageProjection() {
    return ListView(
      padding: const EdgeInsets.all(26),
      children: [
        _entetePage('Module projection', 'Module secondaire, lot 4.'),
        const SizedBox(height: 20),
        Card(
          color: BureauCouleurs.nuit1,
          elevation: 0,
          shape: _formeCarte(),
          child: const Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tv_rounded, color: Colors.white, size: 44),
                SizedBox(height: 16),
                Text(
                  'Projection télévision',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Double écran, aperçu, direct, écran noir et déroulé arrivent au lot 4. Rien n’est envoyé à la salle depuis le lot 1.',
                  style: TextStyle(color: BureauCouleurs.navTexte),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _barreEtat(AppState etat) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Row(
        children: [
          Icon(
            _donnees.horsLigne
                ? Icons.cloud_off_rounded
                : Icons.cloud_done_rounded,
            size: 17,
            color:
                _donnees.horsLigne ? BureauCouleurs.rouge : BureauCouleurs.vert,
          ),
          const SizedBox(width: 7),
          Text(_donnees.horsLigne ? 'Hors ligne' : 'Synchronisé'),
          const SizedBox(width: 20),
          Text('Accès ${etat.roleLabel}'),
          const SizedBox(width: 20),
          const Text('Sauvegarde locale chiffrée'),
          const SizedBox(width: 20),
          Text('File en attente : ${_donnees.fileEnAttente}'),
          if (_donnees.fileEnAttente > 0 && !_donnees.horsLigne)
            TextButton(
              onPressed: _rejouer,
              child: const Text('Envoyer la file'),
            ),
          const Spacer(),
          const Text(
            'Hors ligne prêt · Lot 1 socle',
            style: TextStyle(color: BureauCouleurs.attenue),
          ),
        ],
      ),
    );
  }

  Future<void> _rejouer() async {
    final envoyees = await widget.source.rejouerFile(context.read<AppState>());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$envoyees action(s) envoyée(s). Conflits gardés en file.',
        ),
      ),
    );
    await _charger();
  }

  Future<void> _notifications() async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Notifications à traiter'),
            content: SizedBox(
              width: 520,
              child:
                  _donnees.notifications.isEmpty
                      ? const Text('Rien à traiter.')
                      : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final n in _donnees.notifications) _ligne(n),
                        ],
                      ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }
}

class _RechercheGlobale extends StatefulWidget {
  const _RechercheGlobale({required this.source});
  final BureauSource source;

  @override
  State<_RechercheGlobale> createState() => _RechercheGlobaleState();
}

class _RechercheGlobaleState extends State<_RechercheGlobale> {
  Timer? _delai;
  List<BureauResultat> _resultats = const [];
  bool _enCours = false;

  @override
  void dispose() {
    _delai?.cancel();
    super.dispose();
  }

  void _chercher(String requete) {
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _enCours = true);
      final resultats = await widget.source.rechercher(
        context.read<AppState>(),
        requete,
      );
      if (!mounted) return;
      setState(() {
        _resultats = resultats;
        _enCours = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Recherche globale'),
      content: SizedBox(
        width: 620,
        height: 440,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Membre, culte, événement, annonce, annexe, module',
                prefixIcon: Icon(Icons.search_rounded),
                border: OutlineInputBorder(),
              ),
              onChanged: _chercher,
            ),
            const SizedBox(height: 14),
            Expanded(
              child:
                  _enCours
                      ? const Center(child: CircularProgressIndicator())
                      : _resultats.isEmpty
                      ? const Center(child: Text('Tapez pour chercher.'))
                      : ListView(
                        children: [
                          for (final r in _resultats)
                            ListTile(
                              leading: Icon(
                                r.module.icone,
                                color: BureauCouleurs.bleu,
                              ),
                              title: Text(r.titre),
                              subtitle: Text(r.detail),
                              onTap: () => Navigator.pop(context, r.module),
                            ),
                        ],
                      ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
