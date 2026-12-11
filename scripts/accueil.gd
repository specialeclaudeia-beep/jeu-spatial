extends Control
## Écran d'accueil (PROVISOIRE, réponse de Gwenaël Q1) : quatre boutons.
##   - Atelier : ouvre l'atelier avec le dernier vaisseau ;
##   - Jouer : lance le jeu tout de suite avec le dernier vaisseau, posé au sol devant le hangar ;
##   - Nouveau vaisseau (04/12/2026) : un nom et un départ (vide = seulement le cockpit, ou la copie d'un
##     vaisseau existant) ; il est enregistré tout de suite dans tes vaisseaux et s'ouvre dans l'atelier ;
##   - Charger un vaisseau : liste des plans de vaisseau (ceux du jeu, puis les tiens), ouvert dans l'atelier ;
##   - HELIOS-9 (étape F) : l'écran de programmation des ordinateurs du vaisseau, à part comme l'atelier. Le
##     vaisseau est au hangar : on écrit et on essaie (TEST) ; l'installation (UPLOAD) se fait en vol (F7).
## « Jouer » passe d'abord par le CONTRÔLE AVANT LE VOL (atelier, étape 5 : scripts/atelier/controle_vol.gd) :
## ce qui casserait le jeu est refusé (avec « Ouvrir l'atelier ») ; un avertissement propose « Jouer quand même ».
## Rien de lourd ici : ni planète, ni lumière, ni son. Le fond étoilé est dessiné en 2D.
## Lancé avec « -- --mesure » (mesure de vitesse), on passe directement au jeu, en orbite, comme avant.

const Partie = preload("res://scripts/partie.gd")
const Style = preload("res://scripts/atelier/style.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const ControleVol = preload("res://scripts/atelier/controle_vol.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const SauvegardeVol = preload("res://scripts/sauvegarde_vol.gd")
const EcranParametres = preload("res://scripts/ecran_parametres.gd")

var _etoiles := PackedVector3Array()   # x, y (0..1), éclat
var liste_plans: ItemList
var panneau_charger: PanelContainer
var chargement: Label
var _plans: Array = []
var texte_vaisseau: Label
var controle                           # dernier contrôle avant le vol (ControleVol)
var fenetre_controle: Control          # sa fenêtre, ouverte par « Jouer » (ou null)
var panneau_nouveau: PanelContainer    # fenêtre « Nouveau vaisseau »
var champ_nom_nouveau: LineEdit
var liste_bases: ItemList              # départ du nouveau vaisseau : vide, ou la copie d'un plan
var _bases: Array = []                 # chemins des départs ("" = vide)
var texte_nouveau: Label               # message d'erreur de la fenêtre
var dossier_vaisseaux := Edition.DOSSIER   # où le nouveau vaisseau est enregistré (les tests en prennent un autre)
var ouvrir_apres_creation := true      # les tests restent sur l'accueil
## La galaxie (fil « Créer la galaxie du jeu ») : bouton et fenêtre de choix.
var bouton_galaxie: Button
var panneau_galaxie: PanelContainer
var choix_modes := {}                  # mode → bouton
var champ_graine: SpinBox
var texte_galaxie: Label
var _mode_galaxie := Partie.GALAXIE_VOIE_LACTEE
## Reprendre le vol enregistré (06/12/2026, scripts/sauvegarde_vol.gd) : visible seulement s'il y en a un.
var bouton_reprendre: Button
var fichier_vol := SauvegardeVol.FICHIER   # (les tests en prennent un autre)
## Paramètres du jeu (11/12/2026, scripts/ecran_parametres.gd) : graphismes, calculs, systèmes du vaisseau.
var ecran_parametres: Control = null


func _ready() -> void:
	if "--mesure" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred(Partie.SCENE_JEU)
		return
	if "--mesure-helios9" in OS.get_cmdline_user_args():   # étape G de HELIOS-9 : mesures du moteur sur ce PC
		get_tree().change_scene_to_file.call_deferred(Partie.SCENE_MESURE_HELIOS9)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Style.theme()
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	for i in 420:
		_etoiles.append(Vector3(rng.randf(), rng.randf(), pow(rng.randf(), 3.0)))
	resized.connect(queue_redraw)
	_creer_interface()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.02, 0.035))
	# une bande de Voie lactée en diagonale, puis les étoiles
	for e in _etoiles:
		var p := Vector2(e.x * size.x, e.y * size.y)
		var c := Color(0.75 + 0.25 * e.z, 0.8 + 0.2 * e.z, 1.0, 0.25 + 0.75 * e.z)
		draw_circle(p, 0.6 + 1.4 * e.z, c)
	var h := size.y
	draw_rect(Rect2(0, h * 0.82, size.x, h * 0.18), Color(0.04, 0.05, 0.07, 0.8))
	draw_line(Vector2(0, h * 0.82), Vector2(size.x, h * 0.82), Color(Style.ACCENT, 0.35), 1.0)


