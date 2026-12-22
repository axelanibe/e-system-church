import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'projection_locale_chiffrement.dart';
import 'projection_locale_crypto.dart';

enum PrioriteProjectionLocale {
  urgente(0),
  normale(1),
  prechargement(2);

  const PrioriteProjectionLocale(this.rang);
  final int rang;
}

class MesuresProjectionLocale {
  const MesuresProjectionLocale({
    this.latenceMs = 0,
    this.debitMbps = 0,
    this.reprises = 0,
    this.echecs = 0,
    this.enCours = 0,
    this.enAttente = 0,
  });

  final double latenceMs;
  final double debitMbps;
  final int reprises;
  final int echecs;
  final int enCours;
  final int enAttente;

  String get libelle {
    if (latenceMs <= 0 && debitMbps <= 0) return 'Wi-Fi local';
    final latence = latenceMs > 0 ? '${latenceMs.round()} ms' : 'latence —';
    final debit =
        debitMbps > 0 ? '${debitMbps.toStringAsFixed(0)} Mbit/s' : 'débit —';
    final file = enAttente > 0 ? ' · file $enAttente' : '';
    final reprisesTexte = reprises > 0 ? ' · reprises $reprises' : '';
    return 'Wi-Fi local · $latence · $debit$file$reprisesTexte';
  }
}

class _TacheLocale {
  _TacheLocale({
    required this.priorite,
    required this.sequence,
    required this.executer,
  });

  final PrioriteProjectionLocale priorite;
  final int sequence;
  final Future<bool> Function() executer;
  final Completer<bool> resultat = Completer<bool>();
}

/// Client local tablette, connexion permanente et file prioritaire.
/// Stabilité d'abord, parallélisme borné et adaptatif.
/// Urgent passe avant normal, préchargement seulement réseau libre.
/// Coupure, reprise au cadre suivant déjà reçu par la régie.
class ClientProjectionLocale {
  ClientProjectionLocale({http.Client? clientHttp}) : _clientHttp = clientHttp;

  final http.Client? _clientHttp;
  http.Client? _httpCree;
  http.Client get _http => _httpCree ??= _clientHttp ?? http.Client();
  SessionLocaleChiffree? _session;
  Timer? _pouls;
  bool _poulsEnCours = false;
  DateTime? _dernierPoulsOk;
  double _latenceMs = 0;
  double _debitMbps = 0;
  int _reprises = 0;
  int _echecs = 0;
  int _sequence = 0;
  int _actives = 0;
  int _urgentesActives = 0;
  bool _pompagePlanifie = false;
  final List<_TacheLocale> _file = [];

  SessionLocaleChiffree? get session => _session;
  bool get appaire => _session != null && !_session!.expire;
  bool get poulsRecentOk =>
      _dernierPoulsOk != null &&
      DateTime.now().difference(_dernierPoulsOk!) < const Duration(seconds: 20);
  MesuresProjectionLocale get mesures => MesuresProjectionLocale(
    latenceMs: _latenceMs,
    debitMbps: _debitMbps,
    reprises: _reprises,
    echecs: _echecs,
    enCours: _actives,
    enAttente: _file.length,
  );

  int get _parallelismeMax {
    if (_latenceMs > 180 || _echecs >= 3) return 1;
    if (_latenceMs > 0 && _latenceMs < 70 && _debitMbps > 35) return 2;
    return 2;
  }

  int get _tailleMorceau {
    if (_latenceMs > 180 || (_debitMbps > 0 && _debitMbps < 12)) {
      return 256 * 1024;
    }
    if (_latenceMs > 90 || (_debitMbps > 0 && _debitMbps < 35)) {
      return 512 * 1024;
    }
    return 1024 * 1024;
  }

  void _mesurerLatence(Duration duree) {
    final ms = duree.inMicroseconds / 1000;
    _latenceMs = _latenceMs == 0 ? ms : _latenceMs * 0.72 + ms * 0.28;
  }

