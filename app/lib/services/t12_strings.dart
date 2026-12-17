import 'preferences_locales.dart';

/// Chaînes des écrans de la tranche T12 (US15) : français par défaut,
/// anglais au choix. Seuls les nouveaux écrans sont traduits ; le reste
/// de l'application reste en français.
///
/// Les libellés métier (types de don, statuts, catégories) viennent du
/// serveur et restent tels que l'église les a saisis.
class T12Strings {
  final bool estAnglais;

  const T12Strings(this.estAnglais);

  String _t(String fr, String en) => estAnglais ? en : fr;

  // -- Titres ---------------------------------------------------------------
  String get promesses => _t('Promesses de don', 'Giving pledges');
  String get donsNature => _t('Dons en nature', 'In-kind gifts');
  String get visiteurs => _t('Visiteurs', 'Visitors');
  String get evenementsVie => _t('Événements de vie', 'Life events');
  String get transparence => _t('Transparence financière', 'Financial transparency');
  String get cartePortefeuille => _t('Carte dans le portefeuille', 'Card in wallet');
  String get whatsapp => _t('WhatsApp', 'WhatsApp');
  String get alertesMere => _t('Alertes du réseau', 'Network alerts');
  String get listesConfigurables => _t('Listes configurables', 'Configurable lists');
  String get consultations => _t('Consultations sensibles', 'Sensitive views');
  String get langueEtDonnees => _t('Langue et données', 'Language and data');

  // -- Actions ---------------------------------------------------------------
  String get ajouter => _t('Ajouter', 'Add');
  String get enregistrer => _t('Enregistrer', 'Save');
  String get annuler => _t('Annuler', 'Cancel');
  String get fermer => _t('Fermer', 'Close');
  String get confirmer => _t('Confirmer', 'Confirm');
  String get retour => _t('Retour', 'Back');
  String get recharger => _t('Recharger', 'Reload');
  String get traiter => _t('Marquer traitée', 'Mark as handled');

  // -- États -----------------------------------------------------------------
  String get chargement => _t('Chargement…', 'Loading…');
  String get vide => _t('Rien.', 'Nothing yet.');
  String get videPromesses =>
      _t('Aucune promesse de don en cours.', 'No giving pledges in progress.');
  String get videDonsNature =>
      _t('Aucun don en nature enregistré.', 'No in-kind gifts recorded.');
  String get aucuneDonneePeriode =>
      _t('Aucune donnée.', 'No data for this period.');
  String get erreurChargement => _t('Chargement impossible.', 'Could not load.');
  String get enregistre => _t('Enregistré.', 'Saved.');
  String get montantInvalide => _t('Montant invalide.', 'Invalid amount.');
  String get champObligatoire => _t('Ce champ est obligatoire.', 'This field is required.');

  // -- Promesses (US4) --------------------------------------------------------
  String get nouvellePromesse => _t('Nouvelle promesse', 'New pledge');
  String get promessesEnCours =>
      _t('Promesses en cours', 'Pledges in progress');
  String get introPromesses => _t(
      'Les promesses de don des membres, leur échéance et leur suivi.',
      'Members’ giving pledges, their due dates and follow-up.');
  String get noteStatutsPromesse => _t(
      'Chaque promesse porte un statut : en cours, honorée quand la contribution correspondante est enregistrée, en retard après l’échéance.',
      'Each pledge has a status: in progress, honoured once the matching contribution is recorded, overdue after the due date.');
  String get montantTotal => _t('Montant total (FCFA)', 'Total amount (FCFA)');
  String get nbVersements => _t('Nombre de versements', 'Number of instalments');
  String get dateDebut => _t('Date de début', 'Start date');
  String get recu => _t('Reçu', 'Received');
  String get reste => _t('Reste', 'Remaining');
  String get echeances => _t('Échéances', 'Instalments');
  String get verser => _t('Enregistrer le versement', 'Record the payment');
  String get versementEgal => _t(
      'Le versement doit égaler le montant de l’échéance.',
      'The payment must equal the instalment amount.');
  String get promesseAnnulee => _t('Promesse annulée.', 'Pledge cancelled.');
  String get promesseTerminee => _t('Honorée', 'Honoured');
  String get promesseStatutAnnulee => _t('Annulée', 'Cancelled');
  String get promesseEnCours => _t('En cours', 'In progress');
  String get promesseEnRetard => _t('En retard', 'Overdue');
  String get versementEnAttente => _t(
      'Versement enregistré, en attente de confirmation.',
      'Payment recorded, awaiting confirmation.');
  String get choisirMembre => _t('Choisir le membre', 'Choose the member');
  String get moyenPaiement => _t('Moyen de paiement', 'Payment method');

