extends Node3D
## Le dessin des anneaux d'une géante (étape C du chantier des astéroïdes, 06/12/2026).
##  - De loin : anneaux.gdshader, un rectangle qui couvre l'écran ; chaque pixel suit son rayon jusqu'au plan
##    de l'anneau (aucun maillage) et y calcule la vraie lumière (diffusion par les blocs, ombre de la planète).
##  - De près (à moins de quelques centaines de mètres du plan) : les blocs de glace un par un (blocs.gdshader),
##    fabriqués autour de l'œil par cases avec une graine, comme les étoiles de la galaxie. Chaque classe de
##    taille (1-2 cm, 2-4 cm… 2,5-5 m) a ses propres cases : un bloc de taille r est dessiné jusqu'à environ
##    60 r de l'œil (au-delà il fait moins d'un pixel), et chaque classe cache autant de ciel (loi n ∝ r⁻³),
##    donc chaque classe compte à peu près le même nombre de blocs (quelques centaines).
##  - Les blocs tournent autour de la planète à la vitesse de leur orbite : ils sont fixes dans un repère qui
##    tourne avec eux (vitesse angulaire de Kepler à la distance de l'œil). Un vaisseau en orbite parmi eux
##    les voit presque immobiles ; un vaisseau « arrêté » les voit défiler à des km/s.
## Les blocs ne touchent pas encore le vaisseau (pas de chocs) : ce sera une étape suivante.

const Anneaux = preload("res://scripts/galaxie/anneaux.gd")
const ShaderAnneaux = preload("res://scripts/anneaux/anneaux.gdshader")
const ShaderBlocs = preload("res://scripts/anneaux/blocs.gdshader")

## Les blocs sont dessinés jusqu'à K_DISTANCE fois leur rayon.
const K_DISTANCE := 60.0
## On ne dessine pas les blocs de moins de 2 cm (ils seraient à moins de 1,2 m : sous le nez du pilote).
const BLOC_DESSINE_MIN := 0.02
## Au-delà de cette hauteur au-dessus du plan, aucun bloc n'est dessiné.
const HAUTEUR_BLOCS := 400.0
## Nombre maximal de blocs par classe (PC modeste).
const MAX_PAR_CLASSE := 600

var an := {}
var graine := 0
var gm := 1.0
var fond: MeshInstance3D
var mat_fond: ShaderMaterial
var mat_blocs: ShaderMaterial
var classes := []          # [{r, portee, mmi, centre_s, centre_rho, construit}]
var nb_blocs := 0          # pour les tests et l'affichage
var hauteur := 0.0         # hauteur de l'œil au-dessus du plan (m)
var tau_ici := 0.0
var texture_profil: ImageTexture


func regler(p_an: Dictionary, p_graine: int, p_gm: float, rayon_planete: float) -> void:
	an = p_an
	graine = p_graine
	gm = p_gm
	var prof: PackedFloat32Array = an["profil"]
	var img := Image.create_from_data(prof.size(), 1, false, Image.FORMAT_RF, prof.to_byte_array())
	img.generate_mipmaps()   # moyennes de 2, 4, 8… valeurs : pour les anneaux fins vus de loin
	var tex := ImageTexture.create_from_image(img)
	texture_profil = tex
	mat_fond = ShaderMaterial.new()
	mat_fond.shader = ShaderAnneaux
	mat_fond.set_shader_parameter("profil", tex)
	mat_fond.set_shader_parameter("r_int", float(an["r_int"]))
	mat_fond.set_shader_parameter("r_ext", float(an["r_ext"]))
	mat_fond.set_shader_parameter("rayon_planete", rayon_planete)
	mat_fond.set_shader_parameter("albedo", float(an["albedo"]))
	mat_fond.set_shader_parameter("couleur", an["couleur"])
	mat_fond.set_shader_parameter("phase_g", float(an["phase"]))
	mat_fond.set_shader_parameter("epaisseur", float(an["epaisseur"]))
	mat_fond.render_priority = 1
	fond = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	fond.mesh = q
	fond.material_override = mat_fond
	fond.custom_aabb = AABB(Vector3(-1.0e12, -1.0e12, -1.0e12), Vector3(2.0e12, 2.0e12, 2.0e12))
	fond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fond)
	if String(an["genre"]) == Anneaux.POUSSIERE:
		return
	mat_blocs = ShaderMaterial.new()
	mat_blocs.shader = ShaderBlocs
	mat_blocs.set_shader_parameter("rayon_planete", rayon_planete)
	mat_blocs.set_shader_parameter("albedo", float(an["albedo"]))
	mat_blocs.set_shader_parameter("couleur", an["couleur"])
	mat_blocs.set_shader_parameter("epaisseur", float(an["epaisseur"]))
	var forme := SphereMesh.new()
	forme.radius = 1.0
	forme.height = 2.0
	forme.radial_segments = 10
	forme.rings = 5
	var r := Anneaux.BLOC_MAX
	while r >= BLOC_DESSINE_MIN:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = forme
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat_blocs
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-1.0e4, -1.0e4, -1.0e4), Vector3(2.0e4, 2.0e4, 2.0e4))
		mmi.visible = false
		add_child(mmi)
		classes.append({"r": r * 0.5, "mmi": mmi, "construit": false, "s": 0.0, "rho": 0.0, "y": 0.0, "k": K_DISTANCE})
		r *= 0.5


