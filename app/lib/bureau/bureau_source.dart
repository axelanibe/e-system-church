import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'bureau_modele.dart';

/// Source de données du bureau. Lecture seulement au lot 1.
/// Aucune écriture en base lors d'une lecture.
abstract class BureauSource {
  Future<BureauDonnees> charger(AppState etat);
  Future<List<BureauResultat>> rechercher(AppState etat, String requete);
  Future<int> rejouerFile(AppState etat);
}

/// Cache local chiffré du dernier instantané lu.
/// FlutterSecureStorage : coffre du système sur Windows, macOS,
/// Linux. Compromis lot 1 documenté : pas de base SQL chiffrée
/// nouvelle, le coffre existant garde session, file et cache.
/// La base locale complète arrive au lot 5 synchronisation.
class BureauCache {
  BureauCache([FlutterSecureStorage? stockage])
    : _stockage = stockage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _stockage;

  String _cle(AppState etat) =>
      'bureau_cache_${etat.user?.id ?? 'sans-compte'}_${etat.church?.id ?? 'sans-eglise'}';

  Future<BureauDonnees?> lire(AppState etat) async {
    try {
      final brut = await _stockage.read(key: _cle(etat));
      if (brut == null || brut.isEmpty) return null;
      final decode = jsonDecode(brut);
      if (decode is! Map) return null;
      return BureauDonnees.fromJson(Map<String, dynamic>.from(decode));
    } catch (_) {
      return null;
    }
  }

  Future<void> sauver(AppState etat, BureauDonnees donnees) async {
    try {
      await _stockage.write(
        key: _cle(etat),
        value: jsonEncode(donnees.toJson()),
      );
    } catch (_) {
      // Cache indisponible, le bureau continue en ligne.
    }
  }
}

class BureauSourceApi implements BureauSource, BureauSourceLot2 {
  BureauSourceApi({BureauCache? cache, FileHorsLigneService? file})
    : _cache = cache ?? BureauCache(),
      _file = file ?? FileHorsLigneService();

  final BureauCache _cache;
  final FileHorsLigneService _file;

