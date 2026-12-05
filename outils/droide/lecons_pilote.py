"""Leçons « pilote automatique » pour R-7 : le droïde reçoit le vaisseau (appareils, capteurs, fiche de vol)
et écrit SEUL en HEL-Lang un programme qui le pilote : tenir une altitude, une hauteur au-dessus du sol,
monter ou descendre, se poser doucement, arrêter une rotation, ou plusieurs de ces tâches à la suite.

La fiche de vol a la même forme que celle du jeu (OrdinateursBord.texte_fiche) : poids, part de la poussée
de chaque moteur qui pousse vers le haut (pour monter sans basculer), propulseurs qui font tourner.
Les vaisseaux sont tirés au hasard (noms, poids, parts, capteurs) pour que le droïde apprenne à LIRE la fiche,
et une partie est le vrai chasseur (ces programmes-là sont ensuite essayés en vol : banc_vol.gd).

Usage : python lecons_pilote.py <sortie.jsonl> <nombre> [graine]
        python lecons_pilote.py rejouer <anciens_verifies.jsonl> <nombre> <sortie.jsonl> [graine]
          (anciennes leçons écrire / expliquer / corriger à revoir, la plupart avec des capteurs et une fiche de vol
          dans la consigne comme dans le jeu : le droïde apprend à s'en servir seulement quand la demande le veut)
Chaque ligne : appareils, capteurs {nom: "ce qu'il mesure, unité"}, fiche, demande, programme, reponse, sorte,
et « vol » (l'épreuve du banc de vol) pour le vrai chasseur.
"""
import json, random, sys

# ---------------------------------------------------------------- le vrai chasseur (banc de vol)
CHASSEUR_APPAREILS = ["haut gauche", "haut droit", "bas gauche", "bas droit", "central", "levage gauche", "levage droit",
    "nez bas", "queue haut", "nez haut", "queue bas", "nez droit", "queue gauche", "nez gauche", "queue droit",
    "bout aile haut droit", "bout aile bas gauche", "bout aile haut gauche", "bout aile bas droit", "freinage gauche",
    "freinage droit", "poussee fine gauche", "poussee fine droit", "lateral gauche", "lateral droit", "montee gauche",
    "montee droit", "descente gauche", "descente droit"]
CHASSEUR = {"poids": 83863, "parts": [("central", 0.5828), ("levage gauche", 0.2087), ("levage droit", 0.2085)],
    "rot": {"x+": ["nez bas", "queue haut"], "x-": ["nez haut", "queue bas"], "y+": ["nez droit", "queue gauche"],
            "y-": ["nez gauche", "queue droit"], "z+": ["bout aile haut droit", "bout aile bas gauche"],
            "z-": ["bout aile haut gauche", "bout aile bas droit"]}}
CHASSEUR_CAPTEURS = {"nav": 1, "radar": 1, "gyro": 1, "accel": 1}

# ---------------------------------------------------------------- vaisseaux inventés
MOTEURS = ["central", "principal", "ventral", "dorsal", "levage avant", "levage arriere", "levage gauche", "levage droit",
    "moteur avant", "moteur arriere", "reacteur gauche", "reacteur droit", "poussee basse", "pied avant", "pied arriere",
    "tuyere 1", "tuyere 2", "tuyere 3", "tuyere 4", "fusee gauche", "fusee droite", "souffle avant", "souffle arriere"]
RCS = [("nez bas", "queue haut", "nez haut", "queue bas"), ("avant bas", "arriere haut", "avant haut", "arriere bas"),
       ("piqueur 1", "piqueur 2", "cabreur 1", "cabreur 2")]
RCS_LACET = [("nez droit", "queue gauche", "nez gauche", "queue droit"), ("avant droit", "arriere gauche", "avant gauche", "arriere droit"),
             ("lacet d1", "lacet d2", "lacet g1", "lacet g2")]
