# Audit de parité — pages Notion (collées verbatim le 2026-11-28) ↔ starship-ide

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.

Références : `notion-langage-elec.md`, `notion-interface-vaisseau.md`. Tests : `npm test` → **59/59 verts** (44 pré-existants + 15 dans `test/parity.test.mjs`).

## 1. Fait vérifié — fonctionne tel que décrit dans la page

### Page « Langage électrique »
- §1 `if`/`else`/`then` : forme plate verbatim (`then send …` en ligne, `else` seul) et forme bloc (`then` seul + bloc indenté) — **normalisées en une seule sémantique** (`thenBranch`), branche exécutée uniquement si la condition est vraie, ordre source respecté. Tests §1 dans parity.test.mjs.
- §1 `check x/y` + `if` immédiatement suivant ; `dif`/`=`/`>`/`<`/`btwn` ; `and`/`or`/`not` combinables dans test et attentes.
- §2 `always repeat [frequency(n)]`, `stop repeat` (scope propre), `repeat(n)`, `while` imbriqués dans `always` et inversement.
- §3 `ask`/`start`/`put`/`sup`, `nom = valeur` avec création implicite, `last_x` généré au contexte d'échantillonnage (ask uniquement — corrigé aujourd'hui), prime `'` lisant la commande personnalisée.
- §4 `create command`, paramètres obligatoires (manquant/supplémentaire = erreur), contexte séparé, autorécursion autorisée, `return` → `result`.
- §5 `message`/`alert`/`receive`/`receive only wtd (…)`/`reply`/`respond`, filtre hors-cible **non conservé** (corrigé aujourd'hui), IP expéditeur→destinataire affichées, diffusion sans destinataire.
- §6 `wait (120)`, `wait(cond)`, `wait(cond)+/-`, `wait (alert from ip)`, `unwait "n"` (n-ième wait de la boucle, haut→bas), `if time =>|=> (n)` parens=secondes / sans parens=ticks ; interruption qui ne produit rien → `Command useless at line N.` ; interruption avec effet utile (unwait réel) → pas d'avertissement.
- §7 `+ - * / %`, `simp(x)+`/`simp(x)-` (suffixe désormais obligatoire — la page ne définit pas `simp(x)` seul), `min`/`max`/`abs`/`btwn` strict, `random(x,y)` bornes incluses (`d`=dixième, `c`=centième), arrondi 2 décimales (`10/3` → `3.33`).
- §8 chaînes, `#` commentaires.
- §9 toutes les interactions `check/if/then/else`, `wait/unwait`, `ask/send`, `reply/respond`, `create command` sont couvertes.
- §10 `Error at line N: Syntax unknown and undefined.` (message verbatim) vs `Command useless at line N.` (avertissement distinct, pas une erreur).
- §12 else if / break / continue / pause / resume (**sémantique fine = à préciser**) / return / repeat(n) / not / while + and/or/else-une-fois / break dans while / show / `while "c" pressed` / clear screen (variables intactes) / approb → transmis comme un `message` (`approb <action>`, interprété aujourd'hui — la page ne donne pas la commande d'envoi) / confirm (sans argument = indéfini ; sinon délai ; confirmation jamais automatique) / else après confirm / `log` + journal / show log (non destructif) / clear log ; `time` parenthèses=secondes ; `=>`/`=<` acceptés.

### Page « Interface »
- Thonny-like sombre : fond #111715, vert #38D66B, vert foncé #176B3A, rouge #F04444 (exacts, « indicative, à ajuster plus tard »).
- Sidebar : ordinateur sélectionné + IP + statut, **liste des composants**, **liste des commandes HEL-Lang directement insérables au clic**, explorateur avec dossiers/sous-dossiers, **drag & drop**, **local vs partagé visuellement distinguables** (icônes, titres, légende).
- Centre : numéros de ligne, coloration syntaxique (variables en vert plus foncé #35A065), **onglets multi-fichiers**.
- Bas : terminal avec sorties `show`, erreurs, résultats (badge d'erreurs).
- Barre supérieure : **TEST** (vérifie sans installer) / **UPLOAD** (local → machine propriétaire ; partagé → toutes les machines en ligne qui l'exécutent, hors-ligne signalées) / **STOP** / **ADD NEW FILE**.
- Pas d'ATELIER 3D dans la page (voir §3 ici).

## 2. Écarts corrigés aujourd'hui (vs pages verbatim)
1. `check temp/last_temp` nu fonctionnel ; `then …` inline / puis seul / puis bloc indenté — trois placements de branche normalisés (avant : `then X` exécutait l'action **inconditionnellement**).
2. `else` seul : bloc indenté, sinon **une seule** instruction suivante (style ligne plate de l'exemple §1 de la page).
3. `receive only wtd` : les messages hors-filtre ne sont plus conservés (la page l'exige explicitement).
4. `engine = on`/`off` et `not engine = on` : comparaisons chaîne (avant : `'off'` était « truthy » et `engine = off` renvoyait aussi vrai).
5. Historique `last_x` limité au contexte d'échantillonnage (ask). Machines lisibles comme variables booléennes (`while … and engine`, §12).
6. Analyseur : « Bloc attendu »/« else sans if » ne se font plus sur les branches `then` plates ; `time`/`approb` atoms validés ; noms de machines reconnus ; `else if` orphelin détecté ; « Syntax unknown and undefined. » verbatim ; pré-vol `then` orphelin/double = programme invalide, **rien n'exécute**.
7. `simp(x)` sans suffixe → erreur explicite (la page ne le définit pas).
8. Approb côté émetteur transmis comme un **message** `approb <action>` (page : « La demande est transmise comme un message ») ; récepteur `if message approb …` correspond en aller/retour.
9. Numérotation `unwait "n"` par portée de boucle, de haut en bas.
10. `time => (2)` + interruption : vérifié de bout en bout dans le navigateur (ENGINE → STOP, 0 erreur console).

## 3. Hors-page / extra (pas une décision — à valider ou retirer par toi)
- **ATELIER 3D** (overlay d'exécution visuelle LUTIN-9) : absent des deux pages.
- Aide cliquable « Commandes HEL-Lang » (clic = insérer) et **catalogue/templates** HEL-Lang : la page impose une liste de commandes accessibles, pas ses contenus/templates ; ceux-ci sont nôtres.
- **F2 renommer** (explorateur), aide contextuelle, compteurs UI, "LIAISON NOMINALE", horloge UTC, badge `réinit. démo`.
- `SIM_CYCLES = 3` (boucles infinies en TEST), `WAIT_MAX_TICKS`, `CONFIRM_TICKS = 20`.
- Programme de seed **grand-finale.program** et ses seuils (640/644 ajustés par moi — la page ne parle pas du seed).
- Sémantique d'envoi `approb <action> to <ip>` : syntaxe **inventée par le moteur**, la page ne donne jamais la commande approb côté émetteur.
- `confirm` sans argument : résolu en simulation après `CONFIRM_TICKS` (la page dit « attente indéfinie » ; TEST est une simulation déterministe bornée).
- Vert #35A065 pour les variables : « vert plus foncé » (la page ne donne pas la valeur).

## 4. Questions ouvertes (à trancher par l'utilisatrice — rien n'est « décidé »)
1. §11 complet : hors périmètre de la version verbatim ; « priorités entre événements simultanés » non statués.
2. `unwait` **nu** dans l'exemple d'interruption de la page (§6) contredit sa propre table (`unwait "2"`) — le moteur le **rejette explicitement** aujourd'hui ; que signifie `then unwait` sans numéro pour toi ?
3. §6 « ask start » (le corps de l'interruption) — `ask` = demander une valeur à un composant ; littéralement ininterprétable ; s'agit-il de `start engine` ?
4. `send only` : cité §12 (« déjà prévue dans les règles précédentes ») mais **absent de §1–§11 collées** — que cible-t-il ? Non implémenté (je n'invente pas).
5. Sémantique fine `pause`/`resume` (« la boucle concernée »), cas limites `return` et `else if` : la page dit « pourront être précisés ensuite » — non figés.
6. Partage : « icônes, menus contextuels, interactions secondaires, gestion détaillée du partage » — explicitement non définis par la page.
7. warning « Sonde lue sans ask » sur `wait(temp=650)` — utile comme honnêteté de simulation ou bruit (réduire/supprimer ?)
8. ATELIER 3D : garder ou retirer ?
9. Les pages disent graphics « à ajuster plus tard » — OK pour figer #35A065 en variables ?

## 5. Persistance
- Pages Notion collées verbatim : `notion-langage-elec.md` (langue), `notion-interface-vaisseau.md` (UI).
- Tests : `test/parity.test.mjs` (15 cas) + `test/engine.test.mjs` (44 cas).
- Rien n'est synchronisé vers Notion (droits écriture absents) : cette page et les fichiers sont la source de vérité.
