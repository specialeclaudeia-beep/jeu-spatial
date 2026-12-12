extends RefCounted
## Atelier, étape 3 : les PIÈCES TOUTES FAITES qu'on pose sur le vaisseau (moteurs, propulseurs, boîtes,
## réservoirs, poutres, plaques, ailes). Chacune a des RÉGLAGES (poussée, dimensions, matière…) ; ses
## pièces pour la physique (masse, poussée, surface d'air) et son dessin sont fabriqués à partir d'eux.
##
## Dans le plan du vaisseau (scripts/atelier/plan.gd), une pièce posée est un « ensemble » :
##   {"id": "moteur_ionique_1", "type": "ensemble", "modele": "moteur_ionique", "nom": "…",
##    "reglages": {"poussee_kn": 200}, "position": […], "rotation_deg": […], "miroir_x": false,
##    "fixe_a": "Aile_bas_gauche", "articulation": "aile_bas_gauche", "symetrique": "moteur_ionique_2",
##    "pieces": [ … fabriquées par pieces() … ]}
## La physique ne lit que les « pieces » (comme pour toute pièce du plan) : elle n'a pas besoin de ce fichier.
##
## Repère d'une pièce toute faite : comme le vaisseau (−Z = avant, +Y = haut, +X = droite), en mètres.
## « attache » dit comment elle se pose sur une surface :
##   - "garde" : elle garde son orientation (un moteur pousse toujours vers l'avant) et vient toucher la
##     surface par le côté ;
##   - "y", "x", "z" : son axe local +Y (+X, +Z) suit la normale de la surface (un propulseur souffle vers
##     l'extérieur, une plaque se couche sur la surface, une aile part de la coque, une poutre en sort).
## Le dessin est PROVISOIRE (formes simples), la physique non. Pas de carburant : la masse ne change pas.
##
## Étape 9 : l'ÉLECTRONIQUE (bouton, levier, voyant : « electronique » dans le modèle). Leur morceau
## « contact » (type bouton, levier ou voyant) est ce que les fils relient (section « circuits » du plan,
## scripts/physique/circuits.gd). Un réglage « touche » ({cle, nom, touche: true}) est une touche du clavier
## écrite comme dans scripts/commandes.gd (« p:4194439 » : la touche 1 du pavé numérique). Ces pièces n'ont
## pas de jumelle, même en symétrie : ce sont des commandes, une seule suffit.
##
## Étape 7 : les PIÈCES MOBILES (charnière, vérin, aile repliable, jambe de train) ont leurs propres
## articulations (articulations()), écrites dans l'ensemble : {"articulations": [{"id": "mouvement", …}]}.
## Leurs morceaux qui bougent disent « articulation » : "mouvement" (le plan en fait « charniere_1/mouvement »,
## portée par la pièce mobile sur laquelle la charnière est posée, s'il y en a une). Une pièce posée SUR une
## pièce mobile va sur sa partie qui bouge (porte()) : une aile posée sur le battant d'une charnière tourne
## avec lui. Les morceaux sont écrits dans la pose 0 de leur articulation (charnière à 0°, vérin rentré,
## aile ouverte, train sorti) : « angle_pose_deg » / « progression_pose ».

const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")

## Masse par kilonewton de poussée (moteur ionique) : 200 kN → 900 kg (les moteurs du chasseur pèsent
## 400 à 2 000 kg chacun avec leur carénage). Puissance électrique d'un jet ionique à 3 000 m/s :
## P = poussée × vitesse du jet / 2 (pour information : l'électricité viendra plus tard).
const KG_PAR_KN_IONIQUE := 4.5
const VITESSE_JET := 3000.0
const KG_PAR_KN_PROPULSEUR := 2.0
const KG_PAR_KN_LEVAGE := 3.0
const KG_PAR_KN_FUSEE := 1.6      # (09/12) moteur-fusée à tuyère en cloche : léger pour sa poussée (Merlin ≈ 0,6 ; avec ses tuyaux)
const KG_PAR_KN_MICRO := 4.0
const KG_PAR_KN_ORIENTABLE := 4.0  # (09/12) moteur à tuyère orientable (dont 25 % pour la tuyère et son pivot)      # (09/12) micro-propulseur à gaz froid : vanne + petite buse
const KG_PAR_M2_AILE := 27.0   # ailes du chasseur : 355 kg pour 13 m²

const G0 := 9.80665              # m/s² : la charge d'une jambe de train est un poids sur la Terre
const KG_ROUE_PAR_M3 := 1960.0  # roue + pneu (≈ 25 % d'un disque d'acier plein) : 58 kg pour 50 cm de diamètre
const COMMANDES_MOBILES := ["ailes", "train", "vertical"]

const MATIERES_STRUCTURE := ["aluminium_lithium", "aluminium", "titane", "acier", "composite_carbone"]
const MATIERES_PLAQUE := ["aluminium_lithium", "aluminium", "titane", "acier", "composite_carbone",
	"verre_aluminosilicate", "ceramique"]

## Les modèles. Réglage : {cle, nom, unite, min, max, pas, defaut, decimales} ou {cle, nom, choix, defaut}.
const MODELES := {
	"moteur_ionique": {"nom": "Moteur ionique", "attache": "garde",
		"description": "Moteur principal. Plus il pousse, plus il est gros et lourd (4,5 kg par kN).",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée", "unite": "kN", "min": 50.0, "max": 600.0, "pas": 10.0,
			"defaut": 200.0, "decimales": 0}]},
	"moteur_levage": {"nom": "Moteur de levage", "attache": "garde",
		"description": "Moteur qui pousse vers le haut (vol vertical, décollage sur place).",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée", "unite": "kN", "min": 10.0, "max": 120.0, "pas": 2.5,
			"defaut": 37.5, "decimales": 1}]},
	"moteur_fusee": {"nom": "Moteur-fusée", "attache": "garde",
		"description": "Moteur principal à tuyère en cloche (chambre, pompe, tuyère cuivrée) : plus léger que l'ionique pour la même poussée (1,6 kg par kN). Sa poussée est sa taille.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 20.0, "max": 2000.0, "pas": 10.0,
			"defaut": 300.0, "decimales": 0}]},
	"moteur_orientable": {"nom": "Moteur à tuyère orientable", "attache": "garde",
		"description": "Moteur principal dont la tuyère pivote vers le bas (comme le moteur central du chasseur) : poussée vers l'avant en vol normal, vers le haut en vol vertical. Sa poussée est sa taille.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 30.0, "max": 400.0, "pas": 10.0,
			"defaut": 150.0, "decimales": 0},
			{"cle": "angle_deg", "nom": "Tuyère tournée de", "unite": "°", "min": 10.0, "max": 110.0, "pas": 5.0, "defaut": 90.0, "decimales": 0},
			{"cle": "commande", "nom": "Commande", "choix": COMMANDES_MOBILES, "defaut": "vertical"}]},
	"moteur_aile_chasseur": {"nom": "Moteur d'aile du chasseur", "attache": "garde",
		"description": "Le réacteur des ailes du chasseur, dessiné comme sur lui. Entier, sur un mât (à poser sous une aile ou sur la coque), ou en demi-moteur comme sur ses ailes : deux moitiés (une par aile) font un moteur quand les ailes se ferment. Sa poussée est sa taille (moteur entier).",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 50.0, "max": 600.0, "pas": 10.0,
			"defaut": 200.0, "decimales": 0},
			{"cle": "forme", "nom": "Forme", "choix": ["entier", "demi", "sur_mat"], "defaut": "entier"}]},
	"moteur_central_chasseur": {"nom": "Moteur central du chasseur", "attache": "garde",
		"description": "Le moteur central du chasseur, dessiné comme sur lui : sa tuyère en trois anneaux tourne vers le bas (chaque anneau prend sa part) pour pousser vers le haut en vol vertical. Sa poussée est sa taille.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 50.0, "max": 600.0, "pas": 10.0,
			"defaut": 200.0, "decimales": 0},
			{"cle": "angle_deg", "nom": "Tuyère tournée de", "unite": "°", "min": 10.0, "max": 110.0, "pas": 5.0, "defaut": 90.0, "decimales": 0},
			{"cle": "commande", "nom": "Commande", "choix": COMMANDES_MOBILES, "defaut": "vertical"}]},
	"levage_escamotable": {"nom": "Moteur de levage escamotable", "attache": "garde",
		"description": "Moteur de levage qui descend de son logement sur deux rails (comme ceux du chasseur) : il ne pousse que sorti, en vol vertical. Sa poussée est sa taille.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 10.0, "max": 120.0, "pas": 2.5,
			"defaut": 37.5, "decimales": 1},
			{"cle": "course_m", "nom": "Descend de", "unite": "m", "min": 0.1, "max": 1.0, "pas": 0.02, "defaut": 0.32, "decimales": 2}]},
	"micro_propulseur": {"nom": "Micro-propulseur", "attache": "y",
		"description": "Tout petit propulseur à gaz froid (une vanne et une buse) : pour tourner doucement et se placer au centimètre près. Il souffle vers l'extérieur.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée (sa taille)", "unite": "kN", "min": 0.02, "max": 1.0, "pas": 0.01,
			"defaut": 0.2, "decimales": 2}]},
	"propulseur": {"nom": "Propulseur d'orientation", "attache": "y",
		"description": "Petit propulseur posé sur la coque : il souffle vers l'extérieur. Son rôle (tourner, glisser) est trouvé par le calcul du couple.",
		"reglages": [{"cle": "poussee_kn", "nom": "Poussée", "unite": "kN", "min": 1.0, "max": 20.0, "pas": 0.5,
			"defaut": 6.0, "decimales": 1}]},
	"aile": {"nom": "Aile", "attache": "x",
		"description": "Aile plate en composite carbone : elle porte et freine dans l'air (27 kg par m²).",
		"reglages": [{"cle": "envergure_m", "nom": "Envergure", "unite": "m", "min": 0.5, "max": 8.0, "pas": 0.1,
			"defaut": 2.5, "decimales": 1},
			{"cle": "corde_m", "nom": "Corde (largeur)", "unite": "m", "min": 0.3, "max": 4.0, "pas": 0.1,
			"defaut": 1.4, "decimales": 1}]},
	"poutre": {"nom": "Poutre", "attache": "z",
		"description": "Barre pleine de section carrée : elle sort de la surface où on la pose.",
		"reglages": [{"cle": "matiere", "nom": "Matière", "choix": MATIERES_STRUCTURE, "defaut": "aluminium_lithium"},
			{"cle": "longueur_m", "nom": "Longueur", "unite": "m", "min": 0.2, "max": 15.0, "pas": 0.1, "defaut": 2.0,
			"decimales": 1},
			{"cle": "section_m", "nom": "Section", "unite": "m", "min": 0.04, "max": 0.6, "pas": 0.01, "defaut": 0.12,
			"decimales": 2}]},
	"plaque": {"nom": "Plaque", "attache": "y",
		"description": "Plaque pleine (panneau de coque, cloison, bouclier) couchée sur la surface.",
		"reglages": [{"cle": "matiere", "nom": "Matière", "choix": MATIERES_PLAQUE, "defaut": "aluminium_lithium"},
			{"cle": "longueur_m", "nom": "Longueur", "unite": "m", "min": 0.1, "max": 10.0, "pas": 0.1, "defaut": 1.5,
			"decimales": 1},
			{"cle": "largeur_m", "nom": "Largeur", "unite": "m", "min": 0.1, "max": 10.0, "pas": 0.1, "defaut": 1.0,
			"decimales": 1},
			{"cle": "epaisseur_m", "nom": "Épaisseur", "unite": "m", "min": 0.002, "max": 0.2, "pas": 0.001,
			"defaut": 0.01, "decimales": 3}]},
	"boite": {"nom": "Boîte d'équipement", "attache": "y",
		"description": "Équipement compté comme une boîte pleine de la masse choisie (ordinateur, batterie, lest…).",
		"reglages": [{"cle": "masse_kg", "nom": "Masse", "unite": "kg", "min": 5.0, "max": 3000.0, "pas": 5.0,
			"defaut": 150.0, "decimales": 0},
			{"cle": "largeur_m", "nom": "Largeur", "unite": "m", "min": 0.2, "max": 4.0, "pas": 0.05, "defaut": 0.8,
			"decimales": 2},
			{"cle": "hauteur_m", "nom": "Hauteur", "unite": "m", "min": 0.1, "max": 3.0, "pas": 0.05, "defaut": 0.45,
			"decimales": 2},
			{"cle": "longueur_m", "nom": "Longueur", "unite": "m", "min": 0.2, "max": 6.0, "pas": 0.05, "defaut": 1.0,
			"decimales": 2}]},
	# --- étape 7 : pièces mobiles ---
	"charniere": {"nom": "Charnière motorisée", "attache": "y", "porte": "mouvement",
		"description": "Un battant qui tourne autour d'un axe, mû par une commande (0 et 1 : deux angles). Ce qu'on pose sur le battant tourne avec lui.",
		"reglages": [{"cle": "commande", "nom": "Commande", "choix": COMMANDES_MOBILES, "defaut": "ailes"},
			{"cle": "angle_0_deg", "nom": "Angle à 0", "unite": "°", "min": -180.0, "max": 180.0, "pas": 5.0, "defaut": 0.0, "decimales": 0},
			{"cle": "angle_1_deg", "nom": "Angle à 1", "unite": "°", "min": -180.0, "max": 180.0, "pas": 5.0, "defaut": 90.0, "decimales": 0},
			{"cle": "longueur_m", "nom": "Longueur", "unite": "m", "min": 0.1, "max": 3.0, "pas": 0.05, "defaut": 0.5, "decimales": 2}]},
	"verin": {"nom": "Vérin", "attache": "y", "porte": "tige",
		"description": "Une tige qui sort et rentre tout droit (0 : rentrée, 1 : sortie). Ce qu'on pose sur son plateau monte et descend avec lui.",
		"reglages": [{"cle": "commande", "nom": "Commande", "choix": COMMANDES_MOBILES, "defaut": "vertical"},
			{"cle": "course_m", "nom": "Course", "unite": "m", "min": 0.05, "max": 3.0, "pas": 0.05, "defaut": 0.5, "decimales": 2},
			{"cle": "diametre_m", "nom": "Diamètre", "unite": "m", "min": 0.04, "max": 0.5, "pas": 0.01, "defaut": 0.12, "decimales": 2}]},
	"aile_repliable": {"nom": "Aile repliable", "attache": "x", "porte": "pli",
		"description": "Aile qui se replie à sa base (commande des ailes : 1 = ouverte, 0 = repliée). Dans le hangar, les ailes sont repliées.",
		"reglages": [{"cle": "envergure_m", "nom": "Envergure", "unite": "m", "min": 0.5, "max": 8.0, "pas": 0.1,
			"defaut": 2.5, "decimales": 1},
			{"cle": "corde_m", "nom": "Corde (largeur)", "unite": "m", "min": 0.3, "max": 4.0, "pas": 0.1,
			"defaut": 1.4, "decimales": 1},
			{"cle": "angle_repliee_deg", "nom": "Angle replié", "unite": "°", "min": -150.0, "max": 150.0, "pas": 5.0,
			"defaut": 90.0, "decimales": 0}]},
	"jambe_train": {"nom": "Jambe de train", "attache": "garde", "porte": "pivot",
		"description": "Jambe avec sa roue et son amortisseur, qui rentre en tournant (commande du train : 1 = sortie, 0 = rentrée). L'amortisseur est réglé pour le poids qu'elle porte.",
		"reglages": [{"cle": "hauteur_m", "nom": "Hauteur", "unite": "m", "min": 0.3, "max": 3.0, "pas": 0.05, "defaut": 1.0, "decimales": 2},
			{"cle": "rayon_roue_m", "nom": "Rayon de la roue", "unite": "m", "min": 0.1, "max": 0.6, "pas": 0.01, "defaut": 0.25, "decimales": 2},
			{"cle": "charge_t", "nom": "Poids porté", "unite": "t", "min": 0.2, "max": 30.0, "pas": 0.1, "defaut": 3.0, "decimales": 1},
			{"cle": "rentree", "nom": "Rentre vers", "choix": ["avant", "arriere"], "defaut": "avant"},
			{"cle": "orientable", "nom": "Roue qui tourne", "choix": ["non", "oui"], "defaut": "non"}]},
	# --- 04/12/2026 : les ordinateurs HELIOS-9 (langage HEL-Lang, scripts/helios9/) ---
	"ordinateur": {"nom": "Ordinateur HELIOS-9", "attache": "y",
		"description": "Ordinateur de bord qui fait tourner des programmes HEL-Lang (écran HELIOS-9 : F7 en vol, ou depuis l'accueil). Il a son adresse sur le réseau du vaisseau (send … to 166.016.8xx) et parle aux autres ordinateurs. Il lui faut du courant (un fil de la batterie vers sa borne « alim » : il consomme 2 W par kg) et des câbles de données (borne « bus ») vers chaque propulseur qu'il commande et chaque capteur qu'il lit : il ne voit que ce qui lui est relié.",
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 2.0, "max": 80.0, "pas": 1.0,
			"defaut": 12.0, "decimales": 0}]},
	# --- 04/12/2026, étape 10 : les CAPTEURS (scripts/physique/capteurs.gd : ce qu'ils mesurent, leurs noms HEL) ---
	"accelerometre": {"nom": Capteurs.TYPES["accelerometre"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["accelerometre"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.1, "max": 5.0, "pas": 0.05,
			"defaut": 0.5, "decimales": 2}, {"cle": "mesure", "nom": "Mesure sur ses sorties", "choix": ["x", "y", "z"], "defaut": "y"},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "m/s²", "min": -157.0, "max": 157.0, "pas": 1.0, "defaut": 30.0, "decimales": 1},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "au_dessus"}]},
	"gyroscope": {"nom": Capteurs.TYPES["gyroscope"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["gyroscope"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.1, "max": 5.0, "pas": 0.05,
			"defaut": 0.6, "decimales": 2}, {"cle": "mesure", "nom": "Mesure sur ses sorties", "choix": ["x", "y", "z"], "defaut": "x"},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "°/s", "min": -400.0, "max": 400.0, "pas": 1.0, "defaut": 90.0, "decimales": 0},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "au_dessus"}]},
	"altimetre_radar": {"nom": Capteurs.TYPES["altimetre_radar"]["nom"], "attache": "y", "capteur": true,
		"description": Capteurs.TYPES["altimetre_radar"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 1.0, "max": 15.0, "pas": 0.5,
			"defaut": 4.0, "decimales": 1},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "m", "min": 0.0, "max": 1500.0, "pas": 1.0, "defaut": 50.0, "decimales": 0},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "en_dessous"}]},
	"barometre": {"nom": Capteurs.TYPES["barometre"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["barometre"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.05, "max": 2.0, "pas": 0.05,
			"defaut": 0.3, "decimales": 2},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "kPa", "min": 0.0, "max": 120.0, "pas": 0.5, "defaut": 50.0, "decimales": 1},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "en_dessous"}]},
	"pitot": {"nom": Capteurs.TYPES["pitot"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["pitot"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.3, "max": 5.0, "pas": 0.5,
			"defaut": 1.2, "decimales": 1},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "m/s", "min": 0.0, "max": 1500.0, "pas": 5.0, "defaut": 100.0, "decimales": 0},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "au_dessus"}]},
	"thermometre": {"nom": Capteurs.TYPES["thermometre"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["thermometre"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.02, "max": 1.0, "pas": 0.05,
			"defaut": 0.1, "decimales": 2},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "°C", "min": -150.0, "max": 2000.0, "pas": 10.0, "defaut": 1000.0, "decimales": 0},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "au_dessus"}]},
	"capteur_cabine": {"nom": Capteurs.TYPES["capteur_cabine"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["capteur_cabine"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 0.1, "max": 2.0, "pas": 0.05,
			"defaut": 0.4, "decimales": 2}, {"cle": "mesure", "nom": "Mesure sur ses sorties", "choix": ["p", "o2"], "defaut": "p"},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "kPa", "min": 0.0, "max": 200.0, "pas": 0.5, "defaut": 70.0, "decimales": 1},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "en_dessous"}]},
	"centrale_navigation": {"nom": Capteurs.TYPES["centrale_navigation"]["nom"], "attache": "garde", "capteur": true,
		"description": Capteurs.TYPES["centrale_navigation"]["description"],
		"reglages": [{"cle": "masse_kg", "nom": "Taille (sa masse)", "unite": "kg", "min": 2.0, "max": 30.0, "pas": 0.5,
			"defaut": 9.0, "decimales": 1}, {"cle": "mesure", "nom": "Mesure sur ses sorties", "choix": ["alt", "vv", "v", "tangage", "roulis"], "defaut": "alt"},
			{"cle": "seuil", "nom": "Seuil de la sortie alarme", "unite": "", "min": -20000.0, "max": 1000000.0, "pas": 10.0, "defaut": 1000.0, "decimales": 0},
			{"cle": "alarme", "nom": "Alarme quand la mesure est", "choix": ["en_dessous", "au_dessus"], "defaut": "en_dessous"}]},
	# --- étape 9 : électronique ---
	"batterie": {"nom": "Batterie 28 V", "attache": "garde", "electronique": true,
		"description": "Batterie au lithium du réseau de bord (28 V, comme les avions). Sa borne + alimente les boutons, les leviers, les capteurs et les voyants par des fils ; le retour du courant passe par la structure du vaisseau (la masse). Elle se vide quand on tire du courant (pas encore de générateur pour la recharger).",
		"reglages": [{"cle": "capacite_ah", "nom": "Capacité", "unite": "Ah", "min": 2.0, "max": 200.0, "pas": 1.0, "defaut": 25.0, "decimales": 0}]},
	"bouton": {"nom": "Bouton", "attache": "y", "electronique": true,
		"description": "Bouton du tableau de bord : un vrai contact entre sa borne « entrée » et sa borne « sortie ». Amène le + de la batterie sur l'entrée, et un fil de la sortie vers un propulseur ou un voyant. Poussoir : le contact se ferme tant qu'on appuie ; interrupteur : un appui ferme, un autre ouvre ; poussoir qui coupe : il ouvre le contact quand on appuie. Dans le jeu : sa touche, ou un clic dessus depuis le cockpit.",
		"reglages": [{"cle": "mode", "nom": "Fonctionnement", "choix": ["poussoir", "interrupteur", "poussoir_coupe"], "defaut": "poussoir"},
			{"cle": "taille", "nom": "Taille", "unite": "×", "min": 0.5, "max": 4.0, "pas": 0.1, "defaut": 1.0, "decimales": 1},
			{"cle": "touche", "nom": "Touche", "touche": true, "defaut": ""}]},
	"levier": {"nom": "Levier", "attache": "y", "electronique": true,
		"description": "Levier qu'on pousse ou qu'on tire avec deux touches (comme une manette des gaz) : c'est un potentiomètre de 5 kΩ. Sa borne « alim » reçoit le + de la batterie, son « curseur » donne une tension de 0 à 28 V selon sa position, qui reste où on l'a mise. Relié à un propulseur, il règle sa poussée.",
		"reglages": [{"cle": "course_s", "nom": "Temps de 0 à 1", "unite": "s", "min": 0.2, "max": 10.0, "pas": 0.1, "defaut": 2.0, "decimales": 1},
			{"cle": "taille", "nom": "Taille", "unite": "×", "min": 0.5, "max": 4.0, "pas": 0.1, "defaut": 1.0, "decimales": 1},
			{"cle": "touche_plus", "nom": "Touche : pousser", "touche": true, "defaut": ""},
			{"cle": "touche_moins", "nom": "Touche : tirer", "touche": true, "defaut": ""}]},
	"voyant": {"nom": "Voyant", "attache": "y", "electronique": true,
		"description": "Petite lampe du tableau de bord (28 V, 1,2 W : elle tire 43 mA). Elle brille selon la tension qui arrive sur sa borne + : pleinement à 28 V, faiblement à 5 V, pas du tout sans courant.",
		"reglages": [{"cle": "couleur", "nom": "Couleur", "choix": ["vert", "orange", "rouge", "bleu"], "defaut": "vert"},
			{"cle": "taille", "nom": "Taille", "unite": "×", "min": 0.5, "max": 4.0, "pas": 0.1, "defaut": 1.0, "decimales": 1}]},
	"reservoir": {"nom": "Réservoir", "attache": "garde",
		"description": "Réservoir d'eau ou d'air pour la vie à bord (pas de carburant : les moteurs n'en ont pas besoin).",
		"reglages": [{"cle": "volume_l", "nom": "Volume", "unite": "L", "min": 20.0, "max": 5000.0, "pas": 10.0,
			"defaut": 400.0, "decimales": 0},
			{"cle": "contenu", "nom": "Contenu", "choix": ["eau", "air"], "defaut": "eau"}]},
}

