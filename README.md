# jeu-spatial
Un jeu a la première personne dans l'espace , avec un physique réaliste.

Moteur : Godot 4.7 (rendu Compatibilité). Dossier de référence du projet : `docs/dossier-jeu-spatial.md`.

Version réunie le 18/11/2026 : le vaisseau v25 (aujourd'hui modèle v27, roues arrière freinées ; cockpit détaillé, droïde R-7, pilote automatique, fait
sur le PC) avec le système de lumière (étapes 0 à 9, fait dans le cloud). Le droïde a besoin de deux
choses qui ne sont pas dans le dépôt (trop lourdes) : l'extension `addons/nobodywho` et le dossier `ia/`
(modèles Qwen3-0.6B et LFM2.5-350M). Sans elles, le jeu marche, R-7 dit seulement qu'il est hors ligne.

## Ouvrir le projet
1. Lance Godot 4.7.
2. Dans le gestionnaire de projets : **Importer**, puis choisis le fichier `project.godot` de ce dossier.
3. Appuie sur **Lecture ▶** (en haut à droite) ou **F5**.

Le jeu s'ouvre sur l'**écran d'accueil** (provisoire) : **Atelier**, **Jouer** (le dernier vaisseau,
posé au sol devant le hangar), **Reprendre le vol** (le vol enregistré) et **Charger un vaisseau**.

## Sauvegarde du vol (06/12/2026)
Avant, seuls les vaisseaux de l'atelier étaient enregistrés : chaque vol repartait devant le hangar. Maintenant
le vol en cours est gardé dans `user://vol.json` (`scripts/sauvegarde_vol.gd`) :
- **F5** dans le jeu : « Vol enregistré » ; il s'enregistre aussi **tout seul chaque minute** et quand on quitte le
  vol (F3 vers l'atelier, fenêtre fermée). Pas quand le vaisseau est écrasé (on garde le dernier bon moment), ni
  dans la gorge du trou de ver.
- À l'accueil, **REPRENDRE LE VOL** (visible s'il y a un vol gardé, avec le vaisseau, l'endroit et l'heure)
  relance le jeu exactement là, après le contrôle avant le vol.
