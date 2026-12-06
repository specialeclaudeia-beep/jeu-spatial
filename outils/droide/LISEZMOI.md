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

## Version 3 et 4 (nuit du 04 au 05/12/2026) : phrases libres, puis PILOTE AUTOMATIQUE

Demande de Gwenaël : donner à R-7 le vaisseau, tous ses capteurs et le code, et qu'il écrive SEUL, en HEL-Lang,
un pilote automatique (une grosse tâche qui demande de comprendre le vaisseau).

- v3 : `generer_exemples.py` dit les mêmes choses de beaucoup plus de façons (« Dès que…, … », impératifs,
  touches, plusieurs actions sous un même `if`…). Banc `banc_libre.json` (30 demandes tournées librement).
- Moteur : `put power(x) to (N)` était accepté mais IGNORÉ (le propulseur restait à fond). Corrigé dans
  `helios9/engine-cpp/src/commands.cpp` (la valeur, en newtons, règle la poussée) ; extension recompilée.
- Fiche de vol (`OrdinateursBord.fiche_vol` / `texte_fiche`) : poids ; part de la poussée de chaque moteur qui
  pousse vers le haut pour monter TOUT DROIT (forces et couples autour du centre de gravité : chasseur en vol
  vertical = central 0,5828, levage gauche 0,2087, levage droit 0,2085) ; propulseurs qui font tourner
  (gyro1_x monte : nez bas + queue haut…). R-7 la reçoit dans sa consigne avec la liste des capteurs.
  Elle n'a des parts qu'en mode vol vertical (sinon aucun moteur ne pousse vers le haut).
- `banc_vol.gd` : installe un programme sur l'ordinateur de bord du vrai chasseur (physique du jeu, capteurs
  nav1, radar1, gyro1, accel1 posés comme dans l'atelier), vole et juge : stationnaire (±10 m pendant les
  15 dernières s, < 2 m/s, penché < 15°, sans toucher le sol), poser (< 2 m/s au contact), stabiliser (rotation
  finale < 0,01 rad/s, stabilisateur du jeu coupé).
- `lecons_pilote.py` : leçons tenir une altitude, tenir une hauteur au-dessus du sol (radar, et altitude quand
  le radar ne voit rien), se poser doucement, arrêter les rotations, décoller-tenir-se poser, tenir + stabiliser.
  Vaisseaux inventés (noms, poids, parts, capteurs au hasard) pour apprendre à LIRE la fiche, et 30 % de vrai
  chasseur. 2 800 exemples (1 700 de pilotage + 1 100 anciennes leçons à revoir) acceptés par le moteur ;
  67 programmes du chasseur essayés en vol : 67 réussis.
- `banc_pilote.json` : 10 grosses tâches écrites à la main (jamais vues), jugées EN VOL :
  `godot … -s outils/droide/banc_vol.gd -- preparer res://outils/droide/banc_pilote.json demandes.jsonl`,
  `python evaluer_banc.py <modele> demandes.jsonl sorties.jsonl`, puis `… banc_vol.gd -- sorties.jsonl resultats.jsonl`.
- Entraînement : v3 = 500 pas depuis Qwen3-0.6B sur 4 000 exemples (~2 h 30) ; v4 = 160 pas depuis v3 sur
  1 280 leçons (pilotage + anciennes, ~2 h 15, une leçon de pilotage est longue : ~45 s par pas).
- RÉSULTATS (05/12) :
  | banc | v2 | v3 | v4 |
  |---|---|---|---|
  | grosses tâches de pilotage, jugées EN VOL (10) | – | 0 | **10** |
  | phrases libres (30) | 20 | 28 | 29 |
  | ancien banc (24) | 24 | – | 22 |
  ia/r7-hel.gguf v4 : 371 Mo, sha256 26ea4b62de328525ebc4d82aecdf3311b577c645e84f2aaf3940a8c3f9b4eb8d
  (15 morceaux de 24 Mo dans /mnt/project-files/droide/v4/).
- Ce que R-7 écrit (exemple, tenir 250 m) :
  ```
  poids = 83863
  gain = poids / 20
  cible = 250
  start central
  start levage gauche
  start levage droit
  always repeat
      ask nav1_alt
      ask nav1_vv
      voulue = (cible - nav1_alt) / 10
      if voulue > 3
      then voulue = 3
      if voulue < -3
      then voulue = -3
      poussee = poids + (voulue - nav1_vv) * gain
      put power(central) to (poussee * 0.5828)
      put power(levage gauche) to (poussee * 0.2087)
      put power(levage droit) to (poussee * 0.2085)
  ```
- Attention machine : pendant un entraînement, ne rien lancer d'autre de lourd (4 cœurs : un seul cœur pris
  ailleurs et un pas passe de 13 s à 5 min).

## Version 5 (05/12/2026) : R-7 s'adapte à CHAQUE vaisseau de l'atelier

Demande de Gwenaël : « je voudrais que Qwen puisse s'adapter à chaque vaisseau que je crée dans l'atelier ».

