# Les commandes de HEL-Lang

Ce fichier est fabriqué à partir de la table des commandes du moteur C++
(`engine-cpp/src/commands.cpp`), avec `engine-cpp/build/hel commandes --markdown`.
Ne pas le modifier à la main : changer la table, puis refaire le fichier
(un test vérifie qu'il est à jour). Les règles du langage sont dans Notion, qui fait foi.

## Conditions

### `if <condition>`

Évalue une condition ; l'action suit sur la ligne then ou dans le bloc dessous.

```
if temp > 650
then stop engine
```

### `else if <condition>`

Condition suivante, essayée si la précédente est fausse.

```
else if temp > 640
then start cooler
```

### `else`

Branche exécutée si la condition est fausse (aussi après while et confirm).

```
else
    send "SAME"
```

### `then <action>`

Introduit l'action à faire quand la condition est vraie.

```
if dif
then send temp to computer
```

### `check a/b`

Compare deux valeurs ; le if juste après utilise le résultat (if dif, if =, if >…).

```
check temp/last_temp
if dif
then send temp to computer
```

## Boucles et répétitions

### `always repeat`

Répète le bloc indenté dessous sans fin, à la cadence des ticks du jeu.

```
always repeat
    ask temp
    show temp
```

### `always repeat frequency (n)`

Répète le bloc dessous tous les n ticks.

```
always repeat frequency (12)
    ask temp
```

### `repeat (n)`

Répète le bloc dessous exactement n fois (1 à 1000), puis continue après.

```
repeat (10)
    ask temp
```

### `while "c" pressed`

Répète le bloc dessous tant que la touche est maintenue.

```
while "c" pressed
    ask temp
    show temp
```

### `while <condition>`

Répète le bloc dessous tant que la condition est vraie ; un else après s'exécute une fois à la sortie.

```
while temp =< 650
    wait (12)
```

### `stop repeat`

Arrête uniquement la boucle où se trouve la ligne.

```
stop repeat
```

### `break`

Quitte tout de suite la boucle actuelle (pas les boucles parentes).

```
break
```

### `continue`

Passe tout de suite au tour suivant de la boucle.

```
continue
```

### `pause`

Met en pause la boucle concernée.

```
pause
```

### `resume`

Reprend une boucle mise en pause.

```
resume
```

## Variables et composants

### `ask <composant>`

Lit un composant (temp, pressure, fuel, hull, o2, motion, voltage, x, y, et les capteurs posés dans l'atelier : radar1, accel1_x…) ; garde aussi l'ancienne valeur dans last_<nom>.

```
ask temp
```

### `sup <variable>`

Efface la valeur d'une variable ; la variable existe toujours.

```
sup last_temp
```

### `<nom> = <valeur>`

Donne une valeur à une variable (créée à la première affectation).

```
seuil = 650
```

## Appareils

### `start <appareil>`

Démarre (allume) un appareil. Le nom peut avoir plusieurs mots : start engine 2.

```
start engine 2
```

### `stop <appareil>`

Arrête (éteint) un appareil.

```
stop engine 2
```

### `put <propriété>(<appareil>) to (<valeur>)`

Donne une valeur à une propriété d'un appareil.

```
put power(engine) to (3000)
```

### `x% power <appareil> (x') / y% power <appareil> (y')`

Règle la puissance de l'appareil nommé selon le joystick : nominale × |axe| / 1000 ; x' reçoit la puissance calculée. Les autres appareils ne bougent pas.

```
ask x
if x < 0
then x% power engine 2 (x')
```

### `put <cible> to (<valeur>)`

Donne une valeur à une cible.

```
put engine to (3000)
```

### `<appareil> = start (<état>)`

Allume (on) ou éteint (off) l'appareil selon l'état donné.

```
create command start_engine (state, power)
    engine = start (state)
```

## Communication réseau

### `alert to <ip>`

Envoie une alerte vide à une adresse.

```
alert to 166.016.016
```

### `send <valeur> [to <ip>] [frequency (n)]`

Envoie une donnée (message normal) ; message = normal, alert = prioritaire. Sans « to », tout le réseau la voit. Avec frequency (n), le message est renvoyé tous les n ticks pendant que le programme continue, tant que la boucle qui contient la ligne tourne (jusqu'au STOP au niveau principal).

```
send "RAS" to 166.016.016 frequency(12)
```

### `respond <valeur>`

Envoie à tout le monde sur le réseau.

```
respond "BALISE"
```

### `reply <valeur>`

Répond seulement à l'expéditeur du dernier message reçu.

```
reply "DONE"
```

### `receive`

Reçoit les messages arrivés.

```
receive
```

### `receive only wtd (<types>) [from (<ip>)]`

Ne garde que les types demandés (message, alert, approb) ; les autres sont jetés.

```
receive only wtd (alert, message) from (192.168.1.10)
```

### `approb <action> [to <ip>]`

Demande à un ordinateur distant de faire une action ; la demande part comme un message.

```
approb engine = on to 166.016.002
```

### `confirm (n)`

Attend au plus n ticks la confirmation du dernier approb (la réponse de l'ordinateur à qui la demande a été envoyée) ; un else au même niveau s'exécute si rien n'arrive. La suite du programme s'écrit au même niveau que confirm.

```
confirm (150)
else
    send "NO RESPONSE"
```

### `confirm`

Attend sans limite la confirmation du dernier approb (la réponse de l'ordinateur à qui la demande a été envoyée).

```
confirm
```

## Attentes et interruptions

### `wait (n)`

Attend n ticks.

```
wait (120)
```

### `wait (<condition>) [+ ou -]`

Attend que la condition soit vraie (= exact, + : au moins, - : au plus) ; les if juste dessous peuvent l'interrompre.

```
wait(temp=650)+
if alert from 166.016.016
then unwait
```

### `unwait "n"`

Annule le n-ième wait de la boucle (compté de haut en bas) ; sans effet s'il est fini.

```
unwait "2"
```

### `unwait`

Annule l'attente en cours.

```
wait(temp=650)
if time =< (152)
then unwait
```

## Commandes personnalisées

### `return <valeur>`

Renvoie une valeur depuis une commande personnalisée vers l'endroit de l'appel.

```
return temp
```

### `return`

Quitte la commande personnalisée (renvoie 0).

```
return
```

### `create command <nom> (<paramètres>)`

Définit un groupe d'instructions réutilisable ; tous les paramètres sont obligatoires, sans valeur par défaut.

```
create command start_engine (state, power)
    engine = start (state)
    put power(engine) to (power)
```

### `<nom> (<valeurs>)`

Appelle une commande personnalisée avec tous ses paramètres.

```
start_engine (on, 3000)
```

## Écran et journal

### `show log`

Affiche le journal d'activité (sans l'effacer).

```
show log
```

### `clear log`

Efface le journal d'activité.

```
clear log
```

### `clear screen`

Efface l'écran du PC (pas les variables, pas le journal).

```
clear screen
```

### `log <texte ou valeur>`

Écrit un événement ou une valeur dans le journal du PC.

```
log "Moteur arrêté"
```

### `show <texte ou valeur>`

Affiche sur l'écran du PC qui exécute le programme (rien n'est envoyé).

```
show "temperature exterieur"
show temp
```
