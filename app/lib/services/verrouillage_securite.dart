import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Verrouillage de sécurité de l'application (lot 5, demande d'Axel) :
/// code PIN ou biométrie de l'appareil, activation dans les Réglages,
/// verrouillage à l'ouverture et au retour d'arrière-plan après le
/// délai choisi, contenu masqué dans l'aperçu, échecs limités avec
/// attente, mot de passe du compte en secours.
///
/// Le code n'est jamais gardé en clair, pour aucun rôle (membre,
/// admin d'église, plateforme) : seul un hachage salé et itéré
/// (SHA-256, sel aléatoire de 16 octets, 20000 itérations) est écrit
/// dans le stockage sécurisé existant ([FlutterSecureStorage], déjà
/// utilisé pour la session). La configuration est propre à chaque
/// compte sur l'appareil : un autre compte connecté sur le même
/// téléphone a sa propre configuration, ou aucune.
///
/// Biométrie réelle par local_auth, apport du lot 3 branché sur ce
/// seul verrouillage lot 5. Face ID ou Empreinte selon ce que
/// l'appareil rapporte, repli sur le code si la biométrie échoue.
/// Web et appareil sans biométrie, code seul, aucun bouton inventé.

/// Délai avant verrouillage au retour d'arrière-plan.
enum DelaiVerrouillage {
  immediat(0, 'Immédiat'),
  uneMinute(1, '1 minute'),
  cinqMinutes(5, '5 minutes'),
  quinzeMinutes(15, '15 minutes');

  const DelaiVerrouillage(this.minutes, this.libelle);

  final int minutes;
  final String libelle;

  Duration get duree => Duration(minutes: minutes);

  static DelaiVerrouillage depuisMinutes(int? minutes) =>
      values.firstWhere((d) => d.minutes == minutes, orElse: () => cinqMinutes);
}

/// Moyen de déverrouillage choisi par l'utilisateur. Libellés exacts
/// demandés par Axel : « Face ID », « Empreinte », « Code ».
enum MethodeDeverrouillage {
  code('Code'),
  faceId('Face ID'),
  empreinte('Empreinte');

  const MethodeDeverrouillage(this.libelle);

  final String libelle;

  static MethodeDeverrouillage depuisNom(String? nom) =>
      values.firstWhere((m) => m.name == nom, orElse: () => code);
}

/// Biométrie réellement disponible sur l'appareil.
enum TypeBiometrie {
  aucune,
  faceId,
  empreinte;

  /// Méthode correspondante, null si aucune biométrie.
  MethodeDeverrouillage? get methode => switch (this) {
    TypeBiometrie.aucune => null,
    TypeBiometrie.faceId => MethodeDeverrouillage.faceId,
    TypeBiometrie.empreinte => MethodeDeverrouillage.empreinte,
  };
}

/// Accès à la biométrie de l'appareil. Une seule implémentation
/// réelle le jour où un plugin est présent, [BiometrieIndisponible]
/// en attendant, et des fausses dans les tests.
abstract class BiometrieAppareil {
  Future<TypeBiometrie> typeDisponible();

  /// Vrai si l'appareil a reconnu la personne. Faux en cas d'échec,
  /// d'annulation ou d'indisponibilité : l'appelant retombe sur le
  /// code, sans bloquer.
  Future<bool> authentifier(String raison);
}

