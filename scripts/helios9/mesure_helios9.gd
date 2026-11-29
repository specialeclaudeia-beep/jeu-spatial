extends Control
## Mesures de HELIOS-9 (étape G, 29/11/2026) : combien de temps le moteur HEL-Lang prend au jeu, SUR CE PC.
##
## Trois séries, toutes avec le vrai moteur C++ (classe Helios9 de l'extension « lumiere ») :
##   A. Le jeu : l'ordinateur de bord du vaisseau (scripts/helios9/ordinateurs_bord.gd, 29 propulseurs), exactement
##      ce que le jeu fait à chaque image, au temps normal (x1 : 1 tick par image) et au temps accéléré (x100 :
##      100 ticks par image, par petits pas de 2 ticks comme la physique).
##   B. Le moteur seul : 1, 10, 50 et 100 ordinateurs qui font tourner le même programme (ceux du dossier
##      scripts/helios9/mesures/, et le programme d'exemple « tangage »), avec à chaque tick ce que le jeu lit
##      (les lignes écrites et l'état des appareils). C'est la mesure du programme de l'étape G.
##   C. L'écran HELIOS-9 : le bouton TEST (6 ticks par image), en lisant seulement le bilan (« done », étape G)
##      ou tous les événements (avant l'étape G).
## Le temps est celui du processeur pendant l'appel (Time.get_ticks_usec), pas celui de l'image entière.
## Repère : une image à 60 images/s dure 16,7 ms ; tout ce qui reste nettement en dessous laisse la place au jeu.
##
## Lancer : ouvrir scenes/mesure_helios9.tscn dans Godot puis F6 ; ou, en ligne de commande (Windows) :
##   Godot_v4.7.2-stable_win64_console.exe --path "C:\…\jeu spacial" -- --mesure-helios9
## (ajouter --quitter pour fermer Godot à la fin). Le résultat s'affiche à l'écran, dans la console, et il est
## écrit dans user://helios9/mesures-pc.md (Windows : %APPDATA%\Godot\app_userdata\Jeu spatial\helios9\).