## Ce que contient un réservoir : masse volumique (kg/m³) et masse de l'enveloppe (kg par m² de paroi).
const CONTENUS := {
	"eau": {"nom": "eau", "densite": 1000.0, "paroi_kg_m2": 12.0},
	"air": {"nom": "air comprimé à 300 bar", "densite": 357.0, "paroi_kg_m2": 45.0},
}

## Les pièces proposées dans le catalogue de l'atelier : [catégorie, nom, modèle, réglages].
const PROPOSITIONS := [
	["Moteurs", "Moteur ionique petit (100 kN)", "moteur_ionique", {"poussee_kn": 100.0}],
	["Moteurs", "Moteur ionique moyen (200 kN)", "moteur_ionique", {"poussee_kn": 200.0}],
	["Moteurs", "Moteur ionique gros (400 kN)", "moteur_ionique", {"poussee_kn": 400.0}],
	["Moteurs", "Moteur de levage (37,5 kN)", "moteur_levage", {}],
	["Moteurs", "Moteur de levage escamotable (37,5 kN)", "levage_escamotable", {}],
	["Moteurs", "Moteur à tuyère orientable (150 kN)", "moteur_orientable", {}],
	["Moteurs", "Moteur-fusée (300 kN)", "moteur_fusee", {}],
	["Moteurs", "Moteur d'aile du chasseur (200 kN)", "moteur_aile_chasseur", {}],
	["Moteurs", "Demi-moteur d'aile du chasseur (comme sur ses ailes)", "moteur_aile_chasseur", {"forme": "demi"}],
	["Moteurs", "Moteur d'aile du chasseur sur mât (200 kN)", "moteur_aile_chasseur", {"forme": "sur_mat"}],
	["Moteurs", "Moteur central du chasseur, tuyère qui tourne (200 kN)", "moteur_central_chasseur", {}],
	["Moteurs", "Moteur-fusée gros (1 000 kN)", "moteur_fusee", {"poussee_kn": 1000.0}],
	["Petits propulseurs", "Propulseur d'orientation (6 kN)", "propulseur", {}],
	["Petits propulseurs", "Propulseur d'orientation lourd (15 kN)", "propulseur", {"poussee_kn": 15.0}],
	["Petits propulseurs", "Micro-propulseur à gaz froid (0,2 kN)", "micro_propulseur", {}],
	["Ailes", "Aile (2,5 × 1,4 m)", "aile", {}],
	["Structure", "Poutre", "poutre", {}],
	["Structure", "Plaque de coque", "plaque", {}],
	["Structure", "Bouclier thermique (céramique)", "plaque", {"matiere": "ceramique", "epaisseur_m": 0.05}],
	["Équipements", "Boîte d'équipement", "boite", {}],
	["Équipements", "Réservoir d'eau (400 L)", "reservoir", {}],
	["Équipements", "Réservoir d'air (400 L)", "reservoir", {"contenu": "air"}],
	["Calculateurs", "Ordinateur HELIOS-9 (12 kg)", "ordinateur", {}],
	["Calculateurs", "Ordinateur HELIOS-9 compact (4 kg)", "ordinateur", {"masse_kg": 4.0}],
	["Capteurs", "Accéléromètre 3 axes", "accelerometre", {}],
	["Capteurs", "Gyroscope 3 axes", "gyroscope", {}],
	["Capteurs", "Altimètre radar (sous le vaisseau)", "altimetre_radar", {}],
	["Capteurs", "Baromètre", "barometre", {}],
	["Capteurs", "Sonde de Pitot (vers l'avant)", "pitot", {}],
	["Capteurs", "Sonde de température de coque", "thermometre", {}],
	["Capteurs", "Capteur d'air de la cabine", "capteur_cabine", {}],
	["Capteurs", "Centrale de navigation", "centrale_navigation", {}],
	["Pièces mobiles", "Charnière motorisée (0° → 90°)", "charniere", {}],
	["Pièces mobiles", "Vérin (50 cm)", "verin", {}],
	["Pièces mobiles", "Aile repliable (2,5 × 1,4 m)", "aile_repliable", {}],
	["Pièces mobiles", "Jambe de train (3 t)", "jambe_train", {}],
	["Pièces mobiles", "Jambe de train avant, roue qui tourne", "jambe_train", {"orientable": "oui", "charge_t": 1.5, "hauteur_m": 0.9}],
	["Électronique", "Batterie 28 V (25 Ah)", "batterie", {}],
	["Électronique", "Bouton poussoir", "bouton", {}],
	["Électronique", "Interrupteur (un appui : marche, un autre : arrêt)", "bouton", {"mode": "interrupteur"}],
	["Électronique", "Poussoir qui coupe (appuyé : arrêt)", "bouton", {"mode": "poussoir_coupe"}],
	["Électronique", "Levier (potentiomètre, 0 à 28 V)", "levier", {}],
	["Électronique", "Voyant", "voyant", {}],
]

## Étape 9 : masses des pièces de l'électronique (fiches techniques d'avions) : un bouton poussoir lumineux
## de tableau de bord pèse 30 à 60 g, un petit levier avec son capteur de position 300 à 600 g, un voyant
## 10 à 20 g.
const MASSE_BOUTON := 0.045
const MASSE_LEVIER := 0.45
const MASSE_VOYANT := 0.015
## Batterie lithium d'avion (28 V) : environ 0,4 kg par ampère-heure avec son boîtier (25 Ah ≈ 10 kg).
const KG_PAR_AH := 0.4
## (09/12, taille réglable) Ce qu'un appareil de taille 1 sait faire ; il grandit en taille², sa masse en taille³.
const CALIBRE_BOUTON_A := 5.0       # courant que son contact supporte
const PUISSANCE_VOYANT_W := 1.2     # lampe 28 V
const R_POTENTIOMETRE := 5000.0     # levier : plus gros, plus raide (il porte mieux sa tension)
const APPAREILS_PAR_PORT := 12      # ordinateur : appareils qu'un port de données (un câble en bus) peut servir
const COULEUR_PRISE_COURANT := Color(0.78, 0.14, 0.1)
const COULEUR_PRISE_DONNEES := Color(0.15, 0.4, 0.9)
## Couleurs des voyants (et de la lampe d'un bouton) : éteint → allumé.
const COULEURS_VOYANT := {"vert": Color(0.15, 1.0, 0.3), "orange": Color(1.0, 0.55, 0.05), "rouge": Color(1.0, 0.12, 0.08),
	"bleu": Color(0.2, 0.5, 1.0)}

## Noms affichés des choix qui ne sont ni des matières ni des contenus.
const NOMS_CHOIX := {
	"ailes": "ailes (1 = ouvertes)", "train": "train (1 = sorti)", "vertical": "vol vertical (1 = vertical)",
	"avant": "vers l'avant", "arriere": "vers l'arrière", "oui": "oui", "non": "non",
	"poussoir": "poussoir (marche tant qu'on appuie)", "interrupteur": "interrupteur (un appui : marche / arrêt)",
	"poussoir_coupe": "poussoir qui coupe (arrêt tant qu'on appuie)",
	"en_dessous": "en dessous du seuil", "au_dessus": "au-dessus du seuil",
	"x": "axe x", "y": "axe y", "z": "axe z", "p": "pression", "o2": "oxygène", "alt": "altitude",
	"vv": "vitesse verticale", "v": "vitesse sol", "tangage": "tangage", "roulis": "roulis",
	"vert": "vert", "orange": "orange", "rouge": "rouge", "bleu": "bleu",
}


static func existe(modele: String) -> bool:
	return MODELES.has(modele)


static func nom(modele: String) -> String:
	return String(MODELES[modele]["nom"]) if MODELES.has(modele) else modele


static func attache(modele: String) -> String:
	return String(MODELES[modele]["attache"]) if MODELES.has(modele) else "garde"


## Étape 7 : la partie mobile d'une pièce mobile qui porte ce qu'on pose dessus ("" : pièce fixe).
static func porte(modele: String) -> String:
	return String(MODELES[modele].get("porte", "")) if MODELES.has(modele) else ""


## 04/12/2026 : les 8 coins de la boîte d'une pièce posée peuvent toucher le sol (points de coque) : un
## moteur ou une boîte sous le vaisseau ne passe plus au travers du sol. Pas pour les pièces mobiles (leur
## boîte ne suit pas leurs morceaux qui bougent ; la jambe de train touche par sa roue).
static func appuis(modele: String, reglages: Dictionary) -> Array:
	if mobile(modele):
		return []
	var b := boite(modele, reglages)
	var l := []
	for k in 8:
		l.append({"id": "appui_%d" % (k + 1), "type": "contact_coque", "point": _arr(b.get_endpoint(k))})
	return l


## Vrai pour une pièce mobile (elle a ses propres articulations).
static func mobile(modele: String) -> bool:
	return porte(modele) != ""


## Étape 9 : vrai pour une pièce de l'électronique (bouton, levier, voyant).
static func electronique(modele: String) -> bool:
	return MODELES.has(modele) and bool(MODELES[modele].get("electronique", false))


## Les réglages « touche » d'un modèle (clés).
static func cles_touches(modele: String) -> Array:
	var sortie := []
	if MODELES.has(modele):
		for d in MODELES[modele]["reglages"]:
			if bool(d.get("touche", false)):
				sortie.append(String(d["cle"]))
	return sortie


## Remplit un ensemble du plan d'après son modèle et ses réglages : ses pièces, et ses articulations s'il en a.
static func remplir(e: Dictionary, modele: String, r: Dictionary) -> void:
	e["pieces"] = pieces(modele, r, String(e.get("id", "")))
	if not bool(e.get("dedans", false)):   # (posée dans une baie fermée : elle ne touchera jamais le sol)
		(e["pieces"] as Array).append_array(appuis(modele, r))
	var arts := articulations(modele, r)
	if arts.is_empty():
		e.erase("articulations")
	else:
		e["articulations"] = arts


static func definition_reglage(modele: String, cle: String) -> Dictionary:
	if not MODELES.has(modele):
		return {}
	for r in MODELES[modele]["reglages"]:
		if r["cle"] == cle:
			return r
	return {}


## Réglages complets : ceux qui manquent prennent leur valeur par défaut ; les nombres restent dans leurs
## bornes, les choix parmi ceux permis.
static func reglages_complets(modele: String, r := {}) -> Dictionary:
	var sortie := {}
	if not MODELES.has(modele):
		return r.duplicate()
	for d in MODELES[modele]["reglages"]:
		var cle: String = d["cle"]
		var v = r.get(cle, d["defaut"])
		if d.has("choix"):
			sortie[cle] = String(v) if (d["choix"] as Array).has(String(v)) else String(d["defaut"])
		elif bool(d.get("touche", false)):
			# une touche du clavier (« p:… » ou « l:… », comme scripts/commandes.gd) ; sinon aucune
			var t := String(v) if v != null else ""
			var m := t.split(":")
			sortie[cle] = t if m.size() == 2 and (m[0] == "p" or m[0] == "l") and m[1].is_valid_int() and m[1].to_int() > 0 else ""
		else:
			sortie[cle] = clampf(float(v), float(d["min"]), float(d["max"]))
	return sortie


static func _f(r: Dictionary, cle: String) -> float:
	return float(r[cle])


static func _arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


# =====================================================================
# DIMENSIONS (communes au dessin et à la physique)
# =====================================================================
## Diamètre et longueur d'un moteur ionique : la poussée suit la surface de sortie (√), la longueur un peu
## moins vite.
static func dimensions_ionique(poussee_kn: float) -> Vector2:
	return Vector2(1.0 * sqrt(poussee_kn / 200.0), 2.6 * pow(poussee_kn / 200.0, 1.0 / 3.0))


## (09/12) Moteur-fusée : diamètre de sortie de la cloche et longueur (la poussée suit la surface de sortie).
static func dimensions_fusee(poussee_kn: float) -> Vector2:
	var d := 0.55 * sqrt(poussee_kn / 300.0)
	return Vector2(d, 2.1 * d)


## (09/12) Moteur à tuyère orientable : diamètre, longueur du corps (devant le pivot), longueur de la tuyère.
static func dimensions_orientable(poussee_kn: float) -> Vector3:
	var d := 0.8 * sqrt(poussee_kn / 150.0)
	return Vector3(d, 1.6 * d, 0.75 * d)


## (09/12) Micro-propulseur : son échelle (1 à 0,2 kN).
static func echelle_micro(poussee_kn: float) -> float:
	return sqrt(poussee_kn / 0.2)


static func dimensions_levage(poussee_kn: float) -> Vector2:
	var s := sqrt(poussee_kn / 37.5)
	return Vector2(0.62 * s, 0.42 * sqrt(s))


## Diamètre et longueur d'un réservoir en forme de gélule (longueur = 2,2 × diamètre).
static func dimensions_reservoir(volume_l: float) -> Vector2:
	var v := volume_l / 1000.0
	var d := pow(v / (PI * (1.2 / 4.0 + 1.0 / 6.0)), 1.0 / 3.0)
	return Vector2(d, 2.2 * d)


## Ordinateur HELIOS-9 : sa taille suit sa masse (12 kg → 40 × 16 × 32 cm, comme un boîtier d'avionique).
static func dimensions_ordinateur(masse_kg: float) -> Vector3:
	return Vector3(0.40, 0.16, 0.32) * pow(masse_kg / 12.0, 1.0 / 3.0)


## Batterie lithium 28 V : environ 1,8 kg par litre avec son boîtier (25 Ah → 26 × 16 × 13 cm).
static func dimensions_batterie(capacite_ah: float) -> Vector3:
	return Vector3(0.26, 0.16, 0.13) * pow(capacite_ah / 25.0, 1.0 / 3.0)


## Première adresse des ordinateurs posés dans l'atelier : « ordinateur_1 » → 166.016.801 (l'ordinateur de bord
## du chasseur est 166.016.900, ceux ajoutés dans l'écran HELIOS-9 166.016.901 et suivants).
const ADRESSE_ORDINATEURS := 800


## Les ordinateurs HELIOS-9 posés sur un vaisseau, d'après les pièces mises à plat de son plan (plan.gd :
## chaque morceau sait de quelle pièce posée il vient) : [{"id", "nom", "ip"}] dans l'ordre du plan.
## L'adresse vient du numéro de la pièce (ordinateur_3 → 166.016.803) : elle ne change pas quand on en enlève
## un autre ; si elle est déjà prise, la suivante libre.
static func ordinateurs_du_plan(pieces_plan: Array) -> Array:
	var liste := []
	var vus := {}
	var prises := {}
	for p in pieces_plan:
		if not p is Dictionary or String(p.get("modele_ajout", "")) != "ordinateur":
			continue
		var id := String(p.get("ajout", ""))
		if id == "" or vus.has(id):
			continue
		vus[id] = true
		var n := 0
		var fin := id.get_slice("/", id.get_slice_count("/") - 1)
		if fin.begins_with("ordinateur_") and fin.trim_prefix("ordinateur_").is_valid_int():
			n = int(fin.trim_prefix("ordinateur_"))
		if n < 1 or n > 99 or prises.has(n):
			n = 1
			while prises.has(n) and n < 99:
				n += 1
		if String(p.get("nom_ajout", "")).strip_edges().to_lower() == "ordinateur de bord":
			liste.append({"id": id, "nom": String(p.get("nom_ajout", id)), "ip": "166.016.900"})   # (09/12 : posé d'office)
			continue
		prises[n] = true
		liste.append({"id": id, "nom": String(p.get("nom_ajout", id)), "ip": "166.016.%03d" % (ADRESSE_ORDINATEURS + n)})
	return liste


