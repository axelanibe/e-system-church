import 'abonnement.dart';

/// Réglages plateforme réels, `GET /plateforme/reglages`.
/// Offres, essai, grâce. Enregistrés par le super admin.
class ReglagesPlateforme {
  const ReglagesPlateforme({
    required this.offre1AnFcfa,
    required this.offre3AnsFcfa,
    required this.offre10AnsFcfa,
    required this.essaiJours,
    required this.graceJours,
    this.plans = const [],
    this.pack5GoFcfa = 10000,
    this.pack10GoFcfa = 18000,
    this.pack25GoFcfa = 40000,
    this.pack5GoCad = 60,
    this.pack10GoCad = 100,
    this.pack25GoCad = 200,
  });

  final int offre1AnFcfa;
  final int offre3AnsFcfa;
  final int offre10AnsFcfa;
  final int essaiJours;
  final int graceJours;
  final List<PlanAbonnement> plans;
  final int pack5GoFcfa;
  final int pack10GoFcfa;
  final int pack25GoFcfa;
  final int pack5GoCad;
  final int pack10GoCad;
  final int pack25GoCad;

  factory ReglagesPlateforme.fromJson(Map<String, dynamic> json) {
    int lire(String cle, int defaut) => (json[cle] as num?)?.toInt() ?? defaut;
    int prixPack(int taille, int defaut) {
      for (final brut in json['packs_prix'] as List<dynamic>? ?? const []) {
        if (brut is Map && (brut['taille_go'] as num?)?.toInt() == taille) {
          return (brut['montant_fcfa'] as num?)?.toInt() ?? defaut;
        }
      }
      return defaut;
    }

    int prixPackCanada(int taille, int defaut) {
      for (final brut
          in json['packs_prix_canada'] as List<dynamic>? ?? const []) {
        if (brut is Map && (brut['taille_go'] as num?)?.toInt() == taille) {
          return (brut['montant_cad'] as num?)?.toInt() ?? defaut;
        }
      }
      return defaut;
    }

    return ReglagesPlateforme(
      offre1AnFcfa: lire('offre_1_an_fcfa', 150000),
      offre3AnsFcfa: lire('offre_3_ans_fcfa', 405000),
      offre10AnsFcfa: lire('offre_10_ans_fcfa', 1200000),
      essaiJours: lire('essai_jours', 30),
      graceJours: lire('grace_jours', 5),
      plans:
          (json['plans'] as List<dynamic>? ?? const [])
              .whereType<Map>()
              .map((e) => PlanAbonnement.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
      pack5GoFcfa: prixPack(5, 10000),
      pack10GoFcfa: prixPack(10, 18000),
      pack25GoFcfa: prixPack(25, 40000),
      pack5GoCad: prixPackCanada(5, 60),
      pack10GoCad: prixPackCanada(10, 100),
      pack25GoCad: prixPackCanada(25, 200),
    );
  }

  Map<String, dynamic> toJson() => {
    'offre_1_an_fcfa': offre1AnFcfa,
    'offre_3_ans_fcfa': offre3AnsFcfa,
    'offre_10_ans_fcfa': offre10AnsFcfa,
    'essai_jours': essaiJours,
    'grace_jours': 5,
    'packs_prix': [
      {'taille_go': 5, 'montant_fcfa': pack5GoFcfa},
      {'taille_go': 10, 'montant_fcfa': pack10GoFcfa},
      {'taille_go': 25, 'montant_fcfa': pack25GoFcfa},
    ],
    'packs_prix_canada': [
      {'taille_go': 5, 'montant_cad': pack5GoCad},
      {'taille_go': 10, 'montant_cad': pack10GoCad},
      {'taille_go': 25, 'montant_cad': pack25GoCad},
    ],
    'plans': [
      for (final p in plans)
        {
          'code': p.code,
          'membres_max': p.membresMax,
          'annexes_max': p.annexesMax,
          'stockage_octets': p.stockageOctets,
          'prix_annuel_fcfa': p.prixAnnuelFcfa,
          'prix_annuel_cad': p.prixAnnuelCad,
          'publication_enseignements': p.publicationEnseignements,
        },
    ],
  };
}
