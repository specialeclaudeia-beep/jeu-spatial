extends Node3D
## L'ATELIER : un écran à part du jeu. Le vaisseau est posé dans le hangar, sur ses roues ; on tourne autour
## comme dans Blender, on choisit une pièce (dans la liste de gauche ou en cliquant dessus) et sa fiche
## s'ouvre à droite. Le tableau ingénieur, en haut, donne les chiffres du vaisseau entier.
## « Lancer » charge le jeu (seulement à ce moment : l'atelier est alors libéré), vaisseau posé au sol
## devant le hangar. Dans le jeu, F3 ramène ici.
##
## Étape 3 : on CONSTRUIT. Les pièces toutes faites du catalogue (moteurs, propulseurs, ailes, boîtes,
## réservoirs, poutres, plaques) se posent sur le vaisseau : grille de 10 cm (Ctrl : sans grille), rotation
## par pas de 15° (R, T, E), symétrie gauche-droite (M). On les déplace (G), on les règle dans leur fiche,
## on les duplique (Maj + D), on les supprime (Suppr), et on enlève des modules entiers du chasseur (ailes,
## trains…). Ctrl + Z / Ctrl + Y : annuler / refaire. Une pièce qui ne touche rien est en rouge, et
## « Lancer » est refusé tant qu'il y en a. Plusieurs vaisseaux, chacun son nom, enregistrés dans
## user://vaisseaux/ (Ctrl + S, et tout seul toutes les 2 minutes, au lancement et en quittant).
##
## Étape 4 : l'ANALYSE INGÉNIEUR. Ctrl + clic choisit plusieurs pièces à la fois : la fiche analyse la
## sélection (masse, part, centre, inertie propre, ce que devient le vaisseau sans elle) et une petite boule
## bleue montre son centre de gravité. Un clic sur une tuile du tableau ouvre sa page détaillée : répartition
## des masses, poussées et couple (moteur par moteur et axe par axe, flèche violette du couple), symétrie
## gauche-droite (pièces sans jumelle en orange). La SALLE À PART (touche I, ou « / » du pavé) : la sélection
## (et ce qui est posé dessus) est montrée seule, sur un plateau, avec ses propres chiffres ; on peut y poser
## des pièces dessus, puis « Remettre en place » (I) : tout revient, rien n'a bougé dans le plan.
##
## Étape 5 : le CONTRÔLE AVANT LE VOL (scripts/atelier/controle_vol.gd). La 9e tuile du tableau, « AVANT LE
## VOL », dit si le vaisseau est prêt : vitesse du PC estimée (le jeu dessine désormais chaque pièce du plan,
## et fusionne les pièces posées de même matière), lumière (couleurs impossibles, vitres, pièce devant la
## verrière), au sol (il tient sur ses roues ?), en vol, symétrie. « Lancer » refuse ce qui casserait le
## jeu (pièce qui flotte, vaisseau trop lourd pour le PC) ; pour un simple avertissement, une fenêtre
## explique et propose « Lancer quand même ».
##
## Étape 6 : l'ARMATURE (scripts/atelier/armature.gd). Dans le catalogue, « Armature : tracer des poutres »
## (clic, clic : une poutre ; les suivantes partent du bout de la dernière ; finir sur une poutre la coupe en
## T ; les connecteurs se font tout seuls) et « Armature : remplir une zone » (une zone fermée par 3 ou 4
## poutres s'allume en vert : clic pour y mettre un panneau). G sur un connecteur le déplace (ses poutres et
## ses panneaux suivent). Symétrie (M), annuler, enregistrer : comme les pièces posées.
##
## Visuel PROVISOIRE (hangar, menus, couleurs, dessin des pièces posées). La physique, elle, est la vraie :
## après chaque changement, le vaisseau est reconstruit par le même code que le jeu (plan → physique), il se
## repose sur ses roues, et le tableau ingénieur est recalculé.

