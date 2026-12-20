import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/bienvenue_adresse.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

/// Position renvoyée par Localise-moi, précision mètres incluse.
class PositionBienvenue {
  const PositionBienvenue(this.latitude, this.longitude, this.precisionMetres);
  final double latitude;
  final double longitude;
  final double precisionMetres;
}

typedef FournisseurPositionBienvenue = Future<PositionBienvenue> Function();

enum _EtatLocalisation { repos, recherche, trouve, imprecis, refuse, erreur }

/// Réglage Bienvenue lot 1, copie maquette validée.
/// Adresse, Localise-moi, rayon, annuaire, revendication, WhatsApp.
/// Aucun annuaire public, aucune géofence, aucun QR nouveau ici.
class ReglageBienvenueAdresseScreen extends StatefulWidget {
  const ReglageBienvenueAdresseScreen({
    super.key,
    this.fournisseurPosition,
    this.reglageInitial,
  });

  final FournisseurPositionBienvenue? fournisseurPosition;
  final ReglageBienvenueAdresse? reglageInitial;

  @override
  State<ReglageBienvenueAdresseScreen> createState() =>
      _ReglageBienvenueAdresseScreenState();
}

class _ReglageBienvenueAdresseScreenState
    extends State<ReglageBienvenueAdresseScreen> {
  static const _bleu = Color(0xFF1457D9);
  static const _bleuFonce = Color(0xFF082A6E);
  static const _bleuTexte = Color(0xFF0B3A96);
  static const _fondDoux = Color(0xFFE8F0FE);
  static const _bordure = Color(0xFFD7E4FB);
  static const _gris = Color(0xFF5A6F8F);

  final _adresse = TextEditingController();
  final _ville = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _lienMap = TextEditingController();
  final _whatsapp = TextEditingController();
  final _scroll = ScrollController();
  final _cleCarte = GlobalKey();

  bool _chargement = true;
  bool _enregistrement = false;
  bool _bienvenueActive = false;
  double _rayon = 150;
  String _visibilite = 'masque';
  String? _visibiliteDemandee;
  String _revendication = 'non_demandee';
  String _source = 'manuel';
  int? _precision;
  bool _whatsappConsentement = false;
  String? _whatsappLien;
  QualiteAdresse _qualite = const QualiteAdresse();
  ApercuImportAdresse? _apercu;
  bool _attestation = false;
  bool _suivi = false;
  _EtatLocalisation _etat = _EtatLocalisation.repos;
  String _chipLocalisation = 'Touchez la cible pour vous localiser.';
  Offset _epingle = const Offset(0.5, 0.5);
  double? _centreLat;
  double? _centreLon;

  @override
  void initState() {
    super.initState();
    final initial = widget.reglageInitial;
    if (initial != null) {
      _remplir(initial);
      _chargement = false;
    } else {
      _charger();
    }
  }

  @override
  void dispose() {
    _adresse.dispose();
    _ville.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _lienMap.dispose();
    _whatsapp.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final reglage =
          await context.read<AppState>().api.reglageBienvenueAdresse();
      if (!mounted) return;
      setState(() {
        _remplir(reglage);
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _chargement = false);
      showApiError(context, e);
    }
  }

  void _remplir(ReglageBienvenueAdresse r) {
    _bienvenueActive = r.bienvenueActive;
    _rayon = r.rayonMetres.toDouble();
    _adresse.text = r.adresse ?? '';
    _ville.text = r.ville ?? '';
    _latitude.text = r.latitude?.toStringAsFixed(5) ?? '';
    _longitude.text = r.longitude?.toStringAsFixed(5) ?? '';
    _centreLat = r.latitude;
    _centreLon = r.longitude;
    _epingle = const Offset(0.5, 0.5);
    _source = r.adresseSource ?? 'manuel';
    _precision = r.adressePrecisionMetres;
    _visibilite = r.visibilite;
    _visibiliteDemandee = r.visibiliteDemandee;
    _lienMap.text = r.lienMap ?? '';
    _revendication = r.revendicationStatut;
    _whatsapp.text = r.whatsappNumero ?? '';
    _whatsappConsentement = r.whatsappConsentement;
    _whatsappLien = r.whatsappLien;
    _qualite = r.qualite;
  }

  void _toast(String message) => showSuccess(context, message);

  double? _nombre(String texte) =>
      double.tryParse(texte.trim().replaceAll(',', '.'));

  Future<PositionBienvenue> _positionReelle() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const _RefusLocalisation('Localisation éteinte sur l’appareil.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const _RefusLocalisation('refusee');
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return PositionBienvenue(
      position.latitude,
      position.longitude,
      position.accuracy,
    );
  }

  Future<void> _localiser() async {
    if (_etat == _EtatLocalisation.recherche) return;
    setState(() {
      _etat = _EtatLocalisation.recherche;
      _chipLocalisation = 'Recherche de votre position…';
    });
    try {
      final position = await (widget.fournisseurPosition ?? _positionReelle)();
      if (!mounted) return;
      final precision = position.precisionMetres.round();
      final imprecis = precision > 50;
      setState(() {
        _centreLat = position.latitude;
        _centreLon = position.longitude;
        _epingle = const Offset(0.5, 0.5);
        _latitude.text = position.latitude.toStringAsFixed(5);
        _longitude.text = position.longitude.toStringAsFixed(5);
        _precision = precision;
        _source = 'localise_moi';
        _suivi = true;
        _etat =
            imprecis ? _EtatLocalisation.imprecis : _EtatLocalisation.trouve;
        _chipLocalisation =
            imprecis
                ? 'Position imprécise · précision $precision m. Corrigez l’épingle.'
                : 'Position trouvée · précision $precision m';
      });
      _toast(imprecis ? 'Position imprécise' : 'Position trouvée');
    } on _RefusLocalisation catch (e) {
      if (!mounted) return;
      setState(() {
        _etat = _EtatLocalisation.refuse;
        _suivi = false;
        _chipLocalisation =
            'Localisation refusée. Corrigez l’épingle à la main.';
      });
      _toast(e.message == 'refusee' ? 'Localisation refusée' : e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _etat = _EtatLocalisation.erreur;
        _suivi = false;
        _chipLocalisation =
            'Position introuvable. Corrigez l’épingle à la main.';
      });
      _toast('Position introuvable, réessayez');
    }
  }

  void _placerEpingle(Offset fraction, Size taille) {
    final x = fraction.dx.clamp(0.05, 0.95);
    final y = fraction.dy.clamp(0.08, 0.92);
    final centreLat = _centreLat ?? _nombre(_latitude.text) ?? 5.355;
    final centreLon = _centreLon ?? _nombre(_longitude.text) ?? -3.889;
    // Échelle carte locale, environ 13 m par pixel à 390.
    final lat = centreLat + (0.5 - y) * taille.height * 0.00004;
    final lon = centreLon + (x - 0.5) * taille.width * 0.00004;
    setState(() {
      _epingle = Offset(x, y);
      _latitude.text = lat.toStringAsFixed(5);
      _longitude.text = lon.toStringAsFixed(5);
      _source = 'manuel';
      if (_suivi) {
        _suivi = false;
        _etat = _EtatLocalisation.repos;
        _chipLocalisation = 'Suivi désactivé. Touchez la cible pour recentrer.';
      }
    });
  }

  void _geocoder() {
    final texte = _adresse.text.trim();
    if (texte.isEmpty) {
      _toast('Écrivez d’abord l’adresse');
      return;
    }
    final trouve = RegExp(
      r'(-?\d+(?:[.,]\d+)?)\s*[, ]\s*(-?\d+(?:[.,]\d+)?)',
    ).firstMatch(texte);
    final lat = trouve == null ? null : _nombre(trouve.group(1)!);
    final lon = trouve == null ? null : _nombre(trouve.group(2)!);
    if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
      setState(() {
        _centreLat = lat;
        _centreLon = lon;
        _epingle = const Offset(0.5, 0.5);
        _latitude.text = lat.toStringAsFixed(5);
        _longitude.text = lon.toStringAsFixed(5);
        _source = 'manuel';
      });
      _toast('Adresse géocodée');
      return;
    }
    // Aucun fournisseur payant, aucune extraction interdite.
    setState(() {
      _chipLocalisation =
          'Géocodage indisponible. Placez l’épingle ou Localise-moi.';
    });
    _toast('Placez l’épingle ou touchez Localise-moi');
  }

  String get _chipVisibilite {
    if (_visibiliteDemandee == 'exact' && _visibilite != 'exact') {
      return 'Exact demandé, vérification en cours.';
    }
    return switch (_visibilite) {
      'exact' => 'Visible, adresse exacte, consentement public vérifié.',
      'approximatif' => 'Visible, secteur approximatif seulement.',
      _ => 'Invisible dans l’annuaire.',
    };
  }

  Future<void> _importerLien() async {
    final lien = _lienMap.text.trim();
    if (lien.isEmpty) {
      _toast('Collez d’abord le lien de la fiche');
      return;
    }
    try {
      final apercu = await context.read<AppState>().api.apercuImportAdresse(
        lien,
      );
      if (!mounted) return;
      setState(() {
        _apercu = apercu;
        _qualite = apercu.qualite;
      });
      _toast('Aperçu import prêt, rien publié');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _confirmerImport() async {
    final lien = _lienMap.text.trim();
    if (lien.isEmpty) {
      _toast('Collez d’abord le lien de la fiche');
      return;
    }
    try {
      final reglage = await context
          .read<AppState>()
          .api
          .revendiquerFicheAdresse(
            lienMap: lien,
            attestationPropriete: _attestation,
            adresse: _adresse.text.trim().isEmpty ? null : _adresse.text.trim(),
            ville: _ville.text.trim().isEmpty ? null : _ville.text.trim(),
          );
      if (!mounted) return;
      setState(() => _remplir(reglage));
      _toast(reglage.message ?? 'Revendication reçue');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _enregistrer() async {
    final lat = _nombre(_latitude.text);
    final lon = _nombre(_longitude.text);
    if ((_latitude.text.trim().isEmpty) != (_longitude.text.trim().isEmpty) ||
        (_latitude.text.trim().isNotEmpty && (lat == null || lon == null))) {
      _toast('Latitude et longitude valides requises');
      return;
    }
    setState(() => _enregistrement = true);
    try {
      final reglage = await context
          .read<AppState>()
          .api
          .enregistrerBienvenueAdresse({
            'bienvenue_active': _bienvenueActive,
            'rayon_metres': _rayon.round(),
            'adresse':
                _adresse.text.trim().isEmpty ? null : _adresse.text.trim(),
            'ville': _ville.text.trim().isEmpty ? null : _ville.text.trim(),
            'latitude': lat,
            'longitude': lon,
            'adresse_source': _source,
            'adresse_precision_metres': _precision,
            'visibilite': _visibiliteDemandee ?? _visibilite,
            'whatsapp_numero':
                _whatsapp.text.trim().isEmpty ? null : _whatsapp.text.trim(),
            'whatsapp_consentement': _whatsappConsentement,
          });
      if (!mounted) return;
      setState(() => _remplir(reglage));
      _toast('Réglages enregistrés');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  Widget _carte({required String titre, required List<Widget> enfants}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...enfants,
        ],
      ),
    );
  }

  Widget _label(String texte) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      texte,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: _gris,
      ),
    ),
  );

  InputDecoration _decoration(String placeholder) => InputDecoration(
    hintText: placeholder,
    hintStyle: const TextStyle(fontSize: 16, color: _gris),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _bordure),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _bordure),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _bleu, width: 1.5),
    ),
  );

  Widget _champ(
    TextEditingController controleur,
    String placeholder, {
    TextInputType? clavier,
  }) => TextField(
    controller: controleur,
    keyboardType: clavier,
    style: const TextStyle(fontSize: 16),
    decoration: _decoration(placeholder),
  );

  Widget _bouton(String texte, VoidCallback? action, {bool primaire = true}) =>
      SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: action,
          style: FilledButton.styleFrom(
            backgroundColor: primaire ? _bleu : _fondDoux,
            foregroundColor: primaire ? Colors.white : _bleuTexte,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(texte),
        ),
      );

  Widget _chip(String texte, {String variante = 'neutre'}) {
    final fond = switch (variante) {
      'ok' => const Color(0xFFE6F5EC),
      'warn' => const Color(0xFFFFF3DD),
      'err' => const Color(0xFFFDE8E8),
      _ => _fondDoux,
    };
    final couleur = switch (variante) {
      'ok' => const Color(0xFF0E7C4A),
      'warn' => const Color(0xFF9A5B00),
      'err' => const Color(0xFFB3261E),
      _ => _bleuTexte,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: couleur,
        ),
      ),
    );
  }

  Widget _carteAdresse() {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final largeur = contraintes.maxWidth;
        final hauteur = largeur * 230 / 340;
        final taille = Size(largeur, hauteur);
        final couleurCible = switch (_etat) {
          _EtatLocalisation.recherche => _bleu,
          _EtatLocalisation.trouve => _bleu,
          _EtatLocalisation.imprecis => const Color(0xFF9A5B00),
          _EtatLocalisation.refuse => const Color(0xFFB3261E),
          _EtatLocalisation.erreur => const Color(0xFFB3261E),
          _EtatLocalisation.repos => const Color(0xFF8AA3C7),
        };
        return Container(
          key: _cleCarte,
          margin: const EdgeInsets.only(top: 12),
          height: hauteur,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF2FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _bordure),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown:
                        (d) => _placerEpingle(
                          Offset(
                            d.localPosition.dx / largeur,
                            d.localPosition.dy / hauteur,
                          ),
                          taille,
                        ),
                    onPanUpdate:
                        (d) => _placerEpingle(
                          Offset(
                            d.localPosition.dx / largeur,
                            d.localPosition.dy / hauteur,
                          ),
                          taille,
                        ),
                    onPanEnd: (_) => _toast('Épingle corrigée'),
                    child: CustomPaint(
                      painter: _PeintreCarte(
                        epingle: _epingle,
                        rayonMetres: _rayon,
                        precisionMetres: _precision,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Material(
                    color: Colors.white,
                    elevation: 4,
                    shadowColor: _bleu.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap:
                          _etat == _EtatLocalisation.recherche
                              ? null
                              : _localiser,
                      child: Container(
                        height: 54,
                        padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _etat == _EtatLocalisation.recherche
                                ? SizedBox(
                                  width: 27,
                                  height: 27,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: couleurCible,
                                  ),
                                )
                                : Icon(
                                  Icons.my_location,
                                  size: 27,
                                  color: couleurCible,
                                ),
                            const SizedBox(width: 8),
                            Text(
                              'Localise-moi',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: couleurCible,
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
          ),
        );
      },
    );
  }

  Widget _segment(String valeur, String libelle) {
    final choisi = (_visibiliteDemandee ?? _visibilite) == valeur;
    return Expanded(
      child: SizedBox(
        height: 44,
        child: FilledButton(
          onPressed: () {
            setState(() {
              _visibiliteDemandee = valeur;
              if (valeur != 'exact') _visibilite = valeur;
            });
            _toast(switch (valeur) {
              'exact' => 'Exact demandé, vérification requise',
              'approximatif' => 'Visible, secteur approximatif seulement',
              _ => 'Invisible dans l’annuaire',
            });
          },
          style: FilledButton.styleFrom(
            backgroundColor: choisi ? _bleu : Colors.transparent,
            foregroundColor: choisi ? Colors.white : _bleuTexte,
            elevation: 0,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
          ),
          child: Text(libelle),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _bleuFonce,
        elevation: 0,
        leading: TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Retour'),
        ),
        leadingWidth: 84,
      ),
      body:
          _chargement
              ? const Center(child: CircularProgressIndicator(color: _bleu))
              : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                children: [
                  const Text(
                    'Réglage Bienvenue',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Mère, tutelle, autonome. Mêmes fonctions.',
                    style: TextStyle(fontSize: 14, color: _gris),
                  ),
                  const SizedBox(height: 14),
                  _carte(
                    titre: 'Bienvenue QR',
                    enfants: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _bienvenueActive
                                  ? 'Activée pour cette église'
                                  : 'Désactivée pour cette église',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                          Switch(
                            value: _bienvenueActive,
                            activeThumbColor: Colors.white,
                            activeTrackColor: _bleu,
                            onChanged: (v) {
                              setState(() => _bienvenueActive = v);
                              _toast(
                                v
                                    ? 'Bienvenue activée'
                                    : 'Bienvenue désactivée',
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  _carte(
                    titre: 'Adresse de l’église',
                    enfants: [
                      _label('Adresse'),
                      _champ(_adresse, 'Saisir l’adresse de l’église'),
                      const SizedBox(height: 10),
                      _label('Ville'),
                      _champ(_ville, 'Saisir la ville'),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: _bouton('Géocoder l’adresse', _geocoder),
                      ),
                      _carteAdresse(),
                      const SizedBox(height: 10),
                      Center(
                        child: _chip(
                          _chipLocalisation,
                          variante: switch (_etat) {
                            _EtatLocalisation.trouve => 'ok',
                            _EtatLocalisation.imprecis => 'warn',
                            _EtatLocalisation.refuse => 'err',
                            _EtatLocalisation.erreur => 'err',
                            _ => 'neutre',
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Déplacez la carte pour corriger l’épingle. Le suivi se désactive.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: _gris),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Latitude'),
                                _champ(
                                  _latitude,
                                  '5.35500',
                                  clavier:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Longitude'),
                                _champ(
                                  _longitude,
                                  '-3.88900',
                                  clavier:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Coordonnées modifiables au toucher sur la carte.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: _gris),
                      ),
                      const SizedBox(height: 10),
                      _chip(
                        'Qualité adresse, ${_qualite.libelle} · ${_qualite.score}/100',
                      ),
                      if (_qualite.raisons.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _qualite.raisons.join(' · '),
                            style: const TextStyle(fontSize: 13, color: _gris),
                          ),
                        ),
                    ],
                  ),
                  _carte(
                    titre: 'Rayon de détection',
                    enfants: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${_rayon.round()}',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: _bleuFonce,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'mètres autour de l’église',
                            style: TextStyle(fontSize: 15, color: _gris),
                          ),
                        ],
                      ),
                      Slider(
                        value: _rayon,
                        min: 50,
                        max: 500,
                        divisions: 18,
                        activeColor: _bleu,
                        onChanged: (v) => setState(() => _rayon = v),
                      ),
                      Row(
                        children: [
                          _chip('50 m précis'),
                          const SizedBox(width: 8),
                          _chip('500 m large'),
                        ],
                      ),
                    ],
                  ),
                  _carte(
                    titre: 'Annuaire Églises près de moi',
                    enfants: [
                      const Text(
                        'Masqué par défaut. Activation volontaire, église vérifiée. La tutelle décide sa visibilité.',
                        style: TextStyle(fontSize: 13, color: _gris),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _fondDoux,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            _segment('masque', 'Masqué'),
                            _segment('approximatif', 'Approximatif'),
                            _segment('exact', 'Exact vérifié'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Center(child: _chip(_chipVisibilite)),
                      const SizedBox(height: 12),
                      _label('Lien Google Maps de l’église'),
                      _champ(_lienMap, 'Coller le lien de la fiche'),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _bouton('Importer le lien', _importerLien),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _bouton(
                              'Revendiquer ma fiche',
                              _importerLien,
                              primaire: false,
                            ),
                          ),
                        ],
                      ),
                      if (_apercu != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4F8FF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Aperçu import · source Google Maps',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _apercu!.coordonneesLisibles
                                    ? 'Coordonnées ${_apercu!.latitude!.toStringAsFixed(5)}, ${_apercu!.longitude!.toStringAsFixed(5)}'
                                    : _apercu!.message,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Qualité adresse, ${_apercu!.qualite.libelle} · ${_apercu!.qualite.score}/100. Épingle à confirmer par Localise-moi.',
                                style: const TextStyle(fontSize: 14),
                              ),
                              if (_apercu!.doublonPossible) ...[
                                const SizedBox(height: 8),
                                _chip(
                                  'Doublon possible signalé, fiche semblable proche.',
                                  variante: 'warn',
                                ),
                              ],
                              Material(
                                color: Colors.transparent,
                                child: CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: _attestation,
                                  activeColor: _bleu,
                                  title: const Text(
                                    'Je confirme représenter cette église.',
                                    style: TextStyle(fontSize: 14),
                                  ),
                                  onChanged:
                                      (v) => setState(
                                        () => _attestation = v ?? false,
                                      ),
                                ),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: _bouton(
                                      'Confirmer',
                                      _confirmerImport,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _bouton('Corriger l’épingle', () {
                                      final ctx = _cleCarte.currentContext;
                                      if (ctx != null) {
                                        Scrollable.ensureVisible(
                                          ctx,
                                          duration: const Duration(
                                            milliseconds: 350,
                                          ),
                                        );
                                      }
                                      _toast(
                                        'Corrigez l’épingle, elle fait foi',
                                      );
                                    }, primaire: false),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'Revendication, ${_revendication == 'verifiee'
                            ? 'vérifiée'
                            : _revendication == 'en_attente'
                            ? 'en attente'
                            : 'non demandée'}. Aucune extraction interdite. Épingle Localise-moi de l’église fait foi.',
                        style: const TextStyle(fontSize: 13, color: _gris),
                      ),
                      const SizedBox(height: 16),
                      _label('WhatsApp église'),
                      _champ(
                        _whatsapp,
                        '+225 07 00 00 00 00',
                        clavier: TextInputType.phone,
                      ),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Afficher WhatsApp avec mon consentement',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                          Switch(
                            value: _whatsappConsentement,
                            activeThumbColor: Colors.white,
                            activeTrackColor: _bleu,
                            onChanged: (v) {
                              setState(() => _whatsappConsentement = v);
                              _toast(
                                v
                                    ? 'WhatsApp consenti'
                                    : 'Consentement WhatsApp retiré',
                              );
                            },
                          ),
                        ],
                      ),
                      if (_whatsappConsentement && _whatsappLien != null) ...[
                        SelectableText(
                          _whatsappLien!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _bleuTexte,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: _bouton('Aperçu WhatsApp', () async {
                            final uri = Uri.parse(_whatsappLien!);
                            final ouvert = await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                            if (!ouvert && mounted) {
                              _toast('WhatsApp introuvable sur cet appareil');
                            }
                          }, primaire: false),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: _bouton(
                      _enregistrement ? 'Enregistrement…' : 'Enregistrer',
                      _enregistrement ? null : _enregistrer,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _adresse.text.trim().isEmpty
                        ? 'Adresse à compléter'
                        : '${_adresse.text.trim()} · rayon ${_rayon.round()} m',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: _gris),
                  ),
                ],
              ),
    );
  }
}