RCS_ROULIS = [("bout aile haut droit", "bout aile bas gauche", "bout aile haut gauche", "bout aile bas droit"),
              ("roulis 1", "roulis 2", "roulis 3", "roulis 4"), ("aile droite haut", "aile gauche bas", "aile gauche haut", "aile droite bas")]
AUTRES = ["freinage gauche", "freinage droit", "lateral gauche", "lateral droit", "phare", "pompe", "radiateur", "cooler"]

CAPTEURS_DESC = {"alt": "altitude, m", "vv": "vitesse verticale, m/s", "v": "vitesse sol, m/s", "radar": "distance au sol, m",
    "gx": "rotation x, °/s", "gy": "rotation y, °/s", "gz": "rotation z, °/s",
    "ax": "accélération x, m/s²", "ay": "accélération y, m/s²", "az": "accélération z, m/s²",
    "baro": "pression dehors, kPa", "pitot": "vitesse indiquée, m/s", "thermo": "température, °C"}


def nombre_fiche(x):
    return f"{x:g}"


class Vaisseau:
    def __init__(self, r, chasseur):
        self.chasseur = chasseur
        if chasseur:
            self.apps = list(CHASSEUR_APPAREILS)
            self.poids = CHASSEUR["poids"]
            self.parts = list(CHASSEUR["parts"])
            self.rot = {k: list(v) for k, v in CHASSEUR["rot"].items()}
            n = CHASSEUR_CAPTEURS
        else:
            nb = r.choice([1, 2, 2, 3, 3, 3, 4])
            noms = r.sample(MOTEURS, nb)
            if nb == 1:
                parts = [1.0]
            else:
                brut = [r.uniform(0.15, 1.0) for _ in noms]
                s = sum(brut)
                parts = [round(b / s, 4) for b in brut]
            self.parts = list(zip(noms, parts))
            self.poids = r.choice([r.randrange(15000, 90000, 1), r.randrange(90000, 400000, 1)])
            t, l, ro = r.choice(RCS), r.choice(RCS_LACET), r.choice(RCS_ROULIS)
            self.rot = {"x+": [t[0], t[1]], "x-": [t[2], t[3]], "y+": [l[0], l[1]], "y-": [l[2], l[3]],
                        "z+": [ro[0], ro[1]], "z-": [ro[2], ro[3]]}
            if r.random() < 0.3:   # parfois un seul propulseur par sens
                for k in self.rot:
                    self.rot[k] = self.rot[k][:1]
            self.apps = noms + [a for v in self.rot.values() for a in v] + r.sample(AUTRES, r.randrange(0, 4))
            r.shuffle(self.apps)
            n = {"nav": r.choice([1, 1, 1, 2]), "radar": r.choice([0, 1, 1, 2]), "gyro": r.choice([0, 1, 1, 1, 2]),
                 "accel": r.choice([0, 0, 1])}
        self.capteurs = {}
        self.nav = self.radar = self.gyro = None
        if n.get("nav"):
            self.nav = f"nav{n['nav']}"
            for s, d in (("alt", "alt"), ("vv", "vv"), ("v", "v")):
                self.capteurs[f"{self.nav}_{s}"] = CAPTEURS_DESC[d]
        if n.get("radar"):
            self.radar = f"radar{n['radar']}"
            self.capteurs[self.radar] = CAPTEURS_DESC["radar"]
        if n.get("gyro"):
            self.gyro = f"gyro{n['gyro']}"
            for s in "xyz":
                self.capteurs[f"{self.gyro}_{s}"] = CAPTEURS_DESC["g" + s]
        if n.get("accel"):
            for s in "xyz":
                self.capteurs[f"accel{n['accel']}_{s}"] = CAPTEURS_DESC["a" + s]
        if not chasseur and r.random() < 0.3:
            k = r.choice(["baro", "pitot", "thermo"])
            self.capteurs[f"{k}1"] = CAPTEURS_DESC[k]
        if not chasseur:
            items = list(self.capteurs.items())
            r.shuffle(items)
            self.capteurs = dict(items)
        self.alt = f"{self.nav}_alt" if self.nav else None
        self.vv = f"{self.nav}_vv" if self.nav else None

    def fiche(self):
        t = f"poids {self.poids} N"
        t += " ; pour monter tout droit, part de la poussée : " + ", ".join(f"{n} {nombre_fiche(p)}" for n, p in self.parts)
        g = self.gyro or "rotation"
        l = [f"{g}_{k[0]} {'monte' if k[1] == '+' else 'descend'} : " + " + ".join(self.rot[k])
             for k in ["x+", "x-", "y+", "y-", "z+", "z-"] if k in self.rot]
        return t + " ; rotations : " + ", ".join(l)


