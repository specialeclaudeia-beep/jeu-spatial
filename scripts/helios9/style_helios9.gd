extends RefCounted
## HELIOS-9 (étape F, 29/11/2026) : l'apparence de l'écran de programmation, reprise TELLE QUELLE du modèle web
## d'Arena (helios9/css/*.css). Règle de Gwenaël : même disposition, mêmes couleurs (#111715 fond, #38D66B vert,
## #176B3A vert foncé, #F04444 rouge). Chaque couleur ci-dessous a le nom de sa variable CSS d'Arena.
## Les icônes sont les dessins SVG d'Arena (js/ui/icons.js, index.html), transformés en images par Godot.

# ── Fonds (base.css :root) ──
const BG := Color("#111715")
const PANEL := Color("#151D1A")          # panneaux (colonne de gauche, onglets)
const PANEL_2 := Color("#18211D")        # cartes internes
const PANEL_3 := Color("#1D2723")        # survols, éléments actifs
const EDITOR_BG := Color("#131A17")
const TERMINAL_BG := Color("#0E1412")
const TERMINAL_HEAD := Color("#101815")
const STATUSBAR_BG := Color("#0D1311")
const TOPBAR_HAUT := Color("#171F1C")    # dégradé de la barre du haut
const TOPBAR_BAS := Color("#141C19")
# ── Traits ──
const LINE := Color("#22302A")
const LINE_STRONG := Color("#2F4439")
# ── Verts ──
const GREEN := Color("#38D66B")
const GREEN_STRONG := Color("#4CE084")
const GREEN_DIM := Color("#176B3A")
const GREEN_FAINT := Color("#35A065")
const GREEN_SOFT := Color(56 / 255.0, 214 / 255.0, 107 / 255.0, 0.12)
const GREEN_SOFTER := Color(56 / 255.0, 214 / 255.0, 107 / 255.0, 0.07)
const UPLOAD_BAS := Color("#2FB95C")
const UPLOAD_TEXTE := Color("#062112")
# ── Rouges, avertissements ──
const RED := Color("#F04444")
const RED_SOFT := Color(240 / 255.0, 68 / 255.0, 68 / 255.0, 0.12)
const RED_BORD := Color(240 / 255.0, 68 / 255.0, 68 / 255.0, 0.4)
const STOP_ARME_TEXTE := Color("#2A0505")
const WARN := Color("#E0B15C")
const WARN_SOFT := Color(224 / 255.0, 177 / 255.0, 92 / 255.0, 0.12)
# ── Textes ──
const TEXT := Color("#DCE8E0")
const TEXT_DIM := Color("#93A99E")
const TEXT_FAINT := Color("#5F7267")
const TITRE := Color("#F0F7F1")
const BLEU_PARTAGE := Color("#6FB7D6")
const DOSSIER := Color("#C9B96B")
# ── Éditeur (editor.css) ──
const GUTTER := Color("#7B9184")
const LIGNE_ACTIVE := Color(56 / 255.0, 214 / 255.0, 107 / 255.0, 0.055)
const SELECTION := Color(56 / 255.0, 214 / 255.0, 107 / 255.0, 0.26)
# coloration HEL-Lang (.tok-*)
const TOK_KW := Color("#38D66B")         # mots du langage (commandes)
const TOK_VAR := Color("#35A065")        # sondes, x', y'
const TOK_MACHINE := Color("#C9D6CE")    # appareils
const TOK_NUM := Color("#E8F2EC")
const TOK_STR := Color("#E3CE85")
const TOK_STR_ERR := Color("#F04444")    # chaîne pas fermée
const TOK_COM := Color("#5E7266")        # commentaires
const TOK_OP := Color("#8FA79B")         # opérateurs, parenthèses
const TOK_FN := Color("#7DE3A5")         # frequency(…), min(…)
# ── Terminal (terminal.css .term-*) ──
const TERMINAL := {
	"cmd": Color("#8FE3AC"), "out": Color("#DCE8E0"), "ok": Color("#38D66B"), "err": Color("#F04444"),
	"warn": Color("#E0B15C"), "info": Color("#8FA79B"), "tx": Color("#6FB7D6"), "machine": Color("#C9D6CE"),
	"dim": Color("#5F7267"),
}

