// Déménagement vers rmth.snibaw.com, puis lancement de l'app.
// La session (et le livre d'essai sans compte, qu'on ne pourrait pas retrouver autrement) vit dans le navigateur,
// attachée à l'adresse : elle part avec le lecteur, après le « # » (aucun serveur ne la voit).
// (Fichier à part : la règle de sécurité CSP du site refuse les scripts en ligne.)
(function () {
  // https://rmth.snibaw.com est autorisée dans la connexion Google (client OAuth Web). false coupe le renvoi.
  var ACTIF = true;
  var ANCIENNE = 'rmth.pages.dev';
  var NOUVELLE = 'rmth.snibaw.com';

  function lancer() {
    var s = document.createElement('script');
    s.src = 'flutter_bootstrap.js';
    document.body.appendChild(s);
  }

  function emballer(objet) {
    var octets = new TextEncoder().encode(JSON.stringify(objet));
    var bin = '';
    for (var i = 0; i < octets.length; i += 0x8000) bin += String.fromCharCode.apply(null, octets.subarray(i, i + 0x8000));
    return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }

  function deballer(b64) {
    var bin = atob(b64.replace(/-/g, '+').replace(/_/g, '/'));
    return JSON.parse(new TextDecoder().decode(Uint8Array.from(bin, function (c) { return c.charCodeAt(0); })));
  }

  // Nouvelle adresse : on range ce qui arrive de l'ancienne, une seule fois et jamais par-dessus une session ouverte.
  function recevoir() {
    var colis = location.hash.match(/^#demenagement=([\w-]+)$/);
    if (location.hostname !== NOUVELLE || !colis) return;
    history.replaceState(null, '', location.pathname + location.search);
    // Seule l'ancienne adresse peut apporter une session : un lien fabriqué ailleurs est ignoré.
    if (document.referrer.indexOf('https://' + ANCIENNE + '/') !== 0) return;
    if (localStorage.getItem('demenagement_recu')) return;
    var session = Object.keys(localStorage).some(function (cle) { return cle.indexOf('auth-token') >= 0; });
    if (!session) {
      var recu = deballer(colis[1]);
      Object.keys(recu).forEach(function (cle) { localStorage.setItem(cle, recu[cle]); });
    }
    localStorage.setItem('demenagement_recu', '1');
  }

  // Ancienne adresse, dans un onglet (une icône d'écran d'accueil a son propre stockage sur iPhone : elle reste).
  function partir() {
    if (!ACTIF || location.hostname !== ANCIENNE) return false;
    if (navigator.standalone || matchMedia('(display-mode: standalone), (display-mode: fullscreen)').matches) return false;
    var limite = new AbortController();
    setTimeout(function () { limite.abort(); }, 4000);
    // La nouvelle adresse doit répondre : sinon on reste ici, comme avant.
    fetch('https://' + NOUVELLE + '/version.json', { mode: 'no-cors', cache: 'no-store', signal: limite.signal })
      .then(function () {
        var tout = {};
        Object.keys(localStorage).forEach(function (cle) { tout[cle] = localStorage.getItem(cle); });
        location.replace('https://' + NOUVELLE + location.pathname + location.search + '#demenagement=' + emballer(tout));
      })
      .catch(lancer);
    return true;
  }

  try { recevoir(); } catch (e) {}
  var parti = false;
  try { parti = partir(); } catch (e) {}
  if (!parti) lancer();
})();
