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
    "Écris un programme pour ", "Programme qui ", "Fais-moi un programme qui ", "Écris le code qui ", "",
    "Je veux un programme qui ", "Peux-tu écrire un programme qui ", "Il me faut un code qui ", "R-7, écris un programme qui ",
    "J'aimerais un programme qui ", "Tu peux me coder un truc qui "]
# v3 : la même demande dite comme un ordre direct (« Coupe central si… », « Si…, coupe… »)
DEBUTS_LIBRES = ["", "", "", "R-7, ", "Programme : ", "Code : ", "Vas-y : "]
FINS_LIBRES = [".", "", " !", " s'il te plaît.", ", merci."]
IMPERATIF = {"éteint": "éteins", "attend": "attends", "répond": "réponds", "fait": "fais", "met": "mets", "l'éteint": "l'éteins",
    "les éteint": "les éteins", "règle": "règle", "rallume": "rallume"}


def imperatif(phrase):
    """« éteint central si… » → « éteins central si… » (les verbes en -er sont pareils)."""
    mots = phrase.split(" ")
    for i in range(min(2, len(mots))):
        if mots[i] in IMPERATIF:
            mots[i] = IMPERATIF[mots[i]]
    t = " ".join(mots)
    for a, b in [(", puis l'éteint", ", puis l'éteins"), (" et l'éteint", " et l'éteins"), (" puis l'éteint", " puis l'éteins"),
                 (", puis les éteint", ", puis les éteins"), (" et éteint ", " et éteins "), (", puis attend", ", puis attends")]:
        t = t.replace(a, b)
    return t
MOTS_NOMBRES = {2: "deux", 3: "trois", 4: "quatre", 5: "cinq", 10: "dix"}
IPS = ["166.016.801", "166.016.802", "166.016.803", "166.016.900", "166.016.016"]
MOTS = ["ALLUME", "ETEINS", "STOP", "GO", "ALERTE", "DANGER", "OK", "DONE", "CHAUD", "BAS", "PRET"]
CONSIGNES_EXPLIQUER = ["Explique ce programme :", "Que fait ce programme ?", "Explique-moi ce code :", "C'est quoi ce programme ?",
    "Ça fait quoi, ça ?", "Tu peux m'expliquer ce code ?", "Dis-moi ce que fait ce programme :", "Je ne comprends pas ce programme :"]
CONSIGNES_CORRIGER = ["Corrige ce programme", "Répare ce code", "Ce programme est refusé, corrige-le", "Pourquoi ça ne marche pas ? Répare",
    "Le moteur refuse mon code, arrange-le", "Corrige mon programme"]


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


def b_alterner(t):
    a = t.app()
    b = t.app((a,))
    k, n = t.r.choice([2, 3, 4, 5]), t.r.choice([1, 2, 3])
    qui = f"allume {a} puis {b} pendant {secondes(n, t.r)} chacun, {nombre(k, t.r)} fois"
    libre = t.r.choice([f"Répète {nombre(k, t.r)} fois : {a} {secondes(n, t.r)} puis {b} {secondes(n, t.r)}",
                        f"{nombre(k, t.r).capitalize()} fois de suite, allume {a} {secondes(n, t.r)} puis {b} {secondes(n, t.r)}",
                        f"Alterne {a} et {b}, {secondes(n, t.r)} chacun, {nombre(k, t.r)} fois"])
    return ((qui, libre), [f"repeat ({k})", f"    start {a}", f"    wait ({60*n})", f"    stop {a}", f"    start {b}", f"    wait ({60*n})", f"    stop {b}"],
            f"{k} fois de suite, il allume {a} pendant {duree_ticks(60*n)} puis l'éteint, puis fait pareil avec {b}")


def b_tourner(t):
    d, n = t.app(), t.r.choice([2, 3, 5, 6, 8, 12, 20])
    libre = t.r.choice([f"Je veux que {d} tourne {secondes(n, t.r)} puis s'arrête", f"Fais tourner {d} pendant {secondes(n, t.r)}",
                        f"Démarre {d}, laisse-le {secondes(n, t.r)}, puis coupe-le", f"{d} allumé {secondes(n, t.r)} et c'est tout",
                        f"Allume {d}, attends {secondes(n, t.r)} et éteins-le"])
    return ((f"fait tourner {d} pendant {secondes(n, t.r)}", libre), [f"start {d}", f"wait ({60*n})", f"stop {d}"],
            f"il allume {d}, attend {duree_ticks(60*n)}, puis l'éteint")


