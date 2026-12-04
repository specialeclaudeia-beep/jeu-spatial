# HELIOS-9 : le langage des ordinateurs du vaisseau

HELIOS-9 est le projet que Gwenaël a fait avec Arena IA (zip « starship-ide », 29/11/2026) : le
langage **HEL-Lang** (les programmes des ordinateurs du vaisseau), un moteur en **C++** qui le lit et
l'exécute, et un éditeur web qui sert de **modèle** (disposition, couleurs). Le dossier a été copié
ici tel quel le 29/11 (étape A), puis corrigé.

Godot n'importe pas ce dossier (fichier `.gdignore`). Depuis l'étape E, le moteur C++ (`engine-cpp/src/`)
est compilé dans l'extension C++ « lumiere » du jeu, et le jeu fait tourner les programmes (touche F6).
Depuis l'étape F, l'éditeur est un écran Godot à part, comme l'atelier (bouton HELIOS-9 de l'accueil, ou
F7 en vol), avec la disposition et les couleurs de l'éditeur web d'Arena.
L'étape G a mesuré le moteur (1, 10, 50, 100 ordinateurs) et rendu le pire cas 5 fois moins cher : le
programme A à G est fini.

## Les règles (Gwenaël, 29/11)
- **Le moteur C++ (`engine-cpp/`) est la seule source de vérité** du langage. `js/lang/hel.js` est
  l'ancien moteur JS du modèle web : il suit le C++ tant qu'il existe, il ne fait plus foi.
- Le site web n'est plus développé, plus de travail WASM. Le module WASM commis (`js/bridge/wasm/`)
  date du 28/11 : il ne connaît pas les noms composés, et la page le dit dans son terminal.
- Aucun repli silencieux : si la page tourne avec l'ancien moteur JS, elle l'écrit dans le terminal.
- Les règles du langage sont dans Notion (« Langage électrique programmable — commandes et règles
  validées ») : Notion fait foi sur le code. Rien n'est inventé quand une règle n'est pas tranchée.