const Analyse = preload("res://scripts/atelier/analyse.gd")
const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const Style = preload("res://scripts/atelier/style.gd")
const Hangar = preload("res://scripts/atelier/hangar.gd")
const CameraAtelier = preload("res://scripts/atelier/camera_atelier.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const ModeleVaisseau = preload("res://scripts/modele_vaisseau.gd")
const Partie = preload("res://scripts/partie.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const DessinVaisseau = preload("res://scripts/dessin_vaisseau.gd")
const ControleVol = preload("res://scripts/atelier/controle_vol.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const VieABord = preload("res://scripts/physique/vie_a_bord.gd")
const Commandes = preload("res://scripts/commandes.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
const Vignettes = preload("res://scripts/atelier/vignettes.gd")
const Cockpits = preload("res://scripts/atelier/cockpits.gd")

const MODELE_EXTERIEUR := "res://modeles/vaisseau/vaisseau_exterieur.glb"
const MODELE_COCKPIT := "res://modeles/vaisseau/cockpit.glb"
const MODELE_DROIDE := "res://modeles/vaisseau/droide.glb"
const REGLAGES := "user://atelier.cfg"
const COUCHE_PIECES := 2                 # couche des formes cliquables (une par maillage du vaisseau)
const COUCHE_SALLE := 3                  # en plus, celles de la salle à part (les seules qu'on touche alors)
const CALQUE_CACHE := 20                 # calque d'affichage des maillages cachés par la salle à part
const RAYON_PLANETE := 600000.0          # comme le jeu : le hangar est sur la planète
const GRAVITE_SURFACE := 9.81
const GRILLE := 0.1                      # m : pas de la grille de pose (Ctrl : pose libre)
const PAS_ROTATION := 15.0               # degrés
const MARGE_CONTACT := 0.04              # m : une pièce à moins de 4 cm d'une autre la touche
const SAUVEGARDE_AUTO_S := 120.0
const AIDE_POUTRE := "Clic : départ, clic : arrivée (les poutres s'enchaînent)   ·   sur une poutre : la couper (connecteur en T)   ·   Ctrl : sans la grille   ·   Maj : le long d'un axe   ·   M : symétrie   ·   Échap ou clic droit : lâcher le départ, puis arrêter"
const AIDE_REMPLIR := "Clic sur une zone verte : la remplir (une zone déjà remplie prend ces réglages)   ·   M : symétrie   ·   Échap ou clic droit : arrêter"
const AIDE_DEPLACER := "Clic : poser le connecteur là   ·   Ctrl : sans la grille   ·   Maj : le long d'un axe   ·   Échap ou clic droit : annuler"
const AIDE := "Molette (ou Alt + clic) : tourner   ·   Maj + molette : déplacer   ·   Roulette : zoom   ·   Clic : choisir (Ctrl : plusieurs)   ·   I : salle à part   ·   G : déplacer la pièce   ·   Maj + D : dupliquer   ·   Suppr : enlever   ·   Ctrl + Z / Ctrl + Y : annuler / refaire   ·   M : symétrie   ·   Ctrl + S : enregistrer"
const AIDE_FIL := "Clic sur un point bleu (batterie, bouton, levier, voyant, capteur, ordinateur, propulseur) : tirer le fil   ·   M : symétrie (le fil va aussi à la jumelle)   ·   Échap ou clic droit : arrêter"
const AIDE_CHEMIN := "Clic sur une paroi (ou à l'intérieur) : le fil passe par là   ·   Retour arrière : enlever le dernier point   ·   Échap ou clic droit : fini"
const AIDE_DRONE := "DRONE : Z Q S D pour voler, A / E pour descendre / monter, Maj : plus vite, molette : avancer, clic molette en glissant : regarder   ·   menu Caméra ▾ : quitter le drone"
const AIDE_POSE := "Clic : poser (Maj + clic : en poser d'autres)   ·   R / T / E : tourner de 15° (Maj : dans l'autre sens)   ·   Ctrl : sans la grille de 10 cm   ·   M : symétrie   ·   Échap ou clic droit : annuler"

var plan
var analyse
var edition                              # le plan en cours de construction (annuler, refaire, enregistrer)
var dessin                               # dessin du vaisseau : modules enlevés cachés, pièces posées dessinées
var rouvrir_apres_nouveau := true        # « Nouveau » rouvre l'atelier sur le vaisseau neuf (les tests : non)
var dossier_vaisseaux := Edition.DOSSIER # où les vaisseaux sont enregistrés (les tests en prennent un autre)
var vaisseau_pose                        # la physique, posée sur le sol du hangar (donne la pose du modèle)
## Étape 7 : pose essayée dans le hangar ({ailes, train, vertical}) ; vide : celle du hangar (train sorti,
## ailes repliées). _essai : un mouvement en cours {commande, cible}.
var commandes_essai := {}
var _essai := {}
var bouton_mouvements: Button
var hangar
var camera: CameraAtelier
var pilote: Node3D                       # le vaisseau, origine au centre de gravité
var corps: Node3D                        # repère du plan (décalé du centre de gravité)
var exterieur: Node3D
var cockpit: Node3D
var droide: Node3D
var modele
var maillages := {}                      # id de pièce (ou de pièce posée) → [MeshInstance3D]
## Ce qui est choisi : {"genre": piece / ajout / module / categorie / type / matiere, "id": …},
## ou {"genre": "groupe", "id": "groupe", "elements": [{genre, id}…]} (Ctrl + clic : plusieurs à la fois),
## ou {"genre": "analyse", "id": masses / poussees / symetrie} (clic sur une tuile du tableau).
var selection := {}
var salle := {}                          # salle à part : {elements, ids, cles, nom, camera} ; vide = hangar
var _caches_salle := {}                  # maillage caché par la salle à part → [calques, ombre] d'avant
var _corps_salle: Array = []             # formes cliquables du morceau isolé (couche COUCHE_SALLE en plus)
var symetrie := true                     # poser aussi la jumelle de l'autre côté
var flottantes := {}                     # pièces (ou pièces du chasseur) qui ne touchent rien → vrai
var nb_flottantes := 0                   # pièces posées et modules qui flottent
var controle                             # contrôle avant le vol (ControleVol), refait avec le tableau
var fenetre_controle: Control            # fenêtre « Contrôle avant le vol » (ouverte par Lancer), ou null
var _corps_v27 := {}                     # maillage du chasseur → [id de sa pièce, forme cliquable]
var _corps_ajouts := {}                  # pièce posée → [formes cliquables]
var _surlignes: Array = []
var _repere_selection: Node3D            # flèches et points des pièces sans dessin (moteurs, roues…)
var _centre_gravite: Node3D
var _cg_selection: Node3D                # boule bleue : centre de gravité de la sélection (ou du morceau isolé)
var _fleches_poussee: Node3D
var _fleche_couple: Node3D               # flèche courbe violette : couple des moteurs autour du centre de gravité
var _materiau_surligne: StandardMaterial3D
var _materiau_survol: StandardMaterial3D
var _materiau_flotte: StandardMaterial3D
var _materiau_fantome: StandardMaterial3D
var _materiau_fantome_rouge: StandardMaterial3D
var _survol_maillages: Array = []
var _survol_id := ""
var _clic_depart := Vector2(-1, -1)
var _demande_clic := Vector2(-1, -1)
var _demande_clic_ctrl := false          # Ctrl + clic : ajouter à la sélection (ou en retirer)
var _demande_survol := Vector2(-1, -1)
var _souris := Vector2(-1, -1)
var _verifier_dans := -1                 # images de physique avant de chercher les pièces qui flottent
var _rafraichir_demande := false
var pose := {}                           # pièce en train d'être posée (vide : aucune)
var _fantome: Node3D
var _fantome_jumeau: Node3D
var _cache_pendant_pose: Array = []
var trace := {}                          # outil de l'armature en cours (vide : aucun) : voir commencer_trace
var _trace_visuel: Node3D

# interface
var ui: Control
var recherche: LineEdit
var arbre: Tree
# 09/12 : les pièces à poser sont montrées en IMAGES (grille), un clic montre leur nom et leurs stats
var vignettes                            # Vignettes : fabrique et garde les images des pièces
var grille_pieces: VBoxContainer         # catégories + images des pièces à poser
var carte_piece: PanelContainer          # nom et stats de la pièce cliquée
var carte_image: TextureRect
var carte_nom: Label
var carte_stats: Label
var carte_description: Label
var carte_poser: Button
var choix_catalogue := {}                # {genre, id} de l'image cliquée (vide : aucune)
var _boutons_cockpit := {}               # (11/12) clé de l'image → bouton d'un cockpit tout fait
var menu_cockpit: PopupPanel = null
var _cockpit_reglages := {}              # réglages en cours dans « Créer un cockpit »
var _cockpit_resume: Label = null
var _boutons_pieces := {}                # clé de l'image → [bouton, genre, id]
var _groupe_pieces: ButtonGroup
var fiche: PanelContainer
var fiche_titre: Label
var fiche_sous_titre: Label
var fiche_outils: VBoxContainer
var fiche_grille: GridContainer
var fiche_note: Label
var fiche_sections: VBoxContainer        # listes de la fiche (pages d'analyse, sélection) : lignes cliquables
var bandeau_salle: PanelContainer
var texte_salle: Label
var bulle: Label
var chargement: ColorRect
var tableau: HBoxContainer
var champ_nom: LineEdit
var texte_etat: Label
var bouton_annuler: Button
var bouton_refaire: Button
var case_symetrie: CheckBox
var avis: PanelContainer
var texte_avis: Label
var aide: Label
var case_cg: CheckBox
var case_poussees: CheckBox
var case_neutre: CheckBox
var case_parois: CheckBox                # étape 8 : parois sous pression en couleur
var case_matieres: CheckBox              # 11/12 : chaque matière dans sa couleur
var case_fils: CheckBox                  # étape 9 : les fils de l'électronique (traits jaunes)
var _fils_visuel: Node3D                 # étape 9 : les fils, vus à travers la coque
var _cibles_visuel: Node3D               # étape 9 : pendant « Tirer un fil », ce qu'on peut relier (points bleus)
var _fleches_essai: Node3D               # étape 9 : « Essayer » un bouton : les poussées de ce qu'il commande
var fil_en_cours := {}                   # étape 9 : outil « Tirer un fil » : {"de": id, "survol": id} ; vide : aucun
var chemin_fil := {}                     # 09/12 : outil « Tracer son chemin » : {"id": fil} ; vide : aucun
var capture_touche := {}                 # étape 9 : {"id", "cle"} : la prochaine touche appuyée devient celle-là
var essai_circuit := ""                  # étape 9 : le bouton (ou levier) qu'on essaie dans le hangar
var _materiaux_parois := {}              # couleur → matériau
var curseur_vitesse: HSlider
var texte_vitesse: Label
var minuterie: Timer
var _replies := {}                       # catégories repliées dans la liste (hors recherche)
var _remplissage := false
var _dernier_enregistrement := ""


func _ready() -> void:
	var p = _charger_plan()
	edition = Edition.new(p.donnees, p.chemin)
	edition.change.connect(_demander_rafraichir)
	plan = edition.plan() if p.valide() else p
	analyse = Analyse.new(plan)
	hangar = Hangar.new()
	add_child(hangar)
	_creer_vaisseau()
	camera = CameraAtelier.new()
	add_child(camera)
	camera.cull_mask &= ~(1 << (CALQUE_CACHE - 1))   # ce que la salle à part cache
	camera.make_current()
	camera.cadrer(boite_vaisseau())
	camera.vue("trois_quarts")
	_creer_interface()
	_lire_reglages()
	minuterie = Timer.new()
	minuterie.wait_time = SAUVEGARDE_AUTO_S
	minuterie.autostart = true
	minuterie.timeout.connect(_sauvegarde_auto)
	add_child(minuterie)
	_verifier_dans = 2
	if plan.valide() and vaisseau_a_construire():
		ouvrir_guide()
	if not plan.valide():
		_afficher_fiche({"titre": "Plan du vaisseau invalide", "sous_titre": plan.chemin,
			"lignes": [], "note": "\n".join(plan.erreurs)})


func _charger_plan():
	var chemin := Partie.plan_choisi()
	if chemin == Plan.PLAN_PAR_DEFAUT:
		return Plan.par_defaut()
	var p = Plan.new()
	if p.charger(chemin):
		return p
	push_warning("Plan « %s » illisible : chasseur de départ." % chemin)
	return Plan.par_defaut()


func _notification(what: int) -> void:
	# fenêtre fermée : on garde le travail
	if what == NOTIFICATION_WM_CLOSE_REQUEST and edition != null and edition.modifie:
		enregistrer()


# =====================================================================
# LE VAISSEAU POSÉ DANS LE HANGAR
# =====================================================================
func _creer_vaisseau() -> void:
	pilote = Node3D.new()
	pilote.name = "Vaisseau"
	add_child(pilote)
	corps = Node3D.new()
	pilote.add_child(corps)
	exterieur = (load(MODELE_EXTERIEUR) as PackedScene).instantiate()
	corps.add_child(exterieur)
	cockpit = (load(MODELE_COCKPIT) as PackedScene).instantiate()
	corps.add_child(cockpit)
	var logement := exterieur.find_child("Point_droide", true, false) as Node3D
	if logement != null and ResourceLoader.exists(MODELE_DROIDE):
		droide = (load(MODELE_DROIDE) as PackedScene).instantiate()
		logement.add_child(droide)
	_poser_physique()
	modele = ModeleVaisseau.new(exterieur, vaisseau_pose)
	modele.poser(vaisseau_pose)
	modele.amortir(vaisseau_pose, 0.0)
	dessin = DessinVaisseau.new(exterieur, modele, droide)
	# moteurs éteints : pas de jets, lueurs sombres ; verrière vue de dehors en verre (on voit le cockpit)
	var eteint := StandardMaterial3D.new()
	eteint.albedo_color = Color(0.05, 0.06, 0.08)
	for n in exterieur.find_children("Panache_*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visible = false
	for n in exterieur.find_children("Lueur_*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = eteint
	var verriere := exterieur.find_child("Verriere", true, false) as MeshInstance3D
	if verriere != null:
		var verre := StandardMaterial3D.new()
		verre.albedo_color = Color(0.32, 0.46, 0.6, 0.28)
		verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		verre.roughness = 0.05
		verre.metallic_specular = 0.9
		verriere.material_override = verre
		verriere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# chaque maillage du chasseur → sa pièce du plan (même nom), et une forme cliquable (faite une fois :
	# elles sont longues à fabriquer ; une pièce enlevée garde la sienne, éteinte)
	for racine in [exterieur, cockpit]:
		for mi in (racine as Node).find_children("*", "MeshInstance3D", true, false):
			if droide != null and droide.is_ancestor_of(mi):
				continue
			var id := _piece_du_maillage(mi as MeshInstance3D, racine == cockpit)
			if id != "":
				_corps_v27[mi] = [id, _forme_cliquable(mi as MeshInstance3D, id)]
	if droide != null and DessinVaisseau.ids_depart().has("Masse_droide"):
		for mi in droide.find_children("*", "MeshInstance3D", true, false):
			_corps_v27[mi] = ["Masse_droide", _forme_cliquable(mi as MeshInstance3D, "Masse_droide")]
	_materiau_surligne = _materiau_calque(Style.SELECTION, 0.42)
	_materiau_survol = _materiau_calque(Color(1, 1, 1), 0.14)
	_materiau_flotte = _materiau_calque(Color(1.0, 0.12, 0.1), 0.55)
	_materiau_fantome = _materiau_calque(Color(0.35, 1.0, 0.55), 0.38)
	_materiau_fantome_rouge = _materiau_calque(Color(1.0, 0.25, 0.2), 0.45)
	_repere_selection = Node3D.new()
	corps.add_child(_repere_selection)
	_creer_centre_gravite()
	_cg_selection = _boule_cg(0.2, Color(0.35, 0.75, 1.0))
	_cg_selection.name = "Centre_gravite_selection"
	_cg_selection.visible = false
	corps.add_child(_cg_selection)
	_fleches_poussee = Node3D.new()
	_fleches_poussee.name = "Fleches_poussee"
	_fleches_poussee.visible = false
	corps.add_child(_fleches_poussee)
	_fleche_couple = Node3D.new()
	_fleche_couple.name = "Fleche_couple"
	_fleche_couple.visible = false
	corps.add_child(_fleche_couple)
	_fils_visuel = Node3D.new()
	_fils_visuel.name = "Fils"
	corps.add_child(_fils_visuel)
	_cibles_visuel = Node3D.new()
	_cibles_visuel.name = "Cibles_fil"
	corps.add_child(_cibles_visuel)
	_fleches_essai = Node3D.new()
	_fleches_essai.name = "Fleches_essai_circuit"
	corps.add_child(_fleches_essai)
	_dessiner()
	_refaire_fleches_poussee()
	_refaire_fils()


## Même physique que le jeu, sur la même planète (sol lisse) : le vaisseau se pose sur ses roues et ses
## amortisseurs s'écrasent sous son poids. Endroit : le pôle (le haut = +Y), nez vers −Z (la porte).
func _poser_physique() -> void:
	var v = VaisseauPhysique.new(plan)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0, commandes_essai)
	vaisseau_pose = v
	pilote.transform = Transform3D(Basis(v.orientation), Vector3(0.0, v.py - RAYON_PLANETE, 0.0))
	corps.position = -v.centre_gravite
	if modele != null:
		modele.poser(v)
		modele.amortir(v, 0.0)
	if dessin != null:
		dessin.poser(v)


## Le dessin pour le plan actuel : modules enlevés cachés, pièces posées dessinées, formes cliquables.
func _dessiner() -> void:
	Cockpits.adapter_modele(cockpit, plan.donnees)
	dessin.construire(plan, vaisseau_pose)
	maillages.clear()
	_surlignes.clear()
	_survol_maillages.clear()
	for mi in _corps_v27:
		var id: String = _corps_v27[mi][0]
		var corps_clic = _corps_v27[mi][1]
		var la: bool = analyse.a_piece(id)
		if corps_clic != null:
			(corps_clic as StaticBody3D).collision_layer = (1 << (COUCHE_PIECES - 1)) if la else 0
		if la:
			if not maillages.has(id):
				maillages[id] = []
			(maillages[id] as Array).append(mi)
	# pièces écrites dans le plan sans dessin Blender (étape 5) : on les choisit comme les autres pièces,
	# et une pièce posée peut s'y fixer
	for id in dessin.maillages_bruts:
		var liste_b: Array = dessin.maillages_bruts[id]
		maillages[id] = liste_b.duplicate()
		for mi in liste_b:
			_forme_cliquable(mi as MeshInstance3D, id, true)
	_corps_ajouts.clear()
	for id in dessin.maillages_ajouts:
		var liste: Array = dessin.maillages_ajouts[id]
		maillages[id] = liste.duplicate()
		_corps_ajouts[id] = []
		for mi in liste:
			var b := _forme_cliquable(mi as MeshInstance3D, id, true)
			if b != null:
				(_corps_ajouts[id] as Array).append(b)


func _piece_du_maillage(mi: MeshInstance3D, dans_cockpit: bool) -> String:
	var nom := String(mi.name)
	if nom.begins_with("Lueur_") or nom.begins_with("Panache_"):
		return ""
	var ids := DessinVaisseau.ids_depart()
	var n: Node = mi
	while n != null and n != exterieur and n != cockpit:
		if ids.has(String(n.name)):
			return String(n.name)
		n = n.get_parent()
	if dans_cockpit and ids.has("Cockpit_details"):
		return "Cockpit_details"   # boutons, interrupteurs, voyants : les détails du cockpit
	return ""


func _forme_cliquable(mi: MeshInstance3D, id: String, convexe := false) -> StaticBody3D:
	if mi.mesh == null:
		return null
	var forme: Shape3D = mi.mesh.create_convex_shape() if convexe else mi.mesh.create_trimesh_shape()
	if forme == null:
		return null
	var corps_clic := StaticBody3D.new()
	corps_clic.collision_layer = 1 << (COUCHE_PIECES - 1)
	corps_clic.collision_mask = 0
	corps_clic.set_meta("piece", id)
	if mi.has_meta("articulation"):
		corps_clic.set_meta("articulation", mi.get_meta("articulation"))   # partie mobile d'une pièce posée
	var cs := CollisionShape3D.new()
	cs.shape = forme
	corps_clic.add_child(cs)
	mi.add_child(corps_clic)
	return corps_clic


static func _materiau_calque(c: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 1
	return m


## Boîte (repère du monde) qui contient tout le dessin du vaisseau.
func boite_vaisseau() -> AABB:
	var b := AABB()
	var premiere := true
	for mi in exterieur.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var bm: AABB = m.global_transform * m.get_aabb()
		if m.has_meta("fils"):
			# fils : leurs vrais points (la boîte d'un fil penché, tournée avec l'aile, déborderait beaucoup)
			var pts := m.global_transform * (m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if pts.is_empty():
				continue
			bm = AABB(pts[0], Vector3.ZERO)
			for q in pts:
				bm = bm.expand(q)
		b = bm if premiere else b.merge(bm)
		premiere = false
	return b


## Hauteur du point le plus bas des roues au-dessus du sol du hangar (m) : doit être ≈ 0 (posé).
func hauteur_roues() -> float:
	# bas de chaque roue = point du plan (amortisseur détendu) remonté de l'écrasement de l'amortisseur
	var h := INF
	var v = vaisseau_pose
	for k in v.roues.size():
		var bas: Vector3 = (v.roues[k] as Vector3) + Vector3(0.0, v.compression_roues[k], 0.0)
		h = minf(h, (pilote.transform * (bas - v.centre_gravite)).y)
	return h


# =====================================================================
# APRÈS CHAQUE CHANGEMENT : tout est refait à partir du plan
# =====================================================================
func _demander_rafraichir() -> void:
	if not _rafraichir_demande:
		_rafraichir_demande = true
		_rafraichir.call_deferred()


func _rafraichir() -> void:
	_rafraichir_demande = false
	plan = edition.plan()
	analyse = Analyse.new(plan)
	_poser_physique()
	_dessiner()
	if not salle.is_empty():
		_appliquer_salle()
	_refaire_fleches_poussee()
	_refaire_fils()
	if not fil_en_cours.is_empty():
		if analyse.ajouts.has(String(fil_en_cours["de"])):
			_maj_cibles()
		else:
			finir_fil()
	if essai_circuit != "" and not analyse.ajouts.has(essai_circuit):
		essai_circuit = ""
	_refaire_essai()
	_remplir_tableau()
	_maj_barre_haut()
	remplir_catalogue()
	_rechoisir()
	if not pose.is_empty():
		_maj_pose_exclusions()
	if not trace.is_empty():
		_maj_trace()
		if not trace.is_empty():
			_fiche_trace()
	_verifier_dans = 2


## Après un changement : la même sélection si elle existe encore (un groupe garde ce qui en reste).
func _rechoisir() -> void:
	if String(selection.get("genre", "")) == "groupe":
		var reste: Array = (selection.get("elements", []) as Array).filter(func(e): return _element_existe(e))
		if reste.size() > 1:
			choisir_groupe(reste, true)
			return
		if reste.size() == 1:
			choisir(String(reste[0]["genre"]), String(reste[0]["id"]), true)
			return
		deselectionner()
	elif _selection_existe():
		choisir(String(selection["genre"]), String(selection["id"]), true)
	else:
		deselectionner()


func _selection_existe() -> bool:
	if String(selection.get("genre", "")) == "groupe":
		return (selection.get("elements", []) as Array).any(func(e): return _element_existe(e))
	return _element_existe(selection)


func _element_existe(e: Dictionary) -> bool:
	var id := String(e.get("id", ""))
	match String(e.get("genre", "")):
		"piece":
			return analyse.a_piece(id)
		"ajout":
			return analyse.ajouts.has(id)
		"module":
			return not analyse.pieces_module(id).is_empty()
		"categorie", "type", "matiere":
			return true
		"analyse":
			return id in ["masses", "poussees", "symetrie", "mobiles", "circuits"]
		"fil":
			return not analyse.fil_ecrit(id).is_empty()
	return false


# =====================================================================
# REPÈRES 3D : centre de gravité, flèches de poussée, pièces sans dessin
# =====================================================================
func _creer_centre_gravite() -> void:
	_centre_gravite = _boule_cg(0.32, Color(0.95, 0.85, 0.2))
	_centre_gravite.name = "Centre_gravite"
	pilote.add_child(_centre_gravite)


## La boule à damier des plans d'avion (noir et couleur), visible à travers la coque.
static func _boule_cg(rayon: float, couleur: Color) -> Node3D:
	var n := Node3D.new()
	var s := SphereMesh.new()
	s.radius = rayon
	s.height = rayon * 2.0
	s.radial_segments = 24
	s.rings = 12
	var mi := MeshInstance3D.new()
	mi.mesh = s
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	# la boule à damier des plans d'avion, visible à travers la coque
	sh.code = """shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_back;
uniform vec3 couleur = vec3(0.95, 0.85, 0.2);
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float d = step(0.0, p.x) == step(0.0, p.y) ? 1.0 : 0.0;
	d = step(0.0, p.z) > 0.5 ? d : 1.0 - d;
	ALBEDO = mix(vec3(0.05), couleur, d);
}"""
	m.shader = sh
	m.set_shader_parameter("couleur", Vector3(couleur.r, couleur.g, couleur.b))
	m.render_priority = 3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n


func _refaire_fleches_poussee() -> void:
	for c in _fleches_poussee.get_children():
		_fleches_poussee.remove_child(c)
		c.queue_free()
	for c in _fleche_couple.get_children():
		_fleche_couple.remove_child(c)
		c.queue_free()
	var v = analyse.v
	var somme := Vector3.ZERO
	var dans_salle: Dictionary = salle.get("ids", {})
	for m in v.moteurs:
		if m["role"] == "levage":
			continue
		if not salle.is_empty() and not dans_salle.has(String(m["id"])):
			continue   # salle à part : seulement les moteurs du morceau isolé
		var f: Vector3 = (m["dir_ref"] as Vector3) * float(m["poussee_n"])
		somme += f
		var depart: Vector3 = vaisseau_pose.transformation_articulation(String(m["articulation"])) * (m["pos_ref"] as Vector3)
		var dir: Vector3 = vaisseau_pose.transformation_articulation(String(m["articulation"])).basis * (m["dir_ref"] as Vector3)
		_fleches_poussee.add_child(fleche(depart, dir, longueur_force(float(m["poussee_n"])), Color(1.0, 0.55, 0.15), 1.0, true))
	# la résultante, au centre de gravité (du vaisseau ; dans la salle à part : du morceau)
	var cg: Vector3 = v.centre_gravite if salle.is_empty() else centre_affiche(pieces_salle())
	if somme.length() > 0.0:
		_fleches_poussee.add_child(fleche(cg, somme.normalized(), longueur_force(somme.length()), Color(0.3, 1.0, 0.45), 1.6))
	# le couple des moteurs : une flèche courbe autour de son axe (sens de la main droite), au centre de gravité
	if salle.is_empty():
		var t: Dictionary = analyse.tableau()
		var c: Vector3 = t["couple_moteurs"]
		if c.length() > 100.0:
			var couleur := Color(0.78, 0.45, 1.0) if bool(t["couple_compense"]) else Color(1.0, 0.3, 0.3)
			_fleche_couple.add_child(fleche_couple(v.centre_gravite, c, couleur))


## Rayon de la flèche courbe d'un couple (m) : 1 kN·m → 0,9 m, 100 kN·m → 1,5 m, 10 MN·m → 2,1 m.
static func rayon_couple(nm: float) -> float:
	return clampf(0.9 + 0.3 * log(maxf(nm, 1000.0) / 1000.0) / log(10.0), 0.9, 2.4)


## Flèche courbe (trois quarts de tour et une pointe) autour de l'axe du couple c, centrée sur « centre » :
## elle tourne dans le sens où le couple fait tourner le vaisseau (règle de la main droite).
static func fleche_couple(centre: Vector3, c: Vector3, couleur: Color) -> Node3D:
	var n := Node3D.new()
	var axe := c.normalized()
	var u := (Vector3.UP if absf(axe.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT).cross(axe).normalized()
	var w := axe.cross(u)
	var r := rayon_couple(c.length())
	var tube := 0.05
	var fin := TAU * 0.75
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pas := 40
	var cotes := 8
	for i in pas:
		for k in cotes:
			var quad := []
			for di in [0, 1]:
				var a: float = fin * float(i + di) / pas
				var cc: Vector3 = (u * cos(a) + w * sin(a)) * r
				var radial: Vector3 = (u * cos(a) + w * sin(a))
				for dk in [0, 1]:
					var b := TAU * float(k + dk) / cotes
					quad.append(centre + cc + (radial * cos(b) + axe * sin(b)) * tube)
			for j in [0, 2, 1, 1, 2, 3]:
				st.add_vertex(quad[j])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 2
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	# la pointe, au bout de l'arc, dans le sens de la rotation
	var bout: Vector3 = centre + (u * cos(fin) + w * sin(fin)) * r
	var tangente: Vector3 = (-u * sin(fin) + w * cos(fin)).normalized()
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.16
	pointe.height = 0.42
	pointe.radial_segments = 12
	var mp := MeshInstance3D.new()
	mp.mesh = pointe
	var x := tangente.cross(axe).normalized()
	mp.transform = Transform3D(Basis(x, tangente, x.cross(tangente)), bout + tangente * 0.21)
	mp.material_override = m
	mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mp)
	return n


## Longueur d'une flèche de force (m) : 6 kN → 1 m, 200 kN → 3,3 m, 1 000 kN → 4,7 m.
static func longueur_force(newtons: float) -> float:
	return 1.0 + 0.9 * log(maxf(newtons, 1.0) / 6000.0) / log(5.0)


## Flèche (tige + pointe) partant de « depart », dans la direction « dir », visible à travers la coque.
## pousse = vrai : c'est une force qui POUSSE en ce point (moteur, propulseur) : la pointe arrive sur le
## point, la flèche vient de derrière (du côté du jet), comme sur un schéma de forces.
static func fleche(depart: Vector3, dir: Vector3, longueur: float, couleur: Color, epaisseur := 1.0, pousse := false) -> Node3D:
	var n := Node3D.new()
	var d := dir.normalized()
	var haut := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := haut.cross(d).normalized()
	var origine := depart - d * longueur if pousse else depart
	n.transform = Transform3D(Basis(x, d, x.cross(d)), origine)   # +Y local = la direction
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	m.no_depth_test = true
	m.render_priority = 2
	var tige := CylinderMesh.new()
	tige.top_radius = 0.045 * epaisseur
	tige.bottom_radius = 0.045 * epaisseur
	tige.height = longueur * 0.78
	tige.radial_segments = 10
	var mt := MeshInstance3D.new()
	mt.mesh = tige
	mt.position = Vector3(0, tige.height * 0.5, 0)
	mt.material_override = m
	mt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mt)
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.14 * epaisseur
	pointe.height = longueur * 0.22
	pointe.radial_segments = 12
	var mp := MeshInstance3D.new()
	mp.mesh = pointe
	mp.position = Vector3(0, tige.height + pointe.height * 0.5, 0)
	mp.material_override = m
	mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mp)
	return n


static func _point(position: Vector3, rayon: float, couleur: Color) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = rayon
	s.height = rayon * 2.0
	s.radial_segments = 16
	s.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.position = position
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = 2
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Repère d'une pièce qui n'a pas de dessin à elle (moteur, propulseur, roue, surface d'air, point de
## coque, masse ponctuelle). Coordonnées du plan (pose de référence).
func _repere_piece(p: Dictionary, echelle := 1.0) -> Node3D:
	var t := String(p["type"])
	var n: Node3D = null
	match t:
		"moteur", "propulseur":
			n = fleche(p["point"], p["direction"], longueur_force(float(p["poussee_n"])), Color(1.0, 0.55, 0.15), 1.0, true)
		"roue":
			var r := float(p.get("rayon_m", 0.18))
			n = _point((p["point"] as Vector3) + Vector3(0, r, 0), r, Color(0.35, 0.8, 1.0, 0.8))
		"contact_coque":
			n = _point(p["point"], 0.12 * echelle, Color(1.0, 0.35, 0.3, 0.9))
		"surface_air":
			var s := float(p["surface_m2"])
			var corde := float(p.get("corde_m", sqrt(s)))
			var plaque := BoxMesh.new()
			plaque.size = Vector3(s / corde, 0.02, corde)
			var mi := MeshInstance3D.new()
			mi.mesh = plaque
			var nrm: Vector3 = p["normale"]
			var a := Vector3.BACK.cross(nrm).normalized()
			if a.length() < 0.5:
				a = Vector3.RIGHT
			mi.transform = Transform3D(Basis(a, nrm, a.cross(nrm)), p["point"])
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.35, 0.85, 1.0, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.no_depth_test = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.render_priority = 2
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n = mi
		"masse":
			var mp: Dictionary = p["masse_calculee"]
			n = _point(mp["centre"], 0.08 * pow(float(mp["masse"]), 1.0 / 3.0), Color(0.75, 0.55, 1.0, 0.55))
	# une pièce posée sur une aile (repliée dans le hangar) : le repère suit l'aile
	if n != null and String(p.get("articulation", "")) != "":
		var holder := Node3D.new()
		holder.transform = vaisseau_pose.transformation_articulation(String(p["articulation"]))
		holder.add_child(n)
		return holder
	return n


# =====================================================================
# SÉLECTION
# =====================================================================
## Choisir quelque chose : une pièce (genre "piece"), une pièce posée ("ajout"), un module du chasseur
## ("module"), une catégorie de pièces, un type ou une matière. La fiche s'ouvre, les pièces concernées
## s'allument en orange.
func choisir(genre: String, id: String, garder_pose := false) -> void:
	if not garder_pose and not pose.is_empty():
		finir_pose()
	if not garder_pose and not trace.is_empty():
		finir_trace()
	if not garder_pose and not fil_en_cours.is_empty() and not (genre == "ajout" and id == String(fil_en_cours["de"])):
		finir_fil()
	selection = {"genre": genre, "id": id}
	var ids := _montrer_choix()
	match genre:
		"piece":
			_afficher_fiche(_avec_analyse(analyse.fiche_piece(id), ids))
			var p: Dictionary = analyse.piece(id)
			if p.has("module") and not p.has("ajout"):
				var cle := String(p["module"])
				_bouton_fiche("Choisir tout le module « %s »" % analyse.nom_module(cle), func(): choisir("module", cle))
		"ajout":
			analyse.vaisseau_hangar = vaisseau_pose   # étape 10 : ce que lisent les capteurs au hangar
			_afficher_fiche(_avec_analyse(analyse.fiche_ajout(id), ids))
			_outils_ajout(id)
		"module":
			var enlevable := not Edition.MODULES_INDISPENSABLES.has(id)
			_afficher_fiche(_avec_analyse(analyse.fiche_module(id, enlevable), ids))
			var b := _bouton_fiche("Enlever le module   (Suppr)", func(): supprimer_selection())
			b.disabled = not enlevable
		"type":
			_afficher_fiche(_avec_analyse(analyse.fiche_type(id), ids))
		"matiere":
			_afficher_fiche(_avec_analyse(analyse.fiche_matiere(id), ids))
		"categorie":
			_afficher_fiche(_avec_analyse(fiche_categorie(id), ids))
		"fil":
			_afficher_fiche(analyse.fiche_fil(id))
			_outils_fil(id)
		"analyse":
			match id:
				"circuits":
					_afficher_fiche(analyse.fiche_circuits())
				"masses":
					_afficher_fiche(analyse.fiche_masses())
				"poussees":
					_afficher_fiche(analyse.fiche_poussees())
				"symetrie":
					_afficher_fiche(analyse.fiche_symetrie())
				"mobiles":
					_afficher_fiche(analyse.fiche_mobiles())
				"cabine":
					_afficher_fiche(analyse.fiche_cabine())
					_outils_cabine()
				"controle":
					if controle == null:
						controle = controle_vol()
					_afficher_fiche(controle.fiche())
	if genre != "analyse" and genre != "fil":
		_bouton_salle(ids)
	_selectionner_dans_liste()
	_refaire_fils()   # (étape 9 : les fils de ce qui est choisi en orange)


## Choisir plusieurs choses à la fois (Ctrl + clic) : la fiche analyse la sélection entière.
func choisir_groupe(elements: Array, garder_pose := false) -> void:
	if not garder_pose and not pose.is_empty():
		finir_pose()
	if not garder_pose and not trace.is_empty():
		finir_trace()
	var propres := []
	var vus := {}
	for e in elements:
		var cle := "%s:%s" % [e["genre"], e["id"]]
		if not vus.has(cle):
			vus[cle] = true
			propres.append({"genre": String(e["genre"]), "id": String(e["id"])})
	selection = {"genre": "groupe", "id": "groupe", "elements": propres}
	var ids := _montrer_choix()
	var liste := []
	for e in propres:
		var ids_e := _pieces_de(e)
		var m := float(analyse._masse_de(ids_e)[0])
		liste.append(Analyse.ligne_liste(nom_choix(e), ("%s kg" % Analyse.nombre(m, 1)) if m > 0.0 else "%d pièce%s" % [ids_e.size(), "s" if ids_e.size() > 1 else ""],
			m / maxf(analyse.masse_totale, 1e-9) if m > 0.0 else -1.0, e))
	_afficher_fiche({"titre": "Sélection : %d éléments" % propres.size(), "sous_titre": "%d pièces du plan · Ctrl + clic pour en ajouter ou en retirer" % ids.size(),
		"lignes": analyse.lignes_groupe(ids), "sections": [{"titre": "DANS LA SÉLECTION (clic : choisir celui-là seul)", "liste": liste}],
		"note": "Les chiffres sont ceux de toute la sélection, calculés comme pour le vaisseau entier (pose de référence, ailes ouvertes). La boule bleue est son centre de gravité."})
	var b := _bouton_fiche("Enlever ce qui peut l'être   (Suppr)", supprimer_selection)
	b.disabled = not propres.any(func(e): return e["genre"] == "ajout" or (e["genre"] == "module" and not Edition.MODULES_INDISPENSABLES.has(e["id"])))
	_bouton_salle(ids)
	if arbre != null:
		arbre.deselect_all()


## Ctrl + clic : ajoute à la sélection, ou en retire ce qui y est déjà.
func basculer_dans_selection(genre: String, id: String) -> void:
	var elements := []
	match String(selection.get("genre", "")):
		"groupe":
			elements = (selection["elements"] as Array).duplicate()
		"piece", "ajout", "module", "categorie", "type", "matiere":
			elements = [{"genre": String(selection["genre"]), "id": String(selection["id"])}]
	var cle := "%s:%s" % [genre, id]
	var trouve := -1
	for k in elements.size():
		if "%s:%s" % [elements[k]["genre"], elements[k]["id"]] == cle:
			trouve = k
	if trouve >= 0:
		elements.remove_at(trouve)
	else:
		elements.append({"genre": genre, "id": id})
	if elements.is_empty():
		deselectionner()
	elif elements.size() == 1:
		choisir(String(elements[0]["genre"]), String(elements[0]["id"]))
	else:
		choisir_groupe(elements)


## Surligne ce qui est choisi, montre les repères des pièces sans dessin et la boule bleue de son centre
## de gravité. Renvoie les pièces choisies.
func _montrer_choix() -> Array:
	var ids := pieces_choisies()
	_surligner(ids)
	for c in _repere_selection.get_children():
		_repere_selection.remove_child(c)
		c.queue_free()
	# (09/12/2026 : repères d'une petite pièce, un bouton de 45 g, à sa taille : ils ne cachent plus le tableau)
	var m_choix := float(analyse._masse_de(ids)[0])
	var echelle := clampf(pow(m_choix / 100.0, 1.0 / 3.0), 0.1, 1.0) if m_choix > 0.0 else 1.0
	for i in ids:
		var p: Dictionary = analyse.piece(i)
		if not maillages.has(i) and not p.is_empty():
			var r := _repere_piece(p, echelle)
			if r != null:
				_repere_selection.add_child(r)
	var genre := String(selection.get("genre", ""))
	var m := float(analyse._masse_de(ids)[0])
	_cg_selection.visible = genre != "analyse" and m > 0.0 and (ids.size() > 1 or genre != "piece") and salle.is_empty()
	if _cg_selection.visible:
		_cg_selection.position = centre_affiche(ids)
		# (09/12/2026 : une petite pièce, un bouton de 45 g, a une petite boule : elle ne cache plus le tableau)
		_cg_selection.scale = Vector3.ONE * clampf(pow(m / 100.0, 1.0 / 3.0), 0.1, 1.0)
	return ids


## Le centre de gravité de ces pièces tel qu'on le voit dans l'atelier (repère du plan) : chaque pièce
## d'une aile repliée est déplacée avec son aile (le plan, lui, compte les ailes ouvertes).
func centre_affiche(ids: Array) -> Vector3:
	var m := 0.0
	var c := Vector3.ZERO
	for i in ids:
		var p: Dictionary = analyse.piece(i)
		var mp: Dictionary = p.get("masse_calculee", {})
		if mp.is_empty() or float(mp["masse"]) <= 0.0:
			continue
		var xf: Transform3D = vaisseau_pose.transformation_articulation(String(p.get("articulation", "")))
		m += float(mp["masse"])
		c += (xf * (mp["centre"] as Vector3)) * float(mp["masse"])
	return c / m if m > 0.0 else analyse.v.centre_gravite


## La fiche, avec en plus l'analyse de la sélection : son inertie propre, et le vaisseau sans elle.
func _avec_analyse(f: Dictionary, ids: Array) -> Dictionary:
	if ids.is_empty():
		return f
	var plus: Array = analyse.lignes_groupe(ids).filter(func(l): return String(l[0]).begins_with("Inertie") or l[0] == "Sans elle")
	var lignes: Array = (f.get("lignes", []) as Array).duplicate()
	lignes.append_array(plus)
	f["lignes"] = lignes
	return f


## Le bouton de la salle à part, dans la fiche (Remettre en place, si on y est déjà).
func _bouton_salle(ids: Array) -> void:
	if not salle.is_empty():
		_bouton_fiche("↩  Remettre en place   (I)", sortir_salle)
	elif not ids.is_empty():
		_bouton_fiche("Emmener seule dans la salle à part   (I)", entrer_salle)


# =====================================================================
# LA SALLE À PART : un morceau seul, pour l'analyser (et le compléter) sans le reste du vaisseau
# =====================================================================
## Emmène ce qui est choisi seul dans la salle à part, avec ce qui est posé dessus. Il ne bouge pas :
## c'est le reste du vaisseau et le hangar qui disparaissent, et un plateau s'allume dessous.
func entrer_salle() -> void:
	if not salle.is_empty():
		return
	var elements := []
	match String(selection.get("genre", "")):
		"groupe":
			elements = (selection["elements"] as Array).duplicate(true)
		"piece", "ajout", "module", "categorie", "type", "matiere":
			elements = [{"genre": String(selection["genre"]), "id": String(selection["id"])}]
	if elements.is_empty() or pieces_choisies().is_empty():
		montrer_avis("Choisis d'abord ce que tu veux emmener dans la salle à part (une pièce, une aile, plusieurs avec Ctrl + clic…), puis I.")
		return
	finir_pose()
	salle = {"elements": elements, "nom": nom_choix(elements[0]) if elements.size() == 1 else "%d éléments" % elements.size(),
		"ids": {}, "cles": {}, "camera": [camera.cible, camera.lacet, camera.tangage, camera.distance]}
	_appliquer_salle()
	if salle.is_empty():
		return
	camera.cadrer(boite_visible())
	_refaire_fleches_poussee()
	_remplir_tableau()
	_rechoisir()


## Remet le morceau à sa place : le vaisseau entier et le hangar reviennent, la caméra aussi.
func sortir_salle() -> void:
	if salle.is_empty():
		return
	finir_pose()
	var cam: Array = salle["camera"]
	salle = {}
	_restaurer_salle()
	hangar.salle_a_part(false)
	_centre_gravite.position = Vector3.ZERO
	camera.cible = cam[0]
	camera.lacet = cam[1]
	camera.tangage = cam[2]
	camera.distance = cam[3]
	camera.appliquer()
	_maj_bandeau_salle()
	_refaire_fleches_poussee()
	_remplir_tableau()
	_rechoisir()


## Cache tout ce qui n'est pas dans la salle à part (refait après chaque changement : une pièce posée sur
## le morceau isolé y entre aussi).
func _appliquer_salle() -> void:
	_restaurer_salle()
	if salle.is_empty():
		return
	salle["elements"] = (salle["elements"] as Array).filter(func(e): return _element_existe(e))
	var ids := {}
	var cles := {}
	for e in salle["elements"]:
		for i in _pieces_de(e):
			ids[i] = true
			cles[String(analyse.piece(i).get("ajout", i))] = true
	# ce qui est posé sur le morceau (et sur ce qui est posé dessus…)
	var encore := true
	while encore:
		encore = false
		for a in analyse.ajouts:
			var ea: Dictionary = analyse.ajouts[a]
			var sur := String(ea.get("fixe_a", ""))
			# l'armature : une poutre ou un panneau suit ses connecteurs, un connecteur ses poutres
			var lie := (ea.get("noeuds", []) as Array).any(func(n): return cles.has(String(n)))
			if not lie and String(ea["modele"]) == Armature.CONNECTEUR:
				lie = Armature.poutres_de(Armature.graphe(plan.donnees), a).any(func(q): return cles.has(q))
			if not cles.has(a) and ((sur != "" and cles.has(sur)) or lie):
				cles[a] = true
				for i in _pieces_de({"genre": "ajout", "id": a}):
					ids[i] = true
				encore = true
	if ids.is_empty():
		sortir_salle()   # le morceau a été enlevé
		return
	salle["ids"] = ids
	salle["cles"] = cles
	var gardes := {}
	for cle in cles:
		for mi in maillages.get(cle, []):
			gardes[mi] = true
	var tous: Array = exterieur.find_children("*", "MeshInstance3D", true, false)
	tous.append_array(cockpit.find_children("*", "MeshInstance3D", true, false))
	for cle in maillages:
		tous.append_array(maillages[cle])
	for mi in tous:
		var m := mi as MeshInstance3D
		if gardes.has(m) or _caches_salle.has(m):
			continue
		_caches_salle[m] = [m.layers, m.cast_shadow]
		m.layers = 1 << (CALQUE_CACHE - 1)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# les formes cliquables du morceau : sur la couche de la salle (les seules que la souris touche alors)
	for mi in _corps_v27:
		if gardes.has(mi) and _corps_v27[mi][1] != null:
			_corps_salle.append(_corps_v27[mi][1])
	for a in cles:
		_corps_salle.append_array(_corps_ajouts.get(a, []))
	for b in _corps_salle:
		if is_instance_valid(b) and (b as StaticBody3D).collision_layer != 0:
			(b as StaticBody3D).collision_layer |= 1 << (COUCHE_SALLE - 1)
	# la boule jaune : le centre de gravité du morceau
	_centre_gravite.position = corps.transform * centre_affiche(pieces_salle())
	var bo := boite_visible()
	hangar.salle_a_part(true, bo.get_center(), bo.position.y - 0.25, maxf(bo.size.x, bo.size.z) * 0.62 + 1.0)
	_maj_bandeau_salle()


func _restaurer_salle() -> void:
	for mi in _caches_salle:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).layers = _caches_salle[mi][0]
			(mi as MeshInstance3D).cast_shadow = _caches_salle[mi][1]
	_caches_salle.clear()
	for b in _corps_salle:
		if is_instance_valid(b):
			(b as StaticBody3D).collision_layer &= ~(1 << (COUCHE_SALLE - 1))
	_corps_salle.clear()


## Les pièces du plan qui sont dans la salle à part (vide : on est dans le hangar).
func pieces_salle() -> Array:
	return (salle.get("ids", {}) as Dictionary).keys()


## Ce qu'on voit (repère du monde) : le vaisseau entier, ou le morceau de la salle à part.
func boite_visible() -> AABB:
	if salle.is_empty():
		return boite_vaisseau()
	var b := AABB()
	var premiere := true
	for cle in salle["cles"]:
		for mi in maillages.get(cle, []):
			var m := mi as MeshInstance3D
			if not is_instance_valid(m) or not m.is_visible_in_tree() or m.mesh == null:
				continue
			var bm: AABB = m.global_transform * m.get_aabb()
			b = bm if premiere else b.merge(bm)
			premiere = false
	# les pièces sans dessin (moteurs, roues…) : leur point
	for i in salle["ids"]:
		var p: Dictionary = analyse.piece(i)
		if p.is_empty() or maillages.has(String(p.get("ajout", i))):
			continue
		var pt: Vector3 = p.get("point", p["masse_calculee"]["centre"])
		pt = vaisseau_pose.transformation_articulation(String(p.get("articulation", ""))) * pt
		var bp := AABB(corps.global_transform * pt - Vector3.ONE * 0.4, Vector3.ONE * 0.8)
		b = bp if premiere else b.merge(bp)
		premiere = false
	if premiere:
		return AABB(corps.global_transform * centre_affiche(pieces_salle()) - Vector3.ONE, Vector3.ONE * 2.0)
	return b


## Bandeau du haut de la vue : on est dans la salle à part (et comment en sortir).
func _bandeau_salle() -> Control:
	bandeau_salle = PanelContainer.new()
	bandeau_salle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bandeau_salle.add_theme_stylebox_override("panel", Style.boite(Color(0.05, 0.1, 0.16, 0.92), Style.ACCENT, 6, 8.0))
	bandeau_salle.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bandeau_salle.add_child(h)
	texte_salle = Style.label("", 15, Color.WHITE)
	texte_salle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(texte_salle)
	var b := Style.bouton("↩  Remettre en place   (I)", 14)
	b.tooltip_text = "Le morceau retourne sur le vaisseau (ce que tu as posé dessus aussi). Échap marche aussi."
	b.pressed.connect(sortir_salle)
	h.add_child(b)
	return bandeau_salle


func _maj_bandeau_salle() -> void:
	if bandeau_salle == null:
		return
	bandeau_salle.visible = not salle.is_empty()
	if salle.is_empty():
		return
	var ids := pieces_salle()
	var m := float(analyse._masse_de(ids)[0])
	texte_salle.text = "SALLE À PART  ·  %s  ·  %s kg  ·  %d pièce%s" % [String(salle["nom"]), Analyse.nombre(m, 1), ids.size(), "s" if ids.size() > 1 else ""]


## Nom affiché de ce qu'on peut choisir ({genre, id}).
func nom_choix(e: Dictionary) -> String:
	var id := String(e["id"])
	match String(e["genre"]):
		"piece":
			return Analyse.nom_lisible(analyse.piece(id))
		"ajout":
			return analyse.nom_element(id)
		"module":
			return "Module " + analyse.nom_module(id)
		"categorie":
			return Analyse.titre_categorie(id)
		"type":
			return Analyse._majuscule(String(Catalogue.TYPES[id]["nom"])) if Catalogue.TYPES.has(id) else id
		"matiere":
			return Analyse._majuscule(String(Catalogue.MATIERES[id]["nom"])) if Catalogue.MATIERES.has(id) else id
		"fil":
			return String(analyse.fiche_fil(id)["titre"])
	return id


func deselectionner() -> void:
	selection = {}
	_surligner([])
	for c in _repere_selection.get_children():
		_repere_selection.remove_child(c)
		c.queue_free()
	if _cg_selection != null:
		_cg_selection.visible = false
	if fiche != null:
		fiche.visible = false
	if arbre != null:
		arbre.deselect_all()


## Les pièces du plan concernées par la sélection actuelle.
func pieces_choisies() -> Array:
	match String(selection.get("genre", "")):
		"groupe":
			var vus := {}
			var ids := []
			for e in selection.get("elements", []):
				for i in _pieces_de(e):
					if not vus.has(i):
						vus[i] = true
						ids.append(i)
			return ids
		"analyse":
			match String(selection.get("id", "")):
				"symetrie":
					return (analyse.symetrie()["sans_jumelle"] as Array).duplicate()
				"poussees":
					return plan.pieces.filter(func(p): return p["type"] == "moteur").map(func(p): return p["id"])
				"mobiles":
					return plan.pieces.filter(func(p): return String(p.get("articulation", "")) != "").map(func(p): return p["id"])
				"controle":
					# en orange : les pièces de ce qui bloque ou avertit
					var vus := {}
					var ids := []
					if controle != null:
						for e in controle.a_montrer():
							var c: Dictionary = e["choix"]
							for el in (c["elements"] if String(c.get("genre", "")) == "groupe" else ([c] if not c.is_empty() else [])):
								for i in _pieces_de(el):
									if not vus.has(i):
										vus[i] = true
										ids.append(i)
					return ids
			return []
	return _pieces_de(selection)


## Les pièces du plan d'un élément qu'on peut choisir ({genre, id}).
func _pieces_de(e: Dictionary) -> Array:
	var genre := String(e.get("genre", ""))
	var id := String(e.get("id", ""))
	var ids := []
	for p in plan.pieces:
		var ok := false
		match genre:
			"piece":
				ok = p["id"] == id
			"ajout":
				ok = String(p.get("ajout", "")) == id
			"module":
				ok = not p.has("ajout") and String(p.get("module", "")) == id
			"categorie":
				ok = Analyse.categorie(p) == id
			"type":
				ok = p["type"] == id
			"matiere":
				ok = p.get("matiere", null) != null and String(p["matiere"]) == id
			"fil":
				ok = String(p.get("fil", "")) == id
		if ok:
			ids.append(p["id"])
	return ids


## Orange sur ce qui est choisi ; rouge sur ce qui flotte (sauf si c'est choisi).
func _surligner(ids: Array) -> void:
	for mi in _surlignes:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_overlay = null
	_surlignes.clear()
	var vus := {}
	for i in ids:
		var cle := String(analyse.piece(i).get("ajout", i))
		if vus.has(cle):
			continue
		vus[cle] = true
		for mi in maillages.get(cle, []):
			(mi as MeshInstance3D).material_overlay = _materiau_surligne
			_surlignes.append(mi)
	for cle in flottantes:
		if vus.has(cle):
			continue
		vus[cle] = true
		for mi in maillages.get(cle, []):
			(mi as MeshInstance3D).material_overlay = _materiau_flotte
			_surlignes.append(mi)
	# étape 8 : les parois sous pression, en couleur (vert, orange, rouge)
	if case_parois != null and case_parois.button_pressed and analyse != null:
		var couleurs: Dictionary = analyse.couleurs_parois()
		for cle in couleurs:
			if vus.has(cle):
				continue
			var c: Color = couleurs[cle]
			if not _materiaux_parois.has(c):
				_materiaux_parois[c] = _materiau_calque(c, 0.55)
			for mi in maillages.get(cle, []):
				(mi as MeshInstance3D).material_overlay = _materiaux_parois[c]
				_surlignes.append(mi)
	# 11/12/2026 : chaque matière dans une couleur franche (vue « Matières »)
	if case_matieres != null and case_matieres.button_pressed and analyse != null:
		var mats := matieres_par_dessin()
		for cle in mats:
			if vus.has(cle):
				continue
			var cm: Color = couleur_vue_matiere(String(mats[cle]))
			if not _materiaux_parois.has(cm):
				_materiaux_parois[cm] = _materiau_calque(cm, 0.6)
			for mi in maillages.get(cle, []):
				(mi as MeshInstance3D).material_overlay = _materiaux_parois[cm]
				_surlignes.append(mi)
	_survol_maillages.clear()   # le survol se redessine


## La matière de chaque dessin du vaisseau : {clé du dessin (pièce posée ou pièce): matière}. Une pièce posée
## faite de plusieurs matières prend celle de son morceau le plus lourd.
func matieres_par_dessin() -> Dictionary:
	var res := {}
	var masse := {}
	for p in analyse.plan.pieces:
		var m := String(p.get("matiere", ""))
		if m == "" or not Catalogue.MATIERES.has(m):
			continue
		var cle := String(p.get("ajout", p["id"]))
		var kg := float(p.get("masse_kg", 0.0))
		if not res.has(cle) or kg > float(masse[cle]):
			res[cle] = m
			masse[cle] = kg
	return res


static func couleur_vue_matiere(m: String) -> Color:
	var c = Catalogue.MATIERES.get(m, {}).get("vue", [0.7, 0.7, 0.7])
	return Color(float(c[0]), float(c[1]), float(c[2]))


## Légende de la vue « Matières » : les matières présentes sur le vaisseau, avec leur couleur et ce qu'elles font.
func legende_matieres() -> String:
	var vues := {}
	for m in matieres_par_dessin().values():
		vues[m] = true
	var lignes := PackedStringArray()
	for m in Catalogue.MATIERES:
		if vues.has(m):
			lignes.append("%s = %s" % [String(Catalogue.MATIERES[m].get("nom_vue", "")), String(Catalogue.MATIERES[m]["nom"])])
	return "\n".join(lignes)


func fiche_categorie(cle: String) -> Dictionary:
	var ids: Array = analyse.pieces_par_categorie()[cle]
	var m := 0.0
	for i in ids:
		m += float(analyse.piece(i)["masse_calculee"]["masse"])
	var lignes := [["Pièces", str(ids.size())],
		["Masse", "%s kg (%s %% du vaisseau)" % [Analyse.nombre(m, 1), Analyse.nombre(100.0 * m / analyse.masse_totale, 1)]]]
	return {"titre": Analyse.titre_categorie(cle), "sous_titre": "catégorie", "lignes": lignes,
		"note": "Les pièces de cette catégorie sont en orange. Celles qui n'ont pas de dessin (moteurs, propulseurs, roues, surfaces d'air, masses) sont montrées par une flèche ou un point."}


## Le rayon de la souris dans la vue 3D (contre les formes cliquables du vaisseau).
func _rayon(pos_ecran: Vector2, exclure: Array = []) -> Dictionary:
	return _rayon_monde(camera.project_ray_origin(pos_ecran), camera.project_ray_normal(pos_ecran), exclure)


func _rayon_monde(depart: Vector3, dir: Vector3, exclure: Array = []) -> Dictionary:
	# dans la salle à part, on ne touche que le morceau isolé
	var couche := COUCHE_PIECES if salle.is_empty() else COUCHE_SALLE
	var q := PhysicsRayQueryParameters3D.create(depart, depart + dir.normalized() * 500.0, 1 << (couche - 1), exclure)
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)


## Clic dans la vue 3D : la pièce sous la souris (ou rien). Pour une pièce posée : l'id de la pièce posée.
func piece_sous(pos_ecran: Vector2) -> String:
	var r := _rayon(pos_ecran)
	if r.is_empty():
		return ""
	var c = r["collider"]
	return String(c.get_meta("piece", "")) if c != null else ""


# =====================================================================
# ENTRÉES : caméra, clic, survol, raccourcis
# =====================================================================
func _unhandled_input(e: InputEvent) -> void:
	if chargement != null and chargement.visible:
		return
	# étape 9 : on attend la touche d'un bouton (elle passe avant tout, même les touches de la caméra)
	if not capture_touche.is_empty() and e is InputEventKey and e.pressed and not e.echo:
		capturer_touche(e as InputEventKey)
		get_viewport().set_input_as_handled()
		return
	var h := get_viewport().get_visible_rect().size.y
	if camera.traiter(e, h):
		get_viewport().set_input_as_handled()
		bulle.visible = false
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_clic_depart = b.position
			elif _clic_depart.x >= 0.0 and b.position.distance_to(_clic_depart) < 5.0:
				_demande_clic = b.position
				_demande_clic_ctrl = b.ctrl_pressed or b.meta_pressed
				_clic_depart = Vector2(-1, -1)
			get_viewport().set_input_as_handled()
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and not pose.is_empty():
			finir_pose()
			get_viewport().set_input_as_handled()
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and not trace.is_empty():
			lacher_trace()
			get_viewport().set_input_as_handled()
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and not fil_en_cours.is_empty():
			finir_fil()
			get_viewport().set_input_as_handled()
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and not chemin_fil.is_empty():
			finir_chemin()
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		_souris = (e as InputEventMouseMotion).position
		_demande_survol = _souris
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := e as InputEventKey
		var ctrl := k.ctrl_pressed or k.meta_pressed
		if fenetre_controle != null:
			if k.keycode == KEY_ESCAPE:   # la fenêtre du contrôle avant le vol est ouverte : Échap la ferme
				fermer_fenetre_controle()
			get_viewport().set_input_as_handled()
			return
		match k.keycode:
			KEY_ESCAPE:
				if not trace.is_empty():
					lacher_trace()
				elif not pose.is_empty():
					finir_pose()
				elif not fil_en_cours.is_empty():
					finir_fil()
				elif not chemin_fil.is_empty():
					finir_chemin()
				elif selection.is_empty() and not salle.is_empty():
					sortir_salle()
				else:
					deselectionner()
			KEY_I, KEY_KP_DIVIDE, KEY_SLASH:
				if not salle.is_empty():
					sortir_salle()
				else:
					entrer_salle()
			KEY_KP_PERIOD, KEY_F:
				cadrer_selection()
			KEY_HOME:
				camera.cadrer(boite_visible())
			KEY_Z:
				if ctrl:
					if k.shift_pressed:
						refaire()
					else:
						annuler()
			KEY_Y:
				if ctrl:
					refaire()
			KEY_S:
				if ctrl:
					enregistrer()
			KEY_DELETE, KEY_BACKSPACE:
				if not chemin_fil.is_empty():
					if k.keycode == KEY_BACKSPACE:
						edition.enlever_point_fil(String(chemin_fil["id"]))
				else:
					supprimer_selection()
			KEY_G:
				deplacer_selection()
			KEY_D:
				if k.shift_pressed or ctrl:
					dupliquer_selection()
			KEY_M:
				case_symetrie.button_pressed = not case_symetrie.button_pressed
				_demande_survol = _souris
			KEY_R, KEY_T, KEY_E:
				if not pose.is_empty():
					var s := -1 if k.shift_pressed else 1
					var r: Vector3i = pose["rot"]
					match k.keycode:
						KEY_R:
							r.x += s
						KEY_T:
							r.y += s
						KEY_E:
							r.z += s
					pose["rot"] = r
					_demande_survol = _souris
			_:
				return
		get_viewport().set_input_as_handled()


## Les rayons de clic et de survol passent par la physique de Godot : on les lance ici, au bon moment.
func _physics_process(_delta: float) -> void:
	if _demande_clic.x >= 0.0:
		var pos := _demande_clic
		_demande_clic = Vector2(-1, -1)
		if not pose.is_empty():
			calculer_pose(pos)
			valider_pose()
		elif not trace.is_empty():
			calculer_trace(pos)
			valider_trace()
		elif not fil_en_cours.is_empty():
			cliquer_fil(pos)
		elif not chemin_fil.is_empty():
			cliquer_chemin(pos)
		else:
			var id := piece_sous(pos)
			var genre := "ajout" if analyse.ajouts.has(id) else "piece"
			if id == "":
				if not _demande_clic_ctrl:
					deselectionner()
			elif _demande_clic_ctrl:
				basculer_dans_selection(genre, id)
			else:
				choisir(genre, id)
	if _demande_survol.x >= 0.0:
		var pos := _demande_survol
		_demande_survol = Vector2(-1, -1)
		if not pose.is_empty():
			if not camera.glisse_en_cours():
				calculer_pose(pos)
			bulle.visible = false
		elif not trace.is_empty():
			if not camera.glisse_en_cours():
				calculer_trace(pos)
			bulle.text = String(trace["texte"])
			bulle.visible = bulle.text != "" and not camera.glisse_en_cours()
			bulle.position = pos + Vector2(16, 14)
		elif not fil_en_cours.is_empty():
			var cible := "" if camera.glisse_en_cours() else cible_sous(pos)
			fil_en_cours["survol"] = cible
			bulle.visible = cible != ""
			if cible != "":
				var refus: String = edition.fil_possible(String(fil_en_cours["de"]), cible)
				bulle.text = ("→ %s   (clic : relier)" % analyse.nom_bout(cible)) if refus == "" else ("%s : %s" % [analyse.nom_bout(cible), refus])
				bulle.position = pos + Vector2(16, 14)
		else:
			var id := "" if camera.glisse_en_cours() else piece_sous(pos)
			_survoler(id, pos)
	if _verifier_dans > 0:
		_verifier_dans -= 1
	elif _verifier_dans == 0:
		_verifier_dans = -1
		verifier_flottantes()


func _survoler(id: String, pos: Vector2) -> void:
	if id != _survol_id or _survol_maillages.is_empty():
		for mi in _survol_maillages:
			if is_instance_valid(mi) and (mi as MeshInstance3D).material_overlay == _materiau_survol:
				(mi as MeshInstance3D).material_overlay = null
		_survol_maillages.clear()
		_survol_id = id
		for mi in maillages.get(id, []):
			if (mi as MeshInstance3D).material_overlay == null:
				(mi as MeshInstance3D).material_overlay = _materiau_survol
				_survol_maillages.append(mi)
	bulle.visible = id != ""
	if id == "":
		return
	if analyse.ajouts.has(id):
		var e: Dictionary = analyse.ajouts[id]
		bulle.text = "%s · %s%s" % [String(e.get("nom", id)), Analyse.resume_ajout(e),
			"   (ne touche rien)" if flottantes.has(id) else ""]
	else:
		var p: Dictionary = analyse.piece(id)
		if p.is_empty():
			bulle.visible = false
			return
		var m := float(p["masse_calculee"]["masse"])
		bulle.text = "%s · %s kg" % [Analyse.nom_lisible(p), Analyse.nombre(m, 1)]
	bulle.position = pos + Vector2(16, 14)


func cadrer_selection() -> void:
	var ids := pieces_choisies()
	var b := AABB()
	var premiere := true
	var vus := {}
	for i in ids:
		var cle := String(analyse.piece(i).get("ajout", i))
		if not vus.has(cle):
			vus[cle] = true
			for mi in maillages.get(cle, []):
				var bm: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
				b = bm if premiere else b.merge(bm)
				premiere = false
		var p: Dictionary = analyse.piece(i)
		if not maillages.has(cle) and not p.is_empty():
			var pt: Vector3 = p.get("point", p["masse_calculee"]["centre"])
			var bp := AABB(corps.global_transform * pt - Vector3.ONE * 0.5, Vector3.ONE)
			b = bp if premiere else b.merge(bp)
			premiere = false
	if not premiere:
		camera.cadrer(b)


# =====================================================================
# POSER UNE PIÈCE TOUTE FAITE
# =====================================================================
## Commence à poser une pièce du catalogue (deplace = "" : une nouvelle ; sinon l'id d'une pièce posée
## qu'on déplace). Un fantôme suit la souris : vert s'il touche le vaisseau, rouge sinon.
func commencer_pose(modele_piece: String, reglages: Dictionary, deplace := "") -> void:
	if not Pieces.existe(modele_piece):
		return
	if not pose.is_empty():
		finir_pose()
	finir_trace()
	if deplace == "":
		deselectionner()
	var base := Basis.IDENTITY
	if deplace != "" and analyse.ajouts.has(deplace):
		base = Edition.xf_de(analyse.ajouts[deplace]).basis
		if base.determinant() < 0.0:
			base = Edition.MIROIR * base   # côté droit : la même pièce vue sans miroir
	pose = {"modele": modele_piece, "reglages": Pieces.reglages_complets(modele_piece, reglages), "deplace": deplace,
		"rot": Vector3i.ZERO, "base": base, "xf": Transform3D.IDENTITY, "fixe_a": "", "articulation": "",
		"touche": false, "pret": false, "exclure": []}
	_fantome = _creer_fantome(modele_piece, pose["reglages"])
	_fantome_jumeau = _creer_fantome(modele_piece, pose["reglages"])
	corps.add_child(_fantome)
	corps.add_child(_fantome_jumeau)
	_fantome.visible = false
	_fantome_jumeau.visible = false
	# la pièce déplacée (et sa jumelle) disparaît pendant qu'on la déplace
	_cache_pendant_pose.clear()
	if deplace != "":
		for i in [deplace, String(analyse.ajouts[deplace].get("symetrique", ""))]:
			if dessin.ajouts.has(i):
				dessin.montrer_ajout(i, false)
				_cache_pendant_pose.append(i)
	_maj_pose_exclusions()
	aide.text = AIDE_POSE
	if fiche != null and deplace == "":
		_afficher_fiche({"titre": Pieces.nom(modele_piece), "sous_titre": "pièce à poser · " + Pieces.resume(modele_piece, pose["reglages"]),
			"lignes": [], "note": String(Pieces.MODELES[modele_piece]["description"]) + "\n\nClique sur le vaisseau pour la poser. Elle se colle à la surface sous la souris, sur une grille de 10 cm (Ctrl : sans grille). R, T, E : la tourner de 15°."})
	_demande_survol = _souris if _souris.x >= 0.0 else get_viewport().get_visible_rect().size * 0.5


func _maj_pose_exclusions() -> void:
	var ex := []
	for i in _cache_pendant_pose:
		for b in _corps_ajouts.get(i, []):
			if is_instance_valid(b):
				ex.append((b as StaticBody3D).get_rid())
		if dessin.ajouts.has(i):
			dessin.montrer_ajout(i, false)
	pose["exclure"] = ex


## Arrête de poser (Échap, clic droit, ou après la pose).
func finir_pose() -> void:
	for f in [_fantome, _fantome_jumeau]:
		if f != null and is_instance_valid(f):
			f.get_parent().remove_child(f)
			f.queue_free()
	_fantome = null
	_fantome_jumeau = null
	for i in _cache_pendant_pose:
		if dessin.ajouts.has(i):
			dessin.montrer_ajout(i, true)
	_cache_pendant_pose.clear()
	pose = {}
	if aide != null:
		aide.text = AIDE
	if arbre != null:
		var it := arbre.get_selected()
		if it != null and it.get_metadata(0) is Dictionary and String(it.get_metadata(0)["genre"]) == "modele":
			arbre.deselect_all()
	if selection.is_empty() and fiche != null:
		fiche.visible = false


func _creer_fantome(modele_piece: String, reglages: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = "Fantome"
	for f in Pieces.dessin(modele_piece, reglages):
		if String(f["role"]) != "":
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = DessinVaisseau.maillage_forme(f)
		mi.transform = f["xf"]
		mi.material_override = _materiau_fantome
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


## La place de la pièce sous la souris : collée à la surface touchée (repère du plan, pose de référence).
func calculer_pose(pos_ecran: Vector2) -> void:
	calculer_pose_rayon(camera.project_ray_origin(pos_ecran), camera.project_ray_normal(pos_ecran))


## Pareil, pour un rayon donné (repère du monde) : sert aussi aux tests.
func calculer_pose_rayon(depart: Vector3, dir_cam: Vector3) -> void:
	if pose.is_empty():
		return
	dir_cam = dir_cam.normalized()
	var r := _rayon_monde(depart, dir_cam, pose["exclure"])
	var vers_corps := corps.global_transform.affine_inverse()
	var support := ""
	var art := ""
	var point: Vector3
	var n: Vector3
	if not r.is_empty():
		support = String(r["collider"].get_meta("piece", ""))
		# étape 7 : sur la partie mobile d'une pièce posée (battant d'une charnière…), elle suivra cette partie
		art = String(r["collider"].get_meta("articulation", _articulation_de(support)))
		# une aile repliée dans le hangar : on ramène le point dans la pose du plan (ailes ouvertes)
		var a_inv: Transform3D = vaisseau_pose.transformation_articulation(art).affine_inverse()
		point = a_inv * (vers_corps * (r["position"] as Vector3))
		n = (a_inv.basis * (vers_corps.basis * (r["normal"] as Vector3))).normalized()
		var d := (a_inv.basis * (vers_corps.basis * dir_cam)).normalized()
		if n.dot(d) > 0.0:
			n = -n   # face vue de dos : la normale vers la caméra
	else:
		# dans le vide : sur le plan qui passe par le centre de gravité, face à la caméra
		var pl := Plane(-dir_cam, pilote.global_position)
		var x = pl.intersects_ray(depart, dir_cam)
		if x == null:
			return
		point = vers_corps * (x as Vector3)
		n = (vers_corps.basis * -dir_cam).normalized()
	if not Input.is_key_pressed(KEY_CTRL):
		point = sur_grille(point, n)
	var b := orientation_pose(String(pose["modele"]), n, pose["rot"], pose["base"])
	var bb := Pieces.boite(String(pose["modele"]), pose["reglages"])
	var h := -INF
	for k in 8:
		h = maxf(h, -((b * bb.get_endpoint(k)).dot(n)))
	pose["xf"] = Transform3D(b, point + n * h)
	pose["fixe_a"] = support
	pose["articulation"] = art
	pose["touche"] = support != ""
	pose["pret"] = true
	_placer_fantomes()


## Grille de 10 cm le long de la surface (le point reste sur le plan tangent).
static func sur_grille(point: Vector3, n: Vector3) -> Vector3:
	var s := point.snapped(Vector3.ONE * GRILLE)
	return s - n * n.dot(s - point)


## Orientation de la pièce posée : son axe d'attache suit la normale de la surface (« garde » : elle garde
## son orientation), puis les pas de 15° demandés (R autour de la normale, T autour de l'axe gauche-droite,
## E autour de l'axe avant-arrière).
static func orientation_pose(modele_piece: String, n: Vector3, rot: Vector3i, base := Basis.IDENTITY) -> Basis:
	var b := base
	match Pieces.attache(modele_piece):
		"x":
			b = base_alignee(0, n)
		"y":
			b = base_alignee(1, n)
		"z":
			b = base_alignee(2, n)
	var a := Vector3(rot) * deg_to_rad(PAS_ROTATION)
	return Basis(n.normalized(), a.x) * Basis(Vector3.RIGHT, a.y) * Basis(Vector3.BACK, a.z) * b


## Repère dont l'axe n° axe est n ; les deux autres suivent au mieux les axes du vaisseau (sans les
## retourner : une aile posée à gauche est l'image en miroir d'une aile posée à droite).
static func base_alignee(axe: int, n: Vector3) -> Basis:
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var cols := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	cols[axe] = n.normalized()
	var autres := [0, 1, 2].filter(func(k): return k != axe)
	autres.sort_custom(func(i, j): return absf((axes[i] as Vector3).dot(n)) < absf((axes[j] as Vector3).dot(n)))
	var a: int = autres[0]
	var c: int = autres[1]
	var u: Vector3 = (axes[a] as Vector3) - cols[axe] * (axes[a] as Vector3).dot(cols[axe])
	u = u.normalized()
	cols[a] = u
	var w: Vector3 = (axes[c] as Vector3) - cols[axe] * (axes[c] as Vector3).dot(cols[axe]) - u * (axes[c] as Vector3).dot(u)
	if w.length() > 1e-3:
		cols[c] = w.normalized()
	else:
		cols[c] = (cols[axe] as Vector3).cross(u)
		if Basis(cols[0], cols[1], cols[2]).determinant() < 0.0:
			cols[c] = -cols[c]
	return Basis(cols[0], cols[1], cols[2])


func _articulation_de(support: String) -> String:
	if analyse.ajouts.has(support):
		return String(analyse.ajouts[support].get("articulation", ""))
	return String(analyse.piece(support).get("articulation", ""))


func _placer_fantomes() -> void:
	if _fantome == null:
		return
	var xf: Transform3D = pose["xf"]
	var art := String(pose["articulation"])
	_fantome.transform = vaisseau_pose.transformation_articulation(art) * xf
	_fantome.visible = true
	var m: StandardMaterial3D = _materiau_fantome if bool(pose["touche"]) else _materiau_fantome_rouge
	for c in _fantome.get_children():
		(c as MeshInstance3D).material_override = m
	# la jumelle, de l'autre côté
	var jumelle := absf(xf.origin.x) > Edition.SUR_L_AXE and (symetrie if String(pose["deplace"]) == "" \
		else String(analyse.ajouts.get(pose["deplace"], {}).get("symetrique", "")) != "")
	_fantome_jumeau.visible = jumelle
	if jumelle:
		var art2: String = edition.nom_miroir(art)
		_fantome_jumeau.transform = vaisseau_pose.transformation_articulation(art2) * Edition.miroir(xf)
		for c in _fantome_jumeau.get_children():
			(c as MeshInstance3D).material_override = m


## Pose la pièce là où est le fantôme.
func valider_pose() -> void:
	if pose.is_empty() or not bool(pose.get("pret", false)):
		return
	var p := pose
	var deplace := String(p["deplace"])
	if deplace != "":
		selection = {"genre": "ajout", "id": deplace}
		finir_pose()
		edition.placer(deplace, p["xf"], String(p["fixe_a"]), String(p["articulation"]))
		return
	var encore := Input.is_key_pressed(KEY_SHIFT)
	var ids: Array = edition.ajouter(String(p["modele"]), p["reglages"], p["xf"], String(p["fixe_a"]), String(p["articulation"]), symetrie)
	if ids.is_empty():
		return
	selection = {"genre": "ajout", "id": String(ids[0])}
	if not encore:
		finir_pose()


# =====================================================================
# L'ARMATURE : TRACER DES POUTRES, REMPLIR DES ZONES, DÉPLACER UN CONNECTEUR (étape 6)
# =====================================================================
## Commence un outil de l'armature. outil : "poutre" (clic, clic : une poutre ; les suivantes partent du
## bout de la dernière), "remplir" (clic sur une zone fermée par 3 ou 4 poutres), "deplacer" (le connecteur
## depart["noeud"] suit la souris ; clic : le poser). reglages : ceux des poutres ou des panneaux.
func commencer_trace(outil: String, reglages := {}, depart := {}) -> void:
	finir_pose()
	finir_trace()
	var modele := Armature.PANNEAU if outil == "remplir" else Armature.POUTRE
	if outil != "deplacer":
		deselectionner()
	trace = {"outil": outil, "reglages": Armature.reglages_complets(modele, reglages), "depart": {}, "bout": {},
		"point": Vector3.ZERO, "art": "", "pret": false, "texte": "", "refus": "", "zone": {}, "zones": [], "noeud": "",
		"exclure": []}
	if outil == "deplacer":
		trace["noeud"] = String(depart.get("noeud", ""))
	else:
		trace["depart"] = depart.duplicate()
	_trace_visuel = Node3D.new()
	_trace_visuel.name = "Trace_armature"
	corps.add_child(_trace_visuel)
	_maj_trace()
	aide.text = {"poutre": AIDE_POUTRE, "remplir": AIDE_REMPLIR, "deplacer": AIDE_DEPLACER}[outil]
	_fiche_trace()
	_demande_survol = _souris if _souris.x >= 0.0 else get_viewport().get_visible_rect().size * 0.5


## Après un changement du plan : les zones à remplir, ce que le rayon ne doit pas toucher (le connecteur
## qu'on déplace, ses poutres et ses panneaux).
func _maj_trace() -> void:
	if trace.is_empty():
		return
	var g := Armature.graphe(edition.donnees)
	trace["zones"] = Armature.zones(edition.donnees, g) if trace["outil"] == "remplir" else []
	var d: Dictionary = trace["depart"]
	if d.has("noeud") and not g["connecteurs"].has(String(d["noeud"])):
		trace["depart"] = {}
	var ex := []
	var noeud := String(trace["noeud"])
	if noeud != "":
		if not g["connecteurs"].has(noeud):
			finir_trace()
			return
		var autour := [noeud]
		autour.append_array(Armature.poutres_de(g, noeud))
		for q in g["panneaux"]:
			if (g["panneaux"][q]["noeuds"] as Array).has(noeud):
				autour.append(q)
		for i in autour:
			for b in _corps_ajouts.get(i, []):
				if is_instance_valid(b):
					ex.append((b as StaticBody3D).get_rid())
	trace["exclure"] = ex
	_demande_survol = _souris


func finir_trace() -> void:
	if _trace_visuel != null and is_instance_valid(_trace_visuel):
		_trace_visuel.get_parent().remove_child(_trace_visuel)
		_trace_visuel.queue_free()
	_trace_visuel = null
	var en_cours := not trace.is_empty()
	trace = {}
	if not en_cours:
		return
	if aide != null:
		aide.text = AIDE
	if arbre != null:
		var it := arbre.get_selected()
		if it != null and it.get_metadata(0) is Dictionary and String(it.get_metadata(0)["genre"]) == "modele_armature":
			arbre.deselect_all()
	if selection.is_empty() and fiche != null:
		fiche.visible = false


## Échap (ou clic droit) : on lâche le départ de la poutre ; sans départ, l'outil s'arrête.
func lacher_trace() -> void:
	if trace["outil"] == "poutre" and not (trace["depart"] as Dictionary).is_empty():
		trace["depart"] = {}
		_demande_survol = _souris
	else:
		finir_trace()


func calculer_trace(pos_ecran: Vector2) -> void:
	calculer_trace_rayon(camera.project_ray_origin(pos_ecran), camera.project_ray_normal(pos_ecran))


## Ce que vise un rayon (repère du monde) pour l'outil en cours : sert aussi aux tests.
func calculer_trace_rayon(depart: Vector3, dir: Vector3) -> void:
	if trace.is_empty():
		return
	dir = dir.normalized()
	if trace["outil"] == "remplir":
		_viser_zone(depart, dir)
	else:
		_viser_bout(depart, dir)
	_dessiner_trace()


## Place d'un connecteur dans le monde (dans le hangar, une aile repliée emmène les siens).
func _monde_noeud(e: Dictionary) -> Vector3:
	return corps.global_transform * (vaisseau_pose.transformation_articulation(String(e.get("articulation", ""))) * Armature.position(e))


## Le bout d'une poutre sous la souris : un connecteur (sous la souris ou tout près du rayon), sinon un
## point d'une poutre (elle sera coupée là), sinon un point d'une pièce (grille de 10 cm, Ctrl : sans), sinon
## un point dans le vide sur le plan de construction (passe par le départ, face à la caméra le long d'un
## axe du vaisseau). Maj : le long d'un axe du vaisseau depuis le départ.
func _viser_bout(o: Vector3, dir: Vector3) -> void:
	var vers_corps := corps.global_transform.affine_inverse()
	var deplace := String(trace["noeud"])
	var r := _rayon_monde(o, dir, trace["exclure"])
	var touche := INF if r.is_empty() else o.distance_to(r["position"] as Vector3)
	var bout := {}
	var point := Vector3.ZERO
	var art := ""
	var texte := ""
	# 1. un connecteur (pas celui qu'on déplace)
	if deplace == "":
		var meilleur := ""
		var le_plus_pres := INF
		for cid in analyse.armature:
			var e: Dictionary = analyse.armature[cid]
			if String(e["modele"]) != Armature.CONNECTEUR:
				continue
			var w := _monde_noeud(e)
			var loin := (w - o).dot(dir)
			if loin <= 0.0 or loin > touche + 0.3:
				continue
			var ecart := (w - o - dir * loin).length()
			if ecart <= maxf(0.06, loin * 0.012) and loin < le_plus_pres:
				le_plus_pres = loin
				meilleur = cid
		if meilleur != "":
			var e2: Dictionary = analyse.armature[meilleur]
			bout = {"noeud": meilleur}
			point = Armature.position(e2)
			art = String(e2.get("articulation", ""))
			texte = "sur %s" % analyse.nom_element(meilleur)
	if bout.is_empty() and not r.is_empty():
		var sid := String(r["collider"].get_meta("piece", ""))
		art = _articulation_de(sid)
		var a_inv: Transform3D = vaisseau_pose.transformation_articulation(art).affine_inverse()
		point = a_inv * (vers_corps * (r["position"] as Vector3))
		var n := (a_inv.basis * (vers_corps.basis * (r["normal"] as Vector3))).normalized()
		var e3: Dictionary = analyse.armature.get(sid, {})
		if not e3.is_empty() and String(e3["modele"]) == Armature.POUTRE:
			var nn: Array = e3["noeuds"]
			var pa := Armature.position(analyse.armature.get(String(nn[0]), {}))
			var pb := Armature.position(analyse.armature.get(String(nn[1]), {}))
			point = Geometry3D.get_closest_point_to_segment(point, pa, pb)
			bout = {"point": point, "poutre": sid}
			texte = "coupe %s (connecteur en T)" % analyse.nom_element(sid)
		else:
			if not Input.is_key_pressed(KEY_CTRL):
				point = sur_grille(point, n)
			bout = {"point": point, "fixe_a": sid, "articulation": art}
			texte = "posé sur %s" % analyse.nom_element(sid)
	if bout.is_empty():
		# dans le vide : le plan de construction passe par le départ (ou le connecteur déplacé)
		var origine := Vector3.ZERO
		var art_o := ""
		var d: Dictionary = trace["depart"]
		var e_o: Dictionary = analyse.armature.get(deplace if deplace != "" else String(d.get("noeud", "")), {})
		if not e_o.is_empty():
			origine = Armature.position(e_o)
			art_o = String(e_o.get("articulation", ""))
		elif d.has("point"):
			origine = d["point"]
			art_o = String(d.get("articulation", ""))
		else:
			origine = analyse.v.centre_gravite
		var xf_o: Transform3D = corps.global_transform * vaisseau_pose.transformation_articulation(art_o)
		var axe := Vector3.RIGHT
		for a in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			if absf((xf_o.basis * a).normalized().dot(dir)) > absf((xf_o.basis * axe).normalized().dot(dir)):
				axe = a
		var x = Plane((xf_o.basis * axe).normalized(), xf_o * origine).intersects_ray(o, dir)
		if x == null:
			trace["pret"] = false
			return
		point = xf_o.affine_inverse() * (x as Vector3)
		if not Input.is_key_pressed(KEY_CTRL):
			point = sur_grille(point, axe)
		art = art_o
		bout = {"point": point, "fixe_a": "", "articulation": ""}
		texte = "dans le vide"
	# Maj : le long d'un axe du vaisseau depuis le départ (ou depuis la place du connecteur déplacé)
	var p0 = null
	if deplace != "":
		p0 = Armature.position(analyse.armature[deplace])
	elif not (trace["depart"] as Dictionary).is_empty():
		p0 = Edition._point_du_bout(trace["depart"], edition.donnees)
	if Input.is_key_pressed(KEY_SHIFT) and p0 != null and not bout.has("noeud"):
		var dd := point - (p0 as Vector3)
		var k := 0
		for i in 3:
			if absf(dd[i]) > absf(dd[k]):
				k = i
		var seul := Vector3.ZERO
		seul[k] = dd[k]
		point = (p0 as Vector3) + seul
		bout = {"point": point, "fixe_a": "", "articulation": ""}
		texte = "le long de l'axe %s" % ["gauche-droite", "haut-bas", "avant-arrière"][k]
	if symetrie and not bout.has("noeud") and absf(point.x) <= Armature.SUR_L_AXE:
		point.x = 0.0
		bout["point"] = point
	trace["bout"] = bout
	trace["point"] = point
	trace["art"] = art
	trace["pret"] = true
	trace["refus"] = ""
	if deplace != "":
		trace["texte"] = "%s → %s · %s" % [analyse.nom_element(deplace), Analyse.vecteur_txt(point), texte]
	elif p0 != null:
		var l := (p0 as Vector3).distance_to(point)
		if l < Armature.LONGUEUR_MIN:
			trace["refus"] = "trop courte (5 cm au moins)"
		elif l > Armature.LONGUEUR_MAX:
			trace["refus"] = "trop longue (25 m au plus)"
		trace["pret"] = trace["refus"] == ""
		trace["texte"] = "%s · %s%s" % [Analyse.longueur_txt(l), texte, "" if trace["pret"] else "   (%s)" % trace["refus"]]
	else:
		trace["texte"] = "départ : " + texte


## La zone fermée sous la souris (devant la coque) : libre, ou déjà remplie (elle prend alors les réglages).
func _viser_zone(o: Vector3, dir: Vector3) -> void:
	var r := _rayon_monde(o, dir)
	var touche := INF if r.is_empty() else o.distance_to(r["position"] as Vector3)
	var meilleure := {}
	var loin_min := INF
	for z in trace["zones"]:
		var pts := (z["noeuds"] as Array).map(func(i): return _monde_noeud(analyse.armature.get(String(i), {})))
		for t in Catalogue.triangles_panneau(pts):
			var x = Geometry3D.ray_intersects_triangle(o, dir, pts[t[0]], pts[t[1]], pts[t[2]])
			if x != null and o.distance_to(x) < loin_min:
				loin_min = o.distance_to(x)
				meilleure = z
	if loin_min > touche + 0.15:
		meilleure = {}   # cachée par la coque
	trace["zone"] = meilleure
	trace["pret"] = not meilleure.is_empty()
	if meilleure.is_empty():
		trace["texte"] = ""
		return
	var e_r := String(meilleure["rempli"])
	var pts_plan := (meilleure["noeuds"] as Array).map(func(i): return Armature.position(analyse.armature.get(String(i), {})))
	var surface := Catalogue.surface_panneau(pts_plan)
	trace["texte"] = ("%s (déjà remplie : clic pour lui donner ces réglages)" % analyse.nom_element(e_r)) if e_r != "" \
		else "Zone libre · %d coins · %s m²%s" % [pts_plan.size(), Analyse.nombre(surface, 2), "" if bool(meilleure["a_plat"]) else " (pas à plat : deux triangles pliés)"]


## Les fantômes : la poutre (et le connecteur au bout) ou la zone, en vert (rouge : impossible), et leurs
## jumeaux de l'autre côté.
func _dessiner_trace() -> void:
	if _trace_visuel == null:
		return
	for c in _trace_visuel.get_children():
		_trace_visuel.remove_child(c)
		c.queue_free()
	var m: StandardMaterial3D = _materiau_fantome if bool(trace["pret"]) else _materiau_fantome_rouge
	var cotes := [1.0, -1.0] if symetrie else [1.0]
	if trace["outil"] == "remplir":
		var z: Dictionary = trace["zone"]
		if z.is_empty():
			return
		var cam := corps.global_transform.affine_inverse() * camera.global_position
		for s in cotes:
			var pts := []
			for i in z["noeuds"]:
				var e: Dictionary = analyse.armature.get(String(i), {})
				var art := String(e.get("articulation", ""))
				var p := Armature.position(e)
				if s < 0.0:
					p.x = -p.x
					art = edition.nom_miroir(art)
				pts.append(vaisseau_pose.transformation_articulation(art) * p)
			var n := Armature.normale(pts).normalized()
			var c0 := Vector3.ZERO
			for p in pts:
				c0 += p
			c0 /= float(pts.size())
			var vers := 0.012 if (cam - c0).dot(n) >= 0.0 else -0.012
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for t in Catalogue.triangles_panneau(pts):
				for k in t:
					st.set_normal(n)
					st.add_vertex((pts[k] as Vector3) + n * vers)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_trace_visuel.add_child(mi)
		return
	if (trace["bout"] as Dictionary).is_empty():
		return
	var r: Dictionary = trace["reglages"]
	var section := float(r.get("section_m", 0.08))
	var bout_art := String(trace["art"])
	var p1: Vector3 = trace["point"]
	var depart = null
	var art0 := ""
	var deplace := String(trace["noeud"])
	var voisins := []   # [place, articulation] des bouts des poutres qui suivent (outil déplacer)
	if deplace != "":
		var g := Armature.graphe(edition.donnees)
		for x in g["voisins"].get(deplace, []):
			var ev: Dictionary = g["connecteurs"][String(x[0])]
			voisins.append([Armature.position(ev), String(ev.get("articulation", ""))])
			section = maxf(section, float(Armature.reglages_complets(Armature.POUTRE, g["poutres"][String(x[1])].get("reglages", {}))["section_m"]))
	elif not (trace["depart"] as Dictionary).is_empty():
		depart = Edition._point_du_bout(trace["depart"], edition.donnees)
		var e0: Dictionary = analyse.armature.get(String((trace["depart"] as Dictionary).get("noeud", "")), {})
		art0 = String(e0.get("articulation", (trace["depart"] as Dictionary).get("articulation", "")))
		if depart != null:
			voisins.append([depart, art0])
	var rayon := maxf(section * Armature.DIAMETRE_CONNECTEUR * 0.5, 0.025)
	for s in cotes:
		if s < 0.0 and absf(p1.x) <= Armature.SUR_L_AXE and voisins.all(func(v): return absf((v[0] as Vector3).x) <= Armature.SUR_L_AXE):
			continue   # sur l'axe : son propre jumeau
		var xf1: Transform3D = vaisseau_pose.transformation_articulation(bout_art if s > 0.0 else edition.nom_miroir(bout_art))
		var q1 := xf1 * Vector3(p1.x * s, p1.y, p1.z)
		_fantome_boule(q1, rayon, m)
		for v in voisins:
			var xf0: Transform3D = vaisseau_pose.transformation_articulation(String(v[1]) if s > 0.0 else edition.nom_miroir(String(v[1])))
			var q0 := xf0 * Vector3((v[0] as Vector3).x * s, (v[0] as Vector3).y, (v[0] as Vector3).z)
			if deplace == "":
				_fantome_boule(q0, rayon, m)
			if q0.distance_to(q1) > 1e-4:
				var mi := MeshInstance3D.new()
				mi.mesh = DessinVaisseau._forme("cylindre", Vector3(section * 0.5, section * 0.5, q0.distance_to(q1)))
				mi.transform = Transform3D(Armature.base_z(q1 - q0) * Basis(Vector3.RIGHT, PI * 0.5), (q0 + q1) * 0.5)
				mi.material_override = m
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_trace_visuel.add_child(mi)


func _fantome_boule(p: Vector3, rayon: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = DessinVaisseau._forme("boule", Vector3.ONE * rayon)
	mi.position = p
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trace_visuel.add_child(mi)


## Le clic de l'outil : une poutre (et on continue depuis son bout), une zone remplie, un connecteur posé.
func valider_trace() -> void:
	if trace.is_empty() or not bool(trace["pret"]):
		if not trace.is_empty() and String(trace["refus"]) != "":
			montrer_avis("Poutre impossible ici : %s." % trace["refus"])
		return
	match String(trace["outil"]):
		"poutre":
			var depart: Dictionary = trace["depart"]
			if depart.is_empty():
				trace["depart"] = (trace["bout"] as Dictionary).duplicate()
				_demande_survol = _souris
				return
			var res: Dictionary = edition.tracer_poutre(depart, trace["bout"], trace["reglages"], symetrie)
			if String(res["erreur"]) != "":
				montrer_avis("Poutre refusée : %s." % res["erreur"])
				return
			trace["depart"] = {"noeud": String(res["fin"])}
		"remplir":
			var z: Dictionary = trace["zone"]
			if String(z["rempli"]) != "":
				edition.repeindre(String(z["rempli"]), trace["reglages"])
			elif edition.remplir(z["noeuds"], trace["reglages"], symetrie).is_empty():
				montrer_avis("Cette zone ne peut pas être remplie.")
		"deplacer":
			var noeud := String(trace["noeud"])
			var b: Dictionary = trace["bout"]
			var refus: String = edition.deplacer_noeud(noeud, trace["point"], String(b.get("fixe_a", "")), String(b.get("articulation", "")))
			if refus != "":
				montrer_avis("Déplacement refusé : %s." % refus)
				return
			finir_trace()
			selection = {"genre": "ajout", "id": noeud}


## La fiche pendant un outil : ce qu'il fait, les réglages des prochaines poutres ou des prochains panneaux.
func _fiche_trace() -> void:
	if fiche == null:
		return
	var outil := String(trace["outil"])
	var titres := {"poutre": "Tracer des poutres", "remplir": "Remplir des zones", "deplacer": "Déplacer un connecteur"}
	var notes := {
		"poutre": "Clic : le départ (un connecteur, une poutre, la coque ou le vide), clic : l'arrivée. La poutre suivante part du bout de la dernière (Échap : lâcher le départ ; encore Échap : arrêter). Finir sur une poutre la coupe : connecteur en T. Les connecteurs se fabriquent tout seuls. Grille de 10 cm (Ctrl : sans), Maj : le long d'un axe du vaisseau, M : symétrie.",
		"remplir": "Une zone fermée par 3 ou 4 poutres s'allume en vert sous la souris : clic pour la remplir d'un panneau (une zone déjà remplie prend ces réglages). Une diagonale coupe un carré en deux triangles. Forme « lisse » : le panneau devient un morceau de fuselage courbe, qui passe par les connecteurs et se raccorde à ses voisins. « Habiller le châssis » pose d'un coup le fuselage sur toutes les zones du dehors (pas les cloisons à l'intérieur). Échap : arrêter.",
		"deplacer": "Le connecteur suit la souris (grille de 10 cm, Ctrl : sans, Maj : le long d'un axe) ; ses poutres et ses panneaux suivent, son jumeau aussi. Clic : le poser là. Échap : annuler."}
	var sous: String = "armature · " + (("prochaines poutres : " if outil == "poutre" else "prochains panneaux : ")
		+ Armature.texte_reglages(Armature.PANNEAU if outil == "remplir" else Armature.POUTRE, trace["reglages"])
		if outil != "deplacer" else analyse.nom_element(String(trace["noeud"])))
	_afficher_fiche({"titre": titres[outil], "sous_titre": sous, "lignes": [], "note": notes[outil]})
	if outil != "deplacer":
		var modele := Armature.PANNEAU if outil == "remplir" else Armature.POUTRE
		fiche_outils.add_child(Style.label("RÉGLAGES", 11, Style.TEXTE_DOUX))
		_controles_reglages(modele, trace["reglages"], func(cle, x):
			var r: Dictionary = (trace["reglages"] as Dictionary).duplicate()
			r[cle] = x
			trace["reglages"] = Armature.reglages_complets(modele, r)
			fiche_sous_titre.text = "armature · %s%s" % ["prochaines poutres : " if outil == "poutre" else "prochains panneaux : ",
				Armature.texte_reglages(modele, trace["reglages"])]
			_demande_survol = _souris)
	if outil == "remplir":
		_bouton_fiche("Habiller le châssis : fuselage dehors seulement", func():
			var r: Dictionary = (trace["reglages"] as Dictionary).duplicate()
			if String(r.get("forme", "plate")) != "lisse" and String(r.get("portant", "non")) != "oui":
				r["forme"] = "lisse"
			var n: int = edition.habiller(r, symetrie)
			montrer_avis("%s." % ("Aucune zone libre dehors : trace d'abord le châssis (des poutres qui ferment des zones)" if n == 0
				else "Fuselage posé : %d panneau%s (Ctrl + Z pour les enlever)" % [n, "x" if n > 1 else ""])))
		_bouton_fiche("Remplir toutes les zones libres", func():
			var n: int = edition.remplir_tout(trace["reglages"], symetrie)
			montrer_avis("%s." % ("Aucune zone libre" if n == 0 else "%d zone%s remplie%s (Ctrl + Z pour les enlever)" % [n, "s" if n > 1 else "", "s" if n > 1 else ""])))
	_bouton_fiche("Terminer   (Échap)", finir_trace)


## Les réglages d'un modèle de l'armature (listes de choix, nombres) ; quand(cle, valeur) à chaque changement.
func _controles_reglages(modele: String, r: Dictionary, quand: Callable) -> void:
	for d in Armature.MODELES[modele]["reglages"]:
		var cle: String = d["cle"]
		var ligne := HBoxContainer.new()
		var nom := Style.label(String(d["nom"]), 13, Style.TEXTE)
		nom.custom_minimum_size = Vector2(130, 0)
		ligne.add_child(nom)
		if d.has("choix"):
			var o := OptionButton.new()
			o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			o.focus_mode = Control.FOCUS_NONE
			o.fit_to_longest_item = false
			o.clip_text = true
			o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			o.custom_minimum_size = Vector2(150, 0)
			var choix: Array = d["choix"]
			for k in choix.size():
				var c := String(choix[k])
				o.add_item(Analyse._majuscule(Armature.nom_matiere(c)) if Catalogue.MATIERES.has(c) else String(Armature.NOMS_CHOIX.get(c, c)), k)
				if c == String(r[cle]):
					o.select(k)
			o.item_selected.connect(func(k): quand.call(cle, String(choix[k])))
			ligne.add_child(o)
		else:
			var s := SpinBox.new()
			s.min_value = float(d["min"])
			s.max_value = float(d["max"])
			s.step = float(d["pas"])
			s.value = float(r[cle])
			s.suffix = String(d["unite"])
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.value_changed.connect(func(x): quand.call(cle, x))
			ligne.add_child(s)
		fiche_outils.add_child(ligne)


## Étape 8 : les réglages de la cabine, dans sa page : pression, recycleur, volumes de l'armature à pressuriser.
func _outils_cabine() -> void:
	var a: Dictionary = analyse.vie()
	if not bool(a["a_cabine"]) and (a["compartiments"] as Array).is_empty():
		return
	var ligne := HBoxContainer.new()
	var nom := Style.label("Pression de la cabine", 13, Style.TEXTE)
	nom.custom_minimum_size = Vector2(150, 0)
	ligne.add_child(nom)
	var s := SpinBox.new()
	s.min_value = VieABord.PRESSION_MIN_KPA
	s.max_value = VieABord.PRESSION_MAX_KPA
	s.step = 0.025
	s.custom_arrow_step = 1.0
	s.value = float(a["consigne"]) / 1000.0
	s.suffix = "kPa"
	s.tooltip_text = "Pression gardée par le régulateur (101,3 kPa : niveau de la mer ; 70 kPa : comme à 3 000 m). Toujours 21,2 kPa d'oxygène. Plus basse, elle fatigue moins les parois."
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(x): edition.regler_vie("pression_kpa", x))
	ligne.add_child(s)
	fiche_outils.add_child(ligne)
	var survie: Dictionary = a["survie"]
	if bool(survie["present"]):
		var c := _case("Recycleur d'oxygène (rend 90 % de l'oxygène respiré)", bool(survie["recycleur"]),
			func(on): edition.regler_vie("recycleur", on))
		fiche_outils.add_child(c)
	for comp in a["compartiments"]:
		if bool(comp["cabine"]):
			continue
		var panneaux: Array = comp["panneaux"]
		var c2 := _case("Pressuriser le %s (%s m³)" % [String(comp["nom"]), Analyse.nombre(float(comp["volume_m3"]), 2)], bool(comp["pressurise"]),
			func(on): edition.pressuriser(panneaux, on))
		fiche_outils.add_child(c2)


## Les outils d'un élément de l'armature, dans sa fiche : ses réglages (et pour toute l'armature), la place
## d'un connecteur, tracer à partir de lui.
func _outils_armature(id: String) -> void:
	var e: Dictionary = analyse.armature[id]
	var modele := String(e["modele"])
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 4)
	fiche_outils.add_child(boutons)
	if modele == Armature.CONNECTEUR:
		_bouton_fiche("Déplacer (G)", deplacer_selection, boutons)
		_bouton_fiche("Tracer d'ici", func():
			var g := Armature.graphe(edition.donnees)
			var ps := Armature.poutres_de(g, id)
			commencer_trace("poutre", g["poutres"][ps[0]].get("reglages", {}) if not ps.is_empty() else {}, {"noeud": id}), boutons)
	_bouton_fiche("Enlever (Suppr)", supprimer_selection, boutons)
	if flottantes.has(id):
		var l := Style.label("Elle ne touche rien : relie-la au vaisseau par une poutre, ou enlève-la.", 13, Style.ROUGE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fiche_outils.add_child(l)
	if modele == Armature.CONNECTEUR:
		fiche_outils.add_child(Style.label("PLACE (m, repère du vaisseau, ailes ouvertes)", 11, Style.TEXTE_DOUX))
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 3)
		var pos: Array = e.get("position", [0.0, 0.0, 0.0])
		for k in 3:
			var s := SpinBox.new()
			s.min_value = -40.0
			s.max_value = 40.0
			s.step = 0.01
			s.value = float(pos[k])
			s.prefix = ["X", "Y", "Z"][k]
			s.suffix = " m"
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.custom_minimum_size = Vector2(80, 0)
			s.value_changed.connect(func(x):
				var p := Armature.position(edition.element(id))
				p[k] = x
				var refus: String = edition.deplacer_noeud(id, p, String(e.get("fixe_a", "")), String(e.get("articulation_appui", "")))
				if refus != "":
					montrer_avis("Déplacement refusé : %s." % refus))
			ligne.add_child(s)
		fiche_outils.add_child(ligne)
	else:
		fiche_outils.add_child(Style.label("RÉGLAGES", 11, Style.TEXTE_DOUX))
		_controles_reglages(modele, Armature.reglages_complets(modele, e.get("reglages", {})), func(cle, x): edition.regler(id, cle, x))
		var tous: Array = edition.armature(modele).map(func(x): return String(x["id"]))
		_bouton_fiche("Appliquer ces réglages à %s (%d)" % ["toutes les poutres" if modele == Armature.POUTRE else "tous les panneaux", tous.size()],
			func(): edition.regler_armature(tous, Armature.reglages_complets(modele, e.get("reglages", {}))))
	_bouton_fiche("Choisir toute l'armature", func(): choisir("categorie", "armature"))
	if String(e.get("symetrique", "")) != "" and analyse.ajouts.has(String(e["symetrique"])):
		_bouton_fiche("Séparer de son jumeau", func(): edition.separer_symetrie(id))
	fiche_outils.add_child(HSeparator.new())


# =====================================================================
# MODIFIER : enlever, déplacer, dupliquer, régler, annuler
# =====================================================================
func supprimer_selection() -> void:
	var genre := String(selection.get("genre", ""))
	var id := String(selection.get("id", ""))
	match genre:
		"groupe":
			# tout ce qui peut s'enlever d'un coup (pièces posées, modules du chasseur sauf le cockpit) ; un seul
			# Ctrl + Z remet tout
			var a_enlever := []
			var gardes := 0
			for e in selection["elements"]:
				if e["genre"] == "ajout":
					a_enlever.append(String(e["id"]))
				elif e["genre"] == "module" and not Edition.MODULES_INDISPENSABLES.has(e["id"]):
					a_enlever.append("module:" + String(e["id"]))
				else:
					gardes += 1
			if a_enlever.is_empty():
				montrer_avis("Rien à enlever : choisis des pièces posées ou des modules du chasseur (le cockpit reste).")
				return
			finir_pose()
			edition.supprimer(a_enlever)
			selection = {}
			montrer_avis("%d élément%s enlevé%s (Ctrl + Z pour tout remettre)%s." % [a_enlever.size(), "s" if a_enlever.size() > 1 else "",
				"s" if a_enlever.size() > 1 else "", (" ; %d gardé%s (pièce du chasseur ou cockpit)" % [gardes, "s" if gardes > 1 else ""]) if gardes > 0 else ""])
		"ajout":
			finir_pose()
			edition.supprimer([id])
			selection = {}
		"fil":
			edition.delier([id])
			selection = {}
			montrer_avis("Fil enlevé (Ctrl + Z pour le remettre).")
		"module":
			if Edition.MODULES_INDISPENSABLES.has(id):
				montrer_avis("Le cockpit ne peut pas être enlevé : le pilote est dedans.")
				return
			finir_pose()
			var nom: String = analyse.nom_module(id)
			edition.supprimer(["module:" + id])
			selection = {}
			montrer_avis("Module « %s » enlevé (Ctrl + Z pour le remettre)." % nom)
		"piece":
			var p: Dictionary = analyse.piece(id)
			if p.has("ajout"):
				selection = {"genre": "ajout", "id": String(p["ajout"])}
				supprimer_selection()
			elif p.has("module"):
				montrer_avis("Pour enlever une pièce du chasseur, choisis son module (bouton dans la fiche), puis Suppr.")


func deplacer_selection() -> void:
	var id := _ajout_choisi()
	if id != "" and analyse.armature.has(id):
		if String(analyse.armature[id]["modele"]) == Armature.CONNECTEUR:
			commencer_trace("deplacer", {}, {"noeud": id})
		else:
			montrer_avis("Une poutre ou un panneau suit ses connecteurs : choisis un connecteur, puis G.")
		return
	if id != "":
		var e: Dictionary = analyse.ajouts[id]
		commencer_pose(String(e["modele"]), e.get("reglages", {}), id)


func dupliquer_selection() -> void:
	var id := _ajout_choisi()
	if id != "" and analyse.armature.has(id):
		montrer_avis("L'armature ne se duplique pas : trace de nouvelles poutres (catalogue, « Armature »).")
		return
	if id != "":
		var e: Dictionary = analyse.ajouts[id]
		commencer_pose(String(e["modele"]), e.get("reglages", {}))


func _ajout_choisi() -> String:
	var genre := String(selection.get("genre", ""))
	var id := String(selection.get("id", ""))
	if genre == "ajout" and analyse.ajouts.has(id):
		return id
	if genre == "piece" and analyse.piece(id).has("ajout"):
		return String(analyse.piece(id)["ajout"])
	return ""


func annuler() -> void:
	finir_pose()
	if not edition.annuler():
		montrer_avis("Rien à annuler.")


func refaire() -> void:
	finir_pose()
	if not edition.refaire():
		montrer_avis("Rien à refaire.")


# =====================================================================
# PIÈCES QUI FLOTTENT
# =====================================================================
## Cherche ce qui ne touche rien : les pièces posées qui ne sont reliées au chasseur par aucune chaîne de
## pièces qui se touchent (à 4 cm près), et les modules du chasseur qui ne tiennent plus (sans fuselage,
## tout le reste tombe, sauf le cockpit). En rouge ; « Lancer » est refusé tant qu'il y en a.
func verifier_flottantes() -> void:
	var avant: Array = flottantes.keys()
	avant.sort()
	flottantes = {}
	nb_flottantes = 0
	var tenus := {}
	var fuselage: bool = not analyse.pieces_module("fuselage").is_empty()
	var mods: Dictionary = edition.modules()
	for cle in mods:
		var ids: Array = analyse.pieces_module(cle)
		if fuselage or cle == "fuselage" or Edition.MODULES_INDISPENSABLES.has(cle):
			for i in ids:
				tenus[i] = true
		else:
			nb_flottantes += 1
			for i in ids:
				flottantes[i] = true
	for p in plan.pieces:
		if not p.has("ajout") and not p.has("module"):
			tenus[String(p["id"])] = true   # pièce d'un plan fait à la main, sans module
	var contacts := {}
	var espace := get_world_3d().direct_space_state
	for id in analyse.ajouts:
		contacts[id] = contacts_de(id, espace)
	# l'armature tient aussi par ses liens : une poutre ou un panneau à ses connecteurs, et l'inverse
	for id in analyse.armature:
		for n in analyse.armature[id].get("noeuds", []):
			if contacts.has(String(n)):
				(contacts[id] as Array).append(String(n))
				(contacts[String(n)] as Array).append(id)
	var encore := true
	while encore:
		encore = false
		for id in contacts:
			if tenus.has(id):
				continue
			for w in contacts[id]:
				if tenus.has(w):
					tenus[id] = true
					encore = true
					break
	for id in contacts:
		if not tenus.has(id):
			flottantes[id] = true
			nb_flottantes += 1
	var apres: Array = flottantes.keys()
	apres.sort()
	if apres != avant:
		# la liste et la fiche disent aussi ce qui ne touche rien (en rouge), la tuile AVANT LE VOL aussi
		_remplir_tableau()
		remplir_catalogue()
		if not selection.is_empty() and _selection_existe():
			choisir(String(selection["genre"]), String(selection["id"]), true)
	_surligner(pieces_choisies())
	_maj_barre_haut()


## Ce que touche une pièce posée (ids des pièces du chasseur ou des autres pièces posées).
func contacts_de(id: String, espace: PhysicsDirectSpaceState3D) -> Array:
	var e: Dictionary = analyse.ajouts[id]
	# (09/12 : rangée d'office dans la baie d'avionique, fixée à elle)
	if bool(e.get("dedans", false)) and String(e.get("fixe_a", "")) != "" and analyse.a_piece(String(e["fixe_a"])):
		return [String(e["fixe_a"])]
	var bb := Analyse.boite_ajout(e)
	var xf: Transform3D = corps.global_transform * vaisseau_pose.transformation_articulation(String(e.get("articulation", ""))) * Edition.xf_de(e)
	var centre := xf * bb.get_center()
	var b := xf.basis.orthonormalized()
	if b.determinant() < 0.0:
		b = b * Edition.MIROIR   # une boîte est la même vue en miroir
	var exclure := []
	for c in _corps_ajouts.get(id, []):
		exclure.append((c as StaticBody3D).get_rid())
	var forme := BoxShape3D.new()
	forme.size = bb.size + Vector3.ONE * (2.0 * MARGE_CONTACT)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = forme
	q.transform = Transform3D(b, centre)
	q.collision_mask = 1 << (COUCHE_PIECES - 1)
	q.exclude = exclure
	var voisins := {}
	for r in espace.intersect_shape(q, 64):
		var c = r.get("collider")
		if c != null:
			var w := String(c.get_meta("piece", ""))
			if w != "" and w != id:
				voisins[w] = true
	if voisins.is_empty():
		# dedans une coque creuse (posée à l'intérieur du fuselage) : touchée de tous les côtés à la fois
		var autour := {}
		var coups := 0
		for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
			var rq := PhysicsRayQueryParameters3D.create(centre, centre + b * d * 30.0, 1 << (COUCHE_PIECES - 1), exclure)
			var rr := espace.intersect_ray(rq)
			if not rr.is_empty() and rr["collider"] != null:
				coups += 1
				autour[String(rr["collider"].get_meta("piece", ""))] = true
		if coups == 6:
			voisins = autour
	return voisins.keys()


# =====================================================================
# ENREGISTRER
# =====================================================================
func enregistrer() -> bool:
	if edition == null:
		return false
	if not edition.modifie and edition.chemin != "":
		_maj_barre_haut()
		return true
	if not edition.modifie and edition.chemin == "":
		return true   # vaisseau du jeu pas changé : rien à écrire
	# ce que l'atelier voit flotter : l'accueil (« Jouer ») le relit pour son contrôle avant le vol
	var vues: Array = flottantes.keys()
	vues.sort()
	edition.donnees["atelier"] = {"flottantes": vues}
	var err: Error = edition.enregistrer(dossier_vaisseaux)
	if err != OK:
		montrer_avis("Impossible d'enregistrer (%s)." % error_string(err))
		return false
	Partie.choisir_plan(edition.chemin)
	_dernier_enregistrement = Time.get_time_string_from_system().substr(0, 5).replace(":", " h ")
	_maj_barre_haut()
	return true


func enregistrer_copie() -> void:
	var err: Error = edition.enregistrer_copie(dossier_vaisseaux)
	if err != OK:
		montrer_avis("Impossible d'enregistrer la copie (%s)." % error_string(err))
		return
	Partie.choisir_plan(edition.chemin)
	_dernier_enregistrement = Time.get_time_string_from_system().substr(0, 5).replace(":", " h ")
	montrer_avis("Copie enregistrée : « %s ». C'est elle que tu modifies maintenant." % edition.nom())


## « Nouveau » : enregistre ce vaisseau s'il a changé, crée un vaisseau vide (seulement le cockpit) et
## rouvre l'atelier dessus. Son nom se change en haut, à gauche. Rend le fichier créé ("" : raté).
func nouveau_vaisseau() -> String:
	if edition.modifie and not enregistrer():
		return ""
	var pris := {}
	for p in Partie.plans_disponibles():
		pris[String(p["nom"])] = true
	if dossier_vaisseaux != Edition.DOSSIER:
		for f in DirAccess.get_files_at(dossier_vaisseaux):
			pris[String(f).trim_suffix(".plan.json")] = true
	var nom := "Nouveau vaisseau"
	var k := 2
	while pris.has(nom) or FileAccess.file_exists(dossier_vaisseaux + Edition.nom_fichier(nom) + ".plan.json"):
		nom = "Nouveau vaisseau %d" % k
		k += 1
	var r := Edition.creer_nouveau(nom, "", dossier_vaisseaux)
	if r.has("erreur"):
		montrer_avis("Impossible de créer le vaisseau : " + String(r["erreur"]))
		return ""
	Partie.choisir_plan(String(r["chemin"]))
	if rouvrir_apres_nouveau:
		get_tree().change_scene_to_file.call_deferred(Partie.SCENE_ATELIER)
	return String(r["chemin"])


func _sauvegarde_auto() -> void:
	if edition != null and edition.modifie and edition.plan().valide():
		enregistrer()


func renommer(nouveau: String) -> void:
	edition.renommer(nouveau)
	_maj_barre_haut()


# =====================================================================
# INTERFACE
# =====================================================================
func _creer_interface() -> void:
	var couche := CanvasLayer.new()
	add_child(couche)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = Style.theme()
	couche.add_child(ui)
	var colonne := VBoxContainer.new()
	colonne.set_anchors_preset(Control.PRESET_FULL_RECT)
	colonne.offset_left = 10
	colonne.offset_right = -10
	colonne.offset_top = 8
	colonne.offset_bottom = -8
	colonne.add_theme_constant_override("separation", 8)
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(colonne)
	colonne.add_child(_barre_haut())
	colonne.add_child(_tableau_ingenieur())
	var milieu := HBoxContainer.new()
	milieu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	milieu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	milieu.add_theme_constant_override("separation", 8)
	colonne.add_child(milieu)
	milieu.add_child(_panneau_catalogue())
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	milieu.add_child(centre)
	centre.add_child(_bandeau_salle())
	centre.add_child(_barre_vue())
	centre.add_child(_avis())
	milieu.add_child(_panneau_fiche())
	colonne.add_child(_barre_aide())
	bulle = Style.label("", 13)
	bulle.add_theme_stylebox_override("normal", Style.boite(Style.FOND_CLAIR, Style.BORD, 4, 6.0))
	bulle.visible = false
	ui.add_child(bulle)
	chargement = ColorRect.new()
	chargement.color = Color(0.02, 0.025, 0.035, 0.92)
	chargement.set_anchors_preset(Control.PRESET_FULL_RECT)
	chargement.visible = false
	var lc := Style.label("Chargement du jeu…\nLe vaisseau part posé au sol, devant le hangar.\nDans le jeu, F3 ramène à l'atelier.", 22)
	lc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lc.set_anchors_preset(Control.PRESET_FULL_RECT)
	chargement.add_child(lc)
	ui.add_child(chargement)
	remplir_catalogue()
	_maj_barre_haut()


func _barre_haut() -> Control:
	var p := PanelContainer.new()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var accueil := Style.bouton("⌂  Accueil")
	accueil.tooltip_text = "Retour à l'accueil (le vaisseau est enregistré s'il a changé)"
	accueil.pressed.connect(func():
		if edition.modifie:
			enregistrer()
		Partie.aller_accueil(get_tree()))
	h.add_child(accueil)
	h.add_child(Style.label("ATELIER", 20, Style.ACCENT))
	champ_nom = LineEdit.new()
	champ_nom.text = edition.nom()
	champ_nom.custom_minimum_size = Vector2(200, 0)
	champ_nom.tooltip_text = "Nom du vaisseau (Entrée pour le changer). Chaque vaisseau a son fichier."
	champ_nom.text_submitted.connect(func(t): renommer(t); champ_nom.release_focus())
	champ_nom.focus_exited.connect(func(): renommer(champ_nom.text))
	h.add_child(champ_nom)
	texte_etat = Style.label("", 13, Style.TEXTE_DOUX)
	texte_etat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texte_etat.clip_text = true
	texte_etat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(texte_etat)
	bouton_annuler = Style.bouton("↶", 16)
	bouton_annuler.tooltip_text = "Annuler (Ctrl + Z)"
	bouton_annuler.pressed.connect(annuler)
	h.add_child(bouton_annuler)
	bouton_refaire = Style.bouton("↷", 16)
	bouton_refaire.tooltip_text = "Refaire (Ctrl + Y)"
	bouton_refaire.pressed.connect(refaire)
	h.add_child(bouton_refaire)
	case_symetrie = _case("Symétrie", symetrie, func(on):
		symetrie = on
		if not pose.is_empty():
			_placer_fantomes()
		_sauver_reglages())
	case_symetrie.tooltip_text = "Poser aussi la même pièce de l'autre côté, en miroir (M)"
	h.add_child(case_symetrie)
	var sauver := Style.bouton("Enregistrer", 14)
	sauver.tooltip_text = "Enregistrer le vaisseau (Ctrl + S). Il s'enregistre aussi tout seul toutes les 2 minutes."
	sauver.pressed.connect(enregistrer)
	h.add_child(sauver)
	var nouveau := Style.bouton("Nouveau", 14)
	nouveau.tooltip_text = "Commencer un vaisseau neuf : seulement le cockpit, tu poses le reste (celui-ci est enregistré d'abord)"
	nouveau.pressed.connect(nouveau_vaisseau)
	h.add_child(nouveau)
	var copie := Style.bouton("Copie", 14)
	copie.tooltip_text = "Enregistrer une copie sous un autre nom (l'original reste)"
	copie.pressed.connect(enregistrer_copie)
	h.add_child(copie)
	var guide := Style.bouton("A → Z", 14)
	guide.tooltip_text = "Construire ton vaisseau de A à Z : 1 le châssis (poutres), 2 le fuselage posé dessus, 3 les pièces (moteurs, train…), 4 le contrôle avant le vol"
	guide.pressed.connect(ouvrir_guide)
	h.add_child(guide)
	var mouvements := Style.bouton("Mouvements ▾", 14)
	mouvements.tooltip_text = "Essayer les pièces mobiles dans le hangar : ailes, train, vol vertical"
	mouvements.pressed.connect(_ouvrir_menu_mouvements.bind(mouvements))
	h.add_child(mouvements)
	bouton_mouvements = mouvements
	var bouton_ck := Style.bouton("Cockpit ▾", 14)
	bouton_ck.tooltip_text = "Choisir un autre cockpit (formes et tailles), ou créer le tien"
	bouton_ck.pressed.connect(_ouvrir_menu_cockpit.bind(bouton_ck))
	h.add_child(bouton_ck)
	var peinture := Style.bouton("Peinture ▾", 14)
	peinture.tooltip_text = "Changer la couleur du fuselage (seulement sa couleur)"
	peinture.pressed.connect(_ouvrir_menu_peinture.bind(peinture))
	h.add_child(peinture)
	var cam := Style.bouton("Caméra ▾", 14)
	cam.pressed.connect(_ouvrir_menu_camera.bind(cam))
	h.add_child(cam)
	var lancer := Style.bouton_principal("▶  LANCER")
	lancer.tooltip_text = "Charge le jeu : le vaisseau part posé au sol, devant le hangar (F3 pour revenir)"
	lancer.pressed.connect(lancer_jeu)
	h.add_child(lancer)
	return p


func _maj_barre_haut() -> void:
	if texte_etat == null:
		return
	if not champ_nom.has_focus():
		champ_nom.text = edition.nom()
	var morceaux := PackedStringArray(["%d pièces" % plan.pieces.size()])
	if nb_flottantes > 0:
		morceaux.append("⚠ %d pièce%s ne touche%s rien (en rouge)" % [nb_flottantes, "s" if nb_flottantes > 1 else "",
			"nt" if nb_flottantes > 1 else ""])
	if edition.modifie:
		morceaux.append("modifié, pas encore enregistré")
	elif edition.chemin != "":
		morceaux.append(("enregistré à " + _dernier_enregistrement) if _dernier_enregistrement != "" else "enregistré")
	else:
		morceaux.append("vaisseau du jeu")
	texte_etat.text = "  ·  ".join(morceaux)
	texte_etat.add_theme_color_override("font_color", Style.ROUGE if nb_flottantes > 0 else Style.TEXTE_DOUX)
	texte_etat.tooltip_text = edition.chemin if edition.chemin != "" else "Pas encore de fichier : il sera créé au premier enregistrement."
	bouton_annuler.disabled = not edition.peut_annuler()
	bouton_refaire.disabled = not edition.peut_refaire()


func _tableau_ingenieur() -> Control:
	tableau = HBoxContainer.new()
	tableau.add_theme_constant_override("separation", 6)
	tableau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_remplir_tableau()
	return tableau


func _remplir_tableau() -> void:
	if tableau == null:
		return
	for c in tableau.get_children():
		tableau.remove_child(c)
		c.queue_free()
	var en_salle := not salle.is_empty()
	var tuiles: Array = analyse.tuiles_groupe(pieces_salle()) if en_salle else analyse.tuiles()
	var details: Array = [] if en_salle else analyse.details_tuiles()
	if not en_salle:
		tuiles.append(analyse.tuile_cabine())   # étape 8
		details.append("cabine")
		controle = controle_vol()
		tuiles.append(controle.tuile())
		details.append("controle")
	for k in tuiles.size():
		var t: Array = tuiles[k]
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(120, 0)
		var bord := Style.ACCENT.darkened(0.45) if en_salle else Style.BORD
		var normal := Style.boite(Style.FOND, bord, 6, 9.0)
		var survol := Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.2), 6, 9.0)
		p.add_theme_stylebox_override("panel", normal)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		p.add_child(v)
		v.add_child(Style.label(t[0], 11, Style.ACCENT if en_salle else Style.TEXTE_DOUX))
		v.add_child(Style.label(t[1], 19, t[3] if t.size() > 3 else Color.WHITE))
		var d := Style.label(t[2], 11, Style.TEXTE_DOUX)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(100, 0)
		v.add_child(d)
		# un clic ouvre la page d'analyse détaillée (dans la salle à part : la fiche du morceau)
		var detail: String = details[k] if k < details.size() else ""
		p.tooltip_text = "%s : %s\n%s\n\nClic : %s" % [t[0], t[1], t[2], "le détail" if not en_salle else "la fiche du morceau"]
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.mouse_entered.connect(func(): p.add_theme_stylebox_override("panel", survol))
		p.mouse_exited.connect(func(): p.add_theme_stylebox_override("panel", normal))
		p.gui_input.connect(func(e):
			if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (e as InputEventMouseButton).pressed:
				ouvrir_detail(detail))
		tableau.add_child(p)


## La page d'analyse détaillée d'une tuile : masses, poussees, symetrie ("" : la fiche du morceau isolé).
# =====================================================================
# CONSTRUIRE DE A À Z (06/12/2026) : le chemin d'un vaisseau neuf
# =====================================================================
## Vrai pour un vaisseau à construire : ni le fuselage du chasseur, ni châssis, ni moteur.
func vaisseau_a_construire() -> bool:
	return not edition.modules().has("fuselage") and edition.armature().is_empty() and plan.pieces_de_type("moteur").is_empty()


## Où en est le vaisseau sur le chemin : {"poutres", "panneaux", "lisses", "moteurs", "roues", "propulseurs",
## "pret" (le contrôle avant le vol ne bloque pas)}.
func etat_construction() -> Dictionary:
	var g := Armature.graphe(edition.donnees)
	var lisses := 0
	for id in g["panneaux"]:
		if String(Armature.reglages_complets(Armature.PANNEAU, g["panneaux"][id].get("reglages", {}))["forme"]) == "lisse":
			lisses += 1
	var c = controle_vol()
	return {"poutres": g["poutres"].size(), "panneaux": g["panneaux"].size(), "lisses": lisses,
		"moteurs": plan.pieces_de_type("moteur").size(), "roues": plan.pieces_de_type("roue").size(),
		"propulseurs": plan.pieces_de_type("propulseur").size(), "pret": not c.bloque()}


## La fiche du chemin, avec un bouton pour chaque étape.
func ouvrir_guide() -> void:
	finir_pose()
	if not trace.is_empty():
		finir_trace()
	var e := etat_construction()
	var coche := func(ok: bool) -> String: return "✓ " if ok else "○ "
	_afficher_fiche({"titre": "Construire ton vaisseau de A à Z", "sous_titre": edition.nom(),
		"lignes": [
			[coche.call(int(e["poutres"]) > 0) + "1. Châssis", "%d poutre%s" % [e["poutres"], "s" if int(e["poutres"]) > 1 else ""]],
			[coche.call(int(e["panneaux"]) > 0) + "2. Fuselage", "%d panneau%s (dont %d lisse%s)" % [e["panneaux"], "x" if int(e["panneaux"]) > 1 else "",
				e["lisses"], "s" if int(e["lisses"]) > 1 else ""]],
			[coche.call(int(e["moteurs"]) > 0) + "3. Pièces", "%d moteur%s, %d roue%s, %d petit%s propulseur%s" % [e["moteurs"], "s" if int(e["moteurs"]) > 1 else "",
				e["roues"], "s" if int(e["roues"]) > 1 else "", e["propulseurs"], "s" if int(e["propulseurs"]) > 1 else "", "s" if int(e["propulseurs"]) > 1 else ""]],
			[coche.call(bool(e["pret"])) + "4. Avant le vol", "prêt à lancer" if bool(e["pret"]) else "quelque chose bloque encore"]],
		"note": "1. Le CHÂSSIS : des poutres (acier, titane, aluminium, carbone) tracées de point en point, en partant du cockpit ; les connecteurs se font tout seuls. Ferme des zones de 3 ou 4 poutres.\n2. Le FUSELAGE : « Habiller le châssis » pose une coque lisse sur toutes les zones du dehors (ou clic zone par zone). Sa masse, son poids, sa traînée dans l'air et ses appuis au sol viennent de sa vraie forme.\n3. Les PIÈCES : moteurs, jambes de train, petits propulseurs, ailes, réservoirs, ordinateurs, capteurs… posées sur le châssis ou le fuselage.\n4. AVANT LE VOL : le contrôle dit ce qui bloque ou avertit ; puis ▶ LANCER."})
	_bouton_fiche("1. Châssis : tracer des poutres en acier", func():
		commencer_trace("poutre", {"matiere": "acier", "section_m": 0.06, "paroi_m": 0.003}))
	_bouton_fiche("2. Fuselage : habiller le châssis (coque lisse)", func():
		var n: int = edition.habiller({"forme": "lisse"}, symetrie)
		montrer_avis("Aucune zone libre dehors : trace d'abord le châssis (des poutres qui ferment des zones de 3 ou 4 poutres)." if n == 0
			else "Fuselage posé : %d panneau%s lisse%s (Ctrl + Z pour les enlever ; un panneau : clic pour changer sa matière)." % [n, "x" if n > 1 else "", "s" if n > 1 else ""])
		ouvrir_guide())
	_bouton_fiche("2 bis. Fuselage zone par zone", func():
		commencer_trace("remplir", {"forme": "lisse"}))
	_bouton_fiche("3. Pièces : moteurs, train, propulseurs", func():
		for k in ["Moteurs", "Pièces mobiles", "Petits propulseurs"]:
			_replies["section_poser_" + k] = false
		_replies["section_poser"] = false
		if recherche != null:
			recherche.text = ""
		remplir_catalogue()
		montrer_avis("Dans le catalogue à gauche : Moteurs, Petits propulseurs, et Jambe de train (Pièces mobiles). Clic sur une pièce, puis sur le vaisseau."))
	_bouton_fiche("4. Contrôle avant le vol", func(): ouvrir_detail("controle"))


func ouvrir_detail(detail: String) -> void:
	if detail == "":
		if not salle.is_empty():
			var e: Array = salle["elements"]
			if e.size() == 1:
				choisir(String(e[0]["genre"]), String(e[0]["id"]))
			else:
				choisir_groupe(e)
		return
	finir_pose()
	choisir("analyse", detail)
	if detail == "poussees" and case_poussees != null:
		case_poussees.button_pressed = true
	if detail == "cabine" and case_parois != null:
		case_parois.button_pressed = true


func _panneau_catalogue() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(320, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(Style.label("CATALOGUE", 12, Style.TEXTE_DOUX))
	recherche = LineEdit.new()
	recherche.placeholder_text = "Rechercher une pièce, une matière…"
	recherche.clear_button_enabled = true
	recherche.text_changed.connect(func(_t): remplir_catalogue())
	v.add_child(recherche)
	if vignettes == null:
		vignettes = Vignettes.new()
		vignettes.name = "Vignettes"
		add_child(vignettes)
		vignettes.prete.connect(_vignette_prete)
	_groupe_pieces = ButtonGroup.new()
	_groupe_pieces.allow_unpress = true
	# en haut : les pièces à poser, en images ; en bas : la liste (ton vaisseau, modules, matières…)
	var coupe := VSplitContainer.new()
	coupe.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coupe.split_offset = 220           # les images ont plus de place que la liste
	v.add_child(coupe)
	var haut := VBoxContainer.new()
	haut.size_flags_vertical = Control.SIZE_EXPAND_FILL
	haut.size_flags_stretch_ratio = 1.6
	haut.add_theme_constant_override("separation", 6)
	coupe.add_child(haut)
	var defile := ScrollContainer.new()
	defile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# barre de défilement toujours là : sinon, quand elle apparaît, la grille perd sa largeur, les images passent
	# à la ligne, la grille grandit… puis la barre disparaît et tout recommence : une boucle sans fin qui remplit
	# la file des messages et fait planter le jeu (vu dans les tests quand les images ne sont pas encore faites)
	defile.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	defile.custom_minimum_size = Vector2(0, 120)
	haut.add_child(defile)
	grille_pieces = VBoxContainer.new()
	grille_pieces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grille_pieces.add_theme_constant_override("separation", 4)
	defile.add_child(grille_pieces)
	haut.add_child(_carte_piece())
	arbre = Tree.new()
	arbre.hide_root = true
	arbre.columns = 2
	arbre.set_column_expand(0, true)
	arbre.set_column_expand(1, false)
	arbre.set_column_custom_minimum_width(1, 84)
	arbre.select_mode = Tree.SELECT_ROW
	arbre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arbre.custom_minimum_size = Vector2(0, 120)
	arbre.item_selected.connect(_choix_dans_liste)
	arbre.item_collapsed.connect(_repli)
	coupe.add_child(arbre)
	return p


## La petite carte sous les images : image en grand, nom, stats, et le bouton pour poser.
func _carte_piece() -> Control:
	carte_piece = PanelContainer.new()
	carte_piece.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.35), 6, 8.0))
	carte_piece.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	carte_piece.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	carte_image = TextureRect.new()
	carte_image.custom_minimum_size = Vector2(72, 72)
	carte_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	carte_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(carte_image)
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_constant_override("separation", 2)
	h.add_child(t)
	carte_nom = Style.label("", 14, Style.ACCENT)
	carte_nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	carte_nom.custom_minimum_size = Vector2(200, 0)
	t.add_child(carte_nom)
	carte_stats = Style.label("", 13, Style.TEXTE)
	carte_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	carte_stats.custom_minimum_size = Vector2(200, 0)
	t.add_child(carte_stats)
	carte_description = Style.label("", 12, Style.TEXTE_DOUX)
	carte_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	carte_description.custom_minimum_size = Vector2(280, 0)
	carte_description.max_lines_visible = 3
	carte_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(carte_description)
	carte_poser = Style.bouton_principal("Poser sur le vaisseau", 14)
	carte_poser.pressed.connect(_poser_choix_catalogue)
	v.add_child(carte_poser)
	return carte_piece


