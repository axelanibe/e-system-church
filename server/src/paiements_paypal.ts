/**
 * Adaptateur PayPal (abonnement Plateforme) — Orders API v2 et
 * vérification de signature des webhooks, côté serveur seulement.
 *
 * Identifiants de la Plateforme, lus dans l'environnement du
 * serveur (Render), jamais en base, jamais renvoyés au client,
 * jamais journalisés :
 *   PAYPAL_CLIENT_ID      identifiant de l'application PayPal
 *   PAYPAL_CLIENT_SECRET  secret de l'application PayPal
 *   PAYPAL_MODE           "sandbox" ou "live", nom Render actuel
 *   PAYPAL_WEBHOOK_ID     identifiant du webhook PayPal déclaré,
 *                         absent tant que le webhook n'est pas déclaré
 * Absent ou autre valeur, PAYPAL_MODE vaut "sandbox" : aucun
 * paiement réel ne part sans le mot "live" explicite.
 * PAYPAL_ENV reste lu en repli seulement, PAYPAL_MODE prioritaire.
 * PAYPAL_API_BASE_URL surcharge l'URL de base (tests seulement,
 * faux serveur local), comme WAVE_API_BASE_URL pour Wave.
 *
 * Le montant CAD est figé côté serveur avant la création de la
 * commande (voir routes/paiements_paypal.ts) : cet adaptateur ne
 * fait que transmettre le montant reçu, il ne le calcule pas et
 * ne fait jamais confiance à un montant venu du client.
 *
 * Cartes hébergées PayPal Vault, Payment Method Tokens v3.
 * Numéro et CVC saisis dans les champs hébergés PayPal seulement.
 * Serveur et application ne les reçoivent jamais. Le serveur ne
 * manipule que setup token, payment token (vault_id), customer.id,
 * marque, quatre derniers chiffres et expiration.
 */

export type FetchLike = typeof fetch;

export interface PaypalConfig {
  clientId: string;
  clientSecret: string;
  webhookId: string | null;
  environnement: "sandbox" | "live";
  baseUrl: string;
}

/** Noms des variables attendues, dans l'ordre du rapport. */
export const VARIABLES_PAYPAL = [
  "PAYPAL_CLIENT_ID",
  "PAYPAL_CLIENT_SECRET",
  "PAYPAL_MODE",
  "PAYPAL_WEBHOOK_ID",
] as const;

export interface EtatConfigurationPaypal {
  /** Présence par nom de variable, booléens seulement, sans valeur. */
  variables: Record<(typeof VARIABLES_PAYPAL)[number], boolean>;
  environnement: "sandbox" | "live";
  /** Vrai si commande et capture peuvent partir. */
  configure: boolean;
  /** Vrai si la signature des webhooks peut être vérifiée. */
  webhook_configure: boolean;
}

function environnementDepuis(env: NodeJS.ProcessEnv): "sandbox" | "live" {
  const mode = (env.PAYPAL_MODE ?? env.PAYPAL_ENV)?.trim().toLowerCase();
  return mode === "live" || mode === "production" || mode === "prod"
    ? "live"
    : "sandbox";
}

/**
 * État de configuration, noms et booléens seulement. Aucune valeur
 * de secret ne sort d'ici, cet état peut être montré à la
 * Plateforme pour vérifier les noms entrés sur Render.
 */
export function etatConfigurationPaypal(
  env: NodeJS.ProcessEnv = process.env,
): EtatConfigurationPaypal {
  const variables = {
    PAYPAL_CLIENT_ID: Boolean(env.PAYPAL_CLIENT_ID?.trim()),
    PAYPAL_CLIENT_SECRET: Boolean(env.PAYPAL_CLIENT_SECRET?.trim()),
    PAYPAL_MODE: Boolean(env.PAYPAL_MODE?.trim() || env.PAYPAL_ENV?.trim()),
    PAYPAL_WEBHOOK_ID: Boolean(env.PAYPAL_WEBHOOK_ID?.trim()),
  };
  return {
    variables,
    environnement: environnementDepuis(env),
    configure: variables.PAYPAL_CLIENT_ID && variables.PAYPAL_CLIENT_SECRET,
    webhook_configure: variables.PAYPAL_WEBHOOK_ID,
  };
}