# ---------------------------------------------------------------- morceaux de programme
def tete(v, extra=()):
    return [f"poids = {v.poids}", "gain = poids / 20"] + list(extra) + [f"start {n}" for n, _ in v.parts]


def repartir(v):
    return [f"    put power({n}) to (poussee * {nombre_fiche(p)})" for n, p in v.parts]


def borner(var, bas, haut, ind="    "):
    return [f"{ind}if {var} > {haut}", f"{ind}then {var} = {haut}", f"{ind}if {var} < {bas}", f"{ind}then {var} = {bas}"]


def lire_hauteur(v):
    """Lignes qui lisent la hauteur ; renvoie (lignes, nom de la variable)."""
    if v.radar and v.alt:
        return [f"    ask {v.radar}", f"    ask {v.alt}", f"    hauteur = {v.radar}", f"    if {v.radar} < 0", f"    then hauteur = {v.alt}"], "hauteur"
    if v.radar:
        return [f"    ask {v.radar}"], v.radar
    return [f"    ask {v.alt}"], v.alt


def stab_lignes(v, axes, seuil):
    l = []
    for a in axes:
        cap = f"{v.gyro}_{a}"
        for signe, cle in ((">", f"{a}-"), ("<", f"{a}+")):
            s = seuil if signe == ">" else -seuil
            l += [f"    if {cap} {signe} {nombre_fiche(s)}"] + [f"        start {d}" for d in v.rot[cle]]
            l += ["    else"] + [f"        stop {d}" for d in v.rot[cle]]
    return l


AXES_FR = {"x": "le tangage (nez qui monte ou descend)", "y": "le lacet (nez à gauche ou à droite)", "z": "le roulis"}
MOTS_AXES = {"x": ["tangage"], "y": ["lacet"], "z": ["roulis"]}


