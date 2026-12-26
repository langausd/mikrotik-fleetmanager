#!/usr/bin/env python3
"""survey – evaluate answers to the survey (docs/en/SURVEY.md).

Reads answers from two sources and adds them up, no matter in which language they were filled in:
  * GitHub issues from the forms "Umfrage" / "Survey" (.github/ISSUE_TEMPLATE/), with --github
  * filled-in copies of SURVEY.md (sent back by mail, boxes as [x]), as files

Usage:
  tools/survey.py --github [--repo owner/name]        fetch issues (public; GITHUB_TOKEN is used if set)
  tools/survey.py answer1.md answer2.md …             evaluate files (also together with --github)
  Options: --lang de|en (language of the report), --contacts (print contact details from question 18 too), -o report.md

The report (Markdown) counts the answers per question, sorts the functions from question 13 by votes and lists the
free texts. Without --contacts contact details are left out. Only the standard library.
"""
import json
import os
import re
import sys
import urllib.request

HIER = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HIER)
sys.path.insert(0, HIER)
import i18n  # noqa: E402

FRAGE = re.compile(r"^(\d+)\. \*\*(.+?)\*\*(.*)$")
KASTEN = re.compile(r"\[([ xX])\] ([^\[]+?)(?=\s{2,}\[[ xX]\]|$)")
KONTAKT = 18
LEER = ("", "_No response_", "____", "-", "None")


def bogen(lang):
    """{no: {"q": question, "opts": [option …], "frei": bool}} from docs/<lang>/SURVEY.md"""
    out, cur = {}, None
    with open(os.path.join(ROOT, "docs", lang, "SURVEY.md"), encoding="utf-8") as fh:
        for z in fh:
            z = z.rstrip()
            m = FRAGE.match(z.strip())
            if m:
                cur = out.setdefault(int(m.group(1)), {"q": m.group(2), "opts": [], "frei": "____" in m.group(3)})
                continue
            if cur is None or z.startswith("## "):
                cur = None if z.startswith("## ") else cur
                continue
            for _x, t in KASTEN.findall(z.strip().lstrip("* ").strip()):
                if "____" in t:
                    cur["frei"] = True
                else:
                    cur["opts"].append(t.strip())
            if "____" in z and not KASTEN.search(z):
                cur["frei"] = True
    return out


def norm(t):
    # without the marks "✔"/"(✔)" (already part of 1.0): copies from before 1.0 do not have them yet
    return re.sub(r"\s+", " ", re.sub(r"\(?✔\)?", "", t.replace("`", ""))).strip().lower()


