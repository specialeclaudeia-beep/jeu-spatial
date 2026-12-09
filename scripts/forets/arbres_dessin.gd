extends Node3D
## LES ARBRES d'une planète (étape 6 des planètes, 08/12/2026). Idée de Gwenaël : des arbres VRAIMENT dans le
## monde, pas seulement une couleur. La partie C++ (ArbreLumiere.arbres_autour) les place sur une grille fixe
## de la planète (un arbre au plus par case de 7 m, selon la forêt du lieu : climat, pente, clairières), le pied
## sur le vrai sol. Le même calcul sert aux chocs du vaisseau contre les troncs (vaisseau_physique.gd).
## Dessin : trois MultiMesh (conifères, feuillus, arbres tropicaux), refaits sur un fil de calcul quand l'œil a
## bougé de PAS_REFAIRE m ; au-delà de PORTEE m, la forêt n'est que la couleur du sol (déjà dessinée).
## PC modeste : au plus MAX_ARBRES arbres (~70 triangles chacun).

const ShaderArbres = preload("res://scripts/forets/arbres.gdshader")

const PORTEE := 350.0
const PAS_REFAIRE := 60.0
const MAX_ARBRES := 5000
const ALTITUDE_MAX := 1500.0   # m au-dessus du sol : plus haut, les arbres font moins d'un pixel

var arbre                      # ArbreLumiere de la planète
var mat: ShaderMaterial
var multis: Array[MultiMeshInstance3D] = []
var ancre := PackedFloat64Array()     # point (repère de la planète) autour duquel les arbres sont rangés
var nb_arbres := 0
var _tache := -1
var _resultat: Array = []
var _ancre_tache := PackedFloat64Array()
var actif := true


func regler(p_arbre) -> void:
	arbre = p_arbre
	mat = ShaderMaterial.new()
	mat.shader = ShaderArbres
	for g in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = maillage(g)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-1.0e4, -1.0e4, -1.0e4), Vector3(2.0e4, 2.0e4, 2.0e4))
		mmi.visible = false
		add_child(mmi)
		multis.append(mmi)


## Une image. rot = axes de la planète vus dans ceux du dessin ; oeil = l'œil dans le repère de la planète
## (m, 64 bits) ; altitude = hauteur de l'œil au-dessus du sol (m).
func mettre_a_jour(rot: Basis, oeil: PackedFloat64Array, altitude: float) -> void:
	if arbre == null:
		return
	if _tache >= 0 and WorkerThreadPool.is_task_completed(_tache):
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
		_poser(_resultat, _ancre_tache)
	var loin := not actif or altitude > ALTITUDE_MAX
	if loin:
		for m in multis:
			m.visible = false
		return
	var bouge := 1.0e30
	if ancre.size() == 3:
		bouge = sqrt((oeil[0] - ancre[0]) ** 2 + (oeil[1] - ancre[1]) ** 2 + (oeil[2] - ancre[2]) ** 2)
	if bouge > PAS_REFAIRE and _tache < 0:
		_ancre_tache = oeil.duplicate()
		var a = arbre
		var an := _ancre_tache
		_tache = WorkerThreadPool.add_task(func(): _resultat = _fabriquer(a, an), false, "Arbres")
	if ancre.size() == 3:
		var d := Vector3(ancre[0] - oeil[0], ancre[1] - oeil[1], ancre[2] - oeil[2])
		for m in multis:
			m.transform = Transform3D(rot, rot * d)
			m.visible = m.multimesh.instance_count > 0


## Tout de suite (tests, captures) : fabrique et pose les arbres autour de oeil, sans fil de calcul.
func refaire_maintenant(oeil: PackedFloat64Array) -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
	_poser(_fabriquer(arbre, oeil), oeil)


