#!/usr/bin/env python3
"""Übersetzungen der Doku abschnittsweise verfolgen (DG1.7.1, TODO 108).

Aufruf (aus dem Wurzelverzeichnis des Repos):
  tools/doc-sync.py check [--release] [--hook]   offene Abschnitte, Gerüst, Links, Codeblöcke prüfen
  tools/doc-sync.py status                         je Dokument: Abschnitte gesamt, offen, markiert
  tools/doc-sync.py ok <doc> <nr> ... | --all [--only <sprache>]
                                                   Abschnitte als gleichwertig bestätigen (nach dem Nachziehen
                                                   oder bei reinen Korrekturen); entfernt ihre Hinweise. Mit
                                                   --nur nur diese Fassung (z.B. Korrektur, Übersetzung steht aus)
  tools/doc-sync.py mark <doc> <nr> <sprache> [--pending]
                                                   Hinweis „möglicherweise veraltet“ (bzw. „Übersetzung
                                                   ausstehend“) mit Link auf die aktuelle Fassung einsetzen
  tools/doc-sync.py init <doc> <sprache>=<datei> ...  Dokument aufnehmen und alle Abschnitte bestätigen
  tools/doc-sync.py stub <doc> <sprache> <datei>   neue Sprachfassung als Gerüst anlegen: alle Überschriften,
                                                   jeder Abschnitt mit „Übersetzung ausstehend“
  tools/doc-sync.py known-issues                   markierte Abschnitte als Markdown-Liste (Release-Notes)

Ein Abschnitt ist der Text von einer Überschrift bis zur nächsten (Codeblöcke zählen nicht als Überschriften).
Codeblöcke müssen in allen Sprachen bis auf Kommentare gleich sein (Warnung), außer ```text (Diagramme, Ausgaben).
Alle Fassungen eines Dokuments haben dasselbe Gerüst (Ebene und Nummer jeder Überschrift, in gleicher
Reihenfolge). Schlüssel eines Abschnitts ist die Nummer am Anfang der Überschrift (8.23), ohne Nummer die
Elternnummer und die Position unter ihr (8.6/2); der Text vor der ersten Überschrift heißt 0.
docs/i18n-sync.json hält je Abschnitt den Hash jeder Fassung zum Zeitpunkt der letzten Bestätigung. Der Hash
ignoriert Leerzeichen, Zeilenumbrüche, die Nummer der Überschrift (Umnummerieren ist keine Änderung) und die
Hinweise von „mark“/„stub“.

Status eines Abschnitts: gleich (keine Fassung geändert) · offen (eine Fassung geändert, die anderen nachziehen;
oder alle geändert: prüfen und bestätigen) · markiert (offen, aber die veraltete Fassung trägt den Hinweis: für
ein Release erlaubt, steht unter „Known issues“).

Exit-Code von check: 0 ohne Befund; 1 bei offenen Abschnitten (mit --release: nur unmarkierte), Fehlern im
Gerüst oder kaputten Links. --hook gibt nur aus und endet immer mit 0 (pre-commit warnt, blockiert nicht).
"""
import argparse
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
STORE = ROOT / "docs" / "i18n-sync.json"

NAMEN = {"de": {"de": "deutsche Fassung", "en": "englische Fassung"},
         "en": {"de": "German version", "en": "English version"}}
HINWEIS = {"de": {"ausstehend": "Übersetzung ausstehend", "veraltet": "Möglicherweise veraltet", "aktuell": "aktuell"},
           "en": {"ausstehend": "Translation pending", "veraltet": "Possibly outdated", "aktuell": "current"}}
HINWEIS_RX = re.compile(r"^> \*\*(" + "|".join(re.escape(t) for h in HINWEIS.values()
                                                for k, t in h.items() if k != "aktuell") + r")\*\*")
NUMMER_RX = re.compile(r"^(\d+(?:\.\d+)*)\.?\s+")
UEBERSCHRIFT_RX = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
ZAUN_RX = re.compile(r"^\s*(```|~~~)")
LINK_RX = re.compile(r"\]\(([^)\s]*?)#([^)\s]+)\)")


