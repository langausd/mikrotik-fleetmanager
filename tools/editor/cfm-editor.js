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
  const S = { base: '', files: [], cur: null, text: '', busy: false, ign: '', timer: 0 };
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
  async function rest(method, path, body) {
    // cache: RouterOS schickt zu REST-Antworten Cache-Control max-age=31536000 (7.24.5) - ohne no-store
    // lieferte der Browser z.B. eine alte Dateiliste oder Job-Liste. Zugangsdaten: siehe loginView
    const r = await fetch('/rest' + path, {
      method, cache: 'no-store', headers: { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const t = await r.text();
    let j = null;
    try { j = t ? JSON.parse(t) : null; } catch (e) { j = t; }
    if (!r.ok) throw new Error((j && (j.detail || j.message)) || (r.status + ' ' + t));
    return j;
  }
  const exec = async (script) => (await rest('POST', '/execute', { script, 'as-string': true })).ret || '';
  const read = async (id) => (await rest('POST', '/file/get', { '.id': id, 'value-name': 'contents' })).ret || '';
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
      if (!fertig) out.textContent += '\n(keine Rückmeldung nach 15 min - Log des Managers ansehen)';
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
  async function loginView(hinweis) {
    root.querySelectorAll('header,main,.login').forEach((n) => n.remove());
    if (!hinweis && restOk()) {
      let ok = false;
      try { const id = await rest('GET', '/system/identity'); S.ident = id.name; ok = true; } catch (e) { restOk(false); }
      if (ok) { await mainView(S.ident).catch((e3) => { $('pre').textContent = 'FEHLER: ' + e3.message; }); return; }
    }
    const u = el('input', { name: 'username', placeholder: 'Benutzer', autocomplete: 'username' });
    const p = el('input', { name: 'password', type: 'password', placeholder: 'Passwort', autocomplete: 'current-password' });
    const msg = el('div', { class: 'fehler' }, hinweis || '');
    const go = async (e) => {
      e.preventDefault();
      msg.textContent = '';
      const st = await xhrLogin(u.value, p.value);
      if (st !== 200) { msg.textContent = 'Anmeldung fehlgeschlagen (' + (st || 'keine Verbindung') + ').'; p.select(); return; }
      restOk(true);
      try { const id = await rest('GET', '/system/identity'); S.ident = id.name; } catch (e2) { msg.textContent = 'Fehler: ' + e2.message; return; }
      await mainView(S.ident).catch((e3) => { $('pre').textContent = 'FEHLER: ' + e3.message; });
    };
    root.append(el('form', { class: 'login', onsubmit: go }, el('b', {}, 'cfm-Editor'),
      el('div', {}, 'Anmeldung an der REST-API dieses Managers (RouterOS-User mit Gruppe full).'),
      u, p, el('button', { class: 'prim', type: 'submit' }, 'Anmelden'), msg,
      el('button', { type: 'button', onclick: hide }, 'Schließen')));
    u.focus();
  }

  // ---------- Hauptansicht ----------
  async function mainView(identity) {
    root.querySelectorAll('header,main,.login').forEach((n) => n.remove());
    const hosts = el('select', { title: 'Gerät für den Probelauf' });
    const msg = el('input', { placeholder: 'Release-Notiz', size: 28 });
    // $cfmPromote ohne ring= nimmt Ring 1, ist der schon auf dem Stand von Ring 0, Ring 2
    const ring = el('select', { title: 'Ring für $cfmPromote' },
      el('option', { value: '' }, 'nächster Ring'), el('option', { value: '1' }, 'Ring 1'), el('option', { value: '2' }, 'Ring 2'));
    root.append(el('header', {},
      el('b', {}, 'cfm-Editor – ' + identity),
      el('button', { onclick: check, 'data-cmd': 1 }, 'Prüfen'),
      el('button', { onclick: diff, 'data-cmd': 1 }, 'Diff zum Release'),
      hosts, el('button', { onclick: () => plan(hosts.value), 'data-cmd': 1 }, 'Probelauf'),
      msg, el('button', { onclick: () => release(msg.value), 'data-cmd': 1 }, 'Release (Ring 0)'),
      ring, el('button', { onclick: () => promote(ring.value), 'data-cmd': 1, title: 'Version des vorigen Rings freigeben ($cfmPromote)' }, 'Promote'),
      el('button', { onclick: fleetStatus, 'data-cmd': 1, title: 'Flottenübersicht ($cfmStatus)' }, 'Status'),
      el('button', { onclick: sign, 'data-cmd': 1, title: 'WLAN-Schild als A4-PDF (QR-Code, SSID, Passphrase aus dem Vault)' }, 'WLAN-Schild'),
      el('button', { onclick: channels, 'data-cmd': 1, title: 'Kanal und Sendeleistung je AP, live vom CAPsMAN ($cfmChannels)' }, 'Kanäle'),
      el('button', { onclick: () => scanBar(hosts), 'data-cmd': 1, title: 'Kanal-Scan der APs mit Vorschlag ($cfmWifiScan), Vorschlag in wifi.rsc übernehmen' }, 'WLAN-Scan'),
      el('span', { class: 'sp' }),
      el('button', { onclick: hide }, 'Schließen')));
    const ta = el('textarea', { spellcheck: 'false', readonly: '' });
    const gut = el('div', { class: 'gut' });
    root.append(el('main', {},
      el('nav', {}),
      el('section', {},
        el('div', { class: 'cfmed-bar' },
          el('button', { class: 'prim', onclick: save, id: 'cfmed-save', disabled: '' }, 'Speichern'),
          el('button', { onclick: reload }, 'Neu laden'),
          el('button', { onclick: newFile }, 'Neue Datei'),
          el('span', { id: 'cfmed-name' }, 'keine Datei gewählt')),
        el('div', { class: 'warn', id: 'cfmed-warn' }),
        el('div', { class: 'ed' }, gut, ta),
        el('div', { class: 'stat', id: 'cfmed-stat' }, ''),
        el('pre', {}, 'Bereit. Datei links wählen; Strg+S speichert.'))));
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
    if (!core) throw new Error('kein cfm-Manager: work/lib/mgr-core.rsc fehlt');
    S.base = core.name.replace(/\/work\/lib\/mgr-core\.rsc$/, '');
    const w = S.base + '/work/';
    S.files = all.filter((f) => f.name.startsWith(w) && f.type !== 'directory')
      .map((f) => ({ ...f, rel: f.name.slice(w.length), ro: /^(lib|roles|web)\//.test(f.name.slice(w.length)) }))
      .sort((a, b) => (a.ro - b.ro) || (a.rel.includes('/') - b.rel.includes('/')) || a.rel.localeCompare(b.rel));
    const nav = $('nav');
    nav.textContent = '';
    nav.append(el('h4', {}, 'Site-Daten'));
    let fw = false;
    S.files.forEach((f) => {
      if (f.ro && !fw) { fw = true; nav.append(el('h4', {}, 'Framework (nur lesen)')); }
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
    $('#cfmed-stat').textContent = (dirty() ? '● geändert – ' : '') + b + ' von ' + MAX + ' Bytes' +
      (b > MAX ? ' – ZU GROSS, $cfmRelease weist die Datei ab' : '') + (S.cur.ro ? ' – nur lesen (kommt per upload-seed.sh)' : '') +
      ' – Stand ' + S.cur['last-modified'];
    $('#cfmed-save').disabled = !dirty() || S.busy;
  }

  async function open(f) {
    if (dirty() && !confirm('Ungespeicherte Änderungen an ' + S.cur.rel + ' verwerfen?')) return;
    try {
      const txt = await read(f['.id']);
      S.cur = f; S.text = txt;
      const ta = $('textarea');
      ta.value = txt; ta.readOnly = f.ro; ta.scrollTop = 0;
      $('#cfmed-name').textContent = f.name;
      root.querySelectorAll('nav div').forEach((d) => d.classList.toggle('akt', d.textContent === f.rel));
      lines(); status(); warnOff();
    } catch (e) { $('pre').textContent = 'FEHLER beim Lesen: ' + e.message; }
  }
  // Datei auf dem Manager geändert, während sie hier offen ist (TODO 102, DT3.1.3) - z.B. trägt cfm-lease (DN1.3) eine
  // Lease von außen in leases.rsc ein. Alle 15 s nachsehen; Hinweis mit Unterschieden und Neu laden. Speichern fragt
  // in dem Fall ohnehin nach (save).
  const warnOff=()=>{const w=$('#cfmed-warn');if(w){w.style.display='';w.textContent='';}};
  async function watch(){
    const c=S.cur,w=$('#cfmed-warn');
    if(!c||c.ro||S.busy||root.style.display==='none'||!w||w.style.display)return;
    const f=await fileByName(c.name).catch(()=>null),t=f&&f['last-modified'];
    if(!t||S.cur!==c||t===c['last-modified']||t===S.ign)return;
    w.append(el('b',{},c.rel+' auf dem Manager geändert'),'('+t+(c.rel==='leases.rsc'?', wohl cfm-lease':'')+(dirty()?'; deine Änderung ist nicht gespeichert':'')+')',
      el('button',{onclick:showExt},'Unterschiede'),el('button',{onclick:loadExt},'Neu laden'),el('button',{onclick:()=>{S.ign=t;warnOff();}},'Ausblenden'));
    w.style.display='flex';
  }
  async function showExt(){
    const f=await fileByName(S.cur.name).catch(()=>null),d=lineDiff(S.text,f?await read(f['.id']):'');
    $('pre').textContent='Auf dem Manager seit dem Laden:\n'+(d||'-')+(dirty()?'\n\nDeine Änderung (nicht gespeichert):\n'+lineDiff(S.text,$('textarea').value):'');
  }
  async function loadExt(){
    const mine=dirty()?lineDiff(S.text,$('textarea').value):'';
    if(mine&&!confirm('Deine Änderung verwerfen? Sie steht danach als Diff unten.'))return;
    S.text=$('textarea').value;
    await reload();
    if(mine)$('pre').textContent='Neu geladen. Deine verworfene Änderung:\n'+mine;
  }
  async function reload() {
    if (dirty() && !confirm('Ungespeicherte Änderungen an ' + S.cur.rel + ' verwerfen und neu laden?')) return;
    if (S.cur) S.text = $('textarea').value;   // die Rückfrage in open() ist damit beantwortet
    await loadList();
    if (S.cur) { const f = S.files.find((x) => x.name === S.cur.name); if (f) await open(f); }
  }

  async function save() {
    if (!dirty() || S.busy) return;
    const txt = $('textarea').value;
    if (bytes(txt) > MAX && !confirm('Die Datei ist größer als ' + MAX + ' Bytes – $cfmRelease weist sie ab. Trotzdem speichern?')) return;
    const out = $('pre');
    try {
      const now = await fileByName(S.cur.name);
      if (!now) throw new Error('Datei gibt es auf dem Manager nicht mehr');
      if (now['last-modified'] !== S.cur['last-modified'] &&
        !confirm(S.cur.rel + ' wurde inzwischen auf dem Manager geändert (' + now['last-modified'] + '), siehe „Unterschiede“. Trotzdem überschreiben?')) return;
      await rest('PATCH', '/file/' + now['.id'], { contents: txt });
      const f = await fileByName(S.cur.name);
      S.cur = { ...S.cur, ...f, rel: S.cur.rel, ro: S.cur.ro };
      S.text = txt;
      let syn = '';
      if (/\.rsc$/.test(S.cur.name)) {
        syn = await exec(':onerror e in={ :local x [:parse [/file/get "' + esc(S.cur.name) + '" contents]]; :put "Syntax ok" } do={ :put ("Syntaxfehler: " . $e) }');
      }
      warnOff();
      out.textContent = 'Gespeichert: ' + S.cur.name + ' (' + bytes(txt) + ' Bytes). ' + syn.trim() +
        '\nWirksam erst mit einem Release; vorher „Prüfen“ und „Probelauf“.';
      await loadList(); status();
    } catch (e) { out.textContent = 'FEHLER beim Speichern: ' + e.message; }
  }

  async function newFile() {
    let rel = prompt('Neue Datei unter ' + S.base + '/work/ (z.B. hosts/ap3.rsc, authorized_keys.anna):');
    if (!rel) return;
    // Hostfiles klein (TODO 103): der Manager sucht hosts/<name>.rsc in Kleinschreibung
    if (/^hosts\//.test(rel)) rel = rel.toLowerCase();
    if (!/^(hosts\/)?[A-Za-z0-9][A-Za-z0-9._-]*$/.test(rel) || /^(lib|roles|web)\//.test(rel)) { alert('Name nicht erlaubt: nur Site-Daten, z.B. hosts/<name>.rsc'); return; }
    try {
      await rest('PUT', '/file', { name: S.base + '/work/' + rel, contents: '' });
      await loadList();
      const f = S.files.find((x) => x.rel === rel);
      if (f) await open(f);
    } catch (e) { $('pre').textContent = 'FEHLER beim Anlegen: ' + e.message; }
  }

  function busy(b) {
    S.busy = b;
    root.querySelectorAll('button[data-cmd]').forEach((x) => { x.disabled = b; });
    status();
  }
  const unsaved = () => dirty() && !confirm('Ungespeicherte Änderungen an ' + S.cur.rel + ' – sie zählen nicht. Trotzdem fortfahren?');

  // ---------- Befehle des Managers ----------
  function check() {
    if (unsaved()) return;
    // Prüfer aus work/ wie $cfmRelease (DG4.1)
    run('Prüfen ($cfmParseWork, $cfmCheck)',
      ':onerror x in={ /import file-name=([$cfmMB] . "/work/lib/mgr-check.rsc") verbose=no } do={}; :global cfmCheck; ' +
      ':local p [$cfmParseWork]; :if ([:len $p] > 0) do={ :put ("Größe/Syntax:" . $p) } else={ :put "Größe und Syntax: ok" }; ' +
      ':local ck [$cfmCheck quiet=yes]; :foreach w in=($ck->"warn") do={ :put ("Warnung: " . $w) }; :foreach x in=($ck->"err") do={ :put ("Fehler: " . $x) }; ' +
      ':foreach x in=($ck->"note") do={ :put ("Hinweis: " . $x) }; ' +
      ':put ([:len ($ck->"err")] . " Fehler, " . [:len ($ck->"warn")] . " Warnungen")',
      ['cfmMB', 'cfmParseWork', 'cfmCheck']);
  }
  function diff() { if (!unsaved()) run('Diff work/ zum letzten Release ($cfmDiff)', '$cfmDiff', ['cfmDiff']); }
  function plan(h) {
    if (unsaved() || !h) return;
    if (!/^[A-Za-z0-9._-]+$/.test(h)) return;
    run('Probelauf $cfmPlan host=' + h, '$cfmPlan host="' + esc(h) + '"', ['cfmPlan']);
  }
  function release(m) {
    if (unsaved()) return;
    m = (m || '').trim();
    // ohne Notiz erst nach eigener Rückfrage (Archiv, Hook und Log zeigen sonst nur die Nummer)
    if (!m && !confirm('Achtung: Die Release-Notiz ist leer.\nArchiv, Git-Hook und Log zeigen dann nur die Versionsnummer.\n\nTrotzdem ohne Notiz releasen?')) return;
    if (!confirm('Release aus work/ erstellen und an Ring 0 verteilen?' + (m ? '\nNotiz: ' + m : '\n(ohne Notiz)'))) return;
    run('Release ($cfmRelease, Ring 0)', '$cfmRelease msg="' + esc(m ? ' ' + m : '') + '"', ['cfmRelease']);
  }
  function promote(r) {
    if (r !== '' && r !== '1' && r !== '2') return;
    if (!confirm((r ? 'Ring ' + r : 'Den nächsten Ring') + ' auf die Version des vorigen Rings heben ($cfmPromote)?\nDie Geräte des Rings bekommen sie sofort per Push.')) return;
    run('Promote ($cfmPromote' + (r ? ' ring=' + r : '') + ')', '$cfmPromote' + (r ? ' ring=' + r : ''), ['cfmPromote']);
  }
  function fleetStatus() { run('Flottenübersicht ($cfmStatus)', '$cfmStatus color=no', ['cfmStatus']); }

  // ---------- Kanalplanung (DT3.5, TODO 96) ----------
  function channels() { run('Kanäle der APs ($cfmChannels)', '$cfmChannels color=no', ['cfmChannels']); }
  // Leiste über der Ausgabe: Band, alle EU-Kanäle, letzte Messung, ein AP; nach dem Lauf je Vorschlag ein Knopf
  function scanBar(hosts) {
    const alt = $('.scanbar');
    if (alt) { alt.remove(); return; }
    const band = el('select', { title: 'Band' }, el('option', { value: '5' }, '5 GHz'), el('option', { value: '6' }, '6 GHz'), el('option', { value: '2' }, '2,4 GHz'));
    const all = el('input', { type: 'checkbox', title: 'alle EU-Kanäle statt des Pools aus wifi.rsc (all=yes, 5/6 GHz)' });
    const dat = el('input', { type: 'checkbox', title: 'mit der letzten Messung rechnen, ohne neuen Scan (data=yes)' });
    const ap = el('select', { title: 'nur dieser AP neu (host=), die übrigen aus der letzten Messung' }, el('option', { value: '' }, 'alle APs'));
    Array.from(hosts.options).forEach((o) => ap.append(el('option', { value: o.value }, o.value)));
    const vor = el('span', { class: 'vor' });
    const go = el('button', { class: 'prim', 'data-cmd': 1 }, 'Scan starten');
    go.addEventListener('click', async () => {
      if (unsaved()) return;
      const b = band.value;
      let cmd = '$cfmWifiScan band=' + b;
      if (all.checked && b !== '2') cmd += ' all=yes';
      if (dat.checked) cmd += ' data=yes';
      else if (ap.value && /^[A-Za-z0-9._-]+$/.test(ap.value)) cmd += ' host="' + esc(ap.value) + '"';
      if (!dat.checked && !confirm('Die APs scannen nacheinander (je Radio ~10 s, verbundene Clients wechseln kurz zum Nachbarn).\nJetzt scannen?')) return;
      vor.textContent = '';
      const out = await run('WLAN-Scan (' + cmd + ')', cmd, ['cfmWifiScan']);
      const ps = cfmRadios.proposals(out);
      if (!ps.length) { vor.textContent = 'kein Vorschlag'; return; }
      ps.forEach((p) => vor.append(el('button', { onclick: () => takeOver(p, b), title: p.line }, '„' + p.name + '“ übernehmen (Kosten ' + p.kosten + ')')));
    });
    const bar = el('div', { class: 'cfmed-bar scanbar' }, el('b', {}, 'WLAN-Scan'), band,
      el('label', {}, all, ' alle EU-Kanäle'), el('label', {}, dat, ' letzte Messung'), ap, go, vor,
      el('button', { onclick: () => bar.remove() }, 'Schließen'));
    $('pre').before(bar);
  }
  // Vorschlag in wifi.rsc im Editor eintragen (nur das gescannte Band je AP), Rückweg als Kommentar; nicht speichern
  async function takeOver(p, band) {
    const f = S.files.find((x) => x.rel === 'wifi.rsc');
    if (!f) { $('pre').textContent += '\nwifi.rsc nicht gefunden'; return; }
    if (!S.cur || S.cur.name !== f.name) await open(f);
    if (!S.cur || S.cur.name !== f.name) return;
    const ta = $('textarea');
    const tag = new Date().toISOString().slice(0, 10);
    let r;
    try { r = cfmRadios.apply(ta.value, p.line, band, tag + ' Kanalvorschlag „' + p.name + '“ ' + band + ' GHz übernommen (cfm-Editor)'); } catch (e) { $('pre').textContent += '\nFEHLER beim Übernehmen: ' + e.message; return; }
    if (!r.changes.length) { $('pre').textContent += '\n\nVorschlag „' + p.name + '“ = laufender Plan in wifi.rsc – nichts zu ändern.'; return; }
    ta.value = r.text;
    lines(); status();
    $('pre').textContent += '\n\nIn wifi.rsc übernommen (noch NICHT gespeichert), Rückweg als Kommentar unter dem Array:\n  ' +
      r.changes.join('\n  ') + '\nWeiter: Speichern (Strg+S), „Prüfen“, „Probelauf“ für den CAPsMAN, „Release (Ring 0)“; meldet der CAPsMAN ' +
      '„CAP-Radio … veraltet“, dort cfm-reprov. DFS-Kanäle senden erst nach der CAC (≥ 60 s).';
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
      if (!j) throw new Error('keine WLAN-Daten vom Manager: ' + clean(t).trim().slice(0, 200));
      d = JSON.parse(j.slice(2));
    } catch (e) { out.textContent = 'FEHLER beim Lesen der WLAN-Daten: ' + e.message; busy(false); return; }
    busy(false);
    const ssids = Array.isArray(d.s) ? {} : (d.s || {});
    const keys = Object.keys(ssids).sort((a, b) => a.localeCompare(b));
    if (!keys.length) { out.textContent = 'Keine SSID in wifi.rsc (v' + d.v + ').'; return; }
    const selS = el('select', {});
    keys.forEach((k) => selS.append(el('option', { value: k }, ssids[k].ssid + ' (' + k + ')')));
    if (ssids.guest) selS.value = 'guest';
    const selP = el('select', {});
    const t1 = el('input', {});
    const hint = el('input', { placeholder: 'z.B. Gültigkeit oder Ansprechpartner' });
    const info = el('div', { class: 'fehler' });
    const druck = el('button', { class: 'prim', onclick: () => window.print() }, 'Drucken / als PDF speichern');
    const vor = el('div', { class: 'vor' });
    const pane = el('div', { class: 'sign' },
      el('div', { class: 'ctl' },
        el('b', {}, 'WLAN-Schild'),
        el('div', {}, 'Stand: Release v' + d.v + ' (was die Geräte ausstrahlen). Passphrase aus dem Vault.'),
        el('label', {}, 'SSID', selS),
        el('label', {}, 'Passphrase', selP),
        el('label', {}, 'Überschrift (deutsch | englisch)', t1),
        el('label', {}, 'Hinweis unten (optional)', hint),
        druck,
        el('button', { onclick: () => pane.remove() }, 'Schließen'),
        info,
        el('div', { style: 'font-size:11px;color:#667' }, 'Im Druckdialog A4, Ränder „keine“, Skalierung 100 %. Das PDF enthält die Passphrase – nicht ins Repo legen.')),
      vor);
    $('main').append(pane);
    const pass = {};
    const fillP = () => {
      const k = selS.value;
      const x = ssids[k];
      selP.textContent = '';
      if (x.only !== 'yes') selP.append(el('option', { value: 'psk.' + k }, 'Passphrase der SSID (psk.' + k + ')'));
      String(x.ppsk || '').split(',').filter(Boolean).forEach((n) => selP.append(el('option', { value: 'ppsk.' + k + '.' + n }, 'PPSK ' + n + ' (ppsk.' + k + '.' + n + ')')));
      t1.value = /gast|guest/i.test(k + ' ' + x.ssid) ? 'Gäste-WLAN | Guest Wi-Fi' : 'WLAN | Wi-Fi';
    };
    const draw = async () => {
      const x = ssids[selS.value];
      const key = selP.value;
      info.textContent = '';
      if (!key && cfmQr.authType(x.sec) !== 'nopass') { info.textContent = 'Keine Passphrase wählbar (ppskOnly ohne ppsk-Eintrag).'; druck.disabled = true; return; }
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
          } catch (e) { info.textContent = 'Vault nicht lesbar: ' + e.message; druck.disabled = true; return; }
        }
        pw = pass[key];
        if (!pw) { info.textContent = 'Vault: cfm:' + key + ' fehlt ($cfmSecret key=' + key + ' value=…)'; }
      }
      const [de, en] = t1.value.includes('|') ? t1.value.split('|').map((z) => z.trim()) : [t1.value.trim(), ''];
      const qr = el('div', { class: 'qr' });
      qr.innerHTML = cfmQr.svg(cfmQr.wifi(x.ssid, pw, typ));
      const unten = el('div', { class: 'unten' },
        el('div', { class: 'lab' }, 'Netzwerk / Network'), el('div', { class: 'wert' }, x.ssid));
      if (typ !== 'nopass') {
        const zeilen = (pw.match(/.{1,24}/g) || ['']).join('\n');
        unten.append(el('div', { class: 'lab' }, 'Passwort / Password'), el('div', { class: 'pw' }, zeilen));
      }
      const blatt = el('div', { class: 'blatt' },
        el('div', { class: 't1' }, de), el('div', { class: 't2' }, en && en !== de ? en : ''), qr,
        el('div', { class: 'scan' }, 'QR-Code mit der Kamera scannen · Scan the QR code with your camera'), unten,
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
    if (dirty() && !confirm('Ungespeicherte Änderungen an ' + S.cur.rel + ' verwerfen?')) return;
    root.style.display = 'none';
  }
  window.__cfmEd = {
    stand: STAND,
    show: () => { root.style.display = 'flex'; },
    drop: () => {
      if (dirty() && !confirm('Neue Fassung des cfm-Editors: ungespeicherte Änderungen an ' + S.cur.rel + ' verwerfen?')) return false;
      if (S.timer) clearInterval(S.timer);
      root.remove();
      return true;
    },
  };
  loginView();
})();
