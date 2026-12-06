extends RefCounted
## LES ANNEAUX DES GÉANTES (fil « Ajouter astéroïdes, ceintures et anneaux », étape C, 06/12/2026).
## Étude : https://claude.ai/artifact/5Wj1jhKr5Y3kpMF2zRCvYh. Choix de Gwenaël : des anneaux DENSES (le vrai
## champ serré de blocs de glace), alors que les ceintures restent vides comme en vrai.
##
## Ce que disent les lois (et que l'on calcule ici, à partir de la graine) :
##  - Un anneau vit SOUS LA LIMITE DE ROCHE : là, la marée de la planète empêche les blocs de se coller en une
##    lune. Pour des blocs de glace (900 kg/m³) : a_R ≈ 2,44 × R_planète × (ρ_planète / ρ_glace)^(1/3).
##    Saturne : 2,23 rayons, et le bord de l'anneau A est à 2,27 rayons.
##  - Trois sortes d'anneaux, comme chez nous :
##      · « glace » (Saturne) : larges, brillants (70 % de la lumière renvoyée), très serrés : épaisseur
##        optique 1 à 5 dans l'anneau B (on ne voit pas à travers). Seulement loin de l'étoile (glace stable).
##      · « étroits » (Uranus) : une dizaine d'anneaux fins de 2 à 100 km, très sombres (2 à 5 %), serrés.
##      · « poussière » (Jupiter, Neptune) : une bande très claire de fine poussière (épaisseur 10⁻⁶ à 10⁻⁵),
##        presque invisible, sauf à contre-jour (la poussière renvoie la lumière vers l'avant).
##  - Les VIDES se calculent par résonance avec les lunes : là où un bloc fait 2 tours pendant qu'une lune en
##    fait 1, elle tire toujours au même endroit et le chasse : a = a_lune × (1/2)^(2/3). (La division de
##    Cassini est la résonance 2:1 avec Mimas.) Les petites lunes cachées dans l'anneau y creusent un
##    sillon (Encke, Keeler). Le bord extérieur est net (résonance d'une lune, ou limite de Roche).
##  - L'anneau est très mince : environ 10 m d'épaisseur pour des centaines de milliers de km de large.
##  - Les blocs vont du cm à une dizaine de m, avec beaucoup plus de petits : n(r) ∝ r⁻³ (Cuzzi 2009).
##    Avec cette loi, chaque « classe » de taille (de r à 2r) cache autant de ciel que les autres.
##
## La fiche des anneaux d'une planète : {genre, r_int, r_ext (m), profil (épaisseur optique, N valeurs de
## r_int à r_ext), albedo, couleur, phase (g de Henyey-Greenstein : < 0 = renvoie vers l'arrière, comme les
## blocs de glace ; > 0 = vers l'avant, comme la poussière), epaisseur (m), masse (kg), vides [...]}.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

const R_TERRE := 6.371e6
const M_TERRE := 5.9722e24
const G_SI := 6.6743e-11
const RHO_GLACE := 900.0
## Nombre de valeurs du profil (assez pour voir un anneau étroit de 5 km sur 30 000 km de large).
const N_PROFIL := 4096
## Épaisseur verticale d'un anneau dense (m) : Saturne, ~10 m (Cassini, occultations d'étoiles).
const EPAISSEUR := 10.0
## Tailles des blocs (rayon, m) : de 1 cm à 5 m, n(r) ∝ r^-3.
const BLOC_MIN := 0.01
const BLOC_MAX := 5.0

const GLACE := "glace"
const ETROITS := "étroits"
const POUSSIERE := "poussière"


## Les anneaux de la planète p (une fiche de planetes.gd), ou {} si elle n'en a pas. Même graine → mêmes
## anneaux. Les géantes en ont toujours (les quatre nôtres en ont) ; les autres jamais.
static func de_planete(p: Dictionary, graine: int) -> Dictionary:
	if p.has("anneaux"):
		return p["anneaux"]
	var res := _calculer(p, graine)
	p["anneaux"] = res
	return res