- Gardé : le vaisseau, la galaxie (graine), le repère (planète, Lune, autre étoile : Alpha du Centaure,
  Gaia BH1, ou une étoile de la carte F9 retrouvée par son identifiant), position, vitesse, orientation,
  rotation, heure de l'univers et du pilote, rotation de la planète (en 64 bits, rien n'est arrondi), ailes,
  train, vol vertical, puissance, gaz, élan des moteurs, stabilisateur, chaleur du nez, cabine (air,
  réserves, vanne, parois cassées). Pas de carburant (les propulseurs n'en ont pas). Au retour : temps x1,
  pilote automatique arrêté ; « Recommencer » (R) ramène au départ d'origine de ce vol.
- Tests : `godot --headless --path . res://scenes/tests_sauvegarde.tscn` (orbite, sol, Lune, trou noir, galaxie
  inventée : chaque fois le vol repris est au même endroit et continue pareil). Captures :
  `outils/captures_sauvegarde.gd`.

## Atelier (étapes 2 à 8)
L'atelier est un écran à part : le jeu (planète, lumière, son) n'est chargé qu'au clic sur **Lancer**,
et il est libéré quand on revient (F3 dans le jeu). Le vaisseau est posé dans un hangar, sur ses roues
(même physique que le jeu : ses amortisseurs s'écrasent sous son poids), ailes repliées.
- Caméra comme dans Blender : **clic molette** (ou Alt + clic gauche) pour tourner, **Maj + clic molette**
  pour déplacer, **molette** (ou Ctrl + clic molette) pour le zoom ; pavé numérique 1 / 3 / 7 : face,
  côté, dessus (Ctrl : l'autre côté), 5 : sans perspective, « , » ou F : cadrer le choix, Origine : tout
  voir. Le menu **Caméra ▾** règle la vitesse de la caméra (×0,25 à ×4).
- À gauche, le **catalogue** : les pièces du vaisseau par catégories, les types de pièces et les matières,
  avec une recherche (sans accents : « tuyere » trouve « Tuyère »).
- **Clic sur une pièce** (dans la vue ou dans la liste) : elle s'allume en orange et sa **fiche** s'ouvre à
  droite (masse, matière, position, distance au centre de gravité, poussée, rôle calculé d'un propulseur…).
  Les pièces sans dessin à elles (moteurs, propulseurs, roues, surfaces d'air) sont montrées par une
  flèche ou un point. Échap : ne plus rien choisir.
- En haut, le **tableau ingénieur** : masse, poussée vers l'avant, poussée / poids, décollage vertical,
  couple des moteurs, rotation possible avec les propulseurs, centre de gravité. Tout est calculé par la
  physique du jeu à partir du plan du vaisseau (pas de carburant : la masse ne change pas).
- Cases à cocher : centre de gravité (boule à damier), flèches de poussée, fond neutre (vue technique).
- **▶ LANCER** : le vol commence posé au sol, à l'arrêt, sur l'aire en béton devant le hangar, au début
  d'une **piste de 2 km** (de jour, Soleil dans le dos). Le bâtiment du hangar n'est pas encore dessiné dans le jeu.

### Le hangar et la piste (06/12/2026)
- **Piste** (`scripts/piste.gd`, partie C++ `ArbreLumiere.definir_piste`) : avant, le départ se faisait sur
  le sol naturel, plein de bosses et de cailloux de 1 à 2 m (« les petites collines ») : le vaisseau
  cassait au bout de 7 m et ne pouvait pas décoller. Maintenant le vrai terrain de la planète est aplani :
  aire en béton de 120 × 120 m, puis piste de 2 000 × 50 m (pente 0,5 %), avec un talus en pente douce de
  150 m sur les côtés. Le dessin, les ombres, l'horizon et la physique des roues lisent le même sol. Peinture :
  enrobé sombre, lignes de bord, ligne du milieu, seuils, marques de visée et de distance, ligne jaune depuis
  le hangar. L'endroit a été choisi parmi ~4 000 essais pour avoir le moins de terre à déplacer (≤ 10 m).
- **Hangar de l'atelier** (`scripts/atelier/hangar.gd`) : grand hall sombre de 30 m de haut, murs en tôle
  nervurée (programme de la carte graphique), verrière haute d'où vient le Soleil (rayons dans la poussière),
  tours d'échafaudage jaunes, passerelle, fermes du toit en treillis, pont roulant avec son crochet,
  grand cercle jaune autour de la zone de montage ; par la porte, on voit l'aire et la piste. Léger : ~1 000
  poutres réunies en 6 MultiMesh, une seule lumière avec ombres.
- Tests (`scripts/tests_atelier.gd`) : « Piste : sol plat », « Piste : talus et reste du terrain »,
  « Piste : rouler et freiner », « Atelier : hangar embelli et léger ». Captures :
  `outils/captures_piste.gd` (jeu) et `outils/captures_hangar.gd` (atelier).

### Poser des pièces (étape 3)
- Section **PIÈCES À POSER** du catalogue : moteurs ioniques (petit 100 kN, moyen 200 kN, gros 400 kN ;
  la poussée se règle de 50 à 600 kN, et plus il pousse, plus il est gros et lourd : 4,5 kg par kN),
  moteur de levage, propulseur d'orientation, aile, poutre, plaque de coque, bouclier thermique, boîte
  d'équipement, réservoirs d'eau et d'air (pas de carburant : la masse ne change jamais).
- Un clic sur une pièce du catalogue : elle **suit la souris** (fantôme vert) et se colle à la surface du
  vaisseau, sur une **grille de 10 cm** (Ctrl : sans la grille). **R / T / E** : la tourner de 15°
  (Maj : dans l'autre sens). **Clic** : la poser (Maj + clic : en poser d'autres). Échap ou clic droit :
  annuler. Posée sur une aile, elle suit l'aile quand elle s'ouvre ou se replie.
- **Symétrie** (case en haut, ou touche **M**) : une pièce posée d'un côté a sa **jumelle** en miroir de
  l'autre côté ; régler ou déplacer l'une change l'autre (la fiche permet de les séparer).
- Une pièce posée se choisit d'un clic : sa fiche donne ses **réglages** (poussée, taille, matière,
  contenu…), sa place et sa rotation au chiffre près. **G** : la déplacer, **Maj + D** : la dupliquer,
  **Suppr** : l'enlever.
- Le chasseur est découpé en **modules** (section MODULES DU CHASSEUR : ailes, train avant, canons,
  petits propulseurs…) qu'on peut **enlever** (Suppr). Le cockpit reste (le pilote est dedans).
- Une pièce qui ne touche rien (ou un module qui ne tient plus : sans fuselage, tout tombe) est **en
  rouge**, et **Lancer** est refusé tant qu'il y en a.
- **Ctrl + Z / Ctrl + Y** : annuler / refaire. **Ctrl + S** ou **Enregistrer** : le vaisseau est rangé
  sous son nom (case en haut à gauche, on le renomme là) ; **Copie** en fait un autre. Le vaisseau du jeu
  n'est jamais écrasé : changé, il devient « Chasseur v27 modifié ». Sauvegarde automatique toutes les
  2 minutes, et en quittant. Les vaisseaux sont dans le dossier de sauvegarde de Godot (`vaisseaux/`).
- Le tableau ingénieur suit tout de suite : poser deux gros moteurs en haut des ailes, par exemple, fait
  cabrer le vaisseau (« TROP pour les propulseurs » : la poussée est au-dessus du centre de gravité).
- Dans le jeu, les pièces posées sont dessinées comme dans l'atelier, et leurs moteurs ont leur ligne au
  tableau (MOTEURS).

### Analyse ingénieur et salle à part (étape 4)
- **Ctrl + clic** (dans la vue ou dans la liste) : choisir **plusieurs pièces** à la fois (Ctrl + clic
  encore : en retirer une). La fiche analyse toute la sélection : masse et part du vaisseau, son centre de
  gravité (**boule bleue**), son écart au centre du vaisseau, son inertie propre, sa poussée, sa surface
  d'air, et **le vaisseau sans elle** (masse, et de combien son centre de gravité bougerait). Suppr enlève
  d'un coup ce qui peut l'être (un seul Ctrl + Z remet tout).
- Le **tableau ingénieur** a une 8e tuile, **SYMÉTRIE** (centre de gravité sur le côté, pièces sans
  jumelle), et **chaque tuile se clique** : elle ouvre sa page détaillée.
  - **Répartition des masses** : par catégorie, par matière, et les 15 pièces les plus lourdes, avec leur
    part du vaisseau (une barre par ligne ; un clic sur une ligne choisit ces pièces).
  - **Poussées et couple** : chaque moteur (poussée, couple autour du centre de gravité), le couple axe par
    axe (tangage, lacet, roulis) comparé à ce que les petits propulseurs peuvent compenser (barre rouge
    au-delà de 100 %), les moteurs de levage, les petits propulseurs rangés par rôle. Si la poussée est
    décalée, la poussée « vers l'avant, sans tourner » (celle que le pilotage garde) est donnée aussi. Avec
    la case **Poussées** : une flèche par moteur, la résultante (verte) et une **flèche courbe** du couple
    autour du centre de gravité, dans le sens où il fait tourner le vaisseau (violette : les propulseurs
    compensent ; rouge : trop).
  - **Symétrie gauche-droite** : centre de gravité sur le côté, masses et poussées de chaque côté, et les
    pièces **sans jumelle** en miroir (en orange). Sur le chasseur : le manche et le levier des gaz (c'est
    voulu), et les deux buses de montée, qui ne sont pas tout à fait en miroir (environ 8°).
- **Salle à part** (touche **I**, ou le bouton de la fiche) : ce qui est choisi reste seul, avec ce qui est
  posé dessus ; le reste du vaisseau et le hangar disparaissent, un plateau s'allume dessous. Le tableau
  donne alors les chiffres du morceau seul (masse, centre de gravité, inertie, poussée, surface d'air, le
  vaisseau sans lui). On peut y **poser des pièces** (elles restent dans la salle) et tout analyser.
  **↩ Remettre en place** (I, ou Échap quand rien n'est choisi) : tout revient, avec ce qui a été posé.

### Le jeu dessine le vaisseau construit, contrôle avant le vol (étape 5)
- Le jeu dessine **chaque pièce du plan** : les pièces posées, et aussi celles d'un plan écrit à la main
  (blocs, poutres, plaques, structures, moteurs, propulseurs, roues, surfaces d'air), là où la physique
  les voit. Une **plaque en verre** est une vraie vitre (transparente, sans ombre ; dans le jeu, le
  système de lumière en fait une vitre comme la verrière, qui renvoie la lumière selon l'angle).
- Pour que le PC suive, le jeu **fusionne** les pièces posées de même matière (sous une même charnière) :
  une seule surface à dessiner pour la carte graphique au lieu d'une par pièce (520 petites boîtes :
  172 surfaces au lieu de 1 210). Les lueurs et les jets des moteurs restent à part (ils suivent la poussée).
- Le tableau ingénieur a une 9e tuile, **AVANT LE VOL** : « prêt », « N avertissements » ou « BLOQUÉ »,
  et les images par seconde estimées sur le PC. Un clic ouvre la page du **contrôle avant le vol** :
  - **Vitesse du PC** : ce que la carte graphique dessinera (surfaces, triangles, vitres, comptés comme
    le jeu les dessine) et le calcul des poussées (il grandit avec le nombre de moteurs) → images par
    seconde estimées, à partir du chasseur de départ (environ 60 sur le PC de Gwenaël). En dessous de 20 :
    le vol est **bloqué** ; en dessous de 50 : avertissement. Plus de **500 pièces posées** ou plus de
    **30 m** de long (les limites prévues au début) : avertissement, on peut essayer quand même.
  - **Lumière** : couleur impossible sous une vraie lumière (plus blanche que la neige, plus noire que le
    charbon), vitres, lueurs des moteurs posés (elles brillent mais n'éclairent pas la coque : deux lampes
    seulement), et pièce **devant la verrière** (vue de la place du pilote : elle cache le ciel).
  - **Au sol** (départ devant le hangar) : il tient sur ses roues ? (centre de gravité au-dessus du
    triangle des roues, sinon « il bascule vers l'arrière »…), part du poids sur chaque roue, amortisseur
    qui arriverait en butée, train enlevé.
  - **En vol** : moteur principal, décollage (vertical, ou en roulant avec des ailes), rotation sur les
    trois axes, poussée réduite par un couple. **Symétrie** : pour information.
- **▶ LANCER** : ce qui casserait le jeu (pièce qui flotte, plan avec des erreurs, vaisseau trop lourd pour
  le PC) est refusé ; un simple avertissement ouvre une fenêtre qui l'explique, avec **Voir le détail**,
  **Revenir** et **▶ Lancer quand même**. Le chasseur de départ part tout de suite, comme avant.
  **Jouer** (accueil) passe par le même contrôle (avec **Ouvrir l'atelier**).
- Mesurer la vitesse avec un vaisseau de l'atelier : `-- --mesure --plan user://vaisseaux/<nom>.plan.json`.

### L'armature : poutres, connecteurs, panneaux (étape 6)
- Dans le catalogue, **Armature : tracer des poutres** (tube carré, tube rond, carbone, barre pleine) :
  clic pour le départ, clic pour l'arrivée ; la poutre suivante part du bout de la dernière (**Échap** ou
  clic droit : lâcher le départ ; encore une fois : arrêter). Un bout se pose **sur un connecteur**, **sur
  la coque** (il est alors fixé à cette pièce), **dans le vide** (sur un plan face à la caméra, qui passe
  par le départ) ou **sur une poutre** : elle est coupée là (**connecteur en T**). Grille de 10 cm (Ctrl :
  sans), Maj : le long d'un axe du vaisseau, **M** : symétrie (une poutre qui traverse le milieu est sa
  propre jumelle). Trop courte (moins de 5 cm), trop longue (plus de 25 m) ou en double : refusée.
- Les **connecteurs se fabriquent tout seuls** à chaque bout : leur forme suit les poutres qui s'y croisent
  (embout, manchon, connecteur d'angle avec son angle, en T, en X, de coin, en étoile). C'est une boule
  (creuse, paroi double de celle du tube ; pleine pour une barre pleine) de 1,4 fois la plus grosse poutre.
- **Armature : remplir une zone** (tôle d'aluminium, carbone, vitre, bouclier thermique, surface d'aile) :
  une zone fermée par 3 ou 4 poutres **s'allume en vert** sous la souris, un clic la remplit d'un panneau
  plat (une diagonale coupe un carré en deux triangles ; un quadrilatère pas tout à fait plat devient deux
  triangles). **Remplir toutes les zones libres** d'un coup, ou cliquer une zone déjà remplie pour lui
  donner d'autres réglages.
- **Masses vraies** : tube (carré ou rond) ou barre pleine sur sa longueur utile (d'un connecteur à
  l'autre), boule creuse ou pleine pour le connecteur, plaque pour le panneau (surface × épaisseur ×
  densité), avec leurs inerties. Le tableau ingénieur les compte (« dont armature … kg ») et les analyse
  comme le reste (catégorie **Armature**, fiches, salle à part).
- **G** sur un connecteur le déplace : ses poutres et ses panneaux suivent, son jumeau aussi. Enlever un
  connecteur enlève ses poutres et ses panneaux ; enlever une poutre enlève les panneaux qu'elle borde.
  Les fiches règlent la matière, le profil, la section et la paroi d'une poutre (ou de toutes), la
  matière et l'épaisseur d'un panneau (ou de tous).
- L'armature **tient par ses liens** : un morceau posé sur la coque est tenu, un morceau seul dans le vide
  flotte (refusé au lancement). Posée sur une aile, elle suit l'aile ; posée à la fois sur deux pièces qui
  bougent l'une par rapport à l'autre, elle reste avec le fuselage, et le contrôle avant le vol prévient.
  Les **surfaces d'aile** portent dans l'air comme des ailes ; le reste de la coque construite freine comme
  un fuselage (voir plus bas).

### Construire son vaisseau de A à Z : châssis, puis fuselage, puis pièces (06/12/2026)
- Bouton **A → Z** de l'atelier (il s'ouvre tout seul sur un vaisseau neuf) : le chemin en 4 étapes, avec
  où en est le vaisseau et un bouton par étape. **1. Châssis** : tracer des poutres (acier par défaut).
  **2. Fuselage** : **Habiller le châssis** pose d'un coup une **coque lisse** sur toutes les zones du
  DEHORS (pas les cloisons à l'intérieur : une zone est dehors si, d'un côté, rien de l'armature ne la
  cache) ; ou zone par zone. **3. Pièces** : moteurs, jambes de train, petits propulseurs… **4. Avant le
  vol** : le contrôle.
- Catalogue **Fuselage : habiller le châssis** : coques lisses d'aluminium-lithium, titane, carbone, acier,
  verrière lisse. Un panneau a maintenant une **forme** : plate, ou **lisse**. Lisse : un morceau de coque
  COURBE qui passe par ses connecteurs et se raccorde sans fente à ses voisins (chaque bord est la même
  courbe vue des deux côtés : triangles « PN » de Vlachos, 2001 ; un quadrilatère est une surface de Coons
  tendue entre ses 4 bords). La normale de chaque connecteur est la moyenne de ses panneaux lisses,
  tournés vers l'extérieur ; une cloison intérieure reste plate. Un quadrilatère pas à plat devient une
  belle surface gauche.
- **Masse vraie** de la surface courbe (grille de 16 ou 32 petits triangles × épaisseur × densité) ; le
  milieu bombé de chaque morceau peut **toucher le sol**.
- **L'air voit le fuselage construit** (`scripts/physique/air_coque.gd`) : on mesure sur la vraie forme
  les mêmes grandeurs que pour le chasseur (ombre vue de face, de côté, de dessus ; centre ; nez = où la
  section grandit ; roues posées), et la même loi de l'air s'en sert. Un vaisseau neuf sans le fuselage
  du chasseur n'a plus la traînée du chasseur : la sienne (cockpit, pièces posées, coque). Le chasseur
  ne change pas.
- **Vol vertical d'un vaisseau construit** : sans tuyère orientable, la touche du vol vertical (F) fait
  demander la poussée des gaz vers le haut ; ce sont les moteurs posés vers le bas qui la donnent (la
  répartition des poussées choisit lesquels, comme toujours).
- Captures : `outils/captures_a_z.gd`.

### Les pièces mobiles (étape 7)
- Catalogue **Pièces mobiles** : **charnière motorisée** (un battant qui tourne de 0° à 90°, réglable),
  **vérin** (une tige qui sort), **aile repliable** (repliée à sa base), **jambe de train** (elle rentre
  vers l'avant ou l'arrière ; roue avant qui tourne au choix ; amortisseur réglé pour le poids porté).
  Chacune suit une commande du vaisseau : **ailes**, **train d'atterrissage** ou **vol vertical** (choix
  dans sa fiche).
- **Poser sur une pièce mobile** : une pièce posée sur le battant d'une charnière, la tige d'un vérin, une
  aile repliable… la suit. Une pièce mobile peut en porter une autre (une charnière sur une aile qui se
  replie) : les mouvements s'ajoutent. Avec la symétrie, la jumelle va sur la pièce jumelle.
- **Tout suit, en vol comme dans l'atelier** : les moteurs et propulseurs posés dessus tournent avec,
  les ailes posées dessus portent selon leur nouvelle position, les roues montent et descendent, la masse
  bouge, donc le **centre de gravité et l'inertie** changent. Une pièce qui bouge pousse le vaisseau dans
  l'autre sens (le moment cinétique est gardé : dans le vide, il tourne un peu pendant le mouvement, puis
  s'arrête).
- Bouton **Mouvements ▾** (en haut) : essayer chaque commande dans le hangar (0 ou 1), régler la durée
  d'un mouvement (enregistrée dans le plan), revenir à la pose du hangar. Les fiches des pièces mobiles
  ont aussi leurs boutons **Essayer**. Si une partie passe sous le sol du hangar, un avis le dit.
- Page **Pièces mobiles** (tuile **Centre de gravité**, ou le menu) : la masse emmenée par chaque
  commande, de combien et vers où le centre de gravité bouge, la liste des pièces mobiles. Le contrôle
  avant le vol **avertit** si le centre de gravité bouge de plus de 30 cm, et signale une charnière ou un
  vérin qui ne porte rien.

### La cabine : parois sous pression, air, oxygène, fuites (étape 8)
- La **cabine du pilote** a été mesurée sur le modèle 3D (`outils/plan/cabine_cockpit_v27.py`) : **3,6 m³
  d'air** (sans le pilote ni son siège), tenus par trois parois : la **verrière** (verre feuilleté), la
  **baignoire** du cockpit et le **cadre** de la verrière (aluminium). L'épaisseur de chaque paroi vient de
  sa masse et de sa surface ; sa courbure, du modèle.
- **Ce qui casse une paroi** : une coque courbe casse quand la pression dépasse résistance × épaisseur ÷
  rayon de courbure ; un **panneau plat** de l'armature (fixé sur ses bords) se bombe d'abord comme une
  membrane, puis casse (formules de Roark, grandes flèches ; un panneau est ramené au disque qui fatigue
  autant). Exemple : une tôle d'aluminium de 2 mm et de 1 m de côté tient 125 kPa ; la même en
  aluminium-lithium 170 kPa. Chaque matière a sa résistance, son élasticité, et dit si elle est étanche
  (la céramique du bouclier thermique laisse passer l'air).
- **Marge** = pression qui casse ÷ pression de la cabine : **vert** à ×2 ou plus (règle des structures
  habitées), **orange** de ×1 à ×2, **rouge** sous ×1 (elle casse dans le vide). Le chasseur : verrière
  ×41, baignoire ×9,7, cadre ×11.
- Tuile **CABINE** du tableau ingénieur (avant **AVANT LE VOL**) : pression, volume d'air, la plus faible
  paroi, les jours d'oxygène. Sa page : chaque paroi (matière, épaisseur, courbure, pression qui la
  casse, marge), l'air (4,3 kg à 101,3 kPa), les réserves (20 kg d'oxygène, 30 kg d'azote : 238 jours
  avec le recycleur qui rend 90 % de l'oxygène respiré, 24 jours sans), et ce que ferait un trou. On y
  règle la **pression de la cabine** (20 à 110 kPa ; toujours 21,2 kPa d'oxygène : 70 kPa, c'est comme à
  3 000 m, et ça fatigue moins les parois) et le recycleur. Case **Parois** (en haut) : les parois en
  couleur dans la vue.
- **Volumes fermés de l'armature** : des panneaux qui ferment un volume (chaque bord partagé par deux
  panneaux) font une soute. Sa page peut la **pressuriser** (remplie au départ à la pression de la cabine,
  puis fermée : le régulateur ne sert que la cabine) ; ses panneaux deviennent alors des parois sous
  pression (même calcul, même couleurs). Un panneau enlevé : le volume n'est plus fermé, le contrôle
  le dit.
- **Contrôle avant le vol** (catégorie **Cabine**) : une paroi rouge **avertit** (avec l'altitude où elle
  cède en montant), une paroi orange est signalée, une paroi enlevée ou qui laisse passer l'air aussi
  (« la cabine fuit »).
- **Dans le jeu**, l'air est simulé à chaque pas : masses d'oxygène et d'azote, **régulateur** (il garde
  la pression et l'oxygène, 0,1 kg/s au plus, pris dans les réserves), **soupapes** (trop de pression :
  l'air sort ; pas assez : l'air du dehors entre), le pilote qui respire (0,84 kg d'oxygène par jour).
  Une paroi qui ne tient plus **cède** : le trou fait sa surface, l'air sort par lui à la vitesse du son
  et **pousse le vaisseau** de l'autre côté (vraie force et vrai couple : une verrière qui part, c'est
  environ 2 300 N·s d'un coup). La masse du vaisseau ne change pas (quelques kilos d'air).
- **F4** : la **vanne de la cabine** (20 cm²), pour vider l'air ou le refermer ; elle ne pousse pas (deux
  sorties opposées) et le régulateur s'arrête tant qu'elle est ouverte. Quand l'oxygène manque, le pilote
  a de moins en moins de temps avant de perdre connaissance (**hypoxie**, tables de l'aviation) ; il se
  réveille environ 30 s après le retour de l'oxygène. Sous 6,3 kPa (limite d'Armstrong), l'eau du corps
  bout. Pour l'instant, c'est seulement affiché (pas de pilote qui s'évanouit pour de vrai).
- Le tableau (texte à gauche) a une ligne **CABINE**, l'écran du cockpit montre la pression et
  l'oxygène, et une alarme au centre dit ce qui arrive (paroi qui cède, fuite, vanne ouverte, hypoxie).
  Le **son** des parois suit la vraie différence de pression, et les sons qui passent par l'air du
  cockpit s'éteignent quand la cabine se vide.
- Plus tard : la température et la ventilation, les dégâts et les pannes.

### Les capteurs (étape 10)
- Catalogue **Capteurs** (8 pièces, `scripts/physique/capteurs.gd`) : **accéléromètre 3 axes**, **gyroscope
  3 axes**, **altimètre radar**, **baromètre**, **sonde de Pitot**, **sonde de température de coque**,
  **capteur d'air de la cabine**, **centrale de navigation**. Chacun est une vraie pièce (masse, place,
  orientation) et mesure le vaisseau **là où il est posé**, avec un petit bruit, une plage et une résolution.
  - L'accéléromètre sent ce qui pousse (moteurs, sol, air), pas la gravité : posé au sol il lit +9,81 m/s²
    vers son haut, en orbite 0. Loin du centre de gravité, il sent aussi les rotations (force centrifuge).
  - L'altimètre radar se pose **sous** le vaisseau : il mesure la distance du sol devant sa face (cône de
    45°, 1 500 m), sinon −1. La sonde de Pitot regarde vers l'avant (vitesse indiquée, comme un badin).
  - Axes d'un capteur posé droit : x vers sa droite, y vers son haut, z vers son arrière.
- Chaque mesure a un **nom pour les programmes HELIOS-9** : le type + le numéro de la pièce (radar1, baro1,
  accel1_x, accel1_y, accel1_z, gyro1_x…, pitot1, thermo1, cabine1_p, cabine1_o2, nav1_alt, nav1_vv,
  nav1_v). Sa **fiche** le donne, avec ce qu'il lit au hangar.
- Les **ordinateurs HELIOS-9** les lisent comme les sondes de base : `ask radar1`, puis `if radar1 < 50 …`
  (moteur HEL-Lang 0.17). Ils sont dans la liste des **composants** de l'écran HELIOS-9 (F7) avec leur
  dernière mesure, et dans `appareils.txt`. Le TEST de l'écran utilise ce qu'ils mesurent en ce moment.
- Pas encore : l'électricité (les capteurs marchent sans courant), les blocs logiques (un programme HELIOS-9
  fait ce travail), le capteur de pression de chaque soute.

