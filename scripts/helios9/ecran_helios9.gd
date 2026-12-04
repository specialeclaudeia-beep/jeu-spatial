extends Control
## HELIOS-9 — l'écran de programmation des ordinateurs du vaisseau (étape F, 29/11/2026).
##
## Un écran à part, comme l'atelier (réponse de Gwenaël du 29/11) : PAS de page web, mais la MÊME disposition et
## les MÊMES couleurs que l'éditeur web d'Arena (helios9/index.html, helios9/css/) :
##   barre du haut   : HELIOS-9, TEST · UPLOAD · RUN · STOP · ADD NEW FILE, liaison, heure, FERMER ;
##   à gauche        : l'ordinateur choisi, ses composants (les propulseurs), les commandes HEL-Lang (clic =
##                     insérer l'exemple), les fichiers ;
##   au centre       : les onglets, l'éditeur (numéros de ligne, coloration lue dans la table des commandes du
##                     moteur C++, lignes fausses en rouge pendant qu'on écrit), le terminal ;
##   en bas          : la barre d'état (ordinateur, fichier, version installée, ligne et colonne, moteur).
## Le langage est entièrement dans le moteur C++ (classe Helios9 de l'extension « lumiere ») : vérifier, tester,
## installer, lancer, arrêter. Cet écran ne fait que montrer et transmettre.
##
## Deux façons de l'ouvrir :
##   - dans le jeu, touche F7 : l'écran se pose par-dessus le vol, qui CONTINUE pendant qu'on écrit (02/12 ; avant : figé, comme l'écran
##     des commandes F2). UPLOAD / RUN / STOP agissent sur le VRAI ordinateur de bord (le même que F6) ;
##   - depuis l'accueil (bouton HELIOS-9) : le vaisseau choisi est au hangar, son ordinateur de bord est hors
##     ligne. On écrit et on essaie (TEST) ; UPLOAD est refusé par le moteur (« hors ligne »), comme dans Arena.
## TEST tourne dans un moteur à part (jamais les vrais ordinateurs), en temps réel (60 ticks par seconde), 10 s au
## plus (la durée du TEST du moteur) ; le stick gauche de la manette est son joystick.

signal ferme

const Style = preload("res://scripts/helios9/style_helios9.gd")
const Coloration = preload("res://scripts/helios9/coloration_hel.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const Partie = preload("res://scripts/partie.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")

const TEST_TICKS := 600               # la durée du TEST du moteur (point 18 du LISEZMOI : 10 s de jeu)
const LIGNES_TERMINAL := 1500         # au-delà, les plus anciennes lignes du terminal partent
const DELAI_VERIF := 0.35             # s sans taper avant de vérifier le programme (lignes rouges)
const ZONE_MORTE := 0.1               # stick de la manette au repos (comme scripts/commandes.gd)
const CLE_ETAT := "helios9_ecran"     # onglets ouverts gardés d'une ouverture à l'autre (métadonnées du moteur)
const TERMINAL_MIN := 90
const VERSION_LANGAGE := "UTF-8"

# ── ce qu'on donne avant d'ajouter l'écran à l'arbre (jeu.gd) ; sinon : ouvert depuis l'accueil ──
var carte_role: Label = null          # « Posé dans l'atelier · tous les propulseurs »
var bord = null                       # OrdinateursBord (celui du jeu en vol, ou un au hangar)
var en_vol := false
var nom_vaisseau := ""

var table := {}                       # la table des commandes du moteur (Helios9.commands_json)
var noms_appareils := PackedStringArray()
var dossier := OrdinateursBord.DOSSIER
var version_moteur := ""
var ouverts := PackedStringArray()    # onglets, dans l'ordre
var actif := ""                       # fichier affiché dans l'éditeur
var tampons := {}                     # fichier → texte de l'éditeur
var enregistres := {}                 # fichier → texte sur le disque
var curseurs := {}                    # fichier → Vector2i(colonne, ligne) du curseur
var diagnostics := {}                 # ligne (0…) → {"type": "err" | "warn", "message"}
var erreurs_terminal := 0             # lignes rouges du terminal depuis qu'il a été effacé
var _verif_dans := -1.0
var _journal_lu := 0
var _bloc_precedent := []             # lignes du dernier tick montré (pour regrouper ce qui se répète)
var _repetitions := 0
var _repetition_affichee := false
var _bloc_tick := -1
var _bloc_courant := []

# ── TEST ──
var moteur_test: Object = null
var test_id := 0
var test_fichier := ""
var test_temps := 0.0
var test_ticks := 0
var test_debut_ms := 0
var test_analyse_ms := 0.0
var test_arrete := false
var test_resultat := {}               # le dernier « done » du moteur
var joystick := Vector2.ZERO          # stick gauche de la manette (−1000…1000), pour le TEST
var joystick_impose = null            # Vector2 : remplace la manette (tests automatiques et captures)

# ── nœuds ──
var bouton_test: Button
var bouton_upload: Button
var bouton_run: Button
var bouton_stop: Button
var bouton_nouveau: Button
var bouton_fermer: Button
var liaison: PanelContainer
var liaison_point: ColorRect
var liaison_texte: Label
var horloge: Label
var carte: PanelContainer
var carte_puce: TextureRect
var statut_point: ColorRect
var statut_texte: Label
var uptime: Label
var choix_ordi: OptionButton
var compte_composants: Label
var liste_composants: VBoxContainer
var composants := {}                  # nom → Label de son état
var panneau_commandes: VBoxContainer
var defile_composants: ScrollContainer
var defile_commandes: ScrollContainer
var bascule_commandes: Button
var arbre_fichiers: VBoxContainer
var lignes_fichiers := {}             # fichier → PanelContainer de sa ligne
var compte_fichiers: Label
var barre_onglets: HBoxContainer
var editeur: CodeEdit
var coloration: Coloration
var separateur_gouttiere: ColorRect
var vide: Control
var zone_editeur: VBoxContainer
var poignee: Control
var panneau_terminal: VBoxContainer
var terminal: RichTextLabel
var badge_erreurs: Label
var bouton_rappel_terminal: Button
var sb_ordi: Label
var sb_chemin: Label
var sb_etat: Label
var sb_installe: Label
var carte_nom: Label
var carte_ip: Label
var sb_curseur: Label
var sb_moteur: Label
var fenetre: Control = null           # fenêtre (modale) ouverte, ou null
var _gouttiere_numeros := -1
var _gouttiere_marque := -1
var _hauteur_terminal := Style.TERMINAL_H
var _tire_poignee := false
var _dernier_etat_boutons := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Style.theme()
	if bord == null:
		_preparer_au_hangar()
	if bord != null and bord.moteur != null:
		dossier = bord.dossier
		noms_appareils = bord.noms_appareils()
		table = JSON.parse_string(String(bord.moteur.commands_json()))
		version_moteur = String(bord.moteur.version())
		moteur_test = ClassDB.instantiate("Helios9")
		bord._preparer_dossier()   # premier passage : le programme d'exemple ; et appareils.txt à jour
	if not (table is Dictionary):
		table = {}
	_creer_interface()
	resized.connect(_ajuster_hauteurs)
	_ajuster_hauteurs()
	_lire_etat()
	_remplir_fichiers()
	# les onglets de la dernière fois (s'ils existent encore), sinon le premier fichier du dossier
	var garde := actif
	for f in ouverts.duplicate():
		if not FileAccess.file_exists(dossier.path_join(f)):
			ouverts.remove_at(ouverts.find(f))
	actif = ""
	if ouverts.is_empty():
		var tous := fichiers()
		if tous.size() > 0:
			ouvrir(tous[0])
		else:
			ouvrir("")
	else:
		for f in ouverts:
			_charger(f)
		ouvrir(garde if ouverts.has(garde) else ouverts[0])
	_ecrire_accueil()
	if bord != null and bord.choisi > 0:
		choisir_ordinateur(bord.choisi)
	_maj_tout()


## Ouvert depuis l'accueil : l'ordinateur de bord du vaisseau choisi, au hangar (hors ligne).
func _preparer_au_hangar() -> void:
	if not OrdinateursBord.disponible():
		return
	var plan = Plan.par_defaut()
	var chemin := Partie.plan_choisi()
	if chemin != Plan.PLAN_PAR_DEFAUT:
		var autre = Plan.new()
		if autre.charger(chemin):
			plan = autre
	nom_vaisseau = String(plan.donnees.get("nom", ""))
	bord = OrdinateursBord.new(VaisseauPhysique.new(plan), false)
	bord.brancher_catalogue(nom_vaisseau)
	en_vol = false


# ═══════════════════════════════════════════════════════════════════════════════════════════
# INTERFACE (la page d'Arena, morceau par morceau)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _creer_interface() -> void:
	var fond := ColorRect.new()
	fond.color = Style.BG
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fond)
	var racine := VBoxContainer.new()
	racine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(racine)
	racine.add_child(_barre_haut())
	var travail := HBoxContainer.new()
	travail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	racine.add_child(travail)
	travail.add_child(_colonne_gauche())
	travail.add_child(_zone_centrale())
	racine.add_child(_barre_etat())


## Les plafonds de la colonne de gauche suivent la hauteur de la fenêtre (Arena : composants 148 px, commandes
## 20 % de la hauteur) ; sur un petit écran (720 px) ils baissent pour que l'explorateur reste visible.
func _ajuster_hauteurs() -> void:
	var h := size.y if size.y > 0.0 else 720.0
	if defile_composants != null:
		defile_composants.custom_minimum_size.y = clampf(roundf(h * 0.14), 84.0, 148.0)
	if defile_commandes != null:
		defile_commandes.custom_minimum_size.y = clampf(roundf(h * 0.2 - 30.0), 84.0, h * 0.2)


# ── barre du haut (topbar.css) ──
func _barre_haut() -> Control:
	var barre := PanelContainer.new()
	barre.custom_minimum_size = Vector2(0, Style.TOPBAR_H)
	barre.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	barre.draw.connect(func():
		var h := barre.size.y
		var n := 8
		for i in n:   # dégradé #171F1C → #141C19
			barre.draw_rect(Rect2(0, h * i / n, barre.size.x, h / n + 1), Style.TOPBAR_HAUT.lerp(Style.TOPBAR_BAS, (i + 0.5) / n))
		barre.draw_rect(Rect2(0, h - 1, barre.size.x, 1), Style.LINE_STRONG)
		# le liseré vert d'Arena, transparent aux deux bouts
		var w := barre.size.x
		var pts := PackedVector2Array([Vector2(0, h - 0.5), Vector2(w * 0.18, h - 0.5), Vector2(w * 0.82, h - 0.5), Vector2(w, h - 0.5)])
		var vert := Color(Style.GREEN, 0.5)
		barre.draw_polyline_colors(pts, PackedColorArray([Color(vert, 0.0), vert, vert, Color(vert, 0.0)]), 1.0))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	barre.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	m.add_child(h)
	# marque
	var marque := HBoxContainer.new()
	marque.add_theme_constant_override("separation", 10)
	marque.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(marque)
	var logo := TextureRect.new()
	logo.texture = Style.icone("logo", Style.GREEN, 26)
	logo.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	logo.custom_minimum_size = Vector2(26, 26)
	marque.add_child(logo)
	var noms := VBoxContainer.new()
	noms.alignment = BoxContainer.ALIGNMENT_CENTER
	noms.add_theme_constant_override("separation", -1)
	marque.add_child(noms)
	noms.add_child(Style.espace(Style.label("HELIOS-9", 15, Style.TITRE, true, true), 3))
	var sous := "Programmation embarquée · " + (nom_vaisseau if nom_vaisseau != "" else "vaisseau")
	noms.add_child(Style.espace(Style.label(sous.to_upper(), 9, Style.TEXT_FAINT)))
	# actions
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(actions)
	bouton_test = Style.bouton_haut("TEST", "test", "test")
	bouton_test.tooltip_text = "Exécuter le programme en mode test (n'installe rien) — Ctrl+Entrée"
	bouton_test.pressed.connect(lancer_test)
	actions.add_child(bouton_test)
	bouton_upload = Style.bouton_haut("UPLOAD", "upload", "upload")
	bouton_upload.tooltip_text = "Installer la version courante sur l'ordinateur de bord (elle démarre tout de suite)"
	bouton_upload.pressed.connect(upload)
	actions.add_child(bouton_upload)
	bouton_run = Style.bouton_haut("RUN", "run", "test")
	bouton_run.tooltip_text = "Relancer depuis le début la version déjà installée (sans nouvelle version)"
	bouton_run.pressed.connect(run)
	actions.add_child(bouton_run)
	bouton_stop = Style.bouton_haut("STOP", "stop", "stop")
	bouton_stop.tooltip_text = "Arrêter l'exécution en cours (le TEST, ou le programme installé de ce fichier)"
	bouton_stop.pressed.connect(stop)
	actions.add_child(bouton_stop)
	var sep := ColorRect.new()
	sep.color = Style.LINE_STRONG
	sep.custom_minimum_size = Vector2(1, 22)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(sep)
	bouton_nouveau = Style.bouton_haut("ADD NEW FILE", "nouveau", "ghost")
	bouton_nouveau.tooltip_text = "Créer un nouveau fichier .program"
	bouton_nouveau.pressed.connect(demander_nouveau_fichier)
	actions.add_child(bouton_nouveau)
	# à droite
	var droite := HBoxContainer.new()
	droite.add_theme_constant_override("separation", 14)
	droite.alignment = BoxContainer.ALIGNMENT_END
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(droite)
	liaison = PanelContainer.new()
	liaison.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sl := Style.boite(Style.PANEL_2, Style.LINE_STRONG, 999, 10.0, 4.0)
	sl.content_margin_left = 8
	sl.content_margin_right = 12
	liaison.add_theme_stylebox_override("panel", sl)
	droite.add_child(liaison)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 7)
	liaison.add_child(lh)
	liaison_point = _point(7)
	lh.add_child(liaison_point)
	liaison_texte = Style.espace(Style.label("", 10, Style.TEXT_DIM, true)) as Label
	lh.add_child(liaison_texte)
	liaison.tooltip_text = "État de la liaison avec l'ordinateur de bord"
	horloge = Style.label("--:--:--", 15, Style.GREEN, true, true)
	horloge.tooltip_text = "Heure du vaisseau (UTC)"
	horloge.custom_minimum_size = Vector2(86, 0)
	horloge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	droite.add_child(horloge)
	bouton_fermer = Style.bouton_haut("FERMER  Échap", "", "test")
	bouton_fermer.custom_minimum_size = Vector2(0, 32)
	bouton_fermer.tooltip_text = "Revenir au vol (Échap ou F7)" if en_vol else "Revenir à l'accueil (Échap)"
	bouton_fermer.pressed.connect(fermer)
	droite.add_child(bouton_fermer)
	return barre


