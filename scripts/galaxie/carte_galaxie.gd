extends Control
## LA CARTE DE LA GALAXIE (touche F9 en vol ; fil « Créer la galaxie du jeu », étape 2).
##
## La galaxie vue de son pôle nord, calculée depuis son modèle (galaxie.gd) : l'éclat du disque, des bras et du
## bulbe. On zoome (molette, + / −) de la galaxie entière jusqu'à quelques années-lumière ; de près, les vraies
## étoiles fabriquées par la graine apparaissent, à leur place au temps du jeu, avec leur couleur. Un clic choisit
## une étoile : sa fiche (type, masse, température, distance, étoile double…) et « Choisir comme destination ».
## Glisser avec le bouton gauche déplace la carte. Échap ou F9 ferme. Le vol continue derrière.

signal ferme
signal destination_choisie(id: String)
signal saut_demande(id: String)
signal systeme_demande(id: String)

const Style = preload("res://scripts/atelier/style.gd")
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const Planetes = preload("res://scripts/galaxie/planetes.gd")

## Taille (pixels) et côté (en rayons du disque) de l'image de la galaxie, calculée une fois par graine.
const TAILLE_IMAGE := 160
## En dessous de cette demi-largeur de vue (pc), on dessine les étoiles une par une.
const VUE_ETOILES := 40.0
const ETOILES_MAX := 2500
const LARGEUR_PANNEAU := 340.0

static var _images := {}    # graine → ImageTexture

var galaxie                          # Galaxie
var vaisseau := PackedFloat64Array([0.0, 0.0, 0.0])   # position du vaisseau dans G (pc)
var maison := PackedFloat64Array([0.0, 0.0, 0.0])     # la maison (son étoile) au temps du jeu
var t_annees := 0.0
var destination := ""                # identifiant de l'étoile choisie comme destination
## Vue : centre (pc, plan X-Y de G) et demi-largeur visible (pc).
var centre := Vector2.ZERO
var demi := 20000.0
var etoiles_vues: Array = []         # [{e, p (position au temps du jeu)}]
var choisie: Dictionary = {}
var masse_min_vue := 0.0

var _texture: ImageTexture
var _demi_image := 0.0
var _glisse := false
var _a_bouge := false
var titre: Label
var info: Label
var fiche: Label
var fiche_planetes: Label
var bouton_destination: Button
var bouton_saut: Button
var bouton_systeme: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Style.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_demi_image = galaxie.r_max * 1.15
	_texture = _images.get(galaxie.graine)
	if _texture == null:
		_texture = ImageTexture.create_from_image(galaxie.image_dessus(TAILLE_IMAGE, _demi_image))
		_images[galaxie.graine] = _texture
	demi = _demi_image
	centre = Vector2.ZERO
	_creer_panneau()
	_maj()
	grab_focus.call_deferred()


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
	titre = Style.label("", 18, Color.WHITE)
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(titre)
	info = Style.label("", 13, Style.TEXTE_DOUX)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	for z in [["Galaxie", -1.0], ["1 000 al", 500.0 * Galaxie.ANNEE_LUMIERE_PC], ["50 al", 25.0 * Galaxie.ANNEE_LUMIERE_PC]]:
		var b := Style.bouton(z[0], 13)
		var d: float = z[1]
		b.pressed.connect(func(): zoomer_sur_vaisseau(d))
		h.add_child(b)
	var ici := Style.bouton("Centrer sur le vaisseau", 13)
	ici.pressed.connect(func(): zoomer_sur_vaisseau(demi))
	v.add_child(ici)
	v.add_child(Style.label("ÉTOILE CHOISIE", 12, Style.TEXTE_DOUX))
	fiche = Style.label("Zoome jusqu'à voir les étoiles, puis clique sur l'une d'elles.", 14)
	fiche.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(fiche)
	# les planètes (jusqu'à 10 lignes) : la liste défile si elle ne tient pas
	var defile := ScrollContainer.new()
	defile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(defile)
	fiche_planetes = Style.label("", 12, Style.TEXTE_DOUX)
	fiche_planetes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fiche_planetes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.add_child(fiche_planetes)
	bouton_destination = Style.bouton_principal("Choisir comme destination", 15)
	bouton_destination.disabled = true
	bouton_destination.pressed.connect(choisir_destination)
	v.add_child(bouton_destination)
	bouton_saut = Style.bouton("Saut d'essai vers cette étoile", 14)
	bouton_saut.tooltip_text = "Comme la touche du trou noir : en orbite autour d'elle tout de suite (ce n'est pas un voyage)"
	bouton_saut.disabled = true
	bouton_saut.pressed.connect(func():
		if not choisie.is_empty():
			saut_demande.emit(String(choisie["id"])))
	v.add_child(bouton_saut)
	bouton_systeme = Style.bouton("Voir son système (planètes, lunes)", 14)
	bouton_systeme.disabled = true
	bouton_systeme.pressed.connect(func():
		if not choisie.is_empty():
			systeme_demande.emit(String(choisie["id"])))
	v.add_child(bouton_systeme)
	var aide := Style.label("Molette ou + / − : zoom · glisser : déplacer · clic : choisir une étoile · Échap ou F9 : fermer", 12, Style.TEXTE_DOUX)
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(aide)
	var fermer := Style.bouton("Fermer", 14)
	fermer.pressed.connect(func(): ferme.emit())
	v.add_child(fermer)


