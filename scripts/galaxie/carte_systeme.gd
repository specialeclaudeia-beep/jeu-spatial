extends Control
## LA CARTE DU SYSTÈME (touche F10 en vol, ou « Voir son système » sur la carte de la galaxie F9).
## Idée de Gwenaël (06/12) : une grande carte où l'on navigue pour voir toutes les planètes, leurs distances,
## leurs données et leurs lunes.
##
## Le système vu de dessus (de son pôle), à l'heure du jeu : l'étoile, les orbites, les planètes, leurs lunes et
## le vaisseau. Molette ou + / − : zoom (du système entier jusqu'aux lunes d'une planète) ; glisser : déplacer ;
## clic : la fiche d'un astre (à droite) ; la liste des planètes permet d'y aller d'un clic. Le vol continue.
##
## La carte ne connaît que des « corps » (voir corps_galaxie et corps_maison) : nom, parent, période, position par
## rapport au parent (une fonction du temps) et fiche. Les orbites sont calculées une fois à l'ouverture.

signal ferme
## Étape 3 des planètes : « Y aller » sur la fiche d'une planète (saut d'essai, en orbite autour d'elle).
## k = son rang dans la liste des planètes de l'étoile.
signal aller_demande(k: int)

const Style = preload("res://scripts/atelier/style.gd")
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const Planetes = preload("res://scripts/galaxie/planetes.gd")
const Asteroides = preload("res://scripts/galaxie/asteroides.gd")
const Anneaux = preload("res://scripts/galaxie/anneaux.gd")

const UA := 1.495978707e11
const LARGEUR_PANNEAU := 360.0
const POINTS_ORBITE := 120

var nom_systeme := ""
## Les corps : {nom, genre ("etoile" / "planete" / "lune"), parent (indice ou −1), couleur, rayon (m),
## periode (s, 0 = immobile), pos_rel (Callable(t) → PackedFloat64Array, par rapport au parent), fiche (texte)}
var corps: Array = []
var temps := Callable()            # → heure du système (s)
var vaisseau := Callable()         # → position du vaisseau (m, centrée sur l'étoile) ou tableau vide
var normale := Vector3.UP          # pôle du système : on le regarde d'en haut
var centre := Vector2.ZERO         # m, dans le plan de la carte
var demi := UA                     # m, demi-largeur visible
var choisi := -1

var _ex := Vector3.RIGHT
var _ey := Vector3.FORWARD
var _orbites: Array = []           # par corps : PackedVector2Array (relatif au parent, dans le plan) ou vide
var _demi_max := UA
var _glisse := false
var _a_bouge := false
var titre: Label
var info: Label
var fiche: Label
var liste: VBoxContainer
var aller_possible := false        # vrai pour une étoile de la galaxie (ses planètes sont inventées par graine)
var bouton_aller: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Style.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	preparer()
	_creer_panneau()
	_maj_fiche()
	grab_focus.call_deferred()


## Calcule les axes de la carte et les orbites (une fois). Appelé par _ready (et par les tests sans écran).
func preparer() -> void:
	var aide := Vector3.RIGHT if absf(normale.x) < 0.9 else Vector3.UP
	_ex = (aide - normale * aide.dot(normale)).normalized()
	_ey = normale.cross(_ex)
	_orbites.clear()
	var t := _t()
	var loin := 0.0
	for c in corps:
		var pts := PackedVector2Array()
		var per: float = c.get("periode", 0.0)
		if int(c["parent"]) >= 0 and per > 0.0:
			var f: Callable = c["pos_rel"]
			for k in POINTS_ORBITE + 1:
				pts.append(_plan(f.call(t + per * k / POINTS_ORBITE)))
			if int(corps[int(c["parent"])]["parent"]) < 0:
				for q in pts:
					loin = maxf(loin, q.length())
		_orbites.append(pts)
	_demi_max = maxf(loin * 1.25, 1.0e9)
	demi = _demi_max
	centre = Vector2.ZERO


func _t() -> float:
	return float(temps.call()) if temps.is_valid() else 0.0


func _plan(p: PackedFloat64Array) -> Vector2:
	var v := Vector3(p[0], p[1], p[2])
	return Vector2(v.dot(_ex), v.dot(_ey))


