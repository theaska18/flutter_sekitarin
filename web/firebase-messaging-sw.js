/* ByDerr web push service worker (Firebase Cloud Messaging). */
importScripts('https://www.gstatic.com/firebasejs/13.5.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.5.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyDND4m5pJJX7PwrrG4T8LRo8slmL-kaQOw',
  authDomain: 'sekitarin-773f7.firebaseapp.com',
  projectId: 'sekitarin-773f7',
  storageBucket: 'sekitarin-773f7.firebasestorage.app',
  messagingSenderId: '747805421377',
  appId: '1:747805421377:web:d7c90eba543ffb5896bbc0',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage(function (payload) {
  const data = payload.data || {};
  const n = payload.notification || {};
  const icon = '/icons/Icon-192.png';
  if (data.call_event === 'incoming') {
    const title = n.title || data.title || 'Panggilan masuk';
    const body = n.body || data.body || data.caller_name || 'ByDerr';
    return self.registration.showNotification(title, {
      body: body,
      icon: icon,
      badge: icon,
      tag: 'call-' + (data.call_id || ''),
      renotify: true,
      requireInteraction: true,
      silent: false,
      data: {
        call_id: data.call_id || '',
        kind: data.kind || 'voice',
        ring_token: data.ring_token || '',
        url: '/',
      },
      actions: [
        { action: 'accept', title: 'Terima' },
        { action: 'decline', title: 'Tolak' },
      ],
    });
  }
  if (data.call_event === 'cancel') {
    return self.registration.getNotifications({ tag: 'call-' + (data.call_id || '') })
      .then(function (list) { list.forEach(function (item) { item.close(); }); });
  }
  const title = n.title || data.title || 'ByDerr';
  const body = n.body || data.body || '';
  const kind = String(data.kind || '');
  const isOrder = kind.indexOf('order') !== -1 || kind.indexOf('offer') !== -1;
  return self.registration.showNotification(title, {
    body: body,
    icon: icon,
    badge: icon,
    requireInteraction: isOrder,
    tag: data.chat_id ? 'chat-' + data.chat_id : (data.order_id ? 'order-' + data.order_id : (data.job_id ? 'order-' + data.job_id : undefined)),
    data: { url: '/', order_id: data.order_id || data.job_id || '' },
  });
});

self.addEventListener('notificationclick', function (event) {
  const notification = event.notification;
  notification.close();
  const data = notification.data || {};
  const action = event.action || '';
  let url = data.url || '/';
  if (data.call_id) {
    if (action === 'accept') {
      url = '/?call_action=accept&call_id=' + encodeURIComponent(data.call_id);
    } else if (action === 'decline') {
      url = '/?call_action=decline&call_id=' + encodeURIComponent(data.call_id);
    }
  }
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      for (let i = 0; i < list.length; i++) {
        const client = list[i];
        if ('focus' in client) {
          return client.focus().then(function () {
            if ('navigate' in client) {
              return client.navigate(url);
            }
            return clients.openWindow(url);
          });
        }
      }
      return clients.openWindow(url);
    })
  );
});
