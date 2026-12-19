import nodemailer from "nodemailer";
import type { Transporter } from "nodemailer";

// ---------------------------------------------------------------------------
// Envoi d'e-mails (modules 15-16).
// Priorité : API HTTPS Brevo (BREVO_API_KEY), car Render gratuit bloque
// les ports SMTP 465 et 587. Repli : SMTP (Private Email) si Brevo
// refuse nettement la demande (réponse HTTP d'erreur, courriel non
// envoyé). Sur erreur réseau ou délai dépassé, aucun repli : l'envoi
// Brevo a pu réussir, un second envoi créerait un doublon.
// Sans Brevo ni SMTP complet, l'envoi est désactivé (false) et l'admin
// transmet les liens lui-même (invitation, lien de réinitialisation).
// Variables : BREVO_API_KEY, SMTP_HOST, SMTP_PORT, SMTP_USER,
// SMTP_PASS, SMTP_FROM, APP_URL. Aucun secret n'est journalisé, le
// destinataire non plus.
//
// Tranche P5 (Lot B) : sendMail accepte des pièces jointes (le PDF du
// rapport d'annexe). Pour les tests, un transport simulé en mémoire
// (streamTransport nodemailer) est disponible : NODE_ENV=test +
// MAIL_TRANSPORT=stream, injection directe via
// setTransportCourrielPourTests, et fetch Brevo injecté via
// setFetchBrevoPourTests. Aucun vrai courriel ne part par ces chemins.
// ---------------------------------------------------------------------------

export interface MailConfig {
  host: string;
  port: number;
  user: string;
  pass: string;
  from: string;
  /** URL publique de l'application web (liens ?token=...). */
  appUrl: string;
}

export function appUrlPublique(): string {
  return (process.env.APP_URL ?? "http://localhost:8080").replace(/\/+$/, "");
}

export function getMailConfig(): MailConfig | null {
  const host = process.env.SMTP_HOST;
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  const from = process.env.SMTP_FROM;
  if (!host || !user || !pass || !from) return null;
  return {
    host,
    port: Number(process.env.SMTP_PORT ?? 587),
    user,
    pass,
    from,
    appUrl: appUrlPublique(),
  };
}

/** Clé API Brevo configurée ? La valeur ne sort jamais d'ici. */
function cleBrevo(): string | null {
  const cle = process.env.BREVO_API_KEY?.trim();
  return cle ? cle : null;
}

/** L'application est-elle configurée pour envoyer des e-mails ? */
export function mailEnabled(): boolean {
  return cleBrevo() !== null || getMailConfig() !== null;
}

/** Lien de réinitialisation (le jeton brut ne transite que par ce lien). */
export function resetLink(token: string): string {
  return `${appUrlPublique()}/reinitialiser?token=${token}`;
}

/** Lien d'initialisation (invitation). */
export function inviteLink(token: string): string {
  return `${appUrlPublique()}/initialiser?token=${token}`;
}

/** Expéditeur public des courriels e-System Church. */
export const EXPEDITEUR_E_SYSTEM =
  "e-System Church <support@connexionprophetique.com>";
/** Alias de réponse, livré dans la même boîte support. */
export const REPONSE_E_SYSTEM = "e-system@connexionprophetique.com";

/** Options facultatives d'un courriel. */
export interface OptionsCourriel {
  html?: string;
  replyTo?: string;
  from?: string;
}

/** Pièce jointe d'un courriel (PDF, CSV, etc.). */
export interface PieceJointe {
  filename: string;
  content: Buffer;
  contentType: string;
}

// Transport injecté par les tests (en processus) ; nul en production.
let transportInjecte: Transporter | null = null;

/**
 * Tests uniquement : remplace le transport d'envoi par un transport
 * simulé (par exemple un streamTransport nodemailer). Repasser null
 * pour revenir au SMTP configuré.
 */
