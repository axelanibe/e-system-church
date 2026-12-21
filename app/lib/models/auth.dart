import 'church.dart';
import 'json_lecture.dart';

/// Utilisateur connecté (réponses `/auth/*`, `/moi/eglise`).
class AppUser {
  final String id;
  final String fullName;

  /// E-mail, null quand le compte est créé par téléphone seul
  /// (inscription fidèle, migration serveur 050).
  final String? email;
  final String? phone;

  /// Photo du membre lié (migration 018, renvoyée par `GET /moi`) :
  /// null tant qu'aucune photo n'est fournie.
  final String? photoUrl;

  const AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone,
    this.photoUrl,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: texteRequis(json['id'], 'user.id'),
    fullName: texteJson(json['full_name']),
    email: texteOptionnelJson(json['email']),
    phone: texteOptionnelJson(json['phone']),
    photoUrl: texteOptionnelJson(json['photo_url']),
  );
}

/// Résultat de `/auth/login` et `/auth/register` :
/// `{ token, user, church, eglises? }` (register renvoie aussi `rattachement`).
class AuthResult {
  final String token;

  /// Jeton de rafraîchissement (un par appareil) : renouvelle le JWT sans
  /// ressaisir le mot de passe. Null pour les anciennes réponses serveur.
  final String? refreshToken;
  final AppUser user;
  final Church church;
  final List<Membership> eglises;

  /// Rattachement créé à l'inscription (cas « Rejoindre une église mère »),
  /// null sinon.
  final Map<String, dynamic>? rattachement;

  const AuthResult({
    required this.token,
    this.refreshToken,
    required this.user,
    required this.church,
    required this.eglises,
    this.rattachement,
  });

  factory AuthResult.fromJson(Map<String, dynamic> json) {
    final eglises = Membership.listeDepuisJson(json['eglises']);
    final churchJson = Map<String, dynamic>.from(
      mapJsonRequis(json['church'], 'church'),
    );
    if (texteOptionnelJson(churchJson['role']) == null) {
      for (final appartenance in eglises) {
        if (appartenance.church.id == texteJson(churchJson['id'])) {
          churchJson['role'] = appartenance.role;
          break;
        }
      }
    }
    return AuthResult(
    token: texteRequis(json['token'], 'token'),
    refreshToken: texteOptionnelJson(json['refresh_token']),
    user: AppUser.fromJson(mapJsonRequis(json['user'], 'user')),
      church: Church.fromJson(churchJson),
      eglises: eglises,
    rattachement: mapJson(json['rattachement']),
    );
  }
}

/// Résultat de `GET /moi/eglise` : `{ user, church, role, eglises }`.
class MeResult {
  final AppUser user;
  final Church church;
  final String role;
  final List<Membership> eglises;

  const MeResult({
    required this.user,
    required this.church,
    required this.role,
    required this.eglises,
  });

  factory MeResult.fromJson(Map<String, dynamic> json) {
    final church = Church.fromJson(mapJsonRequis(json['church'], 'church'));
    final role = texteJson(json['role']).isNotEmpty
        ? texteJson(json['role'])
        : (church.role ?? '');
    if (role.isEmpty) {
      throw const FormatException('Champ role absent.');
    }
    return MeResult(
      user: AppUser.fromJson(mapJsonRequis(json['user'], 'user')),
      church: church,
      role: role,
      eglises: Membership.listeDepuisJson(json['eglises']),
    );
  }
}
