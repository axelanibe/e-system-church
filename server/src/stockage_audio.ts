// Stockage objet des enseignements audio (lot 9, 13 décembre 2026).
//
// Interface unique, une seule implémentation : Cloudflare R2 par
// son API compatible S3, signée SigV4 avec le module crypto de
// Node, aucune dépendance ajoutée. Le bucket reste privé, le
// serveur relaie l'écoute et le téléchargement après contrôle du
// membre et de son église. Aucune URL publique du fichier.
//
// Configuration par variables d'environnement, posées par Axel
// dans Render, valeurs jamais dans le code ni dans les journaux :
//   R2_ENDPOINT           https://<compte>.r2.cloudflarestorage.com
//   R2_BUCKET             nom du compartiment
//   R2_ACCESS_KEY_ID      identifiant de la clé API R2
//   R2_SECRET_ACCESS_KEY  secret de la clé API R2
//
// Sans ces quatre variables, le stockage est indisponible et les
// routes répondent honnêtement 503. Aucun faux succès, aucun
// repli disque local, aucun fichier perdu en silence.

import { createHash, createHmac } from "node:crypto";

export interface ReponseStockage {
  statut: number;
  enTetes: Record<string, string>;
  corps: ReadableStream<Uint8Array> | null;
}

export interface StockageAudio {
  /** Vrai seulement quand la configuration R2 complète est là. */
  readonly disponible: boolean;
  deposer(cle: string, octets: Buffer, mime: string): Promise<void>;
  supprimer(cle: string): Promise<void>;
  lire(cle: string, plage?: string): Promise<ReponseStockage>;
}

export class ErreurStockageAudio extends Error {
  readonly statut: number;
  constructor(message: string, statut = 502) {
    super(message);
    this.statut = statut;
  }
}

export interface ConfigR2 {
  endpoint: string;
  bucket: string;
  accessKeyId: string;
  secretAccessKey: string;
}

/** Lit la configuration R2. Null dès qu'une variable manque. */
export function configR2DepuisEnv(
  env: Record<string, string | undefined> = process.env,
): ConfigR2 | null {
  const endpoint = env.R2_ENDPOINT?.trim();
  const bucket = env.R2_BUCKET?.trim();
  const accessKeyId = env.R2_ACCESS_KEY_ID?.trim();
  const secretAccessKey = env.R2_SECRET_ACCESS_KEY?.trim();
  if (!endpoint || !bucket || !accessKeyId || !secretAccessKey) return null;
  if (!endpoint.startsWith("https://")) return null;
  return {
    endpoint: endpoint.replace(/\/+$/, ""),
    bucket,
    accessKeyId,
    secretAccessKey,
  };
}

type FonctionFetch = typeof fetch;

const REGION_R2 = "auto";
const SERVICE = "s3";

function sha256Hex(donnees: Buffer | string): string {
  return createHash("sha256").update(donnees).digest("hex");
}

function hmac(cle: Buffer | string, donnees: string): Buffer {
  return createHmac("sha256", cle).update(donnees).digest();
}

