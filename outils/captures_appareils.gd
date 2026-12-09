extends SceneTree
## Captures des APPAREILS de l'électronique (09/12/2026) : chaque appareil a son modèle 3D, sa taille réglable (qui
## change ce qu'il fait) et ses prises (rouges : courant ; bleues : données). Fait une planche de tous les
## appareils, puis une planche « tailles » (bouton, voyant, ordinateur, radar petit → gros).
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_appareils.gd -- <dossier>

const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const DessinVaisseau = preload("res://scripts/dessin_vaisseau.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")

var dossier := "user://captures_appareils/"
var scene: Node3D
var camera: Camera3D
var titre: Label
var objet: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	_parcours.call_deferred()


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _monter_scene() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.58, 0.62, 0.68)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.7
	env.environment = e
	scene.add_child(env)
	var soleil := DirectionalLight3D.new()
	soleil.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	soleil.light_energy = 1.4
	scene.add_child(soleil)
	var dos := DirectionalLight3D.new()
	dos.rotation = Vector3(deg_to_rad(-20), deg_to_rad(150), 0)
	dos.light_energy = 0.5
	scene.add_child(dos)
	camera = Camera3D.new()
	camera.fov = 30.0
	scene.add_child(camera)
	camera.make_current()
	titre = Label.new()
	titre.position = Vector2(230, 30)
	titre.add_theme_font_size_override("font_size", 46)
	titre.add_theme_color_override("font_color", Color(1, 1, 1))
	titre.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	titre.add_theme_constant_override("outline_size", 10)
	root.add_child(titre)


## Construit le modèle (formes du dessin) ; renvoie sa boîte.
func _construire(modele: String, reglages: Dictionary, sorti := false) -> AABB:
	if objet != null:
		objet.queue_free()
	objet = Node3D.new()
	scene.add_child(objet)
	var boite := AABB()
	var premier := true
	for f in Pieces.dessin(modele, reglages):
		var mi := MeshInstance3D.new()
		mi.mesh = DessinVaisseau.maillage_forme(f)
		mi.transform = f["xf"]
		if sorti and String(f.get("articulation", "")) == "tuyere":
			mi.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(reglages.get("angle_deg", 90.0)))), Vector3.ZERO) * mi.transform
		elif sorti and String(f.get("articulation", "")) == "rails":
			mi.transform = Transform3D(Basis.IDENTITY, Vector3(0, -float(reglages.get("course_m", 0.32)), 0)) * mi.transform
		var m := StandardMaterial3D.new()
		m.albedo_color = f["couleur"]
		m.metallic = float(f["metal"])
		m.roughness = float(f["rugosite"])
		if String(f.get("role", "")) == "lueur":
			m.albedo_color = Color(0.1, 0.15, 0.3)
		if f.has("lueur_forte"):
			m.emission_enabled = true
			m.emission = f["lueur_forte"]
			m.emission_energy_multiplier = 1.5
		if String(f.get("role", "")) == "panache":
			continue
		mi.material_override = m
		objet.add_child(mi)
		var b: AABB = mi.transform * mi.mesh.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	return boite


## Vue de trois quarts arrière (on voit les prises, à l'arrière ou dessous) ou avant.
func _cadrer(b: AABB, arriere: bool) -> void:
	var centre := b.get_center()
	var r := b.size.length() * 0.5
	var dist := r / tan(deg_to_rad(camera.fov * 0.5)) * 1.15
	var dir := Vector3(0.75, 0.55, 1.0 if arriere else -1.0).normalized()
	if b.size.y < b.size.x * 0.35:
		dir = Vector3(0.6, 1.1, 0.9 if arriere else -0.9).normalized()   # appareils plats du tableau de bord
	camera.position = centre + dir * dist
	camera.look_at(centre, Vector3.UP)


