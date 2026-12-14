// Retire l'écran de chargement quand l'app affiche sa première image.
// (Fichier à part et non script dans la page : la règle de sécurité CSP du site refuse les scripts en ligne.)
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('chargement');
  if (!el) return;
  el.style.opacity = '0';
  setTimeout(function () { el.remove(); }, 450);
});
