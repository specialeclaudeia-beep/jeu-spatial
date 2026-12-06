"""Leçons v5 « chaque vaisseau » pour R-7 (05/12/2026). Gwenaël : « je voudrais que Qwen puisse s'adapter à chaque
vaisseau que je crée dans l'atelier ».

Les vaisseaux sont de VRAIS vaisseaux construits comme dans l'atelier (banc_vol.gd -- exporter : 1 à 6 moteurs
de levage n'importe où, propulseurs d'orientation ou pas, capteurs au choix) et le chasseur, avec la fiche de vol
calculée par le jeu. Une partie est renommée (les mêmes pièces avec d'autres noms) pour que R-7 lise les noms au
lieu de les apprendre par cœur.

Ce qui change avec la v4 : le pilote se REDRESSE lui-même, comme un drone (sans le stabilisateur du jeu) :
  rx = 0 − (tangage + 2 × rotation x), rz = 0 − (roulis + 2 × rotation z)   (°/s² voulus)
  put power(<appareil>) to (<son mélange, recopié de la fiche : poussee * part + rx * coef …>)
Sans gyroscope, la rotation se calcule avec l'assiette de la centrale (différence d'un tick à l'autre, lissée).

Usage : python lecons_vaisseaux.py <vaisseaux.jsonl> <sortie.jsonl> <nombre> [graine]
Chaque ligne : appareils, capteurs, fiche, demande, programme, reponse, sorte, tache, et « vol » (l'épreuve du
banc de vol, avec la graine du vaisseau) : on peut faire voler n'importe laquelle (banc_vol.gd).
"""
import json, random, sys

NOMS_LEVAGE = ["central", "principal", "ventral", "levage avant", "levage arriere", "levage gauche", "levage droit",
    "moteur avant", "moteur arriere", "reacteur gauche", "reacteur droit", "pied avant", "pied arriere", "tuyere 1",
    "tuyere 2", "tuyere 3", "tuyere 4", "fusee gauche", "fusee droite", "souffle avant", "souffle arriere", "pousseur 1",
    "pousseur 2", "pousseur 3", "pousseur 4", "jet avant gauche", "jet avant droit", "jet arriere gauche", "jet arriere droit",
    "M1", "M2", "M3", "M4", "M5", "M6"]
NOMS_RCS = ["nez bas", "queue haut", "nez haut", "queue bas", "piqueur 1", "piqueur 2", "cabreur 1", "cabreur 2",
    "roulis 1", "roulis 2", "roulis 3", "roulis 4", "aile droite haut", "aile gauche bas", "aile gauche haut",
    "aile droite bas", "lacet 1", "lacet 2", "lacet 3", "lacet 4", "buse 1", "buse 2", "buse 3", "buse 4", "buse 5",
    "buse 6", "buse 7", "buse 8", "rcs 1", "rcs 2", "rcs 3", "rcs 4", "rcs 5", "rcs 6", "rcs 7", "rcs 8", "rcs 9",
    "rcs 10", "rcs 11", "rcs 12"]
COMMENT_FIN = ["", "", " en HEL-Lang", ", d'après la fiche du vaisseau", " avec les capteurs du vaisseau", ".", " stp", " !"]


def gs(x):
    """Un nombre écrit comme Godot l'écrit (str) : 157.0, 0.2525, 29.5."""
    x = float(x)
    if x == int(x) and abs(x) < 1e15:
        return f"{x:.1f}"
    s = repr(x)
    if "e" in s:
        s = f"{x:.12f}".rstrip("0")
    return s