func _barre_vue() -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_FILL
	p.add_theme_stylebox_override("panel", Style.boite(Color(0.065, 0.075, 0.098, 0.82), Style.BORD, 6, 6.0))
	# 04/12 : les cases passent à la ligne quand la place manque (sur une seule ligne, avec la case « Parois » de
	# l'étape 8, la barre forçait l'écran à déborder à droite dès qu'une fiche était ouverte : LANCER coupé)
	var h := HFlowContainer.new()
	h.alignment = FlowContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("h_separation", 4)
	h.add_theme_constant_override("v_separation", 4)
	p.add_child(h)
	h.add_child(Style.label("Vue ", 13, Style.TEXTE_DOUX))
	for b in [["Face", "face", "pavé numérique 1"], ["Côté", "droite", "pavé numérique 3"], ["Dessus", "dessus", "pavé numérique 7"],
			["3/4", "trois_quarts", ""]]:
		var bt := Style.bouton(b[0], 13)
		bt.tooltip_text = b[2]
		bt.pressed.connect(camera.vue.bind(b[1]))
		h.add_child(bt)
	var tout := Style.bouton("Tout voir", 13)
	tout.tooltip_text = "Origine (Home)"
	tout.pressed.connect(func(): camera.cadrer(boite_visible()))
	h.add_child(tout)
	var sel := Style.bouton("Cadrer le choix", 13)
	sel.tooltip_text = "pavé numérique , ou F"
	sel.pressed.connect(cadrer_selection)
	h.add_child(sel)
	var sep := VSeparator.new()
	h.add_child(sep)
	case_cg = _case("Centre de gravité", true, func(on): _centre_gravite.visible = on; _sauver_reglages())
	h.add_child(case_cg)
	case_poussees = _case("Poussées", false, func(on): _fleches_poussee.visible = on; _fleche_couple.visible = on; _sauver_reglages())
	h.add_child(case_poussees)
	case_neutre = _case("Fond neutre", false, func(on): hangar.vue_technique(on); _sauver_reglages())
	h.add_child(case_neutre)
	case_parois = _case("Parois", false, func(on):
		if on and case_matieres != null and case_matieres.button_pressed:
			case_matieres.set_pressed_no_signal(false)
		_surligner(pieces_choisies())
		_sauver_reglages())
	case_parois.tooltip_text = "Colore les parois qui tiennent la pression de la cabine : vert (marge ×2 ou plus), orange (×1 à ×2), rouge (elles cassent dans le vide)"
	h.add_child(case_parois)
	case_matieres = _case("Matières", false, func(on):
		if on and case_parois.button_pressed:
			case_parois.set_pressed_no_signal(false)
		_surligner(pieces_choisies())
		if on:
			montrer_avis("Matières : " + legende_matieres().replace("\n", "   ·   "), 14.0)
		_sauver_reglages())
	case_matieres.tooltip_text = "Colore chaque matière du vaisseau d'une couleur franche :\n" + "\n".join(PackedStringArray(Catalogue.MATIERES.keys().map(func(m): return "%s : %s" % [Catalogue.MATIERES[m]["nom"], Catalogue.MATIERES[m].get("resume", "")])))
	h.add_child(case_matieres)
	case_fils = _case("Fils", true, func(on): _fils_visuel.visible = on; _sauver_reglages())
	case_fils.tooltip_text = "Montre les fils de l'électronique (en jaune, vus à travers la coque ; ceux de ce qui est choisi en orange)"
	h.add_child(case_fils)
	return p


