// L'application a déménagé sur /app/. Ce fichier remplace l'ancien service worker installé à la racine
// et le supprime, pour que la racine affiche bien le site vitrine.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter((k) => k.startsWith('flutter-')).map((k) => caches.delete(k)));
    await self.registration.unregister();
    const all = await self.clients.matchAll({ type: 'window' });
    all.forEach((c) => c.navigate(c.url));
  })());
});
