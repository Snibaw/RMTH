# Site web

La même app Flutter, compilée pour le navigateur : https://rmth.pages.dev

- Hébergement : Cloudflare Pages (gratuit), projet `rmth`.
- Mise en ligne : Action « Site web (Cloudflare Pages) » (`.github/workflows/web-site.yml`) à chaque
  fusion sur `main` qui touche l'app ou `web/`. Secrets : `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`.
- Connexion : Google uniquement, avec le bouton officiel de Google (`lib/core/web/google_button_web.dart`).
  L'origine `https://rmth.pages.dev` doit figurer dans le client OAuth **Web** (Google Cloud).
- Différences avec le téléphone : pas de notifications, pas de scan de QR (on tape le code lecteur),
  voix enregistrée en WebM (ou M4A sur Safari), carte de lecteur téléchargée au lieu d'être partagée,
  pas d'écriture hors ligne (le texte d'une page en attente est gardé, pas ses photos ni sa voix).
- Grand écran (900 px et plus, site web seulement) : marque-pages sur le côté gauche (`BookSideTabs`),
  pages à largeur de lecture (`lib/ui/widgets/wide_layout.dart`), double page pour une question.
  Le téléphone et la tablette ne changent pas.
- Politique de confidentialité : `web/confidentialite/index.html` (voir `docs/confidentialite.md`).
