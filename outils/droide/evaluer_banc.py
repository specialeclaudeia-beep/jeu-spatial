#!/usr/bin/env python3
"""Fait répondre un modèle aux demandes du banc (préparées par banc_hel.gd), décodage glouton comme dans le jeu.
Usage : python evaluer_banc.py <modele_hf> <demandes.jsonl> <sorties.jsonl> [ancienne_consigne]
« ancienne_consigne » : remplace la consigne par celle du premier module (pour mesurer l'« avant »)."""
import json, os, sys, time
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

modele_dir, demandes, sortie = sys.argv[1], sys.argv[2], sys.argv[3]
ancienne = len(sys.argv) > 4
torch.set_num_threads(4)
if modele_dir.endswith(".gguf"):    # le fichier du jeu lui-même (poids compressés, relus par transformers)
    d, g = os.path.split(os.path.abspath(modele_dir))
    tok = AutoTokenizer.from_pretrained(d, gguf_file=g)
    m = AutoModelForCausalLM.from_pretrained(d, gguf_file=g, torch_dtype=torch.float32).eval()
else:
    tok = AutoTokenizer.from_pretrained(modele_dir)
    m = AutoModelForCausalLM.from_pretrained(modele_dir, torch_dtype=torch.float32).eval()
import os
deja = sum(1 for _ in open(sortie, encoding="utf-8")) if os.path.exists(sortie) else 0   # reprise après un redémarrage
with open(sortie, "a", encoding="utf-8") as f:
    for i, l in enumerate(open(demandes, encoding="utf-8")):
        if i < deja:
            continue
        e = json.loads(l)
        systeme = e["systeme"]
        if ancienne:
            systeme = "Tu écris des programmes HEL-Lang pour les ordinateurs du vaisseau. Réponds seulement avec le code. Appareils : " \
                + ", ".join(e["appareils"]) + "."
        msgs = [{"role": "system", "content": systeme}, {"role": "user", "content": e["demande"]}]
        texte = tok.apply_chat_template(msgs, tokenize=False, add_generation_prompt=True, enable_thinking=False)
        ids = tok(texte, return_tensors="pt", add_special_tokens=False)
        t0 = time.time()
        with torch.no_grad():
            out = m.generate(**ids, max_new_tokens=int(e.get("max_tokens", 220)), do_sample=False)
        e["sortie"] = tok.decode(out[0][ids["input_ids"].shape[1]:], skip_special_tokens=True).strip()
        e["secondes"] = round(time.time() - t0, 1)
        f.write(json.dumps(e, ensure_ascii=False) + "\n")
        print(e["sorte"], e["secondes"], "s", flush=True)