/** Configuration complète, ou null si identifiant ou secret absent. */
export function lireConfigPaypal(
  env: NodeJS.ProcessEnv = process.env,
): PaypalConfig | null {
  const clientId = env.PAYPAL_CLIENT_ID?.trim();
  const clientSecret = env.PAYPAL_CLIENT_SECRET?.trim();
  if (!clientId || !clientSecret) return null;
  const environnement = environnementDepuis(env);
  const baseUrl =
    env.PAYPAL_API_BASE_URL?.trim().replace(/\/+$/, "") ||
    (environnement === "live"
      ? "https://api-m.paypal.com"
      : "https://api-m.sandbox.paypal.com");
  return {
    clientId,
    clientSecret,
    webhookId: env.PAYPAL_WEBHOOK_ID?.trim() || null,
    environnement,
    baseUrl,
  };
}

export class PaypalError extends Error {
  readonly status: number;
  readonly codePaypal: string | null;
  constructor(message: string, status: number, codePaypal: string | null = null) {
    super(message);
    this.name = "PaypalError";
    this.status = status;
    this.codePaypal = codePaypal;
  }
}

// Jeton OAuth en mémoire seulement, par application et URL de base.
// Jamais persisté, jamais journalisé.
const jetons = new Map<string, { valeur: string; expireAt: number }>();

interface ReponseOauthPaypal {
  access_token?: string;
  id_token?: string;
  expires_in?: number;
}

async function demandeOauthPaypal(
  config: PaypalConfig,
  fetchImpl: FetchLike,
  parametres: Record<string, string>,
): Promise<ReponseOauthPaypal> {
  let reponse: Response;
  try {
    reponse = await fetchImpl(`${config.baseUrl}/v1/oauth2/token`, {
      method: "POST",
      headers: {
        Authorization: `Basic ${Buffer.from(
          `${config.clientId}:${config.clientSecret}`,
        ).toString("base64")}`,
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: new URLSearchParams({
        grant_type: "client_credentials",
        ...parametres,
      }).toString(),
      signal: AbortSignal.timeout(15_000),
    });
  } catch {
    throw new PaypalError("PayPal injoignable pour l'authentification.", 502);
  }
  const corps = (await reponse.json().catch(() => ({}))) as ReponseOauthPaypal;
  if (!reponse.ok || !corps.access_token) {
    throw new PaypalError(
      "Paiement indisponible pour le moment. Réessayez.",
      reponse.status,
    );
  }
  jetons.set(`${config.baseUrl}|${config.clientId}`, {
    valeur: corps.access_token,
    expireAt: Date.now() + (corps.expires_in ?? 3600) * 1000,
  });
  return corps;
}

async function jetonAcces(
  config: PaypalConfig,
  fetchImpl: FetchLike,
  forcer = false,
): Promise<string> {
  const cle = `${config.baseUrl}|${config.clientId}`;
  const enCache = jetons.get(cle);
  if (!forcer && enCache && enCache.expireAt > Date.now() + 30_000) {
    return enCache.valeur;
  }
  const corps = await demandeOauthPaypal(config, fetchImpl, {});
  return corps.access_token!;
}

/**
 * user_id_token du SDK PayPal, data-user-id-token côté client.
 * Payeur connu, target_customer_id vaut le customer.id PayPal déjà
 * lié à l'utilisateur. Premier payeur, paramètre absent.
 * Jeton court, jamais persisté, jamais journalisé.
 */
export async function genererUserIdTokenPaypal(
  config: PaypalConfig,
  paypalCustomerId: string | null,
  fetchImpl: FetchLike = fetch,
): Promise<string> {
  const corps = await demandeOauthPaypal(config, fetchImpl, {
    response_type: "id_token",
    ...(paypalCustomerId
      ? { target_customer_id: paypalCustomerId }
      : {}),
  });
  if (!corps.id_token) {
    throw new PaypalError(
      "Nouvelle carte indisponible pour le moment. Réessayez.",
      502,
    );
  }
  return corps.id_token;
}

export interface ResultatTestOauthPaypal {
  environnement: "sandbox" | "live";
  oauth_ok: true;
}

/**
 * Diagnostic OAuth seulement, super_admin côté route.
 * Authentification forcée hors cache, preuve que client et secret
 * actuels sont acceptés par PayPal dans cet environnement.
 * Aucun jeton rendu, aucune commande, aucune capture, aucun paiement.
 * Échec, PaypalError avec statut HTTP PayPal seulement.
 */
export async function testerOauthPaypal(
  config: PaypalConfig,
  fetchImpl: FetchLike = fetch,
): Promise<ResultatTestOauthPaypal> {
  await jetonAcces(config, fetchImpl, true);
  return { environnement: config.environnement, oauth_ok: true };
}

interface ReponsePaypal {
  status: number;
  corps: Record<string, unknown>;
}

async function appelPaypal(
  config: PaypalConfig,
  fetchImpl: FetchLike,
  method: "GET" | "POST" | "DELETE",
  path: string,
  payload?: Record<string, unknown>,
  requestId?: string,
): Promise<ReponsePaypal> {
  const jeton = await jetonAcces(config, fetchImpl);
  const reponse = await fetchImpl(`${config.baseUrl}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${jeton}`,
      "Content-Type": "application/json",
      ...(requestId ? { "PayPal-Request-Id": requestId } : {}),
    },
    ...(payload ? { body: JSON.stringify(payload) } : {}),
    signal: AbortSignal.timeout(20_000),
  });
  const corps = (await reponse.json().catch(() => ({}))) as Record<
    string,
    unknown
  >;
  return { status: reponse.status, corps };
}