## Une image. centre = centre de la planète moins l'œil (repère d'affichage) ; base = axes de la planète
## (Y = axe de rotation = normale de l'anneau) dans ceux de l'affichage ; oeil = l'œil dans les axes de la
## planète (m, 64 bits) ; t = horloge de l'univers (s) ; loin = profondeur la plus lointaine (pour les blocs).
func mettre_a_jour(centre: Vector3, base: Basis, oeil: PackedFloat64Array, t: float, eclairement: float, soleil: Vector3) -> void:
	var n := base.y.normalized()
	mat_fond.set_shader_parameter("centre", centre)
	mat_fond.set_shader_parameter("normale", n)
	hauteur = oeil[1]
	var rho := sqrt(oeil[0] * oeil[0] + oeil[2] * oeil[2])
	tau_ici = Anneaux.tau(an, rho)
	var pres := 0.0
	nb_blocs = 0
	var proche := mat_blocs != null and absf(hauteur) < HAUTEUR_BLOCS and tau_ici > 1.0e-3
	if proche:
		# le repère qui tourne avec les blocs, à la distance de l'œil
		var om := sqrt(gm / (rho * rho * rho))
		var phi := atan2(-oeil[2], oeil[0])
		var s_oeil := rho * (phi - om * t)
		# axes locaux : le long de l'orbite, vers l'extérieur, vers le nord (dans les axes de la planète)
		var e_phi := Vector3(-sin(phi), 0.0, -cos(phi))
		var e_rho := Vector3(cos(phi), 0.0, -sin(phi))
		var b_loc := base * Basis(e_phi, Vector3.UP, e_rho)
		var mu0 := absf(soleil.dot(n))
		mat_blocs.set_shader_parameter("centre", centre)
		mat_blocs.set_shader_parameter("normale", n)
		mat_blocs.set_shader_parameter("tau_ici", tau_ici)
		# lumière renvoyée par l'anneau autour (côté éclairé ou à travers) : ≈ ϖ/2 × E μ0 × (1 − e^(−2τ))
		mat_blocs.set_shader_parameter("eclairement_anneau", float(an["albedo"]) * 0.5 * eclairement * mu0 * (1.0 - exp(-2.0 * tau_ici)))
		var densite := maxf(tau_ici, 1.0)
		for c in classes:
			var portee := float(c["r"]) * K_DISTANCE / sqrt(densite)
			var mmi: MultiMeshInstance3D = c["mmi"]
			if portee < 1.0 or portee < absf(hauteur) - float(an["epaisseur"]):
				mmi.visible = false
				continue
			pres = maxf(pres, portee * 0.5)
			var bouge := Vector3(s_oeil - float(c["s"]), hauteur - float(c["y"]), rho - float(c["rho"])).length()
			if not bool(c["construit"]) or bouge > 0.3 * portee or absf(float(c["k"]) - portee) > 0.01 * portee:
				_construire(c, s_oeil, rho, hauteur, portee)
			# le paquet de blocs est fixe dans le repère qui tourne : on ne déplace que le paquet
			var d := Vector3(float(c["s"]) - s_oeil, float(c["y"]) - hauteur, float(c["rho"]) - rho)
			mmi.transform = Transform3D(b_loc, b_loc * d)
			mmi.visible = mmi.multimesh.instance_count > 0
			nb_blocs += mmi.multimesh.instance_count
	else:
		for c in classes:
			(c["mmi"] as MultiMeshInstance3D).visible = false
	mat_fond.set_shader_parameter("pres_blocs", pres)


## Fabrique les blocs d'une classe autour de (s, rho, y), coordonnées du repère qui tourne (m).
func _construire(c: Dictionary, s: float, rho: float, y: float, portee: float) -> void:
	c["construit"] = true
	c["s"] = s
	c["rho"] = rho
	c["y"] = y
	c["k"] = portee
	var r_c := float(c["r"])
	var demi := 0.5 * float(an["epaisseur"])
	var cellule := portee
	var t_loc := Anneaux.tau(an, rho)
	var par_m2 := Anneaux.blocs_par_m2(t_loc, r_c)
	var xf := PackedFloat32Array()
	var n := 0
	var i0 := int(floor(s / cellule))
	var j0 := int(floor(rho / cellule))
	for i in range(i0 - 1, i0 + 2):
		for j in range(j0 - 1, j0 + 2):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([graine, int(round(r_c * 1000.0)), i, j])
			var nb := _poisson(rng, par_m2 * cellule * cellule)
			for _k in nb:
				var bs := (i + rng.randf()) * cellule
				var br := (j + rng.randf()) * cellule
				var by := rng.randf_range(-demi, demi)
				var rb := r_c * rng.randf_range(1.0, 2.0)
				var ax := Vector3(rng.randf_range(0.6, 1.0), rng.randf_range(0.5, 0.9), 1.0) * rb
				var rot := Basis(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf() * TAU)
				var d := Vector3(bs - s, by - y, br - rho)
				if d.length() > portee or n >= MAX_PAR_CLASSE:
					continue
				var b := rot * Basis.from_scale(ax)
				var o := Vector3(bs - s, by - y, br - rho)
				xf.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
				n += 1
	var mm: MultiMesh = (c["mmi"] as MultiMeshInstance3D).multimesh
	mm.instance_count = n
	if n > 0:
		mm.buffer = xf


static func _poisson(r: RandomNumberGenerator, m: float) -> int:
	if m > 30.0:
		return maxi(int(round(r.randfn(m, sqrt(m)))), 0)
	var l := exp(-m)
	var k := 0
	var p := 1.0
	while true:
		p *= r.randf()
		if p <= l:
			return k
		k += 1
	return k
