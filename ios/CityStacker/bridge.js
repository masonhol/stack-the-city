// Runs before the game. It gives the page the browser features it already looks for, backed by the iPhone's own,
// so the game in next/ needs no separate version for the app.
function (saved) {
  const app = msg => window.webkit.messageHandlers.app.postMessage(msg);
  const give = (obj, name, value) => Object.defineProperty(obj, name, { value, configurable: true });
  window.CITY_APP = true;

  /* ---------- saves: every change to localStorage is copied to a file in the app ---------- */
  const { setItem, removeItem } = Storage.prototype;
  // The file wins at launch. After a reload within the same launch, localStorage is already the newer one.
  if (!sessionStorage.getItem('app.started')) {
    for (const key in saved) setItem.call(localStorage, key, saved[key]);
    setItem.call(sessionStorage, 'app.started', '1');
  }
  Storage.prototype.setItem = function (key, value) {
    setItem.call(this, key, value);
    if (this === localStorage) app({ do: 'save', key: String(key), value: String(value) }).catch(() => {});
  };
  Storage.prototype.removeItem = function (key) {
    removeItem.call(this, key);
    if (this === localStorage) app({ do: 'save', key: String(key), value: null }).catch(() => {});
  };

  /* ---------- vibration, copy and share ---------- */
  give(navigator, 'standalone', true);
  give(navigator, 'vibrate', p => { app({ do: 'buzz', pattern: [].concat(p) }).catch(() => {}); return true; });
  give(navigator, 'clipboard', { writeText: text => app({ do: 'copy', text: String(text) }) });
  give(navigator, 'canShare', () => true);
  give(navigator, 'share', async ({ text, url, files }) => {
    const image = files && files[0] && await new Promise((ok, no) => {
      const r = new FileReader();
      r.onload = () => ok(r.result.split(',')[1]);
      r.onerror = () => no(r.error);
      r.readAsDataURL(files[0]);
    });
    const done = await app({ do: 'share', text: text || '', url: url || '', image: image || '' });
    if (!done) throw new DOMException('Share cancelled', 'AbortError');
  });
}