function erreurPaypal(action: string, reponse: ReponsePaypal): PaypalError {
  const details = reponse.corps.details as
    | Array<{ issue?: string }>
    | undefined;
  const code =
    details?.[0]?.issue ??
    (typeof reponse.corps.name === "string" ? reponse.corps.name : null);
  // Message client propre. Le code reste interne, jamais affiché.
  // Aucun identifiant, aucun statut HTTP, aucun détail prestataire.
  const refusCarte =
    code === "INSTRUMENT_DECLINED" ||
    code === "CARD_EXPIRED" ||
    code === "INVALID_CARD_NUMBER" ||
    code === "INVALID_CVV" ||
    code === "INVALID_EXPIRY_DATE" ||
    action === "la capture";
  const actionCarte =
    action.includes("setup token") ||
    action.includes("payment token") ||
    action.includes("cartes Vault") ||
    action.includes("carte Vault");
  return new PaypalError(
    actionCarte
      ? "Carte non enregistrée. Vérifiez la carte et réessayez."
      : refusCarte
        ? "Paiement refusé. Vérifiez la carte et réessayez."
        : "Paiement indisponible pour le moment. Réessayez.",
    reponse.status,
    code,
  );
}

export interface CommandePaypalCreee {
  orderId: string;
  statut: string;
  approveUrl: string | null;
}

export interface CreationCommandePaypal {
  /** Total CAD figé côté serveur, deux décimales, ex. "456.78". */
  montantCad: string;
  /** Référence interne de la facture, idempotence PayPal. */
  referenceFacture: string;
  numeroFacture: string;
  description: string;
  returnUrl?: string | null;
  cancelUrl?: string | null;
  /** Consentement explicite, enregistrer la carte hébergée saisie. */
  enregistrerCarte?: boolean;
  /** Carte Vault déjà enregistrée, référence prestataire seulement. */
  vaultId?: string | null;
  /** customer.id PayPal déjà lié à l'utilisateur, si connu. */
  paypalCustomerId?: string | null;
  /** Idempotence distincte si le choix carte change. */
  requestId?: string;
}