export function setTransportCourrielPourTests(
  transport: Transporter | null,
): void {
  transportInjecte = transport;
}

// Fetch Brevo injecté par les tests ; nul en production (fetch global).
type FetchBrevo = typeof fetch;
let fetchBrevoInjecte: FetchBrevo | null = null;

/** Tests uniquement : remplace le fetch Brevo. Repasser null ensuite. */
export function setFetchBrevoPourTests(fetchSimule: FetchBrevo | null): void {
  fetchBrevoInjecte = fetchSimule;
}

function getTransporter(): Transporter | null {
  if (transportInjecte) return transportInjecte;
  // Tests uniquement : transport en mémoire, aucun courriel ne quitte
  // la machine. La double condition évite une activation accidentelle
  // en production (MAIL_TRANSPORT seul ne suffit pas).
  if (
    process.env.NODE_ENV === "test" &&
    process.env.MAIL_TRANSPORT === "stream"
  ) {
    return nodemailer.createTransport({ streamTransport: true, buffer: true });
  }
  const cfg = getMailConfig();
  if (!cfg) return null;
  return nodemailer.createTransport({
    host: cfg.host,
    port: cfg.port,
    secure: cfg.port === 465,
    auth: { user: cfg.user, pass: cfg.pass },
  });
}

/**
 * Un envoi est-il possible (Brevo, SMTP configuré ou transport de
 * test) ? Permet à l'appelant de distinguer « envoi non configuré »
 * d'un échec d'envoi.
 */
export function envoiCourrielDisponible(): boolean {
  return cleBrevo() !== null || getTransporter() !== null;
}

function echapperHtml(texte: string): string {
  return texte
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

/**
 * En-tête central de tous les courriels HTML e-System Church.
 * Logo pro intact, fond blanc, image légère 192 hébergée par le site
 * public. Le texte brut reste inchangé, l'alt sert de secours si le
 * client courriel bloque les images. Sans HTML fourni, une version
 * HTML est générée depuis le texte échappé (rapport d'annexe).
 */
export function htmlCourrielAvecLogo(
  text: string,
  html?: string,
): string {
  const logoUrl = `${appUrlPublique()}/icons/Icon-192.png?v=logo-pro`;
  if (html?.includes(logoUrl)) return html;
  const corps =
    html ??
    text
      .split(/\n{2,}/)
      .map(
        (paragraphe) =>
          `<p style="margin:0 0 14px">${echapperHtml(paragraphe).replace(/\n/g, "<br>")}</p>`,
      )
      .join("");
  return (
    `<div style="background:#FFFFFF;color:#050505;` +
    `font-family:Arial,Helvetica,sans-serif;font-size:15px;` +
    `line-height:1.55;max-width:560px;margin:0 auto;padding:24px 20px">` +
    `<div style="text-align:center;padding-bottom:18px">` +
    `<img src="${logoUrl}" alt="e-System Church" width="72" height="72" ` +
    `style="display:block;margin:0 auto;background:#FFFFFF;border:0">` +
    `<div style="font-size:17px;font-weight:700;padding-top:8px">` +
    `e-System Church</div></div>${corps}</div>`
  );
}

/** Sépare « Nom <adresse> » en nom et adresse pour l'API Brevo. */
function separerExpediteur(from: string): { name?: string; email: string } {
  const m = from.match(/^\s*(.*?)\s*<\s*([^<>\s]+@[^<>\s]+)\s*>\s*$/);
  if (m) {
    const name = m[1].replace(/^"|"$/g, "").trim();
    return name ? { name, email: m[2] } : { email: m[2] };
  }
  return { email: from.trim() };
}

type ResultatBrevo = "envoye" | "refuse" | "incertain";

/**
 * Envoi Brevo HTTPS. « refuse » = réponse HTTP d'erreur, courriel
 * nettement non envoyé, repli SMTP permis. « incertain » = erreur
 * réseau ou délai, envoi peut-être réussi, aucun repli.
 * Journal sans secret, sans destinataire, sans contenu.
 */
async function envoyerBrevo(
  cle: string,
  to: string,
  subject: string,
  text: string,
  piecesJointes: PieceJointe[],
  options: OptionsCourriel,
  from: string,
): Promise<ResultatBrevo> {
  const charge: Record<string, unknown> = {
    sender: separerExpediteur(from),
    replyTo: { email: options.replyTo ?? REPONSE_E_SYSTEM },
    to: [{ email: to }],
    subject,
    textContent: text,
  };
  if (options.html) charge.htmlContent = options.html;
  if (piecesJointes.length > 0) {
    charge.attachment = piecesJointes.map((p) => ({
      name: p.filename,
      content: p.content.toString("base64"),
    }));
  }
  const faireFetch = fetchBrevoInjecte ?? fetch;
  let reponse: Response;
  try {
    reponse = await faireFetch("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: {
        "api-key": cle,
        "content-type": "application/json",
        accept: "application/json",
      },
      body: JSON.stringify(charge),
      signal: AbortSignal.timeout(15_000),
    });
  } catch (e) {
    console.error(
      "[mailer] échec d'envoi Brevo, résultat incertain",
      e instanceof Error ? e.name : "erreur inconnue",
    );
    return "incertain";
  }
  if (reponse.ok) return "envoye";
  // Code d'erreur Brevo seulement, jamais le corps complet.
  let code = "";
  try {
    const corps = (await reponse.json()) as { code?: unknown };
    if (typeof corps.code === "string") {
      code = corps.code.replace(/[^a-zA-Z0-9_-]/g, "").slice(0, 60);
    }
  } catch {
    // Corps illisible : le statut HTTP suffit au journal.
  }
  console.error(
    "[mailer] envoi Brevo refusé, statut",
    reponse.status,
    code || "sans code",
  );
  return "refuse";
}

