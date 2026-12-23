import 'dart:typed_data';
import 'dart:ui';

import '../models/abonnement.dart';
import '../models/reglages_plateforme.dart';
import '../models/activites.dart';
import '../models/attestation.dart';
import '../models/annexe.dart';
import '../models/anniversaire.dart';
import '../models/announcement.dart';
import '../models/auth.dart';
import '../models/biens.dart';
import '../models/bienvenue_adresse.dart';
import '../models/bible.dart';
import '../models/campagne.dart';
import '../models/church.dart';
import '../models/code_tutelle.dart';
import '../models/contribution.dart';
import '../models/cultes.dart';
import '../models/centre_accueil.dart';
import '../models/projection_tablette.dart';
import '../models/checkin_enfant.dart';
import '../models/enfants.dart';
import '../models/ecole_biblique.dart';
import '../models/fidele.dart';
import '../models/confiance.dart';
import '../models/corrections.dart';
import '../models/depot_sycebnl.dart';
import '../models/finances.dart';
import '../models/frequentation.dart';
import '../models/gouvernance.dart';
import '../models/identite.dart';
import '../models/enseignement_audio.dart';
import '../models/medias.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../models/messagerie.dart';
import '../models/nettoyage_test.dart';
import '../models/suppression_eglise.dart';
import '../models/paiements.dart';
import '../models/parametres.dart';
import '../models/pastoral.dart';
import '../models/presences.dart';
import '../models/qr_presence.dart';
import '../models/prieres.dart';
import '../models/chaine_priere.dart';
import '../models/profil.dart';
import '../models/plateforme.dart';
import '../models/rsvp.dart';
import '../models/acces_plateforme.dart';
import '../models/transfert.dart';
import '../models/rapport.dart';
import '../models/rapport_annexe.dart';
import '../models/rapports_culte_activite.dart';
import '../models/rattachement.dart';
import '../models/serviteurs.dart';
import '../models/stats.dart';
import '../models/sycebnl.dart';
import '../models/temoignage.dart';
import '../models/us_restantes.dart';

/// Erreur renvoyée par l'API (ou par le service en mode démo).
/// `code` est le code d'erreur du serveur (`code_2fa_requis`,
/// `hors_ligne`…) quand il existe : les écrans décident avec lui,
/// pas avec le texte du message.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;

  /// Délai avant nouvel essai, en secondes, quand le serveur le donne.
  /// Connexion verrouillée, réponse 423.
  final int? retryAfterSeconds;
  final Map<String, dynamic>? data;

  const ApiException(
    this.message, [
    this.statusCode,
    this.code,
    this.retryAfterSeconds,
    this.data,
  ]);

  @override
  String toString() => message;
}

