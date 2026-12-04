extends SceneTree
## Garde seulement les exemples que le VRAI moteur HEL-Lang accepte (Helios9.check, appareils exacts),
## et leur ajoute la consigne courte du droïde. Usage :
##   godot --headless --path . -s outils/droide/verifier_exemples.gd -- brut.jsonl verifies.jsonl
const DroideHel = preload("res://scripts/droide_hel.gd")

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var entree := FileAccess.open(a[0], FileAccess.READ)
	var sortie := FileAccess.open(a[1], FileAccess.WRITE)
	var bons := 0
	var refuses := 0
	while not entree.eof_reached():
		var l := entree.get_line()
		if l.strip_edges() == "":
			continue
		var e: Dictionary = JSON.parse_string(l)
		var apps := PackedStringArray(e["appareils"])
		var v := DroideHel.verifier(String(e["programme"]), apps)
		if bool(v["ok"]):
			e["systeme"] = DroideHel.consigne_courte(apps)
			sortie.store_line(JSON.stringify(e))
			bons += 1
		else:
			refuses += 1
			if refuses <= 10:
				print("REFUSÉ : ", e["demande"], " → ", v["erreurs"], "\n", e["programme"])
	print("Exemples acceptés par le moteur : %d, refusés : %d" % [bons, refuses])
	quit()
