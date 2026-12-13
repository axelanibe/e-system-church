import '../utils/format.dart';

/// Membre d'une église (`members`). Le matricule est unique dans tout le système (nouveaux numéros, M-LA-171268-01).
class Member {
  final String id;
  final String matricule;
  final String fullName;
  final String? phone;
  final String? email;
  final String? birthDate; // « AAAA-MM-JJ »
  final bool anneeNaissanceVisible;
  /// Sexe du membre : 'M' ou 'F' (null = non précisé). Il entre dans le
  /// matricule québécois (règle +50 au mois pour les femmes).
  final String? sexe;
  final String? department;
  /// Fonction du membre (libellé « Fonction », catalogue `fonctions`).
  /// Null ou « Aucun » veut dire sans fonction précise.
  final String? fonction;
  /// Poste du membre (catalogue `postes`), séparé de la fonction et du
  /// département (document d'architecture, §4).
  final String? poste;
  final String? cellGroup;
  final String status; // actif | nouveau_converti | inactif
  /// Dernier statut riche (membre_statuts) : null si aucun changement
  /// enregistré. « ancien » veut dire ancien membre, distinct d'inactif.
  final String? statutRiche;
  /// Dates d'événements de vie (US7, migration 019) : « AAAA-MM-JJ »,
  /// null tant que non renseignées.
  final String? dateMariage;
  final String? dateConversion;
  /// Date de baptême (table `baptemes`, renvoyée par `GET /moi/carte`,
  /// migration 020) : « AAAA-MM-JJ », null tant que non renseignée.
  final String? baptemeDate;
  final DateTime? createdAt;

  /// Photo du membre (migration 018) : URL fournie par le membre ou
  /// l'église, null tant qu'aucune photo n'est fournie, jamais inventée.
  final String? photoUrl;

  const Member({
    required this.id,
    required this.matricule,
    required this.fullName,
    this.phone,
    this.email,
    this.birthDate,
    this.anneeNaissanceVisible = true,
    this.sexe,
    this.department,
    this.fonction,
    this.poste,
    this.cellGroup,
    required this.status,
    this.statutRiche,
    this.dateMariage,
    this.dateConversion,
    this.baptemeDate,
    this.createdAt,
    this.photoUrl,
  });

  factory Member.fromJson(Map<String, dynamic> json) => Member(
        id: json['id'] as String,
        matricule: json['matricule'] as String,
        fullName: json['full_name'] as String,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        birthDate: json['birth_date'] as String?,
        anneeNaissanceVisible: json['annee_naissance_visible'] as bool? ?? true,
        sexe: json['sexe'] as String?,
        department: json['department'] as String?,
        fonction: json['fonction'] as String?,
        poste: json['poste'] as String?,
        cellGroup: json['cell_group'] as String?,
        status: json['status'] as String? ?? 'actif',
        statutRiche: json['statut_riche'] as String?,
        dateMariage: json['date_mariage'] as String?,
        dateConversion: json['date_conversion'] as String?,
        baptemeDate: json['bapteme_date'] as String?,
        createdAt: parseDate(json['created_at'] as String?),
        photoUrl: json['photo_url'] as String?,
      );

  static String labelForStatus(String status) {
    switch (status) {
      case 'actif':
        return 'Actif';
      case 'nouveau_converti':
        return 'Nouveau converti';
      case 'inactif':
        return 'Inactif';
      case 'ancien':
        return 'Ancien';
      default:
        return status;
    }
  }

  String get statusLabel => labelForStatus(status);

  /// Anniversaire affiché, jour et mois, année seulement si visible.
  /// L'âge n'est jamais affiché.
  String get anniversaireAffiche {
    final d = DateTime.tryParse(birthDate ?? '');
    if (d == null) return '—';
    const mois = ['janvier','février','mars','avril','mai','juin','juillet','août','septembre','octobre','novembre','décembre'];
    final base = '${d.day} ${mois[d.month - 1]}';
    return anneeNaissanceVisible ? '$base ${d.year}' : base;
  }

  /// Statut affiché : « Ancien » quand le dernier statut riche est
  /// « ancien », sinon le statut simple. Un ancien membre est distinct
  /// d'un membre inactif.
  String get statutAffiche =>
      statutRiche == 'ancien' ? 'Ancien' : statusLabel;

  bool get estAncien => statutRiche == 'ancien';

  /// Fonction affichée sur le profil et la carte : sans fonction précise
  /// (« Aucun » ou vide), la carte montre « Membre ».
  String get fonctionAffichee {
    final f = fonction?.trim() ?? '';
    if (f.isEmpty || f == 'Aucun') return 'Membre';
    return f;
  }
}

/// Page de membres (`GET /membres` : `{ total, membres }`).
class MemberPage {
  final int total;
  final List<Member> membres;

  const MemberPage({required this.total, required this.membres});
}
