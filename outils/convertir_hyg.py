#!/usr/bin/env python3
"""Convertit le catalogue HYG (astronexus, CC BY-SA 4.0) en un petit fichier pour le jeu (fil « Créer la galaxie »).

Garde les étoiles visibles à l'œil nu depuis la Terre (magnitude <= 7) et toutes celles à moins de 25 pc, dont la
distance est connue. Usage : python3 -I outils/convertir_hyg.py hygdata_v41.csv scripts/galaxie/etoiles_hyg.bin
Format (petit-boutiste) : « HYG1 », nombre (u32), puis par étoile 8 float32 : ascension droite (rad), déclinaison
(rad), distance (pc), magnitude absolue, indice B-V, vx, vy, vz (km/s, axes du catalogue : x vers 0 h, z vers le nord),
puis les noms, un par ligne (UTF-8)."""
import csv, struct, sys

GREC = {"Alp": "α", "Bet": "β", "Gam": "γ", "Del": "δ", "Eps": "ε", "Zet": "ζ", "Eta": "η", "The": "θ", "Iot": "ι",
        "Kap": "κ", "Lam": "λ", "Mu": "μ", "Nu": "ν", "Xi": "ξ", "Omi": "ο", "Pi": "π", "Rho": "ρ", "Sig": "σ",
        "Tau": "τ", "Ups": "υ", "Phi": "φ", "Chi": "χ", "Psi": "ψ", "Ome": "ω"}
PC_AN_EN_KMS = 977792.2  # 1 pc/an en km/s

def nom(r):
    if r["proper"]:
        return r["proper"]
    if r["bayer"]:
        b = r["bayer"]
        lettre = GREC.get(b[:3], b)
        return f"{lettre}{b[3:]} {r['con']}".strip()
    if r["flam"]:
        return f"{r['flam']} {r['con']}"
    if r["gl"]:
        return r["gl"]
    if r["hip"]:
        return f"HIP {r['hip']}"
    if r["hd"]:
        return f"HD {r['hd']}"
    return f"HYG {r['id']}"

def main(src, dst):
    rows = []
    for r in csv.DictReader(open(src, encoding="utf-8")):
        if r["id"] == "0":
            continue
        d = float(r["dist"])
        if d <= 0 or d >= 100000:
            continue
        m = float(r["mag"])
        if m > 7.0 and d >= 25.0:
            continue
        ci = float(r["ci"]) if r["ci"] else 0.65
        rows.append((float(r["rarad"]), float(r["decrad"]), d, float(r["absmag"]), ci,
                     float(r["vx"]) * PC_AN_EN_KMS, float(r["vy"]) * PC_AN_EN_KMS, float(r["vz"]) * PC_AN_EN_KMS, nom(r)))
    with open(dst, "wb") as f:
        f.write(b"HYG1")
        f.write(struct.pack("<I", len(rows)))
        for row in rows:
            f.write(struct.pack("<8f", *row[:8]))
        f.write("\n".join(row[8] for row in rows).encode("utf-8"))
    print(len(rows), "étoiles")

main(sys.argv[1], sys.argv[2])
