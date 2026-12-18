/// Chiffres globaux de la plateforme (`GET /plateforme/chiffres`).
/// Quatre chiffres accueil, compteurs Assistance et expirations.
/// Aucun détail nominatif dans ces chiffres.
class ChiffresPlateforme {
  final int eglisesMeres;
  final int branches;
  final int eglisesTotal;
  final int membresActifs;
  final int nombreContributions;
  final int totalContributionsFcfa;
  final int depensesFcfa;
  final int eglisesClientes;
  final int essaisEnCours;
  final int abonnementsActifs;
  final int revenus12MoisFcfa;

  /// Revenus de la période demandée (`revenus_periode_fcfa`).
  /// Null quand le serveur ne le renvoie pas encore, repli 12 mois.
  final int? revenusPeriodeFcfa;
  final int assistanceOuvertes;
  final int expirationsProches;

  const ChiffresPlateforme({
    required this.eglisesMeres,
    required this.branches,
    required this.eglisesTotal,
    required this.membresActifs,
    required this.nombreContributions,
    required this.totalContributionsFcfa,
    required this.depensesFcfa,
    this.eglisesClientes = 0,
    this.essaisEnCours = 0,
    this.abonnementsActifs = 0,
    this.revenus12MoisFcfa = 0,
    this.revenusPeriodeFcfa,
    this.assistanceOuvertes = 0,
    this.expirationsProches = 0,
  });

  factory ChiffresPlateforme.fromJson(Map<String, dynamic> json) {
    int lire(String cle) {
      final valeur = json[cle];
      if (valeur is num) return valeur.toInt();
      return int.tryParse('${valeur ?? ''}') ?? 0;
    }

    final meres = lire('eglises_meres');
    return ChiffresPlateforme(
      eglisesMeres: meres,
      branches: lire('branches'),
      eglisesTotal: lire('eglises_total'),
      membresActifs: lire('membres_actifs'),
      nombreContributions: lire('nombre_contributions'),
      totalContributionsFcfa: lire('total_contributions_fcfa'),
      depensesFcfa: lire('depenses_fcfa'),
      eglisesClientes:
          json.containsKey('eglises_clientes')
              ? lire('eglises_clientes')
              : meres,
      essaisEnCours: lire('essais_en_cours'),
      abonnementsActifs: lire('abonnements_actifs'),
      revenus12MoisFcfa: lire('revenus_12_mois_fcfa'),
      revenusPeriodeFcfa:
          json.containsKey('revenus_periode_fcfa')
              ? lire('revenus_periode_fcfa')
              : null,
      assistanceOuvertes: lire('assistance_ouvertes'),
      expirationsProches: lire('expirations_proches'),
    );
  }

  /// Revenus affichés, période choisie, repli 12 mois.
  int get revenusPeriode => revenusPeriodeFcfa ?? revenus12MoisFcfa;
}