## (fil de calcul) Les arbres autour de an, rangés en 3 tampons de MultiMesh (repère de la planète, par
## rapport à an) : [tampon conifères, feuillus, tropicaux, nombres].
static func _fabriquer(a, an: PackedFloat64Array) -> Array:
	var l: PackedFloat64Array = a.arbres_autour(an, PORTEE, MAX_ARBRES)
	# (trois variables : un PackedFloat32Array rangé dans un Array serait copié à chaque ajout)
	var t0 := PackedFloat32Array()
	var t1 := PackedFloat32Array()
	var t2 := PackedFloat32Array()
	var nombres := [0, 0, 0]
	for i in l.size() / 8:
		var o := Vector3(l[i * 8], l[i * 8 + 1], l[i * 8 + 2])
		var up := Vector3(an[0] + o.x, an[1] + o.y, an[2] + o.z).normalized()
		var h := float(l[i * 8 + 3])
		var rc := float(l[i * 8 + 5])
		var g := clampi(int(l[i * 8 + 6]), 0, 2)
		var s := float(l[i * 8 + 7])
		# un tour au hasard autour de la verticale, et un tout petit penché
		var x := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
		x = x.rotated(up, s * TAU)
		var z := x.cross(up)
		var b := Basis(x * rc, up * h, z * rc)
		var ligne := PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			fmod(s * 7.31, 1.0), s, float(g), 0.0])
		if g == 0:
			t0.append_array(ligne)
		elif g == 1:
			t1.append_array(ligne)
		else:
			t2.append_array(ligne)
		nombres[g] += 1
	return [t0, t1, t2, nombres]


func _poser(r: Array, an: PackedFloat64Array) -> void:
	if r.size() < 4:
		return
	ancre = an
	nb_arbres = 0
	for g in 3:
		var mm := multis[g].multimesh
		var n: int = r[3][g]
		mm.instance_count = n
		if n > 0:
			mm.buffer = r[g]
		nb_arbres += n


## Le maillage d'un genre d'arbre : hauteur 1, rayon de la couronne 1 (étiré à la taille de chaque arbre).
## UV.x : 1 = feuilles, 0 = tronc (la couleur est choisie par le programme de dessin, selon le genre :
## les couleurs de sommet ne passent pas toujours avec les copies d'un MultiMesh en rendu Compatibilité).
static func maillage(genre: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tronc := Color(0.09, 0.06, 0.035, 0.0)
	match genre:
		0:   # conifère : tronc et trois cônes
			var f := Color(0.035, 0.065, 0.04, 1.0)
			_cylindre(st, -0.05, 0.35, 0.05, 0.035, 6, tronc)
			_cone(st, 0.12, 0.6, 1.0, 9, f)
			_cone(st, 0.38, 0.82, 0.72, 9, f)
			_cone(st, 0.6, 1.0, 0.45, 9, f)
		1:   # feuillu : tronc et une couronne ronde
			var f := Color(0.045, 0.09, 0.03, 1.0)
			_cylindre(st, -0.05, 0.5, 0.06, 0.04, 6, tronc)
			_boule(st, Vector3(0.0, 0.64, 0.0), Vector3(1.0, 0.36, 1.0), 9, 5, f)
		_:   # tropical : long tronc, couronne en parasol
			var f := Color(0.035, 0.08, 0.025, 1.0)
			_cylindre(st, -0.05, 0.78, 0.04, 0.03, 6, tronc)
			_boule(st, Vector3(0.0, 0.84, 0.0), Vector3(1.0, 0.17, 1.0), 9, 4, f)
	st.generate_normals()
	return st.commit()


static func _cylindre(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, n: int, c: Color) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p01 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var p10 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		for p in [p00, p10, p11, p00, p11, p01]:
			st.set_uv(Vector2(c.a, 0.0))
			st.add_vertex(p)


static func _cone(st: SurfaceTool, y0: float, y1: float, r: float, n: int, c: Color) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
		for p in [p0, Vector3(0.0, y1, 0.0), p1, p0, p1, Vector3(0.0, y0 + 0.03, 0.0)]:
			st.set_uv(Vector2(c.a, 0.0))
			st.add_vertex(p)


static func _boule(st: SurfaceTool, c0: Vector3, r: Vector3, n: int, m: int, c: Color) -> void:
	for j in m:
		var t0 := PI * j / m - PI * 0.5
		var t1 := PI * (j + 1) / m - PI * 0.5
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var q := [Vector3(cos(t0) * cos(a0), sin(t0), cos(t0) * sin(a0)), Vector3(cos(t1) * cos(a0), sin(t1), cos(t1) * sin(a0)),
				Vector3(cos(t1) * cos(a1), sin(t1), cos(t1) * sin(a1)), Vector3(cos(t0) * cos(a1), sin(t0), cos(t0) * sin(a1))]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(Vector2(c.a, 0.0))
				st.add_vertex(c0 + (q[k] as Vector3) * r)