func _creer_interface() -> void:
	var centre := VBoxContainer.new()
	centre.set_anchors_preset(Control.PRESET_CENTER)
	centre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	centre.grow_vertical = Control.GROW_DIRECTION_BOTH
	centre.custom_minimum_size = Vector2(420, 0)
	centre.add_theme_constant_override("separation", 14)
	add_child(centre)
	var titre := Style.label("JEU SPATIAL", 46, Color.WHITE)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	centre.add_child(titre)
	var sous := Style.label("physique réelle · lumière vraie · atelier de vaisseaux", 15, Style.TEXTE_DOUX)
	sous.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	centre.add_child(sous)
	centre.add_child(_espace(22))
	var atelier := _gros_bouton("ATELIER", "Construire et analyser le vaisseau, dans le hangar")
	atelier.pressed.connect(ouvrir_atelier)
	centre.add_child(atelier)
	var jouer := Style.bouton_principal("▶  JOUER", 22)
	jouer.custom_minimum_size = Vector2(420, 64)
	jouer.tooltip_text = "Le vaisseau part posé au sol, devant le hangar (Échap dans le jeu : menu, retour à l'atelier)"
	jouer.pressed.connect(jouer_maintenant)
	centre.add_child(jouer)
	bouton_reprendre = _gros_bouton("REPRENDRE LE VOL", "")
	bouton_reprendre.pressed.connect(reprendre_vol)
	centre.add_child(bouton_reprendre)
	maj_bouton_reprendre()
	var nouveau := _gros_bouton("NOUVEAU VAISSEAU", "Créer un vaisseau : vide (seulement le cockpit) ou copie d'un autre, puis le construire dans l'atelier")
	nouveau.pressed.connect(montrer_nouveau)
	centre.add_child(nouveau)
	var charger := _gros_bouton("CHARGER UN VAISSEAU", "Choisir un autre plan de vaisseau")
	charger.pressed.connect(montrer_plans)
	centre.add_child(charger)
	var helios := _gros_bouton("HELIOS-9 · PROGRAMMES", "Écrire et tester les programmes des ordinateurs du vaisseau (en vol : F7)")
	helios.pressed.connect(ouvrir_helios9)
	centre.add_child(helios)
	bouton_galaxie = _gros_bouton("GALAXIE", "La Voie lactée, une galaxie inventée à partir d'une graine, ou une nouvelle au hasard à chaque partie")
	bouton_galaxie.pressed.connect(montrer_galaxies)
	centre.add_child(bouton_galaxie)
	var params := _gros_bouton("PARAMÈTRES", "Graphismes (nuages, ombres…), calculs, et couper l'électricité, HELIOS-9 ou R-7 pour tes essais (en vol : Échap)")
	params.pressed.connect(ouvrir_parametres)
	centre.add_child(params)
	texte_vaisseau = Style.label("", 14, Style.TEXTE_DOUX)
	texte_vaisseau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	centre.add_child(texte_vaisseau)
	_maj_texte_vaisseau()
	var quitter := Style.bouton("Quitter", 14)
	quitter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quitter.pressed.connect(func(): get_tree().quit())
	centre.add_child(quitter)
	# fenêtre « Charger un vaisseau »
	panneau_charger = PanelContainer.new()
	panneau_charger.set_anchors_preset(Control.PRESET_CENTER)
	panneau_charger.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau_charger.grow_vertical = Control.GROW_DIRECTION_BOTH
	panneau_charger.custom_minimum_size = Vector2(560, 380)
	panneau_charger.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.4), 8, 16.0))
	panneau_charger.visible = false
	add_child(panneau_charger)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panneau_charger.add_child(v)
	v.add_child(Style.label("CHARGER UN VAISSEAU", 13, Style.TEXTE_DOUX))
	liste_plans = ItemList.new()
	liste_plans.size_flags_vertical = Control.SIZE_EXPAND_FILL
	liste_plans.add_theme_font_size_override("font_size", 15)
	liste_plans.item_activated.connect(func(i): ouvrir_plan(i))
	v.add_child(liste_plans)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	var annuler := Style.bouton("Annuler")
	annuler.pressed.connect(func(): panneau_charger.visible = false)
	h.add_child(annuler)
	var ouvrir := Style.bouton_principal("Ouvrir dans l'atelier", 15)
	ouvrir.pressed.connect(func():
		var s := liste_plans.get_selected_items()
		if s.size() > 0:
			ouvrir_plan(s[0]))
	h.add_child(ouvrir)
	_creer_fenetre_nouveau()
	_creer_panneau_galaxie()
	_maj_bouton_galaxie()
	# écran de chargement
	chargement = Style.label("Chargement…", 24, Color.WHITE)
	chargement.set_anchors_preset(Control.PRESET_FULL_RECT)
	chargement.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chargement.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chargement.add_theme_stylebox_override("normal", Style.boite(Color(0.015, 0.02, 0.035, 0.94), Color(0, 0, 0, 0), 0))
	chargement.visible = false
	add_child(chargement)