  void _mesurerDebit(int octets, Duration duree) {
    if (octets <= 0 || duree.inMicroseconds <= 0) return;
    final mbps = octets * 8 / duree.inMicroseconds;
    _debitMbps = _debitMbps == 0 ? mbps : _debitMbps * 0.68 + mbps * 0.32;
  }

  Future<bool> appairer(AppairageLocalQr qr) async {
    if (qr.endpoint.isEmpty || qr.sessionId.isEmpty || qr.expire) return false;
    try {
      final paire = await PaireLocaleEphemere.creer();
      final preuveInitiale = await preuveAppairageLocal(
        secret: qr.secret,
        sessionId: qr.sessionId,
        clePubliqueClient: paire.clePublique,
        clePubliqueServeur: '',
        role: 'client-init',
      );
      final debut = DateTime.now();
      final reponse = await _http
          .post(
            Uri.parse('${qr.endpoint}/appairage'),
            headers: {
              'content-type': 'application/json',
              'connection': 'keep-alive',
            },
            body: jsonEncode({
              'session': qr.sessionId,
              'cle_publique': paire.clePublique,
              'preuve': preuveInitiale,
            }),
          )
          .timeout(const Duration(seconds: 6));
      _mesurerLatence(DateTime.now().difference(debut));
      if (reponse.statusCode != 200) return false;
      final json = jsonDecode(reponse.body) as Map<String, dynamic>;
      final publiqueServeur = '${json['cle_publique'] ?? ''}';
      final valide = await verifierPreuveAppairageLocal(
        preuve: '${json['preuve'] ?? ''}',
        secret: qr.secret,
        sessionId: qr.sessionId,
        clePubliqueClient: paire.clePublique,
        clePubliqueServeur: publiqueServeur,
        role: 'serveur',
      );
      if (!valide) return false;
      final cle = await paire.deriverCleSession(
        clePubliqueDistante: publiqueServeur,
        sessionId: qr.sessionId,
        secretQr: qr.secret,
      );
      _session = SessionLocaleChiffree(
        endpoint: qr.endpoint,
        sessionId: qr.sessionId,
        cle: cle,
        expireLe:
            DateTime.tryParse('${json['expire'] ?? ''}') ??
            DateTime.now().add(const Duration(hours: 6)),
      );
      _demarrerPouls();
      return true;
    } catch (_) {
      _echecs++;
      return false;
    }
  }

  void restaurer(SessionLocaleChiffree session) {
    if (session.expire) return;
    _session = session;
    _demarrerPouls();
  }