function sourceCarteCommande(
  input: CreationCommandePaypal,
): Record<string, unknown> | null {
  if (!input.enregistrerCarte && !input.vaultId) return null;
  const attributs: Record<string, unknown> = {
    verification: { method: "SCA_WHEN_REQUIRED" },
    ...(input.paypalCustomerId
      ? { customer: { id: input.paypalCustomerId } }
      : {}),
    ...(input.enregistrerCarte
      ? {
          vault: {
            store_in_vault: "ON_SUCCESS",
            usage_type: "MERCHANT",
            customer_type: "CONSUMER",
            permit_multiple_payment_tokens: true,
          },
        }
      : {}),
  };
  return {
    card: {
      ...(input.vaultId ? { vault_id: input.vaultId } : {}),
      attributes: attributs,
    },
  };
}

/**
 * Crée une commande PayPal en CAD, intention CAPTURE.
 * PayPal-Request-Id vaut la référence de facture : un renvoi de la
 * même création rend la même commande, jamais un doublon.
 */
export async function creerCommandePaypal(
  config: PaypalConfig,
  input: CreationCommandePaypal,
  fetchImpl: FetchLike = fetch,
): Promise<CommandePaypalCreee> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "POST",
    "/v2/checkout/orders",
    {
      intent: "CAPTURE",
      purchase_units: [
        {
          reference_id: input.referenceFacture,
          custom_id: input.referenceFacture,
          invoice_id: input.numeroFacture,
          description: input.description.slice(0, 127),
          amount: { currency_code: "CAD", value: input.montantCad },
        },
      ],
      application_context: {
        brand_name: "e-System Church",
        user_action: "PAY_NOW",
        shipping_preference: "NO_SHIPPING",
        ...(input.returnUrl ? { return_url: input.returnUrl } : {}),
        ...(input.cancelUrl ? { cancel_url: input.cancelUrl } : {}),
      },
      // Carte hébergée seulement. Aucun numéro, aucun CVC ici.
      ...(sourceCarteCommande(input)
        ? { payment_source: sourceCarteCommande(input) }
        : {}),
    },
    input.requestId ?? input.referenceFacture,
  );
  if (reponse.status < 200 || reponse.status >= 300) {
    throw erreurPaypal("la création de la commande", reponse);
  }
  const orderId = reponse.corps.id;
  if (typeof orderId !== "string" || !orderId) {
    throw new PaypalError("Paiement indisponible pour le moment. Réessayez.", reponse.status);
  }
  const liens = Array.isArray(reponse.corps.links)
    ? (reponse.corps.links as Array<{ rel?: string; href?: string }>)
    : [];
  const approve = liens.find(
    (l) => l.rel === "approve" || l.rel === "payer-action",
  );
  return {
    orderId,
    statut: typeof reponse.corps.status === "string" ? reponse.corps.status : "",
    approveUrl: approve?.href ?? null,
  };
}

/** Carte Vault lue chez PayPal. Jamais de numéro complet ni CVC. */
export interface CarteVaultPaypal {
  /** payment token id, vault_id des commandes suivantes. */
  vaultId: string | null;
  /** customer.id PayPal du payeur. */
  paypalCustomerId: string | null;
  /** VAULTED, APPROVED ou autre statut PayPal, si fourni. */
  statut: string | null;
  marque: string | null;
  derniersQuatre: string | null;
  expMois: number | null;
  expAnnee: number | null;
}

function texteOuNull(valeur: unknown): string | null {
  return typeof valeur === "string" && valeur.trim() ? valeur.trim() : null;
}

function expirationCarte(expiry: unknown): {
  expMois: number | null;
  expAnnee: number | null;
} {
  const texte = texteOuNull(expiry);
  const trouve = texte?.match(/^(\d{4})-(\d{2})$/);
  if (!trouve) return { expMois: null, expAnnee: null };
  const expAnnee = Number(trouve[1]);
  const expMois = Number(trouve[2]);
  if (expMois < 1 || expMois > 12) return { expMois: null, expAnnee: null };
  return { expMois, expAnnee };
}

function derniersQuatreValides(valeur: unknown): string | null {
  const texte = texteOuNull(valeur);
  return texte && /^[0-9]{4}$/.test(texte) ? texte : null;
}

