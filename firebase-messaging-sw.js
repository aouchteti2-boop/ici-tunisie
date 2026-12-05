// Notifications Houmti quand l'application web est fermée (PWA).
// Les valeurs __...__ sont remplies automatiquement par GitHub Actions (Deploy Web) avec les secrets FIREBASE_*.
// Les scripts Firebase sont copiés sur notre site par la CI (/firebase/…) : pas de dépendance à un site extérieur
// (bloqueurs de pub, réseau). Si la copie manque, on les prend chez Google.
// Tout est protégé : une erreur ici ne doit jamais empêcher l'enregistrement du service worker.
function houmtiLoad(name) {
  try {
    importScripts('/firebase/' + name);
  } catch (e) {
    importScripts('https://www.gstatic.com/firebasejs/10.12.5/' + name);
  }
}

const config = {
  apiKey: 'AIzaSyABA7gW_JSeXZGZzjcua9XaUhkenlmtK08',
  appId: '1:197990185143:web:12e6859dd661c4e7c97532',
  messagingSenderId: '197990185143',
  projectId: 'houmti-d71f3',
};

try {
  houmtiLoad('firebase-app-compat.js');
  houmtiLoad('firebase-messaging-compat.js');
  if (config.apiKey && !config.apiKey.startsWith('__')) {
    firebase.initializeApp(config);
    // Le message contient déjà le titre et le texte : le navigateur l'affiche tout seul.
    firebase.messaging();
  }
} catch (e) {
  console.warn('Lena notifications :', e);
}

// Toucher la notification ouvre (ou ramène) Houmti
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const all = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) {
      if ('focus' in c) return c.focus();
    }
    return clients.openWindow('/app/');
  })());
});