# ---------------------------------------------------------------- les tâches
def t_tenir(r, v):
    c = r.choice([r.randrange(50, 600, 10), r.randrange(100, 2000, 50)])
    vmax = r.choice([2, 3, 3, 4, 5])
    code = tete(v, [f"cible = {c}"]) + ["always repeat", f"    ask {v.alt}", f"    ask {v.vv}",
        "    voulue = (cible - " + v.alt + ") / 10"] + borner("voulue", -vmax, vmax) + \
        [f"    poussee = poids + (voulue - {v.vv}) * gain"] + repartir(v)
    dem = r.choice([f"Écris un pilote automatique qui amène le vaisseau à {c} m d'altitude et l'y maintient",
        f"Fais un programme pour tenir le vaisseau à {c} m d'altitude, sans dépasser {vmax} m/s en montée ou en descente",
        f"Je veux rester en vol stationnaire à {c} mètres",
        f"Pilote automatique : altitude {c} m, vitesse verticale maximum {vmax} m/s",
        f"Maintiens l'altitude à {c} m avec les moteurs de levage",
        f"Programme un maintien d'altitude à {c} m",
        f"Fais monter ou descendre le vaisseau jusqu'à {c} m puis garde cette altitude",
        f"Écris le code d'un pilote auto qui garde {c} m d'altitude en lisant {v.alt} et {v.vv}"])
    expl = (f"Il allume {', '.join(n for n, _ in v.parts)}, puis à chaque tick il lit l'altitude ({v.alt}) et la vitesse "
            f"verticale ({v.vv}). Il choisit une vitesse voulue : l'écart à {c} m divisé par 10, limitée à {vmax} m/s. "
            f"La poussée totale vaut le poids ({v.poids} N) plus gain × (vitesse voulue − vitesse mesurée), puis il la "
            f"partage entre les moteurs selon la fiche pour monter tout droit sans basculer.")
    vol = {"epreuve": "stationnaire", "cible": c, "depart": max(20, c + r.choice([-150, -80, 60, 120])), "duree": 120 + abs(c - 200) // 3}
    return dem, code, expl, vol


def t_hauteur_sol(r, v):
    c = r.randrange(10, 400, 5)
    vmax = r.choice([2, 3, 4])
    lh, h = lire_hauteur(v)
    code = tete(v, [f"cible = {c}"]) + ["always repeat"] + lh + [f"    ask {v.vv}", f"    voulue = (cible - {h}) / 10"] + \
        borner("voulue", -vmax, vmax) + [f"    poussee = poids + (voulue - {v.vv}) * gain"] + repartir(v)
    dem = r.choice([f"Garde le vaisseau à {c} m au-dessus du sol",
        f"Écris un pilote automatique qui suit le sol à {c} mètres de hauteur",
        f"Je veux planer à {c} m du sol, mesuré par l'altimètre radar",
        f"Fais un programme de vol à hauteur constante : {c} m au-dessus du terrain"])
    expl = (f"Il lit la hauteur au-dessus du sol avec le radar ({v.radar})"
            + (f", ou l'altitude ({v.alt}) quand le radar ne voit pas le sol (−1)" if v.alt else "")
            + f", et la vitesse verticale. Il vise {c} m : vitesse voulue = écart / 10, limitée à {vmax} m/s ; "
            f"poussée = poids + gain × (voulue − vitesse), partagée selon la fiche.")
    vol = {"epreuve": "stationnaire", "cible": c, "depart": c + r.choice([-5, 50, 100]) if c > 10 else 60, "duree": 120}
    return dem, code, expl, vol


def t_poser(r, v):
    lent = r.choice([0.5, 1, 1, 1.5])
    vmax = r.choice([5, 8, 10])
    lh, h = lire_hauteur(v)
    code = tete(v) + ["always repeat"] + lh + [f"    ask {v.vv}", f"    voulue = 0 - {h} / 5"] + \
        borner("voulue", -vmax, -lent) + [f"    poussee = poids + (voulue - {v.vv}) * gain"] + repartir(v)
    dem = r.choice(["Pose le vaisseau doucement", "Écris un programme d'atterrissage automatique en douceur",
        f"Fais-nous atterrir : descente à {vmax} m/s au plus, et {nombre_fiche(lent)} m/s à la fin",
        "Pilote automatique d'atterrissage : on descend de plus en plus lentement jusqu'au sol",
        "Atterris sans casser le train", "Je veux un atterrissage vertical tout doux"])
    expl = (f"Il lit la hauteur ({h}) et la vitesse verticale. La vitesse de descente voulue est la hauteur divisée par 5 "
            f"(plus on est bas, plus on descend lentement), entre {vmax} m/s et {nombre_fiche(lent)} m/s. La poussée = poids + "
            f"gain × (voulue − vitesse) freine juste ce qu'il faut ; elle est partagée selon la fiche pour rester droit.")
    vol = {"epreuve": "poser", "depart": r.choice([150, 300, 500]), "duree": 200}
    return dem, code, expl, vol


def t_stabiliser(r, v):
    axes = r.choice([["x", "y", "z"]] * 4 + [["x"], ["z"], ["x", "z"], ["y"]])
    seuil = r.choice([0.1, 0.2, 0.2, 0.3, 0.5])
    code = ["always repeat"] + [f"    ask {v.gyro}_{a}" for a in axes] + stab_lignes(v, axes, seuil)
    quoi = " et ".join(MOTS_AXES[a][0] for a in axes)
    if len(axes) == 3:
        dem = r.choice(["Arrête la rotation du vaisseau avec les petits propulseurs",
            "Le vaisseau tourne sur lui-même dans l'espace : écris un programme qui le stabilise",
            "Écris un stabilisateur automatique qui lit le gyroscope", "Stoppe toutes les rotations",
            f"Fais un programme qui garde la rotation sous {nombre_fiche(seuil)} °/s sur les trois axes"])
    else:
        dem = r.choice([f"Arrête seulement le {quoi}", f"Stabilise le {quoi} avec les propulseurs",
                        f"Écris un programme qui annule le {quoi} grâce au gyroscope"])
    expl = (f"À chaque tick il lit le gyroscope ({', '.join(v.gyro + '_' + a for a in axes)}). Quand une rotation dépasse "
            f"{nombre_fiche(seuil)} °/s, il allume les propulseurs qui font tourner dans l'autre sens (d'après la fiche), "
            f"sinon il les éteint : la rotation ralentit jusqu'à presque zéro.")
    vol = {"epreuve": "stabiliser", "duree": 60} if axes == ["x", "y", "z"] else None
    return dem, code, expl, vol


def t_aller_retour(r, v):
    c = r.randrange(50, 400, 10)
    s = r.choice([10, 15, 20, 30])
    vmax = r.choice([3, 4, 5])
    lh, h = lire_hauteur(v)
    code = tete(v, [f"cible = {c}", "temps = 0"]) + ["always repeat"] + lh + [f"    ask {v.vv}",
        f"    voulue = (cible - {h}) / 10"] + borner("voulue", -vmax, vmax) + \
        [f"    if {h} > cible - 5", "    then temps = temps + 1", f"    descente = 0 - {h} / 5"] + \
        borner("descente", -vmax, -1) + [f"    if temps > {60 * s}", "    then voulue = descente",
        f"    poussee = poids + (voulue - {v.vv}) * gain"] + repartir(v)
    dem = r.choice([f"Décolle, monte à {c} m, reste {s} secondes en l'air puis repose-toi doucement",
        f"Écris un vol complet : montée à {c} m, {s} s de stationnaire, puis atterrissage en douceur",
        f"Fais un petit saut : {c} mètres de haut, on attend {s} secondes et on redescend se poser",
        f"Pilote automatique : monter à {c} m, tenir {s} s, se poser"])
    expl = (f"Il vise {c} m (vitesse voulue = écart / 10, limitée à {vmax} m/s). Une fois arrivé à 5 m près, il compte "
            f"les ticks dans « temps ». Après {s} secondes ({60 * s} ticks), la vitesse voulue devient la descente "
            f"(hauteur / 5, entre {vmax} et 1 m/s) : il se pose doucement. Poussée = poids + gain × (voulue − vitesse), "
            f"partagée selon la fiche.")
    vol = {"epreuve": "poser", "depart": 20, "duree": 60 + s + c // 2 + 60}
    return dem, code, expl, vol


def t_tenir_stable(r, v):
    c = r.randrange(80, 800, 10)
    seuil = r.choice([0.2, 0.3, 0.5])
    vmax = r.choice([3, 4])
    code = tete(v, [f"cible = {c}"]) + ["always repeat", f"    ask {v.alt}", f"    ask {v.vv}"] + \
        [f"    ask {v.gyro}_{a}" for a in "xyz"] + [f"    voulue = (cible - {v.alt}) / 10"] + borner("voulue", -vmax, vmax) + \
        [f"    poussee = poids + (voulue - {v.vv}) * gain"] + repartir(v) + stab_lignes(v, "xyz", seuil)
    dem = r.choice([f"Écris un pilote automatique complet : tenir {c} m d'altitude et empêcher le vaisseau de tourner",
        f"Je veux un vol stationnaire à {c} m bien stable, avec le gyroscope et les petits propulseurs",
        f"Fais un programme qui garde {c} m et corrige aussi les rotations au-dessus de {nombre_fiche(seuil)} °/s"])
    expl = (f"Deux choses à chaque tick. L'altitude : vitesse voulue = (cible − {v.alt}) / 10 limitée à {vmax} m/s, poussée = "
            f"poids + gain × (voulue − vitesse), partagée selon la fiche. Les rotations : si le gyroscope dépasse "
            f"{nombre_fiche(seuil)} °/s sur un axe, il allume les propulseurs qui tournent dans l'autre sens, sinon il les éteint.")
    vol = {"epreuve": "stationnaire", "cible": c, "depart": c - 60, "duree": 120}
    return dem, code, expl, vol


TACHES = [(t_tenir, 4, ("nav",)), (t_hauteur_sol, 2, ("radar",)), (t_poser, 3, ("nav",)), (t_stabiliser, 3, ("gyro",)),
          (t_aller_retour, 3, ("nav",)), (t_tenir_stable, 2, ("nav", "gyro"))]

COMMENT_FIN = ["", "", " en HEL-Lang", ", d'après la fiche du vaisseau", " avec les capteurs du vaisseau", ".", " stp", " !"]


def bloc_code(c):
    return "```\n" + c + "\n```"


def contexte_pour(apps, r):
    """Capteurs et fiche de vol plausibles pour un vaisseau qui a ces appareils (leçons rejouées)."""
    v = Vaisseau(r, False)
    noms = r.sample(apps, min(len(apps), r.choice([1, 2, 3])))
    brut = [r.uniform(0.15, 1.0) for _ in noms]
    v.parts = [(n, round(b / sum(brut), 4)) for n, b in zip(noms, brut)]
    reste = [a for a in apps if a not in noms]
    r.shuffle(reste)
    v.rot = {}
    for k in ["x+", "x-", "y+", "y-", "z+", "z-"]:
        if reste and r.random() < 0.7:
            v.rot[k] = [reste.pop()]
    return v.capteurs, v.fiche()


def rejouer(entree, nb, sortie, graine):
    r = random.Random(graine)
    tous = [json.loads(l) for l in open(entree, encoding="utf-8")]
    r.shuffle(tous)
    with open(sortie, "w", encoding="utf-8") as f:
        for e in tous[:nb]:
            e.pop("systeme", None)
            if r.random() < 0.65:
                e["capteurs"], e["fiche"] = contexte_pour(e["appareils"], r)
            f.write(json.dumps(e, ensure_ascii=False) + "\n")


def main():
    if sys.argv[1] == "rejouer":
        rejouer(sys.argv[2], int(sys.argv[3]), sys.argv[4], int(sys.argv[5]) if len(sys.argv) > 5 else 3)
        return
    sortie, nb = sys.argv[1], int(sys.argv[2])
    r = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 7)
    n = 0
    with open(sortie, "w", encoding="utf-8") as f:
        while n < nb:
            v = Vaisseau(r, r.random() < 0.3)
            poids = [w for t, w, besoin in TACHES]
            t, _, besoin = r.choices(TACHES, weights=poids)[0]
            if ("nav" in besoin and not v.nav) or ("gyro" in besoin and not v.gyro) or ("radar" in besoin and not v.radar):
                continue
            dem, code, expl, vol = t(r, v)
            texte = "\n".join(code)
            e = {"appareils": v.apps, "capteurs": v.capteurs, "fiche": v.fiche(), "programme": texte, "tache": t.__name__}
            if r.random() < 0.18:
                e.update(sorte="expliquer", demande=r.choice(["Explique ce pilote automatique :", "Que fait ce programme ?",
                         "Explique-moi ce code :"]) + "\n" + bloc_code(texte), reponse=expl)
            else:
                e.update(sorte="ecrire", demande=dem + r.choice(COMMENT_FIN), reponse=texte)
            if v.chasseur and vol:
                e["vol"] = vol
            f.write(json.dumps(e, ensure_ascii=False) + "\n")
            n += 1


if __name__ == "__main__":
    main()
