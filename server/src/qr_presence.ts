import { createHash, createHmac, timingSafeEqual } from "node:crypto";
import { getJwtSecret } from "./auth.js";

/**
 * QR intelligent de présence, jetons signés.
 *
 * Le QR affiché ne contient aucune donnée personnelle : session,
 * église, culte, génération et fenêtre de 30 secondes seulement.
 * Signature HMAC SHA-256, clé dérivée du secret serveur avec
 * séparation de domaine, jamais le secret brut.
 * Grâce de lecture courte : le jeton vaut 45 secondes, renouvelé
 * toutes les 30 secondes. Une capture expire donc vite.
 * Renouvellement manuel au bureau : la génération monte, tous les
 * jetons émis avant sont refusés.
 */

export const QR_RENOUVELLEMENT_SECONDES = 30;
export const QR_GRACE_SECONDES = 15;
export const TICKET_VISITEUR_SECONDES = 600;

export interface ChargeQrPresence {
  v: 1;
  type: "session" | "ticket_visiteur";
  sid: string;
  cid: string;
  culte: string;
  gen: number;
  iat: number;
  exp: number;
}

function cleDerivee(): Buffer {
  return createHmac("sha256", getJwtSecret())
    .update("e-system-church:qr-presence:v1")
    .digest();
}

function base64url(texte: string): string {
  return Buffer.from(texte, "utf8").toString("base64url");
}

function signer(charge: ChargeQrPresence): string {
  const corps = base64url(JSON.stringify(charge));
  const signature = createHmac("sha256", cleDerivee())
    .update(corps)
    .digest("base64url");
  return `${corps}.${signature}`;
}

/**
 * Jeton de session aligné sur la fenêtre de 30 secondes en cours.
 * Même fenêtre, même jeton : bureau et projection affichent le
 * même QR sans se coordonner.
 */
export function emettreJetonSession(
  session: { id: string; church_id: string; culte_id: string; generation: number },
  maintenantMs: number = Date.now(),
): { jeton: string; expire_at: string; renouvelle_dans_secondes: number } {
  const debutFenetre =
    Math.floor(maintenantMs / 1000 / QR_RENOUVELLEMENT_SECONDES) *
    QR_RENOUVELLEMENT_SECONDES;
  const exp = debutFenetre + QR_RENOUVELLEMENT_SECONDES + QR_GRACE_SECONDES;
  const jeton = signer({
    v: 1,
    type: "session",
    sid: session.id,
    cid: session.church_id,
    culte: session.culte_id,
    gen: session.generation,
    iat: debutFenetre,
    exp,
  });
  return {
    jeton,
    expire_at: new Date(exp * 1000).toISOString(),
    renouvelle_dans_secondes: Math.max(
      1,
      debutFenetre + QR_RENOUVELLEMENT_SECONDES - Math.floor(maintenantMs / 1000),
    ),
  };
}

/** Ticket visiteur, émis après scan valide, temps de remplir le formulaire. */
export function emettreTicketVisiteur(
  session: { id: string; church_id: string; culte_id: string; generation: number },
  maintenantMs: number = Date.now(),
): { ticket: string; expire_at: string } {
  const iat = Math.floor(maintenantMs / 1000);
  const exp = iat + TICKET_VISITEUR_SECONDES;
  return {
    ticket: signer({
      v: 1,
      type: "ticket_visiteur",
      sid: session.id,
      cid: session.church_id,
      culte: session.culte_id,
      gen: session.generation,
      iat,
      exp,
    }),
    expire_at: new Date(exp * 1000).toISOString(),
  };
}

/** Vérifie signature et expiration, heure serveur seule référence. */
export function verifierJetonQr(
  brut: string,
  typeAttendu: ChargeQrPresence["type"],
  maintenantMs: number = Date.now(),
): ChargeQrPresence | null {
  const texte = brut.trim();
  const point = texte.lastIndexOf(".");
  if (point <= 0 || point === texte.length - 1) return null;
  const corps = texte.slice(0, point);
  const signature = texte.slice(point + 1);
  const attendue = createHmac("sha256", cleDerivee())
    .update(corps)
    .digest("base64url");
  const a = Buffer.from(signature);
  const b = Buffer.from(attendue);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  let charge: ChargeQrPresence;
  try {
    charge = JSON.parse(Buffer.from(corps, "base64url").toString("utf8"));
  } catch {
    return null;
  }
  if (
    charge.v !== 1 ||
    charge.type !== typeAttendu ||
    typeof charge.sid !== "string" ||
    typeof charge.cid !== "string" ||
    typeof charge.culte !== "string" ||
    typeof charge.gen !== "number" ||
    typeof charge.exp !== "number"
  ) {
    return null;
  }
  if (charge.exp * 1000 <= maintenantMs) return null;
  return charge;
}

/**
 * Extrait le jeton d'un contenu scanné : URL publique de présence,
 * ou jeton brut collé par une borne. Null si ce n'est pas un QR
 * de session, la carte de membre garde son parcours.
 */
export function extraireJetonQrPresence(brut: string): string | null {
  const texte = brut.trim();
  const marqueur = "/qr-presence/p";
  const index = texte.indexOf(marqueur);
  if (index >= 0) {
    const reste = texte.slice(index + marqueur.length);
    const requete = reste.match(/[?&]t=([^&#\s]+)/);
    if (requete) return decodeURIComponent(requete[1]);
    const segment = reste.replace(/^\//, "").split(/[?#\s]/)[0];
    return segment ? decodeURIComponent(segment) : null;
  }
  if (/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(texte) && texte.length > 80) {
    return texte;
  }
  return null;
}

/** Normalisation douce pour l'unicité visiteur, sans accents ni casse. */
export function normaliserTexteQr(valeur: string): string {
  return valeur
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9@.+]/g, " ")
    .trim()
    .replace(/\s+/g, " ");
}

/**
 * Empreinte d'unicité visiteur par culte. Contact d'abord, sinon
 * nom et habitation. Hachée : l'index ne conserve rien en clair
 * de plus que la ligne visiteur elle-même.
 */
export function empreinteVisiteurQr(
  nom: string,
  contact: string | null,
  lieuHabitation: string | null,
): string {
  const contactNet = contact ? normaliserTexteQr(contact).replace(/\s/g, "") : "";
  const base = contactNet
    ? `contact:${contactNet}`
    : `nom:${normaliserTexteQr(nom)}|lieu:${normaliserTexteQr(lieuHabitation ?? "")}`;
  return createHash("sha256").update(base).digest("hex");
}