  Future<T?> _lire<T>(Future<T> Function() appel) async {
    try {
      return await appel();
    } catch (_) {
      return null;
    }
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
    const mois = [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${jours[d.weekday - 1]} ${d.day} ${mois[d.month - 1]} ${deux(d.hour)}:${deux(d.minute)}';
  }

  @override
  Future<BureauDonnees> charger(AppState etat) async {
    final api = etat.api;
    final modules = modulesPourRole(etat.role).toSet();
    bool voit(BureauModule m) => modules.contains(m);

    final stats = await _lire(api.getStatsGlobales);
    if (stats == null) {
      final cache = await _cache.lire(etat);
      final file = await _fileEnAttente(etat);
      if (cache != null) {
        return cache.copie(
          horsLigne: true,
          depuisCache: true,
          fileEnAttente: file,
        );
      }
      return BureauDonnees(horsLigne: true, fileEnAttente: file);
    }

    final membres =
        voit(BureauModule.membres)
            ? await _lire(() => api.getMembers(limit: 50))
            : null;
    final cultes =
        voit(BureauModule.cultes) ? await _lire(api.getCultes) : null;
    final visiteurs =
        voit(BureauModule.visiteurs) ? await _lire(api.getVisiteurs) : null;
    final departements =
        voit(BureauModule.departements)
            ? await _lire(api.getDepartements)
            : null;
    final cellules =
        voit(BureauModule.departements) ? await _lire(api.getCellules) : null;
    final activites =
        voit(BureauModule.evenements) ? await _lire(api.getActivites) : null;
    final annonces =
        voit(BureauModule.communication) ? await _lire(api.getAnnonces) : null;
    final documents =
        voit(BureauModule.documents) ? await _lire(api.getDocuments) : null;
    final biens =
        voit(BureauModule.patrimoine)
            ? await _lire(api.getBiensPatrimoine)
            : null;
    final annexes =
        voit(BureauModule.annexes) ? await _lire(api.getAnnexes) : null;
    final notifications = await _lire(api.getNotifications);
    final lot2 = await _chargerLot2(etat, modules);

    final lignesAnnexes = <BureauLigne>[
      if (annexes != null)
        for (final a in annexes)
          BureauLigne(
            a.egliseNom,
            [a.egliseVille, a.egliseStatut].whereType<String>().join(' · '),
            '${a.membresActifs} membres',
          ),
    ];

    final donnees = BureauDonnees(
      membresActifs: stats.membresActifs,
      presencesMois: stats.presencesMois,
      cultesMois: stats.cultesMois,
      recettesMois: etat.canReadFinances ? stats.recettesMoisFcfa : 0,
      depensesMois: etat.canReadFinances ? stats.depensesMoisFcfa : 0,
      compteurs: {
        BureauModule.membres: stats.membresActifs,
        BureauModule.cultes: stats.cultesMois,
        if (visiteurs != null) BureauModule.visiteurs: visiteurs.length,
        if (departements != null || cellules != null)
          BureauModule.departements:
              (departements?.length ?? 0) + (cellules?.length ?? 0),
        if (activites != null) BureauModule.evenements: activites.length,
        if (biens != null) BureauModule.patrimoine: biens.length,
        if (annexes != null) BureauModule.annexes: annexes.length,
      },
      lignes: {
        BureauModule.membres: [
          if (membres != null)
            for (final m in membres.membres)
              BureauLigne(m.fullName, m.department ?? m.status, m.matricule),
        ],
        BureauModule.cultes: [
          if (cultes != null)
            for (final c in cultes.take(50))
              BureauLigne(
                c.titre,
                c.lieu ?? c.orateur ?? '',
                _date(c.dateHeure),
              ),
        ],
        BureauModule.visiteurs: [
          if (visiteurs != null)
            for (final v in visiteurs.take(50))
              BureauLigne(
                v.nom,
                v.lieuHabitation ?? v.statut,
                _date(v.dateVenue),
              ),
        ],
        BureauModule.departements: [
          if (departements != null)
            for (final d in departements) BureauLigne(d.nom, 'Département'),
          if (cellules != null)
            for (final c in cellules)
              BureauLigne(c.nom, c.quartier ?? 'Cellule'),
        ],
        BureauModule.evenements: [
          if (activites != null)
            for (final a in activites.take(50))
              BureauLigne(a.titre, a.lieu ?? a.statut, _date(a.dateHeure)),
        ],
        BureauModule.communication: [
          if (annonces != null)
            for (final a in annonces.take(50)) BureauLigne(a.title, a.body),
        ],
        BureauModule.documents: [
          if (documents != null)
            for (final d in documents.take(50))
              BureauLigne(d.titre, d.categorie, d.reference ?? ''),
        ],
        BureauModule.patrimoine: [
          if (biens != null)
            for (final b in biens.take(50))
              BureauLigne(b.nom, b.categorie, b.codeInventaire ?? ''),
        ],
        BureauModule.annexes: lignesAnnexes,
        BureauModule.comptabilite:
            etat.canReadFinances
                ? [
                  BureauLigne(
                    'Recettes du mois',
                    '',
                    formatFcfa(stats.recettesMoisFcfa),
                  ),
                  BureauLigne(
                    'Dépenses du mois',
                    '',
                    formatFcfa(stats.depensesMoisFcfa),
                  ),
                  BureauLigne(
                    'Solde du mois',
                    '',
                    formatFcfa(stats.recettesMoisFcfa - stats.depensesMoisFcfa),
                  ),
                ]
                : const [],
        BureauModule.rapports: [
          BureauLigne('Membres actifs', '', '${stats.membresActifs}'),
          BureauLigne('Présences du mois', '', '${stats.presencesMois}'),
          BureauLigne('Cultes du mois', '', '${stats.cultesMois}'),
          ...lignesAnnexes,
        ],
      },
      notifications: [
        if (notifications != null)
          for (final n in notifications.where(
            (n) => n.statut == 'en_attente' || n.statut == 'echouee',
          ))
            BureauLigne(n.titre, n.message, n.statutLabel),
      ],
      annexes: lignesAnnexes,
      membresLot2: lot2.$1,
      groupes: lot2.$2,
      affectations: lot2.$3,
      cultesLot2: lot2.$4,
      visiteursLot2: lot2.$5,
      fileEnAttente: await _fileEnAttente(etat),
      synchroniseLe: DateTime.now(),
    );
    await _cache.sauver(etat, donnees);
    return donnees;
  }

  Future<int> _fileEnAttente(AppState etat) async {
    final id = etat.user?.id;
    if (id == null) return 0;
    try {
      return (await _file.lire(id)).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<List<BureauResultat>> rechercher(AppState etat, String requete) async {
    final q = requete.trim();
    if (q.isEmpty) return const [];
    final modules = modulesPourRole(etat.role);
    final normalise = normaliserRecherche(q);
    final resultats = <BureauResultat>[
      for (final m in modules)
        if (normaliserRecherche(m.libelle).contains(normalise))
          BureauResultat(m.libelle, m.groupe, m),
    ];
    final api = etat.api;
    if (modules.contains(BureauModule.membres)) {
      final page = await _lire(() => api.getMembers(q: q, limit: 20));
      if (page != null) {
        resultats.addAll(
          page.membres.map(
            (m) => BureauResultat(
              m.fullName,
              'Membre · ${m.matricule}',
              BureauModule.membres,
            ),
          ),
        );
      }
    }
    if (modules.contains(BureauModule.cultes)) {
      final cultes = await _lire(api.getCultes);
      if (cultes != null) {
        resultats.addAll(
          cultes
              .where((c) => normaliserRecherche(c.titre).contains(normalise))
              .take(10)
              .map(
                (c) => BureauResultat(
                  c.titre,
                  'Culte · ${_date(c.dateHeure)}',
                  BureauModule.cultes,
                ),
              ),
        );
      }
    }
    if (modules.contains(BureauModule.evenements)) {
      final activites = await _lire(api.getActivites);
      if (activites != null) {
        resultats.addAll(
          activites
              .where((a) => normaliserRecherche(a.titre).contains(normalise))
              .take(10)
              .map(
                (a) => BureauResultat(
                  a.titre,
                  'Événement · ${_date(a.dateHeure)}',
                  BureauModule.evenements,
                ),
              ),
        );
      }
    }
    if (modules.contains(BureauModule.communication)) {
      final annonces = await _lire(api.getAnnonces);
      if (annonces != null) {
        resultats.addAll(
          annonces
              .where(
                (a) => normaliserRecherche(
                  '${a.title} ${a.body}',
                ).contains(normalise),
              )
              .take(10)
              .map(
                (a) => BureauResultat(
                  a.title,
                  'Annonce',
                  BureauModule.communication,
                ),
              ),
        );
      }
    }
    if (modules.contains(BureauModule.annexes)) {
      final annexes = await _lire(() => api.getAnnexes(q: q));
      if (annexes != null) {
        resultats.addAll(
          annexes.map(
            (a) => BureauResultat(a.egliseNom, 'Annexe', BureauModule.annexes),
          ),
        );
      }
    }
    return resultats.take(40).toList();
  }

  Future<
    (
      List<BureauMembre>,
      List<BureauGroupe>,
      List<BureauAffectation>,
      List<BureauCulte>,
      List<BureauVisiteur>,
    )
  >
  _chargerLot2(AppState etat, Set<BureauModule> modules) async {
    final api = etat.api;
    final membres = <BureauMembre>[];
    if (modules.contains(BureauModule.membres)) {
      var offset = 0;
      while (offset < 2000) {
        final page = await _lire(
          () => api.getMembers(limit: 100, offset: offset),
        );
        if (page == null || page.membres.isEmpty) break;
        membres.addAll(
          page.membres.map(
            (m) => BureauMembre(
              id: m.id,
              nom: m.fullName,
              matricule: m.matricule,
              telephone: m.phone ?? '',
              email: m.email ?? '',
              departement: m.department ?? '',
              fonction: m.fonction ?? '',
              cellule: m.cellGroup ?? '',
              statut: m.statutAffiche == 'Ancien' ? 'ancien' : m.status,
            ),
          ),
        );
        offset += page.membres.length;
        if (offset >= page.total) break;
      }
    }
    final groupes = <BureauGroupe>[];
    final affectations = <BureauAffectation>[];
    if (modules.contains(BureauModule.departements)) {
      final deps = await _lire(api.getDepartements);
      final fams = await _lire(api.getFamilles);
      final cels = await _lire(api.getCellules);
      final affDep = await _lire(() => api.getMembreDepartements());
      final affCel = await _lire(() => api.getMembreCellules());
      if (affDep != null) {
        affectations.addAll(
          affDep.map(
            (a) => BureauAffectation(
              id: a.id,
              type: BureauGroupeType.departement,
              membreId: a.memberId,
              groupeId: a.departementId,
            ),
          ),
        );
      }
      if (affCel != null) {
        affectations.addAll(
          affCel.map(
            (a) => BureauAffectation(
              id: a.id,
              type: BureauGroupeType.cellule,
              membreId: a.memberId,
              groupeId: a.celluleId,
            ),
          ),
        );
      }
      int compte(BureauGroupeType t, String id) =>
          affectations.where((a) => a.type == t && a.groupeId == id).length;
      if (deps != null) {
        groupes.addAll(
          deps.map(
            (d) => BureauGroupe(
              id: d.id,
              type: BureauGroupeType.departement,
              nom: d.nom,
              detail: d.description ?? '',
              responsableId: d.responsableMemberId ?? '',
              membres: compte(BureauGroupeType.departement, d.id),
            ),
          ),
        );
      }
      if (fams != null) {
        groupes.addAll(
          fams.map(
            (f) => BureauGroupe(
              id: f.id,
              type: BureauGroupeType.famille,
              nom: f.nom,
              detail: f.adresse ?? f.telephone ?? '',
              responsableId: f.chefFamilleId ?? '',
            ),
          ),
        );
      }
      if (cels != null) {
        groupes.addAll(
          cels.map(
            (c) => BureauGroupe(
              id: c.id,
              type: BureauGroupeType.cellule,
              nom: c.nom,
              detail: [
                c.quartier,
                c.jourReunion,
                c.heureReunion,
              ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
              responsableId: c.responsableMemberId ?? '',
              membres: compte(BureauGroupeType.cellule, c.id),
            ),
          ),
        );
      }
    }
    final cultes = <BureauCulte>[];
    if (modules.contains(BureauModule.cultes)) {
      final liste = await _lire(api.getCultes);
      final stats = await _lire(() => api.getPresenceStats());
      final presents = <String, int>{};
      if (stats != null) {
        for (final e in stats.parCulte) {
          final id = '${e['culte_id'] ?? e['id'] ?? ''}';
          final n =
              (e['presents'] as num?)?.toInt() ?? (e['total'] as num?)?.toInt();
          if (id.isNotEmpty && n != null) presents[id] = n;
        }
      }
      if (liste != null) {
        cultes.addAll(
          liste.map(
            (c) => BureauCulte(
              id: c.id,
              titre: c.titre,
              debut: c.dateHeure,
              fin: c.dateHeureFin ?? '',
              lieu: c.lieu ?? '',
              dirigeant: c.dirigeant ?? c.moderateur ?? '',
              orateur: c.orateur ?? '',
              theme: c.theme ?? '',
              presents: presents[c.id] ?? -1,
            ),
          ),
        );
        cultes.sort((a, b) => b.debut.compareTo(a.debut));
      }
    }
    final visiteurs = <BureauVisiteur>[];
    if (modules.contains(BureauModule.visiteurs)) {
      final liste = await _lire(() => api.getVisiteurs(limit: 200));
      if (liste != null) {
        visiteurs.addAll(
          liste.map(
            (v) => BureauVisiteur(
              id: v.id,
              nom: v.nom,
              venue: v.dateVenue,
              telephone: v.telephone ?? '',
              habitation: v.lieuHabitation ?? '',
              salue: v.salue,
              suivi: v.suivi,
              responsableId: v.responsableMemberId ?? '',
              culteId: v.culteId ?? '',
              statut: v.statut,
            ),
          ),
        );
      }
    }
    return (membres, groupes, affectations, cultes, visiteurs);
  }

  String _cleHistorique(AppState etat) =>
      'bureau_historique_${etat.church?.id ?? 'sans-eglise'}';

  Future<void> _journaliser(
    AppState etat,
    String action,
    String cible, {
    String avant = '',
    String apres = '',
    String motif = '',
  }) async {
    try {
      final entrees = await historique(etat);
      entrees.insert(
        0,
        BureauHistorique(
          date: DateTime.now().toIso8601String(),
          auteur: etat.user?.fullName ?? '',
          action: action,
          cible: cible,
          avant: avant,
          apres: apres,
          motif: motif,
        ),
      );
      await _cache._stockage.write(
        key: _cleHistorique(etat),
        value: jsonEncode(entrees.take(500).map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  @override
  Future<List<BureauHistorique>> historique(AppState etat) async {
    try {
      final brut = await _cache._stockage.read(key: _cleHistorique(etat));
      if (brut == null || brut.isEmpty) return [];
      final decode = jsonDecode(brut);
      if (decode is! List) return [];
      return decode
          .whereType<Map>()
          .map((e) => BureauHistorique.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Écriture directe, file locale si hors ligne.
  /// Charge avec avant, après, auteur, motif. Rejeu serveur
  /// déduplique par clé cliente, conflit gardé en file.
  Future<BureauEcriture> _ecrire(
    AppState etat, {
    required String type,
    required Map<String, dynamic> charge,
    required Future<void> Function() direct,
    required String action,
    required String cible,
    String avant = '',
    String apres = '',
    String motif = '',
  }) async {
    try {
      await direct();
      await _journaliser(
        etat,
        action,
        cible,
        avant: avant,
        apres: apres,
        motif: motif,
      );
      return const BureauEcriture();
    } on ApiException catch (e) {
      if (e.code != 'hors_ligne') rethrow;
      final id = etat.user?.id;
      if (id == null) rethrow;
      await _file.ajouter(
        id,
        typeAction: type,
        charge: {
          ...charge,
          'avant': avant,
          'apres': apres,
          'motif': motif,
          'auteur': etat.user?.fullName ?? '',
          'eglise_id': etat.church?.id ?? '',
        },
      );
      await _journaliser(
        etat,
        '$action · en file',
        cible,
        avant: avant,
        apres: apres,
        motif: motif,
      );
      return const BureauEcriture(enFile: true);
    }
  }

  @override
  Future<BureauEcriture> sauverMembre(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String email = '',
    String departement = '',
    String fonction = '',
    String cellule = '',
    String statut = 'actif',
    String motif = '',
    String avant = '',
  }) => _ecrire(
    etat,
    type: id == null ? 'bureau.membre.creer' : 'bureau.membre.modifier',
    charge: {
      'id': id,
      'nom': nom,
      'telephone': telephone,
      'email': email,
      'departement': departement,
      'fonction': fonction,
      'cellule': cellule,
      'statut': statut,
    },
    direct: () async {
      if (id == null) {
        await etat.api.createMember(
          fullName: nom,
          phone: telephone.isEmpty ? null : telephone,
          email: email.isEmpty ? null : email,
          department: departement.isEmpty ? null : departement,
          fonction: fonction.isEmpty ? null : fonction,
          cellGroup: cellule.isEmpty ? null : cellule,
          status: statut,
        );
      } else {
        await etat.api.updateMember(
          id,
          fullName: nom,
          phone: telephone.isEmpty ? null : telephone,
          email: email.isEmpty ? null : email,
          department: departement.isEmpty ? null : departement,
          fonction: fonction.isEmpty ? null : fonction,
          cellGroup: cellule.isEmpty ? null : cellule,
          status: statut,
        );
      }
    },
    action: id == null ? 'Membre créé' : 'Membre modifié',
    cible: nom,
    avant: avant,
    apres: '$nom · $departement · $fonction · $statut',
    motif: motif,
  );

  @override
  Future<BureauEcriture> changerStatutMembre(
    AppState etat,
    String id,
    String statut,
    String motif,
    String avant,
  ) => _ecrire(
    etat,
    type: 'bureau.membre.statut',
    charge: {'id': id, 'statut': statut},
    direct:
        () async =>
            etat.api.changerStatutMembre(id, statut: statut, motif: motif),
    action: 'Statut membre',
    cible: id,
    avant: avant,
    apres: statut,
    motif: motif,
  );

  @override
  Future<List<BureauLigne>> historiqueStatuts(
    AppState etat,
    String membreId,
  ) async {
    final liste = await _lire(() => etat.api.getMembreStatuts(membreId));
    if (liste == null) return const [];
    return liste
        .map(
          (s) => BureauLigne(
            s.statutLabel,
            [
              if (s.ancienStatut != null) 'avant ${s.ancienStatut}',
              if (s.motif != null && s.motif!.isNotEmpty) s.motif!,
            ].join(' · '),
            s.createdAt == null ? '' : _date(s.createdAt!.toIso8601String()),
          ),
        )
        .toList();
  }

  @override
  Future<BureauEcriture> sauverGroupe(
    AppState etat, {
    required BureauGroupeType type,
    String? id,
    required String nom,
    String detail = '',
    String responsableId = '',
    bool effacerResponsable = false,
    String motif = '',
    String avant = '',
  }) => _ecrire(
    etat,
    type: 'bureau.groupe.${type.name}',
    charge: {
      'id': id,
      'nom': nom,
      'detail': detail,
      'responsable_id': responsableId,
      'effacer': effacerResponsable,
    },
    direct: () async {
      final resp = responsableId.isEmpty ? null : responsableId;
      switch (type) {
        case BureauGroupeType.departement:
          if (id == null) {
            await etat.api.createDepartement(
              nom: nom,
              description: detail,
              responsableMemberId: resp,
            );
          } else {
            await etat.api.updateDepartement(
              id,
              nom: nom,
              responsableMemberId: resp,
              effacerResponsable: effacerResponsable,
            );
          }
        case BureauGroupeType.famille:
          if (id == null) {
            await etat.api.createFamille(
              nom: nom,
              chefFamilleId: resp,
              adresse: detail,
            );
          } else {
            await etat.api.updateFamille(
              id,
              nom: nom,
              chefFamilleId: resp,
              effacerChef: effacerResponsable,
            );
          }
        case BureauGroupeType.cellule:
          if (id == null) {
            await etat.api.createCellule(
              nom: nom,
              quartier: detail,
              responsableMemberId: resp,
            );
          } else {
            await etat.api.updateCellule(
              id,
              nom: nom,
              responsableMemberId: resp,
              effacerResponsable: effacerResponsable,
            );
          }
      }
    },
    action:
        effacerResponsable
            ? 'Responsable révoqué'
            : (id == null ? '${type.libelle} créé' : '${type.libelle} modifié'),
    cible: nom,
    avant: avant,
    apres: '$nom · $responsableId',
    motif: motif,
  );

  @override
  Future<BureauEcriture> affecterGroupe(
    AppState etat, {
    required BureauGroupeType type,
    required String membreId,
    required String groupeId,
    String? affectationId,
  }) => _ecrire(
    etat,
    type: 'bureau.groupe.affectation',
    charge: {
      'type': type.name,
      'membre_id': membreId,
      'groupe_id': groupeId,
      'affectation_id': affectationId,
    },
    direct: () async {
      if (affectationId != null) {
        if (type == BureauGroupeType.departement) {
          await etat.api.retirerMembreDepartement(affectationId);
        } else if (type == BureauGroupeType.cellule) {
          await etat.api.retirerMembreCellule(affectationId);
        }
      } else if (type == BureauGroupeType.departement) {
        await etat.api.ajouterMembreDepartement(
          memberId: membreId,
          departementId: groupeId,
        );
      } else if (type == BureauGroupeType.cellule) {
        await etat.api.ajouterMembreCellule(
          memberId: membreId,
          celluleId: groupeId,
        );
      } else {
        await etat.api.ajouterMembreFamille(
          memberId: membreId,
          familleId: groupeId,
        );
      }
    },
    action: affectationId != null ? 'Retrait groupe' : 'Ajout groupe',
    cible: groupeId,
    avant: membreId,
  );

  @override
  Future<BureauEcriture> sauverCulte(
    AppState etat, {
    String? id,
    required String titre,
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String orateur = '',
    String theme = '',
    String motif = '',
    String avant = '',
  }) => _ecrire(
    etat,
    type: id == null ? 'bureau.culte.creer' : 'bureau.culte.modifier',
    charge: {
      'id': id,
      'titre': titre,
      'debut': debut,
      'fin': fin,
      'lieu': lieu,
      'dirigeant': dirigeant,
    },
    direct: () async {
      if (id == null) {
        await etat.api.createCulte(
          titre: titre,
          dateHeure: debut,
          dateHeureFin: fin,
          lieu: lieu.isEmpty ? null : lieu,
          dirigeant: dirigeant.isEmpty ? null : dirigeant,
          orateur: orateur.isEmpty ? null : orateur,
          theme: theme.isEmpty ? null : theme,
        );
      } else {
        await etat.api.updateCulte(
          id,
          titre: titre,
          dateHeure: debut,
          dateHeureFin: fin,
          lieu: lieu,
          dirigeant: dirigeant,
          orateur: orateur,
          theme: theme,
        );
      }
    },
    action: id == null ? 'Culte créé' : 'Culte modifié',
    cible: titre,
    avant: avant,
    apres: '$debut → $fin · $lieu',
    motif: motif,
  );

  @override
  Future<List<String>> conflitsCulte(
    AppState etat, {
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String? exclureId,
  }) async {
    final liste = await _lire(
      () => etat.api.getConflitsCulte(
        debut: debut,
        fin: fin,
        lieu: lieu.isEmpty ? null : lieu,
        dirigeant: dirigeant.isEmpty ? null : dirigeant,
        exclureId: exclureId,
      ),
    );
    if (liste == null) return const [];
    return liste
        .map(
          (c) => '${c.titre} · ${_date(c.dateHeure)} · ${c.raisons.join(', ')}',
        )
        .toList();
  }

  @override
  Future<List<BureauPresence>> presencesCulte(
    AppState etat,
    String culteId,
  ) async {
    final liste = await _lire(() => etat.api.getPresences(culteId: culteId));
    if (liste == null) return const [];
    return liste
        .map(
          (p) => BureauPresence(
            id: p.id,
            membreId: p.memberId,
            nom: p.membreNom ?? '',
            statut: p.statut,
            mode: p.mode,
          ),
        )
        .toList();
  }

  @override
  Future<BureauEcriture> pointerPresence(
    AppState etat, {
    required String culteId,
    String? membreId,
    String? matricule,
    String statut = 'present',
  }) => _ecrire(
    etat,
    type: 'presence.pointer',
    charge: {
      'culte_id': culteId,
      'member_id': membreId,
      'matricule': matricule,
      'statut': statut,
      'mode': 'manuel',
    },
    direct:
        () async => etat.api.pointerPresence(
          culteId: culteId,
          memberId: membreId,
          matricule: matricule,
          statut: statut,
          mode: matricule != null ? 'scan_qr' : 'manuel',
        ),
    action: 'Présence pointée',
    cible: culteId,
    apres: statut,
  );

  @override
  Future<BureauEcriture> retirerPresence(AppState etat, String id) => _ecrire(
    etat,
    type: 'bureau.presence.retirer',
    charge: {'id': id},
    direct: () async => etat.api.retirerPresence(id),
    action: 'Présence retirée',
    cible: id,
  );

  @override
  Future<BureauEcriture> sauverVisiteur(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String habitation = '',
    bool salue = false,
    String suivi = 'aucun',
    String responsableId = '',
    String culteId = '',
  }) => _ecrire(
    etat,
    type: id == null ? 'bureau.visiteur.creer' : 'bureau.visiteur.modifier',
    charge: {
      'id': id,
      'nom': nom,
      'telephone': telephone,
      'habitation': habitation,
      'salue': salue,
      'suivi': suivi,
      'responsable_id': responsableId,
      'culte_id': culteId,
    },
    direct: () async {
      if (id == null) {
        await etat.api.createVisiteur(
          nom: nom,
          telephone: telephone.isEmpty ? null : telephone,
          lieuHabitation: habitation.isEmpty ? null : habitation,
          salue: salue,
          suivi: suivi,
          responsableMemberId: responsableId.isEmpty ? null : responsableId,
          culteId: culteId.isEmpty ? null : culteId,
        );
      } else {
        await etat.api.updateVisiteur(
          id,
          salue: salue,
          suivi: suivi,
          responsableMemberId: responsableId.isEmpty ? null : responsableId,
          culteId: culteId.isEmpty ? null : culteId,
          lieuHabitation: habitation,
          telephone: telephone,
        );
      }
    },
    action: id == null ? 'Visiteur enregistré' : 'Visiteur suivi',
    cible: nom,
    apres: 'salué $salue · suivi $suivi',
  );

  @override
  Future<BureauEcriture> visiteurDevientMembre(
    AppState etat,
    BureauVisiteur visiteur, {
    required bool accord,
  }) async {
    if (!accord) {
      throw const ApiException(
        'Accord du visiteur requis.',
        400,
        'accord_requis',
      );
    }
    return _ecrire(
      etat,
      type: 'bureau.visiteur.membre',
      charge: {'visiteur_id': visiteur.id, 'accord': true},
      direct: () async {
        final membre = await etat.api.createMember(
          fullName: visiteur.nom,
          phone: visiteur.telephone.isEmpty ? null : visiteur.telephone,
          status: 'nouveau_converti',
        );
        await etat.api.devenirMembre(visiteur.id, membre.id, accord: true);
      },
      action: 'Visiteur devenu membre',
      cible: visiteur.nom,
      motif: 'accord explicite',
    );
  }

  @override
  Future<int> rejouerFile(AppState etat) async {
    final id = etat.user?.id;
    if (id == null) return 0;
    final resultat = await _file.rejouer(id, etat.api);
    return resultat.envoyees;
  }
}

/// Écritures lot 2. Résultat en file quand hors ligne,
/// jamais perdu, jamais écrasé en silence.
class BureauEcriture {
  const BureauEcriture({this.enFile = false});
  final bool enFile;
}

abstract class BureauSourceLot2 {
  Future<BureauEcriture> sauverMembre(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String email = '',
    String departement = '',
    String fonction = '',
    String cellule = '',
    String statut = 'actif',
    String motif = '',
    String avant = '',
  });
  Future<BureauEcriture> changerStatutMembre(
    AppState etat,
    String id,
    String statut,
    String motif,
    String avant,
  );
  Future<List<BureauLigne>> historiqueStatuts(AppState etat, String membreId);
  Future<BureauEcriture> sauverGroupe(
    AppState etat, {
    required BureauGroupeType type,
    String? id,
    required String nom,
    String detail = '',
    String responsableId = '',
    bool effacerResponsable = false,
    String motif = '',
    String avant = '',
  });
  Future<BureauEcriture> affecterGroupe(
    AppState etat, {
    required BureauGroupeType type,
    required String membreId,
    required String groupeId,
    String? affectationId,
  });
  Future<BureauEcriture> sauverCulte(
    AppState etat, {
    String? id,
    required String titre,
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String orateur = '',
    String theme = '',
    String motif = '',
    String avant = '',
  });
  Future<List<String>> conflitsCulte(
    AppState etat, {
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String? exclureId,
  });
  Future<List<BureauPresence>> presencesCulte(AppState etat, String culteId);
  Future<BureauEcriture> pointerPresence(
    AppState etat, {
    required String culteId,
    String? membreId,
    String? matricule,
    String statut = 'present',
  });
  Future<BureauEcriture> retirerPresence(AppState etat, String id);
  Future<BureauEcriture> sauverVisiteur(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String habitation = '',
    bool salue = false,
    String suivi = 'aucun',
    String responsableId = '',
    String culteId = '',
  });
  Future<BureauEcriture> visiteurDevientMembre(
    AppState etat,
    BureauVisiteur visiteur, {
    required bool accord,
  });
  Future<List<BureauHistorique>> historique(AppState etat);
}
