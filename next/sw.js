// Offline support for the preview only. This worker lives in /next/, so it never sees the live game's pages,
// and it only ever deletes its own caches.
const CACHE = 'stc-next-2';
const FILES = ['./', 'index.html', 'fredoka.woff2', 'manifest.webmanifest', 'icon-180.png', 'icon-192.png', 'icon-512.png'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k.startsWith('stc-next-') && k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin || !url.href.startsWith(self.registration.scope)) return;
  e.respondWith(e.request.mode === 'navigate' ? page(e.request) : asset(e.request));
});

// The page comes from the network so updates show up, unless it is slow or offline.
async function page(req) {
  const cache = await caches.open(CACHE);
  const fresh = fetch(req).then(r => { if (r.ok) cache.put('./', r.clone()); return r; });
  fresh.catch(() => {});
  const slow = new Promise((_, no) => setTimeout(no, 3000));
  try { return await Promise.race([fresh, slow]); } catch (err) { return (await cache.match('./')) || fresh; }
}

async function asset(req) {
  const cache = await caches.open(CACHE), hit = await cache.match(req, { ignoreSearch: true });
  if (hit) return hit;
  const r = await fetch(req);
  if (r.ok) cache.put(req, r.clone());
  return r;
}
