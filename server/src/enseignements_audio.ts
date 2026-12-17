// Enseignements audio (lot 9, 13 décembre 2026) : règles pures,
// sans accès base ni réseau, testables sans PostgreSQL.
//
// L'église publie un enseignement audio : titre, orateur, date,
// durée. Le fichier va dans Cloudflare R2, la base garde les
// métadonnées (migration 065). Aucun audio inventé : seuls les
// fichiers déposés par l'église existent.
//
// Compression : aucun transcodeur côté client ni serveur. La
// limite tient lieu de compression : 50 Mo maximum, formats
// MP3, M4A, OGG et WAV. Un MP3 voix à 64 kbit/s mono fait
// environ 28 Mo pour une heure, donc une prédication d'une heure
// tient largement. Le type réel est vérifié dans les octets,
// jamais d'après le nom ou l'en-tête envoyé.

/** Taille maximale d'un enseignement audio : 50 Mo. */
export const TAILLE_MAX_ENSEIGNEMENT_AUDIO_OCTETS = 50 * 1024 * 1024;

/** Corps JSON maximal à la publication, base64 comprise. */
export const LIMITE_CORPS_PUBLICATION_AUDIO_OCTETS = 72 * 1024 * 1024;

/** Espace de base : 2 Go en pool partagé, église mère et toutes
 * ses annexes. Soit environ 70 heures de MP3 voix. */
export const ESPACE_BASE_OCTETS = 2 * 1024 * 1024 * 1024;

/** Alias historique du lot 9 avant le modèle packs. */
export const QUOTA_AUDIO_DEFAUT_OCTETS = ESPACE_BASE_OCTETS;

/** Packs d'espace supplémentaires, en Go, portés par la mère. */
export const TAILLES_PACKS_GO = Object.freeze([5, 10, 25] as const);

export type TaillePackGo = (typeof TAILLES_PACKS_GO)[number];

export function taillePackValide(taille: unknown): taille is TaillePackGo {
  return (
    typeof taille === "number" &&
    (TAILLES_PACKS_GO as readonly number[]).includes(taille)
  );
}

export const OCTETS_PAR_GO = 1024 * 1024 * 1024;

/** Seuil d'alerte de la jauge, 80 pour cent du pool. */
export const SEUIL_ALERTE_ESPACE = 0.8;

export const MIMES_ENSEIGNEMENT_AUDIO = Object.freeze([
  "audio/mpeg",
  "audio/mp4",
  "audio/x-m4a",
  "audio/ogg",
  "audio/wav",
] as const);

export type MimeEnseignementAudio = (typeof MIMES_ENSEIGNEMENT_AUDIO)[number];

/** États de modération d'un enseignement audio. */
export const STATUTS_ENSEIGNEMENT_AUDIO = Object.freeze([
  "en_attente",
  "publie",
  "retire",
] as const);

export type StatutEnseignementAudio =
  (typeof STATUTS_ENSEIGNEMENT_AUDIO)[number];

export function statutEnseignementValide(
  statut: unknown,
): statut is StatutEnseignementAudio {
  return (
    typeof statut === "string" &&
    (STATUTS_ENSEIGNEMENT_AUDIO as readonly string[]).includes(statut)
  );
}

/**
 * Type audio réel depuis la signature des octets. Null quand la
 * signature n'est aucun format accepté.
 */
export function mimeAudioDepuisOctets(
  octets: Uint8Array,
): MimeEnseignementAudio | null {
  if (octets.length < 12) return null;
  const texte = (debut: number, fin: number) =>
    String.fromCharCode(...octets.subarray(debut, fin));
  // MP3 : étiquette ID3 ou trame MPEG audio.
  if (texte(0, 3) === "ID3") return "audio/mpeg";
  if (octets[0] === 0xff && (octets[1] & 0xe0) === 0xe0) return "audio/mpeg";
  // M4A et MP4 audio : boîte ftyp avec marque M4A ou mp4.
  if (texte(4, 8) === "ftyp") {
    const marque = texte(8, 12);
    if (marque.startsWith("M4A") || marque.startsWith("M4B")) {
      return "audio/x-m4a";
    }
    if (marque.startsWith("mp4") || marque.startsWith("isom")) {
      return "audio/mp4";
    }
    return null;
  }
  // OGG : capture OggS.
  if (texte(0, 4) === "OggS") return "audio/ogg";
  // WAV : RIFF....WAVE.
  if (texte(0, 4) === "RIFF" && texte(8, 12) === "WAVE") return "audio/wav";
  return null;
}

