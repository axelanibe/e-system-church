// Mailer Brevo HTTPS prioritaire, repli SMTP sur refus net.
// En-tête logo pro vérifié sur Brevo et repli SMTP.
// Aucun réseau réel : fetch Brevo et transport SMTP injectés.
import assert from "node:assert/strict";

process.env.BREVO_API_KEY = "cle-test-fictive";
delete process.env.SMTP_HOST;
delete process.env.SMTP_USER;
delete process.env.SMTP_PASS;
delete process.env.SMTP_FROM;
process.env.APP_URL = "https://exemple.test/";

const {
  sendMail,
  mailEnabled,
  envoiCourrielDisponible,
  resetLink,
  setFetchBrevoPourTests,
  setTransportCourrielPourTests,
} = await import("./dist/mailer.js");

let ok = 0;
function verifier(nom, condition) {
  assert.ok(condition, nom);
  ok++;
  console.log("ok -", nom);
}

verifier("Brevo seul suffit, mailEnabled", mailEnabled() === true);
verifier("Brevo seul suffit, envoi disponible", envoiCourrielDisponible() === true);
verifier(
  "lien réinitialisation APP_URL sans SMTP",
  resetLink("jeton-test") === "https://exemple.test/reinitialiser?token=jeton-test",
);

// 1. Succès Brevo : charge exacte, expéditeur, Reply-To, pièce jointe.
let appel = null;
setFetchBrevoPourTests(async (url, init) => {
  appel = { url, init };
  return new Response(JSON.stringify({ messageId: "test" }), { status: 201 });
});
const pdf = Buffer.from("%PDF-fictif");
const envoye = await sendMail(
  "membre@exemple.ci",
  "Rapport test",
  "Texte",
  [{ filename: "rapport.pdf", content: pdf, contentType: "application/pdf" }],
  { html: "<p>Texte</p>" },
);
verifier("envoi Brevo réussi", envoye === true);
verifier("URL Brevo HTTPS", appel.url === "https://api.brevo.com/v3/smtp/email");
verifier("en-tête api-key présent", appel.init.headers["api-key"] === "cle-test-fictive");
const charge = JSON.parse(appel.init.body);
verifier(
  "expéditeur e-System Church support@",
  charge.sender.name === "e-System Church" &&
    charge.sender.email === "support@connexionprophetique.com",
);
verifier(
  "Reply-To alias e-system@",
  charge.replyTo.email === "e-system@connexionprophetique.com",
);
verifier("destinataire exact", charge.to[0].email === "membre@exemple.ci");
verifier("texte inchangé", charge.textContent === "Texte");
verifier(
  "HTML logo pro en-tête, corps gardé",
  charge.htmlContent.includes(
    'src="https://exemple.test/icons/Icon-192.png?v=logo-pro"',
  ) &&
    charge.htmlContent.includes('alt="e-System Church"') &&
    charge.htmlContent.includes("background:#FFFFFF") &&
    charge.htmlContent.includes("<p>Texte</p>"),
);
verifier(
  "pièce jointe base64",
  charge.attachment[0].name === "rapport.pdf" &&
    charge.attachment[0].content === pdf.toString("base64"),
);

// 2. Refus net Brevo (HTTP 400) : repli SMTP injecté.
let smtpRecu = null;
setTransportCourrielPourTests({
  sendMail: async (mail) => {
    smtpRecu = mail;
    return {};
  },
});
setFetchBrevoPourTests(async () =>
  new Response(JSON.stringify({ code: "invalid_parameter", message: "x" }), {
    status: 400,
  }),
);
const journaux = [];
const erreurOrigine = console.error;
console.error = (...args) => journaux.push(args.join(" "));
let repli;
try {
  repli = await sendMail("membre@exemple.ci", "Sujet", "Texte");
} finally {
  console.error = erreurOrigine;
}
verifier("refus Brevo, repli SMTP réussi", repli === true && smtpRecu !== null);
verifier(
  "repli SMTP HTML logo généré depuis texte",
  smtpRecu.text === "Texte" &&
    smtpRecu.html.includes("/icons/Icon-192.png?v=logo-pro") &&
    smtpRecu.html.includes(">Texte</p>"),
);
verifier(
  "repli SMTP Reply-To alias",
  smtpRecu.replyTo === "e-system@connexionprophetique.com",
);
verifier(
  "journal sans secret ni destinataire",
  journaux.every(
    (l) => !l.includes("cle-test-fictive") && !l.includes("membre@exemple.ci"),
  ),
);
verifier("journal statut et code Brevo", journaux.some((l) => l.includes("400")));

// 3. Erreur réseau Brevo : incertain, aucun repli, faux.
smtpRecu = null;
setFetchBrevoPourTests(async () => {
  throw new Error("réseau coupé");
});
console.error = () => {};
let incertain;
try {
  incertain = await sendMail("membre@exemple.ci", "Sujet", "Texte");
} finally {
  console.error = erreurOrigine;
}
verifier("erreur réseau, faux sans doublon SMTP", incertain === false && smtpRecu === null);

// 4. Sans Brevo ni SMTP : faux.
setFetchBrevoPourTests(null);
setTransportCourrielPourTests(null);
delete process.env.BREVO_API_KEY;
verifier("sans configuration, mailEnabled faux", mailEnabled() === false);
verifier(
  "sans configuration, envoi faux",
  (await sendMail("membre@exemple.ci", "Sujet", "Texte")) === false,
);

console.log(`\nMailer Brevo : ${ok} vérifications OK.`);
