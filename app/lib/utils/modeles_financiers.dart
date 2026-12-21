/// Cadre de préparation financière par pays. Libellés et sources
/// officielles vérifiées le 13 décembre 2026 seulement, aucun
/// détail fiscal inventé. Export de préparation, dépôt sur le
/// portail officiel par l'église.
class ModeleFinancier {
  const ModeleFinancier(
    this.code,
    this.titre,
    this.preparation,
    this.source, {
    this.paysIso = '',
    this.type = '',
    this.autorite = '',
    this.echeance = '',
    this.conditions = '',
    this.champs = '',
  });
  final String code;
  final String titre;
  final String preparation;
  final String source;
  final String paysIso;
  final String type;
  final String autorite;
  final String echeance;
  final String conditions;
  final String champs;

  /// Nom propre du modèle, sans le pays. Canada donne T3010,
  /// Côte d’Ivoire et UEMOA donnent SYCEBNL.
  String get nomCourt {
    if (code == 'sycebnl') return 'SYCEBNL';
    if (code == 'generique') return 'Rapport';
    final i = titre.indexOf(',');
    return i < 0 ? titre : titre.substring(i + 1).trim();
  }

  /// Date limite de dépôt pour un exercice civil clos le
  /// 31 décembre, seulement quand la règle officielle du modèle
  /// donne une date déterministe. Null quand l’échéance dépend
  /// du statut, du canton, d’un calendrier publié ou d’une
  /// demande : aucun décompte inventé dans ces cas.
  DateTime? echeanceDepot(int exercice, {String? paysIso}) {
    final a = exercice + 1;
    DateTime dernierJourOuvrable(int mois) {
      var d = DateTime(a, mois + 1, 0);
      while (d.weekday > DateTime.friday) {
        d = d.subtract(const Duration(days: 1));
      }
      return d;
    }

    return switch (code) {
      // SYCEBNL, Côte d’Ivoire seulement pour la date du 30 mai.
      // Les autres pays UEMOA gardent leur échéance nationale.
      'sycebnl' =>
        (paysIso ?? '').trim().toUpperCase() == 'CI'
            ? DateTime(a, 5, 30)
            : null,
      'canada_t3010' => DateTime(a, 6, 30),
      'royaume_uni_annual_return' => DateTime(a, 10, 31),
      'espagne_modelo_200' => DateTime(a, 7, 25),
      'portugal_modelo_22' => DateTime(a, 5, 31),
      'pays_bas_anbi_eglise' => DateTime(a, 6, 30),
      'irlande_annual_report' => DateTime(a, 10, 31),
      'pologne_cit8' => DateTime(a, 3, 31),
      'grece_formulaire_n' => dernierJourOuvrable(6),
      'danemark_oplysningsskema' => DateTime(a, 6, 30),
      'finlande_veroilmoitus_6c' => DateTime(a, 4, 30),
      'mexique_declaration_annuelle' => DateTime(a, 2, 15),
      'bresil_ecf_sped' => dernierJourOuvrable(7),
      'chili_formulario_22_1945' => DateTime(a, 4, 30),
      'republique_dominicaine_isfl01' => DateTime(
        exercice,
        12,
        31,
      ).add(const Duration(days: 120)),
      'japon_personne_morale_religieuse' => DateTime(a, 4, 30),
      'philippines_bir_1702' => DateTime(a, 4, 15),
      'indonesie_spt_badan' => DateTime(a, 4, 30),
      'australie_acnc_ais' => DateTime(a, 6, 30),
      'nouvelle_zelande_annual_return' => DateTime(a, 6, 30),
      _ => null,
    };
  }
}