class Abschnitt:
    def __init__(self, ebene, titel, nr_zeile):
        self.ebene, self.titel, self.zeile = ebene, titel, nr_zeile
        self.schluessel = ""
        self.text = []          # Zeilen ohne Überschrift
        self.hinweis = False

    def hash(self):
        titel = NUMMER_RX.sub("", self.titel)
        inhalt = [z for z in self.text if not HINWEIS_RX.match(z)]
        norm = " ".join((titel + "\n" + "\n".join(inhalt)).split())
        return hashlib.sha256(norm.encode()).hexdigest()[:16]

    def code(self):
        """Codeblöcke ohne Kommentare und Leerraum (Vergleich zwischen den Sprachen). Blöcke mit ```text
        (Diagramme, Beispielausgaben) sind übersetzbarer Text und zählen nicht."""
        bloecke, akt, text_block = [], None, False
        for z in self.text:
            if ZAUN_RX.match(z):
                if akt is None:
                    akt, text_block = [], z.strip().lstrip("`~").strip() == "text"
                else:
                    if not text_block:
                        bloecke.append("\n".join(x for x in akt if x))
                    akt = None
            elif akt is not None:
                akt.append(" ".join(re.sub(r"(^|\s)(#|//).*$", "", z).split()))
        return bloecke


def zerlege(text):
    """Text → Liste von Abschnitten (erster = Vorspann mit Schlüssel 0)."""
    vor = Abschnitt(0, "", 0)
    vor.schluessel = "0"
    teile, im_code = [vor], False
    for i, z in enumerate(text.split("\n"), 1):
        if ZAUN_RX.match(z):
            im_code = not im_code
        m = None if im_code else UEBERSCHRIFT_RX.match(z)
        if m:
            teile.append(Abschnitt(len(m.group(1)), m.group(2), i))
        else:
            teile[-1].text.append(z)
    # Schlüssel: Nummer, sonst Elternschlüssel/Position unter den unnummerierten Kindern
    stapel, zaehler = [vor], {}
    for a in teile[1:]:
        while stapel[-1].ebene >= a.ebene:
            stapel.pop()
        eltern = stapel[-1]
        m = NUMMER_RX.match(a.titel)
        if m:
            a.schluessel = m.group(1)
        else:
            zaehler[id(eltern)] = zaehler.get(id(eltern), 0) + 1
            basis = "" if eltern.schluessel == "0" else eltern.schluessel
            a.schluessel = f"{basis}/{zaehler[id(eltern)]}"
        stapel.append(a)
    for a in teile:
        a.hinweis = any(HINWEIS_RX.match(z) for z in a.text)
    if not "".join(vor.text).strip():
        teile.pop(0)
    return teile


def slug(titel, vergeben):
    """Anker wie GitHub ihn aus einer Überschrift bildet (mit -1, -2 … bei Dopplungen)."""
    t = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", titel).lower()
    t = re.sub(r"<[^>]+>", "", t)
    s = re.sub(r"[^\w\- ]", "", t).replace(" ", "-")
    n = vergeben.get(s, 0)
    vergeben[s] = n + 1
    return s if n == 0 else f"{s}-{n}"


def anker(teile):
    vergeben = {}
    return {a.schluessel: slug(a.titel, vergeben) for a in teile if a.ebene}


def laden():
    if STORE.exists():
        return json.loads(STORE.read_text(encoding="utf-8"))
    return {"version": 1, "docs": {}}


def speichern(st):
    """Eine Zeile je Abschnitt: kleine, lesbare Diffs bei jeder Bestätigung."""
    j = lambda x: json.dumps(x, ensure_ascii=False)
    out = ['{', f' "version": {j(st.get("version", 1))},', ' "docs": {']
    docs = list(st["docs"].items())
    for i, (doc, d) in enumerate(docs):
        out.append(f'  {j(doc)}: {{')
        out.append(f'   "files": {j(d["files"])},')
        out.append('   "sections": {')
        sek = list(d.get("sections", {}).items())
        out += [f'    {j(k)}: {j(v)}' + ("," if n < len(sek) - 1 else "") for n, (k, v) in enumerate(sek)]
        out.append('   }')
        out.append('  }' + ("," if i < len(docs) - 1 else ""))
    out += [' }', '}']
    STORE.write_text("\n".join(out) + "\n", encoding="utf-8")


