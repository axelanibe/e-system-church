import type { FastifyReply, FastifyRequest } from "fastify";

/**
 * Android natif sans achat, décision Axel Play Store.
 * Statut, usage, échéance, support et annulation seulement.
 * Aucun prix, aucune promotion, aucun achat numérique.
 * Le site garde PayPal. iOS garde son comportement actuel.
 * Dons et cotisations église restent ouverts, séparés.
 */
export function estClientAndroid(
  headers: Record<string, string | string[] | undefined>,
): boolean {
  const valeur = headers["x-esystem-platform"];
  return (
    typeof valeur === "string" && valeur.trim().toLowerCase() === "android"
  );
}

/** Routes achat numérique refusées au client Android natif. */
export function routeAchatRefuseeAndroid(
  methode: string,
  urlBrute: string,
): boolean {
  const chemin = urlBrute.split("?")[0].replace(/\/+$/, "") || "/";
  if (chemin === "/moi/abonnement/code-promo") return true;
  if (chemin === "/moi/abonnement/factures") return true;
  if (
    chemin === "/moi/abonnement/offrir-mere" ||
    chemin.startsWith("/moi/abonnement/offrir-mere/")
  ) {
    // Annuler une demande en attente reste permis, nettoyage.
    return !chemin.endsWith("/annuler");
  }
  if (chemin.startsWith("/moi/abonnement/paypal/")) {
    return !chemin.endsWith("/annuler");
  }
  if (chemin.startsWith("/enseignements-audio/packs/paypal/")) return true;
  if (
    chemin === "/moi/cartes-paiement" ||
    chemin.startsWith("/moi/cartes-paiement/")
  ) {
    return true;
  }
  void methode;
  return false;
}

/** Crochet Fastify, refus avant toute route achat Android. */
export async function refuserAchatsAndroid(
  req: FastifyRequest,
  reply: FastifyReply,
): Promise<void> {
  if (!estClientAndroid(req.headers)) return;
  if (!routeAchatRefuseeAndroid(req.method, req.url)) return;
  await reply.code(403).send({
    error: "achat_indisponible",
    message: "Indisponible sur cet appareil.",
  });
}

/** Plan sans prix, statut Android seulement. */
export function planSansPrix<T extends Record<string, unknown>>(plan: T): T {
  const copie: Record<string, unknown> = { ...plan };
  for (const cle of Object.keys(copie)) {
    if (/prix|montant|tarif/i.test(cle)) delete copie[cle];
  }
  return copie as T;
}
