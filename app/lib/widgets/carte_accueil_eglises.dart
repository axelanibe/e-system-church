import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../maquette/tokens.dart';
import '../models/bienvenue_adresse.dart';
import '../screens/carte_eglises_screen.dart';
import '../state/app_state.dart';
import 'common_widgets.dart';

/// Aperçu carte accueil fidèle et visiteur.
///
/// Églises consenties seulement, trois maximum.
/// Masqué chargement, erreur ou aucune église.
/// Position demandée seulement au toucher Localise-moi.
/// Toucher carte ou église ouvre la carte complète.
class CarteAccueilEglises extends StatefulWidget {
  const CarteAccueilEglises({
    super.key,
    this.public = false,
    this.annuaireInitial,
    this.fournisseurPosition,
    this.fournisseurTuiles,
    this.onOuvrirCarte,
  });

  /// Visiteur sans session, annuaire public consenties seulement.
  final bool public;
  final AnnuaireEglisesCarte? annuaireInitial;
  final FournisseurPositionCarte? fournisseurPosition;
  final TileProvider? fournisseurTuiles;
  final VoidCallback? onOuvrirCarte;

  @override
  State<CarteAccueilEglises> createState() => _CarteAccueilEglisesState();
}

class _CarteAccueilEglisesState extends State<CarteAccueilEglises> {
  final _controleurCarte = MapController();
  late final NetworkTileProvider _tuilesProduction = NetworkTileProvider(
    headers: {
      'User-Agent':
          'e-System-Church/0.8.0 '
          '(ci.esystemchurch.esystem_church; '
          'contact: e-system@connexionprophetique.com)',
    },
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: 100000000,
      overrideFreshAge: const Duration(days: 7),
    ),
  );
  AnnuaireEglisesCarte? _annuaire;
  PositionCarteEglises? _position;
  bool _localisation = false;

  List<EgliseCarte> get _eglises =>
      (_annuaire?.eglises ?? const <EgliseCarte>[]).take(3).toList();

  @override
  void initState() {
    super.initState();
    _annuaire = widget.annuaireInitial;
    if (_annuaire == null) _charger();
  }

  @override
  void dispose() {
    _controleurCarte.dispose();
    unawaited(_tuilesProduction.dispose());
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final annuaire = await context.read<AppState>().api.annuaireEglisesCarte(
        latitude: _position?.latitude,
        longitude: _position?.longitude,
        public: widget.public,
      );
      if (mounted) setState(() => _annuaire = annuaire);
    } catch (_) {
      if (mounted) {
        setState(() => _annuaire = const AnnuaireEglisesCarte());
      }
    }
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _controleurCarte.move(
            LatLng(position.latitude, position.longitude),
            13,
          );
        } catch (_) {}
      });
      final precision = position.precisionMetres.round();
      showSuccess(
        context,
        precision > 100
            ? 'Position imprécise · $precision m'
            : 'Position trouvée · $precision m',
      );
    } catch (e) {
      if (mounted) {
        showSuccess(context, '$e'.replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  void _ouvrirCarte() {
    if (widget.onOuvrirCarte != null) {
      widget.onOuvrirCarte!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => CarteEglisesScreen(
          annuaireInitial: _annuaire,
          fournisseurPosition: widget.fournisseurPosition,
          fournisseurTuiles: widget.fournisseurTuiles,
          public: widget.public,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final eglises = _eglises;
    if (eglises.isEmpty) return const SizedBox.shrink();
    final tablette = MediaQuery.sizeOf(context).width >= 600;
    final centre =
        _position == null
        ? LatLng(eglises.first.latitude, eglises.first.longitude)
        : LatLng(_position!.latitude, _position!.longitude);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
          child: Text(
            context.read<AppState>().church?.organisation.libellePresDeMoi ??
            'Églises près de moi',
            style: MaquetteTokens.texte(
              taille: 16.5,
              poids: FontWeight.w700,
              hauteur: 1.2,
            ),
          ),
        ),
        Material(
          color: MaquetteTokens.blanc,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SizedBox(
                height: tablette ? 220 : 180,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: FlutterMap(
                          mapController: _controleurCarte,
                          options: MapOptions(
                            initialCenter: centre,
                            initialZoom: _position == null ? 12 : 13,
                            minZoom: 3,
                            maxZoom: 19,
                            interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.none,
                            ),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  _annuaire!.fournisseurCarte.urlTuiles,
                              userAgentPackageName:
                                  'ci.esystemchurch.esystem_church',
                              maxNativeZoom: 19,
                              panBuffer: 0,
                              keepBuffer: 1,
                              tileProvider:
                                  widget.fournisseurTuiles ?? _tuilesProduction,
                            ),
                            MarkerLayer(
                              markers: [
                                if (_position != null)
                                  Marker(
                                    point: LatLng(
                                      _position!.latitude,
                                      _position!.longitude,
                                    ),
                                    width: 30,
                                    height: 30,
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
                                        size: 16,
                                        color: MaquetteTokens.bleu,
                                      ),
                                    ),
                                  ),
                                for (final eglise in eglises)
                                  Marker(
                                    point: LatLng(
                                      eglise.latitude,
                                      eglise.longitude,
                                    ),
                                    width: 42,
                                    height: 42,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: MaquetteTokens.bleu,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: MaquetteTokens.blanc,
                                          width: 3,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.church,
                                        color: MaquetteTokens.blanc,
                                        size: 21,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Semantics(
                        button: true,
                        label:
                            context
                                        .read<AppState>()
                                        .church
                                        ?.organisation
                                        .estEglise ??
                                    true
                                ? 'Ouvrir la carte des églises'
                                : 'Ouvrir la carte des organisations',
                        child: InkWell(onTap: _ouvrirCarte),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: MaquetteTokens.blanc.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _annuaire!.fournisseurCarte.attribution,
                            style: const TextStyle(
                              fontSize: 11,
                              color: MaquetteTokens.encre,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: FilledButton.icon(
                        onPressed: _localisation ? null : _localiser,
                        icon:
                            _localisation
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: MaquetteTokens.blanc,
                                ),
                              )
                            : const Icon(Icons.my_location, size: 19),
                        label: Text(
                          _localisation ? 'Recherche…' : 'Localise-moi',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: MaquetteTokens.bleu,
                          foregroundColor: MaquetteTokens.blanc,
                          minimumSize: const Size(44, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < eglises.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.only(left: 58),
                    child: Divider(height: 1, color: MaquetteTokens.ligne),
                  ),
                InkWell(
                  onTap: _ouvrirCarte,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: MaquetteTokens.bleu,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.church,
                            color: MaquetteTokens.blanc,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                eglises[i].nom,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 15,
                                  poids: FontWeight.w700,
                                  hauteur: 1.2,
                                ),
                              ),
                              if ((eglises[i].ville ?? '').trim().isNotEmpty)
                                Text(
                                  eglises[i].ville!.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MaquetteTokens.texte(
                                    taille: 13,
                                    couleur: MaquetteTokens.gris,
                                    hauteur: 1.25,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (eglises[i].distanceLibelle.isNotEmpty)
                          Text(
                            eglises[i].distanceLibelle,
                            style: MaquetteTokens.texte(
                              taille: 13,
                              poids: FontWeight.w600,
                              couleur: MaquetteTokens.gris,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