## Bandeau d'avis (ce qui vient de se passer, ou pourquoi c'est refusé), sous la barre de vue.
func _avis() -> Control:
	avis = PanelContainer.new()
	avis.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avis.add_theme_stylebox_override("panel", Style.boite(Color(0.16, 0.08, 0.07, 0.94), Style.ROUGE, 6, 10.0))
	avis.visible = false
	texte_avis = Style.label("", 15, Color.WHITE)
	texte_avis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte_avis.custom_minimum_size = Vector2(420, 0)
	avis.add_child(texte_avis)
	return avis


func montrer_avis(texte: String, duree := 6.0) -> void:
	if avis == null:
		return
	texte_avis.text = texte
	avis.visible = true
	var moi := texte
	get_tree().create_timer(duree).timeout.connect(func():
		if is_instance_valid(avis) and texte_avis.text == moi:
			avis.visible = false)


func _case(texte: String, oui: bool, quand: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = texte
	c.button_pressed = oui
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 13)
	c.toggled.connect(quand)
	return c


func _panneau_fiche() -> Control:
	fiche = PanelContainer.new()
	fiche.custom_minimum_size = Vector2(350, 0)
	fiche.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	fiche.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var t := Style.label("FICHE", 12, Style.TEXTE_DOUX)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var fermer := Style.bouton("×", 14)
	fermer.pressed.connect(func():
		finir_pose()
		deselectionner())
	h.add_child(fermer)
	fiche_titre = Style.label("", 20, Color.WHITE)
	fiche_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(fiche_titre)
	fiche_sous_titre = Style.label("", 12, Style.TEXTE_DOUX)
	fiche_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(fiche_sous_titre)
	v.add_child(HSeparator.new())
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS   # même raison que pour le catalogue
	v.add_child(defil)
	var interieur := VBoxContainer.new()
	interieur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interieur.add_theme_constant_override("separation", 10)
	defil.add_child(interieur)
	fiche_outils = VBoxContainer.new()
	fiche_outils.add_theme_constant_override("separation", 6)
	fiche_outils.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interieur.add_child(fiche_outils)
	fiche_grille = GridContainer.new()
	fiche_grille.columns = 2
	fiche_grille.add_theme_constant_override("h_separation", 12)
	fiche_grille.add_theme_constant_override("v_separation", 7)
	fiche_grille.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interieur.add_child(fiche_grille)
	fiche_sections = VBoxContainer.new()
	fiche_sections.add_theme_constant_override("separation", 2)
	fiche_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interieur.add_child(fiche_sections)
	fiche_note = Style.label("", 13, Style.TEXTE_DOUX)
	fiche_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fiche_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interieur.add_child(fiche_note)
	return fiche


