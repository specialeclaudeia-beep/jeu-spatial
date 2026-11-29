# HELIOS-9 : le langage des ordinateurs du vaisseau

HELIOS-9 est le projet que Gwenaël a fait avec Arena IA (zip « starship-ide », 29/11/2026) : le
langage **HEL-Lang** (les programmes des ordinateurs du vaisseau), un moteur en **C++** qui le lit et
l'exécute, et un éditeur web qui sert de **modèle** (disposition, couleurs). Le dossier a été copié
ici tel quel le 29/11 (étape A), puis corrigé.

Godot n'importe pas ce dossier (fichier `.gdignore`) : il ne contient pour l'instant rien que le jeu
utilise. Le moteur sera branché dans l'extension C++ « lumiere » à l'étape E, et l'éditeur deviendra un
écran Godot à part, comme l'atelier (étape F).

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
- Version du moteur C++ : `hel-engine 0.10.0-cpp`.

## Lancer les tests
Dans ce dossier :

    npm test              # tests JS (106)
    npm run test:cpp      # tests du moteur C++ : 126 (Arena) + 101 (étape A)
    npm run test:tout     # les deux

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

## La suite (programme A à G)
B : la vérification en C++ et une seule table des commandes ; C : l'exécution continue (60 ticks/s) et
un chef d'orchestre ; D : les appareils du jeu, le réseau, UPLOAD ; E : branchement dans le jeu ;
F : l'écran HELIOS-9 dans Godot ; G : les mesures. Les documents d'Arena (`CLAUDE-HANDOFF.md`,
`docs/ARCHITECTURE.md`, `PARITY-AUDIT-2026-11-28.md`, `README.md`) sont gardés, avec une note en tête.