## Ce que l'étape A a changé (29/11)
- **Noms d'appareils composés** : `start engine 2`, `stop thruster left`, `x% power engine 2 (x')`,
  `put power (roue arrière gauche) to (50)`. Un nom = des mots de lettres (accents compris), chiffres et
  `_`, séparés par des espaces ; le premier mot commence par une lettre. Le nom est gardé exactement
  comme il est écrit (il doit être celui donné dans l'atelier). Même règle en C++ (`isDeviceName`,
  `engine-cpp/src/parser.cpp`) et en JS (`isDeviceName`, `js/lang/hel.js`), et dans la coloration.
- **STOP** arrête tout : plus aucune ligne ni aucun événement n'est envoyé après l'arrêt (avant, les
  événements partaient quand même).
- `npm test` marche de nouveau (Node 22 refusait `node --test test/`).
- Version du moteur C++ à l'étape A : `hel-engine 0.10.0-cpp`.

## Ce que l'étape B a changé (29/11)
- **Une seule table des commandes**, en C++ : `engine-cpp/src/commands.cpp`. Chaque commande y est
  décrite une fois, sur une ligne : sa forme, ses vérifications, son action, son aide (forme, phrase,
  exemple) et les mots à colorier. Le moteur, la vérification et bientôt l'éditeur Godot la lisent.
  **Ajouter une commande = ajouter une ligne** dans cette table (mode d'emploi en tête du fichier).
  La liste lisible de toutes les commandes est dans `docs/COMMANDES.md`, fabriquée depuis la table.
- **La vérification des programmes est faite en C++** (`engine-cpp/src/analyzer.cpp`), avec les
  mêmes messages que l'ancien éditeur web. Avant, elle n'existait qu'en JavaScript et le C++
  sautait en silence les lignes mal écrites. Maintenant, **une ligne mal écrite donne toujours une
  erreur avec son numéro**, et un programme qui a une erreur ne tourne pas du tout.
- **`engine = start (state)`** (exemple de la page Notion, § 4) marche : l'appareil est allumé si
  l'état vaut `on`, éteint s'il vaut `off`. Une autre valeur est une erreur.
- **`ask start`** (exemple de la page Notion, § 6) donne une erreur claire : ce n'est pas défini.
- **`unwait` seul** annule l'attente en cours (`unwait "2"` garde son sens).
- `on`, `off`, `true`, `false` ne sont plus signalés comme des « variables inconnues ».
- Version du moteur C++ : `hel-engine 0.11.0-cpp`.

Les quelques différences voulues avec l'ancienne vérification JS sont listées et testées dans
`test/verification-parite.test.mjs` (partie « écarts voulus »).

## Ce que l'étape C a changé (29/11)
- **Les programmes tournent vraiment, tick après tick** (60 ticks = 1 seconde de jeu). Avant, le
  moteur faisait tout « d'un coup » : `always repeat` ne faisait que 3 tours, et une attente était
  coupée à 5000 ticks. Maintenant `always repeat` tourne sans fin, `wait` attend vraiment, et le
  programme reprend au tick suivant exactement là où il s'était arrêté.
- **Un chef d'orchestre** fait avancer tous les ordinateurs du vaisseau ensemble, chacun avec ses
  propres variables. Le jeu pourra : créer un ordinateur avec son programme, le lancer, lui donner le
  joystick, les sondes et les touches à chaque tick, le mettre en pause, le reprendre, l'arrêter,
  l'enlever. Un programme qui a une erreur est refusé avant de tourner.
- **En vrai (dans le jeu), rien n'est inventé** : une sonde ou une puissance nominale que le jeu ne
  donne pas provoque une erreur claire. Les valeurs simulées (sondes qui bougent, 2000 W par défaut,
  confirmation automatique) n'existent **qu'en TEST**.
- **Le bouton TEST** utilise le même moteur, en mode TEST, pendant 10 secondes de jeu (600 ticks), puis
  dit « TEST arrêté après 600 ticks… le programme tournait encore ». Il est séparé des programmes installés.
- Un ordinateur ne peut pas bloquer le jeu : au plus 1000 instructions par tick, la suite au tick suivant.
- Le moteur n'utilise plus d'« exceptions » C++ (Godot les coupe par défaut) : c'est vérifié à chaque test.
- Corrigé au passage : `abs ()` (sans valeur) faisait planter l'ancien moteur ; c'est maintenant une erreur.
- Première mesure (dans le cloud) : 100 ordinateurs avec un programme normal prennent 0,17 ms par tick
  (un tick dure 16,7 ms). Le pire cas (100 ordinateurs qui calculent sans jamais attendre) prend 27 ms :
  à regarder à l'étape G (mesures), sur le PC aussi.
- Version du moteur C++ à l'étape C : `hel-engine 0.12.0-cpp`.

## Ce que l'étape D a changé (29/11)
- **Les appareils viennent du jeu.** Dans le jeu, un ordinateur ne connaît QUE les appareils que le jeu
  lui donne (leur nom dans l'atelier, et leur puissance nominale = poussée maximale en newtons). Un
  appareil qui n'est pas dans cette liste est une **erreur de vérification**, avec la liste des bons noms
  (`start`, `stop`, `= start (…)`, `put`, `x% power`, `y% power`). La liste d'exemple d'Arena (engine,
  cooler, alarm…) ne sert plus qu'au TEST de démonstration, quand aucun jeu ne donne de liste.
- **Les ordinateurs se parlent vraiment.** Un `send`, `alert`, `respond`, `reply` ou `approb` part sur le
  réseau et arrive chez l'ordinateur visé (même adresse), ou chez tous pour une diffusion. Il est lu au
  tick suivant (1/60 s plus tard). `receive`, `receive only wtd (…)`, `wait (alert from …)` et
  `if alert from …` voient maintenant les vrais messages.
- **`confirm` attend une vraie réponse** de l'ordinateur à qui l'`approb` a été envoyé (par exemple son
  `reply "DONE"`, comme dans l'exemple de la page). Rien n'est confirmé tout seul. Sans réponse,
  `confirm (150)` s'arrête après 150 ticks et le `else` s'exécute.
- **Ordinateur injoignable** (adresse inconnue, hors ligne, programme arrêté) : le PC qui envoie affiche
  « Error at line N: Ordinateur … injoignable — message … non remis », comme dit la page (§ 12), et son
  programme continue.
- **Des lignes indentées sous `confirm`** étaient sautées sans rien dire. C'est maintenant une erreur
  claire : la page dit que la suite s'écrit après `confirm`, et seul un `else` est prévu.
- **UPLOAD en C++.** Le jeu décrit ses machines (nom, adresse, appareils). UPLOAD installe un programme
  avec un **numéro de version** (+1 à chaque fois) et le lance : local = sur sa machine ; partagé = sur
  les machines qui le font déjà tourner (ou toutes la première fois). Une machine hors ligne garde son
  ancienne version. Un programme qui a une erreur sur une des machines n'est installé nulle part
  (l'ancien continue de tourner). C'est la façon de faire de l'outil UPLOAD de la page d'Arena, sans ses
  faux délais ni sa fausse « vérification SHA-256 ».
- **Le TEST dit ce qui est simulé** : une sonde simulée s'écrit « … (simulée) », une puissance nominale
  prise par défaut (2000) est annoncée une fois, une confirmation simulée l'est aussi. Un TEST ne parle
  jamais aux vrais ordinateurs.
- Mesure (dans le cloud) : 100 ordinateurs qui envoient chacun un message à tout le réseau à chaque tick
  prennent 0,82 ms par tick en moyenne (4,2 ms au pire) ; avec un programme normal, 0,14 ms.
- Version du moteur C++ : `hel-engine 0.13.0-cpp`.

## Ce que l'étape E a changé (29/11) : les programmes tournent dans le jeu
- **Le moteur est dans le jeu**, dans la même partie C++ que la lumière et le son (extension « lumiere »,
  pas de deuxième extension). Côté Godot, c'est la classe `Helios9` ; le jeu s'en sert dans
  `scripts/helios9/ordinateurs_bord.gd`.
- **Le vaisseau a un ordinateur**, l'« ordinateur de bord » (adresse 166.016.900). Ses appareils sont
  les 29 propulseurs du vaisseau, sous leur nom de l'atelier (« nez bas », « haut gauche »,
  « central »…), avec leur poussée maximale en newtons comme puissance nominale.
- **Touche F6** : installe (UPLOAD) et lance tous les programmes `.program` du dossier des programmes ;
  F6 à nouveau = STOP. Au premier F6, le dossier reçoit le programme d'exemple `tangage.program` et le
  fichier `appareils.txt` (la liste exacte des noms, refaite à chaque F6). Sur le PC, le dossier est
  `%APPDATA%\Godot\app_userdata\Jeu spatial\helios9\programmes`.
- **Le programme commande pour de vrai** : 60 ticks par seconde de jeu, le stick gauche est son
  joystick (`ask x`, `ask y`), les touches tenues sont ses touches (`while "c" pressed`). Après chaque
  tick, un propulseur allumé pousse à sa puissance (`x% power`, `y% power`), un propulseur éteint ne
  pousse pas. Aucune compensation automatique : un propulseur nommé dans un programme n'est plus touché
  par le calcul automatique des poussées, jusqu'au STOP.
- **Dans un petit cadre à droite de l'écran** : l'état du programme, le stick, les propulseurs commandés et leur
  poussée, et les dernières lignes écrites par le programme (`show`, erreurs).
- **Le programme d'exemple** (`tangage.program`) lève ou baisse le nez avec les 4 petits propulseurs du
  tangage, à la puissance du stick (stick à moitié = la moitié de la poussée).
- Nouveau dans le moteur : la liste des appareils qu'un programme commande (`program_devices`).
  Version du moteur C++ : `hel-engine 0.14.0-cpp`.
- Mesure (dans le cloud) : en marche, l'ordinateur de bord coûte environ 0,02 ms par image à x100
  (50 ticks) ; une seule fois au F6, le calcul des poussées refait sa répartition (environ 7 ms).

## Ce que l'étape F a changé (29/11) : l'écran HELIOS-9 dans Godot
- **Un écran à part, comme l'atelier** (`scenes/helios9.tscn`, `scripts/helios9/ecran_helios9.gd`), avec la
  MÊME disposition et les MÊMES couleurs que l'éditeur web d'Arena (`css/`, `index.html`) : barre du haut
  (HELIOS-9, TEST · UPLOAD · RUN · STOP · ADD NEW FILE, liaison, heure, FERMER), colonne de gauche
  (l'ordinateur choisi, ses composants, les commandes HEL-Lang, les fichiers), au centre les onglets,
  l'éditeur (numéros de ligne, coloration) et le terminal, en bas la barre d'état. Les couleurs ont le nom de
  leur variable CSS d'Arena (`scripts/helios9/style_helios9.gd`), les icônes sont les dessins SVG d'Arena.
- **Deux façons de l'ouvrir** :
  - **À l'accueil, bouton « HELIOS-9 · PROGRAMMES »** : le vaisseau choisi est au hangar, son ordinateur de
    bord est hors ligne. On écrit et on essaie (TEST) ; UPLOAD est refusé par le moteur (« hors ligne »).
  - **En vol, touche F7** (réglable avec F2) : l'écran se pose par-dessus le vol, qui est figé pendant qu'on
    écrit (comme l'écran des commandes F2 ; l'image 3D n'est plus calculée). UPLOAD, RUN et STOP agissent sur
    le VRAI ordinateur de bord, le même que F6. Échap ou F7 : retour au vol.
- **L'éditeur** : la coloration lit ses mots dans la table des commandes du moteur C++ (`commands_json`) et
  les noms d'appareils dans le vaisseau ; « nez bas » est coloré d'un seul bloc. Pendant qu'on écrit, le
  moteur C++ vérifie le programme (0,35 s après la dernière touche) : la ligne fausse est en rouge, son
  numéro aussi, et le message est dans la barre d'état (et en infobulle). Ctrl+S enregistre, Ctrl+Entrée
  lance le TEST, Ctrl+/ commente. Un clic sur une commande de la colonne de gauche insère son exemple ; un
  clic sur un composant écrit son nom.
- **TEST** : un moteur à part (jamais le vrai ordinateur), les appareils de l'ordinateur de bord, en temps
  réel (60 ticks par seconde), 600 ticks au plus (la durée du TEST du moteur, 10 s). Le stick gauche de la
  manette est son joystick. Les lignes qui se répètent d'un tick à l'autre sont regroupées
  (« … même chose au tick suivant, ×N »). Mêmes phrases que le TEST d'Arena.
- **UPLOAD** installe la version de l'éditeur (enregistrée d'abord) : version +1, elle démarre au retour au
  vol. **RUN** relance depuis le début la version déjà installée. **STOP** arrête le TEST, ou le programme
  installé du fichier ouvert (ses propulseurs reviennent au calcul automatique).
- **Le terminal** montre tout ce que les programmes écrivent, y compris les lignes « machine » et grises que
  le petit cadre du jeu cache (point 43) ; en rouvrant l'écran, les dernières lignes écrites en vol.
- **L'explorateur** : créer (ADD NEW FILE), ouvrir, renommer, supprimer les `.program` du dossier des
  programmes ; un badge `v2` dit la version installée. Les onglets ouverts reviennent quand on rouvre
  l'écran (pendant la même partie).
- **Correctif de l'étape E** : STOP ne rendait pas les propulseurs d'un programme déjà FINI (comme
  « start nez bas » seul) : le moteur n'arrête que ce qui tourne. Le jeu les rend maintenant dans tous les cas
  (c'est ce que dit le point 37).
- Aucun changement dans le moteur C++ (toujours `hel-engine 0.14.0-cpp`).
- Tests : `scenes/tests_helios9.tscn` (36 tests : l'écran, la coloration, l'ordinateur de bord, l'accueil et
  F7 dans le vrai jeu). Captures : `outils/captures_helios9_etapeF.gd`.

## Ce que l'étape G a changé (29/11) : les mesures
- **Mesuré** avec 1, 10, 50 et 100 ordinateurs et cinq programmes (`scripts/helios9/mesures/` : normal,
  l'exemple « tangage », attente, réseau, saturé = un calcul sans fin qui prend tout son budget). Dans le cloud,
  avec 100 ordinateurs, un tick prend 0,02 ms (attente), 0,12 ms (normal), 0,23 ms (tangage), 1,25 ms (réseau)
  et 5,3 ms (saturé, le pire cas) ; un tick dure 16,7 ms. Avant l'étape G, le pire cas prenait 25,6 ms.
- **Ce qui a été changé** : le jeu coupe les « événements » du moteur (attentes, tours de boucle…) qu'il ne lit
  jamais : ils ne sont plus fabriqués (c'était les deux tiers du pire cas). Les calculs simples (nombres,
  variables, comparaisons, `+ − × ÷ %`) vont plus vite. L'écran HELIOS-9 garde les événements pour son TEST
  mais ne fait convertir que le bilan (« done »), le seul qu'il lit : 0,07 ms par image au lieu de 0,16.
- **Mêmes résultats** : 299 programmes d'essai lancés de 4 façons (1 196 sorties) donnent exactement la même
  chose qu'avec le moteur d'avant. Rien de nouveau n'est simulé ni inventé.
- **Dans le jeu** (l'ordinateur de bord sur le vrai vaisseau, temps d'une image) : 0,05 ms au temps normal avec
  « tangage », 2,7 ms au temps x100 (100 ticks par image) ; un programme saturé : 0,06 ms et 6,1 ms.
- **Mesurer sur le PC** : ouvrir `scenes/mesure_helios9.tscn` dans Godot puis F6, ou
  `Godot_v4.7.2-stable_win64_console.exe --path "…\jeu spacial" -- --mesure-helios9 --quitter`. Le tableau
  s'affiche et va dans `%APPDATA%\Godot\app_userdata\Jeu spatial\helios9\mesures-pc.md` (environ 30 s).
- **Dans le cloud** : `engine-cpp/build/hel mesure` (options `--ordinateurs 1,10,50,100`, `--ticks 300`,
  `--repetitions 3`, `--evenements`, `--seulement sature`, `--markdown fichier.md`) ; `make -C engine-cpp mesure`.
- Version du moteur C++ : `hel-engine 0.16.0-cpp` (écrite une seule fois, dans `engine-cpp/src/version.hpp`).
- Tests : `tests/test_mesures.cpp` (60) dans le moteur ; 8 de plus dans `scenes/tests_helios9.tscn` (44).
  Captures : `outils/captures_helios9_etapeG.gd`.

## Lancer les tests
Dans ce dossier :

    npm test              # tests JS (217, dont la comparaison C++ / JS de la vérification)
    npm run test:cpp      # tests du moteur C++ : 126 (Arena) + 101 (A) + 611 (B) + 98 (C) + 234 (D) + 42 (E) + 60 (G)
    npm run test:tout     # les deux

Vérifier un programme sans l'exécuter : `engine-cpp/build/hel check mon.program`.
Faire tourner plusieurs programmes ensemble : `engine-cpp/build/hel orchestre a.program b.program --test`.
Les faire se parler pour de vrai : `engine-cpp/build/hel orchestre a.program b.program --ip 166.016.001,166.016.002 --appareils engine`.
Vérifier avec la liste d'appareils du jeu : `engine-cpp/build/hel check mon.program --appareils "engine 2;haut gauche"`.
Voir toutes les commandes avec leur aide : `engine-cpp/build/hel commandes`.
Mesurer le temps d'un tick avec 1, 10, 50 et 100 ordinateurs : `engine-cpp/build/hel mesure`.

Le moteur C++ seul : `cd engine-cpp && make test`. Le modèle web : `npm start`, puis
http://localhost:8080 (il faut un serveur, pas un double-clic sur `index.html`).

## Points pas encore tranchés (à décider par Gwenaël, rien n'a été inventé)
1. **Lire un appareil au nom composé dans un calcul** : `if engine 2 = on` ou `engine 2 = on` (comme
   `engine = on`). Ce n'est pas défini ; aujourd'hui ce n'est pas compris (ligne refusée).
2. **`ask` sur une sonde au nom composé** (`ask capteur 2`) : la lecture est acceptée, mais la valeur ne
   peut pas encore servir dans un calcul (même raison qu'au point 1).
3. **Un appareil qui s'appellerait « repeat »** : `stop repeat` reste l'arrêt de la boucle.
4. **Noms avec apostrophe ou tiret** (« train d'atterrissage », « moteur-2 ») : refusés, car
   l'apostrophe sert déjà à `x'`.