func _barre_aide() -> Control:
	aide = Style.label(AIDE, 12, Style.TEXTE_DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# toute la largeur : un texte qui passe à la ligne n'a pas de largeur à lui (sinon : une lettre par ligne,
	# et la barre mange la hauteur du catalogue)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_FILL
	p.add_theme_stylebox_override("panel", Style.boite(Style.FOND, Style.BORD, 6, 10.0))
	p.add_child(aide)
	return p


func _afficher_fiche(f: Dictionary) -> void:
	fiche.visible = true
	fiche_titre.text = String(f["titre"])
	fiche_sous_titre.text = String(f["sous_titre"])
	for c in fiche_outils.get_children():
		fiche_outils.remove_child(c)
		c.queue_free()
	for c in fiche_grille.get_children():
		fiche_grille.remove_child(c)
		c.queue_free()
	for ligne in f["lignes"]:
		var a := Style.label(String(ligne[0]), 13, Style.TEXTE_DOUX)
		a.custom_minimum_size = Vector2(120, 0)
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		a.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		fiche_grille.add_child(a)
		var b := Style.label(String(ligne[1]), 13, Style.TEXTE)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(160, 0)
		fiche_grille.add_child(b)
	for c in fiche_sections.get_children():
		fiche_sections.remove_child(c)
		c.queue_free()
	for sec in f.get("sections", []):
		var t := Style.label(String(sec["titre"]), 11, Style.TEXTE_DOUX)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(200, 0)
		fiche_sections.add_child(HSeparator.new())
		fiche_sections.add_child(t)
		for l in sec["liste"]:
			fiche_sections.add_child(_ligne_cliquable(l))
	fiche_sections.visible = fiche_sections.get_child_count() > 0
	fiche_note.text = String(f["note"])
	fiche_note.visible = fiche_note.text != ""


## Une ligne d'une liste de la fiche : texte, valeur, petite barre (part), et un clic qui choisit.
func _ligne_cliquable(l: Dictionary) -> Control:
	var choix: Dictionary = l.get("choix", {})
	var p := PanelContainer.new()
	var normal := Style.boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 6.0, 0)
	var survol := Style.boite(Color(1, 1, 1, 0.07), Color(0, 0, 0, 0), 4, 6.0, 0)
	p.add_theme_stylebox_override("panel", normal)
	p.mouse_filter = Control.MOUSE_FILTER_STOP if not choix.is_empty() else Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var a := Style.label(String(l["texte"]), 13, l["couleur"] if l.has("couleur") else (Style.ACCENT if not choix.is_empty() else Style.TEXTE))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.custom_minimum_size = Vector2(60, 0)
	if l.has("detail"):
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # contrôle avant le vol : le titre entier
	else:
		a.clip_text = true
		a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(a)
	var b := Style.label(String(l["valeur"]), 12, Style.TEXTE_DOUX)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(b)
	var part := float(l.get("part", -1.0))
	if part >= 0.0:
		var barre := HBoxContainer.new()
		barre.add_theme_constant_override("separation", 0)
		barre.custom_minimum_size = Vector2(0, 4)
		barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plein := ColorRect.new()
		plein.color = Style.ROUGE if bool(l.get("alerte", false)) else Style.ACCENT.darkened(0.15)
		plein.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plein.size_flags_stretch_ratio = maxf(part, 0.002)
		plein.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vide := ColorRect.new()
		vide.color = Color(1, 1, 1, 0.06)
		vide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vide.size_flags_stretch_ratio = maxf(1.0 - part, 0.002)
		vide.mouse_filter = Control.MOUSE_FILTER_IGNORE
		barre.add_child(plein)
		barre.add_child(vide)
		v.add_child(barre)
	if l.has("detail"):
		var d := Style.label(String(l["detail"]), 12, Style.TEXTE_DOUX)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(200, 0)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(d)
	p.tooltip_text = "%s : %s" % [l["texte"], l["valeur"]]
	if not choix.is_empty():
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.mouse_entered.connect(func(): p.add_theme_stylebox_override("panel", survol))
		p.mouse_exited.connect(func(): p.add_theme_stylebox_override("panel", normal))
		p.gui_input.connect(func(e):
			if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (e as InputEventMouseButton).pressed:
				choisir_ligne(choix))
	return p


