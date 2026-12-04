#!/usr/bin/env python3
"""Fabrique les exemples pour entraîner R-7 (Qwen3-0.6B) sur HEL-Lang. Trois sortes de leçons :
  - « ecrire »    : demande en français → programme ;
  - « expliquer » : programme → explication en français (ce qu'il fait, avec les durées en secondes) ;
  - « corriger »  : programme refusé par le moteur + son message d'erreur → programme juste.
Les programmes sont faits de « blocs » (allumer pendant n s, seuils, messages entre ordinateurs, touches,
joystick, commandes personnalisées…) que l'on enchaîne (« puis ») ou que l'on met ensemble dans une boucle :
on obtient aussi des programmes longs. Chaque exemple est ensuite VÉRIFIÉ par le vrai moteur C++
(outils/droide/verifier_exemples.gd) : programme juste accepté, programme à corriger vraiment refusé.
Tirage reproductible (graine fixe).
Usage : python3 outils/droide/generer_exemples.py sortie.jsonl [nombre] [graine]
"""
import json, random, sys

APPAREILS_JEU = ["haut gauche", "haut droit", "bas gauche", "bas droit", "central", "levage gauche", "levage droit",
    "nez bas", "queue haut", "nez haut", "queue bas", "nez droit", "queue gauche", "nez gauche", "queue droit",
    "freinage gauche", "freinage droit", "lateral gauche", "lateral droit", "montee gauche", "montee droit"]
APPAREILS_AUTRES = ["engine", "engine 2", "cooler", "pompe", "radiateur", "phare", "pompe 2", "ventilateur"]
# capteur, noms en français (le 1er sert aux explications), genre (f/m), bornes du seuil
CAPTEURS = [("temp", ["la température", "la temperature"], "f", (300, 900)), ("pressure", ["la pression"], "f", (50, 200)),
    ("fuel", ["le carburant", "le niveau de carburant"], "m", (5, 80)), ("hull", ["l'état de la coque", "la coque"], "m", (10, 90)),
    ("o2", ["l'oxygène", "le niveau d'oxygène"], "m", (10, 30)), ("voltage", ["la tension"], "f", (10, 30))]
DEBUTS = ["Écris un programme qui ", "Fais un programme qui ", "Crée un programme qui ", "Code-moi un programme qui ",
    "Écris un programme pour ", "Programme qui ", "Fais-moi un programme qui ", "Écris le code qui ", ""]
MOTS_NOMBRES = {2: "deux", 3: "trois", 4: "quatre", 5: "cinq", 10: "dix"}
IPS = ["166.016.801", "166.016.802", "166.016.803", "166.016.900", "166.016.016"]
MOTS = ["ALLUME", "ETEINS", "STOP", "GO", "ALERTE", "DANGER", "OK", "DONE", "CHAUD", "BAS", "PRET"]
CONSIGNES_EXPLIQUER = ["Explique ce programme :", "Que fait ce programme ?", "Explique-moi ce code :", "C'est quoi ce programme ?"]
CONSIGNES_CORRIGER = ["Corrige ce programme", "Répare ce code", "Ce programme est refusé, corrige-le"]


def nombre(n, r):
    return MOTS_NOMBRES[n] if n in MOTS_NOMBRES and r.random() < 0.25 else str(n)


def sec(n):
    return "1 seconde" if n == 1 else f"{n} secondes"


def secondes(n, r):
    return "1 seconde" if n == 1 else f"{nombre(n, r)} secondes"


def duree_ticks(t):
    s = t / 60
    return (sec(int(s)) if s == int(s) else f"{s:g} seconde" + ("s" if s >= 2 else "")) + f" ({t} ticks)"


class Tirage:
    """Ce dont un bloc a besoin : appareils, capteur, seuil, durées… tirés au hasard."""
    def __init__(self, r, apps):
        self.r = r
        self.apps = apps

    def app(self, sauf=()):
        return self.r.choice([a for a in self.apps if a not in sauf] or self.apps)

    def capteur(self):
        cap, noms, genre, (lo, hi) = self.r.choice(CAPTEURS)
        v = self.r.randrange(lo, hi, 5 if hi > 100 else 1)
        return cap, self.r.choice(noms), noms[0], genre, v