### L'électronique : boutons, leviers, voyants, fils (étape 9, 09/12/2026)
- Catalogue **Électronique** : **bouton poussoir** (marche tant qu'on appuie), **interrupteur** (un appui :
  marche, un autre : arrêt), **levier** (de 0 à 1, deux touches pour pousser et tirer, il reste où on le met),
  **voyant** (vert, orange, rouge, bleu). Vraies masses (45 g, 450 g, 15 g). Chaque bouton ou levier reçoit
  d'office une touche libre du **pavé numérique** ; on la change dans sa fiche (clic, puis la touche).
- **Vrai courant** (09/12, plan version 6, `scripts/physique/circuits.gd`) : une **batterie** 28 V (catalogue
  Électronique, 25 Ah d'office, 0,4 kg par Ah) ; chaque appareil a ses **bornes** (bouton entrée/sortie, levier
  alim/curseur, voyant +, capteur alim/analogique/alarme/données, ordinateur alim/données, propulseur
  commande/données). Le retour passe par la structure (la masse, 0 V). Les tensions sont calculées avec les lois de
  Kirchhoff : bouton = vrai contact, levier = potentiomètre, voyant = lampe 28 V / 1,2 W, commande d'un propulseur
  10 kΩ (poussée = (U − 2 V) ÷ 22 V), capteur et ordinateur éteints sous 18 V. Chaque fil est en cuivre
  (R = ρ·L/S), a une section (0,35 à 2,5 mm²), un **fusible** qui grille vraiment (I²t) et une couleur.
- **Fils** : choisir un appareil, « Tirer un fil », clic sur un point bleu, ou « Relier à ▾ » ; les bornes sont
  choisies d'office. Sans chemin, un fil suit le **faisceau** (le long de l'axe du vaisseau) ; « Tracer son
  chemin » : clic sur les parois (ou dans le vaisseau) pour chaque point de passage, Retour arrière pour enlever,
  clic droit ou Échap pour finir. Le fil est une **courbe lisse** dessinée en vrai tube de couleur ; la part posée
  sur une aile suit l'aile quand elle bouge. Il pèse son cuivre et sa gaine sur toute sa longueur.