static func _calculer(p: Dictionary, graine: int) -> Dictionary:
	if bool(p.get("sol", true)) or float(p.get("masse", 0.0)) < 10.0:
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = (absi(String(p.get("nom", "?")).hash()) % 1000000007) * 31 + graine * 7 + 0x414E4E58
	var rp := float(p["rayon"]) * R_TERRE
	var mp := float(p["masse"]) * M_TERRE
	var rho_p := mp / (4.0 / 3.0 * PI * rp * rp * rp)
	var roche := 2.44 * rp * pow(rho_p / RHO_GLACE, 1.0 / 3.0)
	var t_eq := float(p.get("temperature_equilibre", 150.0))
	# la glace d'eau ne tient (des milliards d'années) que loin de l'étoile
	var froide := t_eq < 150.0
	var x := r.randf()
	var genre := POUSSIERE
	if froide and x < 0.45:
		genre = GLACE
	elif froide and x < 0.75:
		genre = ETROITS
	var a := {"genre": genre, "roche": roche, "rayon_planete": rp, "epaisseur": EPAISSEUR, "vides": []}
	var lunes: Array = p.get("lunes", [])
	match genre:
		GLACE:
			a["r_ext"] = minf(roche * r.randf_range(0.96, 1.02), 2.6 * rp)
			a["r_int"] = rp * r.randf_range(1.15, 1.3)
			a["albedo"] = r.randf_range(0.5, 0.75)
			# glace un peu salie (Saturne : beige ; plus propre, plus blanche)
			var sale := r.randf_range(0.0, 1.0)
			a["couleur"] = Vector3(1.0, 0.93 - 0.08 * sale, 0.84 - 0.18 * sale)
			a["phase"] = -0.3
		ETROITS:
			a["r_ext"] = minf(roche * r.randf_range(0.85, 1.0), 2.4 * rp)
			a["r_int"] = rp * r.randf_range(1.5, 1.7)
			a["albedo"] = r.randf_range(0.02, 0.05)
			a["couleur"] = Vector3(0.9, 0.9, 0.95)
			a["phase"] = -0.3
		_:
			a["r_int"] = rp * r.randf_range(1.3, 1.6)
			a["r_ext"] = minf(a["r_int"] * r.randf_range(1.06, 1.3), roche * 1.2)
			a["albedo"] = r.randf_range(0.03, 0.06)
			a["couleur"] = Vector3(1.0, 0.8, 0.62)   # poussière rougie (Jupiter)
			a["phase"] = 0.7
	a["profil"] = _profil(r, a, lunes)
	# masse : τ ≈ 3 Σ / (4 ρ r_eff) pour des blocs de glace de taille effective ~1 m (Saturne : ~1,5·10¹⁹ kg)
	var masse := 0.0
	var prof: PackedFloat32Array = a["profil"]
	var dr := (float(a["r_ext"]) - float(a["r_int"])) / N_PROFIL
	var r_eff := 1.0 if genre != POUSSIERE else 1.0e-5
	for k in N_PROFIL:
		var rr := float(a["r_int"]) + (k + 0.5) * dr
		masse += 4.0 / 3.0 * RHO_GLACE * r_eff * prof[k] * TAU * rr * dr
	a["masse"] = masse
	return a