5. **Majuscules et doubles espaces** : le nom est comparé exactement (`Engine 2` n'est pas `engine 2`),
   comme dit la page Notion (« correspondre exactement »).
6. **`engine 2 = start (on)`** (nom composé à gauche de `= start`) est accepté, parce que c'est une
   commande d'appareil ; mais `engine 2 = on` (point 1) reste non défini.
7. **L'état de `start (…)`** : seulement `on` ou `off`, écrit exactement ainsi (pas `1`, `true`, `ON`).
8. **`ask start`** : refusé avec le message « n'est pas défini ». Si Gwenaël veut lui donner un sens
   (par exemple « demander si l'appareil est allumé »), il suffira d'ajouter une ligne à la table.
9. **Les textes d'aide** de la table ont été écrits par Claude à partir de la page Notion : Gwenaël
   peut les réécrire à son goût.

Ajoutés à l'étape C (le moteur tourne en continu ; ce que Claude a choisi quand Notion ne le dit pas) :

10. **Vitesse d'`always repeat`** : au plus un tour par tick (60 par seconde). Avec `frequency (n)` :
    un tour tous les n ticks. Si un tour dure plus longtemps (un `wait` dedans), le suivant commence
    dès la fin du tour, sans rattraper les tours manqués.
11. **`repeat (n)` et `while`** : le tour suivant commence tout de suite (dans le même tick).
    **`while "c" pressed`** : un tour par tick, tant que la touche est tenue.
12. **`send … frequency (n)`** — TRANCHÉ par Gwenaël le 02/12 : ce n'est pas une attente. Le message part
    tout de suite, puis il est renvoyé tous les n ticks pendant que le programme continue. Il s'arrête quand
    la boucle (ou la commande) qui contient la ligne se termine (fin, break, erreur) ; au niveau principal,
    il continue jusqu'au STOP. Une ligne relue dans une boucle ne lance pas un deuxième envoi.
13. **`wait (n)`** dure au moins 1 tick, sans limite haute. **`wait (t)` avec une variable** est lu comme
    une condition (« attendre que t soit vrai »), pas comme une durée : seule une durée écrite en
    chiffres, comme `wait (120)`, est une durée.
14. **Une boucle en pause** (`pause`) : ses tours sont sautés en gardant sa cadence (au moins un tick
    par tour) ; pour `repeat (n)`, un tour sauté compte dans les n tours.
15. **Une erreur pendant que le programme tourne** : dans une commande personnalisée, la commande
    s'arrête et le programme continue après l'appel ; ailleurs, le programme s'arrête.
16. **Dans le jeu, une sonde ou une puissance nominale absente** donne une erreur (rien n'est inventé),
    et `confirm` attend une vraie réponse : il n'y a pas de confirmation automatique (le réseau entre
    ordinateurs vient à l'étape D).
17. **Le budget** : 1000 instructions au plus par tick et par ordinateur (mesuré à l'étape G : voir le point 51).
18. **Le premier tick est le tick 0** (comme avant dans le journal). Le TEST dure 600 ticks (10 s de jeu)
    ou s'arrête à 5000 lignes d'écran.

Ajoutés à l'étape D (appareils, réseau, UPLOAD ; ce que Claude a choisi quand Notion ne le dit pas) :

19. **La liste des appareils** : dans le jeu, seuls les appareils donnés par le jeu existent. La liste
    d'exemple d'Arena (engine, cooler, alarm, generator, airlock, lights, shields, reactor) ne sert plus
    qu'au TEST de démonstration sans jeu. Gwenaël (02/12) : on en ajoutera d'autres plus tard. Pour ça, un
    seul endroit à changer : `_lire_appareils` dans `scripts/helios9/ordinateurs_bord.gd` (la table nom →
    appareil, avec sa puissance max) et `_mettre_a_jour_pilotes` (ce que l'appareil fait quand un programme
    l'allume) ; Claude peut le faire sur simple demande.
20. **Le délai du réseau** : un message envoyé pendant un tick est lu au tick suivant. Ordre de remise :
    l'ordre de création des ordinateurs, puis l'ordre des envois (toujours le même, rejouable).
21. **À qui va un message** : jamais à celui qui l'envoie. Une diffusion va à tous les autres programmes
    qui tournent ; un message à une adresse va à chaque programme de cette adresse (chacun sa copie, si
    une machine fait tourner plusieurs programmes).
22. **Destinataire injoignable** : erreur affichée chez l'expéditeur (et écrite dans son journal), mais
    son programme continue (l'envoi est déjà fait). Une diffusion que personne n'écoute n'est pas une erreur.
23. **`send … to computer`** (exemple de la page § 1) : la page ne dit pas quel ordinateur est
    « computer ». Le message n'est remis à personne et l'écran le dit (avertissement).
24. **Ce qui compte comme confirmation** : le premier message (n'importe quel texte) venu de l'ordinateur
    à qui l'`approb` a été envoyé, arrivé après la demande. `confirm` le prend (il n'est plus dans la boîte
    pour `receive` ; si un `receive` le prend avant, `confirm` ne le voit pas). Un `approb` sans « to »
    (diffusion) : la réponse de n'importe quel ordinateur compte.
25. **`if message approb …`** — TRANCHÉ par Gwenaël le 02/12 : il répond une seule fois à un message ;
    le message lu est remplacé par le prochain qui arrive. Dans l'exemple de la page, l'ordinateur qui reçoit
    répond donc « DONE » une seule fois par demande (avant : à chaque tour d'`always repeat`).
26. **Lignes indentées sous `confirm`** : refusées (erreur), voir plus haut.
27. **TEST** : la confirmation est simulée (après 20 ticks) seulement si l'ordinateur visé n'est pas dans
    le TEST ; s'il y est, on attend sa vraie réponse.
28. **La boîte de réception** garde au plus 1000 messages non lus : au-delà, les plus anciens partent
    (l'écran le dit une fois). Sinon un ordinateur qui ne lit jamais remplirait la mémoire.
29. **UPLOAD** : un programme faux sur une seule des machines visées → installé nulle part. La nouvelle
    version repart du début (ses variables repartent de zéro). Une machine ajoutée après le premier
    UPLOAD d'un programme partagé n'est pas visée ensuite (comme dans l'outil d'Arena).
30. **Hors ligne** = « joignable ou non par le réseau » (le jeu décide : câble coupé, machine éteinte…).
    L'électricité (atelier, étape 9) est en pause : rien n'est relié à la batterie pour l'instant.
31. **Garder les versions installées** — TRANCHÉ par Gwenaël le 02/12 (fait le 03/12) : chaque UPLOAD réussi (en
    vol aussi) est rangé tout de suite dans le **catalogue** du vaisseau (`user://helios9/catalogues/<nom du
    vaisseau>.json` : le texte de chaque version et la version installée). À la partie suivante, l'ordinateur de
    bord retrouve ses versions installées, **arrêtées** (rien ne pousse tout seul au départ) : RUN dans l'écran
    HELIOS-9 ou F6 les lancent. Le numéro de version (« juste pour le style ») dépend de la part du code changé
    depuis la version précédente : un quart au plus → + 0.25 (v1 → v1.25), la moitié au plus → + 0.5, plus →
    version entière suivante. Un texte identique ne fait pas de nouvelle version. Dans l'écran HELIOS-9, un clic
    sur le numéro de version d'un fichier ouvre son catalogue : en choisir une la réinstalle (en vol : elle tourne
    tout de suite ; au hangar : au prochain vol) et remet son texte dans le fichier (Ctrl+Z dans l'éditeur
    l'annule).

Étape E (branchement dans le jeu) : choix provisoires, faits pour que l'essai marche, à confirmer ou changer.
32. **Le joystick** — TRANCHÉ par Gwenaël le 02/12 : deux modes. En **commandes normales**, le stick pilote le
    vaisseau et les programmes ont un joystick à 0. En **commandes du code** (Options + Créer tenus 2 s sur la
    manette, ou F8), la manette ne pilote plus le vaisseau : son stick gauche (et les commandes de tangage et de
    roulis du clavier) est le joystick des programmes, de −1000 à +1000, haut et droite positifs. Le programme
    décide ce que le joystick commande (un moteur, le roulis…).
33. **Plusieurs ordinateurs** — TRANCHÉ par Gwenaël le 02/12 (les bases faites le 03/12) : l'« ordinateur de
    bord » (166.016.900) est toujours là ; dans l'écran HELIOS-9, la liste « Calculateur » permet d'en ajouter
    (« ordinateur 2 » en 166.016.901, puis 902…) et de choisir celui où vont UPLOAD, RUN, STOP et le catalogue.
    Chacun voit tous les propulseurs ; leurs programmes se parlent avec `send … to <adresse>`. Le même fichier
    peut tourner sur deux ordinateurs (deux programmes à part). Les ordinateurs ajoutés sont gardés dans le
    catalogue du vaisseau. Pas encore : les poser dans l'atelier, les relier à l'électricité, choisir quels
    propulseurs chacun voit, les renommer ou les enlever (à peaufiner après). F6 installe toujours le dossier
    sur l'ordinateur de bord.
34. **Nom d'un propulseur** = son nom dans le plan de l'atelier ; une pièce posée garde le nom qu'on lui
    a donné (avec le nom du morceau si elle a plusieurs propulseurs). Un nom que HEL-Lang ne sait pas
    écrire serait laissé de côté (aucun aujourd'hui, `appareils.txt` le dirait).
35. **Puissance → poussée** : éteint = 0 ; allumé = sa puissance ÷ sa poussée max ; allumé sans puissance
    réglée = pleine poussée (d'après l'exemple Notion « le second reste à 1000 »). Jamais plus que la
    poussée max.
36. **`put`** ne fait rien sur un propulseur dans le jeu (la règle ne dit pas ce qu'il change) ; mais un
    propulseur nommé dans un `put` est quand même pris par le programme (donc à 0 s'il n'est pas allumé).
37. **Quand un propulseur est « pris »** : dès que le programme est lancé, s'il est nommé quelque part dans le
    texte. Il reste pris jusqu'au STOP (F6), même si le programme est fini ou en erreur. **Pilote automatique**
    (TRANCHÉ le 02/12) : quand il est en marche (K, N, L), il est PRIORITAIRE sur tous les propulseurs ; les
    programmes continuent de tourner et reprennent leurs propulseurs quand il s'arrête. Réglable plus tard
    (`priorite_pilote_auto` dans `ordinateurs_bord.gd`).
38. **Deux programmes sur le même propulseur** : le dernier lancé l'emporte, et l'écran le signale.
39. **Temps accéléré** limité à x100 quand un programme tourne (2 ticks par petit pas de physique).
40. **Sondes** : le jeu n'en donne pas encore (capteurs en pause) : `ask temp` arrête le programme avec « Composant « temp » indisponible : le jeu ne donne pas sa valeur ».
41. **Touches** = les lettres et les chiffres tenus au clavier, et (TRANCHÉ le 02/12) en commandes du code,
    les boutons de la manette sous leur vrai nom : `croix`, `rond`, `carré`, `triangle`, `l1`, `r1`, `l2`, `r2`,
    `l3`, `r3`, `haut`, `bas`, `gauche`, `droite` (croix directionnelle), `options`, `créer`, `ps`, `micro`,
    `pavé tactile` (exemple : `while "croix" pressed`).
42. **Stick au centre** : `y% power` met la puissance à 0 (le propulseur reste allumé mais ne pousse plus).
43. **Affichage du jeu** — TRANCHÉ le 02/12 : plus de cadre en vol. Le détail se voit dans l'écran HELIOS-9 (F7)
    et à l'atelier ; en vol, seulement une ligne dans les infos (vue extérieure) et un message de quelques
    secondes après F6 ou un changement de mode.

Étape F (l'écran HELIOS-9) : choix provisoires, à confirmer ou changer.
44. **Ouvrir l'écran** — TRANCHÉ le 02/12 : F7 en vol ne fige PLUS le vol : le vaisseau continue de voler et
    les programmes de tourner pendant qu'on écrit (le clavier sert à écrire). L'ancienne version tourne tant
    qu'on n'a pas fait UPLOAD. Il vaut mieux écrire à l'atelier (bouton « HELIOS-9 · PROGRAMMES » de l'accueil).
45. **Joystick du TEST** = le stick gauche de la manette seulement : le clavier sert à écrire, ses flèches
    déplacent le curseur. Pas de touches tenues pendant un TEST, pour la même raison.
46. **RUN** (pas dans l'interface d'Arena, prévu au programme) relance la version installée depuis le début,
    sans nouvelle version. **STOP** dans l'écran = le fichier ouvert seulement (F6 en vol arrête tout).
47. **Pas de bouton « ATELIER 3D »** d'Arena : à sa place, FERMER (Échap). Depuis le 03/12, la liste des
    calculateurs a tous les ordinateurs du vaisseau (point 33). Les fichiers restent dans un seul dossier,
    commun à tous : on choisit l'ordinateur, puis UPLOAD (pas encore de fichiers « partagés » installés d'un
    coup sur plusieurs ordinateurs).
48. **Renommer** un fichier installé : la version installée garde l'ancien nom (le moteur ne renomme pas). Son
    catalogue aussi : le fichier renommé repart à la v1.
    **Supprimer** un fichier : son programme installé continue (STOP pour l'arrêter).
49. **Terminal** : 1500 lignes au plus ; le journal de l'ordinateur de bord garde ses 400 à 500 dernières lignes.
50. **Polices** : celles qu'Arena demande sous Windows (Segoe UI, Cascadia Mono), sinon les plus proches. Les
    commentaires ne sont pas en italique (la coloration de Godot change la couleur, pas la police).
51. **Le budget reste 1000** instructions par tick et par ordinateur : avec 100 ordinateurs saturés, le tick
    tient en 5,3 ms dans le cloud (9,3 ms pour les 1 % de ticks les plus lents). À revoir seulement si la
    mesure sur le PC dit le contraire.
52. **Les événements sont coupés dans le jeu** (`set_events_kept(false)`) : le jeu ne lit que les lignes écrites
    et l'état des appareils. S'il doit un jour montrer les attentes ou les tours de boucle, il faudra les
    rallumer (environ 3 fois plus cher au pire cas). L'écran HELIOS-9 (TEST) les garde.
53. **Le journal au temps x100** : l'ordinateur de bord range toutes les lignes « machine » (7 par tick avec
    « tangage ») pour le terminal de l'écran HELIOS-9 ; c'est l'essentiel de ses 2,7 ms par image à x100. Si
    c'est trop sur le PC, on pourra n'en garder que les dernières de chaque image (pas fait : rien ne l'exige).
54. **`send "…" to network`** — TRANCHÉ par Gwenaël le 02/12 : « to network » n'existe pas (erreur de la page
    Notion, qui voulait dire « send (= à tout le réseau) »). `send "salut"` envoie à tout le réseau,
    `send "salut" to 166.016.016` à lui seul. `send … to network` est refusé dès la vérification.
55. **La mesure sur le PC** (i3-1005G1) n'est pas faite : la scène `scenes/mesure_helios9.tscn` est prête.

## La suite (programme A à G)
B (fait) : la vérification en C++ et une seule table des commandes ; C (fait) : l'exécution continue
(60 ticks/s) et un chef d'orchestre ; D (fait) : les appareils du jeu, le réseau, UPLOAD ; E (fait) : branchement dans le jeu ;
F (fait) : l'écran HELIOS-9 dans Godot ; G (fait) : les mesures. Le programme est fini. Les documents d'Arena (`CLAUDE-HANDOFF.md`,
`docs/ARCHITECTURE.md`, `PARITY-AUDIT-2026-11-28.md`, `README.md`) sont gardés, avec une note en tête.
