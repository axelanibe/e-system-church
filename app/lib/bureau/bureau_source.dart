import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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

class BureauSourceApi implements BureauSource {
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

    final membres = voit(BureauModule.membres)
        ? await _lire(() => api.getMembers(limit: 50))
        : null;
    final cultes =
        voit(BureauModule.cultes) ? await _lire(api.getCultes) : null;
    final visiteurs =
        voit(BureauModule.visiteurs) ? await _lire(api.getVisiteurs) : null;
    final departements = voit(BureauModule.departements)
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
    final biens = voit(BureauModule.patrimoine)
        ? await _lire(api.getBiensPatrimoine)
        : null;
    final annexes =
        voit(BureauModule.annexes) ? await _lire(api.getAnnexes) : null;
    final notifications = await _lire(api.getNotifications);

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
        BureauModule.comptabilite: etat.canReadFinances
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

  @override
  Future<int> rejouerFile(AppState etat) async {
    final id = etat.user?.id;
    if (id == null) return 0;
    final resultat = await _file.rejouer(id, etat.api);
    return resultat.envoyees;
  }
}