static func _point(taille: int) -> ColorRect:
	var p := ColorRect.new()
	p.custom_minimum_size = Vector2(taille, taille)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# un rond : un petit shader serait plus lourd qu'un dessin, on arrondit avec une boîte dessinée
	p.color = Color(0, 0, 0, 0)
	p.draw.connect(func(): p.draw_circle(p.size * 0.5, p.size.x * 0.5, p.get_meta("couleur", Style.TEXT_FAINT), true, -1.0, true))
	return p


static func _colorer_point(p: ColorRect, c: Color) -> void:
	if p.get_meta("couleur", Color(0, 0, 0, 0)) != c:
		p.set_meta("couleur", c)
		p.queue_redraw()


# ── colonne de gauche (sidebar.css) ──
func _colonne_gauche() -> Control:
	var cadre := PanelContainer.new()
	cadre.custom_minimum_size = Vector2(Style.SIDEBAR_W, 0)
	cadre.add_theme_stylebox_override("panel", Style.bordure(Style.PANEL, Style.LINE, 0, 0, 1, 0))
	cadre.clip_contents = true
	# comme dans Arena : la liste des composants et celle des commandes défilent elles-mêmes (hauteur plafonnée),
	# l'explorateur prend le reste (voir _ajuster_hauteurs : les plafonds suivent la hauteur de la fenêtre)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cadre.add_child(v)
	v.add_child(_bloc_ordinateur())
	v.add_child(_bloc_commandes())
	var f := _bloc_fichiers()
	f.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(f)
	return cadre


func _bloc(marge_haut := 10) -> Array:
	var p := PanelContainer.new()
	var s := Style.bordure(Color(0, 0, 0, 0), Style.LINE, 0, 0, 0, 1)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = marge_haut
	s.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	p.add_child(v)
	return [p, v]


func _bloc_ordinateur() -> Control:
	var b := _bloc()
	var v: VBoxContainer = b[1]
	v.add_child(Style.etiquette("Ordinateur sélectionné"))
	v.add_child(_espace(8))
	carte = PanelContainer.new()
	v.add_child(carte)
	var c := VBoxContainer.new()
	carte.add_child(c)
	var haut := HBoxContainer.new()
	haut.add_theme_constant_override("separation", 10)
	c.add_child(haut)
	carte_puce = TextureRect.new()
	carte_puce.texture = Style.icone("puce", Style.GREEN, 30)
	carte_puce.custom_minimum_size = Vector2(30, 30)
	carte_puce.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	carte_puce.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	haut.add_child(carte_puce)
	var meta := VBoxContainer.new()
	meta.add_theme_constant_override("separation", 2)
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(meta)
	carte_nom = Style.label(OrdinateursBord.NOM_MACHINE.to_upper(), 14, Style.TITRE, true, true)
	meta.add_child(Style.espace(carte_nom))
	carte_role = Style.label(_texte_role(), 10, Style.TEXT_DIM)
	carte_role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_child(carte_role)
	c.add_child(_espace(10))
	var ip := PanelContainer.new()
	ip.add_theme_stylebox_override("panel", Style.boite(Style.TERMINAL_BG, Style.LINE, 4, 9.0, 6.0))
	c.add_child(ip)
	carte_ip = Style.label(OrdinateursBord.IP_MACHINE, 13, Style.GREEN, true)
	ip.add_child(carte_ip)
	c.add_child(_espace(8))
	var etat := HBoxContainer.new()
	etat.add_theme_constant_override("separation", 8)
	c.add_child(etat)
	statut_point = _point(8)
	etat.add_child(statut_point)
	statut_texte = Style.espace(Style.label("", 9, Style.TEXT_DIM, true)) as Label
	statut_texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	etat.add_child(statut_texte)
	uptime = Style.label("", 9, Style.TEXT_FAINT, true)
	etat.add_child(uptime)
	c.add_child(_espace(10))
	c.add_child(Style.etiquette("Calculateur", 9))
	c.add_child(_espace(4))
	choix_ordi = OptionButton.new()
	choix_ordi.focus_mode = Control.FOCUS_NONE
	choix_ordi.clip_text = true
	choix_ordi.fit_to_longest_item = false
	choix_ordi.custom_minimum_size = Vector2(0, 30)
	choix_ordi.tooltip_text = "Les ordinateurs du vaisseau : UPLOAD, RUN et STOP vont sur celui choisi. Chacun voit tous les propulseurs ; ils se parlent avec send … to <adresse>. Marqués ▣ : posés dans l'atelier (pièce « Ordinateur HELIOS-9 »)."
	choix_ordi.item_selected.connect(_choix_ordi_change)
	choix_ordi.add_theme_font_override("font", Style.police_mono())
	choix_ordi.add_theme_font_size_override("font_size", 11)
	for e in ["normal", "hover", "pressed", "focus", "disabled"]:
		choix_ordi.add_theme_stylebox_override(e, Style.boite(Style.PANEL_3, Style.LINE_STRONG if e != "hover" else Style.GREEN_DIM, 4, 8.0, 0.0))
	choix_ordi.add_theme_color_override("font_color", Style.TEXT)
	choix_ordi.add_theme_color_override("font_hover_color", Style.TEXT)
	c.add_child(choix_ordi)
	_remplir_choix_ordi()
	# composants (les appareils de l'ordinateur : les propulseurs)
	v.add_child(_espace(8))
	var tete := HBoxContainer.new()
	v.add_child(tete)
	var et := Style.etiquette("Composants")
	et.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(et)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Style.boite(Style.GREEN_SOFT, Style.GREEN_DIM, 999, 8.0, 1.0))
	tete.add_child(badge)
	compte_composants = Style.label(str(noms_appareils.size() + _noms_capteurs().size()), 9, Style.GREEN, true)
	badge.add_child(compte_composants)
	v.add_child(_espace(6))
	var defile := ScrollContainer.new()
	defile.custom_minimum_size = Vector2(0, 148)
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(defile)
	defile_composants = defile
	liste_composants = VBoxContainer.new()
	liste_composants.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste_composants.add_theme_constant_override("separation", 2)
	defile.add_child(liste_composants)
	for nom in noms_appareils:
		liste_composants.add_child(_ligne_composant(nom))
	for nom in _noms_capteurs():   # étape 10 : les capteurs posés dans l'atelier (ask <nom>)
		liste_composants.add_child(_ligne_composant(nom))
	if noms_appareils.is_empty():
		liste_composants.add_child(Style.label("aucun appareil (la partie C++ n'est pas chargée)", 10, Style.TEXT_FAINT))
	_maj_carte()
	return b[0]


func _ligne_composant(nom: String) -> Control:
	var ligne := Button.new()
	ligne.focus_mode = Control.FOCUS_NONE
	ligne.custom_minimum_size = Vector2(0, 26)
	ligne.add_theme_stylebox_override("normal", Style.boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4))
	ligne.add_theme_stylebox_override("hover", Style.boite(Style.PANEL_2, Style.LINE, 4))
	ligne.add_theme_stylebox_override("pressed", Style.boite(Style.PANEL_3, Style.LINE, 4))
	ligne.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var poussee := float(bord.nominales.get(nom, 0.0)) if bord != null else 0.0
	var capteur := _est_capteur(nom)
	ligne.tooltip_text = "%s : poussée max %s N (sa puissance nominale)\nClic = écrire ce nom dans le programme" % [nom, _nombre(poussee)]
	if capteur:
		ligne.tooltip_text = "%s : capteur posé dans l'atelier (à lire : ask %s)\nClic = écrire ce nom dans le programme" % [nom, nom]
	ligne.pressed.connect(func(): inserer(nom))
	ligne.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 6
	h.offset_right = -6
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Style.icone("capteur" if capteur else ("moteur" if poussee >= 50000.0 else "vent"), Color("#59C98B"), 15)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.custom_minimum_size = Vector2(15, 15)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var n := Style.label(nom, 11, Style.TEXT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(n)
	var e := Style.espace(Style.label("", 9, Style.TEXT_FAINT, true)) as Label
	e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(e)
	composants[nom] = e
	return ligne


func _bloc_commandes() -> Control:
	var b := _bloc(8)
	var v: VBoxContainer = b[1]
	bascule_commandes = Button.new()
	bascule_commandes.flat = true
	bascule_commandes.focus_mode = Control.FOCUS_NONE
	bascule_commandes.icon = Style.icone("chevron", Style.TEXT_FAINT, 13)
	bascule_commandes.text = "COMMANDES HEL-LANG"
	Style.espace(bascule_commandes)
	bascule_commandes.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bascule_commandes.add_theme_font_size_override("font_size", 10)
	bascule_commandes.add_theme_color_override("font_color", Style.TEXT_FAINT)
	bascule_commandes.add_theme_color_override("font_hover_color", Style.TEXT_DIM)
	bascule_commandes.add_theme_constant_override("h_separation", 6)
	for e in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		bascule_commandes.add_theme_stylebox_override(e, StyleBoxEmpty.new())
	var tete := HBoxContainer.new()
	v.add_child(tete)
	bascule_commandes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(bascule_commandes)
	var aide := Style.label("clic = insérer", 9, Style.TEXT_FAINT)
	aide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tete.add_child(aide)
	var defile := ScrollContainer.new()
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defile.custom_minimum_size = Vector2(0, 144)
	v.add_child(defile)
	defile_commandes = defile
	bascule_commandes.pressed.connect(func():
		defile.visible = not defile.visible
		bascule_commandes.icon = Style.icone("chevron" if defile.visible else "chevron_droite", Style.TEXT_FAINT, 13))
	panneau_commandes = VBoxContainer.new()
	panneau_commandes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panneau_commandes.add_theme_constant_override("separation", 6)
	defile.add_child(panneau_commandes)
	var groupes := {}
	var ordre := []
	for c in table.get("commands", []):
		if bool(c.get("error", false)):
			continue   # formes fausses (« send » vide…) : ce ne sont pas des commandes à insérer
		var g := String(c.get("familyLabel", ""))
		if not groupes.has(g):
			groupes[g] = []
			ordre.append(g)
		groupes[g].append(c)
	for g in ordre:
		panneau_commandes.add_child(_groupe_commandes(g, groupes[g]))
	return b[0]


func _groupe_commandes(titre: String, commandes: Array) -> Control:
	var cadre := PanelContainer.new()
	cadre.add_theme_stylebox_override("panel", Style.boite(Style.PANEL, Style.LINE, Style.RAYON))
	var v := VBoxContainer.new()
	cadre.add_child(v)
	var tete := Button.new()
	tete.focus_mode = Control.FOCUS_NONE
	tete.text = titre.to_upper()
	Style.espace(tete)
	tete.icon = Style.icone("chevron", Style.TEXT_DIM, 11)
	tete.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tete.add_theme_constant_override("h_separation", 6)
	tete.add_theme_font_size_override("font_size", 9)
	tete.add_theme_color_override("font_color", Style.TEXT_DIM)
	tete.add_theme_color_override("font_hover_color", Style.TEXT)
	var st := Style.boite(Style.PANEL_2, Color(0, 0, 0, 0), 0, 8.0, 5.0)
	st.corner_radius_top_left = Style.RAYON
	st.corner_radius_top_right = Style.RAYON
	for e in ["normal", "hover", "pressed", "hover_pressed"]:
		tete.add_theme_stylebox_override(e, st)
	tete.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	v.add_child(tete)
	var corps := VBoxContainer.new()
	corps.add_theme_constant_override("separation", 1)
	var mc := MarginContainer.new()
	for cote in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + cote, 4)
	mc.add_child(corps)
	v.add_child(mc)
	tete.pressed.connect(func():
		mc.visible = not mc.visible
		tete.icon = Style.icone("chevron" if mc.visible else "chevron_droite", Style.TEXT_DIM, 11))
	for c in commandes:
		corps.add_child(_ligne_commande(c))
	return cadre


