// cfm-radios.js – take over the channel proposal of $cfmWifiScan into wifi.rsc (cfm editor, DT3.5). build.py inserts
// the file at the mark in the editor; a file of its own, so that tools/editor/cfm-radios-test.py can check it alone
// (node). Only the scanned band is replaced per AP: the line "radios" of the 2.4 GHz proposals only names "2", that of
// the 5/6 GHz proposals all bands - this way pins of other bands, lists and "off" stay in any case.
// Way back: the old entry "radios" as a comment line behind the end of :global cfmWifi {…}.
const cfmRadios = (() => {
  // Place of the entry "radios"={…} in wifi.rsc (comment lines and strings skipped) -> {start, end}
  function find(txt) {
    let i = 0;
    let lineStart = true;
    while (i < txt.length) {
      const c = txt[i];
      if (lineStart && /^[ \t]*#/.test(txt.slice(i, i + 200))) { const n = txt.indexOf('\n', i); i = n < 0 ? txt.length : n + 1; continue; }
      lineStart = c === '\n';
      if (c === '"') {
        if (txt.startsWith('"radios"=', i)) {
          const o = i + '"radios"='.length;
          if (txt[o] !== '{') throw new Error({%EDT600%});
          const e = close(txt, o);
          return { start: i, end: e };
        }
        i = skipStr(txt, i);
        continue;
      }
      i++;
    }
    return null;
  }
  function skipStr(txt, i) {
    let j = i + 1;
    while (j < txt.length && txt[j] !== '"') { if (txt[j] === '\\') j++; j++; }
    return j + 1;
  }
  // Index behind the bracket matching txt[o] = '{'
  function close(txt, o) {
    let d = 0;
    let i = o;
    while (i < txt.length) {
      const c = txt[i];
      if (c === '"') { i = skipStr(txt, i); continue; }
      if (c === '{') d++;
      if (c === '}') { d--; if (d === 0) return i + 1; }
      i++;
    }
    throw new Error({%EDT601%});
  }
  // {"a"={"2"="2412";"5"="5180/80"};"b"={…}} -> [[ap, [[band, value], …]], …] (the order stays)
  function parse(s) {
    let i = 0;
    const ws = () => { while (i < s.length && /\s/.test(s[i])) i++; };
    const str = () => {
      ws();
      if (s[i] !== '"') throw new Error({%EDT602 x=(JSON.stringify(s.slice(i, i + 20)))%});
      const e = skipStr(s, i);
      const v = s.slice(i + 1, e - 1);
      i = e;
      return v;
    };
    const arr = (inner) => {
      ws();
      if (s[i] !== '{') throw new Error({%EDT603 x=(JSON.stringify(s.slice(i, i + 20)))%});
      i++;
      const out = [];
      ws();
      if (s[i] === '}') { i++; return out; }
      for (;;) {
        const k = str();
        ws();
        if (s[i] !== '=') throw new Error({%EDT208 k=k%});
        i++;
        ws();
        let v;
        // Values as raw text (with quotation marks if they had any) - this way "2412" stays a text
        if (inner) {
          if (s[i] === '"') { const st = i; str(); v = s.slice(st, i); }
          else { const m = /^[-0-9]+/.exec(s.slice(i)); if (!m) throw new Error({%EDT604 k=k%}); v = m[0]; i += m[0].length; }
        } else v = arr(true);
        out.push([k, v]);
        ws();
        if (s[i] === ';') { i++; continue; }
        if (s[i] === '}') { i++; return out; }
        throw new Error({%EDT605 x=(JSON.stringify(s.slice(i, i + 20)))%});
      }
    };
    const r = arr(false);
    ws();
    if (i !== s.length) throw new Error({%EDT606 x=(JSON.stringify(s.slice(i, i + 20)))%});
    return r;
  }
  const q = (v) => '"' + v + '"';
  const unq = (v) => (v && v[0] === '"' ? v.slice(1, -1) : v);
  const apStr = (ap, bands) => q(ap) + '={' + bands.map(([b, v]) => q(b) + '=' + v).join(';') + '}';
  // Line from the output ('  wifi.rsc: "radios"={…}') -> text of the array
  function lineValue(line) {
    const p = line.indexOf('"radios"=');
    if (p < 0) throw new Error({%EDT607%});
    return line.slice(p + '"radios"='.length).trim();
  }
  // txt = wifi.rsc, line = line from $cfmWifiScan, band = "2"|"5"|"6", note = text for the way-back comment
  function apply(txt, line, band, note) {
    const r = find(txt);
    if (!r) throw new Error({%EDT608%});
    const oldTxt = txt.slice(r.start + '"radios"='.length, r.end);
    const cur = parse(oldTxt);
    const prop = parse(lineValue(line));
    const changes = [];
    prop.forEach(([ap, bands]) => {
      const nv = (bands.find(([b]) => b === band) || [])[1];
      if (nv === undefined) return;
      let e = cur.find(([a]) => a === ap);
      if (!e) { e = [ap, []]; cur.push(e); }
      const bb = e[1].find(([b]) => b === band);
      const ov = bb ? bb[1] : '';
      if (unq(ov) === unq(nv)) return;
      if (bb) bb[1] = nv; else e[1].push([band, nv]);
      changes.push(ap + ' ' + band + ': ' + (unq(ov) || {%EDT609%}) + ' -> ' + unq(nv));
    });
    // Indentation of the line with "radios", one line per AP as in the site files
    const ls = txt.lastIndexOf('\n', r.start) + 1;
    const ind = /^[ \t]*/.exec(txt.slice(ls))[0];
    const pretty = '"radios"={' + (cur.length ? '\n' + cur.map(([a, b]) => ind + '  ' + apStr(a, b)).join(';\n') + '\n' + ind : '') + '}';
    let out = txt.slice(0, r.start) + pretty + txt.slice(r.end);
    if (changes.length) {
      const old1 = '"radios"={' + parse(oldTxt).map(([a, b]) => apStr(a, b)).join(';') + '}';
      const com = {%EDT610 note=note x=(changes.join(', ')) old1=old1%};
      // behind the end of the array (first line "}" after the entry), otherwise at the end of the file
      const m = /\n\}[ \t]*(\r?\n|$)/.exec(out.slice(r.start));
      if (m) {
        const at = r.start + m.index + m[0].length;
        out = out.slice(0, at) + (m[1] ? '' : '\n') + com + '\n' + out.slice(at);
      } else out = out.replace(/\n?$/, '\n') + com + '\n';
    }
    return { text: out, changes, pretty };
  }
  // Line "Proposal <plan> cost <n> …" in the language of the build (SCN015, DG1.7.2): words from the text of the
  // message
  const PROP = (() => {
    const t = {%SCN015 md='\u0001' r='\u0002' s='\u0003'%};
    const esc = (x) => x.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const word = t.split('\u0001')[0];
    const cost = t.split('\u0001')[1].split('\u0002')[0];
    return { line: new RegExp('^' + esc(word) + '\\s+(\\S+)\\s+' + esc(cost) + '\\s+(\\S+)'), start: new RegExp('^' + esc(word)) };
  })();
  // Proposals from the output: [{name, kosten, line}]
  function proposals(out) {
    const res = [];
    const ls = String(out).split('\n');
    ls.forEach((l, i) => {
      const m = PROP.line.exec(l);
      if (!m) return;
      for (let j = i + 1; j < Math.min(ls.length, i + 4); j++) {
        if (/^\s*wifi\.rsc: "radios"=/.test(ls[j])) { res.push({ name: m[1], kosten: m[2], line: ls[j].trim() }); break; }
        if (PROP.start.test(ls[j])) break;
      }
    });
    return res;
  }
  return { find, parse, apply, proposals };
})();