class Vaisseau:
    def __init__(self, d, r, renommer):
        self.graine = d["graine"]
        self.chasseur = d["graine"] == -1
        v = d["vol"]
        self.poids = int(v["poids"])
        self.parts = dict(v["parts"])
        self.red = {n: dict(c) for n, c in v.get("redresser", {}).items()}
        self.mel = dict(v["melange"])    # appareil → sa puissance en HEL-Lang (dans l'ordre de la fiche)
        self.rot = {k: list(l) for k, l in v["rotations"].items()}
        self.apps = list(d["appareils"])
        self.capteurs = dict(d["capteurs"])     # dans l'ordre du jeu
        if r.random() < 0.25:                  # parfois mélangés : R-7 doit lire les noms, pas leur place
            items = list(self.capteurs.items())
            r.shuffle(items)
            self.capteurs = dict(items)
        self.fiche = d["fiche"]
        self.gyro_nom = d["gyro"]
        if renommer:
            self.renommer(r)
        c = self.capteurs
        nav = [k[:-4] for k in c if k.endswith("_alt") and k.startswith("nav")]
        self.nav = nav[0] if nav else None
        self.alt = f"{self.nav}_alt" if self.nav else None
        self.vv = f"{self.nav}_vv" if self.nav else None
        self.tang = f"{self.nav}_tangage" if self.nav else None
        self.roul = f"{self.nav}_roulis" if self.nav else None
        radar = [k for k in c if k.startswith("radar")]
        self.radar = radar[0] if radar else None
        self.gyro = self.gyro_nom if f"{self.gyro_nom}_x" in c else None

    def renommer(self, r):
        """Les mêmes pièces avec d'autres noms (dans les appareils, la fiche, les parts…)."""
        lev = [n for n in self.apps if n in self.parts and not any(n in l for l in self.rot.values())]
        autres = [n for n in self.apps if n not in lev]
        nouveaux = {}
        for n, m in zip(lev, r.sample(NOMS_LEVAGE, len(lev))):
            nouveaux[n] = m
        for n, m in zip(autres, r.sample(NOMS_RCS, min(len(autres), len(NOMS_RCS)))):
            nouveaux[n] = m
        if len(nouveaux) < len(self.apps):
            return
        # la fiche : remplacer les noms les plus longs d'abord (« Moteur de levage 1 droite » avant « … 1 »)
        f = self.fiche
        jetons = {}
        for i, n in enumerate(sorted(nouveaux, key=len, reverse=True)):
            jetons[n] = f"\x00{i}\x00"
            f = f.replace(n + " ", jetons[n] + " ").replace(n + ",", jetons[n] + ",").replace(n + " +", jetons[n] + " +")
            if f.endswith(n):
                f = f[:-len(n)] + jetons[n]
        for n in nouveaux:
            f = f.replace(jetons[n], nouveaux[n])
        self.fiche = f
        self.apps = [nouveaux[n] for n in self.apps]
        r.shuffle(self.apps)
        self.parts = {nouveaux[n]: p for n, p in self.parts.items()}
        self.red = {nouveaux[n]: c for n, c in self.red.items()}
        self.mel = {nouveaux[n]: c for n, c in self.mel.items()}
        self.rot = {k: [nouveaux[n] for n in l] for k, l in self.rot.items()}

    def tous(self):
        """Les appareils du pilote, dans l'ordre du mélange de la fiche."""
        return list(self.mel)


# ---------------------------------------------------------------- morceaux de programme
def tete(v, extra=()):
    l = [f"poids = {v.poids}", "gain = poids / 20"] + list(extra) + [f"start {n}" for n in v.tous()]
    if not v.gyro:
        l += [f"ask {v.tang}", f"ask {v.roul}", f"at = {v.tang}", f"ar = {v.roul}", "vt = 0", "vr = 0"]
    return l


def lire_assiette(v):
    l = [f"    ask {v.tang}", f"    ask {v.roul}"]
    if v.gyro:
        l += [f"    ask {v.gyro}_x", f"    ask {v.gyro}_z"]
    return l


def redresser(v):
    if v.gyro:
        return [f"    rx = 0 - ({v.tang} + {v.gyro}_x * 2)", f"    rz = 0 - ({v.roul} + {v.gyro}_z * 2)"]
    return [f"    vt = vt + (({v.tang} - at) * 60 - vt) / 6", f"    vr = vr + (({v.roul} - ar) * 60 - vr) / 6",
            f"    at = {v.tang}", f"    ar = {v.roul}",
            f"    rx = 0 - ({v.tang} + vt * 2)", f"    rz = 0 - ({v.roul} + vr * 2)"]