const modelesFinanciers = <ModeleFinancier>[
  ModeleFinancier(
    'sycebnl',
    'SYCEBNL, Côte d’Ivoire et UEMOA',
    'Préparation SYCEBNL existante, bilan, recettes, dépenses et pièces.',
    'Source officielle OHADA vérifiée le 21 décembre 2026, https://www.ohada.org/en/availability-of-the-uniform-act-on-the-accounting-system-for-not-for-profit-entities/',
    type: 'Comptes annuels',
    autorite: 'Administration nationale, cadre OHADA',
    echeance: 'Échéance nationale selon pays',
    conditions: 'Entité sans but lucratif OHADA',
    champs: 'Bilan, résultat, flux trésorerie, notes',
  ),
  ModeleFinancier(
    'canada_t3010',
    'Canada, T3010',
    'Préparation des chiffres et des états financiers pour le T3010. Dépôt en ligne par l’église.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.canada.ca/fr/agence-revenu/services/formulaires-publications/formulaires/t3010.html',
    paysIso: 'CA',
    type: 'Charité',
    autorite: 'Agence du revenu du Canada',
    echeance: 'Six mois après exercice',
    conditions: 'Organisme de bienfaisance enregistré',
    champs: 'Programmes, revenus, dépenses, actif, passif, dirigeants',
  ),
  ModeleFinancier(
    'france_comptes',
    'France, comptes annuels',
    'Préparation des comptes annuels, inventaire et budget. Trois exercices gardés.',
    'Source officielle vérifiée le 21 décembre 2026, https://bofip.impots.gouv.fr/bofip/3508-PGP.html/identifiant=BOI-IS-DECLA-10-10-30-20241218',
    paysIso: 'FR',
    type: 'Fiscal et comptes',
    autorite: 'DGFiP, Journal officiel selon seuils',
    echeance: 'Selon clôture et obligation',
    conditions:
        'Revenus patrimoniaux, lucratif, dons ou subventions selon seuils',
    champs: 'Bilan, résultat, annexe, dons, revenus imposables',
  ),
  ModeleFinancier(
    'royaume_uni_annual_return',
    'Royaume-Uni, annual return',
    'Préparation de l’annual return, des comptes et du rapport. Échéance de dix mois, seuil de 25 000 livres nommé par la source.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.gov.uk/send-charity-annual-return',
    paysIso: 'GB',
    type: 'Charité',
    autorite: 'Charity Commission Angleterre Pays de Galles',
    echeance: 'Dix mois après exercice',
    conditions: 'Retour complet selon revenu ou CIO',
    champs: 'Revenu, dépenses, comptes, rapport',
  ),
  ModeleFinancier(
    'etats_unis_eglise',
    'États-Unis, église dispensée du Form 990',
    'Rapport interne de préparation. Église dispensée du Form 990 selon la source.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.irs.gov/charities-non-profits/annual-exempt-organization-return-who-must-file',
    paysIso: 'US',
    type: 'Fiscal conditionnel',
    autorite: 'Internal Revenue Service',
    echeance: '990-T selon activité commerciale',
    conditions: 'Église dispensée Form 990, 990-T si revenu commercial brut 1000 dollars',
    champs: 'Revenus, dépenses, actif, passif, activité commerciale',
  ),
  ModeleFinancier(
    'belgique_ipm',
    'Belgique, impôt des personnes morales',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://finances.belgium.be/fr/E-services/biztax',
    paysIso: 'BE',
    type: 'Fiscal et comptes',
    autorite: 'SPF Finances, Banque Nationale',
    echeance: 'Selon exercice, Biztax',
    conditions: 'ASBL ou fondation, taille détermine comptes',
    champs: 'Revenus imposables, bilan, résultats, annexes',
  ),
  ModeleFinancier(
    'suisse_formule_7',
    'Suisse, Formule 7',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.estv.admin.ch/dam/fr/sd-web/lfk3HzaJZyim/dbst-form-07-2025-fr.pdf',
    paysIso: 'CH',
    type: 'Fiscal et comptes',
    autorite: 'Administration fédérale des contributions, canton',
    echeance: 'Date cantonale',
    conditions: 'Association, fondation, exonération sur demande',
    champs: 'Bénéfice, dons, cotisations, capital, bilan, résultats',
  ),
  ModeleFinancier(
    'allemagne_kst1_gem',
    'Allemagne, KSt 1 Anlage Gem',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.elster.de/elsterweb/infoseite/vereine',
    paysIso: 'DE',
    type: 'Fiscal et charité',
    autorite: 'Finanzamt, ELSTER',
    echeance: 'Selon demande Finanzamt',
    conditions: 'Statut gemeinnützig, mildtätig ou kirchlich',
    champs: 'Recettes, dépenses, patrimoine, réserves, activités',
  ),
  ModeleFinancier(
    'espagne_modelo_200',
    'Espagne, Modelo 200',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://sede.agenciatributaria.gob.es/Sede/impuesto-sobre-sociedades/campana-sociedades/informacion-sobre-haciendas-forales/guipuzkoa.html',
    paysIso: 'ES',
    type: 'Fiscal et comptes',
    autorite: 'Agencia Tributaria',
    echeance: '25 jours après six mois suivant clôture',
    conditions: 'Entité sans but lucratif ou partiellement exemptée',
    champs: 'Bilan, résultats, mémoire, affectation revenus',
  ),
  ModeleFinancier(
    'italie_redditi_enc',
    'Italie, Redditi ENC',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.agenziaentrate.gov.it/portale/redditi-enti-non-commerciali-enc-2026/quando-e-come-si-presenta-il-modello-enti',
    paysIso: 'IT',
    type: 'Fiscal et comptes',
    autorite: 'Agenzia delle Entrate, RUNTS',
    echeance: 'Dixième mois après clôture, bilan ETS 180 jours',
    conditions: 'Ente non commerciale ou ETS inscrit',
    champs: 'Revenus, bilan, collectes, bilan social selon seuil',
  ),
  ModeleFinancier(
    'portugal_modelo_22',
    'Portugal, Modelo 22 IRC',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://info.portaldasfinancas.gov.pt/pt/informacao_fiscal/informacoes_vinculativas/rendimento/circ/Documents/PIV_26751.pdf',
    paysIso: 'PT',
    type: 'Fiscal',
    autorite: 'Autoridade Tributária',
    echeance: 'Dernier jour mai ou cinquième mois',
    conditions: 'Dispense seulement revenus non sujets IRC',
    champs: 'Revenu global, exempté, activité principale',
  ),
  ModeleFinancier(
    'pays_bas_anbi_eglise',
    'Pays-Bas, ANBI églises',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://anbi.belastingdienst.nl/welke-informatie-moet-een-anbi-publiceren/',
    paysIso: 'NL',
    type: 'Charité et publication',
    autorite: 'Belastingdienst ANBI',
    echeance: 'Publication six mois après exercice',
    conditions: 'Grande ANBI selon seuils officiels',
    champs: 'Objectif, activités, revenus, charges, budget',
  ),
  ModeleFinancier(
    'irlande_annual_report',
    'Irlande, Annual Report',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.charitiesregulator.ie/en/information-for-charities/annual-report-how-to-submit',
    paysIso: 'IE',
    type: 'Charité et comptes',
    autorite: 'Charities Regulator',
    echeance: 'Dix mois après exercice',
    conditions: 'Charity inscrite au registre',
    champs: 'Activités, revenus, dépenses, actifs, passifs',
  ),
  ModeleFinancier(
    'autriche_k2',
    'Autriche, Körperschaftsteuer K2',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.bmf.gv.at/themen/steuern/fristen-verfahren/fristen-faelligkeiten.html',
    paysIso: 'AT',
    type: 'Fiscal et dons',
    autorite: 'Finanzamt Österreich',
    echeance: '30 avril, FinanzOnline 30 juin',
    conditions: 'Seulement obligation fiscale ou demande',
    champs: 'Revenu imposable, activités, dons selon statut',
  ),
  ModeleFinancier(
    'pologne_cit8',
    'Pologne, CIT-8',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://podatki.gov.pl/poradniki-i-informatory/stowarzyszenie',
    paysIso: 'PL',
    type: 'Fiscal',
    autorite: 'Krajowa Administracja Skarbowa',
    echeance: 'Fin troisième mois année suivante',
    conditions: 'Association ou fondation contribuable CIT',
    champs: 'Revenu, perte, exempté statutaire, dons',
  ),
  ModeleFinancier(
    'roumanie_etats_financiers',
    'Roumanie, états financiers annuels',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://static.anaf.ro/static/3/Ploiesti/20260506131001_comunicat%20ajfp%20arges%20-%20situatii%20financiare%202025.pdf',
    paysIso: 'RO',
    type: 'Comptes',
    autorite: 'ANAF, Ministère des Finances',
    echeance: 'Calendrier ANAF annuel',
    conditions: 'Personne juridique sans but patrimonial',
    champs: 'États financiers, subventions, sponsoring, trésorerie',
  ),
  ModeleFinancier(
    'grece_formulaire_n',
    'Grèce, formulaire N',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.aade.gr/dilosi-forologias-eisodimatos-nomikon-prosopon-ontotiton',
    paysIso: 'GR',
    type: 'Fiscal',
    autorite: 'AADE',
    echeance: 'Dernier jour ouvrable sixième mois',
    conditions: 'Personne morale ou entité visée',
    champs: 'Revenus, livres, ajustements fiscaux',
  ),
  ModeleFinancier(
    'suede_inkomstdeklaration_3',
    'Suède, Inkomstdeklaration 3',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.skatteverket.se/foreningar/deklarera/deklareraforideellforeningellerstiftelse.4.1927c51b15e7ee438721ff8.html',
    paysIso: 'SE',
    type: 'Fiscal',
    autorite: 'Skatteverket',
    echeance: 'Selon fin exercice, calendrier officiel',
    conditions: 'Association idéelle ou trossamfund, dispense conditionnelle',
    champs: 'Revenus, comptabilité, ajustements, capital',
  ),
  ModeleFinancier(
    'norvege_organisations',
    'Norvège, organisations',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.skatteetaten.no/bedrift-og-organisasjon/rapportering-og-bransjer/bransjer-med-egne-regler/frivillige-og-ideelle-organisasjoner/skattefrie-organisasjoner/',
    paysIso: 'NO',
    type: 'Fiscal et dons',
    autorite: 'Skatteetaten',
    echeance: 'Dons 20 janvier, fiscal selon revenu',
    conditions: 'Aucune déclaration si seulement revenus exemptés',
    champs: 'Activité économique, revenus, dons déductibles',
  ),
  ModeleFinancier(
    'danemark_oplysningsskema',
    'Danemark, oplysningsskema',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://info.skat.dk/data.aspx?oid=2047542&chk=218574',
    paysIso: 'DK',
    type: 'Fiscal',
    autorite: 'Skattestyrelsen',
    echeance: 'Six mois après exercice',
    conditions: 'Dispense ou simplifié sous conditions',
    champs: 'Revenu, distributions, provisions, comptes',
  ),
  ModeleFinancier(
    'finlande_veroilmoitus_6c',
    'Finlande, Veroilmoitus 6C',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.vero.fi/yritykset-ja-yhteisot/verot-ja-maksut/yhdistys-ja-saatio/veroilmoitus',
    paysIso: 'FI',
    type: 'Fiscal et comptes',
    autorite: 'Verohallinto',
    echeance: 'Quatre mois après mois clôture',
    conditions: 'Revenu imposable, immobilier, allègement ou demande',
    champs: 'Résultat détaillé, bilan, activités',
  ),
  ModeleFinancier(
    'mexique_declaration_annuelle',
    'Mexique, déclaration annuelle',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.sat.gob.mx/gobmx/Paginas/ficha_19_isr.html',
    paysIso: 'MX',
    type: 'Fiscal informatif',
    autorite: 'Servicio de Administración Tributaria',
    echeance: '15 février, transparence mai si donataria',
    conditions: 'Association religieuse, donataria statut séparé',
    champs: 'Patrimoine, dons, revenus, paie, bénéficiaires',
  ),
  ModeleFinancier(
    'bresil_ecf_sped',
    'Brésil, ECF SPED',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.gov.br/receitafederal/pt-br/acesso-a-informacao/perguntas-frequentes/sped/ecf/ecf',
    paysIso: 'BR',
    type: 'Fiscal',
    autorite: 'Receita Federal',
    echeance: 'Dernier jour ouvrable juillet',
    conditions: 'Personne morale même immune, exceptions limitées',
    champs: 'Ressources, dirigeants, blocs comptables selon ECD',
  ),
  ModeleFinancier(
    'argentine_ganancias',
    'Argentine, Ganancias et états',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.argentina.gob.ar/normativa/nacional/resoluci%C3%B3n-4626-2019-331463/actualizacion',
    paysIso: 'AR',
    type: 'Fiscal et comptes',
    autorite: 'ARCA, registre personnes morales',
    echeance: 'Fiscal cinquième mois, états sixième mois',
    conditions: 'Association civile, règles provinciales',
    champs: 'Résultat, bilan, memoria, audit, assemblée',
  ),
  ModeleFinancier(
    'chili_formulario_22_1945',
    'Chili, Formularios 22 et 1945',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.sii.cl/principales_procesos/declaraciones.htm',
    paysIso: 'CL',
    type: 'Fiscal',
    autorite: 'Servicio de Impuestos Internos',
    echeance: 'F22 30 avril, F1945 30 juin selon seuils',
    conditions: 'Église non exemptée généralement, F1945 plus 4000 UF',
    champs: 'Revenus, dépenses, exonérations, immobilier',
  ),
  ModeleFinancier(
    'colombie_formulario_110',
    'Colombie, Formulario 110',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.dian.gov.co/impuestos/sociedades/Paginas/Renta-personas-juridicas.aspx',
    paysIso: 'CO',
    type: 'Fiscal et charité',
    autorite: 'DIAN',
    echeance: 'Calendrier NIT, RTE memoria 30 juin',
    conditions: 'Église non contribuable déclarante, RTE séparé',
    champs: 'Patrimoine, revenus, excédent, dons, affectations',
  ),
  ModeleFinancier(
    'perou_formulario_710',
    'Pérou, Formulario 710',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://renta.sunat.gob.pe/empresas/como-realizar-la-declaracion-del-impuesto-la-renta',
    paysIso: 'PE',
    type: 'Fiscal',
    autorite: 'SUNAT',
    echeance: 'Calendrier RUC mars avril',
    conditions: 'Exonération après registre, renouvellement surveiller',
    champs: 'Situation financière, résultats, revenus, impôt',
  ),
  ModeleFinancier(
    'republique_dominicaine_isfl01',
    'République dominicaine, ISFL-01',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://dgii.gov.do/contribuyentesRegistrados/regimenesEspeciales/asociacionesSinFinesLucro/Paginas/deberesFormales.aspx',
    paysIso: 'DO',
    type: 'Fiscal informatif',
    autorite: 'DGII',
    echeance: '120 jours après clôture',
    conditions: 'ASFL même sans opérations, fonds publics séparés',
    champs: 'Revenus, décaissements, banque, donateurs, annexes',
  ),
  ModeleFinancier(
    'haiti_ong_employeur',
    'Haïti, ONG et employeur',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://mpce.gouv.ht/registre-des-ong_/',
    paysIso: 'HT',
    type: 'Rapport conditionnel',
    autorite: 'MPCE, DGI',
    echeance: 'ONG 30 novembre, retenues septembre',
    conditions: 'Aucun modèle unique toutes églises, statut décide',
    champs: 'Programmes, bilan, personnel, retenues, livres',
  ),
  ModeleFinancier(
    'coree_publication_reglement',
    'Corée du Sud, règlement intérêt public',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://call.nts.go.kr/call/qna/selectQnaInfo.do?mi=13047&ctgId=CTG12208',
    paysIso: 'KR',
    type: 'Publication conditionnelle',
    autorite: 'National Tax Service',
    echeance: 'Quatre mois après exercice',
    conditions: 'Organismes religieux exclus en principe, exception actions',
    champs: 'Documents règlement standard ou simplifié',
  ),
  ModeleFinancier(
    'japon_personne_morale_religieuse',
    'Japon, personne morale religieuse',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://laws.e-gov.go.jp/law/326AC0000000126?occasion_date=20220515',
    paysIso: 'JP',
    type: 'Rapport annuel',
    autorite: 'Préfecture ou ministre Éducation',
    echeance: 'Établissement trois mois, dépôt quatre mois',
    conditions: 'Personne morale religieuse enregistrée',
    champs: 'Dirigeants, inventaire, recettes, dépenses, bilan',
  ),
  ModeleFinancier(
    'philippines_bir_1702',
    'Philippines, BIR 1702-EX MX',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://efps.bir.gov.ph/efps-war/EFPSWeb_war/forms2013Version/1702EX/1702EX_help.html',
    paysIso: 'PH',
    type: 'Fiscal',
    autorite: 'Bureau of Internal Revenue',
    echeance: '15e jour quatrième mois',
    conditions: 'EX exonéré, MX revenus mixtes',
    champs: 'Revenus, déductions, impôt, états selon obligation',
  ),
  ModeleFinancier(
    'indonesie_spt_badan',
    'Indonésie, SPT Tahunan Badan',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://pajak.go.id/id/siaran-pers/awali-tahun-2026-dengan-kinerja-penerimaan-pajak-positif-pajak-riau-dorong-kepatuhan',
    paysIso: 'ID',
    type: 'Fiscal',
    autorite: 'Direktorat Jenderal Pajak',
    echeance: '30 avril année suivante',
    conditions: 'Entité contribuable enregistrée',
    champs: 'Impôt, revenus, actifs, passifs, états financiers',
  ),
  ModeleFinancier(
    'inde_form_10b_10bb',
    'Inde, Form 10B 10BB',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.incometaxindia.gov.in/documents/20117/6507196/Notification-7-2023.pdf',
    paysIso: 'IN',
    type: 'Audit charité',
    autorite: 'Income Tax Department, CBDT',
    echeance: 'Audit un mois avant déclaration',
    conditions: 'Seuils revenu, contribution étrangère, application hors Inde',
    champs: 'Bilan, revenus, dons, application, contributions',
  ),
  ModeleFinancier(
    'australie_acnc_ais',
    'Australie, ACNC Annual Information Statement',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.acnc.gov.au/for-charities/annual-information-statement/annual-information-statement-due-dates',
    paysIso: 'AU',
    type: 'Charité et comptes',
    autorite: 'ACNC',
    echeance: 'Six mois après période',
    conditions: 'Taille détermine rapport financier et audit',
    champs: 'Activités, programmes, finances, bilan, flux',
  ),
  ModeleFinancier(
    'nouvelle_zelande_annual_return',
    'Nouvelle-Zélande, Annual Return',
    'Préparation structurée depuis les finances réelles. Dépôt officiel par l’église, aucun dépôt automatique.',
    'Source officielle vérifiée le 21 décembre 2026, https://www.charities.govt.nz/__data/assets/pdf_file/0023/139811/Tier-4-Annual-Reporting-Guide.pdf',
    paysIso: 'NZ',
    type: 'Charité et comptes',
    autorite: 'Charities Services',
    echeance: 'Six mois après bilan',
    conditions: 'Organisme enregistré, niveau selon paiements',
    champs: 'Revenus, dépenses, actifs, passifs, performance',
  ),
  ModeleFinancier(
    'generique',
    'Modèle générique, autres pays',
    'Bilan, recettes, dépenses et pièces. Aucune règle fiscale du pays ajoutée sans source officielle vérifiée.',
    'Cadre générique e-System Church, aucune source fiscale du pays branchée.',
  ),
];