/// Interface unique parlée par les écrans. Une seule implémentation :
/// [HttpApiService] (API réelle). Les écrans ne connaissent que cette
/// interface. Les listes vides restent vides : l'écran affiche un état vide.
abstract class ApiService {
  // -- Authentification -----------------------------------------------------
  /// Connexion par e-mail ou par téléphone : `identifiant` est l'un ou
  /// l'autre, le mot de passe est le même dans les deux cas. Avec
  /// `plateforme: true`, seule une connexion Plateforme est acceptée
  /// (admin de la plateforme ou aide) ; sinon, seules les connexions
  /// églises et membres le sont.
  Future<AuthResult> login({
    required String identifiant,
    required String password,
    bool plateforme = false,
    bool bureau = false,
    String? code2fa,
  });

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
    // Logo choisi à l'inscription (facultatif) : téléversé après la
    // création de l'église, comme dans Mon église.
    String? logoBase64,
    String? logoFilename,
    // Pack capacité enseignements optionnel, 5, 10 ou 25 Go.
    // Commande en attente, total figé au paiement seulement.
    int? packCapaciteGo,
    String? paysIso,
    String? country,
    String? affiliation,
    String? nomMinistere,
    String? nomTemple,
    String? adresse,
  });

  Future<Map<String, dynamic>> demandePareFeu(Map<String, dynamic> payload);

  /// Contrôle quota avant inscription annexe. Réponse neutre,
  /// aucune donnée de l'église mère.
  Future<Map<String, dynamic>> verifierQuotaAnnexe({
    String? codeTutelle,
    String? mereId,
  });
  Future<List<Map<String, dynamic>>> demandesPareFeuPlateforme();
  Future<Map<String, dynamic>> demandePareFeuPlateforme(String id);
  Future<Map<String, dynamic>> deciderPareFeuPlateforme(
    String id, {
    required String decision,
    String? motif,
  });

  Future<MeResult> me();

  // -- Mot de passe et accès fidèle (modules 15-16) -------------------------
  /// Demande de réinitialisation : renvoie vrai si un e-mail a été envoyé
  /// (faux si le SMTP n'est pas configuré — l'admin transmet le lien).
  /// La réponse ne révèle jamais si l'e-mail existe.
  Future<bool> forgotPassword({required String email});

  /// Réinitialisation par jeton (lien reçu par e-mail ou de l'admin).
  Future<void> resetPassword({required String token, required String password});

  /// Réinitialisation par code visible courriel, saisie manuelle.
  Future<void> resetPasswordCode({
    required String email,
    required String code,
    required String password,
  });

  /// Initialisation du mot de passe par jeton d'invitation.
  Future<void> initPassword({required String token, required String password});

  /// Changement de mot de passe (connecté) : vérifie l'ancien.
  Future<void> changePassword({
    required String ancien,
    required String nouveau,
  });

  /// Invitation par l'admin : crée le compte (sans mot de passe) et renvoie
  /// le lien d'invitation à transmettre. `memberId` lie la fiche membre.
  Future<String> inviter({
    required String email,
    required String role,
    String? memberId,
    String? fullName,
  });

  /// Réinitialisation admin envoyée au destinataire seulement.
  Future<String> adminResetLink({required String email});

  /// Inscription fidèle par matricule : liée immédiatement (avec session)
  /// si l'e-mail concorde avec la fiche membre, demande en attente sinon.
  /// Ancien parcours, conservé côté serveur ; l'écran n'y renvoie plus.
  /// `codeFidele` (optionnel) restreint la recherche du matricule à
  /// l'église de ce code, pour éviter l'inscription dans la mauvaise
  /// église (le matricule est unique par église, pas global).
  Future<FideleInscriptionResult> registerFidele({
    required String email,
    required String password,
    required String matricule,
    String? codeFidele,
  });

  /// Inscription membre par code fidèle, sans validation : le code fait
  /// foi, le matricule est attribué automatiquement, la fiche membre et
  /// la carte sont créées tout de suite, le compte est lié immédiatement.
  /// `codeEglise` est le code fidèle de l'église (ESC-F-…), pas le code
  /// de tutelle (ESC-…, réservé aux églises qui se rattachent).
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
  });

  /// Mon profil fidèle (`GET /moi`) : utilisateur, église, rôle, membre lié.
  Future<Map<String, dynamic>> creerInvitationGroupe({
    required String typeGroupe,
    required String nomGroupe,
    String? groupeId,
  });
  Future<Map<String, dynamic>> resoudreInvitationGroupe(String code);

  Future<FideleProfil> getMoi();

  /// Modifie mon profil (`PATCH /moi/profil`, lot 7) : nom, e-mail
  /// ou téléphone. Chaîne vide : retirer le contact si l'autre
  /// reste. La photo n'est pas modifiable, aucun stockage durable
  /// côté serveur. Rend l'utilisateur à jour.
  Future<AppUser> modifierProfil({
    String? fullName,
    String? email,
    String? phone,
    String? birthDate,
    bool? anneeNaissanceVisible,
  });

  /// Supprime mon compte (`DELETE /moi/compte`, lot 7), confirmation
  /// par mot de passe. Données personnelles effacées côté serveur,
  /// sessions révoquées. L'appelant déconnecte ensuite.
  Future<void> supprimerCompte({required String motDePasse});

  /// Demandes de liaison en attente de mon église (admin).
  Future<List<DemandeLiaison>> getDemandesLiaison();

  /// Valider / refuser une demande de liaison (admin).
  Future<void> decideDemandeLiaison(String id, {required bool accept});

  // -- Lectures fidèle (rôle membre, son église, ses données) ---------------
  Future<List<Announcement>> getMesAnnonces();

  /// Nombre de mes annonces non lues (migration 018).
  Future<int> getAnnoncesNonLues();

  /// Marquer une de mes annonces comme lue (idempotente).
  Future<void> marquerAnnonceLue(String id);

  Future<List<Culte>> getMesCultes();

  /// Mes activités à venir publiées (V1, migration 039).
  Future<List<Activite>> getMesActivites();

  /// Une activité publiée de mon église, depuis cloche ou push.
  Future<Activite> getMonActivite(String id);

  Future<List<Presence>> getMesPresences();

  Future<List<Contribution>> getMesContributions();

  /// Mes attestations annuelles de dons (US3, rôle membre, les miennes).
  Future<List<Attestation>> getMesAttestations();

  /// Ma carte de membre (fiche + église).
  Future<MaCarte> getMaCarte();

  Future<MaCellule> getMaCellule();

  /// Mes notifications ciblées (`GET /moi/notifications`).
  Future<List<NotificationFidele>> getMesNotifications();

  /// Marquer une de mes notifications lue à son ouverture.
  Future<void> marquerNotificationLue(String id);

  /// Mon fil de messages avec mon église mère ou ma tutelle
  /// (migration 020) : conversation privée, dans l'application.
  Future<FilMessages> getMesMessages();

  /// Écrire un message à mon église mère ou à ma tutelle (migration 020).
  Future<MessageFidele> envoyerMessageFidele({required String corps});

  /// Enregistrer le jeton FCM de cet appareil pour les notifications push
  /// (`POST /messagerie/jetons`, tranche push FCM) : le serveur envoie
  /// ensuite les nouveaux messages en push. `plateforme` vaut `android`,
  /// `ios` ou `web`.
  Future<void> enregistrerJetonPush({
    required String jeton,
    required String plateforme,
  });

  /// Retirer le jeton FCM de cet appareil (`DELETE /messagerie/jetons`,
  /// à la déconnexion) : plus aucune notification push sur cet appareil.
  Future<void> retirerJetonPush({required String jeton});

  // -- Témoignages (lot 3c, 22 novembre 2026) -------------------------------
  // Routes livrées par `server/src/routes/temoignages.ts` : texte, photo,
  // vidéo ou audio, modération par l'admin de l'église (statuts
  // en_attente / approuve / rejete), isolation par church_id. Le média
  // part en base64 ; la durée (vidéo 60 s, audio 5 min) est vérifiée
  // côté application seulement, comme pour les stories de Connexion
  // Prophétique.
  Future<TemoignagesPageData> getTemoignages();

  /// Centre Accueil culte, file unique validée.
  Future<CentreAccueilData> getCentreAccueil();
  Future<DemandeCentreAccueil> creerDemandeCentreAccueil(
    Map<String, dynamic> corps,
  );
  Future<DemandeCentreAccueil> majDemandeCentreAccueil(
    String id,
    Map<String, dynamic> corps,
  );
  Future<SessionQrCentreAccueil> creerSessionQrCentreAccueil();
  Future<String> egliseCentreAccueilPublic(String jeton);
  Future<void> envoyerDemandeCentreAccueilPublic(
    String jeton,
    Map<String, dynamic> corps,
  );

  /// Projection tablette, appairage, file régie, direct pasteur.
  Future<ProjectionTabletteData> getProjectionTablette();
  Future<AppairageProjection> creerSessionProjectionTablette();
  Future<AppairageProjection> appairerProjectionTablette(
    Map<String, dynamic> corps,
  );
  Future<void> revoquerSessionProjectionTablette(String id);
  Future<void> reglagesProjectionTablette(bool directPasteur);
  Future<DemandeProjectionTablette> creerDemandeProjectionTablette(
    Map<String, dynamic> corps,
  );
  Future<DemandeProjectionTablette> majDemandeProjectionTablette(
    String id,
    Map<String, dynamic> corps,
  );
  Future<Map<String, dynamic>> contenuDemandeProjectionTablette(String id);
  Future<DemandeProjectionTablette> creerDemandeProjectionTabletteBinaire(
    Map<String, dynamic> corps,
    Uint8List octets, {
    void Function(double progression)? surProgression,
  });
  Future<Uint8List> contenuBinaireDemandeProjectionTablette(String id);
  Future<void> journalTelevisionIntelligente(Map<String, dynamic> corps);

  Future<Temoignage> publierTemoignage({
    String? texte,
    Uint8List? mediaOctets,
    String? mediaNom,
    String? mediaMime,
  });

  /// Modère un témoignage en attente : [statut] vaut 'approuve' ou
  /// 'rejete' (motif facultatif, pour le rejet). Admin_eglise seulement.
  Future<Temoignage> modererTemoignage(
    String id,
    String statut, {
    String? motifRejet,
  });

  /// Supprime un témoignage : son auteur ou l'admin de l'église.
  Future<void> supprimerTemoignage(String id);

  /// URL complète du média d'un témoignage, avec le jeton en paramètre
  /// `?token=` : le lecteur vidéo et l'afficheur d'image ne peuvent pas
  /// envoyer d'en-tête Authorization (même motif que le WebSocket de
  /// messagerie). Vide quand le témoignage n'a pas de média.
  String urlMediaTemoignage(Temoignage temoignage);

  /// « Je serai présent » au prochain culte (migration 020) : annonce
  /// de présence, sans pointage.
  Future<void> confirmerPresenceCulte(String culteId);

  /// Annuler ma confirmation de présence à un culte (migration 020).
  Future<void> annulerPresenceCulte(String culteId);

  /// « Je serai présent » à une activité (migration 040) : annonce
  /// de présence, sans pointage. Doublon refusé en 409 par le serveur.
  Future<void> confirmerPresenceActivite(String activiteId);

  /// Annuler ma confirmation de présence à une activité (migration 040).
  Future<void> annulerPresenceActivite(String activiteId);

  /// Confirmations « Je serai présent » pour un culte (lot 3b) :
  /// compteur + qui a confirmé. Admin et responsable de culte.
  Future<RsvpListe> getRsvpCulte(String culteId);

  /// Confirmations « Je serai présent » pour une activité (lot 3b).
  Future<RsvpListe> getRsvpActivite(String activiteId);

  /// Mon abonnement (tranche P3, migration 021) : l'abonnement de mon
  /// église mère, ou la couverture par la mère si je suis une annexe.
  Future<Abonnement> getMonAbonnement();
  Future<List<Map<String, dynamic>>> getFacturesAbonnement();

  /// Aperçu PayPal abonnement. FCFA et CAD figés serveur
  /// avant la feuille, avant Payer. Aucun montant client.
  Future<Map<String, dynamic>> apercuPaypalAbonnement({
    required int dureeAnnees,
    String planCode = 'base',
    String? codePromo,
    int? packTailleGo,
    int? packDureeAnnees,
  });

  /// Commande PayPal abonnement sur la facture de l'aperçu.
  /// Carte enregistrée par carteId, ou nouvelle carte hébergée
  /// avec enregistrement vault si enregistrerCarte.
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
  });

  /// Annuler une demande abonnement en attente, jamais payée.
  Future<Map<String, dynamic>> annulerDemandePaypalAbonnement(String factureId);

  /// Capture serveur après approbation PayPal.
  /// Activation seulement après vérification serveur.
  Future<Map<String, dynamic>> capturerCommandePaypalAbonnement(String orderId);

  /// Aperçu PayPal Offrir, FCFA et CAD figés serveur avant
  /// la feuille carte. Fidèle mère vers sa propre église,
  /// fidèle ou admin tutelle vers la mère racine.
  Future<Map<String, dynamic>> apercuPaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
  });

  /// Commande PayPal Offrir sur la facture de l'aperçu.
  /// Même feuille, carte enregistrée ou Autre carte.
  /// Aucun montant, taux ou devise du client.
  Future<Map<String, dynamic>> creerCommandePaypalOffrir({
    required int dureeAnnees,
    String planCode = 'base',
    int? packTailleGo,
    int? packDureeAnnees,
    String? factureId,
    String? apercuToken,
    bool enregistrerCarte = false,
    String? carteId,
  });

  /// Annuler une demande Offrir en attente, jamais payée.
  Future<Map<String, dynamic>> annulerDemandePaypalOffrir(String factureId);

  /// Capture Offrir serveur. Reçu donateur et activation
  /// seulement après vérification serveur.
  Future<Map<String, dynamic>> capturerCommandePaypalOffrir(String orderId);
  Future<Map<String, dynamic>> getOffrirAbonnementMere();
  Future<Map<String, dynamic>> annulerAbonnement({String? motif});
  Future<Map<String, dynamic>> supportAbonnement({
    required String sujet,
    required String message,
  });
  Future<List<Map<String, dynamic>>> getDemandesSupportAbonnement();
  Future<List<Map<String, dynamic>>> getEglisesPlateforme();
  Future<Map<String, dynamic>> creerEglisePlateforme({
    required String nom,
    required String ville,
    required String telephone,
    required String email,
    required String pasteurNom,
  });
  Future<Map<String, dynamic>> modifierEglisePlateforme(
    String id, {
    String? statut,
    int? prolongerJours,
  });
  Future<List<Map<String, dynamic>>> getSupportPlateforme();
  Future<Map<String, dynamic>> repondreSupportPlateforme(
    String id,
    String reponse,
  );
  Future<Map<String, dynamic>> getVisiteurPublic(String code);

  /// Recherche smart église puis temple, nom ou code.
  Future<List<Map<String, dynamic>>> rechercherEglises(String q);
  String urlAudioPublic(String code, String enseignementId);

  /// Cartes PayPal enregistrées et configuration champs
  /// hébergés. Réponse, client_id, environnement,
  /// user_id_token, items marque derniers_quatre expiration.
  /// Aucun secret, aucun numéro complet.
  Future<Map<String, dynamic>> getCartesPaiement();

  /// Setup token vault PayPal, ajout carte sans achat.
  /// Réponse, setup_token pour createVaultSetupToken.
  Future<Map<String, dynamic>> creerSetupTokenCartePaypal();

  /// Échange setup token approuvé contre carte vault serveur.
  Future<Map<String, dynamic>> enregistrerCartePaypal(String setupToken);
  Future<void> supprimerCartePaiement(String id);
  Future<List<Map<String, dynamic>>> getCodesPromoPlateforme();
  Future<List<Map<String, dynamic>>> getFacturesPlateforme();

  /// Programmer un code promo, période, plans et églises ciblés,
  /// plafonds, répétition annuelle et notification. Les champs de
  /// programmation sont optionnels, anciens appels inchangés.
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
  });

  /// Action sur un code programmé, pause, reprendre, dupliquer
  /// ou archiver. Retourne la réponse serveur complète.
  Future<Map<String, dynamic>> actionCodePromoPlateforme(
    String id,
    String action,
  );
  Future<void> setCodePromoActif(String id, bool actif);

  /// Valider un code promo pour la durée choisie (tranche P3) : la
  /// réduction dépend du code. Code inconnu, inactif ou hors dates :
  /// refusé (ApiException).
  Future<ValidationCodePromo> validerCodePromo({
    required String code,
    required int dureeAnnees,
    String planCode = 'base',
  });

  /// Mes demandes de rendez-vous auprès de mon pasteur (migration 022).
  Future<List<RendezVous>> getMesRendezVous();

  /// Demander un rendez-vous auprès de mon pasteur (migration 022) :
  /// date souhaitée au format AAAA-MM-JJ, créneau facultatif,
  /// motif obligatoire.
  Future<RendezVous> demanderRendezVous({
    required String dateSouhaitee,
    String? creneau,
    required String motif,
  });

  /// Créneaux actifs de mon pasteur (migration 033, E-RV1) : vides
  /// tant que le pasteur n'a rien défini.
  Future<List<CreneauPasteur>> getMesCreneaux();

  /// Tranche P5 — Rapports à mon église mère (migration 023) : mon
  /// église mère, racine du réseau, avec son adresse e-mail, nulle
  /// tant qu'elle n'est pas renseignée en base (« À compléter »).
  Future<EgliseMereContact> getMaMere();

  /// Envoyer un rapport à mon église mère (tranche P5) : le rapport
  /// est enregistré avec ses chiffres réels, statut
  /// `en_attente_envoi`. L'envoi par e-mail, en pièce jointe PDF,
  /// passe par mailer.ts (Lot B) et reste en attente.
  Future<RapportAnnexe> envoyerRapportAnnexe({
    required String type,
    String? message,
    required int membres,
    required int recettesFcfa,
    required int depensesFcfa,
    required int soldeFcfa,
  });

  /// Rapports reçus par mon église mère (tranche P5) : ceux envoyés
  /// par ses églises annexes, le plus récent d'abord.
  Future<List<RapportAnnexe>> getRapportsRecus();

  // -- Rapports de culte / d’activité (T3, maquette admin ESC) --------------
  /// Section séparée de la programmation : compte rendu lié à un culte
  /// passé ou à une activité passée, avec les chiffres calculés par le
  /// serveur à la lecture (présences, confirmations, contributions du
  /// jour). Écriture et lecture réservées à l’admin de l’église.
  Future<List<RapportCulteActivite>> getRapportsCulteActivite({String? type});

  Future<RapportCulteActivite> getRapportCulteActivite(String id);

  Future<RapportCulteActivite> createRapportCulteActivite({
    required String type,
    String? culteId,
    String? activiteId,
    required String compteRendu,
    String? signataire,
  });

  Future<RapportCulteActivite> updateRapportCulteActivite(
    String id, {
    String? compteRendu,
    String? signataire,
  });

  Future<void> deleteRapportCulteActivite(String id);

  // -- Églises et arborescence ----------------------------------------------
  Future<TreeResult> getTree();

  Future<Church> createSubChurch({
    required String name,
    required String city,
    String? phone,
    String? email,
  });

  // -- Rattachements ---------------------------------------------------------
  Future<RattachementsResult> getRattachements();

  /// Identité publique de la mère, confirmation avant envoi.
  Future<Map<String, dynamic>> resoudreMereTutelle(String code);

  Future<Rattachement> requestRattachement({
    String? parentCode,
    String? parentChurchId,
    String? codeTutelle,
    String? message,
  });

  Future<void> decideRattachement(
    String id, {
    required bool accept,
    String? motif,
  });

  Future<void> annulerRattachement(String id);

  // -- Annexes et codes de tutelle (migration 009) -------------------------
  // La mère voit ses annexes sans changer d'église ; les codes de tutelle
  // ESC-T-… sont à usage unique.
  Future<List<Annexe>> getAnnexes({String? q});

  Future<AnnexeDetail> getAnnexeDetail(String id);

  /// Membres d'une annexe en nominatif, lecture seule (mère admin
  /// seulement, côté serveur). Recherche et pagination serveur.
  Future<AnnexeMembresPage> getAnnexeMembres(
    String id, {
    String? q,
    int limit = 50,
    int offset = 0,
  });

  /// Finances d'une annexe en détail, lecture seule : soldes,
  /// contributions et dépenses récentes paginées.
  Future<AnnexeFinances> getAnnexeFinances(
    String id, {
    int limit = 20,
    int contributionsOffset = 0,
    int depensesOffset = 0,
  });

  Future<Map<String, dynamic>> releverFonctionsTutelle(
    String annexeId,
    String memberId, {
    required String motif,
    required String mode,
    required String confirmation,
  });

  Future<List<Map<String, dynamic>>> getRevocationsFonctionsAnnexe(
    String annexeId,
  );

  Future<List<Map<String, dynamic>>> getMesRevocationsFonctions();

  Future<void> contesterRevocationFonctions(
    String revocationId, {
    required String motif,
  });

  Future<void> deciderContestationRevocation(
    String annexeId,
    String revocationId, {
    required String decision,
    required String motif,
    required String confirmation,
  });

  Future<List<CodeTutelle>> getCodesTutelle();

  Future<CodeTutelle> createCodeTutelle();

  Future<void> annulerCodeTutelle(String id);

  /// Nettoyage des données TEST : aperçu puis suppression confirmée.
  /// Admin d'église seulement, côté serveur.
  Future<NettoyageTestApercu> getNettoyageTestApercu();

  Future<NettoyageTestResultat> executerNettoyageTest();

  /// Suppression d'une église entière : aperçu puis suppression confirmée.
  /// Sans `egliseId` : sa propre église TEST (admin d'église seulement).
  /// Avec `egliseId` : une annexe directe (mère) ou n'importe quelle
  /// annexe (super admin). Côté serveur.
  Future<SuppressionEgliseApercu> getSuppressionEgliseApercu({
    String? egliseId,
  });

  Future<SuppressionEgliseResultat> executerSuppressionEglise({
    String? egliseId,
  });

  Future<SuppressionEgliseApercu> getCycleEglise();

  Future<Map<String, dynamic>> exporterCycleEglise();

  Future<Map<String, dynamic>> desactiverEglise({
    required String motDePasse,
    String? code2fa,
    required String duree,
  });

  Future<Map<String, dynamic>> reactiverEglise({
    required String motDePasse,
    String? code2fa,
  });

  Future<Map<String, dynamic>> demanderSuppressionEglise({
    required String motDePasse,
    String? code2fa,
    required String nomExact,
    String? raison,
    required bool exportFait,
    required List<Map<String, dynamic>> annexes,
  });

  Future<Map<String, dynamic>> annulerSuppressionEglise({
    required String motDePasse,
    String? code2fa,
  });

  Future<Map<String, dynamic>> refuserPropositionSuppression();

  Future<Map<String, dynamic>> contesterSuspensionEglise(String motif);

  Future<List<Map<String, dynamic>>> getTransfertsAnnexeCycle();

  Future<Map<String, dynamic>> deciderTransfertAnnexeCycle(
    String id, {
    required bool accepter,
  });

  Future<Map<String, dynamic>> plateformeCycleEglise(
    String egliseId,
    String action, {
    required String motDePasse,
    String? code2fa,
    required String motif,
    String typeCas = 'fraude_suspectee',
    bool dangerProuve = false,
    String? nomExact,
  });

  Future<Map<String, dynamic>> getPlateformeSuppressionDefinitiveApercu(
    String egliseId,
  );

  Future<Map<String, dynamic>> supprimerDefinitivementPlateforme(
    String egliseId, {
    required String motDePasse,
    String? code2fa,
    required String codeExact,
    String? destinationRattachementId,
  });

  Future<Map<String, dynamic>> reprendreCourrielsSuppressionPlateforme();

  Future<Map<String, dynamic>> getContestationSuppression(String token);

  Future<Map<String, dynamic>> contesterSuppressionLien(
    String token,
    String motif,
  );

  Future<Map<String, dynamic>> plateformeDecisionContestation(
    String egliseId, {
    required String decision,
    required String motif,
  });

  Future<TransfertsResult> getTransferts();

  Future<TransfertMembre> requestTransfert({
    required String matricule,
    required String destinationCode,
    String? motif,
  });

  Future<void> decideTransfert(String id, {required bool accept});

  Future<void> annulerTransfert(String id);

  Future<TransfertMembre?> getMonTransfert();

  Future<TransfertMembre> demanderMonTransfert({
    required String destinationCode,
    String? motif,
  });

  Future<void> annulerMonTransfert(String id);

  // -- Membres ---------------------------------------------------------------
  // createdFrom / createdTo : filtre par date de création, « AAAA-MM-JJ »
  // (tableau de bord, nouveaux membres d'une période).
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  });

  Future<Member> getMember(String id);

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
  });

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
  });

  Future<void> deleteMember(String id);
  Future<String> televerserPhotoMembre(
    String id, {
    required Uint8List bytes,
    required String filename,
  });
  Future<String> televerserMaPhoto({
    required Uint8List bytes,
    required String filename,
  });

  /// Anniversaires proches (`GET /membres/anniversaires`) : la liste
  /// seulement, aucun message envoyé (tranche T4).
  Future<List<Anniversaire>> getAnniversaires({int jours = 30});

  /// Fréquentation d'un membre (`GET /membres/:id/frequentation`).
  Future<Frequentation> getFrequentation(String memberId);

  // -- Import des fidèles (tranche A) ----------------------------------------
  // Modèle CSV, aperçu avant import, confirmation, historique. Les lignes
  // peuvent venir d'un CSV lu en texte ou d'un XLSX lu côté client.
  Future<Uint8List> telechargerModeleImport();

  Future<Map<String, dynamic>> apercuImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  });

  Future<Map<String, dynamic>> confirmerImport({
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  });

  Future<List<Map<String, dynamic>>> historiqueImports();

  // -- Import général : groupes, finances, reçus, cultes, annexes ----------
  Future<Map<String, dynamic>> typesImportGeneral();

  Future<Uint8List> telechargerModeleImportGeneral(String type);

  Future<Map<String, dynamic>> apercuImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  });

  Future<Map<String, dynamic>> confirmerImportGeneral({
    required String type,
    String? contenuCsv,
    List<Map<String, String>>? lignes,
    Map<String, String>? mapping,
    String? nomFichier,
  });

  Future<List<Map<String, dynamic>>> historiqueImportsGeneraux();

  Future<Map<String, dynamic>> annulerImportGeneral(String importId);

  Future<List<Map<String, dynamic>>> annexesImportEnAttente();

  Future<Map<String, dynamic>> validerAnnexeImport(
    String annexeId,
    String decision,
  );

  Future<Map<String, dynamic>> apercuRecuImport(Map<String, dynamic> champs);

  Future<Map<String, dynamic>> confirmerRecuImport(Map<String, dynamic> champs);

  // -- Personnel et paie : pasteurs déclarés et payés ------------------------
  // Accès confidentiel admin et trésorier, membre limité à ses bulletins.
  Future<Map<String, dynamic>> resumePersonnel({String? periode});

  Future<List<Map<String, dynamic>>> listePersonnel({
    String? q,
    String? statut,
  });

  Future<Map<String, dynamic>> creerPersonnel(Map<String, dynamic> champs);

  Future<Map<String, dynamic>> detailPersonnel(String id);

  Future<Map<String, dynamic>> corrigerPersonnel(
    String id,
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> creerContratPersonnel(
    String personnelId,
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> corrigerContratPersonnel(
    String contratId,
    Map<String, dynamic> champs,
  );

  Future<List<Map<String, dynamic>>> listePaiesPersonnel({String? periode});

  Future<Map<String, dynamic>> genererPaiesPersonnel(String periode);

  Future<Map<String, dynamic>> corrigerPaiePersonnel(
    String paieId,
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> validerPaiePersonnel(String paieId);

  Future<Map<String, dynamic>> annulerPaiePersonnel(String paieId);

  Future<Map<String, dynamic>> payerPaiePersonnel(
    String paieId, {
    required String modePaiement,
    String? datePaiement,
  });

  Future<List<Map<String, dynamic>>> mesBulletinsPersonnel();

  Future<Uint8List> telechargerBulletinPaie(String paieId);

  Future<List<Map<String, dynamic>>> listeDeclarationsPersonnel({
    String? annee,
  });

  Future<Map<String, dynamic>> creerDeclarationPersonnel(
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> corrigerDeclarationPersonnel(
    String declarationId,
    Map<String, dynamic> champs,
  );

  // -- Personnel compléments : accès, congés, documents, règles, rapport --
  Future<Map<String, dynamic>> accesPersonnel();

  Future<Map<String, dynamic>> attribuerAccesPersonnel(
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> revoquerAccesPersonnel(String accesId);

  Future<List<Map<String, dynamic>>> listeCongesPersonnel({String? annee});

  Future<Map<String, dynamic>> creerCongePersonnel(Map<String, dynamic> champs);

  Future<Map<String, dynamic>> statutCongePersonnel(
    String congeId,
    String statut,
  );

  Future<List<Map<String, dynamic>>> listeDocumentsPersonnel({bool? archives});

  Future<Map<String, dynamic>> creerDocumentPersonnel(
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> archivageDocumentPersonnel(
    String documentId,
    bool archive,
  );

  Future<List<Map<String, dynamic>>> listeReglesPaysPersonnel();

  Future<Map<String, dynamic>> creerReglePaysPersonnel(
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> corrigerReglePaysPersonnel(
    String regleId,
    Map<String, dynamic> champs,
  );

  Future<Map<String, dynamic>> rapportAnnuelPersonnel({String? annee});

  Future<Uint8List> telechargerRapportAnnuelPersonnel(String annee);

  // -- Membres (complément, module 1) ----------------------------------------
  Future<List<Famille>> getFamilles();

  Future<Famille> createFamille({
    required String nom,
    String? chefFamilleId,
    String? adresse,
    String? telephone,
  });

  Future<void> deleteFamille(String id);

  Future<Famille> updateFamille(
    String id, {
    required String nom,
    String? chefFamilleId,
    bool effacerChef = false,
  });

  Future<List<MembreStatut>> getMembreStatuts(String memberId);

  Future<MembreStatut> changerStatutMembre(
    String memberId, {
    required String statut,
    String? motif,
  });

  Future<List<Bapteme>> getBaptemes({String? memberId});

  Future<Bapteme> createBapteme({
    required String memberId,
    required String dateBapteme,
    String? lieu,
    String? pasteur,
    String? certificatNumero,
  });

  Future<List<LienParentEnfant>> getLiensParentEnfant({
    String? enfantMemberId,
    String? parentMemberId,
  });

  Future<LienParentEnfant> createLienParentEnfant({
    required String parentMemberId,
    required String enfantMemberId,
    required String lien,
  });

  Future<List<Departement>> getDepartements();

  Future<Departement> createDepartement({
    required String nom,
    String? description,
    String? responsableMemberId,
  });

  Future<void> deleteDepartement(String id);

  Future<Departement> updateDepartement(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
    bool? archive,
  });

  /// Fonctions de l'église (`fonctions`, catalogue amorcé avec les 11
  /// choix). La suppression est refusée si des membres portent la fonction.
  Future<List<Fonction>> getFonctions();

  Future<Fonction> createFonction({required String nom});

  Future<Fonction> updateFonction(String id, {required String nom});

  Future<void> deleteFonction(String id);

  /// Postes de l'église (`postes`, catalogue amorcé avec les 5 postes
  /// d'exemple du document d'architecture). La suppression est refusée
  /// si des membres occupent le poste.
  Future<List<Poste>> getPostes();

  Future<Poste> createPoste({required String nom});

  Future<Poste> updatePoste(String id, {required String nom});

  Future<void> deletePoste(String id);

  Future<List<Cellule>> getCellules();

  Future<Cellule> createCellule({
    required String nom,
    String? quartier,
    String? responsableMemberId,
    String? jourReunion,
    String? heureReunion,
  });

  Future<void> deleteCellule(String id);

  Future<Cellule> updateCellule(
    String id, {
    required String nom,
    String? responsableMemberId,
    bool effacerResponsable = false,
  });

  /// Affectations membre et département (`/membre-departements`),
  /// toutes les pages, limite serveur de 100 par page respectée.
  Future<List<MembreDepartement>> getMembreDepartements({
    String? memberId,
    String? departementId,
  });

  Future<MembreDepartement> ajouterMembreDepartement({
    required String memberId,
    required String departementId,
  });

  Future<void> retirerMembreDepartement(String id);

  /// Affectations membre et cellule (`/membre-cellules`), toutes
  /// les pages, limite serveur de 100 par page respectée.
  Future<List<MembreCellule>> getMembreCellules({
    String? memberId,
    String? celluleId,
  });

  Future<MembreCellule> ajouterMembreCellule({
    required String memberId,
    required String celluleId,
  });

  Future<void> retirerMembreCellule(String id);

  Future<void> ajouterMembreFamille({
    required String memberId,
    required String familleId,
  });

  /// Fiche membre enrichie (`GET /membres/:id/complet` : membre, historique
  /// des statuts, baptême, départements, cellules, enfants, parents).
  Future<Map<String, dynamic>> getMembreComplet(String memberId);

  // -- Cultes et programmes (module 2) ---------------------------------------
  Future<List<CulteType>> getCulteTypes();

  Future<CulteType> createCulteType({
    required String nom,
    int? jourSemaine,
    String? heureDebut,
    int? dureeMinutes,
    String? lieu,
  });

  Future<List<Culte>> getCultes();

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
  });

  /// Mise à jour d'un culte (PATCH /cultes/:id). Seuls les champs
  /// fournis partent, un champ absent garde sa valeur serveur.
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
  });

  /// Conflits de programmation sur le créneau [debut, fin[
  /// (GET /cultes/conflits). [exclureId] écarte le culte en cours
  /// de modification.
  Future<List<ConflitCulte>> getConflitsCulte({
    required String debut,
    required String fin,
    String? lieu,
    String? dirigeant,
    String? exclureId,
  });

  Future<void> deleteCulte(String id);

  // -- Activités à venir (V1, migration 039) ---------------------------------
  Future<List<Activite>> getActivites();

  Future<Activite> createActivite({
    required String titre,
    String? description,
    required String dateHeure,
    String? lieu,
    String? responsable,
    String type = 'Activité',
    String statut = 'brouillon',
    String visibilite = 'membres',
  });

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
  });

  Future<void> deleteActivite(String id);

  /// Téléverse une photo de programme (base64, PNG/JPG, ≤ 2 Mo, 4 au
  /// plus) ; renvoie l'URL de la photo (`photo_url`). Même pattern que
  /// le logo d'église ([uploadLogo]).
  Future<String> uploadPhotoActivite({
    required String activiteId,
    required String base64,
    String? filename,
  });

  /// Retire une photo d'un programme, par son nom de fichier.
  Future<void> supprimerPhotoActivite({
    required String activiteId,
    required String fichier,
  });

  /// URL complète d'une photo de programme (`/activites-photos/…`,
  /// route publique, sans jeton).
  String urlPhotoActivite(String chemin);

  // -- Dépôt SYCEBNL (V1, migration 043) -------------------------------------
  // Registres qui rendent les états SYCEBNL complets : immobilisations,
  // dettes, créances, notes annexes, plus le seuil, l'échéance et le
  // suivi du dépôt. Il n'existe pas d'API DGI : le dépôt se fait par
  // l'église sur e-impots.gouv.ci avec son NCC.
  Future<List<Immobilisation>> getImmobilisations();

  Future<Immobilisation> createImmobilisation({
    required String libelle,
    required String dateAcquisition,
    required int valeurAcquisition,
    int amortissementCumule = 0,
  });

  Future<Immobilisation> updateImmobilisation(
    String id, {
    String? libelle,
    String? dateAcquisition,
    int? valeurAcquisition,
    int? amortissementCumule,
  });

  Future<void> deleteImmobilisation(String id);

  Future<List<Dette>> getDettes();

  Future<Dette> createDette({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  });

  Future<Dette> updateDette(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  });

  Future<void> deleteDette(String id);

  Future<List<Creance>> getCreances();

  Future<Creance> createCreance({
    required String libelle,
    required int montant,
    String? echeance,
    String statut = 'en_cours',
  });

  Future<Creance> updateCreance(
    String id, {
    String? libelle,
    int? montant,
    String? echeance,
    String? statut,
  });

  Future<void> deleteCreance(String id);

  Future<List<NoteAnnexe>> getNotesAnnexes({int? exercice});

  Future<NoteAnnexe> createNoteAnnexe({
    required String titre,
    required String contenu,
    required int exercice,
  });

  Future<NoteAnnexe> updateNoteAnnexe(
    String id, {
    String? titre,
    String? contenu,
    int? exercice,
  });

  Future<void> deleteNoteAnnexe(String id);

  Future<DepotSycebnl> getDepotSycebnl({required int annee});

  Future<SuiviDepotSycebnl> updateDepotSycebnl({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
  });

  Future<DepotRapport> getDepotRapport({required int annee});
  Future<SuiviDepotSycebnl> updateDepotRapport({
    required int annee,
    required String statut,
    String? dateDepot,
    String? reference,
    String? finExercice,
  });

  Future<List<OrdreCulteItem>> getOrdreCulte(String culteId);

  Future<OrdreCulteItem> createOrdreCulteItem({
    required String culteId,
    required String titre,
    int ordre = 0,
    String? description,
    String? intervenant,
    int? dureeMinutes,
  });

  Future<List<EvenementSpecial>> getEvenementsSpeciaux({String? type});

  Future<EvenementSpecial> createEvenementSpecial({
    required String type,
    required String titre,
    required String dateDebut,
    String? dateFin,
    String? description,
    String? lieu,
    String? responsable,
  });

  // -- Présences (module 3) --------------------------------------------------
  Future<List<Presence>> getPresences({
    String? culteId,
    String? eventId,
    String? memberId,
  });

  Future<Presence> pointerPresence({
    String? matricule,
    String? memberId,
    String? culteId,
    String? eventId,
    String statut = 'present',
    String mode = 'scan_qr',
  });

  Future<PresenceStats> getPresenceStats({String? from, String? to});
  Future<Map<String, dynamic>> getRapportPresencesCulte(String culteId);
  Future<void> ajouterVisiteurCulte(String culteId, {String? nom});
  Future<void> retirerPresence(String id);

  // -- QR intelligent de présence (migration 091) ---------------------------
  Future<VueQrPresence> ouvrirSessionQrPresence(String culteId);
  Future<VueQrPresence> sessionQrPresenceActive(String culteId);
  Future<VueQrPresence> sessionQrPresence(String sessionId);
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
  });
  Future<ReglagesPresenceInvitation> reglagesPresenceInvitation();
  Future<ReglagesPresenceInvitation> reglerReglagesPresenceInvitation({
    double? latitude,
    double? longitude,
    String? baliseUuid,
    int? baliseMajeur,
    int? baliseSeuilRssi,
    bool effacerCoordonnees = false,
    bool effacerBalise = false,
  });
  Future<ReglageBienvenueAdresse> reglageBienvenueAdresse();
  Future<ReglageBienvenueAdresse> enregistrerBienvenueAdresse(
    Map<String, dynamic> corps,
  );
  Future<List<SuggestionAdresse>> suggestionsAdresse({
    required String requete,
    required String sessionToken,
    String? ville,
    double? latitude,
    double? longitude,
  });
  Future<DetailAdresse> detailAdresse({
    required String placeId,
    required String sessionToken,
  });
  Future<AdresseInverse> adresseInverse({
    required double latitude,
    required double longitude,
  });
  Future<List<ZoneBienvenue>> zonesBienvenue({
    double? latitude,
    double? longitude,
  });
  Future<ApercuImportAdresse> apercuImportAdresse(String lienMap);
  Future<ReglageBienvenueAdresse> revendiquerFicheAdresse({
    required String lienMap,
    required bool attestationPropriete,
    String? adresse,
    String? ville,
  });
  Future<AnnuaireEglisesCarte> annuaireEglisesCarte({
    String? recherche,
    double? latitude,
    double? longitude,
    int rayonKm = 10,
    bool public = false,
  });
  Future<Map<String, dynamic>> prevoirVisiteEglise(String egliseId);
  Future<CarteQrBienvenue> signalerEntreeBienvenue({
    required String egliseId,
    required double latitude,
    required double longitude,
    required double precisionMetres,
  });
  Future<CarteQrBienvenue> carteQrBienvenue(String egliseId);
  Future<InvitationPresence> invitationPresence(String culteId);
  Future<VueQrPresence> renouvelerSessionQrPresence(String sessionId);
  Future<Map<String, dynamic>> pointerBorneQrPresence(
    String sessionId,
    String code,
  );
  Future<List<MembreRechercheQr>> rechercherMembresQrPresence(
    String sessionId,
    String requete,
  );
  Future<Map<String, dynamic>> pointerRechercheQrPresence(
    String sessionId,
    String memberId,
  );
  Future<Map<String, dynamic>> scannerQrPresence(String jeton);

  // -- Finances (module 4) ---------------------------------------------------
  Future<List<PosteBudgetaire>> getPostesBudgetaires({String? categorie});

  Future<PosteBudgetaire> createPosteBudgetaire({
    required String nom,
    required String categorie,
    String? description,
  });

  Future<void> deletePosteBudgetaire(String id);

  Future<List<Budget>> getBudgets({int? annee});

  Future<Budget> createBudget({
    required String posteId,
    required int annee,
    required int montantPrevu,
  });

  Future<void> deleteBudget(String id);

  Future<List<Depense>> getDepenses({String? statut});

  Future<Depense> createDepense({
    String? posteId,
    required int montantFcfa,
    required String motif,
    String? justificatifRef,
    String? dateDepense,
  });

  Future<void> deleteDepense(String id);

  Future<Depense> setDepenseStatut(String id, String statut);

  Future<List<CaisseMouvement>> getCaisseMouvements({String? type});

  Future<CaisseMouvement> createCaisseMouvement({
    required String type,
    required int montantFcfa,
    required String motif,
    String? canal,
  });

  Future<CaisseSolde> getCaisseSolde();

  Future<RapportFinancier> getRapportFinancier({
    int? annee,
    String? from,
    String? to,
  });

  // -- Finances (contributions, existant) ------------------------------------
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
    String? from,
    String? to,
    bool toutesPages = false,
  });

  Future<Contribution> getReceipt(String id);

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
  });

  Future<Contribution> setContributionStatus(String id, String status);

  // -- Finances complètes (tranche T7) --------------------------------------
  Future<CotisationConfig?> getCotisationsConfig();
  Future<MaCotisation> getMaCotisation();
  Future<ConversationMessagerie> setPreferencesConversation(
    String conversationId, {
    bool? epingler,
    bool? archiver,
    bool? silence,
  });

  Future<CotisationConfig> saveCotisationsConfig({
    required int montantFcfa,
    String? periodicite,
    bool? actif,
  });

  Future<SuiviCotisations> getCotisationsSuivi({String? periode});

  Future<List<CompteBancaire>> getComptesBancaires();

  Future<CompteBancaire> createCompteBancaire({
    required String banque,
    String? titulaire,
    String? numeroCompte,
    String type = 'banque',
    String devise = 'FCFA',
  });

  Future<CompteBancaire> updateCompteBancaire(
    String id, {
    String? banque,
    String? titulaire,
    String? numeroCompte,
    String? type,
    String? devise,
    bool? actif,
  });

  Future<void> deleteCompteBancaire(String id);

  Future<Rapprochement> getRapprochement({int? annee, int? mois});

  Future<List<ClotureCaisse>> getCloturesCaisse();

  Future<ClotureCaisse> cloturerCaisse({
    required String periode,
    int? soldeCompteFcfa,
    String? commentaire,
  });

  /// Reçu numéroté en PDF (octets) : `GET /contributions/:id/recu.pdf`.
  Future<Uint8List> telechargerRecuPdf(String id);

  // -- Campagnes de collecte (US2) -----------------------------------------
  Future<List<Campagne>> getCampagnes();

  Future<Campagne> createCampagne({
    required String nom,
    required int objectifFcfa,
    required String dateDebut,
    required String dateFin,
    String statut = 'brouillon',
    bool visibleMembres = false,
  });

  Future<Campagne> setCampagneStatut(String id, String statut);

  Future<void> cloturerCampagne(String id);

  Future<Contribution> affecterContributionCampagne(
    String id,
    String? campagneId,
  );

  // -- Attestations annuelles de dons (US3, trésorier / admin) --------------
  /// Liste de mon église, filtres par année et par type. Génère pour tous
  /// les donateurs identifiés avec au moins un don confirmé cette année
  /// (ne régénère pas une attestation émise existante).
  Future<List<Attestation>> getAttestations({int? annee, String? type});

  Future<List<Attestation>> genererAttestations({required int annee});

  /// Émet une attestation d'événement (mariage, naissance, baptême)
  /// pour un membre : la date de l'événement est obligatoire, lieu,
  /// officiant et champs propres au type sont facultatifs.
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
  });

  /// Nouvelle attestation qui annule l'ancienne (motif obligatoire).
  /// Pour un événement, seuls les champs fournis changent.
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
  });

  /// PDF de l'attestation (octets bruts, contenu figé).
  Future<Uint8List> telechargerAttestationPdf(String id);

  // -- Signature électronique dessinée (V1) ----------------------------------
  /// Envoie le tracé dessiné d'une attestation : points normalisés 0..1
  /// et image PNG (200 Ko maximum côté serveur). 409 si déjà signée,
  /// 403 pour un membre simple. `nomAffiche` est le nom du signataire.
  Future<Signature> signerAttestation(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  });

  /// Signature d'un document déjà signé, ou null s'il n'y en a aucune
  /// (404). `documentType` : `attestation` ou `proces_verbal`.
  Future<Signature?> getSignature({
    required String documentType,
    required String documentId,
  });

  // -- Communication : prières et messages (module 5) ------------------------
  Future<List<DemandePriere>> getDemandesPriere({String? statut});

  Future<DemandePriere> createDemandePriere({
    required String sujet,
    String? memberId,
    String? demandeurNom,
    String? details,
    bool confidentiel = false,
  });

  Future<void> deleteDemandePriere(String id);

  Future<DemandePriere> setDemandePriereStatut(String id, String statut);

  Future<List<MessageInterne>> getMessagesInternes();

  Future<MessageInterne> createMessageInterne({
    required String sujet,
    required String corps,
    String? destinataireId,
  });

  // -- Chaîne de prière (lot 3d) : 24 créneaux d'une heure par jour. --
  // `jour` en AAAA-MM-JJ ; sans jour, le jour courant de l'église.
  Future<ChainePriereJour> getChainePriere({String? jour});

  Future<void> prendreCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
    int? rappelMinutes,
  });

  Future<void> libererCreneauPriere({
    required int heure,
    int minute = 0,
    String? jour,
  });

  Future<void> deplacerCreneauPriere({
    required int nouvelleHeure,
    int nouvelleMinute = 0,
    String? jour,
  });

  Future<void> setRappelChainePriere({String? jour, int? rappelMinutes});

  Future<List<ProgrammeChainePriere>> getProgrammesChainePriere({
    required String debut,
    required String fin,
  });

  Future<void> creerProgrammeChainePriere({
    required String theme,
    String? but,
    required String dateDebut,
    required String dateFin,
    required int heureDebut,
    required int heureFin,
    required int dureeMinutes,
    required bool publie,
  });

  Future<void> setProgrammeChainePublie(String id, bool publie);

  // -- Suivi pastoral (module 6) ---------------------------------------------
  Future<List<ParcoursNouveau>> getParcoursNouveaux({String? etape});

  Future<ParcoursNouveau> createParcoursNouveau({
    required String memberId,
    String etape = 'accueil',
    String? note,
  });

  Future<ParcoursNouveau> setParcoursEtape(String id, String etape);

  /// Radar des absences consécutives (T6, vue calculée) : seuil de 1 à
  /// 10, 3 par défaut.
  Future<List<AlerteRadar>> getRadarAbsences({int seuil = 3});

  /// Rendez-vous de l'église, côté admin (T6, table 022 réutilisée).
  Future<List<RendezVous>> getRendezVousAdmin({String? statut});

  /// Machine à états d'un rendez-vous (T6) : confirme exige un créneau
  /// (400 sinon), refuse depuis en attente, annule depuis confirmé.
  Future<RendezVous> setRendezVousStatut(
    String id,
    String statut, {
    String? creneau,
  });

  /// Créneaux du pasteur, côté admin (migration 033, E-RV1) : tous
  /// les créneaux de mon église, triés par période puis création.
  Future<List<CreneauPasteur>> getCreneauxPasteur();

  /// Créer un créneau (migration 033, E-RV1) : période
  /// (matin, après-midi, soir) et libellé obligatoire, 50 caractères
  /// au maximum. Aucun créneau pré-créé.
  Future<CreneauPasteur> createCreneau({
    required String periode,
    required String libelle,
  });

  /// Modifier un créneau (migration 033, E-RV1) : période, libellé
  /// ou activation, au moins un champ.
  Future<CreneauPasteur> updateCreneau(
    String id, {
    String? periode,
    String? libelle,
    bool? actif,
  });

  /// Supprimer un créneau (migration 033, E-RV1).
  Future<void> deleteCreneau(String id);

  /// Tableau des cas ouverts (T6) : accompagnements en cours, par
  /// défaut les personnes en difficulté, triés par le serveur
  /// (priorité puis ancienneté).
  Future<List<Accompagnement>> getCasOuverts({
    String type = 'difficulte',
    String? priorite,
  });

  /// Rencontres datées d'un accompagnement (T6).
  Future<List<RencontreAccompagnement>> getRencontresAccompagnement(
    String accompagnementId,
  );

  Future<RencontreAccompagnement> createRencontreAccompagnement({
    required String accompagnementId,
    required String dateRencontre,
    String? note,
  });

  /// Priorité d'un accompagnement (T6) : basse, normale, haute, urgente.
  Future<Accompagnement> setAccompagnementPriorite(String id, String priorite);

  Future<List<VisitePastorale>> getVisitesPastorales({
    String? statut,
    String? type,
  });

  Future<VisitePastorale> createVisitePastorale({
    required String memberId,
    required String dateVisite,
    String? motif,
    String? compteRendu,
    String? type,
    String? lieu,
  });

  Future<List<Accompagnement>> getAccompagnements({
    String? type,
    String? statut,
  });

  Future<Accompagnement> createAccompagnement({
    required String memberId,
    required String type,
    String? description,
    String priorite = 'normale',
  });

  // -- Serviteurs (module 7) -------------------------------------------------
  Future<List<Serviteur>> getServiteurs({String? departementId});

  Future<Serviteur> createServiteur({
    required String memberId,
    required String departementId,
    String role = 'serviteur',
    String? disponibilite,
  });

  Future<void> deleteServiteur(String id);

  Future<List<PlanningServiteur>> getPlanningServiteurs();

  Future<PlanningServiteur> createPlanningServiteur({
    required String serviteurId,
    required String dateService,
    String? culteId,
    String? roleService,
  });

  // -- Enfants et jeunesse (module 8) -----------------------------------------
  Future<List<ClasseEnfant>> getClassesEnfants();

  Future<ClasseEnfant> createClasseEnfant({
    required String nom,
    int? ageMin,
    int? ageMax,
    String? salle,
  });

  Future<void> deleteClasseEnfant(String id);

  Future<List<AutorisationSortie>> getAutorisationsSorties({String? statut});

  Future<AutorisationSortie> createAutorisationSortie({
    required String enfantMemberId,
    required String activite,
    required String dateSortie,
    String? parentMemberId,
  });

  Future<AutorisationSortie> setAutorisationStatut(String id, String statut);

  Future<List<ActiviteJeunesse>> getActivitesJeunesse();

  Future<ActiviteJeunesse> createActiviteJeunesse({
    required String titre,
    required String dateActivite,
    String? description,
    String? lieu,
    String? responsableMemberId,
  });

  // -- Enfants Écodim (migration 069) ---------------------------------------
  Future<List<EnfantEcodim>> getEnfantsEcodim();

  Future<EnfantEcodim> createEnfantEcodim({
    required String nom,
    String? classe,
    String? parentNom,
    String? telephone,
  });

  /// Présence du jour (PATCH /ecodim/enfants/:id), rattachée au
  /// culte quand [culteId] est fourni.
  Future<EnfantEcodim> setEnfantEcodimPresent(
    String id, {
    required bool present,
    String? culteId,
  });

  Future<void> deleteEnfantEcodim(String id);

  // -- Check-ins enfants, double QR ECODIM ------------------------------------
  // Arrivée jumelée (code parent + code enfant), sortie sécurisée par le
  // code enfant, alerte silencieuse au parent (enregistrement en base).
  Future<CheckinEnfant> checkinEnfant({
    required String enfantMemberId,
    required String parentMemberId,
    required String codeParent,
    required String codeEnfant,
    String? salle,
    String? allergie,
    String? culteId,
  });

  Future<CheckinEnfant> sortieEnfant({
    required String checkinId,
    required String codeEnfant,
    required String codeParent,
    required String secretSortie,
  });

  Future<CheckinEnfant> alerteCheckinEnfant({
    required String checkinId,
    required String message,
  });

  Future<List<CheckinEnfant>> getCheckinsEnfantsJour({String? salle});

  // -- Enseignements audio (lot 9) -------------------------------------------
  /// Liste des enseignements audio de l'église, avec le quota de
  /// stockage. Le membre ne reçoit que les publiés. L'admin et le
  /// responsable voient aussi la file en attente et les retirés.
  Future<EnseignementsAudioPage> getEnseignementsAudio();

  /// Publie un enseignement audio. Admin et responsable de culte.
  /// Le fichier part en base64, 50 Mo maximum, MP3, M4A, OGG, WAV.
  Future<EnseignementAudio> publierEnseignementAudio({
    required String titre,
    required String datePredication,
    String? orateur,
    int? dureeSecondes,
    required String audioBase64,
    String visibilite = 'membres',
  });

  /// Modération, admin seul. Statut publie ou retire.
  Future<EnseignementAudio> modererEnseignementAudio(String id, String statut);

  Future<EnseignementAudio> setVisibiliteEnseignementAudio(
    String id,
    String visibilite,
  );

  /// Suppression définitive, admin seul. Fichier et ligne retirés.
  Future<void> supprimerEnseignementAudio(String id);

  /// Limite d'espace d'une annexe, admin de la mère seul.
  /// Limite null, limite retirée. Retourne l'espace du pool.
  Future<QuotaAudio> poserLimiteAnnexeAudio(
    String churchId,
    int? limiteOctets, {
    int reserveOctets = 0,
  });
  Future<void> demanderEspaceAudio(int demandeOctets);
  Future<QuotaAudio> repondreDemandeEspaceAudio(String id, bool accepter);

  /// Adresse d'écoute relayée par le serveur, jeton joint.
  String urlAudioEnseignement(EnseignementAudio enseignement);

  /// Adresse de téléchargement du fichier, jeton joint.
  String urlTelechargementEnseignement(EnseignementAudio enseignement);

  // -- Médias et enseignements (module 9) ------------------------------------
  Future<List<Predication>> getPredications();

  Future<Predication> createPredication({
    required String titre,
    required String datePredication,
    String? orateur,
    String? serie,
    String? urlAudio,
    String? urlVideo,
  });

  Future<List<PlanLecture>> getPlansLecture();

  Future<PlanLecture> createPlanLecture({
    required String nom,
    String? description,
    int? dureeJours,
  });

  Future<List<Livre>> getLivres();

  Future<Livre> createLivre({
    required String titre,
    String? auteur,
    String? categorie,
    int exemplaires = 1,
  });

  Future<void> deleteLivre(String id);

  Future<List<PretLivre>> getPretsLivres({String? statut});

  Future<PretLivre> createPretLivre({
    required String livreId,
    required String memberId,
    String? dateRetourPrevue,
  });

  Future<PretLivre> rendreLivre(String id);

  // -- Bible et école biblique (tranche T9) ----------------------------------
  // Lecture de la Bible Louis Segond 1910 (domaine public) et King James
  // Version : canon, chapitres et recherche plein texte. La version par
  // défaut est « lsg1910 » ; « kjv » donne la version anglaise.
  Future<List<VersionBible>> getVersionsBible();

  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'});

  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  });

  Future<List<ResultatRechercheBible>> rechercherBible(
    String terme, {
    String version = 'lsg1910',
  });

  // Concordance Strong (lexique hébreu + grec, Open Scriptures) :
  // recherche par numéro (G1234, H1234) ou par mot. Aucun lien mot à
  // mot avec les versets.
  Future<EntreeStrong> getEntreeStrong(String numero);

  Future<List<EntreeStrong>> rechercherStrong(String terme);

  // Dictionnaire biblique (Aquifer Open Bible Dictionary) : recherche
  // par mot et lecture d'un article. La langue suit celle de la version
  // biblique (LS1910 -> fra, KJV -> eng).
  Future<ArticleDictionnaire> getArticleDictionnaire(
    String titre, {
    String langue = 'fra',
  });

  Future<List<ArticleDictionnaire>> rechercherDictionnaire(
    String terme, {
    String langue = 'fra',
  });

  // Cours de l'école biblique (création / modification : admin et
  // responsable de culte ; lecture : tous les rôles).
  Future<List<CoursEcole>> getCoursEcole();

  Future<CoursEcole> createCoursEcole({
    required String titre,
    String? description,
    String? niveau,
    bool estBapteme = false,
    String groupeDureeType = 'temporaire',
    int groupeDureeMois = 3,
  });

  Future<CoursEcole> updateCoursEcole(
    String id, {
    String? titre,
    String? description,
    String? niveau,
    bool? actif,
    bool? estBapteme,
    String? groupeDureeType,
    int? groupeDureeMois,
  });

  Future<void> deleteCoursEcole(String id);

  // Leçons d'un cours (mêmes rôles que les cours).
  Future<List<LeconEcole>> getLeconsEcole({required String coursId});

  Future<LeconEcole> createLeconEcole({
    required String coursId,
    required int ordre,
    required String titre,
    String? contenu,
    String? referenceBiblique,
  });

  Future<LeconEcole> updateLeconEcole(
    String id, {
    int? ordre,
    String? titre,
    String? contenu,
    String? referenceBiblique,
  });

  Future<void> deleteLeconEcole(String id);

  // Inscriptions : le membre s'inscrit lui-même (memberId omis) ; l'admin
  // ou le responsable peut inscrire n'importe quel membre.
  Future<List<InscriptionEcole>> getInscriptionsEcole({
    String? coursId,
    String? memberId,
  });

  Future<InscriptionEcole> inscrireEcole({
    required String coursId,
    String? memberId,
  });

  Future<InscriptionEcole> updateInscriptionEcole({
    required String id,
    required String statut,
  });

  Future<void> deleteInscriptionEcole(String id);

  // Progression : leçons terminées d'une inscription (le serveur pose le
  // statut « termine » quand toutes les leçons sont terminées).
  Future<ProgressionCours> getProgressionEcole(String inscriptionId);

  Future<void> terminerLeconEcole({
    required String inscriptionId,
    required String leconId,
  });

  // -- Biens et inventaire (module 10) ---------------------------------------
  Future<List<Salle>> getSalles();

  Future<Salle> createSalle({
    required String nom,
    int? capacite,
    String? description,
  });

  Future<void> deleteSalle(String id);

  Future<List<ReservationSalle>> getReservationsSalles({String? salleId});

  Future<ReservationSalle> createReservationSalle({
    required String salleId,
    required String titre,
    required String debut,
    required String fin,
    String? reservePar,
  });

  Future<List<Materiel>> getMateriel({String? etat});

  Future<Materiel> createMateriel({
    required String nom,
    String? categorie,
    int quantite = 1,
    String etat = 'bon',
    String? responsableMemberId,
  });

  Future<List<MaintenanceMateriel>> getMaintenanceMateriel({
    String? materielId,
  });

  Future<MaintenanceMateriel> createMaintenanceMateriel({
    required String materielId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
  });

  // -- Gouvernance, secrétariat, documents, action sociale (T10) ------------
  Future<List<ReunionConseil>> getReunionsConseil({String? statut});

  Future<ReunionConseil> createReunionConseil({
    required String titre,
    required String dateReunion,
    String? lieu,
    String? ordreDuJour,
    String statut = 'prevue',
  });

  Future<void> deleteReunionConseil(String id);

  Future<List<Decision>> getDecisions({String? statut, String? reunionId});

  Future<Decision> createDecision({
    String? reunionId,
    required String titre,
    String? description,
    String? dateDecision,
    String statut = 'adoptee',
  });

  Future<void> deleteDecision(String id);

  /// Mandats en cours (`statut: 'en_cours'`) ou tous les mandats
  /// (les nominations : l'historique des nominations).
  Future<List<Mandat>> getMandats({String? statut});

  Future<Mandat> createMandat({
    required String memberId,
    required String fonction,
    required String dateDebut,
    String? dateFin,
    String? decisionId,
  });

  Future<Mandat> terminerMandat(String id);

  Future<void> deleteMandat(String id);

  Future<List<ProcesVerbal>> getProcesVerbaux({
    String? statut,
    String? reunionId,
  });

  Future<ProcesVerbal> createProcesVerbal({
    String? reunionId,
    String? numero,
    required String contenu,
    String? datePv,
    String? signataire,
  });

  /// Signature dessinée d'un procès-verbal (V1) : remplace l'ancienne
  /// signature texte (PATCH). Mêmes règles que [signerAttestation].
  Future<Signature> signerProcesVerbal(
    String id, {
    required List<Offset> points,
    required Uint8List imagePng,
    String? nomAffiche,
  });

  /// PDF d'un procès-verbal (octets bruts, avec la signature).
  Future<Uint8List> telechargerProcesVerbalPdf(String id);

  Future<void> deleteProcesVerbal(String id);

  /// Documents classés, avec recherche et filtres (catégorie, sens).
  Future<List<GouvernanceDocument>> getDocuments({
    String? q,
    String? categorie,
    String? sens,
  });

  Future<GouvernanceDocument> createDocument({
    required String titre,
    String categorie = 'autre',
    String? sens,
    String? reference,
    String? fichierUrl,
    String? description,
    String? dateDocument,
  });

  Future<void> deleteDocument(String id);

  Future<List<Beneficiaire>> getBeneficiaires({String? statut});

  Future<Beneficiaire> createBeneficiaire({
    required String nom,
    String? telephone,
    String? adresse,
    String? besoin,
    String? memberId,
  });

  Future<void> deleteBeneficiaire(String id);

  Future<List<Aide>> getAides({String? beneficiaireId, String? statut});

  Future<Aide> createAide({
    required String beneficiaireId,
    required String typeAide,
    int? montantFcfa,
    String? dateAide,
    String? description,
  });

  Future<Aide> marquerAideVersee(String id);

  Future<void> deleteAide(String id);

  // -- Patrimoine (T10, avec les biens) ---------------------------------------
  Future<List<BienPatrimoine>> getBiensPatrimoine({String? categorie});

  Future<List<Equipement>> getEquipements({String? etat, String? departement});
  Future<Equipement> createEquipement({
    required String nom,
    required String departement,
    String? partie,
    int quantite = 1,
  });
  Future<void> setEquipementEtat(String id, String etat);

  Future<BienPatrimoine> createBienPatrimoine({
    required String nom,
    required String categorie,
    int? valeurFcfa,
    String? assurance,
    String? photoUrl,
    String? codeInventaire,
  });

  Future<void> deleteBienPatrimoine(String id);

  Future<List<MaintenancePatrimoine>> getMaintenancePatrimoine({
    String? bienId,
  });

  Future<MaintenancePatrimoine> createMaintenancePatrimoine({
    required String bienId,
    required String description,
    String? dateMaintenance,
    int? coutFcfa,
    String? realisePar,
    String? depenseId,
  });

  // -- Statistiques et export (module 11) ------------------------------------
  Future<StatsGlobales> getStatsGlobales();

  /// Export CSV (`membres` ou `contributions`) : renvoie le contenu brut.
  Future<String> exportCsv(String type);

  // -- Exports PDF (tranche C) ------------------------------------------------
  /// PDF bruts (octets) des exports : détail et résumé des finances
  /// (admin et trésorier), cultes (tous les rôles de l'église), rapport
  /// consolidé (admin seulement). Mêmes droits que les routes GET
  /// correspondantes, le serveur refuse le reste (403).
  Future<Uint8List> exporterFinancesDetailPdf({String? from, String? to});

  Future<Uint8List> exporterFinancesResumePdf({
    String? from,
    String? to,
    int? annee,
  });

  Future<Uint8List> exporterCultesPdf({String? from, String? to});

  Future<Uint8List> exporterRapportConsolidePdf();

  // -- Plan comptable des dépenses (tranche dépenses prévisibles) ------------
  /// Les dix catégories comptables globales.
  Future<List<CategorieDepense>> getCategoriesDepenses();

  /// Crée un poste avec catégorie comptable et marqueur récurrente.
  Future<PosteBudgetaire> creerPostePlanComptable({
    required String nom,
    required String categorie,
    String? description,
    String? categorieId,
    bool estRecurrente = false,
  });

  /// Change la catégorie comptable et le marqueur récurrente d'un poste.
  Future<PosteBudgetaire> modifierPostePlanComptable({
    required String id,
    String? categorieId,
    required bool estRecurrente,
  });

  Future<List<BudgetMensuel>> getBudgetsMensuels({
    int? annee,
    int? mois,
    String? posteId,
  });

  /// Crée ou remplace le budget mensuel d'un poste.
  Future<BudgetMensuel> creerBudgetMensuel({
    required String posteId,
    required int annee,
    required int mois,
    required int montantPrevu,
  });

  Future<void> supprimerBudgetMensuel(String id);

  /// Crée une dépense avec tous les champs du plan comptable.
  /// La référence DEP-AAAA-NNNN est générée par le serveur.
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
  });

  /// Prévu mensuel contre réel, par catégorie et par poste.
  Future<SuiviMensuel> getSuiviMensuel({required int annee, required int mois});

  /// Budgets mensuels par département (tranche T7).
  Future<List<BudgetDepartement>> getBudgetsDepartements({
    int? annee,
    int? mois,
    String? departementId,
  });

  /// Crée ou remplace le budget mensuel d'un département.
  Future<BudgetDepartement> creerBudgetDepartement({
    required String departementId,
    required int annee,
    required int mois,
    required int montantPrevu,
  });

  Future<void> supprimerBudgetDepartement(String id);

  /// Prévu mensuel contre réel, par département, avec alerte de dépassement.
  Future<SuiviDepartements> getSuiviDepartements({
    required int annee,
    required int mois,
  });

  /// Rapport des dépenses, mensuel (mois donné) ou annuel.
  Future<RapportPlanComptable> getRapportPlanComptable({
    required int annee,
    int? mois,
  });

  /// Le même rapport en PDF (octets).
  Future<Uint8List> exporterRapportPlanComptablePdf({
    required int annee,
    int? mois,
  });

  /// Export PDF d'un état SYCEBNL (`bilan`, `compte_resultat`, `flux` ou
  /// `notes`), généré depuis la vraie comptabilité (tranche P6).
  Future<Uint8List> exporterSycebnlPdf({required String etat, int? annee});

  /// Données JSON des quatre états SYCEBNL pour l'écran (mêmes sommes
  /// que l'export PDF). Admin et trésorier, sans passer par
  /// GET /finances/rapport (réservé à l'admin et au responsable de culte).
  Future<EtatsSycebnl> getDonneesSycebnl({required int annee});

  // -- Administration : paramètres, rôles, audit (module 12) -----------------
  /// Santé de l’API (`GET /sante`, sans authentification) : sert le
  /// contrôle « API joignable » et la version de l’API de l’écran
  /// Qualité et bascule (T4). `version` est absente sur une API plus
  /// ancienne que la T4 : l’écran l’indique alors, sans inventer.
  Future<Map<String, dynamic>> getSante();

  Future<EgliseParametres> getParametres();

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
    // T10 : signataires configurables, vides par défaut.
    String? signataireNominations,
    String? signataireProcesVerbaux,
    // T12 (US8, US11, US14). `effacerDimeSuggere` remet la dîme à vide
    // (désactivée) ; sans lui, un montant null ne touche pas au champ.
    int? montantDimeSuggere,
    bool effacerDimeSuggere = false,
    bool? transparenceVisibleMembres,
    int? seuilInactiviteSemaines,
    int? seuilBaisseContributionsPct,
    // T4 : canal de version de l’église (stable | beta).
    String? canalVersion,
  });

  Future<List<RoleEglise>> getRoles();

  // -- Identité institutionnelle (phase 2) ----------------------------------
  /// Identité résolue de l'église active (`GET /identite`) : champs de
  /// la mère quand l'église est une annexe et que l'identité de la mère
  /// est publiée, valeurs propres sinon.
  Future<IdentiteInstitutionnelle> getIdentite();

  /// Modifie l'identité (`PATCH /identite`, admin de la mère seulement) :
  /// seuls les champs présents dans [champs] sont modifiés. Renvoie
  /// l'identité résolue.
  Future<IdentiteInstitutionnelle> patchIdentite(Map<String, dynamic> champs);

  Future<RoleEglise> setRole(String userId, String role);

  Future<List<AuditEntree>> getAudit({String? action, String? userId});

  // -- Lot 8, correction des erreurs par l'église -------------------------
  /// Corrige une erreur, motif obligatoire. Entités : membre,
  /// contribution, depense, presence, acte, activite. L'acte passe par
  /// [corrigerAttestation], déjà en place.
  Future<void> corrigerEntite(
    String entite,
    String id, {
    required String motif,
    required Map<String, dynamic> champs,
  });

  /// Supprime une erreur, motif et confirmation obligatoires.
  /// Acte et contribution confirmée : annulation, numéro gardé.
  Future<void> supprimerEntiteCorrigeable(
    String entite,
    String id, {
    required String motif,
  });

  /// Historique avant après, motif, auteur et date. Admin seulement,
  /// église de la session seulement.
  Future<List<HistoriqueCorrection>> getHistoriqueCorrection(
    String entite,
    String id,
  );

  // -- Présentation et identité de l'église (module 13) ----------------------
  Future<ProfilEglise> getPresentation(String code);

  /// Régénère le code de tutelle de mon église ; renvoie le nouveau code.
  /// L'ancien code cesse de fonctionner immédiatement (rattachements,
  /// transferts et lien de présentation publique avec l'ancien code de
  /// tutelle).
  Future<String> regenererCode({required String type});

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
  });

  /// Change le pays de facturation de l'église, distinct du pays du
  /// temple. [dateEffet] est la date d'effet confirmée par l'admin
  /// avant l'appel. Renvoie l'église à jour, champs
  /// `pays_facturation_iso` et `pays_facturation_date_effet` compris.
  /// Une annexe (église avec mère) ne peut pas le changer, lecture
  /// seule côté application, refus serveur attendu en défense.
  Future<Church> changerPaysFacturation({
    required String churchId,
    required String paysFacturationIso,
    required DateTime dateEffet,
  });

  /// Téléverse le logo (base64) ; renvoie l'URL du logo (`logo_url`).
  Future<String> uploadLogo({
    required String churchId,
    required String base64,
    String? filename,
  });

  /// Bascule l'église active (le jeton est renouvelé côté serveur).
  Future<void> switchChurch(String churchId);

  /// Renouvelle la session par le jeton de rafraîchissement (rotation) :
  /// nouveau JWT + nouveau jeton, sans ressaisir le mot de passe.
  Future<AuthResult> refresh();

  /// Déconnexion : révoque le jeton de rafraîchissement de cet appareil
  /// côté serveur (le JWT restant expire seul).
  Future<void> logout();

  /// Mes églises, paginées + recherche (nom, code, ville) :
  /// `GET /moi/eglises`, 50 par page par défaut. L'église active est
  /// en tête de la première page.
  Future<MesEglisesPage> listerMesEglises({
    String? recherche,
    int page = 1,
    int limite = 50,
  });

  // -- Paiements par pays et clés API (module 14) ---------------------------
  /// Catalogue des fournisseurs pour un pays (`CI`, `SN`, `KE`, `INTL`).
  /// Sans pays : tout le catalogue.
  Future<List<FournisseurPaiement>> getFournisseursPaiement({String? pays});

  /// Configuration masquée des moyens de paiement de l'église
  /// (aucune valeur secrète n'est jamais renvoyée).
  Future<List<EglisePaiement>> getMesPaiements(String churchId);

  /// Saisit ou met à jour un moyen de paiement (admin, sa propre église).
  /// À la création, tous les champs requis doivent être fournis ; en mise
  /// à jour, seuls les secrets fournis sont remplacés. Renvoie la
  /// configuration masquée.
  Future<EglisePaiement> configurerPaiement({
    required String churchId,
    required String fournisseurCode,
    required String pays,
    String? libelle,
    bool? actif,
    required List<Map<String, String>> secrets,
  });

  /// Retire un moyen de paiement configuré (admin).
  Future<void> supprimerPaiement({
    required String churchId,
    required String fournisseurCode,
  });

  /// Teste la connexion d'un moyen configuré (admin). Renvoie succès /
  /// échec et un message seulement — jamais la clé.
  Future<({bool ok, String message})> testerPaiement({
    required String churchId,
    required String fournisseurCode,
  });

  /// Exécute un paiement côté serveur (admin, trésorier). Renvoie le JSON
  /// brut : `{ contribution, session_id?, launch_url? }`.
  Future<Map<String, dynamic>> executerPaiement({
    required String fournisseurCode,
    required String type,
    required int montant,
    String devise = 'XOF',
    String? memberId,
    required String successUrl,
    required String errorUrl,
    String? note,
  });

  // -- Rapports et annonces --------------------------------------------------
  Future<RapportConsolide> getRapport();

  /// Finances de la mère en détail : total consolidé + détail par branche,
  /// par période (mois, trimestre, année) et par type, avec chaque
  /// transaction confirmée. La vue agrégée reste pour le tableau de bord.
  Future<RapportDetailConsolide> getRapportDetail({
    required String periode,
    String? mois,
  });

  Future<List<Announcement>> getAnnonces();

  // -- Plateforme ------------------------------------------------------------
  /// Chiffres globaux seulement (`GET /plateforme/chiffres`, super_admin
  /// seulement). Aucun détail nominatif, aucune gestion des membres.
  /// [debut] et [fin] bornent les revenus, jours inclus.
  Future<ChiffresPlateforme> getPlateforme({DateTime? debut, DateTime? fin});

  /// Accès Plateforme (`GET /plateforme/acces`, super_admin seulement).
  Future<List<AccesPlateforme>> listerAccesPlateforme();

  /// Ajouter une personne pour aider (`POST /plateforme/acces`,
  /// super_admin seulement) : invitation si nouveau compte, sinon son
  /// mot de passe existant.
  Future<AccesPlateformeCree> creerAccesPlateforme({
    required String email,
    String? nom,
    required List<String> droits,
  });

  /// Révoquer un accès d'aide (`DELETE /plateforme/acces/:userId`,
  /// super_admin seulement, jamais soi-même, jamais un super_admin).
  Future<void> revoquerAccesPlateforme(String userId);

  /// Réglages plateforme réels (`GET /plateforme/reglages`).
  Future<ReglagesPlateforme> getReglagesPlateforme();

  /// Enregistrer les réglages (`PUT /plateforme/reglages`).
  Future<ReglagesPlateforme> enregistrerReglagesPlateforme(
    ReglagesPlateforme reglages,
  );

  Future<Announcement> createAnnonce({
    required String title,
    required String body,
    required bool broadcast,
  });

  Future<void> deleteAnnonce(String id);

  // -- Confiance (T11) -------------------------------------------------------
  /// État 2FA du compte (`GET /2fa/etat`).
  Future<bool> getEtat2fa();

  /// Démarre la 2FA : renvoie l'URI otpauth (QR) et le secret, une
  /// seule fois (`POST /2fa/demarrer`). Le secret est chiffré côté
  /// serveur, jamais stocké en clair.
  Future<Demarrage2fa> demarrer2fa();

  /// Confirme l'activation 2FA avec un code à 6 chiffres.
  Future<void> verifier2fa(String code);

  /// Désactive la 2FA avec un code à 6 chiffres valide.
  Future<void> desactiver2fa(String code);

  /// Vérifie la chaîne de hachage du journal d'audit.
  Future<VerificationAudit> verifierAudit();

  /// Lectures sensibles journalisées (`GET /consultations`, US17).
  Future<List<ConsultationSensible>> getConsultations();

  /// Crée une sauvegarde chiffrée de l'église (`POST /sauvegardes`).
  Future<Sauvegarde> creerSauvegarde();

  /// Liste les sauvegardes de l'église.
  Future<List<Sauvegarde>> getSauvegardes();

  /// Restaure une sauvegarde : les données de l'église reviennent à
  /// l'état sauvegardé (le journal d'audit n'est jamais réécrit).
  Future<void> restaurerSauvegarde(String id);
  Future<Uint8List> exporterSauvegarde(String id);
  Future<void> importerSauvegarde(Map<String, dynamic> enveloppe);

  /// Paramètres de confiance de l'église (`GET /confiance/parametres`).
  /// La clé du fournisseur n'est jamais renvoyée.
  Future<ParametresConfiance> getParametresConfiance();

  /// État de la synchronisation Google Drive (`GET /drive/statut`, T7).
  Future<DriveStatut> getStatutDrive();

  /// URL d’autorisation Google (`GET /drive/oauth/authorize`, T7) : à
  /// ouvrir dans le navigateur pour connecter le compte Google de
  /// l’église. Aucun secret n’est demandé dans l’application.
  Future<String> getUrlAutorisationDrive();

  /// Envoie une sauvegarde chiffrée sur le Drive connecté
  /// (`POST /drive/sauvegardes/:id/envoyer`, T7).
  Future<void> envoyerSauvegardeSurDrive(String id);

  /// Déconnecte le compte Google (`DELETE /drive/connexion`, T7).
  Future<void> deconnecterDrive();

  Future<DriveStatut> patchPreferencesDrive({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  });
  Future<void> sauvegarderMaintenantDrive();
  Future<List<DriveFichier>> getFichiersDrive();
  Future<void> restaurerDepuisDrive(String fichierId);

  Future<DriveStatut> getStatutDrivePersonnel();
  Future<String> getUrlAutorisationDrivePersonnel();
  Future<DriveStatut> patchPreferencesDrivePersonnel({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
  });
  Future<void> sauvegarderDrivePersonnel(Map<String, dynamic> contenu);
  Future<List<DriveFichier>> getFichiersDrivePersonnel();
  Future<Map<String, dynamic>> restaurerDrivePersonnel(String fichierId);
  Future<void> deconnecterDrivePersonnel();

  /// Modifie les paramètres de confiance : fréquence de sauvegarde,
  /// fournisseur de notification, clé, plafond mensuel.
  Future<ParametresConfiance> patchParametresConfiance({
    String? sauvegardeFrequence,
    String? sauvegardeHeure,
    bool? notificationsActives,
    String? notificationFournisseur,
    String? notificationCle,
    int? notificationPlafondMensuel,
  });

  /// Notifications de la boîte d'envoi (`GET /notifications`).
  Future<List<NotificationConfiance>> getNotifications({
    String? statut,
    String? canal,
  });

  /// Crée une notification en file (`POST /notifications`). Tant
  /// qu'aucun fournisseur n'est choisi, rien n'est envoyé.
  Future<NotificationConfiance> createNotification({
    required String canal,
    required String titre,
    required String message,
    String? userId,
  });

  /// Déclenche l'envoi d'une notification en attente.
  Future<NotificationConfiance> envoyerNotification(String id);

  /// Soumet une action hors ligne au serveur (`POST /file-hors-ligne`) :
  /// idempotente par `cleClient`, jamais appliquée deux fois.
  Future<ActionHorsLigne> soumettreActionHorsLigne({
    required String typeAction,
    required Map<String, dynamic> charge,
    required String cleClient,
  });

  /// File d'attente hors ligne du serveur (`GET /file-hors-ligne`).
  Future<List<ActionHorsLigne>> getActionsHorsLigne({String? statut});

  /// Rejoue toute la file hors ligne du serveur, dans l'ordre.
  Future<RejeuFile> rejouerFileHorsLigne();

  /// Rejoue une seule action hors ligne.
  Future<ActionHorsLigne> rejouerActionHorsLigne(String id);

  // -- US4 à US17 restantes (T12) --------------------------------------------
  Future<List<Promesse>> getPromesses({String? memberId});
  Future<Promesse> getPromesse(String id);
  Future<Promesse> createPromesse({
    required String memberId,
    required int montantTotalFcfa,
    String? dateDebut,
    int nbVersements = 1,
  });
  Future<Promesse> annulerPromesse(String id);
  Future<Map<String, dynamic>> verserPromesse({
    required String promesseId,
    required String echeanceId,
    required int amountFcfa,
    required String paymentMethod,
    String? paymentRef,
    String? note,
  });

  Future<List<DonNature>> getDonsNature({String? typeDon});
  Future<DonNature> createDonNature({
    String? memberId,
    required String description,
    int quantite = 1,
    String? unite,
    String typeDon = 'materiel',
    double? heures,
    String? dateDon,
    bool anonyme = false,
  });

  Future<List<Visiteur>> getVisiteurs({
    String? statut,
    int? limit,
    String? culteId,
  });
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
  });

  /// Mise à jour d'un visiteur (PATCH /visiteurs/:id) : salutation,
  /// suivi, responsable, culte, lieu d'habitation, téléphone.
  Future<Visiteur> updateVisiteur(
    String id, {
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
    String? lieuHabitation,
    String? telephone,
  });

  /// Rattache le visiteur à un membre. [accord] est l'accord
  /// explicite du visiteur, exigé par le serveur (400
  /// accord_requis sans lui).
  Future<Visiteur> devenirMembre(
    String visiteurId,
    String memberId, {
    bool accord = false,
  });

  Future<List<EvenementVie>> getEvenementsVie({int jours = 30});
  Future<void> masquerEvenementsVie(List<String> types);

  Future<Transparence> getTransparence({String? periode});

  Future<CartePortefeuille> getCartePortefeuille();

  Future<MesConsentements> getMesConsentements();
  Future<MesConsentements> saveMesConsentements({
    bool? whatsapp,
    bool? smsRepli,
    bool? activitesNePasRappeler,
  });
  Future<List<WhatsappConsentement>> getWhatsappConsentements();

  Future<List<AlerteMere>> getAlertesMere({String? statut});
  Future<Map<String, dynamic>> detecterAlertes();
  Future<AlerteMere> traiterAlerte(String id);

  Future<List<ListeConfigurable>> getListesConfigurables({String? type});
  Future<ListeConfigurable> createListeConfigurable({
    required String type,
    required String libelle,
    String? niveau,
  });
  Future<ListeConfigurable> updateListeConfigurable(String id, {bool? archive});
  Future<void> deleteListeConfigurable(String id);
  Future<List<String>> getStatutsMembre();

  Future<List<ConsultationSensible>> getConsultationsSensibles();
  Future<List<ConsultationSensible>> getMesConsultations();
  Future<void> journaliserConsultation(String ressource, {String? ressourceId});

  // -- Messagerie (tranche T-Msg-1, spécification v2) ----------------------
  // Routes de base livrées par T-Msg-0 (`server/src/routes/messagerie.ts`) :
  // conversations et messages texte, isolation par church_id et par
  // participation. La liste ne renvoie ni participants, ni aperçu, ni
  // non lus : l'écran les calcule côté client.
  Future<List<ConversationMessagerie>> getConversationsMessagerie();

  Future<ConversationMessagerie> getConversationMessagerie(String id);

  /// Crée une conversation. Directe : exactement un autre membre
  /// (le créateur est ajouté par le serveur). Groupe : titre et au
  /// moins un membre. Seuls les types de T-Msg-1 sont proposés par
  /// l'écran (directe, groupe_departement, groupe_eglise).
  Future<ConversationMessagerie> creerConversationMessagerie({
    required String type,
    String? title,
    required List<String> participantMemberIds,
    String dureeType = 'permanent',
    int? dureeMois,
  });

  Future<List<MessageMessagerie>> getMessagesConversation(
    String conversationId, {
    int limit,
    int offset,
  });

  Future<MessageMessagerie> envoyerMessageConversation(
    String conversationId, {
    required String content,
  });

  // -- Messagerie, signalement / modération (tranche T-Msg-4) -----------
  // Routes de `server/src/routes/messagerie_moderation.ts` (schéma
  // 034) : signaler un message ou une conversation, file de
  // modération (administrateur de l'église seulement), recours
  // (15 jours pour contester, 30 jours pour répondre).

  /// Modifie un de mes messages (seul l'auteur ; edited_at renseigné).
  Future<MessageMessagerie> modifierMessageConversation(
    String conversationId,
    String messageId, {
    required String content,
  });

  /// Supprime un message, doucement (deleted_at ; affiché
  /// « Message supprimé »). Par l'auteur ou un modérateur.
  Future<MessageMessagerie> supprimerMessageConversation(
    String conversationId,
    String messageId,
  );

  /// Signale un message ou une conversation (motif, description
  /// facultative de 500 caractères maximum, destinataire local ou
  /// église mère ; la sécurité d'un enfant part toujours vers le
  /// référent protection de l'enfance).
  Future<Signalement> signalerContenu({
    required String targetType,
    required String targetId,
    required String motif,
    String? description,
    String destinataire = 'local',
  });

  /// File de modération de mon église (administrateur seulement),
  /// avec les signalements transmis par les églises filles.
  Future<List<Signalement>> getSignalementsModeration({
    String? statut,
    String? motif,
  });

  /// Détail d'un signalement (actions de modération et recours).
  Future<Signalement> getSignalement(String id);

  /// Pose une action de modération (note motivée exigée ; durée en
  /// heures pour sourdine et suspension).
  Future<ModerationAction> traiterSignalement(
    String id, {
    required String action,
    int? dureeHeures,
    required String notes,
  });

  /// Transmet un signalement à l'église mère ou au référent
  /// protection de l'enfance.
  Future<Signalement> escaladerSignalement(
    String id, {
    required String destination,
  });

  /// Sanctions qui me concernent, avec le délai de recours.
  Future<List<SanctionMessagerie>> getMesSanctions();

  /// Conteste une sanction (dans les 15 jours).
  Future<RecoursMessagerie> contesterSanction(
    String signalementId, {
    String? moderationActionId,
    String? motif,
  });

  /// Recours d'un signalement.
  Future<List<RecoursMessagerie>> getRecoursSignalement(String id);

  /// Répond à un recours (resolved = favorable, dismissed = rejet).
  Future<RecoursMessagerie> traiterRecours(String id, {required String statut});

  /// Bloque un membre (`POST /messagerie/blocages`, lot 7). En
  /// directe, les envois sont ensuite refusés des deux côtés. En
  /// groupe, ses messages sont masqués chez moi. La personne
  /// bloquée n'est pas avertie.
  Future<void> bloquerMembre(String memberId);

  /// Débloque un membre (`DELETE /messagerie/blocages/:id`, lot 7).
  Future<void> debloquerMembre(String memberId);

  /// Mes utilisateurs bloqués (`GET /messagerie/blocages`, lot 7).
  Future<List<UtilisateurBloque>> getUtilisateursBloques();

  /// Base de l'API et jeton JWT courant : le client WebSocket s'y
  /// connecte (`wss://<base>/messagerie/ws?ticket=<ticket>`).
  /// Import projection paroles et Bible, lot idempotent.
  Future<Map<String, dynamic>> importerChantsProjection(
    Map<String, dynamic> lot,
  );
  Future<Map<String, dynamic>> importerBibleProjection(
    Map<String, dynamic> lot,
  );
  Future<Map<String, dynamic>> getChantsProjection();
  Future<Map<String, dynamic>> getBiblesProjection();

  // -- Régie, formation, communication ciblée, bureau 18, migration 096 --
  Future<List<Map<String, dynamic>>> getPreparationsPredication({
    String? statut,
  });
  Future<Map<String, dynamic>> creerPreparationPredication(
    Map<String, dynamic> champs,
  );
  Future<Map<String, dynamic>> modifierPreparationPredication(
    String id,
    Map<String, dynamic> champs,
  );
  Future<void> supprimerPreparationPredication(String id);
  Future<List<Map<String, dynamic>>> getProgrammesLouange({String? statut});
  Future<Map<String, dynamic>> creerProgrammeLouange(
    Map<String, dynamic> champs,
  );
  Future<Map<String, dynamic>> modifierProgrammeLouange(
    String id,
    Map<String, dynamic> champs,
  );
  Future<void> supprimerProgrammeLouange(String id);
  Future<List<Map<String, dynamic>>> getCampagnesCommunication({
    String? statut,
  });
  Future<Map<String, dynamic>> creerCampagneCommunication(
    Map<String, dynamic> champs,
  );
  Future<Map<String, dynamic>> modifierCampagneCommunication(
    String id,
    Map<String, dynamic> champs,
  );
  Future<void> supprimerCampagneCommunication(String id);
  Future<List<Map<String, dynamic>>> getCertificatsFormation({String? statut});
  Future<Map<String, dynamic>> creerCertificatFormation(
    Map<String, dynamic> champs,
  );
  Future<Map<String, dynamic>> modifierCertificatFormation(
    String id,
    Map<String, dynamic> champs,
  );
  Future<void> supprimerCertificatFormation(String id);

  // -- Certificats bureau, modèles et registre ------------------------------
  /// Modèles enregistrés de l'église, `GET /certificats/modeles`.
  /// Réponse serveur `{items: [...]}`, chaque modèle garde nom,
  /// usage, template, défaut par usage et configuration complète.
  Future<List<Map<String, dynamic>>> getModelesCertificats();

  /// Crée un modèle, `POST /certificats/modeles`.
  Future<Map<String, dynamic>> creerModeleCertificat(
    Map<String, dynamic> champs,
  );

  /// Modifie un modèle, `PATCH /certificats/modeles/:id`.
  Future<Map<String, dynamic>> modifierModeleCertificat(
    String id,
    Map<String, dynamic> champs,
  );

  /// Supprime un modèle, `DELETE /certificats/modeles/:id`.
  Future<void> supprimerModeleCertificat(String id);

  /// Registre des certificats émis, `GET /certificats`.
  /// Filtres facultatifs usage, statut et recherche libre.
  Future<List<Map<String, dynamic>>> getCertificatsRegistre({
    String? usage,
    String? statut,
    String? q,
  });

  /// Génère un lot, `POST /certificats/generer`. Le corps garde
  /// usage, template, configuration et bénéficiaires. La réponse
  /// `{items: [...]}` donne numéro unique et statut par certificat.
  Future<List<Map<String, dynamic>>> genererCertificats(
    Map<String, dynamic> champs,
  );

  /// Change le statut au registre, `PATCH /certificats/:id`.
  /// Statuts, genere, imprime, remis, archive, revoque.
  Future<Map<String, dynamic>> modifierCertificatRegistre(
    String id, {
    required String statut,
  });

  // -- Comptabilité mondiale partie double, logiciel bureau ---------------
  /// État, modèle pays, devise, comptes, équilibre.
  Future<Map<String, dynamic>> comptaMondialeEtat();

  /// Installe le plan de départ du modèle pays de l'église.
  Future<Map<String, dynamic>> comptaMondialeInstallerPlan();

  /// Comptes du plan, triés classe puis code.
  Future<List<Map<String, dynamic>>> comptaMondialeComptes();

  /// Crée un compte libre, code, libellé, classe, nature, sens.
  Future<Map<String, dynamic>> comptaMondialeCreerCompte(
    Map<String, dynamic> champs,
  );

  /// Périodes ouvertes et clôturées.
  Future<List<Map<String, dynamic>>> comptaMondialePeriodes();

  /// Crée une période, mois 1 à 12, zéro pour l'année entière.
  Future<Map<String, dynamic>> comptaMondialeCreerPeriode({
    required int annee,
    required int mois,
  });

  /// Clôture définitive d'une période, confirmation serveur exigée.
  Future<Map<String, dynamic>> comptaMondialeCloturerPeriode(String id);

  /// Journal des écritures immuables avec leurs lignes.
  Future<List<Map<String, dynamic>>> comptaMondialeJournal({int? annee});

  /// Écriture manuelle équilibrée, débit égal crédit.
  Future<Map<String, dynamic>> comptaMondialeCreerEcriture(
    Map<String, dynamic> champs,
  );

  /// Contrepassation, seule correction d'une écriture.
  Future<Map<String, dynamic>> comptaMondialeContrepasser(
    String id, {
    String? dateEcriture,
  });

  /// Reprise idempotente contributions confirmées, dépenses payées.
  Future<Map<String, dynamic>> comptaMondialeRepriseAncien();

  /// Balance par compte, totaux débit crédit.
  Future<Map<String, dynamic>> comptaMondialeBalance({int? annee});

  /// Grand livre d'un compte, solde progressif.
  Future<Map<String, dynamic>> comptaMondialeGrandLivre(
    String compteId, {
    int? annee,
  });

  /// Bilan, résultat, balance, modèle pays.
  Future<Map<String, dynamic>> comptaMondialeRapports({int? annee});

  /// Relevés de trésorerie et avancement rapprochement.
  Future<List<Map<String, dynamic>>> comptaMondialeReleves();

  /// Crée un relevé avec ses lignes.
  Future<Map<String, dynamic>> comptaMondialeCreerReleve(
    Map<String, dynamic> champs,
  );

  /// Détail relevé, lignes et suggestions de rapprochement.
  Future<Map<String, dynamic>> comptaMondialeReleve(String id);

  /// Rapproche une ligne de relevé à une ligne de journal.
  Future<Map<String, dynamic>> comptaMondialeRapprocher(
    String releveLigneId,
    String ligneId,
  );

  /// Statut ligne relevé, a_rapprocher ou ignoree.
  Future<Map<String, dynamic>> comptaMondialeStatutReleveLigne(
    String id,
    String statut,
  );

  String get baseUrl;
  String? get token;
  String? get ticketUrl;
  Future<void> assurerTicketUrl();
}