def fassungen(st, doc):
    if doc not in st["docs"]:
        sys.exit(f"Unbekanntes Dokument {doc!r} (bekannt: {', '.join(st['docs']) or 'keins'}).")
    out = {}
    for sp, datei in st["docs"][doc]["files"].items():
        p = ROOT / datei
        if not p.exists():
            sys.exit(f"{doc}: Datei {datei} ({sp}) fehlt.")
        out[sp] = (datei, zerlege(p.read_text(encoding="utf-8")))
    return out


def geruest_fehler(doc, fs):
    """Gleiches Gerüst in allen Fassungen? Liefert Fehlertexte (leer = gleich)."""
    sp = list(fs)
    ref = [(a.ebene, a.schluessel) for a in fs[sp[0]][1]]
    fehler = []
    for s in sp[1:]:
        ist = [(a.ebene, a.schluessel) for a in fs[s][1]]
        if ist != ref:
            for i, (x, y) in enumerate(zip(ref + [None] * len(ist), ist + [None] * len(ref))):
                if x != y:
                    za = fs[s][1][i].zeile if i < len(ist) else "Ende"
                    zeig = lambda e: "Ende" if e is None else "#" * e[0] + " " + e[1]
                    fehler.append(f"{doc}: Gerüst {s} weicht von {sp[0]} ab bei Überschrift {i + 1} "
                                  f"({fs[s][0]}:{za}): {sp[0]} {zeig(x)}, {s} {zeig(y)}")
                    break
        dups = {k for k in (a.schluessel for a in fs[s][1]) if [b.schluessel for b in fs[s][1]].count(k) > 1}
        if dups:
            fehler.append(f"{doc}: Schlüssel doppelt in {fs[s][0]}: {', '.join(sorted(dups))}")
    return fehler


def link_fehler(st):
    """Links auf Anker (#…) in getrackten Dateien: kommen sie an?"""
    anker_je_datei, fehler = {}, []
    dateien = {d for doc in st["docs"].values() for d in doc["files"].values()}

    def anker_von(rel):
        if rel not in anker_je_datei:
            p = ROOT / rel
            if p.exists():
                t = p.read_text(encoding="utf-8")
                anker_je_datei[rel] = set(anker(zerlege(t)).values()) | set(re.findall(r'id="([^"]+)"', t))
            else:
                anker_je_datei[rel] = None
        return anker_je_datei[rel]

    for rel in sorted(dateien):
        p = ROOT / rel
        im_code = False
        for nr, z in enumerate(p.read_text(encoding="utf-8").split("\n"), 1):
            if ZAUN_RX.match(z):
                im_code = not im_code
            if im_code:
                continue
            for ziel, a in LINK_RX.findall(z):
                if ziel.startswith(("http:", "https:", "mailto:")):
                    continue
                zrel = rel if not ziel else str((p.parent / ziel).resolve().relative_to(ROOT))
                if not zrel.endswith(".md") or not (ROOT / zrel).exists():
                    continue
                vorhanden = anker_von(zrel)
                if vorhanden is not None and a not in vorhanden:
                    fehler.append(f"{rel}:{nr}: Link auf #{a} in {zrel} kommt nicht an")
    return fehler


def zustand(st, doc, fs, paare=None):
    """Je Schlüssel: (status, geändert, nachzuziehen, unbestätigt, markiert).

    status: gleich · neu (noch nie bestätigt) · beide (alle bestätigten Fassungen geändert) · offen.
    nachzuziehen: Fassungen, die der Änderung einer anderen folgen müssen; unbestätigt: Fassungen ohne Hash
    (z.B. aus stub), die noch übersetzt bzw. bestätigt werden müssen.
    """
    gesp = st["docs"][doc].setdefault("sections", {})
    paare = paare or {}
    sp = list(fs)
    je = {s: {a.schluessel: a for a in fs[s][1]} for s in sp}
    erg = {}
    for k in je[sp[0]]:
        alt = gesp.get(k) or gesp.get(paare.get(k, ""), {})
        h = {s: je[s][k].hash() for s in sp}
        markiert = [s for s in sp if je[s][k].hinweis]
        bekannt = [s for s in sp if s in alt]
        geaendert = [s for s in bekannt if alt[s] != h[s]]
        unbestaetigt = [s for s in sp if s not in alt]
        if not alt:
            erg[k] = ("neu", [], [], unbestaetigt, markiert)
        elif not geaendert and not unbestaetigt:
            erg[k] = ("gleich", [], [], [], markiert)
        elif geaendert and len(geaendert) == len(bekannt) > 1:
            erg[k] = ("beide", geaendert, [], unbestaetigt, markiert)
        else:
            nachziehen = [s for s in bekannt if s not in geaendert] if geaendert else []
            erg[k] = ("offen", geaendert, nachziehen, unbestaetigt, markiert)
    return erg


