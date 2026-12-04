extends RefCounted
## Fil « 20 i/s » (04/12/2026) : FUSION des pièces immobiles du vaisseau (technique du « static batching »,
## jeux des années 2000). Le modèle du chasseur compte ~130 pièces et ~270 surfaces : la carte graphique
## recevait un ordre de dessin pour chacune, et encore un pour chaque passe d'ombre. Sur une puce Intel
## (pilote OpenGL de Windows), chaque ordre coûte du temps au processeur.
##
## Ici, les surfaces qui ont EXACTEMENT la même matière (même programme, mêmes réglages) et le même parent
## sont réunies en un seul maillage : le dessin est identique au pixel près (mêmes triangles, mêmes
## couleurs), seulement envoyé en un seul ordre. Les pièces qui bougent toutes seules gardent leur nœud :
## celles qui portent des « extras » de Blender (leviers, boutons, voyants, train, lueurs, ressorts…) et
## tout ce qui est dessous, celles dont le nom est cherché ailleurs dans le jeu, les vitres, ce qui émet
## de la lumière (écrans, voyants, tuyères). Une pièce qui a des enfants garde son nœud (vide) pour eux. Une pièce rangée sous un
## nœud qui bouge (charnière d'aile…) est fusionnée avec ses voisines SOUS ce nœud : elle bouge toujours avec lui.

## Débuts de noms des nœuds que le jeu, l'atelier ou le modèle font bouger ou retrouvent par leur nom.
const NOMS_GARDES := ["Charniere", "Train", "Pied", "Jambe", "Pivot", "Moteur_levage", "Amortisseur",
	"Ressort", "Roue", "Ecran", "Fuselage", "Cockpit_verriere", "Oeil", "Point", "Droide", "Panache",
	"Lueur", "Jet", "Casque", "Visiere"]


## Renseignements de Blender qui ne font rien bouger.
const EXTRAS_SIMPLES := ["matiere", "masse_kg", "note"]
## Renseignements d'un nœud parent que le jeu retrouve (cockpit : leviers, boutons, voyants, écrans ; droïde).
const EXTRAS_COMMANDES := ["action", "commande", "voyant", "ecran", "outil", "moteur"]


## Fusionne sous `racine`. `exclus` : nœuds dont tout le sous-arbre doit rester tel quel.
## Renvoie {"avant": surfaces, "apres": surfaces, "fusions": [MeshInstance3D créés]}.
## `seuls` : nœuds gardés eux-mêmes (pièces cachées en vue cockpit), mais dont les enfants peuvent être fusionnés
## entre eux (ils restent sous ce nœud).
static func fusionner(racine: Node3D, exclus: Array = [], seuls: Array = []) -> Dictionary:
	var groupes := {}     # clé → {parent, matiere, ombre, couches, parts: [[MeshInstance3D, surface]]}
	var avant := 0
	var garde_sous := {}
	for n in exclus:
		if n != null and is_instance_valid(n):
			garde_sous[(n as Node).get_instance_id()] = true
	var garde_seul := {}
	for n in seuls:
		if n != null and is_instance_valid(n):
			garde_seul[(n as Node).get_instance_id()] = true
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		avant += mi.mesh.get_surface_count()
		if garde_seul.has(mi.get_instance_id()) or not _fusionnable(mi, racine, garde_sous):
			continue
		var parent := mi.get_parent() as Node3D
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat := mi.get_active_material(s)
			if not (mat is ShaderMaterial) or not _matiere_simple(mat as ShaderMaterial):
				continue
			var cle := "%d|%s|%d|%d" % [parent.get_instance_id(), signature(mat as ShaderMaterial, PAR_SOMMET), mi.cast_shadow,
				mi.layers]
			if not groupes.has(cle):
				groupes[cle] = {"parent": parent, "matiere": mat, "ombre": mi.cast_shadow, "couches": mi.layers, "parts": []}
			(groupes[cle]["parts"] as Array).append([mi, s])
	# un groupe d'une seule surface ne gagne rien : on le laisse tel quel
	for cle in groupes.keys():
		if (groupes[cle]["parts"] as Array).size() < 2:
			groupes.erase(cle)
	var fusionnees := {}   # MeshInstance3D → [surfaces fusionnées]
	var fusions := []
	for cle in groupes:
		var g: Dictionary = groupes[cle]
		for p in g["parts"]:
			if not fusionnees.has(p[0]):
				fusionnees[p[0]] = []
			(fusionnees[p[0]] as Array).append(p[1])
		var f := _construire(g)
		if f != null:
			fusions.append(f)
	# les pièces fusionnées disparaissent ; celles fusionnées en partie gardent leurs autres surfaces
	for mi in fusionnees:
		var m := mi as MeshInstance3D
		if (fusionnees[mi] as Array).size() == m.mesh.get_surface_count():
			if m.get_child_count() > 0:
				m.mesh = null   # ses enfants (lueur, jet…) restent à leur place
			else:
				m.get_parent().remove_child(m)
				m.queue_free()
		else:
			_retirer_surfaces(m, fusionnees[mi])
	var apres := 0
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		var mi2 := n as MeshInstance3D
		if mi2.mesh != null:
			apres += mi2.mesh.get_surface_count()
	return {"avant": avant, "apres": apres, "fusions": fusions}