def repartir(v):
    """La puissance de chaque appareil : recopiée du mélange de la fiche."""
    return [f"    put power({n}) to ({e})" for n, e in v.mel.items()]


def borner(var, bas, haut, ind="    "):
    return [f"{ind}if {var} > {haut}", f"{ind}then {var} = {haut}", f"{ind}if {var} < {bas}", f"{ind}then {var} = {bas}"]


def lire_hauteur(v):
    if v.radar and v.alt:
        return [f"    ask {v.radar}", f"    ask {v.alt}", f"    hauteur = {v.radar}", f"    if {v.radar} < 0", f"    then hauteur = {v.alt}"], "hauteur"
    if v.radar:
        return [f"    ask {v.radar}"], v.radar
    return [f"    ask {v.alt}"], v.alt


def lacet(v, seuil):
    """Arrêter aussi le lacet (nez qui tourne à gauche ou à droite) avec les propulseurs, s'il y en a."""
    if not v.gyro or "y+" not in v.rot or "y-" not in v.rot:
        return [], []
    l = []
    for signe, cle in ((">", "y-"), ("<", "y+")):
        s = seuil if signe == ">" else -seuil
        l += [f"    if {v.gyro}_y {signe} {gs(s) if s != int(s) else int(s)}"] + [f"        start {d}" for d in v.rot[cle]]
        l += ["    else"] + [f"        stop {d}" for d in v.rot[cle]]
    return [f"    ask {v.gyro}_y"], l


def corps(v, lignes_hauteur, consigne, extra_bas=()):
    return lignes_hauteur + [f"    ask {v.vv}"] + lire_assiette(v) + consigne + \
        [f"    poussee = poids + (voulue - {v.vv}) * gain"] + redresser(v) + repartir(v) + list(extra_bas)


PHRASE_REDRESSE = "Il se redresse tout seul : il lit l'assiette ({t}, {r}){g} et demande une rotation opposée " \
    "(rx, rz) ; la puissance de chaque appareil vient du mélange de la fiche (poussee, rx, rz)."


def phrase_redresse(v):
    return PHRASE_REDRESSE.format(t=v.tang, r=v.roul, g=f" et le gyroscope ({v.gyro}_x, {v.gyro}_z)" if v.gyro else "")