## Ce que fait un clic sur une ligne de liste (Ctrl : ajouter à la sélection).
func choisir_ligne(choix: Dictionary) -> void:
	if String(choix.get("genre", "")) == "groupe":
		choisir_groupe(choix["elements"])
	elif Input.is_key_pressed(KEY_CTRL) and String(choix["genre"]) in ["piece", "ajout", "module"]:
		basculer_dans_selection(String(choix["genre"]), String(choix["id"]))
	else:
		choisir(String(choix["genre"]), String(choix["id"]))


func _bouton_fiche(texte: String, quand: Callable, parent: Control = null) -> Button:
	var b := Style.bouton(texte, 13)
	b.pressed.connect(quand)
	(parent if parent != null else fiche_outils).add_child(b)
	return b


## Les réglages d'une pièce posée (poussée, dimensions, matière…), sa place, et ses boutons.
func _outils_ajout(id: String) -> void:
	if analyse.armature.has(id):
		_outils_armature(id)
		return
	var e: Dictionary = analyse.ajouts[id]
	var modele_piece := String(e["modele"])
	var r: Dictionary = Pieces.reglages_complets(modele_piece, e.get("reglages", {}))
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 4)
	fiche_outils.add_child(boutons)
	_bouton_fiche("Déplacer (G)", deplacer_selection, boutons)
	_bouton_fiche("Dupliquer (Maj+D)", dupliquer_selection, boutons)
	_bouton_fiche("Enlever (Suppr)", supprimer_selection, boutons)
	if flottantes.has(id):
		var l := Style.label("Elle ne touche rien : pose-la contre le vaisseau (G), ou enlève-la.", 13, Style.ROUGE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fiche_outils.add_child(l)
	fiche_outils.add_child(Style.label("RÉGLAGES", 11, Style.TEXTE_DOUX))
	for d in Pieces.MODELES[modele_piece]["reglages"]:
		var cle: String = d["cle"]
		var ligne := HBoxContainer.new()
		var nom := Style.label(String(d["nom"]), 13, Style.TEXTE)
		nom.custom_minimum_size = Vector2(130, 0)
		ligne.add_child(nom)
		if bool(d.get("touche", false)):
			# étape 9 : une touche du clavier ; clic, puis appuyer sur la touche voulue
			var bt := Style.bouton(_texte_touche(id, cle, String(r[cle])), 13)
			bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bt.focus_mode = Control.FOCUS_NONE
			bt.tooltip_text = "Clic, puis appuie sur la touche voulue (Échap : annuler, Suppr : aucune touche)"
			bt.pressed.connect(func(): commencer_capture(id, cle))
			ligne.add_child(bt)
		elif d.has("choix"):
			var o := OptionButton.new()
			o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			o.focus_mode = Control.FOCUS_NONE
			# un nom de matière long (« Verre aluminosilicate feuilleté ») ne doit pas élargir la fiche (elle
			# pousserait le bouton LANCER hors de l'écran) : le texte est coupé, le menu le montre en entier
			o.fit_to_longest_item = false
			o.clip_text = true
			o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			o.custom_minimum_size = Vector2(150, 0)
			var choix: Array = d["choix"]
			for k in choix.size():
				var c := String(choix[k])
				var texte := c
				if Catalogue.MATIERES.has(c):
					texte = Analyse._majuscule(String(Catalogue.MATIERES[c]["nom"]))
				elif Pieces.CONTENUS.has(c):
					texte = Analyse._majuscule(String(Pieces.CONTENUS[c]["nom"]))
				elif Pieces.NOMS_CHOIX.has(c):
					texte = Analyse._majuscule(String(Pieces.NOMS_CHOIX[c]))
				o.add_item(texte, k)
				if c == String(r[cle]):
					o.select(k)
			o.item_selected.connect(func(k): edition.regler(id, cle, String(choix[k])))
			ligne.add_child(o)
		else:
			var s := SpinBox.new()
			s.min_value = float(d["min"])
			s.max_value = float(d["max"])
			s.step = float(d["pas"])
			s.value = float(r[cle])
			s.suffix = String(d["unite"])
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.value_changed.connect(func(x): edition.regler(id, cle, x))
			ligne.add_child(s)
		fiche_outils.add_child(ligne)
	if Pieces.electronique(modele_piece) or Capteurs.mesure_quelque_chose(modele_piece):
		_outils_circuit(id, modele_piece)   # (09/12 : un capteur peut aussi donner un signal par un fil)
	# place et orientation, à la main (repère du vaisseau, ailes ouvertes)
	fiche_outils.add_child(Style.label("PLACE (m, repère du vaisseau, ailes ouvertes)  ·  ROTATION (°)", 11, Style.TEXTE_DOUX))
	if Pieces.mobile(modele_piece):
		_outils_piece_mobile(id, modele_piece)
	var pos: Array = e.get("position", [0.0, 0.0, 0.0])
	var rot: Array = e.get("rotation_deg", [0.0, 0.0, 0.0])
	for ligne_def in [["Place", pos, 0.01, -40.0, 40.0, " m"], ["Rotation", rot, 1.0, -180.0, 180.0, "°"]]:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 3)
		var l := Style.label(String(ligne_def[0]), 13, Style.TEXTE)
		l.custom_minimum_size = Vector2(70, 0)
		ligne.add_child(l)
		for k in 3:
			var s := SpinBox.new()
			s.min_value = float(ligne_def[3])
			s.max_value = float(ligne_def[4])
			s.step = float(ligne_def[2])
			s.value = float((ligne_def[1] as Array)[k])
			s.prefix = ["X", "Y", "Z"][k]
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.custom_minimum_size = Vector2(80, 0)
			var est_rotation: bool = ligne_def[0] == "Rotation"
			s.value_changed.connect(func(x): _regler_place(id, est_rotation, k, x))
			ligne.add_child(s)
		fiche_outils.add_child(ligne)
	if String(e.get("symetrique", "")) != "" and analyse.ajouts.has(String(e["symetrique"])):
		_bouton_fiche("Séparer de sa jumelle", func(): edition.separer_symetrie(id)).tooltip_text = "Elles bougeront chacune de leur côté."
	fiche_outils.add_child(HSeparator.new())


## Étape 7 : une pièce mobile. Sa commande (0 et 1 : ce que ça veut dire), où elle en est, et deux boutons
## pour l'essayer tout de suite dans le hangar (tout suit : ce qui est posé dessus, les masses, les roues).
func _outils_piece_mobile(id: String, modele_piece: String) -> void:
	var arts: Array = Pieces.articulations(modele_piece, analyse.ajouts[id].get("reglages", {}))
	if arts.is_empty():
		return
	var c := String((arts[0] as Dictionary)["commande"])
	var d: Dictionary = Catalogue.COMMANDES.get(c, {"nom": c, "a_0": "0", "a_1": "1"})
	fiche_outils.add_child(Style.label("PIÈCE MOBILE", 11, Style.TEXTE_DOUX))
	var l := Style.label("Commande « %s » : 0 = %s, 1 = %s. En ce moment : %s." % [String(d["nom"]), String(d["a_0"]),
		String(d["a_1"]), texte_commande(c, vaisseau_pose.valeur_commande(c))], 13, Style.TEXTE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fiche_outils.add_child(l)
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 4)
	fiche_outils.add_child(boutons)
	_bouton_fiche("Essayer : %s (0)" % String(d["a_0"]), func(): essayer_mouvement(c, 0.0), boutons)
	_bouton_fiche("Essayer : %s (1)" % String(d["a_1"]), func(): essayer_mouvement(c, 1.0), boutons)


# =====================================================================
# ÉTAPE 7 : ESSAYER LES PIÈCES MOBILES DANS LE HANGAR
# =====================================================================
## Les commandes qui font bouger au moins une pièce du plan, et combien de pièces mobiles chacune.
func commandes_utilisees() -> Dictionary:
	var d := {}
	for id in plan.articulations:
		var c := String((plan.articulations[id] as Dictionary).get("commande", ""))
		d[c] = int(d.get(c, 0)) + 1
	return d


## « repliées », « ouvertes », ou « 40 % » entre les deux.
static func texte_commande(c: String, x: float) -> String:
	var d: Dictionary = Catalogue.COMMANDES.get(c, {})
	if x <= 0.0:
		return String(d.get("a_0", "0"))
	if x >= 1.0:
		return String(d.get("a_1", "1"))
	return "%d %% vers « %s »" % [roundi(100.0 * x), String(d.get("a_1", "1"))]


## Lance un mouvement : la commande va vers cible à la vitesse du plan (sa durée), dessin et physique ensemble.
func essayer_mouvement(c: String, cible: float) -> void:
	if vaisseau_pose == null:
		return
	_essai = {"commande": c, "cible": clampf(cible, 0.0, 1.0)}
	set_process(true)


## Revient à la pose du hangar (train sorti, ailes repliées).
func remettre_pose_hangar() -> void:
	_essai = {}
	commandes_essai = {}
	if avis != null and texte_avis.text.begins_with("Dans cette pose"):
		avis.visible = false   # (l'avis « sous le sol » ne vaut plus)
	_demander_rafraichir()


func _process(delta: float) -> void:
	if camera != null and camera.drone:
		camera.voler(delta)   # étape 9 : la caméra drone
	elif aide != null and aide.text == AIDE_DRONE:
		aide.text = AIDE      # (« Tout voir » a quitté le drone)
	if _essai.is_empty():
		if camera == null or not camera.drone:
			set_process(false)
		return
	_avancer_essai(delta)


## Un pas du mouvement essayé : la physique place tout (moteurs, roues, masses), le dessin suit, le vaisseau
## se décale autour de son nouveau centre de gravité. À la fin, il est reposé sur le sol dans sa nouvelle pose
## (sur ses roues, ou sur sa coque si le train est rentré).
func _avancer_essai(delta: float) -> void:
	var c := String(_essai["commande"])
	var cible := float(_essai["cible"])
	var v = vaisseau_pose
	var x: float = move_toward(v.valeur_commande(c), cible, delta / maxf(plan.duree_commande(c), 0.05))
	v.regler_commande(c, x)
	v.placer_pieces_mobiles()
	dessin.poser(v)
	if modele != null:
		modele.amortir(v, 0.0)
	corps.position = -v.centre_gravite
	if x == cible:
		_essai = {}
		commandes_essai[c] = cible
		_rafraichir()
		var passe := sous_le_sol()
		if passe > 0.05:
			montrer_avis("Dans cette pose, une partie du vaisseau passe %s sous le sol du hangar (ailes du bas, jambe de train…). En vol, rien ne gêne ; posé, elle toucherait le sol." % (Analyse.nombre(passe, 2) + " m"), 8.0)


## De combien (m) le dessin du vaisseau descend sous le sol du hangar (0 : rien ne passe dessous).
func sous_le_sol() -> float:
	var b := boite_vaisseau()
	return maxf(0.0, -b.position.y)


## Durée d'un mouvement complet (s) : enregistrée dans le plan du vaisseau.
func regler_duree_mouvement(c: String, s: float) -> void:
	edition.regler_duree_commande(c, s)


## PEINTURE (10/12/2026) : quelques couleurs toutes prêtes, une couleur au choix, ou pas de peinture.
const COULEURS_PEINTURE := [["Blanc", Color(0.9, 0.9, 0.88)], ["Gris clair", Color(0.62, 0.64, 0.67)],
	["Gris foncé", Color(0.28, 0.29, 0.31)], ["Noir", Color(0.16, 0.16, 0.17)], ["Rouge", Color(0.68, 0.08, 0.07)],
	["Orange", Color(0.92, 0.42, 0.08)], ["Jaune", Color(0.95, 0.75, 0.12)], ["Vert", Color(0.16, 0.45, 0.24)],
	["Bleu", Color(0.12, 0.33, 0.72)], ["Bleu nuit", Color(0.1, 0.16, 0.32)], ["Violet", Color(0.36, 0.17, 0.52)],
	["Sable", Color(0.76, 0.66, 0.48)]]


