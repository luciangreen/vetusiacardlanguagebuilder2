// The engine in the page: pl2detlog (LucianOS's /lib/pl2detlog.js, or lib/pl2detlog.js beside this
// app) with VCLB2's Prolog files, fetched from this app's folder. Goals are compiled to C.
import { VCEngine, VC_FILES } from './engine-core.js';

function loadScript(src) {
  return new Promise((resolve, reject) => {
    const s = Object.assign(document.createElement('script'), { src, onload: resolve, onerror: () => reject(new Error(`no ${src}`)) });
    document.head.append(s);
  });
}

// the interpreter's store (route choices and conversions, kept between runs), as LucianOS keeps it
const store = {
  get: (k) => { try { return localStorage.getItem(`pl2d:${k}`); } catch { return null; } },
  set: (k, v) => { try { localStorage.setItem(`pl2d:${k}`, v); } catch { /* full: not kept */ } }
};

let enginePromise = null;
export function loadEngine() {
  return enginePromise ??= (async () => {
    if (!globalThis.PL2D) {
      let ok = false;
      for (const src of ['/lib/pl2detlog.js', 'lib/pl2detlog.js']) {
        try { await loadScript(src); ok = !!globalThis.PL2D; if (ok) break; } catch { /* next */ }
      }
      if (!ok) throw new Error('The Prolog engine (pl2detlog) is not here. Open VetusiaCard in LucianOS on the web (lucianos-web), or put pl2detlog.js in this app\'s lib/ folder.');
    }
    const base = new URL('./', location.href);
    const files = new Map(await Promise.all(VC_FILES.map(async (f) => {
      const r = await fetch(new URL(f, base));
      if (!r.ok) throw new Error(`VetusiaCard is missing ${f}`);
      return [f, await r.text()];
    })));
    // native C, where the page's host offers it (a desktop shell can set globalThis.VC_NATIVE_C to
    // { compile(code), run(handle, args) }); otherwise the C route runs as JavaScript
    return new VCEngine(globalThis.PL2D, files, { store, cc: globalThis.VC_NATIVE_C || null });
  })().catch((e) => { enginePromise = null; throw e; });
}