/** Lit un payment token Vault v3, forme id, customer, payment_source.card. */
export function lireCarteVaultPaypal(
  token: Record<string, unknown>,
): CarteVaultPaypal {
  const customer = (token.customer ?? {}) as Record<string, unknown>;
  const source = (token.payment_source ?? {}) as Record<string, unknown>;
  const carte = (source.card ?? {}) as Record<string, unknown>;
  return {
    vaultId: texteOuNull(token.id),
    paypalCustomerId: texteOuNull(customer.id),
    statut: texteOuNull(token.status),
    marque: texteOuNull(carte.brand),
    derniersQuatre: derniersQuatreValides(carte.last_digits),
    ...expirationCarte(carte.expiry),
  };
}

export interface CapturePaypal {
  orderId: string;
  orderStatut: string;
  captureId: string | null;
  captureStatut: string | null;
  /** Montant brut capturé, chaîne décimale PayPal. */
  montant: string | null;
  devise: string | null;
  /** Montant net réellement reçu, après frais PayPal, si fourni. */
  montantNet: string | null;
  customId: string | null;
  /**
   * Carte Vault extraite de payment_source.card. Statut APPROVED
   * sans vaultId, enregistrement encore en cours chez PayPal,
   * synchronisation à refaire. Null sans carte hébergée.
   */
  carteVault: CarteVaultPaypal | null;
}

function lireCapture(orderId: string, corps: Record<string, unknown>): CapturePaypal {
  const unites = Array.isArray(corps.purchase_units)
    ? (corps.purchase_units as Array<Record<string, unknown>>)
    : [];
  const unite = unites[0] ?? {};
  const paiements = (unite.payments ?? {}) as Record<string, unknown>;
  const captures = Array.isArray(paiements.captures)
    ? (paiements.captures as Array<Record<string, unknown>>)
    : [];
  const capture = captures[0];
  const montant = (capture?.amount ?? {}) as { value?: string; currency_code?: string };
  const repartition = (capture?.seller_receivable_breakdown ?? {}) as {
    net_amount?: { value?: string };
  };
  const source = (corps.payment_source ?? {}) as Record<string, unknown>;
  const carte = (source.card ?? null) as Record<string, unknown> | null;
  const attributs = (carte?.attributes ?? {}) as Record<string, unknown>;
  const vault = (attributs.vault ?? {}) as Record<string, unknown>;
  const vaultCustomer = (vault.customer ?? {}) as Record<string, unknown>;
  const attributsCustomer = (attributs.customer ?? {}) as Record<
    string,
    unknown
  >;
  const carteVault: CarteVaultPaypal | null = carte
    ? {
        vaultId: texteOuNull(vault.id),
        paypalCustomerId:
          texteOuNull(vaultCustomer.id) ??
          texteOuNull(attributsCustomer.id),
        statut: texteOuNull(vault.status),
        marque: texteOuNull(carte.brand),
        derniersQuatre: derniersQuatreValides(carte.last_digits),
        ...expirationCarte(carte.expiry),
      }
    : null;
  return {
    orderId,
    orderStatut: typeof corps.status === "string" ? corps.status : "",
    captureId: typeof capture?.id === "string" ? capture.id : null,
    captureStatut: typeof capture?.status === "string" ? capture.status : null,
    montant: montant.value ?? null,
    devise: montant.currency_code ?? null,
    montantNet: repartition.net_amount?.value ?? null,
    customId: typeof unite.custom_id === "string" ? unite.custom_id : null,
    carteVault,
  };
}

/** Relit une commande PayPal, preuve de son état réel. */
export async function lireCommandePaypal(
  config: PaypalConfig,
  orderId: string,
  fetchImpl: FetchLike = fetch,
): Promise<CapturePaypal> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "GET",
    `/v2/checkout/orders/${encodeURIComponent(orderId)}`,
  );
  if (reponse.status < 200 || reponse.status >= 300) {
    throw erreurPaypal("la lecture de la commande", reponse);
  }
  return lireCapture(orderId, reponse.corps);
}

/**
 * Capture une commande approuvée, côté serveur seulement.
 * PayPal-Request-Id fixe par commande : un renvoi ne capture pas
 * deux fois. Commande déjà capturée, la relecture rend la capture
 * existante, l'appelant reste idempotent.
 */
