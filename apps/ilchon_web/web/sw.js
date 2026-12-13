// sw-manifest begin
// sw-manifest end

const cachePrefix = 'ilchon-';
const cacheName = `${cachePrefix}${SW_MANIFEST.version}`;
const assetUrl = path => new URL(path, self.registration.scope).href;
const rootUrl = self.registration.scope;
const indexUrl = assetUrl('index.html');
const shell = new Map(SW_MANIFEST.install.map(file => [assetUrl(file.url), file.urlHashed]));
const mdk = new Set(SW_MANIFEST.mdk.map(file => assetUrl(file.url)));
const fonts = new Set(SW_MANIFEST.fonts.map(assetUrl));

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const urls = [...shell.keys()].map(url => url === indexUrl ? rootUrl : url);
    const existed = await caches.has(cacheName);
    const cache = await caches.open(cacheName);
    try {
      // Pages redirects /index.html to /. Fetch the document at its canonical URL.
      await cache.addAll(urls.map(url => new Request(url, { cache: 'reload', redirect: 'error' })));
      const index = await cache.match(rootUrl);
      await cache.put(indexUrl, index);
      await cache.delete(rootUrl);
    } catch (error) {
      if (!existed) await caches.delete(cacheName);
      throw error;
    }
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names.filter(name => name.startsWith(cachePrefix) && name !== cacheName)
      .map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

async function networkFirst(request, key) {
  try {
    return await fetch(request);
  } catch (error) {
    const offline = await caches.match(key, { cacheName });
    if (offline) return offline;
    throw error;
  }
}

async function cacheFirst(request, expectedMimeTypes = []) {
  const cached = await caches.match(request, { cacheName });
  if (cached) return cached;

  // A prior load with the wrong MIME type can remain in the browser's HTTP cache.
  const keepOnFirstFetch = expectedMimeTypes.length > 0;
  const response = await fetch(request, keepOnFirstFetch ? { cache: 'reload' } : undefined);
  if (keepOnFirstFetch && response.status === 200 && response.type === 'basic' && !response.redirected) {
    const mimeType = response.headers.get('content-type')?.split(';', 1)[0].trim().toLowerCase();
    if (!expectedMimeTypes.includes(mimeType)) return response;
    try {
      const cache = await caches.open(cacheName);
      await cache.put(request, response.clone());
    } catch {
      // The already downloaded asset can run even if browser cache storage is full.
    }
  }
  return response;
}

self.addEventListener('fetch', event => {
  const { request } = event;
  if (request.method !== 'GET' || request.headers.has('Range')) return;
  const url = request.url;
  if (url === rootUrl && request.mode === 'navigate') event.respondWith(networkFirst(request, indexUrl));
  else if (mdk.has(url)) {
    const mimeTypes = url.endsWith('.wasm') ? ['application/wasm'] : ['text/javascript', 'application/javascript'];
    event.respondWith(cacheFirst(request, mimeTypes));
  } else if (fonts.has(url)) event.respondWith(cacheFirst(request, ['font/woff2']));
  else if (shell.has(url)) {
    event.respondWith(shell.get(url) ? cacheFirst(request) : networkFirst(request, url));
  }
});
