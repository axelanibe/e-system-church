import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../maquette/tokens.dart';
import '../models/bienvenue_adresse.dart';
import '../services/bienvenue_arriere_plan_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

/// Position unique après toucher Localise-moi, jamais suivie.
class PositionCarteEglises {
  const PositionCarteEglises(
    this.latitude,
    this.longitude,
    this.precisionMetres,
  );
  final double latitude;
  final double longitude;
  final double precisionMetres;
}

typedef FournisseurPositionCarte = Future<PositionCarteEglises> Function();

enum ModeCarteEglises { carte, liste }

/// Carte églises complète, maquette Bienvenue validée.
/// Fournisseur tuiles configurable côté serveur, défaut OpenStreetMap.
/// Attribution visible, cache borné, erreur tuiles visible et reprise.
/// Églises consenties seulement, aucun suivi permanent.
class CarteEglisesScreen extends StatefulWidget {
  const CarteEglisesScreen({
    super.key,
    this.fournisseurPosition,
    this.annuaireInitial,
    this.modeInitial = ModeCarteEglises.carte,
    this.fournisseurTuiles,
    this.public = false,
    this.serviceArrierePlan = const BienvenueArrierePlanService(),
  });

  final FournisseurPositionCarte? fournisseurPosition;
  final AnnuaireEglisesCarte? annuaireInitial;
  final ModeCarteEglises modeInitial;
  final TileProvider? fournisseurTuiles;

  /// Visiteur sans session, annuaire public, aucune visite ni QR.
  final bool public;
  final BienvenueArrierePlanService serviceArrierePlan;

  static const urlTuilesDefaut =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const userAgentTuiles =
      'e-System-Church/0.8.0 '
      '(ci.esystemchurch.esystem_church; '
      'contact: e-system@connexionprophetique.com)';
  static const cacheTuilesMaxOctets = 100000000;
  static const cacheTuilesFraicheur = Duration(days: 7);

  @override
  State<CarteEglisesScreen> createState() => _CarteEglisesScreenState();
}

class _CarteEglisesScreenState extends State<CarteEglisesScreen> {
  final _recherche = TextEditingController();
  final _controleurCarte = MapController();
  Timer? _debounce;
  ModeCarteEglises _mode = ModeCarteEglises.carte;
  List<EgliseCarte> _eglises = const [];
  int? _rayonUtiliseKm;
  bool _rayonElargi = false;
  bool _chargement = true;
  bool _localisation = false;
  String? _erreur;
  PositionCarteEglises? _position;
  EgliseCarte? _selection;
  FournisseurCarte _fournisseurCarte = const FournisseurCarte();
  TileProvider? _fournisseurTuilesProduction;