- **HELIOS-9 passe par les câbles** (choix de Gwenaël) : un ordinateur ne voit que les propulseurs et les capteurs
  que ses **câbles de données** atteignent, et s'arrête sans courant. Les vaisseaux existants reçoivent d'office une
  batterie et l'**ordinateur de bord** posé dans la baie d'avionique, avec tous leurs fils (bouton « Câbler
  d'office » de la page Circuits pour un vaisseau neuf).
- Un **capteur** a une sortie **alarme** (le + de son alim quand la mesure passe son seuil, réglé dans sa fiche :
  d'office altimètre radar en dessous de 50 m…) et une sortie **analogique** 0-5 V. Exemple : alarme du radar sous
  le ventre → voyant rouge « sol proche ». Lus 20 fois par seconde, seulement s'ils ont du courant.
- Un propulseur dont la commande est reliée n'obéit plus qu'à elle (il sort du calcul des gaz) ; un programme
  HELIOS-9 qui le prend passe avant.
- Dans le jeu : la touche de chaque bouton et levier (liste en bas de l'aide), ou un **clic** sur un bouton
  depuis le cockpit ; les lampes s'allument avec leur signal ; ligne **CIRCUITS** du tableau.
- Page « Les circuits du vaisseau » (liste ÉLECTRONIQUE), contrôle avant le vol (bouton relié à rien, touche
  prise deux fois…), caméra « drone » et « Place du pilote » (menu Caméra) pour poser sur le tableau de bord.
- Captures : `xvfb-run godot --rendering-driver opengl3 --path . -s outils/captures_electronique.gd -- <dossier>`.
- Dans le jeu, la ligne CIRCUITS dit la batterie (tension, courant, charge) et les fusibles grillés ; la sauvegarde
  du vol garde interrupteurs, leviers, charge et fusibles.
Le visuel (hangar, menus, couleurs, formes des pièces) est provisoire ; la physique est la vraie.


**Chaque appareil a son modèle et sa taille (09/12/2026).** Ordinateur, batterie, bouton, interrupteur, levier,
voyant et chaque capteur ont leur propre dessin. Leur taille se règle (Taille ×0,5 à ×4 pour les commandes ; la masse
pour les ordinateurs et les capteurs) et change ce qu'ils font : un bouton plus gros supporte plus de courant (×2 → 4
fois plus ; à plus du double de ce qu'il supporte, il brûle), un voyant plus gros éclaire plus fort, un levier plus gros
tient mieux sa tension, un ordinateur plus gros a plus de ports de données (2 à 16, 12 appareils par port), un capteur
plus gros mesure plus juste (le radar porte plus loin : 1 500 m à 4 kg, 3 000 m à 16 kg). Chaque appareil a ses
**prises** : rouges pour le courant, bleues pour les données ; les fils partent de la prise et en sortent tout droit.
Propulseurs (09/12) : cinq modèles, chacun avec ses prises et sa poussée réglable (= sa taille) : moteur ionique,
**moteur-fusée** (tuyère en cloche cuivrée, 1,6 kg par kN), moteur de levage, propulseur d'orientation (et un « lourd »
de 15 kN), **micro-propulseur** à gaz froid (0,02 à 1 kN), et comme sur le chasseur : **moteur à tuyère orientable**
(la tuyère pivote vers le bas en vol vertical, angle réglable) et **moteur de levage escamotable** (il descend de son
logement sur deux rails et ne pousse que sorti). La **jambe de train** a aussi ses prises et un contacteur de position :
HELIOS-9 lit `train1` (0 rentré, 1 sorti) et sa borne alarme peut allumer un voyant vert « train sorti ». Les 29 propulseurs et moteurs du chasseur d'origine ont
aussi leurs deux prises, à côté de leur tuyère.
Le contrôle avant le vol prévient d'un bouton trop petit ou d'un ordinateur débordé. Captures :
`outils/captures_appareils.gd`.

### Le catalogue en images, la peinture, le « Sterne » (10/12/2026)

- **Catalogue en images** : chaque pièce à poser a sa petite image (son vrai dessin, `scripts/atelier/vignettes.gd`,
  faite une fois puis gardée dans `user://vignettes/`). Clic : nom et chiffres, bouton « Poser » ; double-clic : poser.
- **Peinture** (bouton « Peinture ▾ ») : une seule couleur pour le fuselage (panneaux et coques lisses posés, et la
  coque du chasseur). Les vitres et la céramique gardent la leur. Seule la couleur du dessin change (ni masse, ni air,
  ni plus de choses à dessiner). Dans le plan : `"peinture": {"couleur": [r, g, b]}`.
- **Sterne** (`vaisseaux/sterne.plan.json`) : un vaisseau fait de A à Z avec les outils de l'atelier
  (`outils/construire_sterne.gd` le refait) : châssis en aluminium-lithium, fuselage lisse, ailes delta et dérives en
  carbone qui portent, 2 moteurs-fusées de 150 kN, 4 moteurs de levage escamotables (vol vertical), 12 petits
  propulseurs, train tricycle, altimètre radar, centrale de navigation, câblage d'office, peinture bleue. Essais en vol
  dans le vrai jeu : `outils/essais_vol_sterne.gd`.

### Les cockpits : 7 tout faits et « Créer un cockpit » (11/12/2026)

- Bouton **« Cockpit ▾ »** dans l'atelier : le cockpit d'origine, 7 cockpits tout faits en images (bulle compacte,
  bulle de chasseur, goutte longue, facettes furtives, panoramique, cabine de navette, grand poste de cargo), et
  **« Créer un cockpit »** : forme (bulle, goutte, facettes, cabine, panoramique), longueur 5 à 10 m, largeur 1,95 à
  3,4 m, hauteur de la verrière, nombre d'arceaux, matière de la coque. Annulable (Ctrl + Z).
- Le cockpit est une vraie coque (`scripts/atelier/cockpits.gd`) : sa masse, son air, ses appuis au sol, le volume
  de la cabine sous pression et l'épaisseur de ses parois viennent de sa forme. Le poste du pilote tient toujours
  dedans (la verrière monte si besoin). Dans le plan : `"cockpit": {"reglages": …, "avant": …}`.
- Le contrôle avant le vol prévient si un gros cockpit fait **partir le vaisseau en travers** au-dessus d'une
  vitesse (trop de surface de côté devant, les petits propulseurs ne tiennent plus). Les dérives du Sterne ont été
  agrandies pour cela.
- Images : `outils/captures_cockpits.gd` ; essai en vol avec un cockpit : `outils/essais_vol_sterne.gd -- <dossier> bulle_chasseur`.

## Commandes
Toutes les commandes se changent dans le jeu : **F2** (ou **Options** sur la manette) ouvre l'écran
de configuration. On clique sur une case (ou on la choisit avec la croix directionnelle puis Croix),
puis on appuie sur la touche, le bouton ou le stick voulu. Les réglages sont sauvegardés tout de suite
(fichier `commandes.cfg` dans le dossier de sauvegarde de Godot) et rechargés à chaque partie.
Sticks et gâchettes sont analogiques : pousser à moitié demande la moitié.

Disposition par défaut :

| Action | Clavier | Manette (PS5) |
|---|---|---|
| plus / moins de poussée | Z / S | R2 / L2 |
| couper la poussée | Espace | Croix |
| tangage (nez en haut / en bas) | flèches haut / bas | stick gauche haut / bas |
| lacet (nez à gauche / à droite) | Q / D | L1 / R1 |
| roulis (pencher à gauche / à droite) | A / E | stick gauche gauche / droite |
| stabilisateur de rotation | T | Triangle |
| pilote auto : garder le cap | K | — |
| pilote auto : s'arrêter | N | — |
| pilote auto : atterrir | L | — |
| ouvrir / replier les ailes | X | croix directionnelle haut |
| sortir / rentrer le train d'atterrissage | G | croix directionnelle bas |
| freins des roues (au sol, maintenir) | Maj | — |
| vue cockpit / vue extérieure | V | pavé tactile |
| vol vertical (décollage / atterrissage) | F | bouton micro |
| zoom pour lire les instruments (maintenir) | B | L3 (enfoncer le stick gauche) |
| pause | P | Carré |
| affichage : épuré → touches → tous les chiffres du vol | H | Rond |
| recommencer / remettre en orbite | R / O | Créer |
| temps ×1, ×10, ×100, ×1000, ×10 000, ×100 000 ; loin des astres ×1 million, ×10 millions | 1 2 3 4 5 6 ; 9 0 | croix directionnelle gauche / droite (moins / plus vite) |
| puissance des moteurs : moins / plus (÷10 / ×10, de ×1 à ×100 000) | 7 / 8 | — (à choisir avec F2) |
| tourner la tête, ou la caméra en vue extérieure (le vaisseau ne bouge pas) | — | stick droit (lâché : la tête revient devant) |
| regarder droit devant | C | R3 (enfoncer le stick droit) |
| projecteur du vaisseau (allumer / éteindre) | J | — (à choisir avec F2) |
| visière du casque : relevée, claire, teintée | U | — (à choisir avec F2) |
| tête qui bouge avec les G (oui / non) | I | — (à choisir avec F2) |
| toile de l'espace : la courbure d'Einstein (oui / non) | Y | — (à choisir avec F2) |
| saut d'essai vers le trou noir Gaia BH1 | M | — (à choisir avec F2) |
| saut d'essai devant le trou de ver (vers Alpha du Centaure) | W | — (à choisir avec F2) |
| retour à l'atelier (recharge l'atelier) | F3 | — (à choisir avec F2) |
| vanne de la cabine : vider l'air / refermer | F4 | — (à choisir avec F2) |
| HELIOS-9 : lancer / arrêter les programmes de l'ordinateur de bord | F6 | — (à choisir avec F2) |
| HELIOS-9 : écran de programmation (le vol continue ; Échap ou F7 pour revenir) | F7 | — (à choisir avec F2) |
| HELIOS-9 : commandes normales / commandes du code (la manette va aux programmes) | F8 | Options + Créer tenus 2 s |
| tests de physique | F1 (Échap pour revenir) | Rond pour revenir |
| configurer les commandes | F2 | Options |

## Ordinateur de bord (pilote automatique)
Il pilote avec les mêmes moteurs et propulseurs que le joueur : il calcule seulement les ordres
(gaz, tangage, lacet, roulis, et une petite force de côté). Toucher une commande de pilotage,
ou couper la poussée, le désactive.
- **Garder le cap (K)** : garde le nez dans la direction qu'il avait à l'activation, même lancé en rotation.
- **S'arrêter (N)** : annule la vitesse par rapport à la planète. Près d'une planète, il passe tout
  seul en vol vertical (la tuyère tourne vers le haut) et se penche, nez en haut, pour pousser contre
  sa vitesse : il ne se retourne jamais. La vitesse verticale et la vitesse horizontale s'annulent en
  même temps (le freinage le plus court). Si le vaisseau monte, il laisse la gravité freiner la montée.
  Il finit immobile, à plat, en vol stationnaire.
- **Atterrir (L)** : comme N, mais il descend ensuite : chute libre, puis freinage au dernier moment avec
  la poussée voulue pour arriver à 1 m/s, train sorti, et se pose à plat. Sous 400 m, il regarde le
  sol : si la pente dépasse 12° (le train en tient 24°), il va d'abord au-dessus de l'endroit assez plat
  le plus proche (jusqu'à 400 m), en restant à 60 m de haut, puis s'y pose. Il surveille la roue la plus
  basse (sur une pente, la roue côté montée touche en premier).
- **Urgence** : si le vol vertical ne peut plus éviter le sol (trop bas, descente trop rapide), il utilise
  un moment les gros moteurs, nez en haut, puis revient au vol vertical.
- **Temps accéléré** : le pilote calcule ses ordres au plus toutes les 0,04 s de temps de jeu, même à
  x1000. Il limite lui-même l'accélération du temps pendant une manœuvre (x100 au plus, x10 sous
  150 m, x1 sous 30 m) ; l'écran affiche « TEMPS x1000 (pilote auto : x100) ».

## Ce qui est simulé
- Vaisseau de 8,5 t (8 535 kg), corps rigide à 6 degrés de liberté (masse, inertie complète 3×3, couples).
  Depuis l'atelier (étape 1), le vaisseau est construit à partir de son **plan**
  (`vaisseaux/chasseur_v27.plan.json`) : la liste de ses pièces, chacune avec sa place, sa matière et sa
  masse. La masse, le centre de gravité et l'inertie sont recalculés à partir des pièces ; le rôle de
  chaque petit propulseur (tourner sur quel axe, ou glisser) est trouvé par le calcul de son couple.
- 5 moteurs arrière de 200 kN (chacun seul pousse 2,4 fois le poids ; ensemble, environ 12 g d'accélération),
  chacun à sa vraie position. 12 petits propulseurs d'orientation de 6 kN (le roulis n'est possible
  qu'avec eux) et 10 buses de 6 kN encastrées dans la coque (freiner, glisser, monter, descendre).
- Calcul automatique des poussées : on demande une poussée et une rotation, et le calcul choisit
  combien chaque propulseur pousse, d'après sa position (moteurs d'un côté plus forts que de l'autre,
  propulseurs d'orientation). Le vaisseau n'est jamais tourné directement.
- Relativité restreinte d'Einstein (étape A du programme « Einstein ») : on ne peut jamais atteindre la
  vitesse de la lumière. La physique suit la « vitesse propre » (γ·v) : le pilote sent toujours la même
  poussée, mais vue de la planète, la vitesse s'approche de c sans jamais l'atteindre. À petite vitesse,
  c'est exactement Newton. Deux horloges à l'écran : celle du pilote retarde quand il va vite (facteur γ)
  et, un tout petit peu, au fond d'un puits de gravité. Les vrais moteurs donnent 12 g (0,9 c en 43 jours
  du pilote) ; touches 7 / 8 : moteurs « imaginaires » jusqu'à ×100 000 (toujours de vraies forces, dont la
  part en plus passe par le centre de gravité). Le ciel (aberration, Doppler) suit la vraie vitesse.
  Étape A2 : planète et lune déformées par l'aberration et colorées par l'effet Doppler.
  Étapes B (gravité d'Einstein, trou noir) et C (trou de ver) : voir plus bas.
- Un repère par système d'étoile (étape A3) : le système du Soleil (la maison : planète, lune, Soleil,
  étoile compagne), Alpha du Centaure A et B (4,37 années-lumière) et Proxima du Centaure (4,25), à leur
  vraie place dans le ciel, avec leur vraie vitesse (32 km/s par rapport au Soleil). Le vaisseau compte
  toujours sa position depuis l'étoile du système où il est : ses nombres restent précis (0,03 mm à 1 UA
  d'Alpha du Centaure, au lieu de 8 m comptés depuis la maison). À mi-chemin entre deux systèmes, il passe
  dans le repère de l'autre par une transformation de Lorentz (position, heure et vitesse). Gravité de
  chaque système (étoiles, et désormais le Soleil et la compagne dans celui de la maison). Ligne REPÈRE à
  l'écran : système, étoile la plus proche, heure de la maison quand on est ailleurs. Entrer dans une
  étoile : le vaisseau brûle. Aller à Alpha du Centaure : puissance ×100 000 (touche 8), gaz à fond, temps
  ×100 000 (touche 6) : environ 25 minutes réelles (si le PC suit le rythme).