  void _demarrerPouls() {
    _pouls?.cancel();
    unawaited(mesurerLatence());
    _pouls = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(mesurerLatence());
    });
  }

  Future<bool> mesurerLatence() async {
    final session = _session;
    if (session == null || session.expire) return false;
    // Test déjà en cours, dernier résultat réel gardé.
    if (_poulsEnCours) return poulsRecentOk;
    _poulsEnCours = true;
    try {
      final debut = DateTime.now();
      final reponse = await _http
          .get(
            Uri.parse('${session.endpoint}/sante'),
            headers: {'connection': 'keep-alive'},
          )
          .timeout(const Duration(seconds: 3));
      _mesurerLatence(DateTime.now().difference(debut));
      final ok = reponse.statusCode == 200;
      _dernierPoulsOk = ok ? DateTime.now() : null;
      return ok;
    } catch (_) {
      _echecs++;
      _dernierPoulsOk = null;
      return false;
    } finally {
      _poulsEnCours = false;
    }
  }

  Future<bool> envoyer({
    required String requeteId,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    PrioriteProjectionLocale priorite = PrioriteProjectionLocale.normale,
    void Function(double progression)? surProgression,
  }) {
    final tache = _TacheLocale(
      priorite: priorite,
      sequence: _sequence++,
      executer:
          () => _envoyerAvecReprise(
            requeteId: requeteId,
            manifeste: manifeste,
            octets: octets,
            priorite: priorite,
            surProgression: surProgression,
          ),
    );
    _file.add(tache);
    _file.sort((a, b) {
      final rang = a.priorite.rang.compareTo(b.priorite.rang);
      return rang != 0 ? rang : a.sequence.compareTo(b.sequence);
    });
    _planifierPompage();
    return tache.resultat.future;
  }

  void _planifierPompage() {
    if (_pompagePlanifie) return;
    _pompagePlanifie = true;
    scheduleMicrotask(() {
      _pompagePlanifie = false;
      _pomper();
    });
  }

  void _pomper() {
    while (_actives < _parallelismeMax && _file.isNotEmpty) {
      final urgenteEnAttente = _file.any(
        (t) => t.priorite == PrioriteProjectionLocale.urgente,
      );
      var index = 0;
      // Préchargement jamais devant urgent ou normal.
      // Un emplacement reste libre pour urgent si normal actif.
      if (_file.first.priorite == PrioriteProjectionLocale.prechargement &&
          _actives > 0) {
        return;
      }
      // Urgent exclusif, stabilité et ordre avant débit brut.
      if (_urgentesActives > 0 &&
          _file.first.priorite != PrioriteProjectionLocale.urgente) {
        return;
      }
      if (urgenteEnAttente &&
          _file.first.priorite != PrioriteProjectionLocale.urgente) {
        index = _file.indexWhere(
          (t) => t.priorite == PrioriteProjectionLocale.urgente,
        );
      }
      final tache = _file.removeAt(index);
      _actives++;
      if (tache.priorite == PrioriteProjectionLocale.urgente) {
        _urgentesActives++;
      }
      unawaited(() async {
        try {
          tache.resultat.complete(await tache.executer());
        } catch (_) {
          tache.resultat.complete(false);
        } finally {
          _actives--;
          if (tache.priorite == PrioriteProjectionLocale.urgente) {
            _urgentesActives--;
          }
          _planifierPompage();
        }
      }());
    }
  }

  Future<int> _indexReprise(String requeteId) async {
    final session = _session;
    if (session == null) return 0;
    try {
      final preuve = await preuveRepriseLocale(
        cle: session.cle,
        sessionId: session.sessionId,
        requeteId: requeteId,
      );
      final debut = DateTime.now();
      final reponse = await _http
          .post(
            Uri.parse('${session.endpoint}/reprise'),
            headers: {
              'content-type': 'application/json',
              'connection': 'keep-alive',
            },
            body: jsonEncode({
              'session': session.sessionId,
              'requete': requeteId,
              'preuve': preuve,
            }),
          )
          .timeout(const Duration(seconds: 4));
      _mesurerLatence(DateTime.now().difference(debut));
      if (reponse.statusCode != 200) return 0;
      final json = jsonDecode(reponse.body) as Map<String, dynamic>;
      return (json['prochain_index'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<bool> _activerPrecharge(
    String requeteId,
    Map<String, dynamic> manifeste,
  ) async {
    final session = _session;
    if (session == null || session.expire) return false;
    try {
      final cadre = await chiffrerCadreLocal(
        cle: session.cle,
        sessionId: session.sessionId,
        requeteId: requeteId,
        type: 3,
        index: 0,
        clair: utf8.encode(jsonEncode(manifeste)),
      );
      final reponse = await _http
          .post(
            Uri.parse('${session.endpoint}/activer'),
            headers: {
              'content-type': 'application/octet-stream',
              'connection': 'keep-alive',
              'x-projection-session': session.sessionId,
              'x-projection-requete': requeteId,
            },
            body: cadre.encoder(),
          )
          .timeout(const Duration(seconds: 4));
      return reponse.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _envoyerAvecReprise({
    required String requeteId,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    required PrioriteProjectionLocale priorite,
    void Function(double progression)? surProgression,
  }) async {
    final session = _session;
    if (session == null || session.expire) return false;
    final manifesteComplet = {
      ...manifeste,
      'priorite': priorite.name,
      'prechargement': priorite == PrioriteProjectionLocale.prechargement,
    };
    if (priorite != PrioriteProjectionLocale.prechargement &&
        await _activerPrecharge(requeteId, manifesteComplet)) {
      surProgression?.call(1);
      return true;
    }
    for (var essai = 0; essai < 6; essai++) {
      final debutIndex = essai == 0 ? 0 : await _indexReprise(requeteId);
      if (essai > 0) _reprises++;
      final ok = await _envoyerUneFois(
        requeteId: requeteId,
        manifeste: manifesteComplet,
        octets: octets,
        debutIndex: debutIndex,
        surProgression: surProgression,
      );
      if (ok) return true;
      _echecs++;
      if (essai < 5) {
        final delai = Duration(
          milliseconds: min(4000, 250 * (1 << essai)) + Random().nextInt(180),
        );
        await Future<void>.delayed(delai);
        await mesurerLatence();
      }
    }
    return false;
  }

  Future<bool> _envoyerUneFois({
    required String requeteId,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    required int debutIndex,
    void Function(double progression)? surProgression,
  }) async {
    final session = _session;
    if (session == null || session.expire) return false;
    final debut = DateTime.now();
    try {
      final requete = http.StreamedRequest(
        'POST',
        Uri.parse('${session.endpoint}/demande'),
      );
      requete.headers.addAll({
        'content-type': 'application/octet-stream',
        'connection': 'keep-alive',
        'x-projection-session': session.sessionId,
        'x-projection-requete': requeteId,
      });
      var index = 0;
      // Chiffrement parallèle borné, ordre réseau inchangé.
      // Deux cadres maximum, mémoire maîtrisée, reprise par index.
      final cadresEnCours = <Future<Uint8List>>[];
      Future<void> viderUnCadre() async {
        if (cadresEnCours.isEmpty) return;
        requete.sink.add(await cadresEnCours.removeAt(0));
      }

      Future<void> ajouter(int type, List<int> clair) async {
        final cadreIndex = index++;
        if (cadreIndex < debutIndex) return;
        cadresEnCours.add(
          chiffrerCadreLocalRapide(
            cle: session.cle,
            sessionId: session.sessionId,
            requeteId: requeteId,
            type: type,
            index: cadreIndex,
            clair: clair is Uint8List ? clair : Uint8List.fromList(clair),
          ),
        );
        if (cadresEnCours.length >= 2) await viderUnCadre();
      }

      final envoi = _http.send(requete).timeout(const Duration(seconds: 90));
      await ajouter(0, utf8.encode(jsonEncode(manifeste)));
      final tailleMorceau = _tailleMorceau;
      var envoyes = 0;
      var octetsEnvoyes = 0;
      while (envoyes < octets.length) {
        final fin = min(envoyes + tailleMorceau, octets.length);
        // Cadres déjà reçus comptent progression, pas débit.
        if (index >= debutIndex) octetsEnvoyes += fin - envoyes;
        await ajouter(1, octets.sublist(envoyes, fin));
        envoyes = fin;
        // 99 % maximum avant accusé régie, 100 % réel ensuite.
        surProgression?.call(
          octets.isEmpty ? 0.99 : min(0.99, envoyes / octets.length),
        );
        await Future<void>.delayed(Duration.zero);
      }
      // AEAD vérifie chaque cadre, ordre et session. Empreinte
      // globale redondante retirée, taille finale gardée.
      await ajouter(2, utf8.encode(jsonEncode({'taille': octets.length})));
      while (cadresEnCours.isNotEmpty) {
        await viderUnCadre();
      }
      await requete.sink.close();
      final reponse = await envoi;
      await reponse.stream.drain<void>();
      final ok = reponse.statusCode == 200;
      if (ok) {
        _dernierPoulsOk = DateTime.now();
        _mesurerDebit(octetsEnvoyes, DateTime.now().difference(debut));
        surProgression?.call(1);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  void fermer() {
    _pouls?.cancel();
    _httpCree?.close();
    _httpCree = null;
  }
}
