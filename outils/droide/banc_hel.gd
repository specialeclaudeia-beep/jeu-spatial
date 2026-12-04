extends SceneTree
## Banc de mesure HEL-Lang de R-7 (demandes écrites à la main, jamais vues à l'entraînement) :
## écrire 12, expliquer 6, corriger 6. Deux temps :
##   -- preparer <banc.json> <demandes.jsonl>    vérifie les réponses attendues par le moteur et écrit les demandes
##                                                (pour « corriger », avec la VRAIE erreur du moteur)
##   -- noter <demandes.jsonl> <sorties.jsonl>   note ce que le modèle a répondu (evaluer_banc.py)
## Écrire / corriger : juste = accepté par le moteur ET identique à l'attendu (espaces de fin ignorés).
## Expliquer : juste = tous les mots-clés attendus présents (durées en secondes, appareils, seuils…).
const DroideHel = preload("res://scripts/droide_hel.gd")

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "preparer":
		_preparer(a[1], a[2])
	else:
		_noter(a[1], a[2])
	quit()


func _preparer(chemin: String, sortie_chemin: String) -> void:
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	var apps := PackedStringArray(b["appareils"])
	var f := FileAccess.open(sortie_chemin, FileAccess.WRITE)
	var systeme := DroideHel.consigne_courte(apps)
	for e in b["ecrire"]:
		var v := DroideHel.verifier(e["attendu"], apps)
		assert(v["ok"], "attendu refusé : " + str(v))
		if not v["ok"]:
			print("ATTENDU REFUSÉ ", e["attendu"], v)
		f.store_line(JSON.stringify({"sorte": "ecrire", "systeme": systeme, "demande": e["demande"], "attendu": e["attendu"], "appareils": apps}))
	for e in b["expliquer"]:
		var v := DroideHel.verifier(e["code"], apps)
		if not v["ok"]:
			print("CODE REFUSÉ ", e["code"], v)
		f.store_line(JSON.stringify({"sorte": "expliquer", "systeme": systeme, "demande": DroideHel.demande_explication(e["code"]), "mots": e["mots"], "appareils": apps}))
	for e in b["corriger"]:
		var faux := DroideHel.verifier(e["faux"], apps)
		var bon := DroideHel.verifier(e["attendu"], apps)
		if faux["ok"] or not bon["ok"]:
			print("CORRECTION MAL POSÉE ", e, faux, bon)
		f.store_line(JSON.stringify({"sorte": "corriger", "systeme": systeme, "demande": DroideHel.demande_correction(e["faux"], faux["erreurs"]), "attendu": e["attendu"], "appareils": apps}))
	print("banc prêt : ", sortie_chemin)


static func _net(t: String) -> String:
	var l := PackedStringArray()
	for x in t.strip_edges().split("\n"):
		l.append(x.rstrip(" \t"))
	return "\n".join(l)


func _noter(_demandes: String, sorties: String) -> void:
	var score := {"ecrire": [0, 0, 0], "expliquer": [0, 0, 0], "corriger": [0, 0, 0]}   # juste, accepté, total
	var f := FileAccess.open(sorties, FileAccess.READ)
	while not f.eof_reached():
		var l := f.get_line()
		if l.strip_edges() == "":
			continue
		var e: Dictionary = JSON.parse_string(l)
		var s: Array = score[e["sorte"]]
		s[2] += 1
		var rep := String(e["sortie"])
		var juste := false
		if e["sorte"] == "expliquer":
			var manque := PackedStringArray()
			for m in e["mots"]:
				if rep.to_lower().find(String(m).to_lower()) < 0:
					manque.append(m)
			juste = manque.is_empty()
			s[1] += 1 if manque.size() <= 1 else 0
			if not juste:
				print("[expliquer] manque ", manque, " dans : ", rep)
		else:
			var code := DroideHel.extraire_code(rep)
			var v := DroideHel.verifier(code, PackedStringArray(e["appareils"]))
			s[1] += 1 if v["ok"] else 0
			juste = v["ok"] and _net(code) == _net(e["attendu"])
			if not juste:
				print("[%s] %s\n--- écrit :\n%s\n--- %s\n" % [e["sorte"], e["demande"], code, "accepté" if v["ok"] else v["erreurs"]])
		s[0] += 1 if juste else 0
	print("RÉSULTAT écrire %d/%d (acceptés %d) ; expliquer %d/%d (presque %d) ; corriger %d/%d (acceptés %d)" % [
		score.ecrire[0], score.ecrire[2], score.ecrire[1], score.expliquer[0], score.expliquer[2], score.expliquer[1],
		score.corriger[0], score.corriger[2], score.corriger[1]])