func _ligne_commande(c: Dictionary) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Insérer : %s\n\n%s" % [String(c.get("syntax", "")), String(c.get("example", ""))]
	b.add_theme_stylebox_override("normal", Style.boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4))
	b.add_theme_stylebox_override("hover", Style.boite(Style.GREEN_SOFTER, Style.GREEN_DIM, 4))
	b.add_theme_stylebox_override("pressed", Style.boite(Style.GREEN_SOFT, Style.GREEN_DIM, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 7)
	m.add_theme_constant_override("margin_right", 7)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 4)
	m.add_child(v)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(m)
	var sig := Style.label(String(c.get("syntax", "")), 10, Style.GREEN, true)
	sig.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # (une forme longue passe à la ligne, la colonne garde sa largeur)
	v.add_child(sig)
	var aide := Style.label(String(c.get("help", "")), 9, Style.TEXT_FAINT)
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(aide)
	# la hauteur du bouton suit son texte (le bouton ne la calcule pas lui-même pour un enfant posé à la main)
	m.minimum_size_changed.connect(func(): b.custom_minimum_size.y = m.get_combined_minimum_size().y)
	b.custom_minimum_size.y = 40
	var exemple := String(c.get("example", ""))
	if exemple == "":
		exemple = String(c.get("syntax", ""))
	b.pressed.connect(func(): inserer_exemple(exemple))
	return b


func _bloc_fichiers() -> Control:
	var b := _bloc()
	var p: PanelContainer = b[0]
	(p.get_theme_stylebox("panel") as StyleBoxFlat).border_width_bottom = 0
	p.custom_minimum_size = Vector2(0, 120)
	var v: VBoxContainer = b[1]
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tete := HBoxContainer.new()
	v.add_child(tete)
	var et := Style.etiquette("Fichiers")
	et.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	et.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tete.add_child(et)
	var nouveau := Style.bouton_icone("fichier_plus", "Nouveau fichier .program")
	nouveau.pressed.connect(demander_nouveau_fichier)
	tete.add_child(nouveau)
	v.add_child(_espace(6))
	var section := HBoxContainer.new()
	section.add_theme_constant_override("separation", 6)
	v.add_child(section)
	var ic := TextureRect.new()
	ic.texture = Style.icone("puce", Style.TEXT_FAINT, 12)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	section.add_child(ic)
	var titre := Style.etiquette("Locaux — " + OrdinateursBord.IP_MACHINE, 9)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_child(titre)
	compte_fichiers = Style.espace(Style.label("", 9, Style.TEXT_FAINT, true)) as Label
	section.add_child(compte_fichiers)
	var filet := ColorRect.new()
	filet.color = Style.LINE
	filet.custom_minimum_size = Vector2(0, 1)
	v.add_child(_espace(4))
	v.add_child(filet)
	v.add_child(_espace(2))
	var defile := ScrollContainer.new()
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(defile)
	arbre_fichiers = VBoxContainer.new()
	arbre_fichiers.add_theme_constant_override("separation", 0)
	arbre_fichiers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.add_child(arbre_fichiers)
	var trait2 := ColorRect.new()
	trait2.color = Style.LINE
	trait2.custom_minimum_size = Vector2(0, 1)
	v.add_child(trait2)
	var legende := HBoxContainer.new()
	legende.add_theme_constant_override("separation", 5)
	legende.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_top", 8)
	lm.add_theme_constant_override("margin_left", 4)
	lm.add_child(legende)
	v.add_child(lm)
	var il := TextureRect.new()
	il.texture = Style.icone("fichier", Style.GREEN, 12)
	il.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	legende.add_child(il)
	var lt := Style.label("local (cette machine)  ·  dossier : " + ProjectSettings.globalize_path(dossier).get_file(), 9, Style.TEXT_FAINT)
	lt.clip_text = true
	lt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legende.add_child(lt)
	legende.tooltip_text = ProjectSettings.globalize_path(dossier)
	legende.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


# ── zone centrale : onglets, éditeur, terminal (editor.css, terminal.css) ──
func _zone_centrale() -> Control:
	zone_editeur = VBoxContainer.new()
	zone_editeur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", Style.boite(Style.EDITOR_BG, Color(0, 0, 0, 0), 0))
	fond.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fond.add_child(zone_editeur)
	# onglets
	var onglets := PanelContainer.new()
	onglets.custom_minimum_size = Vector2(0, Style.TAB_H)
	onglets.add_theme_stylebox_override("panel", Style.bordure(Style.PANEL, Style.LINE, 0, 0, 0, 1))
	zone_editeur.add_child(onglets)
	var defile := ScrollContainer.new()
	defile.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	onglets.add_child(defile)
	barre_onglets = HBoxContainer.new()
	barre_onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defile.add_child(barre_onglets)
	# éditeur
	var hote := Control.new()
	hote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hote.clip_contents = true
	zone_editeur.add_child(hote)
	editeur = _creer_editeur()
	editeur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hote.add_child(editeur)
	vide = _etat_vide()
	vide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hote.add_child(vide)
	# poignée du terminal
	poignee = Control.new()
	poignee.custom_minimum_size = Vector2(0, 6)
	poignee.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	poignee.tooltip_text = "Redimensionner le terminal"
	poignee.draw.connect(func():
		var survol := _tire_poignee or Rect2(Vector2.ZERO, poignee.size).has_point(poignee.get_local_mouse_position())
		poignee.draw_rect(Rect2(Vector2.ZERO, poignee.size), Style.GREEN_DIM if survol else Style.LINE)
		poignee.draw_rect(Rect2(poignee.size.x * 0.5 - 22, 2, 44, 2), Style.GREEN if survol else Style.TEXT_FAINT))
	poignee.mouse_entered.connect(poignee.queue_redraw)
	poignee.mouse_exited.connect(poignee.queue_redraw)
	poignee.gui_input.connect(_poignee_entree)
	zone_editeur.add_child(poignee)
	zone_editeur.add_child(_terminal())
	bouton_rappel_terminal = Button.new()
	bouton_rappel_terminal.text = "▴ AFFICHER LE TERMINAL"
	Style.espace(bouton_rappel_terminal)
	bouton_rappel_terminal.focus_mode = Control.FOCUS_NONE
	bouton_rappel_terminal.add_theme_font_override("font", Style.police_mono())
	bouton_rappel_terminal.add_theme_font_size_override("font_size", 9)
	bouton_rappel_terminal.add_theme_color_override("font_color", Style.TEXT_DIM)
	bouton_rappel_terminal.add_theme_color_override("font_hover_color", Style.GREEN)
	var sr := Style.boite(Style.PANEL, Style.LINE_STRONG, 6, 14.0, 3.0)
	sr.border_width_bottom = 0
	sr.corner_radius_bottom_left = 0
	sr.corner_radius_bottom_right = 0
	for e in ["normal", "hover", "pressed"]:
		bouton_rappel_terminal.add_theme_stylebox_override(e, sr)
	bouton_rappel_terminal.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	bouton_rappel_terminal.size_flags_horizontal = Control.SIZE_SHRINK_END
	bouton_rappel_terminal.visible = false
	bouton_rappel_terminal.pressed.connect(func(): montrer_terminal(true))
	zone_editeur.add_child(bouton_rappel_terminal)
	return fond


func _creer_editeur() -> CodeEdit:
	var e := CodeEdit.new()
	e.gutters_draw_line_numbers = true
	e.highlight_current_line = true
	e.scroll_past_end_of_file = true
	e.indent_use_spaces = true
	e.indent_size = 4
	e.indent_automatic = true
	e.indent_automatic_prefixes = PackedStringArray()
	e.auto_brace_completion_enabled = false
	e.code_completion_enabled = false
	e.draw_tabs = false
	e.caret_blink = true
	e.minimap_draw = false
	e.context_menu_enabled = true
	e.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	e.add_theme_font_override("font", Style.police_mono())
	e.add_theme_font_size_override("font_size", 13)
	e.add_theme_constant_override("line_spacing", 2)
	var s := Style.boite(Style.EDITOR_BG, Color(0, 0, 0, 0), 0)
	s.content_margin_left = 12
	s.content_margin_top = 12
	s.content_margin_right = 16
	s.content_margin_bottom = 0
	e.add_theme_stylebox_override("normal", s)
	e.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	e.add_theme_stylebox_override("read_only", s)
	e.add_theme_color_override("background_color", Style.EDITOR_BG)
	e.add_theme_color_override("font_color", Style.TEXT)
	e.add_theme_color_override("font_readonly_color", Style.TEXT)
	e.add_theme_color_override("caret_color", Style.GREEN)
	e.add_theme_color_override("selection_color", Style.SELECTION)
	e.add_theme_color_override("current_line_color", Style.LIGNE_ACTIVE)
	e.add_theme_color_override("line_number_color", Style.GUTTER)
	e.add_theme_color_override("word_highlighted_color", Color(Style.GREEN, 0.10))
	coloration = Coloration.new()
	coloration.preparer(table, noms_appareils)
	for nom in _noms_capteurs():   # étape 10 : les capteurs ont la couleur des sondes
		coloration.sondes[nom] = true
	e.syntax_highlighter = coloration
	# la gouttière d'Arena : numéros à droite, un trait, puis une petite marque rouge (erreur) ou verte (ligne active)
	for i in e.get_gutter_count():
		if e.get_gutter_name(i) == "line_numbers":
			_gouttiere_numeros = i
	_gouttiere_marque = e.get_gutter_count()
	e.add_gutter()
	e.set_gutter_name(_gouttiere_marque, "marque")
	e.set_gutter_type(_gouttiere_marque, TextEdit.GUTTER_TYPE_CUSTOM)
	e.set_gutter_width(_gouttiere_marque, 16)
	e.set_gutter_clickable(_gouttiere_marque, false)
	e.set_gutter_custom_draw(_gouttiere_marque, _dessiner_marque)
	separateur_gouttiere = ColorRect.new()
	separateur_gouttiere.color = Style.LINE
	separateur_gouttiere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	separateur_gouttiere.custom_minimum_size = Vector2(1, 0)
	e.add_child(separateur_gouttiere)
	e.text_changed.connect(_texte_change)
	e.caret_changed.connect(_curseur_change)
	e.set_tooltip_request_func(_infobulle_editeur)
	return e