static func _fusionnable(mi: MeshInstance3D, racine: Node3D, garde_sous: Dictionary) -> bool:
	if not mi.visible or mi.get_script() != null:
		return false
	# la pièce elle-même : seulement des renseignements (matière, masse, note), rien qui la fasse bouger
	var e = mi.get_meta("extras", {})
	if e is Dictionary:
		for k in (e as Dictionary):
			if not (String(k) in EXTRAS_SIMPLES):
				return false
	var nd: Node = mi
	while nd != null:
		if garde_sous.has(nd.get_instance_id()):
			return false
		var nom := String(nd.name)
		for debut in NOMS_GARDES:
			if nom.begins_with(debut) and nd == mi:
				return false
		if nom.to_lower().contains("verriere") and not nom.to_lower().contains("cadre"):
			return false
		# au-dessus : un levier, un bouton, un voyant, un écran, un outil… est retrouvé par le jeu
		var ea = nd.get_meta("extras", {})
		if nd != mi and ea is Dictionary:
			for k in EXTRAS_COMMANDES:
				if (ea as Dictionary).has(k):
					return false
		if nd == racine:
			break
		nd = nd.get_parent()
	return nd == racine


## Matière du système de lumière, sans émission (rien qui s'allume ou change pendant le vol).
static func _matiere_simple(m: ShaderMaterial) -> bool:
	if m.shader == null or m.next_pass != null:
		return false
	var p := m.shader.resource_path
	if not (p.ends_with("objet.gdshader") or p.ends_with("objet_double.gdshader")):
		return false
	if float(m.get_shader_parameter("emission_luminance")) != 0.0:
		return false
	var ec = m.get_shader_parameter("emission_couleur")
	if ec is Vector3 and (ec as Vector3) != Vector3.ZERO:
		return false
	var tmin = m.get_shader_parameter("trou_min")
	if tmin is Vector3 and (tmin as Vector3) != Vector3.ONE:
		return false   # « trou » dans l'ombre : il est dans le repère de SA pièce
	return true


## Réglages portés par chaque sommet dans une pièce fusionnée (voir objet_commun.gdshaderinc).
const PAR_SOMMET := ["albedo_lin", "metal", "rugosite"]