## Le profil d'épaisseur optique (combien de lumière l'anneau arrête, vu d'en haut : 1 - e^-τ).
static func _profil(r: RandomNumberGenerator, a: Dictionary, lunes: Array) -> PackedFloat32Array:
	var prof := PackedFloat32Array()
	prof.resize(N_PROFIL)
	var r0 := float(a["r_int"])
	var r1 := float(a["r_ext"])
	var largeur := r1 - r0
	var graine_bruit := r.randi()
	match String(a["genre"]):
		GLACE:
			# trois zones comme Saturne : C (claire, τ ~0,1), B (épaisse, τ 1 à 5), A (τ ~0,5), une division
			var x_cb := r.randf_range(0.25, 0.4)
			var x_ba := r.randf_range(0.62, 0.75)
			var tau_c := r.randf_range(0.05, 0.2)
			var tau_b := r.randf_range(1.2, 3.0)
			var tau_a := r.randf_range(0.4, 0.8)
			for k in N_PROFIL:
				var xx := (k + 0.5) / N_PROFIL
				var t := lerpf(tau_c, tau_b, smoothstep(x_cb - 0.01, x_cb + 0.01, xx))
				t = lerpf(t, tau_a, smoothstep(x_ba - 0.004, x_ba + 0.004, xx))
				# des milliers d'annelets (ondes de densité, instabilités) : bruit à plusieurs échelles
				var b := 0.0
				var amp := 0.35
				var f := 7.0
				for _o in 6:
					b += amp * sin(xx * f * TAU + float(graine_bruit % 1000) * 0.37 * f)
					amp *= 0.7
					f *= 2.3
				t *= maxf(1.0 + b, 0.15)
				prof[k] = t
			# la division principale : à la résonance 2:1 de la lune la plus proche, si elle tombe dedans
			var placee := false
			for l in lunes:
				var a_res := float(l["distance"]) * pow(0.5, 2.0 / 3.0)
				if a_res > r0 + 0.3 * largeur and a_res < r1 - 0.05 * largeur:
					_vide(a, prof, a_res, largeur * r.randf_range(0.02, 0.04), 0.06, "division (résonance 2:1 avec %s)" % String(l.get("nom", "une lune")))
					placee = true
					break
			if not placee:
				_vide(a, prof, r0 + x_ba * largeur, largeur * r.randf_range(0.02, 0.035), 0.06, "division (résonance 2:1 d'une petite lune)")
			# résonances plus faibles des lunes (3:2, 4:3, 5:4…) : sillons étroits
			for l in lunes:
				for pq in [[3, 2], [4, 3], [5, 4], [6, 5]]:
					var a_res := float(l["distance"]) * pow(float(pq[1]) / float(pq[0]), 2.0 / 3.0)
					if a_res > r0 and a_res < r1:
						_vide(a, prof, a_res, largeur * 0.004, 0.3, "onde de la résonance %d:%d avec %s" % [pq[0], pq[1], String(l.get("nom", "une lune"))])
			# une ou deux petites lunes cachées dans la zone A creusent leur sillon (Encke, Keeler)
			for _k in r.randi_range(1, 2):
				var a_m := r0 + r.randf_range(x_ba + 0.08, 0.97) * largeur
				_vide(a, prof, a_m, largeur * r.randf_range(0.002, 0.006), 0.0, "sillon d'une petite lune")
			# bords : l'intérieur s'efface, l'extérieur est net (on adoucit sur deux valeurs)
			for k in N_PROFIL:
				var xx := (k + 0.5) / N_PROFIL
				prof[k] *= smoothstep(0.0, 0.03, xx) * (1.0 - smoothstep(0.997, 1.0, xx))
		ETROITS:
			for k in N_PROFIL:
				prof[k] = 1.0e-4   # un peu de poussière entre les anneaux
			var n := r.randi_range(6, 13)
			for _k in n:
				var c := r0 + r.randf_range(0.02, 0.98) * largeur
				var w := r.randf_range(2.0e3, 1.0e4) * (1.0 if r.randf() < 0.8 else 8.0)   # m (ε d'Uranus : 20 à 100 km)
				var t := r.randf_range(0.3, 2.0)
				var k0 := int((c - w - r0) / largeur * N_PROFIL)
				var k1 := int((c + w - r0) / largeur * N_PROFIL) + 1
				for k in range(maxi(k0, 0), mini(k1, N_PROFIL)):
					var rr := r0 + (k + 0.5) / N_PROFIL * largeur
					var u := absf(rr - c) / w
					prof[k] = maxf(prof[k], t * (1.0 - smoothstep(0.7, 1.0, u)))
		_:
			# bande de poussière : épaisse au milieu, s'éteint vers l'intérieur (la poussière tombe)
			var tau := pow(10.0, r.randf_range(-6.3, -5.0))
			for k in N_PROFIL:
				var xx := (k + 0.5) / N_PROFIL
				prof[k] = tau * smoothstep(0.0, 0.5, xx) * (1.0 - smoothstep(0.92, 1.0, xx)) * (1.0 + 0.2 * sin(xx * 40.0))
	return prof