## Capteur : son boîtier suit sa masse (celle du type → ses dimensions de catalogue).
static func dimensions_capteur(modele: String, masse_kg: float) -> Vector3:
	var t: Dictionary = Capteurs.TYPES[modele]
	return (t["dimensions"] as Vector3) * pow(maxf(masse_kg, 0.001) / float(t["masse_kg"]), 1.0 / 3.0)


## Charnière : longueur L → [largeur d'un battant, épaisseur, rayon de l'axe] (m).
static func dimensions_charniere(l: float) -> Vector3:
	return Vector3(0.12 + 0.2 * l, 0.02 + 0.01 * l, 0.03 + 0.03 * l)


## Vérin : longueur du corps (tige rentrée dedans) pour sa course.
static func longueur_verin(course: float) -> float:
	return course + 0.12


## Jambe de train : [diamètre de la jambe, course de l'amortisseur] (m) pour la hauteur et le poids porté.
static func dimensions_jambe(r: Dictionary) -> Vector2:
	return Vector2(0.06 + 0.04 * sqrt(_f(r, "charge_t")), clampf(0.1 * _f(r, "hauteur_m") + 0.05, 0.08, 0.35))


static func _densite(matiere: String) -> float:
	return float(Catalogue.MATIERES[matiere]["densite"])


## Étape 7 : les articulations d'une pièce mobile (repère de la pièce ; le plan les place et les nomme
## « id de l'ensemble/id »). Vide pour une pièce fixe.
static func articulations(modele: String, reglages: Dictionary) -> Array:
	var r := reglages_complets(modele, reglages)
	match modele:
		"charniere":
			var dc := dimensions_charniere(_f(r, "longueur_m"))
			return [{"id": "mouvement", "type": "charniere", "nom": "battant", "commande": String(r["commande"]),
				"point": [0.0, snappedf(dc.z, 0.0001), 0.0], "axe": [1.0, 0.0, 0.0],
				"angle_0_deg": _f(r, "angle_0_deg"), "angle_1_deg": _f(r, "angle_1_deg"), "angle_pose_deg": 0.0}]
		"verin":
			return [{"id": "tige", "type": "verin", "nom": "tige", "commande": String(r["commande"]),
				"course": [0.0, _f(r, "course_m"), 0.0], "progression_pose": 0.0}]
		"moteur_orientable":
			# la tuyère pivote autour de l'axe gauche-droite, au bout du corps ; en vol vertical, après les vérins (comme le chasseur)
			var a_or := {"id": "tuyere", "type": "charniere", "nom": "tuyère", "commande": String(r["commande"]),
				"point": [0.0, 0.0, 0.0], "axe": [1.0, 0.0, 0.0], "angle_0_deg": 0.0, "angle_1_deg": _f(r, "angle_deg"), "angle_pose_deg": 0.0}
			if String(r["commande"]) == "vertical":
				a_or["phase"] = [0.4, 1.0]
			return [a_or]
		"moteur_central_chasseur":
			# comme le chasseur : trois anneaux, chacun tourne d'un tiers de l'angle par rapport au précédent
			var dc_ch := donnees_chasseur(FICHIER_MOTEUR_CENTRAL)
			var s_ch := echelle_chasseur(_f(r, "poussee_kn"))
			var tiers := _f(r, "angle_deg") / 3.0
			var out_ch := []
			var z_ch := 0.0
			for k in 3:
				var a_k := {"id": "anneau%d" % (k + 1), "type": "charniere", "nom": "anneau %d de la tuyère" % (k + 1),
					"commande": String(r["commande"]), "point": [0.0, 0.0, snappedf(z_ch, 0.0001)], "axe": [1.0, 0.0, 0.0],
					"angle_0_deg": 0.0, "angle_1_deg": tiers, "angle_pose_deg": 0.0}
				if k > 0:
					a_k["porte_par"] = "anneau%d" % k
				if String(r["commande"]) == "vertical":
					a_k["phase"] = [0.4, 1.0]
				out_ch.append(a_k)
				z_ch += float(dc_ch["anneaux_m"][k]) * s_ch
			return out_ch
		"levage_escamotable":
			var a_le := {"id": "rails", "type": "verin", "nom": "descente du moteur", "commande": "vertical",
				"course": [0.0, -_f(r, "course_m"), 0.0], "progression_pose": 0.0, "phase": [0.0, 0.4]}
			return [a_le]
		"aile_repliable":
			# ouverte (1) : à plat ; repliée (0) : bout de l'aile relevé de l'angle choisi, autour de l'axe avant-arrière
			return [{"id": "pli", "type": "charniere", "nom": "pli de l'aile", "commande": "ailes",
				"point": [0.0, 0.0, 0.0], "axe": [0.0, 0.0, 1.0],
				"angle_0_deg": _f(r, "angle_repliee_deg"), "angle_1_deg": 0.0, "angle_pose_deg": 0.0}]
		"jambe_train":
			# sortie (1) : droite vers le bas ; rentrée (0) : couchée vers l'avant (ou l'arrière), autour de l'axe gauche-droite
			var a0 := 90.0 if String(r["rentree"]) == "avant" else -90.0
			return [{"id": "pivot", "type": "charniere", "nom": "pivot de la jambe", "commande": "train",
				"point": [0.0, 0.0, 0.0], "axe": [1.0, 0.0, 0.0],
				"angle_0_deg": a0, "angle_1_deg": 0.0, "angle_pose_deg": 0.0}]
	return []


# =====================================================================
# PIÈCES POUR LA PHYSIQUE (repère de la pièce toute faite)
# =====================================================================
## Les pièces du plan d'une pièce toute faite. id_ensemble sert à nommer ses surfaces d'air (chaque aile
## a son groupe).
static func pieces(modele: String, reglages: Dictionary, id_ensemble := "") -> Array:
	var r := reglages_complets(modele, reglages)
	if Capteurs.est_capteur(modele):
		return [{"id": "capteur", "type": "bloc", "forme": "boite", "dimensions_m": _arr(dimensions_capteur(modele, _f(r, "masse_kg"))),
			"position": [0.0, 0.0, 0.0], "masse_kg": _f(r, "masse_kg"), "matiere": "aluminium", "note": "capteur"},
			# (09/12/2026, étape 9 : sa prise, d'où peut partir un fil vers un voyant ou un propulseur ; elle ne pèse pas)
			# (09/12, courant réel : ses bornes alim, analogique 0-5 V, alarme et bus ; mesure suivie, seuil et sens de l'alarme)
			{"id": "contact", "type": "capteur", "point": [0.0, 0.0, 0.0], "modele": modele, "prises": _prises_contact(modele, r, Vector3.ZERO),
				"mesure": String(r.get("mesure", "")), "seuil": float(r.get("seuil", 0.0)), "alarme": String(r.get("alarme", "au_dessus")),
				"nom": id_ensemble if id_ensemble != "" else String(Capteurs.TYPES[modele]["nom"])}]
	match modele:
		"moteur_ionique":
			var p := _f(r, "poussee_kn")
			var dl := dimensions_ionique(p)
			return [
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dl.x, 0.0001), snappedf(dl.y, 0.0001)],
					"position": [0.0, 0.0, 0.0], "masse_kg": snappedf(KG_PAR_KN_IONIQUE * p, 0.01), "matiere": "titane"},
				{"id": "poussee", "type": "moteur", "point": _arr(Vector3(0, 0, dl.y * 0.5)), "direction": [0.0, 0.0, -1.0],
					"prises": _prises_contact(modele, r, Vector3(0, 0, dl.y * 0.5)),
					"poussee_n": p * 1000.0, "role": "principal", "nom": id_ensemble if id_ensemble != "" else "moteur ionique"},
			]
		"moteur_levage":
			var p2 := _f(r, "poussee_kn")
			var dh := dimensions_levage(p2)
			return [
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dh.x, 0.0001), snappedf(dh.y, 0.0001)],
					"position": [0.0, 0.0, 0.0], "rotation_deg": [90.0, 0.0, 0.0],
					"masse_kg": snappedf(KG_PAR_KN_LEVAGE * p2, 0.01), "matiere": "titane"},
				{"id": "poussee", "type": "moteur", "point": _arr(Vector3(0, -dh.y * 0.5, 0)), "direction": [0.0, 1.0, 0.0],
					"prises": _prises_contact(modele, r, Vector3(0, -dh.y * 0.5, 0)),
					"poussee_n": p2 * 1000.0, "role": "levage", "nom": "levage " + (id_ensemble if id_ensemble != "" else "posé")},
			]
		"moteur_fusee":
			var pf := _f(r, "poussee_kn")
			var df := dimensions_fusee(pf)
			return [
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(df.x, 0.0001), snappedf(df.y, 0.0001)],
					"position": [0.0, 0.0, 0.0], "masse_kg": snappedf(KG_PAR_KN_FUSEE * pf, 0.01), "matiere": "titane"},
				{"id": "poussee", "type": "moteur", "point": _arr(Vector3(0, 0, df.y * 0.5)), "direction": [0.0, 0.0, -1.0],
					"prises": _prises_contact(modele, r, Vector3(0, 0, df.y * 0.5)),
					"poussee_n": pf * 1000.0, "role": "principal", "nom": id_ensemble if id_ensemble != "" else "moteur-fusée"},
			]
		"moteur_orientable":
			var po := _f(r, "poussee_kn")
			var dor := dimensions_orientable(po)
			var m_or := KG_PAR_KN_ORIENTABLE * po
			return [
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dor.x, 0.0001), snappedf(dor.y, 0.0001)],
					"position": _arr(Vector3(0, 0, -dor.y * 0.5)), "masse_kg": snappedf(0.75 * m_or, 0.01), "matiere": "titane"},
				{"id": "tuyere_bloc", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dor.x * 0.8, 0.0001), snappedf(dor.z, 0.0001)],
					"position": _arr(Vector3(0, 0, dor.z * 0.5)), "masse_kg": snappedf(0.25 * m_or, 0.01), "matiere": "titane", "articulation": "tuyere"},
				{"id": "poussee", "type": "moteur", "point": _arr(Vector3(0, 0, dor.z)), "direction": [0.0, 0.0, -1.0], "articulation": "tuyere",
					"prises": _prises_contact(modele, r, Vector3(0, 0, dor.z)),
					"poussee_n": po * 1000.0, "role": "principal", "nom": id_ensemble if id_ensemble != "" else "moteur orientable"},
			]
		"moteur_aile_chasseur":
			var pa := _f(r, "poussee_kn")
			var sa := echelle_chasseur(pa)
			var da := donnees_chasseur(FICHIER_MOTEUR_AILE)
			var ra := float(da["rayon_m"]) * sa
			var la := float(da["longueur_m"]) * sa
			var demi := String(r["forme"]) == "demi"
			var corps_a := {"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(2.0 * ra, 0.0001), snappedf(la, 0.0001)],
				"position": [0.0, 0.0, 0.0], "masse_kg": snappedf(KG_PAR_KN_CHASSEUR * pa, 0.01), "matiere": "titane"}
			if demi:
				corps_a = {"id": "corps", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(2.0 * ra, ra, la)),
					"position": _arr(Vector3(0, ra * 0.5, 0)), "masse_kg": snappedf(KG_PAR_KN_CHASSEUR * pa * 0.5, 0.01), "matiere": "titane"}
			var pt_a := Vector3(0, ra * 0.4 if demi else 0.0, float(da["sortie_jet_z"]) * sa)
			if String(r["forme"]) == "sur_mat":
				var bm := boite_mat(sa, ra)
				return [corps_a, {"id": "mat", "type": "bloc", "forme": "boite", "dimensions_m": _arr(bm.size),
					"position": _arr(bm.get_center()), "masse_kg": snappedf(KG_PAR_KN_MAT * pa, 0.01), "matiere": "aluminium_lithium"},
					{"id": "poussee", "type": "moteur", "point": _arr(pt_a), "direction": [0.0, 0.0, -1.0],
					"prises": _prises_contact(modele, r, pt_a), "poussee_n": pa * 1000.0, "role": "principal",
					"nom": id_ensemble if id_ensemble != "" else "moteur d'aile sur mât"}]
			return [corps_a,
				{"id": "poussee", "type": "moteur", "point": _arr(pt_a), "direction": [0.0, 0.0, -1.0],
					"prises": _prises_contact(modele, r, pt_a),
					"poussee_n": pa * (500.0 if demi else 1000.0), "role": "principal",
					"nom": id_ensemble if id_ensemble != "" else ("demi-moteur d'aile" if demi else "moteur d'aile")}]
		"moteur_central_chasseur":
			var pc := _f(r, "poussee_kn")
			var sc := echelle_chasseur(pc)
			var dcc := donnees_chasseur(FICHIER_MOTEUR_CENTRAL)
			var mc := KG_PAR_KN_CHASSEUR * pc
			var out_c := [{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(1.64 * sc, 0.0001), snappedf(0.96 * sc, 0.0001)],
				"position": _arr(Vector3(0, 0, -0.48 * sc)), "masse_kg": snappedf(0.75 * mc, 0.01), "matiere": "titane"}]
			var zc := 0.0
			for k in 3:
				var lk := float(dcc["anneaux_m"][k]) * sc
				out_c.append({"id": "anneau%d" % (k + 1), "type": "bloc", "forme": "cylindre",
					"dimensions_m": [snappedf((1.5 - 0.15 * k) * sc, 0.0001), snappedf(lk, 0.0001)],
					"position": _arr(Vector3(0, 0, zc + lk * 0.5)), "masse_kg": snappedf(0.25 * mc / 3.0, 0.01), "matiere": "titane",
					"articulation": "anneau%d" % (k + 1)})
				zc += lk
			var pt_c := Vector3(0, 0, float(dcc["sortie_jet_z"]) * sc)
			out_c.append({"id": "poussee", "type": "moteur", "point": _arr(pt_c), "direction": [0.0, 0.0, -1.0], "articulation": "anneau3",
				"prises": _prises_contact(modele, r, pt_c),
				"poussee_n": pc * 1000.0, "role": "principal", "nom": id_ensemble if id_ensemble != "" else "moteur central"})
			return out_c
		"levage_escamotable":
			var pl := _f(r, "poussee_kn")
			var dle := dimensions_levage(pl)
			var cl := _f(r, "course_m")
			return [
				{"id": "logement", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(dle.x * 1.2, 0.04, dle.x * 1.2)),
					"position": [0.0, -0.02, 0.0], "masse_kg": snappedf(0.15 * KG_PAR_KN_LEVAGE * pl + 4.0 * cl, 0.01), "matiere": "titane"},
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dle.x, 0.0001), snappedf(dle.y, 0.0001)],
					"position": _arr(Vector3(0, -0.04 - dle.y * 0.5 + cl, 0)), "rotation_deg": [90.0, 0.0, 0.0],
					"masse_kg": snappedf(KG_PAR_KN_LEVAGE * pl, 0.01), "matiere": "titane", "articulation": "rails"},
				{"id": "poussee", "type": "moteur", "point": _arr(Vector3(0, -0.04 - dle.y + cl, 0)), "direction": [0.0, 1.0, 0.0], "articulation": "rails",
					"seulement_sorti": true, "prises": _prises_contact(modele, r, Vector3(0, -0.04 - dle.y + cl, 0)),
					"poussee_n": pl * 1000.0, "role": "levage", "nom": "levage " + (id_ensemble if id_ensemble != "" else "escamotable")},
			]
		"micro_propulseur":
			var pm := _f(r, "poussee_kn")
			var sm := echelle_micro(pm)
			return [
				{"id": "corps", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(0.07, 0.035, 0.07) * sm),
					"position": _arr(Vector3(0, 0.0175 * sm, 0)), "masse_kg": snappedf(KG_PAR_KN_MICRO * pm, 0.001), "matiere": "titane"},
				{"id": "poussee", "type": "propulseur", "point": _arr(Vector3(0, 0.075 * sm, 0)), "direction": [0.0, -1.0, 0.0],
					"prises": _prises_contact(modele, r, Vector3(0, 0.075 * sm, 0)),
					"poussee_n": pm * 1000.0, "nom": id_ensemble if id_ensemble != "" else "micro-propulseur"},
			]
		"propulseur":
			var p3 := _f(r, "poussee_kn")
			var s := sqrt(p3 / 6.0)
			return [
				{"id": "corps", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(0.24, 0.1, 0.24) * s),
					"position": _arr(Vector3(0, 0.05 * s, 0)), "masse_kg": snappedf(KG_PAR_KN_PROPULSEUR * p3, 0.01),
					"matiere": "titane"},
				{"id": "poussee", "type": "propulseur", "point": _arr(Vector3(0, 0.24 * s, 0)), "direction": [0.0, -1.0, 0.0],
					"prises": _prises_contact(modele, r, Vector3(0, 0.24 * s, 0)),
					"poussee_n": p3 * 1000.0, "nom": id_ensemble if id_ensemble != "" else "propulseur"},
			]
		"aile":
			var b := _f(r, "envergure_m")
			var c := _f(r, "corde_m")
			return [
				{"id": "corps", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(b, 0.09 * c, c)),
					"position": _arr(Vector3(b * 0.5, 0, 0)), "masse_kg": snappedf(KG_PAR_M2_AILE * b * c, 0.01),
					"matiere": "composite_carbone"},
				{"id": "air", "type": "surface_air", "point": _arr(Vector3(b * 0.5, 0, -c * 0.25)), "normale": [0.0, 1.0, 0.0],
					"surface_m2": snappedf(b * c, 0.0001), "allongement": snappedf(2.0 * b / c, 0.001), "corde_m": c,
					"groupe": id_ensemble if id_ensemble != "" else "aile"},
			]
		"poutre":
			return [{"id": "poutre", "type": "poutre", "matiere": r["matiere"], "position": [0.0, 0.0, 0.0],
				"longueur_m": _f(r, "longueur_m"), "largeur_m": _f(r, "section_m"), "hauteur_m": _f(r, "section_m")}]
		"plaque":
			return [{"id": "plaque", "type": "plaque", "matiere": r["matiere"], "position": [0.0, 0.0, 0.0],
				"longueur_m": _f(r, "longueur_m"), "largeur_m": _f(r, "largeur_m"), "epaisseur_m": _f(r, "epaisseur_m")}]
		"boite":
			return [{"id": "boite", "type": "bloc", "forme": "boite",
				"dimensions_m": _arr(Vector3(_f(r, "largeur_m"), _f(r, "hauteur_m"), _f(r, "longueur_m"))),
				"position": [0.0, 0.0, 0.0], "masse_kg": _f(r, "masse_kg")}]
		"charniere":
			# deux battants d'acier de part et d'autre d'un axe (l'axe : 1,5 × sa masse pleine, avec son moteur)
			var l := _f(r, "longueur_m")
			var dc := dimensions_charniere(l)
			var ac := _densite("acier")
			return [
				{"id": "base", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(l, dc.y, dc.x)),
					"position": _arr(Vector3(0, dc.y * 0.5, dc.x * 0.5)), "masse_kg": snappedf(ac * l * dc.y * dc.x, 0.01), "matiere": "acier"},
				{"id": "axe", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(2.0 * dc.z, 0.0001), l],
					"position": _arr(Vector3(0, dc.z, 0)), "rotation_deg": [0.0, 90.0, 0.0],
					"masse_kg": snappedf(1.5 * ac * PI * dc.z * dc.z * l, 0.01), "matiere": "acier"},
				{"id": "battant", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(l, dc.y, dc.x)),
					"position": _arr(Vector3(0, dc.z, -dc.x * 0.5)), "masse_kg": snappedf(ac * l * dc.y * dc.x, 0.01),
					"matiere": "acier", "articulation": "mouvement"},
			]
		"verin":
			# corps creux (moitié de sa masse pleine), tige pleine et plateau d'acier
			var d := _f(r, "diametre_m")
			var lc := longueur_verin(_f(r, "course_m"))
			var ac2 := _densite("acier")
			var rt := d * 0.22
			return [
				{"id": "corps", "type": "bloc", "forme": "cylindre", "dimensions_m": [d, snappedf(lc, 0.0001)],
					"position": _arr(Vector3(0, lc * 0.5, 0)), "rotation_deg": [90.0, 0.0, 0.0],
					"masse_kg": snappedf(0.5 * ac2 * PI * d * d * 0.25 * lc, 0.01), "matiere": "acier"},
				{"id": "tige", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(2.0 * rt, 0.0001), snappedf(lc, 0.0001)],
					"position": _arr(Vector3(0, lc * 0.5 + 0.04, 0)), "rotation_deg": [90.0, 0.0, 0.0],
					"masse_kg": snappedf(ac2 * PI * rt * rt * lc, 0.01), "matiere": "acier", "articulation": "tige"},
				{"id": "plateau", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(1.6 * d, 0.02, 1.6 * d)),
					"position": _arr(Vector3(0, lc + 0.05, 0)), "masse_kg": snappedf(ac2 * 2.56 * d * d * 0.02, 0.01),
					"matiere": "acier", "articulation": "tige"},
			]
		"aile_repliable":
			# la même aile, posée sur son pli, plus la ferrure du pli (acier, fixe)
			var morceaux := pieces("aile", {"envergure_m": r["envergure_m"], "corde_m": r["corde_m"]}, id_ensemble)
			for m in morceaux:
				m["articulation"] = "pli"
			var c2 := _f(r, "corde_m")
			var rf := 0.02 + 0.045 * c2
			morceaux.append({"id": "ferrure", "type": "bloc", "forme": "cylindre",
				"dimensions_m": [snappedf(2.0 * rf, 0.0001), snappedf(0.6 * c2, 0.0001)], "position": [0.0, 0.0, 0.0],
				"masse_kg": snappedf(_densite("acier") * PI * rf * rf * 0.6 * c2, 0.01), "matiere": "acier"})
			return morceaux
		"jambe_train":
			# jambe (tube d'acier : 60 % de sa masse pleine), roue, et l'amortisseur réglé pour le poids porté :
			# écrasé de 40 % de sa course sous ce poids, amorti à 80 % du critique (pas de rebond)
			var h := _f(r, "hauteur_m")
			var rr := _f(r, "rayon_roue_m")
			var dj := dimensions_jambe(r)
			var charge := _f(r, "charge_t") * 1000.0
			var ac3 := _densite("acier")
			var raideur := charge * G0 / (0.4 * dj.y)
			var roue := {"id": "roue", "type": "roue", "point": _arr(Vector3(0, -h - rr, 0)), "course_m": snappedf(dj.y, 0.0001),
				"raideur_n_m": snappedf(raideur, 1.0), "amorti_n_s_m": snappedf(1.6 * sqrt(raideur * charge), 1.0),
				"rayon_m": rr, "freinee": String(r["orientable"]) != "oui", "choc_max_m_s": 2.0, "articulation": "pivot"}
			if String(r["orientable"]) == "oui":
				roue["orientable_deg"] = 35.0
			return [
				{"id": "fixation", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(2.2 * dj.x, 0.06, 2.2 * dj.x)),
					"position": [0.0, -0.03, 0.0], "masse_kg": snappedf(ac3 * 4.84 * dj.x * dj.x * 0.06, 0.01), "matiere": "acier"},
				# (09/12) son contacteur (position du train : alim, sortie 0-5 V, « sorti » sur sa borne alarme, données)
				{"id": "contact", "type": "capteur", "point": [0.0, -0.03, 0.0], "modele": "jambe_train", "prises": _prises_contact(modele, r, Vector3(0.0, -0.03, 0.0)),
					"mesure": "", "seuil": 0.99, "alarme": "au_dessus", "nom": id_ensemble if id_ensemble != "" else "jambe de train"},
				{"id": "jambe", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dj.x, 0.0001), h],
					"position": _arr(Vector3(0, -h * 0.5, 0)), "rotation_deg": [90.0, 0.0, 0.0],
					"masse_kg": snappedf(0.6 * ac3 * PI * dj.x * dj.x * 0.25 * h, 0.01), "matiere": "acier", "articulation": "pivot"},
				{"id": "masse_roue", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(2.0 * rr, 0.0001), snappedf(0.6 * rr, 0.0001)],
					"position": _arr(Vector3(0, -h, 0)), "rotation_deg": [0.0, 90.0, 0.0],
					"masse_kg": snappedf(KG_ROUE_PAR_M3 * PI * rr * rr * 0.6 * rr, 0.01), "articulation": "pivot"},
				roue,
			]
		"ordinateur":
			# (09/12 : ses bornes alim et bus, sur le dessus ; il consomme selon sa masse : 2 W par kg)
			var to := dimensions_ordinateur(_f(r, "masse_kg"))
			return [{"id": "boitier", "type": "bloc", "forme": "boite", "dimensions_m": _arr(to),
				"position": [0.0, 0.0, 0.0], "masse_kg": _f(r, "masse_kg"), "matiere": "aluminium", "note": "ordinateur HELIOS-9"},
				{"id": "contact", "type": "ordinateur", "point": _arr(Vector3(0.0, to.y * 0.5, to.z * 0.3)), "puissance_w": 2.0 * _f(r, "masse_kg"),
					"ports": ports_ordinateur(_f(r, "masse_kg")), "prises": _prises_contact(modele, r, Vector3(0.0, to.y * 0.5, to.z * 0.3)),
					"nom": id_ensemble if id_ensemble != "" else "ordinateur"}]
		"batterie":
			var tb := dimensions_batterie(_f(r, "capacite_ah"))
			return [{"id": "boitier", "type": "bloc", "forme": "boite", "dimensions_m": _arr(tb), "position": _arr(Vector3(0, tb.y * 0.5, 0)),
				"masse_kg": snappedf(KG_PAR_AH * _f(r, "capacite_ah"), 0.01), "matiere": "aluminium", "note": "batterie lithium 28 V"},
				{"id": "contact", "type": "batterie", "point": _arr(Vector3(tb.x * 0.25, tb.y + 0.01, 0.0)), "capacite_ah": _f(r, "capacite_ah"),
					"prises": _prises_contact(modele, r, Vector3(tb.x * 0.25, tb.y + 0.01, 0.0)),
					"nom": id_ensemble if id_ensemble != "" else "batterie"}]
		# étape 9 : l'électronique. Le « contact » est ce que les fils relient (il ne pèse pas : la masse est
		# dans le boîtier)
		"bouton":
			var sb := taille(r)
			return [
				{"id": "boitier", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(0.04, 0.012, 0.04) * sb), "position": _arr(Vector3(0.0, 0.006, 0.0) * sb),
					"masse_kg": snappedf(MASSE_BOUTON * sb * sb * sb, 0.0001), "matiere": "aluminium"},
				{"id": "contact", "type": "bouton", "point": _arr(Vector3(0.0, 0.02, 0.0) * sb), "mode": String(r["mode"]), "touche": String(r["touche"]),
					"calibre_a": snappedf(CALIBRE_BOUTON_A * sb * sb, 0.01), "prises": _prises_contact(modele, r, Vector3(0.0, 0.02, 0.0) * sb),
					"nom": id_ensemble if id_ensemble != "" else "bouton"},
			]
		"levier":
			var sl := taille(r)
			return [
				{"id": "boitier", "type": "bloc", "forme": "boite", "dimensions_m": _arr(Vector3(0.06, 0.03, 0.1) * sl), "position": _arr(Vector3(0.0, 0.015, 0.0) * sl),
					"masse_kg": snappedf(MASSE_LEVIER * sl * sl * sl, 0.0001), "matiere": "aluminium"},
				{"id": "contact", "type": "levier", "point": _arr(Vector3(0.0, 0.08, 0.0) * sl), "course_s": _f(r, "course_s"),
					"touche_plus": String(r["touche_plus"]), "touche_moins": String(r["touche_moins"]),
					"r_potentiometre": snappedf(R_POTENTIOMETRE / (sl * sl), 0.1), "prises": _prises_contact(modele, r, Vector3(0.0, 0.08, 0.0) * sl),
					"nom": id_ensemble if id_ensemble != "" else "levier"},
			]
		"voyant":
			var sv := taille(r)
			return [
				{"id": "boitier", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(0.024 * sv, 0.0001), snappedf(0.008 * sv, 0.0001)], "position": _arr(Vector3(0.0, 0.004, 0.0) * sv),
					"rotation_deg": [90.0, 0.0, 0.0], "masse_kg": snappedf(MASSE_VOYANT * sv * sv * sv, 0.0001), "matiere": "aluminium"},
				{"id": "contact", "type": "voyant", "point": _arr(Vector3(0.0, 0.012, 0.0) * sv), "couleur": String(r["couleur"]),
					"puissance_w": snappedf(PUISSANCE_VOYANT_W * sv * sv, 0.001), "prises": _prises_contact(modele, r, Vector3(0.0, 0.012, 0.0) * sv),
					"nom": id_ensemble if id_ensemble != "" else "voyant"},
			]
		"reservoir":
			var dr := dimensions_reservoir(_f(r, "volume_l"))
			return [{"id": "reservoir", "type": "bloc", "forme": "cylindre", "dimensions_m": [snappedf(dr.x, 0.0001), snappedf(dr.y, 0.0001)],
				"position": [0.0, 0.0, 0.0], "masse_kg": snappedf(masse_reservoir(r), 0.01), "matiere": "aluminium",
				"note": "%s, %s L" % [CONTENUS[r["contenu"]]["nom"], _f(r, "volume_l")]}]
	return []