## Tous les réglages de la matière, en texte (sauf `sauf`) : deux matières de même signature dessinent pareil.
static func signature(m: ShaderMaterial, sauf: Array = []) -> String:
	var morceaux := PackedStringArray([m.shader.resource_path])
	for u in m.shader.get_shader_uniform_list():
		var nom: String = u["name"]
		if nom in sauf:
			continue
		var v = m.get_shader_parameter(nom)
		if v is Object:
			morceaux.append("%s=%d" % [nom, (v as Object).get_instance_id()])
		else:
			morceaux.append("%s=%s" % [nom, var_to_str(v)])
	return "|".join(morceaux)


static func _construire(g: Dictionary) -> MeshInstance3D:
	var parent: Node3D = g["parent"]
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	var matieres := PackedFloat32Array()   # CUSTOM0 : couleur linéaire (3) + métal, 4 nombres par sommet
	var indices := PackedInt32Array()
	for p in g["parts"]:
		var mi := p[0] as MeshInstance3D
		var s: int = p[1]
		var mat := mi.get_active_material(s) as ShaderMaterial
		var alb: Vector3 = mat.get_shader_parameter("albedo_lin") if mat.get_shader_parameter("albedo_lin") != null else Vector3(0.5, 0.5, 0.5)
		var metal: float = mat.get_shader_parameter("metal") if mat.get_shader_parameter("metal") != null else 0.0
		var rug: float = mat.get_shader_parameter("rugosite") if mat.get_shader_parameter("rugosite") != null else 0.5
		var xf := mi.transform
		var retourne := xf.basis.determinant() < 0.0
		var nb := xf.basis.inverse().transposed()
		var a := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns = a[Mesh.ARRAY_NORMAL]
		var us = a[Mesh.ARRAY_TEX_UV]
		var ix = a[Mesh.ARRAY_INDEX]
		var debut := sommets.size()
		var avec_n: bool = ns != null and (ns as PackedVector3Array).size() == vs.size()
		var avec_uv: bool = us != null and (us as PackedVector2Array).size() == vs.size()
		for k in vs.size():
			sommets.append(xf * vs[k])
			normales.append((nb * (ns as PackedVector3Array)[k]).normalized() if avec_n else Vector3.UP)
			uvs.append((us as PackedVector2Array)[k] if avec_uv else Vector2.ZERO)
			uvs2.append(Vector2(rug, 0.0))
			matieres.append_array([alb.x, alb.y, alb.z, metal])
		var liste: PackedInt32Array = ix if ix != null and (ix as PackedInt32Array).size() > 0 else PackedInt32Array(range(vs.size()))
		for k in range(0, liste.size() - 2, 3):
			# une pièce retournée (symétrie, échelle négative) : on remet ses triangles dans le bon sens
			if retourne:
				indices.append_array([debut + liste[k], debut + liste[k + 2], debut + liste[k + 1]])
			else:
				indices.append_array([debut + liste[k], debut + liste[k + 1], debut + liste[k + 2]])
	if sommets.is_empty():
		return null
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV] = uvs
	tableaux[Mesh.ARRAY_TEX_UV2] = uvs2
	tableaux[Mesh.ARRAY_CUSTOM0] = matieres
	tableaux[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mat := (g["matiere"] as ShaderMaterial).duplicate() as ShaderMaterial
	mat.set_shader_parameter("par_sommet", true)
	var f := MeshInstance3D.new()
	f.name = "Fusion_statique"
	f.mesh = am
	f.set_surface_override_material(0, mat)
	f.cast_shadow = g["ombre"]
	f.layers = g["couches"]
	parent.add_child(f)
	return f


## Garde seulement les surfaces non fusionnées d'une pièce (nouveau maillage, mêmes matières).
static func _retirer_surfaces(mi: MeshInstance3D, fusionnees: Array) -> void:
	var am := ArrayMesh.new()
	var mats := []
	for s in mi.mesh.get_surface_count():
		if s in fusionnees:
			continue
		am.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(s), mi.mesh.surface_get_arrays(s))
		mats.append(mi.get_active_material(s))
	mi.mesh = am
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