class Auswertung:
    def __init__(self):
        self.boegen = {lg: bogen(lg) for lg in ("de", "en")}
        self.n = 0
        self.zahl = {}          # (no, index of the option) -> votes
        self.frei = {}          # no -> [text]
        self.quellen = []

    def option(self, nr, text):
        """Index of the option in one of the languages, otherwise None"""
        t = norm(text)
        for b in self.boegen.values():
            for i, o in enumerate(b.get(nr, {}).get("opts", [])):
                if norm(o) == t:
                    return i
        return None

    def antwort(self, felder, quelle):
        """felder: {Nr: (angekreuzte Texte, Freitext)}"""
        if not any(a or f for a, f in felder.values()):
            return
        self.n += 1
        self.quellen.append(quelle)
        for nr, (angekreuzt, frei) in felder.items():
            for t in angekreuzt:
                i = self.option(nr, t)
                if i is None:
                    self.frei.setdefault(nr, []).append(t)
                else:
                    self.zahl[(nr, i)] = self.zahl.get((nr, i), 0) + 1
            if frei and frei.strip() not in LEER:
                self.frei.setdefault(nr, []).append(frei.strip())

    # ------------------------------------------------------------ Sources
    def issue(self, body, quelle):
        """Text of an issue from the form: sections '### <no>. <question>'"""
        felder = {}
        for m in re.finditer(r"^### (\d+)\. [^\n]*\n(.*?)(?=^### |\Z)", body or "", re.M | re.S):
            nr, inhalt = int(m.group(1)), m.group(2).strip()
            a, f = felder.get(nr, ([], ""))
            haken = re.findall(r"^- \[[xX]\] (.+)$", inhalt, re.M)
            if haken or re.search(r"^- \[ \] ", inhalt, re.M):
                a = a + [h.strip() for h in haken]
            elif inhalt not in LEER:
                if self.option(nr, inhalt) is not None:
                    a = a + [inhalt]
                else:
                    f = (f + " " + inhalt).strip()
            felder[nr] = (a, f)
        self.antwort(felder, quelle)

    def datei(self, text, quelle):
        """filled-in copy of SURVEY.md"""
        if re.search(r"^### \d+\. ", text, re.M):
            return self.issue(text, quelle)
        felder, nr, block = {}, None, []

        def fertig():
            if nr is None:
                return
            a, frei = [], []
            for z in block:
                rest = z
                for x, t in KASTEN.findall(z.strip().lstrip("* ").strip()):
                    if x in "xX":
                        if self.option(nr, t) is None and ":" in t:
                            # "other: own scripts" – the text after the colon is the answer
                            frei.append(t.split(":", 1)[1].strip().strip("_ "))
                        else:
                            a.append(t.strip())
                    rest = rest.replace("[" + x + "] " + t, "")
                rest = rest.replace("____", "").strip().lstrip("*").strip()
                if re.fullmatch(r"[\d.\s]*", rest):
                    rest = ""  # only the numbers "1. 2. 3." of question 14, nothing entered
                if rest and not KASTEN.search(z):
                    frei.append(rest)
            felder[nr] = (a, " ".join(f for f in frei if f and f not in LEER))

        for z in text.splitlines():
            m = FRAGE.match(z.strip())
            if m:
                fertig()
                nr, block = int(m.group(1)), []
                r = m.group(3).strip()
                r = re.sub(r"^\([^)]*\)", "", r).lstrip(":").strip()
                if r:
                    block.append(r)
                continue
            if z.startswith("## ") or z.startswith("Danke") or z.startswith("Thank you"):
                fertig()
                nr = None
                continue
            if nr is not None and z.strip():
                block.append(z.strip())
        fertig()
        self.antwort(felder, quelle)

    # ------------------------------------------------------------ Report
    def bericht(self, lang, T, kontakte=False):
        b = self.boegen[lang]
        z = ["# " + T("TSU001"), "", T("TSU002", n=self.n), ""]
        if self.n == 0:
            return "\n".join(z)
        for nr in sorted(b):
            if nr == KONTAKT and not kontakte:
                continue
            q = b[nr]
            z += ["## " + f"{nr}. {q['q']}", ""]
            if q["opts"]:
                zeilen = [(self.zahl.get((nr, i), 0), i, o) for i, o in enumerate(q["opts"])]
                if nr == 13:
                    zeilen.sort(key=lambda x: (-x[0], x[1]))
                z += ["| " + T("TSU003") + " | " + T("TSU004") + " | |", "|---|---:|---|"]
                for c, _i, o in zeilen:
                    z.append(f"| {o} | {c} | {'█' * c} |")
                z.append("")
            for t in self.frei.get(nr, []):
                z.append("* " + t.replace("\n", " "))
            if self.frei.get(nr):
                z.append("")
        return "\n".join(z)


def issues(repo, T):
    out, seite = [], 1
    kopf = {"Accept": "application/vnd.github+json", "User-Agent": "cfm-survey"}
    if os.environ.get("GITHUB_TOKEN"):
        kopf["Authorization"] = "Bearer " + os.environ["GITHUB_TOKEN"]
    while True:
        url = f"https://api.github.com/repos/{repo}/issues?state=all&per_page=100&page={seite}"
        with urllib.request.urlopen(urllib.request.Request(url, headers=kopf), timeout=30) as r:
            teil = json.load(r)
        out += [i for i in teil if "pull_request" not in i and re.match(r"^(Umfrage|Survey)\b", i.get("title") or "")]
        if len(teil) < 100:
            return out
        seite += 1


def main(argv):
    def opt(name):
        if name in argv:
            i = argv.index(name)
            return argv[i + 1] if i + 1 < len(argv) else ""
        return None
    lang = i18n.tool_lang(opt("--lang"))
    T = i18n.translator(lang)
    werte = {opt(n) for n in ("--lang", "--repo", "-o")}
    dateien = [a for i, a in enumerate(argv) if not a.startswith("-") and not (i and argv[i - 1] in ("--lang", "--repo", "-o"))]
    if ("--github" not in argv and not dateien) or "-h" in argv or "--help" in argv or "" in werte:
        print(T("TSU005"), file=sys.stderr)
        return 2
    a = Auswertung()
    for d in dateien:
        try:
            with open(d, encoding="utf-8") as fh:
                a.datei(fh.read(), d)
        except OSError as ex:
            print(T("TSU006", f=d, e=ex.strerror), file=sys.stderr)
            return 1
    if "--github" in argv:
        repo = opt("--repo") or "langausd/mikrotik-fleetmanager"
        try:
            for i in issues(repo, T):
                a.issue(i.get("body") or "", i.get("html_url") or "#" + str(i.get("number")))
        except OSError as ex:
            print(T("TSU007", repo=repo, e=ex), file=sys.stderr)
            return 1
    text = a.bericht(lang, T, "--contacts" in argv)
    if opt("-o"):
        with open(opt("-o"), "w", encoding="utf-8") as fh:
            fh.write(text + "\n")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
