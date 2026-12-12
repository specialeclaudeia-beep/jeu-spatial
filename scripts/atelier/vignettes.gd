extends Node
## IMAGES DES PIÈCES du catalogue de l'atelier (09/12/2026, demande de Gwenaël : « remplace les simples noms
## des pièces par leurs images ; un clic montre leur nom et leurs stats »).
##
## Chaque pièce toute faite (moteurs, ailes, capteurs, boutons…) et chaque matière de l'armature (poutres,
## tôles, coques lisses) a sa petite image, dessinée avec le MÊME dessin que dans l'atelier et le jeu
## (Pieces.dessin → DessinVaisseau.maillage_forme). Les images sont faites une à la fois (une par image du
## jeu, dans une petite fenêtre 3D cachée), puis gardées dans user://vignettes/ : la fois suivante, elles
## se chargent tout de suite. Si une pièce change de forme, on change VERSION et elles se refont.

const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const DessinVaisseau = preload("res://scripts/dessin_vaisseau.gd")
const Cockpits = preload("res://scripts/atelier/cockpits.gd")

const VERSION := 3   # 12/12 : pièces redessinées (2e passe)
const TAILLE := 128                          # pixels (affichée en 80 × 80 dans le catalogue)
const DOSSIER := "user://vignettes/"
const FOND := Color(0.13, 0.15, 0.19)

## Prête : cle → ImageTexture. À faire : [cle, genre, index], dans l'ordre demandé.
var pretes := {}
var _a_faire: Array = []
var _vue: SubViewport
var _objet: Node3D
var _camera: Camera3D
var _en_cours := false
var _de_face := false

signal prete(cle: String, texture: Texture2D)


## La clé d'une proposition du catalogue (« modele » : pièce toute faite ; « modele_armature » : armature).
static func cle(genre: String, index: int) -> String:
	if genre == "cockpit":   # (11/12) les cockpits tout faits du bouton « Cockpit ▾ »
		var mc: Dictionary = Cockpits.MODELES[index]
		return "v%d_c_%s_%08x" % [VERSION, String(mc["id"]), hash(str(Cockpits.reglages_complets(mc["reglages"]))) & 0xffffffff]
	var p: Array = Pieces.PROPOSITIONS[index] if genre == "modele" else Armature.PROPOSITIONS[index]
	return "v%d_%s_%s_%08x" % [VERSION, "p" if genre == "modele" else "a", String(p[2]), hash(str(p[2]) + str(p[3])) & 0xffffffff]


## Vrai si on peut dessiner (pas en mode sans écran : tests automatiques).
static func peut_dessiner() -> bool:
	return DisplayServer.get_name() != "headless"


## L'image d'une proposition : tout de suite si elle est prête (ou sur le disque), sinon null et elle est
## mise dans la file ; le signal « prete » préviendra.
func texture(genre: String, index: int) -> Texture2D:
	var c := cle(genre, index)
	if pretes.has(c):
		return pretes[c]
	var chemin := DOSSIER + c + ".png"
	if FileAccess.file_exists(chemin):
		var img := Image.load_from_file(chemin)
		if img != null and not img.is_empty():
			pretes[c] = ImageTexture.create_from_image(img)
			return pretes[c]
	if peut_dessiner() and not _a_faire.any(func(x): return x[0] == c):
		_a_faire.append([c, genre, index])
		if not _en_cours:
			_faire_la_file.call_deferred()
	return null


func _monter() -> void:
	_vue = SubViewport.new()
	_vue.size = Vector2i(TAILLE, TAILLE) * 2          # dessinée en double, puis réduite : bords lisses
	_vue.own_world_3d = true
	_vue.transparent_bg = false
	_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vue)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = FOND
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.74, 0.82)
	e.ambient_light_energy = 0.65
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vue.add_child(env)
	var soleil := DirectionalLight3D.new()
	soleil.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	soleil.light_energy = 1.5
	_vue.add_child(soleil)
	var dos := DirectionalLight3D.new()
	dos.rotation = Vector3(deg_to_rad(-20), deg_to_rad(150), 0)
	dos.light_energy = 0.6
	_vue.add_child(dos)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_vue.add_child(_camera)
	_camera.current = true