## Creuse un vide centré en a_res, de demi-largeur w (m), qui garde la part « reste » de l'épaisseur.
static func _vide(a: Dictionary, prof: PackedFloat32Array, a_res: float, w: float, reste: float, nom: String) -> void:
	var r0 := float(a["r_int"])
	var largeur := float(a["r_ext"]) - r0
	var k0 := int((a_res - 2.0 * w - r0) / largeur * N_PROFIL)
	var k1 := int((a_res + 2.0 * w - r0) / largeur * N_PROFIL) + 1
	for k in range(maxi(k0, 0), mini(k1, N_PROFIL)):
		var rr := r0 + (k + 0.5) / N_PROFIL * largeur
		var u := absf(rr - a_res) / w
		prof[k] *= lerpf(reste, 1.0, smoothstep(0.8, 1.3, u))
	(a["vides"] as Array).append({"a": a_res, "largeur": 2.0 * w, "nom": nom})


## Épaisseur optique à la distance d (m) du centre de la planète (0 hors de l'anneau).
static func tau(a: Dictionary, d: float) -> float:
	if a.is_empty():
		return 0.0
	var r0 := float(a["r_int"])
	var r1 := float(a["r_ext"])
	if d <= r0 or d >= r1:
		return 0.0
	var prof: PackedFloat32Array = a["profil"]
	var k := clampi(int((d - r0) / (r1 - r0) * N_PROFIL), 0, N_PROFIL - 1)
	return prof[k]


## Lumière renvoyée par l'anneau, en « I/F » (1 = une feuille blanche parfaite tournée vers l'étoile).
## Diffusion simple dans une couche de blocs (Chandrasekhar ; Cuzzi 1984, utilisé pour Saturne) :
##  - côté éclairé : I/F = ϖ P(α) / 4 × μ0 / (μ0 + μ) × (1 − e^(−τ(1/μ0 + 1/μ)))
##  - côté nuit (la lumière traverse) : I/F = ϖ P(α) / 4 × μ0 / (μ0 − μ) × (e^(−τ/μ0) − e^(−τ/μ))
## μ0, μ = sinus de la hauteur de l'étoile et de l'œil au-dessus du plan de l'anneau ; α = angle de phase.
## Même formule que le dessin (anneaux.gdshader), pour les tests.
static func i_sur_f(a: Dictionary, t: float, mu0: float, mu: float, meme_cote: bool, cos_alpha: float) -> float:
	mu0 = maxf(absf(mu0), 1e-4)
	mu = maxf(absf(mu), 1e-4)
	var g := float(a["phase"])
	var p := (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * (-cos_alpha), 1.5)   # Henyey-Greenstein, angle de diffusion π − α
	var w := float(a["albedo"])
	if meme_cote:
		return w * p / 4.0 * mu0 / (mu0 + mu) * (1.0 - exp(-t * (1.0 / mu0 + 1.0 / mu)))
	if absf(mu0 - mu) < 1e-4:
		return w * p / 4.0 * t / mu * exp(-t / mu)
	return w * p / 4.0 * mu0 / (mu0 - mu) * (exp(-t / mu0) - exp(-t / mu))


