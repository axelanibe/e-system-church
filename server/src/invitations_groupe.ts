/** Invitations de groupe, aides pures. */
export const TYPES_GROUPE = ["departement", "famille", "tribu", "cellule"] as const;
export type TypeGroupe = (typeof TYPES_GROUPE)[number];

export const TABLE_GROUPE: Record<TypeGroupe, string> = {
  departement: "departements",
  famille: "familles",
  tribu: "tribus",
  cellule: "cellules",
};

export function typeGroupeValide(v: unknown): v is TypeGroupe {
  return typeof v === "string" && (TYPES_GROUPE as readonly string[]).includes(v);
}

/** Code d'invitation lisible, ESC-G- plus 8 caractères sans ambiguïté. */
export function codeInvitationDepuisOctets(octets: Uint8Array): string {
  const alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
  let code = "";
  for (let i = 0; i < 8; i++) code += alphabet[octets[i % octets.length] % alphabet.length];
  return `ESC-G-${code}`;
}

export function codeInvitationValide(v: unknown): v is string {
  return typeof v === "string" && /^ESC-G-[A-Z0-9]{8}$/.test(v.trim().toUpperCase());
}

export function validerInvitation(corps: Record<string, unknown>): string | null {
  if (!typeGroupeValide(corps.type_groupe)) return "Type de groupe invalide.";
  if (typeof corps.nom_groupe !== "string" || corps.nom_groupe.trim().length < 2 || corps.nom_groupe.length > 120) {
    return "Nom du groupe obligatoire.";
  }
  if (corps.groupe_id != null && typeof corps.groupe_id !== "string") return "Groupe invalide.";
  return null;
}