- Gravité de Newton calculée en permanence (planète à la vraie taille de la Terre : 6 371 km de rayon, 9,82 m/s² au sol ; Lune de 1 737 km à 384 400 km).
- Gravité de plusieurs astres possible (somme des attractions) et petit couple dû au gradient de gravité :
  laissé seul en orbite, le vaisseau se balance lentement autour de la direction de la planète.
- Vaisseau dessiné d'après le modèle 3D (`modeles/vaisseau/`, exporté de Blender) : les 17 propulseurs
  de la physique sont exactement aux endroits dessinés. Les ailes se replient en 2,5 s et les propulseurs
  posés dessus tournent avec elles (le calcul des poussées en tient compte). Le train sort en 3 s.
  Posé sur le ventre, le train ne peut pas sortir (le sol bloque les jambes).
- Sol : rien n'est bloqué « par magie ». Chaque roue est au bout d'une jambe à ressort-amortisseur
  (idée des points de contact d'Orbiter) : l'amortisseur s'écrase (15 cm à l'avant, 12 cm à l'arrière,
  comme sur le modèle v20) et pousse sur le vaisseau, à l'endroit de la roue. Posé, ils s'écrasent
  d'environ 5 cm, et le modèle 3D les montre écrasés (ressorts compris). Le train encaisse un posé
  jusqu'à 4 m/s ; au-delà l'amortisseur arrive en bout de course et casse. Train rentré, la coque
  (ventre, nez, queue) touche le sol : écrasé au-delà de 3 m/s. Le sol frotte et freine le glissement.
- Rouler au sol (étape 6) : au sol, le lacet tourne aussi la roue avant (jusqu'à 35° à l'arrêt, moins
  en roulant vite, comme les palonniers d'un avion : sinon un virage serré à grande vitesse ferait
  basculer le vaisseau). Depuis le modèle v27, les patins arrière sont remplacés par de vraies roues
  freinées (2,37 m l'une de l'autre). Maj serre les freins des trois roues. C'est le sol qui pousse sur
  les roues : la force ne dépasse jamais l'adhérence des pneus (0,8 × la force qui appuie). Le vaisseau
  roule droit tout seul (train tricycle, comme un avion : plus de tête-à-queue), freine en 4 m depuis
  8 m/s, et roule presque librement sans frein. Frein de parc automatique : posé, presque arrêté
  (moins de 0,3 m/s) et gaz à zéro, les freins se serrent tout seuls ; ils se desserrent quand on remet
  les gaz. Le stabilisateur (T) aide encore au sol (propulseurs + roue avant).
- Temps accéléré près du sol : x100 au plus (au sol, chaque pas est découpé en morceaux de 1/240 s pour
  les ressorts du train ; plus vite, le jeu se figeait). L'écran l'indique : « trop près du sol ».
- Ombre du vaisseau : sur le sol de la planète ET sur celui de la lune (sous 400 m) ; les montagnes de
  la lune peuvent aussi cacher le Soleil au vaisseau.
