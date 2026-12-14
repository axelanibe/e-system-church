// Réinitialisation ponctuelle super admin e-System Church.
// Déposé le 2026-12-14, NON exécuté. Start Command Render inchangé, npm start.
// Usage prévu, une seule fois, sur Render :
//   1. Axel saisit lui-même dans Render, service API, les variables
//      RESET_SUPER_ADMIN_EMAIL et RESET_SUPER_ADMIN_PASSWORD.
//   2. Start Command temporaire : node reset-super-admin-ponctuel.mjs && npm start
//   3. Après succès, retirer les deux variables, restaurer npm start,
//      supprimer le fichier du dépôt.
// Le mot de passe n'est jamais affiché, jamais journalisé, jamais en clair en base.
import pg from "pg";
import argon2 from "argon2";

const email = (process.env.RESET_SUPER_ADMIN_EMAIL ?? "").trim().toLowerCase();
const password = process.env.RESET_SUPER_ADMIN_PASSWORD ?? "";
const EMAIL_AUTORISE = "axelanibe@outlook.fr";

if (email !== EMAIL_AUTORISE) {
  console.error("Refus : e-mail non autorisé pour cette réinitialisation.");
  process.exit(1);
}
if (password.length < 12) {
  console.error("Refus : mot de passe trop court, 12 caractères minimum.");
  process.exit(1);
}
if (!process.env.DATABASE_URL) {
  console.error("Refus : DATABASE_URL absent.");
  process.exit(1);
}

const pool = new pg.Pool({ connectionString: process.env.DATABASE_URL });
const client = await pool.connect();
try {
  await client.query("BEGIN");
  const { rows } = await client.query(
    `SELECT DISTINCT u.id
       FROM users u
       JOIN church_users cu ON cu.user_id = u.id AND cu.role = 'super_admin'
      WHERE lower(u.email) = $1`,
    [email],
  );
  if (rows.length !== 1) {
    await client.query("ROLLBACK");
    console.error(`Refus : ${rows.length} compte(s) super_admin pour cet e-mail, 1 attendu.`);
    process.exit(1);
  }
  const userId = rows[0].id;
  const hash = await argon2.hash(password, { type: argon2.argon2id });
  await client.query(
    `UPDATE users
        SET password_hash = $2, failed_logins = 0, locked_until = NULL,
            token_version = token_version + 1, updated_at = now()
      WHERE id = $1`,
    [userId, hash],
  );
  await client.query(
    `UPDATE refresh_tokens SET used_at = now() WHERE user_id = $1 AND used_at IS NULL`,
    [userId],
  );
  await client.query(
    `UPDATE auth_tokens SET used_at = now()
      WHERE user_id = $1 AND type = 'reinitialisation' AND used_at IS NULL`,
    [userId],
  );
  await client.query("COMMIT");
  console.log("Réinitialisation super admin faite. Sessions invalidées.");
} catch (e) {
  await client.query("ROLLBACK").catch(() => undefined);
  console.error("Échec réinitialisation :", e.message);
  process.exit(1);
} finally {
  client.release();
  await pool.end();
}