static func masse_reservoir(r: Dictionary) -> float:
	var c: Dictionary = CONTENUS[String(r["contenu"])]
	var dr := dimensions_reservoir(float(r["volume_l"]))
	var paroi := 2.2 * PI * dr.x * dr.x   # surface d'une gélule de longueur 2,2 × diamètre
	return float(r["volume_l"]) / 1000.0 * float(c["densite"]) + paroi * float(c["paroi_kg_m2"])


## Masse totale (kg) d'une pièce toute faite.
static func masse(modele: String, reglages: Dictionary) -> float:
	var m := 0.0
	for p in pieces(modele, reglages):
		m += float(Catalogue.masse_piece(p)["masse"])
	return m


## Boîte (repère de la pièce) qui contient tout son dessin : sert à la poser contre une surface.
static func boite(modele: String, reglages: Dictionary) -> AABB:
	var r := reglages_complets(modele, reglages)
	if Capteurs.est_capteur(modele):
		var tc := dimensions_capteur(modele, _f(r, "masse_kg"))
		return AABB(-tc * 0.5, tc)
	match modele:
		"moteur_ionique":
			var dl := dimensions_ionique(_f(r, "poussee_kn"))
			return AABB(Vector3(-dl.x * 0.5, -dl.x * 0.5, -dl.y * 0.5), Vector3(dl.x, dl.x, dl.y))
		"moteur_levage":
			var dh := dimensions_levage(_f(r, "poussee_kn"))
			return AABB(Vector3(-dh.x * 0.5, -dh.y * 0.5 - 0.03, -dh.x * 0.5), Vector3(dh.x, dh.y + 0.03, dh.x))
		"moteur_fusee":
			var df := dimensions_fusee(_f(r, "poussee_kn"))
			return AABB(Vector3(-df.x * 0.5, -df.x * 0.5, -df.y * 0.5), Vector3(df.x, df.x, df.y))
		"moteur_orientable":
			var dor := dimensions_orientable(_f(r, "poussee_kn"))
			return AABB(Vector3(-dor.x * 0.5, -dor.x * 0.5, -dor.y), Vector3(dor.x, dor.x, dor.y + dor.z))
		"moteur_aile_chasseur", "moteur_central_chasseur":
			var bc := boite_chasseur(modele, r)
			return bc
		"levage_escamotable":
			var dle := dimensions_levage(_f(r, "poussee_kn"))
			var cl := _f(r, "course_m")
			return AABB(Vector3(-dle.x * 0.6, -0.04 - dle.y * 0.6, -dle.x * 0.6), Vector3(dle.x * 1.2, 0.04 + dle.y * 0.6 + maxf(cl, 0.02) + 0.02, dle.x * 1.2))
		"micro_propulseur":
			var sm := echelle_micro(_f(r, "poussee_kn"))
			return AABB(Vector3(-0.035, 0.0, -0.035) * sm, Vector3(0.07, 0.075, 0.07) * sm)
		"propulseur":
			var s := sqrt(_f(r, "poussee_kn") / 6.0)
			return AABB(Vector3(-0.12, 0.0, -0.12) * s, Vector3(0.24, 0.24, 0.24) * s)
		"aile":
			var b := _f(r, "envergure_m")
			var c := _f(r, "corde_m")
			return AABB(Vector3(0.0, -0.045 * c, -c * 0.5), Vector3(b, 0.09 * c, c))
		"poutre":
			var sc := _f(r, "section_m")
			var l := _f(r, "longueur_m")
			return AABB(Vector3(-sc * 0.5, -sc * 0.5, -l * 0.5), Vector3(sc, sc, l))
		"plaque":
			var t := Vector3(_f(r, "largeur_m"), _f(r, "epaisseur_m"), _f(r, "longueur_m"))
			return AABB(-t * 0.5, t)
		"boite":
			var t2 := Vector3(_f(r, "largeur_m"), _f(r, "hauteur_m"), _f(r, "longueur_m"))
			return AABB(-t2 * 0.5, t2)
		"ordinateur":
			var t3 := dimensions_ordinateur(_f(r, "masse_kg"))
			return AABB(-t3 * 0.5, t3)
		"batterie":
			var t5 := dimensions_batterie(_f(r, "capacite_ah"))
			return AABB(Vector3(-t5.x * 0.5, 0.0, -t5.z * 0.5), t5 + Vector3(0, 0.02, 0))
		"reservoir":
			var dr := dimensions_reservoir(_f(r, "volume_l"))
			return AABB(Vector3(-dr.x * 0.5, -dr.x * 0.5, -dr.y * 0.5), Vector3(dr.x, dr.x, dr.y))
		"charniere":
			var lh := _f(r, "longueur_m")
			var dc := dimensions_charniere(lh)
			return AABB(Vector3(-lh * 0.5, 0.0, -dc.x), Vector3(lh, 2.0 * dc.z, 2.0 * dc.x))
		"verin":
			var dv := _f(r, "diametre_m")
			var lc := longueur_verin(_f(r, "course_m"))
			return AABB(Vector3(-0.8 * dv, 0.0, -0.8 * dv), Vector3(1.6 * dv, lc + 0.06, 1.6 * dv))
		"aile_repliable":
			var b2 := _f(r, "envergure_m")
			var c3 := _f(r, "corde_m")
			var rf := 0.02 + 0.045 * c3
			return AABB(Vector3(-rf, -maxf(0.045 * c3, rf), -c3 * 0.5), Vector3(b2 + rf, 2.0 * maxf(0.045 * c3, rf), c3))
		"bouton":
			return AABB(Vector3(-0.02, 0.0, -0.02) * taille(r), Vector3(0.04, 0.026, 0.04) * taille(r))
		"levier":
			return AABB(Vector3(-0.03, 0.0, -0.05) * taille(r), Vector3(0.06, 0.13, 0.1) * taille(r))
		"voyant":
			return AABB(Vector3(-0.012, 0.0, -0.012) * taille(r), Vector3(0.024, 0.02, 0.024) * taille(r))
		"jambe_train":
			var hj := _f(r, "hauteur_m")
			var rj := _f(r, "rayon_roue_m")
			var dj := dimensions_jambe(r)
			var lx := maxf(1.1 * dj.x, 0.3 * rj)
			var lz := maxf(1.1 * dj.x, rj)
			return AABB(Vector3(-lx, -hj - rj, -lz), Vector3(2.0 * lx, hj + rj, 2.0 * lz))
	return AABB(Vector3(-0.25, -0.25, -0.25), Vector3(0.5, 0.5, 0.5))


## Résumé d'une ligne : « 200 kN · 900 kg ».
static func resume(modele: String, reglages: Dictionary) -> String:
	var r := reglages_complets(modele, reglages)
	var m := masse(modele, r)
	var kg := "%s kg" % _nombre(m, 0 if m >= 10.0 else 1)
	if Capteurs.est_capteur(modele):
		var unites := PackedStringArray()
		for c in Capteurs.TYPES[modele]["canaux"]:
			if not unites.has(String(c["unite"])):
				unites.append(String(c["unite"]))
		return "%s · %s" % [", ".join(unites), kg]
	match modele:
		"moteur_ionique", "moteur_levage", "propulseur", "moteur_fusee", "micro_propulseur", "moteur_orientable", "levage_escamotable", "moteur_aile_chasseur", "moteur_central_chasseur":
			return "%s kN · %s" % [_nombre(_f(r, "poussee_kn"), 1 if fmod(_f(r, "poussee_kn"), 1.0) != 0.0 else 0), kg]
		"aile", "aile_repliable":
			return "%s m² · %s" % [_nombre(_f(r, "envergure_m") * _f(r, "corde_m"), 1), kg]
		"charniere":
			return "%s° → %s° · %s" % [_nombre(_f(r, "angle_0_deg")), _nombre(_f(r, "angle_1_deg")), kg]
		"verin":
			return "course %s m · %s" % [_nombre(_f(r, "course_m"), 2), kg]
		"jambe_train":
			return "porte %s t · %s" % [_nombre(_f(r, "charge_t"), 1), kg]
		"reservoir":
			return "%s L · %s" % [_nombre(_f(r, "volume_l"), 0), kg]
		"ordinateur":
			return "HEL-Lang · %s" % kg
		"batterie":
			return "28 V · %s Ah · %s" % [_nombre(_f(r, "capacite_ah"), 0), kg]
		"bouton":
			return "%s · %s g" % [String(r["mode"]), _nombre(m * 1000.0, 0)]
		"levier":
			return "de 0 à 1 en %s s · %s g" % [_nombre(_f(r, "course_s"), 1), _nombre(m * 1000.0, 0)]
		"voyant":
			return "%s · %s g" % [String(r["couleur"]), _nombre(m * 1000.0, 0)]
	return kg


static func _nombre(x: float, decimales := 0) -> String:
	var t := ("%." + str(decimales) + "f") % x
	return t.replace(".", ",")


# =====================================================================
# DESSIN (PROVISOIRE)
# =====================================================================
## Les formes simples du dessin, repère de la pièce : [{forme, taille, xf, couleur, metal, rugosite, role}].
##   forme : "boite" (taille = côtés), "cylindre" (taille = rayon en haut, rayon en bas, hauteur ; axe Y de
##   xf), "gelule" (rayon, hauteur ; axe Y de xf) ;
##   role : "" (pièce), "lueur" (sortie qui s'allume dans le jeu), "panache" (jet ; taille = rayon au départ,
##   rayon au bout, longueur, le long de l'axe +Y de xf, en partant de son origine) ;
##   vitre : vrai pour une plaque en verre (dessinée transparente ; dans le jeu, une vraie vitre).
static func dessin(modele: String, reglages: Dictionary) -> Array:
	var formes := _dessin_corps(modele, reglages)
	var electronique := Capteurs.est_capteur(modele) or modele in ["ordinateur", "batterie", "bouton", "levier", "voyant"]
	if electronique:
		formes = formes.map(_palette)
	formes.append_array(_dessin_prises(modele, reglages).map(_palette))
	return formes


## (09/12) Les petits appareils partagent quelques matières : le jeu dessine d'un coup tout ce qui a la même matière
## (un appel à la carte graphique par matière), donc des teintes presque pareilles coûteraient sans se voir.
const PALETTE_APPAREILS := [
	[Color(0.16, 0.16, 0.16), 0.0, 0.9],    # plastique noir mat
	[Color(0.17, 0.17, 0.18), 0.6, 0.5],    # métal noirci
	[Color(0.25, 0.25, 0.27), 0.3, 0.6],    # gris
	[Color(0.70, 0.71, 0.73), 0.9, 0.3],    # chrome
	[Color(0.92, 0.72, 0.15), 0.2, 0.5],    # jaune
	[Color(0.90, 0.90, 0.88), 0.0, 0.5],    # blanc
	[Color(0.78, 0.14, 0.10), 0.3, 0.45],   # rouge (prises de courant)
	[Color(0.15, 0.40, 0.90), 0.3, 0.45],   # bleu (prises de données)
]


