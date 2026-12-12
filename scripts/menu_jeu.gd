extends Control
## MENU DU VOL (Échap, 11/12/2026) : le vol s'arrête pendant qu'il est ouvert.
##   Reprendre · Paramètres · Relancer le vol · Retour à l'atelier · Accueil · Commandes (F2)
## Quitter le vol l'enregistre d'abord (« Reprendre le vol » à l'accueil le relance là où il était).

signal ferme

const EcranParametres = preload("res://scripts/ecran_parametres.gd")
const Style = preload("res://scripts/atelier/style.gd")

var jeu                              # le nœud du jeu (jeu.gd)
var ecran_parametres: Control = null
var boite: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Style.theme()
	var fond := ColorRect.new()
	fond.color = Color(0.0, 0.0, 0.0, 0.45)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	boite = PanelContainer.new()
	boite.set_anchors_preset(Control.PRESET_CENTER)
	boite.grow_horizontal = Control.GROW_DIRECTION_BOTH
	boite.grow_vertical = Control.GROW_DIRECTION_BOTH
	boite.custom_minimum_size = Vector2(380, 0)
	boite.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.4), 8, 18.0))
	add_child(boite)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	boite.add_child(v)
	var titre := Style.label("VOL EN PAUSE", 20, Color.WHITE)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(titre)
	var reprendre := Style.bouton_principal("▶  Reprendre (Échap)", 18)
	reprendre.pressed.connect(fermer)
	v.add_child(reprendre)
	for b in [["Paramètres", ouvrir_parametres],
			["Relancer le vol (même départ)", jeu_quitter.bind("relancer")],
			["Retour à l'atelier", jeu_quitter.bind("atelier")],
			["Accueil", jeu_quitter.bind("accueil")],
			["Commandes (touches, manette)", ouvrir_commandes]]:
		var bt := Style.bouton(String(b[0]), 16)
		bt.custom_minimum_size = Vector2(0, 40)
		bt.pressed.connect(b[1])
		v.add_child(bt)
	var note := Style.label("En quittant, le vol est enregistré : « Reprendre le vol » à l'accueil le relance.", 13, Style.TEXTE_DOUX)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(340, 0)
	v.add_child(note)


## Échap : ferme les paramètres s'ils sont ouverts, sinon le menu.
func retour() -> void:
	if ecran_parametres != null:
		fermer_parametres()
	else:
		fermer()


func fermer() -> void:
	ferme.emit()


func ouvrir_parametres() -> void:
	if ecran_parametres != null:
		return
	ecran_parametres = EcranParametres.new()
	ecran_parametres.en_vol = true
	ecran_parametres.ferme.connect(fermer_parametres)
	if jeu != null:
		ecran_parametres.change.connect(jeu.parametre_change)
	boite.visible = false
	add_child(ecran_parametres)


func fermer_parametres() -> void:
	if ecran_parametres == null:
		return
	ecran_parametres.queue_free()
	ecran_parametres = null
	boite.visible = true


func jeu_quitter(vers: String) -> void:
	if jeu != null:
		jeu.quitter_vol(vers)


func ouvrir_commandes() -> void:
	if jeu == null:
		return
	fermer()
	jeu._ouvrir_ecran_touches()