## La fenêtre « Nouveau vaisseau » : un nom, un départ, « Créer et ouvrir dans l'atelier ».
func _creer_fenetre_nouveau() -> void:
	panneau_nouveau = PanelContainer.new()
	panneau_nouveau.set_anchors_preset(Control.PRESET_CENTER)
	panneau_nouveau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau_nouveau.grow_vertical = Control.GROW_DIRECTION_BOTH
	panneau_nouveau.custom_minimum_size = Vector2(580, 420)
	panneau_nouveau.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.4), 8, 16.0))
	panneau_nouveau.visible = false
	add_child(panneau_nouveau)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panneau_nouveau.add_child(v)
	v.add_child(Style.label("NOUVEAU VAISSEAU", 13, Style.TEXTE_DOUX))
	v.add_child(Style.label("Nom", 14))
	champ_nom_nouveau = LineEdit.new()
	champ_nom_nouveau.add_theme_font_size_override("font_size", 16)
	champ_nom_nouveau.text_submitted.connect(func(_t): creer_nouveau())
	v.add_child(champ_nom_nouveau)
	v.add_child(Style.label("Partir de", 14))
	liste_bases = ItemList.new()
	liste_bases.size_flags_vertical = Control.SIZE_EXPAND_FILL
	liste_bases.add_theme_font_size_override("font_size", 15)
	liste_bases.item_activated.connect(func(_i): creer_nouveau())
	v.add_child(liste_bases)
	texte_nouveau = Style.label("", 13, Style.ROUGE)
	texte_nouveau.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte_nouveau.visible = false
	v.add_child(texte_nouveau)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	var annuler := Style.bouton("Annuler")
	annuler.pressed.connect(func(): panneau_nouveau.visible = false)
	h.add_child(annuler)
	var creer := Style.bouton_principal("Créer et ouvrir dans l'atelier", 15)
	creer.pressed.connect(creer_nouveau)
	h.add_child(creer)