- Vue cockpit (caméra à l'œil du pilote) ou vue extérieure (caméra qui tourne autour du vaisseau) ;
  l'intérieur du cockpit n'est affiché qu'en vue cockpit.
- Lueurs des moteurs (modèle v19/v20) : chaque sortie s'allume selon la VRAIE poussée de son moteur
  (éteinte à 0, bleue à faible puissance, violette à pleine puissance), avec un jet de lumière dont la
  longueur suit la poussée.
- Vol vertical (F) : deux moteurs de levage de 37,5 kN sortent du ventre à l'avant (trappes puis vérin),
  puis la tuyère du moteur central tourne vers le bas (4 s en tout). Les gaz poussent alors vers le haut,
  au plus 211 kN sans faire basculer le vaisseau (il pèse 84 kN au sol) : de quoi décoller et se poser
  à la verticale. Tout vient de la poussée réelle des moteurs, à leur vraie place.
- Cockpit fonctionnel : levier des gaz (et ses 8 voyants), manche et pédales suivent les commandes ;
  interrupteurs (train, ailes, stabilisateur, couper les gaz) et boutons (temps, pause, vue, aide,
  commandes, remettre en orbite, poignée rouge pour recommencer) bougent quand on les actionne, et on
  peut aussi cliquer dessus à la souris. Les 5 écrans affichent en direct : radar des astres (position,
  distance), état du vaisseau, vitesses / altitude / G, temps, orbite. En vue cockpit, le texte en
  surimpression est caché : tout est sur les écrans.
- **Système de lumière** (étape 8, copié du labo `labo-lumiere/`) : vrai Soleil (environ 127 000 lux),
  planète dessinée en rayons avec son relief (le vaisseau se pose sur ce relief), étoiles réelles, étoile
  compagne, ombres du vaisseau dans le cockpit. L'œil du pilote s'habitue à la lumière comme un vrai œil
  (la nuit, la lampe du cockpit s'allume seule). Casque et visière (touche U), projecteur (J), tête qui
  bouge de quelques centimètres sous les G (I). Si la partie C++ manque, le jeu reprend l'ancien affichage.
  Étape 9 : reflets de la verrière et de la visière (loi de Fresnel), du cockpit, de la planète et du
  Soleil ; les métaux reflètent leur entourage et la lumière rebondit dans le cockpit.
  Vaisseau v25 : écrans, voyants, lueurs et jets des moteurs passent aussi par la lumière (vraie
  luminance en cd/m², vue par l'œil). En vue extérieure, pas de visière (la caméra n'est pas dans le casque).
  Lumière allégée selon la caméra (04/12/2026) : en vue cockpit, seulement les effets de l'œil (halo,
  couronne, image fantôme, vision de nuit) et les reflets qui arrivent dans les yeux (verrière, visière,
  cockpit) ; la coque vue par le pilote ne calcule plus les reflets de son entourage (le Soleil qui brille
  dessus reste). En vue extérieure, c'est une caméra : ni effets de l'œil ni visière, seulement les reflets
  sur la coque (plus de sonde du cockpit). `--mesure` compare avec l'ancien calcul (2 dernières phases) ;
  `lumiere.alleger = false` dans `lumiere_jeu.gd` remet tout partout.
- **Gravité d'Einstein** (programme Einstein, étape B) : la gravité n'est plus une force mais la courbure de
  l'espace-temps (solution exacte de Schwarzschild pour chaque astre). Le vaisseau suit le chemin le plus droit
  de cet espace courbé : à petite vitesse et loin des trous noirs c'est Newton, près d'un astre dense les
  orbites tournent (avance du périhélie), la lumière est déviée deux fois plus que selon Newton, le temps
  ralentit (ligne EINSTEIN des instruments). Vrai trou noir : Gaia BH1 (9,27 Soleils, à 1 560 années-lumière,
  avec son étoile jumelle du Soleil) ; touche M = saut d'essai en orbite à 50 000 km. Près de lui, le ciel est
  vraiment courbé : ombre noire, étoiles repoussées, deux images de chaque étoile, anneau d'Einstein (calcul
  des rayons à l'envers, `scripts/physique/lentille.gd`). L'étoile jumelle éblouit l'œil comme le Soleil : pour
  voir les étoiles courbées, il faut que l'œil s'habitue au noir (sans casque, cockpit à l'ombre). Touche Y :
  la « toile de l'espace », l'entonnoir de Flamm (vraie forme de l'espace autour de l'astre), exagéré quand il
  est trop petit pour être vu (le facteur est affiché), couleur = ralentissement du temps. Passer l'horizon du
  trou noir : on ne revient pas (R pour recommencer).
- **Trou de ver fixe** (programme Einstein, étape C) : un trou de ver d'Ellis (celui d'Interstellar, gorge de
  1 km de rayon) relie un point à 20 000 km de la planète à Alpha du Centaure (à 1,25 UA de son étoile A).
  Il n'attire rien (pas de gravité) : seul l'espace est courbé. Le vaisseau y suit le chemin le plus droit, et ce
  chemin peut passer par la gorge : on ressort 4,37 années-lumière plus loin, avec la même vitesse. Passé à côté,
  il est dévié exactement comme la lumière. Touche W = saut d'essai à 30 km de la gorge, nez vers elle : mettre
  les gaz. Dans la gorge, on voit le ciel d'en face (Alpha du Centaure A au centre quand on est dans l'axe),
  autour, notre ciel déformé et un anneau brillant (la lumière qui a tourné autour de la gorge). Angles de la
  lumière calculés exactement en C++ (intégrales elliptiques, `TrouDeVer`, 0,4 ms quand l'œil bouge).
- **Atmosphère** : la planète a un air comme celui de la Terre (même gravité au sol), calculé avec l'atmosphère
  type de 1976 ; sa gravité baisse plus vite en montant (planète 10 fois plus petite), donc son air monte un peu
  plus haut. L'air tourne avec la planète. Tout passe par de vraies forces, chacune à son endroit
  (`scripts/physique/aerodynamique.gd`) : les 4 ailes (3 bandes chacune, mesurées sur le modèle), les 2 dérives,
  le fuselage (de face, de travers, nez effilé), le train sorti. Portance et traînée changent avec la vitesse
  du son (Mach), l'angle, et l'air très rare de la haute altitude. Ailes en X : le vaisseau est stable en
  tangage, presque neutre en lacet (le stabilisateur T aide). Le nez chauffe à la rentrée (loi de
  Sutton-Graves, rayonnement de la coque) : la température est affichée (ligne COQUE), et la coque rougeoie.
  Dans l'air épais, le temps accéléré est limité (les pas de calcul doivent rester courts). L'orbite de départ
  est à 250 km (à 100 km, l'air la ferait retomber en une heure). Ciel dans le système de lumière
  (`scripts/lumiere/atmosphere.gdshaderinc`) : ciel bleu, aube et coucher orangés, Soleil rouge à l'horizon,
  brume sur le sol lointain, liseré bleu de la planète vue de l'orbite, étoiles atténuées ; le vaisseau reçoit
  un Soleil filtré par l'air et la lumière bleue du ciel.
- Pas de carburant.
- Marqueurs : (o) = direction où l'on va, (x) = direction d'où l'on vient.

## Son (phase 1 du moteur audio)
Un casque est conseillé. On n'entend **que le cockpit**, jamais l'espace : le cockpit est plein d'air
(pressurisé), et les sons du dehors n'y arrivent qu'en faisant vibrer la coque et la verrière. Le son ne fait
que **lire** la physique, il ne la change jamais (un test le vérifie). Tout est calculé, rien n'est enregistré.
- **Dans le vide** : seul ce qui passe par la structure arrive. Grondement des moteurs (son énergie suit la force
  au carré, il perd 1 dB par mètre de structure et 6 dB à l'emplanture d'une aile) ; souffle des petits
  propulseurs ; claquement de leurs vannes quand elles s'ouvrent et se ferment ; « coup » d'un moteur qui
  s'allume ou se coupe (plusieurs variantes, jamais deux fois la même de suite).
- **Dans l'air**, en plus : le bruit des jets (loi de Lighthill : il suit la puissance du jet et la densité de
  l'air ; plus fort derrière le jet que devant ; en vol, le son remonte mal le vent, et plus du tout au-delà de
  Mach 1) et le **souffle** de l'air sur la coque (remous de la couche limite : modèle de Goody, énergie de
  Farabee et Casarella ; air lisse et presque muet à basse vitesse ou très haut ; rien quand l'air est trop rare).
  Tout passe par la paroi (loi de masse : elle arrête bien les aigus ; sa résonance vers 80 Hz fait gronder).
- **Volume** : on calcule le vrai niveau dans le cockpit (en dB), puis 107 dB = plein volume. Au-delà de 95 dB, le
  volume monte 4 fois moins vite (une poussée x100 000 ne fait pas exploser les oreilles).
- **Temps accéléré** : son normal jusqu'à x10, silence au-delà. Pause, écran des touches, vaisseau écrasé :
  silence en 0,1 s. En vue extérieure, on entend toujours le cockpit.
- 24 voix au plus (8 sons continus + 16 sons brefs), un son trop faible ou caché par un autre n'est pas joué.
  Calcul du son : environ 0,2 ms par image (ligne « son » du mode `--mesure`).
- Fichiers : `scripts/son/` (`moteur_audio.gd` = le chef d'orchestre, `capteurs.gd` = le seul qui lit la
  physique, `moteurs_son.gd`, `fluides_son.gd`, `sol_son.gd`, `chocs.gd`, `egaliseur.gd` = l'égaliseur de Godot
  refait en calcul pour que le volume soit exact, `synthese.gd` = fabrication des boucles), `sons/` (boucles de secours).
- Refabriquer les sons (même graine = même son) :
  `godot --headless --path . --script res://outils/generateur_sons.gd`
- Tests du son : `godot --headless --path . res://scenes/tests_son.tscn`
- Extraits à écouter, sans lancer le jeu :
  `godot --headless --path . --script res://outils/extraits_son.gd -- <dossier>`

## Son (phase 2 : sons fabriqués en direct)
- Les sons continus (grondement des moteurs, souffle des petits propulseurs, souffle de l'air, bruit des jets) ne
  sont plus des boucles enregistrées : la partie C++ (`SyntheSon`, dans `labo-lumiere/cpp/src/synthe_son.cpp`) les
  fabrique **en direct** dans le fil audio de Godot, 48 000 fois par seconde. Le son ne se répète donc jamais, et sa
  couleur suit exactement le spectre calculé par la physique, dans 30 tiers d'octave (25 Hz à 20 kHz).
- Deux voix : **structure** (moteurs + petits propulseurs, par les panneaux du cockpit) et **air** (souffle + jets, par
  la verrière). 60 fois par seconde, `moteur_audio.gd` leur donne l'énergie voulue dans chaque bande ; le C++ y glisse
  doucement par blocs de 5 ms (jamais de marche d'escalier, donc pas de craquement). Le niveau qui sort = le niveau
  calculé (test, à 0,3 dB près).
- **Résonances des panneaux** (`scripts/son/resonances.gd`) : en grave, le plancher, les parois, le tableau de bord
  et la cloison arrière (aluminium de 2 à 3 mm) vibrent à leurs fréquences propres (plaques de Kirchhoff, perte
  1 %). Les 32 plus graves sont de petits résonateurs : ils mettent un peu de temps à monter et à s'éteindre, comme
  une vraie tôle. Plus haut (au-delà de ~300 Hz), elles se chevauchent et le son redevient un bruit lisse.
- Le grondement monte un peu en fréquence avec la poussée (comme la boucle de la phase 1 ; vrai modèle du moteur :
  phase 6), avec un léger battement de 2 à 10 Hz.
- Coût : environ 1 % d'un cœur du processeur (ligne « son fabriqué en direct » du mode `--mesure`).
- Tests : niveaux et couleur exacts, résonances, détecteur de craquements, **10 minutes de vol sans un seul
  craquement** (vide, sol, haute altitude, gaz coupés net, vannes, pause, x10, x100), et démarrages / arrêts dans le
  vrai fil audio.
- Ancienne version (boucles de la phase 1), en secours ou pour comparer : lancer avec `-- --son-boucles`
  (aussi pour l'outil des extraits). Sans la partie C++, le jeu reprend tout seul les boucles.

## Son (phase 3 : le sol, les chocs, les vannes, les vérins)
- **Tous les sons brefs sont fabriqués en direct** (demande de Gwenaël) : plus aucun fichier enregistré. Pour
  chaque choc, `scripts/son/chocs.gd` écrit la « recette » de la pièce frappée (ses fréquences propres, leur durée
  de résonance, leur force, les rebonds), et la partie C++ `ChocsSon` (`labo-lumiere/cpp/src/chocs_son.cpp`) la fait
  sonner dans le fil audio. 16 chocs à la fois au plus ; plein, le moins important s'éteint en 30 ms. Deux chocs
  ne sont jamais identiques (endroit frappé, pièce, force tirés à chaque fois).
- **Chocs par l'énergie** (idée de Gwenaël) : ce qui frappe a une masse et une vitesse ; la pièce frappée absorbe
  l'énergie ½ m v² en se déformant, et une part repart en son : +10 dB quand l'énergie est 10 fois plus grande. La
  matière donne le timbre (caoutchouc sourd, acier qui sonne, aluminium de la coque, roche) ; la vitesse donne la
  durée du contact (loi de Hertz : plus vite = plus bref = plus aigu).
- **Au sol** (« prises » ajoutées dans `_forces_sol`, en lecture seule : la physique ne change pas, un test le
  vérifie) : pneu qui touche (et crisse s'il ne tournait pas), amortisseur en bout de course ou qui se détend,
  coque qui tape et qui racle, cailloux projetés par les roues, roulement des pneus (grave qui monte avec la
  vitesse), dérapage (crissement vers 1 kHz), freins (frottement, disque qui chante), clic des freins.
- **Vérins** : train, ailes, roue avant, tuyères : départ, pompe qui siffle et huile qui coule pendant la course,
  arrêt, verrou qui claque au bout (« clac-clac »).
- Vannes des petits propulseurs et allumage / coupure des moteurs : mêmes sons qu'avant, maintenant fabriqués
  en direct.
- 3 voix continues (structure, air, sol) + 16 chocs. Coût au pire (tout à pleine charge, `--mesure`) : environ
  2,5 % d'un cœur du processeur dans le cloud ; GDScript : environ 0,2 ms par image.
- Sans la partie C++ (ou avec `-- --son-boucles`) : pas de sons brefs ni de sons du sol, seulement les boucles.
- Extraits à écouter : `outils/extraits_son.gd` (extraits 5 à 7 : se poser et freiner, train et ailes, sur le ventre).

## Son (phase 4 : la tension des pièces, la poussière de l'espace, le côté des sons)
- **Charges de chaque pièce** (`scripts/son/charges.gd`, 120 fois par seconde, lecture seule) : 16 attaches (ailes,
  réacteurs, moteur central, dérives, jambes du train, verrière, nez), avec les vraies forces de la physique
  (principe de d'Alembert : moteurs, air, sol, gravité de marée, rotation). La résistance de chaque pièce vient des
  cas de calcul des avions (ressource à 9 g, pleine poussée x1,25, posé à 3 m/s, cabine à 1,33 fois sa pression…)
  × 1,5. Pleine poussée normale : 0,53 de la rupture pour les supports des réacteurs.
- **Craquements** (`scripts/son/tension_son.gd`, émission acoustique) : une pièce craque quand sa charge dépasse
  tout ce qu'elle a déjà connu (effet Kaiser). Chaque pièce a été « éprouvée » à 0,67 de sa rupture avant le premier
  vol : un vaisseau en bon état ne craque donc qu'en surcharge (moteurs x10, atterrissage plus dur que 3 m/s, air trop
  dense à trop grande vitesse). Aussi : relâchements (charge qui tombe d'un coup), tics de la coque qui chauffe ou
  refroidit (un tic par 1,5 degré), et « chant » de la structure quand la charge varie.
- **Poussière et gaz de l'espace** (`scripts/son/poussiere_son.gd`, idée de Gwenaël) : vrais grains (flux de Grün près
  du Soleil, grains de l'espace entre les étoiles), vent solaire, gaz entre les étoiles, et un nuage inventé autour de
  la planète. Chaque grain a sa masse et sa vitesse ; l'énergie (γ − 1) m c² devient du son sur la verrière ou la
  coque. En orbite : de rares « tic » ; à 0,5 c : une pluie ; à 0,9 c : un souffle continu et quelques gros coups.
- **Côté des sons** (`scripts/son/cote_son.gd`, demande de Gwenaël) : chaque moteur, chaque petit propulseur et
  chaque pièce qui chante a sa place. Le son arrive par la coque, depuis le point de fixation : les parois de son côté
  vibrent plus fort, la tête fait de l'ombre à l'autre oreille dans les aigus, un son venu de derrière perd un peu
  d'aigus. La partie C++ donne à chaque tiers d'octave sa part à gauche. Si le pilote tourne la tête, le son reste
  à sa place dans le cockpit. Les sons brefs aussi.
- Extraits à écouter : 8 à 16 (virage serré, montée hors de l'air, coque qui refroidit, orbite, 0,5 c, 0,9 c,
  propulseur gauche puis droite, moteurs x10, atterrissage dur).

## Son (phase 5 : l'air en détail)
Tout est dans `scripts/son/air_son.gd` ; la physique n'est que lue (nouvelles « prises » en lecture seule dans
`aerodynamique.gd` : angle d'attaque, vitesse, surface et corde de chaque bande d'aile et de chaque dérive, part
« molécules isolées » de l'air).
- **Le train qui siffle** : derrière chaque jambe, l'air se détache en tourbillons à f = 0,2 × U / D (Strouhal) ; la
  force qui va et vient rayonne comme un petit haut-parleur (loi de Curle, coefficients mesurés en soufflerie selon le
  nombre de Reynolds : sifflement pur à petite vitesse, souffle grave après la « crise de traînée »). Les roues font
  un souffle plus grave. Son pur dans la voix air (il tremble un peu).
- **Les trappes qui grondent** : au-dessus d'un puits ouvert, l'air ondule et résonne aux fréquences de Rossiter
  (puits de 1 m à 100 m/s : 37 et 85 Hz). Puits du train et des moteurs de levage.
- **Tremblement transsonique** (Mach 0,75 à 1,3) : le choc va et vient sur les ailes qui portent, ~9 fois par
  seconde (balancement au hasard) ; il passe par l'emplanture, donc on l'entend du côté de l'aile qui tremble.
- **Décrochage** : au-delà de ~15°, chaque bande d'aile décroche avec SON air (en roulis, une seule aile peut décrocher :
  on l'entend de son côté).
- **Onde de choc sur la verrière** (au-delà de Mach 1,1, rentrée) : le petit décollement d'air devant la verrière bat ;
  une coque chaude épaissit la couche d'air, le grondement devient plus grave.
- **Fondu vers le silence** : tout s'efface avec la part « fluide » de l'air (la même que la physique). Les molécules
  isolées ne s'entendent pas (calculé : moins d'un milliardième de newton sur 1 m² de coque).
- Réglages à valider à l'écoute : chemin par la structure des ailes (−25 dB), double paroi sous le ventre (−15 dB).
- Extraits à écouter : 17 à 21 (train qui sort, transsonique, décrochage puis aile gauche, Mach 2, rentrée).

## Son (phase 6 : l'intérieur des moteurs ioniques)
Un **modèle inventé, pour le son seulement** (`scripts/son/ionique_son.gd`) : la physique ne connaît que la poussée
de chaque moteur ; il n'y a ni carburant ni pièce en plus. On donne au vaisseau un petit « intérieur » de moteur à plasma
façon Star Wars (jet de 3 000 m/s), qui suit de vraies lois là où elles existent :
- **Le réacteur qui bourdonne** (derrière le pilote) : 110 Hz et ses harmoniques (le fer des transformateurs s'allonge
  deux fois par période). Un peu au repos, plus fort quand les moteurs tirent (2,3 GW pour les cinq à fond : ½ F v
  ÷ 65 %), et un peu plus grave (−3 %) ; il creuse un instant quand on remet les gaz, remonte quand on coupe.
- **Les bobines qui sifflent** : pour pousser plus fort, il faut un champ plus fort (B ∝ √poussée) ; l'onduleur suit le
  courant, les bobines vibrent au double : un sifflement qui monte avec √poussée (2,4 kHz à fond, levage plus aigu).
  Chaque moteur a le sien, réglé à quelques millièmes près : ils battent doucement entre eux. Le champ part AVANT la
  poussée (0,12 s) ; à la coupure, le courant s'écoule en 0,9 s : le sifflement redescend en glissant.
- **La chambre à plasma qui gronde** : le gaz s'ionise par vagues (« respiration » des propulseurs de Hall,
  √(v_gaz × v_ions) / 2πL ≈ 190 Hz). Les parois chauffent en quelques secondes : le grondement monte lentement (×1,4)
  et redescend quand le moteur refroidit. Le grondement large des moteurs (phase 1) suit la même hauteur.
- **Allumage détaillé** : « clac » du contacteur (il rebondit), sifflement qui part du grave, puis « whoomp » du plasma
  avec ses étincelles et sa bouffée de gaz ~40 ms après ; à la coupure, le contacteur se rouvre quand le champ est
  retombé (avec un petit arc).
- Chaque son garde son côté (moteur d'aile gauche à gauche, réacteur au milieu derrière) : la partie C++ donne
  maintenant un côté à chacun de ses 24 sons purs (`SyntheSon.regler_raies`). Un son pur qui tombe sur une résonance
  d'un panneau du cockpit sonne plus fort (`Resonances.reponse`).
- Le modèle avance au rythme de la physique (rien en pause, ×10 en temps accéléré). Niveaux réglés « à l'oreille ».
- Extraits à écouter : 22 à 26 (allumage puis coupure, paliers de poussée, aile gauche puis droite, chambre qui
  chauffe, vol vertical).

## HELIOS-9 (les ordinateurs du vaisseau)
Le dossier `helios9/` contient HELIOS-9, fait par Gwenaël avec Arena IA : le langage HEL-Lang des
ordinateurs du vaisseau, son moteur en C++ (qui fait foi) et un éditeur web gardé comme modèle. Voir
`helios9/LISEZMOI.md` ; tests : `npm test` et `npm run test:cpp` dans `helios9/`.

**Dans le jeu (étape E)** : le moteur C++ est dans l'extension « lumiere » et le vaisseau a un ordinateur,
l'« ordinateur de bord », dont les appareils sont ses 29 propulseurs (noms de l'atelier, liste dans
`appareils.txt`).
- **F6** lance tous les programmes `.program` du dossier
  `%APPDATA%\Godot\app_userdata\Jeu spatial\helios9\programmes` ; **F6** encore les arrête.
  Au premier F6, le dossier reçoit le programme d'exemple `tangage.program`.
- Le **stick gauche** (ou les flèches) est le joystick des programmes (`ask x`, `ask y`), les lettres et
  chiffres tenus sont leurs touches. 60 ticks par seconde de jeu ; temps accéléré limité à x100.
- Un propulseur nommé dans un programme n'est plus touché par le calcul automatique des poussées (ni par
  le pilote automatique) jusqu'à F6 : aucune compensation. L'état s'affiche dans un petit cadre à droite de l'écran.
- Les choix provisoires de l'étape E sont les points 32 à 43 de `helios9/LISEZMOI.md`.

**L'écran HELIOS-9 (étape F)** : l'éditeur des programmes, un écran à part comme l'atelier, avec la
disposition et les couleurs de l'éditeur web d'Arena (explorateur, onglets, éditeur coloré avec numéros de
ligne, terminal, TEST · UPLOAD · RUN · STOP).
- **À l'accueil**, bouton « HELIOS-9 · PROGRAMMES » : le vaisseau est au hangar (ordinateur hors ligne) ; on
  écrit et on essaie avec TEST (10 s au plus, le stick gauche de la manette est le joystick).
- **En vol, F7** : l'écran se pose par-dessus le vol, qui CONTINUE (02/12) ; UPLOAD installe sur le vrai
  ordinateur de bord et le programme tourne tout de suite. RUN relance, STOP arrête.
- **Commandes du code** (Options + Créer tenus 2 s, ou F8) : la manette ne pilote plus le vaisseau ; son stick
  gauche est le joystick des programmes et ses boutons sont des touches (`while "croix" pressed`). Le pilote
  automatique (K, N, L) reste prioritaire sur les propulseurs ; les programmes continuent de tourner.
- **Catalogue des versions** (03/12) : chaque UPLOAD est sauvegardé, avec un numéro selon la part du code
  changé (v1, v1.25, v1.5, v2…). Un clic sur le numéro d'un fichier montre ses versions ; en choisir une la
  réinstalle. À la partie suivante, l'ordinateur de bord retrouve ses programmes, arrêtés (RUN ou F6). Un
  catalogue par vaisseau, dans `user://helios9/catalogues/`.
- **Plusieurs ordinateurs** (03/12, les bases) : la liste « Calculateur » de l'écran HELIOS-9 en ajoute
  (« ordinateur 2 » en 166.016.901…) et choisit celui où vont UPLOAD, RUN et STOP. Chacun voit tous les
  propulseurs ; leurs programmes se parlent avec `send … to <adresse>`.
- **Ordinateurs posés dans l'atelier** (04/12) : catalogue de l'atelier, catégorie « Calculateurs » →
  « Ordinateur HELIOS-9 » (12 kg, ou compact 4 kg ; masse réglable 2 à 80 kg). Il pèse sa masse dans le vaisseau,
  a son adresse sur le réseau (ordinateur_1 → 166.016.801, ordinateur_2 → 166.016.802… : elle ne change pas quand
  on en enlève un autre) et sa fiche la montre. Au vol, il est dans la liste « Calculateur » (marqué ▣) avec
  l'ordinateur de bord, voit tous les propulseurs et parle aux autres. Pas encore relié à l'électricité (en pause).
  Captures : `outils/captures_atelier_ordinateurs.gd`.
- Les fautes sont marquées en rouge pendant qu'on écrit (vérifiées par le moteur C++). Ctrl+S enregistre,
  Ctrl+Entrée lance le TEST, Ctrl+/ commente. Choix provisoires : points 44 à 50 de `helios9/LISEZMOI.md`.
- Tests : `godot --headless --path . res://scenes/tests_helios9.tscn`.

**Les mesures (étape G)** : avec 100 ordinateurs, même le pire cas (un calcul sans fin sur chacun) tient en
environ 5 ms par tick dans le cloud (un tick dure 16,7 ms). Mesurer sur ce PC : ouvrir
`scenes/mesure_helios9.tscn` puis F6, ou `-- --mesure-helios9 --quitter` en ligne de commande ; le tableau va dans
`%APPDATA%\Godot\app_userdata\Jeu spatial\helios9\mesures-pc.md`. Choix provisoires : points 51 à 55 de
`helios9/LISEZMOI.md`.

## La galaxie

La galaxie entière est simulée par ses lois (`scripts/galaxie/galaxie.gd`) : disque mince et épais, bras spiraux,
bulbe, halo d'étoiles et halo de matière noire ; gravité (Miyamoto-Nagai + Hernquist + NFW : 233 km/s au Soleil,
un tour en ≈ 216 millions d'années) ; mouvement des étoiles (épicycles de Lindblad). Les étoiles sont fabriquées
à la demande par cubes de 10 pc à partir d'une GRAINE (même graine = mêmes étoiles) : masses de Kroupa, âge, vie
de l'étoile (naine rouge… géante, naine blanche, étoile à neutrons, trou noir), étoiles doubles.
- Graine 0 = la Voie lactée : le Soleil à sa vraie place, les vraies étoiles visibles (catalogue de Yale) et nos
  systèmes réels gardés ; pas d'étoile inventée visible à l'œil nu depuis la maison ni à moins de 4,3 al.
- Autre graine = une autre galaxie inventée (taille, masse, bras, place de la maison).
- Accueil : bouton GALAXIE (Voie lactée, graine, ou au hasard à chaque partie ; gardé dans partie.cfg).
- En vol, F9 : la carte de la galaxie (`scripts/galaxie/carte_galaxie.gd`), de la galaxie entière jusqu'à
  quelques années-lumière (molette, glisser, clic sur une étoile). « Choisir comme destination » : l'étoile
  devient un vrai système (`reperes.ajouter_etoile_galaxie` : repère, gravité, lumière ; ligne DESTINATION au
  tableau) ; « Saut d'essai » : en orbite autour d'elle tout de suite (comme M pour le trou noir).
- Vraies étoiles proches (Voie lactée) : catalogue HYG v4.1 (`scripts/galaxie/etoiles_hyg.bin`, 17 707 étoiles :
  toutes celles visibles à l'œil nu et toutes celles à moins de 25 pc), converti par `outils/convertir_hyg.py`.
  Elles sont sur la carte, avec leur vraie distance, et on peut y aller. Données : HYG Database, David Nash
  (astronexus), licence CC BY-SA 4.0 — https://github.com/astronexus/HYG-Database.
- Le ciel loin de la maison (`scripts/galaxie/ciel_galaxie.gd`, `ciel_jeu.gd`) : quand on s'éloigne de plus d'une
  demi-année-lumière, le ciel est recalculé depuis la galaxie (étoiles jusqu'à la magnitude 6,5 et lueur de la
  Voie lactée vue d'où on est), en arrière-plan, sans arrêter le jeu.
- Idée de Gwenaël : la zone est préparée d'avance là où va le vaisseau (sa vitesse × 20 s). Lentement, on prépare
  une boule de 15 pc autour ; très vite (proche de la lumière), seulement une petite zone (2 pc) sur la route.
- Les planètes des autres étoiles (`scripts/galaxie/planetes.gd`) : chaque étoile reçoit son système par la graine
  (nombre, distances, masses, eau, rotation) ; le reste est déduit par les lois : taille selon la masse (Chen et
  Kipping), température (lumière reçue, albédo, effet de serre réglé sur la Terre et Vénus), air gardé ou perdu
  (rivage cosmique), enveloppe d'hydrogène arrachée près de l'étoile, eau liquide entre gel et ébullition, géantes
  surtout au-delà de la ligne des glaces, même face tournée vers l'étoile quand elle est proche. Visibles dans la
  fiche F9 et, après un saut, en points brillants dans le ciel (`reperes.regler_planetes`). Pas encore de sol
  ni de gravité propre (étape suivante). Captures : `outils/captures_planetes.gd`.
- Les lunes (`planetes.gd`, `_lunes`) : seulement entre la limite de Roche et 0,4 rayon de Hill ; quelques grosses lunes
  régulières autour des géantes (masse totale ≈ 1/10 000 de la planète, comme Jupiter et Saturne) plus des petites ;
  une grosse lune après un choc géant pour 1 rocheuse sur 4 environ ; aucune autour d'une planète qui montre la même
  face à son étoile. Air des lunes par la même règle (des « Titan » existent). Dans le ciel : les lunes de la planète
  la plus proche.
- F10 : la carte du système (`scripts/galaxie/carte_systeme.gd`, idée de Gwenaël) : vue de dessus, orbites, planètes,
  lunes, vaisseau, zoom du système entier jusqu'aux lunes, fiche de chaque astre. Aussi « Voir son système » sur la
  carte F9 (n'importe quelle étoile), et F11 : l'écran du milieu du cockpit passe du radar à la carte.
  Captures : `outils/captures_carte_systeme.gd`.
- Y aller (étape 3 des planètes) : bouton « Y aller » sur la fiche d'une planète (F10) = saut d'essai en orbite.
  Dans sa sphère d'influence, le vaisseau compte depuis la planète (`reperes.gd`, `entrer_planete`, comme pour la Lune) :
  sa gravité, sa rotation, son sol (le même dessin en rayons que la Terre, `ArbreLumiere.regler_aspect` : montagnes
  ×9,81/g, couleurs selon le type), son air (`scripts/physique/air_planete.gd` : troposphère qui refroidit de 0,6·g/cp,
  stratosphère à T_éq/2^¼) et son ciel (`Planetes.optique` : Rayleigh selon P/kT et le gaz, poussières, brumes, nuages).
  L'étoile principale prend la place « Soleil » de la lumière, avec sa couleur et son éclat. La Terre et la Lune sont
  cachées pendant ce temps. Géantes : pas de sol (niveau de 1 bar), écrasé sous 200 bars. Limites : pas encore
  de nuages ni de lumière diffusée plusieurs fois (Vénus et Titan trop sombres au sol).
  Captures : `outils/captures_aller_planete.gd`.
- Continents et mers (étape 4 des planètes) : sur une planète qui a de l'eau (mers et continents, monde-océan, planète
  gelée), la croûte est coupée en 10 à 40 plaques (`ArbreLumiere.regler_mers`, `continent()`) : continents hauts, fonds
  4,5 km plus bas ; là où elles se heurtent, chaînes (continent-continent), cordillères et fosses (océan sous continent),
  arcs d'îles (océan-océan) ; là où elles s'écartent, dorsales et rifts ; points chauds = chaînes d'îles. Les détails
  d'avant restent, plus forts dans les montagnes, plus doux au fond. Le niveau de la mer vient de l'eau de la planète
  (`Planetes.profondeur_eau` : un tiers de son eau en surface) : l'eau remplit les creux jusqu'à ce volume. Dessin :
  coins sous la mer posés sur une surface plate, couleur de l'eau selon la profondeur (le fond se voit près des plages),
  reflet du ciel (Fresnel) et du Soleil (vaguelettes de Cox et Munk) dans `planete.gdshader` ; plages ; banquise sur
  une planète gelée (un sol pour la physique). Physique (`vaisseau_physique._forces_eau`) : poussée d'Archimède,
  freinage de l'eau et des vagues, écrasé si on entre dans l'eau à plus de 5 × la limite de la coque sur le sol.
  La Terre de la maison ne change pas. Captures : `outils/captures_mers.gd`.
- Climat, rivières, lacs (étape 5 des planètes) : grille de 80 × 80 cases par face (`climat_planete.inl`,
  `ArbreLumiere.regler_climat`) : température, pluie selon le vent, écoulement vers la mer ; rivières creusées dans le
  vrai sol (largeur et profondeur selon le débit, méandres), lacs (salés sans sortie), ruisseaux et étangs de près,
  couleurs du sol par biome. Le vaisseau flotte sur les lacs et rivières (`vaisseau_physique.eau_locale`).
  Captures : `outils/captures_climat.gd`.
- Forêts (étape 6 des planètes) : de vrais arbres sur une grille fixe de la planète (`arbres_planete.inl`,
  `ArbreLumiere.arbres_autour` : un arbre au plus par case de 7 m, selon la forêt du lieu, la pente et l'eau), le pied
  sur le vrai sol. Dessin (`scripts/forets/`) : trois MultiMesh (conifères, feuillus, tropicaux), 5 000 arbres au plus
  dans 350 m, refaits sur un fil de calcul tous les 60 m, rien au-dessus de 1 500 m. Physique
  (`vaisseau_physique._forces_arbres`) : les troncs sont durs (écrasé au-delà de la limite de la coque) ; un arbre
  dans lequel `poser_au_sol` place le vaisseau est ignoré. Captures : `outils/captures_arbres.gd`.
- Crevasses (étape 7 des planètes) : sur les glaciers (gel toute l'année et assez de neige), la glace qui coule vers
  le bas se fend en rangs de crevasses en travers de l'écoulement (`crevasses_planete.inl`) : 0,5 à 4 m de large,
  10 à 30 m de profond, plus nombreuses quand la pente augmente ; parois de glace bleue. Creusées dans le vrai sol
  (dessin, physique, roues). Captures : `outils/captures_crevasses.gd`.
- Captures : `xvfb-run godot --rendering-driver opengl3 --path . --script res://outils/captures_galaxie.gd -- <dossier>`.
- Tests : `godot --headless --path . res://scenes/tests_galaxie.tscn`.

## Vitesse d'affichage (fil « 20 i/s », 04/12/2026)
- **Fusion des pièces immobiles** (`scripts/fusion_statique.gd`) : au lancement du vol, les surfaces du vaisseau et du
  cockpit de même matière et de même parent sont dessinées d'un seul coup (chaque sommet garde sa couleur, son métal,
  sa rugosité). Même image, environ un tiers d'ordres de dessin en moins. Ce qui bouge, s'allume ou se clique reste à
  part. `-- --mesure --sans-fusion` mesure l'ancien dessin.
- **Calcul des poussées repris** quand les ordres n'ont pas changé depuis le pas précédent (résultat identique).
- **Écrans du cockpit à tour de rôle** : toujours 10 fois par seconde chacun, mais un seul par image.
- **Profil** (cloud ou PC) : `godot --path . res://outils/profil/profil_rendu.tscn -- --depart hangar|orbite`
  (options `--sans Planete,Etoiles,vaisseau,ombres,moitie`, `--capture <préfixe>`) : ordres de dessin, triangles,
  temps des scripts et de la physique, par vue.
- **Idées acceptées par Gwenaël le 05/12** :
  - *Profondeur aux coins des triangles* : vaisseau, cockpit et verrière ne calculent plus leur profondeur
    logarithmique pour chaque pixel (`profondeur_log_clip`, dans `vertex()`) ; la carte graphique saute les
    pixels cachés avant de les colorier. Mêmes formes à l'écran (captures comparées).
  - *Rotation lissée* : l'orientation affichée est prise entre les deux derniers pas de physique
    (`orientation_affichee`, au plus 1/120 s de retard). La physique ne change pas. `--sans-lissage` : l'ancien affichage.
  - *Une seule zone d'ombre près du sol* (50 m en cockpit, 80 m dehors) au lieu de deux (0-200 m) : le vaisseau
    n'est plus dessiné deux fois de plus pour les ombres (au hangar en cockpit : 375 → 214 ordres de dessin).
    Le bout des très longues ombres du soir s'efface. `--ombre-2-zones` : l'ancien réglage.
  - Refusée : résolution automatique jusqu'à 50 % (elle reste à 70 % au plus bas).

## Organisation
- `scripts/physique/vaisseau_physique.gd` : toute la physique (indépendante de l'affichage). Elle ne connaît
  que des lois : le vaisseau lui-même vient de son plan.
- `scripts/atelier/` : le plan d'un vaisseau (`plan.gd` : lecture, vérification, sous-ensembles, masse,
  centre de gravité, inertie) et le catalogue des matières et des types de pièces (`catalogue.gd`).
  `vaisseaux/` : les plans (celui du chasseur de départ). `outils/plan/` : comment refaire le plan à
  partir du modèle Blender. `scripts/tests_atelier.gd` : ses tests (`res://scenes/tests_atelier.tscn`).
  L'écran de l'atelier : `atelier.gd` (scène `scenes/atelier.tscn`, avec la salle à part), `analyse.gd`
  (tableau ingénieur, catégories, recherche, fiches, pages d'analyse : masses, poussées, symétrie), `camera_atelier.gd`, `hangar.gd` (hangar embelli le 06/12) et `style.gd` (visuel provisoire).
  `pieces_toutes_faites.gd` : les pièces à poser (réglages, masse, dessin) ; `edition.gd` : les changements
  du plan (poser, symétrie, régler, enlever, annuler / refaire, enregistrer).
  `controle_vol.gd` : le contrôle avant le vol (vitesse du PC, lumière, au sol, en vol, cabine, symétrie).
  `outils/captures_atelier.gd`, `captures_atelier_etape3.gd` à `captures_atelier_etape8.gd` : captures
  d'écran de l'atelier et du départ.
- `scripts/dessin_vaisseau.gd` : le dessin du vaisseau d'après son plan (modules enlevés cachés, chaque
  pièce du plan dessinée, pièces posées fusionnées dans le jeu, compte des surfaces et triangles) ; le
  même dans l'atelier et dans le jeu.
- `scripts/accueil.gd` (scène `scenes/accueil.tscn`, scène de départ) : l'écran d'accueil.
  `scripts/partie.gd` : ce qui passe d'un écran à l'autre (vaisseau choisi, lieu de départ).
- `scripts/modele_vaisseau.gd` : le modèle 3D suit la physique (ailes, train, trappes, tuyère,
  amortisseurs) ; partagé par le jeu et l'atelier.
- `scripts/physique/atmosphere.gd` et `aerodynamique.gd` : l'air de la planète et ce qu'il fait au vaisseau.
- `scripts/physique/vie_a_bord.gd` : la cabine (étape 8 de l'atelier) : parois sous pression, volumes fermés
  de l'armature, air, régulateur, réserves, fuites qui poussent, oxygène du pilote.
- `scripts/physique/reperes.gd` : les systèmes d'étoile, leurs repères et les transformations de Lorentz entre eux.
- `scripts/physique/lentille.gd` : Einstein B, la lumière courbée par un trou noir (tables pour le ciel et les étoiles).
- `scripts/einstein/toile.gd` : Einstein B, la « toile de l'espace » (touche Y).
- `scripts/physique/trou_de_ver.gd` : Einstein C, le trou de ver (trajet du vaisseau, lumière, touche W) ; calcul de la lumière en C++ (`labo-lumiere/cpp/src/trou_de_ver.cpp`).
- `scripts/jeu.gd` : affichage (modèle 3D, vues, animation des ailes et du train), instruments.
- `modeles/vaisseau/` : le vaisseau (`vaisseau_exterieur.glb`), le cockpit (`cockpit.glb`) et les positions
  des propulseurs. Pour une nouvelle version du modèle, il suffit de remplacer ces fichiers (mêmes noms).
- `scripts/commandes.gd` : touches du clavier et de la manette (disposition par défaut, sauvegarde).
- `scripts/ecran_touches.gd` : l'écran de configuration des commandes (F2).
- `scripts/lumiere/` : le système de lumière, copie exacte de `labo-lumiere/scripts/lumiere/` (un test le vérifie : on le change dans le labo, puis on recopie).
- `scripts/lumiere_jeu.gd` : branche le système dans le jeu (Soleil, planète, lampes, visière, posemètre de l'œil).
- `scripts/helios9/ordinateurs_bord.gd` : HELIOS-9 dans le jeu (l'ordinateur de bord, ses appareils, F6) ;
  `scripts/helios9/catalogue.gd` : le catalogue des versions de chaque vaisseau ;
  `scripts/helios9/ecran_helios9.gd` (+ `style_helios9.gd`, `coloration_hel.gd`, `scenes/helios9.tscn`) : l'écran de
  programmation (accueil, F7) ; `scripts/tests_helios9.gd` : ses tests (`res://scenes/tests_helios9.tscn`) ;
  `scripts/helios9/mesure_helios9.gd` (+ `scenes/mesure_helios9.tscn`, programmes dans `scripts/helios9/mesures/`) :
  les mesures du moteur sur ce PC ;
  `scripts/helios9/programmes/` : les programmes d'exemple. Le langage lui-même est en C++ (`helios9/engine-cpp/`,
  classe Godot `Helios9` dans `labo-lumiere/cpp/src/helios9.cpp`).
- `scripts/tests_physique.gd` : les tests automatiques (F1).
- `scripts/son/`, `sons/`, `outils/` : le son (voir « Son » plus haut) ; `scripts/tests_son.gd` : ses tests.
- `shaders/` : surface de la planète et ciel étoilé.