static func _palette(f: Dictionary) -> Dictionary:
	if bool(f.get("vitre", false)) or f.has("lueur_forte") or String(f.get("role", "")) != "":
		return f
	var c: Color = f["couleur"]
	var meilleur := -1
	var d_min := 0.16
	for i in PALETTE_APPAREILS.size():
		var q: Array = PALETTE_APPAREILS[i]
		var k: Color = q[0]
		var d := Vector3(c.r - k.r, c.g - k.g, c.b - k.b).length() + 0.15 * absf(float(f["metal"]) - float(q[1]))
		if d < d_min:
			d_min = d
			meilleur = i
	if meilleur >= 0:
		var q2: Array = PALETTE_APPAREILS[meilleur]
		f["couleur"] = q2[0]
		f["metal"] = q2[1]
		f["rugosite"] = q2[2]
	return f


static func _dessin_corps(modele: String, reglages: Dictionary) -> Array:
	var r := reglages_complets(modele, reglages)
	var titane := Color(0.56, 0.57, 0.6)
	var sombre := Color(0.2, 0.205, 0.22)   # (albédo 3 % : métal noirci ; plus sombre n'existe pas, étape 5)
	var vers_z := Basis(Vector3.RIGHT, PI * 0.5)    # axe Y du cylindre → axe +Z de la pièce
	var vers_bas := Basis(Vector3.RIGHT, PI)        # axe Y → −Y
	if Capteurs.est_capteur(modele):
		return _dessin_capteur(modele, dimensions_capteur(modele, _f(r, "masse_kg")))
	match modele:
		"moteur_ionique":
			var dl := dimensions_ionique(_f(r, "poussee_kn"))
			var d := dl.x
			var l := dl.y
			return [
				_forme("cylindre", Vector3(d * 0.5, d * 0.5, l * 0.72), Transform3D(vers_z, Vector3(0, 0, -l * 0.14)), titane, 0.85, 0.35),
				_forme("cylindre", Vector3(d * 0.47, d * 0.47, l * 0.05), Transform3D(vers_z, Vector3(0, 0, -l * 0.5 + l * 0.025)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.46, d * 0.36, l * 0.28), Transform3D(vers_z, Vector3(0, 0, l * 0.36)), Color(0.3, 0.3, 0.33), 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.42, d * 0.42, 0.02), Transform3D(vers_z, Vector3(0, 0, l * 0.5 - 0.03)), Color.BLACK, 0.0, 1.0, "lueur"),
				# (09/12) son modèle à lui : cerclages, grille d'accélération dorée, boîtier d'alimentation sur le dessus
				_forme("cylindre", Vector3(d * 0.515, d * 0.515, l * 0.025), Transform3D(vers_z, Vector3(0, 0, -l * 0.3)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.515, d * 0.515, l * 0.025), Transform3D(vers_z, Vector3(0, 0, -l * 0.05)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.515, d * 0.515, l * 0.025), Transform3D(vers_z, Vector3(0, 0, l * 0.2)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.44, d * 0.44, 0.012), Transform3D(vers_z, Vector3(0, 0, l * 0.5 - 0.05)), Color(0.85, 0.65, 0.3), 0.9, 0.35),
				_forme("boite", Vector3(d * 0.34, d * 0.1, l * 0.3), Transform3D(Basis.IDENTITY, Vector3(0, d * 0.52, -l * 0.3)), Color(0.3, 0.3, 0.33), 0.9, 0.3),
				_forme("panache", Vector3(d * 0.42, d * 0.08, d * 2.5), Transform3D(vers_z, Vector3(0, 0, l * 0.5)), Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache"),
			]
		"moteur_levage":
			# (12/12) soufflante de levage : carter, lèvre d'entrée arrondie, soufflante (moyeu et 14 pales) vue par
			# le dessus, volets de sortie dessous
			var dh := dimensions_levage(_f(r, "poussee_kn"))
			return _corps_levage(dh.x, dh.y, 0.0)
		"moteur_fusee":
			# chambre de combustion (avant), col, grande cloche cuivrée (arrière), pompe et tuyau sur le côté
			var df := dimensions_fusee(_f(r, "poussee_kn"))
			var d := df.x
			var l := df.y
			var cuivre := Color(0.72, 0.45, 0.28)
			return [
				_forme("cylindre", Vector3(d * 0.2, d * 0.2, l * 0.06), Transform3D(vers_z, Vector3(0, 0, -l * 0.47)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.22, d * 0.22, l * 0.26), Transform3D(vers_z, Vector3(0, 0, -l * 0.31)), titane, 0.85, 0.35),
				_forme("cylindre", Vector3(d * 0.13, d * 0.22, l * 0.12), Transform3D(vers_z, Vector3(0, 0, -l * 0.12)), titane, 0.85, 0.35),
				_forme("cylindre", Vector3(d * 0.5, d * 0.13, l * 0.56), Transform3D(vers_z, Vector3(0, 0, l * 0.22)), cuivre, 0.9, 0.35),
				_forme("cylindre", Vector3(d * 0.505, d * 0.505, l * 0.03), Transform3D(vers_z, Vector3(0, 0, l * 0.485)), sombre, 0.6, 0.5),
				_forme("boite", Vector3(d * 0.16, d * 0.16, l * 0.2), Transform3D(Basis.IDENTITY, Vector3(d * 0.33, 0, -l * 0.3)), Color(0.3, 0.3, 0.33), 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.035, d * 0.035, l * 0.3), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.BACK, 0.55), Vector3(d * 0.26, 0, -l * 0.08)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.46, d * 0.46, 0.01), Transform3D(vers_z, Vector3(0, 0, l * 0.5 - 0.02)), Color.BLACK, 0.0, 1.0, "lueur"),
				_forme("panache", Vector3(d * 0.46, d * 0.12, d * 3.0), Transform3D(vers_z, Vector3(0, 0, l * 0.5)), Color(1.0, 0.55, 0.15), 0.0, 1.0, "panache"),
			]
		"moteur_aile_chasseur":
			# (12/12) les triangles du modèle Blender du chasseur (sa nacelle d'aile), en entier ou en demi
			var s_a := echelle_chasseur(_f(r, "poussee_kn"))
			var d_a := donnees_chasseur(FICHIER_MOTEUR_AILE)
			var demi_a := String(r["forme"]) == "demi"
			var out_a := []
			for cle in (["haut"] if demi_a else ["haut", "bas"]):
				for i in (d_a.get(cle, []) as Array).size():
					out_a.append(_forme_maillage(FICHIER_MOTEUR_AILE, cle, i, d_a[cle][i], s_a))
			var zl := float(d_a["lueur"]["z"]) * s_a
			var rl := float(d_a["lueur"]["rayon"]) * s_a
			if demi_a:
				out_a.append(_demi_disque_lueur(rl, zl))
			else:
				out_a.append(_forme("cylindre", Vector3(rl, rl, 0.01), Transform3D(vers_z, Vector3(0, 0, zl)), Color.BLACK, 0.0, 1.0, "lueur"))
			if String(r["forme"]) == "sur_mat":
				# (12/12) mât profilé, couleur de la coque du chasseur, et sa semelle
				var bm_a := boite_mat(s_a, float(d_a["rayon_m"]) * s_a)
				var coque := Color(0.81, 0.82, 0.83)
				for m in d_a["haut"]:
					if String(m["nom"]) == "Coque":
						coque = Color(m["couleur"][0], m["couleur"][1], m["couleur"][2])
				out_a.append(_forme("boite", bm_a.size, Transform3D(Basis.IDENTITY, bm_a.get_center()), coque, 0.5, 0.5))
				out_a.append(_forme("boite", Vector3(bm_a.size.x * 2.2, 0.03 * s_a, bm_a.size.z * 1.05),
					Transform3D(Basis.IDENTITY, Vector3(bm_a.get_center().x, bm_a.position.y + 0.015 * s_a, bm_a.get_center().z)), SOMBRE, 0.6, 0.55))
			out_a.append(_forme("panache", Vector3(rl * 1.2, rl * 0.25, 1.5 * s_a), Transform3D(vers_z, Vector3(0, 0, float(d_a["sortie_jet_z"]) * s_a)),
				Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache"))
			return out_a
		"moteur_central_chasseur":
			# (12/12) les triangles du modèle Blender du chasseur : corps fixe et les trois anneaux de sa tuyère
			var s_c := echelle_chasseur(_f(r, "poussee_kn"))
			var d_c := donnees_chasseur(FICHIER_MOTEUR_CENTRAL)
			var out_c := []
			for i in (d_c.get("morceaux", []) as Array).size():
				var m: Dictionary = d_c["morceaux"][i]
				var f_c := _forme_maillage(FICHIER_MOTEUR_CENTRAL, "morceaux", i, m, s_c)
				if int(m["anneau"]) >= 0:
					f_c["articulation"] = "anneau%d" % (int(m["anneau"]) + 1)
				out_c.append(f_c)
			# devant : le corps est ouvert dans le chasseur (il entre dans le fuselage) ; ici, une plaque le ferme
			var bc_c := boite_chasseur(modele, r)
			out_c.append(_forme("cylindre", Vector3(0.8 * s_c, 0.8 * s_c, 0.02 * s_c), Transform3D(vers_z, Vector3(0, 0, bc_c.position.z + 0.04 * s_c)), SOMBRE, 0.6, 0.55))
			var rl_c := float(d_c["lueur"]["rayon"]) * s_c
			var lueur_c := _forme("cylindre", Vector3(rl_c, rl_c, 0.01), Transform3D(vers_z, Vector3(0, 0, float(d_c["lueur"]["z"]) * s_c)), Color.BLACK, 0.0, 1.0, "lueur")
			var jet_c := _forme("panache", Vector3(0.5 * s_c, 0.1 * s_c, 1.32 * s_c), Transform3D(vers_z, Vector3(0, 0, float(d_c["sortie_jet_z"]) * s_c)),
				Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache")
			lueur_c["articulation"] = "anneau3"
			jet_c["articulation"] = "anneau3"
			out_c.append(lueur_c)
			out_c.append(jet_c)
			return out_c
		"moteur_orientable":
			# (12/12) corps de moteur cerclé (entrée sombre à l'avant, tuyaux), fourche du cardan et son axe ; la
			# tuyère tourne (articulation « tuyere ») : rotule, convergent, cloche cuivrée en 3 morceaux et sa lèvre
			var dor := dimensions_orientable(_f(r, "poussee_kn"))
			var d := dor.x
			var l := dor.y
			var lt := dor.z
			var cuivre := Color(0.72, 0.45, 0.28)
			var tuy := [
				_forme("boule", Vector3(d * 0.34, d * 0.34, d * 0.34), Transform3D.IDENTITY, SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.3, d * 0.38, lt * 0.25), Transform3D(vers_z, Vector3(0, 0, lt * 0.125)), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.34, d * 0.3, lt * 0.25), Transform3D(vers_z, Vector3(0, 0, lt * 0.375)), cuivre, 0.9, 0.35),
				_forme("cylindre", Vector3(d * 0.39, d * 0.34, lt * 0.25), Transform3D(vers_z, Vector3(0, 0, lt * 0.625)), cuivre, 0.9, 0.35),
				_forme("cylindre", Vector3(d * 0.42, d * 0.39, lt * 0.25), Transform3D(vers_z, Vector3(0, 0, lt * 0.875)), cuivre, 0.9, 0.35),
				_forme("tore", Vector3(d * 0.395, d * 0.345, 0.0), Transform3D(vers_z, Vector3(0, 0, lt * 0.5)), SOMBRE, 0.6, 0.5),
				_forme("tore", Vector3(d * 0.44, d * 0.4, 0.0), Transform3D(vers_z, Vector3(0, 0, lt - 0.01)), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.39, d * 0.39, 0.004), Transform3D(vers_z, Vector3(0, 0, lt + 0.002)), SOMBRE, 0.6, 0.6),
				_forme("cylindre", Vector3(d * 0.38, d * 0.38, 0.01), Transform3D(vers_z, Vector3(0, 0, lt + 0.006)), Color.BLACK, 0.0, 1.0, "lueur"),
				_forme("panache", Vector3(d * 0.38, d * 0.08, d * 2.5), Transform3D(vers_z, Vector3(0, 0, lt)), Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache"),
			]
			for f in tuy:
				f["articulation"] = "tuyere"
			var fixes := [
				_forme("cylindre", Vector3(d * 0.48, d * 0.5, l * 0.8), Transform3D(vers_z, Vector3(0, 0, -l * 0.5)), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(d * 0.5, d * 0.36, l * 0.1), Transform3D(vers_z, Vector3(0, 0, -l * 0.95)), SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.12, d * 0.12, l * 0.04), Transform3D(vers_z, Vector3(0, 0, -l * 0.99)), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.4, d * 0.48, l * 0.1), Transform3D(vers_z, Vector3(0, 0, -l * 0.05)), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.505, d * 0.505, l * 0.04), Transform3D(vers_z, Vector3(0, 0, -l * 0.72)), SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(d * 0.5, d * 0.5, l * 0.04), Transform3D(vers_z, Vector3(0, 0, -l * 0.3)), SOMBRE, 0.6, 0.5),
				# fourche du cardan (deux bras) et son axe, embouts dorés
				_forme("boite", Vector3(d * 0.06, d * 0.26, d * 0.42), Transform3D(Basis.IDENTITY, Vector3(-d * 0.45, 0, -d * 0.05)), GRIS_MECA, 0.9, 0.3),
				_forme("boite", Vector3(d * 0.06, d * 0.26, d * 0.42), Transform3D(Basis.IDENTITY, Vector3(d * 0.45, 0, -d * 0.05)), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(d * 0.05, d * 0.05, d * 1.0), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), ACIER_CLAIR, 0.95, 0.25),
			]
			for sx in [-1.0, 1.0]:
				fixes.append(_forme("cylindre", Vector3(d * 0.08, d * 0.08, d * 0.03), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx * d * 0.495, 0, 0)), OR_FEUILLE, 0.9, 0.35))
				# tuyau d'alimentation le long du corps
				fixes.append(_tube(Vector3(sx * d * 0.36, d * 0.36, -l * 0.85), Vector3(sx * d * 0.36, d * 0.36, -l * 0.12), d * 0.035, GRIS_MECA, 0.9, 0.3))
			return fixes + tuy
		"levage_escamotable":
			# logement fixe (cadre percé et deux rails) ; la soufflante (la même que le moteur de levage) est rangée
			# au-dessus du cadre (dans la coque) et descend le long des rails (articulation « rails »)
			var dle := dimensions_levage(_f(r, "poussee_kn"))
			var cl := _f(r, "course_m")
			var hr := dle.y * 0.6 + cl + 0.04
			var yr := (cl - dle.y * 0.6 - 0.04) * 0.5   # milieu des rails : du bas du moteur sorti jusqu'en haut du logement
			var yc := -0.04 - dle.y * 0.5 + cl
			var mob := _corps_levage(dle.x * 0.96, dle.y, yc)
			# patins qui glissent dans les rails
			mob.append(_forme("boite", Vector3(0.04, dle.y * 0.6, 0.06), Transform3D(Basis.IDENTITY, Vector3(-dle.x * 0.53, yc, 0)), GRIS_MECA, 0.9, 0.3))
			mob.append(_forme("boite", Vector3(0.04, dle.y * 0.6, 0.06), Transform3D(Basis.IDENTITY, Vector3(dle.x * 0.53, yc, 0)), GRIS_MECA, 0.9, 0.3))
			for f in mob:
				f["articulation"] = "rails"
			var fixe := []
			# cadre percé (le moteur passe au milieu), bord chanfreiné
			for sz in [-1.0, 1.0]:
				fixe.append(_forme("boite", Vector3(dle.x * 1.2, 0.04, dle.x * 0.12), Transform3D(Basis.IDENTITY, Vector3(0, -0.02, sz * dle.x * 0.54)), SOMBRE, 0.6, 0.5))
				fixe.append(_forme("boite", Vector3(dle.x * 0.12, 0.04, dle.x * 0.96), Transform3D(Basis.IDENTITY, Vector3(sz * dle.x * 0.54, -0.02, 0)), SOMBRE, 0.6, 0.5))
			for sx in [-1.0, 1.0]:
				# rail en U (deux joues et un fond) et ses butées
				fixe.append(_forme("boite", Vector3(0.012, hr, 0.1), Transform3D(Basis.IDENTITY, Vector3(sx * dle.x * 0.595, yr, 0)), ACIER_CLAIR, 0.9, 0.35))
				fixe.append(_forme("boite", Vector3(0.03, hr, 0.012), Transform3D(Basis.IDENTITY, Vector3(sx * dle.x * 0.58, yr, 0.044)), ACIER_CLAIR, 0.9, 0.35))
				fixe.append(_forme("boite", Vector3(0.03, hr, 0.012), Transform3D(Basis.IDENTITY, Vector3(sx * dle.x * 0.58, yr, -0.044)), ACIER_CLAIR, 0.9, 0.35))
				for yb in [yr - hr * 0.5 + 0.01, yr + hr * 0.5 - 0.01]:
					fixe.append(_forme("boite", Vector3(0.035, 0.02, 0.1), Transform3D(Basis.IDENTITY, Vector3(sx * dle.x * 0.58, yb, 0)), JAUNE_SECU, 0.2, 0.5))
			return fixe + mob
		"micro_propulseur":
			# (12/12) socle rond (plus de boîte grise), électrovanne (bobine dorée), petite chambre et sa tuyère en cloche
			var sm := echelle_micro(_f(r, "poussee_kn"))
			return [
				_forme("cylindre", Vector3(0.03, 0.03, 0.006) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.003, 0) * sm), SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(0.017, 0.022, 0.03) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.021, 0) * sm), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.011, 0.011, 0.026) * sm, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.022, 0.026, 0) * sm), OR_FEUILLE, 0.9, 0.35),
				_forme("cylindre", Vector3(0.013, 0.013, 0.004) * sm, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.036, 0.026, 0) * sm), SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(0.009, 0.009, 0.014) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.043, 0) * sm), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.006, 0.009, 0.006) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.053, 0) * sm), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.015, 0.006, 0.017) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.0645, 0) * sm), GRIS_MECA, 0.9, 0.3),
				_forme("tore", Vector3(0.016, 0.0135, 0.0) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.0725, 0) * sm), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(0.014 * sm, 0.014 * sm, 0.002), Transform3D(Basis.IDENTITY, Vector3(0, 0.073 * sm, 0)), Color.BLACK, 0.0, 1.0, "lueur"),
				_forme("panache", Vector3(0.014, 0.003, 0.15) * sm, Transform3D(Basis.IDENTITY, Vector3(0, 0.075 * sm, 0)), Color(0.75, 0.85, 1.0), 0.0, 1.0, "panache"),
			]
		"propulseur":
			# (12/12) plus de boîte grise : bride ronde vissée sur la coque, corps rond des vannes, deux électrovannes
			# dorées sur les côtés et leurs tuyaux, chambre, col, tuyère en cloche (deux troncs de cône) et sa lèvre
			var s := sqrt(_f(r, "poussee_kn") / 6.0)
			var p := [
				_forme("cylindre", Vector3(0.1, 0.1, 0.016) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.008, 0) * s), SOMBRE, 0.6, 0.5),
				_forme("cylindre", Vector3(0.05, 0.06, 0.09) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.061, 0) * s), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.05, 0.05, 0.012) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.112, 0) * s), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(0.036, 0.036, 0.03) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.133, 0) * s), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.022, 0.036, 0.016) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.156, 0) * s), TITANE_DESSIN, 0.85, 0.35),
				_forme("cylindre", Vector3(0.045, 0.022, 0.03) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.179, 0) * s), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(0.066, 0.045, 0.041) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.2145, 0) * s), GRIS_MECA, 0.9, 0.3),
				_forme("tore", Vector3(0.07, 0.061, 0.0) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.235, 0) * s), GRIS_MECA, 0.9, 0.3),
				_forme("cylindre", Vector3(0.06 * s, 0.06 * s, 0.005), Transform3D(Basis.IDENTITY, Vector3(0, 0.235 * s, 0)), Color.BLACK, 0.0, 1.0, "lueur"),
				_forme("panache", Vector3(0.06, 0.012, 0.6) * s, Transform3D(Basis.IDENTITY, Vector3(0, 0.24 * s, 0)), Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache"),
			]
			for sx in [-1.0, 1.0]:
				p.append(_forme("cylindre", Vector3(0.02, 0.02, 0.05) * s, Transform3D(Basis.IDENTITY, Vector3(sx * 0.075, 0.05, 0) * s), OR_FEUILLE, 0.9, 0.35))
				p.append(_forme("cylindre", Vector3(0.022, 0.022, 0.008) * s, Transform3D(Basis.IDENTITY, Vector3(sx * 0.075, 0.079, 0) * s), SOMBRE, 0.6, 0.5))
				p.append(_tube(Vector3(sx * 0.075, 0.07, 0) * s, Vector3(sx * 0.03, 0.135, 0) * s, 0.006 * s, GRIS_MECA, 0.9, 0.3))
			for k in 4:
				var a := TAU * (float(k) + 0.5) / 4.0
				p.append(_forme("cylindre", Vector3(0.009, 0.009, 0.006) * s, Transform3D(Basis.IDENTITY, Vector3(cos(a) * 0.08, 0.019, sin(a) * 0.08) * s), ACIER_CLAIR, 0.9, 0.3))
			return p
		"aile":
			# (12/12) vrai profil d'aile (NACA symétrique de 9 %), bord d'attaque en métal, volet marqué, saumon fermé
			return _aile_profilee(_f(r, "envergure_m"), _f(r, "corde_m"))
		"poutre":
			var sc := _f(r, "section_m")
			return [_forme("boite", Vector3(sc, sc, _f(r, "longueur_m")), Transform3D.IDENTITY, _couleur(String(r["matiere"])), _metal(String(r["matiere"])), _rugosite(String(r["matiere"])))]
		"plaque":
			# une plaque en verre est une vitre (transparente ; le jeu en fait une vraie vitre, étape 5)
			var vitre := _forme("boite", Vector3(_f(r, "largeur_m"), _f(r, "epaisseur_m"), _f(r, "longueur_m")), Transform3D.IDENTITY,
				_couleur(String(r["matiere"])), _metal(String(r["matiere"])), _rugosite(String(r["matiere"]), 0.5))
			vitre["vitre"] = String(r["matiere"]) == "verre_aluminosilicate"
			return [vitre]
		"boite":
			var t2 := Vector3(_f(r, "largeur_m"), _f(r, "hauteur_m"), _f(r, "longueur_m"))
			return [
				_forme("boite", t2, Transform3D.IDENTITY, Color(0.34, 0.4, 0.48), 0.4, 0.55),
				_forme("boite", Vector3(t2.x + 0.01, 0.02, t2.z + 0.01), Transform3D(Basis.IDENTITY, Vector3(0, t2.y * 0.5 - 0.05, 0)), Color(0.85, 0.62, 0.1), 0.2, 0.6),
			]
		"charniere":
			# (12/12) deux ferrures d'acier et des nœuds qui s'emboîtent (un sur deux suit le battant), axe et vis
			var lh := _f(r, "longueur_m")
			var dc := dimensions_charniere(lh)
			var acier := _couleur("acier")
			var mob := [_forme("boite", Vector3(lh, dc.y, dc.x - dc.z * 0.6), Transform3D(Basis.IDENTITY, Vector3(0, dc.z, -dc.x * 0.5 - dc.z * 0.3)), acier.lightened(0.12), 0.85, 0.4)]
			var fixe := [_forme("boite", Vector3(lh, dc.y, dc.x - dc.z * 0.6), Transform3D(Basis.IDENTITY, Vector3(0, dc.y * 0.5, dc.x * 0.5 + dc.z * 0.3)), acier, 0.9, 0.45)]
			var n := clampi(roundi(lh / maxf(dc.z * 3.0, 0.02)), 3, 9) | 1   # nombre impair de nœuds
			var pas := lh / float(n)
			var axe := Basis(Vector3.BACK, PI * 0.5)
			for k in n:
				var x := -lh * 0.5 + pas * (float(k) + 0.5)
				var noeud := _forme("cylindre", Vector3(dc.z, dc.z, pas * 0.94), Transform3D(axe, Vector3(x, dc.z, 0)), acier.darkened(0.15) if k % 2 == 0 else acier.lightened(0.12), 0.9, 0.4)
				(fixe if k % 2 == 0 else mob).append(noeud)
			for sx in [-1.0, 1.0]:
				fixe.append(_forme("cylindre", Vector3(dc.z * 0.55, dc.z * 0.55, 0.006), Transform3D(axe, Vector3(sx * (lh * 0.5 + 0.003), dc.z, 0)), ACIER_CLAIR, 0.95, 0.25))
			var nv := clampi(roundi(lh / 0.12), 2, 8)
			for k in nv:
				var xv := -lh * 0.5 + lh * (float(k) + 0.5) / float(nv)
				fixe.append(_forme("cylindre", Vector3(dc.y * 0.9, dc.y * 0.9, 0.003), Transform3D(Basis.IDENTITY, Vector3(xv, dc.y + 0.0015, dc.x * 0.62)), ACIER_CLAIR, 0.95, 0.25))
				mob.append(_forme("cylindre", Vector3(dc.y * 0.9, dc.y * 0.9, 0.003), Transform3D(Basis.IDENTITY, Vector3(xv, dc.z + dc.y * 0.5 + 0.0015, -dc.x * 0.62)), ACIER_CLAIR, 0.95, 0.25))
			for f in mob:
				f["articulation"] = "mouvement"
			return fixe + mob
		"verin":
			# (12/12) vérin à tirants : fond et tête d'acier, tube peint, 4 tirants, 2 raccords d'huile, tige chromée,
			# racleur, et la bride ronde qui porte
			var dv := _f(r, "diametre_m")
			var lc := longueur_verin(_f(r, "course_m"))
			var corps := Color(0.2, 0.27, 0.36)
			var tige := _forme("cylindre", Vector3(dv * 0.22, dv * 0.22, lc), Transform3D(Basis.IDENTITY, Vector3(0, lc * 0.5 + 0.04, 0)), ACIER_CLAIR, 0.95, 0.2)
			var bride := _forme("cylindre", Vector3(0.78 * dv, 0.78 * dv, 0.02), Transform3D(Basis.IDENTITY, Vector3(0, lc + 0.05, 0)), _couleur("acier"), 0.9, 0.45)
			var bossage := _forme("cylindre", Vector3(dv * 0.32, dv * 0.32, 0.03), Transform3D(Basis.IDENTITY, Vector3(0, lc + 0.03, 0)), _couleur("acier"), 0.9, 0.45)
			var v := [tige, bride, bossage]
			for f in v:
				f["articulation"] = "tige"
			var hc := minf(0.08 * lc + 0.01, dv * 0.5)
			v.append(_forme("cylindre", Vector3(dv * 0.46, dv * 0.46, lc - 2.0 * hc), Transform3D(Basis.IDENTITY, Vector3(0, lc * 0.5, 0)), corps, 0.4, 0.5))
			for yb in [hc * 0.5, lc - hc * 0.5]:
				v.append(_forme("boite", Vector3(dv * 1.06, hc, dv * 1.06), Transform3D(Basis.IDENTITY, Vector3(0, yb, 0)), _couleur("acier"), 0.9, 0.45))
			v.append(_forme("cylindre", Vector3(dv * 0.28, dv * 0.28, 0.01), Transform3D(Basis.IDENTITY, Vector3(0, lc + 0.005, 0)), SOMBRE, 0.0, 0.8))
			for k in 4:
				var tx := dv * 0.42 * (1.0 if k % 2 == 0 else -1.0)
				var tz := dv * 0.42 * (1.0 if k < 2 else -1.0)
				v.append(_forme("cylindre", Vector3(dv * 0.04, dv * 0.04, lc), Transform3D(Basis.IDENTITY, Vector3(tx, lc * 0.5, tz)), ACIER_CLAIR, 0.95, 0.25))
			for yp in [hc * 0.5, lc - hc * 0.5]:
				v.append(_forme("cylindre", Vector3(dv * 0.1, dv * 0.1, dv * 0.24), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(dv * 0.62, yp, 0)), OR_FEUILLE, 0.9, 0.35))
			return v
		"aile_repliable":
			var formes := _dessin_corps("aile", {"envergure_m": r["envergure_m"], "corde_m": r["corde_m"]})
			for f in formes:
				f["articulation"] = "pli"
			# (12/12) charnière de pli : 5 nœuds le long de la corde (un sur deux suit l'aile), axe chromé
			var c4 := _f(r, "corde_m")
			var rf := 0.02 + 0.045 * c4
			var lp := 0.6 * c4
			for k in 5:
				var noeud := _forme("cylindre", Vector3(rf, rf, lp / 5.0 * 0.92), Transform3D(vers_z, Vector3(0, 0, -lp * 0.5 + lp / 5.0 * (float(k) + 0.5))),
					SOMBRE if k % 2 == 0 else ACIER_CLAIR, 0.6 if k % 2 == 0 else 0.9, 0.45 if k % 2 == 0 else 0.3)
				if k % 2 == 1:
					noeud["articulation"] = "pli"
				formes.append(noeud)
			formes.append(_forme("cylindre", Vector3(rf * 0.4, rf * 0.4, lp * 1.04), Transform3D(vers_z, Vector3.ZERO), ACIER_CLAIR, 0.95, 0.25))
			return formes
		"jambe_train":
			# (12/12) jambe peinte, bague, piston chromé, compas (deux biellettes en V devant), essieu, jante et
			# pneu arrondi (tore) ; ferrure de fixation (fixe) en haut
			var hj := _f(r, "hauteur_m")
			var rj := _f(r, "rayon_roue_m")
			var dj := dimensions_jambe(r)
			var sur_x := Basis(Vector3.BACK, PI * 0.5)   # axe Y → axe X (essieu)
			var peint := Color(0.8, 0.81, 0.8)
			var y_bas := -(hj - dj.y)                    # bas de la jambe (haut du piston)
			var morceaux := [
				_forme("cylindre", Vector3(dj.x * 0.5, dj.x * 0.5, hj - dj.y), Transform3D(Basis.IDENTITY, Vector3(0, y_bas * 0.5, 0)), peint, 0.2, 0.5),
				_forme("cylindre", Vector3(dj.x * 0.58, dj.x * 0.58, dj.x * 0.3), Transform3D(Basis.IDENTITY, Vector3(0, y_bas + dj.x * 0.15, 0)), _couleur("acier"), 0.9, 0.4),
				_forme("cylindre", Vector3(dj.x * 0.6, dj.x * 0.6, dj.x * 1.9), Transform3D(sur_x, Vector3(0, -dj.x * 0.6, 0)), _couleur("acier"), 0.9, 0.4),
				_forme("cylindre", Vector3(dj.x * 0.32, dj.x * 0.32, dj.y), Transform3D(Basis.IDENTITY, Vector3(0, -hj + dj.y * 0.5, 0)), ACIER_CLAIR, 0.95, 0.2),
				_forme("cylindre", Vector3(dj.x * 0.3, dj.x * 0.3, rj * 0.62), Transform3D(sur_x, Vector3(0, -hj, 0)), _couleur("acier"), 0.9, 0.4),
				_forme("tore", Vector3(rj, rj * 0.5, 0.0), Transform3D(sur_x, Vector3(0, -hj, 0)), PNEU, 0.0, 0.9),   # pneu
				_forme("cylindre", Vector3(rj * 0.56, rj * 0.56, rj * 0.4), Transform3D(sur_x, Vector3(0, -hj, 0)), ACIER_CLAIR, 0.9, 0.35),   # jante
				_forme("cylindre", Vector3(rj * 0.22, rj * 0.22, rj * 0.46), Transform3D(sur_x, Vector3(0, -hj, 0)), SOMBRE, 0.6, 0.5),          # moyeu
			]
			# compas : de la bague au bas du piston, pointe vers l'avant (−Z)
			var a := Vector3(0, y_bas + dj.x * 0.1, -dj.x * 0.45)
			var b := Vector3(0, -hj + dj.x * 0.35, -dj.x * 0.4)
			var pointe := (a + b) * 0.5 + Vector3(0, 0, -maxf(dj.y * 0.45, dj.x * 0.9))
			morceaux.append(_tube(a, pointe, dj.x * 0.14, _couleur("acier"), 0.9, 0.4))
			morceaux.append(_tube(pointe, b, dj.x * 0.14, _couleur("acier"), 0.9, 0.4))
			morceaux.append(_tube(Vector3(dj.x * 0.56, -dj.x * 0.3, 0), Vector3(dj.x * 0.36, -hj + dj.x * 0.4, 0), dj.x * 0.04, SOMBRE, 0.6, 0.5))   # durite de frein
			for f in morceaux:
				f["articulation"] = "pivot"
			morceaux.append(_forme("boite", Vector3(2.2 * dj.x, 0.04, 1.6 * dj.x), Transform3D(Basis.IDENTITY, Vector3(0, -0.02, 0)), _couleur("acier").darkened(0.2), 0.9, 0.45))
			for sx in [-1.0, 1.0]:
				morceaux.append(_forme("boite", Vector3(0.25 * dj.x, dj.x * 0.9, dj.x * 1.2), Transform3D(Basis.IDENTITY, Vector3(sx * dj.x * 1.07, -dj.x * 0.5, 0)), _couleur("acier").darkened(0.2), 0.9, 0.45))
			return morceaux
		"ordinateur":
			# (09/12 : modèle dédié) boîtier de baie électronique : caisse gris sombre, façade plus claire, poignées,
			# ouïes d'aération sur les côtés, écran vert HELIOS-9 et voyant ; dessous, la semelle jaune ; ses prises
			# sont à l'arrière (_dessin_prises)
			var t4 := dimensions_ordinateur(_f(r, "masse_kg"))
			var gris := Color(0.16, 0.18, 0.21)
			var alu := Color(0.7, 0.71, 0.73)
			var m4 := [
				_forme("boite", t4 * Vector3(0.94, 1.0, 1.0), Transform3D.IDENTITY, gris, 0.55, 0.5),
				_forme("boite", Vector3(t4.x, t4.y * 0.9, t4.z * 0.03), Transform3D(Basis.IDENTITY, Vector3(0, 0, -t4.z * 0.5)), gris.lightened(0.12), 0.7, 0.4),
				_forme("boite", Vector3(t4.x * 0.62, t4.y * 0.32, 0.006), Transform3D(Basis.IDENTITY, Vector3(-t4.x * 0.1, t4.y * 0.1, -t4.z * 0.5 - 0.006)), Color(0.18, 0.85, 0.45), 0.0, 0.3),
				_forme("cylindre", Vector3(t4.x * 0.03, t4.x * 0.03, 0.006), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(t4.x * 0.33, t4.y * 0.18, -t4.z * 0.5 - 0.006)), Color(0.95, 0.7, 0.15), 0.0, 0.3),
				_forme("boite", Vector3(t4.x + 0.01, 0.015, t4.z + 0.01), Transform3D(Basis.IDENTITY, Vector3(0, -t4.y * 0.5 + 0.008, 0)), Color(0.85, 0.62, 0.1), 0.2, 0.6),
			]
			for cote in [-1.0, 1.0]:
				m4.append(_forme("cylindre", Vector3(0.006, 0.006, t4.y * 0.6), Transform3D(Basis.IDENTITY, Vector3(cote * t4.x * 0.44, 0, -t4.z * 0.5 - 0.025)), alu, 0.9, 0.3))
				m4.append(_forme("boite", Vector3(0.008, 0.008, 0.025), Transform3D(Basis.IDENTITY, Vector3(cote * t4.x * 0.44, t4.y * 0.28, -t4.z * 0.5 - 0.012)), alu, 0.9, 0.3))
				m4.append(_forme("boite", Vector3(0.008, 0.008, 0.025), Transform3D(Basis.IDENTITY, Vector3(cote * t4.x * 0.44, -t4.y * 0.28, -t4.z * 0.5 - 0.012)), alu, 0.9, 0.3))
				for k in 4:
					m4.append(_forme("boite", Vector3(0.004, t4.y * 0.08, t4.z * 0.6), Transform3D(Basis.IDENTITY, Vector3(cote * t4.x * 0.47, t4.y * (0.25 - 0.15 * k), 0)), Color(0.16, 0.16, 0.17), 0.2, 0.8))
			return m4
		"batterie":
			# (09/12 : modèle dédié) caisse noire à nervures, couvercle, poignée de transport, étiquette jaune, borne −
			# noire et sa tresse de masse (vissée sur la structure) ; la prise + est dessinée avec les prises
			var t6 := dimensions_batterie(_f(r, "capacite_ah"))
			var noir := Color(0.2, 0.2, 0.22)
			var anse := Color(0.25, 0.25, 0.27)
			var m6 := [
				_forme("boite", t6, Transform3D(Basis.IDENTITY, Vector3(0, t6.y * 0.5, 0)), noir, 0.2, 0.7),
				_forme("boite", Vector3(t6.x * 1.02, t6.y * 0.08, t6.z * 1.02), Transform3D(Basis.IDENTITY, Vector3(0, t6.y * 0.96, 0)), noir.lightened(0.1), 0.2, 0.6),
				_forme("boite", Vector3(t6.x * 0.6, t6.y * 0.3, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, t6.y * 0.55, -t6.z * 0.5 - 0.002)), Color(0.95, 0.75, 0.1), 0.0, 0.6),
				_forme("cylindre", Vector3(0.012, 0.012, 0.02), Transform3D(Basis.IDENTITY, Vector3(-t6.x * 0.25, t6.y + 0.01, 0)), Color(0.16, 0.16, 0.16), 0.3, 0.5),
				_forme("boite", Vector3(0.02, 0.004, t6.z * 0.5), Transform3D(Basis.IDENTITY, Vector3(-t6.x * 0.25, t6.y + 0.004, t6.z * 0.25)), Color(0.72, 0.5, 0.3), 0.9, 0.4),
				_forme("cylindre", Vector3(0.007, 0.007, t6.x * 0.3), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, t6.y + 0.035, -t6.z * 0.25)), anse, 0.3, 0.6),
				_forme("boite", Vector3(0.01, 0.035, 0.01), Transform3D(Basis.IDENTITY, Vector3(-t6.x * 0.15, t6.y + 0.017, -t6.z * 0.25)), anse, 0.3, 0.6),
				_forme("boite", Vector3(0.01, 0.035, 0.01), Transform3D(Basis.IDENTITY, Vector3(t6.x * 0.15, t6.y + 0.017, -t6.z * 0.25)), anse, 0.3, 0.6),
			]
			for k in 5:
				m6.append(_forme("boite", Vector3(t6.x * 1.01, t6.y * 0.025, t6.z * 1.01), Transform3D(Basis.IDENTITY, Vector3(0, t6.y * (0.15 + 0.15 * k), 0)), noir.darkened(0.2), 0.2, 0.8))
			return m6
		# étape 9 : la lampe d'un bouton, d'un levier ou d'un voyant est une « lueur » reliée à son contact
		# (le jeu l'allume selon le signal : id_physique « …/contact ») ; 09/12 : modèles dédiés, à leur taille
		"bouton":
			var sb := taille(r)
			var lampe := _forme("cylindre", Vector3(0.008, 0.008, 0.004) * sb, Transform3D(Basis.IDENTITY, Vector3(0, 0.0235, 0) * sb), Color.BLACK, 0.0, 1.0, "lueur")
			_lampe(lampe, "orange" if String(r["mode"]) == "interrupteur" else "vert")
			var mb := [
				_forme("boite", Vector3(0.04, 0.012, 0.04) * sb, Transform3D(Basis.IDENTITY, Vector3(0, 0.006, 0) * sb), sombre, 0.3, 0.6),
				_forme("cylindre", Vector3(0.016, 0.016, 0.004) * sb, Transform3D(Basis.IDENTITY, Vector3(0, 0.014, 0) * sb), Color(0.75, 0.76, 0.78), 0.9, 0.3),
				_forme("cylindre", Vector3(0.012, 0.012, 0.006) * sb, Transform3D(Basis.IDENTITY, Vector3(0, 0.019, 0) * sb), Color(0.17, 0.17, 0.18), 0.1, 0.5),
				lampe,
			]
			if String(r["mode"]) == "interrupteur":
				# un interrupteur a un garde jaune (on ne le touche pas par erreur)
				for cote in [-1.0, 1.0]:
					mb.append(_forme("boite", Vector3(0.004, 0.016, 0.03) * sb, Transform3D(Basis.IDENTITY, Vector3(cote * 0.018, 0.02, 0) * sb), Color(0.9, 0.72, 0.1), 0.2, 0.6))
			elif String(r["mode"]) == "poussoir_coupe":
				mb.append(_forme("cylindre", Vector3(0.018, 0.018, 0.002) * sb, Transform3D(Basis.IDENTITY, Vector3(0, 0.0125, 0) * sb), Color(0.8, 0.1, 0.08), 0.1, 0.5))
			return mb
		"levier":
			var sl := taille(r)
			var pommeau := _forme("boite", Vector3(0.012, 0.012, 0.012) * sl, Transform3D(Basis.IDENTITY, Vector3(0, 0.03, -0.035) * sl), Color.BLACK, 0.0, 1.0, "lueur")
			_lampe(pommeau, "bleu")
			var ml := [
				_forme("boite", Vector3(0.06, 0.03, 0.1) * sl, Transform3D(Basis.IDENTITY, Vector3(0, 0.015, 0) * sl), sombre, 0.3, 0.6),
				_forme("boite", Vector3(0.012, 0.002, 0.075) * sl, Transform3D(Basis.IDENTITY, Vector3(0, 0.031, 0.005) * sl), Color(0.16, 0.16, 0.16), 0.0, 0.9),
				_forme("cylindre", Vector3(0.006, 0.006, 0.09) * sl, Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.07, 0.012) * sl), Color(0.75, 0.76, 0.78), 0.9, 0.3),
				_forme("gelule", Vector3(0.013, 0.03, 0.0) * sl, Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.115, -0.004) * sl), Color(0.24, 0.24, 0.26), 0.1, 0.7),
				pommeau,
			]
			for k in 5:
				ml.append(_forme("boite", Vector3(0.008, 0.001, 0.0015) * sl, Transform3D(Basis.IDENTITY, Vector3(0.014, 0.0305, -0.03 + 0.017 * k) * sl), Color(0.9, 0.9, 0.88), 0.0, 0.5))
			return ml
		"voyant":
			var sv := taille(r)
			var dome := _forme("cylindre", Vector3(0.008, 0.01, 0.008) * sv, Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0) * sv), Color.BLACK, 0.0, 1.0, "lueur")
			_lampe(dome, String(r["couleur"]))
			return [
				_forme("cylindre", Vector3(0.012, 0.012, 0.008) * sv, Transform3D(Basis.IDENTITY, Vector3(0, 0.004, 0) * sv), sombre, 0.3, 0.6),
				_forme("cylindre", Vector3(0.0105, 0.0105, 0.003) * sv, Transform3D(Basis.IDENTITY, Vector3(0, 0.0085, 0) * sv), Color(0.75, 0.76, 0.78), 0.9, 0.3),
				dome,
			]
		"reservoir":
			var dr := dimensions_reservoir(_f(r, "volume_l"))
			var blanc := Color(0.84, 0.84, 0.82) if String(r["contenu"]) == "eau" else Color(0.32, 0.5, 0.72)
			return [
				_forme("gelule", Vector3(dr.x * 0.5, dr.y, 0.0), Transform3D(vers_z, Vector3.ZERO), blanc, 0.3, 0.45),
				_forme("cylindre", Vector3(dr.x * 0.51, dr.x * 0.51, 0.05), Transform3D(vers_z, Vector3(0, 0, -dr.y * 0.22)), sombre, 0.6, 0.5),
				_forme("cylindre", Vector3(dr.x * 0.51, dr.x * 0.51, 0.05), Transform3D(vers_z, Vector3(0, 0, dr.y * 0.22)), sombre, 0.6, 0.5),
			]
	return [_forme("boite", Vector3(0.5, 0.5, 0.5), Transform3D.IDENTITY, Color(0.8, 0.3, 0.8), 0.0, 0.8)]


