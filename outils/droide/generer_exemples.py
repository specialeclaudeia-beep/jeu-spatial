#!/usr/bin/env python3
"""Fabrique des exemples « demande en français → programme HEL-Lang » pour entraîner R-7 (Qwen3-0.6B).

Chaque exemple est ensuite VÉRIFIÉ par le vrai moteur C++ (outils/droide/verifier_exemples.gd) :
seuls les programmes acceptés servent à l'entraînement. Tirage reproductible (graine fixe).
Usage : python3 outils/droide/generer_exemples.py sortie.jsonl [nombre]
"""
import json, random, sys

APPAREILS_JEU = ["haut gauche", "haut droit", "bas gauche", "bas droit", "central", "levage gauche", "levage droit",
    "nez bas", "queue haut", "nez haut", "queue bas", "nez droit", "queue gauche", "nez gauche", "queue droit",
    "freinage gauche", "freinage droit", "lateral gauche", "lateral droit", "montee gauche", "montee droit"]
APPAREILS_AUTRES = ["engine", "engine 2", "cooler", "pompe", "radiateur", "phare", "pompe 2", "ventilateur"]
CAPTEURS = [("temp", ["la température", "la temperature"], (300, 900)), ("pressure", ["la pression"], (50, 200)),
    ("fuel", ["le carburant", "le niveau de carburant"], (5, 80)), ("hull", ["la coque", "l'état de la coque"], (10, 90)),
    ("o2", ["l'oxygène", "le niveau d'oxygène"], (10, 30)), ("voltage", ["la tension"], (10, 30))]
DEBUTS = ["Écris un programme qui ", "Fais un programme qui ", "Crée un programme qui ", "Code-moi un programme qui ",
    "Écris un programme pour ", "Programme qui ", "Fais-moi un programme qui ", "Écris le code qui "]
MOTS_NOMBRES = {2: "deux", 3: "trois", 4: "quatre", 5: "cinq", 10: "dix"}
IPS = ["166.016.801", "166.016.802", "166.016.900", "166.016.016"]


def nombre(n, r):
    return MOTS_NOMBRES[n] if n in MOTS_NOMBRES and r.random() < 0.25 else str(n)


def secondes(n, r):
    return ("1 seconde" if n == 1 else f"{nombre(n, r)} secondes")


def gen(r, apps):
    d = r.choice(apps)
    d2 = r.choice([a for a in apps if a != d])
    cap, noms_cap, (lo, hi) = r.choice(CAPTEURS)
    nc = r.choice(noms_cap)
    v = r.randrange(lo, hi, 5 if hi > 100 else 1)
    n = r.choice([1, 2, 3, 4, 5, 6, 8, 10, 15, 20, 30])
    k = r.choice([2, 3, 4, 5, 6, 10])
    t = r.randrange(16)
    if t == 0:
        return f"allume {d} pendant {secondes(n, r)}", f"start {d}\nwait ({60*n})\nstop {d}"
    if t == 1:
        return r.choice([f"allume {d}", f"démarre {d}"]), f"start {d}"
    if t == 2:
        return r.choice([f"éteins {d}", f"coupe {d}", f"arrête {d}"]), f"stop {d}"
    if t == 3:
        return f"allume {d} et {d2} pendant {secondes(n, r)}", f"start {d}\nstart {d2}\nwait ({60*n})\nstop {d}\nstop {d2}"
    if t == 4:
        m = r.choice([1, 2, 3])
        return (f"allume {d} {nombre(k, r)} fois pendant {secondes(n, r)} avec {secondes(m, r)} de pause",
                f"repeat ({k})\n    start {d}\n    wait ({60*n})\n    stop {d}\n    wait ({60*m})")
    if t == 5:
        quand = "toutes les secondes" if n == 1 else f"toutes les {nombre(n, r)} secondes"
        return f"envoie {nc} sur le réseau {quand}", f"always repeat frequency ({60*n})\n    ask {cap}\n    send {cap}"
    if t == 6:
        ip = r.choice(IPS)
        return f"envoie {nc} à {ip}", f"ask {cap}\nsend {cap} to {ip}"
    if t == 7:
        verbe = r.choice(["dépasse", "est plus grand que", "monte au-dessus de"])
        return f"coupe {d} si {nc} {verbe} {v}", f"always repeat\n    ask {cap}\n    if {cap} > {v}\n    then stop {d}"
    if t == 8:
        return (f"allume {d} quand {nc} dépasse {v} et l'éteint sinon",
                f"always repeat\n    ask {cap}\n    if {cap} > {v}\n    then start {d}\n    else\n        stop {d}")
    if t == 9:
        tch = r.choice("abcefghjkmnoprtuv")
        return (f"allume {d} tant que la touche {tch} est appuyée",
                f"always repeat\n    while \"{tch}\" pressed\n        start {d}\n    stop {d}")
    if t == 10:
        axe = r.choice(["x", "y"])
        return (f"règle la puissance de {d} avec le joystick" + (" (axe horizontal)" if axe == "x" else ""),
                f"always repeat\n    ask {axe}\n    if {axe} > 0\n    then {axe}% power {d} ({axe}')")
    if t == 11:
        mot = r.choice(["ALERTE", "DANGER", "BAS", "ATTENTION"])
        verbe = r.choice(["descend sous", "est plus petit que", "passe sous"])
        return (f"envoie « {mot} » si {nc} {verbe} {v}",
                f"always repeat frequency (30)\n    ask {cap}\n    if {cap} < {v}\n    then send \"{mot}\"")
    if t == 12:
        return (f"attend que {nc} atteigne {v} puis allume {d}",
                f"wait ({cap}={v})+\nstart {d}")
    if t == 13:
        return (f"fait clignoter {d} toutes les {secondes(n, r)}" if n > 1 else f"fait clignoter {d} chaque seconde",
                f"always repeat\n    start {d}\n    wait ({30*n})\n    stop {d}\n    wait ({30*n})")
    if t == 14:
        p = r.choice([500, 1000, 1500, 2000, 3000, 5000])
        return f"met la puissance de {d} à {p}", f"put power({d}) to ({p})"
    return (f"répète {nombre(k, r)} fois : lire {nc} et l'envoyer",
            f"repeat ({k})\n    ask {cap}\n    send {cap}")


def main():
    sortie = sys.argv[1]
    total = int(sys.argv[2]) if len(sys.argv) > 2 else 1200
    r = random.Random(20261204)
    vus, lignes = set(), []
    while len(lignes) < total:
        apps = r.sample(APPAREILS_JEU, r.randint(5, 10)) if r.random() < 0.7 else r.sample(APPAREILS_AUTRES, r.randint(2, 5))
        demande, code = gen(r, apps)
        demande = r.choice(DEBUTS) + demande + r.choice([".", "", " !"])
        if demande in vus:
            continue
        vus.add(demande)
        lignes.append({"demande": demande[0].upper() + demande[1:], "programme": code, "appareils": apps})
    with open(sortie, "w", encoding="utf-8") as f:
        for l in lignes:
            f.write(json.dumps(l, ensure_ascii=False) + "\n")
    print(f"{len(lignes)} exemples écrits dans {sortie}")


if __name__ == "__main__":
    main()
