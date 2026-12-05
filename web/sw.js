// Sandali service worker: offline support + notification clicks.
//
// Strategy:
//  * Navigations (index.html): network first, fall back to cache when offline,
//    so new deployments show up on the next visit.
//  * Everything else (JS, wasm, fonts, icons, sounds, CanvasKit): stale-while-
//    revalidate. After the first visit the whole app loads with no internet.
const CACHE = 'sandali-v1';
const CORE = ['./', 'index.html', 'manifest.json', 'favicon.png', 'icons/Icon-192.png', 'timer_worker.js'];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((c) => c.addAll(CORE)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

function cacheable(req) {
  if (req.method !== 'GET') return false;
  const url = new URL(req.url);
  // Same-origin files plus the CanvasKit CDN (if the build uses it).
  return url.origin === self.location.origin || url.hostname === 'www.gstatic.com';
}

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (!cacheable(req)) return;

  if (req.mode === 'navigate') {
    event.respondWith(
      fetch(req)
        .then((res) => {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put('index.html', copy));
          return res;
        })
        .catch(() => caches.match('index.html').then((r) => r || caches.match('./'))),
    );
    return;
  }

  event.respondWith(
    caches.open(CACHE).then(async (cache) => {
      const cached = await cache.match(req);
      const network = fetch(req)
        .then((res) => {
          if (res && (res.ok || res.type === 'opaque')) cache.put(req, res.clone());
          return res;
        })
        .catch(() => cached);
      return cached || network;
    }),
  );
});

// Clicking a Sandali notification focuses the open tab (or opens one).
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if ('focus' in c) return c.focus();
      }
      return self.clients.openWindow('./');
    }),
  );
});
