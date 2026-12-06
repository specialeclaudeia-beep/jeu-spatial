#!/usr/bin/env python3
"""Fabrique le fichier GGUF du modèle entraîné en reprenant TOUT du GGUF d'origine (réglages, mots,
modèle de conversation) ; seuls les nombres des poids changent (ceux du modèle fusionné après
l'entraînement). La bibliothèque gguf ne sait pas compresser en Q4_K / Q6_K : on prend le format le plus
proche qu'elle sait faire (Q4_K → Q4_0, Q6_K → Q8_0, F32 inchangé).
Usage : python gguf_depuis_base.py <base.gguf> <modele_fusionne_hf> <sortie.gguf> [--q8]
--q8 (06/12, module v6) : tout en Q8_0. En Q4_0, le module v6 perdait sa leçon la plus fine (recopier la
table de mélange de la fiche) et revenait aux vieux pilotes « tout ou rien » ; Q8_0 garde le comportement.
"""
import re, sys
import numpy as np
import gguf
from gguf import quants
from safetensors.numpy import load_file

base, hf, sortie = sys.argv[1:4]
TOUT_Q8 = "--q8" in sys.argv[4:]
lecteur = gguf.GGUFReader(base)
poids = load_file(hf + "/model.safetensors")
NOMS = {"self_attn.q_proj": "attn_q", "self_attn.k_proj": "attn_k", "self_attn.v_proj": "attn_v",
        "self_attn.o_proj": "attn_output", "self_attn.q_norm": "attn_q_norm", "self_attn.k_norm": "attn_k_norm",
        "input_layernorm": "attn_norm", "post_attention_layernorm": "ffn_norm",
        "mlp.gate_proj": "ffn_gate", "mlp.up_proj": "ffn_up", "mlp.down_proj": "ffn_down"}


def nom_gguf(n):
    if n == "model.embed_tokens.weight":
        return "token_embd.weight"
    if n == "model.norm.weight":
        return "output_norm.weight"
    m = re.match(r"model\.layers\.(\d+)\.(.+)\.weight$", n)
    return f"blk.{m.group(1)}.{NOMS[m.group(2)]}.weight"


nouveaux = {nom_gguf(n): w.astype(np.float32) for n, w in poids.items() if n != "lm_head.weight"}
# Qwen3-0.6B : la sortie réutilise les poids d'entrée (poids liés). Le GGUF d'origine en gardait une 2e copie
# (output.weight, 165 Mo) : on ne la remet pas, llama.cpp reprend alors token_embd (même résultat, fichier < 400 Mo).
SANS = {"output.weight"}
ecrivain = gguf.GGUFWriter(sortie, arch=lecteur.fields["general.architecture"].contents())
for champ in lecteur.fields.values():
    if champ.name == gguf.Keys.General.ARCHITECTURE or champ.name.startswith("GGUF."):
        continue
    t = champ.types[0]
    sous = champ.types[-1] if t == gguf.GGUFValueType.ARRAY else None
    valeur = champ.contents()
    if champ.name == "general.name":
        valeur = "R-7 HEL-Lang (Qwen3-0.6B entraîné)"
    ecrivain.add_key_value(champ.name, valeur, t, sub_type=sous)
manquants = set(t.name for t in lecteur.tensors) - set(nouveaux) - SANS
assert not manquants, manquants
for t in lecteur.tensors:
    if t.name in SANS:
        continue
    w = nouveaux[t.name]
    attendu = tuple(int(x) for x in reversed(t.shape))
    assert w.shape == attendu, (t.name, w.shape, attendu)
    Q = gguf.GGMLQuantizationType
    if t.tensor_type == Q.F32:
        ecrivain.add_tensor(t.name, w)
    else:
        q = Q.Q8_0 if TOUT_Q8 else {Q.Q4_K: Q.Q4_0, Q.Q6_K: Q.Q8_0}.get(t.tensor_type, Q.Q8_0)
        ecrivain.add_tensor(t.name, quants.quantize(w, q), raw_dtype=q)
ecrivain.write_header_to_file()
ecrivain.write_kv_data_to_file()
ecrivain.write_tensors_to_file()
ecrivain.close()
print("écrit :", sortie)
