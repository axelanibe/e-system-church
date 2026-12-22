import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../bureau/bureau_projection_modele.dart';
import '../bureau/bureau_reference_bible_champ.dart';
import '../config/app_theme.dart';
import '../models/bible.dart';
import '../services/bible_hors_ligne_service.dart';
import '../services/api_service.dart';
import '../services/television_intelligente.dart';
import '../state/app_state.dart';

enum _PhaseTelevision { recherche, appairage, controle }

class MediaTelevisionChoisi {
  final String nom;
  final String mime;
  final Uint8List octets;
  const MediaTelevisionChoisi({
    required this.nom,
    required this.mime,
    required this.octets,
  });
}

/// Contrôle télévision intelligente, entrée unique Menu Projection.
/// Chromecast Android, DLNA Samsung LG, TCL Roku, DIAL et AirPlay iOS.
/// Capacités réelles affichées, télévision réelle reste preuve finale.
class TelevisionIntelligenteScreen extends StatefulWidget {
  final ServiceTelevisionIntelligente service;
  final Future<MediaTelevisionChoisi?> Function()? choisirMediaTest;
  final Future<String?> Function()? scannerQrTest;

  const TelevisionIntelligenteScreen({
    super.key,
    this.service = const ServiceTelevisionIntelligenteCombine(),
    this.choisirMediaTest,
    this.scannerQrTest,
  });

  @override
  State<TelevisionIntelligenteScreen> createState() =>
      _TelevisionIntelligenteScreenState();
}