# ---------------------------------------------------------------------------------------------
# BLOCS « une fois » : (demande, lignes, explication)
# ---------------------------------------------------------------------------------------------
def b_allumer_pendant(t):
    d, n = t.app(), t.r.choice([1, 2, 3, 4, 5, 6, 8, 10, 15, 20, 30])
    return (f"allume {d} pendant {secondes(n, t.r)}", [f"start {d}", f"wait ({60*n})", f"stop {d}"],
            f"il allume {d}, attend {duree_ticks(60*n)}, puis l'éteint")


def b_allumer(t):
    d = t.app()
    return (t.r.choice([f"allume {d}", f"démarre {d}"]), [f"start {d}"], f"il allume {d} (et le laisse allumé)")


def b_eteindre(t):
    d = t.app()
    return (t.r.choice([f"éteins {d}", f"coupe {d}", f"arrête {d}"]), [f"stop {d}"], f"il éteint {d}")


def b_deux_pendant(t):
    d = t.app()
    d2 = t.app((d,))
    n = t.r.choice([1, 2, 3, 4, 5, 10])
    return (f"allume {d} et {d2} pendant {secondes(n, t.r)}", [f"start {d}", f"start {d2}", f"wait ({60*n})", f"stop {d}", f"stop {d2}"],
            f"il allume {d} et {d2}, attend {duree_ticks(60*n)}, puis les éteint tous les deux")


def b_repeter(t):
    d = t.app()
    k, n, m = t.r.choice([2, 3, 4, 5, 6, 10]), t.r.choice([1, 2, 3]), t.r.choice([1, 2])
    return (f"allume {d} {nombre(k, t.r)} fois pendant {secondes(n, t.r)} avec {secondes(m, t.r)} de pause",
            [f"repeat ({k})", f"    start {d}", f"    wait ({60*n})", f"    stop {d}", f"    wait ({60*m})"],
            f"{k} fois de suite, il allume {d} pendant {duree_ticks(60*n)} puis l'éteint et attend {duree_ticks(60*m)}")


def b_envoyer_a(t):
    cap, nc, n0, g, v = t.capteur()
    ip = t.r.choice(IPS)
    return (f"envoie {nc} à {ip}", [f"ask {cap}", f"send {cap} to {ip}"],
            f"il lit {n0} ({cap}) et l'envoie à l'ordinateur {ip}")


