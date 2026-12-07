// Lien d'invitation cliquable : https://<projet>.supabase.co/functions/v1/invitation?code=K7PM3QXA
//
// SMS et WhatsApp n'affichent pas rmth://… comme un lien ; celui-ci, si. Il ne montre aucun
// souvenir : il redirige seulement vers l'app (qui ouvre « Rejoindre une famille » avec le code),
// ou, si l'app n'est pas installée, vers la page de téléchargement.
// Supabase sert le HTML de ses fonctions en texte brut : on répond donc par une redirection.

const PACKAGE = "fr.rmth.raconte_moi_ton_histoire";
const DOWNLOAD = "https://github.com/Snibaw/RMTH/releases/latest";

Deno.serve((req) => {
  const url = new URL(req.url);
  const code = (url.searchParams.get("code") ?? url.pathname.split("/").pop() ?? "")
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "")
    .slice(0, 12);
  const agent = req.headers.get("user-agent") ?? "";
  if (!code || code === "INVITATION") return Response.redirect(DOWNLOAD, 302);
  if (!/android/i.test(agent)) {
    // Ordinateur ou iPhone : l'app n'existe que sur Android, on montre la page de téléchargement.
    return Response.redirect(DOWNLOAD, 302);
  }
  const fallback = encodeURIComponent(DOWNLOAD);
  const intent = `intent://app/rejoindre/${code}#Intent;scheme=rmth;package=${PACKAGE};` +
    `S.browser_fallback_url=${fallback};end`;
  return new Response(null, { status: 302, headers: { Location: intent } });
});
