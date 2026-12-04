#!/usr/bin/env python3
"""Mesure le modèle entraîné : il écrit le programme pour des demandes qu'il n'a JAMAIS vues
(les derniers exemples du fichier, plus quelques demandes écrites à la main). Décodage glouton,
comme dans le jeu. Usage : python evaluer.py <modele> <verifies.jsonl> <sortie.jsonl> [nb_tenus_a_part]
"""
import json, sys, time
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

modele_dir, donnees, sortie = sys.argv[1], sys.argv[2], sys.argv[3]
n_test = int(sys.argv[4]) if len(sys.argv) > 4 else 50
torch.set_num_threads(4)
tok = AutoTokenizer.from_pretrained(modele_dir)
m = AutoModelForCausalLM.from_pretrained(modele_dir, torch_dtype=torch.float32).eval()
tests = [json.loads(l) for l in open(donnees, encoding="utf-8")][-n_test:]
APPS = ["haut gauche", "haut droit", "central", "nez bas", "nez haut", "queue haut", "queue bas", "levage gauche", "levage droit"]
SYS = "Tu écris des programmes HEL-Lang pour les ordinateurs du vaisseau. Réponds seulement avec le code. Appareils : " + ", ".join(APPS) + "."
for d in ["Écris un programme qui allume central pendant 10 secondes.",
          "Écris un programme qui envoie la pression sur le réseau toutes les 2 secondes.",
          "Crée un programme qui coupe central si la température dépasse 700.",
          "Écris un programme qui allume nez bas tant que la touche f est appuyée.",
          "Fais un programme qui allume central 5 fois pendant 2 secondes.",
          "Écris un programme qui envoie une alerte si l'oxygène descend sous 20.",
          "Écris un programme qui règle la puissance de central avec le joystick.",
          "Écris un programme qui allume levage gauche et levage droit pendant 4 secondes."]:
    tests.append({"demande": d, "programme": None, "appareils": APPS, "systeme": SYS})
justes = 0
with open(sortie, "w", encoding="utf-8") as f:
    for e in tests:
        msgs = [{"role": "system", "content": e["systeme"]}, {"role": "user", "content": e["demande"]}]
        texte = tok.apply_chat_template(msgs, tokenize=False, add_generation_prompt=True, enable_thinking=False)
        ids = tok(texte, return_tensors="pt", add_special_tokens=False)
        t0 = time.time()
        with torch.no_grad():
            out = m.generate(**ids, max_new_tokens=120, do_sample=False)
        code = tok.decode(out[0][ids["input_ids"].shape[1]:], skip_special_tokens=True).strip()
        ok = e["programme"] is not None and code == e["programme"]
        justes += ok
        e2 = dict(e, ecrit=code, identique=ok, secondes=round(time.time() - t0, 1))
        f.write(json.dumps(e2, ensure_ascii=False) + "\n")
        if e["programme"] is None:
            print("###", e["demande"], "\n" + code + "\n")
print(f"Identiques à la réponse attendue : {justes} / {n_test}")