  // -- Dons en nature (US5) ---------------------------------------------------
  String get nouveauDonNature => _t('Nouveau don en nature', 'New in-kind gift');
  String get introDonsNature => _t(
      'Les dons qui ne sont pas de l’argent : objets, matériel, denrées — et leur valeur estimée.',
      'Gifts that are not money: objects, equipment, food — and their estimated value.');
  String get donsRecus => _t('Dons reçus', 'Gifts received');
  String get description => _t('Description', 'Description');
  String get quantite => _t('Quantité', 'Quantity');
  String get typeDon => _t('Type de don', 'Gift type');
  String get materiel => _t('Matériel', 'Goods');
  String get nourriture => _t('Nourriture', 'Food');
  String get temps => _t('Temps', 'Time');
  String get heures => _t('Heures', 'Hours');
  String get anonyme => _t('Don anonyme', 'Anonymous gift');
  String get noteAttestationAnnuelle => _t(
      'La valeur estimée sert au suivi et entre dans l’attestation annuelle du donateur — le don lui-même n’entre pas dans la caisse.',
      'The estimated value is used for tracking and counts towards the donor’s annual certificate — the gift itself never enters the cash box.');

  // -- Visiteurs (US6) ---------------------------------------------------------
  String get nouveauVisiteur => _t('Nouveau visiteur', 'New visitor');
  String get nom => _t('Nom', 'Name');
  String get dateVenue => _t('Date de venue', 'Visit date');
  String get telephone => _t('Téléphone', 'Phone');
  String get devenirMembre => _t('Devenu membre', 'Became a member');
  String get visiteurDevenuMembre => _t('Visiteur devenu membre.', 'Visitor became a member.');

  // -- Événements de vie (US7) -------------------------------------------------
  String get prochainsJours => _t('Prochains jours', 'Coming days');
  String get anniversaire => _t('Anniversaire', 'Birthday');
  String get mariage => _t('Mariage', 'Wedding');
  String get conversion => _t('Conversion', 'Conversion');
  String get bapteme => _t('Baptême', 'Baptism');
  String get joursRestants => _t('jours restants', 'days left');
  String get aujourdhui => _t('aujourd’hui', 'today');
  String get masquer => _t('Ne pas rappeler', 'Do not remind');
  String get masquesEnregistres => _t('Choix enregistrés.', 'Choices saved.');
  String get activites => _t('Activités', 'Activities');

  // -- Transparence (US8) -------------------------------------------------------
  String get recettes => _t('Entrées du mois', 'Income for the month');
  String get depenses => _t('Sorties du mois', 'Expenses for the month');
  String get solde => _t('Solde de caisse', 'Cash balance');
  String get introTransparence => _t(
      'Ce que les membres voient des comptes de l’église, dans leur espace.',
      'What members see of the church’s accounts, in their space.');
  String get parType => _t('Par type', 'By type');
  String get parPoste => _t('Par poste', 'By budget line');
  String get publication => _t('Publication', 'Publication');
  String resumePublie(String mois) =>
      _t('Résumé publié — $mois', 'Published summary — $mois');
  String get notePublication => _t(
      'Le résumé se publie à la clôture de la période, depuis Finances. Rien à publier à la main ici : cet écran montre seulement ce qui est visible par les membres.',
      'The summary is published when the period is closed, from Finances. Nothing to publish by hand here: this screen only shows what members can see.');
  String get nonActivee => _t(
      'La transparence financière n’est pas activée pour les membres de votre église.',
      'Financial transparency is not enabled for members of your church.');
  String get sansLigneNominative => _t(
      'Lecture seule. Les membres voient des totaux, jamais le détail : aucun nom de donateur, aucun montant par personne.',
      'Read-only. Members see totals, never detail: no donor name, no amount per person.');

  // -- Portefeuille (US9) ---------------------------------------------------------
  String get exporterPass => _t('Exporter le pass', 'Export the pass');
  String get aucunCompteWallet => _t(
      'Export : fichier pass générique.',
      'No Apple Wallet or Google Wallet account is connected: the export is a generic pass file, with no cost incurred.');
  String get passCopie => _t('Pass copié.', 'Pass copied.');