## Le jeu donne la position du vaisseau et de la maison (G, pc) et le temps (années depuis le départ).
func placer(p_vaisseau: PackedFloat64Array, p_maison: PackedFloat64Array, t: float) -> void:
	vaisseau = p_vaisseau
	maison = p_maison
	t_annees = t
	if is_inside_tree():
		_maj()


func zoomer_sur_vaisseau(d: float) -> void:
	if d <= 0.0:
		centre = Vector2.ZERO
		demi = _demi_image
	else:
		centre = Vector2(vaisseau[0], vaisseau[1])
		demi = d
	_maj()


## Zoom autour d'un point de l'écran (facteur < 1 : on se rapproche).
func zoomer(facteur: float, ecran := Vector2(-1, -1)) -> void:
	var avant := centre
	if ecran.x >= 0.0:
		avant = ecran_vers_g(ecran)
	var nouveau := clampf(demi * facteur, 2.0 * Galaxie.ANNEE_LUMIERE_PC, _demi_image)
	if ecran.x >= 0.0:
		# garder sous la souris le même point de la galaxie
		centre = avant + (centre - avant) * (nouveau / demi)
	demi = nouveau
	_maj()


func _zone() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(maxf(size.x - LARGEUR_PANNEAU, 10.0), size.y))


func _echelle() -> float:   # pc par pixel
	var z := _zone()
	return 2.0 * demi / maxf(minf(z.size.x, z.size.y), 10.0)


func g_vers_ecran(x: float, y: float) -> Vector2:
	var z := _zone()
	var e := _echelle()
	return z.get_center() + Vector2((x - centre.x) / e, -(y - centre.y) / e)


func ecran_vers_g(s: Vector2) -> Vector2:
	var z := _zone()
	var e := _echelle()
	var d := s - z.get_center()
	return Vector2(centre.x + d.x * e, centre.y - d.y * e)


func _maj() -> void:
	etoiles_vues.clear()
	if demi <= VUE_ETOILES:
		_charger_etoiles()
	var r: Dictionary = galaxie.resume()
	titre.text = String(r["nom"])
	var d_maison := sqrt(pow(vaisseau[0] - maison[0], 2) + pow(vaisseau[1] - maison[1], 2) + pow(vaisseau[2] - maison[2], 2))
	var vue := "%s al de large" % _al(2.0 * demi)
	info.text = "Graine %d · %.0f milliards d'étoiles · %d bras\nVaisseau : %s al du centre, %s de la maison\nVue : %s%s" % [
		galaxie.graine, float(r["etoiles"]) / 1e9, galaxie.bras,
		_al(sqrt(vaisseau[0] * vaisseau[0] + vaisseau[1] * vaisseau[1])), _distance(d_maison), vue,
		("\n%d étoiles (masse ≥ %.1f Soleil)" % [etoiles_vues.size(), masse_min_vue]) if demi <= VUE_ETOILES else ""]
	_maj_fiche()
	queue_redraw()


## Les étoiles de la vue (une boule autour du centre de la vue, toute la hauteur visible) ; si elles sont trop
## nombreuses, on ne garde que les plus grosses (tranches de masse entières : les mêmes étoiles qu'au plus près).
func _charger_etoiles() -> void:
	var c := PackedFloat64Array([centre.x, centre.y, vaisseau[2]])
	var rayon := demi * 1.45
	var n: float = galaxie.densite(c) * 4.0 / 3.0 * PI * pow(rayon, 3.0)
	masse_min_vue = 0.0
	var b := 0
	while n * _part_au_dessus(b) > ETOILES_MAX and b < Galaxie.TRANCHES.size() - 2:
		b += 1
	masse_min_vue = Galaxie.TRANCHES[b]
	for e in galaxie.etoiles_autour(c, rayon, masse_min_vue):
		etoiles_vues.append({"e": e, "p": galaxie.position_etoile(e, t_annees)})


