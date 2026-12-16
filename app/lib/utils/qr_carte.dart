import 'dart:convert';

/// QR de la carte de membre.
///
/// Nouveau format (lot C, écart E-01) : le matricule seul, par
/// exemple `M-AB-010190-01`. Le code de tutelle de l'église n'est
/// plus encodé : il ne doit jamais être exposé au fidèle, ni à
/// l'affichage ni dans le QR qu'il présente ou partage. Le matricule
/// est unique dans tout le système et le serveur ne retrouve le
/// membre que dans l'église de la session du scanner : l'isolation
/// ne dépend pas du payload.
///
/// Compatibilité lecture : les cartes déjà émises contiennent
/// `CODE_EGLISE:MATRICULE`, et l'ancien export portefeuille un JSON
/// `{"type":"carte_membre","matricule":...,"eglise":...}`. Les deux
/// restent lus ; quand le code de l'église de session est connu, un
/// ancien QR portant un autre code est refusé tout de suite, sans
/// jamais réafficher ce code. Le serveur revérifie de son côté.
class QrCarteResult {
  final String? matricule;
  final String? erreur;

  const QrCarteResult.ok(this.matricule) : erreur = null;
  const QrCarteResult.erreur(this.erreur) : matricule = null;

  bool get ok => matricule != null;
}

/// Payload QR à générer pour une carte de membre : matricule seul.
/// Point unique de génération, pour qu'aucun écran ne réencode un
/// code d'église dans le QR.
String payloadQrCarte(String matricule) => matricule.trim().toUpperCase();

const _erreurAutreEglise =
    'Cette carte appartient à une autre église. '
    'Elle ne peut pas être pointée ici.';

/// Lit le contenu brut d'un QR de carte et renvoie le matricule à
/// pointer, ou une erreur claire en français.
///
/// [codeEglise] est le code de tutelle de l'église active de la
/// session du scanner (espace église seulement, jamais affiché au
/// fidèle) : il ne sert qu'à refuser un ancien QR d'une autre
/// église. Un nouveau QR (matricule seul) n'en a pas besoin.
QrCarteResult lireQrCarte(String brut, {String? codeEglise}) {
  final contenu = brut.trim();
  if (contenu.isEmpty) {
    return const QrCarteResult.erreur('QR vide ou illisible.');
  }

  String? codeQr;
  String matricule;

  if (contenu.startsWith('{')) {
    // Ancien export portefeuille : JSON carte_membre.
    Object? decode;
    try {
      decode = jsonDecode(contenu);
    } on FormatException {
      return const QrCarteResult.erreur('QR de carte invalide.');
    }
    if (decode is! Map<String, dynamic> ||
        decode['type'] != 'carte_membre' ||
        decode['matricule'] is! String) {
      return const QrCarteResult.erreur('QR de carte invalide.');
    }
    matricule = (decode['matricule'] as String).trim();
    final eglise = decode['eglise'];
    if (eglise is String && eglise.trim().isNotEmpty) {
      codeQr = eglise.trim();
    }
  } else {
    final deuxPoints = contenu.indexOf(':');
    if (deuxPoints < 0) {
      matricule = contenu;
    } else {
      // Ancienne carte : CODE_EGLISE:MATRICULE.
      codeQr = contenu.substring(0, deuxPoints).trim();
      matricule = contenu.substring(deuxPoints + 1).trim();
      if (codeQr.isEmpty) {
        return const QrCarteResult.erreur('QR de carte invalide.');
      }
    }
  }

  if (matricule.isEmpty) {
    return const QrCarteResult.erreur('QR de carte invalide.');
  }
  if (codeQr != null &&
      codeEglise != null &&
      codeEglise.isNotEmpty &&
      codeQr.toUpperCase() != codeEglise.toUpperCase()) {
    return const QrCarteResult.erreur(_erreurAutreEglise);
  }
  return QrCarteResult.ok(matricule.toUpperCase());
}