def b_paire(t):
    paires = [("freinage gauche", "freinage droit", "les deux freinages"), ("levage gauche", "levage droit", "les deux levages"),
              ("haut gauche", "haut droit", "les deux du haut"), ("bas gauche", "bas droit", "les deux du bas"),
              ("lateral gauche", "lateral droit", "les deux latéraux"), ("montee gauche", "montee droit", "les deux montées")]
    pos = [p for p in paires if p[0] in t.apps and p[1] in t.apps]
    if not pos:
        return b_deux_pendant(t)
    a, b, nom = t.r.choice(pos)
    n = t.r.choice([1, 2, 3, 4, 5])
    libre = t.r.choice([f"Allume {nom}, attends {secondes(n, t.r)} et éteins-les", f"Allume {nom} pendant {secondes(n, t.r)}",
                        f"{nom.capitalize()} pendant {secondes(n, t.r)}"])
    return ((f"allume {nom} pendant {secondes(n, t.r)}", libre), [f"start {a}", f"start {b}", f"wait ({60*n})", f"stop {a}", f"stop {b}"],
            f"il allume {a} et {b}, attend {duree_ticks(60*n)}, puis les éteint tous les deux")


def b_puissance_libre(t):
    d = t.app()
    p = t.r.choice([500, 800, 1000, 1500, 2000, 2500, 3000, 4000, 5000])
    libre = t.r.choice([f"Mets {d} à {p} de puissance", f"Règle {d} sur {p}", f"Puissance de {d} : {p}", f"Je veux {d} à {p}"])
    return ((f"met {d} à {p} de puissance", libre), [f"put power({d}) to ({p})"], f"il règle la puissance de {d} à {p}")