/**
 * Envoie un e-mail, avec pièces jointes facultatives. Brevo HTTPS en
 * priorité, repli SMTP sur refus net Brevo. Renvoie faux si aucun
 * envoi n'est configuré ou si l'envoi échoue (l'appelant répond alors
 * faux sans jamais révéler si le compte existe). Le destinataire
 * n'est jamais journalisé en cas d'échec.
 */
export async function sendMail(
  to: string,
  subject: string,
  text: string,
  piecesJointes: PieceJointe[] = [],
  options: OptionsCourriel = {},
): Promise<boolean> {
  const cfg = getMailConfig();
  const from = options.from ?? cfg?.from ?? EXPEDITEUR_E_SYSTEM;
  const optionsLogo: OptionsCourriel = {
    ...options,
    html: htmlCourrielAvecLogo(text, options.html),
  };
  const cle = cleBrevo();
  // Transport de test injecté seul : SMTP simulé direct, comme avant.
  // Fetch Brevo injecté : chemin Brevo testé, repli sur le transport.
  if (cle && (!transportInjecte || fetchBrevoInjecte)) {
    const resultat = await envoyerBrevo(
      cle,
      to,
      subject,
      text,
      piecesJointes,
      optionsLogo,
      from,
    );
    if (resultat === "envoye") return true;
    if (resultat === "incertain") return false;
    // Refus net Brevo : repli SMTP ci-dessous.
  }
  const transporter = getTransporter();
  if (!transporter) return false;
  try {
    await transporter.sendMail({
      from,
      replyTo: options.replyTo ?? REPONSE_E_SYSTEM,
      to,
      subject,
      text,
      html: optionsLogo.html,
      attachments: piecesJointes.map((p) => ({
        filename: p.filename,
        content: p.content,
        contentType: p.contentType,
      })),
    });
    return true;
  } catch (e) {
    console.error(
      "[mailer] échec d'envoi",
      e instanceof Error ? e.message : "erreur inconnue",
    );
    return false;
  }
}