func _faire_la_file() -> void:
	if _en_cours:
		return
	_en_cours = true
	if _vue == null:
		_monter()
		# la toute première image d'une fenêtre 3D neuve sort blanche : on en jette deux
		for i in 2:
			_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	while not _a_faire.is_empty() and is_inside_tree():
		var t: Array = _a_faire.pop_front()
		var b := _construire(String(t[1]), int(t[2]))
		_cadrer(b)
		_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var img := _vue.get_texture().get_image()
		if img == null or img.is_empty():
			continue
		img.convert(Image.FORMAT_RGB8)
		img.resize(TAILLE, TAILLE, Image.INTERPOLATE_LANCZOS)
		img.save_png(DOSSIER + String(t[0]) + ".png")
		var tex := ImageTexture.create_from_image(img)
		pretes[String(t[0])] = tex
		prete.emit(String(t[0]), tex)
	_en_cours = false


## Le modèle de la proposition, posé dans la petite scène ; renvoie sa boîte.
func _construire(genre: String, index: int) -> AABB:
	if _objet != null:
		_vue.remove_child(_objet)
		_objet.free()
	_objet = Node3D.new()
	_vue.add_child(_objet)
	var formes: Array = formes_pieces(index) if genre == "modele" else (formes_cockpit(index) if genre == "cockpit" else formes_armature(index))
	_de_face = genre == "cockpit"
	var boite := AABB()
	var premier := true
	for f in formes:
		var mi := MeshInstance3D.new()
		mi.mesh = f["mesh"]
		mi.transform = f["xf"]
		mi.material_override = f["materiau"]
		_objet.add_child(mi)
		var b: AABB = mi.transform * mi.mesh.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	return boite


## Vue de trois quarts, d'un peu au-dessus, la pièce remplit l'image.
func _cadrer(b: AABB) -> void:
	var centre := b.get_center()
	var r: float = max(b.size.length() * 0.5, 0.01)
	var dist := r / tan(deg_to_rad(_camera.fov * 0.5)) * 1.05
	var dir := Vector3(0.8, 0.6, 1.0).normalized()
	if _de_face:
		dir = Vector3(0.9, 0.5, -1.0).normalized()   # cockpit : vu de trois quarts avant
	if b.size.y < max(b.size.x, b.size.z) * 0.3:
		dir = Vector3(0.6, 1.1, 0.9).normalized()   # pièces plates (plaques, boutons) : vues plus de dessus
	_camera.near = dist * 0.02
	_camera.far = dist * 4.0
	_camera.position = centre + dir * dist
	_camera.look_at(centre, Vector3.UP)