func _dessiner_marque(ligne: int, _gouttiere: int, zone: Rect2) -> void:
	var d: Dictionary = diagnostics.get(ligne, {})
	if not d.is_empty():
		editeur.draw_rect(Rect2(zone.position.x + 4, zone.position.y, 3, zone.size.y), Style.RED if d["type"] == "err" else Style.WARN)
	elif ligne == editeur.get_caret_line() and editeur.has_focus():
		editeur.draw_rect(Rect2(zone.position.x + 4, zone.position.y, 2, zone.size.y), Color(Style.GREEN, 0.35))


func _etat_vide() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.boite(Style.EDITOR_BG, Color(0, 0, 0, 0), 0))
	var c := CenterContainer.new()
	p.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(v)
	var fil := TextureRect.new()
	fil.texture = Style.icone("filigrane", Color.WHITE, 108)
	fil.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	fil.modulate.a = 0.5
	v.add_child(fil)
	var t := Style.espace(Style.label("AUCUN FICHIER OUVERT", 13, Style.TEXT_DIM, true, true))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var txt := Style.label("Ouvrez un .program depuis l'explorateur,\nou créez-en un pour programmer ce calculateur.", 11, Style.TEXT_FAINT)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(txt)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 5)
	var gc := CenterContainer.new()
	gc.add_child(g)
	v.add_child(gc)
	for r in [["Ctrl + Entrée", "exécuter en TEST"], ["Ctrl + S", "enregistrer le fichier"], ["Tab", "indenter la sélection (Maj+Tab pour désindenter)"], ["Ctrl + /", "commenter / décommenter"]]:
		var k := PanelContainer.new()
		var sk := Style.boite(Style.PANEL_2, Style.LINE_STRONG, 4, 6.0, 1.0)
		sk.border_width_bottom = 2
		k.add_theme_stylebox_override("panel", sk)
		k.add_child(Style.label(r[0], 10, Style.GREEN, true))
		k.size_flags_horizontal = Control.SIZE_SHRINK_END
		g.add_child(k)
		g.add_child(Style.label("— " + r[1], 10, Style.TEXT_DIM, true))
	var b := Button.new()
	b.text = "+ Nouveau fichier"
	Style.espace(b)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", Style.police_mono())
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Style.GREEN)
	b.add_theme_color_override("font_hover_color", Style.GREEN)
	b.add_theme_stylebox_override("normal", Style.boite(Style.GREEN_SOFTER, Style.GREEN_DIM, Style.RAYON, 18.0, 0.0))
	b.add_theme_stylebox_override("hover", Style.boite(Style.GREEN_SOFT, Style.GREEN, Style.RAYON, 18.0, 0.0))
	b.add_theme_stylebox_override("pressed", Style.boite(Style.GREEN_SOFT, Style.GREEN, Style.RAYON, 18.0, 0.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(demander_nouveau_fichier)
	v.add_child(b)
	return p


func _terminal() -> Control:
	panneau_terminal = VBoxContainer.new()
	panneau_terminal.custom_minimum_size = Vector2(0, _hauteur_terminal)
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", Style.bordure(Style.TERMINAL_BG, Style.LINE_STRONG, 0, 1, 0, 0))
	fond.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	fond.add_child(v)
	panneau_terminal.add_child(fond)
	# tête
	var tete := PanelContainer.new()
	tete.custom_minimum_size = Vector2(0, Style.TERMINAL_HEAD_H)
	var st := Style.bordure(Style.TERMINAL_HEAD, Style.LINE, 0, 0, 0, 1)
	st.content_margin_left = 10
	st.content_margin_right = 10
	tete.add_theme_stylebox_override("panel", st)
	v.add_child(tete)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	tete.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Style.icone("terminal", Style.GREEN_DIM, 14)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var titre := Style.espace(Style.label("TERMINAL — SORTIE / ERREURS", 9, Style.TEXT_DIM, false, true))
	titre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(titre)
	var bp := PanelContainer.new()
	bp.add_theme_stylebox_override("panel", Style.boite(Style.RED_SOFT, Color(Style.RED, 0.5), 999, 8.0, 1.0))
	bp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_erreurs = Style.espace(Style.label("", 9, Style.RED, true)) as Label
	bp.add_child(badge_erreurs)
	bp.visible = false
	h.add_child(bp)
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(esp)
	var effacer := Style.bouton_icone("corbeille", "Effacer la sortie")
	effacer.pressed.connect(effacer_terminal)
	h.add_child(effacer)
	var cacher := Style.bouton_icone("bas", "Masquer le terminal")
	cacher.pressed.connect(func(): montrer_terminal(false))
	h.add_child(cacher)
	# corps
	terminal = RichTextLabel.new()
	terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	terminal.scroll_following = true
	terminal.selection_enabled = true
	terminal.context_menu_enabled = true
	terminal.bbcode_enabled = false
	terminal.add_theme_font_override("normal_font", Style.police_mono())
	terminal.add_theme_font_size_override("normal_font_size", 11)
	terminal.add_theme_constant_override("line_separation", 3)
	terminal.add_theme_color_override("default_color", Style.TEXT)
	terminal.add_theme_color_override("selection_color", Style.SELECTION)
	var sb := Style.boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	terminal.add_theme_stylebox_override("normal", sb)
	terminal.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	v.add_child(terminal)
	# pied (rappel TEST / UPLOAD)
	var pied := PanelContainer.new()
	var sp := Style.bordure(Color(0, 0, 0, 0), Style.LINE, 0, 1, 0, 0)
	sp.content_margin_left = 12
	sp.content_margin_right = 12
	sp.content_margin_top = 3
	sp.content_margin_bottom = 3
	pied.add_theme_stylebox_override("panel", sp)
	v.add_child(pied)
	var ph := HBoxContainer.new()
	pied.add_child(ph)
	var g := _pied("TEST", " vérifie sans installer")
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(g)
	ph.add_child(_pied("UPLOAD", " installe la version sur l'ordinateur de bord · RUN la relance · STOP l'arrête"))
	return panneau_terminal


func _pied(gras: String, reste: String) -> Control:
	var h := HBoxContainer.new()
	h.add_child(Style.espace(Style.label(gras, 8, Style.TEXT_DIM, false, true)))
	h.add_child(Style.espace(Style.label(reste.to_upper(), 8, Style.TEXT_FAINT)))
	return h


# ── barre d'état (base.css #statusbar) ──
func _barre_etat() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, Style.STATUSBAR_H)
	var s := Style.bordure(Style.STATUSBAR_BG, Style.LINE, 0, 1, 0, 0)
	s.content_margin_left = 10
	s.content_margin_right = 10
	p.add_theme_stylebox_override("panel", s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	sb_ordi = Style.label("%s · %s" % [OrdinateursBord.NOM_MACHINE.to_upper(), OrdinateursBord.IP_MACHINE], 10, Style.GREEN, true)
	h.add_child(sb_ordi)
	h.add_child(_sep_etat())
	sb_chemin = Style.label("Aucun fichier", 10, Style.TEXT_DIM, true)
	h.add_child(sb_chemin)
	sb_etat = Style.label("", 10, Style.TEXT_FAINT, true)
	sb_etat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb_etat.clip_text = true
	sb_etat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(sb_etat)
	sb_installe = Style.label("—", 10, Style.TEXT_DIM, true)
	h.add_child(sb_installe)
	h.add_child(_sep_etat())
	sb_curseur = Style.label("Ln –, Col –", 10, Style.TEXT_DIM, true)
	h.add_child(sb_curseur)
	h.add_child(_sep_etat())
	sb_moteur = Style.label(version_moteur if version_moteur != "" else "moteur C++ absent", 10, Style.TEXT_DIM if version_moteur != "" else Style.RED, true)
	sb_moteur.tooltip_text = "Le moteur du langage HEL-Lang (C++, extension « lumiere ») : la seule source de vérité"
	sb_moteur.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(sb_moteur)
	h.add_child(_sep_etat())
	h.add_child(Style.label(VERSION_LANGAGE, 10, Style.TEXT_DIM, true))
	return p


func _sep_etat() -> Control:
	var c := ColorRect.new()
	c.color = Style.LINE_STRONG
	c.custom_minimum_size = Vector2(1, 12)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


static func _espace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func _nombre(x: float) -> String:
	# 6000 → « 6 000 » (espace fine des milliers)
	var s := String.num(x, 0)
	var out := ""
	var n := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		n += 1
		if n % 3 == 0 and i > 0 and s[i - 1] != "-":
			out = " " + out
	return out


# ═══════════════════════════════════════════════════════════════════════════════════════════
# FICHIERS ET ONGLETS
# ═══════════════════════════════════════════════════════════════════════════════════════════

## Les programmes du dossier (.program), triés.
func fichiers() -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(dossier):
		for f in DirAccess.get_files_at(dossier):
			if f.get_extension() == "program":
				out.append(f)
	out.sort()
	return out


func _remplir_fichiers() -> void:
	for c in arbre_fichiers.get_children():
		c.queue_free()
	lignes_fichiers.clear()
	var liste := fichiers()
	for f in liste:
		var l := _ligne_fichier(f)
		arbre_fichiers.add_child(l)
		lignes_fichiers[f] = l
	if liste.is_empty():
		var vide_l := Style.label("aucun programme — ADD NEW FILE", 10, Style.TEXT_FAINT)
		vide_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arbre_fichiers.add_child(vide_l)
	compte_fichiers.text = "%d FICHIER%s" % [liste.size(), "S" if liste.size() > 1 else ""]
	_maj_lignes_fichiers()


func _ligne_fichier(f: String) -> Control:
	var ligne := PanelContainer.new()
	ligne.custom_minimum_size = Vector2(0, 25)
	ligne.mouse_filter = Control.MOUSE_FILTER_STOP
	ligne.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ligne.set_meta("fichier", f)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	ligne.add_child(h)
	h.add_child(_espace_l(14))
	var ic := TextureRect.new()
	ic.texture = Style.icone("fichier", Style.GREEN, 15)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.custom_minimum_size = Vector2(15, 15)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var n := Style.label(f, 11, Style.TEXT_DIM, true)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.name = "Nom"
	h.add_child(n)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Style.boite(Color(0, 0, 0, 0), Style.LINE_STRONG, 3, 3.0, 0.0))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_STOP
	badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	badge.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			montrer_catalogue(f)
			badge.accept_event())
	var bl := Style.label("", 8, Style.TEXT_FAINT, true)
	bl.name = "Texte"
	badge.add_child(bl)
	h.add_child(badge)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 2)
	actions.name = "Actions"
	actions.visible = false
	h.add_child(actions)
	var renommer := Style.bouton_icone("crayon", "Renommer", 20, 12)
	renommer.pressed.connect(func(): demander_renommer(f))
	actions.add_child(renommer)
	var suppr := Style.bouton_icone("corbeille", "Supprimer le fichier", 20, 12)
	suppr.add_theme_color_override("icon_hover_color", Style.RED)
	suppr.add_theme_stylebox_override("hover", Style.boite(Style.RED_SOFT))
	suppr.pressed.connect(func(): demander_supprimer(f))
	actions.add_child(suppr)
	ligne.mouse_entered.connect(func():
		actions.visible = true
		_style_ligne_fichier(ligne, f, true))
	ligne.mouse_exited.connect(func():
		if not Rect2(Vector2.ZERO, ligne.size).has_point(ligne.get_local_mouse_position()):
			actions.visible = false
			_style_ligne_fichier(ligne, f, false))
	ligne.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			ouvrir(f))
	_style_ligne_fichier(ligne, f, false)
	return ligne


