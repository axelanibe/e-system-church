import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/finances.dart';
import '../models/sycebnl.dart';
import '../services/api_service.dart';
import '../services/file_hors_ligne_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'bureau_modele.dart';
import 'bureau_synchro.dart';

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
/// Lot 5, enveloppe versionnée et sauvegardes datées dessus.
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

class BureauSourceApi
    implements
        BureauSource,
        BureauSourceLot2,
        BureauSourceLot3,
        BureauSourceLot5 {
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
    final chrono = Stopwatch()..start();
    final api = etat.api;
    // Navigation visible pour tous les rôles autorisés, données
    // chargées selon verrous maquette et droits serveur.
    final estTutelle = etat.church?.isMere == false;
    bool voit(BureauModule m) =>
        m == BureauModule.evenements
            ? accesModuleBureau(etat.role, BureauModule.departements)
            : accesModuleBureau(etat.role, m, estTutelle: estTutelle);

    final stats = await _lire(api.getStatsGlobales);
    if (stats == null) {
      final cache = await _cache.lire(etat);
      final file = await _fileEnAttente(etat);
      final synchro = await etatSynchro(etat);
      if (cache != null) {
        return cache.copie(
          horsLigne: true,
          depuisCache: true,
          fileEnAttente: file,
          conflitsSynchro: synchro.conflits,
          derniereSauvegarde: synchro.sauvegardes.firstOrNull?.date,
        );
      }
      return BureauDonnees(
        horsLigne: true,
        fileEnAttente: file,
        conflitsSynchro: synchro.conflits,
        derniereSauvegarde: synchro.sauvegardes.firstOrNull?.date,
      );
    }

    // Rapidité mesurée, tous les appels en parallèle.
    final resultats = await Future.wait<Object?>([
      voit(BureauModule.membres)
          ? _lire(() => api.getMembers(limit: 50))
          : Future.value(null),
      voit(BureauModule.cultes) ? _lire(api.getCultes) : Future.value(null),
      voit(BureauModule.visiteurs)
          ? _lire(api.getVisiteurs)
          : Future.value(null),
      voit(BureauModule.departements)
          ? _lire(api.getDepartements)
          : Future.value(null),
      voit(BureauModule.departements)
          ? _lire(api.getCellules)
          : Future.value(null),
      voit(BureauModule.evenements)
          ? _lire(api.getActivites)
          : Future.value(null),
      voit(BureauModule.communication)
          ? _lire(api.getAnnonces)
          : Future.value(null),
      voit(BureauModule.documents)
          ? _lire(api.getDocuments)
          : Future.value(null),
      voit(BureauModule.patrimoine)
          ? _lire(api.getBiensPatrimoine)
          : Future.value(null),
      voit(BureauModule.annexes) ? _lire(api.getAnnexes) : Future.value(null),
      _lire(api.getNotifications),
      _chargerLot2(etat, {
        for (final m in BureauModule.values)
          if (voit(m)) m,
      }),
      _chargerFinances(etat),
      voit(BureauModule.pastoral)
          ? _lire(() => api.getRadarAbsences())
          : Future.value(null),
      voit(BureauModule.pastoral)
          ? _lire(() => api.getAccompagnements(statut: 'en_cours'))
          : Future.value(null),
      voit(BureauModule.pastoral)
          ? _lire(() => api.getParcoursNouveaux())
          : Future.value(null),
      voit(BureauModule.budgets)
          ? _lire(
            () => api.getSuiviDepartements(
              annee: DateTime.now().year,
              mois: DateTime.now().month,
            ),
          )
          : Future.value(null),
      voit(BureauModule.enfants)
          ? _lire(api.getEnfantsEcodim)
          : Future.value(null),
      voit(BureauModule.enfants)
          ? _lire(api.getClassesEnfants)
          : Future.value(null),
      voit(BureauModule.enfants)
          ? _lire(() => api.getCheckinsEnfantsJour())
          : Future.value(null),
      voit(BureauModule.formation)
          ? _lire(api.getCoursEcole)
          : Future.value(null),
      voit(BureauModule.formation)
          ? _lire(() => api.getInscriptionsEcole())
          : Future.value(null),
      voit(BureauModule.formation)
          ? _lire(() => api.getCertificatsFormation())
          : Future.value(null),
      voit(BureauModule.predication)
          ? _lire(() => api.getPreparationsPredication())
          : Future.value(null),
      voit(BureauModule.louange)
          ? _lire(() => api.getProgrammesLouange())
          : Future.value(null),
      voit(BureauModule.communication)
          ? _lire(() => api.getCampagnesCommunication())
          : Future.value(null),
      voit(BureauModule.departements)
          ? _lire(api.getPlanningServiteurs)
          : Future.value(null),
      voit(BureauModule.departements)
          ? _lire(() => api.getServiteurs())
          : Future.value(null),
    ]);
    final membres = resultats[0] as dynamic;
    final cultes = resultats[1] as List<dynamic>?;
    final visiteurs = resultats[2] as List<dynamic>?;
    final departements = resultats[3] as List<dynamic>?;
    final cellules = resultats[4] as List<dynamic>?;
    final activites = resultats[5] as List<dynamic>?;
    final annonces = resultats[6] as List<dynamic>?;
    final documents = resultats[7] as List<dynamic>?;
    final biens = resultats[8] as List<dynamic>?;
    final annexes = resultats[9] as List<dynamic>?;
    final notifications = resultats[10] as List<dynamic>?;
    final lot2 = resultats[11] as dynamic;
    final finances = resultats[12] as BureauFinances;
    final radar = resultats[13] as List<dynamic>?;
    final accompagnements = resultats[14] as List<dynamic>?;
    final parcours = resultats[15] as List<dynamic>?;
    final suiviDep = resultats[16] as dynamic;
    final enfants = resultats[17] as List<dynamic>?;
    final classes = resultats[18] as List<dynamic>?;
    final checkins = resultats[19] as List<dynamic>?;
    final cours = resultats[20] as List<dynamic>?;
    final inscriptions = resultats[21] as List<dynamic>?;
    final certificats = resultats[22] as List<Map<String, dynamic>>?;
    final preparations = resultats[23] as List<Map<String, dynamic>>?;
    final programmes = resultats[24] as List<Map<String, dynamic>>?;
    final campagnesComm = resultats[25] as List<Map<String, dynamic>>?;
    final planning = resultats[26] as List<dynamic>?;
    final serviteurs = resultats[27] as List<dynamic>?;
    String nomMembre(String id) {
      for (final m in lot2.$1 as List<BureauMembre>) {
        if (m.id == id) return m.nom;
      }
      return '';
    }

    String nomCours(String id) {
      if (cours != null) {
        for (final c in cours) {
          if (c.id == id) return c.titre as String;
        }
      }
      return '';
    }

    final lignesAnnexes = <BureauLigne>[
      if (annexes != null)
        for (final a in annexes)
          BureauLigne(
            a.egliseNom,
            [
              a.egliseVille,
              a.egliseStatut,
              'code ${a.egliseCode}',
            ].whereType<String>().join(' · '),
            '${a.membresActifs} membres',
            a.egliseId,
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
        if (etat.canReadFinances)
          BureauModule.comptabilite: finances.ecritures.length,
        if (etat.canReadFinances) BureauModule.rapports: finances.aValider,
        BureauModule.inventaire: inventaire18.length,
        if (radar != null || accompagnements != null)
          BureauModule.pastoral:
              (radar?.length ?? 0) + (accompagnements?.length ?? 0),
        if (suiviDep != null)
          BureauModule.budgets: suiviDep.parDepartements.length as int,
        if (enfants != null) BureauModule.enfants: enfants.length,
        if (cours != null) BureauModule.formation: cours.length,
        if (preparations != null) BureauModule.predication: preparations.length,
        if (programmes != null) BureauModule.louange: programmes.length,
        if (planning != null)
          BureauModule.departements:
              ((departements?.length ?? 0) + (cellules?.length ?? 0)),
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
            for (final d in departements)
              BureauLigne(d.nom, 'Département', '', d.id),
          if (cellules != null)
            for (final c in cellules)
              BureauLigne(c.nom, c.quartier ?? 'Cellule', '', c.id),
          if (planning != null)
            for (final p in planning)
              BureauLigne(
                'Rotation · ${p.roleService ?? 'Service'}',
                'Planning · ${p.dateService}',
                p.statut,
                p.id,
              ),
          if (serviteurs != null)
            for (final sv in serviteurs)
              BureauLigne(
                nomMembre(sv.memberId).isEmpty
                    ? 'Serviteur'
                    : nomMembre(sv.memberId),
                'Équipe · ${sv.role}',
                sv.actif ? 'Actif' : 'Inactif',
                sv.id,
              ),
        ],
        BureauModule.evenements: [
          if (activites != null)
            for (final a in activites.take(50))
              BureauLigne(a.titre, a.lieu ?? a.statut, _date(a.dateHeure)),
        ],
        BureauModule.communication: [
          if (annonces != null)
            for (final a in annonces.take(50))
              BureauLigne(a.title, a.body, 'Annonce', a.id),
          if (campagnesComm != null)
            for (final c in campagnesComm)
              BureauLigne(
                '${c['titre'] ?? ''}',
                'Campagne · cible ${c['cible'] ?? ''} · canal ${c['canal'] ?? ''}',
                '${c['statut'] ?? ''}',
                '${c['id'] ?? ''}',
              ),
        ],
        BureauModule.documents: [
          if (documents != null)
            for (final d in documents.take(50))
              BureauLigne(d.titre, d.categorie, d.reference ?? '', d.id),
        ],
        BureauModule.patrimoine: [
          if (biens != null)
            for (final b in biens.take(50))
              BureauLigne(b.nom, b.categorie, b.codeInventaire ?? '', b.id),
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
        BureauModule.pastoral: [
          if (radar != null)
            for (final a in radar)
              BureauLigne(
                a.membreNom,
                'Absent · ${a.absencesConsecutives} cultes · ${a.alerte}',
                a.membreTelephone ?? '',
                a.memberId,
              ),
          if (accompagnements != null)
            for (final a in accompagnements)
              BureauLigne(
                nomMembre(a.memberId).isEmpty
                    ? 'Accompagnement ${a.type}'
                    : nomMembre(a.memberId),
                '${a.type} · priorité ${a.priorite}',
                a.statut,
                a.memberId,
              ),
          if (parcours != null)
            for (final p in parcours)
              BureauLigne(
                nomMembre(p.memberId).isEmpty
                    ? 'Nouveau parcours'
                    : nomMembre(p.memberId),
                'Nouveau · étape ${p.etape}',
                p.dateEtape ?? '',
                p.memberId,
              ),
        ],
        BureauModule.budgets: [
          if (suiviDep != null)
            for (final l in suiviDep.parDepartements)
              BureauLigne(
                l.departement,
                'Prévu ${formatFcfa(l.prevuFcfa)} · réel ${formatFcfa(l.reelFcfa)}',
                'Écart ${formatFcfa(l.ecartFcfa)}${l.depasse ? ' · dépassé' : ''}',
                l.departementId,
              ),
        ],
        BureauModule.enfants: [
          if (enfants != null)
            for (final e in enfants)
              BureauLigne(
                e.nom,
                [e.classe, e.parentNom].whereType<String>().join(' · '),
                e.present ? 'Présent' : 'Absent',
                e.id,
              ),
          if (checkins != null)
            for (final c in checkins)
              BureauLigne(
                c.enfantNom ?? c.codeEnfant,
                'Enregistrement · ${c.salle ?? ''} · parent ${c.parentNom ?? ''}',
                c.alerte ? 'Alerte sécurité' : c.statut,
                c.id,
              ),
          if (classes != null)
            for (final c in classes)
              BureauLigne(
                c.nom,
                'Classe · ${c.salle ?? ''}',
                '${c.ageMin ?? ''}-${c.ageMax ?? ''} ans',
                c.id,
              ),
        ],
        BureauModule.formation: [
          if (cours != null)
            for (final c in cours)
              BureauLigne(
                c.titre,
                'Parcours · ${c.niveau ?? ''}',
                c.actif ? 'Actif' : 'Inactif',
                c.id,
              ),
          if (inscriptions != null)
            for (final i in inscriptions)
              BureauLigne(
                nomMembre(i.memberId).isEmpty
                    ? 'Inscription'
                    : nomMembre(i.memberId),
                'Présence formation · ${nomCours(i.coursId)}',
                i.statut,
                i.id,
              ),
          if (certificats != null)
            for (final c in certificats)
              BureauLigne(
                '${c['titre'] ?? 'Certificat'}',
                'Certificat · ${c['reference'] ?? ''}',
                '${c['statut'] ?? ''}',
                '${c['id'] ?? ''}',
              ),
        ],
        BureauModule.predication: [
          if (preparations != null)
            for (final p in preparations)
              BureauLigne(
                '${p['titre'] ?? ''}',
                '${p['reference_biblique'] ?? ''}',
                '${p['statut'] ?? ''}',
                '${p['id'] ?? ''}',
              ),
        ],
        BureauModule.louange: [
          if (programmes != null)
            for (final p in programmes)
              BureauLigne(
                '${p['titre'] ?? ''}',
                '${p['chants'] ?? ''}',
                '${p['statut'] ?? ''}',
                '${p['id'] ?? ''}',
              ),
        ],
        BureauModule.modeCulte: [
          if (cultes != null)
            for (final c in cultes.take(10))
              BureauLigne(c.titre, c.lieu ?? '', _date(c.dateHeure), c.id),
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
      finances: finances,
      fileEnAttente: await _fileEnAttente(etat),
      synchroniseLe: DateTime.now(),
      dureeChargementMs: chrono.elapsedMilliseconds,
    );
    final attendu = <bool>[
      voit(BureauModule.membres),
      voit(BureauModule.cultes),
      voit(BureauModule.visiteurs),
      voit(BureauModule.departements),
      voit(BureauModule.departements),
      voit(BureauModule.evenements),
      voit(BureauModule.communication),
      voit(BureauModule.documents),
      voit(BureauModule.patrimoine),
      voit(BureauModule.annexes),
      true,
    ];
    final partiel =
        [
          for (var i = 0; i < attendu.length; i++)
            if (attendu[i] && resultats[i] == null) i,
        ].isNotEmpty;
    if (!partiel) await _cache.sauver(etat, donnees);
    final synchro = await etatSynchro(etat);
    final derniere = synchro.sauvegardes.firstOrNull?.date;
    if (!partiel &&
        (derniere == null ||
            DateTime.now().difference(derniere) > const Duration(hours: 24))) {
      try {
        await _sauvegarder(etat, automatique: true);
      } catch (_) {}
    }
    final apres = await etatSynchro(etat);
    return donnees.copie(
      conflitsSynchro: apres.conflits,
      derniereSauvegarde: apres.sauvegardes.firstOrNull?.date,
    );
  }

  bool _actionEgliseCourante(AppState etat, ActionEnFile a) {
    final eglise = '${a.charge['eglise_id'] ?? ''}';
    return eglise.isEmpty || eglise == (etat.church?.id ?? '');
  }

  Future<int> _fileEnAttente(AppState etat) async {
    final id = etat.user?.id;
    if (id == null) return 0;
    try {
      return (await _file.lire(
        id,
      )).where((a) => _actionEgliseCourante(etat, a)).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<List<BureauResultat>> rechercher(AppState etat, String requete) async {
    final q = requete.trim();
    if (q.isEmpty) return const [];
    final modules = modulesPourRole(
      etat.role,
      estTutelle: etat.church?.isMere == false,
    );
    final normalise = normaliserRecherche(q);
    final resultats = <BureauResultat>[
      for (final m in modules)
        if (normaliserRecherche(m.libelle).contains(normalise))
          BureauResultat(m.libelle, m.groupe, m),
    ];
    final api = etat.api;
    if (accesModuleBureau(etat.role, BureauModule.membres)) {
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
    if (accesModuleBureau(etat.role, BureauModule.cultes)) {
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
    if (accesModuleBureau(etat.role, BureauModule.departements)) {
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
                  BureauModule.departements,
                ),
              ),
        );
      }
    }
    if (accesModuleBureau(etat.role, BureauModule.communication)) {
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
    if (accesModuleBureau(
      etat.role,
      BureauModule.annexes,
      estTutelle: etat.church?.isMere == false,
    )) {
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
    if (accesModuleBureau(etat.role, BureauModule.membres)) {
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
      final resultatsGroupes = await Future.wait<Object?>([
        _lire(api.getDepartements),
        _lire(api.getFamilles),
        _lire(api.getCellules),
        _lire(() => api.getMembreDepartements()),
        _lire(() => api.getMembreCellules()),
      ]);
      final deps = resultatsGroupes[0] as List<dynamic>?;
      final fams = resultatsGroupes[1] as List<dynamic>?;
      final cels = resultatsGroupes[2] as List<dynamic>?;
      final affDep = resultatsGroupes[3] as List<dynamic>?;
      final affCel = resultatsGroupes[4] as List<dynamic>?;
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
              archive: d.archive,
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
    if (accesModuleBureau(etat.role, BureauModule.cultes)) {
      final resultatsCultes = await Future.wait<Object?>([
        _lire(api.getCultes),
        _lire(() => api.getPresenceStats()),
      ]);
      final liste = resultatsCultes[0] as List<dynamic>?;
      final stats = resultatsCultes[1] as dynamic;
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
    bool? archive,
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
      'archive': archive,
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
              archive: archive,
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

  /// Lot 3, lecture finances. Aucune écriture en base.
  /// Chaque appel en échec laisse sa partie vide, le reste vit.
  Future<BureauFinances> _chargerFinances(AppState etat) async {
    if (!etat.canReadFinances) return const BureauFinances();
    final api = etat.api;
    final annee = DateTime.now().year;
    // Appels indépendants ensemble, démarrage finances raccourci.
    final resultatsFinances = await Future.wait<Object?>([
      _lire(() => api.getContributions()),
      _lire(() => api.getDepenses()),
      _lire(api.getCaisseSolde),
      _lire(() => api.getCaisseMouvements()),
      _lire(() => api.getCotisationsSuivi()),
      _lire<CotisationConfig?>(() => api.getCotisationsConfig()),
      _lire(api.getCampagnes),
      _lire(() => api.getDonneesSycebnl(annee: annee)),
      _lire(() => api.getRapportFinancier(annee: annee)),
    ]);
    final contributions = resultatsFinances[0] as dynamic;
    final depenses = resultatsFinances[1] as List<dynamic>?;
    final solde = resultatsFinances[2] as dynamic;
    final mouvements = resultatsFinances[3] as List<dynamic>?;
    final suivi = resultatsFinances[4] as dynamic;
    final config = suivi?.config ?? resultatsFinances[5] as CotisationConfig?;
    final campagnes = resultatsFinances[6] as List<dynamic>?;
    final sycebnl = resultatsFinances[7] as EtatsSycebnl?;
    final rapport = resultatsFinances[8] as dynamic;

    final ecritures = <BureauEcritureComptable>[
      if (contributions != null)
        for (final c in contributions.contributions)
          BureauEcritureComptable(
            id: c.id,
            date: c.dateAffichee?.toIso8601String() ?? c.dateContribution ?? '',
            libelle: c.typeLabel,
            detail: [
              c.note,
              c.lieuLabel,
            ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
            type: c.type,
            statut: c.status,
            montantSigne: c.type == 'depense' ? -c.amountFcfa : c.amountFcfa,
            canal: c.paymentMethod,
            membre: c.membreNom ?? '',
            matricule: c.membreMatricule ?? '',
            membreId: c.memberId ?? '',
            recu: c.recuNumero ?? '',
            reference: c.paymentRef ?? '',
            origine: 'contribution',
          ),
      if (depenses != null)
        for (final d in depenses)
          BureauEcritureComptable(
            id: d.id,
            date: d.dateDepense ?? d.createdAt?.toIso8601String() ?? '',
            libelle: d.motif,
            detail: [
              d.fournisseurBeneficiaire,
              d.responsableDepense,
            ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
            type: 'depense',
            statut: d.statut,
            montantSigne: -d.montantFcfa,
            canal: d.modePaiement ?? '',
            reference: d.reference ?? d.justificatifRef ?? '',
            origine: 'depense',
          ),
      if (mouvements != null)
        for (final m in mouvements)
          BureauEcritureComptable(
            id: m.id,
            date: m.createdAt?.toIso8601String() ?? '',
            libelle: m.motif,
            detail: m.sourceLabel,
            type: m.type,
            statut: 'enregistree',
            montantSigne: m.type == 'sortie' ? -m.montantFcfa : m.montantFcfa,
            canal: m.canal ?? '',
            reference: m.reference ?? '',
            origine: 'caisse',
          ),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return BureauFinances(
      ecritures: ecritures,
      caisse:
          solde == null
              ? null
              : BureauCaisse(
                entrees: solde.entrees,
                sorties: solde.sorties,
                solde: solde.solde,
                mouvements: solde.mouvements,
              ),
      cotisations: [
        if (suivi != null)
          for (final l in suivi.membres)
            BureauCotisationLigne(
              membreId: l.memberId,
              membre: l.membreNom,
              matricule: l.membreMatricule ?? '',
              du: l.montantDuFcfa,
              paye: l.montantPayeFcfa,
              reste: l.resteFcfa,
              surplus: l.surplusFcfa,
              statut: l.statut,
            ),
      ],
      cotisationPeriode: suivi?.periode ?? '',
      cotisationMontant: config?.montantFcfa,
      cotisationPeriodicite: config?.periodicite ?? '',
      objectifs: [
        if (campagnes != null)
          for (final c in campagnes)
            BureauObjectif(
              id: c.id,
              nom: c.nom,
              objectif: c.objectifFcfa,
              collecte: c.totalCollecte,
              pourcentage: c.pourcentage,
              statut: c.statut,
              debut: c.dateDebut?.toIso8601String() ?? '',
              fin: c.dateFin?.toIso8601String() ?? '',
              nombre: c.nombreContributions,
            ),
      ],
      sycebnl: sycebnl == null ? null : _resumeSycebnl(sycebnl),
      rapportMois: [
        if (rapport != null)
          for (final l in rapport.parMois)
            BureauRapportMois(
              mois: '${l['mois'] ?? ''}',
              type: '${l['type'] ?? ''}',
              total:
                  (l['total_fcfa'] as num?)?.toInt() ??
                  (l['entrees'] as num?)?.toInt() ??
                  0,
            ),
      ],
    );
  }

  BureauResumeSycebnl _resumeSycebnl(EtatsSycebnl e) => BureauResumeSycebnl(
    annee: e.annee,
    produitsExploitation: e.produitsExploitation,
    chargesExploitation: e.chargesExploitation,
    produitsFinanciers: e.produitsFinanciers,
    chargesFinancieres: e.chargesFinancieres,
    actifImmobilise: e.actifImmobilise,
    actifCirculant: e.actifCirculant,
    tresorerieActif: e.tresorerieActif,
    fondsPropres: e.fondsPropres,
    dettes: e.dettes,
    tresoreriePassif: e.tresoreriePassif,
    notesRedigees: e.notesRedigees,
    montantsRattaches: e.montantsRattaches,
    fluxInvestissement: e.fluxInvestissement,
    fluxFinancement: e.fluxFinancement,
  );

  @override
  Future<BureauResumeSycebnl?> sycebnlAnnee(AppState etat, int annee) async {
    if (!etat.canReadFinances) return null;
    final etats = await _lire(() => etat.api.getDonneesSycebnl(annee: annee));
    return etats == null ? null : _resumeSycebnl(etats);
  }

  @override
  Future<BureauEcriture> creerRecette(
    AppState etat, {
    required String type,
    required int montant,
    required String canal,
    String? membreId,
    String? reference,
    String? note,
    String? date,
  }) => _ecrire(
    etat,
    type: 'contribution.creer',
    charge: {
      'type': type,
      'amount_fcfa': montant,
      'payment_method': canal,
      'member_id': membreId,
      'payment_ref': reference,
      'note': note,
      'date_contribution': date,
    },
    direct:
        () async => etat.api.createContribution(
          type: type,
          amountFcfa: montant,
          paymentMethod: canal,
          paymentRef: reference,
          memberId: membreId,
          note: note,
          dateContribution: date,
        ),
    action: 'Recette créée',
    cible: type,
    apres: '$type · $montant · $canal',
  );

  @override
  Future<BureauEcriture> creerDepense(
    AppState etat, {
    required int montant,
    required String motif,
    String? canal,
    String? reference,
    String? date,
    String? fournisseur,
  }) => _ecrire(
    etat,
    type: 'bureau.depense.creer',
    charge: {
      'montant_fcfa': montant,
      'motif': motif,
      'mode_paiement': canal,
      'justificatif_ref': reference,
      'date_depense': date,
      'fournisseur_beneficiaire': fournisseur,
    },
    direct:
        () async => etat.api.creerDepenseComplete(
          montantFcfa: montant,
          motif: motif,
          modePaiement: canal,
          justificatifRef: reference,
          dateDepense: date,
          fournisseurBeneficiaire: fournisseur,
        ),
    action: 'Dépense créée',
    cible: motif,
    apres: '$motif · $montant · ${canal ?? ''}',
  );

  @override
  Future<BureauEcriture> statutContribution(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  ) => _ecrire(
    etat,
    type: 'bureau.contribution.statut',
    charge: {'id': ecriture.id, 'statut': statut},
    direct: () async => etat.api.setContributionStatus(ecriture.id, statut),
    action:
        statut == 'confirme' ? 'Contribution validée' : 'Contribution refusée',
    cible: ecriture.libelle,
    avant: ecriture.statut,
    apres: statut,
  );

  @override
  Future<BureauEcriture> statutDepense(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  ) => _ecrire(
    etat,
    type: 'bureau.depense.statut',
    charge: {'id': ecriture.id, 'statut': statut},
    direct: () async => etat.api.setDepenseStatut(ecriture.id, statut),
    action: statut == 'refusee' ? 'Dépense refusée' : 'Dépense validée',
    cible: ecriture.libelle,
    avant: ecriture.statut,
    apres: statut,
  );

  @override
  Future<BureauEcriture> mouvementCaisse(
    AppState etat, {
    required String type,
    required int montant,
    required String motif,
    String? canal,
  }) => _ecrire(
    etat,
    type: 'bureau.caisse.mouvement',
    charge: {
      'type': type,
      'montant_fcfa': montant,
      'motif': motif,
      'canal': canal,
    },
    direct:
        () async => etat.api.createCaisseMouvement(
          type: type,
          montantFcfa: montant,
          motif: motif,
          canal: canal,
        ),
    action: 'Mouvement de caisse',
    cible: motif,
    apres: '$type · $montant',
  );

  @override
  Future<Uint8List> recuPdf(AppState etat, String contributionId) async {
    await _lire(() => etat.api.getReceipt(contributionId));
    return etat.api.telechargerRecuPdf(contributionId);
  }

  @override
  Future<Uint8List> sycebnlPdf(
    AppState etat, {
    required String etatSycebnl,
    required int annee,
  }) => etat.api.exporterSycebnlPdf(etat: etatSycebnl, annee: annee);

  @override
  Future<Uint8List> financesPdf(
    AppState etat, {
    required bool detail,
    required int annee,
  }) =>
      detail
          ? etat.api.exporterFinancesDetailPdf(
            from: '$annee-01-01',
            to: '$annee-12-31',
          )
          : etat.api.exporterFinancesResumePdf(annee: annee);

  @override
  Future<int> rejouerFile(AppState etat) async {
    final id = etat.user?.id;
    if (id == null) return 0;
    final avant =
        (await _file.lire(
          id,
        )).where((a) => _actionEgliseCourante(etat, a)).toList();
    final resultat = await _file.rejouer(
      id,
      etat.api,
      egliseId: etat.church?.id ?? '',
    );
    final restantes = (await _file.lire(id)).map((a) => a.cleClient).toSet();
    for (final a in avant.where((a) => !restantes.contains(a.cleClient))) {
      await _journaliser(
        etat,
        'Synchronisé',
        BureauActionSynchro.depuisFile(a).libelle,
        avant: '${a.charge['avant'] ?? ''}',
        apres: '${a.charge['apres'] ?? ''}',
        motif: '${a.charge['motif'] ?? ''}',
      );
    }
    return resultat.envoyees;
  }

  String _cleSauvegardes(AppState etat) =>
      'bureau_sauvegardes_${etat.user?.id ?? 'sans-compte'}_${etat.church?.id ?? 'sans-eglise'}';

  Future<List<BureauBaseLocale>> _sauvegardes(AppState etat) async {
    final compte = etat.user?.id ?? '';
    final eglise = etat.church?.id ?? '';
    if (compte.isEmpty || eglise.isEmpty) return const [];
    try {
      final brut = await _cache._stockage.read(key: _cleSauvegardes(etat));
      if (brut == null || brut.isEmpty) return const [];
      final decode = jsonDecode(brut);
      if (decode is! List) return const [];
      final liste = <BureauBaseLocale>[];
      for (final e in decode.whereType<String>()) {
        try {
          liste.add(
            BureauBaseLocale.decoder(e, compteId: compte, egliseId: eglise),
          );
        } catch (_) {
          // Sauvegarde corrompue ignorée, jamais restaurée.
        }
      }
      liste.sort((a, b) => b.creeeLe.compareTo(a.creeeLe));
      return liste;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<BureauEtatSynchro> etatSynchro(AppState etat) async {
    final id = etat.user?.id;
    final actions =
        id == null
            ? const <ActionEnFile>[]
            : (await _lire(() => _file.lire(id)) ?? const <ActionEnFile>[])
                .where((a) => _actionEgliseCourante(etat, a))
                .toList();
    final sauvegardes = await _sauvegardes(etat);
    final cache = await _cache.lire(etat);
    return BureauEtatSynchro(
      actions: actions.map(BureauActionSynchro.depuisFile).toList(),
      historique: await historique(etat),
      sauvegardes: sauvegardes.map((e) => e.info).toList(),
      derniereSynchro: cache?.synchroniseLe,
    );
  }

  @override
  Future<void> resoudreConflit(
    AppState etat,
    String cleClient, {
    required bool garderLocal,
  }) async {
    final id = etat.user?.id;
    if (id == null) return;
    final actions = await _file.lire(id);
    final action = actions.where((a) => a.cleClient == cleClient).firstOrNull;
    if (action == null) return;
    if (!garderLocal) {
      await _file.retirer(id, cleClient);
      await _journaliser(
        etat,
        'Conflit, serveur gardé',
        BureauActionSynchro.depuisFile(action).libelle,
        avant: '${action.charge['avant'] ?? ''}',
        apres: action.serveur,
        motif: '${action.charge['motif'] ?? ''}',
      );
      return;
    }
    await _file.remplacer(
      id,
      action.copie(
        charge: {...action.charge, '_resolution': 'local'},
        effacerErreur: true,
        conflit: false,
      ),
    );
    await _journaliser(
      etat,
      'Conflit, local gardé',
      BureauActionSynchro.depuisFile(action).libelle,
      avant: action.serveur,
      apres: '${action.charge['apres'] ?? ''}',
      motif: '${action.charge['motif'] ?? ''}',
    );
    await rejouerFile(etat);
  }

  Future<BureauSauvegardeInfo> _sauvegarder(
    AppState etat, {
    required bool automatique,
  }) async {
    final compte = etat.user?.id ?? '';
    final eglise = etat.church?.id ?? '';
    if (compte.isEmpty || eglise.isEmpty) {
      throw const ApiException('Compte église requis.', 401, 'sans_compte');
    }
    final base = BureauBaseLocale(
      compteId: compte,
      egliseId: eglise,
      donnees: await _cache.lire(etat) ?? const BureauDonnees(),
      historique: await historique(etat),
      actions:
          (await _file.lire(
            compte,
          )).where((a) => _actionEgliseCourante(etat, a)).toList(),
      creeeLe: DateTime.now(),
      automatique: automatique,
    );
    final anciennes = await _sauvegardes(etat);
    final toutes = [base, ...anciennes].take(3).toList();
    await _cache._stockage.write(
      key: _cleSauvegardes(etat),
      value: jsonEncode(toutes.map((e) => e.encoder()).toList()),
    );
    await _journaliser(
      etat,
      automatique ? 'Sauvegarde automatique' : 'Sauvegarde locale',
      etat.church?.nomAffiche ?? '',
      apres: 'Protégée et vérifiée',
    );
    return base.info;
  }

  @override
  Future<BureauSauvegardeInfo> sauvegarderLocale(AppState etat) =>
      _sauvegarder(etat, automatique: false);

  @override
  Future<void> restaurerLocale(AppState etat) async {
    final sauvegardes = await _sauvegardes(etat);
    if (sauvegardes.isEmpty) {
      throw const ApiException(
        'Aucune sauvegarde locale valide.',
        404,
        'sans_sauvegarde',
      );
    }
    final base = sauvegardes.first;
    final compte = etat.user?.id;
    final eglise = etat.church?.id;
    if (compte == null || eglise == null) return;
    // État actuel gardé avant restauration, retour possible.
    final actuel = BureauBaseLocale(
      compteId: compte,
      egliseId: eglise,
      donnees: await _cache.lire(etat) ?? const BureauDonnees(),
      historique: await historique(etat),
      actions:
          (await _file.lire(
            compte,
          )).where((a) => _actionEgliseCourante(etat, a)).toList(),
      creeeLe: DateTime.now(),
      automatique: true,
    );
    await _cache._stockage.write(
      key: _cleSauvegardes(etat),
      value: jsonEncode(
        [
          base,
          actuel,
          ...sauvegardes.skip(1),
        ].take(3).map((e) => e.encoder()).toList(),
      ),
    );
    // Reprise coupure, écritures ordre fixe, file restaurée telle
    // quelle, aucune action perdue ni rejouée en silence.
    await _cache.sauver(etat, base.donnees);
    await _cache._stockage.write(
      key: _cleHistorique(etat),
      value: jsonEncode(base.historique.map((e) => e.toJson()).toList()),
    );
    final fileActuelle = await _file.lire(compte);
    final fusion = <String, ActionEnFile>{
      for (final a in base.actions) a.cleClient: a,
      for (final a in fileActuelle) a.cleClient: a,
    };
    await _file.sauverTout(compte, fusion.values.toList());
    await _journaliser(
      etat,
      'Restauration locale',
      etat.church?.nomAffiche ?? '',
      apres: 'Protégée et vérifiée',
    );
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
    bool? archive,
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

/// Écritures lot 3. File hors ligne rejouable via _ecrire,
/// conflit jamais écrasé, argent sur le compte de l’église.
abstract class BureauSourceLot3 {
  Future<BureauResumeSycebnl?> sycebnlAnnee(AppState etat, int annee);
  Future<BureauEcriture> creerRecette(
    AppState etat, {
    required String type,
    required int montant,
    required String canal,
    String? membreId,
    String? reference,
    String? note,
    String? date,
  });
  Future<BureauEcriture> creerDepense(
    AppState etat, {
    required int montant,
    required String motif,
    String? canal,
    String? reference,
    String? date,
    String? fournisseur,
  });
  Future<BureauEcriture> statutContribution(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  );
  Future<BureauEcriture> statutDepense(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  );
  Future<BureauEcriture> mouvementCaisse(
    AppState etat, {
    required String type,
    required int montant,
    required String motif,
    String? canal,
  });
  Future<Uint8List> recuPdf(AppState etat, String contributionId);
  Future<Uint8List> sycebnlPdf(
    AppState etat, {
    required String etatSycebnl,
    required int annee,
  });
  Future<Uint8List> financesPdf(
    AppState etat, {
    required bool detail,
    required int annee,
  });
}