export interface AudioDecode {
  octets: Buffer;
  mime: MimeEnseignementAudio;
}

/**
 * Décode et valide l'audio base64 envoyé à la publication.
 * Retourne le message d'erreur en français, ou l'audio validé.
 */
export function decoderEnseignementAudio(
  base64: unknown,
): { erreur: string } | AudioDecode {
  if (typeof base64 !== "string" || base64.length === 0) {
    return { erreur: "Le fichier audio est requis." };
  }
  let octets: Buffer;
  try {
    octets = Buffer.from(base64, "base64");
  } catch {
    return { erreur: "Le fichier audio est illisible." };
  }
  if (octets.length === 0) {
    return { erreur: "Le fichier audio est vide." };
  }
  if (octets.length > TAILLE_MAX_ENSEIGNEMENT_AUDIO_OCTETS) {
    return {
      erreur:
        "Fichier trop lourd. 50 Mo maximum. " +
        "Un MP3 voix à 64 kbit/s mono suffit pour un enseignement.",
    };
  }
  const mime = mimeAudioDepuisOctets(octets);
  if (mime === null) {
    return {
      erreur: "Format non accepté. Formats acceptés : MP3, M4A, OGG, WAV.",
    };
  }
  return { octets, mime };
}

/** Extension de fichier pour un type audio validé. */
export function extensionPourMime(mime: MimeEnseignementAudio): string {
  switch (mime) {
    case "audio/mpeg":
      return "mp3";
    case "audio/mp4":
    case "audio/x-m4a":
      return "m4a";
    case "audio/ogg":
      return "ogg";
    case "audio/wav":
      return "wav";
  }
}

/**
 * Clé de stockage R2 d'un enseignement. Préfixe par église pour
 * isoler les fichiers, identifiant unique, extension du format
 * réel. Aucun nom d'origine dans la clé.
 */
export function cleStockageEnseignement(
  churchId: string,
  id: string,
  mime: MimeEnseignementAudio,
): string {
  return `enseignements-audio/${churchId}/${id}.${extensionPourMime(mime)}`;
}

export interface EtatQuotaAudio {
  utiliseOctets: number;
  quotaOctets: number;
  restantOctets: number;
}

/** État du quota d'une église, restant jamais négatif. */
export function etatQuotaAudio(
  utiliseOctets: number,
  quotaOctets: number,
): EtatQuotaAudio {
  const utilise = Math.max(0, Math.floor(utiliseOctets));
  const quota = Math.max(0, Math.floor(quotaOctets));
  return {
    utiliseOctets: utilise,
    quotaOctets: quota,
    restantOctets: Math.max(0, quota - utilise),
  };
}

/**
 * Vrai quand un fichier de cette taille tient dans le quota.
 * Le dépassement est refusé avant tout dépôt, jamais après.
 */
export function tientDansQuota(
  utiliseOctets: number,
  quotaOctets: number,
  tailleFichierOctets: number,
): boolean {
  return utiliseOctets + tailleFichierOctets <= quotaOctets;
}

/**
 * Statut à la publication. L'admin de l'église publie directement.
 * Le responsable de culte dépose en attente, l'admin approuve.
 * C'est la modération du lot.
 */
export function statutPublicationAudio(role: string): StatutEnseignementAudio {
  return role === "admin_eglise" ? "publie" : "en_attente";
}

/** Les membres ne voient que les enseignements publiés. */
export function visiblePourRole(
  statut: StatutEnseignementAudio,
  role: string,
): boolean {
  if (statut === "publie") return true;
  return role === "admin_eglise" || role === "responsable_culte";
}