class _TelevisionIntelligenteScreenState
    extends State<TelevisionIntelligenteScreen> {
  static const _stockage = FlutterSecureStorage();

  _PhaseTelevision _phase = _PhaseTelevision.recherche;
  EtatTelevisionIntelligente _etat = const EtatTelevisionIntelligente(
    disponible: false,
    raison: 'Vérification télévision…',
  );
  List<TelevisionDecouverte> _televisions = const [];
  TelevisionDecouverte? _selection;
  bool _chargement = true;
  bool _recherche = false;
  bool _rechercheFaite = false;
  bool _action = false;
  String? _erreur;
  String? _succes;
  String _sessionId = '';
  bool _sessionValide = false;
  String _televisionAutorisee = '';
  int _onglet = 0;
  int _volume = 40;
  bool _lecture = false;
  bool _ecranNoir = false;
  ContenuTelevision? _dernierContenu;
  String _dernierType = 'aucun';
  MediaTelevisionChoisi? _media;
  final _bible = BibleHorsLigneService();
  String _versionBible = 'lsg1910';
  List<LivreBible> _livresBible = const [];
  bool _chargementBible = false;
  String? _erreurBible;
  String _referenceBible = '';
  String _texteBible = '';
  String _codeLivreBible = '';
  int _chapitreBible = 0;
  int _versetDebutBible = 0;
  int _versetFinBible = 0;
  int _requeteBible = 0;

  String get _nomVersionBible =>
      _versionBible == 'kjv' ? 'King James Version' : 'Louis Segond 1910';
  bool get _biblePrete =>
      !_chargementBible &&
      _erreurBible == null &&
      _referenceBible.isNotEmpty &&
      _texteBible.isNotEmpty;

  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _reference = TextEditingController();
  final _chantTitre = TextEditingController();
  final _chantTexte = TextEditingController();
  final _nom = TextEditingController();
  bool _nomConsenti = false;

  String get _role => context.read<AppState>().role ?? '';
  bool get _peutControler => const {
    'admin_eglise',
    'responsable_culte',
    'accueil_culte',
    'regie_culte',
    'super_admin',
  }.contains(_role);
  bool get _peutAutoriser => const {
    'admin_eglise',
    'responsable_culte',
    'regie_culte',
    'super_admin',
  }.contains(_role);

  String get _cleStockage {
    final etat = context.read<AppState>();
    return 'television_intelligente_${etat.church?.id ?? ''}_${etat.user?.id ?? ''}';
  }

  @override
  void initState() {
    super.initState();
    for (final controleur in [_reference, _chantTitre, _chantTexte, _nom]) {
      controleur.addListener(_rafraichir);
    }
    _demarrer();
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controleur in [
      _code,
      _reference,
      _chantTitre,
      _chantTexte,
      _nom,
    ]) {
      controleur.dispose();
    }
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _demarrer() async {
    unawaited(_chargerLivresBible());
    final api = context.read<AppState>().api;
    try {
      final brut = await _stockage.read(key: _cleStockage);
      if (brut != null && brut.isNotEmpty) {
        final json = jsonDecode(brut) as Map<String, dynamic>;
        _sessionId = '${json['session_id'] ?? ''}';
        _televisionAutorisee = '${json['television_id'] ?? ''}';
      }
    } catch (_) {
      _sessionId = '';
      _televisionAutorisee = '';
    }
    try {
      _etat = await widget.service.etat();
    } catch (e) {
      _etat = EtatTelevisionIntelligente(
        disponible: false,
        raison: _messageErreur(e),
      );
    }
    if (_sessionId.isNotEmpty) {
      try {
        final data = await api.getProjectionTablette();
        _sessionValide = data.sessions.any(
          (s) => s.id == _sessionId && s.activeA(DateTime.now()),
        );
        if (!_sessionValide) {
          _sessionId = '';
          _televisionAutorisee = '';
          await _stockage.delete(key: _cleStockage);
          _erreur = 'Autorisation télévision expirée ou révoquée.';
        }
      } catch (_) {
        _sessionValide = false;
        _erreur = 'Autorisation télévision à vérifier sur le serveur.';
      }
    }
    if (_etat.connectee && _sessionValide) {
      _selection = TelevisionDecouverte(
        id: _etat.televisionId,
        nom: _etat.televisionNom,
        protocole: _etat.protocole,
        connectee: true,
        volume: _etat.volume,
        capacites: _etat.capacites,
        limite: _etat.limite,
      );
      _volume = _etat.volume ?? _volume;
      _lecture = _etat.lecture;
      _phase = _PhaseTelevision.controle;
    }
    if (mounted) setState(() => _chargement = false);
  }

  Future<void> _chargerLivresBible() async {
    final version = _versionBible;
    try {
      final livres = await _bible.getLivresBible(version: version);
      if (!mounted || version != _versionBible) return;
      setState(() => _livresBible = livres);
    } catch (_) {
      if (!mounted || version != _versionBible) return;
      setState(() => _erreurBible = 'Bible hors ligne indisponible.');
    }
  }

  void _referenceBibleChangee(String valeur) {
    if (_referenceBible.isNotEmpty &&
        valeur.trim() != _referenceBible &&
        !_chargementBible) {
      setState(() {
        _referenceBible = '';
        _texteBible = '';
        _erreurBible = null;
      });
    }
  }

  Future<void> _chargerReferenceBible(String saisie) async {
    final reference = analyserReference(saisie);
    if (reference == null) {
      setState(() {
        _referenceBible = '';
        _texteBible = '';
        _erreurBible = 'Référence Bible introuvable.';
      });
      return;
    }
    await _chargerPassageBible(
      livreSaisi: reference.livre,
      chapitre: reference.chapitre,
      debut: reference.verset ?? 1,
      fin: reference.versetFin ?? reference.verset ?? 1,
    );
  }

  Future<void> _chargerPassageBible({
    String? livreSaisi,
    String? codeLivre,
    required int chapitre,
    required int debut,
    required int fin,
    String? versionForcee,
  }) async {
    final requete = ++_requeteBible;
    final version = versionForcee ?? _versionBible;
    setState(() {
      _chargementBible = true;
      _erreurBible = null;
      _referenceBible = '';
      _texteBible = '';
    });
    try {
      final livres = await _bible.getLivresBible(version: version);
      LivreBible? livre;
      if (codeLivre != null) {
        livre = livres.where((l) => l.code == codeLivre).firstOrNull;
      } else {
        final resolu = resoudreLivreReference(livreSaisi ?? '', [
          for (final l in livres)
            BureauLivreReference(l.code, l.nomCourt, l.nom),
        ]);
        livre =
            resolu == null
                ? null
                : livres.where((l) => l.code == resolu.code).firstOrNull;
      }
      if (livre == null) throw const FormatException('Livre introuvable.');
      if (chapitre < 1 || chapitre > livre.chapitres) {
        throw const FormatException('Chapitre introuvable.');
      }
      final chapitreBible = await _bible.getChapitreBible(
        code: livre.code,
        chapitre: chapitre,
        version: version,
      );
      if (debut < 1 || fin < debut || fin > chapitreBible.versets.length) {
        throw const FormatException('Verset introuvable.');
      }
      final versets =
          chapitreBible.versets
              .where((v) => v.numero >= debut && v.numero <= fin)
              .toList();
      if (versets.length != fin - debut + 1) {
        throw const FormatException('Verset introuvable.');
      }
      final texte =
          versets.length == 1
              ? versets.first.texte
              : versets.map((v) => '${v.numero} ${v.texte}').join(' ');
      final reference =
          '${livre.nomCourt} $chapitre:$debut${fin == debut ? '' : '-$fin'}';
      if (!mounted || requete != _requeteBible) return;
      setState(() {
        _livresBible = livres;
        _versionBible = version;
        _codeLivreBible = livre!.code;
        _chapitreBible = chapitre;
        _versetDebutBible = debut;
        _versetFinBible = fin;
        _referenceBible = reference;
        _texteBible = texte;
        _chargementBible = false;
        _erreurBible = null;
        _succes = '$reference · $_nomVersionBible prêt.';
        _erreur = null;
      });
      if (_reference.text.trim() != reference) {
        _reference.value = TextEditingValue(
          text: reference,
          selection: TextSelection.collapsed(offset: reference.length),
        );
      }
    } catch (e) {
      if (!mounted || requete != _requeteBible) return;
      setState(() {
        _chargementBible = false;
        _referenceBible = '';
        _texteBible = '';
        _erreurBible =
            e is FormatException
                ? e.message
                : e is ApiException
                ? e.message
                : 'Bible hors ligne indisponible.';
      });
    }
  }

  Future<void> _changerVersionBible(String version) async {
    if (_action || _chargementBible || version == _versionBible) return;
    if (_codeLivreBible.isEmpty) {
      setState(() {
        _versionBible = version;
        _livresBible = const [];
        _erreurBible = null;
        _succes = '$_nomVersionBible choisi.';
        _erreur = null;
      });
      await _chargerLivresBible();
      return;
    }
    await _chargerPassageBible(
      codeLivre: _codeLivreBible,
      chapitre: _chapitreBible,
      debut: _versetDebutBible,
      fin: _versetFinBible,
      versionForcee: version,
    );
  }

  Future<({String code, int chapitre, int verset})?> _versetVoisin(
    bool suivant,
  ) async {
    final livres = await _bible.getLivresBible(version: _versionBible);
    final index = livres.indexWhere((l) => l.code == _codeLivreBible);
    if (index < 0) return null;
    if (suivant) {
      final chapitre = await _bible.getChapitreBible(
        code: _codeLivreBible,
        chapitre: _chapitreBible,
        version: _versionBible,
      );
      if (_versetFinBible < chapitre.versets.length) {
        return (
          code: _codeLivreBible,
          chapitre: _chapitreBible,
          verset: _versetFinBible + 1,
        );
      }
      if (_chapitreBible < livres[index].chapitres) {
        return (code: _codeLivreBible, chapitre: _chapitreBible + 1, verset: 1);
      }
      if (index + 1 < livres.length) {
        return (code: livres[index + 1].code, chapitre: 1, verset: 1);
      }
      return null;
    }
    if (_versetDebutBible > 1) {
      return (
        code: _codeLivreBible,
        chapitre: _chapitreBible,
        verset: _versetDebutBible - 1,
      );
    }
    if (_chapitreBible > 1) {
      final chapitre = await _bible.getChapitreBible(
        code: _codeLivreBible,
        chapitre: _chapitreBible - 1,
        version: _versionBible,
      );
      return (
        code: _codeLivreBible,
        chapitre: _chapitreBible - 1,
        verset: chapitre.versets.length,
      );
    }
    if (index > 0) {
      final precedent = livres[index - 1];
      final chapitre = await _bible.getChapitreBible(
        code: precedent.code,
        chapitre: precedent.chapitres,
        version: _versionBible,
      );
      return (
        code: precedent.code,
        chapitre: precedent.chapitres,
        verset: chapitre.versets.length,
      );
    }
    return null;
  }

  Future<void> _naviguerBible(bool suivant) async {
    if (_action || _chargementBible || !_biblePrete) return;
    final taille = _versetFinBible - _versetDebutBible + 1;
    setState(() {
      _chargementBible = true;
      _erreurBible = null;
    });
    try {
      final voisin = await _versetVoisin(suivant);
      if (voisin == null) {
        if (!mounted) return;
        setState(() {
          _chargementBible = false;
          _erreurBible =
              suivant
                  ? 'Dernier verset de la Bible atteint.'
                  : 'Premier verset de la Bible atteint.';
        });
        return;
      }
      // Intervalle fermé déplacé entier, borné au chapitre voisin.
      final chapitre = await _bible.getChapitreBible(
        code: voisin.code,
        chapitre: voisin.chapitre,
        version: _versionBible,
      );
      final debut =
          suivant
              ? voisin.verset
              : (voisin.verset - taille + 1).clamp(1, voisin.verset);
      final fin =
          suivant
              ? (debut + taille - 1).clamp(debut, chapitre.versets.length)
              : voisin.verset;
      await _chargerPassageBible(
        codeLivre: voisin.code,
        chapitre: voisin.chapitre,
        debut: debut,
        fin: fin,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chargementBible = false;
        _erreurBible = 'Navigation Bible impossible.';
      });
    }
  }

  String _messageErreur(Object e) {
    if (e is ApiException) return e.message;
    if (e is PlatformException) {
      return e.message ?? 'Commande télévision impossible.';
    }
    return e.toString().replaceFirst('Bad state: ', '');
  }

  void _message(String texte, {bool erreur = false}) {
    if (!mounted) return;
    setState(() {
      _erreur = erreur ? texte : null;
      _succes = erreur ? null : texte;
    });
  }

  Future<bool> _journal(
    String action, {
    String type = 'aucun',
    bool succes = true,
  }) async {
    if (_sessionId.isEmpty) return false;
    try {
      await context.read<AppState>().api.journalTelevisionIntelligente({
        'session_id': _sessionId,
        'action': action,
        'type_contenu': type,
        'protocole': switch (_selection?.protocole ?? _etat.protocole) {
          final p when p.contains('Roku') => 'roku',
          final p when p.contains('DLNA') => 'dlna',
          final p when p.contains('DIAL') => 'dial',
          final p when p.contains('AirPlay') => 'airplay',
          _ => 'chromecast',
        },
        'resultat': succes ? 'succes' : 'echec',
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  void _messageAction(String succes, bool journalOk) {
    if (journalOk) {
      _message(succes);
    } else {
      _message('$succes Journal serveur à vérifier.', erreur: true);
    }
  }

  Future<void> _rechercher() async {
    if (_recherche || _action) return;
    setState(() {
      _recherche = true;
      _erreur = null;
      _succes = null;
    });
    try {
      _etat = await widget.service.etat();
      if (!_etat.disponible) {
        _televisions = const [];
        _message(_etat.raison, erreur: true);
        return;
      }
      _televisions = await widget.service.rechercher();
      _rechercheFaite = true;
      if (_televisions.isEmpty) {
        _selection = null;
        _message(
          'Aucune télévision trouvée. Vérifiez le même Wi-Fi.',
          erreur: true,
        );
      } else {
        _selection = _televisions.firstWhere(
          (t) => t.id == _selection?.id,
          orElse: () => _televisions.first,
        );
        _message('${_televisions.length} télévision(s) trouvée(s).');
      }
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _recherche = false);
    }
  }

  void _choisirTelevision(TelevisionDecouverte television) {
    setState(() {
      _selection = television;
      _erreur = null;
      _succes = '${television.nom} choisie.';
    });
  }

  void _allerAppairage() {
    if (_selection == null) {
      _message('Choisissez d’abord une télévision.', erreur: true);
      return;
    }
    setState(() {
      _phase = _PhaseTelevision.appairage;
      _erreur = null;
      _succes = null;
    });
  }

  Future<void> _autoriserResponsable() async {
    if (_action || !_peutAutoriser) return;
    setState(() {
      _action = true;
      _erreur = null;
    });
    try {
      final api = context.read<AppState>().api;
      final session = await api.creerSessionProjectionTablette();
      final resultat = await api.appairerProjectionTablette({
        'jeton': session.jeton,
        'appareil': 'Téléphone télévision intelligente',
      });
      _sessionId = resultat.sessionId;
      _sessionValide = true;
      await _connecterApresAutorisation();
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _validerCode({String? jeton}) async {
    if (_action) return;
    final code = _code.text.trim();
    if (jeton == null && !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _erreur = 'Code responsable à 6 chiffres requis.');
      _codeFocus.requestFocus();
      return;
    }
    setState(() {
      _action = true;
      _erreur = null;
    });
    try {
      final resultat = await context
          .read<AppState>()
          .api
          .appairerProjectionTablette({
            if (jeton != null) 'jeton': jeton,
            if (jeton == null) 'code': code,
            'appareil': 'Téléphone télévision intelligente',
          });
      _sessionId = resultat.sessionId;
      _sessionValide = true;
      _code.clear();
      await _connecterApresAutorisation();
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
      _codeFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _scannerQr() async {
    if (_action) return;
    final valeur =
        widget.scannerQrTest != null
            ? await widget.scannerQrTest!()
            : await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => const ScannerQrTelevision()),
            );
    if (!mounted) return;
    if (valeur == null) {
      _message('Scan annulé. Code manuel disponible.');
      return;
    }
    if (valeur == '__code_manuel__') {
      _codeFocus.requestFocus();
      _message('Entrez le code responsable.');
      return;
    }
    try {
      final json = jsonDecode(valeur) as Map<String, dynamic>;
      if (json['type'] != 'esystem-projection-tablette') {
        throw const FormatException();
      }
      await _validerCode(jeton: '${json['jeton'] ?? ''}');
    } catch (_) {
      _message('QR responsable invalide. Code manuel possible.', erreur: true);
      _codeFocus.requestFocus();
    }
  }

  Future<void> _reconnecter() async {
    if (_action || !_sessionValide) return;
    setState(() {
      _action = true;
      _erreur = null;
    });
    try {
      await _connecterApresAutorisation();
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _connecterApresAutorisation() async {
    final television = _selection;
    if (television == null) throw StateError('Télévision non choisie.');
    _etat = await widget.service.connecter(television.id);
    if (!_etat.connectee) {
      await _journal('connexion', succes: false);
      throw StateError('Télévision non connectée.');
    }
    _televisionAutorisee = television.id;
    _volume = _etat.volume ?? television.volume ?? _volume;
    _lecture = _etat.lecture;
    await _stockage.write(
      key: _cleStockage,
      value: jsonEncode({
        'session_id': _sessionId,
        'television_id': _televisionAutorisee,
      }),
    );
    final journalOk = await _journal('connexion');
    if (!mounted) return;
    setState(() {
      _phase = _PhaseTelevision.controle;
      _succes =
          journalOk
              ? 'Connecté à ${television.nom}.'
              : 'Connecté à ${television.nom}. Journal serveur à vérifier.';
      _erreur = journalOk ? null : _succes;
      if (!journalOk) _succes = null;
    });
  }

  void _refuserAppairage() {
    setState(() {
      _phase = _PhaseTelevision.recherche;
      _erreur = 'Appairage refusé. Aucune connexion lancée.';
      _succes = null;
    });
  }

  Future<void> _choisirMedia() async {
    if (_action) return;
    setState(() => _action = true);
    try {
      MediaTelevisionChoisi? choisi;
      if (widget.choisirMediaTest != null) {
        choisi = await widget.choisirMediaTest!();
      } else {
        final resultat = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const [
            'jpg',
            'jpeg',
            'png',
            'webp',
            'mp4',
            'mov',
            'webm',
            'm4v',
            'mp3',
            'm4a',
            'wav',
          ],
          withData: true,
        );
        final fichier = resultat?.files.singleOrNull;
        if (fichier?.bytes != null && fichier!.bytes!.isNotEmpty) {
          choisi = MediaTelevisionChoisi(
            nom: fichier.name,
            mime: _mimeDepuisNom(fichier.name),
            octets: fichier.bytes!,
          );
        }
      }
      if (!mounted) return;
      if (choisi == null) {
        _message('Aucun média choisi.');
      } else if (choisi.octets.length > 60 * 1024 * 1024) {
        _message('Média trop grand. Limite 60 Mo.', erreur: true);
      } else if (!(choisi.mime.startsWith('image/') ||
          choisi.mime.startsWith('video/') ||
          choisi.mime.startsWith('audio/'))) {
        _message('Format média non pris en charge.', erreur: true);
      } else {
        setState(() {
          _media = choisi;
          _succes = '${choisi!.nom} prêt à envoyer.';
          _erreur = null;
        });
      }
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  String _mimeDepuisNom(String nom) => switch (nom
      .split('.')
      .last
      .toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'mp4' || 'm4v' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'wav' => 'audio/wav',
    _ => 'application/octet-stream',
  };

  String get _typeContenu => switch (_onglet) {
    0 => 'verset',
    1 => 'chant',
    2 => 'media',
    _ => 'nom',
  };

  String? get _raisonEnvoi {
    if (_action) return 'Action en cours.';
    if (!_etat.connectee) return 'Télévision non connectée.';
    return switch (_onglet) {
      0 when _chargementBible => 'Bible en chargement.',
      0 when _erreurBible != null => _erreurBible!,
      0 when !_biblePrete => 'Référence Bible requise.',
      1
          when _chantTitre.text.trim().isEmpty ||
              _chantTexte.text.trim().isEmpty =>
        'Titre et paroles du chant requis.',
      2 when _media == null => 'Choisissez un média.',
      3 when _nom.text.trim().isEmpty => 'Nom Centre Accueil requis.',
      3 when !_nomConsenti => 'Consentement affichage nom requis.',
      _ => null,
    };
  }

  Future<ContenuTelevision> _preparerContenu() async {
    switch (_onglet) {
      case 0:
        return ContenuTelevision(
          type: 'verset',
          titre: _referenceBible,
          mime: 'image/png',
          octets: await _rendreTexte(
            titre: _referenceBible,
            texte: _texteBible,
            pied: _nomVersionBible,
          ),
        );
      case 1:
        return ContenuTelevision(
          type: 'chant',
          titre: _chantTitre.text.trim(),
          mime: 'image/png',
          octets: await _rendreTexte(
            titre: _chantTitre.text.trim(),
            texte: _chantTexte.text.trim(),
            pied: 'Louange',
          ),
        );
      case 2:
        final media = _media!;
        return ContenuTelevision(
          type: 'media',
          titre: media.nom,
          mime: media.mime,
          octets: media.octets,
        );
      default:
        return ContenuTelevision(
          type: 'nom',
          titre: 'Bienvenue',
          mime: 'image/png',
          octets: await _rendreTexte(
            titre: 'Bienvenue',
            texte: _nom.text.trim(),
            pied: 'Centre Accueil',
          ),
        );
    }
  }

  Future<Uint8List> _rendreTexte({
    required String titre,
    required String texte,
    required String pied,
    bool noir = false,
  }) async {
    const largeur = 1920.0;
    const hauteur = 1080.0;
    final enregistreur = ui.PictureRecorder();
    final canvas = Canvas(enregistreur);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, largeur, hauteur),
      Paint()..color = noir ? Colors.black : PaletteEsc.blanc,
    );
    if (!noir) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, largeur, 18),
        Paint()..color = PaletteEsc.bleu,
      );
      void dessiner(
        String valeur,
        double y,
        double taille,
        FontWeight poids,
        Color couleur,
      ) {
        final peintre = TextPainter(
          text: TextSpan(
            text: valeur,
            style: TextStyle(
              color: couleur,
              fontFamily: 'Inter',
              fontSize: taille,
              fontWeight: poids,
              height: 1.18,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 8,
          ellipsis: '…',
        )..layout(maxWidth: largeur - 240);
        peintre.paint(canvas, Offset((largeur - peintre.width) / 2, y));
      }

      dessiner(titre, 120, 76, FontWeight.w800, PaletteEsc.bleu);
      dessiner(texte, 300, 92, FontWeight.w700, PaletteEsc.texte);
      dessiner(pied, 930, 42, FontWeight.w600, PaletteEsc.texteSecondaire);
    }
    final image = await enregistreur.endRecording().toImage(1920, 1080);
    final octets = await image.toByteData(format: ui.ImageByteFormat.png);
    if (octets == null) throw StateError('Image télévision impossible.');
    return octets.buffer.asUint8List();
  }

  Future<void> _envoyer() async {
    final raison = _raisonEnvoi;
    if (raison != null) {
      _message(raison, erreur: true);
      return;
    }
    setState(() {
      _action = true;
      _erreur = null;
      _succes = 'Envoi en cours…';
    });
    try {
      final contenu = await _preparerContenu();
      await widget.service.envoyer(contenu);
      _dernierContenu = contenu;
      _dernierType = _typeContenu;
      _ecranNoir = false;
      _lecture =
          contenu.mime.startsWith('video/') ||
          contenu.mime.startsWith('audio/');
      final journalOk = await _journal('envoi', type: _typeContenu);
      _messageAction('Envoyé à la télévision.', journalOk);
    } catch (e) {
      await _journal('envoi', type: _typeContenu, succes: false);
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _basculerEcranNoir() async {
    if (_action || !_etat.connectee) return;
    if (_ecranNoir && _dernierContenu == null) {
      _message('Aucun contenu à rallumer.', erreur: true);
      return;
    }
    setState(() => _action = true);
    try {
      if (_ecranNoir) {
        await widget.service.envoyer(_dernierContenu!);
        _ecranNoir = false;
        final journalOk = await _journal('envoi', type: _dernierType);
        _messageAction('Écran rallumé.', journalOk);
      } else {
        await widget.service.envoyer(
          ContenuTelevision(
            type: 'ecran_noir',
            titre: 'Écran noir',
            mime: 'image/png',
            octets: await _rendreTexte(
              titre: '',
              texte: '',
              pied: '',
              noir: true,
            ),
          ),
        );
        _ecranNoir = true;
        _lecture = false;
        final journalOk = await _journal('ecran_noir');
        _messageAction('Écran noir actif.', journalOk);
      }
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _basculerLecture() async {
    if (_action || _dernierContenu == null) return;
    final pause = _lecture;
    setState(() => _action = true);
    try {
      await widget.service.pauseLecture(pause);
      _lecture = !pause;
      final journalOk = await _journal(
        pause ? 'pause' : 'lecture',
        type: _dernierType,
      );
      _messageAction(
        pause ? 'Lecture en pause.' : 'Lecture reprise.',
        journalOk,
      );
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _changerVolume(int valeur) async {
    if (_action || !_etat.connectee) return;
    final cible = valeur.clamp(0, 100);
    final ancien = _volume;
    setState(() {
      _action = true;
      _volume = cible;
    });
    try {
      await widget.service.volume(cible);
      final journalOk = await _journal('volume');
      _messageAction('Volume $cible.', journalOk);
    } catch (e) {
      if (mounted) setState(() => _volume = ancien);
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _deconnecter() async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await widget.service.deconnecter();
      final journalOk = await _journal('deconnexion');
      _etat = await widget.service.etat();
      if (!mounted) return;
      setState(() {
        _phase = _PhaseTelevision.recherche;
        _lecture = false;
        _succes = journalOk ? 'Télévision déconnectée. Appairage gardé.' : null;
        _erreur =
            journalOk
                ? null
                : 'Télévision déconnectée. Journal serveur à vérifier.';
      });
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _revoquer() async {
    if (_action) return;
    final confirme = await showDialog<bool>(
      context: context,
      builder:
          (dialogue) => AlertDialog(
            title: const Text('Révoquer l’accès'),
            content: const Text(
              'Révoquer retire l’autorisation. Un nouvel appairage sera requis.',
            ),
            actions: [
              TextButton(
                key: const ValueKey('television-revocation-annuler'),
                onPressed: () => Navigator.pop(dialogue, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('television-revocation-confirmer'),
                onPressed: () => Navigator.pop(dialogue, true),
                child: const Text('Confirmer la révocation'),
              ),
            ],
          ),
    );
    if (confirme != true || !mounted) {
      _message('Révocation annulée.');
      return;
    }
    final api = context.read<AppState>().api;
    setState(() => _action = true);
    try {
      final journalOk = await _journal('revocation');
      if (_sessionId.isNotEmpty) {
        await api.revoquerSessionProjectionTablette(_sessionId);
      }
      await widget.service.revoquer();
      await _stockage.delete(key: _cleStockage);
      _sessionId = '';
      _sessionValide = false;
      _televisionAutorisee = '';
      _selection = null;
      _etat = await widget.service.etat();
      if (!mounted) return;
      setState(() {
        _phase = _PhaseTelevision.recherche;
        _lecture = false;
        _succes = journalOk ? 'Accès révoqué. Nouvel appairage requis.' : null;
        _erreur =
            journalOk ? null : 'Accès révoqué. Journal serveur à vérifier.';
      });
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _ouvrirAirPlay() async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await widget.service.ouvrirAirPlay();
      _message(
        'Sélecteur AirPlay ouvert. Choisissez la télévision, '
        'puis recopie écran pour verset et image.',
      );
    } catch (e) {
      _message(_messageErreur(e), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  void _repliHdmi() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else {
      _message('Ouvrez Menu Projection pour la régie HDMI.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBar(
        backgroundColor: PaletteEsc.blanc,
        foregroundColor: PaletteEsc.texte,
        leading: TextButton(
          key: const ValueKey('television-retour'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Retour'),
        ),
        leadingWidth: 76,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Télévision intelligente',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            Text(
              _phase == _PhaseTelevision.controle && _selection != null
                  ? '${_selection!.nom} · ${_selection!.protocole}'
                  : 'Même Wi-Fi requis',
              style: const TextStyle(
                fontSize: 13,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child:
            _chargement
                ? const Center(child: CircularProgressIndicator())
                : !_peutControler
                ? _accesRefuse()
                : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Column(
                        children: [
                          _etapes(),
                          if (_erreur != null || _succes != null) ...[
                            const SizedBox(height: 12),
                            if (_erreur != null)
                              _alerte(_erreur!, erreur: true),
                            if (_succes != null) _alerte(_succes!),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
                        children: [
                          switch (_phase) {
                            _PhaseTelevision.recherche => _rechercheVue(),
                            _PhaseTelevision.appairage => _appairageVue(),
                            _PhaseTelevision.controle => _controleVue(),
                          },
                        ],
                      ),
                    ),
                  ],
                ),
      ),
    );
  }

  Widget _accesRefuse() => Padding(
    padding: const EdgeInsets.all(20),
    child: _carte(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, color: PaletteEsc.bleu, size: 36),
          const SizedBox(height: 10),
          const Text(
            'Télévision réservée',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Rôle non autorisé. Demandez au responsable ou à la régie.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('television-hdmi-refuse'),
            onPressed: _repliHdmi,
            icon: const Icon(Icons.settings_input_hdmi_rounded),
            label: const Text('Repli régie HDMI'),
          ),
        ],
      ),
    ),
  );

  Widget _etapes() {
    final active = switch (_phase) {
      _PhaseTelevision.recherche => 0,
      _PhaseTelevision.appairage => 1,
      _PhaseTelevision.controle => 2,
    };
    const libelles = ['Recherche', 'Appairage', 'Contrôle'];
    return Row(
      children: [
        for (var i = 0; i < libelles.length; i++) ...[
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: i <= active ? PaletteEsc.bleu : PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: PaletteEsc.ligne),
              ),
              child: Text(
                '${i + 1} ${libelles[i]}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: i <= active ? PaletteEsc.blanc : PaletteEsc.texte,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (i < libelles.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _alerte(String texte, {bool erreur = false}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: erreur ? PaletteEsc.rouge : PaletteEsc.bleu),
    ),
    child: Row(
      children: [
        Icon(
          erreur ? Icons.error_outline_rounded : Icons.check_circle_rounded,
          color: erreur ? PaletteEsc.rouge : PaletteEsc.bleu,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(texte)),
      ],
    ),
  );

  Widget _carte(Widget enfant) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: PaletteEsc.ligne),
    ),
    child: enfant,
  );

  Widget _boutonHdmi() => OutlinedButton.icon(
    key: const ValueKey('television-hdmi'),
    style: OutlinedButton.styleFrom(
      foregroundColor: PaletteEsc.bleu,
      side: const BorderSide(color: PaletteEsc.bleu),
    ),
    onPressed: _action ? null : _repliHdmi,
    icon: const Icon(Icons.settings_input_hdmi_rounded),
    label: const Text('Repli régie HDMI'),
  );

  Widget _rechercheVue() => _carte(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Contrôler la télévision',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Chromecast, Samsung, LG, TCL Roku. Aucune adresse à taper.',
        ),
        const SizedBox(height: 16),
        const Icon(Icons.cast_rounded, color: PaletteEsc.bleu, size: 64),
        const SizedBox(height: 14),
        const Text('1 Recherche automatique'),
        const Text('2 Appairage QR et responsable'),
        const Text('3 Envoi verset, chant, média, nom'),
        const SizedBox(height: 16),
        if (!_etat.disponible) ...[
          _alerte(_etat.raison, erreur: true),
          const SizedBox(height: 12),
        ],
        if (_rechercheFaite && _televisions.isEmpty) ...[
          const Text(
            'Aucune télévision trouvée',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const Text('Vérifiez le Wi-Fi. Vérifiez la télévision allumée.'),
          const SizedBox(height: 12),
        ],
        for (final television in _televisions) ...[
          Material(
            color: Colors.transparent,
            child: ListTile(
              key: ValueKey('television-${television.id}'),
              minTileHeight: 56,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color:
                      _selection?.id == television.id
                          ? PaletteEsc.bleu
                          : PaletteEsc.ligne,
                ),
              ),
              leading: const Icon(Icons.tv_rounded, color: PaletteEsc.bleu),
              title: Text(television.nom),
              subtitle: Text(
                [
                  if (television.description.isNotEmpty) television.description,
                  television.protocole,
                  if (television.limite.isNotEmpty) television.limite,
                ].join(' · '),
              ),
              trailing:
                  _selection?.id == television.id
                      ? const Icon(
                        Icons.check_circle_rounded,
                        color: PaletteEsc.bleu,
                      )
                      : null,
              onTap: _action ? null : () => _choisirTelevision(television),
            ),
          ),
          const SizedBox(height: 8),
        ],
        FilledButton.icon(
          key: const ValueKey('television-rechercher'),
          onPressed:
              _recherche || _action || !_etat.disponible ? null : _rechercher,
          icon:
              _recherche
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: PaletteEsc.blanc,
                    ),
                  )
                  : const Icon(Icons.search_rounded),
          label: Text(
            _recherche
                ? 'Recherche en cours'
                : _rechercheFaite
                ? 'Relancer la recherche'
                : 'Rechercher les télévisions',
          ),
        ),
        if (_recherche)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Bouton désactivé pendant la recherche.'),
          ),
        if (!_etat.disponible)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Recherche désactivée sur cet appareil.'),
          ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('television-appairer'),
          onPressed: _selection == null || _action ? null : _allerAppairage,
          icon: const Icon(Icons.link_rounded),
          label: Text(
            _sessionValide && _televisionAutorisee == _selection?.id
                ? 'Reconnecter sans code'
                : 'Appairer',
          ),
        ),
        if (_selection == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Choisissez d’abord une télévision.'),
          ),
        if (_action)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Action en cours. Boutons désactivés.'),
          ),
        const SizedBox(height: 10),
        _boutonHdmi(),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Secours fiable si le réseau tombe.'),
        ),
      ],
    ),
  );

  Widget _appairageVue() {
    final dejaAutorisee =
        _sessionValide && _televisionAutorisee == _selection?.id;
    return _carte(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Appairage',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '${_selection?.nom ?? 'Télévision'} · '
            '${_selection?.protocole ?? 'Télévision'}',
          ),
          if ((_selection?.description ?? '').isNotEmpty)
            Text(_selection!.description),
          const SizedBox(height: 14),
          const Text(
            'Protocole',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if ((_selection?.protocole ?? '').contains('Chromecast') ||
                  (_selection?.protocole ?? '').contains('Android TV')) ...[
                ActionChip(
                  key: const ValueKey('television-protocole-chromecast'),
                  avatar: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Chromecast'),
                  onPressed:
                      _action ? null : () => _message('Chromecast choisi.'),
                ),
                ActionChip(
                  key: const ValueKey('television-protocole-android-tv'),
                  avatar: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Android TV'),
                  onPressed:
                      _action
                          ? null
                          : () =>
                              _message('Android TV via Chromecast intégré.'),
                ),
              ],
              if ((_selection?.protocole ?? '').contains('Roku'))
                ActionChip(
                  key: const ValueKey('television-protocole-roku'),
                  avatar: const Icon(Icons.check_rounded, size: 18),
                  label: Text(_selection!.protocole),
                  onPressed:
                      _action
                          ? null
                          : () => _message(
                            'Roku détecté sur le même Wi-Fi. '
                            'Capacités selon applications installées.',
                          ),
                ),
              ActionChip(
                key: const ValueKey('television-protocole-dlna'),
                avatar:
                    (_selection?.peut('dlna_direct') ?? false) ||
                            (_selection?.peut('dlna_lecture') ?? false)
                        ? const Icon(Icons.check_rounded, size: 18)
                        : null,
                label: Text(
                  (_selection?.peut('dlna_direct') ?? false)
                      ? 'DLNA direct'
                      : (_selection?.peut('dlna_lecture') ?? false)
                      ? 'DLNA Media Player'
                      : 'DLNA indisponible',
                ),
                onPressed:
                    (_selection?.peut('dlna_direct') ?? false) ||
                            (_selection?.peut('dlna_lecture') ?? false)
                        ? () => _message(
                          (_selection?.peut('dlna_direct') ?? false)
                              ? 'DLNA direct prêt.'
                              : 'Contenu prêt dans Roku Media Player.',
                        )
                        : null,
              ),
              if (_selection?.peut('dial') ?? false)
                ActionChip(
                  key: const ValueKey('television-protocole-dial'),
                  avatar: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('DIAL détecté'),
                  onPressed:
                      _action
                          ? null
                          : () => _message(
                            'DIAL détecté. Application compatible requise.',
                          ),
                ),
              ActionChip(
                key: const ValueKey('television-protocole-airplay'),
                avatar:
                    (_selection?.peut('airplay') ?? false)
                        ? const Icon(Icons.check_rounded, size: 18)
                        : null,
                label: Text(
                  (_selection?.peut('airplay') ?? false)
                      ? 'AirPlay iPhone'
                      : 'AirPlay à vérifier',
                ),
                onPressed: _action ? null : _ouvrirAirPlay,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              (_selection?.limite ?? '').isNotEmpty
                  ? _selection!.limite
                  : 'Capacités selon télévision. Repli HDMI toujours disponible.',
            ),
          ),
          const SizedBox(height: 16),
          if (dejaAutorisee) ...[
            const Text('Appairage déjà autorisé pour cette télévision.'),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('television-reconnecter'),
              onPressed: _action ? null : _reconnecter,
              icon:
                  _action
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PaletteEsc.blanc,
                        ),
                      )
                      : const Icon(Icons.cast_connected_rounded),
              label: Text(_action ? 'Connexion en cours' : 'Reconnecter'),
            ),
          ] else ...[
            const Text(
              'Scannez le QR responsable. Ou tapez le code responsable.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('television-scanner-qr'),
              onPressed: _action ? null : _scannerQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scanner le QR'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('television-code'),
              controller: _code,
              focusNode: _codeFocus,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Code responsable',
                hintText: '6 chiffres',
                border: OutlineInputBorder(),
              ),
            ),
            FilledButton.icon(
              key: const ValueKey('television-valider-code'),
              onPressed: _action ? null : () => _validerCode(),
              icon:
                  _action
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PaletteEsc.blanc,
                        ),
                      )
                      : const Icon(Icons.verified_user_rounded),
              label: Text(
                _action ? 'Autorisation en cours' : 'Valider le code',
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('television-responsable-autoriser'),
              onPressed:
                  _action || !_peutAutoriser ? null : _autoriserResponsable,
              icon:
                  _action
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PaletteEsc.blanc,
                        ),
                      )
                      : const Icon(Icons.admin_panel_settings_rounded),
              label: Text(
                _action ? 'Autorisation en cours' : 'Responsable autoriser',
              ),
            ),
            if (!_peutAutoriser)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Bouton réservé au responsable, à la régie ou au pasteur.',
                ),
              ),
          ],
          if (_action)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('Action en cours. Boutons désactivés.'),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('television-refuser-appairage'),
            onPressed: _action ? null : _refuserAppairage,
            icon: const Icon(Icons.close_rounded),
            label: const Text('Refuser l’appairage'),
          ),
          const SizedBox(height: 10),
          TextButton(
            key: const ValueKey('television-retour-liste'),
            onPressed:
                _action
                    ? null
                    : () => setState(() {
                      _phase = _PhaseTelevision.recherche;
                      _succes = 'Liste des télévisions.';
                      _erreur = null;
                    }),
            child: const Text('Retour aux télévisions'),
          ),
          _boutonHdmi(),
        ],
      ),
    );
  }

  Widget _controleVue() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _carte(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Connecté · ${_selection?.nom ?? _etat.televisionNom}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              (_selection?.limite ?? '').isNotEmpty
                  ? _selection!.limite
                  : 'Prêt à recevoir verset, chant, média, nom.',
            ),
            if (_selection?.peut('airplay') ?? false) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('television-airplay'),
                onPressed: _action ? null : _ouvrirAirPlay,
                icon: const Icon(Icons.airplay_rounded),
                label: const Text('Ouvrir AirPlay'),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, libelle) in [
                  (0, 'Verset'),
                  (1, 'Chant'),
                  (2, 'Média'),
                  (3, 'Nom'),
                ])
                  ChoiceChip(
                    key: ValueKey('television-onglet-$index'),
                    label: Text(libelle),
                    selected: _onglet == index,
                    onSelected:
                        _action
                            ? null
                            : (_) => setState(() {
                              _onglet = index;
                              _erreur = null;
                              _succes = '$libelle choisi.';
                            }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _formulaireContenu(),
            const SizedBox(height: 14),
            _apercu(),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const ValueKey('television-envoyer'),
              onPressed: _raisonEnvoi == null ? _envoyer : null,
              icon:
                  _action
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PaletteEsc.blanc,
                        ),
                      )
                      : const Icon(Icons.cast_rounded),
              label: Text(
                _action ? 'Envoi en cours' : 'Envoyer à la télévision',
              ),
            ),
            if (_raisonEnvoi != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_raisonEnvoi!),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _carte(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Contrôles',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.0,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('television-ecran-noir'),
                  onPressed:
                      _action || !(_selection?.peut('ecran_noir') ?? false)
                          ? null
                          : _basculerEcranNoir,
                  icon: Icon(
                    _ecranNoir
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded,
                  ),
                  label: Text(_ecranNoir ? 'Rallumer l’écran' : 'Écran noir'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('television-lecture'),
                  onPressed:
                      _action ||
                              !(_selection?.peut('pause') ?? false) ||
                              _dernierContenu == null ||
                              !(_dernierContenu!.mime.startsWith('video/') ||
                                  _dernierContenu!.mime.startsWith('audio/'))
                          ? null
                          : _basculerLecture,
                  icon: Icon(
                    _lecture ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(_lecture ? 'Pause' : 'Lecture'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('television-source'),
                  onPressed: null,
                  icon: const Icon(Icons.input_rounded),
                  label: const Text('Source indisponible'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('television-deconnecter'),
                  onPressed: _action ? null : _deconnecter,
                  icon: const Icon(Icons.cast_connected_rounded),
                  label: const Text('Déconnecter'),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Source désactivée. Entrées HDMI par télécommande ou régie.',
              ),
            ),
            if (!(_selection?.peut('pause') ?? false))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Pause désactivée. Capacité non annoncée par télévision.',
                ),
              ),
            if (!(_selection?.peut('ecran_noir') ?? false))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Écran noir direct désactivé. Capacité image absente.',
                ),
              ),
            if (_dernierContenu == null ||
                !(_dernierContenu!.mime.startsWith('video/') ||
                    _dernierContenu!.mime.startsWith('audio/')))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Pause désactivée sans vidéo ou audio en lecture.'),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                IconButton(
                  key: const ValueKey('television-volume-moins'),
                  onPressed:
                      _action ||
                              !(_selection?.peut('volume') ?? false) ||
                              _volume <= 0
                          ? null
                          : () => _changerVolume(_volume - 5),
                  icon: const Icon(Icons.volume_down_rounded),
                  tooltip: 'Volume moins',
                ),
                Expanded(
                  child: Slider(
                    key: const ValueKey('television-volume'),
                    value: _volume.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '$_volume',
                    onChanged:
                        _action || !(_selection?.peut('volume') ?? false)
                            ? null
                            : (valeur) =>
                                setState(() => _volume = valeur.round()),
                    onChangeEnd:
                        _action || !(_selection?.peut('volume') ?? false)
                            ? null
                            : (valeur) => _changerVolume(valeur.round()),
                  ),
                ),
                IconButton(
                  key: const ValueKey('television-volume-plus'),
                  onPressed:
                      _action ||
                              !(_selection?.peut('volume') ?? false) ||
                              _volume >= 100
                          ? null
                          : () => _changerVolume(_volume + 5),
                  icon: const Icon(Icons.volume_up_rounded),
                  tooltip: 'Volume plus',
                ),
                Text('$_volume'),
              ],
            ),
            Text(
              _action
                  ? 'Action en cours. Contrôles désactivés.'
                  : !(_selection?.peut('volume') ?? false)
                  ? 'Volume désactivé. Utilisez la télécommande.'
                  : _volume <= 0
                  ? 'Volume minimum atteint.'
                  : _volume >= 100
                  ? 'Volume maximum atteint.'
                  : 'Volume de la télévision, de 0 à 100.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('television-revoquer'),
              onPressed: _action ? null : _revoquer,
              icon: const Icon(Icons.block_rounded),
              label: const Text('Révoquer l’accès'),
            ),
            const SizedBox(height: 10),
            _boutonHdmi(),
          ],
        ),
      ),
    ],
  );

  Widget _formulaireContenu() => switch (_onglet) {
    0 => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                key: const ValueKey('television-bible-louis-segond'),
                label: const Text(
                  'Louis Segond 1910',
                  style: TextStyle(fontSize: 12),
                ),
                showCheckmark: false,
                selected: _versionBible == 'lsg1910',
                onSelected:
                    _action || _chargementBible
                        ? null
                        : (_) => _changerVersionBible('lsg1910'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                key: const ValueKey('television-bible-king-james'),
                label: const Text(
                  'King James Version',
                  style: TextStyle(fontSize: 12),
                ),
                showCheckmark: false,
                selected: _versionBible == 'kjv',
                onSelected:
                    _action || _chargementBible
                        ? null
                        : (_) => _changerVersionBible('kjv'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        BureauChampReferenceBible(
          key: ValueKey('television-reference-$_versionBible'),
          controller: _reference,
          textFieldKey: const ValueKey('television-reference'),
          labelText: 'Référence',
          hintText: _versionBible == 'kjv' ? '1 John 1:1-5' : '1 Jean 1:1-5',
          livres: [
            for (final livre in _livresBible)
              BureauLivreReference(livre.code, livre.nomCourt, livre.nom),
          ],
          anglais: _versionBible == 'kjv',
          onChanged: _referenceBibleChangee,
          onReferenceComplete: _chargerReferenceBible,
        ),
        const SizedBox(height: 10),
        if (_chargementBible)
          const Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Expanded(child: Text('Bible en chargement…')),
            ],
          )
        else if (_erreurBible != null)
          Text(
            _erreurBible!,
            key: const ValueKey('television-bible-erreur'),
            style: const TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w700,
            ),
          )
        else if (_biblePrete)
          Text(
            '$_referenceBible · $_nomVersionBible',
            key: const ValueKey('television-bible-prete'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          )
        else
          const Text('Écrivez la référence, texte automatique.'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('television-bible-precedent'),
                onPressed:
                    _action || _chargementBible || !_biblePrete
                        ? null
                        : () => _naviguerBible(false),
                icon: const Icon(Icons.chevron_left_rounded),
                label: const Text('Précédent'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('television-bible-suivant'),
                onPressed:
                    _action || _chargementBible || !_biblePrete
                        ? null
                        : () => _naviguerBible(true),
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('Suivant'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _chargementBible
              ? 'Précédent et Suivant désactivés, Bible en chargement.'
              : _biblePrete
              ? 'Précédent et Suivant déplacent l’intervalle fermé.'
              : 'Précédent et Suivant désactivés, référence Bible requise.',
        ),
      ],
    ),
    1 => Column(
      children: [
        TextField(
          key: const ValueKey('television-chant-titre'),
          controller: _chantTitre,
          decoration: const InputDecoration(
            labelText: 'Titre du chant',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('television-chant-texte'),
          controller: _chantTexte,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Paroles',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
    2 => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const ValueKey('television-choisir-media'),
          onPressed: _action ? null : _choisirMedia,
          icon: const Icon(Icons.perm_media_rounded),
          label: Text(_media == null ? 'Choisir un média' : 'Changer le média'),
        ),
        if (_media != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${_media!.nom} · ${_media!.mime}'),
          ),
      ],
    ),
    _ => Column(
      children: [
        TextField(
          key: const ValueKey('television-nom'),
          controller: _nom,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nom Centre Accueil',
            border: OutlineInputBorder(),
          ),
        ),
        Row(
          children: [
            const Expanded(child: Text('Affichage du nom consenti')),
            Switch(
              key: const ValueKey('television-nom-consentement'),
              value: _nomConsenti,
              onChanged:
                  _action
                      ? null
                      : (valeur) => setState(() {
                        _nomConsenti = valeur;
                        _succes =
                            valeur
                                ? 'Consentement nom activé.'
                                : 'Consentement nom retiré.';
                      }),
            ),
          ],
        ),
      ],
    ),
  };

  Widget _apercu() {
    final (titre, texte, pied) = switch (_onglet) {
      0 => (
        _referenceBible.isEmpty ? 'Référence' : _referenceBible,
        _chargementBible
            ? 'Bible en chargement…'
            : _texteBible.isEmpty
            ? 'Texte Bible automatique'
            : _texteBible,
        _nomVersionBible,
      ),
      1 => (
        _chantTitre.text.trim().isEmpty
            ? 'Titre du chant'
            : _chantTitre.text.trim(),
        _chantTexte.text.trim().isEmpty
            ? 'Paroles du chant'
            : _chantTexte.text.trim(),
        'Louange',
      ),
      2 => (
        _media?.nom ?? 'Média',
        _media == null ? 'Choisissez un média' : _media!.mime,
        'Aperçu avant envoi',
      ),
      _ => (
        'Bienvenue',
        _nom.text.trim().isEmpty ? 'Nom' : _nom.text.trim(),
        'Centre Accueil',
      ),
    };
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _ecranNoir ? Colors.black : PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PaletteEsc.ligne),
        ),
        child:
            _ecranNoir
                ? const Center(
                  child: Text(
                    'Écran noir',
                    style: TextStyle(color: PaletteEsc.blanc),
                  ),
                )
                : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PaletteEsc.bleu,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: Text(
                        texte,
                        textAlign: TextAlign.center,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      pied,
                      style: const TextStyle(color: PaletteEsc.texteSecondaire),
                    ),
                  ],
                ),
      ),
    );
  }
}

