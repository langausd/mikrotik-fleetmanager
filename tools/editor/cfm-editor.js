// cfm-Editor (DT3.1): Lesezeichen für WebFig des Managers. Läuft in der WebFig-Seite und spricht die
// REST-API derselben Adresse an (kein CORS, nichts auf dem Manager installiert). Bearbeitet die
// Site-Daten in <mgrPath>/work/ (der Manager führt sie, DT2.2); lib/, roles/ und web/ (DT3.2) nur lesen, die kommen
// per tools/upload-seed.sh. Befehle laufen per :execute im Hintergrund, die Ausgabe kommt aus einer
// Datei (REST bricht lange Aufrufe sonst ab). Bauen: tools/editor/build.py -> install.html
(() => {
  // Steckt schon eine Fassung in der Seite: dieselbe nur einblenden, eine andere ersetzen (WebFig lädt
  // die Seite nicht neu, ein ersetztes Lesezeichen wirkte sonst erst nach F5). STAND setzt build.py ein.
  const STAND = '@@STAND@@';
  const alt = window.__cfmEd;
  if (alt && alt.stand === STAND) { alt.show(); return; }
  if (alt && alt.drop && !alt.drop()) { alt.show(); return; }
  document.getElementById('cfmed')?.remove();
  const MAX = 60000;                       // wie $cfmParseWork: /file get liest nur ~60 KB
  const ENDE = '@@cfm-ende@@';
  const S = { base: '', files: [], cur: null, text: '', busy: false, ign: '', timer: 0, aus: false };
  const $ = (sel) => root.querySelector(sel);
  const el = (tag, attrs, ...kids) => {
    const e = document.createElement(tag);
    Object.entries(attrs || {}).forEach(([k, v]) => k.startsWith('on') ? e.addEventListener(k.slice(2), v) : e.setAttribute(k, v));
    kids.forEach((k) => e.append(k));
    return e;
  };
  // RouterOS-String: \ " $ maskieren, Zeilenumbruch als \n
  const esc = (s) => String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\$/g, '\\$').replace(/\r/g, '').replace(/\n/g, '\\n');
  const bytes = (s) => new TextEncoder().encode(s).length;
  // Meldungen der Imports beim Laden der Manager-Funktionen gehören nicht zur Ausgabe
  const clean = (t) => t.replace(/\r/g, '').split('\n').filter((l) => !/^Script file loaded and executed successfully$/.test(l.trim())).join('\n');
  // Zeilen-Diff für den Hinweis „auf dem Manager geändert“ (cfm-diff.js, setzt build.py hier ein)
  /*@@cfm-diff.js@@*/
  // QR-Encoder fürs WLAN-Schild (cfm-qr.js, setzt build.py hier ein)
  /*@@cfm-qr.js@@*/
  /*@@cfm-radios.js@@*/

  const css = `
#cfmed{position:fixed;inset:0;z-index:2147483000;background:#f4f5f4;color:#1d2321;font:13px system-ui,sans-serif;display:flex;flex-direction:column}
#cfmed *{box-sizing:border-box}
#cfmed header{display:flex;align-items:center;gap:8px;padding:6px 10px;background:#13534b;color:#fff;flex-wrap:wrap}
#cfmed header b{font-size:14px;margin-right:8px}
#cfmed button{font:inherit;padding:4px 10px;border:1px solid #9aa;border-radius:4px;background:#fff;color:#1d2321;cursor:pointer}
#cfmed button:disabled{opacity:.5;cursor:default}
#cfmed button.prim{background:#13534b;color:#fff;border-color:#13534b}
#cfmed header button{border-color:#fff3}
#cfmed input,#cfmed select{font:inherit;padding:3px 6px;border:1px solid #9aa;border-radius:4px}
#cfmed .sp{flex:1}
#cfmed main{flex:1;display:flex;min-height:0;position:relative}
#cfmed nav{width:260px;overflow:auto;border-right:1px solid #ccd;background:#fff;padding:6px 0}
#cfmed nav h4{margin:8px 10px 4px;font-size:11px;text-transform:uppercase;color:#667}
#cfmed nav div{padding:2px 10px 2px 16px;cursor:pointer;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#cfmed nav div:hover{background:#e6efed}
#cfmed nav div.akt{background:#13534b;color:#fff}
#cfmed nav div.ro{color:#778}
#cfmed section{flex:1;display:flex;flex-direction:column;min-width:0}
#cfmed .cfmed-bar{display:flex;gap:6px;align-items:center;padding:6px 8px;border-bottom:1px solid #ccd;flex-wrap:wrap;background:#fafbfa}
#cfmed .cfmed-bar>*{visibility:visible!important;opacity:1!important}
#cfmed .cfmed-bar>button,#cfmed .cfmed-bar>span,#cfmed .cfmed-bar>b,#cfmed .cfmed-bar>label,#cfmed .cfmed-bar>select{display:inline-block!important}
#cfmed .ed{flex:1;display:flex;min-height:0;font:12.5px/1.45 ui-monospace,Menlo,Consolas,monospace}
#cfmed .gut{width:48px;overflow:hidden;text-align:right;padding:6px 6px 6px 0;color:#99a;background:#f0f1f0;white-space:pre;user-select:none}
#cfmed textarea{flex:1;border:0;padding:6px 8px;resize:none;font:inherit;white-space:pre;overflow:auto;outline:none;tab-size:2}
#cfmed textarea[readonly]{background:#f7f7f5}
#cfmed .warn{display:none;gap:8px;align-items:center;padding:6px 8px;background:#fff4d6}
#cfmed .warn.rot{background:#fde2df;color:#b3261e}
#cfmed .relogin{position:fixed;inset:0;z-index:1;background:#0005;display:flex;align-items:flex-start}
#cfmed .stat{padding:3px 8px;font-size:12px;color:#556;border-top:1px solid #ccd;background:#fafbfa}
#cfmed pre{margin:0;height:34%;overflow:auto;padding:6px 8px;background:#1d2321;color:#dfe;font:12px/1.4 ui-monospace,Menlo,Consolas,monospace;white-space:pre-wrap}
#cfmed .login{margin:12vh auto;background:#fff;padding:20px 24px;border-radius:8px;box-shadow:0 2px 12px #0002;display:grid;gap:8px;width:320px}
#cfmed .fehler{color:#b3261e}
#cfmed .sign{position:absolute;inset:0;z-index:5;display:flex;background:#e9ecea}
#cfmed .sign .ctl{width:300px;padding:12px;display:flex;flex-direction:column;gap:8px;background:#fff;border-right:1px solid #ccd;overflow:auto}
#cfmed .sign .ctl label{display:flex;flex-direction:column;gap:3px;font-size:12px;color:#556}
#cfmed .sign .vor{flex:1;overflow:auto;padding:16px}
#cfmed .blatt{width:210mm;height:297mm;background:#fff;color:#000;box-shadow:0 2px 10px #0003;transform-origin:0 0;position:relative;
font-family:"DejaVu Sans",Arial,sans-serif;text-align:center;overflow:hidden}
#cfmed .blatt .t1{position:absolute;top:24mm;left:18mm;right:18mm;font-size:40pt;font-weight:bold;line-height:1.1}
#cfmed .blatt .t2{position:absolute;top:39mm;left:18mm;right:18mm;font-size:26pt;color:#595959}
#cfmed .blatt .qr{position:absolute;top:52mm;left:45mm;width:120mm;height:120mm}
#cfmed .blatt .qr svg{width:100%;height:100%;display:block}
#cfmed .blatt .scan{position:absolute;top:174mm;left:18mm;right:18mm;font-size:11pt;color:#595959}
#cfmed .blatt .unten{position:absolute;top:186mm;left:18mm;right:18mm}
#cfmed .blatt .lab{font-size:13pt;color:#595959;margin-top:5mm}
#cfmed .blatt .wert{font-size:30pt;font-weight:bold;overflow-wrap:anywhere;margin-top:2mm}
#cfmed .blatt .pw{font:bold 26pt "DejaVu Sans Mono",Consolas,monospace;margin-top:2mm;white-space:pre;line-height:1.3}
#cfmed .blatt .hint{position:absolute;bottom:18mm;left:18mm;right:18mm;font-size:12pt;color:#595959}
@media print{body>*:not(#cfmed){display:none!important}
#cfmed{position:static!important;display:block!important;background:#fff}
#cfmed>header,#cfmed main>:not(.sign){display:none!important}
#cfmed main{display:block}
#cfmed .sign{position:static;display:block;background:#fff}
#cfmed .sign .ctl{display:none}
#cfmed .sign .vor{padding:0;overflow:visible}
#cfmed .sign .vor>div{width:auto!important;height:auto!important}
#cfmed .blatt{transform:none!important;box-shadow:none}
@page{size:A4;margin:0}}`;

  const root = el('div', { id: 'cfmed' });
  root.append(el('style', {}, css));
  document.body.append(root);

  // ---------- REST ----------
  async function rest(method, path, body, nochmal) {
    // cache: RouterOS schickt zu REST-Antworten Cache-Control max-age=31536000 (7.24.5) - ohne no-store
    // lieferte der Browser z.B. eine alte Dateiliste oder Job-Liste. Zugangsdaten: siehe loginView
    const r = await fetch('/rest' + path, {
      method, cache: 'no-store', headers: { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const t = await r.text();
    let j = null;
    try { j = t ? JSON.parse(t) : null; } catch (e) { j = t; }
    // Anmeldung abgelaufen (TODO 116): Mit nicht mehr gültigen Zugangsdaten antwortet RouterOS 401 ohne
    // WWW-Authenticate (Labor 7.25.2), der Browser fragt dann nicht selbst. Neu anmelden über der Ansicht und den
    // Aufruf wiederholen - der Inhalt des Editors bleibt dabei stehen
    if (r.status === 401) {
      restOk(false);
      if (!nochmal && await relogin()) return rest(method, path, body, true);
      throw new Error({%EDT811%});
    }
    if (!r.ok) throw new Error((j && (j.detail || j.message)) || (r.status + ' ' + t));
    // REST antwortet immer mit JSON: anderes (etwa eine HTML-Seite) nie als Inhalt nehmen
    if (typeof j === 'string') throw new Error({%EDT812 x=(r.status + ' ' + t.slice(0, 80))%});
    return j;
  }
  const exec = async (script) => (await rest('POST', '/execute', { script, 'as-string': true })).ret || '';
  // /file/get liefert für eine leere Datei [] (Labor 7.25.2), sonst {ret: Inhalt}; alles andere ist kein Inhalt
  const read = async (id) => {
    const j = await rest('POST', '/file/get', { '.id': id, 'value-name': 'contents' });
    if (Array.isArray(j) && !j.length) return '';
    if (!j || typeof j.ret !== 'string') throw new Error({%EDT812 x=(String(JSON.stringify(j)).slice(0, 80))%});
    return j.ret;
  };
  const fileByName = async (name) => (await rest('GET', '/file?name=' + encodeURIComponent(name)))[0];

  // Manager-Befehl im Hintergrund, Ausgabe laufend in die Ausgabe-Ansicht
  async function run(title, cmd, globals) {
    if (S.busy) return;
    busy(true);
    const out = $('pre');
    out.textContent = '> ' + title + '\n';
    const fn = 'cfm-ed-' + Date.now() + '.txt';
    const decl = globals.map((g) => ':global ' + g + '; ').join('');
    const body = '/system script run cfm-mgr; ' + decl + ':onerror e in={ ' + cmd + ' } do={ :put ("FEHLER: " . $e) }; :put "' + ENDE + '"';
    try {
      const job = (await exec(':put [:execute script="' + esc(body) + '" file="' + fn + '"]')).trim();
      const t0 = Date.now();
      let txt = '', fertig = false;
      while (!fertig && Date.now() - t0 < 15 * 60 * 1000) {
        await new Promise((r) => setTimeout(r, 1000));
        const f = await fileByName(fn).catch(() => null);
        if (f) txt = (await read(f['.id'])).replace(/\r/g, '');
        fertig = txt.includes(ENDE);
        if (!fertig && job) {
          const jobs = await rest('GET', '/system/script/job').catch(() => []);
          if (!jobs.some((j) => j['.id'] === job)) fertig = true;   // Job weg, Ausgabe ist vollständig
        }
        out.textContent = '> ' + title + '\n' + clean(txt).replace(ENDE + '\n', '').replace(ENDE, '');
        out.scrollTop = out.scrollHeight;
      }
      if (!fertig) out.textContent += {%EDT001%};
      const f = await fileByName(fn).catch(() => null);
      if (f) await rest('DELETE', '/file/' + f['.id']).catch(() => {});
      busy(false);
      // Ausgabe für Folgeschritte (WLAN-Scan: Vorschlag übernehmen)
      return clean(txt).replace(ENDE, '');
    } catch (e) {
      out.textContent += '\nFEHLER: ' + e.message;
    }
    busy(false);
    return '';
  }

  // ---------- Anmeldung ----------
  // Anmeldung: eigenes Formular (der Passwort-Manager füllt es wie die WebFig-Anmeldung derselben
  // Adresse), geprüft per XHR mit User/Passwort. Der Browser merkt sich die Daten dann für alle weiteren
  // REST-Aufrufe ohne Authorization-Kopf bis zum Schließen, auch für das andere Lesezeichen. Ohne
  // gemerkte Daten öffnete ein fetch ohne Kopf das Anmeldefenster des Browsers, in dem man sich nach
  // einem Tippfehler nicht mehr korrigieren kann - darum nur nach einer Anmeldung in diesem Tab
  // (sessionStorage cfmRestOk, ohne Passwort). XHR mit Daten öffnet das Fenster nie.
  const xhrLogin = (u, p) => new Promise((res) => {
    const x = new XMLHttpRequest();
    x.open('GET', '/rest/system/identity', true, u, p);
    x.onload = () => res(x.status); x.onerror = () => res(0);
    x.send();
  });
  const restOk = (v) => {
    try {
      if (v === undefined) return sessionStorage.getItem('cfmRestOk') === '1';
      if (v) sessionStorage.setItem('cfmRestOk', '1'); else sessionStorage.removeItem('cfmRestOk');
    } catch (e) { return false; }
  };
  // Neu anmelden, ohne die Hauptansicht zu verlassen (TODO 116); eine Anmeldung für alle gleichzeitigen Aufrufe
  // (Prüfung alle 15 s, Klick). Abbrechen: Hinweis oben, die Prüfung ruht bis zur nächsten Aktion
  let reP = null;
  function relogin() {
    if (!$('main')) return Promise.resolve(false);   // vor der Hauptansicht meldet loginView selbst
    if (reP) return reP;
    reP = new Promise((res) => {
      let user = '';
      try { user = sessionStorage.getItem('cfmRestUser') || ''; } catch (e) { /* ohne Vorschlag */ }
      const u = el('input', { name: 'username', placeholder: {%EDT002%}, autocomplete: 'username' });
      u.value = user;
      const p = el('input', { name: 'password', type: 'password', placeholder: {%EDT003%}, autocomplete: 'current-password' });
      const msg = el('div', { class: 'fehler' }, {%EDT813%});
      const fertig = (ok) => {
        box.remove(); reP = null; S.aus = !ok;
        if (ok) warnOff(); else fehler({%EDT811%}, el('button', { onclick: () => relogin() }, {%EDT007%}));
        res(ok);
      };
      const go = async (e) => {
        e.preventDefault();
        const st = await xhrLogin(u.value, p.value);
        if (st !== 200) { msg.textContent = {%EDT004 x=(st || {%EDT200%})%}; p.select(); return; }
        restOk(true);
        try { sessionStorage.setItem('cfmRestUser', u.value); } catch (e2) { /* ohne Vorschlag */ }
        fertig(true);
      };
      const box = el('div', { class: 'relogin' }, el('form', { class: 'login', onsubmit: go }, el('b', {}, 'cfm-Editor'),
        msg, u, p, el('button', { class: 'prim', type: 'submit' }, {%EDT007%}),
        el('button', { type: 'button', onclick: () => fertig(false) }, {%EDT814%})));
      root.append(box);
      (user ? p : u).focus();
    });
    return reP;
  }
  async function loginView(hinweis) {
    root.querySelectorAll('header,main,.login').forEach((n) => n.remove());
    if (!hinweis && restOk()) {
      let ok = false;
      try { const id = await rest('GET', '/system/identity'); S.ident = id.name; ok = true; } catch (e) { restOk(false); }
      if (ok) { await mainView(S.ident).catch((e3) => { $('pre').textContent = 'FEHLER: ' + e3.message; }); return; }
    }
    const u = el('input', { name: 'username', placeholder: {%EDT002%}, autocomplete: 'username' });
    const p = el('input', { name: 'password', type: 'password', placeholder: {%EDT003%}, autocomplete: 'current-password' });
    const msg = el('div', { class: 'fehler' }, hinweis || '');
    const go = async (e) => {
      e.preventDefault();
      msg.textContent = '';
      const st = await xhrLogin(u.value, p.value);
      if (st !== 200) { msg.textContent = {%EDT004 x=(st || {%EDT200%})%}; p.select(); return; }
      restOk(true);
      try { sessionStorage.setItem('cfmRestUser', u.value); } catch (e2) { /* ohne Vorschlag */ }
      try { const id = await rest('GET', '/system/identity'); S.ident = id.name; } catch (e2) { msg.textContent = {%EDT005 message=e2.message%}; return; }
      await mainView(S.ident).catch((e3) => { $('pre').textContent = 'FEHLER: ' + e3.message; });
    };
    root.append(el('form', { class: 'login', onsubmit: go }, el('b', {}, 'cfm-Editor'),
      el('div', {}, {%EDT006%}),
      u, p, el('button', { class: 'prim', type: 'submit' }, {%EDT007%}), msg,
      el('button', { type: 'button', onclick: hide }, {%EDT008%})));
    u.focus();
  }

  // ---------- Hauptansicht ----------
  async function mainView(identity) {
    root.querySelectorAll('header,main,.login').forEach((n) => n.remove());
    const hosts = el('select', { title: {%EDT009%} });
    const msg = el('input', { placeholder: {%EDT010%}, size: 28 });
    // $cfmPromote ohne ring= nimmt Ring 1, ist der schon auf dem Stand von Ring 0, Ring 2
    const ring = el('select', { title: {%EDT011%} },
      el('option', { value: '' }, {%EDT012%}), el('option', { value: '1' }, {%EDT013%}), el('option', { value: '2' }, {%EDT014%}));
    root.append(el('header', {},
      el('b', {}, {%EDT015 identity=identity%}),
      el('button', { onclick: check, 'data-cmd': 1 }, {%EDT016%}),
      el('button', { onclick: diff, 'data-cmd': 1 }, {%EDT017%}),
      hosts, el('button', { onclick: () => plan(hosts.value), 'data-cmd': 1 }, {%EDT018%}),
      msg, el('button', { onclick: () => release(msg.value), 'data-cmd': 1 }, {%EDT019%}),
      ring, el('button', { onclick: () => promote(ring.value), 'data-cmd': 1, title: {%EDT020%} }, {%EDT021%}),
      el('button', { onclick: fleetStatus, 'data-cmd': 1, title: {%EDT022%} }, {%EDT023%}),
      el('button', { onclick: sign, 'data-cmd': 1, title: {%EDT024%} }, {%EDT025%}),
      el('button', { onclick: channels, 'data-cmd': 1, title: {%EDT026%} }, {%EDT027%}),
      el('button', { onclick: () => scanBar(hosts), 'data-cmd': 1, title: {%EDT028%} }, {%EDT029%}),
      el('span', { class: 'sp' }),
      el('button', { onclick: hide }, {%EDT008%})));
    const ta = el('textarea', { spellcheck: 'false', readonly: '' });
    const gut = el('div', { class: 'gut' });
    root.append(el('main', {},
      el('nav', {}),
      el('section', {},
        el('div', { class: 'cfmed-bar' },
          el('button', { class: 'prim', onclick: save, id: 'cfmed-save', disabled: '' }, {%EDT030%}),
          el('button', { onclick: reload }, {%EDT031%}),
          el('button', { onclick: newFile }, {%EDT032%}),
          el('span', { id: 'cfmed-name' }, {%EDT033%})),
        el('div', { class: 'warn', id: 'cfmed-warn' }),
        el('div', { class: 'ed' }, gut, ta),
        el('div', { class: 'stat', id: 'cfmed-stat' }, ''),
        el('pre', {}, {%EDT034%}))));
    ta.addEventListener('input', () => { lines(); status(); });
    ta.addEventListener('scroll', () => { gut.scrollTop = ta.scrollTop; });
    ta.addEventListener('keydown', (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key === 's') { e.preventDefault(); save(); }
      if (e.key === 'Tab' && !ta.readOnly) { e.preventDefault(); ta.setRangeText('  ', ta.selectionStart, ta.selectionEnd, 'end'); lines(); }
    });
    await loadList();
    if (!S.timer) S.timer = setInterval(() => { watch().catch(() => {}); }, 15000);
    const inv = await exec('/system script run cfm-mgr; :global cfmInvLoad; :local s ""; :foreach n,d in=[$cfmInvLoad] do={ :set s ($s . $n . ",") }; :put ("H=" . $s)').catch(() => '');
    const hl = inv.split('\n').map((l) => l.trim()).find((l) => l.startsWith('H=')) || 'H=';
    hl.slice(2).split(',').filter(Boolean).sort((a, b) => a.localeCompare(b)).forEach((n) => hosts.append(el('option', {}, n)));
  }

  async function loadList() {
    const all = await rest('GET', '/file?.proplist=.id,name,size,type,last-modified');
    const core = all.find((f) => /(^|\/)work\/lib\/mgr-core\.rsc$/.test(f.name));
    if (!core) throw new Error({%EDT035%});
    S.base = core.name.replace(/\/work\/lib\/mgr-core\.rsc$/, '');
    const w = S.base + '/work/';
    S.files = all.filter((f) => f.name.startsWith(w) && f.type !== 'directory')
      .map((f) => ({ ...f, rel: f.name.slice(w.length), ro: /^(lib|roles|web)\//.test(f.name.slice(w.length)) }))
      .sort((a, b) => (a.ro - b.ro) || (a.rel.includes('/') - b.rel.includes('/')) || a.rel.localeCompare(b.rel));
    const nav = $('nav');
    nav.textContent = '';
    nav.append(el('h4', {}, {%EDT205%}));
    let fw = false;
    S.files.forEach((f) => {
      if (f.ro && !fw) { fw = true; nav.append(el('h4', {}, {%EDT036%})); }
      const d = el('div', { class: (f.ro ? 'ro ' : '') + (S.cur && S.cur.name === f.name ? 'akt' : ''), title: f.name + ' – ' + f.size + ' B, ' + f['last-modified'] }, f.rel);
      d.addEventListener('click', () => open(f));
      nav.append(d);
    });
  }

  function lines() {
    const ta = $('textarea');
    const n = ta.value.split('\n').length;
    $('.gut').textContent = Array.from({ length: n }, (_, i) => i + 1).join('\n') + '\n';
    $('.gut').scrollTop = ta.scrollTop;
  }
  const dirty = () => S.cur && !S.cur.ro && $('textarea').value !== S.text;
  function status() {
    if (!S.cur) return;
    const b = bytes($('textarea').value);
    $('#cfmed-stat').textContent = (dirty() ? {%EDT037%} : '') + b + {%EDT201%} + {%EDT206 max=MAX%} +
      (b > MAX ? {%EDT038%} : '') + (S.cur.ro ? {%EDT039%} : '') +
      {%EDT040 x=(S.cur['last-modified'])%};
    $('#cfmed-save').disabled = !dirty() || S.busy;
  }

  async function open(f) {
    if (dirty() && !confirm({%EDT041 rel=S.cur.rel%})) return;
    try {
      const txt = await read(f['.id']);
      // leer gelesen, die Datei hat aber Inhalt: nicht anzeigen (sonst überschriebe Speichern sie, TODO 116)
      if (!txt) { const n = await fileByName(f.name); if (n && +n.size > 0) throw new Error({%EDT815 x=(n.size)%}); }
      S.cur = f; S.text = txt;
      const ta = $('textarea');
      ta.value = txt; ta.readOnly = f.ro; ta.scrollTop = 0;
      $('#cfmed-name').textContent = f.name;
      root.querySelectorAll('nav div').forEach((d) => d.classList.toggle('akt', d.textContent === f.rel));
      lines(); status(); warnOff();
    } catch (e) { fehler({%EDT800 message=e.message%}); }
  }
  // Datei auf dem Manager geändert, während sie hier offen ist (TODO 102, DT3.1.3) - z.B. trägt cfm-lease (DN1.3) eine
  // Lease von außen in leases.rsc ein. Alle 15 s nachsehen; Hinweis mit Unterschieden und Neu laden. Speichern fragt
  // in dem Fall ohnehin nach (save).
  const warnOff=()=>{const w=$('#cfmed-warn');if(w){w.style.display='';w.textContent='';w.classList.remove('rot');}};
  // Fehler sichtbar über dem Editor, nicht nur in der Ausgabe unten (TODO 116)
  function fehler(t, ...kids) {
    $('pre').textContent = t;
    const w = $('#cfmed-warn');
    if (!w) return;
    w.textContent = ''; w.classList.add('rot'); w.append(el('b', {}, t), ...kids, el('button', { onclick: warnOff }, {%EDT803%}));
    w.style.display = 'flex';
  }
  async function watch(){
    const c=S.cur,w=$('#cfmed-warn');
    if(!c||c.ro||S.busy||S.aus||root.style.display==='none'||!w||w.style.display)return;
    const f=await fileByName(c.name).catch(()=>null),t=f&&f['last-modified'];
    if(!t||S.cur!==c||t===c['last-modified']||t===S.ign)return;
    w.append(el('b',{},{%EDT042 rel=c.rel%}),'('+t+(c.rel==='leases.rsc'?{%EDT801%}:'')+(dirty()?{%EDT043%}:'')+')',
      el('button',{onclick:showExt},{%EDT802%}),el('button',{onclick:loadExt},{%EDT031%}),el('button',{onclick:()=>{S.ign=t;warnOff();}},{%EDT803%}));
    w.style.display='flex';
  }
  async function showExt(){
    const f=await fileByName(S.cur.name).catch(()=>null),d=lineDiff(S.text,f?await read(f['.id']):'');
    $('pre').textContent={%EDT044 x=(d||'-') x2=((dirty()?{%EDT202 x=(lineDiff(S.text,$('textarea').value))%}:''))%};
  }
  async function loadExt(){
    const mine=dirty()?lineDiff(S.text,$('textarea').value):'';
    if(mine&&!confirm({%EDT045%}))return;
    S.text=$('textarea').value;
    await reload();
    if(mine)$('pre').textContent={%EDT046 mine=mine%};
  }
  async function reload() {
    if (dirty() && !confirm({%EDT047 rel=S.cur.rel%})) return;
    if (S.cur) S.text = $('textarea').value;   // die Rückfrage in open() ist damit beantwortet
    await loadList();
    if (S.cur) { const f = S.files.find((x) => x.name === S.cur.name); if (f) await open(f); }
  }

  async function save() {
    if (!dirty() || S.busy) return;
    const txt = $('textarea').value;
    if (bytes(txt) > MAX && !confirm({%EDT048 MAX=MAX%})) return;
    const out = $('pre');
    try {
      const now = await fileByName(S.cur.name);
      if (!now) throw new Error({%EDT049%});
      // leeren Inhalt über eine Datei mit Inhalt nur nach Rückfrage (TODO 116)
      if (!txt.trim() && +now.size > 0 && !confirm({%EDT816 rel=S.cur.rel x=(now.size)%})) return;
      if (now['last-modified'] !== S.cur['last-modified'] &&
        !confirm({%EDT050 rel=S.cur.rel x=(now['last-modified'])%})) return;
      await rest('PATCH', '/file/' + now['.id'], { contents: txt });
      const f = await fileByName(S.cur.name);
      S.cur = { ...S.cur, ...f, rel: S.cur.rel, ro: S.cur.ro };
      S.text = txt;
      let syn = '';
      if (/\.rsc$/.test(S.cur.name)) {
        syn = await exec({%EDT051 x=esc(S.cur.name)%});
      }
      warnOff();
      out.textContent = {%EDT207 name=(S.cur.name) n=(bytes(txt))%} + syn.trim() +
        {%EDT052%};
      await loadList(); status();
    } catch (e) { out.textContent = {%EDT053 message=e.message%}; }
  }

  async function newFile() {
    let rel = prompt({%EDT054 base=S.base%});
    if (!rel) return;
    // Hostfiles klein (TODO 103): der Manager sucht hosts/<name>.rsc in Kleinschreibung
    if (/^hosts\//.test(rel)) rel = rel.toLowerCase();
    if (!/^(hosts\/)?[A-Za-z0-9][A-Za-z0-9._-]*$/.test(rel) || /^(lib|roles|web)\//.test(rel)) { alert({%EDT055%}); return; }
    try {
      await rest('PUT', '/file', { name: S.base + '/work/' + rel, contents: '' });
      await loadList();
      const f = S.files.find((x) => x.rel === rel);
      if (f) await open(f);
    } catch (e) { $('pre').textContent = {%EDT804 message=e.message%}; }
  }

  function busy(b) {
    S.busy = b;
    root.querySelectorAll('button[data-cmd]').forEach((x) => { x.disabled = b; });
    status();
  }
  const unsaved = () => dirty() && !confirm({%EDT056 rel=S.cur.rel%});

  // ---------- Befehle des Managers ----------
  function check() {
    if (unsaved()) return;
    // Prüfer aus work/ wie $cfmRelease (DG4.1)
    run({%EDT057%},
      ':onerror x in={ /import file-name=([$cfmMB] . "/work/lib/mgr-check.rsc") verbose=no } do={}; :global cfmCheck; ' +
      ':local p [$cfmParseWork]; :if ([:len $p] > 0) do={ :put ("' + {%EDT806%} + '" . $p) } else={ :put "' + {%EDT807%} + '" }; ' +
      ':local ck [$cfmCheck quiet=yes]; :foreach w in=($ck->"warn") do={ :put ("' + {%EDT808%} + '" . $w) }; :foreach x in=($ck->"err") do={ :put ("' + {%EDT809%} + '" . $x) }; ' +
      ':foreach x in=($ck->"note") do={ :put ("' + {%EDT810%} + '" . $x) }; ' +
      {%EDT058%},
      ['cfmMB', 'cfmParseWork', 'cfmCheck']);
  }
  function diff() { if (!unsaved()) run({%EDT059%}, '$cfmDiff', ['cfmDiff']); }
  function plan(h) {
    if (unsaved() || !h) return;
    if (!/^[A-Za-z0-9._-]+$/.test(h)) return;
    run({%EDT060 h=h%}, '$cfmPlan host="' + esc(h) + '"', ['cfmPlan']);
  }
  function release(m) {
    if (unsaved()) return;
    m = (m || '').trim();
    // ohne Notiz erst nach eigener Rückfrage (Archiv, Hook und Log zeigen sonst nur die Nummer)
    if (!m && !confirm({%EDT061%})) return;
    if (!confirm({%EDT062 x=((m ? '\nNotiz: ' + m : {%EDT203%}))%})) return;
    run({%EDT063%}, '$cfmRelease msg="' + esc(m ? ' ' + m : '') + '"', ['cfmRelease']);
  }
  function promote(r) {
    if (r !== '' && r !== '1' && r !== '2') return;
    if (!confirm({%EDT204 x=(r ? {%EDT064 r=r%} : {%EDT065%})%})) return;
    run({%EDT066 x=(r ? ' ring=' + r : '')%}, '$cfmPromote' + (r ? ' ring=' + r : ''), ['cfmPromote']);
  }
  function fleetStatus() { run({%EDT022%}, '$cfmStatus color=no', ['cfmStatus']); }

  // ---------- Kanalplanung (DT3.5, TODO 96) ----------
  function channels() { run({%EDT067%}, '$cfmChannels color=no', ['cfmChannels']); }
  // Leiste über der Ausgabe: Band, alle EU-Kanäle, letzte Messung, ein AP; nach dem Lauf je Vorschlag ein Knopf
  function scanBar(hosts) {
    const alt = $('.scanbar');
    if (alt) { alt.remove(); return; }
    const band = el('select', { title: {%EDT068%} }, el('option', { value: '5' }, '5 GHz'), el('option', { value: '6' }, '6 GHz'), el('option', { value: '2' }, '2,4 GHz'));
    const all = el('input', { type: 'checkbox', title: {%EDT069%} });
    const dat = el('input', { type: 'checkbox', title: {%EDT070%} });
    const ap = el('select', { title: {%EDT071%} }, el('option', { value: '' }, {%EDT072%}));
    Array.from(hosts.options).forEach((o) => ap.append(el('option', { value: o.value }, o.value)));
    const vor = el('span', { class: 'vor' });
    const go = el('button', { class: 'prim', 'data-cmd': 1 }, {%EDT074%});
    go.addEventListener('click', async () => {
      if (unsaved()) return;
      const b = band.value;
      let cmd = '$cfmWifiScan band=' + b;
      if (all.checked && b !== '2') cmd += ' all=yes';
      if (dat.checked) cmd += ' data=yes';
      else if (ap.value && /^[A-Za-z0-9._-]+$/.test(ap.value)) cmd += ' host="' + esc(ap.value) + '"';
      if (!dat.checked && !confirm({%EDT075%})) return;
      vor.textContent = '';
      const out = await run({%EDT076 cmd=cmd%}, cmd, ['cfmWifiScan']);
      const ps = cfmRadios.proposals(out);
      if (!ps.length) { vor.textContent = {%EDT077%}; return; }
      ps.forEach((p) => vor.append(el('button', { onclick: () => takeOver(p, b), title: p.line }, {%EDT078 name=p.name kosten=p.kosten%})));
    });
    const bar = el('div', { class: 'cfmed-bar scanbar' }, el('b', {}, {%EDT029%}), band,
      el('label', {}, all, {%EDT079%}), el('label', {}, dat, {%EDT080%}), ap, go, vor,
      el('button', { onclick: () => bar.remove() }, {%EDT008%}));
    $('pre').before(bar);
  }
  // Vorschlag in wifi.rsc im Editor eintragen (nur das gescannte Band je AP), Rückweg als Kommentar; nicht speichern
  async function takeOver(p, band) {
    const f = S.files.find((x) => x.rel === 'wifi.rsc');
    if (!f) { $('pre').textContent += {%EDT081%}; return; }
    if (!S.cur || S.cur.name !== f.name) await open(f);
    if (!S.cur || S.cur.name !== f.name) return;
    const ta = $('textarea');
    const tag = new Date().toISOString().slice(0, 10);
    let r;
    try { r = cfmRadios.apply(ta.value, p.line, band, {%EDT082 tag=tag name=p.name band=band%}); } catch (e) { $('pre').textContent += {%EDT083 message=e.message%}; return; }
    if (!r.changes.length) { $('pre').textContent += {%EDT084 name=p.name%}; return; }
    ta.value = r.text;
    lines(); status();
    $('pre').textContent += {%EDT085 x=(r.changes.join('\n  '))%};
    $('pre').scrollTop = $('pre').scrollHeight;
  }

  // ---------- WLAN-Schild (DT3.4.1) ----------
  // SSIDs aus der neuesten Version (das, was die Geräte ausstrahlen), Passphrase aus dem Vault per REST
  // (/ppp/secret cfm:psk.<key> bzw. cfm:ppsk.<key>.<name>, braucht die Gruppe full wie der Editor). Druck über den
  // Druckdialog des Browsers („Als PDF speichern“); die Passphrase bleibt nur in dieser Seite.
  async function sign() {
    if (S.busy || $('.sign')) return;
    busy(true);
    const out = $('pre');
    let d = null;
    try {
      const t = await exec('/system script run cfm-mgr; :global cfmLoadData; :global cfmWifi; :local v [$cfmLoadData]; ' +
        ':local df ($cfmWifi->"defaults"); :local o ({}); :foreach k,x in=($cfmWifi->"ssids") do={ ' +
        ':local sec [:tostr ($x->"sec")]; :if ([:len $sec] = 0) do={ :set sec [:tostr ($df->"sec")] }; :local pp ""; ' +
        ':foreach n,e in=($cfmWifi->"ppsk"->$k) do={ :set pp ($pp . $n . ",") }; ' +
        ':set ($o->$k) ({"ssid"=[:tostr ($x->"ssid")];"sec"=$sec;"ppsk"=$pp;"only"=[:tostr ($x->"ppskOnly")]}) }; ' +
        ':put ("J=" . [:serialize to=json ({"v"=$v;"s"=$o})])');
      const j = t.split('\n').map((l) => l.trim()).find((l) => l.startsWith('J='));
      if (!j) throw new Error({%EDT086 x=(clean(t).trim().slice(0, 200))%});
      d = JSON.parse(j.slice(2));
    } catch (e) { out.textContent = {%EDT087 message=e.message%}; busy(false); return; }
    busy(false);
    const ssids = Array.isArray(d.s) ? {} : (d.s || {});
    const keys = Object.keys(ssids).sort((a, b) => a.localeCompare(b));
    if (!keys.length) { out.textContent = {%EDT088 v=d.v%}; return; }
    const selS = el('select', {});
    keys.forEach((k) => selS.append(el('option', { value: k }, ssids[k].ssid + ' (' + k + ')')));
    if (ssids.guest) selS.value = 'guest';
    const selP = el('select', {});
    const t1 = el('input', {});
    const hint = el('input', { placeholder: {%EDT089%} });
    const info = el('div', { class: 'fehler' });
    const druck = el('button', { class: 'prim', onclick: () => window.print() }, {%EDT090%});
    const vor = el('div', { class: 'vor' });
    const pane = el('div', { class: 'sign' },
      el('div', { class: 'ctl' },
        el('b', {}, {%EDT025%}),
        el('div', {}, {%EDT091 v=d.v%}),
        el('label', {}, 'SSID', selS),
        el('label', {}, {%EDT805%}, selP),
        el('label', {}, {%EDT092%}, t1),
        el('label', {}, {%EDT093%}, hint),
        druck,
        el('button', { onclick: () => pane.remove() }, {%EDT008%}),
        info,
        el('div', { style: 'font-size:11px;color:#667' }, {%EDT094%})),
      vor);
    $('main').append(pane);
    const pass = {};
    const fillP = () => {
      const k = selS.value;
      const x = ssids[k];
      selP.textContent = '';
      if (x.only !== 'yes') selP.append(el('option', { value: 'psk.' + k }, {%EDT095 k=k%}));
      String(x.ppsk || '').split(',').filter(Boolean).forEach((n) => selP.append(el('option', { value: 'ppsk.' + k + '.' + n }, 'PPSK ' + n + ' (ppsk.' + k + '.' + n + ')')));
      t1.value = /gast|guest/i.test(k + ' ' + x.ssid) ? {%EDT096%} : 'WLAN | Wi-Fi';
    };
    const draw = async () => {
      const x = ssids[selS.value];
      const key = selP.value;
      info.textContent = '';
      if (!key && cfmQr.authType(x.sec) !== 'nopass') { info.textContent = {%EDT097%}; druck.disabled = true; return; }
      // PPSK gibt es nur mit WPA2-PSK
      const typ = !key ? 'nopass' : (key.startsWith('ppsk.') ? 'WPA' : cfmQr.authType(x.sec));
      let pw = '';
      if (typ !== 'nopass') {
        if (pass[key] === undefined) {
          // per Skript wie tools/wifi-sign.py: /ppp/secret/get liefert das Passwort, eine REST-Liste blendet es u.U. aus
          try {
            const r = await exec(':local i [/ppp/secret/find where name="' + esc('cfm:' + key) + '"]; :if ([:len $i] = 0) do={ :put "P-" } else={ :put ("P=" . [/ppp/secret/get $i password]) }');
            const l = r.replace(/\r/g, '').split('\n').find((z) => z.startsWith('P=') || z.startsWith('P-')) || '';
            pass[key] = l.startsWith('P=') ? l.slice(2) : '';
          } catch (e) { info.textContent = {%EDT098 message=e.message%}; druck.disabled = true; return; }
        }
        pw = pass[key];
        if (!pw) { info.textContent = {%EDT099 key=key key2=key%}; }
      }
      const [de, en] = t1.value.includes('|') ? t1.value.split('|').map((z) => z.trim()) : [t1.value.trim(), ''];
      const qr = el('div', { class: 'qr' });
      qr.innerHTML = cfmQr.svg(cfmQr.wifi(x.ssid, pw, typ));
      const unten = el('div', { class: 'unten' },
        el('div', { class: 'lab' }, {%EDT100%}), el('div', { class: 'wert' }, x.ssid));
      if (typ !== 'nopass') {
        const zeilen = (pw.match(/.{1,24}/g) || ['']).join('\n');
        unten.append(el('div', { class: 'lab' }, {%EDT101%}), el('div', { class: 'pw' }, zeilen));
      }
      const blatt = el('div', { class: 'blatt' },
        el('div', { class: 't1' }, de), el('div', { class: 't2' }, en && en !== de ? en : ''), qr,
        el('div', { class: 'scan' }, {%EDT102%}), unten,
        el('div', { class: 'hint' }, hint.value));
      // Vorschau auf die Breite bzw. Höhe der Fläche verkleinern (Druck: 100 %)
      const mm = 96 / 25.4;
      const sc = Math.min(1, (vor.clientWidth - 32) / (210 * mm), (vor.clientHeight - 32) / (297 * mm));
      blatt.style.transform = 'scale(' + sc + ')';
      vor.textContent = '';
      vor.append(el('div', { style: 'width:' + (210 * mm * sc) + 'px;height:' + (297 * mm * sc) + 'px' }, blatt));
      // ohne Passphrase kein Schild, das niemanden ins Netz lässt
      druck.disabled = !!info.textContent;
    };
    selS.addEventListener('change', () => { fillP(); draw(); });
    selP.addEventListener('change', draw);
    t1.addEventListener('input', draw);
    hint.addEventListener('input', draw);
    fillP();
    await draw();
  }

  function hide() {
    if (dirty() && !confirm({%EDT041 rel=S.cur.rel%})) return;
    root.style.display = 'none';
  }
  window.__cfmEd = {
    stand: STAND,
    show: () => { root.style.display = 'flex'; },
    drop: () => {
      if (dirty() && !confirm({%EDT103 rel=S.cur.rel%})) return false;
      if (S.timer) clearInterval(S.timer);
      root.remove();
      return true;
    },
  };
  loginView();
})();
