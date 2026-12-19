import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';

/// Coordonnées église et balise entrée, bureau et paramètres.
/// Même interface mère et tutelle, périmètre serveur seul.
/// Invitation seulement, QR signé seule preuve de présence.
class FormulaireReglagesPresence extends StatefulWidget {
  const FormulaireReglagesPresence({super.key, this.compact = false});

  final bool compact;

  @override
  State<FormulaireReglagesPresence> createState() =>
      _FormulaireReglagesPresenceState();
}

class _FormulaireReglagesPresenceState
    extends State<FormulaireReglagesPresence> {
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _uuid = TextEditingController();
  final _majeur = TextEditingController();
  final _seuil = TextEditingController(text: '-75');
  bool _chargement = true;
  bool _enCours = false;
  String? _message;
  bool _messageOk = true;

  ApiService get _api => context.read<AppState>().api;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    _uuid.dispose();
    _majeur.dispose();
    _seuil.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final reglages = await _api.reglagesPresenceInvitation();
      if (!mounted) return;
      setState(() {
        _latitude.text = reglages.latitude?.toString() ?? '';
        _longitude.text = reglages.longitude?.toString() ?? '';
        _uuid.text = reglages.baliseUuid ?? '';
        _majeur.text = reglages.baliseMajeur?.toString() ?? '';
        _seuil.text = '${reglages.baliseSeuilRssi}';
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _message = e is ApiException ? e.message : 'Réglages non chargés.';
        _messageOk = false;
      });
    }
  }

  double? _nombre(String texte) =>
      double.tryParse(texte.trim().replaceAll(',', '.'));

  Future<void> _enregistrer() async {
    final latitudeTexte = _latitude.text.trim();
    final longitudeTexte = _longitude.text.trim();
    final uuid = _uuid.text.trim().toLowerCase();
    final majeurTexte = _majeur.text.trim();
    final seuil = int.tryParse(_seuil.text.trim());
    final latitude = _nombre(latitudeTexte);
    final longitude = _nombre(longitudeTexte);
    final majeur = int.tryParse(majeurTexte);
    final uuidValide = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(uuid);

    String? erreur;
    if ((latitudeTexte.isEmpty) != (longitudeTexte.isEmpty)) {
      erreur = 'Latitude et longitude ensemble, ou les deux vides.';
    } else if (latitudeTexte.isNotEmpty &&
        (latitude == null || latitude < -90 || latitude > 90)) {
      erreur = 'Latitude entre -90 et 90.';
    } else if (longitudeTexte.isNotEmpty &&
        (longitude == null || longitude < -180 || longitude > 180)) {
      erreur = 'Longitude entre -180 et 180.';
    } else if (uuid.isNotEmpty && !uuidValide) {
      erreur = 'UUID balise invalide.';
    } else if (majeurTexte.isNotEmpty &&
        (majeur == null || majeur < 0 || majeur > 65535)) {
      erreur = 'Majeur entre 0 et 65535.';
    } else if (seuil == null || seuil < -100 || seuil > -30) {
      erreur = 'Seuil entre -100 et -30.';
    }
    if (erreur != null) {
      setState(() {
        _message = erreur;
        _messageOk = false;
      });
      return;
    }
    setState(() {
      _enCours = true;
      _message = null;
    });
    try {
      await _api.reglerReglagesPresenceInvitation(
        latitude: latitude,
        longitude: longitude,
        baliseUuid: uuid.isEmpty ? null : uuid,
        baliseMajeur: majeur,
        baliseSeuilRssi: seuil,
        effacerCoordonnees: latitudeTexte.isEmpty,
        effacerBalise: uuid.isEmpty,
      );
      if (!mounted) return;
      setState(() {
        _message = 'Coordonnées et balise enregistrées.';
        _messageOk = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e is ApiException ? e.message : 'Enregistrement refusé.';
        _messageOk = false;
      });
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _champ(
    TextEditingController controleur,
    String libelle, {
    String? aide,
    TextInputType clavier = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controleur,
        keyboardType: clavier,
        decoration: InputDecoration(
          labelText: libelle,
          hintText: aide,
          border: const OutlineInputBorder(),
          isDense: widget.compact,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Invitation présence, GPS et balise',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text('Invitation à scanner seulement. QR signé, seule preuve.'),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _champ(
                _latitude,
                'Latitude église',
                aide: '5.3599',
                clavier: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _champ(
                _longitude,
                'Longitude église',
                aide: '-4.0083',
                clavier: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
          ],
        ),
        _champ(
          _uuid,
          'UUID balise entrée',
          aide: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _champ(
                _majeur,
                'Majeur, facultatif',
                aide: '1',
                clavier: TextInputType.number,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _champ(
                _seuil,
                'Seuil signal, dBm',
                aide: '-75',
                clavier: const TextInputType.numberWithOptions(signed: true),
              ),
            ),
          ],
        ),
        const Text('Seuil plus proche de zéro, balise plus proche exigée.'),
        if (_message != null) ...[
          const SizedBox(height: 10),
          Text(
            _message!,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _messageOk ? PaletteEsc.bleuFonce : PaletteEsc.rouge,
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _enCours ? null : _enregistrer,
          icon: const Icon(Icons.save_rounded),
          label: const Text('Enregistrer coordonnées et balise'),
        ),
      ],
    );
  }
}