def b_attendre_libre(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    libre = t.r.choice([f"Attends que {nc} atteigne {v} et démarre {d}", f"Quand {nc} arrive à {v}, allume {d}",
                        f"Dès que {nc} vaut {v}, lance {d}"])
    return ((f"attend que {nc} atteigne {v} puis démarre {d}", libre), [f"wait ({cap}={v})+", f"start {d}"],
            f"il attend que {n0} ({cap}) atteigne au moins {v}, puis il allume {d}")


def b_envoi_ip_periodique(t):
    cap, nc, n0, g, v = t.capteur()
    ip = t.r.choice(IPS)
    n = t.r.choice([1, 2, 3, 5, 10, 30])
    quand = "chaque seconde" if n == 1 else f"toutes les {nombre(n, t.r)} secondes"
    libre = t.r.choice([f"{quand.capitalize()}, envoie {nc} à l'ordinateur {ip}", f"Donne {nc} à {ip} {quand}",
                        f"Peux-tu envoyer {nc} à {ip} {quand}", f"Transmets {nc} à l'ordinateur {ip} {quand}"])
    return ((f"envoie {nc} à l'ordinateur {ip} {quand}", libre), [f"always repeat frequency ({60*n})", f"    ask {cap}", f"    send {cap} to {ip}"],
            f"Ce programme tourne en boucle toutes les {duree_ticks(60*n)}. À chaque tour, il lit {n0} ({cap}) et l'envoie à l'ordinateur {ip}.")


UNE_FOIS = [b_allumer_pendant, b_allumer, b_eteindre, b_deux_pendant, b_repeter, b_envoyer_a, b_attendre_seuil,
            b_puissance, b_repeter_envoi, b_approb, b_commande_perso, b_compteur, b_tant_que]
UNE_FOIS_V3 = [b_alterner, b_alterner, b_tourner, b_tourner, b_paire, b_paire, b_puissance_libre, b_attendre_libre]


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


def m_si_plusieurs(t):
    """Plusieurs actions sous un même « si » : bloc indenté, sans « then »."""
    cap, nc, n0, g, v = t.capteur()
    sens = t.r.choice([">", "<"])
    mot_sens = t.r.choice(["dépasse", "monte au-dessus de", "passe au-dessus de"]) if sens == ">" else t.r.choice(["passe sous", "descend sous", "tombe sous"])
    actions = []
    for _ in range(t.r.choice([2, 2, 3])):
        x = t.r.random()
        if x < 0.55:
            d = t.app([a[1] for a in actions])
            actions.append((f"stop {d}", d, f"coupe {d}", f"éteint {d}"))
        elif x < 0.8:
            d = t.app([a[1] for a in actions])
            actions.append((f"start {d}", d, f"allume {d}", f"allume {d}"))
        else:
            mot = t.r.choice(["ALERTE", "DANGER", "COQUE", "CHAUD", "BAS", "RESERVE"])
            actions.append((f'send "{mot}"', mot, f"envoie « {mot} »", f"envoie « {mot} » au réseau"))
    fr = ", ".join(a[2] for a in actions[:-1]) + " et " + actions[-1][2]
    libre = t.r.choice([f"Si {nc} {mot_sens} {v}, {fr}", f"Dès que {nc} {mot_sens} {v}, {fr}",
                        f"Quand {nc} {mot_sens} {v} : {fr}", f"Surveille {nc} : {'au-dessus' if sens == '>' else 'sous'} {v}, {fr}"])
    qui = f"{fr} si {nc} {mot_sens} {v}"
    return ((qui, libre), [f"ask {cap}", f"if {cap} {sens} {v}"] + ["    " + a[0] for a in actions],
            f"il lit {n0} ({cap}) et, {'au-dessus de' if sens == '>' else 'en dessous de'} {v}, il " + ", ".join(a[3] for a in actions[:-1]) + " et " + actions[-1][3])


def m_touche_appui(t):
    d = t.app()
    tch = t.r.choice("abcefghjkmnoprtuv")
    if t.r.random() < 0.5:
        d2 = t.app((d,))
        libre = t.r.choice([f"Quand j'appuie sur {tch}, allume {d} et {d2}", f"Touche {tch} : démarre {d} et {d2}",
                            f"Si on appuie sur la touche {tch}, allume {d} et {d2}"])
        return ((f"allume {d} et {d2} quand on appuie sur la touche {tch}", libre), [f'if "{tch}" pressed', f"    start {d}", f"    start {d2}"],
                f"si la touche {tch} est appuyée, il allume {d} et {d2}")
    libre = t.r.choice([f"Quand j'appuie sur {tch}, allume {d}", f"Touche {tch} = allumer {d}", f"Si on appuie sur {tch}, démarre {d}"])
    return ((f"allume {d} quand on appuie sur la touche {tch}", libre), [f'if "{tch}" pressed', f"then start {d}"],
            f"si la touche {tch} est appuyée, il allume {d}")


def m_touche_tenue(t):
    d = t.app()
    tch = t.r.choice("abcefghjkmnoprtuv")
    libre = t.r.choice([f"Tant que je tiens la touche {tch}, {d} reste allumé", f"{d} allumé seulement quand je garde {tch} enfoncée",
                        f"Garde {d} allumé tant que {tch} est appuyée"])
    return ((f"garde {d} allumé tant que la touche {tch} est tenue", libre), [f'while "{tch}" pressed', f"    start {d}", f"stop {d}"],
            f"tant que la touche {tch} est tenue, {d} est allumé ; quand on la lâche, il l'éteint")


def m_seuil_sinon_libre(t):
    cap, nc, n0, g, v = t.capteur()
    d = t.app()
    libre = t.r.choice([f"Quand {nc} dépasse {v}, éteins {d}, sinon rallume-le", f"Au-dessus de {v} pour {nc}, coupe {d}, sinon allume-le",
                        f"Si {nc} est plus grand que {v}, stop {d}, sinon start {d}"])
    return ((f"éteint {d} quand {nc} dépasse {v} et le rallume sinon", libre), [f"ask {cap}", f"if {cap} > {v}", f"then stop {d}", "else", f"    start {d}"],
            f"il lit {n0} ({cap}) : au-dessus de {v} il éteint {d}, sinon il l'allume")


def m_alerte_libre(t):
    cap, nc, n0, g, v = t.capteur()
    mot = t.r.choice(["ALERTE", "DANGER", "BAS", "ATTENTION", "RESERVE", "COQUE"])
    libre = t.r.choice([f"Dès que {nc} passe sous {v}, préviens tout le monde avec « {mot} »", f"Si {nc} tombe sous {v}, envoie « {mot} » à tous",
                        f"Préviens le réseau (« {mot} ») quand {nc} est sous {v}", f"Sous {v} de {nc}, envoie « {mot} »"])
    return ((f"envoie « {mot} » à tout le monde si {nc} passe sous {v}", libre), [f"ask {cap}", f"if {cap} < {v}", f'then send "{mot}"'],
            f"il lit {n0} ({cap}) et, en dessous de {v}, il envoie « {mot} » à tout le réseau")


def m_ordre_libre(t):
    d = t.app()
    a, b = t.r.choice(["ALLUME", "GO", "START", "ON", "FEU", "MARCHE"]), t.r.choice(["ETEINS", "STOP", "OFF", "HALTE", "ARRET"])
    libre = t.r.choice([f"Si on m'envoie « {a} », allume {d} ; si on m'envoie « {b} », éteins-le",
                        f"Message « {a} » : start {d} ; message « {b} » : stop {d}",
                        f"Allume {d} sur « {a} » et coupe-le sur « {b} »"])
    return ((f"allume {d} quand il reçoit « {a} » et l'éteint quand il reçoit « {b} »", libre),
            ["receive", f'if message = "{a}"', f"then start {d}", f'if message = "{b}"', f"then stop {d}"],
            f"il lit les messages reçus : « {a} » allume {d}, « {b} » l'éteint")


def m_repondre_libre(t):
    mot = t.r.choice(["DONE", "OK", "RECU", "PRET", "BIEN RECU"])
    libre = t.r.choice([f"Chaque fois qu'un message arrive, réponds « {mot} »", f"Réponds « {mot} » à tous les messages",
                        f"À chaque message reçu, renvoie « {mot} »"])
    return ((f"répond « {mot} » à chaque message reçu", libre), ["receive", "if message", f'then reply "{mot}"'],
            f"à chaque message reçu, il répond « {mot} » à l'ordinateur qui l'a envoyé")


def m_alerte_recue_libre(t):
    d = t.app()
    ip = t.r.choice(IPS)
    libre = t.r.choice([f"Coupe {d} si {ip} lance une alerte", f"Si l'ordinateur {ip} donne l'alerte, éteins {d}",
                        f"Alerte de {ip} = stop {d}"])
    return ((f"éteint {d} si l'ordinateur {ip} lance une alerte", libre), ["receive", f"if alert from {ip}", f"then stop {d}"],
            f"il lit les messages et, si l'ordinateur {ip} envoie une alerte, il éteint {d}")


def m_si_change_libre(t):
    cap, nc, n0, g, v = t.capteur()
    libre = t.r.choice([f"Envoie {nc} à tout le réseau, mais seulement quand elle change", f"Préviens le réseau quand {nc} change",
                        f"N'envoie {nc} que si elle a bougé"]).replace(" elle ", " elle " if g == "f" else " il ")
    return ((f"envoie {nc} seulement quand elle change".replace("elle", "elle" if g == "f" else "il"), libre),
            [f"ask {cap}", f"check {cap}/last_{cap}", "if dif", f"then send {cap}"],
            f"il lit {n0} ({cap}), la compare à la lecture d'avant et ne l'envoie au réseau que si elle a changé")


def m_clignoter_libre(t):
    d = t.app()
    n = t.r.choice([1, 2, 4, 6])
    demi = {1: "une demi-seconde", 2: "1 seconde", 4: "2 secondes", 6: "3 secondes"}[n]
    libre = t.r.choice([f"Fais clignoter {d} : allumé {demi}, éteint {demi}, sans fin", f"{d} qui clignote ({demi} allumé, {demi} éteint)",
                        f"Clignotement de {d}, {demi} on, {demi} off"])
    return ((f"fait clignoter {d}, allumé {demi} et éteint {demi}", libre), [f"start {d}", f"wait ({30*n})", f"stop {d}", f"wait ({30*n})"],
            f"il allume {d} {duree_ticks(30*n)} puis l'éteint {duree_ticks(30*n)}")


def m_joystick_libre(t):
    d = t.app()
    axe = t.r.choice(["x", "y"])
    sens = t.r.choice([">", "<"])
    mots = {("y", ">"): "vers le haut", ("y", "<"): "vers le bas", ("x", ">"): "vers la droite", ("x", "<"): "vers la gauche"}
    libre = t.r.choice([f"Pousse le joystick {mots[(axe, sens)]} pour régler la puissance de {d}", f"Le joystick {mots[(axe, sens)]} commande {d}",
                        f"Joystick {mots[(axe, sens)]} = puissance de {d}"])
    return ((f"règle la puissance de {d} avec le joystick poussé {mots[(axe, sens)]}", libre),
            [f"ask {axe}", f"if {axe} {sens} 0", f"then {axe}% power {d} ({axe}')"],
            f"il lit le joystick ({axe}) et, poussé {mots[(axe, sens)]}, règle la puissance de {d} selon l'inclinaison")


MORCEAUX_V3 = [m_si_plusieurs, m_si_plusieurs, m_touche_appui, m_touche_tenue, m_seuil_sinon_libre, m_alerte_libre, m_ordre_libre,
    m_repondre_libre, m_alerte_recue_libre, m_si_change_libre, m_clignoter_libre, m_joystick_libre]
MORCEAUX = [m_seuil_stop, m_seuil_sinon, m_alerte, m_ordre_recu, m_repondre, m_alerte_recue, m_touche, m_joystick,
            m_si_change, m_trois_niveaux, m_clignoter] + MORCEAUX_V3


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


def qui(d):
    return d[0] if isinstance(d, tuple) else d


def libre(d):
    if isinstance(d, tuple):
        return d[1]
    l = imperatif(d)
    return l[0].upper() + l[1:]


def minus(t):
    return t[0].lower() + t[1:] if t and not t[1:2].isupper() else t


def programme(t):
    """Un programme complet : ((demande « qui … », demande libre), code, explication)."""
    r = t.r
    x = r.random()
    tous = UNE_FOIS + UNE_FOIS_V3
    if x < 0.30:                       # un seul bloc
        dem, l, e = r.choice(tous)(t)
        return (qui(dem), libre(dem)), l, "Ce programme " + e[3:] + "." if e.startswith("il ") else e + "."
    if x < 0.40:
        dem, l, e = r.choice([b_envoi_periodique, b_envoi_ip_periodique])(t)
        return (qui(dem), libre(dem)), l, e
    if x < 0.62:                       # une boucle avec un morceau
        m = r.choice(MORCEAUX)(t)
        l, e = boucle(t, [m])
        return (qui(m[0]), libre(m[0])), l, e
    if x < 0.76:                       # une boucle avec 2 ou 3 morceaux (programme long)
        ms = [f(t) for f in r.sample(MORCEAUX, r.choice([2, 2, 3]))]
        l, e = boucle(t, ms)
        dq = " ; ".join(qui(m[0]) for m in ms[:-1]) + " et " + qui(ms[-1][0])
        dl = r.choice([" ; ", ". Et ", ". Aussi, "]).join(libre(m[0]) if i == 0 else minus(libre(m[0])) for i, m in enumerate(ms))
        return (dq, dl), l, e
    if x < 0.9:                        # deux blocs l'un après l'autre
        a, b = r.choice(tous)(t), r.choice(tous)(t)
        dl = libre(a[0]) + r.choice([", puis ", ". Ensuite, ", ", et après ça "]) + minus(libre(b[0]))
        return (qui(a[0]) + ", puis " + qui(b[0]), dl), a[1] + b[1], \
            "Ce programme fait deux choses l'une après l'autre : d'abord " + a[2] + " ; ensuite " + b[2] + "."
    a = r.choice(tous)(t)              # un bloc puis une boucle
    m = r.choice(MORCEAUX)(t)
    l, e = boucle(t, [m])
    dl = libre(a[0]) + r.choice([", puis en boucle : ", ". Ensuite, sans arrêt : "]) + minus(libre(m[0]))
    return (qui(a[0]) + ", puis en boucle " + qui(m[0]), dl), a[1] + l, "D'abord " + a[2] + ". " + e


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
            choix.append((i, ind + s[:-1], "il manque la parenthèse fermante"))
        if s.startswith("if ") and i + 1 < len(lignes) and len(lignes[i + 1]) - len(lignes[i + 1].lstrip()) > len(ind):
            choix.append((i, ind + s.replace("if ", "si ", 1), "« si » n'existe pas en HEL-Lang : on écrit « if »"))
        if s.startswith("if message = \"") and s.endswith('"'):
            choix.append((i, ind + s[:-1], "il manque le guillemet fermant"))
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
            if isinstance(dem, tuple):          # (forme « qui … », forme libre déjà écrite)
                dem, libre = dem
            else:
                libre = None
            if r.random() < 0.55:
                corps = libre if libre and r.random() < 0.7 else imperatif(dem)
                debut = r.choice(DEBUTS_LIBRES)
                demande = debut + (minus(corps) if debut else corps[0].upper() + corps[1:]) + r.choice(FINS_LIBRES)
            else:
                demande = r.choice(DEBUTS) + dem + r.choice([".", "", " !", " ?"])
            demande = demande[0].upper() + demande[1:]
            e = {"sorte": "ecrire", "demande": demande, "reponse": texte, "programme": texte}
        elif sorte == "expliquer":
            if isinstance(dem, tuple):
                dem = dem[0]
            e = {"sorte": "expliquer", "demande": r.choice(CONSIGNES_EXPLIQUER) + "\n" + bloc_code(code), "reponse": expl, "programme": texte}
        else:
            if isinstance(dem, tuple):
                dem = dem[0]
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