static func _part_au_dessus(b: int) -> float:
	var s := 0.0
	for k in range(b, Galaxie.TRANCHES.size() - 1):
		s += Galaxie.part_tranche(k)
	return s


func _draw() -> void:
	if size.x < 20.0 or size.y < 20.0:
		return
	var z := _zone()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0))
	# l'image de la galaxie (toujours dessous, elle s'efface quand on voit les étoiles une par une)
	var a := g_vers_ecran(-_demi_image, _demi_image)
	var b := g_vers_ecran(_demi_image, -_demi_image)
	var voile := clampf((demi - VUE_ETOILES) / (4.0 * VUE_ETOILES), 0.15, 1.0)
	draw_texture_rect(_texture, Rect2(a, b - a), false, Color(1, 1, 1, voile))
	# les étoiles
	var e := _echelle()
	var etiquettes: Array = []   # noms des vraies étoiles : les plus brillantes d'abord, sans se chevaucher
	for s in etoiles_vues:
		var et: Dictionary = s["e"]
		var p: PackedFloat64Array = s["p"]
		var q := g_vers_ecran(p[0], p[1])
		if not z.grow(4.0).has_point(q):
			continue
		var lum := clampf((12.0 - float(et["magnitude_absolue"])) / 14.0, 0.15, 1.0)
		var col: Color = Galaxie.couleur_temperature(float(et["temperature"]))
		draw_circle(q, 1.0 + 2.5 * lum, Color(col, 0.35 + 0.65 * lum))
		var choisie_ici: bool = not choisie.is_empty() and et["id"] == choisie["id"]
		var proche := sqrt(pow(p[0] - vaisseau[0], 2) + pow(p[1] - vaisseau[1], 2) + pow(p[2] - vaisseau[2], 2)) < 3.5
		if et.get("reelle", false) and not choisie_ici and (float(et["magnitude_absolue"]) < 3.0 or proche) and demi < 3.0 * VUE_ETOILES:
			etiquettes.append([float(et["magnitude_absolue"]), q, String(et["nom"]), col])
		if et["id"] == destination:
			draw_arc(q, 9.0, 0.0, TAU, 24, Style.VERT, 2.0)
		if not choisie.is_empty() and et["id"] == choisie["id"]:
			draw_arc(q, 7.0, 0.0, TAU, 24, Style.SELECTION, 2.0)
			draw_string(get_theme_default_font(), q + Vector2(10, -8), String(et["nom"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.SELECTION)
	etiquettes.sort_custom(func(a, b): return a[0] < b[0])
	var places: Array[Rect2] = []
	var police := get_theme_default_font()
	for et in etiquettes:
		var taille := police.get_string_size(et[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var r := Rect2(et[1] + Vector2(6, 4 - taille.y * 0.8), taille)
		var libre := true
		for autre in places:
			if autre.intersects(r):
				libre = false
				break
		if libre:
			places.append(r)
			draw_string(police, et[1] + Vector2(6, 4), et[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(et[3], 0.8))
	# la maison et le vaisseau
	var m := g_vers_ecran(maison[0], maison[1])
	draw_circle(m, 4.0, Color(1.0, 0.95, 0.6))
	draw_string(get_theme_default_font(), m + Vector2(8, 14), "maison", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.95, 0.6))
	var v := g_vers_ecran(vaisseau[0], vaisseau[1])
	draw_line(v + Vector2(-9, 0), v + Vector2(9, 0), Style.ACCENT, 2.0)
	draw_line(v + Vector2(0, -9), v + Vector2(0, 9), Style.ACCENT, 2.0)
	# échelle
	var barre_pc := _belle_longueur(e * 160.0)
	var y := z.end.y - 24.0
	draw_line(Vector2(24, y), Vector2(24 + barre_pc / e, y), Color.WHITE, 2.0)
	draw_string(get_theme_default_font(), Vector2(24, y - 8), "%s al" % _al(barre_pc), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


static func _belle_longueur(pc: float) -> float:
	var al := pc / Galaxie.ANNEE_LUMIERE_PC
	var p := pow(10.0, floor(log(al) / log(10.0)))
	var m := al / p
	var r := 1.0 if m < 2.0 else (2.0 if m < 5.0 else 5.0)
	return r * p * Galaxie.ANNEE_LUMIERE_PC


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
		if _a_bouge:
			_maj()
		else:
			cliquer(ev.position)
	elif ev is InputEventMouseMotion and _glisse:
		if ev.relative.length() > 0.0:
			_a_bouge = true
			var e := _echelle()
			centre += Vector2(-ev.relative.x * e, ev.relative.y * e)
			queue_redraw()


func _unhandled_key_input(ev: InputEvent) -> void:
	_touche(ev)


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		_touche(ev)


func _touche(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE, KEY_F9:
			get_viewport().set_input_as_handled()
			ferme.emit()
		KEY_KP_ADD, KEY_PLUS, KEY_EQUAL:
			get_viewport().set_input_as_handled()
			zoomer(0.5)
		KEY_KP_SUBTRACT, KEY_MINUS:
			get_viewport().set_input_as_handled()
			zoomer(2.0)


## Choisit l'étoile la plus proche du point de l'écran (à moins de 14 pixels).
func cliquer(ecran: Vector2) -> void:
	var meilleure := {}
	var dmin := 14.0
	for s in etoiles_vues:
		var p: PackedFloat64Array = s["p"]
		var d := g_vers_ecran(p[0], p[1]).distance_to(ecran)
		if d < dmin:
			dmin = d
			meilleure = s["e"]
	if not meilleure.is_empty():
		choisir(meilleure)


func choisir(e: Dictionary) -> void:
	choisie = e
	_maj_fiche()
	queue_redraw()


func _maj_fiche() -> void:
	if choisie.is_empty():
		bouton_destination.disabled = true
		bouton_saut.disabled = true
		bouton_systeme.disabled = true
		return
	bouton_saut.disabled = false
	bouton_systeme.disabled = false
	var e := choisie
	var p: PackedFloat64Array = galaxie.position_etoile(e, t_annees)
	var d := sqrt(pow(p[0] - vaisseau[0], 2) + pow(p[1] - vaisseau[1], 2) + pow(p[2] - vaisseau[2], 2))
	var age := "âge inconnu" if float(e["age"]) < 0.0 else "%s millions d'années" % str(int(round(float(e["age"]) * 1000.0)))
	var txt := "%s%s\n%s, %s Soleil, %.0f K\néclat : %s fois le Soleil · %s\nà %s du vaisseau" % [
		e["nom"], "  (vraie étoile)" if e.get("reelle", false) else "", e["type"], _nombre(float(e["masse"])),
		float(e["temperature"]), _nombre(float(e["luminosite"])), age, _distance(d)]
	if e.has("compagnon"):
		var c: Dictionary = e["compagnon"]
		txt += "\nÉtoile double : %s de %s Soleil à %s UA" % [c["type"], _nombre(float(c["masse"])), _nombre(float(c["separation_ua"]))]
	if e.get("reelle", false):
		txt += "\ncatalogue HYG (Hipparcos, Yale, Gliese)"
	else:
		txt += "\npopulation : %s · inventée par la graine" % Galaxie.NOMS_POPULATIONS[int(e["population"])]
	if e["id"] == destination:
		txt += "\n\n✔ C'est ta destination."
	fiche.text = txt
	fiche_planetes.text = texte_planetes(Planetes.systeme(e, int(galaxie.graine)))
	bouton_destination.disabled = e["id"] == destination


## Les planètes de l'étoile, une ligne chacune (inventées par la graine, déduites par les lois : planetes.gd).
static func texte_planetes(liste: Array) -> String:
	if liste.is_empty():
		return "Aucune planète."
	var lignes := ["%d planète%s (inventées par la graine) :" % [liste.size(), "s" if liste.size() > 1 else ""]]
	for p in liste:
		lignes.append(Planetes.resume(p))
	return "\n".join(lignes)


func choisir_destination() -> void:
	if choisie.is_empty():
		return
	destination = choisie["id"]
	destination_choisie.emit(destination)
	_maj_fiche()
	queue_redraw()


static func _nombre(x: float) -> String:
	if x == 0.0:
		return "0"
	if absf(x) >= 100.0:
		return str(int(round(x)))
	if absf(x) >= 1.0:
		return "%.2f" % x
	return String.num(x, 4)


## Années-lumière, depuis des parsecs, en nombre rond lisible.
static func _al(pc: float) -> String:
	var al := pc / Galaxie.ANNEE_LUMIERE_PC
	if al >= 1000.0:
		var s := str(int(round(al)))
		var t := ""
		while s.length() > 3:
			t = " " + s.substr(s.length() - 3) + t
			s = s.substr(0, s.length() - 3)
		return s + t
	if al >= 10.0:
		return str(int(round(al)))
	return "%.2f" % al


static func _distance(pc: float) -> String:
	var ua := pc * Galaxie.PARSEC / 1.495978707e11
	if ua < 5000.0:
		return "%s UA" % _nombre(ua)
	return "%s al" % _al(pc)
