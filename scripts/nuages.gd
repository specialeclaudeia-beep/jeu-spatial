extends RefCounted
## LES NUAGES dans le jeu (07/12/2026). Le dessin est dans scripts/lumiere/nuages.gdshaderinc (ciel et
## planète) ; ici, on lui donne ce qu'il lui faut, à chaque image :
##  - deux bruits en 3D (64³, faits une fois au lancement) : un bruit doux (Perlin) et un bruit en boules
##    (Worley) ;
##  - la carte météo, qui vient du VENT de la planète (scripts/physique/vent.gd) : largeur des cellules du
##    climat, vent de surface, et les dépressions et anticyclones (leur centre et leur force) ;
##  - le genre de nuages de la planète : eau (blanc), acide sulfurique (Vénus, jaune pâle, couvert partout),
##    ammoniac (géantes), méthane (Titan), presque rien sur un désert ;
##  - la qualité : nombre de points de calcul le long d'un regard (« -- --nuages-pas 8 », « -- --sans-nuages »).

const Vent = preload("res://scripts/physique/vent.gd")

const PAS_DEFAUT := 16
const TAILLE_BRUIT := 64
const MAX_TOURBILLONS := 2 * Vent.MAX_SYSTEMES

## Genre de nuages par type de planète (scripts/galaxie/planetes.gd) : humidité (0 = aucun nuage, > 1 = couvert
## partout), base et sommet (m au-dessus du sol ou du niveau de 1 bar), couleur des gouttes, extinction (1/m).
const GENRES := {
	"mers et continents": [0.75, 1200.0, 9000.0, Color(1.0, 1.0, 1.0), 0.04],
	"monde-océan": [0.9, 900.0, 10000.0, Color(1.0, 1.0, 1.0), 0.04],
	"désert": [0.15, 2500.0, 7000.0, Color(1.0, 0.97, 0.93), 0.02],
	"planète gelée": [0.3, 800.0, 5000.0, Color(0.97, 0.98, 1.0), 0.015],
	"brûlante comme Vénus": [1.6, 45000.0, 70000.0, Color(1.0, 0.93, 0.75), 0.004],
	"froide et brumeuse (comme Titan)": [0.25, 15000.0, 35000.0, Color(0.95, 0.85, 0.7), 0.01],
	"mini-Neptune": [1.1, 0.0, 30000.0, Color(0.78, 0.9, 1.0), 0.01],
	"géante de glace": [1.1, 0.0, 30000.0, Color(0.75, 0.88, 0.98), 0.01],
	"géante de gaz": [1.2, 0.0, 25000.0, Color(0.98, 0.88, 0.72), 0.01],
	"Jupiter chaud": [1.0, 0.0, 40000.0, Color(0.6, 0.5, 0.45), 0.008],
}

var pas := PAS_DEFAUT
var _textures_pretes := false
var _meteo = null
var _tourbillons_img: Image
var _tourbillons_tex: ImageTexture
var _t_tourbillons := -1.0e30


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if "--sans-nuages" in args:
		pas = 0
	var i := args.find("--nuages-pas")
	if i >= 0 and i + 1 < args.size():
		pas = maxi(int(args[i + 1]), 0)


## Les deux bruits en 3D, qui se répètent sans couture (le motif reprend au bord).
func preparer() -> void:
	if _textures_pretes:
		return
	_textures_pretes = true
	var perlin := FastNoiseLite.new()
	perlin.noise_type = FastNoiseLite.TYPE_PERLIN
	perlin.frequency = 1.0 / 16.0
	perlin.fractal_type = FastNoiseLite.FRACTAL_FBM
	perlin.fractal_octaves = 4
	perlin.seed = 1971
	var worley := FastNoiseLite.new()
	worley.noise_type = FastNoiseLite.TYPE_CELLULAR
	worley.frequency = 1.0 / 10.0
	worley.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	worley.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	worley.fractal_type = FastNoiseLite.FRACTAL_FBM
	worley.fractal_octaves = 3
	worley.seed = 2024
	_g("nuages_perlin", _texture_3d(perlin, false))
	_g("nuages_worley", _texture_3d(worley, true))
	_tourbillons_img = Image.create(MAX_TOURBILLONS, 1, false, Image.FORMAT_RGBAF)
	_tourbillons_tex = ImageTexture.create_from_image(_tourbillons_img)
	_g("nuages_tourbillons", _tourbillons_tex)
	_g("nuages_pas", pas)


