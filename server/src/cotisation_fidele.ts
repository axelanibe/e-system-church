import type { Pool } from "pg";

/**
 * Cotisation du fidèle connecté (maquette refonte 15/12, contenus des
 * onglets) : statut réel calculé depuis la configuration de SON église
 * et ses contributions confirmées de type 'cotisation', jamais stocké,
 * jamais inventé. Même calcul que le suivi admin/trésorier
 * (GET /cotisations/suivi) mais limité à lui-même.
 *
 * Période courante dans le fuseau horaire de l'église : mois en cours
 * (mensuelle) ou année en cours (annuelle). L'échéance renvoyée est le
 * dernier jour de la période courante — aucun jour d'échéance n'est
 * configuré en base, on ne l'invente donc pas.
 */

export interface CotisationFidele {
  configuree: boolean;
  actif: boolean;
  montant_fcfa: number | null;
  periodicite: "mensuelle" | "annuelle" | null;
  periode: string | null;
  echeance: string | null;
  paye_periode_fcfa: number;
  total_verse_fcfa: number;
  reste_fcfa: number | null;
  surplus_fcfa: number;
  statut: "payee" | "partielle" | "impayee" | "non_configuree";
}

/** Date du jour (AAAA-MM-JJ) dans un fuseau IANA, repli UTC si invalide. */
function jourDansFuseau(fuseau: string | null): { annee: number; mois: number } {
  try {
    const parties = new Intl.DateTimeFormat("en-CA", {
      timeZone: fuseau ?? "UTC",
      year: "numeric",
      month: "2-digit",
    }).formatToParts(new Date());
    const annee = Number(parties.find((p) => p.type === "year")?.value);
    const mois = Number(parties.find((p) => p.type === "month")?.value);
    if (annee > 0 && mois >= 1 && mois <= 12) return { annee, mois };
  } catch {
    // Fuseau inconnu en base : repli ci-dessous.
  }
  const maintenant = new Date();
  return { annee: maintenant.getUTCFullYear(), mois: maintenant.getUTCMonth() + 1 };
}

export async function calculerCotisationFidele(
  db: Pool,
  churchId: string,
  memberId: string,
): Promise<CotisationFidele> {
  const { rows: eglises } = await db.query<{ fuseau_horaire: string | null }>(
    `SELECT fuseau_horaire FROM churches WHERE id = $1`,
    [churchId],
  );
  const { rows: configs } = await db.query<{
    montant_fcfa: number;
    periodicite: "mensuelle" | "annuelle";
    actif: boolean;
  }>(
    `SELECT montant_fcfa, periodicite, actif
       FROM cotisations_config WHERE church_id = $1`,
    [churchId],
  );
  const config = configs[0] ?? null;

  const { rows: totaux } = await db.query<{ total: number }>(
    `SELECT coalesce(sum(amount_fcfa), 0)::int AS total
       FROM contributions
      WHERE church_id = $1 AND member_id = $2
        AND type = 'cotisation' AND status = 'confirme'`,
    [churchId, memberId],
  );
  const totalVerse = Number(totaux[0]?.total ?? 0);

  if (!config || !config.actif) {
    return {
      configuree: !!config,
      actif: !!config?.actif,
      montant_fcfa: config ? Number(config.montant_fcfa) : null,
      periodicite: config?.periodicite ?? null,
      periode: null,
      echeance: null,
      paye_periode_fcfa: 0,
      total_verse_fcfa: totalVerse,
      reste_fcfa: null,
      surplus_fcfa: 0,
      statut: "non_configuree",
    };
  }

  const { annee, mois } = jourDansFuseau(eglises[0]?.fuseau_horaire ?? null);
  const mensuelle = config.periodicite === "mensuelle";
  const periode = mensuelle
    ? `${annee}-${String(mois).padStart(2, "0")}`
    : String(annee);
  const debut = mensuelle ? `${periode}-01` : `${annee}-01-01`;
  const finExclusive = mensuelle
    ? mois === 12
      ? `${annee + 1}-01-01`
      : `${annee}-${String(mois + 1).padStart(2, "0")}-01`
    : `${annee + 1}-01-01`;
  // Dernier jour de la période = veille du premier jour suivant.
  const veille = new Date(`${finExclusive}T00:00:00Z`);
  veille.setUTCDate(veille.getUTCDate() - 1);
  const echeance = veille.toISOString().slice(0, 10);

  const { rows: payes } = await db.query<{ paye: number }>(
    `SELECT coalesce(sum(amount_fcfa), 0)::int AS paye
       FROM contributions
      WHERE church_id = $1 AND member_id = $2
        AND type = 'cotisation' AND status = 'confirme'
        AND created_at >= $3::date AND created_at < $4::date`,
    [churchId, memberId, debut, finExclusive],
  );
  const paye = Number(payes[0]?.paye ?? 0);
  const du = Number(config.montant_fcfa);
  return {
    configuree: true,
    actif: true,
    montant_fcfa: du,
    periodicite: config.periodicite,
    periode,
    echeance,
    paye_periode_fcfa: paye,
    total_verse_fcfa: totalVerse,
    reste_fcfa: Math.max(0, du - paye),
    surplus_fcfa: Math.max(0, paye - du),
    statut: paye >= du ? "payee" : paye > 0 ? "partielle" : "impayee",
  };
}