# ── Dimensions (base.css) ──
const TOPBAR_H := 52
const STATUSBAR_H := 26
const SIDEBAR_W := 304
const TAB_H := 38
const TERMINAL_H := 208
const TERMINAL_HEAD_H := 32
const RAYON := 6

# ── Polices : celles d'Arena (Segoe UI / Cascadia Mono sous Windows), sinon les plus proches ──
static var _ui: Font = null
static var _mono: Font = null
static var _mono_gras: Font = null
static var _icones := {}


static func police_ui() -> Font:
	if _ui == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Inter", "Roboto", "Helvetica Neue", "DejaVu Sans", "sans-serif"])
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_ui = f
	return _ui


static func police_mono(gras := false) -> Font:
	if gras:
		if _mono_gras == null:
			var g := SystemFont.new()
			g.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "Liberation Mono", "DejaVu Sans Mono", "monospace"])
			g.font_weight = 700
			_mono_gras = g
		return _mono_gras
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "Liberation Mono", "DejaVu Sans Mono", "monospace"])
		_mono = f
	return _mono


## Une boîte (fond, trait, coins arrondis, marges intérieures).
static func boite(fond: Color, bord := Color(0, 0, 0, 0), rayon := RAYON, marge_x := 0.0, marge_y := 0.0, epaisseur := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = bord
	s.set_border_width_all(epaisseur if bord.a > 0.0 else 0)
	s.set_corner_radius_all(rayon)
	s.content_margin_left = marge_x
	s.content_margin_right = marge_x
	s.content_margin_top = marge_y
	s.content_margin_bottom = marge_y
	s.anti_aliasing = true
	return s


## Un trait d'un seul côté (bords des panneaux : border-right, border-top…).
static func bordure(fond: Color, couleur: Color, gauche := 0, haut := 0, droite := 0, bas := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = couleur
	s.border_width_left = gauche
	s.border_width_top = haut
	s.border_width_right = droite
	s.border_width_bottom = bas
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = police_ui()
	t.default_font_size = 13
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	t.set_stylebox("normal", "LineEdit", boite(TERMINAL_BG, LINE_STRONG, 5, 10.0, 6.0))
	t.set_stylebox("focus", "LineEdit", boite(TERMINAL_BG, GREEN, 5, 10.0, 6.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", GREEN)
	t.set_color("selection_color", "LineEdit", SELECTION)
	t.set_font("font", "LineEdit", police_mono())
	t.set_font_size("font_size", "LineEdit", 12)
	t.set_stylebox("panel", "TooltipPanel", boite(PANEL_2, LINE_STRONG, 4, 8.0, 5.0))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 12)
	t.set_stylebox("panel", "PopupMenu", boite(PANEL_3, LINE_STRONG, 4, 4.0, 4.0))
	t.set_stylebox("hover", "PopupMenu", boite(GREEN_SOFT, Color(0, 0, 0, 0), 3))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GREEN)
	t.set_font("font", "PopupMenu", police_mono())
	t.set_font_size("font_size", "PopupMenu", 11)
	# barres de défilement fines (base.css : 10 px, pouce #2A3A32)
	for genre in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", genre, boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 1.0, 1.0))
		t.set_stylebox("grabber", genre, boite(Color("#2A3A32"), Color(0, 0, 0, 0), 4, 3.0, 3.0))
		t.set_stylebox("grabber_highlight", genre, boite(Color("#3A5044"), Color(0, 0, 0, 0), 4, 3.0, 3.0))
		t.set_stylebox("grabber_pressed", genre, boite(Color("#3A5044"), Color(0, 0, 0, 0), 4, 3.0, 3.0))
		t.set_stylebox("scroll_focus", genre, StyleBoxEmpty.new())
	t.set_constant("separation", "VBoxContainer", 0)
	t.set_constant("separation", "HBoxContainer", 0)
	return t


static func label(texte: String, taille := 13, couleur := TEXT, mono := false, gras := false) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	if mono:
		l.add_theme_font_override("font", police_mono(gras))
	elif gras:
		var f := FontVariation.new()
		f.base_font = police_ui()
		f.variation_embolden = 0.6
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Les petites étiquettes de section d'Arena (.side-label) : 10 px, gras, majuscules espacées, couleur faible.
static func etiquette(texte: String, taille := 10, couleur := TEXT_FAINT) -> Label:
	return espace(label(texte.to_upper(), taille, couleur, false, true)) as Label


## « letter-spacing » de la page web (majuscules espacées d'Arena) : un espace en pixels entre les lettres, posé
## sur la police du nœud (FontVariation.spacing_glyph). Appliqué quand le nœud entre dans l'arbre, pour garder la
## police choisie par le nœud (mono, grasse…) quel que soit l'ordre des réglages.
static func espace(c: Control, px := 1) -> Control:
	if c.is_node_ready():
		_poser_espace(c, px)
	else:
		c.ready.connect(_poser_espace.bind(c, px), CONNECT_ONE_SHOT)
	return c


static func _poser_espace(c: Control, px: int) -> void:
	var base: Font = c.get_theme_font("font")   # la police propre au nœud si elle est donnée, sinon celle du thème
	var f: FontVariation
	if base is FontVariation:
		f = (base as FontVariation).duplicate()
	else:
		f = FontVariation.new()
		f.base_font = base
	f.spacing_glyph = px
	c.add_theme_font_override("font", f)


## Bouton de la barre du haut (.tb-btn) : TEST, UPLOAD, RUN, STOP, ADD NEW FILE, FERMER.
## genre : "test", "upload", "stop", "ghost", "stop_arme".
static func styler_bouton_haut(b: Button, genre: String) -> void:
	var fond := Color(0, 0, 0, 0)
	var bord := LINE_STRONG
	var texte := TEXT_DIM
	var fond_survol := PANEL_3
	var bord_survol := TEXT_DIM
	var texte_survol := TEXT
	match genre:
		"test":
			fond = GREEN_SOFTER
			bord = GREEN_DIM
			texte = GREEN
			fond_survol = GREEN_SOFT
			bord_survol = GREEN
			texte_survol = GREEN
		"upload":
			fond = GREEN
			bord = UPLOAD_BAS
			texte = UPLOAD_TEXTE
			fond_survol = GREEN_STRONG
			bord_survol = GREEN_STRONG
			texte_survol = UPLOAD_TEXTE
		"stop":
			bord = RED_BORD
			texte = RED
			fond_survol = RED_SOFT
			bord_survol = RED
			texte_survol = RED
		"stop_arme":
			fond = RED
			bord = RED
			texte = STOP_ARME_TEXTE
			fond_survol = RED.lightened(0.1)
			bord_survol = RED
			texte_survol = STOP_ARME_TEXTE
	var normal := boite(fond, bord, RAYON, 14.0, 0.0)
	if genre == "upload":
		normal.shadow_color = Color(23 / 255.0, 107 / 255.0, 58 / 255.0, 0.45)
		normal.shadow_size = 6
		normal.shadow_offset = Vector2(0, 2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", boite(fond_survol, bord_survol, RAYON, 14.0, 0.0))
	b.add_theme_stylebox_override("pressed", boite(fond_survol, bord_survol, RAYON, 14.0, 0.0))
	b.add_theme_stylebox_override("hover_pressed", boite(fond_survol, bord_survol, RAYON, 14.0, 0.0))
	# :disabled { opacity: .38 } : même boîte, plus pâle (le bouton entier est rendu transparent par modulate)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for etat in ["font_color", "font_disabled_color", "font_focus_color"]:
		b.add_theme_color_override(etat, texte)
	for etat in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(etat, texte_survol)
	for etat in ["icon_normal_color", "icon_disabled_color", "icon_focus_color"]:
		b.add_theme_color_override(etat, texte)
	for etat in ["icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(etat, texte_survol)


static func bouton_haut(texte: String, icone_nom: String, genre: String) -> Button:
	var b := Button.new()
	b.text = texte
	espace(b)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", police_mono(true))
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_constant_override("h_separation", 8)
	if icone_nom != "":
		b.icon = icone(icone_nom, Color.WHITE, 15)
	styler_bouton_haut(b, genre)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


## Petit bouton à icône (.icon-btn : 26 × 26, gris, vert au survol).
static func bouton_icone(icone_nom: String, aide: String, taille := 26, icone_taille := 15) -> Button:
	var b := Button.new()
	b.icon = icone(icone_nom, Color.WHITE, icone_taille)
	b.tooltip_text = aide
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(taille, taille)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = false
	b.add_theme_stylebox_override("normal", boite(Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover", boite(GREEN_SOFTER))
	b.add_theme_stylebox_override("pressed", boite(GREEN_SOFT))
	b.add_theme_stylebox_override("hover_pressed", boite(GREEN_SOFT))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("icon_normal_color", TEXT_DIM)
	b.add_theme_color_override("icon_hover_color", GREEN)
	b.add_theme_color_override("icon_pressed_color", GREEN)
	b.add_theme_color_override("icon_hover_pressed_color", GREEN)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


# ── Icônes : les tracés SVG d'Arena (trait de 1,5, bouts ronds, couleur « currentColor ») ──
const _TRACES := {
	"logo": ['<path fill="none" stroke="C" stroke-width="2" d="M16 3l11.3 6.5v13L16 29 4.7 22.5v-13L16 3z"/><circle cx="16" cy="16" r="3.4" fill="C"/><path stroke="C" stroke-width="1.6" d="M16 8.5v4M16 19.5v4M8.5 16h4M19.5 16h4"/>', 32],
	"test": ['<path fill="C" d="M4.5 2.7v10.6c0 .8.9 1.3 1.6.9l8.2-5.3c.6-.4.6-1.4 0-1.8L6.1 1.8c-.7-.4-1.6.1-1.6.9z"/>', 16],
	"upload": ['<path fill="none" stroke="C" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="M8 11.5V2.5M4.8 6 8 2.8 11.2 6"/><path fill="none" stroke="C" stroke-width="1.8" stroke-linecap="round" d="M2.5 13.5h11"/>', 16],
	"stop": ['<rect x="3.5" y="3.5" width="9" height="9" rx="1.2" fill="C"/>', 16],
	# RUN : la flèche « Relancer » de l'atelier 3D d'Arena (index.html, #atelier-rerun)
	"run": ['<path fill="none" stroke="C" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" d="M13.5 8a5.5 5.5 0 1 1-1.6-3.9M13.7 1.6v3h-3"/>', 16],
	"nouveau": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M9.5 1.5H4.5a1 1 0 0 0-1 1v11a1 1 0 0 0 1 1h7a1 1 0 0 0 1-1V4.5l-3-3z"/><path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M9.5 1.5v3h3M8 7.5v4M6 9.5h4"/>', 16],
	"puce": ['<rect x="7" y="7" width="10" height="10" rx="1.5" fill="none" stroke="C" stroke-width="1.6"/><rect x="10.2" y="10.2" width="3.6" height="3.6" fill="C"/><path stroke="C" stroke-width="1.6" stroke-linecap="round" d="M9.5 4v3M14.5 4v3M9.5 17v3M14.5 17v3M4 9.5h3M4 14.5h3M17 9.5h3M17 14.5h3"/>', 24],
	"fichier": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M9.3 2H4.6a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h6.8a1 1 0 0 0 1-1V4.8L9.3 2z"/><path d="M9.3 2v2.9h3" fill="C" stroke="none" opacity=".65"/>', 16],
	"fichier_plus": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linejoin="round" d="M9.3 1.8H4.6a1 1 0 0 0-1 1v10.4a1 1 0 0 0 1 1h6.8a1 1 0 0 0 1-1V4.5l-3.1-2.7z"/><path stroke="C" stroke-width="1.5" stroke-linecap="round" d="M9.3 1.8v2.8h2.9M8 7.3v4M6 9.3h4"/>', 16],
	"terminal": ['<rect x="1.5" y="2.5" width="13" height="11" rx="1.5" fill="none" stroke="C" stroke-width="1.4"/><path fill="none" stroke="C" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" d="M4.5 6l2.5 2-2.5 2M8 10h3.5"/>', 16],
	"corbeille": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" d="M2.5 4h11M6.5 4V2.5h3V4M4 4l.8 9.2a1.2 1.2 0 0 0 1.2 1.1h4a1.2 1.2 0 0 0 1.2-1.1L12 4"/>', 16],
	"bas": ['<path fill="none" stroke="C" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M4 6.5l4 4 4-4"/>', 16],
	"haut": ['<path fill="none" stroke="C" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M4 9.5l4-4 4 4"/>', 16],
	"chevron": ['<path fill="none" stroke="C" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="M5 6l3 3 3-3"/>', 16],
	"chevron_droite": ['<path fill="none" stroke="C" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="M6 5l3 3-3 3"/>', 16],
	"crayon": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M10.9 2.6a1.35 1.35 0 0 1 1.9 1.9L5.6 12.7l-2.6.7.7-2.6L10.9 2.6z"/>', 16],
	"croix": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" d="M4 4l8 8M12 4l-8 8"/>', 16],
	"moteur": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M3 9.5a5 5 0 0 1 5-5h3l2.5 2v3l-2.5 2H8a5 5 0 0 1-5-5z"/><path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" d="M6.5 12.5v2M11 12.5v2M3 8h-1.5M3 11h-1.5"/>', 16],
	"capteur": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" d="M2.5 11.5a5.5 5.5 0 0 1 11 0"/><path stroke="C" stroke-width="1.6" stroke-linecap="round" d="M8 11.5l3-4"/><circle cx="8" cy="11.5" r="1.2" fill="C"/>', 16],
	"vent": ['<path fill="none" stroke="C" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" d="M2 6h7.5a1.8 1.8 0 1 0-1.8-1.8M2 9.3h10.5a1.8 1.8 0 1 1-1.8 1.8M2 12.6h5"/>', 16],
	"filigrane": ['<path fill="none" stroke="#38D66B" stroke-width="2" opacity=".8" d="M48 6l36.4 21v42L48 90 11.6 69V27L48 6z"/><path fill="none" stroke="#176B3A" stroke-width="1.6" d="M48 22l22.5 13v26L48 74 25.5 61V35L48 22z"/><circle cx="48" cy="48" r="5.5" fill="#38D66B"/>', 96],
}


## L'icône « nom » dessinée en « couleur », carrée de « taille » pixels (gardée en mémoire).
static func icone(nom: String, couleur := Color.WHITE, taille := 16) -> Texture2D:
	var cle := "%s|%s|%d" % [nom, couleur.to_html(), taille]
	if _icones.has(cle):
		return _icones[cle]
	var trace: Array = _TRACES.get(nom, _TRACES["fichier"])
	var cote: int = trace[1]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [
		cote, cote, cote, cote, String(trace[0]).replace('"C"', '"#%s"' % couleur.to_html(false))]
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, float(taille) / float(cote)) == OK:
		tex = ImageTexture.create_from_image(img)
	_icones[cle] = tex
	return tex
