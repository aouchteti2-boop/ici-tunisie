// Notifications Houmti quand l'application web est fermée (PWA).
// Les valeurs __...__ sont remplies automatiquement par GitHub Actions (Deploy Web) avec les secrets FIREBASE_*.
importScripts('https://www.gstatic.com/firebasejs/10.12.5/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.5/firebase-messaging-compat.js');

const config = {
  apiKey: '__FIREBASE_WEB_API_KEY__',
  appId: '__FIREBASE_WEB_APP_ID__',
  messagingSenderId: '__FIREBASE_SENDER_ID__',
  projectId: '__FIREBASE_PROJECT_ID__',
};

if (config.apiKey && !config.apiKey.startsWith('__')) {
  firebase.initializeApp(config);
  // Le message contient déjà le titre et le texte : le navigateur l'affiche tout seul.
  firebase.messaging();
}