# =====================================================================
# 09/12/2026 (demande de Gwenaël) : TAILLE réglable et PRISES de chaque appareil
# =====================================================================
## Taille d'un bouton, d'un levier, d'un voyant (1 : la taille normale).
static func taille(r: Dictionary) -> float:
	return clampf(float(r.get("taille", 1.0)), 0.1, 10.0)


## Ports de données d'un ordinateur (prises bleues à l'arrière) : un de plus tous les 2 kg, de 2 à 16 ; chacun sert
## jusqu'à APPAREILS_PAR_PORT appareils (un câble en bus qui passe de l'un à l'autre).
static func ports_ordinateur(masse_kg: float) -> int:
	return clampi(int(round(masse_kg / 2.0)) + 1, 2, 16)


## Les PRISES d'un appareil : où se branche chaque fil, dans le repère de la pièce. Chacune : {"borne", "pos",
## "dir" (vers où sort le fil), "genre" : « courant » (électricité, prise rouge) ou « donnees » (réseau, prise bleue)}.
## Un ordinateur a plusieurs prises « bus » (ses ports de données).
static func prises(modele: String, reglages: Dictionary) -> Array:
	var r := reglages_complets(modele, reglages)
	var out := []
	var ajouter := func(borne: String, pos: Vector3, dir: Vector3) -> void:
		out.append({"borne": borne, "pos": pos, "dir": dir, "genre": "donnees" if borne == "bus" else "courant"})
	if Capteurs.est_capteur(modele):
		var t := dimensions_capteur(modele, _f(r, "masse_kg"))
		var bornes := ["alim", "analogique", "alarme", "bus"]
		if modele == "pitot":
			var d := t.x * 1.6
			for k in 4:
				ajouter.call(bornes[k], Vector3(d * (-0.3 + 0.2 * k), 0.0, t.z * 0.5), Vector3.BACK)
		else:
			var pas_x := minf(t.x * 0.22, 0.025)
			for k in 4:
				ajouter.call(bornes[k], Vector3(pas_x * (k - 1.5), -t.y * 0.1, t.z * 0.5), Vector3.BACK)
		return out
	match modele:
		"bouton":
			var sb := taille(r)
			ajouter.call("entree", Vector3(-0.01, 0.0, 0.0) * sb, Vector3.DOWN)
			ajouter.call("sortie", Vector3(0.01, 0.0, 0.0) * sb, Vector3.DOWN)
		"levier":
			var sl := taille(r)
			ajouter.call("alim", Vector3(-0.015, 0.0, 0.03) * sl, Vector3.DOWN)
			ajouter.call("curseur", Vector3(0.015, 0.0, 0.03) * sl, Vector3.DOWN)
		"voyant":
			ajouter.call("plus", Vector3.ZERO, Vector3.DOWN)
		"batterie":
			var tb := dimensions_batterie(_f(r, "capacite_ah"))
			ajouter.call("plus", Vector3(tb.x * 0.25, tb.y + 0.02, 0.0), Vector3.UP)
		"ordinateur":
			var to := dimensions_ordinateur(_f(r, "masse_kg"))
			var n := ports_ordinateur(_f(r, "masse_kg"))
			ajouter.call("alim", Vector3(-to.x * 0.36, -to.y * 0.15, to.z * 0.5), Vector3.BACK)
			var largeur := to.x * 0.62
			var rangs := 1 if n <= 6 else 2
			var par_rang := int(ceil(float(n) / rangs))
			for k in n:
				var i := k % par_rang
				var j := k / par_rang
				var x := -to.x * 0.2 + largeur * (float(i) + 0.5) / par_rang
				ajouter.call("bus", Vector3(x, (to.y * (0.12 - 0.24 * j)) if rangs == 2 else 0.0, to.z * 0.5), Vector3.BACK)
		"propulseur":
			var s := sqrt(_f(r, "poussee_kn") / 6.0)
			ajouter.call("commande", Vector3(-0.022, 0.06, 0.049) * s, Vector3.BACK)
			ajouter.call("bus", Vector3(0.022, 0.06, 0.049) * s, Vector3.BACK)
		"moteur_fusee":
			var df := dimensions_fusee(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-df.x * 0.1, df.x * 0.12, -df.y * 0.5), Vector3.FORWARD)
			ajouter.call("bus", Vector3(df.x * 0.1, df.x * 0.12, -df.y * 0.5), Vector3.FORWARD)
		"jambe_train":
			var dj := dimensions_jambe(r)
			var bornes_j := ["alim", "analogique", "alarme", "bus"]
			for k in 4:
				ajouter.call(bornes_j[k], Vector3(dj.x * 0.32 * (k - 1.5), -0.03, 1.1 * dj.x), Vector3.BACK)
		"moteur_orientable":
			var dor := dimensions_orientable(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-dor.x * 0.12, dor.x * 0.15, -dor.y), Vector3.FORWARD)
			ajouter.call("bus", Vector3(dor.x * 0.12, dor.x * 0.15, -dor.y), Vector3.FORWARD)
		"moteur_aile_chasseur", "moteur_central_chasseur":
			var bp := boite_chasseur(modele, r)
			var yp := bp.end.y * 0.55 if modele == "moteur_aile_chasseur" and String(r["forme"]) == "demi" else bp.end.y * 0.4
			ajouter.call("commande", Vector3(-bp.size.x * 0.08, yp, bp.position.z), Vector3.FORWARD)
			ajouter.call("bus", Vector3(bp.size.x * 0.08, yp, bp.position.z), Vector3.FORWARD)
		"levage_escamotable":
			var dle := dimensions_levage(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-dle.x * 0.2, -0.04, dle.x * 0.52), Vector3.DOWN)
			ajouter.call("bus", Vector3(dle.x * 0.2, -0.04, dle.x * 0.52), Vector3.DOWN)
		"micro_propulseur":
			var sm := echelle_micro(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-0.009, 0.018, 0.018) * sm, Vector3.BACK)
			ajouter.call("bus", Vector3(0.009, 0.018, 0.018) * sm, Vector3.BACK)
		"moteur_ionique":
			var dl := dimensions_ionique(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-dl.x * 0.15, dl.x * 0.25, -dl.y * 0.5), Vector3.FORWARD)
			ajouter.call("bus", Vector3(dl.x * 0.15, dl.x * 0.25, -dl.y * 0.5), Vector3.FORWARD)
		"moteur_levage":
			var dh := dimensions_levage(_f(r, "poussee_kn"))
			ajouter.call("commande", Vector3(-dh.x * 0.15, dh.y * 0.5, 0.0), Vector3.UP)
			ajouter.call("bus", Vector3(dh.x * 0.15, dh.y * 0.5, 0.0), Vector3.UP)
	return out