## Position (m, centrée sur l'étoile) du corps i au temps t.
func position_corps(i: int, t: float) -> PackedFloat64Array:
	var c: Dictionary = corps[i]
	var f: Callable = c["pos_rel"]
	var p: PackedFloat64Array = f.call(t) if f.is_valid() else PackedFloat64Array([0.0, 0.0, 0.0])
	if int(c["parent"]) >= 0:
		var q := position_corps(int(c["parent"]), t)
		return PackedFloat64Array([p[0] + q[0], p[1] + q[1], p[2] + q[2]])
	return p


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()   # les astres tournent pendant que le vol continue


# =====================================================================
# LE PANNEAU
# =====================================================================
func _creer_panneau() -> void:
	var p := PanelContainer.new()
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -LARGEUR_PANNEAU
	p.add_theme_stylebox_override("panel", Style.boite(Style.FOND, Style.BORD, 0, 14.0))
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	titre = Style.label("Système de %s" % nom_systeme, 18, Color.WHITE)
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(titre)
	info = Style.label("", 13, Style.TEXTE_DOUX)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var tout := Style.bouton("Tout le système", 13)
	tout.pressed.connect(func():
		centre = Vector2.ZERO
		demi = _demi_max
		queue_redraw())
	h.add_child(tout)
	var ici := Style.bouton("Le vaisseau", 13)
	ici.pressed.connect(_centrer_vaisseau)
	h.add_child(ici)
	# la liste des planètes : un bouton chacune
	var defile_liste := ScrollContainer.new()
	defile_liste.custom_minimum_size.y = 150.0
	defile_liste.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(defile_liste)
	liste = VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile_liste.add_child(liste)
	for i in corps.size():
		var c: Dictionary = corps[i]
		if c["genre"] == "lune":
			continue
		var b := Style.bouton(String(c["nom"]), 12)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var k := i
		b.pressed.connect(func(): choisir(k, true))
		liste.add_child(b)
	v.add_child(Style.label("FICHE", 12, Style.TEXTE_DOUX))
	var defile := ScrollContainer.new()
	defile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(defile)
	fiche = Style.label("Clique sur un astre.", 13)
	fiche.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fiche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.add_child(fiche)
	bouton_aller = Style.bouton("Y aller (saut d'essai, en orbite)", 14)
	bouton_aller.visible = false
	bouton_aller.pressed.connect(func():
		if choisi >= 0 and corps[choisi].has("indice_planete"):
			aller_demande.emit(int(corps[choisi]["indice_planete"])))
	v.add_child(bouton_aller)
	var aide := Style.label("Molette ou + / − : zoom · glisser : déplacer · clic : fiche · Échap ou F10 : fermer", 12, Style.TEXTE_DOUX)
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(aide)
	var fermer := Style.bouton("Fermer", 14)
	fermer.pressed.connect(func(): ferme.emit())
	v.add_child(fermer)


## Choisit le corps i ; avec zoom, cadre l'astre et ses lunes.
func choisir(i: int, zoom := false) -> void:
	choisi = i
	if zoom and i >= 0:
		var c: Dictionary = corps[i]
		centre = _plan(position_corps(i, _t()))
		var r := 0.0
		for k in corps.size():
			if int(corps[k]["parent"]) == i:
				for q in _orbites[k]:
					r = maxf(r, q.length())
		if c["genre"] == "etoile":
			centre = Vector2.ZERO
			r = _demi_max / 1.25
		elif c["genre"] == "ceinture":
			centre = Vector2.ZERO
			r = float(c["ceinture"]["a_max"]) * UA
		demi = clampf(r * 1.4 if r > 0.0 else float(c["rayon"]) * 40.0, 2.0e6, _demi_max)
	_maj_fiche()
	queue_redraw()


