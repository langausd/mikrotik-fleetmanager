// cfm-Wizard – Kern ohne DOM (TODO 113, DT2.10, DT2.11, DO2.3): Normalform, Prüfung, Generator, Onboarding-Plan,
// ZIP, Leser für /export terse. Gegenstück in Python: tools/sitewizard.py – beide erzeugen aus derselben wizard.json
// byteweise dieselben Dateien (tools/wizard/wizard-parity-test.py). Wer hier etwas ändert, ändert sitewizard.py
// genauso. Läuft im Browser (tools/wizard/site-wizard.html, gebaut von build.py) und in node (Paritätstest).
(function (root) {
  "use strict";
  const FORMAT = 1;
  const ONB_VLAN = 88;
  const ROLES = ["router", "switch", "ap", "capsman", "manager", "manager-backup"];
  const STATES = ["new", "reset", "keep", "foreign"];
  const ZONES = ["lan", "iot", "guest", "mgmt"];
  const COPY = ["wireguard.rsc", "leases.rsc", "mlag.rsc", "dns.rsc"];
  const ROLE_PRIO = { router: 0, switch: 1, "manager-backup": 2, capsman: 3, ap: 4 };
  const FEATURES = ["WIZ160", "WIZ161", "WIZ162", "WIZ163", "WIZ164", "WIZ165", "WIZ166", "WIZ167", "WIZ168",
    "WIZ169", "WIZ170", "WIZ171"];

  const NAME_RE = /^[A-Za-z0-9][A-Za-z0-9_-]*$/;
  const SITE_RE = /^site(-[A-Za-z0-9_-]+)?$/;
  const PORT_RE = /^[A-Za-z0-9][A-Za-z0-9/_.-]*$/;
  const CIDR_RE = /^\d{1,3}(\.\d{1,3}){3}(\/\d{1,2})?$/;
  const IP_RE = /^\d{1,3}(\.\d{1,3}){3}$/;
  const PREFIX_RE = /^\d{1,3}\.\d{1,3}\.\d{1,3}$/;
  const PROFILE_RE = /^(trunk|trunk-ap|wan|off|(access|vport|hybrid):(\d+))$/;
  const SSID_BAD = /["\\$]/;

  // ------------------------------------------------------------ Normalform (wie sitewizard.normalize)
  const s_ = (v) => (v === undefined || v === null ? "" : String(v).trim());
  const i_ = (v, d) => {
    const t = s_(v);
    return /^[+-]?\d+$/.test(t) ? parseInt(t, 10) : (d === undefined ? 0 : d);
  };
  const b_ = (v) => v === true || ["yes", "true", "1"].includes(String(v).toLowerCase());
  const o_ = (v) => (v && typeof v === "object" && !Array.isArray(v) ? v : {});
  const a_ = (v) => (Array.isArray(v) ? v : []);

  function normalize(w) {
    w = o_(w);
    const net = o_(w.net), adm = o_(w.admin), wifi = o_(w.wifi), ex = o_(w.extras), snmp = o_(ex.snmp);
    const out = {
      wizard: FORMAT,
      date: s_(w.date),
      lang: s_(w.lang) || "de",
      site: s_(w.site),
      net: {
        mgmtVlan: i_(net.mgmtVlan, 10),
        prefix: s_(net.prefix),
        gw: i_(net.gw, 1),
        domain: s_(net.domain) || "internal",
        tz: s_(net.tz) || "Europe/Berlin",
      },
      admin: { user: s_(adm.user), mgmtExtra: a_(adm.mgmtExtra).map(s_).filter((x) => x), wg: b_(adm.wg) },
      vlans: [],
      devices: [],
      wifi: { country: s_(wifi.country) || "Germany", ssids: [] },
      extras: {
        syslog: s_(ex.syslog),
        notify: s_(ex.notify),
        snmp: { from: s_(snmp.from), user: s_(snmp.user), location: s_(snmp.location) },
      },
    };
    for (const v0 of a_(w.vlans)) {
      const v = o_(v0);
      out.vlans.push({ vid: i_(v.vid), name: s_(v.name), zone: s_(v.zone) || "lan", net: s_(v.net),
        gw: i_(v.gw, 1), dhcp: s_(v.dhcp), isolate: b_(v.isolate) });
    }
    for (const d0 of a_(w.devices)) {
      const d = o_(d0), wan = o_(d.wan);
      out.devices.push({
        name: s_(d.name),
        role: s_(d.role).split(",").map(s_).filter((r) => r).join(","),
        ring: i_(d.ring, 1),
        ip: s_(d.ip),
        model: s_(d.model),
        serial: s_(d.serial),
        state: s_(d.state) || "new",
        uplink: s_(d.uplink),
        peer: s_(d.peer),
        peerPort: s_(d.peerPort),
        uplinkProfile: s_(d.uplinkProfile),
        portDefault: s_(d.portDefault),
        ports: a_(d.ports).map(o_).filter((p) => s_(p.port)).map((p) => ({ port: s_(p.port), profile: s_(p.profile) })),
        wan: { if: s_(wan.if), dhcp: b_(wan.dhcp), addr: s_(wan.addr), gw: s_(wan.gw), dns: s_(wan.dns) },
      });
    }
    for (const x0 of a_(wifi.ssids)) {
      const x = o_(x0);
      out.wifi.ssids.push({ key: s_(x.key), ssid: s_(x.ssid), vlan: i_(x.vlan), bands: s_(x.bands) || "2,5",
        isolation: b_(x.isolation), legacy: b_(x.legacy) });
    }
    return out;
  }

  const dumps = (w) => JSON.stringify(w, null, 2) + "\n";

  // ------------------------------------------------------------ Hilfen
  const roles = (d) => d.role.split(",").filter((r) => r);
  const has = (d, r) => roles(d).includes(r);
  const cfmDevices = (w) => w.devices.filter((d) => d.state !== "foreign");
  const primary = (w) => cfmDevices(w).find((d) => has(d, "manager")) || null;
  const routers = (w) => cfmDevices(w).filter((d) => has(d, "router"));
  function routerId(w, d) {
    const rs = routers(w);
    if (rs.length < 2 || !rs.includes(d)) return 0;
    return rs.indexOf(d) + 1;
  }
  const gwIp = (w) => w.net.prefix + "." + w.net.gw;
  function ipHint(w, d) {
    if (!has(d, "router")) return "";
    const rid = routerId(w, d);
    return w.net.prefix + "." + (rid ? 250 + rid : w.net.gw);
  }
  function linkProfile(c) {
    if (c.uplinkProfile) return c.uplinkProfile;
    const rs = roles(c);
    return rs.includes("ap") && !["router", "switch", "manager", "capsman", "manager-backup"].some((r) => rs.includes(r))
      ? "trunk-ap" : "trunk";
  }
  function byName(w) {
    const m = {};
    for (const d of w.devices) m[d.name] = d;
    return m;
  }
  const vlanIds = (w) => [w.net.mgmtVlan, ONB_VLAN].concat(w.vlans.map((v) => v.vid));
  const children = (w, d) => w.devices.filter((c) => c.peer === d.name && c.state !== "foreign");
  function depth(w, d, seen) {
    seen = seen || new Set();
    if (seen.has(d.name)) return -1;
    seen.add(d.name);
    const p = byName(w)[d.peer];
    if (!p) return 0;
    const k = depth(w, p, seen);
    return k < 0 ? -1 : k + 1;
  }
  function upstream(w, d) {
    const out = [], seen = new Set([d.name]), m = byName(w);
    let p = m[d.peer];
    while (p && !seen.has(p.name)) {
      out.push(p);
      seen.add(p.name);
      p = m[p.peer];
    }
    return out;
  }

  // ------------------------------------------------------------ Prüfung (wie sitewizard.validate)
  function rangeOk(r) {
    const m = /^(\d+)-(\d+)$/.exec(r);
    return !!m && 1 <= +m[1] && +m[1] < +m[2] && +m[2] <= 254;
  }
  function profileOk(p, vids) {
    const m = PROFILE_RE.exec(p);
    return !!m && (!m[3] || vids.includes(parseInt(m[3], 10)));
  }
  const utf8len = (s) => new TextEncoder().encode(s).length;

  function validate(w, langs) {
    const e = [], n = w.net, E = (id, kw, where) => e.push([id, kw || {}, where || ""]);
    if (!SITE_RE.test(w.site)) E("WIZ001", { s: w.site }, "start");
    if (!langs.includes(w.lang)) E("WIZ002", { l: w.lang, ls: langs.join(", ") }, "start");
    if (!(1 <= n.mgmtVlan && n.mgmtVlan <= 4094) || n.mgmtVlan === ONB_VLAN) E("WIZ003", { v: n.mgmtVlan }, "net");
    if (!PREFIX_RE.test(n.prefix) || n.prefix.split(".").some((x) => +x > 255)) E("WIZ004", { p: n.prefix }, "net");
    else if (n.prefix === "192.168." + ONB_VLAN) E("WIZ005", { p: n.prefix }, "net");
    if (!(1 <= n.gw && n.gw <= 254)) E("WIZ006", { g: n.gw }, "net");
    if (!w.admin.user) E("WIZ016", {}, "net");
    else if (!NAME_RE.test(w.admin.user) || ["admin", "cfm"].includes(w.admin.user)) E("WIZ007", { u: w.admin.user }, "net");
    if (w.admin.wg && !routers(w).length) E("WIZ018", {}, "net");
    for (const x of w.admin.mgmtExtra) if (!CIDR_RE.test(x)) E("WIZ008", { n: x }, "net");
    const seen = new Set();
    for (const v of w.vlans) {
      const vid = v.vid;
      if (!(2 <= vid && vid <= 4094) || vid === n.mgmtVlan || vid === ONB_VLAN || seen.has(vid)) E("WIZ010", { v: vid }, "net");
      seen.add(vid);
      if (!NAME_RE.test(v.name)) E("WIZ011", { v: vid, n: v.name }, "net");
      if (!ZONES.includes(v.zone)) E("WIZ012", { v: vid, z: v.zone, zs: ZONES.join(", ") }, "net");
      if (v.dhcp && !rangeOk(v.dhcp)) E("WIZ013", { v: vid, d: v.dhcp }, "net");
      if (vid > 255 && !v.net) E("WIZ014", { v: vid }, "net");
      if (v.net && !CIDR_RE.test(v.net)) E("WIZ015", { v: vid, n: v.net }, "net");
      if (!(1 <= v.gw && v.gw <= 254)) E("WIZ006", { g: v.gw }, "net");
    }
    const names = new Set(), ips = new Set(), cables = {}, m = byName(w), vids = vlanIds(w);
    for (const d of w.devices) {
      const nm = d.name;
      if (!NAME_RE.test(nm) || names.has(nm.toLowerCase())) E("WIZ020", { n: nm }, "dev");
      names.add(nm.toLowerCase());
      if (!STATES.includes(d.state)) E("WIZ021", { n: nm, s: d.state }, "dev");
      if (d.state === "foreign") continue;
      const rs = roles(d);
      if (!rs.length || rs.some((r) => !ROLES.includes(r))) E("WIZ022", { n: nm, r: d.role, rs: ROLES.join(", ") }, "dev");
      if (!(0 <= d.ring && d.ring <= 2)) E("WIZ023", { n: nm, r: d.ring }, "dev");
      if (!IP_RE.test(d.ip) || !d.ip.startsWith(n.prefix + ".")) E("WIZ024", { n: nm, i: d.ip, p: n.prefix }, "dev");
      else if (ips.has(d.ip)) E("WIZ025", { n: nm, i: d.ip }, "dev");
      ips.add(d.ip);
      const hint = ipHint(w, d);
      if (hint && d.ip !== hint) E("WIZ026", { n: nm, i: d.ip, h: hint }, "dev");
      if (!PORT_RE.test(d.uplink)) E("WIZ027", { n: nm }, "dev");
      if (d.peer) {
        const p = m[d.peer];
        if (!p || p === d) E("WIZ028", { n: nm, p: d.peer }, "dev");
        else if (!PORT_RE.test(d.peerPort)) E("WIZ029", { n: nm, p: d.peer }, "dev");
        else {
          const k = p.name + "\u0000" + d.peerPort;
          if (k in cables) E("WIZ030", { p: p.name, pp: d.peerPort, a: cables[k], b: nm }, "dev");
          cables[k] = nm;
        }
        if (depth(w, d) < 0) E("WIZ031", { n: nm }, "dev");
      }
      const own = [d.uplink].concat(children(w, d).map((c) => c.peerPort));
      const wi = d.wan.if;
      if (has(d, "router")) {
        if (!PORT_RE.test(wi)) E("WIZ032", { n: nm }, "dev");
        else if (!d.wan.dhcp && !IP_RE.test(d.wan.gw)) E("WIZ033", { n: nm }, "dev");
        if (!wi.startsWith("vlan")) own.push(wi);
      }
      for (const x of own) {
        if (own.filter((y) => y === x).length > 1) { E("WIZ034", { n: nm, p: x }, "dev"); break; }
      }
      for (const pp of d.ports) {
        if (own.includes(pp.port) || !PORT_RE.test(pp.port)) E("WIZ034", { n: nm, p: pp.port }, "dev");
        own.push(pp.port);
        if (!profileOk(pp.profile, vids)) E("WIZ035", { n: nm, p: pp.port, f: pp.profile }, "dev");
      }
      if (d.uplinkProfile && !profileOk(d.uplinkProfile, vids)) E("WIZ035", { n: nm, p: d.uplink, f: d.uplinkProfile }, "dev");
      if (d.portDefault && !profileOk(d.portDefault, vids)) E("WIZ035", { n: nm, p: "portDefault", f: d.portDefault }, "dev");
    }
    const mgr = cfmDevices(w).filter((d) => has(d, "manager"));
    if (mgr.length !== 1) E("WIZ036", { c: mgr.length }, "dev");
    if (cfmDevices(w).filter((d) => has(d, "capsman")).length > 1) E("WIZ037", {}, "dev");
    if (routers(w).length > 4) E("WIZ038", {}, "dev");
    const ks = new Set();
    if (!w.wifi.country) E("WIZ040", {}, "wifi");
    if (!w.wifi.ssids.length) E("WIZ041", {}, "wifi");
    for (const x of w.wifi.ssids) {
      if (!/^[a-z][a-z0-9]*$/.test(x.key) || ks.has(x.key)) E("WIZ042", { k: x.key }, "wifi");
      ks.add(x.key);
      if (!x.ssid) E("WIZ017", { k: x.key }, "wifi");
      else if (utf8len(x.ssid) > 32 || SSID_BAD.test(x.ssid)) E("WIZ043", { k: x.key, s: x.ssid }, "wifi");
      if (!vids.includes(x.vlan) || x.vlan === ONB_VLAN) E("WIZ044", { k: x.key, v: x.vlan }, "wifi");
      if (!["2", "5", "2,5"].includes(x.bands)) E("WIZ045", { k: x.key, b: x.bands }, "wifi");
    }
    const ex = w.extras;
    if (ex.syslog && !IP_RE.test(ex.syslog)) E("WIZ046", { i: ex.syslog }, "extra");
    if (ex.notify && !/^https?:\/\/\S+$/.test(ex.notify)) E("WIZ047", { u: ex.notify }, "extra");
    const s = ex.snmp;
    if (s.from && (!CIDR_RE.test(s.from) || !NAME_RE.test(s.user))) E("WIZ048", {}, "extra");
    for (const v of [w.site, w.admin.user, ex.snmp.location, ex.notify, w.wifi.country, w.net.domain, w.net.tz]
      .concat(w.devices.map((d) => d.model))) {
      if (SSID_BAD.test(v)) E("WIZ049", { t: v }, "net");
    }
    return e;
  }

  function warnings(w) {
    const out = [], mgr = primary(w);
    if (mgr) for (const p of upstream(w, mgr)) if (p.state === "new") out.push(["WIZ108", { n: p.name }]);
    return out;
  }

  // ------------------------------------------------------------ Texte
  // wie i18n.parse_text: {{ und }} = Klammer, {name} = Platzhalter, \n \t \\ im Literal
  function unescape(t) {
    return t.replace(/\\(.)/g, (m, c) => (c === "n" ? "\n" : c === "t" ? "\t" : c === "\\" ? "\\" : m));
  }
  function fmt(text, kw) {
    let out = "", lit = "", pos = 0;
    const re = /\{\{|\}\}|\{([a-zA-Z_][a-zA-Z0-9_]*)\}|[{}]/g;
    let m;
    while ((m = re.exec(text))) {
      lit += text.slice(pos, m.index);
      if (m[0] === "{{") lit += "{";
      else if (m[0] === "}}") lit += "}";
      else if (m[1]) {
        out += unescape(lit);
        lit = "";
        out += String(kw[m[1]]);
      } else throw new Error("Klammer im Text: " + text);
      pos = re.lastIndex;
    }
    return out + unescape(lit + text.slice(pos));
  }
  function pyformat(s, kw) {
    return s.replace(/\{\{|\}\}|\{([a-z_0-9]+)\}/g, (m, k) => (m === "{{" ? "{" : m === "}}" ? "}" : String(kw[k])));
  }

  // ------------------------------------------------------------ Erzeugen (wie sitewizard.generate)
  function sub1(s, pattern, repl) {
    const re = new RegExp(pattern, "m");
    if (!re.test(s)) throw new Error("Vorlage: " + pattern);
    return s.replace(re, typeof repl === "function" ? repl : () => repl);
  }
  const q = (s) => '"' + s + '"';
  const list = (xs) => "{" + xs.map(q).join(";") + "}";

  // Zonen der Site: mgmt und onboard immer, dazu die der VLANs (wie sitewizard.zones)
  const zones = (w) => ["mgmt", "onboard"].concat(ZONES.filter((z) => z !== "mgmt" && w.vlans.some((v) => v.zone === z)));
  function zoneItemOk(it, zs) {
    const b = it.replace(/^\*+/, "");
    return it === "*" || zs.includes(b) || b === "wan" || b === "mtupdate" || b.startsWith("wan@") || b.startsWith("allow:");
  }
  function genPolicy(w, s) {
    const zs = zones(w);
    return sub1(s, '("policy"=\\{\\n)([\\s\\S]*?)(\\n  \\};)', (m, g1, g2, g3) => {
      const rows = [];
      for (const line of g2.split("\n")) {
        const mm = /^(\s*)"([^"]+)"="([^"]*)";?$/.exec(line);
        if (!mm || !zs.includes(mm[2])) continue;
        const items = mm[3].split(",").filter((x) => zoneItemOk(x, zs));
        rows.push(mm[1] + '"' + mm[2] + '"="' + items.join(",") + '"');
      }
      return g1 + rows.join(";\n") + g3;
    });
  }
  function genProfiles(w, src) {
    const zs = zones(w);
    return sub1(src, '("trunk-ap"=\\{"tag"=")([^"]*)(")', (m, g1, g2, g3) => g1 + g2.split(",").filter((z) => zs.includes(z)).join(",") + g3);
  }

  function genGlobal(w, src) {
    const n = w.net, ex = w.extras;
    const mgrs = cfmDevices(w).filter((d) => has(d, "manager")).map((d) => d.ip)
      .concat(cfmDevices(w).filter((d) => has(d, "manager-backup") && !has(d, "manager")).map((d) => d.ip));
    let s = src;
    s = sub1(s, '"mgmtVlan"=\\d+;', '"mgmtVlan"=' + n.mgmtVlan + ";");
    s = sub1(s, '"managers"=\\{[^}]*\\};', '"managers"=' + list(mgrs) + ";");
    s = sub1(s, '"domain"="[^"]*";', '"domain"=' + q(n.domain) + ";");
    s = sub1(s, '"tz"="[^"]*";', '"tz"=' + q(n.tz) + ";");
    s = sub1(s, '"ntp"="[^"]*";', '"ntp"=' + q(gwIp(w)) + ";");
    s = sub1(s, '"dns"="[^"]*";', '"dns"=' + q(gwIp(w)) + ";");
    s = sub1(s, '"syslog"="[^"]*";', '"syslog"=' + q(ex.syslog) + ";");
    const sn = ex.snmp;
    let snmp = "{}";
    if (sn.from) {
      snmp = '{"from"=' + list([sn.from]) + ';"user"=' + q(sn.user);
      if (sn.location) snmp += ';"location"=' + q(sn.location);
      snmp += "}";
    }
    s = sub1(s, '"snmp"=\\{\\};', '"snmp"=' + snmp + ";");
    s = sub1(s, '"mgmtExtra"=\\{[^}]*\\};', '"mgmtExtra"=' + list(w.admin.mgmtExtra) + ";");
    s = sub1(s, '"users"=\\{[^}]*\\};', '"users"={' + q(w.admin.user) + '="full"};');
    s = sub1(s, '("notify"=\\{"url"=)"[^"]*"', (m, g1) => g1 + q(ex.notify));
    return genPolicy(w, s);
  }
  const vlanEntry = (vid, f) => "  " + q(String(vid)) + "={" + f.map(([k, v]) => '"' + k + '"=' + v).join(";") + "}";

  function genVlans(w, src) {
    const n = w.net, head = src.slice(0, src.indexOf(":global cfmVlans {")), rows = [];
    let f = [["name", '"MGMT"'], ["zone", '"mgmt"']];
    if (n.prefix !== "192.168." + n.mgmtVlan) f.push(["net", q(n.prefix + ".0/24")]);
    if (n.gw !== 1) f.push(["gw", String(n.gw)]);
    rows.push(vlanEntry(n.mgmtVlan, f));
    for (const v of w.vlans) {
      f = [["name", q(v.name)], ["zone", q(v.zone)]];
      if (v.net) f.push(["net", q(v.net)]);
      if (v.gw !== 1) f.push(["gw", String(v.gw)]);
      if (v.dhcp) f.push(["dhcp", q(v.dhcp)]);
      if (v.isolate) f.push(["isolate", '"yes"']);
      rows.push(vlanEntry(v.vid, f));
    }
    rows.push(vlanEntry(ONB_VLAN, [["name", '"ONBOARD"'], ["zone", '"onboard"'], ["gw", "250"], ["dhcp", '"100-199"'],
      ["lease", '"10m"'], ["onboard", '"yes"']]));
    return head + ":global cfmVlans {\n" + rows.join(";\n") + "\n}\n";
  }

  function genWifi(w, src) {
    const ss = w.wifi.ssids;
    const rows = ss.map((x) => {
      let f = '"ssid"=' + q(x.ssid) + ';"vlan"=' + x.vlan + ';"bands"=' + q(x.bands);
      if (x.isolation) f += ';"isolation"="yes"';
      if (x.legacy) f += ';"sec"="wpa2-psk";"ft"="no";"pmf"="disabled"';
      return "    " + q(x.key) + "={" + f + "}";
    });
    let s = src;
    s = sub1(s, '"country"="[^"]*";', '"country"=' + q(w.wifi.country) + ";");
    s = sub1(s, '"master"="[^"]*";', '"master"=' + q(ss[0].key) + ";");
    s = sub1(s, '"ssids"=\\{\\n[\\s\\S]*?\\n  \\};', '"ssids"={\n' + rows.join(";\n") + "\n  };");
    return s;
  }

  function genInventory(w, src) {
    const head = src.slice(0, src.indexOf(":global cfmInv {"));
    const rows = cfmDevices(w).map((d) => "  " + q(d.name) + '={"serial"=' + q(d.serial || "SERIAL-" + d.name.toUpperCase()) +
      ';"role"=' + q(d.role) + ';"ring"=' + d.ring + ';"ip"=' + q(d.ip) + "}");
    return head + ":global cfmInv {\n" + rows.join(";\n") + "\n}\n";
  }

  function hostPorts(w, d) {
    const ports = [[d.uplink, linkProfile(d)]], links = [];
    const p = byName(w)[d.peer];
    // links nur zwischen cfm-Geräten: $cfmCheck erwartet die Gegenstelle im Inventar (CHK180)
    if (p && p.state !== "foreign") links.push([d.uplink, d.peer + (d.peerPort ? ":" + d.peerPort : "")]);
    for (const c of children(w, d)) {
      ports.push([c.peerPort, linkProfile(c)]);
      links.push([c.peerPort, c.name + ":" + c.uplink]);
    }
    if (has(d, "router") && d.wan.if && !d.wan.if.startsWith("vlan")) ports.push([d.wan.if, "wan"]);
    for (const pp of d.ports) ports.push([pp.port, pp.profile]);
    return [ports, links];
  }

  function genHost(w, d) {
    const [ports, links] = hostPorts(w, d), rows = [];
    if (d.portDefault) rows.push('  "portDefault"=' + q(d.portDefault));
    const rid = routerId(w, d);
    if (rid) rows.push('  "routerId"=' + rid);
    rows.push('  "ports"={' + ports.map(([p, f]) => q(p) + "=" + q(f)).join(";") + "}");
    if (links.length) rows.push('  "links"={' + links.map(([p, t]) => q(p) + "=" + q(t)).join(";") + "}");
    if (has(d, "router")) {
      const wn = d.wan;
      let f = '"if"=' + q(wn.if);
      if (wn.dhcp) f += ';"dhcp"="yes"';
      else {
        if (wn.addr) f += ';"addr"=' + q(wn.addr);
        f += ';"gw"=' + q(wn.gw) + ';"dns"=' + q(wn.dns || wn.gw);
      }
      rows.push('  "wan"={' + f + "}");
    }
    return "# " + d.name + " - " + d.role + ", cfm-Wizard " + w.date + "\n:global cfmHost {\n" + rows.join(";\n") + "\n}\n";
  }

  function genBootstrap(w, tpl) {
    const lg = w.lang, t = tpl.texts[lg], mgr = primary(w);
    let b = tpl.bootstrap[lg];
    for (const [key, val] of [["myname", q(mgr.name)], ["ip", q(mgr.ip + "/24")], ["uplink", q(mgr.uplink)],
      ["mv", String(w.net.mgmtVlan)], ["gw", q(gwIp(w))], ["role", q(mgr.role)]]) {
      b = sub1(b, "^(:local " + key + ' )(?:"[^"]*"|\\d+)', (m, g1) => g1 + val);
    }
    return fmt(t["WIZ050"], { s: w.site, d: w.date }) + "\n" + b;
  }

  function genStand(w, tpl) {
    const lg = w.lang, t = tpl.texts[lg], mgr = primary(w);
    const extra = w.admin.mgmtExtra.length ? w.admin.mgmtExtra.join(", ") : fmt(t["WIZ051"], {});
    return pyformat(tpl.stand[lg], {
      site: w.site, today: w.date, mv: w.net.mgmtVlan, net: w.net.prefix, gw: gwIp(w), name: mgr.name, ip: mgr.ip,
      uplink: mgr.uplink, role: mgr.role, user: w.admin.user, extra: extra,
      devices: cfmDevices(w).map((d) => d.name).join(", "), rel: w.site, name_lower: mgr.name.toLowerCase(),
      bst025: tpl.bst025[lg], origin: fmt(t["WIZ052"], {}),
    });
  }

  function planOrder(w) {
    const mgr = primary(w), rest = cfmDevices(w).filter((d) => d !== mgr), out = [];
    const done = new Set(mgr ? [mgr.name] : []);
    const place = (d) => {
      if (done.has(d.name) || d.state === "foreign") return;
      for (const p of upstream(w, d).reverse()) {
        if (!done.has(p.name) && p.state !== "foreign") { done.add(p.name); out.push(p); }
      }
      done.add(d.name);
      out.push(d);
    };
    for (const r of routers(w)) place(r);
    const idx = {};
    w.devices.forEach((d, i) => { idx[d.name] = i; });
    const prio = (d) => Math.min(5, ...roles(d).map((r) => (r in ROLE_PRIO ? ROLE_PRIO[r] : 5)));
    const keyed = rest.map((d) => [depth(w, d), prio(d), idx[d.name], d]);
    keyed.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
    for (const k of keyed) place(k[3]);
    return out;
  }

  const code = (lines, ind) => [(ind || "") + "```"].concat(lines.map((x) => (ind || "") + x), [(ind || "") + "```"]);

  // Warteschlange am Manager (TODO 114, DO2.4): neue Geräte, deren Gegenstelle cfm vorher im Plan aufnimmt
  function queueDevs(w) {
    const placed = new Set([primary(w).name]), q = [];
    for (const d of planOrder(w)) {
      if (d.state === "new" && placed.has(d.peer)) q.push(d);
      placed.add(d.name);
    }
    return q;
  }

  // onboarding-queue.csv für $cfmOnboardQueue add file= (Seriennummern und Passwörter ergänzt der Admin)
  function genQueueCsv(w) {
    const L = ["name;sw;port;serial;ip;role;ring;pw"];
    for (const d of queueDevs(w)) L.push([d.name, d.peer, d.peerPort, d.serial, d.ip, d.role, String(d.ring), ""].join(";"));
    return L.join("\n") + "\n";
  }

  // Management-Ports ohne VLAN-Tagging (Profil access:<MGMT-VLAN>) als [Gerät, Port] (wie sitewizard.mgmt_ports)
  function mgmtPorts(w) {
    const prof = "access:" + w.net.mgmtVlan, out = [];
    for (const d of cfmDevices(w)) for (const p of d.ports) if (p.profile === prof) out.push([d, p.port]);
    return out;
  }
  function genPlan(w, tpl) {
    const lg = w.lang, t = tpl.texts[lg], T = (mid, kw) => fmt(t[mid], kw || {});
    const mgr = primary(w), m = byName(w), mv = w.net.mgmtVlan, order = planOrder(w);
    let L = [T("WIZ100", { site: w.site }), "", T("WIZ101", { date: w.date }), ""];
    let sec = 0;

    sec += 1;
    L.push(T("WIZ102", { n: sec }), "");
    L.push(T("WIZ103", { site: w.site }));
    const up = upstream(w, mgr);
    const path = [T("WIZ109")].concat(up.slice().reverse().map((p) => p.name), [mgr.name]).join(" → ");
    L.push(T("WIZ104", { mv: mv, uplink: mgr.uplink, path: path }));
    for (const [d, p] of mgmtPorts(w)) L.push(T("WIZ148", { dev: d.name, port: p, mv: mv, ip: w.net.prefix + ".240", gw: gwIp(w) }));
    L.push(routers(w).length ? T("WIZ105", { gw: gwIp(w) }) : T("WIZ106", { gw: gwIp(w) }));
    const old = order.filter((d) => d.state === "reset" || d.state === "keep").map((d) => d.name);
    if (mgr.state === "reset" || mgr.state === "keep") old.unshift(mgr.name);
    if (old.length) L.push(T("WIZ107", { list: old.join(", ") }));
    const fr = w.devices.filter((d) => d.state === "foreign").map((d) => d.name);
    if (fr.length) L.push(T("WIZ145", { list: fr.join(", ") }));
    for (const [mid, kw] of warnings(w)) L.push(T(mid, kw));
    L.push("");

    sec += 1;
    L.push(T("WIZ110", { n: sec, name: mgr.name }), "");
    L.push(T("WIZ111"));
    L = L.concat(code(["tools/upload-seed.sh admin@<ip> --overlay " + w.site + " --seed-inventory --bootstrap"], "   "));
    L.push(T("WIZ112"));
    L.push(T("WIZ113", { bst025: tpl.bst025[lg] }));
    L.push(T("WIZ114", { name: mgr.name }));
    L.push("");

    sec += 1;
    L.push(T("WIZ115", { n: sec }), "", T("WIZ116"), "");
    let cmds = ["$cfmSecret key=user." + w.admin.user + ' value="…"'];
    cmds = cmds.concat(w.wifi.ssids.map((x) => "$cfmSecret key=psk." + x.key + ' value="…"'));
    cmds.push('$cfmSecret key=vaultpw value="…"');
    if (w.extras.snmp.from) cmds.push('$cfmSecret key=snmp.auth value="…"', '$cfmSecret key=snmp.priv value="…"');
    L = L.concat(code(cmds));
    L.push("", T("WIZ117"), "");

    sec += 1;
    L.push(T("WIZ120", { n: sec }), "");
    const q = queueDevs(w).map((d) => "$cfmOnboardQueue add name=" + d.name + " sw=" + d.peer + " port=" + d.peerPort);
    if (q.length > 1) L = L.concat([T("WIZ146")], code(q.concat(["$cfmOnboardQueue start"])), [T("WIZ147"), ""]);
    const placed = new Set([mgr.name]);
    order.forEach((d, i0) => {
      const i = i0 + 1;
      L.push(T("WIZ121", { n: sec, i: i, name: d.name, role: d.role, ring: d.ring, ip: d.ip }), "");
      const lo = d.name.toLowerCase();
      const enroll = "$cfmEnroll name=" + d.name + " ip=" + d.ip + " role=" + d.role + " ring=" + d.ring;
      const p = m[d.peer];
      const where = d.peer ? d.peer + ":" + d.peerPort : T("WIZ109");
      if (d.state === "new") {
        L.push(T("WIZ122"), "");
        const ser = d.serial || "<" + T("WIZ129") + ">";
        L.push(T("WIZ123"));
        L = L.concat(code(["$cfmRegister name=" + d.name + " serial=" + ser + " role=" + d.role + " ring=" + d.ring +
          " ip=" + d.ip + ' pw="…"'], "   "));
        if (p && placed.has(p.name)) {
          L.push(T("WIZ124", { where: where }));
          L = L.concat(code(["$cfmOnboard sw=" + d.peer + " port=" + d.peerPort + " name=" + d.name], "   "));
          L.push(T("WIZ126"));
        } else {
          L.push(T("WIZ125", { where: where }));
          let c = "$cfmOnboard manual=yes name=" + d.name;
          if (d.peer) c += " sw=" + d.peer + " port=" + d.peerPort;
          L = L.concat(code([c], "   "));
          L.push(T("WIZ126"));
          L.push(T("WIZ127", { where: where }));
        }
      } else if (d.state === "reset") {
        L.push(T("WIZ130"), "");
        L.push(T("WIZ131", { name: d.name, lower: lo }));
        L.push(T("WIZ132", { name: d.name, lower: lo }));
        L = L.concat(code(["/system/reset-configuration no-defaults=yes keep-users=yes skip-backup=yes " +
          "run-after-reset=" + lo + "-bootstrap.rsc"], "   "));
        L.push(T("WIZ134"));
        L = L.concat(code([enroll], "   "));
      } else {
        L.push(T("WIZ135"), "");
        L.push(T("WIZ131", { name: d.name, lower: lo }));
        L.push(T("WIZ136", { mv: mv, ip: d.ip }));
        L.push(T("WIZ137"));
        L = L.concat(code([enroll + " noapply=yes", "$cfmPlan host=" + d.name, "$cfmPush host=" + d.name + " force=yes",
          "$cfmAudit host=" + d.name], "   "));
        L.push("", T("WIZ138", { name: d.name }));
      }
      const hints = [];
      if (has(d, "router")) {
        const wn = d.wan;
        hints.push(T("WIZ140", { gw: gwIp(w), wan: wn.if + (wn.dhcp ? " (DHCP)" : " → " + wn.gw) }));
      }
      if (has(d, "capsman")) hints.push(T("WIZ141", { name: d.name }));
      if (has(d, "manager-backup")) hints.push(T("WIZ142"));
      if (hints.length) L = L.concat([""], hints);
      L.push("");
      placed.add(d.name);
    });

    sec += 1;
    L.push(T("WIZ150", { n: sec }), "", T("WIZ151"));
    if (w.admin.wg) L.push(T("WIZ149", { r: routers(w)[0].name }));
    L.push(T("WIZ152"));
    for (const f of FEATURES) {
      if ((f === "WIZ162" && w.extras.notify) || (f === "WIZ160" && w.admin.wg)) continue;
      L.push("  - " + T(f));
    }
    return L.join("\n") + "\n";
  }

  function generate(w, tpl) {
    const work = tpl.work, f = {};
    f["global.rsc"] = genGlobal(w, work["global.rsc"]);
    f["vlans.rsc"] = genVlans(w, work["vlans.rsc"]);
    f["wifi.rsc"] = genWifi(w, work["wifi.rsc"]);
    f["profiles.rsc"] = genProfiles(w, work["profiles.rsc"]);
    for (const c of COPY) f[c] = work[c];
    f["meta/inventory.rsc"] = genInventory(w, tpl.inventory);
    for (const d of cfmDevices(w)) f["hosts/" + d.name.toLowerCase() + ".rsc"] = genHost(w, d);
    f["lang"] = w.lang + "\n";
    f["bootstrap-manager.rsc"] = genBootstrap(w, tpl);
    f["STAND.md"] = genStand(w, tpl);
    f["ONBOARDING.md"] = genPlan(w, tpl);
    if (queueDevs(w).length > 1) f["onboarding-queue.csv"] = genQueueCsv(w);
    f["wizard.json"] = dumps(w);
    return f;
  }

  // ------------------------------------------------------------ ZIP (unkomprimiert, ohne Bibliothek)
  let CRC = null;
  function crc32(b) {
    if (!CRC) {
      CRC = new Uint32Array(256);
      for (let n = 0; n < 256; n++) {
        let c = n;
        for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        CRC[n] = c >>> 0;
      }
    }
    let c = 0xffffffff;
    for (let i = 0; i < b.length; i++) c = CRC[(c ^ b[i]) & 0xff] ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
  }
  // files: [[Name, Text]] -> Uint8Array; date "YYYY-MM-DD" (12:00 Uhr) für die Zeitstempel
  function zip(files, date) {
    const enc = new TextEncoder(), parts = [], central = [];
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date || "") || [0, 2026, 1, 1];
    const dd = ((+m[1] - 1980) << 9) | (+m[2] << 5) | +m[3], dt = 12 << 11;
    let off = 0;
    const u16 = (v) => [v & 0xff, (v >>> 8) & 0xff];
    const u32 = (v) => [v & 0xff, (v >>> 8) & 0xff, (v >>> 16) & 0xff, (v >>> 24) & 0xff];
    for (const [name, text] of files) {
      const nb = enc.encode(name), data = enc.encode(text), crc = crc32(data);
      const common = [].concat(u16(20), u16(0x0800), u16(0), u16(dt), u16(dd), u32(crc), u32(data.length),
        u32(data.length), u16(nb.length), u16(0));
      const local = new Uint8Array([].concat(u32(0x04034b50), common));
      parts.push(local, nb, data);
      central.push(new Uint8Array([].concat(u32(0x02014b50), u16(20), common, u16(0), u16(0), u16(0), u32(0), u32(off))), nb);
      off += local.length + nb.length + data.length;
    }
    let clen = 0;
    for (const c of central) clen += c.length;
    const end = new Uint8Array([].concat(u32(0x06054b50), u16(0), u16(0), u16(files.length), u16(files.length),
      u32(clen), u32(off), u16(0)));
    const all = parts.concat(central, [end]);
    let len = 0;
    for (const a of all) len += a.length;
    const out = new Uint8Array(len);
    let p = 0;
    for (const a of all) { out.set(a, p); p += a.length; }
    return out;
  }

  // ------------------------------------------------------------ /export terse lesen (DT2.11)
  function exportLines(text) {
    // Fortsetzungszeilen (\ am Zeilenende) zusammenfügen; ohne terse gilt der Pfad aus einer eigenen Zeile
    const raw = text.replace(/\r/g, "").replace(/\\\n\s*/g, "").split("\n");
    const out = [];
    let path = "";
    for (const l0 of raw) {
      const l = l0.trim();
      if (!l || l.startsWith("#")) continue;
      const m = /^(\/[^=]*?)\s+(add|set|remove)\b(.*)$/.exec(l);
      if (m) { out.push([m[1].trim(), m[2], m[3]]); continue; }
      if (l.startsWith("/")) { path = l; continue; }
      const m2 = /^(add|set|remove)\b(.*)$/.exec(l);
      if (m2 && path) out.push([path, m2[1], m2[2]]);
    }
    return out;
  }
  function kv(args) {
    const r = {}, re = /([A-Za-z0-9-]+)=("(?:[^"\\]|\\.)*"|\S*)/g;
    let m;
    const a = args.replace(/\[[^\]]*\]/g, (x) => {
      const d = /default-name=(\S+)/.exec(x) || /name=(\S+)/.exec(x);
      if (d) r["_find"] = d[1].replace(/^"|"$/g, "");
      return "";
    });
    while ((m = re.exec(a))) {
      let v = m[2];
      if (v.startsWith('"')) v = v.slice(1, -1).replace(/\\(.)/g, "$1");
      r[m[1]] = v;
    }
    return r;
  }
  function expandIds(s) {
    const out = [];
    for (const p of String(s || "").split(",")) {
      const m = /^(\d+)-(\d+)$/.exec(p.trim());
      if (m) { for (let i = +m[1]; i <= +m[2] && out.length < 4096; i++) out.push(i); }
      else if (/^\d+$/.test(p.trim())) out.push(+p.trim());
    }
    return out;
  }
  // -> {name, model, serial, ip, role, ports:[{port,profile}], vlans:[{vid,name}], wifi}
  function parseExport(text, mgmtVlan, prefix) {
    const r = { name: "", model: "", serial: "", ip: "", role: "switch", ports: [], vlans: [], wifi: false };
    let m = /^#\s*model\s*=\s*(.+)$/m.exec(text);
    if (m) r.model = m[1].trim();
    m = /^#\s*serial number\s*=\s*(.+)$/m.exec(text);
    if (m) r.serial = m[1].trim();
    const bports = [], bvlans = [], vifs = {}, addrs = [];
    for (const [path, cmd, args] of exportLines(text)) {
      const a = kv(args);
      if (path === "/system identity" && cmd === "set" && a.name) r.name = a.name;
      else if (path === "/interface bridge port" && cmd === "add" && a.interface) bports.push(a);
      else if (path === "/interface bridge vlan" && cmd === "add") bvlans.push(a);
      else if (path === "/interface vlan" && cmd === "add" && a.name) vifs[a.name] = { vid: +a["vlan-id"], comment: a.comment || "" };
      else if (path === "/ip address" && cmd === "add" && a.address) addrs.push(a);
      else if (/^\/interface wifi/.test(path)) r.wifi = true;
    }
    if (r.wifi) r.role = "ap";
    // MGMT-Adresse: im MGMT-VLAN, sonst im MGMT-Netz, sonst die erste
    const ip = (a) => a.address.split("/")[0];
    let ad = addrs.find((a) => vifs[a.interface] && vifs[a.interface].vid === mgmtVlan) ||
      addrs.find((a) => prefix && ip(a).startsWith(prefix + ".")) || addrs[0];
    if (ad) r.ip = ip(ad);
    const tagged = {}, vids = new Set();
    for (const v of bvlans) {
      const ids = expandIds(v["vlan-ids"]);
      ids.forEach((i) => vids.add(i));
      for (const p of String(v.tagged || "").split(",")) {
        if (!p) continue;
        tagged[p] = tagged[p] || new Set();
        ids.forEach((i) => tagged[p].add(i));
      }
    }
    for (const n in vifs) vids.add(vifs[n].vid);
    for (const bp of bports) {
      const pvid = bp.pvid ? +bp.pvid : 1, tg = tagged[bp.interface];
      let prof = "";
      if (tg && tg.size) prof = pvid === 1 ? "trunk" : "hybrid:" + pvid;
      else if (pvid !== 1) prof = "access:" + pvid;
      if (pvid !== 1) vids.add(pvid);
      if (prof) r.ports.push({ port: bp.interface, profile: prof });
    }
    const vname = {};
    for (const n in vifs) if (!/^vlan\d+$/i.test(n)) vname[vifs[n].vid] = n.replace(/[^A-Za-z0-9_-]/g, "");
    r.vlans = [...vids].filter((v) => v > 1 && v <= 4094).sort((a, b) => a - b)
      .map((v) => ({ vid: v, name: vname[v] || "VLAN" + v }));
    return r;
  }

  // ------------------------------------------------------------ Schnellstart (nur Oberfläche, kein Gegenstück in sitewizard.py)
  // Einsteigerpfad: aus wenigen Antworten eine vollständige wizard.json mit den Vorgaben des Wizards.
  // o.layout: "router" = ein Router ist auch Manager, APs direkt daran; "switch" = Switch als Manager, Router und APs
  // daran (wie tools/chr-lab/wizard-lab.json). o.aps: Anzahl APs; o.guest, o.iot: Netze dazu; o.ssid, o.guestSsid,
  // o.iotSsid: Namen der WLANs; o.user, o.site, o.lang. Verwalten (o.access): "port" = Management-Port ether3 am
  // Manager (access:<MGMT-VLAN>, PC ohne VLAN-Tagging), "lanpc" = nur der PC o.pcIp im LAN, "lan" = ganzes LAN,
  // "mgmt" = nur aus dem MGMT-VLAN (PC kann Tagging); o.wg = zusätzlich WireGuard-Fernzugang.
  const QS_LAYOUTS = ["router", "switch"];
  const QS_ACCESS = ["port", "lanpc", "lan", "mgmt"];
  function quickstart(o) {
    o = o || {};
    const layout = QS_LAYOUTS.includes(o.layout) ? o.layout : "switch";
    const aps = Math.max(0, Math.min(20, i_(o.aps, 2)));
    const ssid = s_(o.ssid);
    const vlans = [{ vid: 20, name: "LAN", zone: "lan", dhcp: "100-200" }];
    if (o.iot) vlans.push({ vid: 30, name: "IOT", zone: "iot", dhcp: "100-200", isolate: true });
    if (o.guest) vlans.push({ vid: 40, name: "GAST", zone: "guest", dhcp: "100-200", isolate: true });
    const wan = { if: "ether1", dhcp: true };
    const devices = [];
    const port = o.access === "port";
    let hub;
    if (layout === "router") {
      hub = "rtr1";
      devices.push({ name: hub, role: "router,switch,manager", ring: 2, ip: "192.168.10.1", state: "new", uplink: "ether2", wan: wan });
    } else {
      hub = "cm1";
      devices.push({ name: hub, role: "switch,manager", ring: 2, ip: "192.168.10.2", state: "new", uplink: "ether1" });
      devices.push({ name: "rtr1", role: "router", ring: 2, ip: "192.168.10.1", state: "new", uplink: "ether2",
        peer: hub, peerPort: "ether2", wan: wan });
    }
    if (port) devices[0].ports = [{ port: "ether3", profile: "access:10" }];
    for (let i = 1; i <= aps; i++) {
      devices.push({ name: "ap" + i, role: "ap", ring: i === 1 ? 0 : 1, ip: "192.168.10." + (30 + i), state: "new",
        uplink: "ether1", peer: hub, peerPort: "ether" + (i + (port ? 3 : 2)) });
    }
    let extra = [];
    if (o.access === "lan") extra = ["192.168.20.0/24"];
    else if (o.access === "lanpc" && s_(o.pcIp)) extra = [s_(o.pcIp).includes("/") ? s_(o.pcIp) : s_(o.pcIp) + "/32"];
    const ssids = [{ key: "main", ssid: ssid, vlan: 20, bands: "2,5" }];
    if (o.guest) ssids.push({ key: "guest", ssid: s_(o.guestSsid), vlan: 40, bands: "2,5", isolation: true });
    if (o.iot) ssids.push({ key: "iot", ssid: s_(o.iotSsid), vlan: 30, bands: "2", legacy: true });
    return normalize({
      lang: s_(o.lang) || "de", site: s_(o.site) || "site-a",
      net: { mgmtVlan: 10, prefix: "192.168.10", gw: 1 },
      admin: { user: s_(o.user), mgmtExtra: extra, wg: !!o.wg },
      vlans: vlans, devices: devices, wifi: { country: s_(o.country) || "Germany", ssids: ssids },
    });
  }

  const api = {
    FORMAT, ONB_VLAN, ROLES, STATES, ZONES, FEATURES, QS_LAYOUTS, QS_ACCESS, normalize, dumps, validate, warnings, generate, planOrder,
    upstream, ipHint, routerId, linkProfile, primary, cfmDevices, children, fmt, zip, crc32, parseExport, has, roles,
    quickstart, mgmtPorts, routers,
  };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.cfmWizardCore = api;
})(typeof window !== "undefined" ? window : this);