## (09/12) Les prises d'un propulseur ou d'un moteur du chasseur d'origine (dessiné par le modèle Blender, sans
## prises à lui) : deux prises (commande, données) posées à côté de sa tuyère, dans le repère du vaisseau.
static func prises_brutes(p: Dictionary) -> Array:
	var t := String(p.get("type", ""))
	if not (t in ["moteur", "propulseur"]) or not p.has("point") or not p.has("direction"):
		return []
	var point: Vector3 = p["point"]
	var dir: Vector3 = (p["direction"] as Vector3).normalized()     # sens de la poussée (le jet va à l'opposé)
	var cote := dir.cross(Vector3.UP)
	if cote.length() < 0.1:
		cote = dir.cross(Vector3.BACK)
	cote = cote.normalized()
	var dessus := cote.cross(dir).normalized()
	if dessus.y < 0.0 and absf(dir.y) < 0.9:
		dessus = -dessus
	var kn := float(p.get("poussee_n", 6000.0)) / 1000.0
	var pos: Vector3
	var sortie: Vector3
	var ecart: float
	if t == "propulseur":
		# encastré dans la coque : les prises sur la coque, à côté de la buse, tournées vers dehors
		var s := sqrt(kn / 6.0)
		pos = point + cote * 0.1 * s
		sortie = -dir
		ecart = 0.025 * s
	elif String(p.get("role", "")) == "levage":
		var dh := dimensions_levage(kn)
		pos = point + cote * dh.x * 0.6
		sortie = -dir
		ecart = 0.03
	else:
		# moteur principal : sur le dessus de sa tuyère, un peu en avant de la sortie
		var d := dimensions_ionique(kn).x
		pos = point + dir * d * 0.35 + dessus * d * 0.47
		sortie = dessus
		ecart = 0.03
	var lat := cote if t != "moteur" or String(p.get("role", "")) == "levage" else cote
	return [{"borne": "commande", "pos": pos - lat * ecart, "dir": sortie, "genre": "courant"},
		{"borne": "bus", "pos": pos + lat * ecart, "dir": sortie, "genre": "donnees"}]


## Le dessin de prises déjà placées (repère où sont leurs « pos ») : culot, prise rouge ou bleue, trou.
static func dessin_de_prises(liste: Array, rp: float) -> Array:
	var out := []
	for q in liste:
		var dir: Vector3 = q["dir"]
		var base := Basis(Quaternion(Vector3.UP, dir)) if not dir.is_equal_approx(Vector3.DOWN) else Basis(Vector3.RIGHT, PI)
		var pos: Vector3 = q["pos"]
		var couleur: Color = COULEUR_PRISE_DONNEES if q["genre"] == "donnees" else COULEUR_PRISE_COURANT
		out.append(_palette(_forme("cylindre", Vector3(rp * 1.35, rp * 1.35, rp * 0.6), Transform3D(base, pos + dir * rp * 0.3), Color(0.17, 0.17, 0.18), 0.6, 0.5)))
		out.append(_palette(_forme("cylindre", Vector3(rp, rp, rp * 1.6), Transform3D(base, pos + dir * rp * 1.2), couleur, 0.3, 0.45)))
		out.append(_palette(_forme("cylindre", Vector3(rp * 0.45, rp * 0.45, rp * 0.2), Transform3D(base, pos + dir * rp * 2.05), Color(0.17, 0.17, 0.18), 0.6, 0.5)))
	return out


## Les prises telles que le plan les garde, sur le « contact » (ou la poussée) : décalage depuis son point.
static func _prises_contact(modele: String, r: Dictionary, point: Vector3) -> Array:
	var out := []
	for q in prises(modele, r):
		out.append({"borne": String(q["borne"]), "decalage": _arr((q["pos"] as Vector3) - point), "dir": _arr(q["dir"] as Vector3)})
	return out


## Le dessin des prises : un culot sombre, la prise (rouge : courant ; bleue : données) et son trou.
static func _dessin_prises(modele: String, reglages: Dictionary) -> Array:
	var out := []
	var r := reglages_complets(modele, reglages)
	var petit: bool = modele in ["bouton", "levier", "voyant"]
	var echelle := taille(r) if petit else 1.0
	var liste := prises(modele, r)
	# les prises ne se touchent pas : sur un petit capteur, elles sont plus petites
	var ecart := INF
	for i in liste.size():
		for j in range(i + 1, liste.size()):
			ecart = minf(ecart, (liste[i]["pos"] as Vector3).distance_to(liste[j]["pos"]))
	for q in liste:
		var dir: Vector3 = q["dir"]
		var base := Basis(Quaternion(Vector3.UP, dir)) if not dir.is_equal_approx(Vector3.DOWN) else Basis(Vector3.RIGHT, PI)
		var pos: Vector3 = q["pos"]
		var grand := boite(modele, r).size.length()
		var rp := minf((0.0035 * echelle) if petit else clampf(0.012 * sqrt(grand / 0.4), 0.004, 0.03), ecart * 0.3)
		var couleur: Color = COULEUR_PRISE_DONNEES if q["genre"] == "donnees" else COULEUR_PRISE_COURANT
		out.append(_forme("cylindre", Vector3(rp * 1.35, rp * 1.35, rp * 0.6), Transform3D(base, pos + dir * rp * 0.3), Color(0.17, 0.17, 0.18), 0.6, 0.5))
		out.append(_forme("cylindre", Vector3(rp, rp, rp * 1.6), Transform3D(base, pos + dir * rp * 1.2), couleur, 0.3, 0.45))
		out.append(_forme("cylindre", Vector3(rp * 0.45, rp * 0.45, rp * 0.2), Transform3D(base, pos + dir * rp * 2.05), Color(0.17, 0.17, 0.18), 0.6, 0.5))
	return out