func montrer_nouveau() -> void:
	fermer_fenetre_controle()
	panneau_charger.visible = false
	_bases = [""]
	liste_bases.clear()
	var i := liste_bases.add_item("Vide : seulement le cockpit (tu poses tout le reste)")
	liste_bases.set_item_tooltip(i, "Le cockpit du chasseur reste (le pilote est dedans). Moteurs, ailes, train, armature : dans le catalogue de l'atelier.")
	for p in Partie.plans_disponibles():
		i = liste_bases.add_item("Copie de : %s%s" % [p["nom"], "   (tes vaisseaux)" if String(p["chemin"]).begins_with("user://") else ""])
		liste_bases.set_item_tooltip(i, String(p["description"]))
		_bases.append(String(p["chemin"]))
	liste_bases.select(0)
	champ_nom_nouveau.text = _nom_libre("Nouveau vaisseau")
	texte_nouveau.visible = false
	panneau_nouveau.visible = true
	champ_nom_nouveau.grab_focus()
	champ_nom_nouveau.select_all()


## « Nouveau vaisseau », puis « Nouveau vaisseau 2 »… (un nom que tu n'as pas encore).
func _nom_libre(base: String) -> String:
	var pris := {}
	for p in Partie.plans_disponibles():
		pris[String(p["nom"])] = true
	var nom := base
	var k := 2
	while pris.has(nom):
		nom = "%s %d" % [base, k]
		k += 1
	return nom


## Crée le vaisseau (enregistré tout de suite), le choisit et ouvre l'atelier. Rend le fichier ("" : raté).
func creer_nouveau() -> String:
	if chargement.visible:
		return ""
	var s := liste_bases.get_selected_items()
	var base: String = _bases[s[0]] if s.size() > 0 else ""
	var r := Edition.creer_nouveau(champ_nom_nouveau.text, base, dossier_vaisseaux)
	if r.has("erreur"):
		texte_nouveau.text = "Impossible de créer le vaisseau : " + String(r["erreur"])
		texte_nouveau.visible = true
		return ""
	panneau_nouveau.visible = false
	Partie.choisir_plan(String(r["chemin"]))
	_maj_texte_vaisseau()
	if ouvrir_apres_creation:
		ouvrir_atelier()
	return String(r["chemin"])


func _creer_panneau_galaxie() -> void:
	panneau_galaxie = PanelContainer.new()
	panneau_galaxie.set_anchors_preset(Control.PRESET_CENTER)
	panneau_galaxie.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau_galaxie.grow_vertical = Control.GROW_DIRECTION_BOTH
	panneau_galaxie.custom_minimum_size = Vector2(600, 0)
	panneau_galaxie.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.4), 8, 16.0))
	panneau_galaxie.visible = false
	add_child(panneau_galaxie)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panneau_galaxie.add_child(v)
	v.add_child(Style.label("CHOISIR LA GALAXIE", 13, Style.TEXTE_DOUX))
	for m in [[Partie.GALAXIE_VOIE_LACTEE, "Voie lactée", "notre galaxie : le vrai Soleil, les vraies étoiles proches"],
			[Partie.GALAXIE_GRAINE, "Graine", "une galaxie inventée, toujours la même pour le même nombre"],
			[Partie.GALAXIE_HASARD, "Au hasard", "une nouvelle galaxie à chaque partie"]]:
		var b := Style.bouton("%s — %s" % [m[1], m[2]], 15)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var mode: String = m[0]
		b.pressed.connect(func(): choisir_mode_galaxie(mode))
		choix_modes[mode] = b
		v.add_child(b)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(Style.label("Graine :", 15))
	champ_graine = SpinBox.new()
	champ_graine.min_value = 1
	champ_graine.max_value = 2147483646
	champ_graine.step = 1
	champ_graine.rounded = true
	champ_graine.custom_minimum_size = Vector2(200, 0)
	champ_graine.value_changed.connect(func(_x): _maj_resume_galaxie())
	h.add_child(champ_graine)
	var des := Style.bouton("🎲 Tirer une graine", 14)
	des.pressed.connect(func():
		champ_graine.value = Galaxie.graine_au_hasard()
		choisir_mode_galaxie(Partie.GALAXIE_GRAINE))
	h.add_child(des)
	v.add_child(h)
	texte_galaxie = Style.label("", 14, Style.TEXTE_DOUX)
	texte_galaxie.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte_galaxie.custom_minimum_size = Vector2(560, 90)
	v.add_child(texte_galaxie)
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 10)
	bas.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(bas)
	var annuler := Style.bouton("Annuler")
	annuler.pressed.connect(func(): panneau_galaxie.visible = false)
	bas.add_child(annuler)
	var ok := Style.bouton_principal("Garder ce choix", 15)
	ok.pressed.connect(valider_galaxie)
	bas.add_child(ok)