static func _espace_l(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _style_ligne_fichier(ligne: Control, f: String, survol: bool) -> void:
	var choisi := f == actif
	var fond := Style.PANEL_3 if choisi else (Style.PANEL_2 if survol else Color(0, 0, 0, 0))
	ligne.add_theme_stylebox_override("panel", Style.boite(fond, Style.LINE_STRONG if choisi else Color(0, 0, 0, 0), 4))
	var n: Label = ligne.find_child("Nom", true, false)
	if n != null:
		n.add_theme_color_override("font_color", Style.TEXT if (choisi or survol or ouverts.has(f)) else Style.TEXT_DIM)


func _maj_lignes_fichiers() -> void:
	for f in lignes_fichiers:
		var ligne: Control = lignes_fichiers[f]
		_style_ligne_fichier(ligne, f, false)
		var badge: Control = ligne.find_child("Badge", true, false)
		var t: Label = ligne.find_child("Texte", true, false)
		var v: String = bord.etiquette(f) if bord != null else ""
		badge.visible = v != ""
		if v != "":
			t.text = v
			var s: String = bord.statut(f)
			badge.tooltip_text = "installé : %s (%s)" % [v, s if s != "" else "au prochain vol"] + "\nClic : le catalogue de ses versions (réinstaller une ancienne)"


func _rafraichir_onglets() -> void:
	for c in barre_onglets.get_children():
		c.queue_free()
	for f in ouverts:
		barre_onglets.add_child(_onglet(f))


func _onglet(f: String) -> Control:
	var est_actif := f == actif
	var o := PanelContainer.new()
	o.custom_minimum_size = Vector2(0, Style.TAB_H)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var s := Style.bordure(Style.EDITOR_BG if est_actif else Color(0, 0, 0, 0), Style.LINE, 0, 0, 1, 0)
	s.content_margin_left = 12
	s.content_margin_right = 8
	o.add_theme_stylebox_override("panel", s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	o.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Style.icone("fichier", Style.GREEN if est_actif else Style.GREEN_DIM, 14)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var n := Style.label(f, 11, Style.GREEN if est_actif else Style.TEXT_DIM, true)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(n)
	if modifie(f):
		var point := _point(8)
		_colorer_point(point, Style.WARN)
		point.tooltip_text = "modifié, pas enregistré (Ctrl+S)"
		h.add_child(point)
	var x := Button.new()
	x.text = "×"
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(18, 18)
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x.add_theme_font_size_override("font_size", 14)
	x.add_theme_color_override("font_color", Style.TEXT_FAINT)
	x.add_theme_color_override("font_hover_color", Style.RED)
	x.add_theme_stylebox_override("normal", Style.boite(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4))
	x.add_theme_stylebox_override("hover", Style.boite(Style.RED_SOFT, Color(0, 0, 0, 0), 4))
	x.add_theme_stylebox_override("pressed", Style.boite(Style.RED_SOFT, Color(0, 0, 0, 0), 4))
	x.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	x.tooltip_text = "Fermer l'onglet"
	x.pressed.connect(func(): demander_fermer_onglet(f))
	h.add_child(x)
	o.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			var mb := e as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				ouvrir(f)
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				demander_fermer_onglet(f))
	# le trait vert du haut de l'onglet actif (border-top: 2px), dessiné par-dessus
	if est_actif:
		o.draw.connect(func(): o.draw_rect(Rect2(0, 0, o.size.x - 1, 2), Style.GREEN))
	else:
		o.mouse_entered.connect(func():
			var sh := s.duplicate() as StyleBoxFlat
			sh.bg_color = Style.PANEL_2
			o.add_theme_stylebox_override("panel", sh)
			n.add_theme_color_override("font_color", Style.TEXT))
		o.mouse_exited.connect(func():
			o.add_theme_stylebox_override("panel", s)
			n.add_theme_color_override("font_color", Style.TEXT_DIM))
	return o


func _charger(f: String) -> void:
	if tampons.has(f):
		return
	var texte := FileAccess.get_file_as_string(dossier.path_join(f))
	tampons[f] = texte
	enregistres[f] = texte


func modifie(f: String) -> bool:
	return tampons.has(f) and String(tampons[f]) != String(enregistres.get(f, ""))


## Ouvre ce fichier dans un onglet et l'affiche ("" = plus rien d'ouvert).
func ouvrir(f: String) -> void:
	if actif != "" and tampons.has(actif):
		tampons[actif] = editeur.text
		curseurs[actif] = Vector2i(editeur.get_caret_column(), editeur.get_caret_line())
	if f == "":
		actif = ""
	else:
		_charger(f)
		if not ouverts.has(f):
			ouverts.append(f)
		actif = f
	editeur.visible = actif != ""
	vide.visible = actif == ""
	if actif != "":
		var avant := editeur.text
		if avant != String(tampons[actif]):
			editeur.text = String(tampons[actif])
			editeur.clear_undo_history()
		var c: Vector2i = curseurs.get(actif, Vector2i.ZERO)
		editeur.set_caret_line(mini(c.y, editeur.get_line_count() - 1))
		editeur.set_caret_column(c.x)
		_focus_editeur.call_deferred()
		verifier()
	else:
		editeur.text = ""
		diagnostics.clear()
	_rafraichir_onglets()
	_maj_lignes_fichiers()
	_garder_etat()
	_maj_tout()


func _focus_editeur() -> void:
	if is_instance_valid(editeur) and editeur.is_inside_tree() and editeur.is_visible_in_tree():
		editeur.grab_focus()


func enregistrer(f := "") -> bool:
	if f == "":
		f = actif
	if f == "":
		return false
	if f == actif:
		tampons[f] = editeur.text
	var w := FileAccess.open(dossier.path_join(f), FileAccess.WRITE)
	if w == null:
		ecrire("err", "Impossible d'enregistrer %s (%s)." % [f, error_string(FileAccess.get_open_error())])
		return false
	w.store_string(String(tampons[f]))
	w.close()
	enregistres[f] = String(tampons[f])
	_rafraichir_onglets()
	_maj_tout()
	return true


func fermer_onglet(f: String) -> void:
	var i := ouverts.find(f)
	if i < 0:
		return
	ouverts.remove_at(i)
	tampons.erase(f)
	enregistres.erase(f)
	curseurs.erase(f)
	if f == actif:
		actif = ""
		ouvrir(ouverts[mini(i, ouverts.size() - 1)] if ouverts.size() > 0 else "")
	else:
		_rafraichir_onglets()
		_garder_etat()


func demander_fermer_onglet(f: String) -> void:
	if f == actif:
		tampons[f] = editeur.text
	if not modifie(f):
		fermer_onglet(f)
		return
	_fenetre("Fermer " + f, "Ce fichier a des modifications qui ne sont pas enregistrées.", "", [
		["Annuler", "", func(): pass],
		["Ne pas enregistrer", "", func(): fermer_onglet(f)],
		["Enregistrer", "primaire", func():
			if enregistrer(f):
				fermer_onglet(f)],
	])


static func nom_valide(nom: String) -> String:
	if nom.strip_edges() == "":
		return "Donne un nom au fichier."
	for c in "/\\:*?\"<>|":
		if nom.contains(c):
			return "Pas de « %s » dans un nom de fichier." % c
	if nom.begins_with("."):
		return "Le nom ne peut pas commencer par un point."
	return ""


static func avec_extension(nom: String) -> String:
	nom = nom.strip_edges()
	return nom if nom.ends_with(".program") else nom + ".program"


func creer_fichier(nom: String) -> String:
	var erreur := nom_valide(nom)
	if erreur != "":
		return erreur
	var f := avec_extension(nom)
	if FileAccess.file_exists(dossier.path_join(f)):
		return "« %s » existe déjà." % f
	if not DirAccess.dir_exists_absolute(dossier):
		DirAccess.make_dir_recursive_absolute(dossier)
	var w := FileAccess.open(dossier.path_join(f), FileAccess.WRITE)
	if w == null:
		return "Impossible de créer le fichier (%s)." % error_string(FileAccess.get_open_error())
	var debut := "# %s — programme de l'%s\n" % [f, OrdinateursBord.NOM_MACHINE]
	w.store_string(debut)
	w.close()
	_remplir_fichiers()
	ouvrir(f)
	editeur.set_caret_line(editeur.get_line_count() - 1)
	ecrire("ok", "Fichier créé : %s (local, %s)." % [f, OrdinateursBord.IP_MACHINE])
	return ""


func renommer_fichier(ancien: String, nom: String) -> String:
	var erreur := nom_valide(nom)
	if erreur != "":
		return erreur
	var f := avec_extension(nom)
	if f == ancien:
		return ""
	if FileAccess.file_exists(dossier.path_join(f)):
		return "« %s » existe déjà." % f
	if DirAccess.rename_absolute(dossier.path_join(ancien), dossier.path_join(f)) != OK:
		return "Impossible de renommer le fichier."
	for d in [tampons, enregistres, curseurs]:
		if d.has(ancien):
			d[f] = d[ancien]
			d.erase(ancien)
	var i := ouverts.find(ancien)
	if i >= 0:
		ouverts[i] = f
	if actif == ancien:
		actif = f
	_remplir_fichiers()
	_rafraichir_onglets()
	_garder_etat()
	_maj_tout()
	ecrire("info", "%s renommé en %s.%s" % [ancien, f, " La version installée garde l'ancien nom." if bord != null and not bord.programme(ancien).is_empty() else ""])
	return ""


func supprimer_fichier(f: String) -> void:
	DirAccess.remove_absolute(dossier.path_join(f))
	if ouverts.has(f):
		fermer_onglet(f)
	_remplir_fichiers()
	ecrire("warn", "%s supprimé du dossier.%s" % [f, " La version installée sur l'ordinateur de bord n'est pas touchée (STOP pour l'arrêter)." if bord != null and not bord.programme(f).is_empty() else ""])
	_maj_tout()


func demander_nouveau_fichier() -> void:
	var base := "nouveau"
	var n := 1
	while FileAccess.file_exists(dossier.path_join("%s%s.program" % [base, "" if n == 1 else str(n)])):
		n += 1
	_fenetre_nom("Nouveau fichier", "Nom du fichier", "%s%s.program" % [base, "" if n == 1 else str(n)], "Créer", creer_fichier,
		"Le fichier est local : il appartient à l'%s (%s)." % [OrdinateursBord.NOM_MACHINE, OrdinateursBord.IP_MACHINE])


func demander_renommer(f: String) -> void:
	_fenetre_nom("Renommer", "Nouveau nom", f, "Renommer", func(nom): return renommer_fichier(f, nom), "")


func demander_supprimer(f: String) -> void:
	_fenetre("Supprimer " + f, "Le fichier sera effacé du dossier des programmes. Cela ne peut pas être annulé.",
		"danger", [["Annuler", "", func(): pass], ["Supprimer", "danger", func(): supprimer_fichier(f)]])


func _garder_etat() -> void:
	Engine.set_meta(CLE_ETAT, {"dossier": dossier, "ouverts": ouverts.duplicate(), "actif": actif, "terminal": _hauteur_terminal})


func _lire_etat() -> void:
	if not Engine.has_meta(CLE_ETAT):
		return
	var e: Dictionary = Engine.get_meta(CLE_ETAT)
	if String(e.get("dossier", dossier)) != dossier:
		return
	ouverts = PackedStringArray(e.get("ouverts", PackedStringArray()))
	actif = String(e.get("actif", ""))
	_hauteur_terminal = clampi(int(e.get("terminal", Style.TERMINAL_H)), TERMINAL_MIN, 600)
	panneau_terminal.custom_minimum_size.y = _hauteur_terminal


# ═══════════════════════════════════════════════════════════════════════════════════════════
# ÉDITEUR
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _texte_change() -> void:
	if actif == "":
		return
	var etait := modifie(actif)
	tampons[actif] = editeur.text
	if etait != modifie(actif):
		_rafraichir_onglets()
	_verif_dans = DELAI_VERIF
	_maj_barre_etat()


func _curseur_change() -> void:
	_maj_barre_etat()
	_maj_numeros()


## Vérifie le texte de l'éditeur avec le moteur C++ (les appareils de l'ordinateur de bord) et marque les lignes.
func verifier() -> void:
	_verif_dans = -1.0
	diagnostics.clear()
	if actif != "" and bord != null and bord.moteur != null:
		var r: Dictionary = bord.moteur.check(editeur.text, noms_appareils, true, OrdinateursBord.NOM_MACHINE, _capteurs_valeurs())
		for w in r["warnings"]:
			var l := int(w["line"]) - 1
			if l >= 0:
				diagnostics[l] = {"type": "warn", "message": String(w["message"])}
		for e in r["errors"]:
			var l := int(e["line"]) - 1
			if l >= 0:
				diagnostics[l] = {"type": "err", "message": String(e["message"])}
	for i in editeur.get_line_count():
		var d: Dictionary = diagnostics.get(i, {})
		editeur.set_line_background_color(i, Color(0, 0, 0, 0) if d.is_empty() else (Style.RED_SOFT if d["type"] == "err" else Style.WARN_SOFT))
	_maj_numeros()
	editeur.queue_redraw()
	_maj_barre_etat()


func _maj_numeros() -> void:
	if _gouttiere_numeros < 0 or editeur == null:
		return
	var ligne := editeur.get_caret_line()
	for i in editeur.get_line_count():
		var d: Dictionary = diagnostics.get(i, {})
		var c := Color(1, 1, 1)   # blanc = couleur du thème (#7B9184)
		if not d.is_empty():
			c = Style.RED if d["type"] == "err" else Style.WARN
		elif i == ligne:
			c = Style.GREEN
		editeur.set_line_gutter_item_color(i, _gouttiere_numeros, c)
	# le trait de la gouttière, à droite des numéros
	var marge := 12.0
	var x := marge
	for g in editeur.get_gutter_count():
		if g == _gouttiere_marque:
			break
		if editeur.is_gutter_drawn(g):
			x += editeur.get_gutter_width(g)
	separateur_gouttiere.position = Vector2(x + 2, 0)
	separateur_gouttiere.size = Vector2(1, editeur.size.y)


func _infobulle_editeur(_mot: String) -> String:
	var lc := editeur.get_line_column_at_pos(Vector2i(editeur.get_local_mouse_position()), false)
	if lc.y < 0:
		return ""
	var d: Dictionary = diagnostics.get(lc.y, {})
	if d.is_empty():
		return ""
	return "%s ligne %d : %s" % ["Erreur" if d["type"] == "err" else "Avertissement", lc.y + 1, d["message"]]


## Écrit un nom (d'appareil) là où est le curseur.
func inserer(texte: String) -> void:
	if actif == "":
		ecrire("warn", "Ouvrez ou créez un fichier .program pour insérer un nom.")
		return
	editeur.insert_text_at_caret(texte)
	editeur.grab_focus()


## Insère l'exemple d'une commande (plusieurs lignes : chaque ligne garde l'indentation de la ligne du curseur).
func inserer_exemple(exemple: String) -> void:
	if actif == "":
		ecrire("warn", "Ouvrez ou créez un fichier .program pour insérer une commande.")
		return
	var ligne := editeur.get_line(editeur.get_caret_line())
	var retrait := ""
	for ch in ligne:
		if ch == " ":
			retrait += " "
		else:
			break
	var morceaux := exemple.split("\n")
	for i in range(1, morceaux.size()):
		morceaux[i] = retrait + morceaux[i]
	editeur.insert_text_at_caret("\n".join(morceaux))
	editeur.grab_focus()


## Ctrl+/ : commente ou décommente les lignes choisies (« # » en tête, après l'indentation).
func commenter() -> void:
	if actif == "":
		return
	var de := editeur.get_selection_from_line() if editeur.has_selection() else editeur.get_caret_line()
	var a := editeur.get_selection_to_line() if editeur.has_selection() else editeur.get_caret_line()
	var tous := true
	for i in range(de, a + 1):
		var t := editeur.get_line(i).strip_edges(true, false)
		if t != "" and not t.begins_with("#"):
			tous = false
	editeur.begin_complex_operation()
	for i in range(de, a + 1):
		var l := editeur.get_line(i)
		var retrait := l.length() - l.strip_edges(true, false).length()
		var reste := l.substr(retrait)
		if tous:
			if reste.begins_with("# "):
				reste = reste.substr(2)
			elif reste.begins_with("#"):
				reste = reste.substr(1)
		elif reste != "":
			reste = "# " + reste
		editeur.set_line(i, l.substr(0, retrait) + reste)
	editeur.end_complex_operation()


# ═══════════════════════════════════════════════════════════════════════════════════════════
# TERMINAL
# ═══════════════════════════════════════════════════════════════════════════════════════════

## Une ligne dans le terminal (type : cmd, out, ok, err, warn, info, tx, machine, dim — ceux du moteur et d'Arena).
func ecrire(type: String, texte: String) -> void:
	_fermer_bloc()
	_ligne_terminal(type, texte)


func _ligne_terminal(type: String, texte: String) -> void:
	if terminal.get_paragraph_count() > LIGNES_TERMINAL:
		terminal.remove_paragraph(0)
	terminal.push_font_size(9)
	terminal.push_color(Style.TEXT_FAINT)
	terminal.add_text(Time.get_time_string_from_system(true) + "   ")
	terminal.pop()
	terminal.pop()
	terminal.push_color(Style.TERMINAL.get(type, Style.TEXT))
	terminal.add_text(texte)
	terminal.pop()
	terminal.newline()
	if type == "err":
		erreurs_terminal += 1
		_maj_badge()


func effacer_terminal() -> void:
	terminal.clear()
	erreurs_terminal = 0
	_bloc_precedent = []
	_repetitions = 0
	_repetition_affichee = false
	_maj_badge()


func _maj_badge() -> void:
	var p := badge_erreurs.get_parent() as Control
	p.visible = erreurs_terminal > 0
	badge_erreurs.text = "%d ERREUR%s" % [erreurs_terminal, "S" if erreurs_terminal > 1 else ""]


func montrer_terminal(oui: bool) -> void:
	panneau_terminal.visible = oui
	poignee.visible = oui
	bouton_rappel_terminal.visible = not oui


## Les lignes d'un programme qui tourne, regroupées par tick : quand un tick écrit exactement la même chose que le
## précédent (un « always repeat » qui ne change rien), on ne le réécrit pas, on compte (« … même chose, ×58 »).
## Rien n'est caché : tout ce qui change est écrit.
func ecrire_programme(lignes: Array) -> void:
	for l in lignes:
		var t := int(l.get("tick", 0))
		if t != _bloc_tick:
			_fermer_bloc()
			_bloc_tick = t
		_bloc_courant.append([String(l["type"]), String(l["text"])])


func _fermer_bloc() -> void:
	if _bloc_courant.is_empty():
		return
	var bloc := _bloc_courant
	_bloc_courant = []
	if bloc == _bloc_precedent and not bloc.is_empty():
		_repetitions += 1
		if _repetition_affichee:
			terminal.remove_paragraph(terminal.get_paragraph_count() - 2)   # (le dernier paragraphe est vide)
		_ligne_terminal("dim", "… même chose au tick suivant, ×%d (jusqu'au tick %d)" % [_repetitions, _bloc_tick])
		_repetition_affichee = true
		return
	_bloc_precedent = bloc
	_repetitions = 0
	_repetition_affichee = false
	for l in bloc:
		_ligne_terminal(l[0], l[1])


func _ecrire_accueil() -> void:
	if bord == null or bord.moteur == null:
		ecrire("err", "Le moteur HEL-Lang (partie C++, extension « lumiere ») n'est pas chargé : rien ne peut être vérifié ni lancé.")
		return
	ecrire("dim", "Moteur : %s (C++, extension « lumiere ») — la seule source de vérité du langage." % version_moteur)
	if en_vol:
		ecrire("info", "En vol : le vaisseau continue de voler pendant que cet écran est ouvert. UPLOAD installe sur le vrai ordinateur de bord et le programme tourne tout de suite ; l'ancienne version tourne tant que tu n'as pas fait UPLOAD.")
	else:
		ecrire("info", "Au hangar : l'ordinateur de bord est hors ligne (le vaisseau ne vole pas). TEST marche ; pour installer (UPLOAD), ouvre cet écran dans le jeu avec F7, ou appuie sur F6 en vol.")
	ecrire("dim", "%d appareils : les propulseurs du vaisseau, sous leur nom de l'atelier (clic sur un composant = écrire son nom)." % noms_appareils.size())
	if not _noms_capteurs().is_empty():
		ecrire("dim", "%d mesures de capteurs posés dans l'atelier, à lire avec ask : %s." % [_noms_capteurs().size(), ", ".join(_noms_capteurs())])
	# ce que les programmes de l'ordinateur de bord ont écrit en vol
	var anciennes: Array[Dictionary] = bord.journal_depuis(maxi(0, bord.journal_total - 60))
	if anciennes.size() > 0:
		ecrire("dim", "── journal de l'%s (dernières lignes) ──" % OrdinateursBord.NOM_MACHINE)
		ecrire_programme(anciennes)
		_fermer_bloc()
	_journal_lu = bord.journal_total


# ═══════════════════════════════════════════════════════════════════════════════════════════
# TEST · UPLOAD · RUN · STOP
# ═══════════════════════════════════════════════════════════════════════════════════════════

func test_en_cours() -> bool:
	return test_id != 0


## TEST : même moteur, appareils de l'ordinateur de bord, sondes simulées, 10 s au plus ; n'installe rien.
## (Mêmes étapes et mêmes phrases que le TEST d'Arena, helios9/js/sim/runner.js.)
func lancer_test() -> void:
	if actif == "":
		ecrire("warn", "TEST — aucun fichier ouvert. Créez ou ouvrez un .program.")
		return
	if moteur_test == null:
		ecrire("err", "Aucun moteur HEL-Lang n'a pu être chargé : TEST est impossible.")
		return
	if test_en_cours():
		_finir_test(true)
	var source := editeur.text
	ecrire("cmd", "test %s @ %s · %s (simulation — rien ne sera installé)" % [actif, OrdinateursBord.NOM_MACHINE, OrdinateursBord.IP_MACHINE])
	ecrire("dim", "─".repeat(58))
	var t0 := Time.get_ticks_usec()
	var r: Dictionary = moteur_test.check(source, noms_appareils, true, OrdinateursBord.NOM_MACHINE, _capteurs_valeurs())
	test_analyse_ms = (Time.get_ticks_usec() - t0) / 1000.0
	ecrire("dim", "Analyse %.1f ms — grammaire, types, sondes et machines." % test_analyse_ms)
	for w in r["warnings"]:
		var msg := String(w["message"])
		ecrire("warn", msg if msg.begins_with("Command useless at line") else "Ligne %d — %s" % [int(w["line"]), msg])
	verifier()
	if (r["errors"] as Array).size() > 0:
		for e in r["errors"]:
			ecrire("err", "Error at line %d: %s" % [int(e["line"]), String(e["message"])])
		ecrire("err", "✘ Test échoué — %d erreur(s) de syntaxe détectée(s)." % (r["errors"] as Array).size())
		ecrire("info", "Corrigez les lignes surlignées puis relancez (Ctrl+Entrée). Le programme installé n'a pas été touché.")
		_maj_tout()
		return
	ecrire("ok", "Analyse statique — OK (grammaire, types, sondes et machines reconnues).")
	test_id = moteur_test.create(source, {"name": OrdinateursBord.NOM_MACHINE, "ip": OrdinateursBord.IP_MACHINE, "test": true,
		"test_ticks": TEST_TICKS, "devices": noms_appareils, "nominal": bord.nominales, "exact_devices": true, "seed": 42,
		"sensors": _capteurs_valeurs()})   # étape 10 : les capteurs lisent ce qu'ils mesurent en ce moment
	test_fichier = actif
	test_temps = 0.0
	test_ticks = 0
	test_arrete = false
	test_resultat = {}
	test_debut_ms = Time.get_ticks_msec()
	_bloc_precedent = []
	_bloc_tick = -1
	moteur_test.update_inputs(test_id, {"joystick": joystick})
	if not moteur_test.start(test_id):
		_lire_test()
		_finir_test(false)
		return
	_lire_test()
	_maj_tout()


func _avancer_test(dt: float) -> void:
	if not test_en_cours():
		return
	test_temps += dt
	var dus := mini(int(floor(test_temps * OrdinateursBord.TICKS_PAR_SECONDE + 1e-9)) - test_ticks, 6)   # 6 au plus par image
	if dus > 0:
		moteur_test.update_inputs(test_id, {"joystick": joystick})
		moteur_test.tick(dus)
		test_ticks += dus
		_lire_test()
	var s: String = moteur_test.status_name(test_id)
	if s != "en marche" and s != "en pause":
		_finir_test(false)


func _lire_test() -> void:
	# étape G : seul l'événement « done » (le bilan du TEST) est lu ; les autres ne sont pas convertis pour Godot
	var o: Dictionary = moteur_test.take_output(test_id, true, PackedStringArray(), PackedStringArray(["done"]))
	ecrire_programme(o["lines"])
	for e in o["events"]:
		if String(e["type"]) == "done":
			test_resultat = e["data"]


func _finir_test(par_stop: bool) -> void:
	if not test_en_cours():
		return
	if par_stop:
		moteur_test.stop(test_id)
	_lire_test()
	_fermer_bloc()
	var statut: String = moteur_test.status_name(test_id)
	var ms := Time.get_ticks_msec() - test_debut_ms
	moteur_test.destroy(test_id)
	test_id = 0
	if par_stop:
		ecrire("warn", "Exécution arrêtée par l'utilisateur (STOP). Aucune donnée installée.")
	elif statut == "en erreur" or statut == "refusé" or String(test_resultat.get("ok", "1")) == "0":
		ecrire("err", "✘ Test échoué pendant l'exécution simulée — voir lignes rouges ci-dessus.")
		ecrire("info", "Le programme installé n'a pas été modifié (TEST ne déploie rien).")
	else:
		ecrire("ok", "✔ Test terminé — %s sortie(s), 0 erreur d'exécution." % String(test_resultat.get("outputs", "0")))
		ecrire("dim", "Simulation %d ms · total %d ms (analyse %.1f ms + exécution)." % [ms, ms + roundi(test_analyse_ms), test_analyse_ms])
		ecrire("info", "TEST = vérification uniquement. Pour déployer cette version : UPLOAD.")
	_maj_tout()


## UPLOAD : enregistre le fichier, puis le moteur l'installe sur l'ordinateur de bord (version + 1) et le lance.
func upload() -> void:
	if actif == "":
		ecrire("warn", "UPLOAD — aucun fichier ouvert.")
		return
	if bord == null or bord.moteur == null:
		ecrire("err", "Aucun moteur HEL-Lang n'a pu être chargé : UPLOAD est impossible.")
		return
	tampons[actif] = editeur.text   # (ce qui est à l'écran, même tapé à l'instant)
	if modifie(actif) and not enregistrer(actif):
		return
	var r: Dictionary = bord.installer(actif, String(enregistres[actif]))
	_fermer_bloc()
	# les lignes du compte rendu ont été rangées dans le journal de l'ordinateur de bord : on les montre de là
	_lire_journal()
	if not bool(r["ok"]) and not en_vol:
		ecrire("info", "(Au hangar, l'ordinateur de bord est éteint : ouvre cet écran dans le jeu avec F7 pour installer.)")
	elif bool(r["ok"]) and en_vol:
		ecrire("info", "Il commande ses propulseurs tout de suite (le vol continue pendant que cet écran est ouvert).")
	verifier()
	_maj_lignes_fichiers()
	_maj_tout()


## RUN : relance la version installée de ce fichier, depuis le début.
func run() -> void:
	if actif == "" or bord == null:
		return
	var r: Dictionary = bord.relancer(actif)
	_lire_journal()
	ecrire("ok" if bool(r["ok"]) else "warn", String(r["text"]))
	_maj_lignes_fichiers()
	_maj_tout()


## STOP : arrête le TEST s'il tourne ; sinon le programme installé de ce fichier.
func stop() -> void:
	if test_en_cours():
		_finir_test(true)
		return
	if actif == "" or bord == null:
		return
	var txt: String = bord.arreter_fichier(actif)
	_lire_journal()
	ecrire("warn", txt)
	_maj_lignes_fichiers()
	_maj_tout()


# ═══ Plusieurs ordinateurs (étape 4, les bases) ═══

const AJOUTER_ORDI := 1000   # l'entrée « + Ajouter un ordinateur » de la liste


func _remplir_choix_ordi() -> void:
	if choix_ordi == null:
		return
	choix_ordi.clear()
	var liste: Array = bord.ordis if (bord != null and not bord.ordis.is_empty()) else [{"nom": OrdinateursBord.NOM_MACHINE, "ip": OrdinateursBord.IP_MACHINE}]
	for k in liste.size():
		choix_ordi.add_item("%s  %s — %s" % ["▣" if (liste[k] as Dictionary).has("piece") else "●", String(liste[k]["nom"]).to_upper(), liste[k]["ip"]], k)
	if bord != null and bord.moteur != null:
		choix_ordi.add_item("+  AJOUTER UN ORDINATEUR", AJOUTER_ORDI)
	choix_ordi.select(choix_ordi.get_item_index(bord.choisi if bord != null else 0))


func _choix_ordi_change(i: int) -> void:
	var id := choix_ordi.get_item_id(i)
	if id == AJOUTER_ORDI:
		ajouter_ordinateur()
	else:
		choisir_ordinateur(id)


## L'ordinateur choisi : UPLOAD, RUN, STOP et le catalogue vont sur lui.
func choisir_ordinateur(k: int) -> void:
	if bord == null or k < 0 or k >= bord.ordis.size():
		return
	bord.choisi = k
	var o: Dictionary = bord.ordi()
	if carte_nom != null:
		carte_nom.text = String(o["nom"]).to_upper()
		carte_ip.text = String(o["ip"])
	if carte_role != null:
		carte_role.text = _texte_role()
	if sb_ordi != null:
		sb_ordi.text = "%s · %s" % [String(o["nom"]).to_upper(), o["ip"]]
	if choix_ordi != null and choix_ordi.get_selected_id() != k:
		choix_ordi.select(choix_ordi.get_item_index(k))
	_maj_lignes_fichiers()
	_maj_tout()


## La ligne sous le nom de l'ordinateur choisi : posé dans l'atelier ou non.
func _texte_role() -> String:
	var pose: bool = bord != null and bord.has_method("pose_dans_atelier") and bord.pose_dans_atelier()
	return ("Posé dans l'atelier" if pose else "Calculateur de vol") + " · tous les propulseurs" + (" · " + nom_vaisseau if nom_vaisseau != "" else "")


func ajouter_ordinateur(nom := "") -> bool:
	var o: Dictionary = bord.ajouter_ordinateur(nom) if bord != null else {}
	if o.is_empty():
		ecrire("warn", "Impossible d'ajouter un ordinateur%s." % (" (le nom « %s » est déjà pris)" % nom if nom != "" else ""))
		_remplir_choix_ordi()
		return false
	ecrire("ok", "Ordinateur ajouté : %s (%s). Il voit tous les propulseurs ; ses programmes parlent aux autres avec send … to <adresse>." % [o["nom"], o["ip"]])
	_remplir_choix_ordi()
	choisir_ordinateur(bord.ordis.size() - 1)
	return true


# ═══ Catalogue des versions (Gwenaël, 02/12) ═══

## Les versions de ce fichier dans le catalogue du vaisseau : [{"v", "date", "installee"}], de la plus ancienne à la
## plus récente.
func versions_catalogue(f: String) -> Array:
	var out := []
	if bord == null or bord.catalogue == null:
		return out
	var inst: String = bord.catalogue.installee(f, String(bord.ordi()["nom"]))
	for e in bord.catalogue.versions(f):
		out.append({"v": String(e["v"]), "date": String(e.get("date", "")), "installee": String(e["v"]) == inst})
	return out


## Clic sur le numéro de version d'un fichier : la liste de ses versions ; en choisir une la réinstalle.
func montrer_catalogue(f: String) -> void:
	var vs := versions_catalogue(f)
	if vs.is_empty():
		ecrire("info", "%s n'a encore aucune version dans le catalogue : chaque UPLOAD en range une." % f)
		return
	var menu := PopupMenu.new()
	menu.add_theme_font_size_override("font_size", 12)
	menu.add_separator("Catalogue · " + f)
	for k in range(vs.size() - 1, -1, -1):   # la plus récente en haut
		var e: Dictionary = vs[k]
		menu.add_radio_check_item("v%s   %s%s" % [e["v"], String(e["date"]).replace("T", " ").left(16), "   (installée)" if bool(e["installee"]) else ""], k)
		menu.set_item_checked(menu.get_item_count() - 1, bool(e["installee"]))
	menu.id_pressed.connect(func(k: int):
		choisir_version(f, String(vs[k]["v"])))
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.popup(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ZERO))