## Capteur : boîtier gris bleu, une pastille cyan sur sa face qui mesure (radar : dessus = face qui émet ; Pitot :
## un tube vers l'avant), et une flèche jaune vers l'avant (−Z) pour voir ses axes.
static func _dessin_capteur(modele: String, t: Vector3) -> Array:
	var corps := Color(0.28, 0.34, 0.42)
	var cyan := Color(0.2, 0.78, 0.9)
	var jaune := Color(0.92, 0.72, 0.15)
	var m := []
	if modele == "pitot":
		var d := t.x
		m.append(_forme("boite", Vector3(d * 1.6, d * 1.6, t.z * 0.25), Transform3D(Basis.IDENTITY, Vector3(0, 0, t.z * 0.375)), corps, 0.6, 0.4))
		m.append(_forme("cylindre", Vector3(d * 0.25, d * 0.25, t.z * 0.75), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -t.z * 0.125)), Color(0.75, 0.76, 0.78), 0.9, 0.25))
		m.append(_forme("boite", Vector3(d * 0.6, d * 0.6, 0.01), Transform3D(Basis.IDENTITY, Vector3(0, 0, -t.z * 0.5)), cyan, 0.0, 0.3))
		return m
	# (09/12 : un modèle dédié par capteur ; le boîtier garde la taille que la physique voit)
	var s := minf(t.x, t.z)
	var metal := Color(0.7, 0.71, 0.73)
	var sombre := Color(0.17, 0.17, 0.18)
	var dessus := t.y * 0.5
	match modele:
		"accelerometre", "gyroscope":
			# semelle à 4 vis, puis le capteur : un cube (accéléromètre) ou une boîte ronde (gyroscope)
			m.append(_forme("boite", Vector3(t.x, t.y * 0.18, t.z), Transform3D(Basis.IDENTITY, Vector3(0, -t.y * 0.41, 0)), corps.darkened(0.2), 0.6, 0.45))
			for i in 4:
				var vx := (t.x * 0.4) * (1.0 if i % 2 == 0 else -1.0)
				var vz := (t.z * 0.4) * (1.0 if i < 2 else -1.0)
				m.append(_forme("cylindre", Vector3(s * 0.06, s * 0.06, t.y * 0.06), Transform3D(Basis.IDENTITY, Vector3(vx, -t.y * 0.3, vz)), metal, 0.9, 0.3))
			if modele == "accelerometre":
				m.append(_forme("boite", Vector3(t.x * 0.7, t.y * 0.82, t.z * 0.7), Transform3D(Basis.IDENTITY, Vector3(0, t.y * 0.09, 0)), corps, 0.5, 0.45))
			else:
				m.append(_forme("cylindre", Vector3(s * 0.38, s * 0.38, t.y * 0.82), Transform3D(Basis.IDENTITY, Vector3(0, t.y * 0.09, 0)), corps, 0.6, 0.4))
				m.append(_forme("cylindre", Vector3(s * 0.2, s * 0.2, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.002, 0)), metal, 0.9, 0.3))
			m.append(_forme("boite", Vector3(s * 0.3, 0.004, s * 0.3), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.003, 0)), cyan, 0.0, 0.3))
		"altimetre_radar":
			# boîtier plat, ses deux antennes (une émet, une reçoit) sur la face +Y, ailettes de refroidissement dessous
			m.append(_forme("boite", t * Vector3(1.0, 0.7, 1.0), Transform3D(Basis.IDENTITY, Vector3(0, -t.y * 0.15, 0)), corps, 0.5, 0.45))
			for cote in [-1.0, 1.0]:
				m.append(_forme("boite", Vector3(t.x * 0.4, 0.006, t.z * 0.8), Transform3D(Basis.IDENTITY, Vector3(cote * t.x * 0.23, dessus - t.y * 0.3 + 0.003, 0)), Color(0.92, 0.9, 0.82), 0.0, 0.6))
				for k in 4:
					m.append(_forme("boite", Vector3(t.x * 0.3, 0.003, t.z * 0.06), Transform3D(Basis.IDENTITY, Vector3(cote * t.x * 0.23, dessus - t.y * 0.3 + 0.0065, -t.z * 0.3 + t.z * 0.2 * k)), cyan, 0.0, 0.3))
			for k in 6:
				m.append(_forme("boite", Vector3(t.x * 0.9, t.y * 0.3, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, -dessus + t.y * 0.15, -t.z * 0.4 + t.z * 0.16 * k)), corps.darkened(0.3), 0.7, 0.4))
		"barometre":
			# boîte ronde et sa prise d'air (petit tube vers l'avant)
			m.append(_forme("cylindre", Vector3(s * 0.48, s * 0.48, t.y), Transform3D.IDENTITY, corps, 0.6, 0.4))
			m.append(_forme("cylindre", Vector3(s * 0.08, s * 0.08, t.z * 0.5), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -t.z * 0.5)), metal, 0.9, 0.3))
			m.append(_forme("cylindre", Vector3(s * 0.3, s * 0.3, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.002, 0)), cyan, 0.0, 0.3))
		"thermometre":
			# pastille collée sur la coque, et sa sonde (une aiguille de métal) vers le dehors
			m.append(_forme("cylindre", Vector3(s * 0.48, s * 0.48, t.y * 0.6), Transform3D(Basis.IDENTITY, Vector3(0, -t.y * 0.2, 0)), corps, 0.6, 0.4))
			m.append(_forme("cylindre", Vector3(s * 0.07, s * 0.04, t.y * 0.9), Transform3D(Basis.IDENTITY, Vector3(0, t.y * 0.45, 0)), metal, 0.9, 0.3))
			m.append(_forme("cylindre", Vector3(s * 0.05, s * 0.05, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, t.y * 0.9, 0)), cyan, 0.0, 0.3))
		"capteur_cabine":
			# boîtier à grille d'aération (l'air de la cabine entre par les fentes)
			m.append(_forme("boite", t, Transform3D.IDENTITY, corps, 0.5, 0.45))
			for k in 5:
				m.append(_forme("boite", Vector3(t.x * 0.7, 0.003, t.z * 0.08), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.0015, -t.z * 0.32 + t.z * 0.16 * k)), sombre, 0.0, 0.9))
			m.append(_forme("boite", Vector3(s * 0.15, 0.004, s * 0.15), Transform3D(Basis.IDENTITY, Vector3(t.x * 0.38, dessus + 0.002, t.z * 0.38)), cyan, 0.0, 0.3))
		"centrale_navigation":
			# gros boîtier à ailettes, plaque signalétique et voyant
			m.append(_forme("boite", t * Vector3(0.9, 1.0, 1.0), Transform3D.IDENTITY, corps, 0.5, 0.45))
			for cote in [-1.0, 1.0]:
				for k in 6:
					m.append(_forme("boite", Vector3(t.x * 0.05, t.y * 0.8, 0.004), Transform3D(Basis.IDENTITY, Vector3(cote * t.x * 0.475, 0, -t.z * 0.4 + t.z * 0.16 * k)), corps.darkened(0.3), 0.7, 0.4))
			m.append(_forme("boite", Vector3(t.x * 0.5, 0.003, t.z * 0.3), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.0015, -t.z * 0.15)), Color(0.85, 0.86, 0.8), 0.6, 0.4))
			m.append(_forme("boite", Vector3(s * 0.12, 0.004, s * 0.12), Transform3D(Basis.IDENTITY, Vector3(t.x * 0.3, dessus + 0.002, t.z * 0.3)), cyan, 0.0, 0.3))
		_:
			m.append(_forme("boite", t, Transform3D.IDENTITY, corps, 0.5, 0.45))
			m.append(_forme("boite", Vector3(s * 0.4, 0.01, s * 0.4), Transform3D(Basis.IDENTITY, Vector3(0, dessus + 0.004, 0)), cyan, 0.0, 0.3))
	# la flèche jaune : son avant (−Z), pour voir ses axes
	m.append(_forme("boite", Vector3(s * 0.12, t.y * 0.3, t.z * 0.5), Transform3D(Basis.IDENTITY, Vector3(0, dessus + t.y * 0.15, -t.z * 0.2)), jaune, 0.2, 0.5))
	return m


static func _forme(forme: String, taille: Vector3, xf: Transform3D, couleur: Color, metal: float, rugosite: float, role := "") -> Dictionary:
	return {"forme": forme, "taille": taille, "xf": xf, "couleur": couleur, "metal": metal, "rugosite": rugosite, "role": role, "vitre": false}

# (12/12/2026, « ces pièces ne sont pas très belles ») : quelques teintes partagées (le jeu dessine d'un coup
# ce qui a la même teinte), un tube entre deux points, la soufflante de levage et l'aile profilée.
const SOMBRE := Color(0.2, 0.205, 0.22)
const GRIS_MECA := Color(0.3, 0.3, 0.33)
const GRIS_BLOC := Color(0.5, 0.51, 0.54)
const ACIER_CLAIR := Color(0.82, 0.83, 0.85)
const TITANE_DESSIN := Color(0.56, 0.57, 0.6)
const OR_FEUILLE := Color(0.85, 0.65, 0.3)
const JAUNE_SECU := Color(0.92, 0.72, 0.15)
const PNEU := Color(0.17, 0.17, 0.18)


## Un tube (cylindre) de a à b.
static func _tube(a: Vector3, b: Vector3, rayon: float, couleur: Color, metal: float, rugosite: float) -> Dictionary:
	var d := b - a
	var l := maxf(d.length(), 0.001)
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var base := Basis(x, y, x.cross(y))
	return _forme("cylindre", Vector3(rayon, rayon, l), Transform3D(base, (a + b) * 0.5), couleur, metal, rugosite)


## Soufflante de levage (diamètre d, hauteur h, centrée en y0 ; sortie vers −Y) : carter, cerclages, lèvre
## d'entrée arrondie, moyeu et 14 pales vus par le dessus, 5 volets de sortie, lueur et jet.
static func _corps_levage(d: float, h: float, y0: float) -> Array:
	var vers_bas := Basis(Vector3.RIGHT, PI)
	var levre := minf(0.06 * d, 0.12 * h)
	var haut := y0 + h * 0.5 - levre           # haut du carter (fermé) : la soufflante est juste au-dessus
	var f := [
		_forme("cylindre", Vector3(d * 0.48, d * 0.46, h - levre), Transform3D(Basis.IDENTITY, Vector3(0, y0 - levre * 0.5, 0)), TITANE_DESSIN, 0.85, 0.35),
		_forme("tore", Vector3(d * 0.5, d * 0.5 - 2.0 * levre, 0.0), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h * 0.5 - levre, 0)), ACIER_CLAIR, 0.9, 0.3),
		_forme("cylindre", Vector3(d * 0.485, d * 0.485, h * 0.07), Transform3D(Basis.IDENTITY, Vector3(0, y0 + h * 0.12, 0)), SOMBRE, 0.6, 0.5),
		_forme("cylindre", Vector3(d * 0.475, d * 0.475, h * 0.07), Transform3D(Basis.IDENTITY, Vector3(0, y0 - h * 0.3, 0)), SOMBRE, 0.6, 0.5),
		# dans l'entrée (posés sur le haut du carter) : fond sombre, moyeu en ogive, pales
		_forme("cylindre", Vector3(d * 0.4, d * 0.4, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, haut + 0.002, 0)), SOMBRE, 0.6, 0.5),
		_forme("cylindre", Vector3(d * 0.03, d * 0.1, levre * 1.6), Transform3D(Basis.IDENTITY, Vector3(0, haut + levre * 0.8, 0)), GRIS_MECA, 0.9, 0.3),
		_forme("cylindre", Vector3(d * 0.4, d * 0.4, 0.008), Transform3D(Basis.IDENTITY, Vector3(0, y0 - h * 0.5 - 0.004, 0)), SOMBRE, 0.6, 0.6),
		_forme("cylindre", Vector3(d * 0.4, d * 0.4, 0.01), Transform3D(Basis.IDENTITY, Vector3(0, y0 - h * 0.5 - 0.035, 0)), Color.BLACK, 0.0, 1.0, "lueur"),
		_forme("panache", Vector3(d * 0.4, d * 0.1, d * 2.0), Transform3D(vers_bas, Vector3(0, y0 - h * 0.5 - 0.03, 0)), Color(0.0, 0.25, 1.0), 0.0, 1.0, "panache"),
	]
	for k in 14:
		var a := TAU * float(k) / 14.0
		var base := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, deg_to_rad(28.0))
		f.append(_forme("boite", Vector3(d * 0.27, d * 0.006, d * 0.06), Transform3D(base, Vector3(0, haut + levre * 0.55, 0) + Basis(Vector3.UP, a) * Vector3(d * 0.235, 0, 0)), GRIS_MECA, 0.9, 0.3))
	for k in 5:
		var z := d * 0.3 * (float(k) / 2.0 - 1.0)
		var w := 2.0 * sqrt(maxf(0.0, pow(d * 0.42, 2.0) - z * z))
		f.append(_forme("boite", Vector3(w, d * 0.07, d * 0.012), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(12.0)), Vector3(0, y0 - h * 0.5 + d * 0.03, z)), SOMBRE, 0.6, 0.5))
	return f


## Aile de profil NACA 00xx (épaisseur relative 9 %, comme sa masse), d'envergure b le long de +X et de corde c
## (bord d'attaque en −Z) : peau de carbone, bord d'attaque en métal, traits du volet, saumon fermé.
static func _aile_profilee(b: float, c: float) -> Array:
	var carbone := _couleur("composite_carbone")
	var f := []
	for dessus in [true, false]:
		f.append(_peau_aile(b, c, 0.06, 1.0, dessus, carbone, 0.0, 0.35))
		f.append(_peau_aile(b, c, 0.0, 0.06, dessus, ACIER_CLAIR, 0.9, 0.3))
		var yv := _epaisseur_naca(0.76) * c * (1.0 if dessus else -1.0)
		f.append(_forme("boite", Vector3(b * 0.94, 0.002, 0.006), Transform3D(Basis.IDENTITY, Vector3(b * 0.5, yv, c * 0.26)), SOMBRE, 0.6, 0.5))
	f.append(_saumon(b, c, SOMBRE))
	return f


static func _epaisseur_naca(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 5.0 * 0.09 * (0.2969 * sqrt(u) - 0.126 * u - 0.3516 * u * u + 0.2843 * u * u * u - 0.1036 * u * u * u * u)


static func _pente_naca(u: float) -> float:
	u = maxf(u, 1e-4)
	return 5.0 * 0.09 * (0.5 * 0.2969 / sqrt(u) - 0.126 - 2.0 * 0.3516 * u + 3.0 * 0.2843 * u * u - 4.0 * 0.1036 * u * u * u)


## Une bande de la peau (de u0 à u1 de la corde, dessus ou dessous), de x = 0 à x = b.
static func _peau_aile(b: float, c: float, u0: float, u1: float, dessus: bool, couleur: Color, metal: float, rugosite: float) -> Dictionary:
	var n := 10
	var sommets := []
	var normales := []
	var sg := 1.0 if dessus else -1.0
	for x in [0.0, b]:
		for i in n + 1:
			var t := float(i) / float(n)
			var u := u0 + (u1 - u0) * 0.5 * (1.0 - cos(PI * t))
			sommets.append(Vector3(x, sg * _epaisseur_naca(u) * c, -c * 0.5 + u * c))
			normales.append(Vector3(0.0, sg, -_pente_naca(u)).normalized())
	var tris := []
	for i in n:
		tris.append_array([i, i + 1, n + 1 + i, i + 1, n + 2 + i, n + 1 + i])
	var fp := _forme("panneau", Vector3(b, 0.09 * c, c), Transform3D.IDENTITY, couleur, metal, rugosite)
	fp["sommets"] = sommets
	fp["triangles"] = tris
	fp["normales"] = normales
	fp["epaisseur"] = 0.0005
	return fp


## Le bout de l'aile (x = b) fermé : un éventail autour du milieu du profil.
static func _saumon(b: float, c: float, couleur: Color) -> Dictionary:
	var n := 12
	var sommets := [Vector3(b, 0.0, 0.0)]
	var normales := [Vector3.RIGHT]
	for i in 2 * n:
		var dessus := i < n
		var t := float(i % n) / float(n)
		var u := 0.5 * (1.0 - cos(PI * t)) if dessus else 0.5 * (1.0 + cos(PI * t))
		sommets.append(Vector3(b, (1.0 if dessus else -1.0) * _epaisseur_naca(u) * c, -c * 0.5 + u * c))
		normales.append(Vector3.RIGHT)
	var tris := []
	for i in 2 * n:
		tris.append_array([0, 1 + i, 1 + (i + 1) % (2 * n)])
	var fp := _forme("panneau", Vector3(0.01, 0.09 * c, c), Transform3D.IDENTITY, couleur, 0.0, 0.4)
	fp["sommets"] = sommets
	fp["triangles"] = tris
	fp["normales"] = normales
	fp["epaisseur"] = 0.0005
	return fp



## Étape 9 : une lampe de l'électronique (couleur allumée ; le jeu la relie au contact de sa pièce).
static func _lampe(f: Dictionary, couleur: String) -> void:
	var c: Color = COULEURS_VOYANT.get(couleur, COULEURS_VOYANT["vert"])
	f["lueur_faible"] = c.darkened(0.5)
	f["lueur_forte"] = c
	f["sortie_physique"] = "contact"


static func _couleur(matiere: String) -> Color:
	var c = Catalogue.MATIERES.get(matiere, {}).get("couleur", [0.6, 0.6, 0.6])
	return Color(float(c[0]), float(c[1]), float(c[2]))


static func _metal(matiere: String) -> float:
	return float(Catalogue.MATIERES.get(matiere, {}).get("metal", 0.5))


## Poli (0) à mat (1), selon la matière (11/12/2026 : chaque matière a son aspect).
static func _rugosite(matiere: String, defaut := 0.45) -> float:
	return float(Catalogue.MATIERES.get(matiere, {}).get("rugosite", defaut))


# =====================================================================
# (12/12/2026) MOTEURS DU CHASSEUR : dessinés avec les triangles de son modèle Blender
# (modele3d/pieces_chasseur/extraire_moteurs.py écrit les fichiers, repère de la pièce, chasseur de 200 kN)
# =====================================================================
const FICHIER_MOTEUR_AILE := "res://modeles/pieces_chasseur/moteur_aile.json"
const FICHIER_MOTEUR_CENTRAL := "res://modeles/pieces_chasseur/moteur_central.json"
const KG_PAR_KN_CHASSEUR := 1.9   # réacteurs d'aile du chasseur : 380 kg pour 200 kN
static var _donnees_chasseur := {}


## Le fichier d'un moteur du chasseur (lu une fois) ; chaque morceau reçoit sa boîte (« boite »).
static func donnees_chasseur(fichier: String) -> Dictionary:
	if not _donnees_chasseur.has(fichier):
		var d = JSON.parse_string(FileAccess.get_file_as_string(fichier))
		if not d is Dictionary:
			push_error("moteur du chasseur : fichier illisible " + fichier)
			d = {"haut": [], "bas": [], "morceaux": [], "rayon_m": 0.6, "longueur_m": 3.0, "sortie_jet_z": 1.5,
				"anneaux_m": [0.26, 0.26, 0.28], "lueur": {"z": 1.3, "rayon": 0.3}}
		for cle in ["haut", "bas", "morceaux"]:
			for m in d.get(cle, []):
				var t: Array = m["sommets"]
				var lo := Vector3(INF, INF, INF)
				var hi := -lo
				for i in range(0, t.size() - 2, 3):
					var v := Vector3(t[i], t[i + 1], t[i + 2])
					lo = lo.min(v)
					hi = hi.max(v)
				m["boite"] = AABB(lo, hi - lo) if t.size() >= 3 else AABB()
		_donnees_chasseur[fichier] = d
	return _donnees_chasseur[fichier]


## Taille d'un moteur du chasseur pour sa poussée (1 = celui du chasseur, 200 kN).
static func echelle_chasseur(poussee_kn: float) -> float:
	return sqrt(maxf(poussee_kn, 1.0) / 200.0)


## La boîte d'un moteur du chasseur (tuyère droite).
static func boite_chasseur(modele: String, r: Dictionary) -> AABB:
	var s := echelle_chasseur(_f(r, "poussee_kn"))
	var cles := ["morceaux"]
	var fichier := FICHIER_MOTEUR_CENTRAL
	if modele == "moteur_aile_chasseur":
		fichier = FICHIER_MOTEUR_AILE
		cles = ["haut"] if String(r.get("forme", "entier")) == "demi" else ["haut", "bas"]
	var d := donnees_chasseur(fichier)
	var b := AABB()
	var premier := true
	for cle in cles:
		for m in d.get(cle, []):
			var bm: AABB = m["boite"]
			b = bm if premier else b.merge(bm)
			premier = false
	var bs := AABB(b.position * s, b.size * s)
	if modele == "moteur_aile_chasseur" and String(r.get("forme", "entier")) == "sur_mat":
		bs = bs.merge(boite_mat(s, float(d["rayon_m"]) * s))
	return bs


## Le mât d'un moteur d'aile « sur mât » : sous le moteur, sa semelle à 35 cm sous lui (chasseur de 200 kN).
const KG_PAR_KN_MAT := 0.1
static func boite_mat(s: float, rayon: float) -> AABB:
	var bas := -rayon - 0.35 * s
	var haut := -rayon + 0.15 * s
	return AABB(Vector3(-0.08 * s, bas, -1.375 * s), Vector3(0.16 * s, haut - bas, 2.3 * s))


## Une forme « maillage » : les triangles d'un morceau du modèle, centrés sur sa boîte (le dessin les recentre).
static func _forme_maillage(fichier: String, cle: String, i: int, m: Dictionary, s: float) -> Dictionary:
	var b: AABB = m["boite"]
	var c: Array = m["couleur"]
	var f := _forme("maillage", b.size * s, Transform3D(Basis.IDENTITY, b.get_center() * s), Color(c[0], c[1], c[2]),
		float(m["metal"]), float(m["rugosite"]))
	f["tris"] = m["sommets"]
	f["centre"] = b.get_center()
	f["echelle"] = s
	f["cle_maillage"] = "%s|%s|%d|%.4f" % [fichier, cle, i, s]
	return f


## La lueur d'un demi-moteur : un demi-disque (au-dessus du plat), tourné vers l'arrière.
static func _demi_disque_lueur(rayon: float, z: float) -> Dictionary:
	var t := []
	var n := 12
	for k in n:
		var a0 := PI * k / n
		var a1 := PI * (k + 1) / n
		t.append_array([0.0, 0.0, 0.0, rayon * cos(a0), rayon * sin(a0), 0.0, rayon * cos(a1), rayon * sin(a1), 0.0])
	var b := AABB(Vector3(-rayon, 0, 0), Vector3(2.0 * rayon, rayon, 0.0))
	var f := _forme("maillage", b.size, Transform3D(Basis.IDENTITY, Vector3(0, rayon * 0.5, z)), Color.BLACK, 0.0, 1.0, "lueur")
	f["tris"] = t
	f["centre"] = b.get_center()
	f["echelle"] = 1.0
	f["cle_maillage"] = "demi_disque|%.4f" % rayon
	return f