class ScannerQrTelevision extends StatefulWidget {
  final Widget? apercuTest;

  const ScannerQrTelevision({super.key, this.apercuTest});

  @override
  State<ScannerQrTelevision> createState() => _ScannerQrTelevisionState();
}

class _ScannerQrTelevisionState extends State<ScannerQrTelevision> {
  bool _termine = false;
  String? _erreur;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: TextButton(
          key: const ValueKey('television-scan-retour'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        leadingWidth: 76,
        title: const Text('Scanner le QR responsable'),
      ),
      body: Stack(
        children: [
          widget.apercuTest ??
              MobileScanner(
                onDetect: (capture) {
                  if (_termine) return;
                  final valeur = capture.barcodes.firstOrNull?.rawValue;
                  if (valeur == null || valeur.isEmpty) return;
                  _termine = true;
                  Navigator.of(context).pop(valeur);
                },
                errorBuilder: (context, erreur) {
                  _erreur =
                      'Caméra indisponible. Utilisez le code responsable.';
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(_erreur!, textAlign: TextAlign.center),
                    ),
                  );
                },
              ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: FilledButton.icon(
              key: const ValueKey('television-scan-code-manuel'),
              onPressed: () => Navigator.of(context).pop('__code_manuel__'),
              icon: const Icon(Icons.keyboard_rounded),
              label: const Text('Code manuel'),
            ),
          ),
        ],
      ),
    );
  }
}
