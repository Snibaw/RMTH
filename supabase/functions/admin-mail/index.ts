// Alertes de l'administrateur par e-mail (en plus des notifications sur le téléphone).
// Appelée uniquement par la base (fonction SQL mail_admin), avec le secret partagé MAIL_HOOK_SECRET.
// Envoi par Gmail (SMTP, port 465 : Supabase bloque les ports 25 et 587) depuis l'adresse de l'app,
// avec un mot de passe d'application Google.
//
// Secrets de la fonction (posés par le workflow supabase-deploy, script configure_mail.py) :
//   GMAIL_SMTP_USER : adresse Gmail qui envoie (snibawdev@gmail.com) ;
//   GMAIL_APP_PASSWORD : mot de passe d'application de cette adresse ;
//   ADMIN_ALERT_TO : adresse qui reçoit les alertes (la même : snibawdev@gmail.com) ;
//   MAIL_HOOK_SECRET : secret partagé avec la base.

import nodemailer from "npm:nodemailer@6.9.16";

// Comparaison en temps constant (ne révèle pas, par la durée, combien de caractères sont justes).
function sameSecret(given: string | null, expected: string): boolean {
  const a = new TextEncoder().encode(given ?? "");
  const b = new TextEncoder().encode(expected);
  let diff = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) diff |= (a[i] ?? 0) ^ b[i];
  return diff === 0;
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("MAIL_HOOK_SECRET");
  if (req.method !== "POST" || !secret || !sameSecret(req.headers.get("x-mail-secret"), secret)) {
    return new Response("Refusé", { status: 403 });
  }
  let subject = "";
  let text = "";
  try {
    const body = await req.json();
    subject = String(body?.subject ?? "").replace(/[\r\n]+/g, " ").slice(0, 200);
    text = String(body?.text ?? "").slice(0, 20000);
  } catch {
    return new Response("Requête invalide", { status: 400 });
  }
  if (!subject) return new Response("Sujet manquant", { status: 400 });

  const user = Deno.env.get("GMAIL_SMTP_USER");
  const pass = Deno.env.get("GMAIL_APP_PASSWORD");
  const to = Deno.env.get("ADMIN_ALERT_TO") || user;
  if (!user || !pass || !to) return new Response("Gmail non configuré", { status: 503 });

  const transport = nodemailer.createTransport({
    host: "smtp.gmail.com",
    port: 465,
    secure: true,
    auth: { user, pass },
  });
  try {
    await transport.sendMail({
      from: `"Raconte Moi Ton Histoire" <${user}>`,
      to,
      subject: `[RMTH] ${subject}`,
      text: text + "\n\n--\nAlerte automatique de Raconte Moi Ton Histoire. Détails sur le tableau de bord : https://dash.snibaw.pages.dev",
    });
  } catch (e) {
    // Le détail de l'erreur (sans mot de passe) est renvoyé à la base : lisible dans net._http_response.
    const detail = String(e).replace(pass, "***").slice(0, 500);
    console.error("Envoi Gmail refusé :", detail);
    return new Response("Envoi refusé : " + detail, { status: 502 });
  }
  return new Response("Envoyé");
});