func _ouvrir_menu_peinture(bouton: Button) -> void:
	var pp := PopupPanel.new()
	pp.theme = ui.theme
	pp.transparent_bg = false
	pp.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Style.BORD, 6, 12.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(260, 0)
	pp.add_child(v)
	v.add_child(Style.label("PEINTURE DU FUSELAGE", 12, Style.TEXTE_DOUX))
	var actuelle = DessinVaisseau.couleur_peinture(edition.donnees)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	for c in COULEURS_PEINTURE:
		var b := Button.new()
		b.custom_minimum_size = Vector2(34, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(c[0])
		var choisie: bool = actuelle != null and (actuelle as Color).is_equal_approx(c[1])
		b.add_theme_stylebox_override("normal", Style.boite(c[1], Style.SELECTION if choisie else Style.BORD, 6, 0.0, 3 if choisie else 1))
		b.add_theme_stylebox_override("hover", Style.boite((c[1] as Color).lightened(0.12), Style.ACCENT, 6, 0.0, 2))
		b.add_theme_stylebox_override("pressed", Style.boite(c[1], Style.SELECTION, 6, 0.0, 3))
		b.pressed.connect(func(): peindre(c[1]); pp.hide())
		g.add_child(b)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	h.add_child(Style.label("Autre couleur :", 13))
	var choix := ColorPickerButton.new()
	choix.edit_alpha = false
	choix.color = actuelle if actuelle != null else Color(0.62, 0.64, 0.67)
	choix.custom_minimum_size = Vector2(60, 28)
	choix.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choix.popup_closed.connect(func(): peindre(choix.color))
	h.add_child(choix)
	var sans := Style.bouton("Sans peinture (couleur des matières)", 13)
	sans.pressed.connect(func(): peindre(null); pp.hide())
	v.add_child(sans)
	ui.add_child(pp)
	pp.popup_hide.connect(pp.queue_free)
	var r := bouton.get_global_rect()
	pp.popup(Rect2i(Vector2i(int(r.position.x), int(r.position.y + r.size.y + 6)), Vector2i(260, 0)))


# =====================================================================
# COCKPITS (11/12/2026) : modèles tout faits, et « Créer un cockpit » (scripts/atelier/cockpits.gd)
# =====================================================================
func _ouvrir_menu_cockpit(bouton: Button) -> void:
	var pp := PopupPanel.new()
	pp.theme = ui.theme
	pp.transparent_bg = false
	pp.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Style.BORD, 6, 12.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(440, 0)
	pp.add_child(v)
	var actuel := Cockpits.reglages_du_plan(edition.donnees)
	v.add_child(Style.label("COCKPIT : " + ("d'origine (celui du chasseur)" if actuel.is_empty() else Cockpits.nom_reglages(actuel)), 12, Style.TEXTE_DOUX))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	_boutons_cockpit.clear()
	g.add_child(_case_cockpit("D'origine", null, actuel.is_empty(), pp, -1))
	for i in Cockpits.MODELES.size():
		var m: Dictionary = Cockpits.MODELES[i]
		var choisi := not actuel.is_empty() and Cockpits.reglages_complets(m["reglages"]) == Cockpits.reglages_complets(actuel)
		g.add_child(_case_cockpit(String(m["nom"]), m["reglages"], choisi, pp, i))
	v.add_child(HSeparator.new())
	v.add_child(Style.label("CRÉER UN COCKPIT", 12, Style.TEXTE_DOUX))
	_cockpit_reglages = Cockpits.reglages_complets(actuel if not actuel.is_empty() else Cockpits.DEFAUT)
	var forme := OptionButton.new()
	for f in Cockpits.ORDRE_FORMES:
		forme.add_item(String(Cockpits.FORMES[f]["nom"]))
	forme.selected = Cockpits.ORDRE_FORMES.find(String(_cockpit_reglages["forme"]))
	var desc := Style.label(String(Cockpits.FORMES[String(_cockpit_reglages["forme"])]["description"]), 12, Style.TEXTE_DOUX)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(420, 0)
	forme.item_selected.connect(func(i):
		_cockpit_reglages["forme"] = Cockpits.ORDRE_FORMES[i]
		desc.text = String(Cockpits.FORMES[Cockpits.ORDRE_FORMES[i]]["description"])
		_maj_resume_cockpit())
	v.add_child(_ligne_reglage("Forme", forme))
	v.add_child(desc)
	for r in [["longueur", "Longueur", 0.1, " m"], ["largeur", "Largeur", 0.05, " m"], ["hauteur", "Hauteur de la verrière", 0.05, " m"]]:
		v.add_child(_curseur_cockpit(r[0], r[1], r[2], r[3]))
	var arc := SpinBox.new()
	arc.min_value = Cockpits.LIMITES["arceaux"][0]
	arc.max_value = Cockpits.LIMITES["arceaux"][1]
	arc.value = int(_cockpit_reglages["arceaux"])
	arc.value_changed.connect(func(x): _cockpit_reglages["arceaux"] = int(x); _maj_resume_cockpit())
	v.add_child(_ligne_reglage("Arceaux", arc))
	var mat := OptionButton.new()
	for m2 in Cockpits.MATIERES_COQUE:
		mat.add_item(String(Catalogue.MATIERES[m2]["nom"]))
	mat.selected = Cockpits.MATIERES_COQUE.find(String(_cockpit_reglages["matiere"]))
	mat.item_selected.connect(func(i): _cockpit_reglages["matiere"] = Cockpits.MATIERES_COQUE[i]; _maj_resume_cockpit())
	v.add_child(_ligne_reglage("Coque en", mat))
	_cockpit_resume = Style.label("", 13)
	_cockpit_resume.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cockpit_resume.custom_minimum_size = Vector2(420, 0)
	v.add_child(_cockpit_resume)
	_maj_resume_cockpit()
	var mettre := Style.bouton_principal("Mettre ce cockpit", 15)
	mettre.pressed.connect(func(): changer_cockpit(_cockpit_reglages.duplicate()); pp.hide())
	v.add_child(mettre)
	ui.add_child(pp)
	menu_cockpit = pp
	pp.popup_hide.connect(func(): menu_cockpit = null; pp.queue_free())
	var rr := bouton.get_global_rect()
	pp.popup(Rect2i(Vector2i(int(rr.position.x), int(rr.position.y + rr.size.y + 6)), Vector2i(460, 0)))


func _case_cockpit(nom: String, reglages, choisi: bool, pp: PopupPanel, index: int) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var b := Button.new()
	b.custom_minimum_size = Vector2(98, 80)
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = true
	b.add_theme_stylebox_override("normal", Style.boite(Style.FOND, Style.SELECTION if choisi else Style.BORD, 6, 2.0, 3 if choisi else 1))
	b.add_theme_stylebox_override("hover", Style.boite(Style.FOND, Style.ACCENT, 6, 2.0, 2))
	if index >= 0:
		var r := Cockpits.reglages_complets(reglages)
		b.tooltip_text = "%s : %s m de long, %s m de large" % [nom, Analyse.nombre(float(r["longueur"]), 1), Analyse.nombre(float(r["largeur"]), 2)]
		var tex: Texture2D = vignettes.texture("cockpit", index) if vignettes != null else null
		if tex != null:
			b.icon = tex
		else:
			b.text = "…"
		_boutons_cockpit[Vignettes.cle("cockpit", index)] = b
	else:
		b.text = "Chasseur"
		b.tooltip_text = "Le cockpit d'origine (celui du chasseur)"
	b.pressed.connect(func(): changer_cockpit(reglages); pp.hide())
	v.add_child(b)
	var l := Style.label(nom, 11, Style.TEXTE_DOUX)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(98, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return v


func _ligne_reglage(nom: String, c: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := Style.label(nom, 13)
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	return h


func _curseur_cockpit(cle: String, nom: String, pas: float, unite: String) -> HBoxContainer:
	var s := HSlider.new()
	s.min_value = Cockpits.LIMITES[cle][0]
	s.max_value = Cockpits.LIMITES[cle][1]
	s.step = pas
	s.value = float(_cockpit_reglages[cle])
	s.custom_minimum_size = Vector2(170, 0)
	var val := Style.label(Analyse.nombre(s.value, 2) + unite, 13)
	val.custom_minimum_size = Vector2(64, 0)
	s.value_changed.connect(func(x):
		_cockpit_reglages[cle] = x
		val.text = Analyse.nombre(x, 2) + unite
		_maj_resume_cockpit())
	var h := _ligne_reglage(nom, s)
	h.add_child(val)
	return h


func _maj_resume_cockpit() -> void:
	if _cockpit_resume == null or not is_instance_valid(_cockpit_resume):
		return
	var r := Cockpits.resume(_cockpit_reglages)
	var t := "Masse %s kg (coque %s, verrière %s, arceaux %s) · %s m³ d'air · %s m² de vitres" % [
		Analyse.nombre(float(r["masse_kg"]), 0), Analyse.nombre(float(r["masse_coque"]), 0), Analyse.nombre(float(r["masse_vitrage"]), 0),
		Analyse.nombre(float(r["masse_arceaux"]), 0), Analyse.nombre(float(r["volume_air_m3"]), 1), Analyse.nombre(float(r["vitre_m2"]), 1)]
	if float(r["hauteur"]) > float(_cockpit_reglages["hauteur"]) + 0.005:
		t += " · verrière montée à %s m pour la tête du pilote" % Analyse.nombre(float(r["hauteur"]), 2)
	_cockpit_resume.text = t


## Change le cockpit (null : celui d'origine). Le poste du pilote ne bouge pas ; masse, air et pression suivent.
func changer_cockpit(reglages) -> void:
	edition.changer_cockpit(reglages)
	if reglages == null:
		montrer_avis("Cockpit d'origine remis.")
	else:
		montrer_avis("Nouveau cockpit : %s." % Cockpits.nom_reglages(reglages))


## Peint le fuselage (null : enlève la peinture). Seule la couleur du dessin change.
func peindre(couleur) -> void:
	edition.peindre(couleur)
	montrer_avis("Fuselage repeint." if couleur != null else "Peinture enlevée : chaque matière a repris sa couleur.")


func _ouvrir_menu_mouvements(bouton: Button) -> void:
	var pp := PopupPanel.new()
	pp.theme = ui.theme
	pp.transparent_bg = false
	pp.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Style.BORD, 6, 12.0))
	var cadre := PanelContainer.new()
	cadre.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Color(0, 0, 0, 0), 0, 4.0, 0))
	pp.add_child(cadre)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(380, 0)
	cadre.add_child(v)
	_remplir_menu_mouvements(v)
	ui.add_child(pp)
	pp.popup_hide.connect(pp.queue_free)
	var r := bouton.get_global_rect()
	pp.popup(Rect2i(Vector2i(int(r.position.x + r.size.x - 400), int(r.position.y + r.size.y + 6)), Vector2i(400, 0)))


func _remplir_menu_mouvements(v: VBoxContainer) -> void:
	v.add_child(Style.label("PIÈCES MOBILES : LES ESSAYER", 12, Style.TEXTE_DOUX))
	var utilisees := commandes_utilisees()
	if utilisees.is_empty():
		var l := Style.label("Ce vaisseau n'a pas de pièce mobile. Pose une charnière, un vérin, une aile repliable ou une jambe de train (catalogue : « Pièces mobiles »).", 13, Style.TEXTE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(380, 0)   # (sa largeur connue d'avance : le menu garde la bonne hauteur)
		v.add_child(l)
		return
	for c in Catalogue.COMMANDES:
		if not utilisees.has(c):
			continue
		var d: Dictionary = Catalogue.COMMANDES[c]
		var titre := Style.label("%s  ·  %d pièce%s mobile%s  ·  %s" % [Analyse._majuscule(String(d["nom"])), int(utilisees[c]),
			"s" if int(utilisees[c]) > 1 else "", "s" if int(utilisees[c]) > 1 else "",
			texte_commande(c, vaisseau_pose.valeur_commande(c))], 13, Style.TEXTE)
		v.add_child(titre)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		v.add_child(h)
		for k in [0, 1]:
			var b := Style.bouton("%s (%d)" % [String(d["a_%d" % k]), k], 13)
			b.pressed.connect(essayer_mouvement.bind(String(c), float(k)))
			h.add_child(b)
		var s := SpinBox.new()
		s.min_value = 0.2
		s.max_value = 30.0
		s.step = 0.1
		s.value = plan.duree_commande(c)
		s.suffix = " s"
		s.prefix = "durée"
		s.custom_minimum_size = Vector2(130, 0)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.tooltip_text = "Durée d'un mouvement complet (0 → 1), en vol comme ici"
		s.value_changed.connect(func(x): regler_duree_mouvement(String(c), x))
		h.add_child(s)
	var remettre := Style.bouton("Revenir à la pose du hangar (train sorti, ailes repliées)", 13)
	remettre.pressed.connect(remettre_pose_hangar)
	v.add_child(remettre)
	var page := Style.bouton("Analyse des pièces mobiles (masses, centre de gravité)", 13)
	page.pressed.connect(func(): ouvrir_detail("mobiles"))
	v.add_child(page)
	var note := Style.label("Tout suit, comme en vol : ce qui est posé sur les pièces mobiles, leurs moteurs, les roues, les masses et le centre de gravité.", 12, Style.TEXTE_DOUX)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(380, 0)
	v.add_child(note)


func _regler_place(id: String, rotation: bool, k: int, x: float) -> void:
	var e: Dictionary = edition.element(id)
	if e.is_empty():
		return
	var pos: Array = (e.get("position", [0.0, 0.0, 0.0]) as Array).duplicate()
	var rot: Array = (e.get("rotation_deg", [0.0, 0.0, 0.0]) as Array).duplicate()
	if rotation:
		rot[k] = x
	else:
		pos[k] = x
	var b := Catalogue.rotation(rot)
	if bool(e.get("miroir_x", false)):
		b = b * Edition.MIROIR
	edition.deplacer_a_la_main(id, Transform3D(b, Catalogue.vecteur(pos)))


## (Re)remplit la liste de gauche selon la recherche. Hors recherche, les catégories gardent l'état
## plié / déplié choisi ; pendant une recherche, tout ce qui correspond est déplié.
func remplir_catalogue() -> void:
	if arbre == null:
		return
	_remplissage = true
	arbre.clear()
	var r := recherche.text if recherche != null else ""
	var cherche := r.strip_edges() != ""
	var racine := arbre.create_item()
	# 0. les pièces toutes faites, à poser sur le vaisseau : en images, au-dessus de la liste
	_remplir_grille(r, cherche)
	# 1. les pièces du vaisseau, par catégorie
	var section := _section(racine, "TON VAISSEAU", "vaisseau")
	var par_cat: Dictionary = analyse.pieces_par_categorie()
	var total := 0
	for c in Analyse.CATEGORIES:
		var ids: Array = par_cat[c[0]]
		var genre := "piece"
		if c[0] == "ajouts":
			ids = analyse.ajouts.keys().filter(func(i): return not analyse.armature.has(i))   # les pièces posées entières
			genre = "ajout"
		elif c[0] == "armature":
			ids = analyse.armature.keys()   # connecteurs, poutres, panneaux entiers
			genre = "ajout"
		var trouves: Array
		if not cherche or Analyse.correspond_texte(c[1], r):
			trouves = ids
		elif genre == "ajout":
			trouves = ids.filter(func(i): return Analyse.correspond_texte("%s %s" % [analyse.nom_element(i),
				Pieces.nom(String(analyse.ajouts[i]["modele"])) if not analyse.armature.has(i) else Armature.nom_modele(String(analyse.ajouts[i]["modele"]))], r))
		else:
			trouves = ids.filter(func(i): return analyse.correspond(i, r))
		if trouves.is_empty():
			continue
		total += trouves.size()
		var cat := arbre.create_item(section)
		cat.set_text(0, c[1])
		cat.set_text(1, str(trouves.size()))
		cat.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		cat.set_custom_color(1, Style.TEXTE_DOUX)
		cat.set_metadata(0, {"genre": "categorie", "id": c[0]})
		cat.collapsed = false if cherche else bool(_replies.get(c[0], not (c[0] in ["ajouts", "armature"])))
		for i in trouves:
			var it := arbre.create_item(cat)
			if genre == "ajout":
				it.set_text(0, analyse.nom_element(i))
				it.set_text(1, Analyse.masse_courte(analyse.masse_ajout(i)) if analyse.masse_ajout(i) < 1.0 else "%s kg" % Analyse.nombre(analyse.masse_ajout(i), 0))
				it.set_tooltip_text(0, "%s (%s)" % [Analyse.resume_ajout(analyse.ajouts[i]), i])
				if flottantes.has(i):
					it.set_custom_color(0, Style.ROUGE)
			else:
				var p: Dictionary = analyse.piece(i)
				it.set_text(0, Analyse.nom_lisible(p))
				var m := float(p["masse_calculee"]["masse"])
				it.set_text(1, ("%s kg" % Analyse.nombre(m, 1)) if m > 0.0 else _etiquette_type(p))
				it.set_tooltip_text(0, "%s (%s)" % [Analyse.nom_lisible(p), i])
			it.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
			it.set_custom_color(1, Style.TEXTE_DOUX)
			it.set_metadata(0, {"genre": genre, "id": i})
	section.set_text(1, str(total))
	if total == 0:
		section.free()
	# 1 bis. étape 9 : l'électronique (la page des circuits, et chaque fil)
	var elec := _section(racine, "ÉLECTRONIQUE", "electronique")
	var n_elec := 0
	if not cherche or Analyse.correspond_texte("circuits électronique fils boutons", r):
		var ic := arbre.create_item(elec)
		ic.set_text(0, "Les circuits du vaisseau")
		ic.set_text(1, "%d fil%s" % [analyse.fils().size(), "s" if analyse.fils().size() > 1 else ""])
		ic.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		ic.set_custom_color(1, Style.TEXTE_DOUX)
		ic.set_metadata(0, {"genre": "analyse", "id": "circuits"})
		ic.set_tooltip_text(0, "Les boutons, leviers et voyants, et les fils qui les relient à ce qu'ils commandent.")
		n_elec += 1
	for f in plan.fils():
		if not f is Dictionary or not f.has("id"):
			continue
		var titre := "Fil : %s → %s" % [analyse.nom_bout(String(f.get("de", ""))), analyse.nom_bout(String(f.get("vers", "")))]
		if cherche and not Analyse.correspond_texte(titre + " fil", r):
			continue
		var it_f := arbre.create_item(elec)
		it_f.set_text(0, titre)
		var pf: Dictionary = analyse.piece("circuits/" + String(f["id"]))
		it_f.set_text(1, Analyse.masse_courte(float(pf["masse_calculee"]["masse"])) if not pf.is_empty() else "ignoré")
		it_f.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		it_f.set_custom_color(1, Style.TEXTE_DOUX)
		if pf.is_empty():
			it_f.set_custom_color(0, Style.ROUGE)
		it_f.set_metadata(0, {"genre": "fil", "id": String(f["id"])})
		n_elec += 1
	elec.set_text(1, str(n_elec))
	if n_elec == 0:
		elec.free()
	# 2. les modules du chasseur (on les enlève d'un bloc)
	var mods := _section(racine, "MODULES DU CHASSEUR", "modules")
	var n_mods := 0
	for cle in edition.modules():
		var nom: String = analyse.nom_module(cle)
		if cherche and not Analyse.correspond_texte(nom + " module", r):
			continue
		var it := arbre.create_item(mods)
		it.set_text(0, nom)
		it.set_text(1, "%s kg" % Analyse.nombre(float(analyse._masse_de(analyse.pieces_module(cle))[0]), 0))
		it.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		it.set_custom_color(1, Style.TEXTE_DOUX)
		it.set_metadata(0, {"genre": "module", "id": cle})
		if flottantes.has(analyse.pieces_module(cle)[0] if not analyse.pieces_module(cle).is_empty() else ""):
			it.set_custom_color(0, Style.ROUGE)
		n_mods += 1
	mods.set_text(1, str(n_mods))
	if n_mods == 0:
		mods.free()
	# 3. les types de pièces du catalogue
	var types := _section(racine, "TYPES DE PIÈCES", "types")
	var n_types := 0
	for t in Catalogue.TYPES:
		var nom := Analyse._majuscule(String(Catalogue.TYPES[t]["nom"]))
		if cherche and not Analyse.correspond_texte(nom + " " + t + " " + String(Catalogue.TYPES[t]["description"]), r):
			continue
		var it := arbre.create_item(types)
		it.set_text(0, nom)
		it.set_metadata(0, {"genre": "type", "id": t})
		it.set_tooltip_text(0, String(Catalogue.TYPES[t]["description"]))
		n_types += 1
	if n_types == 0:
		types.free()
	# 4. les matières
	var mats := _section(racine, "MATIÈRES", "matieres")
	var n_mats := 0
	var par_matiere: Dictionary = plan.proprietes_masse()["masse_par_matiere"]
	for m in Catalogue.MATIERES:
		var d: Dictionary = Catalogue.MATIERES[m]
		if cherche and not Analyse.correspond_texte(String(d["nom"]) + " " + m + " " + String(d["usage"]), r):
			continue
		var it := arbre.create_item(mats)
		it.set_text(0, Analyse._majuscule(String(d["nom"])))
		it.set_text(1, "%s kg" % Analyse.nombre(float(par_matiere.get(m, 0.0)), 0))
		it.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		it.set_custom_color(1, Style.TEXTE_DOUX)
		it.set_metadata(0, {"genre": "matiere", "id": m})
		n_mats += 1
	if n_mats == 0:
		mats.free()
	_remplissage = false
	_selectionner_dans_liste()


## Les pièces à poser, en IMAGES, rangées par catégorie (avec la recherche). Un clic : nom et stats dans la
## carte dessous ; double-clic (ou « Poser ») : la poser sur le vaisseau.
func _remplir_grille(r: String, cherche: bool) -> void:
	if grille_pieces == null:
		return
	for c in grille_pieces.get_children():
		grille_pieces.remove_child(c)
		c.queue_free()
	_boutons_pieces.clear()
	var entrees := []   # [catégorie, nom, genre, index]
	for k in Armature.PROPOSITIONS.size():
		var pa: Array = Armature.PROPOSITIONS[k]
		var desc := String(Armature.MODELES[pa[2]]["description"])
		if cherche and not Analyse.correspond_texte("%s %s %s %s armature" % [pa[0], pa[1], Armature.nom_modele(pa[2]), desc], r):
			continue
		entrees.append([String(pa[0]), String(pa[1]), "modele_armature", k])
	for k in Pieces.PROPOSITIONS.size():
		var pr: Array = Pieces.PROPOSITIONS[k]
		var description := String(Pieces.MODELES[pr[2]]["description"])
		if cherche and not Analyse.correspond_texte("%s %s %s %s" % [pr[0], pr[1], Pieces.nom(pr[2]), description], r):
			continue
		entrees.append([String(pr[0]), String(pr[1]), "modele", k])
	if entrees.is_empty():
		grille_pieces.add_child(Style.label("Aucune pièce à poser ne correspond.", 12, Style.TEXTE_DOUX))
	var flux: HFlowContainer = null
	var cat_courante := ""
	for e in entrees:
		if e[0] != cat_courante:
			cat_courante = e[0]
			grille_pieces.add_child(Style.label(Analyse._majuscule(cat_courante), 12, Style.TEXTE_DOUX))
			flux = HFlowContainer.new()
			flux.add_theme_constant_override("h_separation", 4)
			flux.add_theme_constant_override("v_separation", 4)
			grille_pieces.add_child(flux)
		flux.add_child(_bouton_piece(String(e[1]), String(e[2]), int(e[3])))
	if not choix_catalogue.is_empty():
		var cc := Vignettes.cle(String(choix_catalogue["genre"]), int(choix_catalogue["id"]))
		if _boutons_pieces.has(cc):
			_boutons_pieces[cc][0].set_pressed_no_signal(true)


func _bouton_piece(nom: String, genre: String, index: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(70, 70)
	b.toggle_mode = true
	b.button_group = _groupe_pieces
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = nom
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_stylebox_override("normal", Style.boite(Vignettes.FOND, Style.BORD, 6, 3.0))
	b.add_theme_stylebox_override("hover", Style.boite(Vignettes.FOND.lightened(0.08), Style.ACCENT.darkened(0.2), 6, 3.0))
	b.add_theme_stylebox_override("pressed", Style.boite(Vignettes.FOND.lightened(0.05), Style.SELECTION, 6, 3.0, 2))
	b.add_theme_stylebox_override("hover_pressed", Style.boite(Vignettes.FOND.lightened(0.08), Style.SELECTION, 6, 3.0, 2))
	var tex: Texture2D = vignettes.texture(genre, index) if vignettes != null else null
	if tex != null:
		b.icon = tex
	else:
		_texte_attente(b, nom)
	var cle := Vignettes.cle(genre, index)
	_boutons_pieces[cle] = [b, genre, index]
	b.pressed.connect(func():
		if b.button_pressed:
			choisir_dans_catalogue(genre, index)
		else:
			fermer_carte_catalogue())   # 2e clic sur la même image : la carte se referme
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.double_click and ev.pressed:
			choisir_dans_catalogue(genre, index)
			_poser_choix_catalogue())
	return b


## En attendant l'image (ou sans écran) : le début du nom, en petit.
func _texte_attente(b: Button, nom: String) -> void:
	b.text = nom.get_slice(" (", 0)
	b.add_theme_font_size_override("font_size", 10)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = true


func _vignette_prete(cle: String, tex: Texture2D) -> void:
	if _boutons_cockpit.has(cle) and is_instance_valid(_boutons_cockpit[cle]):
		(_boutons_cockpit[cle] as Button).text = ""
		(_boutons_cockpit[cle] as Button).icon = tex
	if _boutons_pieces.has(cle):
		var b: Button = _boutons_pieces[cle][0]
		if is_instance_valid(b):
			b.text = ""
			b.icon = tex
	if not choix_catalogue.is_empty() and Vignettes.cle(String(choix_catalogue["genre"]), int(choix_catalogue["id"])) == cle and carte_image != null:
		carte_image.texture = tex


## Clic sur une image du catalogue : montre son nom et ses stats.
func choisir_dans_catalogue(genre: String, index: int) -> void:
	choix_catalogue = {"genre": genre, "id": index}
	var c := carte_catalogue(genre, index)
	if carte_piece == null:
		return
	carte_nom.text = c["nom"]
	carte_stats.text = "\n".join(c["stats"])
	carte_description.text = c["description"]
	carte_poser.text = c["bouton"]
	carte_image.texture = vignettes.texture(genre, index) if vignettes != null else null
	carte_image.visible = carte_image.texture != null
	carte_piece.visible = true
	var cle := Vignettes.cle(genre, index)
	if _boutons_pieces.has(cle) and not _boutons_pieces[cle][0].button_pressed:
		_boutons_pieces[cle][0].set_pressed_no_signal(true)


## Nom, stats (une par ligne) et description d'une pièce du catalogue.
static func carte_catalogue(genre: String, index: int) -> Dictionary:
	if genre == "modele_armature":
		var pa: Array = Armature.PROPOSITIONS[index]
		var lignes := Array(Armature.texte_reglages(String(pa[2]), pa[3]).split("\n", false))
		return {"nom": String(pa[1]), "stats": lignes, "description": String(Armature.MODELES[pa[2]]["description"]),
			"bouton": "Remplir les zones du vaisseau" if pa[2] == Armature.PANNEAU else "Tracer des poutres"}
	var pr: Array = Pieces.PROPOSITIONS[index]
	var stats := Array(Pieces.resume(String(pr[2]), pr[3]).split(" · ", false))
	if Capteurs.est_capteur(String(pr[2])) and stats.size() > 1:
		stats[0] = "mesure en " + String(stats[0])   # un capteur : « m » seul ne dit rien
	return {"nom": String(pr[1]), "stats": stats, "description": String(Pieces.MODELES[pr[2]]["description"]),
		"bouton": "Poser sur le vaisseau"}


func fermer_carte_catalogue() -> void:
	choix_catalogue = {}
	if carte_piece != null:
		carte_piece.visible = false
	for cle in _boutons_pieces:
		_boutons_pieces[cle][0].set_pressed_no_signal(false)


func _poser_choix_catalogue() -> void:
	if choix_catalogue.is_empty():
		return
	var k := int(choix_catalogue["id"])
	if String(choix_catalogue["genre"]) == "modele":
		var pr: Array = Pieces.PROPOSITIONS[k]
		commencer_pose(String(pr[2]), pr[3])
	else:
		var pa: Array = Armature.PROPOSITIONS[k]
		commencer_trace("remplir" if pa[2] == Armature.PANNEAU else "poutre", pa[3])


func _section(racine: TreeItem, titre: String, cle: String) -> TreeItem:
	var s := arbre.create_item(racine)
	s.set_text(0, titre)
	s.set_custom_color(0, Style.ACCENT)
	s.set_custom_font_size(0, 12)
	s.set_selectable(0, false)
	s.set_selectable(1, false)
	s.set_metadata(0, {"genre": "section", "id": cle})
	s.collapsed = false if recherche != null and recherche.text.strip_edges() != "" else bool(_replies.get("section_" + cle, cle != "vaisseau" and cle != "poser"))
	return s


static func _etiquette_type(p: Dictionary) -> String:
	match String(p["type"]):
		"moteur", "propulseur":
			return "%s kN" % Analyse.nombre(float(p["poussee_n"]) / 1000.0)
		"surface_air":
			return "%s m²" % Analyse.nombre(float(p["surface_m2"]), 1)
		"roue":
			return "roue"
	return ""


func _choix_dans_liste() -> void:
	if _remplissage:
		return
	var it := arbre.get_selected()
	if it == null:
		return
	var m = it.get_metadata(0)
	if not m is Dictionary or String(m["genre"]) == "section":
		return
	if String(m["genre"]) == "modele":
		var pr: Array = Pieces.PROPOSITIONS[int(m["id"])]
		commencer_pose(String(pr[2]), pr[3])
		return
	if String(m["genre"]) == "modele_armature":
		var pa: Array = Armature.PROPOSITIONS[int(m["id"])]
		commencer_trace("remplir" if pa[2] == Armature.PANNEAU else "poutre", pa[3])
		return
	if Input.is_key_pressed(KEY_CTRL) and String(m["genre"]) in ["piece", "ajout", "module"]:
		basculer_dans_selection(String(m["genre"]), String(m["id"]))
		return
	if selection.get("genre", "") == m["genre"] and selection.get("id", "") == m["id"]:
		return
	choisir(String(m["genre"]), String(m["id"]))


func _repli(it: TreeItem) -> void:
	if _remplissage or (recherche != null and recherche.text.strip_edges() != ""):
		return
	var m = it.get_metadata(0)
	if m is Dictionary:
		var cle := String(m["id"]) if m["genre"] == "categorie" else "section_" + String(m["id"])
		_replies[cle] = it.collapsed


## Met en surbrillance, dans la liste, ce qui est choisi (et déplie sa catégorie).
func _selectionner_dans_liste() -> void:
	if arbre == null or selection.is_empty():
		return
	var it := _trouver_item(arbre.get_root())
	if it == null:
		return
	_remplissage = true
	var parent := it.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	it.select(0)
	arbre.scroll_to_item(it)
	_remplissage = false


func _trouver_item(it: TreeItem) -> TreeItem:
	if it == null:
		return null
	var m = it.get_metadata(0)
	if m is Dictionary and m.get("genre", "") == selection.get("genre", "") and m.get("id", "") == selection.get("id", ""):
		return it
	var enfant := it.get_first_child()
	while enfant != null:
		var t := _trouver_item(enfant)
		if t != null:
			return t
		enfant = enfant.get_next()
	return null


# =====================================================================
# CAMÉRA : menu de vitesse
# =====================================================================
func _ouvrir_menu_camera(bouton: Button) -> void:
	var pp := PopupPanel.new()
	pp.theme = ui.theme
	pp.transparent_bg = false
	pp.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Style.BORD, 6, 12.0))
	var cadre := PanelContainer.new()
	cadre.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 1.0), Color(0, 0, 0, 0), 0, 4.0, 0))
	pp.add_child(cadre)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(300, 0)
	cadre.add_child(v)
	v.add_child(Style.label("VITESSE DE LA CAMÉRA", 12, Style.TEXTE_DOUX))
	var h := HBoxContainer.new()
	v.add_child(h)
	curseur_vitesse = HSlider.new()
	curseur_vitesse.min_value = -2.0    # ×0,25
	curseur_vitesse.max_value = 2.0     # ×4
	curseur_vitesse.step = 0.05
	curseur_vitesse.value = log(camera.vitesse) / log(2.0)
	curseur_vitesse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curseur_vitesse.custom_minimum_size = Vector2(190, 24)
	h.add_child(curseur_vitesse)
	texte_vitesse = Style.label("", 14)
	texte_vitesse.custom_minimum_size = Vector2(60, 0)
	h.add_child(texte_vitesse)
	curseur_vitesse.value_changed.connect(func(x): regler_vitesse(pow(2.0, x)))
	var defaut := Style.bouton("Vitesse normale (×1)", 13)
	defaut.pressed.connect(func(): curseur_vitesse.value = 0.0)
	v.add_child(defaut)
	var proj := _case("Vue en plan (sans perspective, pavé 5)", camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
		func(_on): camera.basculer_projection())
	v.add_child(proj)
	# étape 9 : la caméra « drone », qui vole partout (jusque dans le cockpit, pour poser les boutons)
	v.add_child(Style.label("DRONE (VOLER DANS LE VAISSEAU)", 12, Style.TEXTE_DOUX))
	var dr := _case("Caméra drone : Z Q S D pour voler, A / E pour descendre / monter", camera.drone, func(on): passer_drone(on))
	v.add_child(dr)
	var place := Style.bouton("Place du pilote (regarder le tableau de bord)", 13)
	place.pressed.connect(func(): place_du_pilote(); pp.hide())
	v.add_child(place)
	regler_vitesse(camera.vitesse)
	ui.add_child(pp)
	pp.popup_hide.connect(pp.queue_free)
	var r := bouton.get_global_rect()
	pp.popup(Rect2i(Vector2i(int(r.position.x + r.size.x - 320), int(r.position.y + r.size.y + 6)), Vector2i(320, 0)))


