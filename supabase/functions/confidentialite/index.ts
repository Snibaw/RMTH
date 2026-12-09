// Ancienne adresse de la politique de confidentialité, gardée pour les APK déjà installés :
// https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/confidentialite
// La politique vit maintenant sur le site web : web/confidentialite/index.html (source unique).

const SITE = "https://rmth.pages.dev/confidentialite";

Deno.serve(() =>
  new Response(null, {
    status: 301,
    headers: { location: SITE, "cache-control": "public, max-age=3600" },
  })
);
