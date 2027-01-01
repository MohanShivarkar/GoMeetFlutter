/* eslint-disable no-undef */
/**
 * LoveCloud Firebase Cloud Messaging Web Push Service Worker.
 * Handles background push notifications (new matches, new messages, incoming calls)
 * and notification click routing back into the LoveCloud web app.
 */
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyDX-O6BKjk1_b9xfBcIgQluuXdLHBPLwAQ',
  authDomain: 'lovecloud-bc2f8.firebaseapp.com',
  projectId: 'lovecloud-bc2f8',
  storageBucket: 'lovecloud-bc2f8.firebasestorage.app',
  messagingSenderId: '1010945549364',
  appId: '1:1010945549364:web:8d373ec46f0571e78d5661'
});

const messaging = firebase.messaging();

const OFFLINE_CACHE = 'lovecloud-offline-v1';
const OFFLINE_URL = '/app/offline.html';

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(OFFLINE_CACHE).then((cache) => cache.add(OFFLINE_URL).catch(() => {}))
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', (event) => {
  if (event.request.mode !== 'navigate') {
    return;
  }
  event.respondWith(
    fetch(event.request).catch(async () => {
      const cache = await caches.open(OFFLINE_CACHE);
      const offlinePage = await cache.match(OFFLINE_URL);
      return offlinePage || new Response('Offline — please reconnect and reload.', {
        status: 503,
        headers: { 'Content-Type': 'text/plain; charset=utf-8' }
      });
    })
  );
});

messaging.onBackgroundMessage((payload) => {
  const data = (payload && payload.data) || {};
  const notification = (payload && payload.notification) || {};
  const title = notification.title || data.title || 'LoveCloud';
  const body = notification.body || data.body || 'You have a new notification';
  const type = data.type || 'message';

  const options = {
    body: body,
    icon: notification.icon || '/app/icons/Icon-192.png',
    badge: '/app/icons/Icon-192.png',
    tag: 'lovecloud_' + type + '_' + (data.id || 'general'),
    renotify: true,
    requireInteraction: type === 'audio_call' || type === 'video_call',
    data: data
  };

  return self.registration.showNotification(title, options);
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = (event.notification && event.notification.data) || {};

  const params = new URLSearchParams();
  if (data.type) params.set('push_type', String(data.type));
  if (data.id) params.set('push_uid', String(data.id));
  if (data.name) params.set('push_name', String(data.name));
  if (data.propic) params.set('push_pic', String(data.propic));
  const channel = data.channel_id || data.vcId || data.Audio || '';
  if (channel) params.set('push_channel', String(channel));

  const query = params.toString();
  const targetUrl = self.location.origin + '/app/' + (query ? ('?' + query) : '');

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((windowClients) => {
      for (const client of windowClients) {
        if (client.url.startsWith(self.location.origin)) {
          try {
            client.postMessage({
              source: 'lovecloud_push_click',
              data: data
            });
          } catch (_) {}
          if ('focus' in client) {
            return client.focus();
          }
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
      return undefined;
    })
  );
});
