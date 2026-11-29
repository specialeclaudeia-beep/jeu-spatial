# Programmes des mesures HELIOS-9 (étape G, 29/11/2026)

Ces programmes servent seulement à MESURER le moteur HEL-Lang (ils ne sont jamais copiés dans le dossier des
programmes du joueur). Les mêmes fichiers servent :
- dans le cloud : `helios9/engine-cpp/build/hel mesure` (le moteur C++ seul) ;
- sur le PC : la scène `scenes/mesure_helios9.tscn` (le moteur dans le jeu, avec ce que le jeu fait à chaque tick).

| Fichier | Ce qu'il imite |
|---|---|
| `normal.program` | un programme ordinaire : il lit le joystick, règle la puissance d'un moteur, fait un calcul (mesure de l'étape C) |
| `../programmes/tangage.program` | le programme d'exemple du jeu (4 propulseurs du tangage, stick gauche) |
| `attente.program` | un programme qui attend la plupart du temps (`wait (30)`) et écrit une ligne |
| `reseau.program` | un programme qui envoie un message à TOUS les autres ordinateurs à chaque tick, et lit les siens |
| `sature.program` | le pire cas : un calcul sans fin qui n'attend jamais (il prend tout son budget, 1000 instructions par tick) |