  // -- WhatsApp (US10) -------------------------------------------------------------
  String get consentementWhatsapp =>
      _t('Messages WhatsApp', 'WhatsApp messages');
  String get consentementSms => _t('Rappels SMS', 'SMS reminders');
  String get consentementsEnregistres => _t('Consentements enregistrés.', 'Consents saved.');

  // -- Alertes mère (US11) ------------------------------------------------------------
  String get detecter => _t('Détecter les alertes', 'Detect alerts');
  String get alerteInactive => _t('Antenne inactive', 'Inactive branch');
  String get alerteBaisse => _t('Contributions en baisse', 'Contributions falling');
  String get alerteRapport => _t('Rapport non soumis', 'Report not submitted');
  String get alerteTraitee => _t('Alerte traitée.', 'Alert handled.');
  String get aucuneAlerte => _t('Aucune alerte ouverte.', 'No open alert.');
  String get detectionTerminee => _t('Détection terminée.', 'Detection done.');
  String get ouvertesSeulement => _t('Ouvertes seulement', 'Open only');
  String get toutes => _t('Toutes', 'All');

  // -- Listes configurables (US12, US13) -----------------------------------------------
  String get ajouterLibelle => _t('Ajouter un libellé', 'Add a label');
  String get libelle => _t('Libellé', 'Label');
  String get niveau => _t('Niveau de droits', 'Permission level');
  String get archiver => _t('Archiver', 'Archive');
  String get desarchiver => _t('Rétablir', 'Restore');
  String get archive => _t('Archivé', 'Archived');
  String get roles => _t('Rôles', 'Roles');
  String get categoriesDepense => _t('Catégories de dépense', 'Expense categories');
  String get categoriesRecette => _t('Catégories de recette', 'Income categories');
  String get statutsMembre => _t('Statuts de membre', 'Member statuses');
  String get departements => _t('Départements', 'Departments');

  // -- Seuils et dîme (US14) --------------------------------------------------------------
  String get seuilsEtDime => _t('Seuils et dîme', 'Thresholds and tithe');
  String get dimeSuggeree => _t('Dîme suggérée (FCFA)', 'Suggested tithe (FCFA)');
  String get dimeDesactivee => _t('Vide = désactivée, jamais imposée.', 'Empty = disabled, never imposed.');
  String get seuilInactivite => _t('Inactivité d’une antenne (semaines)', 'Branch inactivity (weeks)');
  String get seuilBaisse => _t('Baisse des contributions (%)', 'Contribution drop (%)');
  String get transparenceMembres => _t(
      'Transparence visible par les membres', 'Transparency visible to members');

  // -- Consultations (US17) ------------------------------------------------------------------
  String get quiAConsulte => _t('Qui a consulté ma fiche', 'Who viewed my record');
  String get lecture => _t('Lecture', 'View');
  String get aucuneConsultation => _t('Aucune consultation.', 'No views.');

  // -- Langue et données (US15, US16) --------------------------------------------------------
  String get langue => _t('Langue des nouveaux écrans', 'Language of new screens');
  String get sectionLangue => _t('Langue', 'Language');
  String get sectionAffichage => _t('Affichage', 'Display');
  String get sectionDonnees => _t('Données', 'Data');
  String get sectionNotifications => _t('Notifications', 'Notifications');
  String get apercuTexte => _t('Aperçu', 'Preview');
  String get francais => _t('Français', 'French');
  String get anglais => _t('Anglais', 'English');
  String get tailleTexte => _t('Taille du texte', 'Text size');
  String get taillePetite => _t('Petite', 'Small');
  String get tailleNormale => _t('Normale', 'Normal');
  String get tailleGrande => _t('Grande', 'Large');
  String get tailleTresGrande => _t('Très grande', 'Extra large');

  /// Libellé du choix de taille du texte en cours.
  String nomTailleTexte(TailleTexte taille) => switch (taille) {
        TailleTexte.petit => taillePetite,
        TailleTexte.normal => tailleNormale,
        TailleTexte.grand => tailleGrande,
        TailleTexte.tresGrand => tailleTresGrande,
      };
  String get modeEconomique => _t('Mode économique', 'Low-data mode');
  String get modeEconomiqueDetail => _t(
      'Coupe le chargement des photos en réseau pour économiser les données.',
      'Stops loading photos over the network to save data.');
  String get repliSmsNote => _t(
      'Le repli SMS dépend d’un fournisseur non choisi : aucun envoi réel, aucun coût.',
      'The SMS fallback needs a provider that has not been chosen: no real sending, no cost.');
}
