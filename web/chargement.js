// Langue de l'écran de chargement : celle choisie dans les Réglages (gardée par l'app dans le
// navigateur), sinon celle du navigateur (français si le navigateur est en français, anglais sinon).
(function () {
  var choice = 'auto';
  try {
    var raw = window.localStorage.getItem('flutter.settings');
    if (raw) {
      var settings = JSON.parse(raw);
      if (typeof settings === 'string') settings = JSON.parse(settings);
      if (settings && settings.language) choice = settings.language;
    }
  } catch (e) {}
  var lang = choice === 'fr' || choice === 'en' ? choice
    : ((navigator.language || 'fr').toLowerCase().indexOf('fr') === 0 ? 'fr' : 'en');
  document.documentElement.lang = lang;
  if (lang === 'en') {
    document.title = 'Remember Me Through History';
    var p = document.querySelector('#chargement p');
    if (p) p.textContent = 'The book is opening…';
  }
})();

// Retire l'écran de chargement quand l'app affiche sa première image.
// (Fichier à part et non script dans la page : la règle de sécurité CSP du site refuse les scripts en ligne.)
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('chargement');
  if (!el) return;
  el.style.opacity = '0';
  setTimeout(function () { el.remove(); }, 450);
});
