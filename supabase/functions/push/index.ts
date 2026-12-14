// Réveille des téléphones par Firebase Cloud Messaging.
// Appelée uniquement par la base (fonction SQL push_wake), avec le secret partagé PUSH_HOOK_SECRET.
// Le message envoyé est VIDE (« il y a du nouveau ») : le téléphone va chercher lui-même ce qui
// s'est passé et affiche la notification. Aucun texte du livre ne passe par Google.
//
// Secrets de la fonction (posés par le workflow supabase-deploy) :
//   FIREBASE_SERVICE_ACCOUNT : le fichier JSON du compte de service Firebase ;
//   PUSH_HOOK_SECRET : secret partagé avec la base.

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

let cached: { token: string; until: number } | null = null;

function b64url(data: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// Jeton d'accès Google (OAuth 2, compte de service), gardé une cinquantaine de minutes.
async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.until > now + 60) return cached.token;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`Jeton Google refusé : ${res.status} ${await res.text()}`);
  const json = await res.json();
  cached = { token: json.access_token, until: now + (json.expires_in ?? 3600) };
  return cached.token;
}

// Téléphone désinstallé ou jeton périmé : on l'oublie.
async function forget(tokens: string[]) {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key || tokens.length === 0) return;
  for (const t of tokens) {
    await fetch(`${url}/rest/v1/push_tokens?token=eq.${encodeURIComponent(t)}`, {
      method: "DELETE",
      headers: { apikey: key, Authorization: `Bearer ${key}` },
    }).catch(() => {});
  }
}

// Comparaison en temps constant (ne révèle pas, par la durée, combien de caractères sont justes).
function sameSecret(given: string | null, expected: string): boolean {
  const a = new TextEncoder().encode(given ?? "");
  const b = new TextEncoder().encode(expected);
  let diff = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) diff |= (a[i] ?? 0) ^ b[i];
  return diff === 0;
}

const BATCH = 25; // envois simultanés au plus

Deno.serve(async (req) => {
  const secret = Deno.env.get("PUSH_HOOK_SECRET");
  if (req.method !== "POST" || !secret || !sameSecret(req.headers.get("x-push-secret"), secret)) {
    return new Response("Refusé", { status: 403 });
  }
  let tokens: string[] = [];
  try {
    const body = await req.json();
    tokens = (Array.isArray(body?.tokens) ? body.tokens : [])
      .filter((t: unknown) => typeof t === "string" && t.length > 0)
      .slice(0, 500);
  } catch {
    return new Response("Requête invalide", { status: 400 });
  }
  if (tokens.length === 0) return new Response("Rien à envoyer");

  const sa = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}") as ServiceAccount;
  if (!sa.project_id) return new Response("Firebase non configuré", { status: 503 });
  const auth = await accessToken(sa);
  const dead: string[] = [];
  let sent = 0;
  const sendOne = async (token: string) => {
    // Google qui freine (429) ou panne passagère (5xx) : jusqu'à 3 essais, de plus en plus espacés.
    for (let attempt = 0; attempt < 3; attempt++) {
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${auth}` },
        body: JSON.stringify({
          message: {
            token,
            data: { type: "reveil" },
            // Priorité haute : le téléphone est réveillé même en veille. Inutile après 1 heure
            // (la vérification horaire aura pris le relais).
            android: { priority: "high", ttl: "3600s" },
          },
        }),
      });
      if (res.ok) {
        sent++;
        return;
      }
      const text = await res.text();
      if (res.status === 404 || text.includes("UNREGISTERED")) {
        dead.push(token);
        return;
      }
      if (res.status === 429 || res.status >= 500) {
        await new Promise((r) => setTimeout(r, 500 * 2 ** attempt));
        continue;
      }
      console.warn("FCM", res.status, text.slice(0, 300));
      return;
    }
    console.warn("FCM : abandon après 3 essais");
  };
  for (let i = 0; i < tokens.length; i += BATCH) {
    await Promise.all(tokens.slice(i, i + BATCH).map((t) => sendOne(t).catch((e) => console.warn("FCM", String(e)))));
  }
  await forget(dead);
  return new Response(JSON.stringify({ sent, forgotten: dead.length }), {
    headers: { "Content-Type": "application/json" },
  });
});