# ---------------------------------------------------------------- les tâches
def t_tenir(r, v):
    c = r.choice([r.randrange(50, 600, 10), r.randrange(100, 2000, 50)])
    vmax = r.choice([2, 3, 3, 4, 5])
    code = tete(v, [f"cible = {c}"]) + ["always repeat"] + corps(v, [f"    ask {v.alt}"],
        [f"    voulue = (cible - {v.alt}) / 10"] + borner("voulue", -vmax, vmax))
    dem = r.choice([f"Écris un pilote automatique qui amène le vaisseau à {c} m d'altitude et l'y maintient",
        f"Fais un programme pour tenir le vaisseau à {c} m d'altitude, sans dépasser {vmax} m/s en montée ou en descente",
        f"Je veux rester en vol stationnaire à {c} mètres", f"Pilote automatique : altitude {c} m, vitesse verticale maximum {vmax} m/s",
        f"Maintiens l'altitude à {c} m", f"Programme un maintien d'altitude à {c} m",
        f"Fais monter ou descendre le vaisseau jusqu'à {c} m puis garde cette altitude",
        f"Écris le code d'un pilote auto qui garde {c} m d'altitude", f"Reste à {c} m sans bouger",
        f"Monte à {c} m et restes-y", f"Tiens-nous à {c} mètres d'altitude"])
    expl = (f"Il lit l'altitude ({v.alt}) et la vitesse verticale ({v.vv}). Vitesse voulue = écart à {c} m divisé par 10, "
            f"limitée à {vmax} m/s ; poussée = poids ({v.poids} N) + gain × (voulue − vitesse), partagée selon la fiche. " + phrase_redresse(v))
    vol = {"epreuve": "stationnaire", "cible": c, "depart": max(20, c + r.choice([-150, -80, 60, 120])), "duree": 120 + abs(c - 200) // 3}
    return dem, code, expl, vol


def t_hauteur_sol(r, v):
    c = r.randrange(10, 400, 5)
    vmax = r.choice([2, 3, 4])
    lh, h = lire_hauteur(v)
    code = tete(v, [f"cible = {c}"]) + ["always repeat"] + corps(v, lh, [f"    voulue = (cible - {h}) / 10"] + borner("voulue", -vmax, vmax))
    dem = r.choice([f"Garde le vaisseau à {c} m au-dessus du sol", f"Écris un pilote automatique qui suit le sol à {c} mètres de hauteur",
        f"Je veux planer à {c} m du sol, mesuré par l'altimètre radar", f"Fais un programme de vol à hauteur constante : {c} m au-dessus du terrain",
        f"Reste à {c} m au-dessus du terrain avec le radar"])
    expl = (f"Il lit la hauteur au-dessus du sol avec le radar ({v.radar})" + (f", ou l'altitude ({v.alt}) quand le radar ne voit pas le sol (−1)" if v.alt else "")
            + f". Il vise {c} m : vitesse voulue = écart / 10, limitée à {vmax} m/s ; poussée = poids + gain × (voulue − vitesse). " + phrase_redresse(v))
    vol = {"epreuve": "stationnaire", "cible": c, "depart": c + r.choice([-5, 50, 100]) if c > 10 else 60, "duree": 120}
    return dem, code, expl, vol


def t_poser(r, v):
    lent = r.choice([0.5, 1, 1, 1.2])
    vmax = r.choice([5, 8, 10])
    lh, h = lire_hauteur(v)
    code = tete(v) + ["always repeat"] + corps(v, lh, [f"    voulue = 0 - {h} / 5"] + borner("voulue", -vmax, -lent))
    dem = r.choice(["Pose le vaisseau doucement", "Écris un programme d'atterrissage automatique en douceur",
        f"Fais-nous atterrir : descente à {vmax} m/s au plus, et {gs(lent) if lent != int(lent) else lent} m/s à la fin",
        "Pilote automatique d'atterrissage : on descend de plus en plus lentement jusqu'au sol",
        "Atterris sans casser le train", "Je veux un atterrissage vertical tout doux", "Ramène-nous au sol sans secousse",
        "Programme un atterrissage automatique très doux"])
    expl = (f"Il lit la hauteur ({h}) et la vitesse verticale. Vitesse de descente voulue = hauteur / 5 (plus bas = plus lent), "
            f"entre {vmax} et {lent} m/s ; poussée = poids + gain × (voulue − vitesse). " + phrase_redresse(v))
    vol = {"epreuve": "poser", "depart": r.choice([150, 300, 500]), "duree": 220}
    return dem, code, expl, vol


def t_aller_retour(r, v):
    c = r.randrange(50, 400, 10)
    s = r.choice([10, 15, 20, 30])
    vmax = r.choice([3, 4, 5])
    lh, h = lire_hauteur(v)
    code = tete(v, [f"cible = {c}", "temps = 0"]) + ["always repeat"] + corps(v, lh,
        [f"    voulue = (cible - {h}) / 10"] + borner("voulue", -vmax, vmax) +
        [f"    if {h} > cible - 5", "    then temps = temps + 1", f"    descente = 0 - {h} / 5"] + borner("descente", -vmax, -1) +
        [f"    if temps > {60 * s}", "    then voulue = descente"])
    dem = r.choice([f"Décolle, monte à {c} m, reste {s} secondes en l'air puis repose-toi doucement",
        f"Écris un vol complet : montée à {c} m, {s} s de stationnaire, puis atterrissage en douceur",
        f"Fais un petit saut : {c} mètres de haut, on attend {s} secondes et on redescend se poser",
        f"Pilote automatique : monter à {c} m, tenir {s} s, se poser",
        f"Vol de démonstration : on monte à {c} m, on attend {s} secondes là-haut, puis on se repose"])
    expl = (f"Il vise {c} m. Arrivé à 5 m près, il compte les ticks dans « temps » ; après {s} s ({60 * s} ticks), la vitesse voulue "
            f"devient la descente (hauteur / 5, entre {vmax} et 1 m/s) : il se pose. " + phrase_redresse(v))
    vol = {"epreuve": "poser", "cible": c, "depart": 20, "duree": 60 + s + c // 2 + 60}
    return dem, code, expl, vol


def t_tenir_stable(r, v):
    c = r.randrange(80, 800, 10)
    seuil = r.choice([0.2, 0.3, 0.5])
    vmax = r.choice([3, 4])
    lire_y, lignes_y = lacet(v, seuil)
    code = tete(v, [f"cible = {c}"]) + ["always repeat"] + corps(v, [f"    ask {v.alt}"] + lire_y,
        [f"    voulue = (cible - {v.alt}) / 10"] + borner("voulue", -vmax, vmax), lignes_y)
    dem = r.choice([f"Écris un pilote automatique complet : tenir {c} m d'altitude et empêcher le vaisseau de tourner",
        f"Je veux un vol stationnaire à {c} m bien stable", f"Garde {c} m d'altitude sans tourner sur toi-même",
        f"Fais un programme qui garde {c} m et qui empêche aussi le vaisseau de tourner"])
    expl = (f"Il tient {c} m (vitesse voulue = écart / 10, limitée à {vmax} m/s). " + phrase_redresse(v)
            + (f" Le lacet : au-delà de {seuil} °/s il allume les propulseurs qui tournent dans l'autre sens." if lignes_y else ""))
    vol = {"epreuve": "stationnaire", "cible": c, "depart": c - 60, "duree": 120}
    return dem, code, expl, vol


TACHES = [(t_tenir, 4, ()), (t_hauteur_sol, 2, ("radar",)), (t_poser, 3, ()), (t_aller_retour, 3, ()), (t_tenir_stable, 2, ())]


def bloc_code(c):
    return "```\n" + c + "\n```"


def main():
    vaisseaux = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
    vaisseaux = [d for d in vaisseaux if d["vol"]["raison"] == "" and any(k.endswith("_tangage") for k in d["capteurs"])]
    sortie, nb = sys.argv[2], int(sys.argv[3])
    r = random.Random(int(sys.argv[4]) if len(sys.argv) > 4 else 11)
    chasseur = [d for d in vaisseaux if d["graine"] == -1]
    n = 0
    with open(sortie, "w", encoding="utf-8") as f:
        while n < nb:
            d = chasseur[0] if (chasseur and r.random() < 0.15) else r.choice(vaisseaux)
            v = Vaisseau(d, r, renommer=(d["graine"] != -1 and r.random() < 0.35))
            t, _, besoin = r.choices(TACHES, weights=[w for _, w, _ in TACHES])[0]
            if "radar" in besoin and not v.radar:
                continue
            dem, code, expl, vol = t(r, v)
            texte = "\n".join(code)
            vol["vaisseau"] = v.graine
            vol["stabilisateur_jeu"] = False
            e = {"appareils": v.apps, "capteurs": v.capteurs, "fiche": v.fiche, "programme": texte, "tache": t.__name__,
                 "vol": vol, "renomme": v.apps != d["appareils"]}
            if r.random() < 0.12:
                e.update(sorte="expliquer", demande=r.choice(["Explique ce pilote automatique :", "Que fait ce programme ?",
                         "Explique-moi ce code :"]) + "\n" + bloc_code(texte), reponse=expl)
            else:
                e.update(sorte="ecrire", demande=dem + r.choice(COMMENT_FIN), reponse=texte)
            f.write(json.dumps(e, ensure_ascii=False) + "\n")
            n += 1


if __name__ == "__main__":
    main()
