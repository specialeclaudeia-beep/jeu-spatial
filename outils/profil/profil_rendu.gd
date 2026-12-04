extends Node
## Profilage (fil « 20 i/s ») : lance le jeu au départ choisi, laisse 4 s se stabiliser, puis compte pendant
## 6 s par vue : temps des scripts, de la physique, nombre de dessins (« draw calls »), d'objets et de
## triangles, dans l'image et dans la carte d'ombre. Usage :
##   godot --path . res://outils/profil/profil_rendu.tscn -- --depart hangar|orbite
const Partie = preload("res://scripts/partie.gd")
var jeu: Node
var t := 0.0
var vue := 0
var n := 0
var somme := {}
var texte := ""
var b0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var k := args.find("--depart")
	var lieu := Partie.DEPART_HANGAR if k < 0 else args[k + 1]
	var ks := args.find("--sans")
	if ks >= 0:
		sans = args[ks + 1]
	Partie.choisir_depart(lieu)
	texte = "PROFIL départ %s, sans [%s], %s\n" % [lieu, sans, RenderingServer.get_video_adapter_name()]
	jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	b0 = preload("res://outils/profil/borne.gd").new()
	b0.process_priority = -10000
	b0.process_physics_priority = -10000
	var b1 = preload("res://outils/profil/borne.gd").new()
	b1.debut = false
	b1.autre = b0
	b1.process_priority = 10000
	b1.process_physics_priority = 10000
	add_child(b0)
	add_child(b1)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

var _mur := 0
var sans := ""

func _appliquer_sans() -> void:
	for nom in sans.split(","):
		match nom:
			"ombres":
				jeu.lumiere.lumiere_soleil.shadow_enabled = false
			"moitie":
				get_viewport().scaling_3d_scale = 0.5
			"vaisseau":
				jeu.exterieur.visible = false
				jeu.cockpit.visible = false
			"":
				pass
			_:
				var nd := jeu.find_child(nom, true, false)
				if nd:
					nd.visible = false
				else:
					print("introuvable : ", nom)

func _process(delta: float) -> void:
	var maintenant := Time.get_ticks_usec()
	if _mur > 0:
		delta = (maintenant - _mur) / 1.0e6
	_mur = maintenant
	t += delta
	if t < 4.0:
		if t > 3.5:
			_appliquer_sans()
		return
	if t < 4.0:
		return
	var vp := get_viewport().get_viewport_rid()
	var m := {
		"image ms": delta * 1000.0,
		"scripts ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physique ms (par pas)": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"dessins total": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objets total": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"triangles total": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"dessins image": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"objets image": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		"triangles image": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"dessins ombre": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"triangles ombre": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"dessins 2D": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"lumière ms": jeu.temps_lumiere_ms,
		"son ms": jeu.son.ms_par_image if jeu.son else 0.0,
		"noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	}
	n += 1
	if n == 1:
		b0.cumul_proc = 0.0
		b0.cumul_phys = 0.0
		b0.pas_phys = 0
	for c in m:
		somme[c] = somme.get(c, 0.0) + float(m[c])
	if t >= 10.0:
		var kc := OS.get_cmdline_user_args().find("--capture")
		if kc >= 0:
			get_viewport().get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[kc + 1], "cockpit" if jeu.vue_interieure else "exterieur"])
		texte += "  vue %s (%d images)\n" % ["cockpit" if jeu.vue_interieure else "extérieure", n]
		texte += inventaire()
		texte += "    surfaces du vaisseau : %d avant fusion, %d après\n" % [jeu.surfaces_avant_fusion, jeu.surfaces_apres_fusion]
		texte += "    VRAI temps des scripts du jeu : %.2f ms par image ; physique : %.2f ms par pas, %.1f pas par image\n" % [b0.cumul_proc / n, b0.cumul_phys / maxi(b0.pas_phys, 1), float(b0.pas_phys) / n]
		var ch: Dictionary = jeu.CH if "CH" in jeu else {}
		if ch.has("n"):
			for c2 in ch:
				if c2 != "n":
					texte += "    physique, %s : %.3f ms par tick\n" % [c2, ch[c2] / 1000.0 / ch["n"]]
			ch.clear()
		for c in somme:
			texte += "    %s : %.2f\n" % [c, somme[c] / n]
		somme = {}
		n = 0
		t = 3.0
		vue += 1
		if vue >= 2:
			print(texte)
			get_tree().quit()
			return
		jeu.vue_interieure = not jeu.vue_interieure
		jeu._appliquer_vue()


## Inventaire : combien de choses dessinées, de quel type, avec ombre ou non.
func inventaire() -> String:
	var compte := {}
	var pile: Array = [get_tree().root]
	while not pile.is_empty():
		var nd: Node = pile.pop_back()
		pile.append_array(nd.get_children(true))
		if nd is GeometryInstance3D and (nd as Node3D).is_visible_in_tree():
			var g := nd as GeometryInstance3D
			var cle := "%s ombre=%s" % [g.get_class(), g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]
			var inst := 1
			if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
				var mm := (g as MultiMeshInstance3D).multimesh
				inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
				cle += " (%s)" % g.name
			var surf := 0
			if g is MeshInstance3D and (g as MeshInstance3D).mesh:
				surf = (g as MeshInstance3D).mesh.get_surface_count()
			var e: Array = compte.get(cle, [0, 0, 0])
			compte[cle] = [e[0] + 1, e[1] + inst, e[2] + surf]
		if nd is Light3D and (nd as Node3D).is_visible_in_tree():
			var cle2 := "%s ombre=%s" % [nd.get_class(), (nd as Light3D).shadow_enabled]
			var e2: Array = compte.get(cle2, [0, 0, 0])
			compte[cle2] = [e2[0] + 1, 0, 0]
		if nd is SubViewport:
			var cle3 := "SubViewport mode %d" % (nd as SubViewport).render_target_update_mode
			var e3: Array = compte.get(cle3, [0, 0, 0])
			compte[cle3] = [e3[0] + 1, 0, 0]
	var s := ""
	for c in compte:
		s += "    %s : %d noeuds, %d instances, %d surfaces\n" % [c, compte[c][0], compte[c][1], compte[c][2]]
	return s