static func _materiau(couleur: Color, metal: float, rugosite: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.metallic = metal
	m.roughness = rugosite
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if couleur.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Les formes d'une pièce toute faite : son vrai dessin (sans jets ni lueurs de poussée).
static func formes_pieces(index: int) -> Array:
	var pr: Array = Pieces.PROPOSITIONS[index]
	var res := []
	for f in Pieces.dessin(String(pr[2]), pr[3]):
		var role := String(f.get("role", ""))
		if role == "panache" or role == "jet":
			continue
		var m := _materiau(f["couleur"], float(f["metal"]), float(f["rugosite"]))
		if bool(f.get("vitre", false)):
			m.albedo_color = Color(0.55, 0.75, 0.9, 0.4)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if role == "lueur":
			m.albedo_color = Color(0.1, 0.15, 0.3)
		if f.has("lueur_forte"):
			m.emission_enabled = true
			m.emission = f["lueur_forte"]
			m.emission_energy_multiplier = 1.5
		res.append({"mesh": DessinVaisseau.maillage_forme(f), "xf": f["xf"], "materiau": m})
	return res


## Un cockpit tout fait : sa coque (bleu nuit), sa verrière et ses arceaux.
static func formes_cockpit(index: int) -> Array:
	var f := Cockpits.fabriquer(Cockpits.MODELES[index]["reglages"])
	var res := []
	for k in ["coque", "vitrage", "arceaux"]:
		var p: Dictionary = f[k]
		var m: StandardMaterial3D
		match k:
			"coque":
				m = _materiau(Color(0.16, 0.24, 0.42), 0.3, 0.42)
			"vitrage":
				m = _materiau(Color(0.55, 0.75, 0.9, 0.35), 0.0, 0.05)
			_:
				m = _materiau(Color(0.62, 0.64, 0.67), 0.8, 0.35)
		res.append({"mesh": DessinVaisseau.coque_lisse(p["sommets"], p["triangles"], p["normales"], float(p["epaisseur_m"])),
			"xf": Transform3D.IDENTITY, "materiau": m})
	return res


static func _couleur_matiere(matiere: String) -> Array:
	var d: Dictionary = Catalogue.MATIERES.get(matiere, {})
	var c: Array = d.get("couleur", [0.7, 0.72, 0.75])
	var col := Color(float(c[0]), float(c[1]), float(c[2]))
	if matiere == "verre_aluminosilicate":
		col = Color(0.55, 0.75, 0.9, 0.45)
	return [col, float(d.get("metal", 0.5))]


## Les formes d'une matière de l'armature : un bout de châssis (poutres), une tôle sur son cadre, ou un
## morceau de coque courbe (fuselage lisse).
static func formes_armature(index: int) -> Array:
	var pa: Array = Armature.PROPOSITIONS[index]
	var r := Armature.reglages_complets(String(pa[2]), pa[3])
	var cm := _couleur_matiere(String(r.get("matiere", "aluminium_lithium")))
	var mat := _materiau(cm[0], cm[1], 0.45)
	var res := []
	if String(pa[2]) == Armature.PANNEAU:
		var cadre := _materiau(Color(0.45, 0.47, 0.5), 0.8, 0.5)
		var e: float = max(float(r.get("epaisseur_m", 0.002)), 0.01)
		if String(r.get("forme", "plate")) == "lisse":
			res.append({"mesh": _coque_courbe(e), "xf": Transform3D.IDENTITY, "materiau": mat})
		else:
			var plaque := BoxMesh.new()
			plaque.size = Vector3(1.0, e, 1.0)
			res.append({"mesh": plaque, "xf": Transform3D.IDENTITY, "materiau": mat})
			for k in 4:
				var b := BoxMesh.new()
				b.size = Vector3(1.08, 0.05, 0.05)
				var xf := Transform3D(Basis(Vector3.UP, PI * 0.5 * k), Vector3.ZERO)
				xf = xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.02, 0.52))
				res.append({"mesh": b, "xf": xf, "materiau": cadre})
		return res
	# poutres : un coin de châssis (trois poutres et leur connecteur)
	var s: float = clampf(float(r.get("section_m", 0.08)), 0.03, 0.12) * 2.5
	var rond := String(r.get("profil", "")) == "tube_rond"
	for axe in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		var mesh: Mesh
		if rond:
			var c := CylinderMesh.new()
			c.top_radius = s * 0.5
			c.bottom_radius = s * 0.5
			c.height = 1.0
			mesh = c
		else:
			var b := BoxMesh.new()
			b.size = Vector3(s, 1.0, s)
			mesh = b
		var base := Basis(Vector3.BACK, -PI * 0.5) if axe == Vector3.RIGHT else (Basis(Vector3.RIGHT, PI * 0.5) if axe == Vector3.BACK else Basis.IDENTITY)
		res.append({"mesh": mesh, "xf": Transform3D(base, axe * 0.5), "materiau": mat})
	var boule := SphereMesh.new()
	boule.radius = s * 0.7
	boule.height = s * 1.4
	res.append({"mesh": boule, "xf": Transform3D.IDENTITY, "materiau": mat})
	return res


## Un morceau de coque courbe (1 × 1 m, bombé), avec son épaisseur.
static func _coque_courbe(e: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var pt := func(i: int, j: int, dessus: bool) -> Vector3:
		var x := float(i) / n - 0.5
		var z := float(j) / n - 0.5
		var y := 0.28 * (1.0 - 4.0 * x * x) * (1.0 - 1.6 * z * z) + (e if dessus else 0.0)
		return Vector3(x, y, z)
	for dessus in [true, false]:
		for i in n:
			for j in n:
				var a: Vector3 = pt.call(i, j, dessus)
				var b: Vector3 = pt.call(i + 1, j, dessus)
				var c: Vector3 = pt.call(i + 1, j + 1, dessus)
				var d: Vector3 = pt.call(i, j + 1, dessus)
				if dessus:
					st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
					st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
				else:
					st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
					st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
	st.generate_normals()
	return st.commit()