func _texture_3d(bruit: FastNoiseLite, inverse: bool) -> ImageTexture3D:
	var n := TAILLE_BRUIT
	var images: Array[Image] = bruit.get_seamless_image_3d(n, n, n, inverse, 0.15, true)
	# niveaux de détail (mipmaps) : de loin, la carte graphique lit la moyenne d'un cube de voxels au lieu d'en
	# tirer un au hasard (sinon les nuages lointains scintillent en points)
	var niveau := PackedByteArray()
	niveau.resize(n * n * n)
	for z in n:
		var im: Image = images[z]
		im.convert(Image.FORMAT_L8)
		var donnees := im.get_data()
		for k in n * n:
			niveau[z * n * n + k] = donnees[k]
	var toutes: Array[Image] = []
	var taille := n
	while true:
		for z in taille:
			toutes.append(Image.create_from_data(taille, taille, false, Image.FORMAT_L8,
				niveau.slice(z * taille * taille, (z + 1) * taille * taille)))
		if taille == 1:
			break
		var t2 := taille / 2
		var suivant := PackedByteArray()
		suivant.resize(t2 * t2 * t2)
		for z in t2:
			for y in t2:
				for x in t2:
					var somme := 0
					for dz in 2:
						for dy in 2:
							for dx in 2:
								somme += niveau[((2 * z + dz) * taille + 2 * y + dy) * taille + 2 * x + dx]
					suivant[(z * t2 + y) * t2 + x] = somme / 8
		niveau = suivant
		taille = t2
	var tex := ImageTexture3D.new()
	var e := tex.create(Image.FORMAT_L8, n, n, n, true, toutes)
	if e != OK:
		push_warning("nuages : texture 3D avec niveaux refusée (%d), sans niveaux" % e)
		tex.create(Image.FORMAT_L8, n, n, n, false, toutes.slice(0, n))
	return tex


## À chaque image : la météo de la planète où l'on est (son vent), et l'heure.
func mettre_a_jour(vaisseau) -> void:
	if not _textures_pretes or pas <= 0:
		return
	var air = vaisseau.atmosphere
	var meteo = air.get("meteo") if air != null and "meteo" in air else null
	if meteo == null:
		return   # dans le vide (lune, espace) : on garde les nuages de la dernière planète (vus de loin)
	var t: float = vaisseau.temps_univers
	if meteo != _meteo:
		_meteo = meteo
		_t_tourbillons = -1.0e30
		var genre: Array = GENRES.get(String(air.get("type_planete")) if "type_planete" in air else "", [0.0, 1000.0, 2000.0, Color.WHITE, 0.0])
		var sommet := minf(float(genre[2]), 0.5 * float(air.HAUT))
		_g("nuages_reglage", Vector4(meteo.n_cellules, float(genre[0]), float(genre[1]), maxf(sommet, float(genre[1]) + 500.0)))
		var c: Color = genre[3]
		_g("nuages_matiere", Vector4(c.r, c.g, c.b, float(genre[4])))
		_g("nuages_vent", Vector4(meteo.u_sol, meteo.phi_cellule, meteo.rayon_tourbillon, 0.0))
	# dépressions et anticyclones : toutes les 20 s (ils bougent lentement)
	if absf(t - _t_tourbillons) > 20.0:
		_t_tourbillons = t
		var liste: Array = meteo.systemes(t)
		var nb := mini(liste.size(), MAX_TOURBILLONS)
		for k in MAX_TOURBILLONS:
			if k < nb:
				var d: Vector3 = liste[k][0]
				_tourbillons_img.set_pixel(k, 0, Color(d.x, d.y, d.z, float(liste[k][1])))
			else:
				_tourbillons_img.set_pixel(k, 0, Color(0, 1, 0, 0))
		_tourbillons_tex.update(_tourbillons_img)
		_g("nuages_vent", Vector4(meteo.u_sol, meteo.phi_cellule, meteo.rayon_tourbillon, float(nb)))
	_g("nuages_temps", fposmod(t, 21600.0 * 40.0))


func _g(nom: StringName, valeur: Variant) -> void:
	RenderingServer.global_shader_parameter_set(nom, valeur)
