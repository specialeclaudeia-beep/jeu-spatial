# Droïde R-7 (IA Qwen3-0.6B dans le jeu)

- Code : `scripts/droide.gd`. Branchement : une dizaine de lignes dans `scripts/jeu.gd`.
- Sauvegarde d'avant : `projet-claude/sauvegarde-avant-droide-ia/` (jeu.gd, project.godot).
- En jeu : **Entrée** ouvre la boîte de dialogue, Entrée envoie, Échap annule. Pendant qu'on écrit,
  le clavier et la manette ne pilotent pas. La réponse s'affiche en bas, la tête du droïde bouge pendant qu'il réfléchit.
- Ce qu'il sait faire : stabilisateur, garder le cap, s'arrêter, atterrir, couper le pilote auto,
  train, ailes, vol vertical, et répondre aux questions (vitesse, altitude, g, orbite, train, ailes,
  vol vertical, pilote auto, ou tout l'état).
- Nouveau (04/12) : **voyages**. « Mets-nous en orbite » : orbite ronde autour de l'astre le plus proche
  (à l'altitude actuelle, 5 km au moins). « Emmène-nous sur la lune » / « retourne à la planète » : le pilote
  auto accélère vers l'astre (3 g au plus, croisière 3 km/s), contourne la planète si elle est sur le chemin,
  se retourne, freine et s'arrête 5 km au-dessus du sol (vol stationnaire). Lune depuis l'orbite basse : ~32 min
  de jeu (le temps accéléré x100 est permis loin de tout). Ensuite « atterris » pour se poser.
- Nouveau (04/12) : **HEL-Lang**. R-7 connaît le langage des ordinateurs HELIOS-9 (lu directement dans la table
  du moteur C++, donc toujours à jour) :
  - « Explique-moi la commande wait », « c'est quoi always repeat ? », « comment envoyer un message ? » :
    explication et exemple de la commande (réponse immédiate, sans l'IA).
  - « Écris un programme qui allume central pendant 3 secondes » : le petit modèle écrit le programme, puis le
    VRAI moteur le vérifie ; un programme refusé n'est jamais montré (un 2e essai avec l'erreur du moteur).
    Il faut relire : la syntaxe est garantie, pas le sens. Avec le module entraîné `ia/r7-hel.gguf`
    (outils/droide/LISEZMOI.md) : 9 programmes justes sur 11 demandes écrites à la main, ~1 s (sans : 3 sur 7).
  - Nouveau (04/12 soir, module v2) : « Explique le programme moteur », « que fait mon programme ? », ou du code
    collé après « Explique ce code : » : R-7 raconte en français ce que fait le programme (durées en secondes).
    « Corrige le programme moteur », « pourquoi mon programme est refusé ? » : le moteur dit la faute, R-7 corrige,
    le moteur vérifie la correction ; « installe le programme » remet la version corrigée sous le même nom.
    Sans nom de programme, R-7 parle du dernier qu'il a écrit. Banc de 24 demandes à la main : 24 justes (avant : 4).
  - « Installe le programme » : l'envoie sur l'ordinateur de bord (fichier r7.program, rangé dans le catalogue des
    versions) et le lance. « Lance / arrête les programmes » : comme la touche HELIOS-9.
- La réponse affichée est celle de la fonction vraiment appelée (le petit modèle reformulait parfois de travers).
- Garde-fous : le verbe de l'ordre (sors / rentre, ouvre / replie…) corrige le sens si l'IA se trompe ;
  un appel écrit en texte par l'IA est rattrapé ; « atterris / pose-nous » est reconnu directement.
- Tests : `Godot_console.exe --headless --path . res://scenes/tests_droide.tscn` (≈ 1 min, avec le vrai modèle)
  ou ajouter `-- --sans-ia` (quelques secondes). Résultat du 17/11 : 15 ordres sur 15, 2,4 s en moyenne, 40/40 tests.
  Résultat du 04/12 (dans le cloud, même modèle) : 20 ordres sur 20, 3,0 s en moyenne, 76/76 tests.