## Réinstalle la version v de ce fichier (en vol : elle tourne tout de suite ; au hangar : au prochain vol). Son texte
## revient aussi dans le fichier, pour la relire ou repartir d'elle (Ctrl+Z dans l'éditeur annule ce retour).
func choisir_version(f: String, v: String) -> bool:
	if bord == null:
		return false
	var r: Dictionary = bord.reinstaller(f, v)
	_lire_journal()
	ecrire("ok" if bool(r["ok"]) else "warn", String(r["text"]))
	var txt := String(r.get("texte", ""))
	if bool(r["ok"]) and txt != "":
		var w := FileAccess.open(dossier.path_join(f), FileAccess.WRITE)
		if w != null:
			w.store_string(txt)
			w.close()
		enregistres[f] = txt
		if tampons.has(f):
			tampons[f] = txt
			if f == actif:
				editeur.begin_complex_operation()   # (Ctrl+Z ramène le texte d'avant)
				editeur.select_all()
				editeur.insert_text_at_caret(txt)
				editeur.end_complex_operation()
				verifier()
	_rafraichir_onglets()
	_maj_lignes_fichiers()
	_maj_tout()
	return bool(r["ok"])


func _lire_journal() -> void:
	if bord == null:
		return
	var nouvelles: Array[Dictionary] = bord.journal_depuis(_journal_lu)
	_journal_lu = bord.journal_total
	if nouvelles.is_empty():
		return
	# le compte rendu d'UPLOAD (tick du chef d'orchestre) et les lignes des programmes : rangés par tick
	ecrire_programme(nouvelles)
	_fermer_bloc()