const Style = preload("res://scripts/helios9/style_helios9.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Partie = preload("res://scripts/partie.gd")

const DOSSIER_PROGRAMMES := "res://scripts/helios9/mesures"
const TANGAGE := "res://scripts/helios9/programmes/tangage.program"
const FICHIER := "user://helios9/mesures-pc.md"
const DOSSIER_JEU := "user://helios9/mesures_jeu"   # programmes de la série A (jamais le dossier du joueur)
const IMAGE_MS := 1000.0 / 60.0                     # 16,7 ms : une image à 60 images/s
const NOMBRES := [1, 10, 50, 100]
## [nom affiché, fichier] ; « tangage » = le programme d'exemple du jeu.
const PROGRAMMES := [["normal", "normal.program"], ["tangage", "tangage.program"], ["attente", "attente.program"],
	["réseau", "reseau.program"], ["saturé", "sature.program"]]
## La machine des séries B et C : un moteur et les 4 propulseurs du tangage (comme « hel mesure » dans le cloud).
const APPAREILS := {"engine": 200000.0, "nez bas": 6000.0, "nez haut": 6000.0, "queue bas": 6000.0, "queue haut": 6000.0}
const LIGNES_CACHEES := ["machine", "dim"]          # comme le petit cadre du jeu

var ticks := 300                    # ticks mesurés par essai (série B)
var resultats: Array[Dictionary] = []
var _texte: RichTextLabel
var _etat: Label
var _quitter := false
var fini := false
var duree_mesures := 0.0            # s, une fois les mesures finies


# ═══ Les mesures (fonctions statiques : les tests les appellent aussi, en petit) ═══

static func source(fichier: String) -> String:
	if fichier == "tangage.program":
		return FileAccess.get_file_as_string(TANGAGE)
	return FileAccess.get_file_as_string(DOSSIER_PROGRAMMES.path_join(fichier))


static func noms_appareils() -> PackedStringArray:
	var noms := PackedStringArray(APPAREILS.keys())
	noms.sort()
	return noms


## Moyenne, 99e centile (le 3e pire tick sur 300) et pire valeur, en ms (les durées sont en µs).
static func stats(us: PackedFloat64Array) -> Dictionary:
	if us.is_empty():
		return {"moy": 0.0, "p99": 0.0, "max": 0.0}
	var t := us.duplicate()
	t.sort()
	var somme := 0.0
	for v in t:
		somme += v
	var k := mini(t.size() - 1, int(ceil(0.99 * t.size())) - 1)
	return {"moy": somme / t.size() / 1000.0, "p99": t[k] / 1000.0, "max": t[t.size() - 1] / 1000.0}


## Série B : n ordinateurs, chacun sur sa machine, font tourner « texte » (installé partagé, un seul UPLOAD).
## À chaque tick : joystick, tick, puis pour chaque ordinateur ses lignes écrites et l'état de ses appareils.
static func mesurer_moteur(n: int, texte: String, nb_ticks: int, garder_evenements := false) -> Dictionary:
	var m: Object = ClassDB.instantiate("Helios9")
	m.set_events_kept(garder_evenements)
	var noms := noms_appareils()
	for k in n:
		m.add_machine({"name": "ordinateur %d" % (k + 1), "ip": "166.%03d.%03d" % [16 + (k + 1) / 1000, (k + 1) % 1000],
			"devices": noms, "nominal": APPAREILS, "seed": 42 + k})
	var r: Dictionary = m.upload("mesure.program", texte, true, 0)
	var ids: PackedInt32Array = r["computers"]
	var caches := PackedStringArray(LIGNES_CACHEES)
	for id in ids:
		m.take_output(id, false, caches)
	var moteur_us := PackedFloat64Array()
	var total_us := PackedFloat64Array()
	var lignes := 0
	for t in nb_ticks:
		var a := Time.get_ticks_usec()
		m.update_inputs(0, {"joystick": Vector2(500.0 * cos(t * 0.03), 700.0 * sin(t * 0.05))})
		var b := Time.get_ticks_usec()
		m.tick(1)
		var c := Time.get_ticks_usec()
		for id in ids:
			var o: Dictionary = m.take_output(id, false, caches)
			lignes += (o["lines"] as Array).size()
			m.device_states(id, noms)
		var d := Time.get_ticks_usec()
		moteur_us.append(c - b)
		total_us.append(d - a)
	var s_moteur := stats(moteur_us)
	var s_total := stats(total_us)
	return {"serie": "B", "ordinateurs": ids.size(), "ok": bool(r["ok"]) and ids.size() == n,
		"statut": m.status_name(ids[0]) if ids.size() > 0 else "aucun ordinateur", "ticks": nb_ticks,
		"moteur_moy": s_moteur["moy"], "total_moy": s_total["moy"], "total_p99": s_total["p99"], "total_max": s_total["max"],
		"lignes": lignes, "evenements": garder_evenements}


## Série A : l'ordinateur de bord du jeu sur un vrai vaisseau. Par image : le stick, puis avancer() comme le jeu
## (x1 : un pas de 1/60 s ; x100 : 50 pas de 1/30 s, soit 100 ticks).
static func mesurer_jeu(fichier: String, texte: String, images: int, acceleration: int) -> Dictionary:
	_vider(DOSSIER_JEU)
	var w := FileAccess.open(DOSSIER_JEU.path_join(fichier), FileAccess.WRITE)
	w.store_string(texte)
	w.close()
	var v = VaisseauPhysique.new()
	var h = OrdinateursBord.new(v)
	h.dossier = DOSSIER_JEU
	h.lancer()
	var pas := 1 if acceleration <= 1 else acceleration / 2
	var dt := 1.0 / 60.0 if acceleration <= 1 else 1.0 / 30.0
	var us := PackedFloat64Array()
	for i in images:
		var a := Time.get_ticks_usec()
		h.entrees(Vector2(0.5 * cos(i * 0.03), 0.7 * sin(i * 0.05)), PackedStringArray())
		for k in pas:
			h.avancer(dt, v)
		us.append(Time.get_ticks_usec() - a)
	var s := stats(us)
	var res := {"serie": "A", "fichier": fichier, "acceleration": maxi(1, acceleration), "images": images,
		"ticks_par_image": maxi(1, acceleration), "appareils": h.appareils.size(), "ticks": h.ticks,
		"statut": h.statut(fichier), "pilotes": h.pilotes.size(), "evenements_gardes": bool(h.moteur.events_kept()),
		"moy": s["moy"], "p99": s["p99"], "max": s["max"]}
	h.arreter()
	_vider(DOSSIER_JEU)
	DirAccess.remove_absolute(DOSSIER_JEU)
	return res


## Série C : le bouton TEST de l'écran HELIOS-9 (TEST de 600 ticks, 6 ticks par image), en lisant seulement le
## bilan « done » (filtre = true, étape G) ou tous les événements (filtre = false, comme avant).
static func mesurer_test(texte: String, filtre: bool) -> Dictionary:
	var m: Object = ClassDB.instantiate("Helios9")
	var id: int = m.create(texte, {"name": OrdinateursBord.NOM_MACHINE, "ip": OrdinateursBord.IP_MACHINE, "test": true,
		"test_ticks": 600, "devices": noms_appareils(), "nominal": APPAREILS, "exact_devices": true, "seed": 42})
	m.update_inputs(id, {"joystick": Vector2.ZERO})
	m.start(id)
	var types := PackedStringArray(["done"]) if filtre else PackedStringArray()
	var us := PackedFloat64Array()
	var evenements := 0
	var bilan := false
	var i := 0
	while i < 1000:
		var a := Time.get_ticks_usec()
		m.update_inputs(id, {"joystick": Vector2(500.0 * cos(i * 0.03), 700.0 * sin(i * 0.05))})
		m.tick(6)
		var o: Dictionary = m.take_output(id, true, PackedStringArray(), types)
		us.append(Time.get_ticks_usec() - a)
		for e in o["events"]:
			evenements += 1
			bilan = bilan or String(e["type"]) == "done"
		i += 1
		var s: String = m.status_name(id)
		if s != "en marche" and s != "en pause":
			break
	var st := stats(us)
	return {"serie": "C", "filtre": filtre, "images": i, "evenements": evenements, "bilan": bilan,
		"statut": m.status_name(id), "moy": st["moy"], "p99": st["p99"], "max": st["max"]}


static func _vider(chemin: String) -> void:
	if DirAccess.dir_exists_absolute(chemin):
		for f in DirAccess.get_files_at(chemin):
			DirAccess.remove_absolute(chemin.path_join(f))
	else:
		DirAccess.make_dir_recursive_absolute(chemin)


## Ce PC : processeur, carte graphique, Godot, moteur HEL-Lang.
static func machine() -> Dictionary:
	var helios := "absent"
	if OrdinateursBord.disponible():
		helios = String(ClassDB.class_call_static("Helios9", "version"))
	return {"date": Time.get_datetime_string_from_system(false, true), "os": OS.get_name() + " " + OS.get_version(),
		"processeur": OS.get_processor_name(), "coeurs": OS.get_processor_count(),
		"carte": RenderingServer.get_video_adapter_name(), "godot": String(Engine.get_version_info()["string"]),
		"debug": OS.is_debug_build(), "helios": helios}


# ═══ L'écran ═══

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Style.theme()
	var fond := Panel.new()
	fond.add_theme_stylebox_override("panel", Style.boite(Style.BG, Color(0, 0, 0, 0), 0))
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	for cote in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 28 if cote in ["left", "right"] else 22)
	add_child(marge)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	marge.add_child(col)
	var haut := HBoxContainer.new()
	haut.add_theme_constant_override("separation", 12)
	col.add_child(haut)
	haut.add_child(Style.label("HELIOS-9", 22, Style.GREEN, true, true))
	haut.add_child(Style.label("Mesures du moteur HEL-Lang sur ce PC", 18, Style.TITRE, false, true))
	var m := machine()
	col.add_child(Style.label("%s · %s cœurs · %s · Godot %s%s · %s" % [m["processeur"], m["coeurs"], m["carte"], m["godot"],
		" (debug)" if m["debug"] else "", m["helios"]], 12, Style.TEXT_DIM))
	_etat = Style.label("", 13, Style.WARN)
	col.add_child(_etat)
	var cadre := PanelContainer.new()
	cadre.add_theme_stylebox_override("panel", Style.boite(Style.TERMINAL_BG, Style.LINE, Style.RAYON, 16, 12))
	cadre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(cadre)
	_texte = RichTextLabel.new()
	_texte.bbcode_enabled = true
	_texte.scroll_following = true
	_texte.add_theme_font_override("normal_font", Style.police_mono())
	_texte.add_theme_font_override("bold_font", Style.police_mono(true))
	_texte.add_theme_font_size_override("normal_font_size", 13)
	_texte.add_theme_font_size_override("bold_font_size", 13)
	_texte.add_theme_color_override("default_color", Style.TEXT)
	cadre.add_child(_texte)
	col.add_child(Style.label("Repère : une image à 60 images/s dure 16,7 ms. Échap : retour à l'accueil.", 12, Style.TEXT_FAINT))
	if not OrdinateursBord.disponible():
		_etat.text = "La classe Helios9 (C++, extension « lumiere ») n'est pas chargée : rien ne peut être mesuré."
		_etat.add_theme_color_override("font_color", Style.RED)
		fini = true
		_fin_ligne_de_commande()
		return
	_mesurer.call_deferred()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_quitter = true
		if fini:
			Partie.aller_accueil(get_tree())


