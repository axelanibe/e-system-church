import { z } from "zod";

/**
 * URL de logo acceptée partout.
 * Externe http ou https, ou logo téléversé servi par notre API
 * sous /logos/<fichier>. Avant, le téléversement renvoyait
 * /logos/... puis PATCH /parametres et PATCH /identite le
 * rejetaient comme URL invalide. Le logo semblait inchangé.
 */
export const logoUrlSchema = z
  .string()
  .trim()
  .max(500)
  .refine(
    (valeur) =>
      /^\/logos\/[A-Za-z0-9._-]+$/.test(valeur) ||
      /^https?:\/\/[^\s]+$/i.test(valeur),
    "Logo, URL http ou https, ou logo téléversé.",
  );