const _uemoa = {'CI', 'SN', 'ML', 'BF', 'NE', 'TG', 'BJ', 'GW'};

/// Modèle proposé selon le pays stocké dans l'identité.
String modeleFinancierPropose(String? isoPays) {
  final iso = (isoPays ?? '').toUpperCase();
  if (_uemoa.contains(iso)) return 'sycebnl';
  switch (iso) {
    case 'CA':
      return 'canada_t3010';
    case 'FR':
      return 'france_comptes';
    case 'GB':
      return 'royaume_uni_annual_return';
    case 'US':
      return 'etats_unis_eglise';
    case 'BE':
      return 'belgique_ipm';
    case 'CH':
      return 'suisse_formule_7';
    case 'DE':
      return 'allemagne_kst1_gem';
    case 'ES':
      return 'espagne_modelo_200';
    case 'IT':
      return 'italie_redditi_enc';
    case 'PT':
      return 'portugal_modelo_22';
    case 'NL':
      return 'pays_bas_anbi_eglise';
    case 'IE':
      return 'irlande_annual_report';
    case 'AT':
      return 'autriche_k2';
    case 'PL':
      return 'pologne_cit8';
    case 'RO':
      return 'roumanie_etats_financiers';
    case 'GR':
      return 'grece_formulaire_n';
    case 'SE':
      return 'suede_inkomstdeklaration_3';
    case 'NO':
      return 'norvege_organisations';
    case 'DK':
      return 'danemark_oplysningsskema';
    case 'FI':
      return 'finlande_veroilmoitus_6c';
    case 'MX':
      return 'mexique_declaration_annuelle';
    case 'BR':
      return 'bresil_ecf_sped';
    case 'AR':
      return 'argentine_ganancias';
    case 'CL':
      return 'chili_formulario_22_1945';
    case 'CO':
      return 'colombie_formulario_110';
    case 'PE':
      return 'perou_formulario_710';
    case 'DO':
      return 'republique_dominicaine_isfl01';
    case 'HT':
      return 'haiti_ong_employeur';
    case 'KR':
      return 'coree_publication_reglement';
    case 'JP':
      return 'japon_personne_morale_religieuse';
    case 'PH':
      return 'philippines_bir_1702';
    case 'ID':
      return 'indonesie_spt_badan';
    case 'IN':
      return 'inde_form_10b_10bb';
    case 'AU':
      return 'australie_acnc_ais';
    case 'NZ':
      return 'nouvelle_zelande_annual_return';
    default:
      return 'generique';
  }
}

ModeleFinancier modeleFinancierParCode(String? code) => modelesFinanciers
    .firstWhere((m) => m.code == code, orElse: () => modelesFinanciers.last);
