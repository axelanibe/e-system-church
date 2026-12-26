// Service API factice — TESTS UNIQUEMENT.
//
// Implémente la même interface que le vrai [ApiService] (`lib/services/`)
// mais ne fait AUCUN appel réseau : tout est en mémoire, sur les données
// fictives de `faux_donnees.dart`. Utilisé uniquement par les tests.
// L'application réelle (`lib/main.dart`) n'importe jamais ce fichier.

import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/attestation.dart';
import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/anniversaire.dart';
import 'package:esystem_church/models/announcement.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/biens.dart';
import 'package:esystem_church/models/bienvenue_adresse.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/gouvernance.dart';
import 'package:esystem_church/models/identite.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/code_tutelle.dart';
import 'package:esystem_church/models/campagne.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/centre_accueil.dart';
import 'package:esystem_church/models/projection_tablette.dart';
import 'package:esystem_church/models/checkin_enfant.dart';
import 'package:esystem_church/models/confiance.dart';
import 'package:esystem_church/models/corrections.dart';
import 'package:esystem_church/models/depot_sycebnl.dart';
import 'package:esystem_church/models/enfants.dart';
import 'package:esystem_church/models/ecole_biblique.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/frequentation.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/models/medias.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/nettoyage_test.dart';
import 'package:esystem_church/models/suppression_eglise.dart';
import 'package:esystem_church/models/paiements.dart';
import 'package:esystem_church/models/parametres.dart';
import 'package:esystem_church/models/pastoral.dart';
import 'package:esystem_church/models/plateforme.dart';
import 'package:esystem_church/models/acces_plateforme.dart';
import 'package:esystem_church/models/reglages_plateforme.dart';
import 'package:esystem_church/models/presences.dart';
import 'package:esystem_church/models/qr_presence.dart';
import 'package:esystem_church/models/prieres.dart';
import 'package:esystem_church/models/chaine_priere.dart';
import 'package:esystem_church/models/profil.dart';
import 'package:esystem_church/models/rapport.dart';
import 'package:esystem_church/models/rapport_annexe.dart';
import 'package:esystem_church/models/rapports_culte_activite.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/models/rsvp.dart';
import 'package:esystem_church/models/serviteurs.dart';
import 'package:esystem_church/models/stats.dart';
import 'package:esystem_church/models/sycebnl.dart';
import 'package:esystem_church/models/temoignage.dart';
import 'package:esystem_church/models/transfert.dart';
import 'package:esystem_church/models/us_restantes.dart';
import 'package:esystem_church/services/api_service.dart';

import 'faux_donnees.dart';

class FauxApiService implements ApiService {
  String paysRapportTest = 'CI';
  final DemoSeed _data = DemoSeed();

  DemoSeed get donneesPourTest => _data;

  /// Limites demandées à `getMembers`, dans l'ordre des appels. Sert à
  /// prouver qu'aucun écran n'envoie une limite au-delà du plafond
  /// serveur (100 sur GET /membres, sinon 400).
  final List<int> limitesGetMembers = [];

  /// Lot 8 : corrections et suppressions reçues, dans l'ordre.
  /// Chaque entrée garde entité, identifiant, motif et champs.
  final List<Map<String, dynamic>> correctionsRecues = [];

  /// Lot 8 : historique servi par entité et identifiant, clé
  /// « entite/id ». Vide par défaut, les tests le remplissent.
  final Map<String, List<HistoriqueCorrection>> historiqueCorrections = {};

  /// Affectations membre et département de la démo, amorcées depuis
  /// le département principal des membres de démonstration.
  late final List<MembreDepartement> _membreDepartements = [
    for (final membres in _data.membersByChurch.values)
      for (final m in membres)
        for (final d in _data.departements)
          if (m.department == d.nom)
            MembreDepartement(
              id: 'demo-md-${m.id}-${d.id}',
              memberId: m.id,
              departementId: d.id,
            ),
  ];

  /// Affectations membre et cellule de la démo, amorcées depuis le
  /// groupe de maison des membres de démonstration.
  late final List<MembreCellule> _membreCellules = [
    for (final membres in _data.membersByChurch.values)
      for (final m in membres)
        for (final c in _data.cellules)
          if (m.cellGroup != null &&
              (m.cellGroup == c.nom || m.cellGroup == c.quartier))
            MembreCellule(
              id: 'demo-mc-${m.id}-${c.id}',
              memberId: m.id,
              celluleId: c.id,
            ),
  ];

  /// Église de chaque élément du seed ou créé en démo, par identifiant.
  /// Tout le seed appartient à Plateau ; chaque création est rattachée à
  /// l'église active au moment de sa création. Sert le filtre d'isolation :
  /// une église ne voit que ses propres données (une nouvelle église voit
  /// donc toutes ses listes vides).
  final Map<String, String> _itemChurch = {};

  /// Visiteurs créés pendant la session (migration 069). Vide au
  /// départ, aucune donnée inventée.
  final List<Visiteur> _visiteurs = [];

  /// Enfants Écodim créés pendant la session (migration 069).
  final List<EnfantEcodim> _enfantsEcodim = [];

  /// Rapports de culte / d’activité créés pendant la session (T3).
  /// Chiffres à zéro en démo : ils sont calculés par le serveur à la
  /// lecture en production.
  final List<RapportCulteActivite> _rapportsCulteActivite = [];

  /// Accès Plateforme en démo : l'admin de la plateforme, puis les aides
  /// créées pendant la session.
  final List<AccesPlateforme> _accesPlateforme = [
    const AccesPlateforme(
      userId: 'demo-user-plateforme',
      nom: 'Plateforme e-System Church',
      email: DemoAccounts.plateformeEmail,
      role: 'super_admin',
      droits: ['chiffres', 'acces'],
    ),
  ];

  FauxApiService() {
    _tagSeed();
  }

  void _tagSeed() {
    void tag<T>(List<T> list, String Function(T) idOf) {
      for (final item in list) {
        _itemChurch[idOf(item)] = DemoIds.plateau;
      }
    }

    tag(_data.cultes, (c) => c.id);
    tag(_data.activites, (a) => a.id);
    tag(_data.culteTypes, (t) => t.id);
    tag(_data.ordreCulte, (o) => o.id);
    tag(_data.evenements, (e) => e.id);
    tag(_data.presences, (p) => p.id);
    tag(_data.annonces, (a) => a.id);
    tag(_data.familles, (f) => f.id);
    tag(_data.departements, (d) => d.id);
    tag(_data.cellules, (c) => c.id);
    tag(_data.baptemes, (b) => b.id);
    tag(_data.liens, (l) => l.id);
    tag(_data.statuts, (s) => s.id);
    tag(_data.postes, (p) => p.id);
    tag(_data.budgets, (b) => b.id);
    tag(_data.depenses, (d) => d.id);
    tag(_data.caisseMouvements, (m) => m.id);
    tag(_data.prieres, (p) => p.id);
    tag(_data.messages, (m) => m.id);
    tag(_data.parcours, (p) => p.id);
    tag(_data.visites, (v) => v.id);
    tag(_data.accompagnements, (a) => a.id);
    tag(_data.serviteurs, (s) => s.id);
    tag(_data.planning, (p) => p.id);
    tag(_data.classesEnfants, (c) => c.id);
    tag(_data.autorisations, (a) => a.id);
    tag(_data.activitesJeunesse, (a) => a.id);
    tag(_data.predications, (p) => p.id);
    tag(_data.plansLecture, (p) => p.id);
    tag(_data.livres, (l) => l.id);
    tag(_data.pretsLivres, (p) => p.id);
    tag(_data.salles, (s) => s.id);
    tag(_data.reservationsSalles, (r) => r.id);
    tag(_data.materiel, (m) => m.id);
    tag(_data.maintenances, (m) => m.id);
    tag(_data.roles, (r) => r.userId);
    tag(_data.audit, (a) => a.id);
    tag(_data.paiements, (p) => p.id);
    tag(_data.demandesLiaison, (d) => d.id);
    // Chaque antenne du réseau a ses propres copies des types de culte,
    // sinon elle ne pourrait pas créer de culte.
    for (final id in [
      DemoIds.yopougon,
      DemoIds.bouake,
      DemoIds.yamoussoukro,
      DemoIds.sanPedro,
    ]) {
      _dupliquerTypesCultes(id);
    }
  }

  /// Copie les types de culte du seed pour une église (nouvelle église ou
  /// antenne) : sans type, la création de culte serait impossible.
  void _dupliquerTypesCultes(String churchId) {
    for (final type
        in _data.culteTypes
            .where((t) => _itemChurch[t.id] == DemoIds.plateau)
            .toList()) {
      final copie = CulteType(
        id: _nextId('type'),
        nom: type.nom,
        heureDebut: type.heureDebut,
        lieu: type.lieu,
      );
      _data.culteTypes.add(copie);
      _tag(copie.id);
      _tagPour(churchId, copie.id);
    }
  }

  /// Rattache un élément créé à l'église active.
  void _tag(String id) {
    _itemChurch[id] = _churchId;
  }

  /// Rattache un élément créé à une église donnée (inscription, transfert).
  void _tagPour(String churchId, String id) {
    _itemChurch[id] = churchId;
  }

  /// Éléments visibles pour une église donnée. Un élément sans rattachement
  /// (oubli) n'est visible que depuis Plateau, l'église du seed — jamais
  /// depuis une autre église (isolation stricte).
  List<T> _visiblePour<T>(
    List<T> list,
    String Function(T) idOf,
    String churchId,
  ) {
    return list
        .where(
          (e) =>
              _itemChurch[idOf(e)] == churchId ||
              (_itemChurch[idOf(e)] == null && churchId == DemoIds.plateau),
        )
        .toList();
  }

  /// Éléments visibles pour l'église active.
  List<T> _visible<T>(List<T> list, String Function(T) idOf) =>
      _visiblePour(list, idOf, _churchId);

  /// Dépenses du module Budget & caisse d'une église, hors refusées,
  /// éventuellement sur une période [debut, fin[ (dates « AAAA-MM-JJ »).
  int _depensesBudget(String churchId, {String? debut, String? fin}) {
    return _visiblePour(_data.depenses, (d) => d.id, churchId)
        .where(
          (d) =>
              d.statut != 'refusee' &&
              (debut == null ||
                  (d.dateDepense != null &&
                      d.dateDepense!.compareTo(debut) >= 0)) &&
              (fin == null ||
                  (d.dateDepense != null && d.dateDepense!.compareTo(fin) < 0)),
        )
        .fold<int>(0, (s, d) => s + d.montantFcfa);
  }

  /// Nombre de dépenses du module Budget & caisse (même périmètre).
  int _nombreDepensesBudget(String churchId, {String? debut, String? fin}) {
    return _visiblePour(_data.depenses, (d) => d.id, churchId)
        .where(
          (d) =>
              d.statut != 'refusee' &&
              (debut == null ||
                  (d.dateDepense != null &&
                      d.dateDepense!.compareTo(debut) >= 0)) &&
              (fin == null ||
                  (d.dateDepense != null && d.dateDepense!.compareTo(fin) < 0)),
        )
        .length;
  }

  /// « Dépenses confirmées » : contributions de type dépense + dépenses du
  /// module Budget & caisse (hors refusées). Sans ça, le tableau de bord
  /// affichait 0 alors que Budget & caisse contenait des dépenses.
  int _depensesConfirmees(String churchId, {String? debut, String? fin}) {
    final contributions = _confirmedOf(churchId)
        .where((c) => c.type == 'depense')
        .where(
          (c) =>
              debut == null ||
              (c.createdAt != null &&
                  c.createdAt!
                          .toIso8601String()
                          .substring(0, 10)
                          .compareTo(debut) >=
                      0),
        )
        .where(
          (c) =>
              fin == null ||
              (c.createdAt != null &&
                  c.createdAt!
                          .toIso8601String()
                          .substring(0, 10)
                          .compareTo(fin) <
                      0),
        )
        .fold<int>(0, (s, c) => s + c.amountFcfa);
    return contributions + _depensesBudget(churchId, debut: debut, fin: fin);
  }

  String _churchId = DemoIds.plateau;
  AppUser? _user;
  String? _role;
  List<Membership> _eglises = [];
  String _adminPassword = DemoAccounts.password;
  String _membrePassword = DemoAccounts.password;
  int _seq = 1000;

  Future<void> _latence() => Future.delayed(const Duration(milliseconds: 120));

  String _nextId(String prefix) => 'demo-$prefix-${_seq++}';

  Church get _church {
    final eglise = _data.churchById(_churchId) ?? _data.plateau;
    return _withRole(eglise, _role ?? 'admin_eglise');
  }

  Church _withRole(Church eglise, String role) => Church(
    id: eglise.id,
    code: eglise.code,
    name: eglise.name,
    parentChurchId: eglise.parentChurchId,
    city: eglise.city,
    status: eglise.status,
    role: role,
    logoUrl: eglise.logoUrl,
    couleurPrincipale: eglise.couleurPrincipale,
    devise: eglise.devise,
    fuseauHoraire: eglise.fuseauHoraire,
    description: eglise.description,
    horairesCultes: eglise.horairesCultes,
    nomTemple: eglise.nomTemple,
    templeReduit: eglise.templeReduit,
    abreviation: eglise.abreviation,
    commune: eglise.commune,
    paysIso: eglise.paysIso,
    country: eglise.country,
    prefereTempleReduit: eglise.prefereTempleReduit,
    modeleFinancier: eglise.modeleFinancier,
    paysFacturationIso: eglise.paysFacturationIso,
    paysFacturationDate: eglise.paysFacturationDate,
  );

  void _requireAuth() {
    if (_user == null) throw const ApiException('Non connecté (démo).');
  }

  AuthResult _buildAuth(AppUser user, Church church, String role) {
    final memberships =
        _eglises.isEmpty
            ? [Membership(church: _withRole(church, role), role: role)]
            : _eglises;
    return AuthResult(
      token: 'demo-token-${user.id}',
      user: user,
      church: _withRole(church, role),
      eglises: memberships,
    );
  }

  void _applyAuth(AuthResult result) {
    _user = result.user;
    _role = result.church.role;
    _churchId = result.church.id;
    _eglises = result.eglises;
  }

  Member? _findMember(String id) {
    for (final list in _data.membersByChurch.values) {
      for (final m in list) {
        if (m.id == id) return m;
      }
    }
    return null;
  }

  Member? _findMemberByMatricule(String matricule, {String? churchId}) {
    final lists =
        churchId == null
            ? _data.membersByChurch.values
            : [_data.membersOf(churchId)];
    for (final list in lists) {
      for (final m in list) {
        if (m.matricule == matricule) return m;
      }
    }
    return null;
  }

  List<Contribution> _confirmedOf(String churchId) =>
      _data
          .contributionsOf(churchId)
          .where((c) => c.status == 'confirme')
          .toList();

  RapportChiffres _chiffres(String churchId) {
    final membres =
        _data.membersOf(churchId).where((m) => m.status != 'inactif').length;
    final contributions = _confirmedOf(churchId);
    return RapportChiffres(
      membresActifs: membres,
      nombreContributions: contributions.length,
      totalFcfa: contributions.fold<int>(
        0,
        (sum, c) => sum + (c.type == 'depense' ? 0 : c.amountFcfa),
      ),
    );
  }

  Map<String, ContributionTotals> _totaux(
    List<Contribution> list, {
    int depensesBudget = 0,
    int nombreDepensesBudget = 0,
  }) {
    final map = <String, ContributionTotals>{};
    for (final c in list) {
      if (c.status != 'confirme') continue;
      final precedent = map[c.type];
      map[c.type] = ContributionTotals(
        totalFcfa: (precedent?.totalFcfa ?? 0) + c.amountFcfa,
        nombre: (precedent?.nombre ?? 0) + 1,
      );
    }
    // Les dépenses du module Budget & caisse comptent dans « Dépenses
    // confirmées », sinon le tableau de bord affichait 0 alors que Budget &
    // caisse contenait des dépenses.
    if (depensesBudget > 0 || nombreDepensesBudget > 0) {
      final precedent = map['depense'];
      map['depense'] = ContributionTotals(
        totalFcfa: (precedent?.totalFcfa ?? 0) + depensesBudget,
        nombre: (precedent?.nombre ?? 0) + nombreDepensesBudget,
      );
    }
    return map;
  }

  /// Bornes [debut, fin[ et libellé d'une période (mois, trimestre, année),
  /// ancrée sur le mois « AAAA-MM » (mois courant par défaut).
  ({String debut, String fin, String label}) _bornesPeriode(
    String periode,
    String moisAncre,
  ) {
    final annee = int.parse(moisAncre.substring(0, 4));
    final mois = int.parse(moisAncre.substring(5, 7));
    const noms = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    String iso(int a, int m) => '$a-${m.toString().padLeft(2, '0')}-01';
    if (periode == 'annee') {
      return (
        debut: iso(annee, 1),
        fin: iso(annee + 1, 1),
        label: 'Année $annee',
      );
    }
    if (periode == 'trimestre') {
      final trimestre = (mois - 1) ~/ 3 + 1;
      final debutMois = (trimestre - 1) * 3 + 1;
      final finMois = debutMois + 3;
      final finA = finMois > 12 ? annee + 1 : annee;
      final finM = finMois > 12 ? finMois - 12 : finMois;
      return (
        debut: iso(annee, debutMois),
        fin: iso(finA, finM),
        label: '$trimestre${trimestre == 1 ? 'er' : 'e'} trimestre $annee',
      );
    }
    final finMois = mois + 1;
    final finA = finMois > 12 ? annee + 1 : annee;
    final finM = finMois > 12 ? 1 : finMois;
    final nom = noms[mois - 1];
    return (
      debut: iso(annee, mois),
      fin: iso(finA, finM),
      label: '${nom[0].toUpperCase()}${nom.substring(1)} $annee',
    );
  }

  /// Vrai si [date] tombe dans [debut, fin[ (dates « AAAA-MM-JJ »).
  bool _dansPeriode(DateTime? date, String debut, String fin) {
    if (date == null) return false;
    final jour = date.toIso8601String().substring(0, 10);
    return jour.compareTo(debut) >= 0 && jour.compareTo(fin) < 0;
  }

  /// Memberships de l'admin démo sur tout le réseau (mère + antennes).
  List<Membership> _reseauMemberships(String role) {
    return [
          DemoIds.plateau,
          DemoIds.yopougon,
          DemoIds.bouake,
          DemoIds.yamoussoukro,
          DemoIds.sanPedro,
        ]
        .map(
          (id) => Membership(
            church: _withRole(_data.churchById(id)!, role),
            role: role,
          ),
        )
        .toList();
  }

  // -- Authentification -----------------------------------------------------

  /// Normalisation démo, même règle que le serveur : espaces, tirets,
  /// points et parenthèses retirés, 0… → +225…, 225… → +225….
  String? _normaliserTelephone(String v) {
    final nettoye = v.replaceAll(RegExp(r'[\s\-.()]'), '');
    if (nettoye.startsWith('+')) {
      if (RegExp(r'^\+2250[0-9]{7,9}$').hasMatch(nettoye)) {
        return '+225${nettoye.substring(5)}';
      }
      return RegExp(r'^\+[0-9]{8,15}$').hasMatch(nettoye) ? nettoye : null;
    }
    if (RegExp(r'^0[0-9]{7,9}$').hasMatch(nettoye)) {
      return '+225${nettoye.substring(1)}';
    }
    if (RegExp(r'^2250[0-9]{7,9}$').hasMatch(nettoye)) {
      return '+225${nettoye.substring(4)}';
    }
    if (RegExp(r'^225[0-9]{7,9}$').hasMatch(nettoye)) {
      return '+$nettoye';
    }
    return null;
  }

  @override
  Future<AuthResult> login({
    required String identifiant,
    required String password,
    bool plateforme = false,
    bool bureau = false,
    String? code2fa,
  }) async {
    await _latence();
    final idBrut = identifiant.trim();
    final mail = idBrut.toLowerCase();
    final tel = idBrut.contains('@') ? null : _normaliserTelephone(idBrut);
    if ((mail == DemoAccounts.adminEmail || tel == '+2257470001') &&
        password == _adminPassword) {
      if (plateforme) {
        throw const ApiException(
          'Ce compte n’a pas d’accès Plateforme. Utilisez la connexion églises et membres.',
        );
      }
      const user = AppUser(
        id: 'demo-user-admin',
        fullName: 'Admin Grâce Divine',
        email: DemoAccounts.adminEmail,
        phone: '+225 07 47 00 01',
      );
      final church = _data.plateau;
      // L'admin démo administre tout le réseau : le sélecteur « Mes églises »
      // permet de basculer vers chaque antenne (et donc de décider un
      // transfert côté arrivée, ce qui était impossible avant).
      _eglises = _reseauMemberships('admin_eglise');
      final result = _buildAuth(user, church, 'admin_eglise');
      _applyAuth(result);
      return result;
    }
    if ((mail == DemoAccounts.plateformeEmail || tel == '+2257470002') &&
        password == _adminPassword) {
      if (!plateforme && !bureau) {
        throw const ApiException(
          'Ce compte Plateforme se connecte par « Connexion Plateforme ».',
        );
      }
      const user = AppUser(
        id: 'demo-user-plateforme',
        fullName: 'Plateforme e-System Church',
        email: DemoAccounts.plateformeEmail,
        phone: '+225 07 47 00 02',
      );
      final church = _data.plateau;
      _eglises = _reseauMemberships('super_admin');
      final result = _buildAuth(user, church, 'super_admin');
      _applyAuth(result);
      return result;
    }
    if ((mail == DemoAccounts.membreEmail || tel == '+225747123401') &&
        password == _membrePassword) {
      if (plateforme) {
        throw const ApiException(
          'Ce compte n’a pas d’accès Plateforme. Utilisez la connexion églises et membres.',
        );
      }
      const user = AppUser(
        id: 'demo-user-membre',
        fullName: 'Awa Koné',
        email: DemoAccounts.membreEmail,
        phone: '+225 07 47 12 34 01',
      );
      final church = _data.plateau;
      _eglises = [
        Membership(church: _withRole(church, 'membre'), role: 'membre'),
      ];
      final result = _buildAuth(user, church, 'membre');
      _applyAuth(result);
      return result;
    }
    throw const ApiException(
      'Identifiant ou mot de passe incorrect (démo). Utilisez « Entrer dans la démo ».',
    );
  }

  @override
  Future<AuthResult> register({
    required String churchName,
    required String city,
    String? churchPhone,
    String? churchEmail,
    required String adminName,
    required String adminEmail,
    String? adminPhone,
    required String password,
    String? parentCode,
    String? logoBase64,
    String? logoFilename,
    int? packCapaciteGo,
    String? paysIso,
    String? country,
    String? affiliation,
    String? nomMinistere,
    String? nomTemple,
    String? adresse,
    String? typeOrganisation,
    bool age13Plus = false,
  }) async {
    if (!age13Plus) throw const ApiException('Compte réservé aux 13 ans et plus.');
    await _latence();
    packCapaciteInscriptionTest = packCapaciteGo;
    typeOrganisationInscriptionTest = typeOrganisation;
    Church? parent;
    if (parentCode != null && parentCode.isNotEmpty) {
      parent = _data.churchByCode(parentCode.trim().toUpperCase());
      if (parent == null) {
        throw const ApiException('Code d’église mère introuvable (démo).');
      }
    }
    final base = city
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z]'), '')
        .padRight(3, 'X')
        .substring(0, 3);
    var code = 'GD-$base';
    var n = 2;
    while (_data.churchByCode(code) != null) {
      code = 'GD-$base$n';
      n++;
    }
    final eglise = Church(
      id: _nextId('eglise'),
      code: code,
      name: churchName,
      parentChurchId: parent?.id,
      city: city,
      status: 'active',
      devise: 'FCFA',
      fuseauHoraire: 'Africa/Abidjan',
      typeOrganisation: typeOrganisation ?? 'eglise',
      niveauOrganisation: parent == null ? 'racine' : 'satellite',
    );
    _data.churches.add(eglise);
    _data.membersByChurch[eglise.id] = [];
    _data.contributionsByChurch[eglise.id] = [];
    // Une nouvelle église démarre avec des types de culte par défaut et des
    // paramètres vides à son nom — sinon elle ne pourrait pas créer de culte
    // et verrait les paramètres de Plateau.
    _dupliquerTypesCultes(eglise.id);
    _data.parametresByChurch[eglise.id] = EgliseParametres(
      egliseNom: churchName,
      egliseCode: code,
      ville: city,
      telephone: churchPhone,
      email: churchEmail,
      devise: 'FCFA',
      fuseauHoraire: 'Africa/Abidjan',
    );
    final user = AppUser(
      id: _nextId('user'),
      fullName: adminName,
      email: adminEmail,
      phone: adminPhone ?? churchPhone,
    );
    _eglises = [
      Membership(
        church: _withRole(eglise, 'admin_eglise'),
        role: 'admin_eglise',
      ),
    ];
    final result = _buildAuth(user, eglise, 'admin_eglise');
    _applyAuth(result);
    return result;
  }

  @override
  Future<Map<String, dynamic>> demandePareFeu(
    Map<String, dynamic> payload,
  ) async => {
    'demande': {'id': 'test', 'statut': 'en_attente'},
  };

  @override
  Future<Map<String, dynamic>> verifierQuotaAnnexe({
    String? codeTutelle,
    String? mereId,
  }) async => {'disponible': true};

  @override
  Future<List<Map<String, dynamic>>> demandesPareFeuPlateforme() async => [];

  @override
  Future<Map<String, dynamic>> demandePareFeuPlateforme(String id) async => {
    'demande': {'id': id},
  };

  @override
  Future<Map<String, dynamic>> deciderPareFeuPlateforme(
    String id, {
    required String decision,
    String? motif,
  }) async => {
    'demande': {'id': id, 'statut': decision},
  };

  @override
  Future<MeResult> me() async {
    await _latence();
    _requireAuth();
    return MeResult(
      user: _user!,
      church: _church,
      role: _role!,
      eglises: _eglises,
    );
  }

  // -- Mot de passe et accès fidèle ------------------------------------------

  @override
  Future<bool> forgotPassword({required String email}) async {
    await _latence();
    // En démo, aucun e-mail n'est envoyé : on simule l'envoi.
    return true;
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    await _latence();
    if (token.isEmpty) throw const ApiException('Lien invalide (démo).');
    _adminPassword = password;
  }

  @override
  Future<void> resetPasswordCode({
    required String email,
    required String code,
    required String password,
  }) async {
    await _latence();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const ApiException('Code invalide ou expiré.');
    }
    _adminPassword = password;
  }

  @override
  Future<void> initPassword({
    required String token,
    required String password,
    bool age13Plus = false,
  }) async {
    if (!age13Plus) throw const ApiException('Compte réservé aux 13 ans et plus.');
    await _latence();
    if (token.isEmpty) throw const ApiException('Lien invalide (démo).');
    _membrePassword = password;
  }

  @override
  Future<void> changePassword({
    required String ancien,
    required String nouveau,
  }) async {
    await _latence();
    _requireAuth();
    final actuel = _role == 'membre' ? _membrePassword : _adminPassword;
    if (ancien != actuel) {
      throw const ApiException('Ancien mot de passe incorrect (démo).');
    }
    if (_role == 'membre') {
      _membrePassword = nouveau;
    } else {
      _adminPassword = nouveau;
    }
  }

  @override
  Future<String> inviter({
    required String email,
    required String role,
    String? memberId,
    String? fullName,
  }) async {
    await _latence();
    _requireAuth();
    return 'https://demo.esystem-church.local/invitation/${_nextId('inv')}';
  }

  @override
  Future<String> adminResetLink({required String email}) async {
    await _latence();
    _requireAuth();
    return 'Lien envoyé au destinataire. Expire dans 1 heure.';
  }

  @override
  Future<FideleInscriptionResult> registerFidele({
    required String email,
    required String password,
    required String matricule,
    // Démo : une seule église, le code fidèle est sans effet ici.
    String? codeFidele,
    bool age13Plus = false,
  }) async {
    if (!age13Plus) throw const ApiException('Compte réservé aux 13 ans et plus.');
    await _latence();
    final membre = _findMemberByMatricule(matricule.trim().toUpperCase());
    if (membre == null) {
      throw const ApiException('Matricule introuvable (démo).');
    }
    if (membre.email != null &&
        membre.email!.toLowerCase() == email.trim().toLowerCase()) {
      final user = AppUser(
        id: _nextId('user'),
        fullName: membre.fullName,
        email: email.trim(),
        phone: membre.phone,
      );
      final eglise = _data.plateau;
      _eglises = [
        Membership(church: _withRole(eglise, 'membre'), role: 'membre'),
      ];
      final auth = _buildAuth(user, eglise, 'membre');
      _applyAuth(auth);
      return FideleInscriptionResult(
        lie: true,
        auth: auth,
        message: 'Compte lié à ${membre.fullName} (${membre.matricule}).',
      );
    }
    final demande = DemandeLiaison(
      id: _nextId('dem'),
      status: 'en_attente',
      memberId: membre.id,
      matricule: membre.matricule,
      membreNom: membre.fullName,
      membreEmail: membre.email,
      userId: _nextId('user'),
      userEmail: email.trim(),
      userNom: membre.fullName,
      createdAt: DateTime.now(),
    );
    _data.demandesLiaison.add(demande);
    _tag(demande.id);
    return const FideleInscriptionResult(
      lie: false,
      message:
          'Demande de liaison envoyée : un responsable doit la valider (démo).',
    );
  }

  @override
  Future<FideleInscriptionResult> registerMembreParCode({
    required String nomPrenom,
    String? email,
    String? telephone,
    required String password,
    String? codeEglise,
    String? egliseId,
    String? invitationCode,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
    bool age13Plus = false,
  }) async {
    if (!age13Plus) throw const ApiException('Compte réservé aux 13 ans et plus.');
    await _latence();
    final eglise = _data.plateau;
    // Comme le serveur : seul le code fidèle enregistré est accepté.
    final codeSaisi = (codeEglise ?? '').trim().toUpperCase();
    final invitation =
        invitationCode == null
            ? null
            : _invitationsGroupe[invitationCode.trim().toUpperCase()];
    if (invitationCode != null && invitation == null) {
      throw const ApiException('Invitation introuvable.');
    }
    final codesAcceptes = {
      if (eglise.codeFidele != null) eglise.codeFidele!.toUpperCase(),
    };
    if (invitation == null &&
        egliseId == null &&
        !codesAcceptes.contains(codeSaisi)) {
      throw const ApiException('Code d\u2019église invalide (démo).');
    }
    final membres = _data.membersOf(eglise.id);
    // E-mail ou téléphone : au moins l'un des deux, le contrôle de
    // doublon ne porte que sur le contact fourni.
    final emailNorm = email?.trim().toLowerCase();
    if (emailNorm != null &&
        emailNorm.isNotEmpty &&
        membres.any((m) => m.email?.toLowerCase() == emailNorm)) {
      throw const ApiException('Cet e-mail est déjà utilisé (démo).');
    }
    final prefix = DemoSeed.matriculePrefix(eglise.id);
    final matricule =
        '$prefix-${(membres.length + 1).toString().padLeft(3, '0')}';
    final membre = Member(
      id: _nextId('membre'),
      matricule: matricule,
      fullName: nomPrenom.trim(),
      phone: telephone?.trim(),
      email: emailNorm,
      birthDate: birthDate,
      anneeNaissanceVisible: anneeNaissanceVisible ?? true,
      sexe: sexe,
      department:
          department ??
          (invitation?['type_groupe'] == 'departement'
              ? invitation!['nom_groupe'] as String
              : null),
      fonction: fonction == 'Aucun' ? null : fonction,
      status: 'actif',
      createdAt: DateTime.now(),
    );
    membres.add(membre);
    final user = AppUser(
      id: _nextId('user'),
      fullName: nomPrenom.trim(),
      email: email?.trim(),
      phone: telephone?.trim(),
    );
    _eglises = [
      Membership(church: _withRole(eglise, 'membre'), role: 'membre'),
    ];
    final auth = _buildAuth(user, eglise, 'membre');
    _applyAuth(auth);
    return FideleInscriptionResult(
      lie: true,
      auth: auth,
      matricule: matricule,
      message: 'Compte créé, votre matricule est $matricule.',
    );
  }

  final Map<String, Map<String, dynamic>> _invitationsGroupe = {};

  @override
  Future<Map<String, dynamic>> creerInvitationGroupe({
    required String typeGroupe,
    required String nomGroupe,
    String? groupeId,
  }) async {
    await _latence();
    _requireAuth();
    final code =
        'ESC-G-${typeGroupe.substring(0, 2).toUpperCase()}${nomGroupe.length}TEST42'
            .substring(0, 14);
    final inv = {
      'code': code,
      'type_groupe': typeGroupe,
      'nom_groupe': nomGroupe,
      'groupe_id': groupeId,
      'lien': '/i/$code',
      'actif': true,
      'eglise_nom': _church.name,
    };
    _invitationsGroupe[code] = inv;
    return inv;
  }

  @override
  Future<Map<String, dynamic>> resoudreInvitationGroupe(String code) async {
    await _latence();
    final inv = _invitationsGroupe[code.trim().toUpperCase()];
    if (inv == null) throw const ApiException('Invitation introuvable.', 404);
    return inv;
  }

  @override
  Future<FideleProfil> getMoi() async {
    await _latence();
    _requireAuth();
    final isMembre = _role == 'membre';
    return FideleProfil(
      user: _user!,
      church: _church,
      role: _role!,
      memberId: isMembre ? 'demo-m-001' : null,
      matricule: isMembre ? DemoAccounts.membreMatricule : null,
    );
  }

  @override
  Future<AppUser> modifierProfil({
    String? fullName,
    String? email,
    String? phone,
    String? birthDate,
    bool? anneeNaissanceVisible,
  }) async {
    await _latence();
    _requireAuth();
    final actuel = _user!;
    final nouvelEmail =
        email == null
            ? actuel.email
            : (email.trim().isEmpty ? null : email.trim().toLowerCase());
    final nouveauPhone =
        phone == null
            ? actuel.phone
            : (phone.trim().isEmpty ? null : phone.trim());
    if (nouvelEmail == null && nouveauPhone == null) {
      throw const ApiException(
        'Gardez au moins un e-mail ou un téléphone pour vous connecter.',
        400,
        'invalid_input',
      );
    }
    _user = AppUser(
      id: actuel.id,
      fullName: fullName?.trim() ?? actuel.fullName,
      email: nouvelEmail,
      phone: nouveauPhone,
      photoUrl: actuel.photoUrl,
    );
    return _user!;
  }

  @override
  Future<void> supprimerCompte({required String motDePasse}) async {
    await _latence();
    _requireAuth();
    if (motDePasse.isEmpty) {
      throw const ApiException(
        'Mot de passe incorrect. Le compte n’a pas été supprimé.',
        401,
        'invalid_password',
      );
    }
    compteSupprime = true;
    _user = null;
  }

  @override
  Future<List<DemandeLiaison>> getDemandesLiaison() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _visible(
        _data.demandesLiaison.where((d) => d.status == 'en_attente').toList(),
        (e) => e.id,
      ),
    );
  }

  @override
  Future<void> decideDemandeLiaison(String id, {required bool accept}) async {
    await _latence();
    _requireAuth();
    _data.demandesLiaison.removeWhere((d) => d.id == id);
  }

  // -- Lectures fidèle -------------------------------------------------------

  @override
  Future<List<Announcement>> getMesAnnonces() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.annonces, (e) => e.id));
  }

  @override
  Future<int> getAnnoncesNonLues() async => 0;

  @override
  Future<List<NotificationFidele>> getMesNotifications() async => const [];

  @override
  Future<void> marquerNotificationLue(String id) async {}

  @override
  Future<void> marquerAnnonceLue(String id) async {}

  @override
  Future<List<Culte>> getMesCultes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.cultes, (e) => e.id));
  }

  /// Remplace les cultes visibles en démo (défaut : les cultes de
  /// démonstration). Sert aux tests de la carte « Prochain culte »,
  /// pour figer un culte à venir ou l'absence de culte, sans
  /// dépendre du calendrier.
  void definirCultes(List<Culte> cultes) {
    _data.cultes
      ..clear()
      ..addAll(cultes);
  }

  @override
  Future<List<Activite>> getMesActivites() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _visible(_data.activites.where((a) => a.publiee).toList(), (e) => e.id),
    );
  }

  @override
  Future<Activite> getMonActivite(String id) async {
    await _latence();
    _requireAuth();
    return _visible(
      _data.activites.where((a) => a.publiee).toList(),
      (e) => e.id,
    ).firstWhere((a) => a.id == id);
  }

  /// Remplace les activités visibles en démo (défaut : celles de
  /// démonstration). Sert aux tests de la section « Activités à
  /// venir », pour figer des activités publiées ou l'absence
  /// d'activité, sans dépendre du calendrier.
  void definirActivites(List<Activite> activites) {
    _data.activites
      ..clear()
      ..addAll(activites);
  }

  @override
  Future<List<Presence>> getMesPresences() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _visible(
        _data.presences.where((p) => p.memberId == 'demo-m-001').toList(),
        (e) => e.id,
      ),
    );
  }

  @override
  Future<List<Contribution>> getMesContributions() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _data.contributionsOf(_churchId).where((c) => c.memberId == 'demo-m-001'),
    );
  }

  @override
  Future<List<Attestation>> getMesAttestations() async => [];

  // P1 : fil privé du fidèle et confirmation de présence au culte.
  // La démo ne garde pas de messages : le fil reste vide.
  @override
  Future<FilMessages> getMesMessages() async {
    await _latence();
    _requireAuth();
    return const FilMessages(messages: []);
  }

  @override
  Future<MessageFidele> envoyerMessageFidele({required String corps}) async {
    await _latence();
    _requireAuth();
    return MessageFidele(
      id: 'demo-msg-${DateTime.now().millisecondsSinceEpoch}',
      auteur: 'membre',
      corps: corps,
      createdAt: DateTime.now(),
    );
  }

  // -- Messagerie (T-Msg-1) : en mémoire, comme le reste du faux
  // service. L'expéditeur de mes messages est le premier membre de
  // l'église active (la démo ne lie pas le compte à une fiche).
  final List<ConversationMessagerie> _conversationsMessagerie = [];
  final Map<String, List<MessageMessagerie>> _messagesMessagerie = {};

  /// Blocages posés par moi (lot 7), par identifiant de membre.
  final Set<String> _bloques = {};

  /// Compte supprimé (lot 7) : les appels authentifiés échouent.
  bool compteSupprime = false;

  @override
  String get baseUrl => 'https://faux.local';

  @override
  String? get token => 'faux-jeton';

  @override
  String? get ticketUrl => 'faux-ticket';

  @override
  Future<void> assurerTicketUrl() async {}

  @override
  Future<List<ConversationMessagerie>> getConversationsMessagerie() async {
    await _latence();
    _requireAuth();
    final triees = List<ConversationMessagerie>.of(_conversationsMessagerie);
    triees.sort((a, b) {
      final da = a.lastMessageAt;
      final db = b.lastMessageAt;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
    return List.unmodifiable(triees);
  }

  @override
  Future<ConversationMessagerie> getConversationMessagerie(String id) async {
    await _latence();
    _requireAuth();
    for (final conversation in _conversationsMessagerie) {
      if (conversation.id == id) {
        final autre = conversation.autreParticipant;
        return ConversationMessagerie(
          id: conversation.id,
          type: conversation.type,
          title: conversation.title,
          createdAt: conversation.createdAt,
          lastMessageAt: conversation.lastMessageAt,
          dureeType: conversation.dureeType,
          dateFin: conversation.dateFin,
          participants: conversation.participants,
          monMemberId: conversation.monMemberId,
          autreBloque: autre != null && _bloques.contains(autre.memberId),
        );
      }
    }
    throw const ApiException('Conversation introuvable (démo).', 404);
  }

  @override
  Future<ConversationMessagerie> creerConversationMessagerie({
    required String type,
    String? title,
    required List<String> participantMemberIds,
    String dureeType = 'permanent',
    int? dureeMois,
  }) async {
    await _latence();
    _requireAuth();
    if (!typesConversationMessagerie.contains(type)) {
      throw const ApiException(
        'Type de conversation non proposé en T-Msg-1 (démo).',
      );
    }
    if (type == 'directe' && participantMemberIds.length != 1) {
      throw const ApiException(
        'Une conversation directe compte exactement un autre membre (démo).',
      );
    }
    if (type != 'directe' &&
        (participantMemberIds.isEmpty || (title?.trim().isEmpty ?? true))) {
      throw const ApiException(
        'Un groupe demande un nom et au moins un membre (démo).',
      );
    }
    if (type == 'directe' && _bloques.contains(participantMemberIds.first)) {
      throw const ApiException(
        'Conversation impossible avec ce membre.',
        403,
        'forbidden',
      );
    }
    final moi = _moiMembreId();
    String nomMembre(String id) {
      for (final m in _data.membersOf(_churchId)) {
        if (m.id == id) return m.fullName;
      }
      return id;
    }

    final conversation = ConversationMessagerie(
      id: 'demo-conv-${DateTime.now().millisecondsSinceEpoch}',
      type: type,
      title: title?.trim(),
      createdAt: DateTime.now(),
      participants: [
        ParticipantConversation(memberId: moi, fullName: nomMembre(moi)),
        for (final id in participantMemberIds)
          ParticipantConversation(memberId: id, fullName: nomMembre(id)),
      ],
      monMemberId: moi,
      dureeType: dureeType,
      dateFin:
          dureeType == 'temporaire' && dureeMois != null
              ? DateTime.now().add(Duration(days: dureeMois * 30))
              : null,
    );
    _conversationsMessagerie.add(conversation);
    _messagesMessagerie[conversation.id] = [];
    return conversation;
  }

  @override
  Future<List<MessageMessagerie>> getMessagesConversation(
    String conversationId, {
    int limit = 100,
    int offset = 0,
  }) async {
    await _latence();
    _requireAuth();
    final messages = _messagesMessagerie[conversationId];
    if (messages == null) {
      throw const ApiException('Conversation introuvable (démo).', 404);
    }
    final debut = offset.clamp(0, messages.length);
    final fin = (debut + limit).clamp(0, messages.length);
    return List.unmodifiable(messages.sublist(debut, fin));
  }

  @override
  Future<MessageMessagerie> envoyerMessageConversation(
    String conversationId, {
    required String content,
  }) async {
    await _latence();
    _requireAuth();
    final messages = _messagesMessagerie[conversationId];
    if (messages == null) {
      throw const ApiException('Conversation introuvable (démo).', 404);
    }
    if (content.trim().isEmpty) {
      throw const ApiException('Message vide (démo).');
    }
    for (final c in _conversationsMessagerie) {
      if (c.id == conversationId && c.type == 'directe') {
        final autre = c.autreParticipant;
        if (autre != null && _bloques.contains(autre.memberId)) {
          throw const ApiException(
            'Message non envoyé. Cette conversation est fermée.',
            403,
            'forbidden',
          );
        }
      }
    }
    final moi =
        _data.membersOf(_churchId).isEmpty
            ? 'demo-m-001'
            : _data.membersOf(_churchId).first.id;
    final message = MessageMessagerie(
      id: 'demo-msg-${DateTime.now().millisecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: moi,
      content: content.trim(),
      createdAt: DateTime.now(),
    );
    messages.add(message);
    final index = _conversationsMessagerie.indexWhere(
      (c) => c.id == conversationId,
    );
    if (index >= 0) {
      final ancienne = _conversationsMessagerie[index];
      _conversationsMessagerie[index] = ConversationMessagerie(
        id: ancienne.id,
        type: ancienne.type,
        title: ancienne.title,
        createdAt: ancienne.createdAt,
        lastMessageAt: message.createdAt,
      );
    }
    return message;
  }

  // -- Messagerie, signalement / modération (tranche T-Msg-4) -----------
  // Mémoire seulement : les signalements, actions et recours vivent
  // dans des listes locales, sans réseau ni base.
  final List<Signalement> _signalements = [];
  final List<RecoursMessagerie> _recours = [];

  String _moiMembreId() =>
      _data.membersOf(_churchId).isEmpty
          ? 'demo-m-001'
          : _data.membersOf(_churchId).first.id;

  MessageMessagerie _messageDemo(String conversationId, String messageId) {
    final messages = _messagesMessagerie[conversationId];
    if (messages == null) {
      throw const ApiException('Conversation introuvable (démo).', 404);
    }
    for (final message in messages) {
      if (message.id == messageId) return message;
    }
    throw const ApiException('Message introuvable (démo).', 404);
  }

  void _remplacerMessageDemo(MessageMessagerie message) {
    final messages = _messagesMessagerie[message.conversationId];
    if (messages == null) return;
    final index = messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) messages[index] = message;
  }

  @override
  Future<MessageMessagerie> modifierMessageConversation(
    String conversationId,
    String messageId, {
    required String content,
  }) async {
    await _latence();
    _requireAuth();
    if (content.trim().isEmpty || content.trim().length > 5000) {
      throw const ApiException('Message invalide (démo).');
    }
    final message = _messageDemo(conversationId, messageId);
    if (message.supprime) {
      throw const ApiException('Ce message est déjà supprimé (démo).', 409);
    }
    if (message.senderId != _moiMembreId()) {
      throw const ApiException(
        'Seul l’auteur peut modifier ce message (démo).',
        403,
      );
    }
    final modifie = message.copyWith(
      content: content.trim(),
      editedAt: DateTime.now(),
    );
    _remplacerMessageDemo(modifie);
    return modifie;
  }

  @override
  Future<MessageMessagerie> supprimerMessageConversation(
    String conversationId,
    String messageId,
  ) async {
    await _latence();
    _requireAuth();
    final message = _messageDemo(conversationId, messageId);
    if (message.supprime) {
      throw const ApiException('Ce message est déjà supprimé (démo).', 409);
    }
    if (message.senderId != _moiMembreId()) {
      throw const ApiException(
        'Seul l’auteur peut supprimer ce message (démo).',
        403,
      );
    }
    final supprime = message.copyWith(
      content: 'Message supprimé',
      deletedAt: DateTime.now(),
    );
    _remplacerMessageDemo(supprime);
    return supprime;
  }

  @override
  Future<Signalement> signalerContenu({
    required String targetType,
    required String targetId,
    required String motif,
    String? description,
    String destinataire = 'local',
  }) async {
    await _latence();
    _requireAuth();
    if (!motifsSignalement.contains(motif)) {
      throw const ApiException('Motif inconnu (démo).');
    }
    if (description != null && description.length > 500) {
      throw const ApiException('Description trop longue (démo).');
    }
    Map<String, dynamic>? evidence;
    if (targetType == 'message') {
      MessageMessagerie? cible;
      for (final messages in _messagesMessagerie.values) {
        for (final message in messages) {
          if (message.id == targetId) cible = message;
        }
      }
      if (cible == null) {
        throw const ApiException('Message introuvable (démo).', 404);
      }
      evidence = {
        'target_type': 'message',
        'message_id': cible.id,
        'conversation_id': cible.conversationId,
        'content': cible.content,
        'sender_id': cible.senderId,
        'sender_nom': null,
        'type': cible.type,
        'created_at': cible.createdAt?.toIso8601String(),
      };
    } else if (targetType == 'conversation') {
      final conversation =
          _conversationsMessagerie.where((c) => c.id == targetId).firstOrNull;
      if (conversation == null) {
        throw const ApiException('Conversation introuvable (démo).', 404);
      }
      evidence = {
        'target_type': 'conversation',
        'conversation_id': conversation.id,
        'type': conversation.type,
        'title': conversation.title,
      };
    } else {
      throw const ApiException('Cible inconnue (démo).');
    }
    final route =
        motif == 'child_safety' ? 'child_safety_referent' : destinataire;
    final signalement = Signalement(
      id: 'demo-report-${DateTime.now().millisecondsSinceEpoch}',
      targetType: targetType,
      targetId: targetId,
      motif: motif,
      description: description?.trim(),
      evidence: evidence,
      routedTo: route,
      statut: 'pending',
      createdAt: DateTime.now(),
    );
    _signalements.add(signalement);
    return signalement;
  }

  @override
  Future<List<Signalement>> getSignalementsModeration({
    String? statut,
    String? motif,
  }) async {
    await _latence();
    _requireAuth();
    return _signalements
        .where((s) => (statut == null || s.statut == statut))
        .where((s) => (motif == null || s.motif == motif))
        .toList();
  }

  @override
  Future<Signalement> getSignalement(String id) async {
    await _latence();
    _requireAuth();
    for (final signalement in _signalements) {
      if (signalement.id == id) return signalement;
    }
    throw const ApiException('Signalement introuvable (démo).', 404);
  }

  void _remplacerSignalement(Signalement signalement) {
    final index = _signalements.indexWhere((s) => s.id == signalement.id);
    if (index >= 0) _signalements[index] = signalement;
  }

  @override
  Future<ModerationAction> traiterSignalement(
    String id, {
    required String action,
    int? dureeHeures,
    required String notes,
  }) async {
    await _latence();
    _requireAuth();
    if (!actionsModeration.contains(action)) {
      throw const ApiException('Action inconnue (démo).');
    }
    if (notes.trim().isEmpty) {
      throw const ApiException('Note motivée obligatoire (démo).');
    }
    final dureeRequise = action == 'sourdine' || action == 'suspendre';
    if (dureeRequise && dureeHeures == null) {
      throw const ApiException('Durée obligatoire (démo).');
    }
    if (!dureeRequise && dureeHeures != null) {
      throw const ApiException('Pas de durée pour cette action (démo).');
    }
    final signalement = await getSignalement(id);
    if (signalement.statut != 'pending' && signalement.statut != 'in_review') {
      throw const ApiException('Ce signalement est déjà traité (démo).', 409);
    }
    final moderation = ModerationAction(
      id: 'demo-action-${DateTime.now().millisecondsSinceEpoch}',
      signalementId: id,
      action: action,
      notes: notes.trim(),
      date: DateTime.now(),
    );
    _remplacerSignalement(
      Signalement(
        id: signalement.id,
        targetType: signalement.targetType,
        targetId: signalement.targetId,
        motif: signalement.motif,
        description: signalement.description,
        evidence: signalement.evidence,
        routedTo: signalement.routedTo,
        routedToChurchId: signalement.routedToChurchId,
        statut: action == 'rejeter' ? 'dismissed' : 'resolved',
        createdAt: signalement.createdAt,
        resolvedAt: DateTime.now(),
        resolutionNotes: notes.trim(),
        rapporteurNom: signalement.rapporteurNom,
        escalade: signalement.escalade,
        actions: [...signalement.actions, moderation],
        recours: signalement.recours,
      ),
    );
    return moderation;
  }

  @override
  Future<Signalement> escaladerSignalement(
    String id, {
    required String destination,
  }) async {
    await _latence();
    _requireAuth();
    if (destination != 'mother' && destination != 'child_safety_referent') {
      throw const ApiException('Destination inconnue (démo).');
    }
    final signalement = await getSignalement(id);
    if (signalement.statut != 'pending' && signalement.statut != 'in_review') {
      throw const ApiException('Ce signalement est déjà traité (démo).', 409);
    }
    final escalade = Signalement(
      id: signalement.id,
      targetType: signalement.targetType,
      targetId: signalement.targetId,
      motif: signalement.motif,
      description: signalement.description,
      evidence: signalement.evidence,
      routedTo: destination,
      routedToChurchId: destination == 'mother' ? 'demo-eglise-mere' : null,
      statut: 'escalated',
      createdAt: signalement.createdAt,
      resolvedAt: signalement.resolvedAt,
      resolutionNotes: signalement.resolutionNotes,
      rapporteurNom: signalement.rapporteurNom,
      escalade: signalement.escalade,
      actions: signalement.actions,
      recours: signalement.recours,
    );
    _remplacerSignalement(escalade);
    return escalade;
  }

  @override
  Future<List<SanctionMessagerie>> getMesSanctions() async {
    await _latence();
    _requireAuth();
    final moi = _moiMembreId();
    final sanctions = <SanctionMessagerie>[];
    for (final signalement in _signalements) {
      if (signalement.evidence?['sender_id'] != moi) continue;
      for (final action in signalement.actions) {
        if (action.action == 'rejeter') continue;
        sanctions.add(
          SanctionMessagerie(
            id: action.id,
            signalementId: signalement.id,
            action: action.action,
            notes: action.notes,
            date: action.date,
            contesterAvant: action.date?.add(
              const Duration(days: delaiRecoursJours),
            ),
            contestable: action.date != null && peutContester(action.date!),
            appelEnCours: _recours.any(
              (r) =>
                  r.signalementId == signalement.id &&
                  r.actionId == action.id &&
                  r.enCours,
            ),
          ),
        );
      }
    }
    return sanctions;
  }

  @override
  Future<void> bloquerMembre(String memberId) async {
    await _latence();
    _requireAuth();
    if (memberId == _moiMembreId()) {
      throw const ApiException(
        'Vous ne pouvez pas vous bloquer vous-même.',
        400,
        'invalid_input',
      );
    }
    _bloques.add(memberId);
  }

  @override
  Future<void> debloquerMembre(String memberId) async {
    await _latence();
    _requireAuth();
    _bloques.remove(memberId);
  }

  @override
  Future<List<UtilisateurBloque>> getUtilisateursBloques() async {
    await _latence();
    _requireAuth();
    String nomMembre(String id) {
      for (final m in _data.membersOf(_churchId)) {
        if (m.id == id) return m.fullName;
      }
      return id;
    }

    final liste = [
      for (final id in _bloques)
        UtilisateurBloque(memberId: id, fullName: nomMembre(id)),
    ]..sort((a, b) => a.fullName.compareTo(b.fullName));
    return List.unmodifiable(liste);
  }

  @override
  Future<RecoursMessagerie> contesterSanction(
    String signalementId, {
    String? moderationActionId,
    String? motif,
  }) async {
    await _latence();
    _requireAuth();
    final signalement = await getSignalement(signalementId);
    final sanctions =
        signalement.actions.where((a) => a.action != 'rejeter').toList();
    if (sanctions.isEmpty) {
      throw const ApiException('Aucune sanction à contester (démo).', 409);
    }
    final derniere = sanctions.last;
    if (derniere.date != null && !peutContester(derniere.date!)) {
      throw const ApiException('Le délai de recours est dépassé (démo).', 409);
    }
    if (_recours.any((r) => r.signalementId == signalementId && r.enCours)) {
      throw const ApiException('Un recours est déjà en cours (démo).', 409);
    }
    final recours = RecoursMessagerie(
      id: 'demo-recours-${DateTime.now().millisecondsSinceEpoch}',
      signalementId: signalementId,
      actionId: moderationActionId ?? derniere.id,
      motif: motif?.trim(),
      statut: 'pending',
      createdAt: DateTime.now(),
      repondreAvant: DateTime.now().add(
        const Duration(days: delaiReponseRecoursJours),
      ),
    );
    _recours.add(recours);
    _remplacerSignalement(
      Signalement(
        id: signalement.id,
        targetType: signalement.targetType,
        targetId: signalement.targetId,
        motif: signalement.motif,
        description: signalement.description,
        evidence: signalement.evidence,
        routedTo: signalement.routedTo,
        routedToChurchId: signalement.routedToChurchId,
        statut: 'appealed',
        createdAt: signalement.createdAt,
        resolvedAt: signalement.resolvedAt,
        resolutionNotes: signalement.resolutionNotes,
        rapporteurNom: signalement.rapporteurNom,
        escalade: signalement.escalade,
        actions: signalement.actions,
        recours: [...signalement.recours, recours],
      ),
    );
    return recours;
  }

  @override
  Future<List<RecoursMessagerie>> getRecoursSignalement(String id) async {
    await _latence();
    _requireAuth();
    return _recours.where((r) => r.signalementId == id).toList();
  }

  @override
  Future<RecoursMessagerie> traiterRecours(
    String id, {
    required String statut,
  }) async {
    await _latence();
    _requireAuth();
    if (statut != 'resolved' && statut != 'dismissed') {
      throw const ApiException('Décision inconnue (démo).');
    }
    final index = _recours.indexWhere((r) => r.id == id);
    if (index < 0) {
      throw const ApiException('Recours introuvable (démo).', 404);
    }
    final ancien = _recours[index];
    if (!ancien.enCours) {
      throw const ApiException('Ce recours est déjà traité (démo).', 409);
    }
    final traite = RecoursMessagerie(
      id: ancien.id,
      signalementId: ancien.signalementId,
      actionId: ancien.actionId,
      motif: ancien.motif,
      statut: statut,
      createdAt: ancien.createdAt,
      resolvedAt: DateTime.now(),
      repondreAvant: ancien.repondreAvant,
    );
    _recours[index] = traite;
    final signalement = await getSignalement(ancien.signalementId);
    _remplacerSignalement(
      Signalement(
        id: signalement.id,
        targetType: signalement.targetType,
        targetId: signalement.targetId,
        motif: signalement.motif,
        description: signalement.description,
        evidence: signalement.evidence,
        routedTo: signalement.routedTo,
        routedToChurchId: signalement.routedToChurchId,
        statut: statut == 'resolved' ? 'dismissed' : 'resolved',
        createdAt: signalement.createdAt,
        resolvedAt: signalement.resolvedAt,
        resolutionNotes: signalement.resolutionNotes,
        rapporteurNom: signalement.rapporteurNom,
        escalade: signalement.escalade,
        actions: signalement.actions,
        recours:
            signalement.recours.map((r) => r.id == id ? traite : r).toList(),
      ),
    );
    return traite;
  }

  /// Jetons FCM enregistrés / retirés pendant la session (tranche push
  /// FCM) : le faux service ne fait qu'enregistrer l'appel, sans réseau.
  final List<String> jetonsPushEnregistres = [];
  final List<String> jetonsPushRetires = [];

  @override
  Future<void> enregistrerJetonPush({
    required String jeton,
    required String plateforme,
  }) async {
    await _latence();
    _requireAuth();
    jetonsPushEnregistres.add(jeton);
  }

  @override
  Future<void> retirerJetonPush({required String jeton}) async {
    await _latence();
    _requireAuth();
    jetonsPushRetires.add(jeton);
  }

  // -- Témoignages (lot 3c) : en mémoire, comme le reste du faux
  // service. « Mes témoignages » renvoie tous les témoignages
  // définis (la démo ne distingue pas l'auteur), le fil seulement les
  // approuvés, la modération seulement les en attente.
  final List<Temoignage> _temoignages = [];

  /// Remplace les témoignages visibles en démo. Sert aux tests de la
  /// page Témoignages, pour figer un fil, des témoignages à modérer ou
  /// l'absence de témoignage.
  void definirTemoignages(List<Temoignage> temoignages) {
    _temoignages
      ..clear()
      ..addAll(temoignages);
  }

  String roleCentreAccueil = 'admin_eglise';
  int creationsCentreAccueil = 0;
  int majCentreAccueil = 0;
  final Set<String> _uuidCentreAccueil = {};
  final List<DemandeCentreAccueil> _centreAccueil = [
    DemandeCentreAccueil(
      id: 'ca-urgence',
      type: 'urgence_discrete',
      nom: 'Famille B.',
      source: 'accueil',
      motif: 'Enfant fatigué. Sortie discrète demandée',
      statut: 'en_attente',
      ordre: 1,
      creeLe: DateTime(2026, 12, 19, 10, 8),
    ),
    DemandeCentreAccueil(
      id: 'ca-marie',
      type: 'temoignage',
      nom: 'Marie K.',
      source: 'main_levee',
      motif: 'Guérison reçue cette semaine',
      texteTv: 'Dieu agit encore',
      valideParNom: 'Awa Koné',
      afficherNomTv: true,
      partagerContact: true,
      telephone: '07 00 00 00 01',
      statut: 'en_cours',
      ordre: 2,
      creeLe: DateTime(2026, 12, 19, 10, 4),
    ),
    DemandeCentreAccueil(
      id: 'ca-jean',
      type: 'nouvelle_personne',
      nom: 'Jean P.',
      source: 'qr_television',
      motif: 'Première visite. Venu avec un ami',
      afficherNomTv: true,
      partagerContact: true,
      telephone: '07 00 00 00 01',
      statut: 'validee',
      ordre: 3,
      visiteurId: 'visiteur-jean',
      creeLe: DateTime(2026, 12, 19, 10, 6),
    ),
    DemandeCentreAccueil(
      id: 'ca-aicha',
      type: 'temoignage',
      nom: 'Aïcha D.',
      source: 'accueil',
      motif: 'Travail retrouvé après des mois d’attente',
      statut: 'en_attente',
      ordre: 4,
      creeLe: DateTime(2026, 12, 19, 10, 9),
    ),
    DemandeCentreAccueil(
      id: 'ca-paul',
      type: 'priere',
      nom: 'Paul M.',
      source: 'main_levee',
      motif: 'Prière en privé après le culte',
      partagerContact: true,
      telephone: '07 00 00 00 02',
      statut: 'en_attente',
      ordre: 5,
      creeLe: DateTime(2026, 12, 19, 10, 11),
    ),
    DemandeCentreAccueil(
      id: 'ca-sarah',
      type: 'assistance',
      nom: 'Sarah L.',
      source: 'qr_television',
      motif: 'Besoin d’une chaise près de la sortie',
      statut: 'en_attente',
      ordre: 6,
      creeLe: DateTime(2026, 12, 19, 10, 12),
    ),
  ];

  @override
  Future<CentreAccueilData> getCentreAccueil() async {
    await _latence();
    return CentreAccueilData(
      demandes: List.unmodifiable(_centreAccueil),
      resume: {
        'en_attente':
            _centreAccueil.where((d) => d.statut == 'en_attente').length,
        'validees':
            _centreAccueil
                .where((d) => d.statut == 'validee' || d.statut == 'en_cours')
                .length,
        'nouvelles_a_saluer':
            _centreAccueil
                .where((d) => d.type == 'nouvelle_personne' && !d.saluee)
                .length,
        'urgences':
            _centreAccueil
                .where(
                  (d) =>
                      d.type == 'urgence_discrete' && d.statut == 'en_attente',
                )
                .length,
        'terminees': _centreAccueil.where((d) => d.statut == 'terminee').length,
        'temoignages_termines':
            _centreAccueil
                .where((d) => d.type == 'temoignage' && d.statut == 'terminee')
                .length,
        'nouvelles_saluees':
            _centreAccueil
                .where((d) => d.type == 'nouvelle_personne' && d.saluee)
                .length,
        'nouvelles_total':
            _centreAccueil.where((d) => d.type == 'nouvelle_personne').length,
      },
      role: roleCentreAccueil,
    );
  }

  @override
  Future<DemandeCentreAccueil> creerDemandeCentreAccueil(
    Map<String, dynamic> corps,
  ) async {
    await _latence();
    creationsCentreAccueil++;
    final uuid = corps['client_uuid']?.toString();
    if (uuid != null && _uuidCentreAccueil.contains(uuid)) {
      return _centreAccueil.last;
    }
    if (uuid != null) _uuidCentreAccueil.add(uuid);
    final demande = DemandeCentreAccueil(
      id: 'ca-${_centreAccueil.length + 1}',
      type: '${corps['type']}',
      nom: '${corps['nom']}',
      source: '${corps['source'] ?? 'accueil'}',
      motif: corps['motif']?.toString(),
      afficherNomTv:
          corps['afficher_nom_tv'] == true &&
          corps['type'] != 'assistance' &&
          corps['type'] != 'urgence_discrete' &&
          corps['type'] != 'priere',
      partagerContact: corps['partager_contact'] == true,
      telephone:
          corps['partager_contact'] == true
              ? corps['telephone']?.toString()
              : null,
      statut: 'en_attente',
      ordre: _centreAccueil.length + 1,
      creeLe: DateTime(2026, 12, 19, 10, 15),
    );
    _centreAccueil.add(demande);
    return demande;
  }

  @override
  Future<DemandeCentreAccueil> majDemandeCentreAccueil(
    String id,
    Map<String, dynamic> corps,
  ) async {
    await _latence();
    majCentreAccueil++;
    final i = _centreAccueil.indexWhere((d) => d.id == id);
    if (i < 0) throw const ApiException('Demande introuvable.', 404);
    final d = _centreAccueil[i];
    final modifie =
        corps.containsKey('nom') ||
        corps.containsKey('motif') ||
        corps.containsKey('texte_tv');
    final relance =
        modifie &&
        (d.statut == 'validee' || d.statut == 'en_cours') &&
        corps['statut'] == null;
    final maj = DemandeCentreAccueil(
      id: d.id,
      type: d.type,
      nom: '${corps['nom'] ?? d.nom}',
      source: d.source,
      motif: corps.containsKey('motif') ? corps['motif']?.toString() : d.motif,
      texteTv:
          corps.containsKey('texte_tv')
              ? corps['texte_tv']?.toString()
              : d.texteTv,
      assigneA:
          corps.containsKey('assigne_a')
              ? corps['assigne_a']?.toString()
              : d.assigneA,
      assigneNom:
          corps.containsKey('assigne_a')
              ? (corps['assigne_a'] == null ? null : 'Awa Koné')
              : d.assigneNom,
      valideParNom:
          relance
              ? null
              : corps['statut'] == 'validee'
              ? 'Awa Koné'
              : d.valideParNom,
      afficherNomTv:
          relance
              ? false
              : corps['afficher_nom_tv'] as bool? ?? d.afficherNomTv,
      partagerContact: d.partagerContact,
      telephone: d.telephone,
      statut: relance ? 'en_attente' : '${corps['statut'] ?? d.statut}',
      ordre: corps['monter'] == true && d.ordre > 1 ? d.ordre - 1 : d.ordre,
      visiteurId: d.visiteurId,
      saluee: corps['saluee'] as bool? ?? d.saluee,
      messageEnvoye: corps['message_envoye'] as bool? ?? d.messageEnvoye,
      appelFait: corps['appel_fait'] as bool? ?? d.appelFait,
      creeLe: d.creeLe,
    );
    _centreAccueil[i] = maj;
    return maj;
  }

  @override
  Future<SessionQrCentreAccueil> creerSessionQrCentreAccueil() async {
    await _latence();
    return const SessionQrCentreAccueil(
      jeton: 'jeton-exemple',
      chemin: '/?accueil=jeton-exemple',
    );
  }

  @override
  Future<String> egliseCentreAccueilPublic(String jeton) async =>
      'Temple Exemple';

  @override
  Future<void> envoyerDemandeCentreAccueilPublic(
    String jeton,
    Map<String, dynamic> corps,
  ) async {}

  final List<DemandeProjectionTablette> _projectionTablette = [
    DemandeProjectionTablette(
      id: 'pt-annonce',
      type: 'image',
      titre: 'Annonce du dîner',
      nomFichier: 'annonce.png',
      taille: 1800000,
      place: 'bas_ecran',
      statut: 'en_attente',
      envoyeurNom: 'Grâce A.',
      envoyeurRole: 'accueil_culte',
      aContenu: true,
      creeLe: DateTime(2026, 12, 19, 10, 21),
    ),
  ];
  bool _directPasteur = true;

  @override
  Future<ProjectionTabletteData> getProjectionTablette() async {
    return ProjectionTabletteData(
      demandes: List.unmodifiable(_projectionTablette),
      sessions: const [
        SessionProjectionTablette(
          id: 'pt-session',
          nom: 'Sarah M.',
          role: 'regie_culte',
          appareil: 'Tablette',
        ),
      ],
      journal: const [
        {'detail': 'Demande reçue. Annonce du dîner. Grâce A. Accueil'},
        {'detail': 'Régie ouverte. QR appairage affiché. Logiciel'},
      ],
      directPasteur: _directPasteur,
      directAutorise: _directPasteur,
      role: 'admin_eglise',
    );
  }

  @override
  Future<AppairageProjection> creerSessionProjectionTablette() async {
    await _latence();
    return const AppairageProjection(
      sessionId: 'pt-session',
      code: '482913',
      jeton: 'jeton-exemple-projection',
    );
  }

  @override
  Future<AppairageProjection> appairerProjectionTablette(
    Map<String, dynamic> corps,
  ) async {
    await _latence();
    return AppairageProjection(
      sessionId: 'pt-session',
      directAutorise: _directPasteur,
    );
  }

  @override
  Future<void> revoquerSessionProjectionTablette(String id) async {}

  @override
  Future<void> journalTelevisionIntelligente(
    Map<String, dynamic> corps,
  ) async {}

  @override
  Future<void> reglagesProjectionTablette(bool directPasteur) async {
    _directPasteur = directPasteur;
  }

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTablette(
    Map<String, dynamic> corps,
  ) async {
    await _latence();
    final demande = DemandeProjectionTablette(
      id: 'pt-${_projectionTablette.length + 1}',
      type: '${corps['type']}',
      titre: '${corps['titre']}',
      nomFichier: '${corps['nom_fichier'] ?? ''}',
      taille: (corps['taille'] as num?)?.toInt() ?? 0,
      place: '${corps['place'] ?? 'plein_ecran'}',
      statut: corps['direct'] == true ? 'projetee' : 'en_attente',
      direct: corps['direct'] == true,
      transport: '${corps['transport'] ?? 'internet'}',
      envoyeurNom: 'Sarah M.',
      envoyeurRole: 'regie_culte',
      aContenu: corps.containsKey('contenu_base64'),
      creeLe: DateTime(2026, 12, 19, 10, 25),
    );
    _projectionTablette.insert(0, demande);
    return demande;
  }

  @override
  Future<DemandeProjectionTablette> majDemandeProjectionTablette(
    String id,
    Map<String, dynamic> corps,
  ) async {
    await _latence();
    final i = _projectionTablette.indexWhere((d) => d.id == id);
    if (i < 0) throw const ApiException('Demande introuvable.', 404);
    _projectionTablette[i] = _projectionTablette[i].copie(
      statut: corps['statut']?.toString(),
      place: corps['place']?.toString(),
    );
    return _projectionTablette[i];
  }

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTabletteBinaire(
    Map<String, dynamic> corps,
    Uint8List octets, {
    void Function(double progression)? surProgression,
  }) async {
    surProgression?.call(0.5);
    final demande = await creerDemandeProjectionTablette({
      ...corps,
      'taille': octets.length,
      'contenu_base64': 'binaire',
    });
    surProgression?.call(1);
    return demande;
  }

  @override
  Future<Uint8List> contenuBinaireDemandeProjectionTablette(
    String id,
  ) async => base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
  );

  @override
  Future<Map<String, dynamic>> contenuDemandeProjectionTablette(
    String id,
  ) async => {
    'nom_fichier': 'annonce.png',
    'mime': 'image/png',
    'contenu_base64':
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
  };

  @override
  Future<TemoignagesPageData> getTemoignages() async {
    await _latence();
    _requireAuth();
    return TemoignagesPageData(
      fil: _temoignages.where((t) => t.approuve).toList(),
      miens: List.unmodifiable(_temoignages),
      moderation: _temoignages.where((t) => t.enAttente).toList(),
    );
  }

  @override
  Future<Temoignage> publierTemoignage({
    String? texte,
    Uint8List? mediaOctets,
    String? mediaNom,
    String? mediaMime,
  }) async {
    await _latence();
    _requireAuth();
    final textePropre = (texte ?? '').trim();
    if (textePropre.isEmpty && mediaOctets == null) {
      throw const ApiException('Ajoutez un texte ou un média (démo).');
    }
    if (textePropre.length > longueurMaxTexteTemoignage) {
      throw const ApiException(
        'Texte trop long : 2000 caractères au plus (démo).',
      );
    }
    final typeMedia =
        mediaOctets == null
            ? 'texte'
            : (mediaMime ?? '').startsWith('image/')
            ? 'photo'
            : (mediaMime ?? '').startsWith('video/')
            ? 'video'
            : 'audio';
    final temoignage = Temoignage(
      id: 'demo-tem-${DateTime.now().millisecondsSinceEpoch}',
      auteurNom: 'Membre EXEMPLE',
      urlMedia: mediaOctets == null ? null : '/temoignages/demo/media',
      texte: textePropre,
      typeMedia: typeMedia,
      statut: 'en_attente',
      creeLe: DateTime.now(),
    );
    _temoignages.add(temoignage);
    return temoignage;
  }

  @override
  Future<Temoignage> modererTemoignage(
    String id,
    String statut, {
    String? motifRejet,
  }) async {
    await _latence();
    _requireAuth();
    if (!statutsTemoignage.contains(statut) || statut == 'en_attente') {
      throw const ApiException('Statut de modération invalide (démo).');
    }
    final index = _temoignages.indexWhere((t) => t.id == id);
    if (index < 0) {
      throw const ApiException('Témoignage introuvable (démo).', 404);
    }
    final ancien = _temoignages[index];
    if (!ancien.enAttente) {
      throw const ApiException('Témoignage déjà modéré (démo).', 409);
    }
    final modere = Temoignage(
      id: ancien.id,
      auteurNom: ancien.auteurNom,
      urlMedia: ancien.urlMedia,
      texte: ancien.texte,
      typeMedia: ancien.typeMedia,
      statut: statut,
      creeLe: ancien.creeLe,
    );
    _temoignages[index] = modere;
    return modere;
  }

  @override
  Future<void> supprimerTemoignage(String id) async {
    await _latence();
    _requireAuth();
    final index = _temoignages.indexWhere((t) => t.id == id);
    if (index < 0) {
      throw const ApiException('Témoignage introuvable (démo).', 404);
    }
    _temoignages.removeAt(index);
  }

  @override
  String urlMediaTemoignage(Temoignage temoignage) {
    final chemin = temoignage.urlMedia;
    if (chemin == null || chemin.isEmpty) return '';
    return '$baseUrl$chemin?ticket=faux-jeton';
  }

  @override
  Future<void> confirmerPresenceCulte(String culteId) async {
    await _latence();
    _requireAuth();
  }

  @override
  Future<void> annulerPresenceCulte(String culteId) async {
    await _latence();
    _requireAuth();
  }

  /// Confirmations « Je serai présent » en démo (lot 3b) : listes
  /// figées par culte / activité, pour les tests des vues admin.
  final Map<String, RsvpListe> _rsvpCultes = {};
  final Map<String, RsvpListe> _rsvpActivites = {};

  void definirRsvpCulte(String culteId, RsvpListe liste) {
    _rsvpCultes[culteId] = liste;
  }

  void definirRsvpActivite(String activiteId, RsvpListe liste) {
    _rsvpActivites[activiteId] = liste;
  }

  @override
  Future<void> confirmerPresenceActivite(String activiteId) async {
    await _latence();
    _requireAuth();
  }

  @override
  Future<void> annulerPresenceActivite(String activiteId) async {
    await _latence();
    _requireAuth();
  }

  @override
  Future<RsvpListe> getRsvpCulte(String culteId) async {
    await _latence();
    _requireAuth();
    return _rsvpCultes[culteId] ?? const RsvpListe(total: 0, confirmes: []);
  }

  @override
  Future<RsvpListe> getRsvpActivite(String activiteId) async {
    await _latence();
    _requireAuth();
    return _rsvpActivites[activiteId] ??
        const RsvpListe(total: 0, confirmes: []);
  }

  // P3 : abonnement vierge en démo, sans ligne en base : statut Actif,
  // plan annuel, expiration à compléter, comme dans la projection.
  // Aucun code promo n'existe en démo, tout code est refusé.
  @override
  Future<Abonnement> getMonAbonnement() async {
    await _latence();
    _requireAuth();
    return Abonnement(
      estAnnexe: false,
      statut: 'actif',
      plan: 'base',
      planCode: 'base',
      montantFcfa: 200000,
      essaiJours: 30,
      lectureSeule: false,
      membresMax: 5000,
      annexesMax: 10,
      stockageOctets: 10737418240,
      plans: _reglagesPlateforme.plans,
      usage: const UsageAbonnement(
        membres: 320,
        annexes: 2,
        stockageOctets: 1073741824,
      ),
      planRecommande: 'mission',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getFacturesAbonnement() async =>
      facturesAbonnement;

  /// Commande PayPal de test, aucun paiement réel.
  Map<String, dynamic> commandePaypalTest = {
    'facture_id': 'facture-test',
    'numero': 'ABO-2026-TEST',
    'montant_fcfa': 200000,
    'devise': 'CAD',
    'montant_cad': 456.78,
    'order_id': 'ORDER-TEST',
    'approve_url': 'https://example.invalid/paypal',
  };
  Map<String, dynamic> capturePaypalTest = {'statut': 'active'};

  bool? dernierEnregistrerCarte;
  String? derniereCarteId;
  int? derniereDureePaypal;
  String? derniereFactureAbonnement;
  int appelsCommandePaypal = 0;
  String? dernierApercuToken;
  int appelsAnnulerDemande = 0;
  int appelsCapturePaypal = 0;
  int appelsSetupCartePaypal = 0;
  int appelsEnregistrerCartePaypal = 0;
  String? dernierPlanCodePaypal;
  String? dernierCodePromoPaypal;
  int? dernierPackTailleGo;
  int? dernierePackDureeAnnees;
  Map<String, dynamic> _dernieresLignesPaypal = const {};

  /// Prix abonnement de test, plan et durée, avant promo.
  int _prixAbonnementTest(String planCode, int dureeAnnees) {
    if (planCode == 'base') return tarifsAbonnement[dureeAnnees] ?? 200000;
    final plan =
        _reglagesPlateforme.plans
            .where((item) => item.code == planCode)
            .firstOrNull;
    return plan?.prixDuree(dureeAnnees) ??
        tarifsAbonnement[dureeAnnees] ??
        200000;
  }

  /// Promo de test, appliquée au seul abonnement, jamais au pack.
  int _totalPromoTest(String? codePromo, int avant) {
    if (codePromo == null || codePromo.isEmpty) return avant;
    for (final item in _codesPromo) {
      _majEtatPromoTest(item);
    }
    final promo =
        _codesPromo
            .where(
              (item) =>
                  item['code'] == codePromo.trim().toUpperCase() &&
                  item['etat'] == 'actif',
            )
            .firstOrNull;
    if (promo == null) throw const ApiException('Code promo invalide.');
    final valeur = promo['valeur'] as int;
    return promo['type_reduction'] == 'pourcentage'
        ? (avant * (1 - valeur / 100)).round()
        : (avant - valeur).clamp(0, avant);
  }

  /// Lignes pack du contrat, aucun montant reçu du client.
  /// Catalogue FCFA, exact prix annuel fois durée. Autre
  /// devise, conversion serveur de test au taux figé.
  Map<String, dynamic> _lignesPackTest(int? tailleGo, int? dureeAnnees) {
    if (tailleGo == null) {
      return const {
        'montant_pack_fcfa': 0,
        'pack_taille_go': null,
        'pack_duree_annees': null,
        'pack_prix_annuel': null,
        'pack_devise': null,
        'pack_pays': null,
      };
    }
    final pack =
        cataloguePacksTest
            .where((item) => item.tailleGo == tailleGo)
            .firstOrNull;
    if (pack == null || !pack.prixConfigure) {
      throw const ApiException('Prix à configurer par la plateforme.');
    }
    final duree = dureeAnnees ?? 1;
    final montantPack =
        pack.montantFcfaDuree(duree) ??
        ((pack.prixMontant! * duree) / 0.002283).round();
    return {
      'montant_pack_fcfa': montantPack,
      'pack_taille_go': pack.tailleGo,
      'pack_duree_annees': duree,
      'pack_prix_annuel': pack.prixMontant,
      'pack_devise': pack.prixDevise,
      'pack_pays': pack.pays,
    };
  }

  void _noterChoixPaypal({
    required int dureeAnnees,
    required String planCode,
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
  }) {
    derniereDureePaypal = dureeAnnees;
    dernierPlanCodePaypal = planCode;
    dernierCodePromoPaypal = codePromo;
    dernierPackTailleGo = packTailleGo;
    dernierePackDureeAnnees = packTailleGo == null ? null : packDureeAnnees;
  }

  @override
  Future<Map<String, dynamic>> apercuPaypalAbonnement({
    required int dureeAnnees,
    String planCode = 'base',
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
  }) async {
    _noterChoixPaypal(
      dureeAnnees: dureeAnnees,
      planCode: planCode,
      codePromo: codePromo,
      packTailleGo: packTailleGo,
      packDureeAnnees: packDureeAnnees,
    );
    final montantAbonnement = _totalPromoTest(
      codePromo,
      _prixAbonnementTest(planCode, dureeAnnees),
    );
    final lignesPack = _lignesPackTest(packTailleGo, packDureeAnnees);
    final total = montantAbonnement + (lignesPack['montant_pack_fcfa'] as int);
    _dernieresLignesPaypal = {
      'montant_abonnement_fcfa': montantAbonnement,
      ...lignesPack,
      'montant_fcfa': total,
    };
    return {
      'facture_id': null,
      'apercu_token': 'apercu-test-abonnement',
      'numero': null,
      'duree_annees': dureeAnnees,
      'plan_code': planCode,
      'code_promo': codePromo,
      ..._dernieresLignesPaypal,
      'devise': 'CAD',
      'montant_cad': (total * 0.002283 * 100).round() / 100,
      'taux_change': 0.002283,
      'taux_date': '2026-12-16',
      'taux_source': 'ExchangeRate-API',
      'statut': 'apercu',
    };
  }

  @override
  Future<Map<String, dynamic>> creerCommandePaypalAbonnement({
    required int dureeAnnees,
    String planCode = 'base',
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
    String? factureId,
    String? apercuToken,
    bool enregistrerCarte = false,
    String? carteId,
  }) async {
    appelsCommandePaypal += 1;
    dernierApercuToken = apercuToken;
    dernierEnregistrerCarte = enregistrerCarte;
    derniereCarteId = carteId;
    derniereFactureAbonnement = factureId;
    _noterChoixPaypal(
      dureeAnnees: dureeAnnees,
      planCode: planCode,
      codePromo: codePromo,
      packTailleGo: packTailleGo,
      packDureeAnnees: packDureeAnnees,
    );
    final montantAbonnement = _totalPromoTest(
      codePromo,
      _prixAbonnementTest(planCode, dureeAnnees),
    );
    final lignesPack = _lignesPackTest(packTailleGo, packDureeAnnees);
    final total = montantAbonnement + (lignesPack['montant_pack_fcfa'] as int);
    _dernieresLignesPaypal = {
      'montant_abonnement_fcfa': montantAbonnement,
      ...lignesPack,
      'montant_fcfa': total,
    };
    return {
      ...commandePaypalTest,
      'facture_id': factureId ?? commandePaypalTest['facture_id'],
      'duree_annees': dureeAnnees,
      'plan_code': planCode,
      'code_promo': codePromo,
      ..._dernieresLignesPaypal,
      'montant_cad': (total * 0.002283 * 100).round() / 100,
    };
  }

  @override
  Future<Map<String, dynamic>> annulerDemandePaypalAbonnement(
    String factureId,
  ) async {
    appelsAnnulerDemande += 1;
    facturesAbonnement = [
      for (final f in facturesAbonnement)
        if (f['id'] == factureId) {...f, 'statut': 'annulee'} else f,
    ];
    return {'id': factureId, 'statut': 'annulee', 'annulee': true};
  }

  @override
  Future<Map<String, dynamic>> capturerCommandePaypalAbonnement(
    String orderId,
  ) async {
    appelsCapturePaypal += 1;
    final tailleGo = dernierPackTailleGo;
    if (tailleGo != null && !packsAudioTestGo.contains(tailleGo)) {
      packsAudioTestGo = [...packsAudioTestGo, tailleGo];
    }
    return {...capturePaypalTest, ..._dernieresLignesPaypal};
  }

  List<Map<String, dynamic>> facturesAbonnement = [];
  List<Map<String, dynamic>> facturesPlateforme = [];
  List<Map<String, dynamic>> eglisesPlateformeTest = [];
  List<Map<String, dynamic>> supportPlateformeTest = [];
  Map<String, dynamic> visiteurPublicTest = {
    'eglise': {'nom': 'Église test', 'code': 'ESC-0001'},
    'activites': <Map<String, dynamic>>[],
    'calendrier': <Map<String, dynamic>>[],
    'enseignements': <Map<String, dynamic>>[],
  };
  Map<String, dynamic> offrirMere = {
    'est_annexe': true,
    'est_mere': false,
    'eglise_cible_nom': 'Église Mère Shalom',
    'eglise_cible_code': 'ESC-0001',
    'eglise_mere_nom': 'Église Mère Shalom',
    'eglise_mere_code': 'ESC-0001',
    'eglise_donatrice_nom': 'Temple Annexe',
    'eglise_donatrice_code': 'ESC-0002',
    'pays': 'CA',
    'devise': 'CAD',
    'statut_mere': 'actif',
    'date_expiration_mere': '2027-01-01',
    'tarifs_fcfa': {'1': 200000, '3': 540000, '10': 1600000},
    'plan_actuel': 'base',
    'plan_recommande': 'base',
    'usage': {'membres': 320, 'annexes': 2, 'stockage_octets': 1073741824},
    'plans': [
      {
        'code': 'gratuit',
        'nom': 'Gratuit',
        'membres_max': 50,
        'annexes_max': 0,
        'stockage_octets': 536870912,
        'prix_annuel_fcfa': 0,
        'publication_enseignements': false,
      },
      {
        'code': 'mission',
        'nom': 'Mission',
        'membres_max': 500,
        'annexes_max': 2,
        'stockage_octets': 2147483648,
        'prix_annuel_fcfa': 60000,
        'publication_enseignements': true,
      },
      {
        'code': 'base',
        'nom': 'Base',
        'membres_max': 5000,
        'annexes_max': 10,
        'stockage_octets': 10737418240,
        'prix_annuel_fcfa': 200000,
        'publication_enseignements': true,
      },
    ],
    'offres': [
      {
        'plan_code': 'mission',
        'duree_annees': 1,
        'montant_fcfa': 60000,
        'devise': 'CAD',
        'montant_cad': 136.98,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
      {
        'plan_code': 'mission',
        'duree_annees': 3,
        'montant_fcfa': 180000,
        'devise': 'CAD',
        'montant_cad': 410.94,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
      {
        'plan_code': 'mission',
        'duree_annees': 10,
        'montant_fcfa': 600000,
        'devise': 'CAD',
        'montant_cad': 1369.80,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
      {
        'plan_code': 'base',
        'duree_annees': 1,
        'montant_fcfa': 200000,
        'devise': 'CAD',
        'montant_cad': 456.60,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
      {
        'plan_code': 'base',
        'duree_annees': 3,
        'montant_fcfa': 540000,
        'devise': 'CAD',
        'montant_cad': 1232.82,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
      {
        'plan_code': 'base',
        'duree_annees': 10,
        'montant_fcfa': 1600000,
        'devise': 'CAD',
        'montant_cad': 3652.80,
        'taux_change': 0.002283,
        'taux_date': '2026-12-16',
        'taux_source': 'ExchangeRate-API',
      },
    ],
    'historique': <Map<String, dynamic>>[],
  };
  @override
  Future<Map<String, dynamic>> getOffrirAbonnementMere() async => {
    ...offrirMere,
    'packs':
        offrirMere['packs'] ??
        [
          for (final pack in cataloguePacksTest)
            {
              'taille_go': pack.tailleGo,
              'prix_montant': pack.prixMontant,
              'prix_devise': pack.prixDevise,
              'pays': pack.pays,
              'etat': pack.etat,
            },
        ],
  };
  String? derniereFactureOffrir;
  Map<String, dynamic> captureOffrirTest = {
    'statut': 'active',
    'recu_donateur': {
      'id': 'facture-offrir-test',
      'numero': 'DON-2026-TEST01',
      'montant_fcfa': 200000,
      'devise': 'CAD',
      'montant_devise': 456.60,
      'montant_cad': 456.60,
      'taux_change': 0.002283,
      'taux_date': '2026-12-16',
      'taux_source': 'ExchangeRate-API',
      'duree_annees': 1,
      'statut': 'payee',
      'moyen_paiement': 'paypal',
      'donateur_nom': 'Awa Koné',
      'eglise_cible_nom': 'Église Mère Shalom',
      'eglise_cible_code': 'ESC-0001',
      'eglise_donatrice_nom': 'Temple Annexe',
      'eglise_donatrice_code': 'ESC-0002',
      'created_at': '2026-12-16T10:00:00Z',
      'payee_at': '2026-12-16T10:01:00Z',
      'date_expiration_apres': '2027-12-16',
    },
    'eglise_cible_nom': 'Église Mère Shalom',
    'eglise_mere_nom': 'Église Mère Shalom',
    'activation': 'active',
  };

  Map<String, dynamic> _offreTest(int dureeAnnees, [String planCode = 'base']) {
    final offres = offrirMere['offres'] as List<dynamic>? ?? const [];
    for (final offre in offres.whereType<Map>()) {
      if (offre['duree_annees'] == dureeAnnees &&
          (offre['plan_code'] ?? 'base') == planCode) {
        return Map<String, dynamic>.from(offre);
      }
    }
    final montant = _prixAbonnementTest(planCode, dureeAnnees);
    return {
      'plan_code': planCode,
      'duree_annees': dureeAnnees,
      'montant_fcfa': montant,
      'devise': 'CAD',
      'montant_cad': (montant * 0.002283 * 100).round() / 100,
      'taux_change': 0.002283,
      'taux_date': '2026-12-16',
      'taux_source': 'ExchangeRate-API',
    };
  }

  @override
  Future<Map<String, dynamic>> apercuPaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
  }) async {
    _noterChoixPaypal(
      dureeAnnees: dureeAnnees,
      planCode: planCode,
      packTailleGo: packTailleGo,
      packDureeAnnees: packDureeAnnees,
    );
    final offre = _offreTest(dureeAnnees, planCode);
    final montantAbonnement = (offre['montant_fcfa'] as num).toInt();
    final lignesPack = _lignesPackTest(packTailleGo, packDureeAnnees);
    final total = montantAbonnement + (lignesPack['montant_pack_fcfa'] as int);
    _dernieresLignesPaypal = {
      'montant_abonnement_fcfa': montantAbonnement,
      ...lignesPack,
      'montant_fcfa': total,
    };
    return {
      'facture_id': null,
      'apercu_token': 'apercu-test-offrir',
      'numero': null,
      ...offre,
      'plan_code': planCode,
      ..._dernieresLignesPaypal,
      'montant_cad': (total * 0.002283 * 100).round() / 100,
      'eglise_cible_nom': offrirMere['eglise_cible_nom'],
      'eglise_mere_nom': offrirMere['eglise_mere_nom'],
      'est_annexe': offrirMere['est_annexe'],
    };
  }

  @override
  Future<Map<String, dynamic>> creerCommandePaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
    String? factureId,
    String? apercuToken,
    bool enregistrerCarte = false,
    String? carteId,
  }) async {
    appelsCommandePaypal += 1;
    dernierApercuToken = apercuToken;
    dernierEnregistrerCarte = enregistrerCarte;
    derniereCarteId = carteId;
    derniereFactureOffrir = factureId;
    _noterChoixPaypal(
      dureeAnnees: dureeAnnees,
      planCode: planCode,
      packTailleGo: packTailleGo,
      packDureeAnnees: packDureeAnnees,
    );
    final offre = _offreTest(dureeAnnees, planCode);
    final montantAbonnement = (offre['montant_fcfa'] as num).toInt();
    final lignesPack = _lignesPackTest(packTailleGo, packDureeAnnees);
    final total = montantAbonnement + (lignesPack['montant_pack_fcfa'] as int);
    final montantCad = (total * 0.002283 * 100).round() / 100;
    _dernieresLignesPaypal = {
      'montant_abonnement_fcfa': montantAbonnement,
      ...lignesPack,
      'montant_fcfa': total,
    };
    final recu = Map<String, dynamic>.from(
      captureOffrirTest['recu_donateur'] as Map,
    );
    captureOffrirTest = {
      ...captureOffrirTest,
      ..._dernieresLignesPaypal,
      'recu_donateur': {
        ...recu,
        ..._dernieresLignesPaypal,
        'montant_devise': montantCad,
        'montant_cad': montantCad,
        'taux_change': offre['taux_change'],
        'taux_date': offre['taux_date'],
        'taux_source': offre['taux_source'],
        'duree_annees': dureeAnnees,
        'plan_code': planCode,
        'eglise_cible_nom': offrirMere['eglise_cible_nom'],
        'eglise_donatrice_nom': offrirMere['eglise_donatrice_nom'],
      },
    };
    return {
      'order_id': 'ORDER-OFFRIR-TEST',
      'facture_id': factureId ?? 'facture-offrir-test',
      ...offre,
      'plan_code': planCode,
      ..._dernieresLignesPaypal,
      'montant_cad': montantCad,
    };
  }

  @override
  Future<Map<String, dynamic>> annulerDemandePaypalOffrir(
    String factureId,
  ) async {
    appelsAnnulerDemande += 1;
    final historique = offrirMere['historique'] as List<dynamic>? ?? const [];
    offrirMere = {
      ...offrirMere,
      'historique': [
        for (final h in historique.whereType<Map>())
          if (h['id'] == factureId)
            {...Map<String, dynamic>.from(h), 'statut': 'annulee'}
          else
            Map<String, dynamic>.from(h),
      ],
    };
    return {'id': factureId, 'statut': 'annulee', 'annulee': true};
  }

  @override
  Future<Map<String, dynamic>> capturerCommandePaypalOffrir(
    String orderId,
  ) async {
    appelsCapturePaypal += 1;
    final tailleGo = dernierPackTailleGo;
    if (tailleGo != null && !packsAudioTestGo.contains(tailleGo)) {
      packsAudioTestGo = [...packsAudioTestGo, tailleGo];
    }
    return captureOffrirTest;
  }

  List<Map<String, dynamic>> cartesPaiement = [
    {
      'id': 'carte-1',
      'prestataire': 'paypal',
      'marque': 'visa',
      'derniers_quatre': '4242',
      'exp_mois': 12,
      'exp_annee': 2030,
    },
  ];
  @override
  Future<Map<String, dynamic>> annulerAbonnement({String? motif}) async => {
    'statut': 'annule',
    'acces_jusqu_au': '2027-01-01',
    'grace_jours': 5,
    'lecture_seule_apres_grace': true,
    'donnees_gardees': true,
  };
  @override
  Future<Map<String, dynamic>> supportAbonnement({
    required String sujet,
    required String message,
  }) async {
    final demande = {
      'id': _nextId('support'),
      'sujet': sujet,
      'message': message,
      'statut': 'ouverte',
      'created_at': DateTime.now().toIso8601String(),
    };
    supportPlateformeTest.insert(0, demande);
    return {'demande': demande};
  }

  @override
  Future<List<Map<String, dynamic>>> getDemandesSupportAbonnement() async =>
      List.of(supportPlateformeTest);
  @override
  Future<List<Map<String, dynamic>>> getEglisesPlateforme() async =>
      List.of(eglisesPlateformeTest);
  @override
  Future<Map<String, dynamic>> creerEglisePlateforme({
    required String nom,
    required String ville,
    required String telephone,
    required String email,
    required String pasteurNom,
  }) async {
    final eglise = {
      'id': _nextId('eglise-plateforme'),
      'nom': nom,
      'ville': ville,
      'telephone': telephone,
      'email': email,
      'code': 'ESC-0002',
      'code_fidele': 'ESC-F-0002',
      'statut': 'active',
      'abonnement_statut': 'essai',
      'jours_restants': 30,
    };
    eglisesPlateformeTest.insert(0, eglise);
    return {'eglise': eglise};
  }

  @override
  Future<Map<String, dynamic>> modifierEglisePlateforme(
    String id, {
    String? statut,
    int? prolongerJours,
  }) async {
    for (final eglise in eglisesPlateformeTest) {
      if (eglise['id'] == id) {
        if (statut != null) eglise['statut'] = statut;
        if (prolongerJours != null) {
          eglise['jours_restants'] =
              ((eglise['jours_restants'] as num?)?.toInt() ?? 0) +
              prolongerJours;
        }
        return {'eglise': eglise};
      }
    }
    throw const ApiException('Église introuvable.');
  }

  @override
  Future<List<Map<String, dynamic>>> getSupportPlateforme() async =>
      List.of(supportPlateformeTest);
  @override
  Future<Map<String, dynamic>> repondreSupportPlateforme(
    String id,
    String reponse,
  ) async {
    for (final demande in supportPlateformeTest) {
      if (demande['id'] == id) {
        demande['reponse'] = reponse;
        demande['statut'] = 'repondue';
        demande['repondu_at'] = DateTime.now().toIso8601String();
        return {'demande': demande};
      }
    }
    throw const ApiException('Demande introuvable.');
  }

  @override
  Future<Map<String, dynamic>> getVisiteurPublic(String code) async =>
      Map<String, dynamic>.from(visiteurPublicTest);
  @override
  Future<List<Map<String, dynamic>>> rechercherEglises(String q) async {
    await _latence();
    final eglise = _data.plateau;
    final code = q.trim().toUpperCase();
    if (code.startsWith('ESC-F-') &&
        code != (eglise.codeFidele ?? '').toUpperCase()) {
      return const [];
    }
    return [
      {
        'id': eglise.id,
        'nom': eglise.name,
        'logo_url': eglise.logoUrl,
        if (code.startsWith('ESC-T-')) 'code_tutelle': code,
        'temples': [
          {
            'id': eglise.id,
            'nom': eglise.nomTemple ?? eglise.name,
            'ville': eglise.city,
            'pays': eglise.country,
            'code': eglise.code,
          },
        ],
      },
    ];
  }

  @override
  String urlAudioPublic(String code, String enseignementId) =>
      'https://exemple.test/public/eglises/$code/enseignements/$enseignementId/audio';
  @override
  Future<Map<String, dynamic>> getCartesPaiement() async => {
    'prestataire_configure': true,
    'client_id': 'client-paypal-test',
    'environnement': 'sandbox',
    'user_id_token': 'user-id-token-test',
    'items': cartesPaiement,
  };
  @override
  Future<Map<String, dynamic>> creerSetupTokenCartePaypal() async {
    appelsSetupCartePaypal += 1;
    return {'setup_token': 'SETUP-TOKEN-TEST'};
  }

  String? dernierSetupToken;
  @override
  Future<Map<String, dynamic>> enregistrerCartePaypal(String setupToken) async {
    appelsEnregistrerCartePaypal += 1;
    dernierSetupToken = setupToken;
    final carte = {
      'id': 'carte-2',
      'prestataire': 'paypal',
      'marque': 'mastercard',
      'derniers_quatre': '4444',
      'exp_mois': 11,
      'exp_annee': 2031,
    };
    cartesPaiement = [...cartesPaiement, carte];
    return {'item': carte, 'items': cartesPaiement};
  }

  @override
  Future<void> supprimerCartePaiement(String id) async {
    cartesPaiement = cartesPaiement.where((c) => c['id'] != id).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getFacturesPlateforme() async =>
      facturesPlateforme;
  final List<Map<String, dynamic>> _codesPromo = [];

  /// Copie profonde simple, listes et historique isolés.
  Map<String, dynamic> _copiePromoTest(Map<String, dynamic> promo) {
    dynamic copie(dynamic valeur) {
      if (valeur is Map) {
        return valeur.map((cle, v) => MapEntry('$cle', copie(v)));
      }
      if (valeur is List) return valeur.map(copie).toList();
      return valeur;
    }

    return promo.map((cle, valeur) => MapEntry(cle, copie(valeur)));
  }

  DateTime? _datePromoTest(Object? valeur, {bool finJour = false}) {
    final brut = '${valeur ?? ''}'.trim();
    if (brut.isEmpty) return null;
    final date = DateTime.tryParse(brut);
    if (date == null) return null;
    if (finJour && brut.length == 10) {
      return DateTime(date.year, date.month, date.day, 23, 59, 59);
    }
    return date;
  }

  String _jourPromoTest(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  DateTime _anneeSuivantePromoTest(DateTime date) {
    final dernierJour = DateTime(date.year + 1, date.month + 1, 0).day;
    return DateTime(
      date.year + 1,
      date.month,
      date.day.clamp(1, dernierJour),
      date.hour,
      date.minute,
      date.second,
    );
  }

  void _historiquePromoTest(
    Map<String, dynamic> promo,
    String action,
    String details,
  ) {
    final historique = promo['historique'];
    final liste =
        historique is List
            ? historique
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
    liste.insert(0, {
      'action': action,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'details': details,
    });
    promo['historique'] = liste;
  }

  /// État et cycle simulés, même contrat que le serveur.
  void _majEtatPromoTest(Map<String, dynamic> promo) {
    final maintenant = DateTime.now();
    var debut =
        _datePromoTest(promo['debut_at']) ??
        _datePromoTest(promo['date_debut']);
    var fin =
        _datePromoTest(promo['fin_at']) ??
        _datePromoTest(promo['date_fin'], finJour: true);
    if (debut != null && fin != null && promo['repetition_annuelle'] == true) {
      var decale = false;
      while (fin!.isBefore(maintenant)) {
        debut = _anneeSuivantePromoTest(debut!);
        fin = _anneeSuivantePromoTest(fin);
        decale = true;
      }
      if (decale) promo['utilisations_cycle'] = 0;
    }
    promo['cycle_debut'] = debut?.toUtc().toIso8601String();
    promo['cycle_fin'] = fin?.toUtc().toIso8601String();
    promo['etat'] =
        promo['archive_at'] != null
            ? 'archive'
            : promo['actif'] != true
            ? 'pause'
            : debut != null && maintenant.isBefore(debut)
            ? 'programme'
            : fin != null && maintenant.isAfter(fin)
            ? 'termine'
            : 'actif';
  }

  @override
  Future<List<Map<String, dynamic>>> getCodesPromoPlateforme() async {
    await _latence();
    _requireAuth();
    for (final promo in _codesPromo) {
      _majEtatPromoTest(promo);
    }
    return _codesPromo.map(_copiePromoTest).toList();
  }

  @override
  Future<Map<String, dynamic>> creerCodePromoPlateforme({
    required String code,
    required String typeReduction,
    required int valeur,
    required String dateFin,
    int? utilisationsMax,
    DateTime? debutAt,
    DateTime? finAt,
    List<String>? plansCibles,
    String? cibleEglises,
    List<String>? eglisesCibles,
    int? utilisationsMaxParEglise,
    bool? repetitionAnnuelle,
    bool? notificationActive,
    int? notificationAvantJours,
  }) async {
    await _latence();
    _requireAuth();
    if (typeReduction == 'pourcentage' && valeur > 100) {
      throw const ApiException('Pourcentage supérieur à 100.');
    }
    if (debutAt != null && finAt != null && !finAt.isAfter(debutAt)) {
      throw const ApiException('Fin après début obligatoire.');
    }
    final promo = <String, dynamic>{
      'id': _nextId('promo'),
      'code': code.trim().toUpperCase(),
      'type_reduction': typeReduction,
      'valeur': valeur,
      'date_debut': debutAt == null ? null : _jourPromoTest(debutAt),
      'date_fin': dateFin,
      'debut_at': debutAt?.toUtc().toIso8601String(),
      'fin_at': finAt?.toUtc().toIso8601String(),
      'actif': true,
      'archive_at': null,
      'plans_cibles': List<String>.of(plansCibles ?? const []),
      'cible_eglises': cibleEglises ?? 'toutes',
      'eglises_cibles': List<String>.of(eglisesCibles ?? const []),
      'utilisations': 0,
      'utilisations_cycle': 0,
      'utilisations_max': utilisationsMax,
      'utilisations_max_par_eglise': utilisationsMaxParEglise,
      'repetition_annuelle': repetitionAnnuelle ?? false,
      'notification_active': notificationActive ?? false,
      'notification_avant_jours': notificationAvantJours ?? 0,
      'historique': <Map<String, dynamic>>[],
    };
    _historiquePromoTest(promo, 'creation', 'Code programmé.');
    _majEtatPromoTest(promo);
    _codesPromo.insert(0, promo);
    return _copiePromoTest(promo);
  }

  @override
  Future<Map<String, dynamic>> actionCodePromoPlateforme(
    String id,
    String action,
  ) async {
    await _latence();
    _requireAuth();
    final promo = _codesPromo.where((p) => p['id'] == id).firstOrNull;
    if (promo == null) throw const ApiException('Code promo introuvable.');
    switch (action) {
      case 'pause':
        promo['actif'] = false;
        _historiquePromoTest(promo, 'pause', 'Code mis en pause.');
      case 'reprendre':
        if (promo['archive_at'] != null) {
          throw const ApiException('Code archivé, reprise impossible.');
        }
        promo['actif'] = true;
        _historiquePromoTest(promo, 'reprendre', 'Code repris.');
      case 'archiver':
        promo['actif'] = false;
        promo['archive_at'] = DateTime.now().toUtc().toIso8601String();
        _historiquePromoTest(promo, 'archiver', 'Code archivé.');
      case 'dupliquer':
        final copie = _copiePromoTest(promo);
        final base = '${promo['code']}';
        var code =
            base.length > 34 ? '${base.substring(0, 34)}-COPIE' : '$base-COPIE';
        var suffixe = 2;
        while (_codesPromo.any((p) => p['code'] == code)) {
          code = '$base-COPIE-$suffixe';
          suffixe++;
        }
        copie['id'] = _nextId('promo');
        copie['code'] = code;
        copie['actif'] = true;
        copie['archive_at'] = null;
        copie['utilisations'] = 0;
        copie['utilisations_cycle'] = 0;
        copie['historique'] = <Map<String, dynamic>>[];
        _historiquePromoTest(copie, 'dupliquer', 'Copie de $base.');
        _majEtatPromoTest(copie);
        _codesPromo.insert(0, copie);
        return _copiePromoTest(copie);
      default:
        throw const ApiException('Action code promo inconnue.');
    }
    _majEtatPromoTest(promo);
    return _copiePromoTest(promo);
  }

  @override
  Future<void> setCodePromoActif(String id, bool actif) async {
    await _latence();
    _requireAuth();
    for (final promo in _codesPromo) {
      if (promo['id'] == id) {
        promo['actif'] = actif;
        _historiquePromoTest(
          promo,
          actif ? 'reprendre' : 'pause',
          actif ? 'Code repris.' : 'Code mis en pause.',
        );
        _majEtatPromoTest(promo);
      }
    }
  }

  @override
  Future<ValidationCodePromo> validerCodePromo({
    required String code,
    required int dureeAnnees,
    String planCode = 'base',
  }) async {
    await _latence();
    _requireAuth();
    for (final item in _codesPromo) {
      _majEtatPromoTest(item);
    }
    final promo =
        _codesPromo.where((p) {
          if (p['code'] != code.trim().toUpperCase()) return false;
          if (p['etat'] != 'actif') return false;
          final plans = p['plans_cibles'];
          if (plans is List && plans.isNotEmpty && !plans.contains(planCode)) {
            return false;
          }
          final max = p['utilisations_max'];
          final cycle = (p['utilisations_cycle'] as num?)?.toInt() ?? 0;
          return max == null || cycle < (max as num).toInt();
        }).firstOrNull;
    if (promo == null) throw const ApiException('Code promo invalide.');
    final avant = _prixAbonnementTest(planCode, dureeAnnees);
    final valeur = promo['valeur'] as int;
    final apres =
        promo['type_reduction'] == 'pourcentage'
            ? (avant * (1 - valeur / 100)).round()
            : (avant - valeur).clamp(0, avant);
    return ValidationCodePromo(
      valide: true,
      code: promo['code'] as String,
      typeReduction: promo['type_reduction'] as String,
      valeur: valeur,
      totalAvant: avant,
      totalApres: apres,
    );
  }

  // P4 : demandes de rendez-vous du fidèle. La démo ne garde rien.
  @override
  Future<List<RendezVous>> getMesRendezVous() async => [];

  // E-RV1 : créneaux du pasteur, en démo. Aucun créneau pré-créé.
  final List<CreneauPasteur> _creneaux = [];

  @override
  Future<List<CreneauPasteur>> getMesCreneaux() async {
    await _latence();
    _requireAuth();
    return _creneaux.where((c) => c.actif).toList();
  }

  @override
  Future<RendezVous> demanderRendezVous({
    required String dateSouhaitee,
    String? creneau,
    required String motif,
  }) async {
    await _latence();
    _requireAuth();
    return RendezVous(
      id: 'demo-rdv-${DateTime.now().millisecondsSinceEpoch}',
      dateSouhaitee: dateSouhaitee,
      creneau: creneau,
      motif: motif,
      createdAt: DateTime.now(),
    );
  }

  // P5 : rapports à mon église mère, en démo. L'église mère n'a pas
  // d'adresse e-mail (« À compléter »), aucun rapport reçu, et
  // l'envoi enregistre le rapport en attente d'envoi par e-mail.
  @override
  Future<EgliseMereContact> getMaMere() async {
    await _latence();
    _requireAuth();
    return const EgliseMereContact(
      id: 'mere-demo',
      nom: 'Église mère',
      email: null,
    );
  }

  @override
  Future<RapportAnnexe> envoyerRapportAnnexe({
    required String type,
    String? message,
    required int membres,
    required int recettesFcfa,
    required int depensesFcfa,
    required int soldeFcfa,
  }) async {
    await _latence();
    _requireAuth();
    return RapportAnnexe(
      id: 'rapport-demo',
      type: type,
      message: message,
      membres: membres,
      recettesFcfa: recettesFcfa,
      depensesFcfa: depensesFcfa,
      soldeFcfa: soldeFcfa,
      statut: 'en_attente_envoi',
    );
  }

  @override
  Future<List<RapportAnnexe>> getRapportsRecus() async {
    await _latence();
    _requireAuth();
    return const [];
  }

  // -- Rapports de culte / d’activité (T3, maquette admin ESC) --------------
  @override
  Future<List<RapportCulteActivite>> getRapportsCulteActivite({
    String? type,
  }) async {
    await _latence();
    _requireAuth();
    final liste =
        _rapportsCulteActivite
            .where((r) => type == null || r.type == type)
            .toList();
    liste.sort(
      (a, b) => (b.createdAt ?? DateTime(1970)).compareTo(
        a.createdAt ?? DateTime(1970),
      ),
    );
    return liste;
  }

  @override
  Future<RapportCulteActivite> getRapportCulteActivite(String id) async {
    await _latence();
    _requireAuth();
    return _rapportsCulteActivite.firstWhere((r) => r.id == id);
  }

  @override
  Future<RapportCulteActivite> createRapportCulteActivite({
    required String type,
    String? culteId,
    String? activiteId,
    required String compteRendu,
    String? signataire,
  }) async {
    await _latence();
    _requireAuth();
    EvenementRapport? evenement;
    if (type == 'culte' && culteId != null) {
      final culte = _data.cultes.where((c) => c.id == culteId).firstOrNull;
      if (culte != null) {
        evenement = EvenementRapport(
          id: culte.id,
          titre: culte.titre,
          dateHeure: culte.dateHeure,
          lieu: culte.lieu,
        );
      }
    } else if (type == 'activite' && activiteId != null) {
      final activite =
          _data.activites.where((a) => a.id == activiteId).firstOrNull;
      if (activite != null) {
        evenement = EvenementRapport(
          id: activite.id,
          titre: activite.titre,
          dateHeure: activite.dateHeure,
          lieu: activite.lieu,
        );
      }
    }
    final rapport = RapportCulteActivite(
      id: _nextId('rapport-culte-activite'),
      type: type,
      culteId: culteId,
      activiteId: activiteId,
      compteRendu: compteRendu,
      signataire: signataire,
      evenement: evenement,
      chiffres: const ChiffresRapport(
        presences: null,
        confirmations: 0,
        contributionsNombre: 0,
        contributionsTotalFcfa: 0,
        contributionsNote:
            'Contributions enregistrées le jour de l’événement ; '
            'elles ne sont pas rattachées à ce culte ou à cette '
            'activité en base.',
      ),
      createdAt: DateTime.now(),
    );
    _rapportsCulteActivite.add(rapport);
    return rapport;
  }

  @override
  Future<RapportCulteActivite> updateRapportCulteActivite(
    String id, {
    String? compteRendu,
    String? signataire,
  }) async {
    await _latence();
    _requireAuth();
    final index = _rapportsCulteActivite.indexWhere((r) => r.id == id);
    final ancien = _rapportsCulteActivite[index];
    final maj = RapportCulteActivite(
      id: ancien.id,
      type: ancien.type,
      culteId: ancien.culteId,
      activiteId: ancien.activiteId,
      compteRendu: compteRendu ?? ancien.compteRendu,
      signataire: signataire ?? ancien.signataire,
      evenement: ancien.evenement,
      chiffres: ancien.chiffres,
      createdAt: ancien.createdAt,
    );
    _rapportsCulteActivite[index] = maj;
    return maj;
  }

  @override
  Future<void> deleteRapportCulteActivite(String id) async {
    await _latence();
    _requireAuth();
    _rapportsCulteActivite.removeWhere((r) => r.id == id);
  }

  // US3 : pas d'attestations dans le seed démo.
  @override
  Future<List<Attestation>> getAttestations({int? annee, String? type}) async =>
      [];

  @override
  Future<List<Attestation>> genererAttestations({required int annee}) async =>
      [];

  @override
  Future<Attestation> emettreAttestation({
    required String type,
    required String memberId,
    required String dateEvenement,
    String? lieu,
    String? officiant,
    String? conjointNom,
    String? pereNom,
    String? mereNom,
    String? parrainNom,
    String? marraineNom,
  }) async => throw UnimplementedError('Attestations non gérées en démo.');

  @override
  Future<Attestation> corrigerAttestation(
    String id, {
    required String motif,
    String? dateEvenement,
    String? lieu,
    String? officiant,
    String? conjointNom,
    String? pereNom,
    String? mereNom,
    String? parrainNom,
    String? marraineNom,
  }) async => throw UnimplementedError('Attestations non gérées en démo.');

  @override
  Future<Signature> signerAttestation(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  }) async {
    return Signature(
      id: 'demo-sig-$id',
      signataireNom: nomAffiche ?? '',
      dateSignature: DateTime.now(),
    );
  }

  @override
  Future<Signature?> getSignature({
    required String documentType,
    required String documentId,
  }) async => null;

  @override
  Future<Uint8List> telechargerAttestationPdf(String id) async =>
      throw UnimplementedError('Attestations non gérées en démo.');

  @override
  Future<MaCarte> getMaCarte() async {
    await _latence();
    _requireAuth();
    if (_role != 'membre') {
      throw const ApiException('Aucune carte liée à ce compte (démo).');
    }
    final membre = _findMember('demo-m-001')!;
    return MaCarte(member: membre, church: _church);
  }

  @override
  Future<MaCellule> getMaCellule() async {
    await _latence();
    _requireAuth();
    final membre = _findMember('demo-m-001');
    final affectations =
        membre == null
            ? const <MembreCellule>[]
            : _membreCellules.where((a) => a.memberId == membre.id).toList();
    Cellule? cellule;
    if (affectations.isNotEmpty) {
      cellule =
          _visible(
            _data.cellules,
            (e) => e.id,
          ).where((c) => c.id == affectations.first.celluleId).firstOrNull;
    }
    cellule ??=
        _visible(_data.cellules, (e) => e.id)
            .where(
              (c) =>
                  membre?.cellGroup != null &&
                  (c.nom == membre!.cellGroup ||
                      c.quartier == membre.cellGroup),
            )
            .firstOrNull;
    if (cellule == null) {
      return MaCellule(cellGroup: membre?.cellGroup);
    }
    final responsable =
        cellule.responsableMemberId == null
            ? null
            : _findMember(cellule.responsableMemberId!)?.fullName;
    return MaCellule(
      cellule: cellule,
      responsableNom: responsable,
      membres: _membreCellules.where((a) => a.celluleId == cellule!.id).length,
      cellGroup: membre?.cellGroup,
    );
  }

  // -- Églises et arborescence ----------------------------------------------

  ChurchNode _nodeOf(Church eglise) {
    final enfants =
        _data.churches
            .where((e) => e.parentChurchId == eglise.id)
            .map(_nodeOf)
            .toList();
    final membresActifs =
        _data.membersOf(eglise.id).where((m) => m.status != 'inactif').length;
    return ChurchNode(
      id: eglise.id,
      code: eglise.code,
      name: eglise.name,
      parentChurchId: eglise.parentChurchId,
      city: eglise.city,
      status: eglise.status,
      role: eglise.id == _churchId ? _role : null,
      devise: eglise.devise,
      fuseauHoraire: eglise.fuseauHoraire,
      description: eglise.description,
      membresActifs: membresActifs,
      children: enfants,
    );
  }

  @override
  Future<TreeResult> getTree() async {
    await _latence();
    _requireAuth();
    return TreeResult(
      arbre: _nodeOf(_racine()),
      demandesRattachement: List.unmodifiable(
        _visible(
          _data.rattachementsRecus
              .where((r) => r.status == 'en_attente')
              .toList(),
          (e) => e.id,
        ),
      ),
    );
  }

  /// Racine du réseau de l'église active (on remonte les mères). Avant, la
  /// racine était toujours Plateau : une nouvelle église voyait tout le
  /// réseau Grâce Divine dans son arborescence.
  Church _racine() {
    var eglise = _church;
    while (eglise.parentChurchId != null) {
      final parent = _data.churchById(eglise.parentChurchId!);
      if (parent == null) break;
      eglise = parent;
    }
    return eglise;
  }

  @override
  Future<Church> createSubChurch({
    required String name,
    required String city,
    String? phone,
    String? email,
  }) async {
    await _latence();
    _requireAuth();
    final base = city
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z]'), '')
        .padRight(3, 'X')
        .substring(0, 3);
    var code = 'GD-$base';
    var n = 2;
    while (_data.churchByCode(code) != null) {
      code = 'GD-$base$n';
      n++;
    }
    final eglise = Church(
      id: _nextId('eglise'),
      code: code,
      name: name,
      parentChurchId: _churchId,
      city: city,
      status: 'active',
      devise: 'FCFA',
      fuseauHoraire: 'Africa/Abidjan',
    );
    _data.churches.add(eglise);
    _data.membersByChurch[eglise.id] = [];
    _data.contributionsByChurch[eglise.id] = [];
    _dupliquerTypesCultes(eglise.id);
    _data.parametresByChurch[eglise.id] = EgliseParametres(
      egliseNom: name,
      egliseCode: code,
      ville: city,
      telephone: phone,
      email: email,
      devise: 'FCFA',
      fuseauHoraire: 'Africa/Abidjan',
    );
    return eglise;
  }

  // -- Rattachements et transferts -------------------------------------------

  @override
  Future<RattachementsResult> getRattachements() async {
    await _latence();
    _requireAuth();
    return RattachementsResult(
      recues: List.unmodifiable(
        _visible(_data.rattachementsRecus, (e) => e.id),
      ),
      emises: List.unmodifiable(_visible(_data.rattachementsEmis, (e) => e.id)),
    );
  }

  @override
  Future<Map<String, dynamic>> resoudreMereTutelle(String code) async {
    await _latence();
    _requireAuth();
    final parent = _data.churchByCode(code.trim().toUpperCase());
    if (parent == null) {
      throw const ApiException('Église mère introuvable.');
    }
    return {'nom': parent.name, 'ville': parent.city, 'code': parent.code};
  }

  @override
  Future<Rattachement> requestRattachement({
    String? parentCode,
    String? parentChurchId,
    String? codeTutelle,
    String? message,
  }) async {
    await _latence();
    _requireAuth();
    if (_church.parentChurchId != null) {
      throw const ApiException(
        'Cette église est déjà sous tutelle. Aucun second compte ne sera créé.',
      );
    }
    if (_data.rattachementsEmis.any((r) => r.status == 'en_attente')) {
      throw const ApiException(
        'Une demande de tutelle est déjà en attente. Aucun doublon ne sera créé.',
      );
    }
    final code = (codeTutelle ?? parentCode ?? '').trim().toUpperCase();
    final parent =
        parentChurchId != null
            ? _data.churches.where((c) => c.id == parentChurchId).firstOrNull
            : _data.churchByCode(code);
    if (parent == null) {
      throw const ApiException('Code d’église introuvable (démo).');
    }
    if (parent.id == _churchId) {
      throw const ApiException(
        'Une église ne peut pas passer sous sa propre tutelle.',
      );
    }
    if (parent.parentChurchId != null) {
      throw const ApiException(
        'Une église annexe ne peut pas avoir d’église annexe.',
      );
    }
    final demande = Rattachement(
      id: _nextId('ratt'),
      status: 'en_attente',
      egliseId: parent.id,
      egliseCode: parent.code,
      egliseNom: parent.name,
      egliseVille: parent.city,
      createdAt: DateTime.now(),
      origine: code.startsWith('ESC-T-') ? 'code_tutelle' : 'code_eglise',
      message: message,
      membres: _data.membersByChurch[_churchId]?.length ?? 0,
      contributions: _data.contributionsByChurch[_churchId]?.length ?? 0,
    );
    _data.rattachementsEmis.add(demande);
    _tag(demande.id);
    return demande;
  }

  @override
  Future<void> decideRattachement(
    String id, {
    required bool accept,
    String? motif,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.rattachementsRecus.indexWhere((r) => r.id == id);
    if (index < 0) throw const ApiException('Demande introuvable (démo).');
    final demande = _data.rattachementsRecus[index];
    if (demande.status != 'en_attente') {
      throw const ApiException('Cette demande a déjà été traitée.');
    }
    _data.rattachementsRecus[index] = demande.copyWith(
      status: accept ? 'acceptee' : 'refusee',
    );
    if (accept) {
      final eglise = _data.churchById(demande.egliseId);
      if (eglise != null && eglise.parentChurchId == null) {
        final i = _data.churches.indexOf(eglise);
        _data.churches[i] = Church(
          id: eglise.id,
          code: eglise.code,
          codeFidele: eglise.codeFidele,
          name: eglise.name,
          parentChurchId: _churchId,
          city: eglise.city,
          status: eglise.status,
          logoUrl: eglise.logoUrl,
          couleurPrincipale: eglise.couleurPrincipale,
          devise: eglise.devise,
          fuseauHoraire: eglise.fuseauHoraire,
          description: eglise.description,
          horairesCultes: eglise.horairesCultes,
          nomTemple: eglise.nomTemple,
          templeReduit: eglise.templeReduit,
          abreviation: eglise.abreviation,
          commune: eglise.commune,
          paysIso: eglise.paysIso,
          country: eglise.country,
          prefereTempleReduit: eglise.prefereTempleReduit,
          modeleFinancier: eglise.modeleFinancier,
        );
      }
    }
  }

  @override
  Future<void> annulerRattachement(String id) async {
    await _latence();
    _requireAuth();
    final index = _data.rattachementsEmis.indexWhere((r) => r.id == id);
    if (index < 0) throw const ApiException('Demande introuvable (démo).');
    final demande = _data.rattachementsEmis[index];
    if (demande.status != 'en_attente') {
      throw const ApiException('Cette demande a déjà été traitée.');
    }
    _data.rattachementsEmis[index] = demande.copyWith(status: 'annulee');
  }

  // -- Annexes et codes de tutelle (démo : listes vides) --------------------
  @override
  Future<List<Annexe>> getAnnexes({String? q}) async {
    await _latence();
    _requireAuth();
    return const [];
  }

  @override
  Future<AnnexeDetail> getAnnexeDetail(String id) async {
    await _latence();
    _requireAuth();
    throw const ApiException('Annexe introuvable (démo).');
  }

  /// Membres d'annexe en démo : page vide, aucun nominatif inventé.
  /// Les tests du détail annexe remplacent ces méthodes par un faux
  /// dédié avec ses propres données.
  @override
  Future<AnnexeMembresPage> getAnnexeMembres(
    String id, {
    String? q,
    int limit = 50,
    int offset = 0,
  }) async {
    await _latence();
    _requireAuth();
    return const AnnexeMembresPage(membres: [], total: 0);
  }

  @override
  Future<AnnexeFinances> getAnnexeFinances(
    String id, {
    int limit = 20,
    int contributionsOffset = 0,
    int depensesOffset = 0,
  }) async {
    await _latence();
    _requireAuth();
    return const AnnexeFinances(
      soldeCaisseFcfa: 0,
      entreesCaisseFcfa: 0,
      sortiesCaisseFcfa: 0,
      nombreMouvementsCaisse: 0,
      totalContributionsConfirmeesFcfa: 0,
      nombreContributionsConfirmees: 0,
      depensesPayeesFcfa: 0,
      nombreDepensesPayees: 0,
      depensesContributionsConfirmeesFcfa: 0,
      totalDepensesFcfa: 0,
      contributionsRecentes: [],
      contributionsTotal: 0,
      depensesRecentes: [],
      depensesTotal: 0,
    );
  }

  /// Codes de tutelle de la démo, avec état pour les tests du lot
  /// plateforme annexe. Génération, liste et annulation réelles.
  final List<CodeTutelle> codesTutelleTest = [];

  @override
  Future<Map<String, dynamic>> releverFonctionsTutelle(
    String annexeId,
    String memberId, {
    required String motif,
    required String mode,
    required String confirmation,
  }) async {
    _requireAuth();
    return {'releve': true, 'mode': mode, 'statut': 'active'};
  }

  @override
  Future<List<Map<String, dynamic>>> getRevocationsFonctionsAnnexe(
    String annexeId,
  ) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getMesRevocationsFonctions() async =>
      const [];

  @override
  Future<void> contesterRevocationFonctions(
    String revocationId, {
    required String motif,
  }) async {}

  @override
  Future<void> deciderContestationRevocation(
    String annexeId,
    String revocationId, {
    required String decision,
    required String motif,
    required String confirmation,
  }) async {}

  @override
  Future<List<CodeTutelle>> getCodesTutelle() async {
    await _latence();
    _requireAuth();
    return List.of(codesTutelleTest);
  }

  @override
  Future<CodeTutelle> createCodeTutelle() async {
    await _latence();
    _requireAuth();
    final numero = (codesTutelleTest.length + 1).toString().padLeft(2, '0');
    final code = CodeTutelle(
      id: _nextId('code'),
      code: 'ESC-T-DEMO$numero',
      status: 'actif',
      createdAt: DateTime.now(),
    );
    codesTutelleTest.insert(0, code);
    return code;
  }

  @override
  Future<void> annulerCodeTutelle(String id) async {
    await _latence();
    _requireAuth();
    for (var i = 0; i < codesTutelleTest.length; i++) {
      final code = codesTutelleTest[i];
      if (code.id == id) {
        codesTutelleTest[i] = CodeTutelle(
          id: code.id,
          code: code.code,
          status: 'annule',
          createdAt: code.createdAt,
        );
      }
    }
  }

  @override
  Future<NettoyageTestApercu> getNettoyageTestApercu() async {
    await _latence();
    _requireAuth();
    // La démo n'a pas de données TEST : aperçu vide.
    return const NettoyageTestApercu(elements: []);
  }

  @override
  Future<NettoyageTestResultat> executerNettoyageTest() async {
    await _latence();
    _requireAuth();
    return const NettoyageTestResultat(supprimes: []);
  }

  @override
  Future<SuppressionEgliseApercu> getSuppressionEgliseApercu({
    String? egliseId,
  }) async {
    await _latence();
    _requireAuth();
    // La démo n'a pas d'église à supprimer : aperçu vide.
    return SuppressionEgliseApercu(
      eglise: EgliseASupprimer(
        id: _church.id,
        nom: _church.name,
        code: _church.code,
      ),
      annexes: const [],
      comptes: const {},
      utilisateursSupprimes: 0,
    );
  }

  @override
  Future<SuppressionEgliseResultat> executerSuppressionEglise({
    String? egliseId,
  }) async {
    await _latence();
    _requireAuth();
    return SuppressionEgliseResultat(
      eglise: EgliseASupprimer(
        id: _church.id,
        nom: _church.name,
        code: _church.code,
      ),
      annexes: const [],
      comptes: const {},
      utilisateursSupprimes: 0,
    );
  }

  @override
  Future<SuppressionEgliseApercu> getCycleEglise() =>
      getSuppressionEgliseApercu();

  @override
  Future<Map<String, dynamic>> exporterCycleEglise() async => {
    'format': 'e-system-church-export-eglise-v1',
    'secrets_exclus': true,
    'tables': <String, dynamic>{},
  };

  @override
  Future<Map<String, dynamic>> desactiverEglise({
    required String motDePasse,
    String? code2fa,
    required String duree,
  }) async => {'ok': true, 'cycle_etat': 'desactivee', 'duree': duree};

  @override
  Future<Map<String, dynamic>> reactiverEglise({
    required String motDePasse,
    String? code2fa,
  }) async => {'ok': true, 'cycle_etat': 'active'};

  @override
  Future<Map<String, dynamic>> demanderSuppressionEglise({
    required String motDePasse,
    String? code2fa,
    required String nomExact,
    String? raison,
    required bool exportFait,
    required List<Map<String, dynamic>> annexes,
  }) async => {
    'ok': true,
    'cycle_etat': 'suppression_en_cours',
    'effective_le':
        DateTime.now().add(const Duration(days: 30)).toIso8601String(),
  };

  @override
  Future<Map<String, dynamic>> annulerSuppressionEglise({
    required String motDePasse,
    String? code2fa,
  }) async => {'ok': true, 'cycle_etat': 'active'};

  @override
  Future<Map<String, dynamic>> refuserPropositionSuppression() async => {
    'ok': true,
  };

  @override
  Future<Map<String, dynamic>> contesterSuspensionEglise(String motif) async =>
      {'ok': true, 'statut': 'contestee'};

  @override
  Future<List<Map<String, dynamic>>> getTransfertsAnnexeCycle() async =>
      const [];

  @override
  Future<Map<String, dynamic>> deciderTransfertAnnexeCycle(
    String id, {
    required bool accepter,
  }) async => {'ok': true, 'accepte': accepter};

  @override
  Future<Map<String, dynamic>> plateformeCycleEglise(
    String egliseId,
    String action, {
    required String motDePasse,
    String? code2fa,
    required String motif,
    String typeCas = 'fraude_suspectee',
    bool dangerProuve = false,
    String? nomExact,
  }) async => {'ok': true};

  @override
  Future<Map<String, dynamic>> getPlateformeSuppressionDefinitiveApercu(
    String egliseId,
  ) async => {
    'chiffres': {
      'membres': 12,
      'annexes': 1,
      'factures_legales': 2,
      'finances_fcfa': 50000,
      'admins': 2,
      'delai_grace_jours': 0,
    },
    'suppression_definitive': {
      'rattachements_plateforme': 1,
      'propre_rattachement': true,
      'destinations_rattachement': [
        {'id': 'gardee', 'nom': 'Église Gardée', 'code': 'ESC-3704'},
      ],
    },
  };

  @override
  Future<Map<String, dynamic>> supprimerDefinitivementPlateforme(
    String egliseId, {
    required String motDePasse,
    String? code2fa,
    required String codeExact,
    String? destinationRattachementId,
  }) async => {'ok': true, 'executee': true};

  @override
  Future<Map<String, dynamic>>
  reprendreCourrielsSuppressionPlateforme() async => {
    'ok': true,
    'courriel_suppression': {'statut': 'envoye', 'reprise': false},
  };

  @override
  Future<Map<String, dynamic>> getContestationSuppression(String token) async =>
      {
        'ok': true,
        'nom': 'Fausse Église',
        'code': 'ESC-4240',
        'statut': 'en_grace',
        'effective_le': '2027-01-20T00:00:00.000Z',
      };

  @override
  Future<Map<String, dynamic>> contesterSuppressionLien(
    String token,
    String motif,
  ) async => {'ok': true, 'statut': 'contestee'};

  @override
  Future<Map<String, dynamic>> plateformeDecisionContestation(
    String egliseId, {
    required String decision,
    required String motif,
  }) async => {'ok': true, 'decision': decision};

  @override
  Future<TransfertsResult> getTransferts() async {
    await _latence();
    _requireAuth();
    final list = _data.transferts;
    return TransfertsResult(
      aTraiter: list.where((t) => t.aTraiterPour(_churchId)).toList(),
      emises: list.where((t) => t.estDepartDe(_churchId)).toList(),
      recues:
          list
              .where(
                (t) =>
                    t.egliseArriveeId == _churchId && !t.estDepartDe(_churchId),
              )
              .toList(),
      historique:
          list
              .where(
                (t) =>
                    t.status != 'en_attente' &&
                    (t.estDepartDe(_churchId) ||
                        t.egliseArriveeId == _churchId),
              )
              .toList(),
    );
  }

  @override
  Future<TransfertMembre> requestTransfert({
    required String matricule,
    required String destinationCode,
    String? motif,
  }) async {
    await _latence();
    _requireAuth();
    final membre = _findMemberByMatricule(
      matricule.trim().toUpperCase(),
      churchId: _churchId,
    );
    if (membre == null) {
      throw const ApiException('Matricule introuvable dans mon église (démo).');
    }
    final destination = _data.churchByCode(
      destinationCode.trim().toUpperCase(),
    );
    if (destination == null) {
      throw const ApiException(
        'Code de l’église d’arrivée introuvable (démo).',
      );
    }
    if (destination.id == _churchId) {
      throw const ApiException(
        'L’église d’arrivée est la même que celle de départ (démo).',
      );
    }
    final transfert = TransfertMembre(
      id: _nextId('tr'),
      membreId: membre.id,
      membreNom: membre.fullName,
      ancienMatricule: membre.matricule,
      egliseDepartId: _churchId,
      egliseDepartCode: _church.code,
      egliseDepartNom: _church.name,
      egliseDepartVille: _church.city,
      egliseArriveeId: destination.id,
      egliseArriveeCode: destination.code,
      egliseArriveeNom: destination.name,
      egliseArriveeVille: destination.city,
      motif: motif,
      status: 'en_attente',
      decisionDepart: 'en_attente',
      decisionArrivee: 'en_attente',
      createdAt: DateTime.now(),
    );
    _data.transferts.add(transfert);
    _tag(transfert.id);
    return transfert;
  }

  TransfertMembre _replaceTransfert(TransfertMembre t) {
    final i = _data.transferts.indexWhere((e) => e.id == t.id);
    if (i >= 0) _data.transferts[i] = t;
    return t;
  }

  @override
  Future<void> decideTransfert(String id, {required bool accept}) async {
    await _latence();
    _requireAuth();
    final t = _data.transferts.firstWhere(
      (e) => e.id == id,
      orElse: () => throw const ApiException('Transfert introuvable (démo).'),
    );
    var decisionDepart = t.decisionDepart;
    var decisionArrivee = t.decisionArrivee;
    if (t.egliseDepartId == _churchId) {
      decisionDepart = accept ? 'accepte' : 'refuse';
    } else if (t.egliseArriveeId == _churchId) {
      decisionArrivee = accept ? 'accepte' : 'refuse';
    } else {
      throw const ApiException(
        'Ce transfert ne concerne pas mon église (démo).',
      );
    }
    var status = t.status;
    if (decisionDepart == 'refuse' || decisionArrivee == 'refuse') {
      status = 'refuse';
    } else if (decisionDepart == 'accepte' && decisionArrivee == 'accepte') {
      status = 'accepte';
    }
    final maj = TransfertMembre(
      id: t.id,
      membreId: t.membreId,
      membreNom: t.membreNom,
      ancienMatricule: t.ancienMatricule,
      nouveauMatricule: t.nouveauMatricule,
      egliseDepartId: t.egliseDepartId,
      egliseDepartCode: t.egliseDepartCode,
      egliseDepartNom: t.egliseDepartNom,
      egliseDepartVille: t.egliseDepartVille,
      egliseArriveeId: t.egliseArriveeId,
      egliseArriveeCode: t.egliseArriveeCode,
      egliseArriveeNom: t.egliseArriveeNom,
      egliseArriveeVille: t.egliseArriveeVille,
      motif: t.motif,
      status: status,
      decisionDepart: decisionDepart,
      decisionArrivee: decisionArrivee,
      createdAt: t.createdAt,
      updatedAt: DateTime.now(),
    );
    _replaceTransfert(maj);
    if (status == 'accepte') {
      // Le membre change d'église et reçoit un nouveau matricule.
      final membre = _findMember(t.membreId);
      if (membre != null) {
        final prefix = DemoSeed.matriculePrefix(t.egliseArriveeId);
        final numero = _data.membersOf(t.egliseArriveeId).length + 1;
        final nouveau = Member(
          id: membre.id,
          matricule: '$prefix-${numero.toString().padLeft(3, '0')}',
          fullName: membre.fullName,
          phone: membre.phone,
          email: membre.email,
          birthDate: membre.birthDate,
          department: membre.department,
          cellGroup: membre.cellGroup,
          status: membre.status,
          createdAt: membre.createdAt,
        );
        _data.membersOf(t.egliseDepartId).removeWhere((m) => m.id == membre.id);
        _data.membersOf(t.egliseArriveeId).add(nouveau);
        _replaceTransfert(
          TransfertMembre(
            id: maj.id,
            membreId: maj.membreId,
            membreNom: maj.membreNom,
            ancienMatricule: maj.ancienMatricule,
            nouveauMatricule: nouveau.matricule,
            egliseDepartId: maj.egliseDepartId,
            egliseDepartCode: maj.egliseDepartCode,
            egliseDepartNom: maj.egliseDepartNom,
            egliseDepartVille: maj.egliseDepartVille,
            egliseArriveeId: maj.egliseArriveeId,
            egliseArriveeCode: maj.egliseArriveeCode,
            egliseArriveeNom: maj.egliseArriveeNom,
            egliseArriveeVille: maj.egliseArriveeVille,
            motif: maj.motif,
            status: maj.status,
            decisionDepart: maj.decisionDepart,
            decisionArrivee: maj.decisionArrivee,
            createdAt: maj.createdAt,
            updatedAt: maj.updatedAt,
          ),
        );
      }
    }
  }

  @override
  Future<void> annulerTransfert(String id) async {
    await _latence();
    _requireAuth();
    final t = _data.transferts.firstWhere(
      (e) => e.id == id,
      orElse: () => throw const ApiException('Transfert introuvable (démo).'),
    );
    _replaceTransfert(
      TransfertMembre(
        id: t.id,
        membreId: t.membreId,
        membreNom: t.membreNom,
        ancienMatricule: t.ancienMatricule,
        nouveauMatricule: t.nouveauMatricule,
        egliseDepartId: t.egliseDepartId,
        egliseDepartCode: t.egliseDepartCode,
        egliseDepartNom: t.egliseDepartNom,
        egliseDepartVille: t.egliseDepartVille,
        egliseArriveeId: t.egliseArriveeId,
        egliseArriveeCode: t.egliseArriveeCode,
        egliseArriveeNom: t.egliseArriveeNom,
        egliseArriveeVille: t.egliseArriveeVille,
        motif: t.motif,
        status: 'annule',
        decisionDepart: t.decisionDepart,
        decisionArrivee: t.decisionArrivee,
        createdAt: t.createdAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // -- Membres ---------------------------------------------------------------

  @override
  @override
  Future<TransfertMembre?> getMonTransfert() async {
    await _latence();
    _requireAuth();
    final membre = _findMember('demo-m-001');
    if (membre == null) return null;
    final miens =
        _data.transferts.where((t) => t.membreId == membre.id).toList()
          ..sort((a, b) {
            final pa = a.status == 'en_attente' ? 0 : 1;
            final pb = b.status == 'en_attente' ? 0 : 1;
            if (pa != pb) return pa.compareTo(pb);
            return (b.createdAt ?? DateTime(2000)).compareTo(
              a.createdAt ?? DateTime(2000),
            );
          });
    return miens.firstOrNull;
  }

  @override
  Future<TransfertMembre> demanderMonTransfert({
    required String destinationCode,
    String? motif,
  }) async {
    final membre = _findMember('demo-m-001');
    if (membre == null) {
      throw const ApiException('Aucune fiche membre liée (démo).');
    }
    if (_data.transferts.any(
      (t) => t.membreId == membre.id && t.status == 'en_attente',
    )) {
      throw const ApiException('Une demande est déjà en attente (démo).');
    }
    return requestTransfert(
      matricule: membre.matricule,
      destinationCode: destinationCode,
      motif: motif,
    );
  }

  @override
  Future<void> annulerMonTransfert(String id) async {
    final membre = _findMember('demo-m-001');
    final transfert = _data.transferts.where((t) => t.id == id).firstOrNull;
    if (membre == null || transfert?.membreId != membre.id) {
      throw const ApiException('Demande introuvable (démo).');
    }
    await annulerTransfert(id);
  }

  @override
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  }) async {
    if (limit != null) limitesGetMembers.add(limit);
    await _latence();
    _requireAuth();
    var list = _data.membersOf(_churchId);
    if (q != null && q.trim().isNotEmpty) {
      final needle = q.trim().toLowerCase();
      list =
          list
              .where(
                (m) =>
                    m.fullName.toLowerCase().contains(needle) ||
                    m.matricule.toLowerCase().contains(needle),
              )
              .toList();
    }
    if (department != null && department.isNotEmpty) {
      list = list.where((m) => m.department == department).toList();
    }
    if (status != null && status.isNotEmpty) {
      list = list.where((m) => m.status == status).toList();
    }
    // Filtre par date de création (« AAAA-MM-JJ »), comme le serveur.
    String? dateSeule(DateTime? d) =>
        d == null
            ? null
            : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    if (createdFrom != null) {
      list =
          list
              .where(
                (m) =>
                    dateSeule(m.createdAt) != null &&
                    dateSeule(m.createdAt)!.compareTo(createdFrom) >= 0,
              )
              .toList();
    }
    if (createdTo != null) {
      list =
          list
              .where(
                (m) =>
                    dateSeule(m.createdAt) != null &&
                    dateSeule(m.createdAt)!.compareTo(createdTo) <= 0,
              )
              .toList();
    }
    final total = list.length;
    final debut = (offset ?? 0).clamp(0, total);
    final fin = limit == null ? total : (debut + limit).clamp(0, total);
    return MemberPage(
      total: total,
      membres: List.unmodifiable(list.sublist(debut, fin)),
    );
  }

  @override
  Future<Member> getMember(String id) async {
    await _latence();
    _requireAuth();
    final membre = _findMember(id);
    if (membre == null) throw const ApiException('Membre introuvable (démo).');
    return membre;
  }

  @override
  Future<Member> createMember({
    required String fullName,
    String? phone,
    String? email,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
    String? poste,
    String? cellGroup,
    String? status,
    String? dateMariage,
    String? dateConversion,
  }) async {
    await _latence();
    _requireAuth();
    final prefix = DemoSeed.matriculePrefix(_churchId);
    final numero = _data.membersOf(_churchId).length + 1;
    final membre = Member(
      id: _nextId('membre'),
      matricule: '$prefix-${numero.toString().padLeft(3, '0')}',
      fullName: fullName,
      phone: phone,
      email: email,
      birthDate: birthDate,
      anneeNaissanceVisible: anneeNaissanceVisible ?? true,
      sexe: sexe,
      department: department,
      fonction: fonction,
      poste: poste,
      cellGroup: cellGroup,
      status: status ?? 'actif',
      dateMariage: dateMariage,
      dateConversion: dateConversion,
      createdAt: DateTime.now(),
    );
    _data.membersOf(_churchId).add(membre);
    return membre;
  }

  @override
  Future<Member> updateMember(
    String id, {
    required String fullName,
    String? phone,
    String? email,
    String? birthDate,
    bool? anneeNaissanceVisible,
    String? sexe,
    String? department,
    String? fonction,
    String? poste,
    String? cellGroup,
    String? status,
    String? dateMariage,
    String? dateConversion,
  }) async {
    await _latence();
    _requireAuth();
    final list = _data.membersOf(_churchId);
    final index = list.indexWhere((m) => m.id == id);
    if (index == -1) {
      throw const ApiException('Membre introuvable (démo).');
    }
    final ancien = list[index];
    final maj = Member(
      id: ancien.id,
      matricule: ancien.matricule,
      fullName: fullName,
      phone: phone,
      email: email,
      birthDate: birthDate,
      anneeNaissanceVisible: anneeNaissanceVisible ?? true,
      sexe: sexe,
      department: department,
      fonction: fonction,
      poste: poste,
      cellGroup: cellGroup,
      status: status ?? ancien.status,
      statutRiche: ancien.statutRiche,
      dateMariage: dateMariage,
      dateConversion: dateConversion,
      photoUrl: ancien.photoUrl,
      createdAt: ancien.createdAt,
    );
    list[index] = maj;
    return maj;
  }

  @override
  Future<void> deleteMember(String id) async {
    await _latence();
    _requireAuth();
    _data.membersOf(_churchId).removeWhere((m) => m.id == id);
  }

  @override
  Future<String> televerserPhotoMembre(
    String id, {
    required Uint8List bytes,
    required String filename,
  }) async {
    await _latence();
    _requireAuth();
    return '/photos-membres/$id-demo.jpg';
  }

  @override
  Future<String> televerserMaPhoto({
    required Uint8List bytes,
    required String filename,
  }) async {
    await _latence();
    _requireAuth();
    return '/photos-membres/moi-demo.jpg';
  }

  @override
  Future<List<Anniversaire>> getAnniversaires({int jours = 30}) async {
    await _latence();
    _requireAuth();
    final maintenant = DateTime.now();
    final aujourdhui = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
    );
    final liste = <Anniversaire>[];
    for (final m in _data.membersOf(_churchId)) {
      final naissance = DateTime.tryParse(m.birthDate ?? '');
      if (naissance == null) continue;
      var prochain = DateTime(aujourdhui.year, naissance.month, naissance.day);
      if (prochain.isBefore(aujourdhui)) {
        prochain = DateTime(
          aujourdhui.year + 1,
          naissance.month,
          naissance.day,
        );
      }
      final reste = prochain.difference(aujourdhui).inDays;
      if (reste <= jours) {
        liste.add(
          Anniversaire(
            id: m.id,
            fullName: m.fullName,
            matricule: m.matricule,
            birthDate: m.birthDate!,
            prochain: prochain,
            joursRestants: reste,
          ),
        );
      }
    }
    liste.sort((a, b) => a.joursRestants.compareTo(b.joursRestants));
    return liste;
  }

  @override
  Future<Frequentation> getFrequentation(String memberId) async {
    await _latence();
    _requireAuth();
    final cultes = {for (final c in _data.cultes) c.id: c};
    final evenements = {for (final e in _data.evenements) e.id: e};
    final items =
        _data.presences.where((p) => p.memberId == memberId).map((p) {
            final culte = p.culteId == null ? null : cultes[p.culteId];
            final evenement = p.eventId == null ? null : evenements[p.eventId];
            final dateEvenement =
                culte?.date ??
                (evenement == null
                    ? null
                    : DateTime.tryParse(evenement.dateDebut)) ??
                p.pointeAt;
            return FrequentationItem(
              id: p.id,
              statut: p.statut,
              mode: p.mode,
              pointeAt: p.pointeAt,
              titre: culte?.titre ?? evenement?.titre,
              dateEvenement: dateEvenement,
              type: p.culteId != null ? 'culte' : 'evenement',
            );
          }).toList()
          ..sort(
            (a, b) => (b.dateEvenement ?? DateTime(1900)).compareTo(
              a.dateEvenement ?? DateTime(1900),
            ),
          );
    return Frequentation(
      total: items.length,
      presents: items.where((i) => i.statut == 'present').length,
      items: items,
    );
  }

  // -- Import des fidèles (tranche A, non géré en démo) -----------------------
  @override
  Future<Uint8List> telechargerModeleImport() async =>
      throw UnimplementedError('Import non géré en démo.');

  @override
  Future<Map<String, dynamic>> apercuImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => throw UnimplementedError('Import non géré en démo.');

  @override
  Future<Map<String, dynamic>> confirmerImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => throw UnimplementedError('Import non géré en démo.');

  @override
  Future<List<Map<String, dynamic>>> historiqueImports() async =>
      throw UnimplementedError('Import non géré en démo.');

  @override
  Future<Map<String, dynamic>> typesImportGeneral() async =>
      throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Uint8List> telechargerModeleImportGeneral(String type) async =>
      throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<List<Map<String, dynamic>>> historiqueImportsGeneraux() async =>
      throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> annulerImportGeneral(String importId) async =>
      throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<List<Map<String, dynamic>>> annexesImportEnAttente() async =>
      throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> apercuImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> confirmerImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  }) async => throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> validerAnnexeImport(
    String annexeId,
    String decision,
  ) async => throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> apercuRecuImport(
    Map<String, dynamic> champs,
  ) async => throw UnimplementedError('Import général non géré en démo.');

  @override
  Future<Map<String, dynamic>> confirmerRecuImport(
    Map<String, dynamic> champs,
  ) async => throw UnimplementedError('Import général non géré en démo.');

  // -- Personnel et paie -----------------------------------------------------
  // Données fictives tests seulement. Pasteur inclus,
  // prestataire et bénévole distincts, fonction avant contrat.
  final List<Map<String, dynamic>> _personnelTest = [
    {
      'id': 'pers-pasteur',
      'nom': 'Pasteur Exemple',
      'fonction': 'Pasteur',
      'statut_contrat': 'employe',
      'pays': 'Côte d’Ivoire',
      'actif': true,
      'contrat_actif_id': 'contrat-pasteur',
      'contrat_salaire_brut_fcfa': 250000,
      'contrat_devise': 'FCFA',
    },
    {
      'id': 'pers-prestataire',
      'nom': 'Prestataire Exemple',
      'fonction': 'Comptable externe',
      'statut_contrat': 'prestataire',
      'pays': 'Côte d’Ivoire',
      'actif': true,
      'contrat_actif_id': 'contrat-prestataire',
      'contrat_salaire_brut_fcfa': 80000,
      'contrat_devise': 'FCFA',
    },
    {
      'id': 'pers-benevole',
      'nom': 'Bénévole Exemple',
      'fonction': 'Accueil',
      'statut_contrat': 'benevole',
      'actif': true,
      'contrat_actif_id': null,
    },
  ];
  final List<Map<String, dynamic>> _paiesTest = [];
  final List<Map<String, dynamic>> _declarationsTest = [];
  final List<Map<String, dynamic>> _congesTest = [];
  final List<Map<String, dynamic>> _documentsPersonnelTest = [];
  final List<Map<String, dynamic>> _reglesPaysTest = [];
  final List<Map<String, dynamic>> _accesPersonnelTest = [];

  Map<String, dynamic> _copieMap(Map<String, dynamic> m) =>
      Map<String, dynamic>.from(m);

  @override
  Future<Map<String, dynamic>> resumePersonnel({String? periode}) async => {
    'periode': periode,
    'effectif': _personnelTest.where((p) => p['actif'] == true).length,
    'masse_nette_fcfa': _paiesTest.fold<int>(
      0,
      (total, p) => total + ((p['net_a_payer_fcfa'] as num?)?.toInt() ?? 0),
    ),
    'a_payer_fcfa': _paiesTest
        .where((p) => p['statut'] != 'payee' && p['statut'] != 'annulee')
        .fold<int>(
          0,
          (total, p) => total + ((p['net_a_payer_fcfa'] as num?)?.toInt() ?? 0),
        ),
    'paies_payees': _paiesTest.where((p) => p['statut'] == 'payee').length,
    'declarations_a_preparer':
        _declarationsTest.where((d) => d['statut'] == 'a_preparer').length,
  };

  @override
  Future<List<Map<String, dynamic>>> listePersonnel({
    String? q,
    String? statut,
  }) async {
    final recherche = (q ?? '').trim().toLowerCase();
    return [
      for (final p in _personnelTest)
        if ((statut == null || p['statut_contrat'] == statut) &&
            (recherche.isEmpty ||
                '${p['nom']} ${p['fonction']}'.toLowerCase().contains(
                  recherche,
                )))
          _copieMap(p),
    ];
  }

  @override
  Future<Map<String, dynamic>> creerPersonnel(
    Map<String, dynamic> champs,
  ) async {
    final personnel = <String, dynamic>{
      'id': _nextId('personnel'),
      'actif': true,
      'contrat_actif_id': null,
      ...champs,
    };
    _personnelTest.add(personnel);
    return _copieMap(personnel);
  }

  @override
  Future<Map<String, dynamic>> detailPersonnel(String id) async {
    final personnel = _personnelTest.firstWhere(
      (p) => p['id'] == id,
      orElse: () => throw const ApiException('Personnel introuvable (démo).'),
    );
    return {
      ..._copieMap(personnel),
      'contrats': [
        if (personnel['contrat_actif_id'] != null)
          {
            'id': personnel['contrat_actif_id'],
            'type_contrat': 'cdi',
            'statut': 'actif',
            'salaire_brut_fcfa': personnel['contrat_salaire_brut_fcfa'] ?? 0,
            'devise': personnel['contrat_devise'] ?? 'FCFA',
            'date_debut': '2026-01-01',
            'date_fin': null,
            'periodicite': 'mensuelle',
            'avantages': <Map<String, dynamic>>[],
            'retenues': <Map<String, dynamic>>[],
          },
      ],
      'paies': [
        for (final paie in _paiesTest)
          if (paie['personnel_id'] == id) _copieMap(paie),
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> corrigerPersonnel(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final personnel = _personnelTest.firstWhere((p) => p['id'] == id);
    personnel.addAll(champs);
    return _copieMap(personnel);
  }

  @override
  Future<Map<String, dynamic>> creerContratPersonnel(
    String personnelId,
    Map<String, dynamic> champs,
  ) async {
    final contrat = <String, dynamic>{
      'id': _nextId('contrat'),
      'personnel_id': personnelId,
      'statut': 'actif',
      ...champs,
    };
    final personnel = _personnelTest.firstWhere((p) => p['id'] == personnelId);
    personnel['contrat_actif_id'] = contrat['id'];
    personnel['contrat_salaire_brut_fcfa'] = champs['salaire_brut_fcfa'] ?? 0;
    personnel['contrat_devise'] = champs['devise'] ?? 'FCFA';
    return contrat;
  }

  @override
  Future<Map<String, dynamic>> corrigerContratPersonnel(
    String contratId,
    Map<String, dynamic> champs,
  ) async => {'id': contratId, ...champs};

  @override
  Future<List<Map<String, dynamic>>> listePaiesPersonnel({
    String? periode,
  }) async => [
    for (final p in _paiesTest)
      if (periode == null || p['periode'] == periode) _copieMap(p),
  ];

  @override
  Future<Map<String, dynamic>> genererPaiesPersonnel(String periode) async {
    var creees = 0;
    for (final personnel in _personnelTest) {
      if (personnel['contrat_actif_id'] == null) continue;
      final existe = _paiesTest.any(
        (p) => p['personnel_id'] == personnel['id'] && p['periode'] == periode,
      );
      if (existe) continue;
      final brut =
          (personnel['contrat_salaire_brut_fcfa'] as num?)?.toInt() ?? 0;
      _paiesTest.add({
        'id': _nextId('paie'),
        'personnel_id': personnel['id'],
        'personnel_nom': personnel['nom'],
        'periode': periode,
        'salaire_brut_fcfa': brut,
        'total_avantages_fcfa': 0,
        'total_retenues_fcfa': 0,
        'net_a_payer_fcfa': brut,
        'devise': personnel['contrat_devise'] ?? 'FCFA',
        'statut': 'brouillon',
        'bulletin_numero': null,
      });
      creees++;
    }
    return {'creees': creees, 'periode': periode};
  }

  @override
  Future<Map<String, dynamic>> corrigerPaiePersonnel(
    String paieId,
    Map<String, dynamic> champs,
  ) async {
    final paie = _paiesTest.firstWhere((p) => p['id'] == paieId);
    paie.addAll(champs);
    return _copieMap(paie);
  }

  @override
  Future<Map<String, dynamic>> validerPaiePersonnel(String paieId) =>
      corrigerPaiePersonnel(paieId, {'statut': 'validee'});

  @override
  Future<Map<String, dynamic>> annulerPaiePersonnel(String paieId) =>
      corrigerPaiePersonnel(paieId, {'statut': 'annulee'});

  @override
  Future<Map<String, dynamic>> payerPaiePersonnel(
    String paieId, {
    required String modePaiement,
    String? datePaiement,
  }) => corrigerPaiePersonnel(paieId, {
    'statut': 'payee',
    'mode_paiement': modePaiement,
    'date_paiement': datePaiement,
    'bulletin_numero': 'BUL-$paieId',
  });

  @override
  Future<List<Map<String, dynamic>>> mesBulletinsPersonnel() async => [
    for (final p in _paiesTest)
      if (p['statut'] == 'payee') _copieMap(p),
  ];

  @override
  Future<Uint8List> telechargerBulletinPaie(String paieId) async =>
      Uint8List.fromList('%PDF-1.4\n% bulletin fictif test\n'.codeUnits);

  @override
  Future<List<Map<String, dynamic>>> listeDeclarationsPersonnel({
    String? annee,
  }) async => [
    for (final d in _declarationsTest)
      if (annee == null || '${d['periode']}'.startsWith(annee)) _copieMap(d),
  ];

  @override
  Future<Map<String, dynamic>> creerDeclarationPersonnel(
    Map<String, dynamic> champs,
  ) async {
    final declaration = <String, dynamic>{
      'id': _nextId('declaration'),
      'statut': 'a_preparer',
      ...champs,
    };
    _declarationsTest.add(declaration);
    return _copieMap(declaration);
  }

  @override
  Future<Map<String, dynamic>> corrigerDeclarationPersonnel(
    String declarationId,
    Map<String, dynamic> champs,
  ) async {
    final declaration = _declarationsTest.firstWhere(
      (d) => d['id'] == declarationId,
    );
    declaration.addAll(champs);
    return _copieMap(declaration);
  }

  @override
  Future<Map<String, dynamic>> accesPersonnel() async => {
    'mon_niveau': 'gestion',
    'peut_gerer_acces': true,
    'acces': [for (final a in _accesPersonnelTest) _copieMap(a)],
    'candidats': <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> attribuerAccesPersonnel(
    Map<String, dynamic> champs,
  ) async {
    final acces = <String, dynamic>{'id': _nextId('acces'), ...champs};
    _accesPersonnelTest.add(acces);
    return _copieMap(acces);
  }

  @override
  Future<Map<String, dynamic>> revoquerAccesPersonnel(String accesId) async {
    _accesPersonnelTest.removeWhere((a) => a['id'] == accesId);
    return {'id': accesId, 'revoque': true};
  }

  @override
  Future<List<Map<String, dynamic>>> listeCongesPersonnel({
    String? annee,
  }) async => [
    for (final c in _congesTest)
      if (annee == null || '${c['date_debut']}'.startsWith(annee)) _copieMap(c),
  ];

  @override
  Future<Map<String, dynamic>> creerCongePersonnel(
    Map<String, dynamic> champs,
  ) async {
    final conge = <String, dynamic>{
      'id': _nextId('conge'),
      'statut': 'demande',
      ...champs,
    };
    _congesTest.add(conge);
    return _copieMap(conge);
  }

  @override
  Future<Map<String, dynamic>> statutCongePersonnel(
    String congeId,
    String statut,
  ) async {
    final conge = _congesTest.firstWhere((c) => c['id'] == congeId);
    conge['statut'] = statut;
    return _copieMap(conge);
  }

  @override
  Future<List<Map<String, dynamic>>> listeDocumentsPersonnel({
    bool? archives,
  }) async => [
    for (final d in _documentsPersonnelTest)
      if (archives == null || d['archive'] == archives) _copieMap(d),
  ];

  @override
  Future<Map<String, dynamic>> creerDocumentPersonnel(
    Map<String, dynamic> champs,
  ) async {
    final document = <String, dynamic>{
      'id': _nextId('document-personnel'),
      'archive': false,
      ...champs,
    };
    _documentsPersonnelTest.add(document);
    return _copieMap(document);
  }

  @override
  Future<Map<String, dynamic>> archivageDocumentPersonnel(
    String documentId,
    bool archive,
  ) async {
    final document = _documentsPersonnelTest.firstWhere(
      (d) => d['id'] == documentId,
    );
    document['archive'] = archive;
    return _copieMap(document);
  }

  @override
  Future<List<Map<String, dynamic>>> listeReglesPaysPersonnel() async => [
    for (final r in _reglesPaysTest) _copieMap(r),
  ];

  @override
  Future<Map<String, dynamic>> creerReglePaysPersonnel(
    Map<String, dynamic> champs,
  ) async {
    final regle = <String, dynamic>{'id': _nextId('regle-pays'), ...champs};
    _reglesPaysTest.add(regle);
    return _copieMap(regle);
  }

  @override
  Future<Map<String, dynamic>> corrigerReglePaysPersonnel(
    String regleId,
    Map<String, dynamic> champs,
  ) async {
    final regle = _reglesPaysTest.firstWhere((r) => r['id'] == regleId);
    regle.addAll(champs);
    return _copieMap(regle);
  }

  @override
  Future<Map<String, dynamic>> rapportAnnuelPersonnel({String? annee}) async =>
      {
        'annee': annee,
        'effectif': _personnelTest.length,
        'masse_nette_fcfa': _paiesTest.fold<int>(
          0,
          (total, p) => total + ((p['net_a_payer_fcfa'] as num?)?.toInt() ?? 0),
        ),
        'paies': _paiesTest.length,
        'declarations': _declarationsTest.length,
        'conges': _congesTest.length,
      };

  @override
  Future<Uint8List> telechargerRapportAnnuelPersonnel(String annee) async =>
      Uint8List.fromList('%PDF-1.4\n% rapport fictif test $annee\n'.codeUnits);

  // -- Membres (complément) --------------------------------------------------

  @override
  Future<List<Famille>> getFamilles() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.familles, (e) => e.id));
  }

  @override
  Future<Famille> createFamille({
    required String nom,
    String? chefFamilleId,
    String? adresse,
    String? telephone,
  }) async {
    await _latence();
    _requireAuth();
    final famille = Famille(
      id: _nextId('famille'),
      nom: nom,
      chefFamilleId: chefFamilleId,
      adresse: adresse,
      telephone: telephone,
      createdAt: DateTime.now(),
    );
    _data.familles.add(famille);
    _tag(famille.id);
    return famille;
  }

  @override
  Future<void> deleteFamille(String id) async {
    await _latence();
    _requireAuth();
    _data.familles.removeWhere((f) => f.id == id);
  }

  @override
  Future<Famille> updateFamille(
    String id, {
    required String nom,
    String? chefFamilleId,
    bool effacerChef = false,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.familles.indexWhere((e) => e.id == id);
    if (index == -1) throw const ApiException('Famille introuvable (démo).');
    final ancien = _data.familles[index];
    final maj = Famille(
      id: ancien.id,
      nom: nom,
      chefFamilleId: effacerChef ? null : chefFamilleId ?? ancien.chefFamilleId,
      adresse: ancien.adresse,
      telephone: ancien.telephone,
      createdAt: ancien.createdAt,
    );
    _data.familles[index] = maj;
    return maj;
  }

  @override
  Future<List<MembreStatut>> getMembreStatuts(String memberId) async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _visible(
        _data.statuts.where((s) => s.memberId == memberId).toList(),
        (e) => e.id,
      ),
    );
  }

  @override
  Future<MembreStatut> changerStatutMembre(
    String memberId, {
    required String statut,
    String? motif,
  }) async {
    await _latence();
    _requireAuth();
    final membre = _findMember(memberId);
    if (membre == null) throw const ApiException('Membre introuvable (démo).');
    final entree = MembreStatut(
      id: _nextId('statut'),
      memberId: memberId,
      statut: statut,
      ancienStatut: membre.status,
      motif: motif,
      createdAt: DateTime.now(),
    );
    _data.statuts.add(entree);
    _tag(entree.id);
    // Statut riche -> statut simple, comme le serveur : suspendu, parti et
    // ancien deviennent « inactif », le détail reste dans statutRiche.
    final nouveauStatut =
        statut == 'nouveau_converti'
            ? 'nouveau_converti'
            : (statut == 'suspendu' || statut == 'parti' || statut == 'ancien')
            ? 'inactif'
            : 'actif';
    final maj = Member(
      id: membre.id,
      matricule: membre.matricule,
      fullName: membre.fullName,
      phone: membre.phone,
      email: membre.email,
      birthDate: membre.birthDate,
      sexe: membre.sexe,
      department: membre.department,
      fonction: membre.fonction,
      poste: membre.poste,
      cellGroup: membre.cellGroup,
      status: nouveauStatut,
      statutRiche: statut,
      dateMariage: membre.dateMariage,
      dateConversion: membre.dateConversion,
      photoUrl: membre.photoUrl,
      createdAt: membre.createdAt,
    );
    for (final list in _data.membersByChurch.values) {
      final i = list.indexWhere((m) => m.id == memberId);
      if (i >= 0) list[i] = maj;
    }
    return entree;
  }

  @override
  Future<List<Bapteme>> getBaptemes({String? memberId}) async {
    await _latence();
    _requireAuth();
    var list = _data.baptemes;
    list = _visible(list, (e) => e.id);
    if (memberId != null) {
      list = list.where((b) => b.memberId == memberId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Bapteme> createBapteme({
    required String memberId,
    required String dateBapteme,
    String? lieu,
    String? pasteur,
    String? certificatNumero,
  }) async {
    await _latence();
    _requireAuth();
    if (_findMember(memberId) == null) {
      throw const ApiException('Membre introuvable (démo).');
    }
    final bapteme = Bapteme(
      id: _nextId('bapteme'),
      memberId: memberId,
      dateBapteme: dateBapteme,
      lieu: lieu,
      pasteur: pasteur,
      certificatNumero: certificatNumero,
      createdAt: DateTime.now(),
    );
    _data.baptemes.add(bapteme);
    _tag(bapteme.id);
    return bapteme;
  }

  @override
  Future<List<LienParentEnfant>> getLiensParentEnfant({
    String? enfantMemberId,
    String? parentMemberId,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.liens;
    list = _visible(list, (e) => e.id);
    if (enfantMemberId != null) {
      list = list.where((l) => l.enfantMemberId == enfantMemberId).toList();
    }
    if (parentMemberId != null) {
      list = list.where((l) => l.parentMemberId == parentMemberId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<LienParentEnfant> createLienParentEnfant({
    required String parentMemberId,
    required String enfantMemberId,
    required String lien,
  }) async {
    await _latence();
    _requireAuth();
    final item = LienParentEnfant(
      id: _nextId('lien'),
      parentMemberId: parentMemberId,
      enfantMemberId: enfantMemberId,
      lien: lien,
      statut: 'en_attente',
      createdAt: DateTime.now(),
    );
    _data.liens.add(item);
    _tag(item.id);
    return item;
  }

  @override
  Future<List<Departement>> getDepartements() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.departements, (e) => e.id));
  }

  @override
  Future<Departement> createDepartement({
    required String nom,
    String? description,
    String? responsableMemberId,
  }) async {
    await _latence();
    _requireAuth();
    final departement = Departement(
      id: _nextId('departement'),
      nom: nom,
      description: description,
      responsableMemberId: responsableMemberId,
      createdAt: DateTime.now(),
    );
    _data.departements.add(departement);
    _tag(departement.id);
    return departement;
  }

  @override
  Future<void> deleteDepartement(String id) async {
    await _latence();
    _requireAuth();
    _data.departements.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<Departement> updateDepartement(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
    bool? archive,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.departements.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw const ApiException('Département introuvable (démo).');
    }
    final ancien = _data.departements[index];
    final maj = Departement(
      id: ancien.id,
      nom: nom,
      description: ancien.description,
      responsableMemberId:
          effacerResponsable
              ? null
              : responsableMemberId ?? ancien.responsableMemberId,
      archive: archive ?? ancien.archive,
      createdAt: ancien.createdAt,
    );
    _data.departements[index] = maj;
    return maj;
  }

  @override
  Future<List<Fonction>> getFonctions() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_data.fonctions);
  }

  @override
  Future<Fonction> createFonction({required String nom}) async {
    await _latence();
    _requireAuth();
    final fonction = Fonction(id: _nextId('fonction'), nom: nom);
    _data.fonctions.add(fonction);
    return fonction;
  }

  @override
  Future<Fonction> updateFonction(String id, {required String nom}) async {
    await _latence();
    _requireAuth();
    final index = _data.fonctions.indexWhere((e) => e.id == id);
    if (index == -1) throw const ApiException('Fonction introuvable (démo).');
    final maj = Fonction(id: id, nom: nom);
    _data.fonctions[index] = maj;
    return maj;
  }

  @override
  Future<void> deleteFonction(String id) async {
    await _latence();
    _requireAuth();
    _data.fonctions.removeWhere((e) => e.id == id);
  }

  @override
  Future<List<Poste>> getPostes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_data.postesOrganisation);
  }

  @override
  Future<Poste> createPoste({required String nom}) async {
    await _latence();
    _requireAuth();
    final poste = Poste(id: _nextId('poste'), nom: nom);
    _data.postesOrganisation.add(poste);
    return poste;
  }

  @override
  Future<Poste> updatePoste(String id, {required String nom}) async {
    await _latence();
    _requireAuth();
    final index = _data.postesOrganisation.indexWhere((e) => e.id == id);
    if (index == -1) throw const ApiException('Poste introuvable (démo).');
    final maj = Poste(id: id, nom: nom);
    _data.postesOrganisation[index] = maj;
    return maj;
  }

  @override
  Future<void> deletePoste(String id) async {
    await _latence();
    _requireAuth();
    _data.postesOrganisation.removeWhere((e) => e.id == id);
  }

  @override
  Future<List<Cellule>> getCellules() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.cellules, (e) => e.id));
  }

  @override
  Future<Cellule> createCellule({
    required String nom,
    String? quartier,
    String? responsableMemberId,
    String? jourReunion,
    String? heureReunion,
  }) async {
    await _latence();
    _requireAuth();
    final cellule = Cellule(
      id: _nextId('cellule'),
      nom: nom,
      quartier: quartier,
      responsableMemberId: responsableMemberId,
      jourReunion: jourReunion,
      heureReunion: heureReunion,
      createdAt: DateTime.now(),
    );
    _data.cellules.add(cellule);
    _tag(cellule.id);
    return cellule;
  }

  @override
  Future<void> deleteCellule(String id) async {
    await _latence();
    _requireAuth();
    _data.cellules.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<Cellule> updateCellule(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.cellules.indexWhere((e) => e.id == id);
    if (index == -1) throw const ApiException('Cellule introuvable (démo).');
    final ancien = _data.cellules[index];
    final maj = Cellule(
      id: ancien.id,
      nom: nom,
      quartier: ancien.quartier,
      responsableMemberId:
          effacerResponsable
              ? null
              : responsableMemberId ?? ancien.responsableMemberId,
      jourReunion: ancien.jourReunion,
      heureReunion: ancien.heureReunion,
      createdAt: ancien.createdAt,
    );
    _data.cellules[index] = maj;
    return maj;
  }

  @override
  Future<List<MembreDepartement>> getMembreDepartements({
    String? memberId,
    String? departementId,
  }) async {
    await _latence();
    _requireAuth();
    final idsEglise = _data.membersOf(_churchId).map((m) => m.id).toSet();
    return List.unmodifiable(
      _membreDepartements.where(
        (a) =>
            idsEglise.contains(a.memberId) &&
            (memberId == null || a.memberId == memberId) &&
            (departementId == null || a.departementId == departementId),
      ),
    );
  }

  @override
  Future<MembreDepartement> ajouterMembreDepartement({
    required String memberId,
    required String departementId,
  }) async {
    await _latence();
    _requireAuth();
    final affectation = MembreDepartement(
      id: _nextId('membre-departement'),
      memberId: memberId,
      departementId: departementId,
    );
    _membreDepartements.add(affectation);
    return affectation;
  }

  @override
  Future<void> retirerMembreDepartement(String id) async {
    await _latence();
    _requireAuth();
    _membreDepartements.removeWhere((a) => a.id == id);
  }

  @override
  Future<List<MembreCellule>> getMembreCellules({
    String? memberId,
    String? celluleId,
  }) async {
    await _latence();
    _requireAuth();
    final idsEglise = _data.membersOf(_churchId).map((m) => m.id).toSet();
    return List.unmodifiable(
      _membreCellules.where(
        (a) =>
            idsEglise.contains(a.memberId) &&
            (memberId == null || a.memberId == memberId) &&
            (celluleId == null || a.celluleId == celluleId),
      ),
    );
  }

  @override
  Future<MembreCellule> ajouterMembreCellule({
    required String memberId,
    required String celluleId,
  }) async {
    await _latence();
    _requireAuth();
    final affectation = MembreCellule(
      id: _nextId('membre-cellule'),
      memberId: memberId,
      celluleId: celluleId,
    );
    _membreCellules.add(affectation);
    return affectation;
  }

  @override
  Future<void> ajouterMembreFamille({
    required String memberId,
    required String familleId,
  }) async {
    await _latence();
    _requireAuth();
  }

  @override
  Future<void> retirerMembreCellule(String id) async {
    await _latence();
    _requireAuth();
    _membreCellules.removeWhere((a) => a.id == id);
  }

  Map<String, dynamic> _memberJson(Member m) => {
    'id': m.id,
    'matricule': m.matricule,
    'full_name': m.fullName,
    'phone': m.phone,
    'email': m.email,
    'birth_date': m.birthDate,
    'department': m.department,
    'cell_group': m.cellGroup,
    'status': m.status,
    'created_at': m.createdAt?.toIso8601String(),
  };

  @override
  Future<Map<String, dynamic>> getMembreComplet(String memberId) async {
    await _latence();
    _requireAuth();
    final membre = _findMember(memberId);
    if (membre == null) throw const ApiException('Membre introuvable (démo).');
    final statuts = _data.statuts.where((s) => s.memberId == memberId).toList();
    final bapteme =
        _data.baptemes.where((b) => b.memberId == memberId).firstOrNull;
    return {
      'membre': _memberJson(membre),
      'historique_statuts':
          statuts
              .map(
                (s) => {
                  'id': s.id,
                  'member_id': s.memberId,
                  'statut': s.statut,
                  'ancien_statut': s.ancienStatut,
                  'motif': s.motif,
                  'created_at': s.createdAt?.toIso8601String(),
                },
              )
              .toList(),
      'bapteme':
          bapteme == null
              ? null
              : {
                'id': bapteme.id,
                'member_id': bapteme.memberId,
                'date_bapteme': bapteme.dateBapteme,
                'lieu': bapteme.lieu,
                'pasteur': bapteme.pasteur,
                'certificat_numero': bapteme.certificatNumero,
                'created_at': bapteme.createdAt?.toIso8601String(),
              },
      'departements':
          _data.departements
              .where(
                (d) => _membreDepartements.any(
                  (a) => a.memberId == memberId && a.departementId == d.id,
                ),
              )
              .map(
                (d) => {
                  'id': d.id,
                  'nom': d.nom,
                  'description': d.description,
                  'responsable_member_id': d.responsableMemberId,
                },
              )
              .toList(),
      'cellules':
          _data.cellules
              .where(
                (c) => _membreCellules.any(
                  (a) => a.memberId == memberId && a.celluleId == c.id,
                ),
              )
              .map(
                (c) => {
                  'id': c.id,
                  'nom': c.nom,
                  'quartier': c.quartier,
                  'responsable_member_id': c.responsableMemberId,
                  'jour_reunion': c.jourReunion,
                  'heure_reunion': c.heureReunion,
                },
              )
              .toList(),
      'enfants':
          _data.liens
              .where((l) => l.parentMemberId == memberId)
              .map(
                (l) => {
                  'id': l.id,
                  'parent_member_id': l.parentMemberId,
                  'enfant_member_id': l.enfantMemberId,
                  'lien': l.lien,
                  'statut': l.statut,
                },
              )
              .toList(),
      'parents':
          _data.liens
              .where((l) => l.enfantMemberId == memberId)
              .map(
                (l) => {
                  'id': l.id,
                  'parent_member_id': l.parentMemberId,
                  'enfant_member_id': l.enfantMemberId,
                  'lien': l.lien,
                  'statut': l.statut,
                },
              )
              .toList(),
    };
  }

  // -- Cultes et programmes --------------------------------------------------

  @override
  Future<List<CulteType>> getCulteTypes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.culteTypes, (e) => e.id));
  }

  @override
  Future<CulteType> createCulteType({
    required String nom,
    int? jourSemaine,
    String? heureDebut,
    int? dureeMinutes,
    String? lieu,
  }) async {
    await _latence();
    _requireAuth();
    final type = CulteType(
      id: _nextId('culte-type'),
      nom: nom,
      jourSemaine: jourSemaine,
      heureDebut: heureDebut,
      dureeMinutes: dureeMinutes,
      lieu: lieu,
      createdAt: DateTime.now(),
    );
    _data.culteTypes.add(type);
    _tag(type.id);
    return type;
  }

  @override
  Future<List<Culte>> getCultes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.cultes, (e) => e.id));
  }

  void _verifierFinCulte(String? debut, String? fin) {
    if (debut == null || fin == null) return;
    final d = DateTime.tryParse(debut);
    final f = DateTime.tryParse(fin);
    if (d == null || f == null || !f.isAfter(d)) {
      throw const ApiException(
        "L'heure de fin doit être après l'heure de début.",
        400,
        'invalid_input',
      );
    }
  }

  @override
  Future<Culte> createCulte({
    String? culteTypeId,
    required String titre,
    required String dateHeure,
    String? dateHeureFin,
    String? lieu,
    String? orateur,
    String? theme,
    String? moderateur,
    String? dirigeant,
    String? programmation,
    String? typeLibelle,
  }) async {
    await _latence();
    _requireAuth();
    _verifierFinCulte(dateHeure, dateHeureFin);
    final culte = Culte(
      id: _nextId('culte'),
      culteTypeId: culteTypeId,
      titre: titre,
      dateHeure: dateHeure,
      dateHeureFin: dateHeureFin,
      lieu: lieu,
      orateur: orateur,
      theme: theme,
      moderateur: moderateur,
      dirigeant: dirigeant,
      programmation: programmation ?? 'date',
      typeLibelle: typeLibelle,
      createdAt: DateTime.now(),
    );
    _data.cultes.add(culte);
    _tag(culte.id);
    return culte;
  }

  @override
  Future<Culte> updateCulte(
    String id, {
    String? culteTypeId,
    String? titre,
    String? dateHeure,
    String? dateHeureFin,
    String? lieu,
    String? orateur,
    String? theme,
    String? moderateur,
    String? dirigeant,
    String? programmation,
    String? typeLibelle,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.cultes.indexWhere(
      (c) => c.id == id && _visible([c], (e) => e.id).isNotEmpty,
    );
    if (index < 0) {
      throw const ApiException('Culte introuvable (démo).', 404, 'not_found');
    }
    final ancien = _data.cultes[index];
    _verifierFinCulte(
      dateHeure ?? ancien.dateHeure,
      dateHeureFin ?? ancien.dateHeureFin,
    );
    final culte = Culte(
      id: ancien.id,
      culteTypeId: culteTypeId ?? ancien.culteTypeId,
      titre: titre ?? ancien.titre,
      dateHeure: dateHeure ?? ancien.dateHeure,
      dateHeureFin: dateHeureFin ?? ancien.dateHeureFin,
      lieu: lieu ?? ancien.lieu,
      orateur: orateur ?? ancien.orateur,
      theme: theme ?? ancien.theme,
      moderateur: moderateur ?? ancien.moderateur,
      dirigeant: dirigeant ?? ancien.dirigeant,
      programmation: programmation ?? ancien.programmation,
      typeLibelle: typeLibelle ?? ancien.typeLibelle,
      createdAt: ancien.createdAt,
      seraiPresent: ancien.seraiPresent,
    );
    _data.cultes[index] = culte;
    return culte;
  }

  @override
  Future<List<ConflitCulte>> getConflitsCulte({
    required String debut,
    required String fin,
    String? lieu,
    String? dirigeant,
    String? exclureId,
  }) async {
    await _latence();
    _requireAuth();
    final debutDt = DateTime.tryParse(debut);
    final finDt = DateTime.tryParse(fin);
    if (debutDt == null || finDt == null || !finDt.isAfter(debutDt)) {
      throw const ApiException(
        "L'heure de fin doit être après l'heure de début.",
        400,
        'invalid_input',
      );
    }
    bool memeTexte(String? a, String? b) =>
        a != null &&
        b != null &&
        b.trim().isNotEmpty &&
        a.trim().toLowerCase() == b.trim().toLowerCase();
    final conflits = <ConflitCulte>[];
    for (final c in _visible(_data.cultes, (e) => e.id)) {
      if (c.id == exclureId) continue;
      final cDebut = c.date;
      if (cDebut == null || !cDebut.isBefore(finDt)) continue;
      final cFin = c.dateFin;
      final chevauche =
          cFin != null ? cFin.isAfter(debutDt) : !cDebut.isBefore(debutDt);
      if (!chevauche) continue;
      conflits.add(
        ConflitCulte(
          id: c.id,
          titre: c.titre,
          dateHeure: c.dateHeure,
          dateHeureFin: c.dateHeureFin,
          lieu: c.lieu,
          dirigeant: c.dirigeant,
          raisons: [
            'chevauchement',
            if (memeTexte(c.lieu, lieu)) 'meme_lieu',
            if (memeTexte(c.dirigeant, dirigeant)) 'meme_responsable',
          ],
        ),
      );
    }
    return List.unmodifiable(conflits);
  }

  @override
  Future<void> deleteCulte(String id) async {
    await _latence();
    _requireAuth();
    _data.cultes.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<Activite>> getActivites() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.activites, (e) => e.id));
  }

  @override
  Future<Activite> createActivite({
    required String titre,
    String? description,
    required String dateHeure,
    String? lieu,
    String? responsable,
    String type = 'Activité',
    String statut = 'brouillon',
    String visibilite = 'membres',
  }) async {
    await _latence();
    _requireAuth();
    final activite = Activite(
      id: _nextId('activite'),
      titre: titre,
      description: description,
      dateHeure: dateHeure,
      lieu: lieu,
      responsable: responsable,
      type: type,
      statut: statut,
      visibilite: visibilite,
      createdAt: DateTime.now(),
    );
    _data.activites.add(activite);
    _tag(activite.id);
    return activite;
  }

  @override
  Future<Activite> updateActivite(
    String id, {
    String? titre,
    String? description,
    String? dateHeure,
    String? lieu,
    String? responsable,
    String? type,
    String? statut,
    String? visibilite,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.activites.indexWhere((a) => a.id == id);
    if (index < 0) throw StateError('Activité introuvable.');
    final ancienne = _data.activites[index];
    final miseAJour = Activite(
      id: ancienne.id,
      titre: titre ?? ancienne.titre,
      description: description ?? ancienne.description,
      dateHeure: dateHeure ?? ancienne.dateHeure,
      lieu: lieu ?? ancienne.lieu,
      responsable: responsable ?? ancienne.responsable,
      type: type ?? ancienne.type,
      statut: statut ?? ancienne.statut,
      visibilite: visibilite ?? ancienne.visibilite,
      photos: ancienne.photos,
      createdAt: ancienne.createdAt,
    );
    _data.activites[index] = miseAJour;
    return miseAJour;
  }

  @override
  Future<String> uploadPhotoActivite({
    required String activiteId,
    required String base64,
    String? filename,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.activites.indexWhere((a) => a.id == activiteId);
    if (index < 0) throw StateError('Activité introuvable.');
    final ancienne = _data.activites[index];
    if (ancienne.photos.length >= 4) {
      throw StateError('4 photos au plus par programme.');
    }
    final url =
        '/activites-photos/$activiteId-${ancienne.photos.length + 1}.jpg';
    _data.activites[index] = Activite(
      id: ancienne.id,
      titre: ancienne.titre,
      description: ancienne.description,
      dateHeure: ancienne.dateHeure,
      lieu: ancienne.lieu,
      responsable: ancienne.responsable,
      statut: ancienne.statut,
      visibilite: ancienne.visibilite,
      photos: [...ancienne.photos, url],
      createdAt: ancienne.createdAt,
      seraiPresent: ancienne.seraiPresent,
    );
    return url;
  }

  @override
  Future<void> supprimerPhotoActivite({
    required String activiteId,
    required String fichier,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.activites.indexWhere((a) => a.id == activiteId);
    if (index < 0) throw StateError('Activité introuvable.');
    final ancienne = _data.activites[index];
    final url = '/activites-photos/$fichier';
    if (!ancienne.photos.contains(url)) {
      throw StateError('Photo introuvable.');
    }
    _data.activites[index] = Activite(
      id: ancienne.id,
      titre: ancienne.titre,
      description: ancienne.description,
      dateHeure: ancienne.dateHeure,
      lieu: ancienne.lieu,
      responsable: ancienne.responsable,
      statut: ancienne.statut,
      visibilite: ancienne.visibilite,
      photos: ancienne.photos.where((p) => p != url).toList(),
      createdAt: ancienne.createdAt,
      seraiPresent: ancienne.seraiPresent,
    );
  }

  @override
  String urlPhotoActivite(String chemin) {
    if (chemin.isEmpty) return '';
    return '$baseUrl$chemin';
  }

  @override
  Future<void> deleteActivite(String id) async {
    await _latence();
    _requireAuth();
    _data.activites.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  // -- Dépôt SYCEBNL (V1, migration 043) -------------------------------------
  // Dépôt fictif par défaut : ressources en dessous du seuil, aucun
  // suivi. Les tests le remplacent avec [definirDepotSycebnl].
  DepotSycebnl _depot = DepotSycebnl(
    annee: DateTime.now().year,
    ressources: 12000000,
    seuil: 50000000,
    requis: false,
    echeance: '${DateTime.now().year + 1}-05-30',
    suivi: null,
  );

  DepotRapport? _depotRapport;
  final List<Map<String, dynamic>> _historiqueDepotRapport = [];
  void definirDepotRapport(DepotRapport depot) => _depotRapport = depot;

  void definirDepotSycebnl(DepotSycebnl depot) {
    _depot = depot;
    _data.suiviDepot = depot.suivi;
  }

  @override
  Future<List<Immobilisation>> getImmobilisations() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.immobilisations, (e) => e.id));
  }

  @override
  Future<Immobilisation> createImmobilisation({
    required String libelle,
    required String dateAcquisition,
    required int valeurAcquisition,
    int amortissementCumule = 0,
  }) async {
    await _latence();
    _requireAuth();
    final immobilisation = Immobilisation(
      id: _nextId('immobilisation'),
      libelle: libelle,
      dateAcquisition: dateAcquisition,
      valeurAcquisition: valeurAcquisition,
      amortissementCumule: amortissementCumule,
    );
    _data.immobilisations.add(immobilisation);
    _tag(immobilisation.id);
    return immobilisation;
  }

  @override
  Future<Immobilisation> updateImmobilisation(
    String id, {
    String? libelle,
    String? dateAcquisition,
    int? valeurAcquisition,
    int? amortissementCumule,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.immobilisations.indexWhere((a) => a.id == id);
    if (index < 0) throw StateError('Immobilisation introuvable.');
    final ancienne = _data.immobilisations[index];
    final miseAJour = Immobilisation(
      id: ancienne.id,
      libelle: libelle ?? ancienne.libelle,
      dateAcquisition: dateAcquisition ?? ancienne.dateAcquisition,
      valeurAcquisition: valeurAcquisition ?? ancienne.valeurAcquisition,
      amortissementCumule: amortissementCumule ?? ancienne.amortissementCumule,
    );
    _data.immobilisations[index] = miseAJour;
    return miseAJour;
  }

  @override
  Future<void> deleteImmobilisation(String id) async {
    await _latence();
    _requireAuth();
    _data.immobilisations.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<Dette>> getDettes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.dettes, (e) => e.id));
  }

  @override
  Future<Dette> createDette({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  }) async {
    await _latence();
    _requireAuth();
    final dette = Dette(
      id: _nextId('dette'),
      libelle: libelle,
      montant: montant,
      echeance: echeance,
      statut: statut,
    );
    _data.dettes.add(dette);
    _tag(dette.id);
    return dette;
  }

  @override
  Future<Dette> updateDette(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.dettes.indexWhere((a) => a.id == id);
    if (index < 0) throw StateError('Dette introuvable.');
    final ancienne = _data.dettes[index];
    final miseAJour = Dette(
      id: ancienne.id,
      libelle: libelle ?? ancienne.libelle,
      montant: montant ?? ancienne.montant,
      echeance: echeance ?? ancienne.echeance,
      statut: statut ?? ancienne.statut,
    );
    _data.dettes[index] = miseAJour;
    return miseAJour;
  }

  @override
  Future<void> deleteDette(String id) async {
    await _latence();
    _requireAuth();
    _data.dettes.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<Creance>> getCreances() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.creances, (e) => e.id));
  }

  @override
  Future<Creance> createCreance({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  }) async {
    await _latence();
    _requireAuth();
    final creance = Creance(
      id: _nextId('creance'),
      libelle: libelle,
      montant: montant,
      echeance: echeance,
      statut: statut,
    );
    _data.creances.add(creance);
    _tag(creance.id);
    return creance;
  }

  @override
  Future<Creance> updateCreance(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.creances.indexWhere((a) => a.id == id);
    if (index < 0) throw StateError('Créance introuvable.');
    final ancienne = _data.creances[index];
    final miseAJour = Creance(
      id: ancienne.id,
      libelle: libelle ?? ancienne.libelle,
      montant: montant ?? ancienne.montant,
      echeance: echeance ?? ancienne.echeance,
      statut: statut ?? ancienne.statut,
    );
    _data.creances[index] = miseAJour;
    return miseAJour;
  }

  @override
  Future<void> deleteCreance(String id) async {
    await _latence();
    _requireAuth();
    _data.creances.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<NoteAnnexe>> getNotesAnnexes({int? exercice}) async {
    await _latence();
    _requireAuth();
    final notes = _visible(_data.notesAnnexes, (e) => e.id);
    if (exercice == null) return List.unmodifiable(notes);
    return List.unmodifiable(notes.where((n) => n.exercice == exercice));
  }

  @override
  Future<NoteAnnexe> createNoteAnnexe({
    required String titre,
    required String contenu,
    required int exercice,
  }) async {
    await _latence();
    _requireAuth();
    final note = NoteAnnexe(
      id: _nextId('note'),
      titre: titre,
      contenu: contenu,
      exercice: exercice,
    );
    _data.notesAnnexes.add(note);
    _tag(note.id);
    return note;
  }

  @override
  Future<NoteAnnexe> updateNoteAnnexe(
    String id, {
    String? titre,
    String? contenu,
    int? exercice,
  }) async {
    await _latence();
    _requireAuth();
    final index = _data.notesAnnexes.indexWhere((a) => a.id == id);
    if (index < 0) throw StateError('Note introuvable.');
    final ancienne = _data.notesAnnexes[index];
    final miseAJour = NoteAnnexe(
      id: ancienne.id,
      titre: titre ?? ancienne.titre,
      contenu: contenu ?? ancienne.contenu,
      exercice: exercice ?? ancienne.exercice,
    );
    _data.notesAnnexes[index] = miseAJour;
    return miseAJour;
  }

  @override
  Future<void> deleteNoteAnnexe(String id) async {
    await _latence();
    _requireAuth();
    _data.notesAnnexes.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<DepotSycebnl> getDepotSycebnl({required int annee}) async {
    await _latence();
    _requireAuth();
    return _depot;
  }

  @override
  Future<SuiviDepotSycebnl> updateDepotSycebnl({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
  }) async {
    await _latence();
    _requireAuth();
    final suivi = SuiviDepotSycebnl(
      exercice: annee,
      statut: statut,
      dateDepot:
          statut == 'depose' ? dateDepot ?? _depot.suivi?.dateDepot : dateDepot,
      reference: reference,
    );
    _data.suiviDepot = suivi;
    _depot = DepotSycebnl(
      annee: _depot.annee,
      ressources: _depot.ressources,
      seuil: _depot.seuil,
      requis: _depot.requis,
      echeance: _depot.echeance,
      suivi: suivi,
      historique: [
        suivi,
        for (final h in _depot.historique)
          if (h.exercice != annee) h,
      ],
    );
    return suivi;
  }

  @override
  Future<DepotRapport> getDepotRapport({required int annee}) async {
    await _latence();
    return _depotRapport ??
        DepotRapport(
          annee: annee,
          paysIso: paysRapportTest,
          modeleCode: paysRapportTest == 'CA' ? 'canada_t3010' : 'sycebnl',
          nomCourt: paysRapportTest == 'CA' ? 'T3010' : 'SYCEBNL',
          echeance: null,
          joursRestants: null,
          rappels: const [],
          suivi: _depot.suivi,
          historique: _historiqueDepotRapport,
        );
  }

  @override
  Future<SuiviDepotSycebnl> updateDepotRapport({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
    String? finExercice,
  }) async {
    await _latence();
    final suivi = SuiviDepotSycebnl(
      exercice: annee,
      statut: statut,
      dateDepot: statut == 'depose' ? dateDepot : null,
      reference: statut == 'depose' ? reference : null,
    );
    _historiqueDepotRapport.insert(0, {
      'exercice': annee,
      'statut': statut,
      'date_depot': suivi.dateDepot,
    });
    final ancien = await getDepotRapport(annee: annee);
    _depotRapport = DepotRapport(
      annee: annee,
      paysIso: ancien.paysIso,
      modeleCode: ancien.modeleCode,
      nomCourt: ancien.nomCourt,
      echeance: ancien.echeance,
      joursRestants: statut == 'depose' ? null : ancien.joursRestants,
      rappels: statut == 'depose' ? const [] : ancien.rappels,
      suivi: suivi,
      historique: _historiqueDepotRapport,
    );
    return suivi;
  }

  @override
  Future<List<OrdreCulteItem>> getOrdreCulte(String culteId) async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(
      _visible(
        _data.ordreCulte.where((o) => o.culteId == culteId).toList(),
        (e) => e.id,
      ),
    );
  }

  @override
  Future<OrdreCulteItem> createOrdreCulteItem({
    required String culteId,
    required String titre,
    int ordre = 0,
    String? description,
    String? intervenant,
    int? dureeMinutes,
  }) async {
    await _latence();
    _requireAuth();
    final item = OrdreCulteItem(
      id: _nextId('ordre'),
      culteId: culteId,
      ordre: ordre,
      titre: titre,
      description: description,
      intervenant: intervenant,
      dureeMinutes: dureeMinutes,
      createdAt: DateTime.now(),
    );
    _data.ordreCulte.add(item);
    _tag(item.id);
    return item;
  }

  @override
  Future<List<EvenementSpecial>> getEvenementsSpeciaux({String? type}) async {
    await _latence();
    _requireAuth();
    var list = _data.evenements;
    list = _visible(list, (e) => e.id);
    if (type != null && type.isNotEmpty) {
      list = list.where((e) => e.type == type).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<EvenementSpecial> createEvenementSpecial({
    required String type,
    required String titre,
    required String dateDebut,
    String? dateFin,
    String? description,
    String? lieu,
    String? responsable,
  }) async {
    await _latence();
    _requireAuth();
    final evenement = EvenementSpecial(
      id: _nextId('evenement'),
      type: type,
      titre: titre,
      description: description,
      dateDebut: dateDebut,
      dateFin: dateFin,
      lieu: lieu,
      responsable: responsable,
      createdAt: DateTime.now(),
    );
    _data.evenements.add(evenement);
    _tag(evenement.id);
    return evenement;
  }

  // -- Présences ---------------------------------------------------------------

  @override
  Future<List<Presence>> getPresences({
    String? culteId,
    String? eventId,
    String? memberId,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.presences;
    list = _visible(list, (e) => e.id);
    if (culteId != null) {
      list = list.where((p) => p.culteId == culteId).toList();
    }
    if (eventId != null) {
      list = list.where((p) => p.eventId == eventId).toList();
    }
    if (memberId != null) {
      list = list.where((p) => p.memberId == memberId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Presence> pointerPresence({
    String? matricule,
    String? memberId,
    String? culteId,
    String? eventId,
    String statut = 'present',
    String mode = 'scan_qr',
  }) async {
    await _latence();
    _requireAuth();
    if ((culteId == null) == (eventId == null)) {
      throw const ApiException(
        'Un seul pointage à la fois : culte ou événement, pas les deux.',
        400,
        'invalid_input',
      );
    }
    Member? membre;
    if (memberId != null) {
      membre = _findMember(memberId);
    } else if (matricule != null) {
      membre = _findMemberByMatricule(
        matricule.trim().toUpperCase(),
        churchId: _churchId,
      );
    }
    if (membre == null) {
      throw const ApiException(
        'Membre introuvable (démo) — vérifiez le matricule.',
      );
    }
    final existant = _data.presences.indexWhere(
      (p) =>
          p.memberId == membre!.id &&
          p.culteId == culteId &&
          p.eventId == eventId,
    );
    final presence = Presence(
      id: existant >= 0 ? _data.presences[existant].id : _nextId('presence'),
      eventId: eventId,
      culteId: culteId,
      memberId: membre.id,
      statut: statut,
      mode: mode,
      pointeAt: DateTime.now(),
      membreNom: membre.fullName,
    );
    if (existant >= 0) {
      _data.presences[existant] = presence;
    } else {
      _data.presences.add(presence);
      _tag(presence.id);
    }
    return presence;
  }

  @override
  Future<Map<String, dynamic>> getRapportPresencesCulte(String culteId) async =>
      {'adultes': 0, 'visiteurs': 0, 'enfants': 0, 'total': 0};
  @override
  Future<void> ajouterVisiteurCulte(String culteId, {String? nom}) async {}
  @override
  Future<void> retirerPresence(String id) async {}
  @override
  Future<VueQrPresence> ouvrirSessionQrPresence(String culteId) async =>
      const VueQrPresence();
  @override
  Future<VueQrPresence> sessionQrPresenceActive(String culteId) async =>
      const VueQrPresence();
  @override
  Future<VueQrPresence> sessionQrPresence(String sessionId) async =>
      const VueQrPresence();
  @override
  Future<VueQrPresence> reglerSessionQrPresence(
    String sessionId, {
    String? statut,
    bool? invitationZone,
    int? rayonMetres,
    bool? visiteursQr,
    bool? baliseEntree,
    double? latitude,
    double? longitude,
    String? baliseUuid,
    int? baliseMajeur,
    int? baliseSeuilRssi,
  }) async => const VueQrPresence();
  @override
  Future<ReglagesPresenceInvitation> reglagesPresenceInvitation() async =>
      const ReglagesPresenceInvitation();
  @override
  Future<ReglagesPresenceInvitation> reglerReglagesPresenceInvitation({
    double? latitude,
    double? longitude,
    String? baliseUuid,
    int? baliseMajeur,
    int? baliseSeuilRssi,
    bool effacerCoordonnees = false,
    bool effacerBalise = false,
  }) async => ReglagesPresenceInvitation(
    latitude: effacerCoordonnees ? null : latitude,
    longitude: effacerCoordonnees ? null : longitude,
    baliseUuid: effacerBalise ? null : baliseUuid,
    baliseMajeur: effacerBalise ? null : baliseMajeur,
    baliseSeuilRssi: baliseSeuilRssi ?? -75,
  );
  ReglageBienvenueAdresse reglageBienvenuePourTest =
      const ReglageBienvenueAdresse(egliseNom: 'Église Exemple');
  Map<String, dynamic>? dernierEnregistrementBienvenue;

  @override
  Future<ReglageBienvenueAdresse> reglageBienvenueAdresse() async =>
      reglageBienvenuePourTest;

  @override
  Future<ReglageBienvenueAdresse> enregistrerBienvenueAdresse(
    Map<String, dynamic> corps,
  ) async {
    dernierEnregistrementBienvenue = corps;
    return reglageBienvenuePourTest;
  }

  @override
  Future<ApercuImportAdresse> apercuImportAdresse(String lienMap) async =>
      const ApercuImportAdresse(
        latitude: 5.355,
        longitude: -3.889,
        coordonneesLisibles: true,
        message: 'Aperçu prêt, rien publié.',
      );

  @override
  Future<ReglageBienvenueAdresse> revendiquerFicheAdresse({
    required String lienMap,
    required bool attestationPropriete,
    String? adresse,
    String? ville,
  }) async => reglageBienvenuePourTest;

  List<EgliseCarte> eglisesCartePourTest = const [
    EgliseCarte(
      id: 'eglise-carte-1',
      code: 'ESC-0001',
      nom: 'Temple Exemple',
      ministereNom: 'Ministère Exemple',
      ville: 'Bingerville',
      pays: 'Côte d’Ivoire',
      latitude: 5.355,
      longitude: -3.889,
      distanceMetres: 1200,
      propreEglise: true,
      memeMinistere: true,
      bienvenueActive: true,
      telephone: '+2250700000000',
      whatsappLien:
          'https://api.whatsapp.com/send?phone=2250700000000&text=Bonjour',
    ),
    EgliseCarte(
      id: 'eglise-carte-2',
      code: 'ESC-0002',
      nom: 'Temple Voisin',
      ville: 'Abidjan',
      pays: 'Côte d’Ivoire',
      latitude: 5.3599,
      longitude: -4.0083,
      distanceMetres: 8500,
      bienvenueActive: true,
    ),
  ];
  String? derniereVisiteCarte;
  String? derniereEntreeBienvenue;

  bool? dernierAnnuaireCartePublic;

  @override
  Future<AnnuaireEglisesCarte> annuaireEglisesCarte({
    String? recherche,
    double? latitude,
    double? longitude,
    int rayonKm = 10,
    bool public = false,
  }) async {
    dernierAnnuaireCartePublic = public;
    final q = (recherche ?? '').toLowerCase();
    return AnnuaireEglisesCarte(
      eglises:
          eglisesCartePourTest
              .where(
                (e) =>
                    q.isEmpty ||
                    e.nom.toLowerCase().contains(q) ||
                    (e.ville ?? '').toLowerCase().contains(q) ||
                    e.code.toLowerCase().contains(q),
              )
              .toList(),
      rayonUtiliseKm: latitude == null ? null : rayonKm,
    );
  }

  @override
  Future<Map<String, dynamic>> prevoirVisiteEglise(String egliseId) async {
    derniereVisiteCarte = egliseId;
    return {'message': 'Visite prévue.'};
  }

  @override
  Future<CarteQrBienvenue> signalerEntreeBienvenue({
    required String egliseId,
    required double latitude,
    required double longitude,
    required double precisionMetres,
  }) async {
    derniereEntreeBienvenue = egliseId;
    return carteQrBienvenue(egliseId);
  }

  @override
  Future<CarteQrBienvenue> carteQrBienvenue(String egliseId) async =>
      CarteQrBienvenue(
        eglise: eglisesCartePourTest.firstWhere(
          (e) => e.id == egliseId,
          orElse: () => eglisesCartePourTest.first,
        ),
        jeton: 'ESC-BIENVENUE:test',
        expireAt: DateTime.now().add(const Duration(seconds: 45)),
        message: 'Bienvenue dans la maison du Seigneur.',
      );

  @override
  Future<InvitationPresence> invitationPresence(String culteId) async =>
      InvitationPresence(
        culteId: culteId,
        sessionOuverte: true,
        invitationZone: true,
        baliseEntree: true,
        latitude: 5.3599,
        longitude: -4.0083,
        baliseUuid: '11111111-2222-3333-4444-555555555555',
        baliseMajeur: 1,
      );
  @override
  Future<VueQrPresence> renouvelerSessionQrPresence(String sessionId) async =>
      const VueQrPresence();
  @override
  Future<Map<String, dynamic>> pointerBorneQrPresence(
    String sessionId,
    String code,
  ) async => const {};
  @override
  Future<List<MembreRechercheQr>> rechercherMembresQrPresence(
    String sessionId,
    String requete,
  ) async => const [];
  @override
  Future<Map<String, dynamic>> pointerRechercheQrPresence(
    String sessionId,
    String memberId,
  ) async => const {};
  @override
  Future<Map<String, dynamic>> scannerQrPresence(String jeton) async =>
      const {};

  @override
  Future<PresenceStats> getPresenceStats({String? from, String? to}) async {
    await _latence();
    _requireAuth();
    // Fenêtre [from, to] (« AAAA-MM-JJ »), comme le serveur : sans
    // fenêtre, tout l'historique ; avec, seuls les pointages datés
    // dans la fenêtre comptent.
    var list = _data.presences;
    String? dateSeule(DateTime? d) =>
        d == null
            ? null
            : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    if (from != null) {
      list =
          list
              .where(
                (p) =>
                    dateSeule(p.pointeAt) != null &&
                    dateSeule(p.pointeAt)!.compareTo(from) >= 0,
              )
              .toList();
    }
    if (to != null) {
      list =
          list
              .where(
                (p) =>
                    dateSeule(p.pointeAt) != null &&
                    dateSeule(p.pointeAt)!.compareTo(to) <= 0,
              )
              .toList();
    }
    final presents = list.where((p) => p.statut == 'present').length;
    final absents = list.where((p) => p.statut == 'absent').length;
    final excuses = list.where((p) => p.statut == 'excuse').length;
    final parCulte = <Map<String, dynamic>>[];
    for (final culte in _data.cultes) {
      final items = list.where((p) => p.culteId == culte.id).toList();
      if (items.isEmpty) continue;
      parCulte.add({
        'culte_id': culte.id,
        'titre': culte.titre,
        'total': items.length,
        'presents': items.where((p) => p.statut == 'present').length,
      });
    }
    final parMembre = <Map<String, dynamic>>[];
    for (final membre in _data.membersOf(_churchId)) {
      final items = list.where((p) => p.memberId == membre.id).toList();
      if (items.isEmpty) continue;
      parMembre.add({
        'member_id': membre.id,
        'membre_nom': membre.fullName,
        'total': items.length,
        'presents': items.where((p) => p.statut == 'present').length,
      });
    }
    return PresenceStats(
      total: list.length,
      presents: presents,
      absents: absents,
      excuses: excuses,
      parCulte: parCulte,
      parMembre: parMembre,
    );
  }

  // -- Finances (module 4) ---------------------------------------------------

  @override
  Future<List<PosteBudgetaire>> getPostesBudgetaires({
    String? categorie,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.postes;
    list = _visible(list, (e) => e.id);
    if (categorie != null && categorie.isNotEmpty) {
      list = list.where((p) => p.categorie == categorie).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<PosteBudgetaire> createPosteBudgetaire({
    required String nom,
    required String categorie,
    String? description,
  }) async {
    await _latence();
    _requireAuth();
    final poste = PosteBudgetaire(
      id: _nextId('poste'),
      nom: nom,
      categorie: categorie,
      description: description,
      createdAt: DateTime.now(),
    );
    _data.postes.add(poste);
    _tag(poste.id);
    return poste;
  }

  @override
  Future<void> deletePosteBudgetaire(String id) async {
    await _latence();
    _requireAuth();
    _data.postes.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<Budget>> getBudgets({int? annee}) async {
    await _latence();
    _requireAuth();
    var list = _data.budgets;
    list = _visible(list, (e) => e.id);
    if (annee != null) {
      list = list.where((b) => b.annee == annee).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Budget> createBudget({
    required String posteId,
    required int annee,
    required int montantPrevu,
  }) async {
    await _latence();
    _requireAuth();
    final budget = Budget(
      id: _nextId('budget'),
      posteId: posteId,
      annee: annee,
      montantPrevu: montantPrevu,
      createdAt: DateTime.now(),
    );
    _data.budgets.add(budget);
    _tag(budget.id);
    return budget;
  }

  @override
  Future<void> deleteBudget(String id) async {
    await _latence();
    _requireAuth();
    _data.budgets.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<Depense>> getDepenses({String? statut}) async {
    await _latence();
    _requireAuth();
    var list = _data.depenses;
    list = _visible(list, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((d) => d.statut == statut).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Depense> createDepense({
    String? posteId,
    required int montantFcfa,
    required String motif,
    String? justificatifRef,
    String? dateDepense,
  }) async {
    await _latence();
    _requireAuth();
    final depense = Depense(
      id: _nextId('depense'),
      posteId: posteId,
      montantFcfa: montantFcfa,
      motif: motif,
      justificatifRef: justificatifRef,
      statut: 'soumise',
      dateDepense: dateDepense,
      createdAt: DateTime.now(),
    );
    _data.depenses.add(depense);
    _tag(depense.id);
    return depense;
  }

  @override
  Future<void> deleteDepense(String id) async {
    await _latence();
    _requireAuth();
    _data.depenses.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<Depense> setDepenseStatut(String id, String statut) async {
    await _latence();
    _requireAuth();
    final i = _data.depenses.indexWhere((d) => d.id == id);
    if (i < 0) throw const ApiException('Dépense introuvable (démo).');
    final d = _data.depenses[i];
    final maj = Depense(
      id: d.id,
      posteId: d.posteId,
      montantFcfa: d.montantFcfa,
      motif: d.motif,
      justificatifRef: d.justificatifRef,
      statut: statut,
      dateDepense: d.dateDepense,
      createdAt: d.createdAt,
    );
    _data.depenses[i] = maj;
    return maj;
  }

  @override
  Future<List<CaisseMouvement>> getCaisseMouvements({String? type}) async {
    await _latence();
    _requireAuth();
    var list = _data.caisseMouvements;
    list = _visible(list, (e) => e.id);
    if (type != null && type.isNotEmpty) {
      list = list.where((m) => m.type == type).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<CaisseMouvement> createCaisseMouvement({
    required String type,
    required int montantFcfa,
    required String motif,
    String? canal,
  }) async {
    await _latence();
    _requireAuth();
    final mouvement = CaisseMouvement(
      id: _nextId('caisse'),
      type: type,
      montantFcfa: montantFcfa,
      motif: motif,
      reference:
          'CAI-${DateTime.now().year}-${(_data.caisseMouvements.length + 1).toString().padLeft(4, '0')}',
      canal: canal,
      createdAt: DateTime.now(),
    );
    _data.caisseMouvements.add(mouvement);
    _tag(mouvement.id);
    return mouvement;
  }

  @override
  Future<CaisseSolde> getCaisseSolde() async {
    await _latence();
    _requireAuth();
    var entrees = 0;
    var sorties = 0;
    for (final m in _data.caisseMouvements) {
      if (m.type == 'entree') {
        entrees += m.montantFcfa;
      } else {
        sorties += m.montantFcfa;
      }
    }
    return CaisseSolde(
      entrees: entrees,
      sorties: sorties,
      solde: entrees - sorties,
      mouvements: _data.caisseMouvements.length,
    );
  }

  @override
  Future<RapportFinancier> getRapportFinancier({
    int? annee,
    String? from,
    String? to,
  }) async {
    await _latence();
    _requireAuth();
    // Avant, un seul mois en dur ('2026-11') et des dépenses globales (toutes
    // églises) : désormais un mois par ligne pour l'année demandée, filtré
    // par l'église active.
    final anneeDemandee = annee ?? DateTime.now().year;
    final parMois = <Map<String, dynamic>>[];
    for (var m = 1; m <= 12; m++) {
      final debut = '$anneeDemandee-${m.toString().padLeft(2, '0')}-01';
      final finMois = m + 1;
      final finA = finMois > 12 ? anneeDemandee + 1 : anneeDemandee;
      final finM = finMois > 12 ? 1 : finMois;
      final fin = '$finA-${finM.toString().padLeft(2, '0')}-01';
      final contributionsMois =
          _confirmedOf(
            _churchId,
          ).where((c) => _dansPeriode(c.createdAt, debut, fin)).toList();
      final parType = <String, int>{};
      for (final c in contributionsMois) {
        parType[c.type] = (parType[c.type] ?? 0) + c.amountFcfa;
      }
      for (final entree in parType.entries) {
        parMois.add({
          'mois': '$anneeDemandee-${m.toString().padLeft(2, '0')}',
          'type': entree.key,
          'total_fcfa': entree.value,
          'nombre': contributionsMois.where((c) => c.type == entree.key).length,
        });
      }
    }
    final parPoste =
        _visible(_data.postes, (p) => p.id)
            .map(
              (p) => {
                'poste': p.nom,
                'montant': _visible(_data.depenses, (d) => d.id)
                    .where((d) => d.posteId == p.id)
                    .fold<int>(0, (s, d) => s + d.montantFcfa),
              },
            )
            .toList();
    final parBranche =
        _data.churches
            .where((e) => e.parentChurchId == _churchId || e.id == _churchId)
            .map(
              (e) => {
                'eglise_nom': e.name,
                'total_fcfa': _chiffres(e.id).totalFcfa,
              },
            )
            .toList();
    return RapportFinancier(
      parMois: parMois,
      parPoste: parPoste,
      parBranche: parBranche,
    );
  }

  // -- Finances (contributions) ----------------------------------------------

  @override
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
    String? from,
    String? to,
    bool toutesPages = false,
  }) async {
    await _latence();
    _requireAuth();
    final toutes = _data.contributionsOf(_churchId);
    var list = toutes;
    if (type != null && type.isNotEmpty) {
      list = list.where((c) => c.type == type).toList();
    }
    if (status != null && status.isNotEmpty) {
      list = list.where((c) => c.status == status).toList();
    }
    final debut = from == null ? null : DateTime.tryParse(from);
    final fin = to == null ? null : DateTime.tryParse(to);
    if (debut != null || fin != null) {
      list =
          list.where((c) {
            final date = c.dateAffichee?.toLocal();
            if (date == null) return false;
            final jour = DateTime(date.year, date.month, date.day);
            if (debut != null && jour.isBefore(debut)) return false;
            if (fin != null && jour.isAfter(fin)) return false;
            return true;
          }).toList();
    }
    final periodes =
        <String>{
            for (final c in toutes)
              if (c.dateAffichee != null)
                '${c.dateAffichee!.toLocal().year}-'
                    '${c.dateAffichee!.toLocal().month.toString().padLeft(2, '0')}',
          }.toList()
          ..sort((a, b) => b.compareTo(a));
    return ContributionPage(
      contributions: List.unmodifiable(list),
      periodes: periodes,
      totaux: _totaux(
        _data.contributionsOf(_churchId),
        depensesBudget: _depensesBudget(_churchId),
        nombreDepensesBudget: _nombreDepensesBudget(_churchId),
      ),
    );
  }

  @override
  Future<Contribution> getReceipt(String id) async {
    await _latence();
    _requireAuth();
    final contribution =
        _data.contributionsOf(_churchId).where((c) => c.id == id).firstOrNull;
    if (contribution == null) {
      throw const ApiException('Reçu introuvable (démo).');
    }
    return contribution;
  }

  @override
  Future<Contribution> createContribution({
    required String type,
    required int amountFcfa,
    required String paymentMethod,
    String? paymentRef,
    String? memberId,
    String? campagneId,
    String? note,
    String? dateContribution,
    String? lieuCollecte,
    String? lieuCollecteId,
  }) async {
    await _latence();
    _requireAuth();
    final membre = memberId == null ? null : _findMember(memberId);
    final contribution = Contribution(
      id: _nextId('contribution'),
      type: type,
      amountFcfa: amountFcfa,
      paymentMethod: paymentMethod,
      paymentRef: paymentRef,
      status: 'en_attente',
      note: note,
      memberId: memberId,
      membreNom: membre?.fullName,
      membreMatricule: membre?.matricule,
      createdAt: DateTime.now(),
      dateContribution: dateContribution,
      lieuCollecte: lieuCollecte,
      lieuCollecteId: lieuCollecteId,
      egliseNom: _church.name,
      egliseCode: _church.code,
    );
    _data.contributionsOf(_churchId).add(contribution);
    return contribution;
  }

  @override
  Future<Contribution> setContributionStatus(String id, String status) async {
    await _latence();
    _requireAuth();
    final list = _data.contributionsOf(_churchId);
    final i = list.indexWhere((c) => c.id == id);
    if (i < 0) throw const ApiException('Contribution introuvable (démo).');
    final c = list[i];
    final maj = Contribution(
      id: c.id,
      type: c.type,
      amountFcfa: c.amountFcfa,
      paymentMethod: c.paymentMethod,
      paymentRef: c.paymentRef,
      status: status,
      note: c.note,
      memberId: c.memberId,
      membreNom: c.membreNom,
      membreMatricule: c.membreMatricule,
      createdAt: c.createdAt,
      egliseNom: c.egliseNom,
      egliseCode: c.egliseCode,
    );
    list[i] = maj;
    return maj;
  }

  // -- Finances complètes (tranche T7, non gérées en démo) ------------------
  @override
  Future<CotisationConfig?> getCotisationsConfig() async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<MaCotisation> getMaCotisation() async =>
      const MaCotisation(configuree: false, actif: false);

  @override
  Future<ConversationMessagerie> setPreferencesConversation(
    String conversationId, {
    bool? epingler,
    bool? archiver,
    bool? silence,
  }) async => ConversationMessagerie(
    id: conversationId,
    type: 'directe',
    pinnedAt: epingler == true ? DateTime.now() : null,
    archivedAt: archiver == true ? DateTime.now() : null,
    notificationsMuted: silence ?? false,
  );

  @override
  Future<CotisationConfig> saveCotisationsConfig({
    required int montantFcfa,
    String? periodicite,
    bool? actif,
  }) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<SuiviCotisations> getCotisationsSuivi({String? periode}) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<List<CompteBancaire>> getComptesBancaires() async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<CompteBancaire> createCompteBancaire({
    required String banque,
    String? titulaire,
    String? numeroCompte,
    String type = 'banque',
    String devise = 'FCFA',
  }) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<CompteBancaire> updateCompteBancaire(
    String id, {
    String? banque,
    String? titulaire,
    String? numeroCompte,
    String? type,
    String? devise,
    bool? actif,
  }) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<void> deleteCompteBancaire(String id) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<Rapprochement> getRapprochement({int? annee, int? mois}) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<List<ClotureCaisse>> getCloturesCaisse() async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<ClotureCaisse> cloturerCaisse({
    required String periode,
    int? soldeCompteFcfa,
    String? commentaire,
  }) async =>
      throw UnimplementedError('Finances complètes non gérées en démo.');

  @override
  Future<Uint8List> telechargerRecuPdf(String id) async =>
      throw UnimplementedError('Reçus PDF non gérés en démo.');

  // -- Campagnes de collecte (US2, démo : aucune campagne fictive) -----------

  @override
  Future<List<Campagne>> getCampagnes() async {
    await _latence();
    _requireAuth();
    return const [];
  }

  @override
  Future<Campagne> createCampagne({
    required String nom,
    required int objectifFcfa,
    required String dateDebut,
    required String dateFin,
    String statut = 'brouillon',
    bool visibleMembres = false,
  }) async {
    throw const ApiException('Campagnes non disponibles en démo.');
  }

  @override
  Future<Campagne> setCampagneStatut(String id, String statut) async {
    throw const ApiException('Campagnes non disponibles en démo.');
  }

  @override
  Future<void> cloturerCampagne(String id) async {
    throw const ApiException('Campagnes non disponibles en démo.');
  }

  @override
  Future<Contribution> affecterContributionCampagne(
    String id,
    String? campagneId,
  ) async {
    throw const ApiException('Campagnes non disponibles en démo.');
  }

  // -- Communication ---------------------------------------------------------

  @override
  Future<List<DemandePriere>> getDemandesPriere({String? statut}) async {
    await _latence();
    _requireAuth();
    var list = _data.prieres;
    list = _visible(list, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((p) => p.statut == statut).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<DemandePriere> createDemandePriere({
    required String sujet,
    String? memberId,
    String? demandeurNom,
    String? details,
    bool confidentiel = false,
  }) async {
    await _latence();
    _requireAuth();
    final demande = DemandePriere(
      id: _nextId('priere'),
      memberId: memberId,
      demandeurNom: demandeurNom,
      sujet: sujet,
      details: details,
      confidentiel: confidentiel,
      statut: 'nouvelle',
      createdAt: DateTime.now(),
    );
    _data.prieres.add(demande);
    _tag(demande.id);
    return demande;
  }

  @override
  Future<void> deleteDemandePriere(String id) async {
    await _latence();
    _requireAuth();
    _data.prieres.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<DemandePriere> setDemandePriereStatut(String id, String statut) async {
    await _latence();
    _requireAuth();
    final i = _data.prieres.indexWhere((p) => p.id == id);
    if (i < 0) throw const ApiException('Demande introuvable (démo).');
    final p = _data.prieres[i];
    final maj = DemandePriere(
      id: p.id,
      memberId: p.memberId,
      demandeurNom: p.demandeurNom,
      sujet: p.sujet,
      details: p.details,
      confidentiel: p.confidentiel,
      statut: statut,
      createdAt: p.createdAt,
    );
    _data.prieres[i] = maj;
    return maj;
  }

  @override
  Future<List<MessageInterne>> getMessagesInternes() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.messages, (e) => e.id));
  }

  // -- Chaîne de prière (lot 3d, TESTS UNIQUEMENT) --------------------------
  // État en mémoire, par jour : les créneaux pris. Le membre connecté
  // en démo est 'demo-m-001' (Awa Koné), comme pour les présences et
  // les contributions. `definirChainePriere` fige l'état pour les
  // tests ; sans appel, la chaîne est vide et le jour courant est
  // aujourd'hui.
  final Map<String, List<CreneauPriere>> _chainePriereParJour = {};
  final Map<String, ProgrammeChainePriere> _programmesChaine = {};
  String? _chainePriereAujourdHui;

  /// Remplace les créneaux pris de `jour` (AAAA-MM-JJ, aujourd'hui par
  /// défaut) et le jour courant servi. Sert aux tests de la chaîne de
  /// prière, pour figer des créneaux pris ou l'absence de créneau.
  void definirChainePriere(
    List<CreneauPriere> creneaux, {
    String? jour,
    String? aujourdHui,
  }) {
    final cle = jour ?? _jourCourantFaux();
    _chainePriereParJour[cle] = List.of(creneaux);
    if (aujourdHui != null) _chainePriereAujourdHui = aujourdHui;
  }

  String _jourCourantFaux() {
    final maintenant = DateTime.now();
    return '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}-${maintenant.day.toString().padLeft(2, '0')}';
  }

  @override
  Future<ChainePriereJour> getChainePriere({String? jour}) async {
    await _latence();
    _requireAuth();
    final aujourdHui = _chainePriereAujourdHui ?? _jourCourantFaux();
    final cle = jour ?? aujourdHui;
    final pris = _chainePriereParJour[cle] ?? const <CreneauPriere>[];
    final programme = _programmesChaine[cle];
    final ouverts = <Map<String, dynamic>>[];
    if (programme != null) {
      for (
        var m = programme.heureDebut * 60;
        m + programme.dureeMinutes <= programme.heureFin * 60;
        m += programme.dureeMinutes
      ) {
        final h = m ~/ 60, min = m % 60;
        final p =
            pris.where((c) => c.heure == h && c.minute == min).firstOrNull;
        ouverts.add({
          'heure': h,
          'minute': min,
          'duree_minutes': programme.dureeMinutes,
          'member_id': p?.memberId,
          'prenom': p?.prenom ?? '',
          'rappel_minutes':
              p?.memberId == 'demo-m-001' ? p?.rappelMinutes : null,
        });
      }
    }
    return ChainePriereJour.fromJson({
      'jour': cle,
      'aujourd_hui': aujourdHui,
      'heures_couvertes': pris.length,
      'mon_member_id': 'demo-m-001',
      if (programme != null)
        'programme': {
          'id': programme.id,
          'theme': programme.theme,
          'but': programme.but,
          'date_jour': programme.dateJour,
          'heure_debut': programme.heureDebut,
          'heure_fin': programme.heureFin,
          'duree_minutes': programme.dureeMinutes,
          'publie': programme.publie,
        },
      'suivi': {
        'trous': List.filled(
          programme == null ? 24 - pris.length : ouverts.length - pris.length,
          0,
        ),
      },
      'creneaux':
          programme != null
              ? ouverts
              : [
                for (final c in pris)
                  {
                    'heure': c.heure,
                    'minute': c.minute,
                    'member_id': c.memberId,
                    'prenom': c.prenom,
                    'rappel_minutes': c.rappelMinutes,
                  },
              ],
    });
  }

  @override
  Future<void> prendreCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
    int? rappelMinutes,
  }) async {
    await _latence();
    _requireAuth();
    final aujourdHui = _chainePriereAujourdHui ?? _jourCourantFaux();
    final cle = jour ?? aujourdHui;
    if (heure < 0 || heure > 23) {
      throw const ApiException('Créneau invalide : une heure de 0 à 23.');
    }
    if (cle.compareTo(aujourdHui) < 0) {
      throw const ApiException(
        'Ce jour est passé : la chaîne de prière est en lecture seule.',
      );
    }
    final pris = _chainePriereParJour.putIfAbsent(cle, () => []);
    if (pris.any((c) => c.heure == heure && c.minute == minute)) {
      throw const ApiException('Ce créneau est déjà pris par un autre membre.');
    }
    if (pris.any((c) => c.memberId == 'demo-m-001')) {
      throw const ApiException('Vous avez déjà pris un créneau ce jour-là.');
    }
    pris.add(
      CreneauPriere(
        heure: heure,
        minute: minute,
        rappelMinutes: rappelMinutes,
        memberId: 'demo-m-001',
        prenom: 'Awa',
      ),
    );
  }

  @override
  Future<void> libererCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
  }) async {
    await _latence();
    _requireAuth();
    final aujourdHui = _chainePriereAujourdHui ?? _jourCourantFaux();
    final cle = jour ?? aujourdHui;
    if (heure < 0 || heure > 23) {
      throw const ApiException('Créneau invalide : une heure de 0 à 23.');
    }
    if (cle.compareTo(aujourdHui) < 0) {
      throw const ApiException(
        'Ce jour est passé : la chaîne de prière est en lecture seule.',
      );
    }
    final pris = _chainePriereParJour[cle] ?? const <CreneauPriere>[];
    final i = pris.indexWhere(
      (c) =>
          c.heure == heure && c.minute == minute && c.memberId == 'demo-m-001',
    );
    if (i < 0) {
      throw const ApiException(
        'Créneau introuvable, ou il ne vous appartient pas.',
        404,
      );
    }
    _chainePriereParJour[cle] =
        pris.where((c) => !(c.heure == heure && c.minute == minute)).toList();
  }

  @override
  Future<void> deplacerCreneauPriere({
    required int nouvelleHeure,
    int nouvelleMinute = 0,
    String? jour,
  }) async {
    await _latence();
    _requireAuth();
    final cle = jour ?? _chainePriereAujourdHui ?? _jourCourantFaux();
    final pris = _chainePriereParJour[cle] ?? <CreneauPriere>[];
    if (pris.any(
      (c) =>
          c.heure == nouvelleHeure &&
          c.minute == nouvelleMinute &&
          c.memberId != 'demo-m-001',
    )) {
      throw const ApiException('Ce créneau est déjà pris par un autre membre.');
    }
    final i = pris.indexWhere((c) => c.memberId == 'demo-m-001');
    if (i < 0) throw const ApiException('Votre créneau est introuvable.', 404);
    final ancien = pris[i];
    pris[i] = CreneauPriere(
      heure: nouvelleHeure,
      minute: nouvelleMinute,
      rappelMinutes: ancien.rappelMinutes,
      memberId: ancien.memberId,
      prenom: ancien.prenom,
    );
  }

  @override
  Future<void> setRappelChainePriere({String? jour, int? rappelMinutes}) async {
    await _latence();
    _requireAuth();
    final cle = jour ?? _chainePriereAujourdHui ?? _jourCourantFaux();
    final pris = _chainePriereParJour[cle] ?? <CreneauPriere>[];
    final i = pris.indexWhere((c) => c.memberId == 'demo-m-001');
    if (i < 0) throw const ApiException('Votre créneau est introuvable.', 404);
    final a = pris[i];
    pris[i] = CreneauPriere(
      heure: a.heure,
      minute: a.minute,
      rappelMinutes: rappelMinutes,
      memberId: a.memberId,
      prenom: a.prenom,
    );
  }

  @override
  Future<List<ProgrammeChainePriere>> getProgrammesChainePriere({
    required String debut,
    required String fin,
  }) async {
    await _latence();
    _requireAuth();
    return _programmesChaine.values
        .where(
          (p) =>
              p.dateJour.compareTo(debut) >= 0 &&
              p.dateJour.compareTo(fin) <= 0,
        )
        .map((p) {
          final pris = (_chainePriereParJour[p.dateJour] ?? const []).length;
          final total = ((p.heureFin - p.heureDebut) * 60) ~/ p.dureeMinutes;
          return ProgrammeChainePriere(
            id: p.id,
            theme: p.theme,
            but: p.but,
            dateJour: p.dateJour,
            heureDebut: p.heureDebut,
            heureFin: p.heureFin,
            dureeMinutes: p.dureeMinutes,
            publie: p.publie,
            couverts: pris,
            total: total,
            trous: total - pris,
          );
        })
        .toList()
      ..sort((a, b) => a.dateJour.compareTo(b.dateJour));
  }

  @override
  Future<void> creerProgrammeChainePriere({
    required String theme,
    String? but,
    required String dateDebut,
    required String dateFin,
    required int heureDebut,
    required int heureFin,
    required int dureeMinutes,
    required bool publie,
  }) async {
    await _latence();
    _requireAuth();
    var jour = DateTime.parse(dateDebut);
    final fin = DateTime.parse(dateFin);
    while (!jour.isAfter(fin)) {
      final cle =
          '${jour.year}-${jour.month.toString().padLeft(2, '0')}-${jour.day.toString().padLeft(2, '0')}';
      _programmesChaine[cle] = ProgrammeChainePriere(
        id: 'prog-$cle',
        theme: theme,
        but: but,
        dateJour: cle,
        heureDebut: heureDebut,
        heureFin: heureFin,
        dureeMinutes: dureeMinutes,
        publie: publie,
      );
      jour = jour.add(const Duration(days: 1));
    }
  }

  @override
  Future<void> setProgrammeChainePublie(String id, bool publie) async {
    await _latence();
    _requireAuth();
    for (final cle in _programmesChaine.keys.toList()) {
      final p = _programmesChaine[cle]!;
      if (p.id == id) {
        _programmesChaine[cle] = ProgrammeChainePriere(
          id: p.id,
          theme: p.theme,
          but: p.but,
          dateJour: p.dateJour,
          heureDebut: p.heureDebut,
          heureFin: p.heureFin,
          dureeMinutes: p.dureeMinutes,
          publie: publie,
        );
      }
    }
  }

  @override
  Future<MessageInterne> createMessageInterne({
    required String sujet,
    required String corps,
    String? destinataireId,
  }) async {
    await _latence();
    _requireAuth();
    final message = MessageInterne(
      id: _nextId('message'),
      expediteurId: _user?.id ?? 'demo-user-admin',
      destinataireId: destinataireId,
      sujet: sujet,
      corps: corps,
      lu: false,
      createdAt: DateTime.now(),
    );
    _data.messages.add(message);
    _tag(message.id);
    return message;
  }

  // -- Suivi pastoral ----------------------------------------------------------

  @override
  Future<List<ParcoursNouveau>> getParcoursNouveaux({String? etape}) async {
    await _latence();
    _requireAuth();
    var list = _data.parcours;
    list = _visible(list, (e) => e.id);
    if (etape != null && etape.isNotEmpty) {
      list = list.where((p) => p.etape == etape).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<ParcoursNouveau> createParcoursNouveau({
    required String memberId,
    String etape = 'accueil',
    String? note,
  }) async {
    await _latence();
    _requireAuth();
    final parcours = ParcoursNouveau(
      id: _nextId('parcours'),
      memberId: memberId,
      etape: etape,
      note: note,
      createdAt: DateTime.now(),
    );
    _data.parcours.add(parcours);
    _tag(parcours.id);
    return parcours;
  }

  @override
  Future<ParcoursNouveau> setParcoursEtape(String id, String etape) async {
    await _latence();
    _requireAuth();
    final i = _data.parcours.indexWhere((p) => p.id == id);
    if (i < 0) throw const ApiException('Parcours introuvable (démo).');
    final p = _data.parcours[i];
    final maj = ParcoursNouveau(
      id: p.id,
      memberId: p.memberId,
      etape: etape,
      dateEtape: p.dateEtape,
      note: p.note,
      createdAt: p.createdAt,
    );
    _data.parcours[i] = maj;
    return maj;
  }

  @override
  Future<List<AlerteRadar>> getRadarAbsences({int seuil = 3}) async {
    await _latence();
    _requireAuth();
    // Démo : le seed ne suit pas de série d'absences, le radar est vide.
    return const [];
  }

  @override
  Future<List<RendezVous>> getRendezVousAdmin({String? statut}) async {
    await _latence();
    _requireAuth();
    // Démo : aucune demande stockée côté démo.
    return const [];
  }

  @override
  Future<RendezVous> setRendezVousStatut(
    String id,
    String statut, {
    String? creneau,
  }) async {
    await _latence();
    _requireAuth();
    throw const ApiException('Rendez-vous introuvable (démo).');
  }

  @override
  Future<List<CreneauPasteur>> getCreneauxPasteur() async {
    await _latence();
    _requireAuth();
    return List.of(_creneaux);
  }

  @override
  Future<CreneauPasteur> createCreneau({
    required String periode,
    required String libelle,
  }) async {
    await _latence();
    _requireAuth();
    final creneau = CreneauPasteur(
      id: 'demo-creneau-${DateTime.now().millisecondsSinceEpoch}',
      periode: periode,
      libelle: libelle,
      createdAt: DateTime.now(),
    );
    _creneaux.add(creneau);
    return creneau;
  }

  @override
  Future<CreneauPasteur> updateCreneau(
    String id, {
    String? periode,
    String? libelle,
    bool? actif,
  }) async {
    await _latence();
    _requireAuth();
    final index = _creneaux.indexWhere((c) => c.id == id);
    if (index == -1) {
      throw const ApiException('Créneau introuvable (démo).');
    }
    final ancien = _creneaux[index];
    final modifie = CreneauPasteur(
      id: ancien.id,
      periode: periode ?? ancien.periode,
      libelle: libelle ?? ancien.libelle,
      actif: actif ?? ancien.actif,
      createdAt: ancien.createdAt,
    );
    _creneaux[index] = modifie;
    return modifie;
  }

  @override
  Future<void> deleteCreneau(String id) async {
    await _latence();
    _requireAuth();
    _creneaux.removeWhere((c) => c.id == id);
  }

  @override
  Future<List<Accompagnement>> getCasOuverts({
    String type = 'difficulte',
    String? priorite,
  }) async {
    await _latence();
    _requireAuth();
    const ordre = {'urgente': 0, 'haute': 1, 'normale': 2, 'basse': 3};
    var list =
        _data.accompagnements.where((a) => a.statut == 'en_cours').toList();
    list = _visible(list, (e) => e.id);
    if (type != 'tous') {
      list = list.where((a) => a.type == type).toList();
    }
    if (priorite != null && priorite.isNotEmpty) {
      list = list.where((a) => a.priorite == priorite).toList();
    }
    list.sort((a, b) {
      final pa = ordre[a.priorite] ?? 2;
      final pb = ordre[b.priorite] ?? 2;
      if (pa != pb) return pa.compareTo(pb);
      final ca = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cb = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return ca.compareTo(cb);
    });
    return List.unmodifiable(list);
  }

  /// Rencontres créées en démo (pas de seed).
  final List<RencontreAccompagnement> _rencontres = [];

  @override
  Future<List<RencontreAccompagnement>> getRencontresAccompagnement(
    String accompagnementId,
  ) async {
    await _latence();
    _requireAuth();
    final list =
        _rencontres
            .where((r) => r.accompagnementId == accompagnementId)
            .toList()
          ..sort((a, b) => b.dateRencontre.compareTo(a.dateRencontre));
    return List.unmodifiable(list);
  }

  @override
  Future<RencontreAccompagnement> createRencontreAccompagnement({
    required String accompagnementId,
    required String dateRencontre,
    String? note,
  }) async {
    await _latence();
    _requireAuth();
    final rencontre = RencontreAccompagnement(
      id: _nextId('rencontre'),
      accompagnementId: accompagnementId,
      dateRencontre: dateRencontre,
      note: note,
      createdAt: DateTime.now(),
    );
    _rencontres.add(rencontre);
    _tag(rencontre.id);
    return rencontre;
  }

  @override
  Future<Accompagnement> setAccompagnementPriorite(
    String id,
    String priorite,
  ) async {
    await _latence();
    _requireAuth();
    final i = _data.accompagnements.indexWhere((a) => a.id == id);
    if (i < 0) throw const ApiException('Accompagnement introuvable (démo).');
    final a = _data.accompagnements[i];
    final maj = Accompagnement(
      id: a.id,
      memberId: a.memberId,
      type: a.type,
      accompagnateurId: a.accompagnateurId,
      description: a.description,
      priorite: priorite,
      statut: a.statut,
      createdAt: a.createdAt,
    );
    _data.accompagnements[i] = maj;
    return maj;
  }

  @override
  Future<List<VisitePastorale>> getVisitesPastorales({
    String? statut,
    String? type,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.visites;
    list = _visible(list, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((v) => v.statut == statut).toList();
    }
    if (type != null && type.isNotEmpty) {
      list = list.where((v) => v.type == type).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<VisitePastorale> createVisitePastorale({
    required String memberId,
    required String dateVisite,
    String? motif,
    String? compteRendu,
    String? type,
    String? lieu,
  }) async {
    await _latence();
    _requireAuth();
    final visite = VisitePastorale(
      id: _nextId('visite'),
      memberId: memberId,
      dateVisite: dateVisite,
      motif: motif,
      compteRendu: compteRendu,
      type: type,
      lieu: lieu,
      statut: 'planifiee',
      createdAt: DateTime.now(),
    );
    _data.visites.add(visite);
    _tag(visite.id);
    return visite;
  }

  @override
  Future<List<Accompagnement>> getAccompagnements({
    String? type,
    String? statut,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.accompagnements;
    list = _visible(list, (e) => e.id);
    if (type != null && type.isNotEmpty) {
      list = list.where((a) => a.type == type).toList();
    }
    if (statut != null && statut.isNotEmpty) {
      list = list.where((a) => a.statut == statut).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Accompagnement> createAccompagnement({
    required String memberId,
    required String type,
    String? description,
    String priorite = 'normale',
  }) async {
    await _latence();
    _requireAuth();
    final accompagnement = Accompagnement(
      id: _nextId('accompagnement'),
      memberId: memberId,
      type: type,
      description: description,
      priorite: priorite,
      statut: 'en_cours',
      createdAt: DateTime.now(),
    );
    _data.accompagnements.add(accompagnement);
    _tag(accompagnement.id);
    return accompagnement;
  }

  // -- Serviteurs --------------------------------------------------------------

  @override
  Future<List<Serviteur>> getServiteurs({String? departementId}) async {
    await _latence();
    _requireAuth();
    var list = _data.serviteurs;
    list = _visible(list, (e) => e.id);
    if (departementId != null && departementId.isNotEmpty) {
      list = list.where((s) => s.departementId == departementId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Serviteur> createServiteur({
    required String memberId,
    required String departementId,
    String role = 'serviteur',
    String? disponibilite,
  }) async {
    await _latence();
    _requireAuth();
    final serviteur = Serviteur(
      id: _nextId('serviteur'),
      memberId: memberId,
      departementId: departementId,
      role: role,
      disponibilite: disponibilite,
      createdAt: DateTime.now(),
    );
    _data.serviteurs.add(serviteur);
    _tag(serviteur.id);
    return serviteur;
  }

  @override
  Future<void> deleteServiteur(String id) async {
    await _latence();
    _requireAuth();
    _data.serviteurs.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<PlanningServiteur>> getPlanningServiteurs() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.planning, (e) => e.id));
  }

  @override
  Future<PlanningServiteur> createPlanningServiteur({
    required String serviteurId,
    required String dateService,
    String? culteId,
    String? roleService,
  }) async {
    await _latence();
    _requireAuth();
    final item = PlanningServiteur(
      id: _nextId('planning'),
      serviteurId: serviteurId,
      culteId: culteId,
      dateService: dateService,
      roleService: roleService,
      statut: 'prevu',
      createdAt: DateTime.now(),
    );
    _data.planning.add(item);
    _tag(item.id);
    return item;
  }

  // -- Enfants et jeunesse ------------------------------------------------------

  @override
  Future<List<ClasseEnfant>> getClassesEnfants() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.classesEnfants, (e) => e.id));
  }

  @override
  Future<ClasseEnfant> createClasseEnfant({
    required String nom,
    int? ageMin,
    int? ageMax,
    String? salle,
  }) async {
    await _latence();
    _requireAuth();
    final classe = ClasseEnfant(
      id: _nextId('classe'),
      nom: nom,
      ageMin: ageMin,
      ageMax: ageMax,
      salle: salle,
      createdAt: DateTime.now(),
    );
    _data.classesEnfants.add(classe);
    _tag(classe.id);
    return classe;
  }

  @override
  Future<void> deleteClasseEnfant(String id) async {
    await _latence();
    _requireAuth();
    _data.classesEnfants.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<AutorisationSortie>> getAutorisationsSorties({
    String? statut,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.autorisations;
    list = _visible(list, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((a) => a.statut == statut).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<AutorisationSortie> createAutorisationSortie({
    required String enfantMemberId,
    required String activite,
    required String dateSortie,
    String? parentMemberId,
  }) async {
    await _latence();
    _requireAuth();
    final autorisation = AutorisationSortie(
      id: _nextId('autorisation'),
      enfantMemberId: enfantMemberId,
      parentMemberId: parentMemberId,
      activite: activite,
      dateSortie: dateSortie,
      statut: 'en_attente',
      createdAt: DateTime.now(),
    );
    _data.autorisations.add(autorisation);
    _tag(autorisation.id);
    return autorisation;
  }

  @override
  Future<AutorisationSortie> setAutorisationStatut(
    String id,
    String statut,
  ) async {
    await _latence();
    _requireAuth();
    final i = _data.autorisations.indexWhere((a) => a.id == id);
    if (i < 0) throw const ApiException('Autorisation introuvable (démo).');
    final a = _data.autorisations[i];
    final maj = AutorisationSortie(
      id: a.id,
      enfantMemberId: a.enfantMemberId,
      parentMemberId: a.parentMemberId,
      activite: a.activite,
      dateSortie: a.dateSortie,
      statut: statut,
      createdAt: a.createdAt,
    );
    _data.autorisations[i] = maj;
    return maj;
  }

  @override
  Future<List<ActiviteJeunesse>> getActivitesJeunesse() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.activitesJeunesse, (e) => e.id));
  }

  @override
  Future<ActiviteJeunesse> createActiviteJeunesse({
    required String titre,
    required String dateActivite,
    String? description,
    String? lieu,
    String? responsableMemberId,
  }) async {
    await _latence();
    _requireAuth();
    final activite = ActiviteJeunesse(
      id: _nextId('activite'),
      titre: titre,
      description: description,
      dateActivite: dateActivite,
      lieu: lieu,
      responsableMemberId: responsableMemberId,
      createdAt: DateTime.now(),
    );
    _data.activitesJeunesse.add(activite);
    _tag(activite.id);
    return activite;
  }

  // -- Check-ins enfants, double QR ECODIM (repli démo : liste vide, sans effet) --

  @override
  Future<List<EnfantEcodim>> getEnfantsEcodim() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_enfantsEcodim, (e) => e.id));
  }

  @override
  Future<EnfantEcodim> createEnfantEcodim({
    required String nom,
    String? classe,
    String? parentNom,
    String? telephone,
  }) async {
    await _latence();
    _requireAuth();
    final enfant = EnfantEcodim(
      id: _nextId('enfant-ecodim'),
      nom: nom,
      classe: classe,
      parentNom: parentNom,
      telephone: telephone,
      createdAt: DateTime.now(),
    );
    _enfantsEcodim.add(enfant);
    _tag(enfant.id);
    return enfant;
  }

  @override
  Future<EnfantEcodim> setEnfantEcodimPresent(
    String id, {
    required bool present,
    String? culteId,
  }) async {
    await _latence();
    _requireAuth();
    final index = _enfantsEcodim.indexWhere(
      (e) => e.id == id && _visible([e], (x) => x.id).isNotEmpty,
    );
    if (index < 0) {
      throw const ApiException(
        'Enfant Écodim introuvable (démo).',
        404,
        'not_found',
      );
    }
    final ancien = _enfantsEcodim[index];
    final enfant = EnfantEcodim(
      id: ancien.id,
      nom: ancien.nom,
      classe: ancien.classe,
      parentNom: ancien.parentNom,
      telephone: ancien.telephone,
      present: present,
      culteId: culteId ?? ancien.culteId,
      createdAt: ancien.createdAt,
    );
    _enfantsEcodim[index] = enfant;
    return enfant;
  }

  @override
  Future<void> deleteEnfantEcodim(String id) async {
    await _latence();
    _requireAuth();
    _enfantsEcodim.removeWhere(
      (e) => e.id == id && _visible([e], (x) => x.id).isNotEmpty,
    );
    _itemChurch.remove(id);
  }

  @override
  Future<CheckinEnfant> checkinEnfant({
    required String enfantMemberId,
    required String parentMemberId,
    required String codeParent,
    required String codeEnfant,
    String? salle,
    String? allergie,
    String? culteId,
  }) async {
    throw const ApiException('Check-in enfants non disponible en démo.');
  }

  @override
  Future<CheckinEnfant> sortieEnfant({
    required String checkinId,
    required String codeEnfant,
    required String codeParent,
    required String secretSortie,
  }) async {
    throw const ApiException('Sortie enfants non disponible en démo.');
  }

  @override
  Future<CheckinEnfant> alerteCheckinEnfant({
    required String checkinId,
    required String message,
  }) async {
    throw const ApiException('Alerte silencieuse non disponible en démo.');
  }

  @override
  Future<List<CheckinEnfant>> getCheckinsEnfantsJour({String? salle}) async {
    await _latence();
    _requireAuth();
    return const <CheckinEnfant>[];
  }

  // -- Enseignements audio (lot 9), état en mémoire pour les tests ----------

  /// Enseignements audio de test, semés par les tests du lot 9.
  final List<EnseignementAudio> enseignementsAudioTest = [];

  /// Pack capacité choisi à l'inscription de test.
  int? packCapaciteInscriptionTest;
  String? typeOrganisationInscriptionTest;

  /// Commandes de pack de test en attente de paiement.
  final List<PackEnAttente> packsEnAttenteTest = [];

  /// Packs actifs de test, en Go, portés par la mère.
  List<int> packsAudioTestGo = [];

  /// Catalogue de test. Par défaut, prix à configurer, comme une
  /// grille plateforme encore vide.
  List<PackCatalogue> cataloguePacksTest = const [
    PackCatalogue(tailleGo: 5),
    PackCatalogue(tailleGo: 10),
    PackCatalogue(tailleGo: 25),
  ];

  /// Détail du pool de test, mère et annexes.
  List<EglisePoolDetail> detailPoolTest = const [];

  /// Utilisation du pool forcée pour les tests de jauge, en octets.
  /// Null, somme des enseignements de test.
  int? utilisePoolTestOctets;

  /// Stockage de test. Faux simule R2 non configuré.
  bool stockageAudioTestDisponible = true;

  String planCodePoolTest = 'base';
  int? basePoolTestOctets;

  QuotaAudio _espacePoolTest() {
    final base = basePoolTestOctets ?? 2 * 1024 * 1024 * 1024;
    final packs =
        packsAudioTestGo.fold<int>(0, (somme, go) => somme + go) *
        1024 *
        1024 *
        1024;
    final quota = base + packs;
    final utilise =
        utilisePoolTestOctets ??
        enseignementsAudioTest.fold<int>(
          0,
          (somme, e) => somme + (e.audioTailleOctets ?? 0),
        );
    return QuotaAudio(
      utiliseOctets: utilise,
      quotaOctets: quota,
      restantOctets: (quota - utilise).clamp(0, quota),
      baseOctets: base,
      packsOctets: packs,
      alerte80: quota > 0 && utilise / quota >= 0.8,
      estMere: estMerePoolTest,
      demandesEspace: demandesEspaceTest,
      pays: 'CI',
      devise: 'FCFA',
      utiliseEgliseOctets: utilise,
      packsEnAttente: List.unmodifiable(packsEnAttenteTest),
      packsActifs: [
        for (var i = 0; i < packsAudioTestGo.length; i++)
          PackActif(id: 'pack-test-$i', tailleGo: packsAudioTestGo[i]),
      ],
      cataloguePacks: cataloguePacksTest,
      detailEglises: detailPoolTest,
      planCode: planCodePoolTest,
    );
  }

  @override
  Future<EnseignementsAudioPage> getEnseignementsAudio() async {
    await _latence();
    _requireAuth();
    return EnseignementsAudioPage(
      items: List.unmodifiable(enseignementsAudioTest),
      quota: _espacePoolTest(),
      stockageDisponible: stockageAudioTestDisponible,
    );
  }

  bool estMerePoolTest = true;
  List<DemandeEspace> demandesEspaceTest = [];
  @override
  Future<QuotaAudio> poserLimiteAnnexeAudio(
    String churchId,
    int? limiteOctets, {
    int reserveOctets = 0,
  }) async {
    await _latence();
    _requireAuth();
    detailPoolTest = [
      for (final e in detailPoolTest)
        if (e.churchId == churchId)
          EglisePoolDetail(
            churchId: e.churchId,
            nom: e.nom,
            estMere: e.estMere,
            utiliseOctets: e.utiliseOctets,
            limiteOctets: limiteOctets,
            reserveOctets: reserveOctets,
            restantOctets:
                limiteOctets == null
                    ? null
                    : (limiteOctets - e.utiliseOctets).clamp(0, limiteOctets),
          )
        else
          e,
    ];
    return _espacePoolTest();
  }

  @override
  Future<void> demanderEspaceAudio(int demandeOctets) async {
    demandesEspaceTest = [
      DemandeEspace(
        id: 'demande-test',
        churchId: 'tutelle',
        nom: 'Tutelle',
        demandeOctets: demandeOctets,
      ),
    ];
  }

  @override
  Future<QuotaAudio> repondreDemandeEspaceAudio(
    String id,
    bool accepter,
  ) async {
    demandesEspaceTest = [
      for (final d in demandesEspaceTest)
        DemandeEspace(
          id: d.id,
          churchId: d.churchId,
          nom: d.nom,
          demandeOctets: d.demandeOctets,
          statut: accepter ? 'acceptee' : 'refusee',
        ),
    ];
    return _espacePoolTest();
  }

  @override
  Future<EnseignementAudio> publierEnseignementAudio({
    required String titre,
    required String datePredication,
    String? orateur,
    int? dureeSecondes,
    required String audioBase64,
    String visibilite = 'membres',
  }) async {
    await _latence();
    _requireAuth();
    final enseignement = EnseignementAudio(
      id: _nextId('enseignement-audio'),
      titre: titre,
      orateur: orateur,
      datePredication: datePredication,
      dureeSecondes: dureeSecondes,
      audioMime: 'audio/mpeg',
      audioTailleOctets: (audioBase64.length * 3) ~/ 4,
      statut: 'publie',
      visibilite: visibilite,
      createdAt: DateTime.now(),
    );
    enseignementsAudioTest.insert(0, enseignement);
    return enseignement;
  }

  @override
  Future<EnseignementAudio> modererEnseignementAudio(
    String id,
    String statut,
  ) async {
    await _latence();
    _requireAuth();
    final index = enseignementsAudioTest.indexWhere((e) => e.id == id);
    if (index < 0) throw const ApiException('Enseignement introuvable.');
    final ancien = enseignementsAudioTest[index];
    final modifie = EnseignementAudio(
      id: ancien.id,
      titre: ancien.titre,
      orateur: ancien.orateur,
      datePredication: ancien.datePredication,
      dureeSecondes: ancien.dureeSecondes,
      audioMime: ancien.audioMime,
      audioTailleOctets: ancien.audioTailleOctets,
      statut: statut,
      visibilite: ancien.visibilite,
      aAudio: ancien.aAudio,
      createdAt: ancien.createdAt,
    );
    enseignementsAudioTest[index] = modifie;
    return modifie;
  }

  @override
  Future<EnseignementAudio> setVisibiliteEnseignementAudio(
    String id,
    String visibilite,
  ) async {
    await _latence();
    _requireAuth();
    final index = enseignementsAudioTest.indexWhere((e) => e.id == id);
    if (index < 0) throw const ApiException('Enseignement introuvable.');
    final ancien = enseignementsAudioTest[index];
    final modifie = EnseignementAudio(
      id: ancien.id,
      titre: ancien.titre,
      orateur: ancien.orateur,
      datePredication: ancien.datePredication,
      dureeSecondes: ancien.dureeSecondes,
      audioMime: ancien.audioMime,
      audioTailleOctets: ancien.audioTailleOctets,
      statut: ancien.statut,
      visibilite: visibilite,
      aAudio: ancien.aAudio,
      createdAt: ancien.createdAt,
    );
    enseignementsAudioTest[index] = modifie;
    return modifie;
  }

  @override
  Future<void> supprimerEnseignementAudio(String id) async {
    await _latence();
    _requireAuth();
    enseignementsAudioTest.removeWhere((e) => e.id == id);
  }

  @override
  String urlAudioEnseignement(EnseignementAudio enseignement) =>
      'https://exemple.test/enseignements-audio/${enseignement.id}/audio';

  @override
  String urlTelechargementEnseignement(EnseignementAudio enseignement) =>
      'https://exemple.test/enseignements-audio/${enseignement.id}/audio?telecharger=1';

  // -- Médias et enseignements ---------------------------------------------------

  @override
  Future<List<Predication>> getPredications() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.predications, (e) => e.id));
  }

  @override
  Future<Predication> createPredication({
    required String titre,
    required String datePredication,
    String? orateur,
    String? serie,
    String? urlAudio,
    String? urlVideo,
  }) async {
    await _latence();
    _requireAuth();
    final predication = Predication(
      id: _nextId('predication'),
      titre: titre,
      orateur: orateur,
      datePredication: datePredication,
      serie: serie,
      urlAudio: urlAudio,
      urlVideo: urlVideo,
      createdAt: DateTime.now(),
    );
    _data.predications.add(predication);
    _tag(predication.id);
    return predication;
  }

  @override
  Future<List<PlanLecture>> getPlansLecture() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.plansLecture, (e) => e.id));
  }

  @override
  Future<PlanLecture> createPlanLecture({
    required String nom,
    String? description,
    int? dureeJours,
  }) async {
    await _latence();
    _requireAuth();
    final plan = PlanLecture(
      id: _nextId('plan'),
      nom: nom,
      description: description,
      dureeJours: dureeJours,
      createdAt: DateTime.now(),
    );
    _data.plansLecture.add(plan);
    _tag(plan.id);
    return plan;
  }

  @override
  Future<List<Livre>> getLivres() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.livres, (e) => e.id));
  }

  @override
  Future<Livre> createLivre({
    required String titre,
    String? auteur,
    String? categorie,
    int exemplaires = 1,
  }) async {
    await _latence();
    _requireAuth();
    final livre = Livre(
      id: _nextId('livre'),
      titre: titre,
      auteur: auteur,
      categorie: categorie,
      exemplaires: exemplaires,
      createdAt: DateTime.now(),
    );
    _data.livres.add(livre);
    _tag(livre.id);
    return livre;
  }

  @override
  Future<void> deleteLivre(String id) async {
    await _latence();
    _requireAuth();
    _data.livres.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<PretLivre>> getPretsLivres({String? statut}) async {
    await _latence();
    _requireAuth();
    var list = _data.pretsLivres;
    list = _visible(list, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((p) => p.statut == statut).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<PretLivre> createPretLivre({
    required String livreId,
    required String memberId,
    String? dateRetourPrevue,
  }) async {
    await _latence();
    _requireAuth();
    final pret = PretLivre(
      id: _nextId('pret'),
      livreId: livreId,
      memberId: memberId,
      datePret: DateTime.now().toIso8601String().substring(0, 10),
      dateRetourPrevue: dateRetourPrevue,
      statut: 'en_cours',
      createdAt: DateTime.now(),
    );
    _data.pretsLivres.add(pret);
    _tag(pret.id);
    return pret;
  }

  @override
  Future<PretLivre> rendreLivre(String id) async {
    await _latence();
    _requireAuth();
    final i = _data.pretsLivres.indexWhere((p) => p.id == id);
    if (i < 0) throw const ApiException('Prêt introuvable (démo).');
    final p = _data.pretsLivres[i];
    final maj = PretLivre(
      id: p.id,
      livreId: p.livreId,
      memberId: p.memberId,
      datePret: p.datePret,
      dateRetourPrevue: p.dateRetourPrevue,
      dateRetour: DateTime.now().toIso8601String().substring(0, 10),
      statut: 'rendu',
      createdAt: p.createdAt,
    );
    _data.pretsLivres[i] = maj;
    return maj;
  }

  // -- Bible et école biblique (tranche T9, démo) ------------------------------
  // La Bible est lue depuis les assets bundlés (LSG 1910 et KJV, domaine
  // public), la concordance Strong et le dictionnaire aussi ; l'école
  // biblique vit en mémoire, sur le seed de démo.

  /// Canon (métadonnées des 66 livres) lu depuis l'asset livres.json,
  /// par version (lsg1910, kjv).
  final Map<String, List<LivreBible>> _canonBible = {};

  /// Livres déjà chargés depuis les assets (« version:CODE » -> contenu).
  final Map<String, LivreBibleAsset> _livresBible = {};

  /// Lexiques Strong déjà chargés (grec, hebreu).
  final Map<String, Map<String, dynamic>> _lexiquesStrong = {};

  /// Dictionnaires déjà chargés (fra, eng).
  final Map<String, List<ArticleDictionnaire>> _dictionnaires = {};

  Future<List<LivreBible>> _canon({String version = 'lsg1910'}) async {
    final enCache = _canonBible[version];
    if (enCache != null) return enCache;
    final brut = await rootBundle.loadString(
      'assets/bible/$version/livres.json',
    );
    final liste =
        (jsonDecode(brut) as List)
            .map((e) => LivreBible.fromJson(e as Map<String, dynamic>))
            .toList();
    _canonBible[version] = liste;
    return liste;
  }

  Future<LivreBibleAsset> _livreBible(
    String code, {
    String version = 'lsg1910',
  }) async {
    final maj = code.toUpperCase();
    final cle = '$version:$maj';
    final enCache = _livresBible[cle];
    if (enCache != null) return enCache;
    final brut = await rootBundle.loadString('assets/bible/$version/$maj.json');
    final livre = LivreBibleAsset.fromJson(
      jsonDecode(brut) as Map<String, dynamic>,
    );
    _livresBible[cle] = livre;
    return livre;
  }

  Future<Map<String, dynamic>> _lexiqueStrong(String langue) async {
    final enCache = _lexiquesStrong[langue];
    if (enCache != null) return enCache;
    final fichier =
        langue == 'hebreu' ? 'strong-hébreu.json' : 'strong-grec.json';
    final brut = await rootBundle.loadString('assets/bible/strong/$fichier');
    final lexique = Map<String, dynamic>.from(
      jsonDecode(brut) as Map<String, dynamic>,
    );
    _lexiquesStrong[langue] = lexique;
    return lexique;
  }

  Future<List<ArticleDictionnaire>> _dictionnaire({
    String langue = 'fra',
  }) async {
    final enCache = _dictionnaires[langue];
    if (enCache != null) return enCache;
    final brut = await rootBundle.loadString(
      'assets/bible/dictionnaire/dictionnaire-$langue.json',
    );
    // Le JSON bundlé est compact (clés « t » / « c ») ; l'API renvoie
    // « titre » / « texte » — on traduit ici.
    final articles =
        (jsonDecode(brut) as List).map((e) {
          final entree = e as Map<String, dynamic>;
          return ArticleDictionnaire(
            titre: entree['t'] as String,
            texte: entree['c'] as String,
          );
        }).toList();
    _dictionnaires[langue] = articles;
    return articles;
  }

  /// Normalisation insensible à la casse et aux accents (recherche démo).
  String _normaliser(String texte) {
    const accents = {
      'à': 'a',
      'á': 'a',
      'â': 'a',
      'ä': 'a',
      'è': 'e',
      'é': 'e',
      'ê': 'e',
      'ë': 'e',
      'î': 'i',
      'ï': 'i',
      'ô': 'o',
      'ö': 'o',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    final bas = texte.toLowerCase();
    final tampon = StringBuffer();
    for (var i = 0; i < bas.length; i++) {
      tampon.write(accents[bas[i]] ?? bas[i]);
    }
    return tampon.toString();
  }

  @override
  Future<List<VersionBible>> getVersionsBible() async {
    await _latence();
    _requireAuth();
    // Totaux de versets vérifiés à la source (eBible.org) : LS1910
    // 31 170 versets, KJV 31 102 versets (voir SOURCES.md).
    const versets = {'lsg1910': 31170, 'kjv': 31102};
    const noms = {'lsg1910': 'Louis Segond 1910', 'kjv': 'King James Version'};
    const langues = {'lsg1910': 'fr', 'kjv': 'en'};
    final versions = <VersionBible>[];
    for (final id in ['lsg1910', 'kjv']) {
      final livres = await _canon(version: id);
      versions.add(
        VersionBible(
          id: id,
          nom: noms[id]!,
          langue: langues[id]!,
          livres: livres.length,
          versets: versets[id]!,
        ),
      );
    }
    return versions;
  }

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(await _canon(version: version));
  }

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async {
    await _latence();
    _requireAuth();
    final livre = await _livreBible(code, version: version);
    if (chapitre < 1 || chapitre > livre.chapitres.length) {
      throw const ApiException('Chapitre introuvable (démo).');
    }
    return livre.chapitre(chapitre);
  }

  @override
  Future<List<ResultatRechercheBible>> rechercherBible(
    String terme, {
    String version = 'lsg1910',
  }) async {
    await _latence();
    _requireAuth();
    final aiguille = _normaliser(terme.trim());
    if (aiguille.length < 2) {
      throw const ApiException('Recherche : au moins 2 caractères (démo).');
    }
    final resultats = <ResultatRechercheBible>[];
    for (final meta in await _canon(version: version)) {
      final livre = await _livreBible(meta.code, version: version);
      for (var c = 0; c < livre.chapitres.length; c++) {
        final chapitre = livre.chapitres[c];
        for (var v = 0; v < chapitre.length; v++) {
          if (_normaliser(chapitre[v]).contains(aiguille)) {
            resultats.add(
              ResultatRechercheBible(
                livre: livre.nom,
                code: livre.code,
                chapitre: c + 1,
                verset: v + 1,
                texte: chapitre[v],
              ),
            );
            if (resultats.length >= 50) return resultats;
          }
        }
      }
    }
    return resultats;
  }

  @override
  Future<EntreeStrong> getEntreeStrong(String numero) async {
    await _latence();
    _requireAuth();
    final maj = numero.trim().toUpperCase();
    if (!RegExp(r'^[GH][0-9]{1,4}$').hasMatch(maj)) {
      throw const ApiException('Numéro Strong invalide (démo).');
    }
    final lexique = await _lexiqueStrong(
      maj.startsWith('H') ? 'hebreu' : 'grec',
    );
    final brut = lexique[maj] as Map<String, dynamic>?;
    if (brut == null) {
      throw const ApiException('Entrée Strong introuvable (démo).');
    }
    return EntreeStrong(
      numero: maj,
      langue: maj.startsWith('H') ? 'hebreu' : 'grec',
      lemma: brut['lemma'] as String,
      translit:
          (brut['translit'] as String?) ?? (brut['xlit'] as String?) ?? '',
      pron: brut['pron'] as String?,
      derivation: brut['derivation'] as String?,
      strongsDef: brut['strongs_def'] as String?,
      kjvDef: brut['kjv_def'] as String?,
    );
  }

  @override
  Future<List<EntreeStrong>> rechercherStrong(String terme) async {
    await _latence();
    _requireAuth();
    final aiguille = _normaliser(terme.trim());
    if (aiguille.length < 2) {
      throw const ApiException('Recherche : au moins 2 caractères (démo).');
    }
    final resultats = <EntreeStrong>[];
    final numero = terme.trim().toUpperCase();
    if (RegExp(r'^[GH][0-9]{1,4}$').hasMatch(numero)) {
      try {
        resultats.add(await getEntreeStrong(numero));
      } on ApiException {
        // Numéro absent : on continue avec la recherche par mot.
      }
    }
    for (final langue in ['hebreu', 'grec']) {
      final lexique = await _lexiqueStrong(langue);
      for (final entree in lexique.entries) {
        if (resultats.length >= 50) return resultats;
        if (entree.key == numero) continue;
        final brut = entree.value as Map<String, dynamic>;
        final champs = [
          brut['lemma'] as String? ?? '',
          (brut['translit'] as String?) ?? (brut['xlit'] as String?) ?? '',
          brut['strongs_def'] as String? ?? '',
          brut['kjv_def'] as String? ?? '',
        ];
        if (champs.any((c) => _normaliser(c).contains(aiguille))) {
          resultats.add(
            EntreeStrong(
              numero: entree.key,
              langue: langue,
              lemma: brut['lemma'] as String,
              translit:
                  (brut['translit'] as String?) ??
                  (brut['xlit'] as String?) ??
                  '',
              pron: brut['pron'] as String?,
              derivation: brut['derivation'] as String?,
              strongsDef: brut['strongs_def'] as String?,
              kjvDef: brut['kjv_def'] as String?,
            ),
          );
        }
      }
    }
    return resultats;
  }

  @override
  Future<ArticleDictionnaire> getArticleDictionnaire(
    String titre, {
    String langue = 'fra',
  }) async {
    await _latence();
    _requireAuth();
    final aiguille = titre.trim().toLowerCase();
    if (aiguille.isEmpty) {
      throw const ApiException('Titre d’article invalide (démo).');
    }
    final articles = await _dictionnaire(langue: langue);
    for (final article in articles) {
      if (article.titre.toLowerCase() == aiguille) return article;
    }
    throw const ApiException('Article introuvable (démo).');
  }

  @override
  Future<List<ArticleDictionnaire>> rechercherDictionnaire(
    String terme, {
    String langue = 'fra',
  }) async {
    await _latence();
    _requireAuth();
    final aiguille = _normaliser(terme.trim());
    if (aiguille.length < 2) {
      throw const ApiException('Recherche : au moins 2 caractères (démo).');
    }
    final articles = await _dictionnaire(langue: langue);
    final parTitre = <ArticleDictionnaire>[];
    final parTexte = <ArticleDictionnaire>[];
    for (final article in articles) {
      if (_normaliser(article.titre).contains(aiguille)) {
        parTitre.add(article);
      } else if (_normaliser(article.texte).contains(aiguille)) {
        parTexte.add(article);
      }
    }
    return [...parTitre, ...parTexte].take(50).toList();
  }

  @override
  Future<List<CoursEcole>> getCoursEcole() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.coursEcole, (e) => e.id));
  }

  @override
  Future<CoursEcole> createCoursEcole({
    required String titre,
    String? description,
    String? niveau,
    bool estBapteme = false,
    String groupeDureeType = 'temporaire',
    int groupeDureeMois = 3,
  }) async {
    await _latence();
    _requireAuth();
    final cours = CoursEcole(
      id: _nextId('cours'),
      titre: titre,
      description: description,
      niveau: niveau,
      createdAt: DateTime.now(),
      estBapteme: estBapteme,
      groupeDureeType: groupeDureeType,
      groupeDureeMois: groupeDureeMois,
    );
    _data.coursEcole.add(cours);
    _tag(cours.id);
    return cours;
  }

  @override
  Future<CoursEcole> updateCoursEcole(
    String id, {
    String? titre,
    String? description,
    String? niveau,
    bool? actif,
    bool? estBapteme,
    String? groupeDureeType,
    int? groupeDureeMois,
  }) async {
    await _latence();
    _requireAuth();
    final i = _data.coursEcole.indexWhere((c) => c.id == id);
    if (i < 0) throw const ApiException('Cours introuvable (démo).');
    final c = _data.coursEcole[i];
    final maj = CoursEcole(
      id: c.id,
      titre: titre ?? c.titre,
      description: description ?? c.description,
      niveau: niveau ?? c.niveau,
      actif: actif ?? c.actif,
      createdAt: c.createdAt,
      estBapteme: estBapteme ?? c.estBapteme,
      groupeDureeType: groupeDureeType ?? c.groupeDureeType,
      groupeDureeMois: groupeDureeMois ?? c.groupeDureeMois,
    );
    _data.coursEcole[i] = maj;
    return maj;
  }

  @override
  Future<void> deleteCoursEcole(String id) async {
    await _latence();
    _requireAuth();
    if (_data.leconsEcole.any((l) => l.coursId == id) ||
        _data.inscriptionsEcole.any((s) => s.coursId == id)) {
      throw const ApiException(
        'Ce cours a encore des leçons ou des inscriptions (démo).',
      );
    }
    _data.coursEcole.removeWhere((c) => c.id == id);
  }

  @override
  Future<List<LeconEcole>> getLeconsEcole({required String coursId}) async {
    await _latence();
    _requireAuth();
    final lecons =
        _data.leconsEcole.where((l) => l.coursId == coursId).toList()
          ..sort((a, b) => a.ordre.compareTo(b.ordre));
    return List.unmodifiable(_visible(lecons, (e) => e.id));
  }

  @override
  Future<LeconEcole> createLeconEcole({
    required String coursId,
    required int ordre,
    required String titre,
    String? contenu,
    String? referenceBiblique,
  }) async {
    await _latence();
    _requireAuth();
    if (!_data.coursEcole.any((c) => c.id == coursId)) {
      throw const ApiException('Cours introuvable (démo).');
    }
    if (_data.leconsEcole.any(
      (l) => l.coursId == coursId && l.ordre == ordre,
    )) {
      throw const ApiException(
        'L’ordre de cette leçon existe déjà dans ce cours (démo).',
      );
    }
    final lecon = LeconEcole(
      id: _nextId('lecon'),
      coursId: coursId,
      ordre: ordre,
      titre: titre,
      contenu: contenu,
      referenceBiblique: referenceBiblique,
      createdAt: DateTime.now(),
    );
    _data.leconsEcole.add(lecon);
    _tag(lecon.id);
    return lecon;
  }

  @override
  Future<LeconEcole> updateLeconEcole(
    String id, {
    int? ordre,
    String? titre,
    String? contenu,
    String? referenceBiblique,
  }) async {
    await _latence();
    _requireAuth();
    final i = _data.leconsEcole.indexWhere((l) => l.id == id);
    if (i < 0) throw const ApiException('Leçon introuvable (démo).');
    final l = _data.leconsEcole[i];
    final nouvelOrdre = ordre ?? l.ordre;
    if (_data.leconsEcole.any(
      (x) => x.coursId == l.coursId && x.ordre == nouvelOrdre && x.id != id,
    )) {
      throw const ApiException(
        'L’ordre de cette leçon existe déjà dans ce cours (démo).',
      );
    }
    final maj = LeconEcole(
      id: l.id,
      coursId: l.coursId,
      ordre: nouvelOrdre,
      titre: titre ?? l.titre,
      contenu: contenu ?? l.contenu,
      referenceBiblique: referenceBiblique ?? l.referenceBiblique,
      createdAt: l.createdAt,
    );
    _data.leconsEcole[i] = maj;
    return maj;
  }

  @override
  Future<void> deleteLeconEcole(String id) async {
    await _latence();
    _requireAuth();
    _data.leconsEcole.removeWhere((l) => l.id == id);
  }

  @override
  Future<List<InscriptionEcole>> getInscriptionsEcole({
    String? coursId,
    String? memberId,
  }) async {
    await _latence();
    _requireAuth();
    var liste = _data.inscriptionsEcole;
    if (coursId != null) {
      liste = liste.where((s) => s.coursId == coursId).toList();
    }
    if (memberId != null) {
      liste = liste.where((s) => s.memberId == memberId).toList();
    }
    return List.unmodifiable(_visible(liste, (e) => e.id));
  }

  @override
  Future<InscriptionEcole> inscrireEcole({
    required String coursId,
    String? memberId,
  }) async {
    await _latence();
    _requireAuth();
    final membre = memberId ?? 'demo-m-001';
    if (!_data.coursEcole.any((c) => c.id == coursId && c.actif)) {
      throw const ApiException('Cours introuvable ou fermé (démo).');
    }
    if (_data.inscriptionsEcole.any(
      (s) => s.coursId == coursId && s.memberId == membre,
    )) {
      throw const ApiException('Déjà inscrit à ce cours (démo).');
    }
    final inscription = InscriptionEcole(
      id: _nextId('insc'),
      coursId: coursId,
      memberId: membre,
      statut: 'inscrit',
      dateInscription: DateTime.now().toIso8601String().substring(0, 10),
      createdAt: DateTime.now(),
    );
    _data.inscriptionsEcole.add(inscription);
    _tag(inscription.id);
    return inscription;
  }

  @override
  Future<InscriptionEcole> updateInscriptionEcole({
    required String id,
    required String statut,
  }) async {
    await _latence();
    _requireAuth();
    if (statut == 'termine') {
      throw const ApiException(
        'Le statut « terminé » est posé automatiquement (démo).',
      );
    }
    final i = _data.inscriptionsEcole.indexWhere((s) => s.id == id);
    if (i < 0) throw const ApiException('Inscription introuvable (démo).');
    final s = _data.inscriptionsEcole[i];
    final maj = InscriptionEcole(
      id: s.id,
      coursId: s.coursId,
      memberId: s.memberId,
      statut: statut,
      dateInscription: s.dateInscription,
      createdAt: s.createdAt,
    );
    _data.inscriptionsEcole[i] = maj;
    return maj;
  }

  @override
  Future<void> deleteInscriptionEcole(String id) async {
    await _latence();
    _requireAuth();
    _data.inscriptionsEcole.removeWhere((s) => s.id == id);
    _data.progressionsEcole.remove(id);
  }

  @override
  Future<ProgressionCours> getProgressionEcole(String inscriptionId) async {
    await _latence();
    _requireAuth();
    final inscription = _data.inscriptionsEcole.firstWhere(
      (s) => s.id == inscriptionId,
      orElse: () => throw const ApiException('Inscription introuvable (démo).'),
    );
    final terminees = _data.progressionsEcole[inscriptionId] ?? <String>[];
    final lecons =
        _data.leconsEcole
            .where((l) => l.coursId == inscription.coursId)
            .toList()
          ..sort((a, b) => a.ordre.compareTo(b.ordre));
    final lignes =
        lecons
            .map(
              (l) => ProgressionLecon(
                id: l.id,
                ordre: l.ordre,
                titre: l.titre,
                referenceBiblique: l.referenceBiblique,
                termine: terminees.contains(l.id),
              ),
            )
            .toList();
    final total = lignes.length;
    final fait = lignes.where((l) => l.termine).length;
    return ProgressionCours(
      inscription: inscription,
      lecons: lignes,
      terminees: fait,
      total: total,
      pourcentage: total == 0 ? 0 : (fait * 100 / total).round(),
    );
  }

  @override
  Future<void> terminerLeconEcole({
    required String inscriptionId,
    required String leconId,
  }) async {
    await _latence();
    _requireAuth();
    final inscription = _data.inscriptionsEcole.firstWhere(
      (s) => s.id == inscriptionId,
      orElse: () => throw const ApiException('Inscription introuvable (démo).'),
    );
    final lecon = _data.leconsEcole.firstWhere(
      (l) => l.id == leconId,
      orElse: () => throw const ApiException('Leçon introuvable (démo).'),
    );
    if (lecon.coursId != inscription.coursId) {
      throw const ApiException(
        'Cette leçon n’appartient pas à ce cours (démo).',
      );
    }
    final terminees = _data.progressionsEcole.putIfAbsent(
      inscriptionId,
      () => [],
    );
    if (!terminees.contains(leconId)) terminees.add(leconId);
    final total =
        _data.leconsEcole.where((l) => l.coursId == inscription.coursId).length;
    if (total > 0 &&
        terminees.length >= total &&
        inscription.statut != 'termine') {
      final i = _data.inscriptionsEcole.indexWhere(
        (s) => s.id == inscriptionId,
      );
      _data.inscriptionsEcole[i] = InscriptionEcole(
        id: inscription.id,
        coursId: inscription.coursId,
        memberId: inscription.memberId,
        statut: 'termine',
        dateInscription: inscription.dateInscription,
        createdAt: inscription.createdAt,
      );
    }
  }

  // -- Biens et inventaire -------------------------------------------------------

  @override
  Future<List<Salle>> getSalles() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.salles, (e) => e.id));
  }

  @override
  Future<Salle> createSalle({
    required String nom,
    int? capacite,
    String? description,
  }) async {
    await _latence();
    _requireAuth();
    final salle = Salle(
      id: _nextId('salle'),
      nom: nom,
      capacite: capacite,
      description: description,
      createdAt: DateTime.now(),
    );
    _data.salles.add(salle);
    _tag(salle.id);
    return salle;
  }

  @override
  Future<void> deleteSalle(String id) async {
    await _latence();
    _requireAuth();
    _data.salles.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  @override
  Future<List<ReservationSalle>> getReservationsSalles({
    String? salleId,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.reservationsSalles;
    list = _visible(list, (e) => e.id);
    if (salleId != null && salleId.isNotEmpty) {
      list = list.where((r) => r.salleId == salleId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<ReservationSalle> createReservationSalle({
    required String salleId,
    required String titre,
    required String debut,
    required String fin,
    String? reservePar,
  }) async {
    await _latence();
    _requireAuth();
    final reservation = ReservationSalle(
      id: _nextId('reservation'),
      salleId: salleId,
      titre: titre,
      debut: debut,
      fin: fin,
      reservePar: reservePar,
      statut: 'confirmee',
      createdAt: DateTime.now(),
    );
    _data.reservationsSalles.add(reservation);
    _tag(reservation.id);
    return reservation;
  }

  @override
  Future<List<Materiel>> getMateriel({String? etat}) async {
    await _latence();
    _requireAuth();
    var list = _data.materiel;
    list = _visible(list, (e) => e.id);
    if (etat != null && etat.isNotEmpty) {
      list = list.where((m) => m.etat == etat).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Materiel> createMateriel({
    required String nom,
    String? categorie,
    int quantite = 1,
    String etat = 'bon',
    String? responsableMemberId,
  }) async {
    await _latence();
    _requireAuth();
    final item = Materiel(
      id: _nextId('materiel'),
      nom: nom,
      categorie: categorie,
      quantite: quantite,
      etat: etat,
      responsableMemberId: responsableMemberId,
      createdAt: DateTime.now(),
    );
    _data.materiel.add(item);
    _tag(item.id);
    return item;
  }

  @override
  Future<List<MaintenanceMateriel>> getMaintenanceMateriel({
    String? materielId,
  }) async {
    await _latence();
    _requireAuth();
    var list = _data.maintenances;
    list = _visible(list, (e) => e.id);
    if (materielId != null && materielId.isNotEmpty) {
      list = list.where((m) => m.materielId == materielId).toList();
    }
    return List.unmodifiable(list);
  }

  @override
  Future<MaintenanceMateriel> createMaintenanceMateriel({
    required String materielId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
  }) async {
    await _latence();
    _requireAuth();
    final maintenance = MaintenanceMateriel(
      id: _nextId('maintenance'),
      materielId: materielId,
      dateMaintenance: dateMaintenance,
      description: description,
      coutFcfa: coutFcfa,
      realisePar: realisePar,
      createdAt: DateTime.now(),
    );
    _data.maintenances.add(maintenance);
    _tag(maintenance.id);
    return maintenance;
  }

  // -- Gouvernance, secrétariat, documents, action sociale (T10) ------------
  // Listes servies vides (T13) pour pomper les écrans ; créations,
  // modifications et suppressions restent non gérées par le faux service.
  @override
  Future<List<ReunionConseil>> getReunionsConseil({String? statut}) async {
    return const [];
  }

  @override
  Future<ReunionConseil> createReunionConseil({
    required String titre,
    required String dateReunion,
    String? lieu,
    String? ordreDuJour,
    String statut = 'prevue',
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteReunionConseil(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<Decision>> getDecisions({
    String? statut,
    String? reunionId,
  }) async {
    return const [];
  }

  @override
  Future<Decision> createDecision({
    String? reunionId,
    required String titre,
    String? description,
    String? dateDecision,
    String statut = 'adoptee',
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteDecision(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<Mandat>> getMandats({String? statut}) async {
    return const [];
  }

  @override
  Future<Mandat> createMandat({
    required String memberId,
    required String fonction,
    required String dateDebut,
    String? dateFin,
    String? decisionId,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<Mandat> terminerMandat(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteMandat(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<ProcesVerbal>> getProcesVerbaux({
    String? statut,
    String? reunionId,
  }) async {
    return const [];
  }

  @override
  Future<ProcesVerbal> createProcesVerbal({
    String? reunionId,
    String? numero,
    required String contenu,
    String? datePv,
    String? signataire,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<Signature> signerProcesVerbal(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  }) async {
    return Signature(
      id: 'demo-sig-$id',
      signataireNom: nomAffiche ?? '',
      dateSignature: DateTime.now(),
    );
  }

  @override
  Future<Uint8List> telechargerProcesVerbalPdf(String id) async =>
      throw UnimplementedError('Gouvernance non gérée en démo.');

  @override
  Future<void> deleteProcesVerbal(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<GouvernanceDocument>> getDocuments({
    String? q,
    String? categorie,
    String? sens,
  }) async {
    return const [];
  }

  @override
  Future<GouvernanceDocument> createDocument({
    required String titre,
    String categorie = 'autre',
    String? sens,
    String? reference,
    String? fichierUrl,
    String? description,
    String? dateDocument,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteDocument(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<Beneficiaire>> getBeneficiaires({String? statut}) async {
    return const [];
  }

  @override
  Future<Beneficiaire> createBeneficiaire({
    required String nom,
    String? telephone,
    String? adresse,
    String? besoin,
    String? memberId,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteBeneficiaire(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<Aide>> getAides({String? beneficiaireId, String? statut}) async {
    return const [];
  }

  @override
  Future<Aide> createAide({
    required String beneficiaireId,
    required String typeAide,
    int? montantFcfa,
    String? dateAide,
    String? description,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<Aide> marquerAideVersee(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteAide(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<Equipement>> getEquipements({
    String? etat,
    String? departement,
  }) async => [];
  @override
  Future<Equipement> createEquipement({
    required String nom,
    required String departement,
    String? partie,
    int quantite = 1,
  }) async => Equipement(
    id: 'eq1',
    nom: nom,
    departement: departement,
    partie: partie,
    quantite: quantite,
  );
  @override
  Future<void> setEquipementEtat(String id, String etat) async {}
  @override
  Future<List<BienPatrimoine>> getBiensPatrimoine({String? categorie}) async {
    return const [];
  }

  @override
  Future<BienPatrimoine> createBienPatrimoine({
    required String nom,
    required String categorie,
    int? valeurFcfa,
    String? assurance,
    String? photoUrl,
    String? codeInventaire,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<void> deleteBienPatrimoine(String id) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  @override
  Future<List<MaintenancePatrimoine>> getMaintenancePatrimoine({
    String? bienId,
  }) async {
    return const [];
  }

  @override
  Future<MaintenancePatrimoine> createMaintenancePatrimoine({
    required String bienId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
    String? depenseId,
  }) async {
    throw UnimplementedError('Gouvernance non gérée en démo.');
  }

  // -- Statistiques et export ------------------------------------------------------

  @override
  Future<StatsGlobales> getStatsGlobales() async {
    await _latence();
    _requireAuth();
    // Avant, les compteurs « ce mois-ci » étaient des totaux permanents
    // sans filtre de date, toutes églises confondues : désormais le mois
    // courant, pour l'église active uniquement.
    final maintenant = DateTime.now();
    final moisAncre =
        '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}';
    final bornes = _bornesPeriode('mois', moisAncre);
    final debut = bornes.debut;
    final fin = bornes.fin;
    final membres = _data.membersOf(_churchId);
    final recettes = _confirmedOf(_churchId)
        .where(
          (c) => c.type != 'depense' && _dansPeriode(c.createdAt, debut, fin),
        )
        .fold<int>(0, (s, c) => s + c.amountFcfa);
    final depenses = _depensesConfirmees(_churchId, debut: debut, fin: fin);
    final reseau =
        _data.churches
            .where((e) => e.parentChurchId == _churchId)
            .map(
              (e) => RapportSousEglise(
                egliseId: e.id,
                egliseNom: e.name,
                niveau: 1,
                membresActifs: _chiffres(e.id).membresActifs,
                nombreContributions: _chiffres(e.id).nombreContributions,
                totalFcfa: _chiffres(e.id).totalFcfa,
              ),
            )
            .toList();
    return StatsGlobales(
      membresActifs: membres.where((m) => m.status != 'inactif').length,
      nouveauxConvertis:
          membres.where((m) => m.status == 'nouveau_converti').length,
      baptemes:
          _visible(_data.baptemes, (b) => b.id)
              .where(
                (b) =>
                    b.dateBapteme.compareTo(debut) >= 0 &&
                    b.dateBapteme.compareTo(fin) < 0,
              )
              .length,
      cultesMois:
          _visible(_data.cultes, (c) => c.id)
              .where(
                (c) => _dansPeriode(DateTime.tryParse(c.dateHeure), debut, fin),
              )
              .length,
      presencesMois:
          _visible(_data.presences, (p) => p.id)
              .where(
                (p) =>
                    p.statut == 'present' &&
                    _dansPeriode(p.pointeAt, debut, fin),
              )
              .length,
      recettesMoisFcfa: recettes,
      depensesMoisFcfa: depenses,
      reseau: reseau,
    );
  }

  @override
  Future<String> exportCsv(String type) async {
    await _latence();
    _requireAuth();
    final tampon = StringBuffer();
    if (type == 'membres') {
      tampon.writeln('matricule;nom;email;telephone;departement;statut');
      for (final m in _data.membersOf(_churchId)) {
        tampon.writeln(
          '${m.matricule};${m.fullName};${m.email ?? ''};${m.phone ?? ''};${m.department ?? ''};${m.status}',
        );
      }
    } else if (type == 'contributions') {
      tampon.writeln('date;type;montant_fcfa;moyen;statut;membre');
      for (final c in _data.contributionsOf(_churchId)) {
        tampon.writeln(
          '${c.createdAt?.toIso8601String().substring(0, 10) ?? ''};${c.type};${c.amountFcfa};${c.paymentMethod};${c.status};${c.membreNom ?? ''}',
        );
      }
    } else {
      throw const ApiException('Export inconnu (démo).');
    }
    return tampon.toString();
  }

  // -- Exports PDF (tranche C) : non gérés en démo, comme les attestations.
  @override
  Future<Uint8List> exporterFinancesDetailPdf({
    String? from,
    String? to,
  }) async => throw UnimplementedError('Exports PDF non gérés en démo.');

  @override
  Future<Uint8List> exporterFinancesResumePdf({
    String? from,
    String? to,
    int? annee,
  }) async => throw UnimplementedError('Exports PDF non gérés en démo.');

  @override
  Future<Uint8List> exporterCultesPdf({String? from, String? to}) async =>
      throw UnimplementedError('Exports PDF non gérés en démo.');

  @override
  Future<Uint8List> exporterRapportConsolidePdf() async =>
      throw UnimplementedError('Exports PDF non gérés en démo.');

  // -- Plan comptable des dépenses : non géré en démo.
  @override
  Future<List<CategorieDepense>> getCategoriesDepenses() async =>
      throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<PosteBudgetaire> creerPostePlanComptable({
    required String nom,
    required String categorie,
    String? description,
    String? categorieId,
    bool estRecurrente = false,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<PosteBudgetaire> modifierPostePlanComptable({
    required String id,
    String? categorieId,
    required bool estRecurrente,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<List<BudgetMensuel>> getBudgetsMensuels({
    int? annee,
    int? mois,
    String? posteId,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<BudgetMensuel> creerBudgetMensuel({
    required String posteId,
    required int annee,
    required int mois,
    required int montantPrevu,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<void> supprimerBudgetMensuel(String id) async =>
      throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<Depense> creerDepenseComplete({
    String? posteId,
    required int montantFcfa,
    required String motif,
    String? justificatifRef,
    String? dateDepense,
    String? departementId,
    String? modePaiement,
    String? fournisseurBeneficiaire,
    String? responsableDepense,
    String? responsableAutorisation,
    String? devise,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<SuiviMensuel> getSuiviMensuel({
    required int annee,
    required int mois,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<List<BudgetDepartement>> getBudgetsDepartements({
    int? annee,
    int? mois,
    String? departementId,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<BudgetDepartement> creerBudgetDepartement({
    required String departementId,
    required int annee,
    required int mois,
    required int montantPrevu,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<void> supprimerBudgetDepartement(String id) async =>
      throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<SuiviDepartements> getSuiviDepartements({
    required int annee,
    required int mois,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<RapportPlanComptable> getRapportPlanComptable({
    required int annee,
    int? mois,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');

  @override
  Future<Uint8List> exporterRapportPlanComptablePdf({
    required int annee,
    int? mois,
  }) async => throw UnimplementedError('Plan comptable non géré en démo.');
  @override
  Future<Uint8List> exporterSycebnlPdf({
    required String etat,
    int? annee,
  }) async => throw UnimplementedError('Exports PDF non gérés en démo.');

  @override
  Future<EtatsSycebnl> getDonneesSycebnl({required int annee}) async {
    // Même source que l'écran en démo : le rapport financier, dont les
    // dépenses mensuelles additionnent déjà registre et Budget et caisse.
    final exercice = await getRapportFinancier(
      annee: annee,
      from: '$annee-01-01',
      to: '$annee-12-31',
    );
    final anterieur = await getRapportFinancier(to: '$annee-01-01');
    return EtatsSycebnl.depuisRapports(
      annee: annee,
      exercice: exercice,
      anterieur: anterieur,
    );
  }

  // -- Administration --------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> getSante() async => {
    'status': 'ok',
    'service': 'e-system-church-api',
    // Même version que l’application en démo : le faux ne sert
    // que les données simulées, jamais une version inventée.
    'version': '0.1.0',
  };

  @override
  Future<EgliseParametres> getParametres() async {
    await _latence();
    _requireAuth();
    return _data.parametresByChurch.putIfAbsent(
      _churchId,
      () => _defaultParametres(),
    );
  }

  /// Paramètres vides à son nom pour une église sans paramètres.
  EgliseParametres _defaultParametres() => EgliseParametres(
    egliseNom: _church.name,
    egliseCode: _church.code,
    ville: _church.city,
    devise: _church.devise,
    fuseauHoraire: _church.fuseauHoraire,
  );

  @override
  Future<EgliseParametres> saveParametres({
    String? adresse,
    String? ville,
    String? telephone,
    String? email,
    String? logoUrl,
    String? waveNumero,
    String? orangeNumero,
    String? mtnNumero,
    String? devise,
    String? fuseauHoraire,
    String? signataireNominations,
    String? signataireProcesVerbaux,
    int? montantDimeSuggere,
    bool effacerDimeSuggere = false,
    bool? transparenceVisibleMembres,
    int? seuilInactiviteSemaines,
    int? seuilBaisseContributionsPct,
    String? canalVersion,
  }) async {
    await _latence();
    _requireAuth();
    final p = _data.parametresByChurch.putIfAbsent(
      _churchId,
      () => _defaultParametres(),
    );
    final maj = EgliseParametres(
      adresse: adresse ?? p.adresse,
      ville: ville ?? p.ville,
      telephone: telephone ?? p.telephone,
      email: email ?? p.email,
      logoUrl: logoUrl ?? p.logoUrl,
      waveNumero: waveNumero ?? p.waveNumero,
      orangeNumero: orangeNumero ?? p.orangeNumero,
      mtnNumero: mtnNumero ?? p.mtnNumero,
      devise: devise ?? p.devise,
      fuseauHoraire: fuseauHoraire ?? p.fuseauHoraire,
      signataireNominations: signataireNominations ?? p.signataireNominations,
      signataireProcesVerbaux:
          signataireProcesVerbaux ?? p.signataireProcesVerbaux,
      transparenceVisibleMembres:
          transparenceVisibleMembres ?? p.transparenceVisibleMembres,
      seuilInactiviteSemaines:
          seuilInactiviteSemaines ?? p.seuilInactiviteSemaines,
      seuilBaisseContributionsPct:
          seuilBaisseContributionsPct ?? p.seuilBaisseContributionsPct,
      canalVersion: canalVersion ?? p.canalVersion,
      egliseNom: p.egliseNom,
      egliseCode: p.egliseCode,
    );
    _data.parametresByChurch[_churchId] = maj;
    return maj;
  }

  // -- Identité institutionnelle (phase 2) : en mémoire. L'identité
  // par défaut est celle de la mère du seed (Plateau, brouillon) ; les
  // tests la remplacent par [definirIdentite] (annexe héritée…).
  IdentiteInstitutionnelle _identite = const IdentiteInstitutionnelle(
    egliseId: DemoIds.plateau,
    egliseCode: 'ESC-0411',
    egliseNom: 'Église Grâce Divine',
    statut: 'brouillon',
    nomOfficiel: 'Église Grâce Divine',
    adresse: 'Cocody, Abidjan',
    ville: 'Abidjan',
    pays: 'Côte d’Ivoire',
    telephone: '+225 07 47 00 01',
    email: 'contact@gracedivine.ci',
    devise: 'FCFA',
    fuseauHoraire: 'Africa/Abidjan',
    description: 'Église mère du réseau Grâce Divine.',
  );

  /// Dernier corps envoyé à [patchIdentite], pour les assertions.
  Map<String, dynamic>? dernierPatchIdentite;

  void definirIdentite(IdentiteInstitutionnelle identite) {
    _identite = identite;
    dernierPatchIdentite = null;
  }

  @override
  Future<IdentiteInstitutionnelle> getIdentite() async {
    await _latence();
    _requireAuth();
    return _identite;
  }

  @override
  Future<IdentiteInstitutionnelle> patchIdentite(
    Map<String, dynamic> champs,
  ) async {
    await _latence();
    _requireAuth();
    dernierPatchIdentite = Map<String, dynamic>.from(champs);
    final fusion = _identite.toJson()..addAll(champs);
    _identite = IdentiteInstitutionnelle.fromJson(fusion);
    return _identite;
  }

  @override
  Future<List<RoleEglise>> getRoles() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.roles, (e) => e.userId));
  }

  @override
  Future<RoleEglise> setRole(String userId, String role) async {
    await _latence();
    _requireAuth();
    final i = _data.roles.indexWhere((r) => r.userId == userId);
    if (i < 0) throw const ApiException('Utilisateur introuvable (démo).');
    final r = _data.roles[i];
    final maj = RoleEglise(
      userId: r.userId,
      role: role,
      fullName: r.fullName,
      email: r.email,
    );
    _data.roles[i] = maj;
    return maj;
  }

  @override
  Future<List<AuditEntree>> getAudit({String? action, String? userId}) async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.audit, (e) => e.id));
  }

  // -- Lot 8, correction des erreurs --------------------------------------
  @override
  Future<void> corrigerEntite(
    String entite,
    String id, {
    required String motif,
    required Map<String, dynamic> champs,
  }) async {
    await _latence();
    _requireAuth();
    if (motif.trim().length < 2) {
      throw const ApiException('Motif obligatoire.', 400);
    }
    correctionsRecues.add({
      'action': 'corriger',
      'entite': entite,
      'id': id,
      'motif': motif,
      'champs': champs,
    });
  }

  @override
  Future<void> supprimerEntiteCorrigeable(
    String entite,
    String id, {
    required String motif,
  }) async {
    await _latence();
    _requireAuth();
    if (motif.trim().length < 2) {
      throw const ApiException('Motif obligatoire.', 400);
    }
    correctionsRecues.add({
      'action': 'supprimer',
      'entite': entite,
      'id': id,
      'motif': motif,
      'confirmation': true,
    });
  }

  @override
  Future<List<HistoriqueCorrection>> getHistoriqueCorrection(
    String entite,
    String id,
  ) async {
    await _latence();
    _requireAuth();
    return historiqueCorrections['$entite/$id'] ?? const [];
  }

  // -- Présentation et identité ----------------------------------------------------

  @override
  Future<ProfilEglise> getPresentation(String code) async {
    await _latence();
    _requireAuth();
    final eglise = _data.churchByCode(code.toUpperCase()) ?? _data.plateau;
    final antennes =
        _data.churches.where((e) => e.parentChurchId == eglise.id).toList();
    return ProfilEglise(
      eglise: _withRole(
        eglise,
        eglise.id == _churchId ? _role! : 'admin_eglise',
      ),
      pasteurPrincipal:
          eglise.id == DemoIds.plateau ? 'Pasteur Emmanuel Aka' : null,
      antennes: antennes,
    );
  }

  @override
  Future<String> regenererCode({required String type}) async {
    await _latence();
    _requireAuth();
    // Miroir du serveur : seul le code de tutelle se régénère — le code
    // fidèle reste fixe pour toujours (décision de Bouf, 13/11/2026).
    if (type != 'tutelle') {
      throw const ApiException(
        'Seul le code de tutelle peut être régénéré (démo).',
      );
    }
    final eglise = _data.churchById(_churchId);
    if (eglise == null) throw const ApiException('Église introuvable (démo).');
    // Nouveau suffixe à 4 chiffres, unique parmi les codes de démo
    // (même règle que le serveur : un nombre ne sert qu'une fois,
    // dans un seul rôle).
    String nouveau;
    do {
      _seq++;
      final suffixe = (_seq % 10000).toString().padLeft(4, '0');
      nouveau = 'ESC-$suffixe';
    } while (_data.churches.any(
      (c) =>
          c.code.endsWith(nouveau.substring(nouveau.length - 4)) ||
          (c.codeFidele?.endsWith(nouveau.substring(nouveau.length - 4)) ??
              false),
    ));
    final maj = Church(
      id: eglise.id,
      code: nouveau,
      codeFidele: eglise.codeFidele,
      name: eglise.name,
      parentChurchId: eglise.parentChurchId,
      city: eglise.city,
      status: eglise.status,
      role: eglise.role,
      logoUrl: eglise.logoUrl,
      banniereUrl: eglise.banniereUrl,
      couleurPrincipale: eglise.couleurPrincipale,
      devise: eglise.devise,
      fuseauHoraire: eglise.fuseauHoraire,
      description: eglise.description,
      horairesCultes: eglise.horairesCultes,
    );
    final i = _data.churches.indexOf(eglise);
    _data.churches[i] = maj;
    return nouveau;
  }

  @override
  Future<Church> updateProfil({
    required String churchId,
    String? name,
    String? description,
    List<HoraireCulte>? horaires,
    String? couleurPrincipale,
    String? devise,
    String? fuseauHoraire,
    String? address,
    String? phone,
    String? email,
    String? city,
    String? nomTemple,
    String? templeReduit,
    String? abreviation,
    String? commune,
    String? paysIso,
    String? country,
    bool? prefereTempleReduit,
    String? modeleFinancier,
  }) async {
    await _latence();
    _requireAuth();
    final eglise = _data.churchById(churchId);
    if (eglise == null) throw const ApiException('Église introuvable (démo).');
    final maj = Church(
      id: eglise.id,
      code: eglise.code,
      name: name ?? eglise.name,
      parentChurchId: eglise.parentChurchId,
      city: city ?? eglise.city,
      status: eglise.status,
      role: eglise.role,
      logoUrl: eglise.logoUrl,
      couleurPrincipale: couleurPrincipale ?? eglise.couleurPrincipale,
      devise: devise ?? eglise.devise,
      fuseauHoraire: fuseauHoraire ?? eglise.fuseauHoraire,
      description: description ?? eglise.description,
      horairesCultes: horaires ?? eglise.horairesCultes,
      nomTemple: nomTemple ?? eglise.nomTemple,
      templeReduit: templeReduit ?? eglise.templeReduit,
      abreviation: abreviation ?? eglise.abreviation,
      commune: commune ?? eglise.commune,
      paysIso: paysIso ?? eglise.paysIso,
      country: country ?? eglise.country,
      prefereTempleReduit: prefereTempleReduit ?? eglise.prefereTempleReduit,
      modeleFinancier: modeleFinancier ?? eglise.modeleFinancier,
      paysFacturationIso: eglise.paysFacturationIso,
      paysFacturationDate: eglise.paysFacturationDate,
    );
    final i = _data.churches.indexOf(eglise);
    _data.churches[i] = maj;
    return _withRole(maj, _role ?? 'admin_eglise');
  }

  @override
  Future<Church> changerPaysFacturation({
    required String churchId,
    required String paysFacturationIso,
    required DateTime dateEffet,
  }) async {
    await _latence();
    _requireAuth();
    final eglise = _data.churchById(churchId);
    if (eglise == null) throw const ApiException('Église introuvable (démo).');
    if (eglise.parentChurchId != null) {
      throw const ApiException(
        'Pays de facturation défini par l’église mère (démo).',
      );
    }
    final maj = Church(
      id: eglise.id,
      code: eglise.code,
      codeFidele: eglise.codeFidele,
      name: eglise.name,
      parentChurchId: eglise.parentChurchId,
      city: eglise.city,
      phone: eglise.phone,
      email: eglise.email,
      status: eglise.status,
      role: eglise.role,
      logoUrl: eglise.logoUrl,
      banniereUrl: eglise.banniereUrl,
      couleurPrincipale: eglise.couleurPrincipale,
      devise: eglise.devise,
      fuseauHoraire: eglise.fuseauHoraire,
      description: eglise.description,
      horairesCultes: eglise.horairesCultes,
      nomTemple: eglise.nomTemple,
      templeReduit: eglise.templeReduit,
      abreviation: eglise.abreviation,
      commune: eglise.commune,
      paysIso: eglise.paysIso,
      country: eglise.country,
      prefereTempleReduit: eglise.prefereTempleReduit,
      modeleFinancier: eglise.modeleFinancier,
      paysFacturationIso: paysFacturationIso,
      paysFacturationDate: dateEffet,
    );
    final i = _data.churches.indexOf(eglise);
    _data.churches[i] = maj;
    return _withRole(maj, _role ?? 'admin_eglise');
  }

  @override
  Future<String> uploadLogo({
    required String churchId,
    required String base64,
    String? filename,
  }) async {
    await _latence();
    _requireAuth();
    if (_role != 'admin_eglise' || churchId != _churchId) {
      throw const ApiException('Logo réservé à l’admin de cette église.');
    }
    if (base64.trim().isEmpty) {
      throw const ApiException('Logo vide.');
    }
    final url = '/logos/$churchId-${_nextId('logo')}.png';
    final i = _data.churches.indexWhere((e) => e.id == churchId);
    if (i < 0) throw const ApiException('Église introuvable (démo).');
    _data.churches[i] = _data.churches[i].avecLogo(url);
    _eglises = [
      for (final appartenance in _eglises)
        appartenance.church.id == churchId
            ? Membership(
              church: appartenance.church.avecLogo(url),
              role: appartenance.role,
            )
            : appartenance,
    ];
    final parametres = _data.parametresByChurch[churchId];
    if (parametres != null) {
      _data.parametresByChurch[churchId] = EgliseParametres(
        egliseNom: parametres.egliseNom,
        egliseCode: parametres.egliseCode,
        adresse: parametres.adresse,
        ville: parametres.ville,
        telephone: parametres.telephone,
        email: parametres.email,
        logoUrl: url,
        waveNumero: parametres.waveNumero,
        orangeNumero: parametres.orangeNumero,
        mtnNumero: parametres.mtnNumero,
        devise: parametres.devise,
        fuseauHoraire: parametres.fuseauHoraire,
        signataireNominations: parametres.signataireNominations,
        signataireProcesVerbaux: parametres.signataireProcesVerbaux,
        montantDimeSuggere: parametres.montantDimeSuggere,
        transparenceVisibleMembres: parametres.transparenceVisibleMembres,
        seuilInactiviteSemaines: parametres.seuilInactiviteSemaines,
        seuilBaisseContributionsPct: parametres.seuilBaisseContributionsPct,
        canalVersion: parametres.canalVersion,
      );
    }
    if (_identite.egliseId == churchId) {
      _identite = IdentiteInstitutionnelle.fromJson(
        _identite.toJson()..['logo_url'] = url,
      );
    }
    return url;
  }

  @override
  Future<void> switchChurch(String churchId) async {
    await _latence();
    _requireAuth();
    final eglise = _data.churchById(churchId);
    if (eglise == null) throw const ApiException('Église introuvable (démo).');
    _churchId = churchId;
    // En démo, l'admin de démonstration gère toutes les églises du réseau.
    // Le compte plateforme garde son rôle super_admin en changeant d'église.
    if (_role != 'super_admin') _role = 'admin_eglise';
  }

  @override
  Future<AuthResult> refresh() async {
    await _latence();
    _requireAuth();
    // En démo, pas de vrai jeton : la session est simplement prolongée.
    final eglise = _data.churchById(_churchId) ?? _data.plateau;
    final result = _buildAuth(_user!, eglise, _role ?? 'membre');
    _applyAuth(result);
    return result;
  }

  @override
  Future<void> logout() async {
    await _latence();
    _user = null;
    _role = null;
    _churchId = DemoIds.plateau;
    _eglises = [];
  }

  @override
  Future<MesEglisesPage> listerMesEglises({
    String? recherche,
    int page = 1,
    int limite = 50,
  }) async {
    await _latence();
    _requireAuth();
    final q = recherche?.trim().toLowerCase() ?? '';
    final toutes =
        _eglises.where((m) {
          if (q.isEmpty) return true;
          final c = m.church;
          return c.name.toLowerCase().contains(q) ||
              c.code.toLowerCase().contains(q) ||
              (c.city ?? '').toLowerCase().contains(q);
        }).toList();
    final debut = (page - 1) * limite;
    final fin = (debut + limite).clamp(0, toutes.length);
    final tranche =
        debut >= toutes.length ? <Membership>[] : toutes.sublist(debut, fin);
    return MesEglisesPage(
      eglises: tranche,
      total: toutes.length,
      page: page,
      limite: limite,
      pages: (toutes.length / limite).ceil(),
    );
  }

  // -- Paiements --------------------------------------------------------------------

  static const List<FournisseurPaiement> _fournisseurs = [
    FournisseurPaiement(
      code: 'wave',
      nom: 'Wave',
      pays: ['CI', 'SN'],
      type: 'mobile_money',
      champsRequis: [
        ChampPaiement(nom: 'api_key', label: 'Clé API', secret: true),
        ChampPaiement(
          nom: 'marchand',
          label: 'Identifiant marchand',
          secret: false,
        ),
        ChampPaiement(
          nom: 'webhook_secret',
          label: 'Secret de signature du webhook Wave',
          secret: true,
          optionnel: true,
        ),
      ],
    ),
    FournisseurPaiement(
      code: 'orange_money',
      nom: 'Orange Money',
      pays: ['CI', 'SN'],
      type: 'mobile_money',
      champsRequis: [
        ChampPaiement(nom: 'api_key', label: 'Clé API', secret: true),
        ChampPaiement(nom: 'marchand', label: 'Code marchand', secret: false),
      ],
    ),
    FournisseurPaiement(
      code: 'mtn_momo',
      nom: 'MTN MoMo',
      pays: ['CI'],
      type: 'mobile_money',
      champsRequis: [
        ChampPaiement(nom: 'api_key', label: 'Clé API', secret: true),
        ChampPaiement(
          nom: 'abonnement',
          label: 'Clé d’abonnement',
          secret: true,
        ),
      ],
    ),
    FournisseurPaiement(
      code: 'mpesa',
      nom: 'M-Pesa',
      pays: ['KE'],
      type: 'mobile_money',
      champsRequis: [
        ChampPaiement(nom: 'api_key', label: 'Clé API', secret: true),
      ],
    ),
    FournisseurPaiement(
      code: 'paypal',
      nom: 'PayPal',
      pays: ['INTL'],
      type: 'carte',
      champsRequis: [
        ChampPaiement(nom: 'client_id', label: 'Client ID', secret: false),
        ChampPaiement(nom: 'secret', label: 'Secret', secret: true),
      ],
    ),
    FournisseurPaiement(
      code: 'stripe',
      nom: 'Stripe',
      pays: ['INTL'],
      type: 'carte',
      champsRequis: [
        ChampPaiement(
          nom: 'cle_publique',
          label: 'Clé publique',
          secret: false,
        ),
        ChampPaiement(nom: 'cle_secrete', label: 'Clé secrète', secret: true),
      ],
    ),
    FournisseurPaiement(
      code: 'virement',
      nom: 'Virement bancaire',
      pays: ['INTL'],
      type: 'virement',
      champsRequis: [ChampPaiement(nom: 'iban', label: 'IBAN', secret: false)],
    ),
    FournisseurPaiement(
      code: 'especes',
      nom: 'Espèces',
      pays: ['*'],
      type: 'especes',
      champsRequis: [],
    ),
  ];

  @override
  Future<List<FournisseurPaiement>> getFournisseursPaiement({
    String? pays,
  }) async {
    await _latence();
    _requireAuth();
    if (pays == null || pays.isEmpty) return _fournisseurs;
    return _fournisseurs.where((f) => f.disponiblePour(pays)).toList();
  }

  @override
  Future<List<EglisePaiement>> getMesPaiements(String churchId) async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.paiements, (e) => e.id));
  }

  @override
  Future<EglisePaiement> configurerPaiement({
    required String churchId,
    required String fournisseurCode,
    required String pays,
    String? libelle,
    bool? actif,
    required List<Map<String, String>> secrets,
  }) async {
    await _latence();
    _requireAuth();
    final fournisseur = _fournisseurs.firstWhere(
      (f) => f.code == fournisseurCode,
      orElse: () => throw const ApiException('Fournisseur inconnu (démo).'),
    );
    final existant = _data.paiements.indexWhere(
      (p) => p.fournisseurCode == fournisseurCode,
    );
    final config = EglisePaiement(
      id: existant >= 0 ? _data.paiements[existant].id : _nextId('paiement'),
      fournisseurCode: fournisseur.code,
      fournisseurNom: fournisseur.nom,
      type: fournisseur.type,
      pays: pays,
      libelle: libelle,
      apercu: '•••• démo',
      actif: actif ?? true,
      champs:
          fournisseur.champsRequis
              .map(
                (c) => ChampPaiementConfigure(
                  nom: c.nom,
                  label: c.label,
                  secret: c.secret,
                  configure: true,
                ),
              )
              .toList(),
    );
    if (existant >= 0) {
      _data.paiements[existant] = config;
    } else {
      _data.paiements.add(config);
      _tag(config.id);
    }
    return config;
  }

  @override
  Future<void> supprimerPaiement({
    required String churchId,
    required String fournisseurCode,
  }) async {
    await _latence();
    _requireAuth();
    _data.paiements.removeWhere((p) => p.fournisseurCode == fournisseurCode);
  }

  @override
  Future<({bool ok, String message})> testerPaiement({
    required String churchId,
    required String fournisseurCode,
  }) async {
    await _latence();
    _requireAuth();
    // Aucun appel réel en démo : le test est simulé comme indisponible.
    return (
      ok: false,
      message: 'Test désactivé en démo — aucun appel réel au fournisseur.',
    );
  }

  @override
  Future<Map<String, dynamic>> executerPaiement({
    required String fournisseurCode,
    required String type,
    required int montant,
    String devise = 'XOF',
    String? memberId,
    required String successUrl,
    required String errorUrl,
    String? note,
  }) async {
    await _latence();
    _requireAuth();
    // Simulé : la contribution est créée « en attente », sans aucun appel
    // au fournisseur et sans page de paiement (launch_url null).
    final contribution = await createContribution(
      type: type,
      amountFcfa: montant,
      paymentMethod: fournisseurCode,
      memberId: memberId,
      note: note,
    );
    return {
      'contribution': {
        'id': contribution.id,
        'type': contribution.type,
        'amount_fcfa': contribution.amountFcfa,
        'payment_method': contribution.paymentMethod,
        'status': contribution.status,
      },
      'session_id': 'demo-${_nextId('session')}',
      'launch_url': null,
    };
  }

  // -- Rapports et annonces ----------------------------------------------------------

  @override
  Future<RapportConsolide> getRapport() async {
    await _latence();
    _requireAuth();
    if (_church.parentChurchId != null) {
      throw const ApiException(
        'Rapport consolidé réservé à l’église mère (démo).',
      );
    }
    final sousEglises =
        _data.churches.where((e) => e.parentChurchId == _churchId).map((e) {
          final c = _chiffres(e.id);
          return RapportSousEglise(
            egliseId: e.id,
            egliseNom: e.name,
            niveau: 1,
            membresActifs: c.membresActifs,
            nombreContributions: c.nombreContributions,
            totalFcfa: c.totalFcfa,
          );
        }).toList();
    final propre = _chiffres(_churchId);
    var totalMembres = propre.membresActifs;
    var totalContributions = propre.nombreContributions;
    var totalFcfa = propre.totalFcfa;
    for (final s in sousEglises) {
      totalMembres += s.membresActifs;
      totalContributions += s.nombreContributions;
      totalFcfa += s.totalFcfa;
    }
    return RapportConsolide(
      eglise: _church,
      propre: propre,
      sousEglises: sousEglises,
      totauxReseau: RapportChiffres(
        membresActifs: totalMembres,
        nombreContributions: totalContributions,
        totalFcfa: totalFcfa,
      ),
    );
  }

  @override
  Future<RapportDetailConsolide> getRapportDetail({
    required String periode,
    String? mois,
  }) async {
    await _latence();
    _requireAuth();
    if (_church.parentChurchId != null) {
      throw const ApiException(
        'Rapport consolidé réservé à l’église mère (démo).',
      );
    }
    final maintenant = DateTime.now();
    final moisAncre =
        mois ??
        '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}';
    final bornes = _bornesPeriode(periode, moisAncre);
    final debut = bornes.debut;
    final fin = bornes.fin;
    final branches = <RapportDetailBranche>[];
    final eglises = [
      _church,
      ..._data.churches.where((e) => e.parentChurchId == _churchId),
    ];
    var entrees = 0;
    var depenses = 0;
    var membres = 0;
    final totaux = <String, ContributionTotals>{};
    for (var niveau = 0; niveau < eglises.length; niveau++) {
      final eglise = eglises[niveau];
      final contributions =
          _confirmedOf(
            eglise.id,
          ).where((c) => _dansPeriode(c.createdAt, debut, fin)).toList();
      final depensesBudget = _depensesBudget(eglise.id, debut: debut, fin: fin);
      final nombreDepensesBudget = _nombreDepensesBudget(
        eglise.id,
        debut: debut,
        fin: fin,
      );
      final totauxBranche = _totaux(
        contributions,
        depensesBudget: depensesBudget,
        nombreDepensesBudget: nombreDepensesBudget,
      );
      final entreesBranche = contributions
          .where((c) => c.type != 'depense')
          .fold<int>(0, (s, c) => s + c.amountFcfa);
      final depensesBranche =
          contributions
              .where((c) => c.type == 'depense')
              .fold<int>(0, (s, c) => s + c.amountFcfa) +
          depensesBudget;
      entrees += entreesBranche;
      depenses += depensesBranche;
      membres += _chiffres(eglise.id).membresActifs;
      totauxBranche.forEach((key, value) {
        final precedent = totaux[key];
        totaux[key] = ContributionTotals(
          totalFcfa: (precedent?.totalFcfa ?? 0) + value.totalFcfa,
          nombre: (precedent?.nombre ?? 0) + value.nombre,
        );
      });
      branches.add(
        RapportDetailBranche(
          egliseId: eglise.id,
          egliseCode: eglise.code,
          egliseNom: eglise.name,
          egliseVille: eglise.city,
          niveau: niveau,
          membresActifs: _chiffres(eglise.id).membresActifs,
          totaux: totauxBranche,
          entreesFcfa: entreesBranche,
          depensesFcfa: depensesBranche,
          soldeFcfa: entreesBranche - depensesBranche,
          transactions: contributions,
        ),
      );
    }
    return RapportDetailConsolide(
      eglise: _church,
      periode: RapportDetailPeriode(
        type: periode,
        debut: debut,
        fin: fin,
        label: bornes.label,
      ),
      branches: branches,
      totaux: totaux,
      entreesFcfa: entrees,
      depensesFcfa: depenses,
      soldeFcfa: entrees - depenses,
      membresActifs: membres,
    );
  }

  @override
  Future<List<Announcement>> getAnnonces() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_visible(_data.annonces, (e) => e.id));
  }

  @override
  Future<Announcement> createAnnonce({
    required String title,
    required String body,
    required bool broadcast,
  }) async {
    await _latence();
    _requireAuth();
    final annonce = Announcement(
      id: _nextId('annonce'),
      title: title,
      body: body,
      broadcast: broadcast,
      createdAt: DateTime.now(),
      churchId: _churchId,
      egliseNom: _church.name,
    );
    _data.annonces.add(annonce);
    _tag(annonce.id);
    return annonce;
  }

  @override
  Future<void> deleteAnnonce(String id) async {
    await _latence();
    _requireAuth();
    _data.annonces.removeWhere((e) => e.id == id);
    _itemChurch.remove(id);
  }

  // -- Plateforme --------------------------------------------------------------------

  @override
  Future<ChiffresPlateforme> getPlateforme({
    DateTime? debut,
    DateTime? fin,
  }) async {
    await _latence();
    _requireAuth();
    var membres = 0;
    var contributions = 0;
    var total = 0;
    for (final eglise in _data.churches) {
      final c = _chiffres(eglise.id);
      membres += c.membresActifs;
      contributions += c.nombreContributions;
      total += c.totalFcfa;
    }
    final meres = _data.churches.where((e) => e.parentChurchId == null).length;
    return ChiffresPlateforme(
      eglisesMeres: meres,
      branches: _data.churches.length - meres,
      eglisesTotal: _data.churches.length,
      membresActifs: membres,
      nombreContributions: contributions,
      totalContributionsFcfa: total,
      depensesFcfa: _data.depenses.fold<int>(0, (s, d) => s + d.montantFcfa),
      eglisesClientes:
          eglisesPlateformeTest.isEmpty ? meres : eglisesPlateformeTest.length,
      essaisEnCours:
          eglisesPlateformeTest
              .where((e) => e['abonnement_statut'] == 'essai')
              .length,
      abonnementsActifs:
          eglisesPlateformeTest
              .where((e) => e['abonnement_statut'] == 'actif')
              .length,
      revenus12MoisFcfa: facturesPlateforme
          .where((f) => f['statut'] == 'payee')
          .fold<int>(
            0,
            (somme, f) => somme + ((f['montant_fcfa'] as num?)?.toInt() ?? 0),
          ),
      revenusPeriodeFcfa: facturesPlateforme
          .where((f) {
            if (f['statut'] != 'payee') return false;
            final date = DateTime.tryParse(
              '${f['payee_at'] ?? f['created_at'] ?? ''}',
            );
            if (date == null) return debut == null && fin == null;
            if (debut != null && date.isBefore(debut)) return false;
            if (fin != null &&
                !date.isBefore(fin.add(const Duration(days: 1)))) {
              return false;
            }
            return true;
          })
          .fold<int>(
            0,
            (somme, f) => somme + ((f['montant_fcfa'] as num?)?.toInt() ?? 0),
          ),
      assistanceOuvertes:
          supportPlateformeTest.where((d) => d['statut'] == 'ouverte').length,
      expirationsProches:
          eglisesPlateformeTest.where((e) {
            final jours = (e['jours_restants'] as num?)?.toInt();
            return jours != null && jours <= 30;
          }).length,
    );
  }

  @override
  Future<List<AccesPlateforme>> listerAccesPlateforme() async {
    await _latence();
    _requireAuth();
    return List.unmodifiable(_accesPlateforme);
  }

  @override
  Future<AccesPlateformeCree> creerAccesPlateforme({
    required String email,
    String? nom,
    required List<String> droits,
  }) async {
    await _latence();
    _requireAuth();
    final mail = email.trim().toLowerCase();
    if (_accesPlateforme.any((a) => a.email.toLowerCase() == mail)) {
      throw const ApiException('Cette personne a déjà un accès Plateforme.');
    }
    final dejaMembre =
        mail == DemoAccounts.adminEmail || mail == DemoAccounts.membreEmail;
    final cree = AccesPlateforme(
      userId: _nextId('acces-plateforme'),
      nom: nom?.trim().isNotEmpty == true ? nom!.trim() : mail.split('@')[0],
      email: mail,
      role: 'aide_plateforme',
      droits: droits,
    );
    _accesPlateforme.add(cree);
    return AccesPlateformeCree(
      userId: cree.userId,
      email: mail,
      nom: cree.nom,
      dejaMembre: dejaMembre,
    );
  }

  @override
  Future<void> revoquerAccesPlateforme(String userId) async {
    await _latence();
    _requireAuth();
    final index = _accesPlateforme.indexWhere((a) => a.userId == userId);
    if (index < 0) {
      throw const ApiException('Cette personne n’a pas d’accès Plateforme.');
    }
    if (_accesPlateforme[index].estSuperAdmin) {
      throw const ApiException(
        'On ne révoque pas l’accès d’un admin de la plateforme.',
      );
    }
    _accesPlateforme.removeAt(index);
  }

  ReglagesPlateforme _reglagesPlateforme = const ReglagesPlateforme(
    offre1AnFcfa: 200000,
    offre3AnsFcfa: 540000,
    offre10AnsFcfa: 1600000,
    essaiJours: 30,
    graceJours: 5,
    plans: [
      PlanAbonnement(
        code: 'gratuit',
        nom: 'Gratuit',
        membresMax: 50,
        annexesMax: 0,
        stockageOctets: 536870912,
        prixAnnuelFcfa: 0,
        publicationEnseignements: false,
      ),
      PlanAbonnement(
        code: 'mission',
        nom: 'Mission',
        membresMax: 500,
        annexesMax: 2,
        stockageOctets: 2147483648,
        prixAnnuelFcfa: 60000,
        publicationEnseignements: true,
      ),
      PlanAbonnement(
        code: 'base',
        nom: 'Base',
        membresMax: 5000,
        annexesMax: 10,
        stockageOctets: 10737418240,
        prixAnnuelFcfa: 200000,
        publicationEnseignements: true,
      ),
      PlanAbonnement(
        code: 'croissance',
        nom: 'Croissance',
        membresMax: 15000,
        annexesMax: 25,
        stockageOctets: 26843545600,
        prixAnnuelFcfa: 350000,
        publicationEnseignements: true,
      ),
      PlanAbonnement(
        code: 'grande',
        nom: 'Grande église',
        membresMax: 50000,
        annexesMax: 60,
        stockageOctets: 64424509440,
        prixAnnuelFcfa: 700000,
        publicationEnseignements: true,
      ),
      PlanAbonnement(
        code: 'reseau',
        nom: 'Réseau',
        membresMax: 150000,
        annexesMax: 150,
        stockageOctets: 161061273600,
        prixAnnuelFcfa: 1500000,
        publicationEnseignements: true,
      ),
      PlanAbonnement(
        code: 'sur_mesure',
        nom: 'Sur mesure',
        prixAnnuelFcfa: 2500000,
        publicationEnseignements: true,
      ),
    ],
  );

  @override
  Future<ReglagesPlateforme> getReglagesPlateforme() async {
    await _latence();
    _requireAuth();
    return _reglagesPlateforme;
  }

  @override
  Future<ReglagesPlateforme> enregistrerReglagesPlateforme(
    ReglagesPlateforme reglages,
  ) async {
    await _latence();
    _requireAuth();
    _reglagesPlateforme = reglages;
    return _reglagesPlateforme;
  }

  // -- Confiance (T11) : non gérée en démo, sauf les lectures vides. --------
  @override
  Future<bool> getEtat2fa() async => false;

  @override
  Future<Demarrage2fa> demarrer2fa() async {
    throw UnimplementedError('2FA non gérée en démo.');
  }

  @override
  Future<void> verifier2fa(String code) async {
    throw UnimplementedError('2FA non gérée en démo.');
  }

  @override
  Future<void> desactiver2fa(String code) async {
    throw UnimplementedError('2FA non gérée en démo.');
  }

  @override
  Future<VerificationAudit> verifierAudit() async =>
      const VerificationAudit(ok: true, total: 0, verifies: 0);

  @override
  Future<List<ConsultationSensible>> getConsultations() async => const [];

  @override
  Future<Sauvegarde> creerSauvegarde() async {
    throw UnimplementedError('Sauvegarde non gérée en démo.');
  }

  @override
  Future<List<Sauvegarde>> getSauvegardes() async => sauvegardesTest;

  /// Sauvegardes servies aux tests (T7) : vide par défaut, chaque test
  /// règle la liste qu’il veut vérifier.
  List<Sauvegarde> sauvegardesTest = const [];

  /// État Drive servi aux tests (T7) : non connecté par défaut, chaque
  /// test règle l’état qu’il veut vérifier.
  DriveStatut driveStatut = const DriveStatut(configure: true, connecte: false);

  /// Identifiants des sauvegardes envoyées sur Drive pendant la
  /// session (T7). Sert à prouver que le bouton envoie la bonne
  /// sauvegarde.
  final List<String> driveEnvoyees = [];

  @override
  Future<DriveStatut> getStatutDrive() async => driveStatut;

  @override
  Future<String> getUrlAutorisationDrive() async =>
      'https://accounts.google.com/o/oauth2/v2/auth?client_id=EXEMPLE';

  @override
  Future<void> envoyerSauvegardeSurDrive(String id) async {
    driveEnvoyees.add(id);
  }

  @override
  Future<void> deconnecterDrive() async {
    driveStatut = const DriveStatut(configure: true, connecte: false);
  }

  DriveStatut drivePersonnelStatut = const DriveStatut(
    configure: true,
    connecte: false,
  );
  List<DriveFichier> driveFichiersTest = const [];
  List<DriveFichier> driveFichiersPersonnelTest = const [];
  Map<String, dynamic>? drivePersonnelContenu;
  final List<String> driveRestaurations = [];
  final List<String> driveRestaurationsPersonnel = [];
  int driveSauvegardesMaintenant = 0;

  @override
  Future<DriveStatut> patchPreferencesDrive({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  }) async {
    driveStatut = DriveStatut(
      configure: driveStatut.configure,
      connecte: driveStatut.connecte,
      email: driveStatut.email,
      dossierId: driveStatut.dossierId,
      derniereSynchroAt: driveStatut.derniereSynchroAt,
      dernierStatut: driveStatut.dernierStatut,
      derniereErreur: driveStatut.derniereErreur,
      sauvegardeFrequence:
          sauvegardeFrequence ?? driveStatut.sauvegardeFrequence,
      sauvegardeHeure: sauvegardeHeure ?? driveStatut.sauvegardeHeure,
    );
    return driveStatut;
  }

  @override
  Future<void> sauvegarderMaintenantDrive() async {
    driveSauvegardesMaintenant++;
  }

  @override
  Future<List<DriveFichier>> getFichiersDrive() async => driveFichiersTest;

  @override
  Future<void> restaurerDepuisDrive(String fichierId) async {
    driveRestaurations.add(fichierId);
  }

  @override
  Future<DriveStatut> getStatutDrivePersonnel() async => drivePersonnelStatut;

  @override
  Future<String> getUrlAutorisationDrivePersonnel() async =>
      'https://accounts.google.com/o/oauth2/v2/auth?client_id=EXEMPLE';

  @override
  Future<DriveStatut> patchPreferencesDrivePersonnel({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  }) async {
    drivePersonnelStatut = DriveStatut(
      configure: drivePersonnelStatut.configure,
      connecte: drivePersonnelStatut.connecte,
      email: drivePersonnelStatut.email,
      dossierId: drivePersonnelStatut.dossierId,
      derniereSynchroAt: drivePersonnelStatut.derniereSynchroAt,
      dernierStatut: drivePersonnelStatut.dernierStatut,
      derniereErreur: drivePersonnelStatut.derniereErreur,
      sauvegardeFrequence:
          sauvegardeFrequence ?? drivePersonnelStatut.sauvegardeFrequence,
      sauvegardeHeure: sauvegardeHeure ?? drivePersonnelStatut.sauvegardeHeure,
    );
    return drivePersonnelStatut;
  }

  @override
  Future<void> sauvegarderDrivePersonnel(Map<String, dynamic> contenu) async {
    drivePersonnelContenu = contenu;
  }

  @override
  Future<List<DriveFichier>> getFichiersDrivePersonnel() async =>
      driveFichiersPersonnelTest;

  @override
  Future<Map<String, dynamic>> restaurerDrivePersonnel(String fichierId) async {
    driveRestaurationsPersonnel.add(fichierId);
    return drivePersonnelContenu ?? {'notes': [], 'preferences': {}};
  }

  @override
  Future<void> deconnecterDrivePersonnel() async {
    drivePersonnelStatut = const DriveStatut(configure: true, connecte: false);
  }

  final List<String> sauvegardesRestaurees = [];
  final List<String> sauvegardesExportees = [];
  final List<Map<String, dynamic>> sauvegardesImportees = [];

  @override
  Future<void> restaurerSauvegarde(String id) async {
    sauvegardesRestaurees.add(id);
  }

  @override
  Future<Uint8List> exporterSauvegarde(String id) async {
    sauvegardesExportees.add(id);
    return Uint8List.fromList(
      '{"format":"esystem-drive-v2","sauvegarde_id":"$id"}'.codeUnits,
    );
  }

  @override
  Future<void> importerSauvegarde(Map<String, dynamic> enveloppe) async {
    sauvegardesImportees.add(enveloppe);
  }

  @override
  Future<ParametresConfiance> getParametresConfiance() async =>
      const ParametresConfiance(
        sauvegardeFrequence: 'jamais',
        sauvegardeHeure: '03:00',
        notificationPlafondMensuel: 0,
        notificationsActives: false,
        notificationsConfigurees: false,
      );

  @override
  Future<ParametresConfiance> patchParametresConfiance({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
    bool? notificationsActives,
    String? notificationFournisseur,
    String? notificationCle,
    int? notificationPlafondMensuel,
  }) async => ParametresConfiance(
    sauvegardeFrequence: sauvegardeFrequence ?? 'jamais',
    sauvegardeHeure: sauvegardeHeure ?? '03:00',
    notificationFournisseur: notificationFournisseur,
    notificationPlafondMensuel: notificationPlafondMensuel ?? 0,
    notificationsActives: notificationsActives ?? false,
    notificationsConfigurees: notificationFournisseur != null,
  );

  @override
  Future<List<NotificationConfiance>> getNotifications({
    String? statut,
    String? canal,
  }) async => const [];

  @override
  Future<NotificationConfiance> createNotification({
    required String canal,
    required String titre,
    required String message,
    String? userId,
  }) async {
    throw UnimplementedError('Notifications non gérées en démo.');
  }

  @override
  Future<NotificationConfiance> envoyerNotification(String id) async {
    throw UnimplementedError('Notifications non gérées en démo.');
  }

  @override
  Future<ActionHorsLigne> soumettreActionHorsLigne({
    required String typeAction,
    required Map<String, dynamic> charge,
    required String cleClient,
  }) async {
    throw UnimplementedError('File hors ligne non gérée en démo.');
  }

  @override
  Future<List<ActionHorsLigne>> getActionsHorsLigne({String? statut}) async =>
      const [];

  @override
  Future<RejeuFile> rejouerFileHorsLigne() async =>
      const RejeuFile(rejouees: 0, echouees: 0);

  @override
  Future<ActionHorsLigne> rejouerActionHorsLigne(String id) async {
    throw UnimplementedError('File hors ligne non gérée en démo.');
  }

  // -- US4 à US17 restantes (T12) : non gérées par le faux service,
  //    les écrans T12 ne sont pas pompés dans les tests. ---------------
  @override
  Future<List<Promesse>> getPromesses({String? memberId}) async => const [];

  @override
  Future<Promesse> getPromesse(String id) async =>
      throw UnimplementedError('Promesses non gérées par le faux service.');

  @override
  Future<Promesse> createPromesse({
    required String memberId,
    required int montantTotalFcfa,
    String? dateDebut,
    int nbVersements = 1,
  }) async =>
      throw UnimplementedError('Promesses non gérées par le faux service.');

  @override
  Future<Promesse> annulerPromesse(String id) async =>
      throw UnimplementedError('Promesses non gérées par le faux service.');

  @override
  Future<Map<String, dynamic>> verserPromesse({
    required String promesseId,
    required String echeanceId,
    required int amountFcfa,
    required String paymentMethod,
    String? paymentRef,
    String? note,
  }) async =>
      throw UnimplementedError('Promesses non gérées par le faux service.');

  @override
  Future<List<DonNature>> getDonsNature({String? typeDon}) async => const [];

  @override
  Future<DonNature> createDonNature({
    String? memberId,
    required String description,
    int quantite = 1,
    String? unite,
    String typeDon = 'materiel',
    double? heures,
    String? dateDon,
    bool anonyme = false,
  }) async =>
      throw UnimplementedError('Dons en nature non gérés par le faux service.');

  @override
  Future<List<Visiteur>> getVisiteurs({
    String? statut,
    int? limit,
    String? culteId,
  }) async {
    await _latence();
    _requireAuth();
    var list = _visible(_visiteurs, (e) => e.id);
    if (statut != null && statut.isNotEmpty) {
      list = list.where((v) => v.statut == statut).toList();
    }
    if (culteId != null) {
      list = list.where((v) => v.culteId == culteId).toList();
    }
    if (limit != null && list.length > limit) {
      list = list.sublist(0, limit);
    }
    return List.unmodifiable(list);
  }

  @override
  Future<Visiteur> createVisiteur({
    required String nom,
    String? dateVenue,
    String? telephone,
    String? email,
    String? moyenContact,
    String? lieuHabitation,
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
  }) async {
    await _latence();
    _requireAuth();
    final visiteur = Visiteur(
      id: _nextId('visiteur'),
      nom: nom,
      dateVenue: dateVenue ?? DateTime.now().toIso8601String().substring(0, 10),
      telephone: telephone,
      email: email,
      moyenContact: moyenContact,
      statut: 'nouveau',
      lieuHabitation: lieuHabitation,
      salue: salue ?? false,
      suivi: suivi ?? 'aucun',
      responsableMemberId: responsableMemberId,
      culteId: culteId,
    );
    _visiteurs.add(visiteur);
    _tag(visiteur.id);
    return visiteur;
  }

  @override
  Future<Visiteur> updateVisiteur(
    String id, {
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
    String? lieuHabitation,
    String? telephone,
  }) async {
    await _latence();
    _requireAuth();
    final index = _visiteurs.indexWhere(
      (v) => v.id == id && _visible([v], (x) => x.id).isNotEmpty,
    );
    if (index < 0) {
      throw const ApiException(
        'Visiteur introuvable (démo).',
        404,
        'not_found',
      );
    }
    final ancien = _visiteurs[index];
    final visiteur = Visiteur(
      id: ancien.id,
      nom: ancien.nom,
      dateVenue: ancien.dateVenue,
      telephone: telephone ?? ancien.telephone,
      email: ancien.email,
      moyenContact: ancien.moyenContact,
      statut: ancien.statut,
      lieuHabitation: lieuHabitation ?? ancien.lieuHabitation,
      salue: salue ?? ancien.salue,
      suivi: suivi ?? ancien.suivi,
      responsableMemberId: responsableMemberId ?? ancien.responsableMemberId,
      culteId: culteId ?? ancien.culteId,
    );
    _visiteurs[index] = visiteur;
    return visiteur;
  }

  @override
  Future<Visiteur> devenirMembre(
    String visiteurId,
    String memberId, {
    bool accord = false,
  }) async {
    await _latence();
    _requireAuth();
    if (!accord) {
      throw const ApiException(
        "L'accord du visiteur est requis pour le rattacher à un membre.",
        400,
        'accord_requis',
      );
    }
    final index = _visiteurs.indexWhere(
      (v) => v.id == visiteurId && _visible([v], (x) => x.id).isNotEmpty,
    );
    if (index < 0 || _visiteurs[index].statut == 'devenu_membre') {
      throw const ApiException(
        'Visiteur introuvable ou déjà membre (démo).',
        404,
        'not_found',
      );
    }
    final ancien = _visiteurs[index];
    final visiteur = Visiteur(
      id: ancien.id,
      nom: ancien.nom,
      dateVenue: ancien.dateVenue,
      telephone: ancien.telephone,
      email: ancien.email,
      moyenContact: ancien.moyenContact,
      statut: 'devenu_membre',
      lieuHabitation: ancien.lieuHabitation,
      salue: ancien.salue,
      suivi: ancien.suivi,
      responsableMemberId: ancien.responsableMemberId,
      culteId: ancien.culteId,
    );
    _visiteurs[index] = visiteur;
    return visiteur;
  }

  @override
  Future<List<EvenementVie>> getEvenementsVie({int jours = 30}) async =>
      const [];

  @override
  Future<void> masquerEvenementsVie(List<String> types) async {}

  @override
  Future<Transparence> getTransparence({String? periode}) async =>
      const Transparence(
        eglise: 'Église EXEMPLE',
        periode: '2026-11',
        totauxParType: [],
        depensesParPoste: [],
        totalRecettesFcfa: 0,
        totalDepensesFcfa: 0,
        soldeFcfa: 0,
      );

  @override
  Future<CartePortefeuille> getCartePortefeuille() async =>
      const CartePortefeuille(
        nom: 'Membre EXEMPLE',
        matricule: 'M-EX-0001',
        egliseNom: 'Église EXEMPLE',
        qrDonnees: 'M-EX-0001',
        note: 'Carte EXEMPLE, aucun compte portefeuille branché.',
      );

  @override
  Future<MesConsentements> getMesConsentements() async =>
      const MesConsentements(
        whatsapp: false,
        smsRepli: false,
        evenementsVieMasques: [],
      );

  @override
  Future<MesConsentements> saveMesConsentements({
    bool? whatsapp,
    bool? smsRepli,
    bool? activitesNePasRappeler,
  }) async => MesConsentements(
    whatsapp: whatsapp ?? false,
    smsRepli: smsRepli ?? false,
    evenementsVieMasques: const [],
    activitesNePasRappeler: activitesNePasRappeler ?? false,
  );

  @override
  Future<List<WhatsappConsentement>> getWhatsappConsentements() async =>
      const [];

  @override
  Future<List<AlerteMere>> getAlertesMere({String? statut}) async => const [];

  @override
  Future<Map<String, dynamic>> detecterAlertes() async => const {};

  @override
  Future<AlerteMere> traiterAlerte(String id) async =>
      throw UnimplementedError('Alertes non gérées par le faux service.');

  @override
  Future<List<ListeConfigurable>> getListesConfigurables({
    String? type,
  }) async => const [];

  @override
  Future<ListeConfigurable> createListeConfigurable({
    required String type,
    required String libelle,
    String? niveau,
  }) async =>
      throw UnimplementedError('Listes non gérées par le faux service.');

  @override
  Future<ListeConfigurable> updateListeConfigurable(
    String id, {
    bool? archive,
  }) async =>
      throw UnimplementedError('Listes non gérées par le faux service.');

  @override
  Future<void> deleteListeConfigurable(String id) async {}

  @override
  Future<List<String>> getStatutsMembre() async => const ['membre'];

  @override
  Future<List<ConsultationSensible>> getConsultationsSensibles() async =>
      const [];

  @override
  Future<List<ConsultationSensible>> getMesConsultations() async => const [];

  @override
  Future<void> journaliserConsultation(
    String ressource, {
    String? ressourceId,
  }) async =>
      throw UnimplementedError('Consultations non gérées par le faux service.');

  @override
  Future<Map<String, dynamic>> importerChantsProjection(
    Map<String, dynamic> lot,
  ) async => {'ok': true};

  @override
  Future<Map<String, dynamic>> importerBibleProjection(
    Map<String, dynamic> lot,
  ) async => {'ok': true};

  @override
  Future<Map<String, dynamic>> getChantsProjection() async => {'items': []};

  @override
  Future<Map<String, dynamic>> getBiblesProjection() async => {'items': []};

  // Régie, formation, communication ciblée, listes mémoire tests.
  final List<Map<String, dynamic>> preparationsPredicationTest = [];
  @override
  Future<List<Map<String, dynamic>>> getPreparationsPredication({
    String? statut,
  }) async =>
      preparationsPredicationTest
          .where((e) => statut == null || e['statut'] == statut)
          .toList();
  @override
  Future<Map<String, dynamic>> creerPreparationPredication(
    Map<String, dynamic> champs,
  ) async {
    final ligne = {
      'id':
          'preparations-predication-${preparationsPredicationTest.length + 1}',
      ...champs,
    };
    preparationsPredicationTest.add(ligne);
    return ligne;
  }

  @override
  Future<Map<String, dynamic>> modifierPreparationPredication(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final i = preparationsPredicationTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      preparationsPredicationTest[i] = {
        ...preparationsPredicationTest[i],
        ...champs,
      };
    }
    return i >= 0 ? preparationsPredicationTest[i] : {'id': id, ...champs};
  }

  @override
  Future<void> supprimerPreparationPredication(String id) async =>
      preparationsPredicationTest.removeWhere((e) => e['id'] == id);
  final List<Map<String, dynamic>> programmesLouangeTest = [];
  @override
  Future<List<Map<String, dynamic>>> getProgrammesLouange({
    String? statut,
  }) async =>
      programmesLouangeTest
          .where((e) => statut == null || e['statut'] == statut)
          .toList();
  @override
  Future<Map<String, dynamic>> creerProgrammeLouange(
    Map<String, dynamic> champs,
  ) async {
    final ligne = {
      'id': 'programmes-louange-${programmesLouangeTest.length + 1}',
      ...champs,
    };
    programmesLouangeTest.add(ligne);
    return ligne;
  }

  @override
  Future<Map<String, dynamic>> modifierProgrammeLouange(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final i = programmesLouangeTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      programmesLouangeTest[i] = {...programmesLouangeTest[i], ...champs};
    }
    return i >= 0 ? programmesLouangeTest[i] : {'id': id, ...champs};
  }

  @override
  Future<void> supprimerProgrammeLouange(String id) async =>
      programmesLouangeTest.removeWhere((e) => e['id'] == id);
  final List<Map<String, dynamic>> campagnesCommunicationTest = [];
  @override
  Future<List<Map<String, dynamic>>> getCampagnesCommunication({
    String? statut,
  }) async =>
      campagnesCommunicationTest
          .where((e) => statut == null || e['statut'] == statut)
          .toList();
  @override
  Future<Map<String, dynamic>> creerCampagneCommunication(
    Map<String, dynamic> champs,
  ) async {
    final ligne = {
      'id': 'campagnes-communication-${campagnesCommunicationTest.length + 1}',
      ...champs,
    };
    campagnesCommunicationTest.add(ligne);
    return ligne;
  }

  @override
  Future<Map<String, dynamic>> modifierCampagneCommunication(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final i = campagnesCommunicationTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      campagnesCommunicationTest[i] = {
        ...campagnesCommunicationTest[i],
        ...champs,
      };
    }
    return i >= 0 ? campagnesCommunicationTest[i] : {'id': id, ...champs};
  }

  @override
  Future<void> supprimerCampagneCommunication(String id) async =>
      campagnesCommunicationTest.removeWhere((e) => e['id'] == id);
  final List<Map<String, dynamic>> certificatsFormationTest = [];
  @override
  Future<List<Map<String, dynamic>>> getCertificatsFormation({
    String? statut,
  }) async =>
      certificatsFormationTest
          .where((e) => statut == null || e['statut'] == statut)
          .toList();
  @override
  Future<Map<String, dynamic>> creerCertificatFormation(
    Map<String, dynamic> champs,
  ) async {
    final ligne = {
      'id': 'certificats-formation-${certificatsFormationTest.length + 1}',
      ...champs,
    };
    certificatsFormationTest.add(ligne);
    return ligne;
  }

  @override
  Future<Map<String, dynamic>> modifierCertificatFormation(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final i = certificatsFormationTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      certificatsFormationTest[i] = {...certificatsFormationTest[i], ...champs};
    }
    return i >= 0 ? certificatsFormationTest[i] : {'id': id, ...champs};
  }

  @override
  Future<void> supprimerCertificatFormation(String id) async =>
      certificatsFormationTest.removeWhere((e) => e['id'] == id);

  // Certificats bureau, mémoire de test seulement. Génération
  // numérote CERT-AAAA-NNNN, statut genere, aucun réseau.
  final List<Map<String, dynamic>> modelesCertificatsTest = [];
  final List<Map<String, dynamic>> certificatsRegistreTest = [];
  int _compteurCertificatsTest = 0;
  @override
  Future<List<Map<String, dynamic>>> getModelesCertificats() async => [
    for (final e in modelesCertificatsTest) Map<String, dynamic>.from(e),
  ];
  @override
  Future<Map<String, dynamic>> creerModeleCertificat(
    Map<String, dynamic> champs,
  ) async {
    final ligne = {
      'id': 'modele-certificat-${modelesCertificatsTest.length + 1}',
      ...champs,
    };
    modelesCertificatsTest.add(ligne);
    return Map<String, dynamic>.from(ligne);
  }

  @override
  Future<Map<String, dynamic>> modifierModeleCertificat(
    String id,
    Map<String, dynamic> champs,
  ) async {
    final i = modelesCertificatsTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      modelesCertificatsTest[i] = {...modelesCertificatsTest[i], ...champs};
      return Map<String, dynamic>.from(modelesCertificatsTest[i]);
    }
    return {'id': id, ...champs};
  }

  @override
  Future<void> supprimerModeleCertificat(String id) async =>
      modelesCertificatsTest.removeWhere((e) => e['id'] == id);
  @override
  Future<List<Map<String, dynamic>>> getCertificatsRegistre({
    String? usage,
    String? statut,
    String? q,
  }) async => [
    for (final e in certificatsRegistreTest)
      if ((usage == null || e['usage'] == usage) &&
          (statut == null || e['statut'] == statut) &&
          (q == null ||
              '${e['numero']} ${e['beneficiaire_nom']}'.toLowerCase().contains(
                q.toLowerCase(),
              )))
        Map<String, dynamic>.from(e),
  ];
  @override
  Future<List<Map<String, dynamic>>> genererCertificats(
    Map<String, dynamic> champs,
  ) async {
    final annee = DateTime.now().year;
    final sorties = <Map<String, dynamic>>[];
    for (final b in (champs['beneficiaires'] as List<dynamic>? ?? const [])) {
      final benef =
          b is Map ? Map<String, dynamic>.from(b) : <String, dynamic>{};
      _compteurCertificatsTest++;
      final numero =
          'CERT-$annee-${_compteurCertificatsTest.toString().padLeft(4, '0')}';
      final ligne = <String, dynamic>{
        'id': 'certificat-$_compteurCertificatsTest',
        'numero': numero,
        'usage': champs['usage'],
        'template': champs['template'],
        'modele_id': champs['modele_id'],
        'beneficiaire_nom': benef['nom'],
        'member_id': benef['member_id'],
        'source': benef['source'] ?? 'manuel',
        'promotion': benef['promotion'],
        'statut': 'genere',
        'date': benef['date_evenement'] ?? DateTime.now().toIso8601String(),
        'configuration': champs['configuration'],
      };
      certificatsRegistreTest.add(ligne);
      sorties.add(Map<String, dynamic>.from(ligne));
    }
    return sorties;
  }

  @override
  Future<Map<String, dynamic>> modifierCertificatRegistre(
    String id, {
    required String statut,
  }) async {
    final i = certificatsRegistreTest.indexWhere((e) => e['id'] == id);
    if (i >= 0) {
      certificatsRegistreTest[i] = {
        ...certificatsRegistreTest[i],
        'statut': statut,
      };
      return Map<String, dynamic>.from(certificatsRegistreTest[i]);
    }
    return {'id': id, 'statut': statut};
  }

  // -- Comptabilité mondiale, données Exemple de test seulement ----------
  bool comptaPlanInstalleTest = true;
  final List<Map<String, dynamic>> comptaComptesTest = [
    {
      'id': 'c-caisse',
      'code': '57',
      'libelle': 'Caisse',
      'classe': 5,
      'nature': 'actif',
      'sens_normal': 'debit',
      'role': 'caisse',
      'actif': true,
    },
    {
      'id': 'c-banque',
      'code': '52',
      'libelle': 'Banque',
      'classe': 5,
      'nature': 'actif',
      'sens_normal': 'debit',
      'role': 'banque',
      'actif': true,
    },
    {
      'id': 'c-dime',
      'code': '70',
      'libelle': 'Dîmes',
      'classe': 7,
      'nature': 'produit',
      'sens_normal': 'credit',
      'role': 'dime',
      'actif': true,
    },
    {
      'id': 'c-charge',
      'code': '69',
      'libelle': 'Autres charges',
      'classe': 6,
      'nature': 'charge',
      'sens_normal': 'debit',
      'role': 'autre_charge',
      'actif': true,
    },
  ];
  final List<Map<String, dynamic>> comptaPeriodesTest = [
    {
      'id': 'p-2026-11',
      'annee': 2026,
      'mois': 11,
      'debut': '2026-11-01',
      'fin': '2026-11-30',
      'statut': 'ouverte',
      'ecritures': 2,
    },
    {
      'id': 'p-2026-12',
      'annee': 2026,
      'mois': 12,
      'debut': '2026-12-01',
      'fin': '2026-12-31',
      'statut': 'ouverte',
      'ecritures': 1,
    },
  ];
  final List<Map<String, dynamic>> comptaJournalTest = [
    {
      'id': 'e1',
      'numero': 'REP-2026-000001',
      'date_ecriture': '2026-11-02',
      'libelle': 'Reprise contribution dime',
      'source': 'contribution',
      'devise': 'FCFA',
      'periode_statut': 'ouverte',
      'lignes': [
        {
          'id': 'l1',
          'compte_id': 'c-caisse',
          'code': '57',
          'compte': 'Caisse',
          'debit': 50000,
          'credit': 0,
        },
        {
          'id': 'l2',
          'compte_id': 'c-dime',
          'code': '70',
          'compte': 'Dîmes',
          'debit': 0,
          'credit': 50000,
        },
      ],
    },
    {
      'id': 'e2',
      'numero': 'EC-2026-000002',
      'date_ecriture': '2026-12-01',
      'libelle': 'Don Exemple décembre',
      'source': 'manuelle',
      'devise': 'FCFA',
      'periode_statut': 'ouverte',
      'lignes': [
        {
          'id': 'l3',
          'compte_id': 'c-banque',
          'code': '52',
          'compte': 'Banque',
          'debit': 10000,
          'credit': 0,
        },
        {
          'id': 'l4',
          'compte_id': 'c-dime',
          'code': '70',
          'compte': 'Dîmes',
          'debit': 0,
          'credit': 10000,
        },
      ],
    },
  ];

  @override
  Future<Map<String, dynamic>> comptaMondialeEtat() async => {
    'modele_financier': 'sycebnl',
    'devise': 'FCFA',
    'pays': 'CI',
    'comptes': comptaPlanInstalleTest ? comptaComptesTest.length : 0,
    'periodes': comptaPeriodesTest.length,
    'ecritures': comptaJournalTest.length,
    'total_debit': 60000,
    'total_credit': 60000,
    'equilibre': true,
    'plan_installe': comptaPlanInstalleTest,
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeInstallerPlan() async {
    comptaPlanInstalleTest = true;
    return {'modele_financier': 'sycebnl', 'comptes': comptaComptesTest.length};
  }

  @override
  Future<List<Map<String, dynamic>>> comptaMondialeComptes() async =>
      comptaPlanInstalleTest
          ? [for (final c in comptaComptesTest) Map.of(c)]
          : [];
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerCompte(
    Map<String, dynamic> champs,
  ) async {
    final compte = {'id': 'c-${champs['code']}', ...champs, 'actif': true};
    comptaComptesTest.add(compte);
    return Map.of(compte);
  }

  @override
  Future<List<Map<String, dynamic>>> comptaMondialePeriodes() async => [
    for (final p in comptaPeriodesTest) Map.of(p),
  ];
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerPeriode({
    required int annee,
    required int mois,
  }) async {
    final periode = {
      'id': 'p-$annee-$mois',
      'annee': annee,
      'mois': mois,
      'debut': '$annee-${mois.toString().padLeft(2, '0')}-01',
      'fin': '$annee-${mois.toString().padLeft(2, '0')}-28',
      'statut': 'ouverte',
      'ecritures': 0,
    };
    comptaPeriodesTest.add(periode);
    return Map.of(periode);
  }

  @override
  Future<Map<String, dynamic>> comptaMondialeCloturerPeriode(String id) async {
    final i = comptaPeriodesTest.indexWhere((p) => p['id'] == id);
    if (i >= 0) {
      comptaPeriodesTest[i] = {...comptaPeriodesTest[i], 'statut': 'cloturee'};
    }
    return i >= 0
        ? Map.of(comptaPeriodesTest[i])
        : {'id': id, 'statut': 'cloturee'};
  }

  @override
  Future<List<Map<String, dynamic>>> comptaMondialeJournal({
    int? annee,
  }) async => [for (final e in comptaJournalTest) Map.of(e)];
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerEcriture(
    Map<String, dynamic> champs,
  ) async {
    final ecriture = {
      'id': 'e-${comptaJournalTest.length + 1}',
      'numero': 'EC-2026-00000${comptaJournalTest.length + 1}',
      'source': 'manuelle',
      'devise': 'FCFA',
      'periode_statut': 'ouverte',
      ...champs,
    };
    comptaJournalTest.insert(0, ecriture);
    return Map.of(ecriture);
  }

  @override
  Future<Map<String, dynamic>> comptaMondialeContrepasser(
    String id, {
    String? dateEcriture,
  }) async => {
    'id': 'e-contre-$id',
    'numero': 'EC-2026-000099',
    'date_ecriture': dateEcriture ?? '2026-12-02',
    'libelle': 'Contrepassation Exemple',
    'source': 'contrepassation',
    'contrepassation_de': id,
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeRepriseAncien() async => {
    'contributions_reprises': 0,
    'depenses_reprises': 0,
    'sautes_periode_cloturee': 0,
    'modele_financier': 'sycebnl',
    'devise': 'FCFA',
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeBalance({int? annee}) async => {
    'items': [
      {
        'compte_id': 'c-caisse',
        'code': '57',
        'libelle': 'Caisse',
        'nature': 'actif',
        'debit': 50000,
        'credit': 0,
        'solde_debiteur': 50000,
        'solde_crediteur': 0,
      },
      {
        'compte_id': 'c-banque',
        'code': '52',
        'libelle': 'Banque',
        'nature': 'actif',
        'debit': 10000,
        'credit': 0,
        'solde_debiteur': 10000,
        'solde_crediteur': 0,
      },
      {
        'compte_id': 'c-dime',
        'code': '70',
        'libelle': 'Dîmes',
        'nature': 'produit',
        'debit': 0,
        'credit': 60000,
        'solde_debiteur': 0,
        'solde_crediteur': 60000,
      },
    ],
    'total_debit': 60000,
    'total_credit': 60000,
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeGrandLivre(
    String compteId, {
    int? annee,
  }) async => {
    'compte': {'id': compteId, 'code': '52', 'libelle': 'Banque'},
    'items': [
      {
        'id': 'l3',
        'numero': 'EC-2026-000002',
        'date_ecriture': '2026-12-01',
        'libelle': 'Don Exemple décembre',
        'debit': 10000,
        'credit': 0,
        'solde': 10000,
      },
    ],
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeRapports({int? annee}) async => {
    'modele_financier': 'sycebnl',
    'devise': 'FCFA',
    'annee': annee,
    'bilan': {
      'actif': 60000,
      'passif': 0,
      'capitaux': 0,
      'resultat_exercice': 60000,
      'passif_capitaux_resultat': 60000,
      'equilibre': true,
      'ecart': 0,
    },
    'resultat': {'produits': 60000, 'charges': 0, 'resultat': 60000},
    'note': 'Préparation Exemple, dépôt officiel par l’église.',
  };
  @override
  Future<List<Map<String, dynamic>>> comptaMondialeReleves() async => [
    {
      'id': 'r1',
      'compte_id': 'c-banque',
      'compte_code': '52',
      'compte': 'Banque',
      'libelle': 'Relevé Exemple décembre',
      'date_debut': '2026-12-01',
      'date_fin': '2026-12-31',
      'solde_initial': 0,
      'solde_final': 10000,
      'devise': 'FCFA',
      'lignes': 1,
      'rapprochees': 0,
      'a_rapprocher': 1,
    },
  ];
  @override
  Future<Map<String, dynamic>> comptaMondialeCreerReleve(
    Map<String, dynamic> champs,
  ) async => {'id': 'r-nouveau', ...champs};
  @override
  Future<Map<String, dynamic>> comptaMondialeReleve(String id) async => {
    'releve': {
      'id': id,
      'libelle': 'Relevé Exemple décembre',
      'compte': 'Banque',
      'solde_initial': 0,
      'solde_final': 10000,
    },
    'items': [
      {
        'id': 'rl1',
        'date_ligne': '2026-12-01',
        'libelle': 'Don Exemple',
        'montant': 10000,
        'statut': 'a_rapprocher',
        'ligne_id': null,
        'suggestions': [
          {
            'ligne_id': 'l3',
            'numero': 'EC-2026-000002',
            'date_ecriture': '2026-12-01',
            'libelle': 'Don Exemple décembre',
            'debit': 10000,
            'credit': 0,
          },
        ],
      },
    ],
  };
  @override
  Future<Map<String, dynamic>> comptaMondialeRapprocher(
    String releveLigneId,
    String ligneId,
  ) async => {'id': releveLigneId, 'statut': 'rapprochee', 'ligne_id': ligneId};
  @override
  Future<Map<String, dynamic>> comptaMondialeStatutReleveLigne(
    String id,
    String statut,
  ) async => {'id': id, 'statut': statut, 'ligne_id': null};
}
