#!/usr/bin/env python3
"""Erzeugt das cfm-Logo für die WebFig-Login-Seite (cfm-logo.png) aus einfachen Formen.

Nur nötig, wenn sich das Logo ändern soll: Das Ergebnis liegt im Repo, tools/branding/build.py kopiert es nur.
Braucht Pillow (python3-pil); kein Netz, keine Schriftdatei (die Buchstaben sind aus Kreisbögen und Linien gezeichnet).

  tools/branding/logo/make-logo.py            schreibt cfm-logo.png neben dieses Skript
Motiv: drei verbundene Knoten (die Flotte) und der Schriftzug „cfm“, Farbe wie cfm.css (#13534b).
"""
import pathlib
import sys

from PIL import Image, ImageDraw

HIER = pathlib.Path(__file__).resolve().parent
GRUEN = (19, 83, 75, 255)
HELL = (95, 170, 155, 255)
S = 4                      # zeichnen mit Überabtastung, dann verkleinern (glatte Kanten)
B, H = 200, 60             # Größe des Ergebnisses


def logo():
    im = Image.new("RGBA", (B * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = 5 * S
    # Knoten: Manager oben, zwei Geräte unten, verbunden
    k = [(30, 14), (14, 44), (46, 44)]
    k = [(x * S, y * S) for x, y in k]
    for a, b in ((0, 1), (0, 2), (1, 2)):
        d.line([k[a], k[b]], fill=HELL, width=3 * S)
    for i, (x, y) in enumerate(k):
        r = (9 if i == 0 else 7) * S
        d.ellipse([x - r, y - r, x + r, y + r], fill=GRUEN)
    # Schriftzug "cfm" (x-Höhe 22, Grundlinie 46)
    g, xh = 46 * S, 22 * S
    x0 = 66 * S
    # c: offener Kreisbogen
    d.arc([x0, g - xh, x0 + xh, g], start=40, end=320, fill=GRUEN, width=w)
    # f: Stamm, Bogen oben, Querstrich
    fx = x0 + xh + 12 * S
    d.line([(fx, g), (fx, g - 30 * S)], fill=GRUEN, width=w)
    d.arc([fx, g - 40 * S, fx + 20 * S, g - 20 * S], start=180, end=300, fill=GRUEN, width=w)
    d.line([(fx - 7 * S, g - xh + 2 * S), (fx + 9 * S, g - xh + 2 * S)], fill=GRUEN, width=w)
    # m: zwei Bögen auf drei Stämmen
    mx = fx + 24 * S
    bw = 16 * S
    top = g - xh + bw // 2
    for j in range(3):
        d.line([(mx + j * bw, g), (mx + j * bw, top)], fill=GRUEN, width=w)
    for j in range(2):
        a = mx + j * bw
        d.arc([a, g - xh, a + bw, g - xh + bw], start=180, end=360, fill=GRUEN, width=w)
    return im.resize((B, H), Image.LANCZOS)


def main():
    ziel = HIER / "cfm-logo.png"
    logo().save(ziel, optimize=True)
    print(ziel)
    return 0


if __name__ == "__main__":
    sys.exit(main())
