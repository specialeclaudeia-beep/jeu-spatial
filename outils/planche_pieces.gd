extends SceneTree
## Planche de pièces toutes faites, en grand (12/12/2026, « ces pièces ne sont pas très belles ») : chaque pièce
## choisie, vue sous 3 angles, avec le même dessin que l'atelier et le jeu (Pieces.dessin). Une image par pièce,
## puis une planche de toutes. Rien n'est enregistré dans le jeu.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/planche_pieces.gd -- <dossier> [modèles,séparés,par,virgules]

const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Vignettes = preload("res://scripts/atelier/vignettes.gd")

const COTE := 420
const MODELES := ["moteur_levage", "levage_escamotable", "propulseur", "micro_propulseur", "aile", "aile_repliable",
	"charniere", "verin", "jambe_train"]
const DIRECTIONS := [Vector3(0.8, 0.6, 1.0), Vector3(-0.9, -0.35, 0.7), Vector3(0.05, 0.25, -1.0)]

var dossier := "user://planche_pieces/"
var modeles: Array = MODELES
var vue: SubViewport
var camera: Camera3D
var objet: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	if args.size() > 1:
		modeles = Array(args[1].split(","))
	DirAccess.make_dir_recursive_absolute(dossier)
	_parcours.call_deferred()


func _monter() -> void:
	vue = SubViewport.new()
	vue.size = Vector2i(COTE, COTE)
	vue.own_world_3d = true
	vue.msaa_3d = Viewport.MSAA_4X
	vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vue)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Vignettes.FOND
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.74, 0.82)
	e.ambient_light_energy = 0.65
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vue.add_child(env)
	var soleil := DirectionalLight3D.new()
	soleil.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	soleil.light_energy = 1.5
	vue.add_child(soleil)
	var dos := DirectionalLight3D.new()
	dos.rotation = Vector3(deg_to_rad(-20), deg_to_rad(150), 0)
	dos.light_energy = 0.6
	vue.add_child(dos)
	camera = Camera3D.new()
	camera.fov = 30.0
	vue.add_child(camera)
	camera.current = true


func _index(modele: String) -> int:
	if modele.begins_with("#"):   # « #n » : la n-ième proposition du catalogue (pour une variante réglée)
		return int(modele.substr(1))
	for i in Pieces.PROPOSITIONS.size():
		if String(Pieces.PROPOSITIONS[i][2]) == modele:
			return i
	return -1


func _parcours() -> void:
	_monter()
	for i in 3:
		await RenderingServer.frame_post_draw
	var images := []
	for m in modeles:
		var idx := _index(String(m))
		if idx < 0:
			continue
		if objet != null:
			objet.free()
		objet = Node3D.new()
		vue.add_child(objet)
		var boite := AABB()
		var premier := true
		for f in Vignettes.formes_pieces(idx):
			var mi := MeshInstance3D.new()
			mi.mesh = f["mesh"]
			mi.transform = f["xf"]
			mi.material_override = f["materiau"]
			objet.add_child(mi)
			var b: AABB = mi.transform * mi.mesh.get_aabb()
			boite = b if premier else boite.merge(b)
			premier = false
		var ligne := Image.create(COTE * 3, COTE, false, Image.FORMAT_RGB8)
		for k in DIRECTIONS.size():
			var centre := boite.get_center()
			var r: float = max(boite.size.length() * 0.5, 0.01)
			var dist := r / tan(deg_to_rad(camera.fov * 0.5)) * 1.05
			camera.near = dist * 0.02
			camera.far = dist * 4.0
			camera.position = centre + (DIRECTIONS[k] as Vector3).normalized() * dist
			camera.look_at(centre, Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := vue.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			ligne.blit_rect(img, Rect2i(0, 0, COTE, COTE), Vector2i(COTE * k, 0))
		ligne.save_png(dossier + String(m) + ".png")
		print("planche : ", dossier + String(m) + ".png")
		images.append(ligne)
	var tout := Image.create(COTE * 3, COTE * images.size(), false, Image.FORMAT_RGB8)
	for j in images.size():
		tout.blit_rect(images[j], Rect2i(0, 0, COTE * 3, COTE), Vector2i(0, COTE * j))
	tout.save_png(dossier + "planche.png")
	quit(0)
