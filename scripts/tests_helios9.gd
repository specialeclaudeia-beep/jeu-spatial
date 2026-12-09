extends Node
## Tests de HELIOS-9, étapes F et G (29/11/2026) : l'ÉCRAN DE PROGRAMMATION dans Godot (scripts/helios9/ecran_helios9.gd),
## sa coloration (scripts/helios9/coloration_hel.gd), son apparence reprise d'Arena (scripts/helios9/style_helios9.gd)
## et ce que l'ordinateur de bord (scripts/helios9/ordinateurs_bord.gd) a gagné pour lui : un fichier à la fois
## (UPLOAD, RUN, STOP), le journal de tout ce que les programmes écrivent, et le correctif du STOP d'un programme
## déjà fini. Le langage lui-même est testé dans le moteur C++ (helios9/engine-cpp, « make test ») et le
## branchement du jeu (F6) dans scripts/tests_physique.gd.
## Étape G : les MESURES (scripts/helios9/mesure_helios9.gd, scène scenes/mesure_helios9.tscn), les événements coupés
## dans le jeu (set_events_kept) et le TEST de l'écran qui ne lit que son bilan (take_output filtré sur « done »).
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_helios9.tscn
## Tout ce que les tests écrivent va dans user://tests_helios9_ecran/ (pas avec les programmes du joueur).