def umnummeriert(st, doc, fs):
    """Abschnitte, deren Schlüssel sich nur durch Umnummerieren geändert hat: neu → alt."""
    gesp = st["docs"][doc].get("sections", {})
    sp = list(fs)
    je = {s: {a.schluessel: a.hash() for a in fs[s][1]} for s in sp}
    neu = {k: {s: je[s][k] for s in sp} for k in je[sp[0]]}
    frei = {k: v for k, v in gesp.items() if k not in neu}
    paare = {}
    for k, h in neu.items():
        if k in gesp:
            continue
        for ka in list(frei):
            if frei[ka] == h:
                paare[k] = ka
                del frei[ka]
                break
    return paare


def bewerte(st, doc, fs):
    """Befunde eines Dokuments: (Zeilen, offen?, markierte (doc, nr, sprache))."""
    zeilen, offen, markiert_liste = [], False, []
    paare = umnummeriert(st, doc, fs)
    for k_neu, k_alt in paare.items():
        zeilen.append(f"{doc} {k_alt} → {k_neu}: nur umnummeriert (das nächste „ok“ übernimmt das)")
    erste = list(fs)[0]
    for k, (stat, ge, nz, ub, ma) in zustand(st, doc, fs, paare).items():
        zeile = next(b for b in fs[erste][1] if b.schluessel == k).zeile
        ort = f"{doc} {k} ({fs[erste][0]}:{zeile})"
        if stat == "gleich":
            if ma:
                zeilen.append(f"{ort}: gleich, Hinweis in {', '.join(ma)} überflüssig (ok entfernt ihn)")
            continue
        if stat == "beide":
            zeilen.append(f"{ort}: in {', '.join(ge)} geändert – prüfen, dann ok")
            offen = True
        elif stat == "neu" and len(ub) == len(fs) and not ma:
            zeilen.append(f"{ort}: neu – nach dem Übersetzen bestätigen mit ok")
            offen = True
        for s in nz + ub:
            if s in ma:
                markiert_liste.append((doc, k, s))
            elif stat == "offen" and s in nz:
                zeilen.append(f"{ort}: in {', '.join(ge)} geändert, {s} nachziehen (oder mark)")
                offen = True
            elif stat != "beide" and not (stat == "neu" and len(ub) == len(fs)):
                zeilen.append(f"{ort}: {s} ohne Hinweis und unbestätigt – übersetzt? dann ok")
                offen = True
        if stat == "offen" and ge and not nz and not ub:
            zeilen.append(f"{ort}: geändert – bestätigen mit ok")
            offen = True
    # Codeblöcke dürfen sich nur in Kommentaren unterscheiden (Warnung, kein Fehler)
    sp = list(fs)
    for i, a0 in enumerate(fs[erste][1]):
        for s in sp[1:]:
            b = fs[s][1][i]
            if not (a0.hinweis or b.hinweis) and a0.code() != b.code():
                zeilen.append(f"Warnung {doc} {a0.schluessel}: Codeblöcke {erste}/{s} unterscheiden sich nicht nur "
                              f"in Kommentaren ({fs[s][0]}:{b.zeile})")
    return zeilen, offen, markiert_liste


def cmd_check(st, a):
    befunde, offen, markiert_liste, fehler = [], False, [], False
    for doc in st["docs"]:
        fs = fassungen(st, doc)
        g = geruest_fehler(doc, fs)
        if g:
            befunde += g
            fehler = True
            continue
        z, o, m = bewerte(st, doc, fs)
        befunde += z
        offen |= o
        markiert_liste += m
    links = link_fehler(st)
    befunde += links
    fehler |= bool(links)
    for b in befunde:
        print(b)
    if markiert_liste:
        print(f"markiert (für ein Release erlaubt, Known issues): {len(markiert_liste)} Abschnitte")
    blockiert = fehler or offen or (markiert_liste and not a.release)
    if a.hook:
        if fehler or offen:
            print("doc-sync: offene Übersetzungen oder Fehler (Commit geht trotzdem durch)")
        return 0
    if not befunde and not markiert_liste:
        print("doc-sync: alle Fassungen gleich")
    return 1 if blockiert else 0


