// cfm on the WebFig login page (DT3.3): delivered by the branding package as a further file of the login page
// (same path as index2.html) and included by index2.html (see index2.fragment.html).
// Button "cfm" next to the login: takes user/password from the login form (#name, #password), logs in by XHR to
// the REST API of the same address (like the loader bookmark, DT3.1.1/DT3.2), loads web/cfm-editor.js, cfm-monitor.js
// or cfm-dns.js from the device (cfm/dl/web/ before cfm/work/web/) and starts them in this page. Loads nothing from
// the internet. Difference to tools/editor/cfm-loader.js: no form of its own (that of the login page is used), errors in
// the #error field of the page, menu in a box of its own below the form.
(() => {
  const APPS = [
    { file: 'cfm-editor.js', title: 'cfm-Editor', note: {%LDR001%}, where: {%LDR002%} },
    { file: 'cfm-monitor.js', title: 'cfm-Monitor', note: {%LDR003%}, where: {%LDR004%} },
    { file: 'cfm-dns.js', title: 'cfm-DNS', note: {%LDR005%}, where: {%LDR006%} },
  ];
  const DIRS = ['cfm/dl/web/', 'cfm/work/web/', 'flash/cfm/work/web/'];
  const $ = (id) => document.getElementById(id);
  const el = (tag, attrs, ...kids) => {
    const e = document.createElement(tag);
    Object.entries(attrs || {}).forEach(([k, v]) => k.startsWith('on') ? e.addEventListener(k.slice(2), v) : e.setAttribute(k, v));
    kids.forEach((k) => e.append(k));
    return e;
  };
  const err = (t) => { const e = $('error'); if (e) e.textContent = t; };

  async function rest(method, path, body) {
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
  async function find(file) {
    for (const d of DIRS) {
      const l = await rest('GET', '/file?.proplist=.id,name,size&name=' + encodeURIComponent(d + file));
      if (l && l[0]) return l[0];
    }
    return null;
  }
  async function start(f) {
    const src = (await rest('POST', '/file/get', { '.id': f['.id'], 'value-name': 'contents' })).ret || '';
    if (src.length < 100) throw new Error({%LDR014 name=f.name%});
    // The login page stays the document; the tools build their interface themselves (position:fixed)
    new Function(src)();
  }
  async function menu() {
    let ident = '';
    try { ident = (await rest('GET', '/system/identity')).name; } catch (e) { restOk(false); err({%BRD001%}); return; }
    const found = await Promise.all(APPS.map((a) => find(a.file)));
    const box = $('cfmbox') || el('div', { id: 'cfmbox' });
    box.replaceChildren(el('b', {}, {%LDR017 ident=ident%}));
    APPS.forEach((a, i) => box.append(found[i]
      ? el('button', { type: 'button', class: 'cfm prim', onclick: () => start(found[i]).catch((e) => err({%BRD002 message=e.message%})) }, a.title, el('br'), el('small', {}, a.note))
      : el('button', { type: 'button', class: 'cfm', disabled: '', title: a.where }, a.title, el('br'), el('small', {}, {%LDR016 where=a.where%}))));
    if (!found.some(Boolean)) box.append(el('small', {}, {%BRD003%}));
    ($('login') || document.body).after(box);
    const n = found.filter(Boolean);
    if (n.length === 1) start(n[0]).catch((e) => err({%BRD002 message=e.message%}));
  }
  async function go(ev) {
    ev.preventDefault();
    err('');
    if (!restOk()) {
      const u = ($('name') || {}).value || '', p = ($('password') || {}).value || '';
      const st = await xhrLogin(u, p);
      if (st !== 200) { err({%BRD004 x=(st || {%LDR100%})%}); return; }
      restOk(true);
      try { sessionStorage.setItem('cfmRestUser', u); } catch (e) { /* without the marker cfm-DNS asks itself */ }
    }
    menu().catch((e) => err({%BRD002 message=e.message%}));
  }
  function init() {
    const form = $('login');
    if (!form || $('cfmbtn')) return;
    // Button behind the login button of the page; type=button, so that it does not submit the form
    form.append(el('button', { id: 'cfmbtn', type: 'button', class: 'cfm', onclick: go, title: {%BRD005%} }, 'cfm'));
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
