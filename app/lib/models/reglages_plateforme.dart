/// Réglages plateforme réels, `GET /plateforme/reglages`.
/// Offres, essai, grâce. Enregistrés par le super admin.
class ReglagesPlateforme {
  const ReglagesPlateforme({
    required this.offre1AnFcfa,
    required this.offre3AnsFcfa,
    required this.offre10AnsFcfa,
    required this.essaiJours,
    required this.graceJours,
  });

  final int offre1AnFcfa;
  final int offre3AnsFcfa;
  final int offre10AnsFcfa;
  final int essaiJours;
  final int graceJours;

  factory ReglagesPlateforme.fromJson(Map<String, dynamic> json) {
    int lire(String cle, int defaut) => (json[cle] as num?)?.toInt() ?? defaut;
    return ReglagesPlateforme(
      offre1AnFcfa: lire('offre_1_an_fcfa', 200000),
      offre3AnsFcfa: lire('offre_3_ans_fcfa', 540000),
      offre10AnsFcfa: lire('offre_10_ans_fcfa', 1600000),
      essaiJours: lire('essai_jours', 30),
      graceJours: lire('grace_jours', 30),
    );
  }

  Map<String, dynamic> toJson() => {
    'offre_1_an_fcfa': offre1AnFcfa,
    'offre_3_ans_fcfa': offre3AnsFcfa,
    'offre_10_ans_fcfa': offre10AnsFcfa,
    'essai_jours': essaiJours,
    'grace_jours': graceJours,
  };
}
