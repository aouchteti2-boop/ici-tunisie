// LENA : plus de cache hors-ligne. Ce fichier remplace l'ancien service worker,
// vide les anciennes copies de l'app et se désinstalle, pour que chaque mise à jour s'affiche tout de suite.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) await caches.delete(k);
    await self.registration.unregister();
    for (const c of await self.clients.matchAll({ type: 'window' })) c.navigate(c.url);
  })());
});