func _maj_fiche() -> void:
	if fiche == null:
		return
	var n_pl := 0
	var n_lu := 0
	var n_as := 0
	var n_ce := 0
	for c in corps:
		if c["genre"] == "planete":
			n_pl += 1
		elif c["genre"] == "lune":
			n_lu += 1
		elif c["genre"] == "asteroide":
			n_as += 1
		elif c["genre"] == "ceinture":
			n_ce += 1
	info.text = "%d planète%s, %d grosse%s lune%s · vue : %s de large" % [n_pl, "s" if n_pl > 1 else "", n_lu,
		"s" if n_lu > 1 else "", "s" if n_lu > 1 else "", distance_texte(2.0 * demi)]
	if n_ce > 0:
		info.text += "\n%d ceinture%s ou nuage%s d'astéroïdes, %d gros astéroïde%s" % [n_ce, "s" if n_ce > 1 else "",
			"s" if n_ce > 1 else "", n_as, "s" if n_as > 1 else ""]
	if bouton_aller != null:
		bouton_aller.visible = aller_possible and choisi >= 0 and corps[choisi].has("indice_planete")
	if choisi < 0:
		return
	var c: Dictionary = corps[choisi]
	var txt := String(c["nom"]) + "\n" + String(c.get("fiche", ""))
	if c["genre"] == "ceinture":
		fiche.text = txt
		return
	var t := _t()
	var p := position_corps(choisi, t)
	if c["genre"] != "etoile":
		txt += "\nà %s de l'étoile en ce moment" % distance_texte(Vector3(p[0], p[1], p[2]).length())
	var pv: PackedFloat64Array = vaisseau.call() if vaisseau.is_valid() else PackedFloat64Array()
	if pv.size() == 3:
		txt += "\nà %s du vaisseau" % distance_texte(Vector3(p[0] - pv[0], p[1] - pv[1], p[2] - pv[2]).length())
	fiche.text = txt


## Une distance lisible : km, millions de km ou UA.
static func distance_texte(m: float) -> String:
	if m < 1.0e7:
		return "%s km" % Planetes._milliers(m / 1000.0)
	if m < 0.05 * UA:
		return "%s millions de km" % Planetes._court(m / 1.0e9)
	return "%s UA" % Planetes._court(m / UA)


func _centrer_vaisseau() -> void:
	var pv: PackedFloat64Array = vaisseau.call() if vaisseau.is_valid() else PackedFloat64Array()
	if pv.size() == 3:
		centre = _plan(pv)
		demi = minf(demi, 0.05 * UA)
		_maj_fiche()
		queue_redraw()


# =====================================================================
# LE DESSIN
# =====================================================================
func _zone() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(maxf(size.x - LARGEUR_PANNEAU, 10.0), size.y))


func _echelle() -> float:   # m par pixel
	var z := _zone()
	return 2.0 * demi / maxf(minf(z.size.x, z.size.y), 10.0)


func vers_ecran(q: Vector2) -> Vector2:
	var e := _echelle()
	return _zone().get_center() + Vector2((q.x - centre.x) / e, -(q.y - centre.y) / e)


func depuis_ecran(s: Vector2) -> Vector2:
	var e := _echelle()
	var c := _zone().get_center()
	return centre + Vector2((s.x - c.x) * e, -(s.y - c.y) * e)