export async function capturerCommandePaypal(
  config: PaypalConfig,
  orderId: string,
  fetchImpl: FetchLike = fetch,
): Promise<CapturePaypal> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "POST",
    `/v2/checkout/orders/${encodeURIComponent(orderId)}/capture`,
    {},
    `capture-${orderId}`,
  );
  if (reponse.status >= 200 && reponse.status < 300) {
    return lireCapture(orderId, reponse.corps);
  }
  const erreur = erreurPaypal("la capture", reponse);
  if (
    erreur.codePaypal === "ORDER_ALREADY_CAPTURED" ||
    JSON.stringify(reponse.corps).includes("ORDER_ALREADY_CAPTURED")
  ) {
    return lireCommandePaypal(config, orderId, fetchImpl);
  }
  throw erreur;
}

export interface SetupTokenCartePaypal {
  setupToken: string;
  paypalCustomerId: string | null;
  statut: string | null;
}

export interface CreationSetupTokenCarte {
  /** customer.id PayPal déjà lié, pour rattacher la nouvelle carte. */
  paypalCustomerId?: string | null;
  /** Idempotence PayPal, unique par intention d'enregistrement. */
  requestId: string;
  returnUrl?: string | null;
  cancelUrl?: string | null;
}

/**
 * Crée un setup token carte vide. Les champs hébergés PayPal le
 * remplissent côté client, numéro et CVC chez PayPal seulement.
 */
export async function creerSetupTokenCartePaypal(
  config: PaypalConfig,
  input: CreationSetupTokenCarte,
  fetchImpl: FetchLike = fetch,
): Promise<SetupTokenCartePaypal> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "POST",
    "/v3/vault/setup-tokens",
    {
      ...(input.paypalCustomerId
        ? { customer: { id: input.paypalCustomerId } }
        : {}),
      payment_source: {
        card: {
          verification_method: "SCA_WHEN_REQUIRED",
          experience_context: {
            brand_name: "e-System Church",
            ...(input.returnUrl ? { return_url: input.returnUrl } : {}),
            ...(input.cancelUrl ? { cancel_url: input.cancelUrl } : {}),
          },
        },
      },
    },
    input.requestId,
  );
  if (reponse.status < 200 || reponse.status >= 300) {
    throw erreurPaypal("la création du setup token", reponse);
  }
  const setupToken = texteOuNull(reponse.corps.id);
  if (!setupToken) {
    throw new PaypalError(
      "Carte non enregistrée. Réessayez.",
      reponse.status,
    );
  }
  const customer = (reponse.corps.customer ?? {}) as Record<string, unknown>;
  return {
    setupToken,
    paypalCustomerId: texteOuNull(customer.id),
    statut: texteOuNull(reponse.corps.status),
  };
}

/**
 * Échange un setup token approuvé contre un payment token
 * permanent. Request-Id déterministe côté appelant, un renvoi
 * rend le même payment token.
 */
export async function echangerSetupTokenPaypal(
  config: PaypalConfig,
  setupToken: string,
  requestId: string,
  fetchImpl: FetchLike = fetch,
): Promise<CarteVaultPaypal> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "POST",
    "/v3/vault/payment-tokens",
    {
      payment_source: {
        token: { id: setupToken, type: "SETUP_TOKEN" },
      },
    },
    requestId,
  );
  if (reponse.status < 200 || reponse.status >= 300) {
    throw erreurPaypal("l'échange du setup token", reponse);
  }
  const carte = lireCarteVaultPaypal(reponse.corps);
  if (!carte.vaultId) {
    throw new PaypalError(
      "Carte non enregistrée. Réessayez.",
      reponse.status,
    );
  }
  return carte;
}