## Ce que les boutons peuvent faire maintenant.
func etat_boutons() -> Dictionary:
	var installe: Dictionary = bord.programme(actif) if (bord != null and actif != "") else {}
	var s: String = bord.statut(actif) if (bord != null and actif != "") else ""
	var tourne := s != "" and s != "arrêté" and s != "refusé"
	return {
		"test": actif != "" and moteur_test != null,
		"upload": actif != "" and bord != null and bord.moteur != null,
		"run": en_vol and not installe.is_empty() and (s == "arrêté" or s == "fini" or s == "en erreur"),
		"stop": test_en_cours() or tourne,
		"stop_arme": test_en_cours() or s == "en marche" or s == "en pause",
	}


# ═══════════════════════════════════════════════════════════════════════════════════════════
# MISE À JOUR
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _process(delta: float) -> void:
	horloge.text = Time.get_time_string_from_system(true)
	joystick = joystick_impose if joystick_impose is Vector2 else _stick_manette()
	if test_en_cours():
		_avancer_test(delta)
		_maj_boutons()
		if test_en_cours():
			sb_etat.text = "TEST en cours · tick %d / %d · stick x %+d  y %+d" % [test_ticks, TEST_TICKS, roundi(joystick.x), roundi(joystick.y)]
	if _verif_dans >= 0.0:
		_verif_dans -= delta
		if _verif_dans < 0.0:
			verifier()
	if _tire_poignee:
		var y := zone_editeur.get_local_mouse_position().y
		_hauteur_terminal = clampi(roundi(zone_editeur.size.y - y - 3), TERMINAL_MIN, maxi(TERMINAL_MIN, roundi(zone_editeur.size.y - 120)))
		panneau_terminal.custom_minimum_size.y = _hauteur_terminal


## Le stick gauche de la manette (−1000…1000, haut et droite positifs) : le joystick du TEST. Le clavier sert à
## écrire, ses flèches ne bougent donc pas ce joystick ici.
static func _stick_manette() -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var d: int = pads[0]
	var x := Input.get_joy_axis(d, JOY_AXIS_LEFT_X)
	var y := -Input.get_joy_axis(d, JOY_AXIS_LEFT_Y)
	x = 0.0 if absf(x) < ZONE_MORTE else x
	y = 0.0 if absf(y) < ZONE_MORTE else y
	return Vector2(roundf(clampf(x, -1.0, 1.0) * 1000.0), roundf(clampf(y, -1.0, 1.0) * 1000.0))


func _maj_tout() -> void:
	_maj_carte()
	_maj_boutons()
	_maj_barre_etat()
	_maj_composants()


func _maj_boutons() -> void:
	var e := etat_boutons()
	var cle := str(e)
	if cle == _dernier_etat_boutons:
		return
	_dernier_etat_boutons = cle
	_activer(bouton_test, e["test"])
	_activer(bouton_upload, e["upload"])
	_activer(bouton_run, e["run"])
	_activer(bouton_stop, e["stop"])
	Style.styler_bouton_haut(bouton_stop, "stop_arme" if e["stop_arme"] else "stop")