def b_attendre_seuil(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    return (f"attend que {nc} atteigne {v} puis allume {d}", [f"wait ({cap}={v})+", f"start {d}"],
            f"il attend que {n0} ({cap}) atteigne au moins {v}, puis il allume {d}")


def b_puissance(t):
    d = t.app()
    p = t.r.choice([500, 1000, 1500, 2000, 3000, 5000])
    return (f"met la puissance de {d} à {p}", [f"put power({d}) to ({p})"], f"il règle la puissance de {d} à {p}")


def b_repeter_envoi(t):
    cap, nc, n0, g, v = t.capteur()
    k = t.r.choice([2, 3, 5, 10])
    return (f"répète {nombre(k, t.r)} fois : lire {nc} et l'envoyer", [f"repeat ({k})", f"    ask {cap}", f"    send {cap}"],
            f"{k} fois, il lit {n0} ({cap}) et l'envoie à tout le réseau")


def b_approb(t):
    d = t.app()
    ip = t.r.choice(IPS[:3])
    n = t.r.choice([1, 2, 3, 5])
    return (f"demande à l'ordinateur {ip} d'allumer {d} et attend sa réponse {secondes(n, t.r)} au plus",
            [f"approb {d} = on to {ip}", f"confirm ({60*n})", "else", '    send "PAS DE REPONSE"'],
            f"il demande à l'ordinateur {ip} d'allumer {d}, attend sa confirmation au plus {duree_ticks(60*n)}, "
            f"et s'il ne répond pas il envoie « PAS DE REPONSE » au réseau")


def b_commande_perso(t):
    d = t.app()
    n = t.r.choice([1, 2, 3, 5])
    k = t.r.choice([2, 3])
    nom = t.r.choice(["impulsion", "allumer", "pousser", "coup"])
    return (f"crée une commande {nom} qui allume {d} pendant une durée donnée, puis l'utilise {nombre(k, t.r)} fois avec {secondes(n, t.r)}",
            [f"create command {nom} (duree)", f"    start {d}", "    wait (duree)", f"    stop {d}"] + [f"{nom} ({60*n})"] * k,
            f"il crée une commande « {nom} » qui allume {d} pendant la durée donnée puis l'éteint, et l'appelle {k} fois "
            f"avec {duree_ticks(60*n)}")


def b_compteur(t):
    k = t.r.choice([3, 5, 10, 20])
    return (f"compte jusqu'à {k} et affiche le résultat", ["compteur = 0", f"repeat ({k})", "    compteur = compteur + 1", "show compteur"],
            f"il met un compteur à 0, l'augmente de 1 {k} fois, puis affiche sa valeur à l'écran")


def b_tant_que(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    return (f"allume {d} tant que {nc} est sous {v}, puis l'éteint",
            [f"start {d}", "ask " + cap, f"while {cap} < {v}", f"    ask {cap}", "    wait (12)", f"stop {d}"],
            f"il allume {d}, puis tant que {n0} ({cap}) reste sous {v} il la relit toutes les 12 ticks ; ensuite il éteint {d}")


UNE_FOIS = [b_allumer_pendant, b_allumer, b_eteindre, b_deux_pendant, b_repeter, b_envoyer_a, b_attendre_seuil,
            b_puissance, b_repeter_envoi, b_approb, b_commande_perso, b_compteur, b_tant_que]


# ---------------------------------------------------------------------------------------------
# MORCEAUX de boucle (dans « always repeat ») : (demande, lignes sans retrait, explication)
# ---------------------------------------------------------------------------------------------
def m_seuil_stop(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    verbe = t.r.choice(["dépasse", "est plus grand que", "monte au-dessus de"])
    return (f"coupe {d} si {nc} {verbe} {v}", [f"ask {cap}", f"if {cap} > {v}", f"then stop {d}"],
            f"il lit {n0} ({cap}) et, si elle dépasse {v}, il éteint {d}".replace("elle", "elle" if g == "f" else "il"))


def m_seuil_sinon(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    return (f"allume {d} quand {nc} dépasse {v} et l'éteint sinon",
            [f"ask {cap}", f"if {cap} > {v}", f"then start {d}", "else", f"    stop {d}"],
            f"il lit {n0} ({cap}) : au-dessus de {v} il allume {d}, sinon il l'éteint")


def m_alerte(t):
    cap, nc, n0, g, v = t.capteur()
    mot = t.r.choice(["ALERTE", "DANGER", "BAS", "ATTENTION"])
    verbe = t.r.choice(["descend sous", "est plus petit que", "passe sous"])
    return (f"envoie « {mot} » si {nc} {verbe} {v}", [f"ask {cap}", f"if {cap} < {v}", f'then send "{mot}"'],
            f"il lit {n0} ({cap}) et, en dessous de {v}, il envoie « {mot} » à tout le réseau")


def m_ordre_recu(t):
    d = t.app()
    a, b = t.r.sample(["ALLUME", "GO", "START", "ON"], 1)[0], t.r.sample(["ETEINS", "STOP", "OFF"], 1)[0]
    return (f"allume {d} quand il reçoit le message « {a} » et l'éteint quand il reçoit « {b} »",
            ["receive", f'if message = "{a}"', f"then start {d}", f'if message = "{b}"', f"then stop {d}"],
            f"il lit les messages reçus : « {a} » allume {d}, « {b} » l'éteint")


def m_repondre(t):
    mot = t.r.choice(["DONE", "OK", "RECU", "PRET"])
    return (f"répond « {mot} » à chaque message reçu", ["receive", "if message", f'then reply "{mot}"'],
            f"à chaque message reçu, il répond « {mot} » à l'ordinateur qui l'a envoyé")


def m_alerte_recue(t):
    d = t.app()
    ip = t.r.choice(IPS)
    return (f"éteint {d} si l'ordinateur {ip} envoie une alerte", ["receive", f"if alert from {ip}", f"then stop {d}"],
            f"il lit les messages et, si l'ordinateur {ip} envoie une alerte, il éteint {d}")


def m_touche(t):
    d = t.app()
    tch = t.r.choice("abcefghjkmnoprtuv")
    return (f"allume {d} tant que la touche {tch} est appuyée", [f'while "{tch}" pressed', f"    start {d}", f"stop {d}"],
            f"tant que la touche {tch} est tenue, {d} est allumé ; quand on la lâche, il l'éteint")


def m_joystick(t):
    d = t.app()
    axe = t.r.choice(["x", "y"])
    sens = t.r.choice([">", "<"])
    mots = {("y", ">"): "vers le haut", ("y", "<"): "vers le bas", ("x", ">"): "vers la droite", ("x", "<"): "vers la gauche"}
    return (f"règle la puissance de {d} avec le joystick poussé {mots[(axe, sens)]}",
            [f"ask {axe}", f"if {axe} {sens} 0", f"then {axe}% power {d} ({axe}')"],
            f"il lit le joystick ({axe}) et, poussé {mots[(axe, sens)]}, règle la puissance de {d} selon l'inclinaison")


def m_si_change(t):
    cap, nc, n0, g, v = t.capteur()
    return (f"envoie {nc} seulement quand elle change".replace("elle", "elle" if g == "f" else "il"),
            [f"ask {cap}", f"check {cap}/last_{cap}", "if dif", f"then send {cap}"],
            f"il lit {n0} ({cap}), la compare à la lecture d'avant et ne l'envoie au réseau que si elle a changé")


def m_trois_niveaux(t):
    d = t.app()
    d2 = t.app((d,))
    hi = t.r.choice([650, 700, 750, 800])
    lo = hi - t.r.choice([50, 100])
    return (f"éteint {d} au-dessus de {hi} degrés, allume {d2} entre {lo} et {hi}, et éteint {d2} sinon",
            ["ask temp", f"if temp > {hi}", f"    stop {d}", '    send "CHAUD"', f"else if temp > {lo}", f"    start {d2}", "else", f"    stop {d2}"],
            f"il lit la température : au-dessus de {hi} il éteint {d} et envoie « CHAUD », entre {lo} et {hi} il allume {d2}, "
            f"en dessous il éteint {d2}")


def m_clignoter(t):
    d = t.app()
    n = t.r.choice([1, 2, 4, 6])
    return ((f"fait clignoter {d} toutes les {secondes(n, t.r)}" if n > 1 else f"fait clignoter {d} chaque seconde"),
            [f"start {d}", f"wait ({30*n})", f"stop {d}", f"wait ({30*n})"],
            f"il allume {d} {duree_ticks(30*n)} puis l'éteint {duree_ticks(30*n)}")


MORCEAUX = [m_seuil_stop, m_seuil_sinon, m_alerte, m_ordre_recu, m_repondre, m_alerte_recue, m_touche, m_joystick,
            m_si_change, m_trois_niveaux, m_clignoter]


def boucle(t, morceaux, frequence=None):
    lignes = [f"always repeat frequency ({frequence})" if frequence else "always repeat"]
    for m in morceaux:
        lignes += ["    " + l for l in m[1]]
    tour = f"toutes les {duree_ticks(frequence)}" if frequence else "sans fin, à chaque tick"
    expl = f"Ce programme tourne en boucle {tour}. À chaque tour, " + " ; puis ".join(m[2] for m in morceaux) + "."
    return lignes, expl


def b_envoi_periodique(t):
    cap, nc, n0, g, v = t.capteur()
    n = t.r.choice([1, 2, 3, 5, 10])
    quand = "toutes les secondes" if n == 1 else f"toutes les {nombre(n, t.r)} secondes"
    return (f"envoie {nc} sur le réseau {quand}", [f"always repeat frequency ({60*n})", f"    ask {cap}", f"    send {cap}"],
            f"Ce programme tourne en boucle toutes les {duree_ticks(60*n)}. À chaque tour, il lit {n0} ({cap}) et l'envoie à tout le réseau.")


def programme(t):
    """Un programme complet : (demande sans début, code, explication)."""
    r = t.r
    x = r.random()
    if x < 0.28:                       # un seul bloc
        dem, l, e = r.choice(UNE_FOIS)(t)
        return dem, l, "Ce programme " + e[3:] + "." if e.startswith("il ") else e + "."
    if x < 0.38:
        dem, l, e = b_envoi_periodique(t)
        return dem, l, e
    if x < 0.60:                       # une boucle avec un morceau
        m = r.choice(MORCEAUX)(t)
        l, e = boucle(t, [m])
        return m[0], l, e
    if x < 0.75:                       # une boucle avec 2 ou 3 morceaux (programme long)
        ms = [f(t) for f in r.sample(MORCEAUX, r.choice([2, 2, 3]))]
        ms = [m for m in ms if m is not None]
        l, e = boucle(t, ms)
        return " ; ".join(m[0] for m in ms[:-1]) + " et " + ms[-1][0], l, e
    if x < 0.9:                        # deux blocs l'un après l'autre
        a, b = r.choice(UNE_FOIS)(t), r.choice(UNE_FOIS)(t)
        return a[0] + ", puis " + b[0], a[1] + b[1], "Ce programme fait deux choses l'une après l'autre : d'abord " + a[2] + " ; ensuite " + b[2] + "."
    a = r.choice(UNE_FOIS)(t)          # un bloc puis une boucle
    m = r.choice(MORCEAUX)(t)
    l, e = boucle(t, [m])
    return a[0] + ", puis en boucle " + m[0], a[1] + l, "D'abord " + a[2] + ". " + e


# ---------------------------------------------------------------------------------------------
# FAUTES à corriger (le vérificateur garde seulement celles que le moteur refuse vraiment)
# ---------------------------------------------------------------------------------------------
def abimer(lignes, apps, r):
    choix = []
    for i, l in enumerate(lignes):
        s = l.strip()
        ind = l[:len(l) - len(l.lstrip())]
        if s.startswith("repeat ("):
            choix.append((i, ind + "always " + s, "« always repeat » ne prend pas de nombre : « repeat (n) » répète n fois"))
            choix.append((i, ind + s.replace("(", "").replace(")", ""), "il manque les parenthèses autour du nombre"))
        if s.startswith("wait (") and "=" not in s:
            choix.append((i, ind + s.replace("(", "").replace(")", ""), "il manque les parenthèses autour de la durée"))
        for a in apps:
            if s.endswith(" " + a) and (s.startswith("start ") or s.startswith("stop ")):
                faux = a[:-1] if len(a) > 4 else a + "e"
                choix.append((i, ind + s[:-len(a)] + faux, f"« {faux} » n'est pas un appareil du vaisseau ; le bon nom est « {a} »"))
        if s.startswith("always repeat frequency ("):
            choix.append((i, ind + s.replace("frequency (", "frequency "), "il manque une parenthèse"))
        if s.startswith("if ") and i + 1 < len(lignes) and lignes[i + 1].strip().startswith("then"):
            choix.append((i, ind + s.replace("if ", "si ", 1), "« si » n'existe pas en HEL-Lang : on écrit « if »"))
        if s.startswith("send ") and s.count('"') == 2:
            choix.append((i, ind + s.replace('"', "", 1), "il manque un guillemet au texte envoyé"))
    if not choix:
        return None
    i, ligne, pourquoi = r.choice(choix)
    faux = list(lignes)
    faux[i] = ligne
    return faux, pourquoi


def bloc_code(lignes):
    return "```\n" + "\n".join(lignes) + "\n```"


def main():
    sortie = sys.argv[1]
    total = int(sys.argv[2]) if len(sys.argv) > 2 else 3000
    r = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 20261204)
    vus, lignes = set(), []
    while len(lignes) < total:
        apps = r.sample(APPAREILS_JEU, r.randint(5, 10)) if r.random() < 0.7 else r.sample(APPAREILS_AUTRES, r.randint(2, 5))
        t = Tirage(r, apps)
        dem, code, expl = programme(t)
        texte = "\n".join(code)
        sorte = r.choices(["ecrire", "expliquer", "corriger"], [0.6, 0.25, 0.15])[0]
        if sorte == "ecrire":
            demande = r.choice(DEBUTS) + dem + r.choice([".", "", " !"])
            demande = demande[0].upper() + demande[1:]
            e = {"sorte": "ecrire", "demande": demande, "reponse": texte, "programme": texte}
        elif sorte == "expliquer":
            e = {"sorte": "expliquer", "demande": r.choice(CONSIGNES_EXPLIQUER) + "\n" + bloc_code(code), "reponse": expl, "programme": texte}
        else:
            ab = abimer(code, apps, r)
            if ab is None:
                continue
            e = {"sorte": "corriger", "programme_faux": "\n".join(ab[0]), "pourquoi": ab[1], "programme": texte,
                 "reponse": texte, "consigne": r.choice(CONSIGNES_CORRIGER)}
        cle = e.get("demande", e.get("programme_faux"))
        if cle in vus:
            continue
        vus.add(cle)
        e["appareils"] = apps
        lignes.append(e)
    with open(sortie, "w", encoding="utf-8") as f:
        for l in lignes:
            f.write(json.dumps(l, ensure_ascii=False) + "\n")
    print(f"{len(lignes)} exemples écrits dans {sortie}")


if __name__ == "__main__":
    main()