func _image(modele: String, reglages: Dictionary, texte: String, arriere := true, dessous := false, sorti := false) -> Image:
	var b := _construire(modele, reglages, sorti)
	if dessous:
		objet.rotation = Vector3(PI * 0.75, 0, 0)
		b = objet.transform * b
	_cadrer(b, arriere)
	titre.text = texte
	await _attendre(4)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img = img.get_region(Rect2i(200, 0, 1200, 900))
	img.resize(600, 450, Image.INTERPOLATE_LANCZOS)
	return img


func _planche(nom: String, images: Array, colonnes: int) -> void:
	var lignes := int(ceil(float(images.size()) / colonnes))
	var planche := Image.create(600 * colonnes, 450 * lignes, false, Image.FORMAT_RGB8)
	planche.fill(Color(0.2, 0.2, 0.22))
	for i in images.size():
		planche.blit_rect(images[i], Rect2i(0, 0, 600, 450), Vector2i((i % colonnes) * 600, (i / colonnes) * 450))
	planche.save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


func _parcours() -> void:
	_monter_scene()
	await _attendre(5)
	# 1. tous les appareils, taille normale
	var liste := [
		["ordinateur", {}, "Ordinateur HELIOS-9"],
		["batterie", {}, "Batterie 28 V"],
		["bouton", {}, "Bouton poussoir"],
		["bouton", {"mode": "interrupteur"}, "Interrupteur"],
		["levier", {}, "Levier"],
		["voyant", {"couleur": "vert"}, "Voyant"],
	]
	for m in Capteurs.TYPES:
		liste.append([m, {}, String(Capteurs.TYPES[m]["nom"])])
	var imgs := []
	for x in liste:
		imgs.append(await _image(x[0], x[1], x[2], true))
	_planche("01-appareils", imgs, 4)
	# 1 b. les propulseurs et moteurs (ceux du chasseur, et les nouveaux)
	imgs.clear()
	for x in [["moteur_ionique", {}, "Moteur ionique 200 kN"], ["moteur_fusee", {}, "Moteur-fusée 300 kN"],
			["moteur_levage", {}, "Moteur de levage 37,5 kN"], ["propulseur", {}, "Propulseur d'orientation 6 kN"],
			["propulseur", {"poussee_kn": 15.0}, "Propulseur lourd 15 kN"], ["micro_propulseur", {}, "Micro-propulseur 0,2 kN"]]:
		imgs.append(await _image(x[0], x[1], x[2], not (x[0] in ["moteur_levage", "moteur_ionique", "moteur_fusee"])))
	imgs.append(await _image("moteur_orientable", {}, "Tuyère orientable : vol normal", true))
	imgs.append(await _image("moteur_orientable", {}, "Tuyère orientable : vol vertical", true, false, true))
	imgs.append(await _image("levage_escamotable", {}, "Levage escamotable : rentré", false))
	imgs.append(await _image("levage_escamotable", {}, "Levage escamotable : sorti", false, false, true))
	imgs.append(await _image("jambe_train", {}, "Jambe de train : prises", true))
	_planche("03-propulseurs", imgs, 4)
	# 2. les tailles : un appareil plus gros fait plus (et ses prises grandissent avec lui)
	imgs.clear()
	for t in [0.5, 1.0, 2.0, 4.0]:
		var ct := {}
		for q in Pieces.pieces("bouton", {"taille": t}):
			if String(q.get("id", "")) == "contact":
				ct = q
		imgs.append(await _image("bouton", {"taille": t}, "Bouton ×%s : %s A" % [String.num(t), String.num(float(ct["calibre_a"]), 2)], true))
	for kg in [4.0, 12.0, 40.0]:
		imgs.append(await _image("ordinateur", {"masse_kg": kg}, "Ordinateur %d kg : %d ports" % [int(kg), Pieces.ports_ordinateur(kg)], true))
	for kg in [4.0, 16.0]:
		imgs.append(await _image("altimetre_radar", {"masse_kg": kg}, "Radar %d kg : %d m" % [int(kg), int(Capteurs.portee_radar(Capteurs.qualite("altimetre_radar", kg)))], true))
	_planche("02-tailles", imgs, 3)
	quit()