Ce qui n'allait pas (mesuré sur 16 vaisseaux construits comme dans l'atelier, `vaisseaux_varies.gd`) :
- les propulseurs d'orientation posés s'appellent « Propulseur d'orientation N » : l'apostrophe ne s'écrit pas en
  HEL-Lang, ils étaient TOUS laissés de côté. Maintenant « Propulseur d orientation N » (`OrdinateursBord.nom_hel`) ;
- un pilote v4 ne fait que porter le poids : sur le chasseur, c'était le stabilisateur du jeu (T) qui le tenait droit.
  Sans lui (T est éteint au départ), ou sur un vaisseau sans propulseurs, il se retourne : un pilote écrit à la
  main ne tenait que 8 vols sur 28.

Ce qui a changé :
- la centrale de navigation mesure aussi l'assiette : `nav1_tangage`, `nav1_roulis` (°, par rapport à l'horizontale
  du lieu ; ils montent quand le gyroscope x / z est positif) ;
- la fiche de vol vaut pour n'importe quel vaisseau : poids d'ICI (gravité du lieu) ; parts de poussée de 1 à N moteurs
  (le moins d'effort pour chacun) ; avec un ou deux moteurs, le couple qui reste est tenu par des propulseurs
  d'orientation (ils ont une part eux aussi) ; « pour se redresser » : ce que chaque moteur (ou propulseur) ajoute
  par °/s² voulu, comme un drone ; et la RAISON quand le vaisseau ne peut pas monter droit (R-7 la dit au lieu
  d'écrire un pilote) ;
- le pilote v5 se redresse lui-même : `rx = 0 - (nav1_tangage + gyro1_x * 2)`, `rz = …`, puis
  `put power(M) to (poussee * part + rx * coef_x + rz * coef_z)` ; sans gyroscope, la rotation vient de l'assiette
  (différence d'un tick à l'autre, lissée). Pilote de référence (`banc_vol.gd`, `programme_reference`) : 24 vols sur 24
  sans aucune aide ;
- leçons : `banc_vol.gd -- exporter 400 vaisseaux.jsonl 5000` (400 vaisseaux variés + le chasseur, avec leur vraie
  fiche), puis `python lecons_vaisseaux.py vaisseaux.jsonl brut.jsonl 1400 11` (un tiers renommés pour apprendre à lire
  les noms), `verifier_exemples.gd` (1 400 / 1 400), 60 essayées en vol : 59 réussies ;
- banc : `banc_vol.gd -- preparer_varies res://outils/droide/banc_pilote.json 16 demandes.jsonl` (vaisseaux 1000 à 1015,
  jamais vus à l'entraînement, stabilisateur du jeu éteint).

## Version 6 (05-06/12/2026) : table de mélange, relecture, fichier moins compressé

Mesure v5 sur des vaisseaux jamais vus : 11 vols sur 21. Ratés : signes des propulseurs inversés, parts inventées,
« ask » oubliés, mauvais capteur. Ce qui a changé :
- la fiche donne une TABLE DE MÉLANGE prête à recopier : pour chaque appareil, sa puissance en HEL-Lang
  (`poussee * part ± rx * coef ± rz * coef`, `OrdinateursBord.melange`) ; R-7 n'a plus de calcul à faire ;
- `DroideHel.completer_ask` : un capteur du vaisseau lu dans la boucle sans son `ask` reçoit son `ask` ;
- `DroideHel.aligner_melange` (06/12) : R-7 se relit contre la fiche. Une ligne `put power` d'un appareil de la table
  qui ne ressemble pas à la fiche (« pz * 6.32 » ou « poussee * 6.32 » au lieu de « rz * 6.32 ») est remise comme
  dans la fiche, seulement si ses variables (poussee, rx, rz) existent dans le programme ;
- leçons `lecons_vaisseaux.py` refaites avec la table (1 500, toutes acceptées par le moteur, 20 / 20 en vol) ;
  entraînement depuis v4, 150 pas, micro-paquets un par un au-delà de 700 mots (sinon la mémoire déborde).

Résultats (banc de 97 tâches : 87 sur 11 vaisseaux jamais vus + 10 sur le chasseur, stabilisateur du jeu éteint) :
- v6 seul : 72 / 87 vaisseaux variés, chasseur 10 / 10 ; v6 + relecture : 79 / 87, chasseur 10 / 10 ;
- ratés restants : « stabilise-nous » dans l'espace (4, ancien style tout-ou-rien), « descends à 100 m » où R-7
  force la descente jusqu'au sol (3), une montée à 1 000 m qui se retourne (1).

Fichier du jeu : en Q4_0 (371 Mo, comme v4), v6 oublie la table et revient aux vieux pilotes tout-ou-rien.
En Q8_0 (`gguf_depuis_base.py … --q8`, 640 Mo) : 24 / 24 réponses identiques au modèle non compressé, 24 / 24 vols
réussis. `evaluer_banc.py` accepte maintenant un fichier .gguf pour vérifier exactement ce que le jeu chargera.