/** Liste toutes les cartes Vault d'un customer.id PayPal, pages suivies. */
export async function listerCartesVaultPaypal(
  config: PaypalConfig,
  paypalCustomerId: string,
  fetchImpl: FetchLike = fetch,
): Promise<CarteVaultPaypal[]> {
  const cartes: CarteVaultPaypal[] = [];
  for (let page = 1; page <= 10; page += 1) {
    const requete = new URLSearchParams({
      customer_id: paypalCustomerId,
      page_size: "100",
      page: String(page),
    });
    const reponse = await appelPaypal(
      config,
      fetchImpl,
      "GET",
      `/v3/vault/payment-tokens?${requete.toString()}`,
    );
    if (reponse.status < 200 || reponse.status >= 300) {
      throw erreurPaypal("la liste des cartes Vault", reponse);
    }
    const tokens = Array.isArray(reponse.corps.payment_tokens)
      ? (reponse.corps.payment_tokens as Array<Record<string, unknown>>)
      : [];
    for (const token of tokens) {
      const source = (token.payment_source ?? {}) as Record<string, unknown>;
      if (!source.card) continue;
      const carte = lireCarteVaultPaypal(token);
      cartes.push({
        ...carte,
        paypalCustomerId: carte.paypalCustomerId ?? paypalCustomerId,
      });
    }
    const liens = Array.isArray(reponse.corps.links)
      ? (reponse.corps.links as Array<{ rel?: string }>)
      : [];
    if (!liens.some((l) => l.rel === "next")) break;
  }
  return cartes;
}

/**
 * Supprime un payment token du Vault. Déjà absent vaut supprimé,
 * la suppression locale peut suivre sans faux échec.
 */
export async function supprimerCarteVaultPaypal(
  config: PaypalConfig,
  vaultId: string,
  fetchImpl: FetchLike = fetch,
): Promise<{ dejaAbsente: boolean }> {
  const reponse = await appelPaypal(
    config,
    fetchImpl,
    "DELETE",
    `/v3/vault/payment-tokens/${encodeURIComponent(vaultId)}`,
  );
  if (reponse.status === 404) return { dejaAbsente: true };
  if (reponse.status < 200 || reponse.status >= 300) {
    throw erreurPaypal("la suppression de la carte Vault", reponse);
  }
  return { dejaAbsente: false };
}

export interface EnTetesWebhookPaypal {
  authAlgo?: string | string[];
  certUrl?: string | string[];
  transmissionId?: string | string[];
  transmissionSig?: string | string[];
  transmissionTime?: string | string[];
}

function premierEnTete(valeur: string | string[] | undefined): string | null {
  if (Array.isArray(valeur)) return valeur[0] ?? null;
  return valeur ?? null;
}

/**
 * Vérifie la signature d'un webhook PayPal par l'API officielle
 * verify-webhook-signature. Faux si un en-tête manque, si
 * PAYPAL_WEBHOOK_ID est absent, ou si PayPal ne répond pas
 * SUCCESS. Aucune activation sans cette preuve. Aucun identifiant
 * de webhook inventé, absent vaut webhook indisponible.
 */
export async function verifierSignatureWebhookPaypal(
  config: PaypalConfig,
  enTetes: EnTetesWebhookPaypal,
  evenement: unknown,
  fetchImpl: FetchLike = fetch,
): Promise<boolean> {
  if (!config.webhookId) return false;
  const authAlgo = premierEnTete(enTetes.authAlgo);
  const certUrl = premierEnTete(enTetes.certUrl);
  const transmissionId = premierEnTete(enTetes.transmissionId);
  const transmissionSig = premierEnTete(enTetes.transmissionSig);
  const transmissionTime = premierEnTete(enTetes.transmissionTime);
  if (!authAlgo || !certUrl || !transmissionId || !transmissionSig || !transmissionTime) {
    return false;
  }
  try {
    const reponse = await appelPaypal(
      config,
      fetchImpl,
      "POST",
      "/v1/notifications/verify-webhook-signature",
      {
        auth_algo: authAlgo,
        cert_url: certUrl,
        transmission_id: transmissionId,
        transmission_sig: transmissionSig,
        transmission_time: transmissionTime,
        webhook_id: config.webhookId,
        webhook_event: evenement,
      },
    );
    return (
      reponse.status >= 200 &&
      reponse.status < 300 &&
      reponse.corps.verification_status === "SUCCESS"
    );
  } catch {
    return false;
  }
}
