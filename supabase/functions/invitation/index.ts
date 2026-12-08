// Lien d'invitation cliquable : https://<projet>.supabase.co/functions/v1/invitation?code=K7PM3QXA
//
// Les messageries n'affichent pas rmth://… comme un lien ; celui-ci, si. Il ne montre aucun
// souvenir : il redirige seulement vers l'app (qui ouvre « Rejoindre une famille » avec le code),
// ou, si l'app n'est pas installée, affiche un petit mot qui explique comment l'obtenir.
// Supabase sert le HTML de ses fonctions en texte brut : on répond donc par une redirection.

const PACKAGE = "fr.rmth.raconte_moi_ton_histoire";
const SELF = "https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/invitation";

// Sans l'app, il n'y a rien à télécharger ici : l'APK circule dans le groupe de la famille
// (le dépôt GitHub est privé, son lien donnait une erreur 404). On affiche donc un petit mot
// en texte simple, le seul format que Supabase laisse afficher tel quel.
function withoutApp(code: string): Response {
  const lines = [
    "Raconte Moi Ton Histoire",
    "",
    "Tu as été invité(e) à rejoindre un livre de famille.",
    "",
    "Pour l'ouvrir, il faut l'application (Android).",
    "Demande-la à la personne qui t'a envoyé ce lien, installe-la,",
    "puis touche de nouveau le lien.",
  ];
  if (code) lines.push("", `Ton code pour rejoindre la famille : ${code}`);
  return new Response(lines.join("\n") + "\n", {
    status: 200,
    headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" },
  });
}

Deno.serve((req) => {
  const url = new URL(req.url);
  const code = (url.searchParams.get("code") ?? url.pathname.split("/").pop() ?? "")
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "")
    .slice(0, 12);
  const agent = req.headers.get("user-agent") ?? "";
  const valid = code && code !== "INVITATION";
  if (!valid || url.searchParams.has("sans_app") || !/android/i.test(agent)) {
    // Ordinateur, iPhone, ou téléphone Android sans l'app : le petit mot.
    return withoutApp(valid ? code : "");
  }
  const fallback = encodeURIComponent(`${SELF}?code=${code}&sans_app=1`);
  const intent = `intent://app/rejoindre/${code}#Intent;scheme=rmth;package=${PACKAGE};` +
    `S.browser_fallback_url=${fallback};end`;
  return new Response(null, { status: 302, headers: { Location: intent } });
});