func _couleur(ms: float) -> String:
	if ms < IMAGE_MS * 0.25:
		return Style.GREEN.to_html(false)
	if ms < IMAGE_MS * 0.6:
		return Style.WARN.to_html(false)
	return Style.RED.to_html(false)


func _ms(v: float) -> String:
	return ("%.3f" % v) if v < 1.0 else ("%.2f" % v)


func _ecrire(bb: String) -> void:
	_texte.append_text(bb + "\n")


## Une pause d'une image entre deux essais : l'écran se met à jour, Échap est lu.
func _respirer(texte: String) -> bool:
	_etat.text = texte
	await get_tree().process_frame
	await get_tree().process_frame
	if _quitter or not is_inside_tree():
		if is_inside_tree():
			Partie.aller_accueil(get_tree())
		return false
	return true


func _mesurer() -> void:
	var debut := Time.get_ticks_msec()
	var vert := Style.GREEN.to_html(false)
	var gris := Style.TEXT_DIM.to_html(false)
	# ── A. le jeu ──
	_ecrire("[b][color=#%s]A. Le jeu : l'ordinateur de bord du vaisseau (ce que le jeu fait à chaque image)[/color][/b]" % vert)
	_ecrire("[color=#%s]programme              temps   ticks/image   moyenne    99 %%      pire    propulseurs commandés[/color]" % gris)
	for essai in [["tangage.program", 1, 600, "tangage"], ["tangage.program", 100, 120, "tangage"], ["sature.program", 1, 600, "saturé"],
			["sature.program", 100, 60, "saturé"]]:
		if not await _respirer("Mesure en cours : le jeu, %s, x%d…" % [essai[0], essai[1]]):
			return
		var r := mesurer_jeu(essai[0], source(essai[0]), essai[2], essai[1])
		r["nom"] = essai[3]
		resultats.append(r)
		_ecrire("%-20s   x%-4d   %5d       [color=#%s]%8s ms[/color] %8s ms %8s ms   %d (%s)" % [r["nom"], r["acceleration"],
			r["ticks_par_image"], _couleur(r["moy"]), _ms(r["moy"]), _ms(r["p99"]), _ms(r["max"]), r["pilotes"], r["statut"]])
	# ── B. le moteur seul ──
	_ecrire("")
	_ecrire("[b][color=#%s]B. Le moteur seul : N ordinateurs, %d ticks (temps d'UN tick, lecture des sorties comprise)[/color][/b]" % [vert, ticks])
	_ecrire("[color=#%s]programme     ordinateurs   moteur     total      99 %%      pire     état[/color]" % gris)
	for p in PROGRAMMES:
		var texte := source(p[1])
		for n in NOMBRES:
			if not await _respirer("Mesure en cours : %s, %d ordinateur%s…" % [p[0], n, "s" if n > 1 else ""]):
				return
			var r := mesurer_moteur(n, texte, ticks)
			r["nom"] = p[0]
			resultats.append(r)
			_ecrire("%-12s  %5d       %8s ms [color=#%s]%8s ms[/color] %8s ms %8s ms   %s" % [p[0], n, _ms(r["moteur_moy"]),
				_couleur(r["total_moy"]), _ms(r["total_moy"]), _ms(r["total_p99"]), _ms(r["total_max"]), r["statut"]])
	if not await _respirer("Mesure en cours : 100 ordinateurs saturés, événements gardés…"):
		return
	var r_ev := mesurer_moteur(100, source("sature.program"), ticks, true)
	r_ev["nom"] = "saturé, événements gardés"
	resultats.append(r_ev)
	_ecrire("[color=#%s]%-12s  %5d       %8s ms %8s ms %8s ms %8s ms   (pour comparer : le jeu les coupe)[/color]" % [gris,
		"saturé + év.", 100, _ms(r_ev["moteur_moy"]), _ms(r_ev["total_moy"]), _ms(r_ev["total_p99"]), _ms(r_ev["total_max"])])
	# ── C. l'écran HELIOS-9 ──
	_ecrire("")
	_ecrire("[b][color=#%s]C. L'écran HELIOS-9 : le bouton TEST (600 ticks, 6 par image), temps d'une image[/color][/b]" % vert)
	_ecrire("[color=#%s]lecture                          images   événements lus   moyenne    99 %%      pire[/color]" % gris)
	for filtre in [true, false]:
		if not await _respirer("Mesure en cours : bouton TEST…"):
			return
		var r := mesurer_test(source("tangage.program"), filtre)
		r["nom"] = "bilan seulement (étape G)" if filtre else "tous les événements (avant)"
		resultats.append(r)
		_ecrire("%-30s   %5d    %8d        [color=#%s]%8s ms[/color] %8s ms %8s ms" % [r["nom"], r["images"], r["evenements"],
			_couleur(r["moy"]), _ms(r["moy"]), _ms(r["p99"]), _ms(r["max"])])
	var duree := (Time.get_ticks_msec() - debut) / 1000.0
	duree_mesures = duree
	var chemin := enregistrer(duree)
	_ecrire("")
	_ecrire("[color=#%s]Fini en %.0f s. Résultat écrit dans %s[/color]" % [vert, duree, ProjectSettings.globalize_path(chemin)])
	_etat.text = "Mesures terminées. Échap : retour à l'accueil."
	_etat.add_theme_color_override("font_color", Style.GREEN)
	fini = true
	print(texte_markdown(duree))
	_fin_ligne_de_commande()


