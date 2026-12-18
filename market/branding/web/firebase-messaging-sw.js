// Notifications LENA quand l'app est fermée. Les valeurs __…__ sont remplies par GitHub Actions.
function lenaLoad(name) {
  try { importScripts('/firebase/' + name); } catch (e) { importScripts('https://www.gstatic.com/firebasejs/10.12.5/' + name); }
}
const config = {
  apiKey: '__FIREBASE_WEB_API_KEY__',
  appId: '__FIREBASE_WEB_APP_ID__',
  messagingSenderId: '__FIREBASE_SENDER_ID__',
  projectId: '__FIREBASE_PROJECT_ID__',
};
try {
  lenaLoad('firebase-app-compat.js');
  lenaLoad('firebase-messaging-compat.js');
  if (config.apiKey && !config.apiKey.startsWith('__')) { firebase.initializeApp(config); firebase.messaging(); }
} catch (e) { console.warn('LENA notifications :', e); }
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const link = (event.notification.data && event.notification.data.FCM_MSG && event.notification.data.FCM_MSG.notification && event.notification.data.FCM_MSG.notification.click_action) || '/';
  event.waitUntil((async () => {
    const all = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) { if ('focus' in c) return c.focus(); }
    return clients.openWindow(link);
  })());
});