def cmd_status(st, a):
    for doc in st["docs"]:
        fs = fassungen(st, doc)
        if geruest_fehler(doc, fs):
            print(f"{doc}: Gerüst ungleich (Details: check)")
            continue
        z = zustand(st, doc, fs, umnummeriert(st, doc, fs))
        gleich = sum(1 for v in z.values() if v[0] == "gleich")
        mark = sum(1 for v in z.values() if v[0] != "gleich" and (v[2] + v[3]) and all(s in v[4] for s in v[2] + v[3]))
        print(f"{doc} ({', '.join(f'{s}={d}' for s, (d, _) in fs.items())}): {len(z)} Abschnitte, {gleich} gleich, "
              f"{len(z) - gleich - mark} offen, {mark} markiert")
    return 0


def hinweise_entfernen(datei, schluessel):
    p = ROOT / datei
    teile = zerlege(p.read_text(encoding="utf-8"))
    weg = {a.zeile for a in teile if a.schluessel in schluessel}
    zeilen = p.read_text(encoding="utf-8").split("\n")
    out, i, aktiv = [], 0, False
    starts = {a.zeile: a.schluessel for a in teile if a.ebene}
    while i < len(zeilen):
        nr = i + 1
        if nr in starts:
            aktiv = nr in weg
        if aktiv and HINWEIS_RX.match(zeilen[i]):
            if out and out[-1] == "" and i + 1 < len(zeilen) and zeilen[i + 1] == "":
                i += 1  # Leerzeile nach dem Hinweis mit entfernen
            i += 1
            continue
        out.append(zeilen[i])
        i += 1
    if out != zeilen:
        p.write_text("\n".join(out), encoding="utf-8")


def cmd_ok(st, a):
    fs = fassungen(st, a.doc)
    g = geruest_fehler(a.doc, fs)
    if g:
        print("\n".join(g))
        sys.exit("Erst das Gerüst angleichen, dann bestätigen.")
    gesp = st["docs"][a.doc].setdefault("sections", {})
    for k_neu, k_alt in umnummeriert(st, a.doc, fs).items():
        gesp[k_neu] = gesp.pop(k_alt)
    alle = [x.schluessel for x in fs[list(fs)[0]][1]]
    ziel = alle if a.all else a.nr
    unbekannt = [k for k in ziel if k not in alle]
    if unbekannt:
        sys.exit(f"Unbekannte Abschnitte: {', '.join(unbekannt)}")
    sprachen = a.nur or list(fs)
    for s in sprachen:
        if s not in fs:
            sys.exit(f"{a.doc} hat keine Fassung {s!r}")
        hinweise_entfernen(fs[s][0], set(ziel))
    fs = fassungen(st, a.doc)
    for k in ziel:
        eintrag = gesp.setdefault(k, {})
        for s in sprachen:
            eintrag[s] = next(b for b in fs[s][1] if b.schluessel == k).hash()
    if a.all:
        for k in [k for k in gesp if k not in alle]:
            del gesp[k]
    speichern(st)
    print(f"{a.doc}: {len(ziel)} Abschnitte bestätigt")
    return 0


def hinweis_zeile(st, doc, sprache, art, k, fs):
    andere = [s for s in fs if s != sprache]
    quelle = andere[0]
    texte = HINWEIS.get(sprache, HINWEIS["en"])
    namen = NAMEN.get(sprache, NAMEN["en"])
    p_von = (ROOT / fs[sprache][0]).parent
    ziel = (ROOT / fs[quelle][0])
    rel = str(ziel.relative_to(p_von)) if ziel.is_relative_to(p_von) else str(ziel.relative_to(ROOT))
    ank = anker(fs[quelle][1]).get(k, "")
    return f"> **{texte[art]}** – {texte['aktuell']}: [{namen.get(quelle, quelle)}]({rel}#{ank})"