/// Biométrie réelle de l'appareil, local_auth.
/// Type rapporté par le système, jamais deviné depuis la marque.
class BiometrieLocaleAuth implements BiometrieAppareil {
  BiometrieLocaleAuth([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<TypeBiometrie> typeDisponible() async {
    try {
      // Délai court, une plateforme sans plugin ne bloque jamais
      // l'ouverture, repli code.
      if (!await _auth.isDeviceSupported().timeout(
        const Duration(seconds: 3),
      )) {
        return TypeBiometrie.aucune;
      }
      final types = await _auth.getAvailableBiometrics().timeout(
        const Duration(seconds: 3),
      );
      if (types.contains(BiometricType.face)) return TypeBiometrie.faceId;
      if (types.contains(BiometricType.fingerprint)) {
        return TypeBiometrie.empreinte;
      }
      return TypeBiometrie.aucune;
    } catch (_) {
      return TypeBiometrie.aucune;
    }
  }

  @override
  Future<bool> authentifier(String raison) async {
    try {
      if (await typeDisponible() == TypeBiometrie.aucune) return false;
      return await _auth.authenticate(
        localizedReason: raison,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Aucune biométrie, tests et repli honnête.
class BiometrieIndisponible implements BiometrieAppareil {
  const BiometrieIndisponible();

  @override
  Future<TypeBiometrie> typeDisponible() async => TypeBiometrie.aucune;

  @override
  Future<bool> authentifier(String raison) async => false;
}

/// Stockage clé-valeur du verrouillage. L'implémentation réelle est
/// le stockage sécurisé existant, les tests utilisent une mémoire.
abstract class StockageVerrouillage {
  Future<String?> lire(String cle);
  Future<void> ecrire(String cle, String valeur);
  Future<void> supprimer(String cle);
}

class StockageSecuriseVerrouillage implements StockageVerrouillage {
  const StockageSecuriseVerrouillage([
    this._stockage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _stockage;

  @override
  Future<String?> lire(String cle) => _stockage.read(key: cle);

  @override
  Future<void> ecrire(String cle, String valeur) =>
      _stockage.write(key: cle, value: valeur);

  @override
  Future<void> supprimer(String cle) => _stockage.delete(key: cle);
}

/// Résultat d'une tentative de code.
enum ResultatCode {
  correct,
  incorrect,

  /// Trop d'échecs : attendre, voir [VerrouillageSecurite.attenteRestante].
  bloque,
}

/// Longueur du code PIN, en chiffres.
const int longueurCodePin = 4;

/// Échecs consécutifs avant attente imposée.
const int echecsAvantAttente = 5;

/// Première attente imposée, doublée à chaque nouveau blocage,
/// plafonnée à 15 minutes.
const Duration attenteInitiale = Duration(seconds: 30);
const Duration attenteMaximale = Duration(minutes: 15);

/// Itérations du hachage salé du code.
const int iterationsHachage = 20000;

class VerrouillageSecurite extends ChangeNotifier {
  VerrouillageSecurite({
    StockageVerrouillage? stockage,
    BiometrieAppareil? biometrie,
    DateTime Function()? horloge,
  }) : _stockage = stockage ?? const StockageSecuriseVerrouillage(),
       _biometrie = biometrie ?? BiometrieLocaleAuth(),
       _horloge = horloge ?? DateTime.now;

  final StockageVerrouillage _stockage;
  final BiometrieAppareil _biometrie;
  final DateTime Function() _horloge;

  String? _compteId;
  bool _charge = false;
  bool _chargementEnCours = false;
  bool _actif = false;
  DelaiVerrouillage _delai = DelaiVerrouillage.cinqMinutes;
  MethodeDeverrouillage _methode = MethodeDeverrouillage.code;
  TypeBiometrie _typeBiometrie = TypeBiometrie.aucune;

  int _echecsConsecutifs = 0;
  int _blocages = 0;
  DateTime? _bloqueJusqua;

  bool _verrouille = false;
  bool _masqueApercu = false;
  bool _repliCodePin = true;
  bool _masquerApercu = true;
  DateTime? _passageArrierePlan;

  /// Compte dont la configuration est chargée, null si déconnecté.
  String? get compteId => _compteId;

  /// Vrai quand la configuration du compte courant est lue.
  bool get charge => _charge;

  /// Verrouillage activé pour le compte courant.
  bool get actif => _actif;

  DelaiVerrouillage get delai => _delai;
  MethodeDeverrouillage get methode => _methode;
  TypeBiometrie get typeBiometrie => _typeBiometrie;

  /// L'écran de verrouillage doit couvrir l'application.
  bool get verrouille => _actif && _verrouille;

  /// L'application est en arrière-plan ou inactive : le contenu est
  /// masqué, y compris dans l'aperçu du sélecteur d'applications,
  /// dans la limite de ce que la plateforme laisse dessiner avant la
  /// capture de l'aperçu.
  bool get masqueApercu => _actif && _masquerApercu && _masqueApercu;

  /// Repli sur le code PIN si la biométrie échoue, maquette Sécurité.
  bool get repliCodePin => _repliCodePin;

  /// Masquer le contenu dans l'aperçu multitâche, maquette Sécurité.
  bool get masquerApercu => _masquerApercu;

  /// Attente restante après trop d'échecs, zéro si aucune.
  Duration get attenteRestante {
    final jusqua = _bloqueJusqua;
    if (jusqua == null) return Duration.zero;
    final reste = jusqua.difference(_horloge());
    return reste.isNegative ? Duration.zero : reste;
  }

  bool get bloque => attenteRestante > Duration.zero;

  String _cle(String compteId) => 'verrouillage_securite_$compteId';

  /// Charge la configuration du compte connecté. [sessionRestauree]
  /// vrai à l'ouverture de l'application avec une session déjà là :
  /// l'application démarre verrouillée si le verrouillage est actif.
  /// Faux après une connexion fraîche : la personne vient de prouver
  /// son identité par son mot de passe, pas de reverrouillage immédiat.
  Future<void> chargerPourCompte(
    String? compteId, {
    required bool sessionRestauree,
  }) async {
    if (compteId == _compteId && (_charge || _chargementEnCours)) return;
    _compteId = compteId;
    _charge = false;
    _chargementEnCours = true;
    _actif = false;
    _verrouille = false;
    _masqueApercu = false;
    _passageArrierePlan = null;
    _echecsConsecutifs = 0;
    _blocages = 0;
    _bloqueJusqua = null;
    _delai = DelaiVerrouillage.cinqMinutes;
    _methode = MethodeDeverrouillage.code;
    _repliCodePin = true;
    _masquerApercu = true;
    _typeBiometrie = await _biometrie.typeDisponible();
    if (compteId != null) {
      final brut = await _stockage.lire(_cle(compteId));
      if (brut != null) {
        try {
          final config = jsonDecode(brut) as Map<String, dynamic>;
          _actif =
              config['actif'] == true &&
              (config['hachage'] as String?)?.isNotEmpty == true;
          _delai = DelaiVerrouillage.depuisMinutes(
            config['delai_minutes'] as int?,
          );
          _methode = MethodeDeverrouillage.depuisNom(
            config['methode'] as String?,
          );
          // Une méthode biométrique gardée d'un autre appareil, ou
          // devenue indisponible, retombe sur le code : aucun bouton
          // biométrie ne s'affiche sans disponibilité réelle.
          if (_methode != MethodeDeverrouillage.code &&
              _typeBiometrie.methode != _methode) {
            _methode = MethodeDeverrouillage.code;
          }
          _repliCodePin = config['repli_code_pin'] != false;
          _masquerApercu = config['masquer_apercu'] != false;
          _echecsConsecutifs = config['echecs'] as int? ?? 0;
          _blocages = config['blocages'] as int? ?? 0;
          final bloqueJusqua = config['bloque_jusqua'] as int?;
          _bloqueJusqua =
              bloqueJusqua == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(bloqueJusqua);
        } catch (_) {
          // Configuration illisible : verrouillage inactif plutôt
          // qu'un blocage sans issue. Le mot de passe du compte
          // reste le secours dans tous les cas.
          _actif = false;
        }
      }
    }
    _verrouille = _actif && sessionRestauree;
    _charge = true;
    _chargementEnCours = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> _lireConfig() async {
    final compteId = _compteId;
    if (compteId == null) return {};
    final brut = await _stockage.lire(_cle(compteId));
    if (brut == null) return {};
    try {
      return jsonDecode(brut) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> _ecrireConfig(Map<String, dynamic> config) async {
    final compteId = _compteId;
    if (compteId == null) return;
    await _stockage.ecrire(_cle(compteId), jsonEncode(config));
  }

  /// Hachage salé et itéré du code. Le code en clair n'est jamais
  /// écrit, ni journalisé.
  static String hacherCode(String code, String selBase64, int iterations) {
    List<int> octets = utf8.encode('$selBase64:$code');
    for (var i = 0; i < iterations; i++) {
      octets = sha256.convert(octets).bytes;
    }
    return base64Encode(octets);
  }

  static String _nouveauSel() {
    final aleatoire = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => aleatoire.nextInt(256)));
  }

  /// Comparaison à temps constant, pour ne pas fuiter la position
  /// de la première différence.
  static bool _egalConstant(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  static bool codeValide(String code) =>
      code.length == longueurCodePin &&
      code.codeUnits.every((c) => c >= 0x30 && c <= 0x39);

  /// Active le verrouillage avec un nouveau code. Une méthode
  /// biométrique n'est acceptée que si l'appareil la rapporte
  /// réellement, sinon le code est gardé.
  Future<void> activer({
    required String code,
    required DelaiVerrouillage delai,
    required MethodeDeverrouillage methode,
  }) async {
    assert(codeValide(code));
    final sel = _nouveauSel();
    final methodeRetenue =
        methode == MethodeDeverrouillage.code ||
                _typeBiometrie.methode == methode
            ? methode
            : MethodeDeverrouillage.code;
    await _ecrireConfig({
      'actif': true,
      'sel': sel,
      'hachage': hacherCode(code, sel, iterationsHachage),
      'iterations': iterationsHachage,
      'delai_minutes': delai.minutes,
      'methode': methodeRetenue.name,
      'repli_code_pin': _repliCodePin,
      'masquer_apercu': _masquerApercu,
      'echecs': 0,
      'blocages': 0,
      'bloque_jusqua': null,
    });
    _actif = true;
    _delai = delai;
    _methode = methodeRetenue;
    _echecsConsecutifs = 0;
    _blocages = 0;
    _bloqueJusqua = null;
    _verrouille = false;
    notifyListeners();
  }

  /// Change le code, après vérification de l'ancien par l'appelant
  /// ou par le mot de passe du compte en secours.
  Future<void> changerCode(String nouveauCode) async {
    assert(codeValide(nouveauCode));
    final config = await _lireConfig();
    final sel = _nouveauSel();
    config['sel'] = sel;
    config['hachage'] = hacherCode(nouveauCode, sel, iterationsHachage);
    config['iterations'] = iterationsHachage;
    config['echecs'] = 0;
    config['blocages'] = 0;
    config['bloque_jusqua'] = null;
    await _ecrireConfig(config);
    _echecsConsecutifs = 0;
    _blocages = 0;
    _bloqueJusqua = null;
    notifyListeners();
  }

  Future<void> definirDelai(DelaiVerrouillage delai) async {
    final config = await _lireConfig();
    config['delai_minutes'] = delai.minutes;
    await _ecrireConfig(config);
    _delai = delai;
    notifyListeners();
  }

  Future<void> definirMethode(MethodeDeverrouillage methode) async {
    if (methode != MethodeDeverrouillage.code &&
        _typeBiometrie.methode != methode) {
      return;
    }
    final config = await _lireConfig();
    config['methode'] = methode.name;
    await _ecrireConfig(config);
    _methode = methode;
    notifyListeners();
  }

  Future<void> definirRepliCodePin(bool valeur) async {
    _repliCodePin = valeur;
    if (_actif) {
      final config = await _lireConfig();
      config['repli_code_pin'] = valeur;
      await _ecrireConfig(config);
    }
    notifyListeners();
  }

  Future<void> definirMasquerApercu(bool valeur) async {
    _masquerApercu = valeur;
    if (_actif) {
      final config = await _lireConfig();
      config['masquer_apercu'] = valeur;
      await _ecrireConfig(config);
    }
    notifyListeners();
  }

  /// Verrouiller maintenant, bouton maquette Sécurité.
  void verrouillerMaintenant() {
    if (!_actif) return;
    _verrouille = true;
    notifyListeners();
  }

  /// Désactive et efface la configuration du compte sur l'appareil.
  Future<void> desactiver() async {
    final compteId = _compteId;
    if (compteId != null) await _stockage.supprimer(_cle(compteId));
    _actif = false;
    _verrouille = false;
    _masqueApercu = false;
    _echecsConsecutifs = 0;
    _blocages = 0;
    _bloqueJusqua = null;
    notifyListeners();
  }

  /// Vérifie un code saisi. Échecs limités : après
  /// [echecsAvantAttente] échecs consécutifs, attente imposée qui
  /// double à chaque blocage, gardée dans le stockage pour survivre
  /// à un redémarrage de l'application.
  Future<ResultatCode> verifierCode(String code) async {
    if (bloque) return ResultatCode.bloque;
    final config = await _lireConfig();
    final sel = config['sel'] as String?;
    final hachage = config['hachage'] as String?;
    final iterations = config['iterations'] as int? ?? iterationsHachage;
    if (sel == null || hachage == null) return ResultatCode.incorrect;
    if (_egalConstant(hacherCode(code, sel, iterations), hachage)) {
      _echecsConsecutifs = 0;
      _blocages = 0;
      _bloqueJusqua = null;
      config['echecs'] = 0;
      config['blocages'] = 0;
      config['bloque_jusqua'] = null;
      await _ecrireConfig(config);
      notifyListeners();
      return ResultatCode.correct;
    }
    _echecsConsecutifs++;
    if (_echecsConsecutifs >= echecsAvantAttente) {
      _echecsConsecutifs = 0;
      _blocages++;
      var attente = attenteInitiale * (1 << min(_blocages - 1, 5));
      if (attente > attenteMaximale) attente = attenteMaximale;
      _bloqueJusqua = _horloge().add(attente);
    }
    config['echecs'] = _echecsConsecutifs;
    config['blocages'] = _blocages;
    config['bloque_jusqua'] = _bloqueJusqua?.millisecondsSinceEpoch;
    await _ecrireConfig(config);
    notifyListeners();
    return bloque ? ResultatCode.bloque : ResultatCode.incorrect;
  }

  /// Tentative biométrique, seulement si la méthode choisie est
  /// biométrique et réellement disponible. Faux sinon, l'écran
  /// retombe alors sur le code.
  /// Essai biométrique avant activation ou changement de méthode.
  /// Aucune méthode biométrique retenue sans confirmation réelle.
  Future<bool> confirmerBiometrie(MethodeDeverrouillage methode) async {
    if (methode == MethodeDeverrouillage.code) return true;
    if (_typeBiometrie.methode != methode) return false;
    return _biometrie.authentifier(
      'Confirmez ${methode.libelle} pour e-System Church',
    );
  }

  /// Secours mot de passe compte réussi. Compteur code remis à zéro.
  Future<void> reinitialiserEchecsApresSecours() async {
    if (!_actif) return;
    final config = await _lireConfig();
    config['echecs'] = 0;
    config['blocages'] = 0;
    config['bloque_jusqua'] = null;
    await _ecrireConfig(config);
    _echecsConsecutifs = 0;
    _blocages = 0;
    _bloqueJusqua = null;
    notifyListeners();
  }

  Future<bool> tenterBiometrie() async {
    if (_methode == MethodeDeverrouillage.code) return false;
    if (_typeBiometrie.methode != _methode) return false;
    return _biometrie.authentifier(
      'Déverrouillez e-System Church avec ${_methode.libelle}',
    );
  }

  /// Le délai choisi est-il écoulé depuis le passage en arrière-plan ?
  bool delaiEcoule(DateTime passageArrierePlan, DateTime retour) =>
      !retour.isBefore(passageArrierePlan.add(_delai.duree));

  /// Application inactive, cachée ou en arrière-plan : masquer le
  /// contenu tout de suite, noter l'heure du vrai arrière-plan.
  void surMasquage({required bool arrierePlan}) {
    if (!_actif) return;
    _masqueApercu = true;
    if (arrierePlan) {
      _passageArrierePlan ??= _horloge();
      if (_delai == DelaiVerrouillage.immediat) _verrouille = true;
    }
    notifyListeners();
  }

  /// Retour au premier plan : démasquer, verrouiller si le délai
  /// choisi est écoulé depuis le passage en arrière-plan.
  void surRetour() {
    if (!_actif) {
      _masqueApercu = false;
      return;
    }
    _masqueApercu = false;
    final passage = _passageArrierePlan;
    _passageArrierePlan = null;
    if (passage != null && delaiEcoule(passage, _horloge())) {
      _verrouille = true;
    }
    notifyListeners();
  }

  /// Déverrouillage réussi, par code, biométrie ou mot de passe du
  /// compte en secours.
  void deverrouiller() {
    _verrouille = false;
    _masqueApercu = false;
    _passageArrierePlan = null;
    notifyListeners();
  }
}
