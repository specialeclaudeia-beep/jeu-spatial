# Entraîner R-7 sur HEL-Lang (04/12/2026)

Le droïde R-7 (Qwen3-0.6B) apprend à écrire des programmes HEL-Lang. Tout se fait dans le cloud, sur
processeur, sans frais. Le fichier obtenu, `ia/r7-hel.gguf` (371 Mo), n'est pas dans le dépôt (trop gros).

1. `python3 outils/droide/generer_exemples.py brut.jsonl 1500` : 1 500 demandes en français et leur programme
   (16 sortes : allumer pendant n s, répéter, envoyer un capteur, seuils, touches, joystick, attendre…),
   avec les vrais noms des propulseurs du vaisseau ou des noms d'exemple.
2. `godot --headless --path . -s outils/droide/verifier_exemples.gd -- brut.jsonl verifies.jsonl` : le VRAI
   moteur HEL-Lang (Helios9.check) garde seulement les programmes justes (04/12 : 1 500 sur 1 500) et ajoute
   la consigne courte du droïde (`DroideHel.consigne_courte`).
3. `python entrainer_lora.py <Qwen/Qwen3-0.6B> verifies.jsonl <sortie> 1450` : LoRA (rang 16) sur les 1 450
   premiers, 181 pas de 8, ~30 min sur 4 cœurs, puis fusion dans le modèle.
4. `python evaluer.py <sortie> verifies.jsonl eval.jsonl 50` : les 50 derniers (jamais vus) + 8 demandes écrites
   à la main. 04/12 : 50 / 50 identiques.
5. `python gguf_depuis_base.py ia/Qwen_Qwen3-0.6B-Q4_K_M.gguf <sortie> ia/r7-hel.gguf` : GGUF fait à partir du
   GGUF d'origine (mêmes réglages, mêmes mots ; Q4_0 / Q8_0 ; la 2e copie des poids d'entrée n'est pas remise).

Dans le jeu (scripts/droide.gd) : si `ia/r7-hel.gguf` existe, c'est lui qui écrit les programmes (chargé au
premier programme demandé) ; sinon le modèle de base, avec une longue consigne. Mesure 04/12 sur 11 demandes
écrites à la main : 9 justes (avant : 3 sur 7), environ 1 s par programme dans le cloud.
Ratés connus : « 5 fois » oublie de mettre le stop dans la boucle ; « une alerte » envoie `alert` au lieu d'un texte.
Pour faire mieux : ajouter des sortes de demandes dans generer_exemples.py et recommencer.
Paquets Python : torch (CPU), transformers, peft, safetensors, gguf.

## Version 2 (04/12/2026, soir) : écrire, EXPLIQUER et CORRIGER

1. `generer_exemples.py v2.jsonl 3600` : trois sortes de leçons. Écrire (60 %) : programmes faits de blocs
   enchaînés (« …, puis … ») ou réunis dans une boucle, donc aussi des programmes longs (jusqu'à 18 lignes) ;
   messages (receive, `if message = "GO"`, reply), alertes d'un autre ordinateur, `send … to 166.016.80x`,
   approb / confirm / else, variables, while, commandes personnalisées, if / else if / else, check / dif.
   Expliquer (25 %) : programme → phrase en français (durées en secondes et en ticks). Corriger (15 %) :
   programme abîmé (parenthèse oubliée, `always repeat (n)`, nom d'appareil mal écrit, `si`, guillemet) → programme juste.
2. `verifier_exemples.gd` : le moteur accepte chaque programme juste, et pour « corriger » il doit VRAIMENT
   refuser la version abîmée ; son vrai message d'erreur est mis dans la demande (3 598 gardés sur 3 600).
3. `entrainer_lora.py … 3598` : 449 pas, ~2 h sur 4 cœurs (paquets de 2 pour tenir en mémoire, reprise
   automatique tous les 20 pas si la machine redémarre).
4. Banc de mesure : `banc_hel.json` (24 demandes écrites à la main, jamais vues : écrire 12, expliquer 6,
   corriger 6), `godot … -s outils/droide/banc_hel.gd -- preparer banc_hel.json demandes.jsonl`, puis
   `python evaluer_banc.py <modele> demandes.jsonl sorties.jsonl`, puis `… banc_hel.gd -- noter demandes.jsonl sorties.jsonl`.
   Résultat : AVANT (module v1) 4 / 24 (écrire 2, expliquer 0, corriger 2) ; APRÈS (v2) 24 / 24.
   Attention : ces demandes ressemblent aux phrases d'entraînement. Sur 7 demandes tournées autrement, 4 justes :
   ratés « coupe haut gauche ET haut droit si… » (le 2e stop sort du si), « quand on appuie sur g » (syntaxe
   inventée, refusée par le moteur), « allume nez haut puis nez bas 3 fois » (oublie nez bas).
   ia/r7-hel.gguf v2 : 371 Mo, sha256 f2daff466f168ad10479741fbc2f6fe080848d0e2847a27da10b4f4239576db6.