## Ce que l'œil voit dans la direction dir (même calcul que anneaux.gdshader, pour le posemètre de l'œil et
## les tests) : [luminance de l'anneau (cd/m²), part du fond cachée (0 à 1), distance (m)] ; [0, 0, INF] si
## le regard ne croise pas l'anneau. q0 = œil par rapport au centre de la planète, n = normale de l'anneau,
## s = direction de l'étoile, e = éclairement de l'étoile (lux). Toutes dans les mêmes axes.
static func vu(a: Dictionary, q0: Vector3, dir: Vector3, n: Vector3, s: Vector3, e: float) -> Array:
	var rien := [0.0, 0.0, INF]
	if a.is_empty():
		return rien
	var h := q0.dot(n)
	var dn := dir.dot(n)
	var mu := maxf(absf(dn), 1e-4)
	var demi := 0.5 * float(a["epaisseur"])
	var t_plan := 0.0
	var tau_vu := 0.0
	var hit := Vector3.ZERO
	if absf(h) > demi:
		if dn * h >= 0.0:
			return rien
		t_plan = -h / dn
		hit = q0 + dir * t_plan
		tau_vu = tau(a, hit.length()) / mu
	else:
		var t_sortie := (signf(dn) * demi - h) / dn if absf(dn) > 1e-6 else 1.0e12
		hit = q0 + dir * minf(0.5 * t_sortie, 1.0e5)
		var tl := tau(a, hit.length())
		tau_vu = tl / float(a["epaisseur"]) * minf(t_sortie, 1.0e8)
		t_plan = minf(float(a["epaisseur"]) / maxf(tl, 1e-3), t_sortie)
		mu = maxf(mu, 0.05)
	if tau_vu <= 0.0:
		return rien
	var sn := s.dot(n)
	var meme := sn * (h if absf(h) > demi else -dn) > 0.0
	var ifs := i_sur_f(a, tau_vu * mu, sn, mu, meme, -s.dot(dir))
	var b := hit.dot(s)
	if b < 0.0 and hit.length_squared() - b * b < float(a["rayon_planete"]) ** 2:
		ifs = 0.0
	var lum := ifs * e / PI * (a["couleur"] as Vector3).dot(Vector3(0.2126, 0.7152, 0.0722))
	return [lum, 1.0 - exp(-tau_vu), t_plan]


## Combien de blocs de rayon r (m) par m² d'anneau, pour la classe [r, 2r[, avec une épaisseur optique t :
## chaque classe porte la même part de τ (loi en r⁻³), τ_classe = t / nombre de classes.
static func blocs_par_m2(t: float, r: float) -> float:
	var classes := log(BLOC_MAX / BLOC_MIN) / log(2.0)
	return t / classes / (PI * r * r * 2.0)   # aire moyenne d'un bloc de la classe ≈ π (√2 r)²


static func _part(x: float) -> String:
	if x >= 0.01:
		return Planetes._court(x)
	var e := int(floor(log(maxf(x, 1e-30)) / log(10.0)))
	return ("%.1f·10^%d" % [x / pow(10.0, e), e]).replace(".", ",")


## Le texte de la fiche.
static func fiche(a: Dictionary) -> String:
	if a.is_empty():
		return ""
	var rp := float(a["rayon_planete"])
	var nom := {GLACE: "anneaux de glace, larges et brillants (comme Saturne)",
		ETROITS: "anneaux étroits et sombres (comme Uranus)",
		POUSSIERE: "anneau de fine poussière, presque invisible sauf à contre-jour (comme Jupiter)"}
	var tmax := 0.0
	for v in (a["profil"] as PackedFloat32Array):
		tmax = maxf(tmax, v)
	var l := []
	l.append(String(nom[a["genre"]]))
	l.append("de %s à %s km du centre (%s à %s rayons de la planète)" % [Planetes._milliers(float(a["r_int"]) / 1000.0),
		Planetes._milliers(float(a["r_ext"]) / 1000.0), Planetes._court(float(a["r_int"]) / rp), Planetes._court(float(a["r_ext"]) / rp)])
	l.append("limite de Roche (glace) : %s rayons" % Planetes._court(float(a["roche"]) / rp))
	if String(a["genre"]) != POUSSIERE:
		l.append("épaisseur : ~%d m ; blocs de glace de 1 cm à 10 m" % int(a["epaisseur"]))
	l.append("épaisseur optique la plus forte : %s (%d %% de la lumière arrêtée)" % [Planetes._court(tmax), int(round(100.0 * (1.0 - exp(-tmax))))])
	var m := float(a["masse"])
	var ex := int(floor(log(maxf(m, 1.0)) / log(10.0)))
	l.append(("masse : %.1f·10^%d kg (%s de notre Lune)" % [m / pow(10.0, ex), ex, _part(m / 7.342e22)]).replace(".", ","))
	for v in a["vides"]:
		if not String(v["nom"]).begins_with("onde"):
			l.append("%s à %s km (%s km de large)" % [v["nom"], Planetes._milliers(float(v["a"]) / 1000.0), Planetes._milliers(float(v["largeur"]) / 1000.0)])
	return "\n".join(l)