func montrer_galaxies() -> void:
	var c := Partie.galaxie_choisie()
	champ_graine.set_value_no_signal(int(c[1]))
	choisir_mode_galaxie(String(c[0]))
	panneau_galaxie.visible = true


func choisir_mode_galaxie(mode: String) -> void:
	_mode_galaxie = mode
	for m in choix_modes:
		choix_modes[m].set_pressed_no_signal(m == mode)
	champ_graine.editable = mode == Partie.GALAXIE_GRAINE
	_maj_resume_galaxie()


func _maj_resume_galaxie() -> void:
	if _mode_galaxie == Partie.GALAXIE_HASARD:
		texte_galaxie.text = "Une graine sera tirée au hasard au début de chaque partie : une galaxie que personne n'a encore vue.\nSa graine s'affiche sur la carte (F9), pour la retrouver plus tard."
		return
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE if _mode_galaxie == Partie.GALAXIE_VOIE_LACTEE else int(champ_graine.value))
	var r: Dictionary = g.resume()
	texte_galaxie.text = "%s : %.0f milliards d'étoiles, %d bras, %s années-lumière de rayon.\nLa maison est à %s années-lumière du centre ; elle y tourne à %.0f km/s (un tour en %.0f millions d'années)." % [
		r["nom"], float(r["etoiles"]) / 1e9, int(r["bras"]), _milliers(float(r["rayon_al"])), _milliers(float(r["maison_al"])),
		float(r["rotation_km_s"]), float(r["tour_millions_ans"])]


static func _milliers(x: float) -> String:
	var s := str(int(round(x)))
	var t := ""
	while s.length() > 3:
		t = " " + s.substr(s.length() - 3) + t
		s = s.substr(0, s.length() - 3)
	return s + t


func valider_galaxie() -> void:
	Partie.choisir_galaxie(_mode_galaxie, int(champ_graine.value))
	panneau_galaxie.visible = false
	_maj_bouton_galaxie()


func _maj_bouton_galaxie() -> void:
	var c := Partie.galaxie_choisie()
	match String(c[0]):
		Partie.GALAXIE_GRAINE:
			bouton_galaxie.text = "GALAXIE · graine %d" % int(c[1])
		Partie.GALAXIE_HASARD:
			bouton_galaxie.text = "GALAXIE · au hasard"
		_:
			bouton_galaxie.text = "GALAXIE · Voie lactée"


func _gros_bouton(texte: String, aide: String) -> Button:
	var b := Style.bouton(texte, 20)
	b.custom_minimum_size = Vector2(420, 56)
	b.tooltip_text = aide
	return b


static func _espace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _maj_texte_vaisseau() -> void:
	var chemin := Partie.plan_choisi()
	var nom := chemin.get_file().trim_suffix(".plan.json")
	var j = JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null
	if j is Dictionary and j.has("nom"):
		nom = String(j["nom"])
	texte_vaisseau.text = "Vaisseau : %s" % nom


func montrer_plans() -> void:
	panneau_nouveau.visible = false
	_plans = Partie.plans_disponibles()
	liste_plans.clear()
	var choisi := Partie.plan_choisi()
	for p in _plans:
		var i := liste_plans.add_item("%s%s" % [p["nom"], "   (tes vaisseaux)" if String(p["chemin"]).begins_with("user://") else ""])
		liste_plans.set_item_tooltip(i, String(p["description"]))
		if p["chemin"] == choisi:
			liste_plans.select(i)
	panneau_charger.visible = true


func ouvrir_plan(i: int) -> void:
	if i < 0 or i >= _plans.size():
		return
	Partie.choisir_plan(String(_plans[i]["chemin"]))
	ouvrir_atelier()


func ouvrir_atelier() -> void:
	fermer_fenetre_controle()
	_changer("Ouverture de l'atelier…", func(): Partie.aller_atelier(get_tree()))