func regler_vitesse(x: float) -> void:
	camera.vitesse = clampf(x, 0.25, 4.0)
	if texte_vitesse != null and is_instance_valid(texte_vitesse):
		texte_vitesse.text = "× %s" % Analyse.nombre(camera.vitesse, 2)
	_sauver_reglages()


func _lire_reglages() -> void:
	var f := ConfigFile.new()
	if f.load(REGLAGES) != OK:
		return
	camera.vitesse = clampf(float(f.get_value("camera", "vitesse", 1.0)), 0.25, 4.0)
	case_cg.button_pressed = bool(f.get_value("vue", "centre_gravite", true))
	case_poussees.button_pressed = bool(f.get_value("vue", "poussees", false))
	case_neutre.button_pressed = bool(f.get_value("vue", "fond_neutre", false))
	case_parois.button_pressed = bool(f.get_value("vue", "parois", false))
	if case_matieres != null:
		case_matieres.button_pressed = bool(f.get_value("vue", "matieres", false)) and not case_parois.button_pressed
	if case_fils != null:
		case_fils.button_pressed = bool(f.get_value("vue", "fils", true))
	case_symetrie.button_pressed = bool(f.get_value("pose", "symetrie", true))


func _sauver_reglages() -> void:
	if camera == null or case_cg == null or case_poussees == null or case_neutre == null or case_symetrie == null:
		return
	var f := ConfigFile.new()
	f.set_value("camera", "vitesse", camera.vitesse)
	f.set_value("vue", "centre_gravite", case_cg.button_pressed)
	f.set_value("vue", "poussees", case_poussees.button_pressed)
	f.set_value("vue", "fond_neutre", case_neutre.button_pressed)
	if case_parois != null:
		f.set_value("vue", "parois", case_parois.button_pressed)
	if case_matieres != null:
		f.set_value("vue", "matieres", case_matieres.button_pressed)
	if case_fils != null:
		f.set_value("vue", "fils", case_fils.button_pressed)
	f.set_value("pose", "symetrie", case_symetrie.button_pressed)
	f.save(REGLAGES)


# =====================================================================
# LANCER
# =====================================================================
## Le contrôle avant le vol du vaisseau tel qu'il est (avec les pièces que l'atelier voit flotter).
func controle_vol():
	return ControleVol.new(plan, analyse if analyse != null and analyse.plan == plan else null, {"flottantes": flottantes.keys()})


## Lance le jeu ; le vaisseau est enregistré avant. Le contrôle avant le vol passe d'abord : ce qui casserait
## le jeu (plan avec des erreurs, pièce qui flotte, vaisseau trop lourd pour le PC) est refusé ; un
## avertissement ouvre la fenêtre du contrôle, avec « Lancer quand même » (forcer = vrai).
func lancer_jeu(forcer := false) -> bool:
	if chargement.visible:
		return false
	fermer_fenetre_controle()
	if not plan.valide():
		montrer_avis("Impossible de lancer : le plan du vaisseau a des erreurs (voir la fiche).")
		return false
	if _verifier_dans >= 0:
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
	controle = controle_vol()
	if nb_flottantes > 0:
		montrer_avis("Impossible de lancer : %d pièce%s ne touche%s rien (en rouge). Pose-les contre le vaisseau (G), ou enlève-les (Suppr)." % [
			nb_flottantes, "s" if nb_flottantes > 1 else "", "nt" if nb_flottantes > 1 else ""], 8.0)
		ouvrir_fenetre_controle()
		return false
	if controle.bloque() or (controle.avertit() and not forcer):
		ouvrir_fenetre_controle()
		return false
	finir_pose()
	if not salle.is_empty():
		sortir_salle()
	if edition.modifie and not enregistrer():
		return false
	chargement.visible = true
	# deux images pour que l'écran « Chargement » s'affiche avant que le jeu ne se construise
	await get_tree().process_frame
	await get_tree().process_frame
	Partie.lancer_jeu(get_tree(), Partie.DEPART_HANGAR)
	return true


## La fenêtre « Contrôle avant le vol », au milieu de l'écran : ce qui bloque (en rouge) ou avertit (en
## orange), expliqué ; « Lancer quand même » seulement s'il n'y a pas de blocage.
func ouvrir_fenetre_controle() -> void:
	fermer_fenetre_controle()
	if controle == null:
		controle = controle_vol()
	var boutons := [["Voir le détail", func():
			fermer_fenetre_controle()
			ouvrir_detail("controle"), false],
		["Revenir à l'atelier", fermer_fenetre_controle, false]]
	if not controle.bloque():
		boutons.append(["▶  Lancer quand même", func(): lancer_jeu(true), true])
	fenetre_controle = controle.fenetre(boutons, "Tout le contrôle : tuile « AVANT LE VOL » du tableau.")
	ui.add_child(fenetre_controle)


func fermer_fenetre_controle() -> void:
	if fenetre_controle != null and is_instance_valid(fenetre_controle):
		fenetre_controle.queue_free()
	fenetre_controle = null


# =====================================================================
# ÉTAPE 9 : L'ÉLECTRONIQUE (boutons, leviers, voyants, fils)
# =====================================================================
const COULEUR_FIL := Color(1.0, 0.85, 0.2)
const COULEUR_FIL_CHOISI := Color(1.0, 0.45, 0.1)
const RAYON_FIL := 0.006               # m : le tube du fil choisi (vu de loin ; le vrai fait 1 à 3 mm)
const DessinFils = preload("res://scripts/atelier/dessin_fils.gd")
const PIXELS_CIBLE := 28.0             # un clic à moins de 28 pixels d'un point bleu le choisit

## Point d'une pièce du plan (point de poussée, contact) là où on la voit : la pièce mobile qui la porte
## est dans sa pose du hangar (ailes repliées…). Repère du plan.
func _point_affiche(p: Dictionary) -> Vector3:
	return vaisseau_pose.transformation_articulation(String(p.get("articulation", ""))) * Catalogue.vecteur(p["point"])


## Ce qu'un fil peut relier : {id de l'élément → point (repère du plan)} (tous les appareils électriques).
func cibles_possibles() -> Dictionary:
	var d := {}
	for p in plan.pieces:
		if Plan.TYPES_ELECTRIQUES.has(String(p.get("type", ""))):
			var id := String(p.get("ajout", p["id"]))
			if not d.has(id):
				d[id] = _point_affiche(p)
	return d


## Les fils : leurs vrais tubes sont dans le dessin du vaisseau ; ici, un trait fin qui suit chacun, vu à travers la
## coque (orange : ceux de ce qui est choisi), et les points de passage du fil choisi.
func _refaire_fils() -> void:
	if _fils_visuel == null or analyse == null:
		return
	for c in _fils_visuel.get_children():
		_fils_visuel.remove_child(c)
		c.queue_free()
	if case_fils != null:
		_fils_visuel.visible = case_fils.button_pressed
	var choisi := String(selection.get("id", ""))
	var genre := String(selection.get("genre", ""))
	for f in plan.fils_lus:
		var orange := (genre == "fil" and choisi == String(f["id"])) or (genre == "ajout" and (choisi == String(f["de"]) or choisi == String(f["vers"]))) \
			or (not chemin_fil.is_empty() and String(chemin_fil["id"]) == String(f["id"]))
		var c: Color = COULEUR_FIL_CHOISI if orange else (Plan.COULEURS_FIL.get(String(f["couleur"]), COULEUR_FIL) as Color)
		if not orange:
			c.a = 0.45
		_fils_visuel.add_child(DessinFils.trait_a_travers(f["trajet"], c))
		if orange:
			# le tube, assez gros pour être vu de loin
			var nf := DessinFils.noeud([f], RAYON_FIL)
			for mi in nf.get_children():
				(mi as MeshInstance3D).material_override = _matiere_fil_choisi()
			_fils_visuel.add_child(nf)
		if genre == "fil" and choisi == String(f["id"]) or (not chemin_fil.is_empty() and String(chemin_fil["id"]) == String(f["id"])):
			var pts: PackedVector3Array = f["points"]
			for k in range(1, pts.size() - 1):
				if bool(f["auto"]):
					break
				var b := _boule_cg(0.018, Color(1.0, 0.9, 0.3))
				b.position = pts[k]
				_fils_visuel.add_child(b)


func _matiere_fil_choisi() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = COULEUR_FIL_CHOISI
	m.no_depth_test = true
	m.render_priority = 2
	return m


static func _trait(a: Vector3, b: Vector3, couleur: Color, rayon: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var l := maxf(a.distance_to(b), 0.001)
	var cyl := CylinderMesh.new()
	cyl.top_radius = rayon
	cyl.bottom_radius = rayon
	cyl.height = l
	cyl.radial_segments = 6
	cyl.rings = 1
	mi.mesh = cyl
	var d := (b - a) / l
	var autre := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := autre.cross(d).normalized()
	mi.transform = Transform3D(Basis(x, d, x.cross(d)), (a + b) * 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	m.no_depth_test = true
	m.render_priority = 2
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## La touche d'un réglage, telle qu'on l'écrit dans la fiche.
func _texte_touche(id: String, cle: String, code: String) -> String:
	if capture_touche.get("id", "") == id and capture_touche.get("cle", "") == cle:
		return "Appuie sur une touche…  (Échap : annuler)"
	return "%s   ·   changer" % (Analyse.nom_touche_court(code) if code != "" else "aucune")


func commencer_capture(id: String, cle: String) -> void:
	capture_touche = {"id": id, "cle": cle}
	montrer_avis("Appuie sur la touche voulue pour « %s » (Échap : annuler, Suppr : aucune touche, on clique alors sur le bouton depuis le cockpit)." % analyse.nom_element(id), 10.0)
	choisir("ajout", id, true)


## La touche appuyée devient celle du bouton, si elle est libre (sinon on dit pourquoi).
func capturer_touche(k: InputEventKey) -> void:
	var id := String(capture_touche["id"])
	var cle := String(capture_touche["cle"])
	capture_touche = {}
	if k.keycode == KEY_ESCAPE:
		montrer_avis("Touche inchangée.")
		choisir("ajout", id, true)
		return
	var code := ""
	if k.keycode != KEY_DELETE and k.keycode != KEY_BACKSPACE:
		# lettres et chiffres : ce qui est écrit dessus (comme le pilotage) ; les autres : leur place
		code = ("p:%d" % k.physical_keycode) if k.physical_keycode >= KEY_SPECIAL else Commandes.code_depuis_evenement(k)
		var refus: String = edition.touche_permise(code, id, cle)
		if refus != "":
			montrer_avis("Touche %s refusée : %s. Choisis-en une autre (le pavé numérique est libre)." % [Analyse.nom_touche_court(code), refus], 8.0)
			choisir("ajout", id, true)
			return
	edition.regler(id, cle, code)
	montrer_avis("Touche de « %s » : %s." % [analyse.nom_element(id), Analyse.nom_touche_court(code) if code != "" else "aucune (clic dessus depuis le cockpit)"])


## La partie « fils » de la fiche d'un appareil électrique (bouton, levier, voyant, batterie, capteur, ordinateur).
func _outils_circuit(id: String, modele_piece: String) -> void:
	fiche_outils.add_child(Style.label("FILS", 11, Style.TEXTE_DOUX))
	var c = analyse.v.circuits
	var touche: Array = c.fils_de_l_element(id) if c != null else []
	if touche.is_empty():
		var l := Style.label("Aucun fil : « Tirer un fil » puis clique sur ce qu'il faut relier (la batterie lui donne du courant ; sa sortie va vers un propulseur ou un voyant).", 13, Style.TEXTE_DOUX)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fiche_outils.add_child(l)
	for f in touche:
		_ligne_fil(f, analyse._bouts_txt(f))
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 4)
	fiche_outils.add_child(boutons)
	_bouton_fiche("Tirer un fil (clic sur l'autre bout)", func(): commencer_fil(id), boutons)
	# relier sans viser : la liste de tout ce qu'on peut relier (les propulseurs du chasseur n'ont pas de dessin)
	var menu := MenuButton.new()
	menu.text = "Relier à ▾"
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	menu.add_theme_font_size_override("font_size", 13)
	var pm := menu.get_popup()
	var cibles := []
	for cid in cibles_possibles():
		if edition.fil_possible(id, cid) == "":
			cibles.append([analyse.nom_bout(cid), cid])
	cibles.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	for k in cibles.size():
		pm.add_item(String(cibles[k][0]), k)
	pm.id_pressed.connect(func(k): relier_a(id, String(cibles[k][1])))
	menu.disabled = cibles.is_empty()
	boutons.add_child(menu)
	if modele_piece in ["bouton", "levier"] and not touche.is_empty():
		var essai := Style.bouton("■  Arrêter l'essai" if essai_circuit == id else "▶  Essayer (ce qu'il fait à fond)", 13)
		essai.pressed.connect(func(): essayer_circuit("" if essai_circuit == id else id))
		fiche_outils.add_child(essai)


## Une ligne de fil dans la fiche : ses deux bouts, le courant qui y passe, et l'enlever.
func _ligne_fil(f: Dictionary, texte: String) -> void:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 4)
	var b := Style.bouton(texte, 13)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.custom_minimum_size = Vector2(110, 0)
	b.tooltip_text = texte + " : clic pour le choisir (trajet, section, fusible)"
	var fid := String(f["id"])
	b.pressed.connect(func(): choisir("fil", fid))
	ligne.add_child(b)
	var l := Style.label("données" if f["genre"] == "donnees" else "%s A" % Analyse.nombre(absf(float(f["courant"])), 2), 12, Style.TEXTE_DOUX)
	ligne.add_child(l)
	var x := Style.bouton("✕", 13)
	x.tooltip_text = "Enlever ce fil"
	x.pressed.connect(func(): edition.delier([fid]))
	ligne.add_child(x)
	fiche_outils.add_child(ligne)


## La fiche d'un fil : son chemin, sa section, son fusible, sa couleur, et l'enlever.
func _outils_fil(id: String) -> void:
	var f: Dictionary = analyse.fil(id)
	if not f.is_empty():
		fiche_outils.add_child(Style.label("SON CHEMIN", 11, Style.TEXTE_DOUX))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		fiche_outils.add_child(h)
		if chemin_fil.is_empty() or String(chemin_fil["id"]) != id:
			_bouton_fiche("Tracer son chemin (clic sur les parois)", func(): commencer_chemin(id), h)
		else:
			_bouton_fiche("■  Fini (Échap)", finir_chemin, h)
		if not bool(f["auto"]):
			_bouton_fiche("Le remettre dans le faisceau", func(): edition.enlever_point_fil(id, true), h)
		fiche_outils.add_child(Style.label("RÉGLAGES DU FIL", 11, Style.TEXTE_DOUX))
		var g := GridContainer.new()
		g.columns = 2
		fiche_outils.add_child(g)
		g.add_child(Style.label("Section", 13))
		var os := OptionButton.new()
		os.focus_mode = Control.FOCUS_NONE
		for k in Plan.SECTIONS.size():
			os.add_item("%s mm²" % Analyse.nombre(float(Plan.SECTIONS[k]), 2), k)
		os.selected = maxi(Plan.SECTIONS.find(float(f["section_mm2"])), 0)
		os.item_selected.connect(func(k): edition.regler_fil(id, "section_mm2", float(Plan.SECTIONS[k])))
		g.add_child(os)
		if f["genre"] == "courant":
			g.add_child(Style.label("Fusible", 13))
			var sf := SpinBox.new()
			sf.min_value = 0.0
			sf.max_value = 50.0
			sf.step = 0.5
			sf.value = float(f["fusible_a"])
			sf.suffix = "A"
			sf.tooltip_text = "0 : pas de fusible. Il grille quand le courant le dépasse trop longtemps (et protège le fil)."
			sf.value_changed.connect(func(x): edition.regler_fil(id, "fusible_a", x))
			g.add_child(sf)
			for bout in [["borne_de", "de", "Borne de départ"], ["borne_vers", "vers", "Borne d'arrivée"]]:
				var t: String = plan.type_electrique(String(f[bout[1]]))
				var bornes: Array = Plan.BORNES.get(t, [])
				if bornes.size() <= 1:
					continue
				g.add_child(Style.label(String(bout[2]), 13))
				var ob := OptionButton.new()
				ob.focus_mode = Control.FOCUS_NONE
				for k in bornes.size():
					ob.add_item(String(Analyse.NOMS_BORNES.get(String(bornes[k]), bornes[k])), k)
				ob.selected = maxi(bornes.find(String(f[bout[0]])), 0)
				var cle := String(bout[0])
				ob.item_selected.connect(func(k): edition.regler_fil(id, cle, String(bornes[k])))
				g.add_child(ob)
		g.add_child(Style.label("Couleur de la gaine", 13))
		var oc := OptionButton.new()
		oc.focus_mode = Control.FOCUS_NONE
		var couleurs: Array = Plan.COULEURS_FIL.keys()
		for k in couleurs.size():
			oc.add_item(String(couleurs[k]), k)
		oc.selected = maxi(couleurs.find(String(f["couleur"])), 0)
		oc.item_selected.connect(func(k): edition.regler_fil(id, "couleur", String(couleurs[k])))
		g.add_child(oc)
		var b := _bouton_fiche("Choisir le départ (%s)" % analyse.nom_bout(String(f["de"])), func(): choisir("ajout" if analyse.ajouts.has(String(f["de"])) else "piece", String(f["de"])))
		b.clip_text = true
	_bouton_fiche("Enlever ce fil   (Suppr)", supprimer_selection)


## L'outil « Tracer son chemin » d'un fil : chaque clic sur une paroi (ou dans le vide, à la profondeur du point
## d'avant) ajoute un point de passage ; Retour arrière enlève le dernier ; Échap ou clic droit : fini.
func commencer_chemin(id: String) -> void:
	finir_pose()
	finir_trace()
	finir_fil()
	chemin_fil = {"id": id}
	aide.text = AIDE_CHEMIN
	choisir("fil", id, true)
	montrer_avis("Tracer le chemin du fil : clique sur les parois du vaisseau (ou à l'intérieur) pour le faire passer par là. Retour arrière : enlever le dernier point. Échap : fini.", 10.0)


func finir_chemin() -> void:
	if chemin_fil.is_empty():
		return
	var id := String(chemin_fil["id"])
	chemin_fil = {}
	if aide != null:
		aide.text = AIDE_DRONE if camera != null and camera.drone else AIDE
	if analyse.fils().any(func(f): return f["id"] == id):
		choisir("fil", id, true)


## Le point de passage sous la souris (repère du plan) : sur une paroi, décollé de la moitié du fil ; sinon dans le
## vide, à la profondeur du dernier point.
func point_de_chemin(pos: Vector2) -> Variant:
	var f: Dictionary = analyse.fil(String(chemin_fil.get("id", "")))
	if f.is_empty():
		return null
	var inv := corps.global_transform.affine_inverse()
	var r := _rayon(pos)
	if not r.is_empty():
		var n: Vector3 = (inv.basis * (r["normal"] as Vector3)).normalized()
		return inv * (r["position"] as Vector3) + n * (float(f["diametre"]) * 0.5 + 0.002)
	var pts: PackedVector3Array = f["points"]
	var dernier: Vector3 = corps.global_transform * pts[pts.size() - 2]
	var o := camera.project_ray_origin(pos)
	var d := camera.project_ray_normal(pos)
	return inv * (o + d * maxf((dernier - o).dot(d), 0.3))


func cliquer_chemin(pos: Vector2) -> void:
	var p = point_de_chemin(pos)
	if p == null:
		finir_chemin()
		return
	edition.ajouter_point_fil(String(chemin_fil["id"]), p)


func relier_a(de: String, vers: String) -> void:
	var refus: String = edition.fil_possible(de, vers)
	if refus != "":
		montrer_avis("Impossible : %s." % refus)
		return
	var ids: Array = edition.relier(de, vers, symetrie)
	montrer_avis("%s relié à %s%s (Ctrl + Z pour annuler)." % [analyse.nom_bout(de), analyse.nom_bout(vers),
		" et à sa jumelle" if ids.size() > 1 else ""])


## L'outil « Tirer un fil » : il part de ce bouton ; chaque clic sur un point bleu tire un fil.
func commencer_fil(de: String) -> void:
	finir_pose()
	finir_trace()
	fil_en_cours = {"de": de, "survol": ""}
	aide.text = AIDE_FIL
	_maj_cibles()
	montrer_avis("Tirer un fil depuis « %s » : clique sur un point bleu (ce qu'il faut relier). Échap pour arrêter." % analyse.nom_bout(de), 8.0)


func finir_fil() -> void:
	fil_en_cours = {}
	if aide != null:
		aide.text = AIDE_DRONE if camera != null and camera.drone else AIDE
	if _cibles_visuel != null:
		for c in _cibles_visuel.get_children():
			_cibles_visuel.remove_child(c)
			c.queue_free()


## Les points bleus : tout ce qu'on peut encore relier à ce bouton (gris : déjà relié).
func _maj_cibles() -> void:
	for c in _cibles_visuel.get_children():
		_cibles_visuel.remove_child(c)
		c.queue_free()
	if fil_en_cours.is_empty():
		return
	var de := String(fil_en_cours["de"])
	var d := cibles_possibles()
	for cid in d:
		var libre: bool = edition.fil_possible(de, cid) == ""
		var b := _boule_cg(0.05 if libre else 0.035, Color(0.3, 0.7, 1.0) if libre else Color(0.45, 0.47, 0.5))
		b.position = d[cid]
		b.set_meta("cible", cid)
		_cibles_visuel.add_child(b)


## Ce qui est sous la souris pendant « Tirer un fil » : une pièce posée qui peut être reliée, ou le point
## bleu le plus proche (à moins de 28 pixels).
func cible_sous(pos: Vector2) -> String:
	var d := cibles_possibles()
	var id := piece_sous(pos)
	if d.has(id):
		return id
	var meilleur := ""
	var dmin := PIXELS_CIBLE
	for cid in d:
		var w: Vector3 = corps.global_transform * (d[cid] as Vector3)
		if camera.is_position_behind(w):
			continue
		var e := camera.unproject_position(w).distance_to(pos)
		if e < dmin:
			dmin = e
			meilleur = cid
	return meilleur


func cliquer_fil(pos: Vector2) -> void:
	var cible := cible_sous(pos)
	if cible == "":
		montrer_avis("Clique sur un point bleu (un appareil électrique), ou Échap pour arrêter.")
		return
	relier_a(String(fil_en_cours["de"]), cible)


## « Essayer » un bouton dans le hangar : les flèches de ce qu'il fait pousser (rouge), la force qui en
## résulte au centre de gravité (vert) et la rotation qu'elle donne (flèche courbe violette).
func essayer_circuit(id: String) -> void:
	essai_circuit = id
	_refaire_essai()
	if id != "":
		var e: Array = analyse.effet_composant(id)
		montrer_avis("À fond, %s %s." % [analyse.nom_element(id), Analyse.effet_txt(e[0], e[1])], 10.0)
		choisir("ajout", id, true)
	elif String(selection.get("genre", "")) == "ajout":
		choisir("ajout", String(selection["id"]), true)


func _refaire_essai() -> void:
	if _fleches_essai == null:
		return
	for c in _fleches_essai.get_children():
		_fleches_essai.remove_child(c)
		c.queue_free()
	if essai_circuit == "" or analyse.v.circuits == null:
		return
	var v = analyse.v
	for f in v.circuits.fils_de_l_element(essai_circuit):
		for cible in analyse._cibles_commande(f):
			for t in v.moteurs + v.rcs:
				if String(t["id"]) != cible:
					continue
				var xf: Transform3D = vaisseau_pose.transformation_articulation(String(t["articulation"]))
				var n: float = float(t["poussee_max"])
				_fleches_essai.add_child(fleche(xf * (t["pos_ref"] as Vector3), xf.basis * (t["dir_ref"] as Vector3), longueur_force(n),
					Color(1.0, 0.3, 0.25), 1.0, true))
	var e: Array = analyse.effet_composant(essai_circuit)
	var force: Vector3 = e[0]
	var couple: Vector3 = e[1]
	if force.length() > 0.5:
		_fleches_essai.add_child(fleche(v.centre_gravite, force.normalized(), longueur_force(force.length()), Color(0.3, 1.0, 0.45), 1.6))
	if couple.length() > 1.0:
		_fleches_essai.add_child(fleche_couple(v.centre_gravite, couple, Color(0.78, 0.45, 1.0)))


## La caméra drone (vole partout, jusque dans le cockpit).
func passer_drone(oui: bool) -> void:
	camera.passer_drone(oui)
	if aide != null and pose.is_empty() and trace.is_empty() and fil_en_cours.is_empty():
		aide.text = AIDE_DRONE if oui else AIDE
	set_process(true)


## La caméra à la place des yeux du pilote, en drone, tournée vers le tableau de bord.
func place_du_pilote() -> void:
	var oeil: Vector3 = corps.global_transform * ControleVol.OEIL_PILOTE
	var regard: Vector3 = corps.global_transform.basis * Vector3(0.0, -0.45, -1.0).normalized()
	camera.placer_regard(oeil, regard)
	if aide != null and pose.is_empty() and trace.is_empty() and fil_en_cours.is_empty():
		aide.text = AIDE_DRONE
	set_process(true)
