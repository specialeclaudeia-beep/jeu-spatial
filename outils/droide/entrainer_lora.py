#!/usr/bin/env python3
"""Entraîne Qwen3-0.6B sur les exemples HEL-Lang vérifiés (LoRA, sur processeur, sans frais), puis
fusionne le LoRA dans le modèle (dossier prêt pour la conversion en GGUF par llama.cpp).
Usage : python entrainer_lora.py <modele_hf> <verifies.jsonl> <sortie> [nb_exemples] [pas_max]
La réponse attendue suit exactement le format du modèle en mode « sans réflexion » (enable_thinking=False),
comme NobodyWho l'utilise dans le jeu ; seule la réponse (le programme) compte dans l'erreur.
"""
import json, random, sys, time
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import LoraConfig, get_peft_model, set_peft_model_state_dict, get_peft_model_state_dict
import os

base, donnees, sortie = sys.argv[1], sys.argv[2], sys.argv[3]
nb = int(sys.argv[4]) if len(sys.argv) > 4 else 1000
pas_max = int(sys.argv[5]) if len(sys.argv) > 5 else 10**9
torch.manual_seed(0)
torch.set_num_threads(4)
tok = AutoTokenizer.from_pretrained(base)
modele = AutoModelForCausalLM.from_pretrained(base, torch_dtype=torch.float32)
modele = get_peft_model(modele, LoraConfig(r=16, lora_alpha=32, lora_dropout=0.0, task_type="CAUSAL_LM",
    target_modules=["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"]))

exemples = [json.loads(l) for l in open(donnees, encoding="utf-8")][:nb]
random.Random(1).shuffle(exemples)


def encoder(e):
    messages = [{"role": "system", "content": e["systeme"]}, {"role": "user", "content": e["demande"]}]
    debut = tok.apply_chat_template(messages, tokenize=False, add_generation_prompt=True, enable_thinking=False)
    a = tok(debut, add_special_tokens=False)["input_ids"]
    b = tok(e["reponse"] + "<|im_end|>\n", add_special_tokens=False)["input_ids"]
    return a + b, [-100] * len(a) + b


lots = [encoder(e) for e in exemples]


def _paquets(groupe):
    out, cur = [], []
    for x in groupe:
        if cur and (len(cur) == 2 or max(len(y[0]) for y in cur + [x]) > 700):
            out.append(cur)
            cur = []
        cur.append(x)
    if cur:
        out.append(cur)
    return out
print("exemples", len(lots), "longueur moyenne", sum(len(x[0]) for x in lots) / len(lots))
opt = torch.optim.AdamW([p for p in modele.parameters() if p.requires_grad], lr=2e-4)
TAILLE = 8
nb_pas = min(pas_max, len(lots) // TAILLE)
modele.train()
t0 = time.time()
# reprise : la machine peut redémarrer pendant l'entraînement (plusieurs heures sur processeur) ;
# on garde l'état tous les 5 pas et on repart de là
REPRISE = sortie + ".reprise.pt"
debut = 0
if os.path.exists(REPRISE):
    etat = torch.load(REPRISE, weights_only=False)
    set_peft_model_state_dict(modele, etat["lora"])
    opt.load_state_dict(etat["opt"])
    debut = etat["pas"]
    print("reprise au pas", debut, flush=True)
for pas in range(debut, nb_pas):
    groupe = lots[pas * TAILLE:(pas + 1) * TAILLE]
    for g in opt.param_groups:   # montée puis descente douce du pas d'apprentissage
        g["lr"] = 2e-4 * min(1.0, (pas + 1) / 10) * (1.0 - 0.9 * pas / max(nb_pas, 1))
    # paquets de 2 (la mémoire : 8 longs programmes d'un coup dépassent 12 Go) ; même résultat qu'un lot de 8
    nb_rep = sum(sum(1 for v in x[1] if v != -100) for x in groupe)
    perte_tot = 0.0
    # 05/12 : un par un quand c'est long (une leçon v5 fait jusqu'à 1 500 mots : deux à la fois dépassaient 14 Go)
    for i, petit in enumerate(_paquets(groupe)):
        lmax = max(len(x[0]) for x in petit)
        ids = torch.tensor([x[0] + [tok.pad_token_id] * (lmax - len(x[0])) for x in petit])
        lab = torch.tensor([x[1] + [-100] * (lmax - len(x[1])) for x in petit])
        att = torch.tensor([[1] * len(x[0]) + [0] * (lmax - len(x[0])) for x in petit])
        n = sum(sum(1 for v in x[1] if v != -100) for x in petit)
        perte = modele(input_ids=ids, attention_mask=att, labels=lab).loss * n / nb_rep
        perte.backward()
        perte_tot += perte.item()
        del perte
    opt.step()
    opt.zero_grad()
    print(f"pas {pas + 1}/{nb_pas}  erreur {perte_tot:.4f}  {time.time() - t0:.0f} s", flush=True)
    if (pas + 1) % 5 == 0:
        torch.save({"lora": get_peft_model_state_dict(modele), "opt": opt.state_dict(), "pas": pas + 1}, REPRISE + ".tmp")
        os.replace(REPRISE + ".tmp", REPRISE)
fusion = modele.merge_and_unload()
fusion.save_pretrained(sortie, safe_serialization=True)
tok.save_pretrained(sortie)
print("modèle fusionné écrit dans", sortie)