## HELIOS-9 : l'écran de programmation, le vaisseau choisi au hangar (étape F).
func ouvrir_helios9() -> void:
	fermer_fenetre_controle()
	_changer("Ouverture de HELIOS-9…", func(): Partie.aller_helios9(get_tree()))


## « Jouer » : le contrôle avant le vol, puis le jeu (forcer : malgré un avertissement).
func jouer_maintenant(forcer := false) -> bool:
	if chargement.visible:
		return false
	fermer_fenetre_controle()
	var chemin := Partie.plan_choisi()
	var plan = Plan.par_defaut()
	if chemin != Plan.PLAN_PAR_DEFAUT:
		plan = Plan.new()
		plan.charger(chemin)
	controle = ControleVol.new(plan)
	if controle.bloque() or (controle.avertit() and not forcer):
		var boutons := [["Ouvrir l'atelier", ouvrir_atelier, controle.bloque()], ["Revenir", fermer_fenetre_controle, false]]
		if not controle.bloque():
			boutons.append(["▶  Jouer quand même", func(): jouer_maintenant(true), true])
		fenetre_controle = controle.fenetre(boutons)
		add_child(fenetre_controle)
		return false
	_changer("Chargement du jeu…\nLe vaisseau part posé au sol, devant le hangar.\nDans le jeu, F3 ouvre l'atelier.",
		func(): Partie.lancer_jeu(get_tree(), Partie.DEPART_HANGAR))
	return true


## Le bouton « Reprendre le vol » : caché s'il n'y a pas de vol enregistré ; sinon il dit où et quand.
func maj_bouton_reprendre() -> void:
	var d := SauvegardeVol.lire(fichier_vol)
	bouton_reprendre.visible = not d.is_empty()
	if not d.is_empty():
		bouton_reprendre.text = "REPRENDRE LE VOL\n" + SauvegardeVol.resume(d)
		bouton_reprendre.tooltip_text = "Le vol enregistré (F5 dans le jeu, ou tout seul chaque minute et en quittant) reprend exactement là"


## « Reprendre le vol » : le contrôle avant le vol sur le vaisseau du vol enregistré, puis le jeu.
func reprendre_vol(forcer := false) -> bool:
	if chargement.visible:
		return false
	fermer_fenetre_controle()
	var d := SauvegardeVol.lire(fichier_vol)
	if d.is_empty():
		maj_bouton_reprendre()
		return false
	var chemin := String(d.get("plan", ""))
	if not FileAccess.file_exists(chemin):
		chemin = Partie.plan_choisi()   # vaisseau effacé depuis : le vaisseau actuel reprend le vol
	var plan = Plan.par_defaut()
	if chemin != Plan.PLAN_PAR_DEFAUT:
		plan = Plan.new()
		plan.charger(chemin)
	controle = ControleVol.new(plan)
	if controle.bloque() or (controle.avertit() and not forcer):
		var boutons := [["Ouvrir l'atelier", ouvrir_atelier, controle.bloque()], ["Revenir", fermer_fenetre_controle, false]]
		if not controle.bloque():
			boutons.append(["▶  Reprendre quand même", func(): reprendre_vol(true), true])
		fenetre_controle = controle.fenetre(boutons)
		add_child(fenetre_controle)
		return false
	_changer("Chargement du vol enregistré…\n" + SauvegardeVol.resume(d),
		func(): Partie.reprendre_vol(get_tree(), fichier_vol))
	return true


func fermer_fenetre_controle() -> void:
	if fenetre_controle != null and is_instance_valid(fenetre_controle):
		fenetre_controle.queue_free()
	fenetre_controle = null


## Affiche « Chargement… » pendant deux images, puis change d'écran.
func _changer(texte: String, action: Callable) -> void:
	if chargement.visible:
		return
	chargement.text = texte
	chargement.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	action.call()


func ouvrir_parametres() -> void:
	if ecran_parametres != null:
		return
	ecran_parametres = EcranParametres.new()
	ecran_parametres.ferme.connect(fermer_parametres)
	add_child(ecran_parametres)


func fermer_parametres() -> void:
	if ecran_parametres != null:
		ecran_parametres.queue_free()
		ecran_parametres = null