  TileProvider get _tuilesProduction =>
      _fournisseurTuilesProduction ??= NetworkTileProvider(
        headers: {'User-Agent': CarteEglisesScreen.userAgentTuiles},
        cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
          maxCacheSize: CarteEglisesScreen.cacheTuilesMaxOctets,
          overrideFreshAge: CarteEglisesScreen.cacheTuilesFraicheur,
        ),
      );
  StatutBienvenueArrierePlan _statutArrierePlan =
      const StatutBienvenueArrierePlan();
  bool _arrierePlanEnCours = false;
  bool _tuileReussie = false;
  bool _tuileEnErreur = false;
  final Set<String> _tuilesChargees = {};
  int _generationTuiles = 0;

  @override
  void initState() {
    super.initState();
    _mode = widget.modeInitial;
    final initial = widget.annuaireInitial;
    if (initial != null) {
      _eglises = initial.eglises;
      _rayonUtiliseKm = initial.rayonUtiliseKm;
      _rayonElargi = initial.rayonElargi;
      _fournisseurCarte = initial.fournisseurCarte;
      _chargement = false;
    } else {
      _charger();
    }
    if (!widget.public) {
      _chargerStatutArrierePlan();
      _ouvrirNotificationEnAttente();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _recherche.dispose();
    _controleurCarte.dispose();
    _fournisseurTuilesProduction?.dispose();
    super.dispose();
  }

  void _signalerTuileReussie(TileCoordinates coordonnees) {
    if (_tuileReussie) return;
    final cle = '${coordonnees.z}/${coordonnees.x}/${coordonnees.y}';
    if (!_tuilesChargees.add(cle) || _tuilesChargees.length < 4) return;
    scheduleMicrotask(() {
      if (!mounted || _tuileReussie) return;
      setState(() => _tuileReussie = true);
    });
  }

  void _signalerTuileEnErreur() {
    if (_tuileEnErreur) return;
    scheduleMicrotask(() {
      if (!mounted || _tuileEnErreur) return;
      setState(() => _tuileEnErreur = true);
    });
  }

  void _reessayerTuiles() {
    setState(() {
      _tuileReussie = false;
      _tuileEnErreur = false;
      _tuilesChargees.clear();
      _generationTuiles++;
    });
  }

  Future<void> _chargerStatutArrierePlan() async {
    final statut = await widget.serviceArrierePlan.statut();
    if (mounted) setState(() => _statutArrierePlan = statut);
  }

  Future<void> _ouvrirNotificationEnAttente() async {
    final egliseId = await widget.serviceArrierePlan
        .egliseNotificationEnAttente();
    if (!mounted || egliseId == null || egliseId.isEmpty) return;
    try {
      final carte = await context.read<AppState>().api.carteQrBienvenue(
        egliseId,
      );
      if (mounted) _ouvrirQr(carte);
    } catch (_) {
      if (mounted) {
        showSuccess(context, 'Choisis Je visite avant la carte QR.');
      }
    }
  }

  Future<void> _basculerArrierePlan() async {
    if (_arrierePlanEnCours) return;
    if (_statutArrierePlan.actif) {
      setState(() => _arrierePlanEnCours = true);
      final statut = await widget.serviceArrierePlan.desactiver();
      if (!mounted) return;
      setState(() {
        _statutArrierePlan = statut;
        _arrierePlanEnCours = false;
      });
      showSuccess(context, 'Bienvenue automatique désactivée.');
      return;
    }
    final accepte = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: MaquetteTokens.blanc,
        title: const Text('Bienvenue automatique'),
        content: const Text(
          'Le téléphone détecte seulement l’entrée dans la zone de l’église. '
          'Aucun suivi continu. Notification locale, carte QR au toucher. '
          'Présence seulement après scan à l’accueil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Plus tard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Activer'),
          ),
        ],
      ),
    );
    if (accepte != true || !mounted) return;
    setState(() => _arrierePlanEnCours = true);
    try {
      final zones = await context.read<AppState>().api.zonesBienvenue(
        latitude: _position?.latitude,
        longitude: _position?.longitude,
      );
      if (zones.isEmpty) {
        if (mounted) {
          showSuccess(
            context,
            'Aucune église Bienvenue confirmée près de toi.',
          );
        }
        return;
      }
      final statut = await widget.serviceArrierePlan.activer(zones);
      if (!mounted) return;
      setState(() => _statutArrierePlan = statut);
      showSuccess(
        context,
        statut.actif
            ? 'Bienvenue automatique activée · ${statut.zones} zones'
            : statut.message.isEmpty
            ? 'Autorisation arrière-plan requise.'
            : statut.message,
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _arrierePlanEnCours = false);
    }
  }

  Widget _bienvenueAutomatique() {
    if (widget.public || !widget.serviceArrierePlan.plateformeMobile) {
      return const SizedBox.shrink();
    }
    final actif = _statutArrierePlan.actif;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _arrierePlanEnCours ? null : _basculerArrierePlan,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  actif ? Icons.notifications_active : Icons.notifications_none,
                  color: MaquetteTokens.bleu,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    actif
                        ? 'Bienvenue automatique activée · ${_statutArrierePlan.zones} zones'
                        : 'Bienvenue automatique',
                    style: MaquetteTokens.texte(
                      taille: 14,
                      poids: FontWeight.w700,
                    ),
                  ),
                ),
                if (_arrierePlanEnCours)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Text(
                    actif ? 'Désactiver' : 'Activer',
                    style: MaquetteTokens.texte(
                      taille: 13,
                      poids: FontWeight.w700,
                      couleur: MaquetteTokens.bleu,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final annuaire = await context.read<AppState>().api.annuaireEglisesCarte(
        recherche: _recherche.text.trim().isEmpty
            ? null
            : _recherche.text.trim(),
        latitude: _position?.latitude,
        longitude: _position?.longitude,
        public: widget.public,
      );
      if (!mounted) return;
      setState(() {
        final urlChangee =
            annuaire.fournisseurCarte.urlTuiles != _fournisseurCarte.urlTuiles;
        _eglises = annuaire.eglises;
        _rayonUtiliseKm = annuaire.rayonUtiliseKm;
        _rayonElargi = annuaire.rayonElargi;
        _fournisseurCarte = annuaire.fournisseurCarte;
        if (urlChangee) {
          _tuileReussie = false;
          _tuileEnErreur = false;
          _tuilesChargees.clear();
          _generationTuiles++;
        }
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = '$e';
      });
    }
  }

  void _rechercher(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _charger);
  }

  Future<PositionCarteEglises> _positionReelle() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Localisation éteinte sur l’appareil.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Localisation refusée.');
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return PositionCarteEglises(
      position.latitude,
      position.longitude,
      position.accuracy,
    );
  }

  Future<void> _localiser() async {
    if (_localisation) return;
    setState(() => _localisation = true);
    try {
      final position = await (widget.fournisseurPosition ?? _positionReelle)();
      if (!mounted) return;
      setState(() => _position = position);
      await _charger();
      if (!mounted) return;
      _recentrer(position.latitude, position.longitude, 14);
      final precision = position.precisionMetres.round();
      if (precision > 100) {
        showSuccess(context, 'Position imprécise · $precision m');
        return;
      }
      showSuccess(context, 'Position trouvée · $precision m');
      if (!widget.public) await _verifierBienvenue(position);
    } catch (e) {
      if (!mounted) return;
      showSuccess(context, '$e'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  double _distance(EgliseCarte eglise, PositionCarteEglises position) {
    const rayonTerre = 6371000.0;
    double rad(double degres) => degres * math.pi / 180;
    final dLat = rad(eglise.latitude - position.latitude);
    final dLon = rad(eglise.longitude - position.longitude);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(position.latitude)) *
            math.cos(rad(eglise.latitude)) *
            math.pow(math.sin(dLon / 2), 2);
    return rayonTerre * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  Future<void> _verifierBienvenue(PositionCarteEglises position) async {
    final candidates = _eglises.where((e) => e.bienvenueActive).toList()
      ..sort(
        (a, b) => _distance(a, position).compareTo(_distance(b, position)),
      );
    if (candidates.isEmpty) return;
    final cible = candidates.first;
    final distance = _distance(cible, position);
    final tolerance = math.min(position.precisionMetres, 50);
    // Coordonnée approximative, serveur seul tranche avec épingle exacte.
    if (cible.visibilite == 'exact' &&
        distance > cible.bienvenueRayonMetres + tolerance) {
      return;
    }
    if (cible.visibilite != 'exact' && distance > 1500) return;
    try {
      final carte = await context.read<AppState>().api.signalerEntreeBienvenue(
        egliseId: cible.id,
        latitude: position.latitude,
        longitude: position.longitude,
        precisionMetres: position.precisionMetres,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: MaquetteTokens.blanc,
          title: const Text('Bienvenue dans la maison du Seigneur.'),
          content: Text(carte.eglise.nom),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fermer'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _ouvrirQr(carte);
              },
              child: const Text('Carte QR'),
            ),
          ],
        ),
      );
    } catch (_) {
      // Hors zone exacte, aucun message faux, carte reste utilisable.
    }
  }

  void _recentrer(double latitude, double longitude, double zoom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mode != ModeCarteEglises.carte) return;
      try {
        _controleurCarte.move(LatLng(latitude, longitude), zoom);
      } catch (_) {}
    });
  }

  LatLng get _centre {
    if (_position != null) {
      return LatLng(_position!.latitude, _position!.longitude);
    }
    if (_eglises.isNotEmpty) {
      return LatLng(_eglises.first.latitude, _eglises.first.longitude);
    }
    return const LatLng(5.3599, -4.0083);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.blanc,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _entete(),
            _barreRecherche(),
            _bascule(),
            _bienvenueAutomatique(),
            if (_rayonUtiliseKm != null) _rayon(),
            Expanded(child: _contenu()),
          ],
        ),
      ),
    );
  }

  Widget _entete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back, size: 20),
            label: const Text('Retour'),
            style: TextButton.styleFrom(
              foregroundColor: MaquetteTokens.bleu,
              minimumSize: const Size(44, 44),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Églises près de moi',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MaquetteTokens.texte(taille: 22, poids: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _chargement ? null : _charger,
            icon: const Icon(Icons.refresh, color: MaquetteTokens.bleu),
          ),
        ],
      ),
    );
  }

  Widget _barreRecherche() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: TextField(
        controller: _recherche,
        onChanged: _rechercher,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _charger(),
        decoration: InputDecoration(
          hintText: 'Nom, ville ou code',
          prefixIcon: const Icon(Icons.search, color: MaquetteTokens.gris),
          suffixIcon: _recherche.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Effacer',
                  onPressed: () {
                    _recherche.clear();
                    _charger();
                  },
                  icon: const Icon(Icons.close),
                ),
          filled: true,
          fillColor: MaquetteTokens.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }

  Widget _bascule() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SegmentedButton<ModeCarteEglises>(
        segments: const [
          ButtonSegment(
            value: ModeCarteEglises.carte,
            icon: Icon(Icons.map_outlined),
            label: Text('Carte'),
          ),
          ButtonSegment(
            value: ModeCarteEglises.liste,
            icon: Icon(Icons.list),
            label: Text('Liste'),
          ),
        ],
        selected: {_mode},
        onSelectionChanged: (choix) => setState(() => _mode = choix.first),
        style: SegmentedButton.styleFrom(
          backgroundColor: MaquetteTokens.blanc,
          selectedBackgroundColor: MaquetteTokens.bleu,
          selectedForegroundColor: MaquetteTokens.blanc,
          foregroundColor: MaquetteTokens.encre,
          side: const BorderSide(color: MaquetteTokens.ligne),
        ),
      ),
    );
  }

  Widget _rayon() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Chip(
          avatar: const Icon(Icons.radar, size: 18, color: MaquetteTokens.bleu),
          label: Text(
            _rayonElargi
                ? 'Rayon élargi · $_rayonUtiliseKm km'
                : 'Rayon · $_rayonUtiliseKm km',
          ),
          backgroundColor: MaquetteTokens.surface,
          side: BorderSide.none,
        ),
      ),
    );
  }

  Widget _contenu() {
    if (_chargement && _eglises.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erreur != null && _eglises.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                size: 42,
                color: MaquetteTokens.gris,
              ),
              const SizedBox(height: 12),
              const Text(
                'Carte indisponible',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _erreur!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: MaquetteTokens.gris),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _charger, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: _mode == ModeCarteEglises.carte ? _carte() : _liste(),
        ),
        Positioned(
          right: 16,
          bottom: 112,
          child: Material(
            color: MaquetteTokens.bleu,
            elevation: 6,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: _localisation ? null : _localiser,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _localisation
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: MaquetteTokens.blanc,
                            ),
                          )
                        : const Icon(
                            Icons.my_location,
                            color: MaquetteTokens.blanc,
                          ),
                    const SizedBox(width: 8),
                    Text(
                      _localisation ? 'Recherche…' : 'Localise-moi',
                      style: const TextStyle(color: MaquetteTokens.blanc),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _carte() {
    return Stack(
      children: [
        FlutterMap(
          mapController: _controleurCarte,
          options: MapOptions(
            initialCenter: _centre,
            initialZoom: _position == null ? 11 : 14,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: const Color(0xFFEEF3F0),
            backgroundGridOptions: null,
          ),
          children: [
            TileLayer(
              key: ValueKey(
                'tuiles-$_generationTuiles-${_fournisseurCarte.urlTuiles}',
              ),
              urlTemplate: _fournisseurCarte.urlTuiles,
              userAgentPackageName: 'ci.esystemchurch.esystem_church',
              maxNativeZoom: 19,
              panBuffer: 0,
              keepBuffer: 1,
              tileProvider: widget.fournisseurTuiles ?? _tuilesProduction,
              evictErrorTileStrategy:
                  EvictErrorTileStrategy.notVisibleRespectMargin,
              errorTileCallback: (_, _, _) => _signalerTuileEnErreur(),
              tileBuilder: (context, tileWidget, tile) {
                if (tile.loadFinishedAt != null && !tile.loadError) {
                  _signalerTuileReussie(tile.coordinates);
                }
                return tileWidget;
              },
            ),
            MarkerLayer(
              markers: [
                if (_position != null)
                  Marker(
                    point: LatLng(_position!.latitude, _position!.longitude),
                    width: 34,
                    height: 34,
                    child: Container(
                      decoration: BoxDecoration(
                        color: MaquetteTokens.blanc,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: MaquetteTokens.bleu,
                          width: 3,
                        ),
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 18,
                        color: MaquetteTokens.bleu,
                      ),
                    ),
                  ),
                for (final eglise in _eglises)
                  Marker(
                    point: LatLng(eglise.latitude, eglise.longitude),
                    width: 48,
                    height: 48,
                    child: Semantics(
                      button: true,
                      label: eglise.nom,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _ouvrirFiche(eglise),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _selection?.id == eglise.id
                                ? MaquetteTokens.encre
                                : MaquetteTokens.bleu,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: MaquetteTokens.blanc,
                              width: 3,
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 6),
                            ],
                          ),
                          child: const Icon(
                            Icons.church,
                            color: MaquetteTokens.blanc,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          left: 10,
          bottom: 104,
          child: Material(
            color: MaquetteTokens.blanc.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _ouvrirLien(
                _fournisseurCarte.attributionUrl,
                'Attribution indisponible',
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Text(
                  _fournisseurCarte.attribution,
                  style: const TextStyle(
                    fontSize: 11,
                    color: MaquetteTokens.encre,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!_tuileReussie && !_tuileEnErreur)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: Center(
              child: Material(
                color: MaquetteTokens.blanc.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(999),
                elevation: 2,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 9),
                      Text('Chargement carte'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_tuileEnErreur)
          Positioned(
            left: 16,
            right: 16,
            top: 16,
            child: Material(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(16),
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      color: MaquetteTokens.gris,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Fond carte indisponible',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: _reessayerTuiles,
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_eglises.isEmpty)
          Positioned(
            left: 16,
            right: 16,
            top: _tuileEnErreur ? 84 : 16,
            child: Material(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(16),
              elevation: 2,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Aucune église visible ici. Élargis la recherche.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _liste() {
    if (_eglises.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aucune église visible ici. Élargis la recherche.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 178),
      itemCount: _eglises.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _carteEglise(_eglises[index]),
    );
  }

  Widget _logo(EgliseCarte eglise, double taille) {
    final brut = eglise.logoUrl;
    if (brut != null && brut.isNotEmpty) {
      final base = context.read<AppState>().apiBaseUrl;
      final url = brut.startsWith('http') ? brut : '$base$brut';
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          url,
          width: taille,
          height: taille,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _logoRepli(taille),
        ),
      );
    }
    return _logoRepli(taille);
  }

  Widget _logoRepli(double taille) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        MaquetteTokens.logoAsset,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            const Icon(Icons.church, color: MaquetteTokens.bleu),
      ),
    );
  }

  String _culteLibelle(EgliseCarte eglise) {
    final date = eglise.prochainCulteAt?.toLocal();
    if (date == null) return 'Culte à confirmer';
    String deux(int v) => v.toString().padLeft(2, '0');
    final titre = eglise.prochainCulteTitre?.trim();
    final quand =
        '${deux(date.day)}/${deux(date.month)} · ${deux(date.hour)}:${deux(date.minute)}';
    return titre == null || titre.isEmpty ? quand : '$titre · $quand';
  }

  Widget _carteEglise(EgliseCarte eglise) {
    return Material(
      color: MaquetteTokens.blanc,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _ouvrirFiche(eglise),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: MaquetteTokens.ligne),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _logo(eglise, 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eglise.nom,
                      style: MaquetteTokens.texte(
                        taille: 16,
                        poids: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if ((eglise.ville ?? '').isNotEmpty) eglise.ville!,
                        if (eglise.distanceLibelle.isNotEmpty)
                          eglise.distanceLibelle,
                        eglise.code,
                      ].join(' · '),
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.gris,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _culteLibelle(eglise),
                      style: MaquetteTokens.texte(
                        taille: 13,
                        couleur: MaquetteTokens.bleu,
                        poids: FontWeight.w600,
                      ),
                    ),
                    if (eglise.propreEglise ||
                        eglise.memeMinistere ||
                        eglise.visitePrevue) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (eglise.propreEglise) _badge('Mon église'),
                          if (!eglise.propreEglise && eglise.memeMinistere)
                            _badge('Même ministère'),
                          if (eglise.visitePrevue) _badge('Visite prévue'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: MaquetteTokens.gris),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String texte) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: MaquetteTokens.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        style: MaquetteTokens.texte(
          taille: 11,
          poids: FontWeight.w700,
          couleur: MaquetteTokens.bleu,
        ),
      ),
    );
  }

  Future<void> _ouvrirLien(String url, String erreur) async {
    final ouvert = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ouvert && mounted) showSuccess(context, erreur);
  }

  void _ouvrirFiche(EgliseCarte eglise) {
    setState(() => _selection = eglise);
    _recentrer(eglise.latitude, eglise.longitude, 14);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MaquetteTokens.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FicheEgliseCarte(
        eglise: eglise,
        logo: _logo(eglise, 64),
        culteLibelle: _culteLibelle(eglise),
        onLien: _ouvrirLien,
        onVisite: () => _prevoirVisite(eglise),
        onQr: () => _demanderQr(eglise),
        actionsVisite: !widget.public,
      ),
    );
  }

  Future<bool> _prevoirVisite(EgliseCarte eglise) async {
    try {
      final reponse = await context.read<AppState>().api.prevoirVisiteEglise(
        eglise.id,
      );
      if (!mounted) return false;
      setState(() {
        _eglises = [
          for (final e in _eglises)
            if (e.id == eglise.id) e.copieVisitePrevue() else e,
        ];
      });
      showSuccess(context, reponse['message'] as String? ?? 'Visite prévue.');
      return true;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return false;
    }
  }

  Future<void> _demanderQr(EgliseCarte eglise) async {
    try {
      final carte = await context.read<AppState>().api.carteQrBienvenue(
        eglise.id,
      );
      if (!mounted) return;
      Navigator.maybePop(context);
      _ouvrirQr(carte);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _ouvrirQr(CarteQrBienvenue carte) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MaquetteTokens.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CarteQrBienvenueSheet(carteInitiale: carte),
    );
  }
}

class _FicheEgliseCarte extends StatefulWidget {
  const _FicheEgliseCarte({
    required this.eglise,
    required this.logo,
    required this.culteLibelle,
    required this.onLien,
    required this.onVisite,
    required this.onQr,
    this.actionsVisite = true,
  });

  final EgliseCarte eglise;
  final Widget logo;
  final String culteLibelle;
  final Future<void> Function(String url, String erreur) onLien;
  final Future<bool> Function() onVisite;
  final Future<void> Function() onQr;
  final bool actionsVisite;

  @override
  State<_FicheEgliseCarte> createState() => _FicheEgliseCarteState();
}

class _FicheEgliseCarteState extends State<_FicheEgliseCarte> {
  bool _visiteEnCours = false;
  bool _qrEnCours = false;
  late bool _visitePrevue = widget.eglise.visitePrevue;

  @override
  Widget build(BuildContext context) {
    final eglise = widget.eglise;
    final itineraire =
        'https://www.google.com/maps/dir/?api=1&destination='
        '${eglise.latitude},${eglise.longitude}';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: MaquetteTokens.ligne,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                widget.logo,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        eglise.nom,
                        style: MaquetteTokens.texte(
                          taille: 20,
                          poids: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if ((eglise.ville ?? '').isNotEmpty) eglise.ville!,
                          if (eglise.distanceLibelle.isNotEmpty)
                            eglise.distanceLibelle,
                          eglise.code,
                        ].join(' · '),
                        style: MaquetteTokens.texte(
                          taille: 13,
                          couleur: MaquetteTokens.gris,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        widget.culteLibelle,
                        style: MaquetteTokens.texte(
                          taille: 13,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.bleu,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              eglise.visibilite == 'exact'
                  ? (eglise.adresse ?? 'Adresse exacte consentie')
                  : 'Zone approximative consentie',
              style: MaquetteTokens.texte(
                taille: 13,
                couleur: MaquetteTokens.gris,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        widget.onLien(itineraire, 'Itinéraire indisponible'),
                    icon: const Icon(Icons.directions),
                    label: const Text('Itinéraire'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: eglise.telephone == null
                        ? null
                        : () => widget.onLien(
                            'tel:${eglise.telephone}',
                            'Appel indisponible',
                          ),
                    icon: const Icon(Icons.call_outlined),
                    label: const Text('Appeler'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: eglise.whatsappLien == null
                        ? null
                        : () => widget.onLien(
                            eglise.whatsappLien!,
                            'WhatsApp indisponible',
                          ),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('WhatsApp'),
                  ),
                ),
                if (widget.actionsVisite) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _visiteEnCours
                          ? null
                          : () async {
                              setState(() => _visiteEnCours = true);
                              final ok = await widget.onVisite();
                              if (!mounted) return;
                              setState(() {
                                _visiteEnCours = false;
                                if (ok) _visitePrevue = true;
                              });
                            },
                      icon: _visiteEnCours
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.favorite_border),
                      label: Text(
                        _visitePrevue ? 'Visite prévue' : 'Je visite',
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (eglise.telephone == null || eglise.whatsappLien == null) ...[
              const SizedBox(height: 8),
              const Text(
                'Contact public non consenti par cette église.',
                style: TextStyle(fontSize: 12, color: MaquetteTokens.gris),
              ),
            ],
            if (widget.actionsVisite) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: !_visitePrevue || _qrEnCours
                      ? null
                      : () async {
                          setState(() => _qrEnCours = true);
                          await widget.onQr();
                          if (mounted) setState(() => _qrEnCours = false);
                        },
                  icon: _qrEnCours
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.qr_code_2),
                  label: const Text('Carte QR temporaire'),
                ),
              ),
              if (!_visitePrevue) ...[
                const SizedBox(height: 6),
                const Text(
                  'Choisis Je visite avant la carte QR.',
                  style: TextStyle(fontSize: 12, color: MaquetteTokens.gris),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CarteQrBienvenueSheet extends StatefulWidget {
  const _CarteQrBienvenueSheet({required this.carteInitiale});
  final CarteQrBienvenue carteInitiale;

  @override
  State<_CarteQrBienvenueSheet> createState() => _CarteQrBienvenueSheetState();
}

class _CarteQrBienvenueSheetState extends State<_CarteQrBienvenueSheet> {
  late CarteQrBienvenue _carte = widget.carteInitiale;
  Timer? _timer;
  bool _renouvellement = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _renouveler());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _renouveler() async {
    if (_renouvellement) return;
    setState(() => _renouvellement = true);
    try {
      final carte = await context.read<AppState>().api.carteQrBienvenue(
        _carte.eglise.id,
      );
      if (!mounted) return;
      setState(() {
        _carte = carte;
        _erreur = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _renouvellement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Bienvenue dans la maison du Seigneur.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              _carte.eglise.nom,
              textAlign: TextAlign.center,
              style: const TextStyle(color: MaquetteTokens.gris),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: MaquetteTokens.blanc,
                border: Border.all(color: MaquetteTokens.ligne),
                borderRadius: BorderRadius.circular(20),
              ),
              child: QrImageView(
                data: _carte.jeton,
                size: 230,
                backgroundColor: MaquetteTokens.blanc,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: MaquetteTokens.encre,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: MaquetteTokens.encre,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _renouvellement
                  ? 'Renouvellement…'
                  : 'QR temporaire · renouvelé toutes les 30 secondes',
              textAlign: TextAlign.center,
              style: const TextStyle(color: MaquetteTokens.gris),
            ),
            if (_erreur != null) ...[
              const SizedBox(height: 8),
              Text(
                _erreur!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: MaquetteTokens.gris),
              ),
              TextButton(
                onPressed: _renouveler,
                child: const Text('Réessayer'),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Présente ce QR à l’accueil. Aucune présence automatique.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