func _fin_ligne_de_commande() -> void:
	if "--quitter" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		get_tree().quit(0 if OrdinateursBord.disponible() else 1)


## Le compte rendu en Markdown (le même que dans user://helios9/mesures-pc.md).
func texte_markdown(duree := -1.0) -> String:
	if duree < 0.0:
		duree = duree_mesures
	var m := machine()
	var l := PackedStringArray()
	l.append("# HELIOS-9 — mesures sur ce PC (%s)" % m["date"])
	l.append("")
	l.append("- Processeur : %s (%d cœurs logiques)" % [m["processeur"], m["coeurs"]])
	l.append("- Carte graphique : %s" % m["carte"])
	l.append("- Système : %s · Godot %s%s · %s" % [m["os"], m["godot"], " (version debug)" if m["debug"] else "", m["helios"]])
	l.append("- Durée des mesures : %.0f s. Repère : une image à 60 images/s = 16,7 ms." % duree)
	l.append("")
	l.append("## A. Le jeu (ordinateur de bord du vaisseau, temps d'une image)")
	l.append("")
	l.append("| programme | temps | ticks par image | moyenne (ms) | 99 % (ms) | pire (ms) | propulseurs commandés | état |")
	l.append("|---|---|---|---|---|---|---|---|")
	for r in resultats:
		if r["serie"] == "A":
			l.append("| %s | x%d | %d | %s | %s | %s | %d | %s |" % [r["nom"], r["acceleration"], r["ticks_par_image"], _ms(r["moy"]),
				_ms(r["p99"]), _ms(r["max"]), r["pilotes"], r["statut"]])
	l.append("")
	l.append("## B. Le moteur seul (temps d'UN tick, %d ticks, lecture des sorties comprise)" % ticks)
	l.append("")
	l.append("| programme | ordinateurs | moteur (ms) | total (ms) | 99 % (ms) | pire (ms) | état |")
	l.append("|---|---|---|---|---|---|---|")
	for r in resultats:
		if r["serie"] == "B":
			l.append("| %s | %d | %s | %s | %s | %s | %s |" % [r["nom"], r["ordinateurs"], _ms(r["moteur_moy"]), _ms(r["total_moy"]),
				_ms(r["total_p99"]), _ms(r["total_max"]), r["statut"]])
	l.append("")
	l.append("## C. L'écran HELIOS-9 (bouton TEST, temps d'une image)")
	l.append("")
	l.append("| lecture | images | événements lus | moyenne (ms) | 99 % (ms) | pire (ms) |")
	l.append("|---|---|---|---|---|---|")
	for r in resultats:
		if r["serie"] == "C":
			l.append("| %s | %d | %d | %s | %s | %s |" % [r["nom"], r["images"], r["evenements"], _ms(r["moy"]), _ms(r["p99"]), _ms(r["max"])])
	return "\n".join(l) + "\n"


func enregistrer(duree := -1.0) -> String:
	DirAccess.make_dir_recursive_absolute(FICHIER.get_base_dir())
	var w := FileAccess.open(FICHIER, FileAccess.WRITE)
	if w != null:
		w.store_string(texte_markdown(duree))
		w.close()
	return FICHIER