class _RefusLocalisation implements Exception {
  const _RefusLocalisation(this.message);
  final String message;
}

class _PeintreCarte extends CustomPainter {
  const _PeintreCarte({
    required this.epingle,
    required this.rayonMetres,
    required this.precisionMetres,
  });

  final Offset epingle;
  final double rayonMetres;
  final int? precisionMetres;

  @override
  void paint(Canvas canvas, Size size) {
    final bloc = Paint()..color = const Color(0xFFD9E8FD);
    for (final rect in [
      const Rect.fromLTWH(18, 18, 72, 48),
      Rect.fromLTWH(size.width - 105, 22, 78, 54),
      Rect.fromLTWH(28, size.height - 72, 88, 50),
      Rect.fromLTWH(size.width - 130, size.height - 66, 92, 44),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        bloc,
      );
    }
    final route =
        Paint()
          ..color = Colors.white
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, size.height * 0.42),
      Offset(size.width, size.height * 0.34),
      route,
    );
    canvas.drawLine(
      Offset(size.width * 0.38, 0),
      Offset(size.width * 0.48, size.height),
      route,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.78),
      Offset(size.width, size.height * 0.68),
      route,
    );

    final centre = Offset(epingle.dx * size.width, epingle.dy * size.height);
    final rayonPx = 18 + (rayonMetres - 50) / 450 * 78;
    canvas.drawCircle(
      centre,
      rayonPx,
      Paint()..color = const Color(0xFF1457D9).withValues(alpha: 0.16),
    );
    final pointille =
        Paint()
          ..color = const Color(0xFF1457D9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
    for (var angle = 0.0; angle < math.pi * 2; angle += 0.22) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: rayonPx),
        angle,
        0.12,
        false,
        pointille,
      );
    }
    if (precisionMetres != null) {
      canvas.drawCircle(
        centre,
        (precisionMetres! / 4).clamp(8, 52).toDouble(),
        Paint()..color = const Color(0xFF1457D9).withValues(alpha: 0.12),
      );
    }
    canvas.drawCircle(centre, 13, Paint()..color = Colors.white);
    canvas.drawCircle(centre, 10, Paint()..color = const Color(0xFF1457D9));
    canvas.drawCircle(centre, 4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _PeintreCarte old) =>
      old.epingle != epingle ||
      old.rayonMetres != rayonMetres ||
      old.precisionMetres != precisionMetres;
}