/** Encode un segment de chemin S3, barre oblique gardée entre segments. */
function encoderCle(cle: string): string {
  return cle
    .split("/")
    .map((segment) =>
      encodeURIComponent(segment).replace(
        /[!'()*]/g,
        (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`,
      ),
    )
    .join("/");
}

export class StockageR2 implements StockageAudio {
  readonly disponible = true;
  private readonly config: ConfigR2;
  private readonly fetchFn: FonctionFetch;

  constructor(config: ConfigR2, fetchFn: FonctionFetch = fetch) {
    this.config = config;
    this.fetchFn = fetchFn;
  }

  private async requete(
    methode: "PUT" | "GET" | "DELETE",
    cle: string,
    options: { corps?: Buffer; mime?: string; plage?: string } = {},
  ): Promise<Response> {
    const url = new URL(
      `${this.config.endpoint}/${this.config.bucket}/${encoderCle(cle)}`,
    );
    const maintenant = new Date();
    const horodatage = maintenant
      .toISOString()
      .replace(/[:-]|\.\d{3}/g, "");
    const jour = horodatage.slice(0, 8);
    const empreinteCorps = sha256Hex(options.corps ?? "");
    const enTetes: Record<string, string> = {
      host: url.host,
      "x-amz-content-sha256": empreinteCorps,
      "x-amz-date": horodatage,
    };
    if (options.mime) enTetes["content-type"] = options.mime;
    if (options.plage) enTetes["range"] = options.plage;
    const nomsSignes = Object.keys(enTetes).sort();
    const enTetesCanoniques = nomsSignes
      .map((nom) => `${nom}:${enTetes[nom].trim()}\n`)
      .join("");
    const requeteCanonique = [
      methode,
      url.pathname,
      "",
      enTetesCanoniques,
      nomsSignes.join(";"),
      empreinteCorps,
    ].join("\n");
    const portee = `${jour}/${REGION_R2}/${SERVICE}/aws4_request`;
    const aSigner = [
      "AWS4-HMAC-SHA256",
      horodatage,
      portee,
      sha256Hex(requeteCanonique),
    ].join("\n");
    const cleSignature = hmac(
      hmac(
        hmac(hmac(`AWS4${this.config.secretAccessKey}`, jour), REGION_R2),
        SERVICE,
      ),
      "aws4_request",
    );
    const signature = createHmac("sha256", cleSignature)
      .update(aSigner)
      .digest("hex");
    enTetes["authorization"] =
      `AWS4-HMAC-SHA256 Credential=${this.config.accessKeyId}/${portee}, ` +
      `SignedHeaders=${nomsSignes.join(";")}, Signature=${signature}`;
    // L'en-tête host est posé par fetch lui-même.
    const { host: _host, ...enTetesEnvoyes } = enTetes;
    try {
      return await this.fetchFn(url, {
        method: methode,
        headers: enTetesEnvoyes,
        body: options.corps ? new Uint8Array(options.corps) : undefined,
      });
    } catch {
      throw new ErreurStockageAudio(
        "Le stockage audio R2 est injoignable. Réessayez plus tard.",
      );
    }
  }

  async deposer(cle: string, octets: Buffer, mime: string): Promise<void> {
    const reponse = await this.requete("PUT", cle, { corps: octets, mime });
    if (!reponse.ok) {
      throw new ErreurStockageAudio(
        `Le dépôt du fichier audio a échoué (R2 ${reponse.status}). ` +
          "Rien n'a été publié.",
      );
    }
  }

  async supprimer(cle: string): Promise<void> {
    const reponse = await this.requete("DELETE", cle);
    // 404 : l'objet n'existe déjà plus, la suppression est acquise.
    if (!reponse.ok && reponse.status !== 404) {
      throw new ErreurStockageAudio(
        `La suppression du fichier audio a échoué (R2 ${reponse.status}). ` +
          "L'enseignement est gardé.",
      );
    }
  }

  async lire(cle: string, plage?: string): Promise<ReponseStockage> {
    const reponse = await this.requete("GET", cle, { plage });
    const enTetes: Record<string, string> = {};
    for (const nom of [
      "content-type",
      "content-length",
      "content-range",
      "accept-ranges",
      "etag",
    ]) {
      const valeur = reponse.headers.get(nom);
      if (valeur) enTetes[nom] = valeur;
    }
    return { statut: reponse.status, enTetes, corps: reponse.body };
  }
}

/** Stockage absent : chaque opération échoue honnêtement. */
export class StockageAudioIndisponible implements StockageAudio {
  readonly disponible = false;
  private erreur(): ErreurStockageAudio {
    return new ErreurStockageAudio(
      "Le stockage audio R2 n'est pas encore configuré sur le serveur. " +
        "La publication audio est fermée pour le moment.",
      503,
    );
  }
  async deposer(): Promise<void> {
    throw this.erreur();
  }
  async supprimer(): Promise<void> {
    throw this.erreur();
  }
  async lire(): Promise<ReponseStockage> {
    throw this.erreur();
  }
}

/** Stockage selon l'environnement : R2 si configuré, sinon fermé. */
export function stockageAudioDepuisEnv(
  env: Record<string, string | undefined> = process.env,
): StockageAudio {
  const config = configR2DepuisEnv(env);
  return config ? new StockageR2(config) : new StockageAudioIndisponible();
}
