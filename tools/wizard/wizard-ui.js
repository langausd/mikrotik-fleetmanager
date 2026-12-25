// cfm-Wizard – Oberfläche (TODO 113, DT2.10, DT2.11). Daten: window.CFM_WIZ_DATA (build.py), Kern: wizard-core.js.
// Der Bearbeitungsstand ist eine wizard.json im Rohzustand; Prüfung und Erzeugen arbeiten auf normalize(st).
(function () {
  "use strict";
  const C = window.cfmWizardCore, D = window.CFM_WIZ_DATA;
  const KEY = "cfm-wizard-state", UIKEY = "cfm-wizard-ui";
  const STEPS = ["start", "net", "dev", "wifi", "extra", "check"];
  const STEP_T = { start: "WIZ201", net: "WIZ202", dev: "WIZ203", wifi: "WIZ204", extra: "WIZ205", check: "WIZ206" };
  const STATE_T = { new: "WIZ240", reset: "WIZ241", keep: "WIZ242", foreign: "WIZ243" };
  const ZONE_T = { lan: "WIZ225", iot: "WIZ226", guest: "WIZ227", mgmt: "WIZ228" };
  // Einsteigerpfad: Rollen als Auswahl statt sechs Kästchen (andere Kombinationen nur unter „Alle Optionen“)
  const ROLE_PRESETS = [["router", "WIZ341"], ["switch", "WIZ342"], ["ap", "WIZ343"], ["router,switch,manager", "WIZ344"],
    ["switch,manager", "WIZ345"], ["manager", "WIZ346"]];
  // Fehler-ID -> Feld (data-k), damit das Feld rot umrandet wird
  const FIELD = { WIZ001: "site", WIZ003: "mgmtVlan", WIZ004: "prefix", WIZ005: "prefix", WIZ007: "user", WIZ016: "user",
    WIZ008: "mgmtExtra", WIZ018: "wg", WIZ040: "country", WIZ046: "syslog", WIZ047: "notify", WIZ048: "snmpfrom" };
  const DEVF = { WIZ020: "dname", WIZ023: "dring", WIZ024: "dip", WIZ025: "dip", WIZ026: "dip", WIZ027: "duplink",
    WIZ028: "dpeer", WIZ029: "dpeerport", WIZ032: "dwanif", WIZ033: "dwangw", WIZ034: "dports" };
  const VLF = { WIZ010: "vid", WIZ011: "vname", WIZ013: "dhcp", WIZ014: "vnet", WIZ015: "vnet" };
  const SSF = { WIZ017: "sname", WIZ042: "skey", WIZ043: "sname", WIZ044: "svlan", WIZ045: "sband" };
  const OTF = { WIZ376: "okey", WIZ377: "otype", WIZ378: "och", WIZ379: "oen", WIZ380: "onear" };

  const MODEKEY = "cfm-wizard-mode";
  const store = {
    get(k) { try { return window.localStorage.getItem(k); } catch (e) { return null; } },
    set(k, v) { try { window.localStorage.setItem(k, v); } catch (e) { /* ohne Speicher weiter */ } },
    del(k) { try { window.localStorage.removeItem(k); } catch (e) { /* egal */ } },
  };
  let ui = store.get(UIKEY) || ((navigator.language || "").toLowerCase().startsWith("de") ? "de" : "en");
  if (!D.langs.includes(ui)) ui = D.langs[0];
  const T = (id, kw) => {
    const t = (D.texts[ui] || {})[id] || D.texts.de[id];
    return t === undefined ? id : C.fmt(t, kw || {});
  };
  // einfach (Einsteiger) oder alle Optionen; wer schon einen Stand im Browser hat, behält die volle Ansicht
  let mode = store.get(MODEKEY) || (store.get(KEY) ? "expert" : "simple");
  const simple = () => mode === "simple";
  let step = STEPS.includes((window.location.hash || "").slice(1)) ? window.location.hash.slice(1) : "start";
  let notes = [];      // Meldungen der letzten Einlese-Aktion
  let preview = "ONBOARDING.md";
  // Antworten des Schnellstarts (nur in dieser Sitzung)
  // access: wie der Einsteiger verwaltet – bewusst ohne Vorgabe, er wählt selbst (Nutzer 2026-12-10)
  const qs = { layout: "switch", aps: 2, user: "", ssid: "", guest: true, iot: false, access: "", pcIp: "", wg: false };
  let qsNote = "";
  const ACCESS_T = { port: ["WIZ360", "WIZ364"], lanpc: ["WIZ361", "WIZ365"], lan: ["WIZ362", "WIZ366"],
    mgmt: ["WIZ363", "WIZ367"] };

  function today() {
    if (window.CFM_WIZ_TODAY) return window.CFM_WIZ_TODAY;
    const d = new Date(), z = (n) => String(n).padStart(2, "0");
    return d.getFullYear() + "-" + z(d.getMonth() + 1) + "-" + z(d.getDate());
  }

  function fresh() {
    return C.normalize({
      lang: ui, site: "site-a",
      net: { mgmtVlan: 10, prefix: "192.168.10", gw: 1 },
      admin: { user: "", mgmtExtra: [] },
      vlans: [{ vid: 20, name: "LAN", zone: "lan", dhcp: "100-200" },
        { vid: 30, name: "IOT", zone: "iot", dhcp: "100-200", isolate: true },
        { vid: 40, name: "GAST", zone: "guest", dhcp: "100-200" }],
      devices: [{ name: "cm1", role: "switch,manager", ring: 2, ip: "192.168.10.2", state: "new", uplink: "ether1" }],
      wifi: { country: "Germany", ssids: [{ key: "main", ssid: "", vlan: 20, bands: "2,5" },
        { key: "guest", ssid: "", vlan: 40, bands: "2,5", isolation: true }], others: [] },
    });
  }
  let st;
  try { st = JSON.parse(store.get(KEY) || "null"); } catch (e) { st = null; }
  st = st ? C.normalize(st) : fresh();

  // ------------------------------------------------------------ DOM-Hilfen
  function h(tag, attrs) {
    const e = document.createElement(tag);
    for (const k in attrs || {}) {
      const v = attrs[k];
      if (v === undefined || v === null || v === false) continue;
      if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
      else if (k === "class") e.className = v;
      else if (k === "value") e.value = v;
      else if (k === "checked") e.checked = !!v;
      else if (k === "html") e.innerHTML = v;
      else e.setAttribute(k, v === true ? "" : v);
    }
    for (let i = 2; i < arguments.length; i++) add(e, arguments[i]);
    return e;
  }
  function add(e, c) {
    if (c === undefined || c === null || c === false) return;
    if (Array.isArray(c)) { c.forEach((x) => add(e, x)); return; }
    e.append(c.nodeType ? c : String(c));
  }
  const $ = (s) => document.querySelector(s);

  function save() { store.set(KEY, JSON.stringify(st)); }
  function changed(full) {
    if (full) neighbors();
    save();
    if (full) render(); else status();
  }
  // Textfeld an obj[key]; num = als Zahl speichern, wenn es eine ist; full = danach neu zeichnen (beim Verlassen)
  function inp(obj, key, o) {
    o = o || {};
    return h("input", {
      type: "text", value: obj[key] === undefined ? "" : String(obj[key]), placeholder: o.ph || "", class: o.cls,
      "data-k": o.id, size: o.size, spellcheck: "false", autocomplete: "off",
      oninput: (ev) => { const v = ev.target.value; obj[key] = o.num && /^\d+$/.test(v.trim()) ? +v.trim() : v; changed(false); },
      onchange: o.full ? () => changed(true) : null,
    });
  }
  function chk(obj, key, label, full, id) {
    return h("label", { class: "chk" },
      h("input", { type: "checkbox", checked: !!obj[key], "data-k": id,
        onchange: (ev) => { obj[key] = ev.target.checked; changed(full); } }), " ", label);
  }
  function sel(obj, key, opts, full, id) {
    return h("select", { "data-k": id, onchange: (ev) => { const v = ev.target.value; obj[key] = /^\d+$/.test(v) ? +v : v; changed(full); } },
      opts.map(([v, l]) => h("option", { value: v, selected: String(obj[key]) === String(v) ? "selected" : null }, l)));
  }
  const field = (label, input, hint) => h("div", { class: "field" }, h("label", null, label), input,
    hint ? h("div", { class: "hint" }, hint) : null);
  const btn = (label, fn, cls, id) => h("button", { type: "button", class: cls || "", onclick: fn, "data-k": id }, label);

  // ------------------------------------------------------------ Prüfen
  const norm = () => { const w = C.normalize(st); w.date = today(); return w; };
  const errors = () => C.validate(norm(), D.langs);

  function status() {
    portLists();
    const e = errors(), per = {};
    e.forEach((x) => { per[x[2]] = (per[x[2]] || 0) + 1; });
    document.querySelectorAll("nav.steps button").forEach((b) => {
      const n = per[b.dataset.step] || 0, badge = b.querySelector(".badge");
      badge.textContent = n ? String(n) : "";
      badge.style.display = n ? "" : "none";
    });
    const s = $("#errcount");
    if (s) s.textContent = e.length ? T("WIZ290", { n: e.length }) : T("WIZ291");
    const box = $("#steperrs");
    if (box) {
      const mine = e.filter((x) => x[2] === step);
      const ul = box.querySelector("ul");
      ul.textContent = "";
      mine.forEach(([id, kw]) => ul.append(h("li", null, T(id, kw))));
      box.style.display = mine.length ? "" : "none";
    }
    marks(e);
  }
  function fieldOf(w, id, kw) {
    if (FIELD[id]) return FIELD[id];
    if (id === "WIZ006") return kw.g === w.net.gw ? "gw" : "";
    if (id === "WIZ035") {
      const i = w.devices.findIndex((d) => d.name === kw.n);
      if (i < 0) return "";
      const d = w.devices[i];
      return (kw.p === "portDefault" ? "dportdef" : kw.p === d.uplink ? "dupprof" : "dports") + i;
    }
    let i = -1, f = "";
    if (DEVF[id]) { f = DEVF[id]; i = w.devices.findIndex((d) => d.name === kw.n); }
    else if (VLF[id]) { f = VLF[id]; i = w.vlans.findIndex((v) => v.vid === kw.v); }
    else if (SSF[id]) { f = SSF[id]; i = w.wifi.ssids.findIndex((x) => x.key === kw.k); }
    else if (OTF[id]) { f = OTF[id]; i = w.wifi.others.findIndex((x) => x.key === kw.k); }
    return i < 0 ? "" : f + i;
  }
  function marks(e) {
    document.querySelectorAll(".bad").forEach((x) => x.classList.remove("bad"));
    const w = C.normalize(st);
    for (const [id, kw] of e) {
      const k = fieldOf(w, id, kw), el = k && document.querySelector('[data-k="' + k + '"]');
      if (el) el.classList.add("bad");
    }
  }

  // ------------------------------------------------------------ Einlesen
  function readFiles(files, fn) {
    [...files].forEach((f) => {
      const r = new FileReader();
      r.onload = () => fn(f.name, String(r.result));
      r.readAsText(f);
    });
  }
  // wizard.json oder NetBox-Export (gleiches Format): vorhandene Teile ersetzen
  function loadJson(name, text) {
    let j;
    try { j = JSON.parse(text); } catch (e) { notes = [T("WIZ270", { f: name, e: e.message })]; render(); return; }
    const raw = Object.assign({}, st);
    for (const k of ["site", "lang", "net", "admin", "vlans", "devices", "wifi", "extras"]) {
      if (j[k] !== undefined) raw[k] = j[k];
    }
    st = C.normalize(raw);
    notes = [T(j.source === "netbox" ? "WIZ271" : "WIZ272", { f: name, n: st.devices.length, v: st.vlans.length })];
    changed(true);
  }
  // Laufender Gerätepark (TODO 121): was die Exporte zeigen und die Site nicht speichert – Portnamen und Nachbarn je
  // Gerät, die gefundenen VLANs (zum Zuordnen). Bleibt im Browser, bis eine neue Datei es überschreibt.
  const FKEY = "cfm-wizard-found";
  let found;
  try { found = JSON.parse(store.get(FKEY) || "null"); } catch (e) { found = null; }
  found = Object.assign({ ports: {}, nb: {}, vlans: [], done: [] }, found || {});
  const fmap = {};     // Auswahl im Kasten „Gefundene VLANs zuordnen“
  // /export terse oder Sammeldatei: Geräte anlegen oder ergänzen (Zustand Bestand), fehlende VLANs dazu
  function loadExport(name, text) {
    const parts = C.splitBundle(text);
    if (parts.length > 1) notes.push(T("WIZ186", { f: name, n: parts.length }));
    for (const p of parts) importOne(parts.length > 1 ? name + " " + p.label : name, p.label, p.text);
    changed(true);
  }
  // Uplinks aus den Nachbarn (auch später, sobald Router oder Manager feststehen), dann Kabel-Ports (121.3, 121.5)
  function neighbors() {
    const n = found.done.length, set = C.applyNeighbors(st, found.nb, found.done);
    if (set.length) notes.push(T("WIZ185", { list: set.join(", ") }));
    if (found.done.length !== n || set.length) store.set(FKEY, JSON.stringify(found));
    C.absorbLinks(st);
  }
  function importOne(name, label, text) {
    let n = C.normalize(st).net;
    const r = C.parseExport(text, n.mgmtVlan, n.prefix);
    // MGMT am Namen erkannt und das eingestellte MGMT-VLAN gibt es hier nicht: das gefundene übernehmen (121.2)
    if (r.mgmt && r.mgmt.vid !== n.mgmtVlan && !r.vlans.some((v) => v.vid === n.mgmtVlan)) {
      C.mapVlans(st, [[r.mgmt, "mgmt"]]);
      notes.push(T("WIZ183", { f: name, v: r.mgmt.vid, n: r.mgmt.name, p: r.mgmt.net ? " (" + r.mgmt.net + ")" : "" }));
      n = C.normalize(st).net;
    }
    const byIp = label && st.devices.find((x) => x.ip === label);
    if (!r.name) r.name = byIp ? byIp.name : (label ? "dev-" + label : name.replace(/\.[^.]*$/, "")).replace(/[^A-Za-z0-9_-]/g, "-");
    let d = st.devices.find((x) => x.name.toLowerCase() === r.name.toLowerCase());
    if (!d) {
      d = C.normalize({ devices: [{ name: r.name, role: r.role, ring: 1, state: "keep" }] }).devices[0];
      st.devices.push(d);
    } else if (d.state === "new") d.state = "keep";
    if (r.model) d.model = r.model;
    if (r.serial) d.serial = r.serial;
    if (r.ip) d.ip = r.ip;
    // Kabel-Ports behalten ihr Profil (absorbLinks macht daraus das Uplink-Profil, 121.3); die übrigen ggf. über
    // portDefault (121.4)
    const link = new Set([d.uplink].concat(st.devices.filter((c) => c.peer === d.name).map((c) => c.peerPort)));
    const rest = r.ports.filter((p) => !link.has(p.port));
    const sug = !d.portDefault && C.suggestPortDefault(rest, r.bare);
    if (sug) {
      d.portDefault = sug.def;
      notes.push(T("WIZ184", { n: d.name, p: sug.def, k: sug.n }));
    } else if (r.bare.length && rest.length > 1) notes.push(T("WIZ194", { n: d.name, list: r.bare.join(", ") }));
    d.ports = r.ports.filter((p) => link.has(p.port) || p.profile !== d.portDefault);
    let nv = 0;
    for (const v of r.vlans) {
      const same = st.vlans.find((x) => +x.vid === v.vid);
      if (same && v.net && !same.net) Object.assign(same, { net: v.net, gw: v.gw });
      if (v.vid === n.mgmtVlan || v.vid === C.ONB_VLAN || same) continue;
      st.vlans.push({ vid: v.vid, name: v.name, zone: "lan", net: v.net, gw: v.gw, dhcp: "", isolate: false });
      if (!found.vlans.includes(v.vid)) found.vlans.push(v.vid);
      nv++;
    }
    const nb = C.parseNeighbors(text);
    found.nb[d.name] = nb;
    found.ports[d.name] = r.ifaces.concat(nb.map((x) => x.port).filter((p) => !r.ifaces.includes(p) && !r.vifs.includes(p) &&
      !/^(vlan|bridge)/i.test(p))).filter((p, i, a) => a.indexOf(p) === i);
    store.set(FKEY, JSON.stringify(found));
    notes.push(T("WIZ273", { f: name, n: d.name, p: r.ports.length, v: nv, i: r.ip || "-" }));
  }

  // Gefundene VLANs einem VLAN der Vorlage oder MGMT zuordnen (TODO 121.2); Vorschlag am Namen
  function foundBox() {
    const w = C.normalize(st), fv = new Set(found.vlans);
    const mine = w.vlans.filter((v) => fv.has(v.vid)), tpl = w.vlans.filter((v) => !fv.has(v.vid));
    if (!mine.length || !tpl.length && !mine.some((v) => /mgmt|management/i.test(v.name))) return null;
    const KW = { lan: /^(lan|daten|data|office|b(ue|ü)ro|intern)/i, guest: /(gast|gäst|gaest|guest)/i, iot: /iot/i };
    const taken = new Set(Object.values(fmap).map(String));
    for (const v of mine) {
      if (v.vid in fmap) continue;
      let g = /mgmt|management/i.test(v.name) ? "mgmt" : "";
      if (!g) {
        const t = tpl.find((x) => !taken.has(String(x.vid)) && (x.name.toLowerCase() === v.name.toLowerCase() ||
          (KW[x.zone] && KW[x.zone].test(v.name))));
        if (t) g = String(t.vid);
      }
      fmap[v.vid] = g;
      if (g) taken.add(g);
    }
    const opts = [["", T("WIZ189")], ["mgmt", T("WIZ190", { v: w.net.mgmtVlan })]]
      .concat(tpl.map((t) => [String(t.vid), T("WIZ191", { n: t.name, v: t.vid })]));
    return h("div", { class: "card", id: "foundvlans" }, h("h4", null, T("WIZ187")), h("p", { class: "hint" }, T("WIZ188")),
      h("table", { class: "tbl" }, mine.map((v) => h("tr", null, h("td", null, v.vid + " " + v.name),
        h("td", null, sel(fmap, String(v.vid), opts, false, "fmap" + v.vid))))),
      btn(T("WIZ192"), () => {
        const maps = [], seen = new Set();
        for (const v of mine) {
          const to = String(fmap[v.vid] || "");
          if (!to || seen.has(to)) continue;
          seen.add(to);
          maps.push([v, to === "mgmt" ? "mgmt" : +to]);
        }
        C.mapVlans(st, maps);
        found.vlans = found.vlans.filter((x) => !maps.some(([v]) => v.vid === x));
        maps.forEach(([v]) => { delete fmap[v.vid]; });
        store.set(FKEY, JSON.stringify(found));
        notes = [T("WIZ193", { n: maps.length })];
        changed(true);
      }, "primary", "fmapgo"));
  }

  // bekannte Portnamen als Auswahl an Uplink und Port dort (TODO 121.4)
  function portLists() {
    st.devices.forEach((d, i) => {
      for (const [k, dev] of [["duplink" + i, d.name], ["dpeerport" + i, d.peer]]) {
        const el = document.querySelector('[data-k="' + k + '"]'), list = found.ports[dev];
        if (!el || !list || !list.length) continue;
        const id = "pl-" + dev;
        let dl = document.getElementById(id);
        if (!dl) { dl = h("datalist", { id: id }); document.body.append(dl); }
        if (dl.childElementCount !== list.length) { dl.textContent = ""; list.forEach((p) => dl.append(h("option", { value: p }))); }
        el.setAttribute("list", id);
      }
    });
  }

  // ------------------------------------------------------------ Vorschläge
  function suggestIp(d) {
    const w = C.normalize(st), dn = w.devices.find((x) => x.name === d.name) || C.normalize({ devices: [d] }).devices[0];
    const hint = C.ipHint(w, dn);
    if (hint) return hint;
    const used = new Set(w.devices.filter((x) => x.name !== d.name).map((x) => x.ip));
    const rs = C.roles(dn);
    const start = rs.includes("manager") ? 2 : rs.includes("manager-backup") ? 3 : rs.includes("ap") ? 31 :
      rs.includes("capsman") ? 11 : 21;
    for (let i = start; i < 250; i++) {
      const ip = w.net.prefix + "." + i;
      if (!used.has(ip) && i !== w.net.gw) return ip;
    }
    return "";
  }

  // Router brauchen eine feste Adresse (Gateway bzw. .250 + routerId, WIZ026): nach jeder Änderung an Rollen,
  // Reihenfolge oder Geräten nachziehen. Ein Gerät, das kein Router mehr ist, gibt die Router-Adresse ab.
  function fixIps(changedDev) {
    const w = C.normalize(st);
    st.devices.forEach((d, i) => { const hint = C.ipHint(w, w.devices[i]); if (hint) d.ip = hint; });
    const d = changedDev;
    if (!d || C.ipHint(w, w.devices[st.devices.indexOf(d)] || {}) || d.state === "foreign") return;
    const host = +(String(d.ip).split(".")[3] || 0);
    const taken = st.devices.some((x) => x !== d && x.ip === d.ip);
    if (!d.ip || host === w.net.gw || host > 250 || taken) d.ip = suggestIp(d);
  }
  // erster freier Port an der Gegenstelle (ether2 …), damit Einsteiger nicht zählen müssen
  function freePort(peerName, self) {
    const w = C.normalize(st), p = w.devices.find((x) => x.name === peerName);
    if (!p) return "";
    const used = new Set([p.uplink, p.wan.if].concat(p.ports.map((x) => x.port),
      w.devices.filter((c) => c.peer === p.name && c.name !== self).map((c) => c.peerPort)));
    for (let i = 2; i < 64; i++) if (!used.has("ether" + i)) return "ether" + i;
    return "";
  }
  function nextName(prefix) {
    const names = new Set(st.devices.map((d) => String(d.name).toLowerCase()));
    let i = 1;
    while (names.has(prefix + i)) i++;
    return prefix + i;
  }
  function roleText(role) {
    const p = ROLE_PRESETS.find(([r]) => r === role);
    return p ? T(p[1]) : role;
  }
  function addDevice(role) {
    const w = C.normalize(st), mgr = C.primary(w);
    const peer = mgr ? mgr.name : "";
    const d = C.normalize({ devices: [{ name: nextName(role === "ap" ? "ap" : "sw"), role: role, ring: 1, state: "new",
      uplink: "ether1", peer: peer, peerPort: peer ? freePort(peer) : "" }] }).devices[0];
    st.devices.push(d);
    d.ip = suggestIp(d);
    changed(true);
  }
  // Schnellstart (Einsteigerpfad): aus wenigen Antworten eine vollständige Site
  function quickstart() {
    const same = (x) => { const n = C.normalize(x); n.site = ""; n.lang = ""; return C.dumps(n); };
    const pc = String(qs.pcIp).trim();
    if (!qs.access || (qs.access === "lanpc" && !/^\d{1,3}(\.\d{1,3}){3}(\/\d{1,2})?$/.test(pc))) {
      qsNote = T(qs.access ? "WIZ365" : "WIZ357");
      render();
      return;
    }
    qsNote = "";
    if (same(st) !== same(fresh()) && !window.confirm(T("WIZ334"))) return;
    const name = String(qs.ssid).trim();
    st = C.quickstart(Object.assign({}, qs, { site: st.site, lang: st.lang,
      guestSsid: name ? name + "-" + T("WIZ336") : "", iotSsid: name ? name + "-IoT" : "" }));
    notes = [T("WIZ335", { n: st.devices.length })];
    step = "check";
    changed(true);
  }

  // ------------------------------------------------------------ Schritte
  function stepStart() {
    return [
      h("p", { class: "lead" }, T("WIZ210")),
      h("div", { class: "grid2" },
        field(T("WIZ211"), inp(st, "site", { id: "site", ph: "site-a" }), T("WIZ212")),
        field(T("WIZ213"), sel(st, "lang", D.langs.map((l) => [l, l === "de" ? "Deutsch" : l === "en" ? "English" : l]), false, "lang"), T("WIZ214"))),
      h("div", { class: "card qs" }, h("h4", null, T("WIZ323")), h("p", null, T("WIZ324")),
        h("div", { class: "grid2" },
          field(T("WIZ325"), sel(qs, "layout", [["switch", T("WIZ327")], ["router", T("WIZ326")]], false, "qslayout")),
          field(T("WIZ328"), inp(qs, "aps", { num: true, size: 3, id: "qsaps" }), T("WIZ337"))),
        h("div", { class: "grid2" },
          field(T("WIZ237"), inp(qs, "user", { id: "qsuser", ph: "netadmin" }), T("WIZ238")),
          field(T("WIZ329"), inp(qs, "ssid", { id: "qsssid" }))),
        h("div", { class: "field" }, chk(qs, "guest", T("WIZ330"), false, "qsguest"), h("br"),
          chk(qs, "iot", T("WIZ331"), false, "qsiot")),
        h("div", { class: "grid2" },
          field(T("WIZ358"), sel(qs, "access", [["", T("WIZ359")]].concat(C.QS_ACCESS.map((a) => [a, T(ACCESS_T[a][0])])),
            true, "qsaccess"), qs.access ? T(ACCESS_T[qs.access][1], { ip: "192.168.10.240" }) : T("WIZ374")),
          qs.access === "lanpc" ? field(T("WIZ368"), inp(qs, "pcIp", { id: "qspcip", ph: "192.168.20.50" })) : h("span")),
        h("div", { class: "field" }, chk(qs, "wg", T("WIZ369"), false, "qswg")),
        qsNote && (!qs.access || qs.access === "lanpc") ? h("p", { class: "warn", id: "qsnote" }, qsNote) : null,
        h("p", { class: "hint" }, T("WIZ339")),
        btn(T("WIZ333"), quickstart, "primary", "qsgo")),
      h("h3", null, T("WIZ215")),
      h("div", { class: "cards" },
        h("div", { class: "card" }, h("h4", null, T("WIZ216")), h("p", null, T("WIZ217")),
          btn(T("WIZ218"), () => { step = "net"; render(); }, "primary")),
        h("div", { class: "card" }, h("h4", null, T("WIZ219")), h("p", { html: T("WIZ220") }),
          h("input", { type: "file", multiple: true, accept: ".rsc,.txt", "data-k": "export",
            onchange: (ev) => { notes = []; readFiles(ev.target.files, loadExport); } })),
        h("div", { class: "card" }, h("h4", null, T("WIZ221")), h("p", { html: T("WIZ222") }),
          h("input", { type: "file", accept: ".json", "data-k": "json",
            onchange: (ev) => readFiles(ev.target.files, loadJson) }))),
      notes.length ? h("ul", { class: "notes" }, notes.map((n) => h("li", null, n))) : null,
      foundBox(),
      h("p", { class: "hint" }, T("WIZ223")),
      btn(T("WIZ224"), () => { if (window.confirm(T("WIZ229"))) { st = fresh(); notes = []; store.del(KEY); changed(true); } }, "subtle"),
    ];
  }

  function stepNet() {
    const ex = { v: st.admin.mgmtExtra.join(", ") };
    const exIn = h("input", { type: "text", value: ex.v, "data-k": "mgmtExtra", placeholder: "192.168.20.50/32",
      oninput: (ev) => { st.admin.mgmtExtra = ev.target.value.split(/[\s,;]+/).filter((x) => x); changed(false); } });
    const zones = C.ZONES.map((z) => [z, T(ZONE_T[z])]);
    const sv = simple() && st.vlans.every((v) => !v.net);   // Einsteiger: DHCP und Trennen nach Vorgabe
    const rows = st.vlans.map((v, i) => h("tr", null,
      h("td", null, inp(v, "vid", { num: true, size: 5, id: "vid" + i })),
      h("td", null, inp(v, "name", { size: 10, id: "vname" + i })),
      h("td", null, sel(v, "zone", zones, false, "zone" + i)),
      sv ? null : h("td", null, inp(v, "dhcp", { size: 9, ph: "100-200", id: "dhcp" + i })),
      sv ? null : h("td", { class: "c" }, h("input", { type: "checkbox", checked: v.isolate, onchange: (ev) => { v.isolate = ev.target.checked; changed(false); } })),
      sv ? null : h("td", null, inp(v, "net", { size: 15, ph: T("WIZ236"), id: "vnet" + i })),
      h("td", null, btn("✕", () => { st.vlans.splice(i, 1); changed(true); }, "subtle", "vdel" + i))));
    // Admin-PC im LAN: Netz mit einem Klick in mgmtExtra (sonst sperrt sich aus, wer nicht im MGMT-VLAN hängt)
    const w = C.normalize(st);
    const lanBoxes = w.vlans.filter((v) => v.zone === "lan" && v.vid <= 255).map((v) => {
      const net = v.net || "192.168." + v.vid + ".0/24";
      const on = st.admin.mgmtExtra.includes(net);
      return h("label", { class: "chk" }, h("input", { type: "checkbox", checked: on, "data-k": "lanadm" + v.vid,
        onchange: (ev) => {
          st.admin.mgmtExtra = st.admin.mgmtExtra.filter((x) => x !== net);
          if (ev.target.checked) st.admin.mgmtExtra.push(net);
          changed(true);
        } }), " ", T("WIZ338", { n: v.name, v: v.vid, net: net }));
    });
    // Management-Port am Primary-Manager (access:<MGMT-VLAN>) für einen PC ohne VLAN-Tagging
    const mgr = C.primary(w), mprof = "access:" + w.net.mgmtVlan;
    const mp = C.mgmtPorts(w)[0];
    const mgrRaw = mgr ? st.devices[w.devices.indexOf(mgr)] : null;
    const portBox = mgr ? h("label", { class: "chk" }, h("input", { type: "checkbox", checked: !!mp, "data-k": "mgmtport",
      onchange: (ev) => {
        st.devices.forEach((d) => { d.ports = (d.ports || []).filter((x) => x.profile !== mprof); });
        if (ev.target.checked) mgrRaw.ports.push({ port: freePort(mgr.name), profile: mprof });
        changed(true);
      } }), " ", T("WIZ371", { port: mp ? mp[1] : freePort(mgr.name), dev: mp ? mp[0].name : mgr.name })) : null;
    const wgBox = h("label", { class: "chk" }, h("input", { type: "checkbox", checked: !!st.admin.wg, "data-k": "wg",
      onchange: (ev) => { st.admin.wg = ev.target.checked; changed(true); } }), " ", T("WIZ369"));
    const hide = simple() && st.net.mgmtVlan === 10 && st.net.prefix === "192.168.10" && st.net.gw === 1 &&
      w.net.domain === "internal";
    return [
      h("p", { class: "lead" }, simple() ? T("WIZ340") : T("WIZ230")),
      hide ? h("p", { class: "hint" }, T("WIZ356")) : h("div", { class: "grid3" },
        field(T("WIZ231"), inp(st.net, "mgmtVlan", { num: true, id: "mgmtVlan" })),
        field(T("WIZ232"), inp(st.net, "prefix", { ph: "192.168.10", id: "prefix" }), T("WIZ233")),
        field(T("WIZ234"), inp(st.net, "gw", { num: true, id: "gw" }), T("WIZ235"))),
      h("div", { class: "grid3" },
        field(T("WIZ237"), inp(st.admin, "user", { id: "user", ph: "netadmin" }), T("WIZ238")),
        hide ? null : field(T("WIZ245"), inp(st.net, "domain", { id: "domain" }), T("WIZ246"))),
      h("h3", null, T("WIZ370")),
      h("p", { class: "hint" }, T("WIZ374")),
      h("div", { class: "access" },
        portBox, portBox ? h("div", { class: "hint" }, T("WIZ364", { ip: w.net.prefix + ".240" })) : null,
        lanBoxes.length ? h("div", null, lanBoxes) : null,
        field(T("WIZ239"), exIn, T("WIZ244")),
        wgBox),
      h("h3", null, T("WIZ247")),
      h("p", { class: "hint" }, T("WIZ248", { mv: st.net.mgmtVlan })),
      h("table", { class: "tbl" },
        h("tr", null, (sv ? [T("WIZ249"), T("WIZ250"), T("WIZ251"), ""] :
          [T("WIZ249"), T("WIZ250"), T("WIZ251"), T("WIZ252"), T("WIZ253"), T("WIZ254"), ""]).map((x) => h("th", null, x))),
        rows),
      btn(T("WIZ255"), () => {
        const used = new Set(st.vlans.map((v) => +v.vid).concat([+st.net.mgmtVlan, 88]));
        let vid = 50;
        while (used.has(vid)) vid += 10;
        st.vlans.push({ vid: vid, name: "V" + vid, zone: "lan", net: "", gw: 1, dhcp: "", isolate: false });
        changed(true);
      }, "", "vadd"),
    ];
  }

  function deviceCard(d, i) {
    const names = st.devices.filter((x) => x !== d).map((x) => x.name).filter((x) => x);
    const old = d.name;
    const nameIn = h("input", { type: "text", value: d.name, "data-k": "dname" + i, size: 12,
      oninput: (ev) => { d.name = ev.target.value; changed(false); },
      onchange: () => { st.devices.forEach((x) => { if (x.peer === old && old) x.peer = d.name; }); changed(true); } });
    const head = h("div", { class: "dhead" }, h("strong", null, "#" + (i + 1)), nameIn,
      h("select", { "data-k": "dstate" + i, onchange: (ev) => { d.state = ev.target.value; fixIps(d); changed(true); } },
        C.STATES.map((s) => h("option", { value: s, selected: d.state === s ? "selected" : null }, T(STATE_T[s])))),
      h("span", { class: "grow" }),
      btn("↑", () => { if (i > 0) { st.devices.splice(i - 1, 0, st.devices.splice(i, 1)[0]); fixIps(); changed(true); } }, "subtle"),
      btn("↓", () => { if (i < st.devices.length - 1) { st.devices.splice(i + 1, 0, st.devices.splice(i, 1)[0]); fixIps(); changed(true); } }, "subtle"),
      btn("✕", () => { st.devices.splice(i, 1); fixIps(); changed(true); }, "subtle", "ddel" + i));
    if (d.state === "foreign") return h("div", { class: "dev foreign" }, head, h("p", { class: "hint" }, T("WIZ256")));
    const rs = new Set(d.role.split(",").map((x) => x.trim()).filter((x) => x));
    const role0 = C.ROLES.filter((x) => rs.has(x)).join(",");
    const roleBox = simple() && ROLE_PRESETS.some(([r]) => r === role0) ?
      h("select", { "data-k": "drole" + i, onchange: (ev) => { d.role = ev.target.value; fixIps(d); changed(true); } },
        ROLE_PRESETS.map(([r, t]) => h("option", { value: r, selected: r === role0 ? "selected" : null }, T(t)))) :
      h("div", { class: "roles" }, C.ROLES.map((r) => h("label", { class: "chk" },
        h("input", { type: "checkbox", checked: rs.has(r), "data-k": "role" + i + r, onchange: (ev) => {
          if (ev.target.checked) rs.add(r); else rs.delete(r);
          d.role = C.ROLES.filter((x) => rs.has(x)).join(",");
          fixIps(d);
          changed(true);
        } }), " ", r)));
    const ipIn = inp(d, "ip", { id: "dip" + i, size: 14 });
    const portsTxt = d.ports.map((p) => p.port + "=" + p.profile).join("\n");
    const portsIn = h("textarea", { rows: Math.max(2, d.ports.length + 1), "data-k": "dports" + i, spellcheck: "false",
      placeholder: "ether5=access:20\nether6=hybrid:20",
      oninput: (ev) => {
        d.ports = ev.target.value.split("\n").map((l) => l.trim()).filter((l) => l)
          .map((l) => { const k = l.indexOf("="); return k < 0 ? { port: l, profile: "" } : { port: l.slice(0, k).trim(), profile: l.slice(k + 1).trim() }; });
        changed(false);
      } }, portsTxt);
    const auto = C.linkProfile(Object.assign({}, C.normalize({ devices: [d] }).devices[0], { uplinkProfile: "" }));
    const upIn = h("input", { type: "text", value: d.uplink, "data-k": "duplink" + i, size: 10, placeholder: "ether1",
      oninput: (ev) => { d.uplink = ev.target.value; changed(false); },
      onchange: () => {
        // Port aus einem Export, der jetzt Uplink ist: sein Profil als Uplink-Profil übernehmen (7.3)
        const k = d.ports.findIndex((p) => p.port === d.uplink.trim());
        if (k >= 0) { if (!d.uplinkProfile && d.ports[k].profile !== auto) d.uplinkProfile = d.ports[k].profile; d.ports.splice(k, 1); }
        changed(true);
      } });
    const peerSel = h("select", { "data-k": "dpeer" + i, onchange: (ev) => {
      d.peer = ev.target.value;
      // Port dort vorschlagen, wenn leer oder an der neuen Gegenstelle schon belegt
      const w = C.normalize(st), p = w.devices.find((x) => x.name === d.peer);
      const busy = p && w.devices.some((c) => c.name !== d.name && c.peer === p.name && c.peerPort === d.peerPort);
      if (p && (!d.peerPort || busy)) d.peerPort = freePort(d.peer, d.name);
      changed(true);
    } }, [["", T("WIZ257")]].concat(names.map((n) => [n, n])).map(([v, l]) =>
      h("option", { value: v, selected: d.peer === v ? "selected" : null }, l)));
    const sd = simple();
    const body = [
      h("div", { class: "grid4" },
        field(T("WIZ258"), roleBox),
        sd ? null : field(T("WIZ259"), sel(d, "ring", [[0, "0 – " + T("WIZ260")], [1, "1"], [2, "2"]], false, "dring" + i)),
        field(T("WIZ261"), h("div", { class: "row" }, ipIn, btn(T("WIZ262"), () => { d.ip = suggestIp(d); changed(true); }, "subtle", "dipsug" + i))),
        field(T("WIZ263"), h("div", { class: "row" }, inp(d, "model", { size: 12, id: "dmodel" + i, ph: "hAP ax³" }), inp(d, "serial", { size: 11, ph: T("WIZ264"), id: "dserial" + i })))),
      h("div", { class: "grid4" },
        field(T("WIZ265"), upIn, T("WIZ266")),
        field(T("WIZ267"), peerSel),
        field(T("WIZ268"), inp(d, "peerPort", { size: 10, id: "dpeerport" + i, ph: "ether2" })),
        sd && !d.uplinkProfile && d.state === "new" ? null :
          field(T("WIZ269"), inp(d, "uplinkProfile", { size: 12, ph: T("WIZ274", { p: auto }), id: "dupprof" + i }), T("WIZ275"))),
    ];
    if (rs.has("router")) {
      const wn = d.wan;
      body.push(h("div", { class: "grid4 wan" },
        field(T("WIZ276"), inp(wn, "if", { size: 10, ph: "ether1", id: "dwanif" + i })),
        field(T("WIZ277"), chk(wn, "dhcp", T("WIZ278"), true, "dwandhcp" + i)),
        wn.dhcp ? null : field(T("WIZ279"), inp(wn, "gw", { size: 14, id: "dwangw" + i })),
        wn.dhcp ? null : field(T("WIZ280"), inp(wn, "addr", { size: 16, ph: "203.0.113.2/29", id: "dwanaddr" + i }))));
    }
    if (!sd || d.ports.length || d.portDefault) {
      body.push(h("div", { class: "grid2" },
        field(T("WIZ281"), portsIn, T("WIZ282")),
        field(T("WIZ283"), inp(d, "portDefault", { size: 12, ph: "access:20", id: "dportdef" + i }), T("WIZ284"))));
    }
    return h("div", { class: "dev" }, head, body);
  }

  function tree() {
    const w = C.normalize(st), m = {};
    w.devices.forEach((d) => { m[d.name] = d; });
    const lines = [];
    const walk = (d, ind, seen) => {
      if (seen.has(d.name)) { lines.push(ind + d.name + " ↺"); return; }
      seen.add(d.name);
      const r = d.state === "foreign" ? T("WIZ243") : d.role;
      lines.push(ind + (d.peer ? d.uplink + " ⟵ " + d.peer + ":" + d.peerPort + "  " : "") + d.name + " (" + r + ")");
      w.devices.filter((c) => c.peer === d.name).forEach((c) => walk(c, ind + "    ", seen));
    };
    const seen = new Set();
    lines.push(T("WIZ109"));
    w.devices.filter((d) => !d.peer || !m[d.peer]).forEach((d) => walk(d, "  ", seen));
    w.devices.filter((d) => !seen.has(d.name)).forEach((d) => walk(d, "  ", seen));
    return lines.join("\n");
  }

  function stepDev() {
    return [
      h("p", { class: "lead" }, simple() ? T("WIZ347") : T("WIZ285")),
      st.devices.map(deviceCard),
      h("div", { class: "row" },
        btn(T("WIZ286"), () => addDevice("switch"), "", "dadd"),
        btn(T("WIZ355"), () => addDevice("ap"), "", "dadd_ap"),
        btn(T("WIZ287"), () => { st.devices.push(C.normalize({ devices: [{ name: "extern" + (st.devices.length + 1), state: "foreign" }] }).devices[0]); changed(true); }, "subtle")),
      h("h3", null, T("WIZ288")),
      h("pre", { class: "tree", id: "tree" }, tree()),
    ];
  }

  function stepWifi() {
    const vl = [[+st.net.mgmtVlan, st.net.mgmtVlan + " MGMT"]].concat(st.vlans.map((v) => [+v.vid, v.vid + " " + v.name]));
    const sw = simple();   // Einsteiger: Schlüssel, Trennen und alte Geräte nach Vorgabe
    const rows = st.wifi.ssids.map((x, i) => h("tr", null,
      h("td", null, inp(x, "key", { size: 8, id: "skey" + i, ph: T("WIZ336").toLowerCase() })),
      h("td", null, inp(x, "ssid", { size: 16, id: "sname" + i })),
      h("td", null, sel(x, "vlan", vl, false, "svlan" + i)),
      h("td", null, sel(x, "bands", [["2,5", "2,4 + 5 GHz"], ["2", "2,4 GHz"], ["5", "5 GHz"]], false, "sband" + i)),
      sw ? null : h("td", { class: "c" }, h("input", { type: "checkbox", checked: x.isolation, onchange: (ev) => { x.isolation = ev.target.checked; changed(false); } })),
      sw ? null : h("td", { class: "c" }, h("input", { type: "checkbox", checked: x.legacy, onchange: (ev) => { x.legacy = ev.target.checked; changed(false); } })),
      h("td", null, btn("✕", () => { st.wifi.ssids.splice(i, 1); changed(true); }, "subtle"))));
    return [
      h("p", { class: "lead" }, T("WIZ292")),
      field(T("WIZ293"), inp(st.wifi, "country", { id: "country" }), T("WIZ294")),
      h("table", { class: "tbl" },
        h("tr", null, (sw ? [T("WIZ295"), T("WIZ296"), "VLAN", T("WIZ297"), ""] :
          [T("WIZ295"), T("WIZ296"), "VLAN", T("WIZ297"), T("WIZ298"), T("WIZ299"), ""]).map((x) => h("th", null, x))),
        rows),
      // Schlüssel abfragen statt ssid3/ssid4 vorzubelegen (TODO 121.7): er steht später in $cfmSecret key=psk.<schlüssel>
      btn(T("WIZ300"), () => {
        st.wifi.ssids.push({ key: "", ssid: "", vlan: 20, bands: "2,5", isolation: false, legacy: false });
        changed(true);
      }),
      h("p", { class: "hint" }, T("WIZ375")),
      h("p", { class: "hint" }, T("WIZ301")),
    ].concat(sw ? [] : others());
  }

  // Andere Funknetze im 2,4-GHz-Band (wifi.rsc others, TODO 51): nur unter „Alle Optionen“; wo die Werte herkommen,
  // steht im Admin-Guide (9.5), tools/rf-others.py liest sie aus Zigbee2MQTT, ZHA und OpenThread
  function others() {
    if (!Array.isArray(st.wifi.others)) st.wifi.others = [];
    const ol = st.wifi.others;
    const ty = ["zigbee", "thread", "milight-rgbw", "milight-cct", "milight-rgbcct", "ble", "bt"].map((x) => [x, x]);
    const rows = ol.map((x, i) => h("tr", null,
      h("td", null, inp(x, "key", { size: 8, id: "okey" + i, ph: "z2m" })),
      h("td", null, sel(x, "type", ty, false, "otype" + i)),
      h("td", null, inp(x, "ch", { size: 4, id: "och" + i, ph: "auto" })),
      h("td", null, inp(x, "near", { size: 10, id: "onear" + i, ph: "ap1" })),
      h("td", null, inp(x, "energy", { size: 26, id: "oen" + i, ph: "11=-82 12=-75 …" })),
      h("td", null, btn("✕", () => { ol.splice(i, 1); changed(true); }, "subtle"))));
    const doc = "../../docs/" + ui + "/admin-guide.md";
    return [
      h("h3", null, T("WIZ381")),
      h("p", { class: "hint" }, T("WIZ387"), " ", h("a", { href: doc, target: "_blank" }, "admin-guide.md"), " (9.5)"),
      ol.length ? h("table", { class: "tbl" },
        h("tr", null, [T("WIZ295"), T("WIZ382"), T("WIZ383"), T("WIZ384"), T("WIZ385"), ""].map((x) => h("th", null, x))),
        rows) : null,
      btn(T("WIZ386"), () => { ol.push({ key: "", type: "zigbee", ch: "auto", near: "", energy: "" }); changed(true); }, "", "oadd"),
    ];
  }

  function stepExtra() {
    const ex = st.extras;
    const doc = "../../docs/" + ui + "/admin-guide.md";
    return [
      h("p", { class: "lead" }, T("WIZ302")),
      h("div", { class: "grid3" },
        field(T("WIZ303"), inp(ex, "syslog", { id: "syslog", ph: "192.168.10.40" }), T("WIZ304")),
        field(T("WIZ305"), inp(ex, "notify", { id: "notify", ph: "http://192.168.10.50:8123/api/webhook/…" }), T("WIZ306")),
        field(T("WIZ307"), inp(st.net, "tz", { id: "tz" }))),
      h("h3", null, T("WIZ308")),
      h("div", { class: "grid3" },
        field(T("WIZ309"), inp(ex.snmp, "from", { id: "snmpfrom", ph: "192.168.10.31" })),
        field(T("WIZ310"), inp(ex.snmp, "user", { id: "snmpuser", ph: "librenms" })),
        field(T("WIZ311"), inp(ex.snmp, "location", { id: "snmploc" }))),
      h("p", { class: "hint" }, T("WIZ312")),
      h("h3", null, T("WIZ313")),
      h("p", null, T("WIZ314"), " ", h("a", { href: doc, target: "_blank" }, "admin-guide.md")),
      h("ul", { class: "features" }, C.FEATURES.map((f) => h("li", null, T(f)))),
    ];
  }

  function stepCheck() {
    const w = norm(), e = C.validate(w, D.langs);
    const out = [h("p", { class: "lead", id: "errcount" })];
    if (notes.length) out.push(h("ul", { class: "notes" }, notes.map((n) => h("li", null, n))));
    if (e.length) {
      out.push(h("ul", { class: "errs", id: "errs" }, e.map(([id, kw, where]) => h("li", null,
        h("a", { href: "#", onclick: (ev) => { ev.preventDefault(); step = where || "start"; render(); } }, T(STEP_T[where] || "WIZ201")),
        ": ", T(id, kw)))));
    }
    const warn = C.warnings(w);
    if (!e.length) {
      warn.forEach(([id, kw]) => out.push(h("p", { class: "warn" }, T(id, kw).replace(/^- \[ \] /, "").replace(/\*\*/g, ""))));
      out.push(summary(w));
      const files = C.generate(w, D);
      if (!(preview in files)) preview = "ONBOARDING.md";
      out.push(h("div", { class: "row" },
        btn(T("WIZ315"), () => download(w.site + ".zip", C.zip(Object.keys(files).map((k) => [w.site + "/" + k, files[k]]), w.date), "application/zip"), "primary", "zip"),
        btn(T("WIZ316"), () => download("wizard.json", files["wizard.json"], "application/json"), "", "savejson")));
      out.push(h("div", { class: "next", html: T("WIZ317", { site: w.site }) }));
      out.push(h("div", { class: "row" }, h("label", null, T("WIZ318") + " "),
        h("select", { "data-k": "preview", onchange: (ev) => { preview = ev.target.value; render(); } },
          Object.keys(files).map((k) => h("option", { value: k, selected: k === preview ? "selected" : null }, k)))));
      out.push(h("pre", { class: "preview", id: "preview" }, files[preview]));
    } else {
      out.push(btn(T("WIZ316"), () => download("wizard.json", C.dumps(w), "application/json"), "", "savejson"));
    }
    return out;
  }

  // Was entsteht, in Worten (Einsteiger lesen das statt der Dateien)
  function summary(w) {
    const li = C.cfmDevices(w).map((d) => h("li", null, T("WIZ350", { name: d.name, roles: roleText(d.role), ip: d.ip }) +
      (d.peer ? T("WIZ351", { peer: d.peer, port: d.peerPort, up: d.uplink }) : "")));
    w.wifi.ssids.forEach((x) => li.push(h("li", null, T("WIZ352", { s: x.ssid, v: x.vlan }))));
    const ex = w.admin.mgmtExtra, mps = C.mgmtPorts(w), acc = [];
    mps.forEach(([d, p]) => acc.push(h("p", { class: "hint" }, T("WIZ372", { dev: d.name, port: p, ip: w.net.prefix + ".240" }))));
    if (ex.length) acc.push(h("p", { class: "hint" }, T("WIZ353", { list: ex.join(", "), mv: w.net.mgmtVlan })));
    if (w.admin.wg && C.routers(w).length) acc.push(h("p", { class: "hint" }, T("WIZ373", { r: C.routers(w)[0].name })));
    return h("div", { id: "summary" }, h("h3", null, T("WIZ349")), h("ul", null, li),
      acc.length ? acc : h("p", { class: "warn" }, T("WIZ354", { mv: w.net.mgmtVlan })));
  }

  function download(name, data, type) {
    const blob = new Blob([data], { type: type });
    const a = h("a", { href: URL.createObjectURL(blob), download: name });
    document.body.append(a);
    a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
    if (window.cfmWizardOnDownload) window.cfmWizardOnDownload(name, data);
  }

  // ------------------------------------------------------------ Rahmen
  function render() {
    try { if (window.location.hash.slice(1) !== step) window.history.replaceState(null, "", "#" + step); } catch (e) { /* file:// ohne History */ }
    document.documentElement.lang = ui;
    document.title = T("WIZ200");
    const app = $("#app");
    app.textContent = "";
    const fn = { start: stepStart, net: stepNet, dev: stepDev, wifi: stepWifi, extra: stepExtra, check: stepCheck }[step];
    const ex = st.extras || {};
    const vis = STEPS.filter((s) => s !== "extra" || !simple() || step === "extra" || ex.syslog || ex.notify ||
      (ex.snmp && ex.snmp.from));
    const k = vis.indexOf(step);
    app.append(
      h("header", null,
        h("h1", null, T("WIZ200")),
        h("span", { class: "grow" }),
        h("select", { "data-k": "mode", title: T("WIZ322"), onchange: (ev) => { mode = ev.target.value; store.set(MODEKEY, mode); render(); } },
          [["simple", T("WIZ320")], ["expert", T("WIZ321")]].map(([v, l]) => h("option", { value: v, selected: v === mode ? "selected" : null }, l))),
        h("select", { "data-k": "ui", onchange: (ev) => { ui = ev.target.value; store.set(UIKEY, ui); render(); } },
          D.langs.map((l) => h("option", { value: l, selected: l === ui ? "selected" : null }, l.toUpperCase())))),
      h("nav", { class: "steps" }, vis.map((s, i) => h("button", {
        type: "button", "data-step": s, class: s === step ? "on" : "", onclick: () => { step = s; render(); },
      }, (i + 1) + ". " + T(STEP_T[s]), h("span", { class: "badge" })))),
      h("main", null, h("h2", null, T(STEP_T[step])),
        step === "check" ? null : h("div", { class: "steperrs", id: "steperrs", style: "display:none" },
          h("strong", null, T("WIZ348")), h("ul", { class: "errs" })),
        fn()),
      h("footer", null,
        k > 0 ? btn("← " + T(STEP_T[vis[k - 1]]), () => { step = vis[k - 1]; render(); }) : h("span"),
        h("span", { class: "grow" }),
        k >= 0 && k < vis.length - 1 ? btn(T(STEP_T[vis[k + 1]]) + " →", () => { step = vis[k + 1]; render(); }, "primary", "next") : null));
    status();
  }

  window.cfmWizard = {
    get state() { return st; }, set state(v) { st = C.normalize(v); save(); render(); },
    go(s) { step = s; render(); }, render: render, setMode(m) { mode = m; store.set(MODEKEY, m); render(); }, loadJson: loadJson, loadExport: loadExport, norm: norm,
  };
  render();
})();