static func _activer(b: Button, oui: bool) -> void:
	b.disabled = not oui
	b.modulate.a = 1.0 if oui else 0.38
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if oui else Control.CURSOR_FORBIDDEN


func _maj_carte() -> void:
	if carte == null:
		return
	var en_ligne: bool = en_vol and bord != null and bord.moteur != null
	var s := Style.boite(Style.PANEL_2, Style.LINE, Style.RAYON, 12.0, 10.0)
	s.border_width_left = 3
	s.border_color = Style.LINE
	# le liseré gauche de la carte : vert en ligne, rouge hors ligne (sidebar.css .computer-card.is-online / is-offline)
	carte.add_theme_stylebox_override("panel", s)
	if not carte.draw.is_connected(_lisere_carte):
		carte.draw.connect(_lisere_carte)
	carte.set_meta("en_ligne", en_ligne)
	carte.queue_redraw()
	carte_puce.texture = Style.icone("puce", Style.GREEN if en_ligne else Style.TEXT_FAINT, 30)
	_colorer_point(statut_point, Style.GREEN if en_ligne else Style.RED)
	statut_texte.text = "CONNECTÉ" if en_ligne else "HORS LIGNE — AU HANGAR"
	statut_texte.add_theme_color_override("font_color", Style.GREEN if en_ligne else Style.RED)
	uptime.text = ("tick %d" % int(bord.ticks)) if (en_ligne and bord != null) else ""
	_colorer_point(liaison_point, Style.GREEN if en_ligne else Style.RED)
	liaison_texte.text = "LIAISON NOMINALE" if en_ligne else "HORS LIGNE"


func _lisere_carte() -> void:
	var en_ligne := bool(carte.get_meta("en_ligne", false))
	carte.draw_rect(Rect2(0, 0, 3, carte.size.y), Style.GREEN if en_ligne else Style.RED)


func _maj_composants() -> void:
	if bord == null:
		return
	var pris := {}
	for id in bord.pilotes:
		pris[String(bord.pilotes[id])] = float(bord.niveaux.get(id, 0.0))
	for nom in composants:
		var e: Label = composants[nom]
		if _est_capteur(nom):
			e.text = String.num(float(bord.valeurs_capteurs[nom]), 2).replace(".", ",")   # sa dernière mesure
			e.add_theme_color_override("font_color", Style.TEXT_DIM)
		elif pris.has(nom):
			var w := float(pris[nom]) * float(bord.nominales.get(nom, 0.0))
			e.text = "PROGRAMME %s N" % _nombre(w)
			e.add_theme_color_override("font_color", Style.GREEN)
		else:
			e.text = "AUTO" if en_vol else _nombre(float(bord.nominales.get(nom, 0.0))) + " N"
			e.add_theme_color_override("font_color", Style.TEXT_FAINT)


## Étape 10 : les noms des capteurs posés dans l'atelier (lus par ask), et si un composant en est un.
func _noms_capteurs() -> PackedStringArray:
	return bord.noms_capteurs() if bord != null and bord.has_method("noms_capteurs") else PackedStringArray()


func _est_capteur(nom: String) -> bool:
	return bord != null and "valeurs_capteurs" in bord and (bord.valeurs_capteurs as Dictionary).has(nom)


func _capteurs_valeurs() -> Dictionary:
	return bord.valeurs_capteurs if bord != null and "valeurs_capteurs" in bord else {}


func _maj_barre_etat() -> void:
	if sb_chemin == null:
		return
	if actif == "":
		sb_chemin.text = "Aucun fichier"
		sb_etat.text = ""
		sb_installe.text = "—"
		sb_curseur.text = "Ln –, Col –"
		return
	sb_chemin.text = "local/%s/%s" % [bord.ordi()["ip"] if bord != null else OrdinateursBord.IP_MACHINE, actif]
	var d: Dictionary = diagnostics.get(editeur.get_caret_line(), {})
	if not test_en_cours():
		if not d.is_empty():
			sb_etat.text = "ligne %d : %s" % [editeur.get_caret_line() + 1, d["message"]]
			sb_etat.add_theme_color_override("font_color", Style.RED if d["type"] == "err" else Style.WARN)
		elif modifie(actif):
			sb_etat.text = "modifié"
			sb_etat.add_theme_color_override("font_color", Style.WARN)
		else:
			sb_etat.text = "enregistré"
			sb_etat.add_theme_color_override("font_color", Style.TEXT_FAINT)
	var v: String = bord.etiquette(actif) if bord != null else ""
	var st: String = bord.statut(actif) if bord != null else ""
	sb_installe.text = "pas installé" if v == "" else "installé %s (local) · %s" % [v, st if st != "" else "au prochain vol"]
	sb_curseur.text = "Ln %d, Col %d" % [editeur.get_caret_line() + 1, editeur.get_caret_column() + 1]


# ═══════════════════════════════════════════════════════════════════════════════════════════
# CLAVIER, SOURIS, FERMER
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.is_pressed() or e.is_echo():
		return
	var k := e as InputEventKey
	if fenetre != null:
		if k.keycode == KEY_ESCAPE:
			_fermer_fenetre()
			get_viewport().set_input_as_handled()
		return
	var ctrl := k.ctrl_pressed or k.meta_pressed
	if k.keycode == KEY_ESCAPE or (k.keycode == KEY_F7 and not ctrl):
		get_viewport().set_input_as_handled()
		fermer()
	elif ctrl and k.keycode == KEY_S:
		get_viewport().set_input_as_handled()
		if enregistrer():
			ecrire("ok", "%s enregistré." % actif)
	elif ctrl and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
		get_viewport().set_input_as_handled()
		lancer_test()
	elif ctrl and (k.keycode == KEY_SLASH or k.keycode == KEY_KP_DIVIDE or k.unicode == 47 or k.key_label == KEY_SLASH):
		get_viewport().set_input_as_handled()
		commenter()


func _poignee_entree(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_tire_poignee = e.pressed
		if not e.pressed:
			_garder_etat()
		poignee.queue_redraw()


## Fermer l'écran (Échap, F7, FERMER). Des fichiers pas enregistrés : on demande d'abord.
func fermer(forcer := false) -> void:
	if actif != "":
		tampons[actif] = editeur.text
	var pas_enregistres := PackedStringArray()
	for f in ouverts:
		if modifie(f):
			pas_enregistres.append(f)
	if not forcer and pas_enregistres.size() > 0:
		_fenetre("Fichiers pas enregistrés", "Ces fichiers ont des modifications : " + ", ".join(pas_enregistres) + ".", "", [
			["Annuler", "", func(): pass],
			["Ne pas enregistrer", "", func(): fermer(true)],
			["Tout enregistrer", "primaire", func():
				for f in pas_enregistres:
					enregistrer(f)
				fermer(true)],
		])
		return
	if test_en_cours():
		_finir_test(true)
	_garder_etat()
	if en_vol or get_parent() != get_tree().root:
		ferme.emit()
	else:
		Partie.aller_accueil(get_tree())


# ── fenêtres (modal.css) ──
func _fenetre(titre: String, texte: String, genre: String, boutons: Array, contenu: Control = null) -> void:
	_fermer_fenetre()
	var voile := ColorRect.new()
	voile.color = Color(4 / 255.0, 10 / 255.0, 8 / 255.0, 0.66)
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(voile)
	fenetre = voile
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voile.add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(460, 0)
	var sp := Style.boite(Style.PANEL, Style.LINE_STRONG, 10)
	sp.shadow_color = Color(0, 0, 0, 0.6)
	sp.shadow_size = 24
	p.add_theme_stylebox_override("panel", sp)
	c.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var tete := PanelContainer.new()
	var st := Style.bordure(Style.PANEL_2, Style.LINE, 0, 0, 0, 1)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	st.corner_radius_top_left = 10
	st.corner_radius_top_right = 10
	tete.add_theme_stylebox_override("panel", st)
	v.add_child(tete)
	tete.add_child(Style.espace(Style.label(titre.to_upper(), 11, Style.RED if genre == "danger" else Style.TEXT, true, true)))
	var corps := MarginContainer.new()
	for cote in ["left", "right"]:
		corps.add_theme_constant_override("margin_" + cote, 16)
	for cote in ["top", "bottom"]:
		corps.add_theme_constant_override("margin_" + cote, 14)
	v.add_child(corps)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	corps.add_child(cv)
	if texte != "":
		var l := Style.label(texte, 12, Style.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(428, 0)
		cv.add_child(l)
	if contenu != null:
		cv.add_child(contenu)
	var pied := PanelContainer.new()
	var sp2 := Style.bordure(Style.PANEL_2, Style.LINE, 0, 1, 0, 0)
	sp2.content_margin_left = 16
	sp2.content_margin_right = 16
	sp2.content_margin_top = 12
	sp2.content_margin_bottom = 12
	sp2.corner_radius_bottom_left = 10
	sp2.corner_radius_bottom_right = 10
	pied.add_theme_stylebox_override("panel", sp2)
	v.add_child(pied)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_END
	pied.add_child(h)
	for b in boutons:
		var bt := Button.new()
		bt.text = String(b[0]).to_upper()
		Style.espace(bt)
		bt.focus_mode = Control.FOCUS_NONE
		bt.custom_minimum_size = Vector2(0, 32)
		bt.add_theme_font_override("font", Style.police_mono(true))
		bt.add_theme_font_size_override("font_size", 11)
		var fond := Color(0, 0, 0, 0)
		var bord_b := Style.LINE_STRONG
		var texte_b := Style.TEXT_DIM
		if b[1] == "primaire":
			fond = Style.GREEN
			bord_b = Style.GREEN
			texte_b = Style.UPLOAD_TEXTE
		elif b[1] == "danger":
			fond = Style.RED
			bord_b = Style.RED
			texte_b = Style.STOP_ARME_TEXTE
		bt.add_theme_stylebox_override("normal", Style.boite(fond, bord_b, 5, 16.0, 0.0))
		bt.add_theme_stylebox_override("hover", Style.boite(fond.lightened(0.1) if fond.a > 0 else Style.PANEL_3, bord_b, 5, 16.0, 0.0))
		bt.add_theme_stylebox_override("pressed", Style.boite(fond.lightened(0.1) if fond.a > 0 else Style.PANEL_3, bord_b, 5, 16.0, 0.0))
		bt.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		bt.add_theme_color_override("font_color", texte_b)
		bt.add_theme_color_override("font_hover_color", texte_b if fond.a > 0 else Style.TEXT)
		var action: Callable = b[2]
		bt.pressed.connect(func():
			if bool(b.size() > 3 and b[3]):
				action.call()   # l'action ferme elle-même la fenêtre si elle réussit
			else:
				_fermer_fenetre()
				action.call())
		h.add_child(bt)
		bt.set_meta("action", b[0])


func _fenetre_nom(titre: String, etiquette: String, valeur: String, verbe: String, action: Callable, note: String) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(Style.etiquette(etiquette, 9))
	var champ := LineEdit.new()
	champ.text = valeur
	champ.custom_minimum_size = Vector2(0, 32)
	champ.select_all_on_focus = true
	v.add_child(champ)
	var erreur := Style.label("", 10, Style.RED)
	erreur.custom_minimum_size = Vector2(0, 13)
	v.add_child(erreur)
	if note != "":
		var n := Style.label(note, 10, Style.TEXT_DIM)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	var valider := func():
		var msg: String = action.call(champ.text)
		if msg == "":
			_fermer_fenetre()
		else:
			erreur.text = msg
			champ.add_theme_stylebox_override("normal", Style.boite(Style.TERMINAL_BG, Style.RED, 5, 10.0, 6.0))
	champ.text_submitted.connect(func(_t): valider.call())
	_fenetre(titre, "", "", [["Annuler", "", func(): pass], [verbe, "primaire", valider, true]], v)
	champ.grab_focus.call_deferred()
	# le nom sans « .program » est choisi, pour taper tout de suite
	champ.select.call_deferred(0, valeur.trim_suffix(".program").length())


func _fermer_fenetre() -> void:
	if fenetre != null and is_instance_valid(fenetre):
		fenetre.queue_free()
	fenetre = null
	if editeur != null and editeur.visible:
		_focus_editeur.call_deferred()