const Style = preload("res://scripts/helios9/style_helios9.gd")
const Coloration = preload("res://scripts/helios9/coloration_hel.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const EcranHelios9 = preload("res://scripts/helios9/ecran_helios9.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const Partie = preload("res://scripts/partie.gd")
const MesureHelios9 = preload("res://scripts/helios9/mesure_helios9.gd")
const DOSSIER := "user://tests_helios9_ecran"
const DOSSIER_CATALOGUES := "user://tests_helios9_catalogues"
const Catalogue = preload("res://scripts/helios9/catalogue.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const BancVol = preload("res://outils/droide/banc_vol.gd")

var reussis := 0
var rates := 0
var _erreurs_avant := 0


func _ready() -> void:
	get_tree().root.size = Vector2i(1280, 720)   # la fenêtre du jeu (sans écran, Godot en ouvre une de 64 px)
	if not OrdinateursBord.disponible():
		_resultat(false, "Moteur HEL-Lang", "La classe Helios9 (C++, extension « lumiere ») n'est pas chargée : rien ne peut être testé.")
		_fin()
		return
	var etat_avant = Engine.get_meta(EcranHelios9.CLE_ETAT) if Engine.has_meta(EcranHelios9.CLE_ETAT) else null
	# (les catalogues des tests ne vont jamais avec ceux des vaisseaux du joueur)
	var catalogues_avant: String = OrdinateursBord.dossier_catalogues
	OrdinateursBord.dossier_catalogues = DOSSIER_CATALOGUES
	_vider(DOSSIER_CATALOGUES)
	# le jeu des tests vole avec le chasseur de départ, quel que soit le dernier vaisseau ouvert du joueur
	# (avant le 04/12, un vaisseau à 2 moteurs ouvert dans l'atelier faisait échouer les tests en vol) ;
	# le dernier vaisseau du joueur est remis à la fin
	var partie_avant = Engine.get_meta("partie") if Engine.has_meta("partie") else null
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	_tests_ordinateur_de_bord()
	_tests_coloration()
	_tests_mesures()
	await _tests_ecran_au_hangar()
	await _tests_ecran_test()
	await _tests_ecran_fichiers()
	await _tests_ecran_en_vol()
	await _tests_accueil_et_jeu()
	await _tests_vol_02_12()
	await _tests_catalogue()
	await _tests_plusieurs_ordinateurs()
	await _tests_ordinateurs_poses()
	await _tests_capteurs()
	_tests_pilote()
	_tests_chaque_vaisseau()
	_vider(DOSSIER_CATALOGUES)
	OrdinateursBord.dossier_catalogues = catalogues_avant
	if etat_avant != null:
		Engine.set_meta(EcranHelios9.CLE_ETAT, etat_avant)
	elif Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	_vider(DOSSIER)
	if partie_avant != null:
		Engine.set_meta("partie", partie_avant)
	else:
		Engine.remove_meta("partie")
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	_fin()


func _fin() -> void:
	print("=== HELIOS-9 (écran) : %d / %d réussis ===" % [reussis, reussis + rates])
	get_tree().quit(0 if rates == 0 else 1)


func _resultat(ok: bool, nom: String, detail: String) -> void:
	if ok:
		reussis += 1
		print("[OK] %s : %s" % [nom, detail])
	else:
		rates += 1
		print("[ÉCHEC] %s : %s" % [nom, detail])


static func _vider(chemin: String) -> void:
	if DirAccess.dir_exists_absolute(chemin):
		for f in DirAccess.get_files_at(chemin):
			DirAccess.remove_absolute(chemin.path_join(f))
	else:
		DirAccess.make_dir_recursive_absolute(chemin)


static func _ecrire_fichier(nom: String, texte: String) -> void:
	var w := FileAccess.open(DOSSIER.path_join(nom), FileAccess.WRITE)
	w.store_string(texte)
	w.close()


func _attendre(images: int) -> void:
	for i in images:
		await get_tree().process_frame


static func _bord(vol: bool) -> Array:
	var v = VaisseauPhysique.new()
	var h = OrdinateursBord.new(v, vol)
	h.dossier = DOSSIER
	return [v, h]


## Un écran HELIOS-9 sur l'ordinateur de bord donné, dans l'arbre (comme le jeu le fait avec F7).
func _ecran(h, vol: bool):
	var e: Control = EcranHelios9.new()
	e.bord = h
	e.en_vol = vol
	e.nom_vaisseau = "Essai"
	add_child(e)
	return e


static func _texte_terminal(e) -> String:
	return String(e.terminal.get_parsed_text())


static func _propulseur(v, nom: String) -> Dictionary:
	for t in v.moteurs + v.rcs:
		if String(t["nom"]) == nom:
			return t
	return {}


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 1. L'ORDINATEUR DE BORD : un fichier à la fois, journal, STOP d'un programme fini
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ordinateur_de_bord() -> void:
	_vider(DOSSIER)
	var vh := _bord(true)
	var v = vh[0]
	var h = vh[1]

	# UPLOAD d'un seul fichier : version 1 puis 2, le compte rendu du moteur va dans le journal
	var r1: Dictionary = h.installer("un.program", "always repeat\n    ask y\n")
	var r2: Dictionary = h.installer("un.program", "always repeat\n    ask x\n")
	var p: Dictionary = h.programme("un.program")
	var types := {}
	for l in h.journal:
		types[String(l["type"])] = true
	_resultat(bool(r1["ok"]) and int(r1["version"]) == 1 and bool(r2["ok"]) and int(r2["version"]) == 2
		and int(p.get("version", 0)) == 2 and h.programmes.size() == 1 and h.statut("un.program") == "en marche"
		and h.journal.size() > 0 and String(h.journal[0]["fichier"]) == "un.program",
		"Ordinateur de bord : UPLOAD d'un fichier",
		"v%d puis v%d (le même fichier remplacé, %d programme), statut « %s », %d lignes au journal (types %s)." % [
		int(r1["version"]), int(r2["version"]), h.programmes.size(), h.statut("un.program"), h.journal.size(), ", ".join(PackedStringArray(types.keys()))])

	# le journal garde AUSSI les lignes « machine » (le petit cadre du jeu les cache, l'écran les montre)
	var n0: int = h.journal_total
	h.installer("bavard.program", "always repeat\n    start nez bas\n")
	for i in 3:
		h.avancer(1.0 / 60.0, v)
	var nouvelles: Array = h.journal_depuis(n0)
	var machine := 0
	for l in nouvelles:
		if String(l["type"]) == "machine":
			machine += 1
	var cadre_sans_machine := true
	for l in h.ecran:
		if l.contains("NEZ BAS") and l.contains("START"):
			cadre_sans_machine = false
	_resultat(machine >= 1 and h.journal_depuis(h.journal_total).is_empty() and cadre_sans_machine,
		"Ordinateur de bord : le journal de l'écran HELIOS-9",
		"%d nouvelles lignes depuis la n° %d, dont %d « machine » (cachées du petit cadre du jeu : %s) ; rien de nouveau ensuite." % [
		nouvelles.size(), n0, machine, cadre_sans_machine])

	# le journal ne grossit pas sans fin
	for i in OrdinateursBord.JOURNAL_MAX + 50:
		h._ecrire("out", "ligne %d" % i)
	var cinq: Array = h.journal_depuis(h.journal_total - 5)
	_resultat(h.journal.size() >= OrdinateursBord.JOURNAL_MAX and h.journal.size() <= OrdinateursBord.JOURNAL_MAX + 100
		and String(h.journal[-1]["text"]) == "ligne %d" % (OrdinateursBord.JOURNAL_MAX + 49)
		and cinq.size() == 5 and String(cinq[0]["text"]) == "ligne %d" % (OrdinateursBord.JOURNAL_MAX + 45),
		"Ordinateur de bord : journal borné",
		"%d lignes gardées (entre %d et %d : les plus anciennes partent par paquets de 100), %d écrites en tout ; les 5 dernières relues." % [
		h.journal.size(), OrdinateursBord.JOURNAL_MAX, OrdinateursBord.JOURNAL_MAX + 100, h.journal_total])

	# CORRECTIF : un programme FINI (« start central » puis rien) gardait son propulseur pour toujours après STOP
	_vider(DOSSIER)
	vh = _bord(true)
	v = vh[0]
	h = vh[1]
	h.installer("fini.program", "start nez bas\n")
	for i in 5:
		h.avancer(1.0 / 60.0, v)
	h.appliquer(v)
	var avant_statut: String = h.statut("fini.program")
	var pris_avant := bool(_propulseur(v, "nez bas").get("programme", false))
	var actif_avant: bool = h.actif()
	var txt: String = h.arreter_fichier("fini.program")
	h.appliquer(v)
	var pris_apres := bool(_propulseur(v, "nez bas").get("programme", false))
	_resultat(avant_statut == "fini" and pris_avant and actif_avant and not pris_apres and not h.actif()
		and h.statut("fini.program") == "arrêté" and txt.contains("arrêté"),
		"Correctif : STOP d'un programme déjà fini",
		"« start nez bas » : %s, nez bas pris par le programme %s → STOP : « %s » ; nez bas rendu au calcul automatique : %s." % [
		avant_statut, pris_avant, txt, not pris_apres])

	# RUN : relance la version installée depuis le début ; refusé si rien n'est installé ou si ça tourne déjà
	var run_ok: Dictionary = h.relancer("fini.program")
	for i in 2:
		h.avancer(1.0 / 60.0, v)
	h.appliquer(v)
	var repris := bool(_propulseur(v, "nez bas").get("programme", false))
	var run_rien: Dictionary = h.relancer("absent.program")
	h.installer("boucle.program", "always repeat\n    ask y\n")
	var run_deja: Dictionary = h.relancer("boucle.program")
	_resultat(bool(run_ok["ok"]) and int(h.programme("fini.program")["version"]) == 1 and repris
		and not bool(run_rien["ok"]) and String(run_rien["text"]).contains("UPLOAD d'abord")
		and not bool(run_deja["ok"]) and String(run_deja["text"]).contains("tourne déjà"),
		"Ordinateur de bord : RUN",
		"« %s » (toujours v%d, nez bas repris : %s) ; rien d'installé : « %s » ; déjà en marche : « %s »." % [
		run_ok["text"], int(h.programme("fini.program")["version"]), repris, run_rien["text"], run_deja["text"]])

	# au hangar (écran ouvert depuis l'accueil) : l'ordinateur est hors ligne, le MOTEUR refuse l'UPLOAD
	_vider(DOSSIER)
	vh = _bord(false)
	h = vh[1]
	var r: Dictionary = h.installer("un.program", "always repeat\n    ask y\n")
	var refus := ""
	for l in r["lines"]:
		refus += String(l["text"]) + " "
	var run_h: Dictionary = h.relancer("un.program")
	_resultat(not bool(r["ok"]) and refus.contains("hors ligne") and h.programmes.is_empty() and not bool(run_h["ok"]),
		"Au hangar : UPLOAD refusé par le moteur",
		"%s" % refus.strip_edges().left(200))


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 2. LA COLORATION (mots lus dans la table du moteur C++, couleurs d'Arena)
# ═══════════════════════════════════════════════════════════════════════════════════════════

static func _couleur_en(spans: Dictionary, col: int) -> Color:
	var meilleur := -1
	for k in spans:
		if int(k) <= col and int(k) > meilleur:
			meilleur = int(k)
	return spans[meilleur]["color"] if meilleur >= 0 else Style.TEXT


func _tests_coloration() -> void:
	var vh := _bord(true)
	var h = vh[1]
	var table: Dictionary = JSON.parse_string(String(h.moteur.commands_json()))
	var c := Coloration.new()
	c.preparer(table, h.noms_appareils())
	var n_commandes: int = (table.get("commands", []) as Array).size()

	# les mots viennent de la table du moteur (aucune liste écrite à la main)
	var tous_les_mots := true
	for cmd in table["commands"]:
		for m in cmd.get("words", []):
			if not c.mots_commande.has(String(m)):
				tous_les_mots = false
	_resultat(n_commandes > 20 and tous_les_mots and c.debuts.has("if") and c.debuts.has("always") and c.mots_calcul.has("btwn")
		and c.sondes.has("temp") and c.appareils.size() == h.appareils.size(),
		"Coloration : la table du moteur C++",
		"%d commandes, %d mots, %d débuts de commande, %d mots de calcul, %d sondes, %d appareils du vaisseau." % [
		n_commandes, c.mots_commande.size(), c.debuts.size(), c.mots_calcul.size(), c.sondes.size(), c.appareils.size()])

	# une ligne type d'Arena
	var l1 := "always repeat frequency(120)"
	var s1 := c.colorer(l1)
	_resultat(_couleur_en(s1, 0) == Style.TOK_KW and _couleur_en(s1, 7) == Style.TOK_KW and _couleur_en(s1, 14) == Style.TOK_FN
		and _couleur_en(s1, 23) == Style.TOK_OP and _couleur_en(s1, 24) == Style.TOK_NUM,
		"Coloration : mots, fonctions, nombres",
		"« %s » : always %s, frequency %s, ( %s, 120 %s (couleurs d'Arena : #38D66B, #7DE3A5, #8FA79B, #E8F2EC)." % [l1,
		_couleur_en(s1, 0).to_html(false), _couleur_en(s1, 14).to_html(false), _couleur_en(s1, 23).to_html(false), _couleur_en(s1, 24).to_html(false)])

	# un nom d'appareil composé d'un seul bloc ; pas dans un commentaire ni dans une chaîne ; y' variable
	var l2 := "    y% power nez bas (y')   # nez bas"
	var s2 := c.colorer(l2)
	var l3 := "send \"nez bas\""
	var s3 := c.colorer(l3)
	var l4 := "send \"pas fermée"
	var s4 := c.colorer(l4)
	_resultat(_couleur_en(s2, 13) == Style.TOK_MACHINE and _couleur_en(s2, 17) == Style.TOK_MACHINE and _couleur_en(s2, 22) == Style.TOK_VAR
		and _couleur_en(s2, 32) == Style.TOK_COM and _couleur_en(s3, 7) == Style.TOK_STR and _couleur_en(s4, 6) == Style.TOK_STR_ERR
		and _couleur_en(s2, 4) == Style.TOK_VAR,
		"Coloration : appareils, variables, commentaires, chaînes",
		"« nez bas » d'un bloc %s, y' %s, commentaire %s, chaîne %s, chaîne pas fermée %s." % [
		_couleur_en(s2, 17).to_html(false), _couleur_en(s2, 22).to_html(false), _couleur_en(s2, 32).to_html(false),
		_couleur_en(s3, 7).to_html(false), _couleur_en(s4, 6).to_html(false)])

	# coût : une ligne longue, 1000 fois (l'éditeur recolore les lignes visibles quand on tape)
	var longue := "if temp > 650 and pressure btwn 10 and 20 then start nez bas # " + "x".repeat(60)
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		c.colorer(longue)
	var us := (Time.get_ticks_usec() - t0) / 1000.0
	# (Godot ne recolore que les lignes changées ou qui apparaissent : ~30 lignes visibles à l'ouverture d'un fichier)
	_resultat(us < 250.0, "Coloration : rapide", "%.1f µs par ligne de %d caractères, soit %.1f ms pour recolorer 30 lignes visibles (seulement à l'ouverture ou en faisant défiler)." % [us, longue.length(), us * 30.0 / 1000.0])


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 3. L'ÉCRAN AU HANGAR (ouvert depuis l'accueil) : disposition d'Arena, éditeur, vérification en direct
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ecran_au_hangar() -> void:
	_vider(DOSSIER)
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	var vh := _bord(false)
	var h = vh[1]
	var e = _ecran(h, false)
	await _attendre(3)
	# le premier passage met le programme d'exemple dans le dossier, et il s'ouvre dans un onglet
	var exemple := FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program"))
	_resultat(e.fichiers() == PackedStringArray(["tangage.program"]) and e.actif == "tangage.program" and e.ouverts.size() == 1
		and e.editeur.text == exemple and e.barre_onglets.get_child_count() == 1 and e.version_moteur == "hel-engine 0.17.0-cpp",
		"Écran : ouvert au hangar",
		"fichiers %s, onglet « %s », texte de l'exemple : %s, moteur %s." % [e.fichiers(), e.actif, e.editeur.text == exemple, e.version_moteur])

	# la disposition d'Arena (base.css) : barre du haut 52, colonne de gauche 304, onglets 38, terminal 208, barre d'état 26
	var taille := get_viewport().get_visible_rect().size
	var haut: Control = e.bouton_test.get_parent().get_parent().get_parent().get_parent()
	var gauche: Control = e.arbre_fichiers
	while gauche != null and not (gauche.get_parent() is HBoxContainer and gauche.get_parent().get_child(0) == gauche):
		gauche = gauche.get_parent()
	var etat: Control = e.sb_ordi.get_parent().get_parent()
	_resultat(absf(haut.size.y - Style.TOPBAR_H) < 0.5 and gauche != null and absf(gauche.size.x - Style.SIDEBAR_W) < 0.5
		and absf(e.barre_onglets.get_parent().size.y - Style.TAB_H) < 1.5 and absf(e.panneau_terminal.size.y - Style.TERMINAL_H) < 0.5
		and absf(etat.size.y - Style.STATUSBAR_H) < 0.5 and absf(e.size.x - taille.x) < 0.5,
		"Écran : la disposition d'Arena",
		"fenêtre %s (écran %s) : barre du haut %.0f px (52), colonne de gauche %.0f px (304), onglets %.0f px (38), terminal %.0f px (208), barre d'état %.0f px (26)." % [
		taille, e.size, haut.size.y, gauche.size.x if gauche != null else -1.0, e.barre_onglets.get_parent().size.y, e.panneau_terminal.size.y, etat.size.y])

	# les couleurs d'Arena (base.css :root)
	_resultat(Style.BG.to_html(false) == "111715" and Style.GREEN.to_html(false) == "38d66b" and Style.GREEN_DIM.to_html(false) == "176b3a"
		and Style.RED.to_html(false) == "f04444" and e.editeur.get_theme_color("background_color") == Style.EDITOR_BG
		and e.editeur.syntax_highlighter is Coloration and e.editeur.gutters_draw_line_numbers,
		"Écran : les couleurs d'Arena",
		"fond #%s, vert #%s, vert foncé #%s, rouge #%s ; éditeur #%s avec numéros de ligne et coloration HEL-Lang." % [
		Style.BG.to_html(false), Style.GREEN.to_html(false), Style.GREEN_DIM.to_html(false), Style.RED.to_html(false), Style.EDITOR_BG.to_html(false)])

	# au hangar : hors ligne (carte et liaison en rouge), RUN impossible, STOP éteint, TEST et UPLOAD possibles
	var b: Dictionary = e.etat_boutons()
	_resultat(e.statut_texte.text.contains("HORS LIGNE") and e.liaison_texte.text == "HORS LIGNE" and b["test"] and b["upload"]
		and not b["run"] and not b["stop"] and e.bouton_run.disabled and e.bouton_stop.disabled,
		"Écran : au hangar, hors ligne",
		"carte « %s », liaison « %s », boutons %s." % [e.statut_texte.text, e.liaison_texte.text, b])

	# la colonne de gauche : les composants = les propulseurs du vaisseau ; les commandes = la table du moteur
	var n_cmd := 0
	for g in e.panneau_commandes.get_children():
		n_cmd += g.get_child(0).get_child(1).get_child(0).get_child_count()
	var attendues := 0
	for cmd in e.table["commands"]:
		if not bool(cmd.get("error", false)):
			attendues += 1
	_resultat(e.composants.size() == h.appareils.size() and e.composants.has("nez bas") and n_cmd == attendues and attendues > 20,
		"Écran : composants et commandes",
		"%d composants (les propulseurs), %d commandes en %d familles, lues dans la table du moteur." % [
		e.composants.size(), n_cmd, e.panneau_commandes.get_child_count()])

	# vérification EN DIRECT : une faute → la ligne est marquée en rouge, le message est dans la barre d'état
	e.editeur.text = "always repeat\n    ask y\n    start moteur imaginaire\n"
	e._texte_change()
	await _attendre(2)
	var avant_delai: bool = e.diagnostics.is_empty()
	e._verif_dans = 0.0001
	await _attendre(3)
	var d: Dictionary = e.diagnostics.get(2, {})
	e.editeur.set_caret_line(2)
	e._maj_barre_etat()
	var fond_rouge: bool = e.editeur.get_line_background_color(2) == Style.RED_SOFT
	var num_rouge: bool = e.editeur.get_line_gutter_item_color(2, e._gouttiere_numeros) == Style.RED
	_resultat(avant_delai and String(d.get("type", "")) == "err" and String(d.get("message", "")).contains("moteur imaginaire")
		and fond_rouge and num_rouge and e.sb_etat.text.contains("ligne 3") and e.modifie("tangage.program"),
		"Écran : les fautes en rouge pendant qu'on écrit",
		"ligne 3 : %s (fond rouge %s, numéro rouge %s) ; barre d'état : « %s »." % [String(d.get("message", "")).left(90), fond_rouge, num_rouge, e.sb_etat.text.left(80)])
	e.editeur.text = exemple
	e._texte_change()
	e.verifier()
	_resultat(e.diagnostics.is_empty() and e.editeur.get_line_background_color(2) == Color(0, 0, 0, 0) and not e.modifie("tangage.program"),
		"Écran : faute corrigée",
		"plus aucune ligne marquée (%d), le fichier redevient « enregistré » : %s." % [e.diagnostics.size(), not e.modifie("tangage.program")])

	# UPLOAD au hangar : c'est le moteur qui refuse (hors ligne) ; rien n'est installé
	e.effacer_terminal()
	e.upload()
	var t := _texte_terminal(e)
	_resultat(t.contains("hors ligne") and t.contains("F7") and h.programmes.is_empty() and e.sb_installe.text == "pas installé",
		"Écran : UPLOAD au hangar refusé",
		t.strip_edges().replace("\n", " | ").left(240))

	# insérer une commande : son exemple, avec l'indentation de la ligne du curseur
	e.editeur.text = "always repeat\n    ask y\n    "
	e.editeur.set_caret_line(2)
	e.editeur.set_caret_column(4)
	e.inserer_exemple("if temp > 650\n    stop engine")
	var insere: String = e.editeur.text
	e.editeur.set_caret_line(1)
	e.commenter()
	var commente: String = e.editeur.get_line(1)
	e.commenter()
	var decommente: String = e.editeur.get_line(1)
	_resultat(insere == "always repeat\n    ask y\n    if temp > 650\n        stop engine" and commente == "    # ask y" and decommente == "    ask y",
		"Écran : insérer une commande, commenter (Ctrl+/)",
		"inséré avec l'indentation : %s ; « %s » → « %s »." % [insere.ends_with("        stop engine"), commente, decommente])

	# fermer avec un fichier pas enregistré : on demande d'abord
	var fermes := [0]
	e.ferme.connect(func(): fermes[0] += 1)
	e.fermer()
	var demande: bool = e.fenetre != null
	e._fermer_fenetre()
	e.fermer(true)
	_resultat(demande and fermes[0] == 1, "Écran : fermer sans perdre son travail",
		"fenêtre « Fichiers pas enregistrés » : %s ; fermé ensuite (« Ne pas enregistrer ») : %s." % [demande, fermes[0] == 1])
	e.queue_free()
	await _attendre(2)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 4. TEST : un moteur à part, en temps réel, joystick = stick gauche, 10 s au plus
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ecran_test() -> void:
	_vider(DOSSIER)
	_ecrire_fichier("tangage.program", FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program")))
	var vh := _bord(true)
	var v = vh[0]
	var h = vh[1]
	var e = _ecran(h, true)
	await _attendre(2)
	e.set_process(false)   # les ticks du TEST sont avancés à la main ici
	e.effacer_terminal()
	e.joystick = Vector2(0, 600)
	e.lancer_test()
	var lance: bool = e.test_en_cours()
	var b_pendant: Dictionary = e.etat_boutons()
	for i in 20:
		e._avancer_test(0.1)   # 6 ticks à la fois (le plus par image)
	var pendant: int = e.test_ticks
	var t_pendant := _texte_terminal(e)
	for i in 120:
		if not e.test_en_cours():
			break
		e._avancer_test(0.1)
	var t := _texte_terminal(e)
	var lignes: int = e.terminal.get_paragraph_count()
	# les vrais propulseurs ne bougent pas pendant un TEST, et rien n'est installé
	h.appliquer(v)
	var touche := bool(_propulseur(v, "nez bas").get("programme", false))
	_resultat(lance and b_pendant["stop"] and b_pendant["stop_arme"] and pendant == 120 and t_pendant.contains("NEZ BAS")
		and t.contains("Analyse statique — OK") and t.contains("TEST arrêté après 600 ticks") and t.contains("✔ Test terminé")
		and t.contains("même chose au tick suivant") and lignes < 80 and not e.test_en_cours() and h.programmes.is_empty() and not touche,
		"TEST : le programme tourne à part, 10 s au plus",
		"120 ticks après 20 images, puis arrêt à 600 ticks par le moteur ; %d lignes au terminal (les ticks identiques sont regroupés) ; rien d'installé, aucun vrai propulseur pris." % lignes)

	# le joystick du TEST est lu à chaque tick : stick en bas → les propulseurs du nez haut
	e.effacer_terminal()
	e.joystick = Vector2(0, -1000)
	e.lancer_test()
	e._avancer_test(0.05)
	var bas := _texte_terminal(e)
	e.stop()
	var arrete := _texte_terminal(e)
	_resultat(bas.contains("NEZ HAUT") and arrete.contains("Exécution arrêtée par l'utilisateur (STOP)") and not e.test_en_cours(),
		"TEST : joystick et STOP",
		"stick en bas : NEZ HAUT allumé (%s) ; STOP pendant le TEST : %s." % [bas.contains("NEZ HAUT"), arrete.contains("STOP")])

	# un TEST sur un programme faux : les erreurs du moteur, rien ne tourne
	e.effacer_terminal()
	e.editeur.text = "always repeat\n    start moteur imaginaire\n"
	e.lancer_test()
	var faux := _texte_terminal(e)
	_resultat(not e.test_en_cours() and faux.contains("Error at line 2") and faux.contains("✘ Test échoué — 1 erreur(s)") and e.diagnostics.has(1),
		"TEST : programme faux",
		faux.strip_edges().replace("\n", " | ").left(240))

	# Ctrl+Entrée lance le TEST, Ctrl+S enregistre (raccourcis d'Arena)
	e.editeur.text = "always repeat\n    ask y\n"
	var k := InputEventKey.new()
	k.keycode = KEY_S
	k.ctrl_pressed = true
	k.pressed = true
	Input.parse_input_event(k)
	await _attendre(2)
	var enregistre := FileAccess.get_file_as_string(DOSSIER.path_join("tangage.program")) == "always repeat\n    ask y\n"
	var k2 := InputEventKey.new()
	k2.keycode = KEY_ENTER
	k2.ctrl_pressed = true
	k2.pressed = true
	Input.parse_input_event(k2)
	await _attendre(2)
	var teste: bool = e.test_en_cours()
	e.stop()
	_resultat(enregistre and teste, "Raccourcis : Ctrl+S et Ctrl+Entrée", "enregistré : %s ; TEST lancé : %s." % [enregistre, teste])
	e.queue_free()
	await _attendre(2)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 5. L'EXPLORATEUR : créer, renommer, supprimer, onglets
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ecran_fichiers() -> void:
	_vider(DOSSIER)
	_ecrire_fichier("a.program", "always repeat\n    ask y\n")
	var vh := _bord(true)
	var h = vh[1]
	var e = _ecran(h, true)
	await _attendre(2)
	var refus := [e.creer_fichier(""), e.creer_fichier("../x"), e.creer_fichier("a"), e.creer_fichier(".cache")]
	var tous_refuses := true
	for r in refus:
		if String(r) == "":
			tous_refuses = false
	var cree: String = e.creer_fichier("essai")
	var ok_cree: bool = cree == "" and FileAccess.file_exists(DOSSIER.path_join("essai.program")) and e.actif == "essai.program" and e.ouverts.size() == 2
	var ren: String = e.renommer_fichier("essai.program", "moteurs")
	var ok_ren: bool = ren == "" and FileAccess.file_exists(DOSSIER.path_join("moteurs.program")) and not FileAccess.file_exists(DOSSIER.path_join("essai.program")) \
		and e.actif == "moteurs.program" and e.ouverts.has("moteurs.program") and e.lignes_fichiers.has("moteurs.program")
	e.supprimer_fichier("moteurs.program")
	await _attendre(1)
	var ok_suppr: bool = not FileAccess.file_exists(DOSSIER.path_join("moteurs.program")) and e.ouverts == PackedStringArray(["a.program"]) and e.actif == "a.program"
	_resultat(tous_refuses and ok_cree and ok_ren and ok_suppr and e.fichiers() == PackedStringArray(["a.program"]),
		"Explorateur : créer, renommer, supprimer",
		"noms refusés : %s ; créé : %s ; renommé : %s ; supprimé (onglet fermé) : %s." % [refus, ok_cree, ok_ren, ok_suppr])

	# onglets : un fichier modifié garde son texte d'un onglet à l'autre, et ses onglets reviennent à la réouverture
	_ecrire_fichier("b.program", "always repeat\n    ask x\n")
	e._remplir_fichiers()
	e.editeur.text = "always repeat\n    ask temp\n"
	e._texte_change()
	e.ouvrir("b.program")
	var dans_b: String = e.editeur.text
	e.ouvrir("a.program")
	var garde: bool = e.editeur.text == "always repeat\n    ask temp\n" and e.modifie("a.program") and dans_b == "always repeat\n    ask x\n"
	e.enregistrer("a.program")
	e.fermer(true)
	e.queue_free()
	await _attendre(2)
	var e2 = _ecran(h, true)
	await _attendre(2)
	_resultat(garde and e2.ouverts == PackedStringArray(["a.program", "b.program"]) and e2.actif == "a.program"
		and FileAccess.get_file_as_string(DOSSIER.path_join("a.program")) == "always repeat\n    ask temp\n",
		"Onglets",
		"texte gardé d'un onglet à l'autre : %s ; à la réouverture : %s, « %s » affiché." % [garde, e2.ouverts, e2.actif])
	e2.queue_free()
	await _attendre(2)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 6. EN VOL : UPLOAD, RUN, STOP sur le VRAI ordinateur de bord
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ecran_en_vol() -> void:
	_vider(DOSSIER)
	_ecrire_fichier("tangage.program", FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program")))
	var vh := _bord(true)
	var v = vh[0]
	var h = vh[1]
	var e = _ecran(h, true)
	await _attendre(2)
	e.effacer_terminal()
	e.upload()
	var t := _texte_terminal(e)
	var p: Dictionary = h.programme("tangage.program")
	var badge: Label = e.lignes_fichiers["tangage.program"].find_child("Texte", true, false)
	_resultat(not p.is_empty() and int(p["version"]) == 1 and t.contains("UPLOAD") and t.contains("v1") and e.sb_installe.text.begins_with("installé v1")
		and badge.text == "v1" and e.statut_texte.text == "CONNECTÉ" and e.liaison_texte.text == "LIAISON NOMINALE",
		"En vol : UPLOAD sur l'ordinateur de bord",
		"%s | barre d'état « %s », badge %s." % [t.strip_edges().replace("\n", " | ").left(200), e.sb_installe.text, badge.text])

	# le vol reprend (écran fermé) : le programme tourne et prend ses propulseurs ; ce qu'il écrit arrive au terminal
	e.set_process(false)
	h.entrees(Vector2(0, 600), PackedStringArray())
	for i in 10:
		h.avancer(1.0 / 60.0, v)
	h.appliquer(v)
	var pris := bool(_propulseur(v, "nez bas").get("programme", false))
	e._lire_journal()
	var t2 := _texte_terminal(e)
	e._maj_tout()
	var etat_composant: String = e.composants["nez bas"].text
	var b: Dictionary = e.etat_boutons()
	_resultat(pris and t2.contains("NEZ BAS") and etat_composant.begins_with("PROGRAMME") and b["stop"] and not b["run"],
		"En vol : le programme installé tourne",
		"nez bas pris : %s ; composant « %s » ; boutons %s." % [pris, etat_composant, b])

	# STOP : le programme de ce fichier s'arrête, ses propulseurs reviennent au calcul automatique ; RUN le relance
	e.stop()
	h.appliquer(v)
	var rendu := not bool(_propulseur(v, "nez bas").get("programme", false))
	var b2: Dictionary = e.etat_boutons()
	e.run()
	for i in 3:
		h.avancer(1.0 / 60.0, v)
	h.appliquer(v)
	var repris := bool(_propulseur(v, "nez bas").get("programme", false))
	var t3 := _texte_terminal(e)
	_resultat(rendu and b2["run"] and not b2["stop"] and repris and t3.contains("RUN — tangage.program v1 relancé") and int(h.programme("tangage.program")["version"]) == 1,
		"En vol : STOP puis RUN",
		"STOP : propulseurs rendus %s, RUN possible %s ; RUN : repris %s, toujours v%d." % [rendu, b2["run"], repris, int(h.programme("tangage.program")["version"])])

	# UPLOAD d'une nouvelle version : v2 remplace v1
	e.editeur.text = "always repeat\n    ask y\n    if y > 0\n        start central\n"
	e.upload()
	_resultat(int(h.programme("tangage.program")["version"]) == 2 and h.programmes.size() == 1 and FileAccess.get_file_as_string(DOSSIER.path_join("tangage.program")).contains("start central"),
		"En vol : nouvelle version",
		"enregistré puis installé : v%d (un seul programme pour ce fichier)." % int(h.programme("tangage.program")["version"]))

	# coût de l'écran ouvert : une image d'écran (heure, boutons) sans TEST
	e.set_process(true)
	var t0 := Time.get_ticks_usec()
	for i in 60:
		e._process(1.0 / 60.0)
	var ms := (Time.get_ticks_usec() - t0) / 60000.0
	_resultat(ms < 1.0, "Écran : léger", "%.3f ms par image quand rien ne tourne." % ms)
	e.queue_free()
	await _attendre(2)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 7. ÉTAPE G : LES MESURES, LES ÉVÉNEMENTS COUPÉS DANS LE JEU, LE BILAN DU TEST
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_mesures() -> void:
	# l'ordinateur de bord du jeu ne fait pas fabriquer d'événements : seulement les lignes et l'état des appareils
	_vider(DOSSIER)
	var vh := _bord(true)
	var v = vh[0]
	var h = vh[1]
	var r: Dictionary = h.installer("ecrit.program", "always repeat\n    show \"bip\"\n")
	var id: int = (r["computers"] as PackedInt32Array)[0] if bool(r["ok"]) else 0
	h.avancer(0.5, v)
	var bips := 0
	for l in h.journal:
		bips += 1 if String(l["text"]) == "[sortie] bip" else 0
	h.moteur.tick(3)
	var sortie: Dictionary = h.moteur.take_output(id, true)
	_resultat(not bool(h.moteur.events_kept()) and bips == 30 and (sortie["events"] as Array).is_empty()
		and (sortie["lines"] as Array).size() == 3,
		"Étape G : le jeu coupe les événements",
		"événements gardés : %s ; 30 ticks → %d lignes « bip » dans le journal ; 3 ticks de plus → %d lignes, %d événement(s)." % [
		h.moteur.events_kept(), bips, (sortie["lines"] as Array).size(), (sortie["events"] as Array).size()])
	h.arreter()

	# un moteur neuf les garde (l'écran HELIOS-9 et les outils en ont besoin) ; on peut les couper et les rendre
	var m: Object = ClassDB.instantiate("Helios9")
	var garde_defaut: bool = m.events_kept()
	m.set_events_kept(false)
	var coupe: bool = not m.events_kept()
	m.set_events_kept(true)
	_resultat(garde_defaut and coupe and m.events_kept(), "Étape G : set_events_kept",
		"par défaut %s, coupé %s, rendu %s." % [garde_defaut, coupe, m.events_kept()])

	# le TEST de l'écran ne lit que le bilan « done » ; sans filtre, il y a tous les événements (tours de boucle…)
	var bilans := []
	for filtre in [PackedStringArray(["done"]), PackedStringArray()]:
		var t: Object = ClassDB.instantiate("Helios9")
		var tid: int = t.create("always repeat\n    ask y\n", {"name": OrdinateursBord.NOM_MACHINE, "test": true, "test_ticks": 30,
			"devices": PackedStringArray(["central"]), "nominal": {"central": 200000.0}, "exact_devices": true})
		t.start(tid)
		t.tick(40)
		var o: Dictionary = t.take_output(tid, true, PackedStringArray(), filtre)
		var types := PackedStringArray()
		for e in o["events"]:
			types.append(String(e["type"]))
		bilans.append([types, String(t.status_name(tid))])
	var seul: PackedStringArray = bilans[0][0]
	var tous: PackedStringArray = bilans[1][0]
	_resultat(seul == PackedStringArray(["done"]) and tous.size() > 20 and tous.has("done") and tous.has("cycle")
		and bilans[0][1] == bilans[1][1],
		"Étape G : le TEST lit seulement son bilan",
		"filtré : %s ; sans filtre : %d événements (dont « done » : %s) ; même état « %s »." % [seul, tous.size(), tous.has("done"), bilans[0][1]])

	# les programmes des mesures sont tous valables sur la machine des mesures
	var refus := PackedStringArray()
	for p in MesureHelios9.PROGRAMMES:
		var c: Dictionary = ClassDB.class_call_static("Helios9", "check", MesureHelios9.source(p[1]), MesureHelios9.noms_appareils(),
			true, "ordinateur 1")
		if not bool(c["ok"]) or MesureHelios9.source(p[1]).is_empty():
			refus.append(p[1])
	_resultat(refus.is_empty() and MesureHelios9.PROGRAMMES.size() == 5, "Mesures : les programmes",
		"%d programmes vérifiés, refusés : %s." % [MesureHelios9.PROGRAMMES.size(), refus])

	# les trois séries, en tout petit (les vraies mesures sont dans la scène)
	var b := MesureHelios9.mesurer_moteur(3, MesureHelios9.source("sature.program"), 5)
	var b2 := MesureHelios9.mesurer_moteur(2, MesureHelios9.source("reseau.program"), 4)
	_resultat(bool(b["ok"]) and int(b["ordinateurs"]) == 3 and b["statut"] == "en marche" and float(b["total_moy"]) >= float(b["moteur_moy"])
		and float(b["moteur_moy"]) > 0.0 and bool(b2["ok"]) and b2["statut"] == "en marche",
		"Mesures : le moteur seul (série B)",
		"3 ordinateurs saturés, 5 ticks : %.3f ms par tick (moteur %.3f ms), %s ; réseau à 2 : %s." % [b["total_moy"], b["moteur_moy"],
		b["statut"], b2["statut"]])
	var a1 := MesureHelios9.mesurer_jeu("tangage.program", MesureHelios9.source("tangage.program"), 10, 1)
	var a100 := MesureHelios9.mesurer_jeu("tangage.program", MesureHelios9.source("tangage.program"), 2, 100)
	_resultat(int(a1["ticks"]) == 10 and int(a1["pilotes"]) == 4 and not bool(a1["evenements_gardes"]) and int(a1["appareils"]) >= 29
		and int(a100["ticks"]) == 200 and a100["statut"] == "en marche" and not DirAccess.dir_exists_absolute(MesureHelios9.DOSSIER_JEU),
		"Mesures : le jeu (série A)",
		"x1 : %d ticks en 10 images, %d propulseurs commandés sur %d ; x100 : %d ticks en 2 images ; dossier des mesures effacé." % [
		a1["ticks"], a1["pilotes"], a1["appareils"], a100["ticks"]])
	var c1 := MesureHelios9.mesurer_test(MesureHelios9.source("tangage.program"), true)
	var c2 := MesureHelios9.mesurer_test(MesureHelios9.source("tangage.program"), false)
	_resultat(bool(c1["bilan"]) and int(c1["evenements"]) == 1 and bool(c2["bilan"]) and int(c2["evenements"]) > 100
		and int(c1["images"]) == 100 and c1["statut"] == c2["statut"],
		"Mesures : le bouton TEST (série C)",
		"%d images de 6 ticks ; bilan seul : %d événement ; sans filtre : %d ; état « %s »." % [c1["images"], c1["evenements"],
		c2["evenements"], c1["statut"]])

	# la scène et son compte rendu
	var scene: PackedScene = load(Partie.SCENE_MESURE_HELIOS9)
	var n: Node = scene.instantiate() if scene != null else null
	var md := ""
	if n != null:
		n.resultats.assign([a1, b, c1])
		a1["nom"] = "tangage"
		b["nom"] = "saturé"
		c1["nom"] = "bilan seulement"
		md = n.texte_markdown(1.0)
		n.free()
	_resultat(md.contains("## A. Le jeu") and md.contains("| tangage | x1 | 1 |") and md.contains("| saturé | 3 |")
		and md.contains("| bilan seulement | 100 | 1 |") and md.contains("Processeur"),
		"Mesures : la scène et son compte rendu",
		"%s : %d lignes de Markdown (machine, séries A, B, C)." % [Partie.SCENE_MESURE_HELIOS9, md.count("\n")])


# ═══════════════════════════════════════════════════════════════════════════════════════════
# 8. L'ACCUEIL (bouton HELIOS-9) ET LE JEU (F7)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_accueil_et_jeu() -> void:
	# le bouton de l'accueil
	var accueil: Control = load("res://scenes/accueil.tscn").instantiate()
	add_child(accueil)
	await _attendre(2)
	var bouton: Button = null
	for b in accueil.find_children("*", "Button", true, false):
		if String(b.text).begins_with("HELIOS-9"):
			bouton = b
	_resultat(bouton != null and accueil.has_method("ouvrir_helios9") and ResourceLoader.exists(Partie.SCENE_HELIOS9),
		"Accueil : bouton HELIOS-9",
		"bouton « %s », scène %s." % [bouton.text if bouton != null else "?", Partie.SCENE_HELIOS9])
	accueil.queue_free()
	await _attendre(2)

	# la touche F7 du jeu (réglable dans l'écran des commandes F2)
	var Commandes = load("res://scripts/commandes.gd")
	var trouve := ""
	for a in Commandes.ACTIONS:
		if String(a[0]) == "helios9_ecran":
			trouve = String(a[2])
	_resultat(trouve == "p:%d" % KEY_F7, "Jeu : touche F7", "action « helios9_ecran » : %s (F7 = %d)." % [trouve, KEY_F7])

	# le jeu, F7 : l'écran par-dessus le vol, avec le VRAI ordinateur de bord ; le vol est figé pendant qu'on écrit
	_vider(DOSSIER)
	_ecrire_fichier("tangage.program", FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program")))
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	jeu.helios.dossier = DOSSIER
	jeu.clics["helios9_ecran"] = true
	await _attendre(2)
	var e = jeu.ecran_helios
	if e == null:
		_resultat(false, "Jeu : F7 ouvre l'écran HELIOS-9", "l'écran ne s'est pas ouvert.")
		jeu.queue_free()
		await _attendre(2)
		return
	var avant := Vector3(jeu.vaisseau.px, jeu.vaisseau.py, jeu.vaisseau.pz)
	var gaz_avant: float = jeu.gaz
	Input.action_press("gaz_plus")
	await _attendre(20)
	Input.action_release("gaz_plus")
	var apres := Vector3(jeu.vaisseau.px, jeu.vaisseau.py, jeu.vaisseau.pz)
	_resultat(e.bord == jeu.helios and e.en_vol and e.statut_texte.text == "CONNECTÉ" and get_viewport().disable_3d
		and apres != avant and jeu.gaz == gaz_avant and e.actif == "tangage.program" and e.nom_vaisseau != "",
		"Jeu : F7 ouvre l'écran HELIOS-9",
		"le vrai ordinateur de bord, « %s », vaisseau « %s » ; image 3D coupée : %s ; le vol CONTINUE (02/12 : le vaisseau a bougé : %s) mais le clavier écrit (gaz inchangés : %s)." % [
		e.statut_texte.text, e.nom_vaisseau, get_viewport().disable_3d, apres != avant, jeu.gaz == gaz_avant])

	# UPLOAD, puis Échap : le vol reprend, le programme installé commande ses propulseurs (stick gauche = joystick)
	e.upload()
	var k := InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = true
	Input.parse_input_event(k)
	await _attendre(3)
	var ferme: bool = jeu.ecran_helios == null and not get_viewport().disable_3d
	Input.action_press("tangage_haut", 0.6)
	await _attendre(30)
	var pris := bool(_propulseur(jeu.vaisseau, "nez bas").get("programme", false))
	var bouge := Vector3(jeu.vaisseau.px, jeu.vaisseau.py, jeu.vaisseau.pz) != apres
	_resultat(ferme and int(jeu.helios.programme("tangage.program").get("version", 0)) == 1 and pris and bouge,
		"Jeu : UPLOAD puis retour au vol",
		"écran fermé, image 3D revenue : %s ; tangage.program v%d installé ; stick en haut : nez bas pris par le programme : %s ; le vol a repris : %s." % [
		ferme, int(jeu.helios.programme("tangage.program").get("version", 0)), pris, bouge])

	# F7 à nouveau : ce que le programme a écrit en vol est dans le terminal ; STOP rend les propulseurs
	jeu.clics["helios9_ecran"] = true
	await _attendre(2)
	e = jeu.ecran_helios
	var journal: String = _texte_terminal(e) if e != null else ""
	if e != null:
		e.stop()
		e.fermer()
	await _attendre(3)
	Input.action_release("tangage_haut")
	await _attendre(3)
	var rendu := not bool(_propulseur(jeu.vaisseau, "nez bas").get("programme", false))
	_resultat(journal.contains("journal de l'ordinateur de bord") and journal.contains("NEZ BAS") and jeu.ecran_helios == null and rendu
		and jeu.helios.statut("tangage.program") == "arrêté",
		"Jeu : le journal du vol, puis STOP",
		"lignes du vol dans le terminal : %s ; STOP puis fermer : nez bas rendu au calcul automatique : %s (« %s »)." % [
		journal.contains("NEZ BAS"), rendu, jeu.helios.statut("tangage.program")])
	jeu.queue_free()
	await _attendre(3)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# RÉPONSES DE GWENAËL (02/12) : pilote automatique prioritaire, commandes du code, plus de cadre, F7 sans figer
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_vol_02_12() -> void:
	# le pilote automatique a la priorité sur les propulseurs ; le programme continue de tourner
	_vider(DOSSIER)
	var vh := _bord(true)
	var v = vh[0]
	var h = vh[1]
	h.installer("nez.program", "always repeat\n    start nez bas\n")
	h.avancer(0.1, v)
	var pris_avant := bool(_propulseur(v, "nez bas").get("programme", false))
	h.ceder(true, v)
	h.avancer(0.1, v)
	var pris_auto := bool(_propulseur(v, "nez bas").get("programme", false))
	var tourne: String = h.statut("nez.program")
	h.ceder(false, v)
	var pris_apres := bool(_propulseur(v, "nez bas").get("programme", false))
	_resultat(pris_avant and not pris_auto and tourne == "en marche" and pris_apres and h.priorite_pilote_auto,
		"Vol : pilote automatique prioritaire",
		"nez bas au programme : %s ; pilote auto en marche → rendu : %s, le programme est « %s » ; pilote auto arrêté → repris : %s." % [
		pris_avant, not pris_auto, tourne, pris_apres])
	h.arreter()

	# commandes du code : la manette quitte le pilotage (sauf le bouton du mode), le clavier reste
	var Commandes = load("res://scripts/commandes.gd")
	_vider(DOSSIER)
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	jeu.helios.dossier = DOSSIER
	jeu.basculer_mode_code()
	var manette_tangage := false
	var clavier_tangage := false
	for ev in InputMap.action_get_events("tangage_haut"):
		if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
			manette_tangage = true
		if ev is InputEventKey:
			clavier_tangage = true
	Input.action_press("tangage_haut", 0.8)
	await _attendre(4)
	var ordre_code: float = jeu.ordres_pilote.x
	var joy_code: float = jeu.helios.joystick.y
	jeu.basculer_mode_code()
	Input.action_press("tangage_haut", 0.8)   # (changer les liaisons relâche les actions : on appuie à nouveau)
	await _attendre(4)
	var ordre_normal: float = jeu.ordres_pilote.x
	var joy_normal: float = jeu.helios.joystick.y
	Input.action_release("tangage_haut")
	var manette_rendue := false
	for ev in InputMap.action_get_events("tangage_haut"):
		if ev is InputEventJoypadMotion:
			manette_rendue = true
	_resultat(not manette_tangage and clavier_tangage and manette_rendue and ordre_code == 0.0 and joy_code > 700.0
		and ordre_normal > 0.7 and joy_normal == 0.0,
		"Vol : commandes du code / commandes normales",
		"code : manette retirée du tangage %s, clavier gardé %s, ordre au vaisseau %.2f, joystick des programmes %.0f ; normal : ordre %.2f, joystick %.0f, manette rendue %s." % [
		not manette_tangage, clavier_tangage, ordre_code, joy_code, ordre_normal, joy_normal, manette_rendue])

	var nom_mode := ""
	for a in Commandes.ACTIONS:
		if String(a[0]) == "mode_code":
			nom_mode = String(a[2])
	_resultat(nom_mode == "p:%d" % KEY_F8 and Commandes.COMBO_BOUTONS == [6, 4] and Commandes.COMBO_DUREE == 2.0
		and Commandes.NOMS_PROGRAMME[0] == "croix" and Commandes.NOMS_PROGRAMME[2] == "carré" and Commandes.NOMS_PROGRAMME[9] == "l1",
		"Vol : bouton du mode et noms des boutons",
		"F8 ou Options + Créer tenus %.0f s ; boutons : %s, %s, %s…" % [Commandes.COMBO_DUREE, Commandes.NOMS_PROGRAMME[0], Commandes.NOMS_PROGRAMME[2], Commandes.NOMS_PROGRAMME[9]])

	# plus de cadre en vol : une ligne dans les infos
	jeu.helios.installer("nez.program", "always repeat\n    start nez bas\n")
	await _attendre(5)
	jeu._mettre_a_jour_hud()   # (les infos du vol ne sont recalculées qu'en vue extérieure)
	jeu.basculer_mode_code()
	await _attendre(2)
	var msg := String(jeu.message.text)
	jeu.basculer_mode_code()
	_resultat(not jeu.helios_hud.visible and String(jeu.hud.text).contains("HELIOS-9") and String(jeu.hud.text).contains("nez.program")
		and msg.contains("COMMANDES DU CODE"),
		"Vol : plus de cadre HELIOS-9",
		"cadre visible : %s ; ligne dans les infos du vol : %s ; message du changement de mode : « %s »." % [
		jeu.helios_hud.visible, String(jeu.hud.text).contains("nez.program"), msg])
	jeu.helios.arreter()
	jeu.queue_free()
	await _attendre(3)



# ═══════════════════════════════════════════════════════════════════════════════════════════
# CATALOGUE DES VERSIONS (réponses de Gwenaël du 02/12, points 29, 31 et 48)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_catalogue() -> void:
	# le numéro « de style » : moins d'un quart changé → +0.25, jusqu'à la moitié → +0.5, sinon version entière suivante
	var n := [Catalogue.suivante("1", 0.1), Catalogue.suivante("1", 0.25), Catalogue.suivante("1", 0.4),
		Catalogue.suivante("1.25", 0.5), Catalogue.suivante("1.75", 0.8), Catalogue.suivante("2", 1.0)]
	var dix := ""
	for k in 10:
		dix += "# note %d\n" % k
	var part1: float = Catalogue.part_changee(dix, dix.replace("note 3", "remarque 3"))
	var part0: float = Catalogue.part_changee(dix, dix)
	_resultat(n == ["1.25", "1.25", "1.5", "1.75", "2", "3"] and is_equal_approx(part1, 0.1) and part0 == 0.0
		and Catalogue.nom_fichier("Mon vaisseau/2") == "Mon_vaisseau_2.json",
		"Catalogue : numéros de version",
		"%s ; 1 ligne sur 10 changée = %.2f ; texte identique = %.2f ; fichier « %s »." % [n, part1, part0, Catalogue.nom_fichier("Mon vaisseau/2")])

	# chaque UPLOAD est rangé (en vol) ; un texte identique ne fait pas de nouvelle version ; le catalogue est sur le disque
	_vider(DOSSIER)
	_vider(DOSSIER_CATALOGUES)
	var vh := _bord(true)
	var h = vh[1]
	h.brancher_catalogue("Essai catalogue")
	var t1 := "always repeat\n    ask y\n" + dix.substr(0, dix.find("# note 8"))   # 10 lignes
	var t2 := t1.replace("note 3", "remarque 3")
	var t3 := "always repeat\n    ask x\n"
	h.installer("cat.program", t1)
	var e1: String = h.etiquette("cat.program")
	h.installer("cat.program", t1)
	var e1b: String = h.etiquette("cat.program")
	h.installer("cat.program", t2)
	var e2: String = h.etiquette("cat.program")
	h.installer("cat.program", t3)
	var e3: String = h.etiquette("cat.program")
	var relu = Catalogue.new("Essai catalogue", DOSSIER_CATALOGUES)
	var vs: Array = relu.versions("cat.program")
	var txt_journal := ""
	for l in h.journal:
		txt_journal += String(l["text"]) + "\n"
	_resultat(e1 == "v1" and e1b == "v1" and e2 == "v1.25" and e3 == "v2" and vs.size() == 3 and relu.installee("cat.program") == "2"
		and relu.texte("cat.program", "1.25") == t2 and txt_journal.contains("rangé comme v1.25") and h.ligne_etat().contains("cat.program v2"),
		"Catalogue : chaque UPLOAD est rangé",
		"%s, %s (même texte), %s, %s ; %d versions sur le disque, installée %s ; ligne d'état « %s »." % [e1, e1b, e2, e3, vs.size(), relu.installee("cat.program"), h.ligne_etat()])

	# réinstaller une ancienne version en vol : elle tourne tout de suite, sans nouvelle version
	var r: Dictionary = h.reinstaller("cat.program", "1")
	var relu2 = Catalogue.new("Essai catalogue", DOSSIER_CATALOGUES)
	_resultat(bool(r["ok"]) and h.etiquette("cat.program") == "v1" and h.statut("cat.program") == "en marche"
		and relu2.installee("cat.program") == "1" and relu2.versions("cat.program").size() == 3 and String(r["texte"]) == t1,
		"Catalogue : réinstaller une ancienne version en vol",
		"%s ; %s, %s ; installée %s, %d versions." % [r["text"], h.etiquette("cat.program"), h.statut("cat.program"), relu2.installee("cat.program"), relu2.versions("cat.program").size()])

	# partie suivante : l'ordinateur de bord retrouve la version installée, arrêtée ; RUN la lance
	var vh2 := _bord(true)
	var h2 = vh2[1]
	h2.brancher_catalogue("Essai catalogue")
	var dit: String = h2.restaurer()
	var st_avant: String = h2.statut("cat.program")
	var pilotes_avant: int = h2.pilotes.size()
	var run: Dictionary = h2.relancer("cat.program")
	_resultat(dit.contains("cat.program v1") and h2.etiquette("cat.program") == "v1" and st_avant == "arrêté" and pilotes_avant == 0
		and bool(run["ok"]) and h2.statut("cat.program") == "en marche" and String(run["text"]).contains("v1"),
		"Catalogue : retrouvé à la partie suivante (arrêté)",
		"« %s » ; statut %s, %d propulseurs pris ; RUN : %s → %s." % [dit, st_avant, pilotes_avant, run["text"], h2.statut("cat.program")])

	# un autre vaisseau a son propre catalogue
	var vh3 := _bord(true)
	var h3 = vh3[1]
	h3.brancher_catalogue("Autre vaisseau")
	_resultat(h3.restaurer() == "" and h3.programmes.is_empty() and h3.etiquette("cat.program") == "",
		"Catalogue : un par vaisseau", "le vaisseau « Autre vaisseau » ne retrouve rien de « Essai catalogue ».")

	# au hangar : choisir une version la prépare pour le prochain vol ; l'écran la remet dans le fichier
	_ecrire_fichier("cat.program", t3)
	var vh4 := _bord(false)
	var h4 = vh4[1]
	h4.brancher_catalogue("Essai catalogue")
	var e = _ecran(h4, false)
	await _attendre(3)
	e.ouvrir("cat.program")
	await _attendre(2)
	var liste: Array = e.versions_catalogue("cat.program")
	var ok_choix: bool = e.choisir_version("cat.program", "1.25")
	await _attendre(2)
	var relu3 = Catalogue.new("Essai catalogue", DOSSIER_CATALOGUES)
	var fichier_disque := FileAccess.get_file_as_string(DOSSIER.path_join("cat.program"))
	var badge: Label = null
	if e.lignes_fichiers.has("cat.program"):
		badge = (e.lignes_fichiers["cat.program"] as Control).find_child("Texte", true, false)
	_resultat(liste.size() == 3 and ok_choix and relu3.installee("cat.program") == "1.25" and h4.etiquette("cat.program") == "v1.25"
		and fichier_disque == t2 and e.editeur.text == t2 and not e.modifie("cat.program") and badge != null and badge.text == "v1.25"
		and String(e.sb_installe.text).contains("v1.25"),
		"Catalogue : choisir une version au hangar (écran)",
		"%d versions listées ; installée %s ; fichier remis à la v1.25 : %s ; badge « %s » ; barre « %s »." % [
			liste.size(), relu3.installee("cat.program"), fichier_disque == t2, badge.text if badge != null else "?", e.sb_installe.text])
	# Ctrl+Z dans l'éditeur ramène le texte d'avant le retour de version
	e.editeur.undo()
	_resultat(e.editeur.text == t3, "Catalogue : Ctrl+Z annule le retour de version", "texte après Ctrl+Z = la v2 : %s." % (e.editeur.text == t3))
	e.queue_free()
	await _attendre(2)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# PLUSIEURS ORDINATEURS (étape 4, les bases ; point 33)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_plusieurs_ordinateurs() -> void:
	_vider(DOSSIER)
	_vider(DOSSIER_CATALOGUES)
	var vh := _bord(true)
	var h = vh[1]
	h.brancher_catalogue("Essai réseau")
	var o2: Dictionary = h.ajouter_ordinateur()
	var o3: Dictionary = h.ajouter_ordinateur("navigation")
	var refuse: Dictionary = h.ajouter_ordinateur("navigation")
	_resultat(h.ordis.size() == 3 and String(o2.get("nom", "")) == "ordinateur 2" and String(o2.get("ip", "")) == "166.016.901"
		and String(o3.get("ip", "")) == "166.016.902" and refuse.is_empty() and h.catalogue.ordinateurs.size() == 2,
		"Plusieurs ordinateurs : en ajouter",
		"%s ; nom déjà pris refusé : %s ; %d gardés dans le catalogue." % [h.ordis.map(func(o): return "%s %s" % [o["nom"], o["ip"]]), refuse.is_empty(), h.catalogue.ordinateurs.size()])

	# le même fichier sur deux ordinateurs : deux programmes à part ; un message va de l'un à l'autre par son adresse
	h.choisi = 0
	h.installer("ecoute.program", "always repeat\n    receive\n")
	h.choisi = 1
	h.installer("parle.program", "send \"BONJOUR\" to 166.016.900\n")
	h.installer("ecoute.program", "always repeat\n    receive\n")
	h.avancer(0.5, vh[0])
	var recu := false
	var tout := ""
	for l in h.journal:
		tout += "[%s %s] %s\n" % [l["fichier"], l["type"], l["text"]]
		if String(l["fichier"]) == "ecoute.program" and String(l["text"]).contains("BONJOUR"):
			recu = true
	var sur_bord: Dictionary = h.programme("ecoute.program", 0)
	var sur_2: Dictionary = h.programme("ecoute.program", 1)
	_resultat(recu and not sur_bord.is_empty() and not sur_2.is_empty() and int(sur_bord["ordinateur"]) != int(sur_2["ordinateur"])
		and h.programme("parle.program", 0).is_empty() and h.ligne_etat().contains("@ ordinateur 2"),
		"Plusieurs ordinateurs : un programme chacun, messages par adresse",
		"reçu : %s ; ligne d'état « %s »%s" % [recu, h.ligne_etat(), "" if recu else "\n" + tout])

	# le catalogue garde la version installée sur chaque ordinateur, et les ordinateurs reviennent à la partie suivante
	var vh2 := _bord(true)
	var h2 = vh2[1]
	h2.brancher_catalogue("Essai réseau")
	var dit: String = h2.restaurer()
	_resultat(h2.ordis.size() == 3 and String(h2.ordis[2]["nom"]) == "navigation" and String(h2.ordis[2]["ip"]) == "166.016.902"
		and h2.statut("ecoute.program", 0) == "arrêté" and h2.statut("ecoute.program", 1) == "arrêté" and h2.etiquette("parle.program", 1) == "v1"
		and dit.contains("(ordinateur 2)"),
		"Plusieurs ordinateurs : retrouvés à la partie suivante",
		"%d ordinateurs ; « %s »." % [h2.ordis.size(), dit])

	# l'écran : la liste des ordinateurs, en choisir un, en ajouter un
	var e = _ecran(h2, true)
	await _attendre(3)
	var items := choix_items(e.choix_ordi)
	e.choisir_ordinateur(1)
	await _attendre(1)
	var carte_ok: bool = e.carte_ip.text == "166.016.901" and String(e.sb_ordi.text).contains("ORDINATEUR 2")
	var ajoute: bool = e.ajouter_ordinateur()
	await _attendre(1)
	var items2 := choix_items(e.choix_ordi)
	_resultat(items.size() == 4 and items[3].contains("AJOUTER") and carte_ok and ajoute and h2.ordis.size() == 4 and h2.choisi == 3
		and items2.size() == 5 and e.carte_ip.text == "166.016.903",
		"Plusieurs ordinateurs : l'écran HELIOS-9",
		"liste %s ; choisi l'ordinateur 2 : %s ; ajouté : %s (choisi : %d, adresse %s)." % [items, carte_ok, ajoute, h2.choisi, e.carte_ip.text])
	e.queue_free()
	await _attendre(2)
	_vider(DOSSIER_CATALOGUES)


static func choix_items(o: OptionButton) -> Array:
	var out := []
	for i in o.item_count:
		out.append(o.get_item_text(i))
	return out


# ═══════════════════════════════════════════════════════════════════════════════════════════
# ORDINATEURS POSÉS DANS L'ATELIER (04/12/2026)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_ordinateurs_poses() -> void:
	_vider(DOSSIER)
	_vider(DOSSIER_CATALOGUES)
	# le chasseur de départ + deux ordinateurs posés dans l'atelier (symétrie)
	var base = Plan.par_defaut()
	var ed = Edition.new(base.donnees, base.chemin)
	ed.ajouter("ordinateur", {}, Transform3D(Basis.IDENTITY, Vector3(0.6, 0.2, 1.0)), "Fuselage", "", true)
	ed.cabler_d_office()   # (09/12 : leur courant, depuis la batterie de bord)
	var v = VaisseauPhysique.new(ed.plan())
	var h = OrdinateursBord.new(v, true)
	h.dossier = DOSSIER
	h.brancher_catalogue("Essai posés")
	var noms: Array = h.ordis.map(func(o): return "%s %s" % [o["nom"], o["ip"]])
	_resultat(h.ordis.size() == 3 and String(h.ordis[1]["ip"]) == "166.016.801" and String(h.ordis[2]["ip"]) == "166.016.802"
		and h.pose_dans_atelier(1) and h.pose_dans_atelier(0) and h.catalogue.ordinateurs.is_empty(),
		"Ordinateurs posés : ils rejoignent le réseau au début du vol",
		"%s ; rien recopié dans le catalogue : %s." % [noms, h.catalogue.ordinateurs.is_empty()])

	# un programme sur l'ordinateur posé parle à l'ordinateur de bord ; un autre fait pousser un propulseur
	h.choisi = 0
	h.installer("ecoute.program", "always repeat\n    receive\n")
	h.choisi = 1
	h.installer("parle.program", "send \"POSE\" to 166.016.900\n")
	h.avancer(0.5, v)
	var recu := false
	for l in h.journal:
		if String(l["fichier"]) == "ecoute.program" and String(l["text"]).contains("POSE"):
			recu = true
	_resultat(recu and h.ligne_etat().contains("@ " + String(h.ordis[1]["nom"])),
		"Ordinateurs posés : un programme dessus parle au réseau",
		"reçu : %s ; « %s »." % [recu, h.ligne_etat()])

	# l'écran HELIOS-9 au hangar : ils sont dans la liste (▣), la carte dit « posé dans l'atelier »
	var h2 = OrdinateursBord.new(VaisseauPhysique.new(ed.plan()), false)
	h2.dossier = DOSSIER
	var e = _ecran(h2, false)
	await _attendre(3)
	var items := choix_items(e.choix_ordi)
	e.choisir_ordinateur(2)
	await _attendre(1)
	_resultat(items.size() == 4 and String(items[1]).begins_with("▣") and String(items[0]).begins_with("▣")
		and e.carte_ip.text == "166.016.802" and e.carte_role.text.begins_with("Posé dans l'atelier"),
		"Ordinateurs posés : l'écran HELIOS-9",
		"liste %s ; carte « %s » %s." % [items, e.carte_role.text, e.carte_ip.text])
	e.queue_free()
	await _attendre(2)
	_vider(DOSSIER_CATALOGUES)


# ═══════════════════════════════════════════════════════════════════════════════════════════
# CAPTEURS POSÉS DANS L'ATELIER (étape 10, 04/12/2026)
# ═══════════════════════════════════════════════════════════════════════════════════════════

func _tests_capteurs() -> void:
	_vider(DOSSIER)
	_vider(DOSSIER_CATALOGUES)
	var base = Plan.par_defaut()
	var ed = Edition.new(base.donnees, base.chemin)
	var b_radar := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD)   # sa face (+Y) vers le bas
	ed.ajouter("altimetre_radar", {}, Transform3D(b_radar, Vector3(0.0, -0.75, 0.5)), "Fuselage")
	ed.ajouter("accelerometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)), "Fuselage")
	ed.cabler_d_office()   # (09/12 : courant de la batterie, câble de données vers l'ordinateur de bord)
	var v = VaisseauPhysique.new(ed.plan())
	v.gm = 9.81 * 600000.0 * 600000.0
	v.rayon_planete = 600000.0
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var h = OrdinateursBord.new(v, true)
	h.dossier = DOSSIER
	h.brancher_catalogue("Essai capteurs")
	var noms := h.noms_capteurs()
	var ok_check: bool = bool(h.moteur.check("ask radar1\nshow radar1\n", h.noms_appareils(), true, OrdinateursBord.NOM_MACHINE, h.valeurs_capteurs)["ok"])
	var refuse: bool = not bool(h.moteur.check("ask radar1\n", h.noms_appareils(), true, OrdinateursBord.NOM_MACHINE)["ok"])
	_resultat(Array(noms) == ["radar1", "accel1_x", "accel1_y", "accel1_z"] and ok_check and refuse and h.liste_appareils().contains("radar1"),
		"Capteurs : l'ordinateur de bord les connaît",
		"%s ; ask radar1 accepté : %s, refusé sans les capteurs : %s." % [noms, ok_check, refuse])

	# un petit automatisme : il lit le radar et l'accéléromètre, et dit s'il est posé
	h.installer("capteurs.program", "always repeat\n    ask radar1\n    ask accel1_y\n    if accel1_y > 9\n        show \"POSE\"\n    else\n        show \"EN L'AIR\"\n    wait (30)\n")
	h.avancer(0.3, v)
	var au_sol := _journal_contient(h, "POSE")
	# en orbite : plus de sol sous le radar, plus de poids sur l'accéléromètre
	v.placer_en_orbite(250000.0)
	v.acceleration_ressentie = Vector3.ZERO
	h.avancer(1.0, v)
	var en_vol := _journal_contient(h, "EN L'AIR")
	_resultat(au_sol and en_vol and float(h.valeurs_capteurs["radar1"]) == -1.0 and absf(float(h.valeurs_capteurs["accel1_y"])) < 0.2,
		"Capteurs : un programme les lit en vol",
		"au sol « POSE » : %s ; en orbite « EN L'AIR » : %s ; radar %s, accel y %s." % [au_sol, en_vol,
			h.valeurs_capteurs["radar1"], h.valeurs_capteurs["accel1_y"]])

	# l'écran HELIOS-9 au hangar : les capteurs sont dans les composants, TEST les lit (valeur au hangar)
	var v2 = VaisseauPhysique.new(ed.plan())
	v2.gm = v.gm
	v2.rayon_planete = v.rayon_planete
	v2.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var h2 = OrdinateursBord.new(v2, false)
	h2.dossier = DOSSIER
	var e = _ecran(h2, false)
	await _attendre(3)
	var dans_liste: bool = e.composants.has("radar1") and e.composants.has("accel1_z")
	_resultat(dans_liste and int(e.compte_composants.text) == e.noms_appareils.size() + 4,
		"Capteurs : dans la liste des composants de l'écran HELIOS-9",
		"radar1 : %s ; %s composants ; radar1 affiche « %s »." % [dans_liste, e.compte_composants.text,
			(e.composants["radar1"] as Label).text if dans_liste else "?"])
	e.queue_free()
	await _attendre(2)


## 05/12 : « put power(x) to (N) » règle vraiment la poussée (avant, la valeur était ignorée : plein gaz), la fiche de
## vol du vaisseau (poids, parts de poussée, propulseurs qui font tourner) et un vrai pilote HEL-Lang qui tient l'altitude.
func _tests_pilote() -> void:
	_vider(DOSSIER)
	var w = BancVol.vaisseau("stationnaire", 200.0)
	var h = OrdinateursBord.new(w)
	h.dossier = DOSSIER
	h.installer("puissance.program", "start central\nhaut = 50000\nput power(central) to (haut)\nwait (600)\n", 0)
	for i in 6:
		h.avancer(1.0 / 60.0, w)
	var niv := float(h.niveaux.get("moteur_central", -1.0))
	_resultat(absf(niv - 0.25) < 0.001, "HEL-Lang : put power règle la poussée",
		"put power(central) to (50000) sur un moteur de 200 kN : niveau %.3f (attendu 0,25)" % niv)
	var f: Dictionary = h.fiche_vol(w)
	var somme := 0.0
	for n in f["parts"]:
		somme += float(f["parts"][n])
	var ok_fiche: bool = absf(somme - 1.0) < 0.01 and absf(float(f["parts"].get("central", 0.0)) - 0.583) < 0.01 \
		and (f["rotations"].get("x+", []) as Array).has("nez bas") and (f["rotations"].get("z-", []) as Array).has("bout aile haut gauche")
	_resultat(ok_fiche, "Fiche de vol du chasseur (pour R-7)", OrdinateursBord.texte_fiche(f))
	var code := "poids = %d\ngain = poids / 20\ncible = 200\nstart central\nstart levage gauche\nstart levage droit\nalways repeat\n" % int(f["poids"]) \
		+ "    ask nav1_alt\n    ask nav1_vv\n    voulue = (cible - nav1_alt) / 10\n    poussee = poids + (voulue - nav1_vv) * gain\n"
	for n in f["parts"]:
		code += "    put power(%s) to (poussee * %s)\n" % [n, str(f["parts"][n])]
	var r: Dictionary = BancVol.voler({"programme": code, "epreuve": "stationnaire", "cible": 200, "depart": 200, "duree": 30})
	_resultat(bool(r["reussi"]), "Pilote HEL-Lang : tenir 200 m (banc de vol)", String(r["bilan"]))


## 05/12 (Gwenaël : « que R-7 s'adapte à chaque vaisseau que je crée dans l'atelier ») : noms des propulseurs posés,
## assiette de la centrale, fiche de vol d'un vaisseau quelconque (se redresser, raison quand c'est impossible),
## et un pilote qui le tient en l'air SANS le stabilisateur du jeu.
func _tests_chaque_vaisseau() -> void:
	_resultat(OrdinateursBord.nom_hel("Propulseur d'orientation 3 gauche") == "Propulseur d orientation 3 gauche",
		"Nom HEL d'une pièce de l'atelier (apostrophe)", OrdinateursBord.nom_hel("Propulseur d'orientation 3 gauche"))
	var w = BancVol.vaisseau("stationnaire", 200.0, 1012)
	var h = OrdinateursBord.new(w)
	var props := 0
	for n in h.noms_appareils():
		props += 1 if String(n).begins_with("Propulseur d orientation") else 0
	_resultat(props >= 4 and h.noms_refuses.is_empty(), "Les propulseurs d'orientation posés sont des appareils HEL-Lang",
		"%d propulseurs, refusés : %s" % [props, h.noms_refuses])
	var f: Dictionary = h.fiche_vol(w)
	var ok_f: bool = f["raison"] == "" and not (f["redresser"] as Dictionary).is_empty() and String(f["axes_moteurs"]) == "z"
	_resultat(ok_f, "Fiche d'un vaisseau à 2 moteurs gauche/droite : roulis par les moteurs, tangage par les propulseurs",
		OrdinateursBord.texte_fiche(f))
	# l'assiette : nez qui monte (rotation x positive) → le tangage monte
	var w2 = BancVol.vaisseau("stationnaire", 2000.0, 1013)
	var h2 = OrdinateursBord.new(w2)
	w2.omega = Vector3(0.1, 0.0, 0.0)
	for i in 60:
		w2.commander(0.0, 0.0, 0.0, 0.0)
		w2.pas(1.0 / 120.0)
	var m: Dictionary = h2.capteurs.lire(w2, 0.0, false)
	_resultat(absf(float(m["nav1_tangage"]) - 2.86) < 0.1 and absf(float(m["nav1_roulis"])) < 0.1,
		"Centrale de navigation : tangage et roulis", "après 0,5 s à 0,1 rad/s en x : tangage %s°, roulis %s°" % [m["nav1_tangage"], m["nav1_roulis"]])
	# un seul moteur décalé, pas de propulseur : la fiche dit pourquoi il ne peut pas voler droit
	var w3 = BancVol.vaisseau("stationnaire", 200.0, 1001)
	var f3: Dictionary = OrdinateursBord.new(w3).fiche_vol(w3)
	_resultat(String(f3["raison"]).begins_with("moteurs mal placés") and (f3["parts"] as Dictionary).is_empty(),
		"Fiche d'un vaisseau qui ne peut pas monter droit : la raison", String(f3["raison"]))
	# le pilote de référence tient un vaisseau à 3 moteurs SANS propulseur ni stabilisateur du jeu
	var w4 = BancVol.vaisseau("stationnaire", 200.0, 1013)
	var h4 = OrdinateursBord.new(w4)
	var code := BancVol.programme_reference(h4.fiche_vol(w4), h4.noms_capteurs(), 250.0)
	var r: Dictionary = BancVol.voler({"programme": code, "epreuve": "stationnaire", "cible": 250, "depart": 220, "duree": 60,
		"vaisseau": 1013, "stabilisateur_jeu": false})
	_resultat(bool(r["reussi"]), "Pilote qui se redresse : 3 moteurs, aucun propulseur, stabilisateur du jeu éteint", String(r["bilan"]))


func _journal_contient(h, texte: String) -> bool:
	for l in h.journal:
		if String(l["text"]).contains(texte):
			return true
	return false
