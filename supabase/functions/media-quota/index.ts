// Demande de place supplémentaire pour les photos et voix d'un livre.
//
// POST (depuis l'app, avec le jeton de l'utilisateur) { owner?, incoming? } :
//   si le livre dépasse (ou va dépasser) sa limite, enregistre une demande et envoie un e-mail
//   à ADMIN_EMAIL avec deux liens. Réponse : { status: "ok" | "pending" | "refused", used, limit }.
// GET ?decision=approve|refuse&owner=…&token=… (liens de l'e-mail) :
//   accorde une tranche de plus (media_quota_mb) ou refuse.
//
// Secrets : RESEND_API_KEY, ADMIN_EMAIL (SUPABASE_URL, SUPABASE_ANON_KEY et
// SUPABASE_SERVICE_ROLE_KEY sont fournis par Supabase).
import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const text = (body: string, status = 200) =>
  new Response(body, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });
const mb = (bytes: number) => `${Math.round(bytes / 1048576)} Mo`;
// Le nom vient du profil (écrit par l'utilisateur) : on l'affiche comme du texte, jamais comme du HTML.
const escapeHtml = (value: string) =>
  value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

async function trancheMb(): Promise<number> {
  const { data } = await admin.from("app_config").select("value").eq("key", "media_quota_mb").maybeSingle();
  return Number(data?.value ?? 100) || 100;
}

async function bookName(owner: string): Promise<string> {
  const { data } = await admin.from("profiles").select("firstname, lastname, reader_code").eq("id", owner).maybeSingle();
  if (!data) return owner;
  const name = `${data.firstname ?? ""} ${data.lastname ?? ""}`.trim() || "Sans nom";
  return `${name} (code ${data.reader_code})`;
}

async function sendMail(subject: string, html: string): Promise<boolean> {
  const key = Deno.env.get("RESEND_API_KEY");
  const to = Deno.env.get("ADMIN_EMAIL");
  if (!key || !to) {
    console.warn("RESEND_API_KEY ou ADMIN_EMAIL manquant : e-mail non envoyé");
    return false;
  }
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from: "Raconte Moi Ton Histoire <onboarding@resend.dev>", to: [to], subject, html }),
  });
  if (!res.ok) console.error("Resend", res.status, await res.text());
  return res.ok;
}

async function request(req: Request): Promise<Response> {
  const auth = req.headers.get("Authorization") ?? "";
  const user = createClient(url, anonKey, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const body = await req.json().catch(() => ({}));
  const { data: me } = await user.auth.getUser(auth.replace(/^Bearer\s+/i, ""));
  if (!me?.user) return json({ error: "Connexion requise" }, 401);
  const owner: string = body.owner || me.user.id;
  const incoming = Math.max(0, Math.min(Number(body.incoming) || 0, 200 * 1048576));

  // Vérifie aussi que l'utilisateur peut écrire dans ce livre.
  const { data: space, error } = await user.rpc("media_space", { p_owner: owner });
  if (error) return json({ error: error.message }, 403);
  const { used, limit, status } = space as { used: number; limit: number; status: string };
  if (used + incoming <= limit) return json({ status: "ok", used, limit });
  if (status === "pending" || status === "refused") return json({ status, used, limit });

  const token = crypto.randomUUID();
  const { error: upsertError } = await admin.from("media_quotas").upsert({
    owner_id: owner,
    status: "pending",
    token,
    used_bytes_at_request: used,
    requested_at: new Date().toISOString(),
    decided_at: null,
  });
  if (upsertError) return json({ error: upsertError.message }, 500);

  const tranche = await trancheMb();
  const link = (decision: string) =>
    `${url}/functions/v1/media-quota?decision=${decision}&owner=${owner}&token=${token}`;
  const rawName = await bookName(owner);
  const name = escapeHtml(rawName);
  await sendMail(
    `Raconte Moi Ton Histoire : ${rawName} demande plus de place pour ses photos`,
    `<p>Le livre de <b>${name}</b> utilise ${mb(used)} sur ${mb(limit)} autorisés` +
      (incoming ? ` et voudrait ajouter ${mb(incoming)}.` : ".") + `</p>` +
      `<p><a href="${link("approve")}">Accepter (+${tranche} Mo)</a> &nbsp;·&nbsp; ` +
      `<a href="${link("refuse")}">Refuser</a></p>` +
      `<p>Même après un refus, le lien Accepter de cet e-mail reste valable.</p>`,
  );
  return json({ status: "pending", used, limit });
}

async function decide(params: URLSearchParams): Promise<Response> {
  const decision = params.get("decision");
  const owner = params.get("owner") ?? "";
  const token = params.get("token") ?? "";
  if (!["approve", "refuse"].includes(decision ?? "") || !owner || !token) return text("Lien incomplet.", 400);
  const { data: row } = await admin.from("media_quotas").select("*").eq("owner_id", owner).maybeSingle();
  if (!row || row.token !== token) return text("Ce lien n'est plus valable (demande déjà acceptée ?).", 404);
  const name = await bookName(owner);
  const now = new Date().toISOString();
  if (decision === "approve") {
    const tranche = await trancheMb();
    await admin.from("media_quotas")
      .update({ status: "approved", extra_mb: row.extra_mb + tranche, token: null, decided_at: now })
      .eq("owner_id", owner);
    return text(`C'est fait : ${name} peut ajouter ${tranche} Mo de photos et de voix en plus.`);
  }
  await admin.from("media_quotas").update({ status: "refused", decided_at: now }).eq("owner_id", owner);
  return text(`Refusé : ${name} ne peut plus ajouter de photos ni de voix. Le lien Accepter de l'e-mail reste valable si tu changes d'avis.`);
}

Deno.serve(async (req) => {
  try {
    if (req.method === "GET") return await decide(new URL(req.url).searchParams);
    if (req.method === "POST") return await request(req);
    return text("Méthode non prise en charge.", 405);
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});
