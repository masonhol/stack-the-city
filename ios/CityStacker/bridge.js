// Runs before the game. It gives the page the browser features it already looks for, backed by the iPhone's own,
// so the game in next/ needs no separate version for the app.
(function () {
  const app = msg => window.webkit.messageHandlers.app.postMessage(msg);
  const give = (obj, name, value) => Object.defineProperty(obj, name, { value, configurable: true });
  window.CITY_APP = true;

  /* ---------- saves: localStorage reads and writes go to the app's own file (SaveStore.swift) ---------- */
  // Asked for on every load, including reloads, so the page never starts from an older save than the file's.
  let saves = null;
  try {
    const ask = new XMLHttpRequest();
    ask.open('GET', 'saves.json', false);
    ask.send();
    saves = new Map(Object.entries(JSON.parse(ask.responseText)));
  } catch (e) { console.error('Could not read the save', e); }
  // Without the save, let the game run but never write over the file with a new city.
  const keep = (key, value) => { if (saves) app({ do: 'save', key, value }).catch(() => {}); };
  const mem = saves || new Map();
  const { getItem, setItem, removeItem } = Storage.prototype;
  Storage.prototype.getItem = function (key) {
    if (this !== localStorage) return getItem.call(this, key);
    return mem.has(String(key)) ? mem.get(String(key)) : null;
  };
  Storage.prototype.setItem = function (key, value) {
    if (this !== localStorage) return setItem.call(this, key, value);
    mem.set(String(key), String(value));
    keep(String(key), String(value));
  };
  Storage.prototype.removeItem = function (key) {
    if (this !== localStorage) return removeItem.call(this, key);
    mem.delete(String(key));
    keep(String(key), null);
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
})();