/**
 * Quota du pool : base 2 Go plus les packs actifs de la mère.
 * Les tailles invalides sont ignorées, jamais comptées.
 */
export function quotaPoolOctets(taillesPacksActifsGo: number[], baseOctets: number = ESPACE_BASE_OCTETS): number {
  const packs = taillesPacksActifsGo
    .filter((taille) => taillePackValide(taille))
    .reduce((somme, taille) => somme + taille * OCTETS_PAR_GO, 0);
  return Math.max(0, baseOctets) + packs;
}

/** Part utilisée du pool, entre 0 et 1. */
export function partUtiliseePool(
  utiliseOctets: number,
  quotaOctets: number,
): number {
  if (quotaOctets <= 0) return 0;
  return Math.min(1, Math.max(0, utiliseOctets / quotaOctets));
}

/** Alerte jauge à partir de 80 pour cent du pool utilisé. */
export function alerteEspace80(
  utiliseOctets: number,
  quotaOctets: number,
): boolean {
  return partUtiliseePool(utiliseOctets, quotaOctets) >= SEUIL_ALERTE_ESPACE;
}

/**
 * Vrai quand un fichier tient dans le pool partagé ET dans la
 * limite optionnelle de l'église qui publie. Limite null, aucune
 * limite propre, seul le pool compte.
 */
export function tientDansPoolEtLimite(options: {
  utilisePoolOctets: number;
  quotaPoolOctets: number;
  utiliseEgliseOctets: number;
  limiteEgliseOctets: number | null;
  tailleFichierOctets: number;
  reserveInutiliseeAutresOctets?: number;
}): boolean {
  if (
    options.utilisePoolOctets + options.tailleFichierOctets >
    options.quotaPoolOctets -
      Math.max(0, options.reserveInutiliseeAutresOctets ?? 0)
  ) {
    return false;
  }
  if (
    options.limiteEgliseOctets !== null &&
    options.utiliseEgliseOctets + options.tailleFichierOctets >
      options.limiteEgliseOctets
  ) {
    return false;
  }
  return true;
}

/**
 * État du prix d'un pack dans le catalogue. Aucun prix inventé :
 * sans ligne de grille pour le pays et la devise de la mère, le
 * pack est à configurer par la plateforme.
 */
export type EtatPrixPack = "configure" | "a_configurer";

export function etatPrixPack(
  prixMontant: number | null | undefined,
): EtatPrixPack {
  return prixMontant === null || prixMontant === undefined
    ? "a_configurer"
    : "configure";
}

/**
 * Total figé au moment du paiement : montant de la grille fois le
 * taux du jour du paiement, arrondi au centime. Après ce calcul,
 * prix, taux et devise sont copiés sur le pack et ne bougent
 * plus, même si la grille change ensuite.
 */
export function totalFigePaiement(
  montant: number,
  tauxChange: number,
): number {
  return Math.round(montant * tauxChange * 100) / 100;
}

/**
 * Un pack payé ou en attente ne se modifie pas. Changer de taille
 * ou de prix exige un nouveau paiement, donc une nouvelle
 * commande. Seule une commande en attente peut être annulée.
 */
export function changementPackExigeNouveauPaiement(
  statut: string,
): boolean {
  return statut === "actif" || statut === "en_attente_paiement";
}

export function repartitionValide(options:{
 quotaOctets:number;
 limitesOctets:(number|null)[];
 reservesOctets:number[];
}):boolean{
 const limites=options.limitesOctets.filter((v):v is number=>v!==null);
 return limites.reduce((a,b)=>a+b,0)<=options.quotaOctets &&
  options.reservesOctets.reduce((a,b)=>a+Math.max(0,b),0)<=options.quotaOctets;
}
export function alerteExpirationPack(dateExpiration:string|null, aujourdHui=new Date()):boolean{
 if(!dateExpiration)return false;
 const fin=new Date(`${dateExpiration}T23:59:59Z`).getTime();
 const jours=(fin-aujourdHui.getTime())/86400000;
 return jours>=0&&jours<=30;
}