def cmd_mark(st, a):
    fs = fassungen(st, a.doc)
    if a.sprache not in fs:
        sys.exit(f"{a.doc} hat keine Fassung {a.sprache!r}")
    datei, teile = fs[a.sprache]
    ab = next((b for b in teile if b.schluessel == a.nr), None)
    if not ab or not ab.ebene:
        sys.exit(f"Abschnitt {a.nr} nicht gefunden")
    if ab.hinweis:
        print(f"{a.doc} {a.nr} ({a.sprache}) hat schon einen Hinweis")
        return 0
    zeilen = (ROOT / datei).read_text(encoding="utf-8").split("\n")
    zeile = hinweis_zeile(st, a.doc, a.sprache, "ausstehend" if a.ausstehend else "veraltet", a.nr, fs)
    zeilen[ab.zeile:ab.zeile] = ["", zeile]
    (ROOT / datei).write_text("\n".join(zeilen), encoding="utf-8")
    print(f"{datei}:{ab.zeile + 2}: {zeile}")
    return 0


def cmd_init(st, a):
    files = {}
    for x in a.fassung:
        sp, _, datei = x.partition("=")
        if not datei or not (ROOT / datei).exists():
            sys.exit(f"Fassung {x!r}: Form <sprache>=<datei>, Datei muss existieren")
        files[sp] = datei
    st["docs"][a.doc] = {"files": files, "sections": {}}
    a.all, a.nr, a.nur = True, [], None
    return cmd_ok(st, a)


def cmd_stub(st, a):
    fs = fassungen(st, a.doc)
    if a.sprache in fs:
        sys.exit(f"{a.doc} hat schon eine Fassung {a.sprache}")
    p = ROOT / a.datei
    if p.exists():
        sys.exit(f"{a.datei} existiert schon")
    quelle = list(fs)[0]
    fs_neu = dict(fs)
    fs_neu[a.sprache] = (a.datei, [])
    out = []
    for b in fs[quelle][1]:
        if b.ebene == 0:
            out += [f"> **{HINWEIS.get(a.sprache, HINWEIS['en'])['ausstehend']}**", ""]
            continue
        out += ["#" * b.ebene + " " + b.titel, "", hinweis_zeile(st, a.doc, a.sprache, "ausstehend",
                                                                 b.schluessel, fs_neu), ""]
    p.write_text("\n".join(out), encoding="utf-8")
    st["docs"][a.doc]["files"][a.sprache] = a.datei
    speichern(st)
    print(f"{a.datei}: Gerüst mit {len(fs[quelle][1])} Abschnitten angelegt; Überschriften übersetzen, "
          f"Abschnitte füllen und je Abschnitt bestätigen: tools/doc-sync.py ok {a.doc} <nr>")
    return 0


def cmd_known(st, a):
    for doc in st["docs"]:
        fs = fassungen(st, doc)
        if geruest_fehler(doc, fs):
            continue
        for d, k, s in bewerte(st, doc, fs)[2]:
            titel = next(b for b in fs[s][1] if b.schluessel == k).titel
            print(f"* `{fs[s][0]}` {k} „{NUMMER_RX.sub('', titel)}“: Fassung {s} ausstehend bzw. veraltet")
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("check")
    c.add_argument("--release", action="store_true", help="markierte Abschnitte erlauben (Known issues)")
    c.add_argument("--hook", action="store_true", help="nur warnen, Exit-Code immer 0")
    sub.add_parser("status")
    o = sub.add_parser("ok")
    o.add_argument("doc")
    o.add_argument("nr", nargs="*")
    o.add_argument("--all", action="store_true")
    o.add_argument("--only", "--nur", dest="nur", action="append", metavar="SPRACHE",
                   help="nur diese Fassung bestätigen (Hinweise der anderen bleiben)")
    m = sub.add_parser("mark")
    m.add_argument("doc")
    m.add_argument("nr")
    m.add_argument("sprache")
    m.add_argument("--pending", "--ausstehend", dest="ausstehend", action="store_true")
    i = sub.add_parser("init")
    i.add_argument("doc")
    i.add_argument("fassung", nargs="+")
    s = sub.add_parser("stub")
    s.add_argument("doc")
    s.add_argument("sprache")
    s.add_argument("datei")
    sub.add_parser("known-issues")
    a = ap.parse_args(argv)
    if a.cmd == "ok" and not a.all and not a.nr:
        ap.error("ok braucht Abschnittsnummern oder --all")
    st = laden()
    return {"check": cmd_check, "status": cmd_status, "ok": cmd_ok, "mark": cmd_mark, "init": cmd_init,
            "stub": cmd_stub, "known-issues": cmd_known}[a.cmd](st, a)


if __name__ == "__main__":
    sys.exit(main())