func _draw() -> void:
	if size.x < 20.0 or size.y < 20.0:
		return
	var z := _zone()
	var e := _echelle()
	var police := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.02))
	var t := _t()
	var ecrans := []
	for i in corps.size():
		ecrans.append(vers_ecran(_plan(position_corps(i, t))))
	var places: Array[Rect2] = []
	_dessiner_ceintures(ecrans, e, t)
	# orbites : celles des lunes seulement quand elles sont assez grandes à l'écran
	for i in corps.size():
		var pts: PackedVector2Array = _orbites[i]
		if pts.is_empty():
			continue
		var par := int(corps[i]["parent"])
		var o: Vector2 = ecrans[par]
		var rayon_ecran := pts[0].length() / e
		if corps[i]["genre"] == "lune" and rayon_ecran < 6.0:
			continue
		var ligne := PackedVector2Array()
		for q in pts:
			ligne.append(o + Vector2(q.x / e, -q.y / e))
		var col: Color = corps[i]["couleur"]
		var fond := 0.15 if corps[i]["genre"] == "asteroide" else 0.35
		draw_polyline(ligne, Color(col, fond if i != choisi else 0.8), 1.0 if i != choisi else 2.0)
	# les astres
	for i in corps.size():
		var c: Dictionary = corps[i]
		var q: Vector2 = ecrans[i]
		if c["genre"] == "ceinture" or not z.grow(20.0).has_point(q):
			continue
		var par := int(c["parent"])
		if c["genre"] == "lune" and par >= 0 and (q - ecrans[par]).length() < 8.0:
			continue   # trop près de sa planète à cette échelle
		var r := maxf(float(c["rayon"]) / e, (2.0 if c["genre"] == "asteroide" else 3.0) if c["genre"] != "etoile" else 6.0)
		var col: Color = c["couleur"]
		draw_circle(q, minf(r, 4000.0), col)
		if i == choisi:
			draw_arc(q, minf(r, 4000.0) + 5.0, 0.0, TAU, 32, Style.SELECTION, 2.0)
		var nom := String(c["nom"]) if c["genre"] != "lune" else String(c["nom"]).get_slice(" ", String(c["nom"]).get_slice_count(" ") - 1)
		var taille := police.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var rect := Rect2(q + Vector2(r + 4.0, -taille.y * 0.5), taille)
		var libre := true
		for autre in places:
			if autre.intersects(rect):
				libre = false
				break
		if libre or i == choisi:
			places.append(rect)
			draw_string(police, q + Vector2(r + 4.0, 4.0), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Style.SELECTION if i == choisi else Color(col.lightened(0.3), 0.9))
	# le vaisseau
	var pv: PackedFloat64Array = vaisseau.call() if vaisseau.is_valid() else PackedFloat64Array()
	if pv.size() == 3:
		var v := vers_ecran(_plan(pv))
		draw_line(v + Vector2(-9, 0), v + Vector2(9, 0), Style.ACCENT, 2.0)
		draw_line(v + Vector2(0, -9), v + Vector2(0, 9), Style.ACCENT, 2.0)
		draw_string(police, v + Vector2(10, -6), "vaisseau", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Style.ACCENT)
	# échelle
	var barre := _belle_longueur(e * 160.0)
	var y := z.end.y - 24.0
	draw_line(Vector2(24, y), Vector2(24 + barre / e, y), Color.WHITE, 2.0)
	draw_string(police, Vector2(24, y - 8), distance_texte(barre), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


static func _belle_longueur(m: float) -> float:
	var p := pow(10.0, floor(log(m) / log(10.0)))
	var k := m / p
	return (1.0 if k < 2.0 else (2.0 if k < 5.0 else 5.0)) * p


# =====================================================================
# SOURIS ET CLAVIER
# =====================================================================
func zoomer(facteur: float, ecran := Vector2(-1, -1)) -> void:
	var avant := centre
	if ecran.x >= 0.0:
		avant = depuis_ecran(ecran)
	var nouveau := clampf(demi * facteur, 2.0e6, _demi_max * 4.0)
	if ecran.x >= 0.0:
		centre = avant + (centre - avant) * (nouveau / demi)
	demi = nouveau
	_maj_fiche()
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoomer(0.8, ev.position)
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoomer(1.25, ev.position)
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			_glisse = true
			_a_bouge = false
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_glisse = false
		if not _a_bouge:
			cliquer(ev.position)
	elif ev is InputEventMouseMotion and _glisse:
		if ev.relative.length() > 0.0:
			_a_bouge = true
			var e := _echelle()
			centre += Vector2(-ev.relative.x * e, ev.relative.y * e)
			queue_redraw()


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE, KEY_F10:
			get_viewport().set_input_as_handled()
			ferme.emit()
		KEY_KP_ADD, KEY_PLUS, KEY_EQUAL:
			get_viewport().set_input_as_handled()
			zoomer(0.5)
		KEY_KP_SUBTRACT, KEY_MINUS:
			get_viewport().set_input_as_handled()
			zoomer(2.0)


## Choisit l'astre le plus proche du point de l'écran (à moins de 16 pixels).
func cliquer(ecran: Vector2) -> void:
	var t := _t()
	var meilleur := -1
	var dmin := 16.0
	for i in corps.size():
		if corps[i]["genre"] == "ceinture":
			continue
		var d := vers_ecran(_plan(position_corps(i, t))).distance_to(ecran)
		if d < dmin:
			dmin = d
			meilleur = i
	if meilleur >= 0:
		choisir(meilleur)


# =====================================================================
# LES CORPS
# =====================================================================
## Une étoile de la galaxie (fiche de galaxie.gd) et ses planètes (planetes.gd), avec leurs lunes.
static func corps_galaxie(e: Dictionary, planetes: Array, ast := {}) -> Array:
	var liste := []
	var t_et := float(e.get("temperature", 5772.0))
	liste.append({"nom": String(e.get("nom", "?")), "genre": "etoile", "parent": -1,
		"couleur": Galaxie.couleur_temperature(t_et), "rayon": float(e.get("rayon", 1.0)) * 6.957e8, "periode": 0.0,
		"pos_rel": func(_t): return PackedFloat64Array([0.0, 0.0, 0.0]),
		"fiche": "%s, %s Soleil, %.0f K\néclat : %s fois le Soleil" % [e.get("type", "?"), Planetes._court(float(e.get("masse", 1.0))),
			t_et, Planetes._court(float(e.get("luminosite", 1.0)))]})
	for kp in planetes.size():
		var p: Dictionary = planetes[kp]
		var ip := liste.size()
		var pp: Dictionary = p
		liste.append({"nom": String(p["nom"]), "genre": "planete", "parent": 0, "couleur": couleur_planete(p),
			"indice_planete": kp,
			"rayon": float(p["rayon"]) * Planetes.R_TERRE, "periode": float(p["periode"]),
			"pos_rel": func(t): return Planetes.position(pp, t), "fiche": Planetes.fiche(p)
				+ ("\n\nANNEAUX : " + Anneaux.fiche(p["anneaux"]) if not (p.get("anneaux", {}) as Dictionary).is_empty() else "")})
		for l in p.get("lunes", []):
			var ll: Dictionary = l
			liste.append({"nom": String(l["nom"]), "genre": "lune", "parent": ip, "couleur": Color(0.75, 0.75, 0.72) if not l["glacee"] else Color(0.8, 0.88, 0.95),
				"rayon": float(l["rayon"]) * Planetes.R_TERRE, "periode": float(l["periode"]),
				"pos_rel": func(t): return Planetes.position_autour(ll, t), "fiche": Planetes.fiche_lune(l)})
	# astéroïdes et ceintures (06/12) : les ceintures sont dessinées en bandes, les gros astéroïdes comme des
	# planètes (on peut y aller : leur rang suit celui des planètes, comme dans reperes.corps())
	for cb in ast.get("ceintures", []):
		var ce: Dictionary = cb
		var ig := -1
		for k in liste.size():
			if int(liste[k].get("indice_planete", -1)) == int(ce["geante"]):
				ig = k
		liste.append({"nom": String(ce["nom"]).substr(0, 1).to_upper() + String(ce["nom"]).substr(1), "genre": "ceinture",
			"parent": 0, "couleur": couleur_ceinture(ce), "rayon": 0.0, "periode": 0.0, "ceinture": ce, "corps_geante": ig,
			"pos_rel": func(_t): return PackedFloat64Array([0.0, 0.0, 0.0]), "fiche": Asteroides.fiche_ceinture(ce)})
	var asts: Array = ast.get("asteroides", [])
	for ka in asts.size():
		var a: Dictionary = asts[ka]
		liste.append({"nom": String(a["nom"]), "genre": "asteroide", "parent": 0, "couleur": couleur_asteroide(a),
			"indice_planete": planetes.size() + ka, "rayon": float(a["rayon"]) * Planetes.R_TERRE, "periode": float(a["periode"]),
			"pos_rel": func(t): return Planetes.position(a, t), "fiche": Asteroides.fiche(a)})
	return liste


static func couleur_ceinture(c: Dictionary) -> Color:
	match String(c["genre"]):
		"kuiper":
			return Color(0.55, 0.7, 0.85)
		"L4", "L5", "hilda":
			return Color(0.75, 0.6, 0.45)
	return Color(0.7, 0.62, 0.52)


static func couleur_asteroide(a: Dictionary) -> Color:
	match String(a["classe"]):
		"S":
			return Color(0.8, 0.68, 0.55)
		"M":
			return Color(0.75, 0.75, 0.8)
		"glace":
			return Color(0.8, 0.85, 0.95)
	return Color(0.55, 0.53, 0.5)


## Les ceintures : des bandes à peine visibles (une vraie ceinture est presque vide), avec leurs trous de
## Kirkwood ; les troyens en deux nuages à 60° de leur géante ; les Hilda en triangle.
func _dessiner_ceintures(ecrans: Array, e: float, _t_: float) -> void:
	var o: Vector2 = ecrans[0]
	for i in corps.size():
		var c: Dictionary = corps[i]
		if c["genre"] != "ceinture":
			continue
		var ce: Dictionary = c["ceinture"]
		var r0 := float(ce["a_min"]) * UA / e
		var r1 := float(ce["a_max"]) * UA / e
		var col: Color = c["couleur"]
		var alpha := 0.16 if i != choisi else 0.35
		var genre := String(ce["genre"])
		var angle_g := 0.0
		var ig := int(c["corps_geante"])
		if ig >= 0:
			var dg: Vector2 = ecrans[ig] - o
			angle_g = atan2(dg.y, dg.x)
		var largeur := maxf(r1 - r0, 1.0)
		if genre == "L4" or genre == "L5":
			# l'écran a l'axe y vers le bas : « devant » (sens de l'orbite) = angle qui diminue à l'écran
			var centre_a := angle_g - float(ce["decalage"])
			draw_arc(o, 0.5 * (r0 + r1), centre_a - 0.35, centre_a + 0.35, 24, Color(col, alpha * 1.6), largeur)
		elif genre == "hilda":
			for k in 3:
				var ca := angle_g + PI / 3.0 + k * TAU / 3.0
				draw_arc(o, 0.5 * (r0 + r1), ca - 0.3, ca + 0.3, 24, Color(col, alpha * 1.6), largeur)
		else:
			draw_arc(o, 0.5 * (r0 + r1), 0.0, TAU, 180, Color(col, alpha), largeur)
			for tr in ce["trous"]:
				var rt := float(tr["a"]) * UA / e
				var lt := maxf(2.0 * float(tr["largeur"]) * UA / e, 1.0)
				draw_arc(o, rt, 0.0, TAU, 180, Color(0.01, 0.012, 0.02, 0.85), lt)
		if i == choisi or r1 - r0 > 30.0 or genre == "principale" or genre == "kuiper":
			var police := get_theme_default_font()
			var lieu := o + Vector2(0.0, -r1 - 4.0)
			if genre == "L4" or genre == "L5":
				var ca := angle_g - float(ce["decalage"])
				lieu = o + Vector2(cos(ca), sin(ca)) * (r1 + 6.0)
			elif genre == "hilda":
				continue
			draw_string(police, lieu, String(c["nom"]), HORIZONTAL_ALIGNMENT_CENTER if genre != "L4" and genre != "L5" else HORIZONTAL_ALIGNMENT_LEFT,
				-1, 12, Color(col.lightened(0.3), 0.8 if i == choisi else 0.55))


static func couleur_planete(p: Dictionary) -> Color:
	match String(p["type"]):
		Planetes.GEANTE_GAZ, Planetes.JUPITER_CHAUD:
			return Color(0.85, 0.7, 0.5)
		Planetes.GEANTE_GLACE, Planetes.MINI_NEPTUNE:
			return Color(0.45, 0.7, 0.9)
		Planetes.TERRE, Planetes.OCEAN:
			return Color(0.3, 0.55, 0.95)
		Planetes.VENUS:
			return Color(0.95, 0.85, 0.55)
		Planetes.GELEE, Planetes.GLACE:
			return Color(0.88, 0.93, 1.0)
		Planetes.LAVE:
			return Color(1.0, 0.45, 0.2)
		Planetes.TITAN:
			return Color(0.9, 0.65, 0.3)
		Planetes.DESERT:
			return Color(0.85, 0.6, 0.4)
	return Color(0.65, 0.62, 0.6)
