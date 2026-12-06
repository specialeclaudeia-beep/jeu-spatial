extends Node3D
## Le hangar de l'atelier. Le vaisseau est posé au centre, nez vers la grande porte (−Z) : c'est par là
## qu'il sort, et le vol commence sur l'aire en béton devant le hangar, au bout de la piste (scripts/piste.gd).
## Le sol porte une grille comme celle de Blender (1 m, 5 m, axes rouge et vert) et la zone de montage.
## « Fond neutre » (vue technique) : murs et toit cachés, fond gris uni, il ne reste que la grille.
## Étape 4 : la SALLE À PART. Le hangar disparaît (sol, murs, dehors) ; à sa place, une salle sombre avec
## un plateau rond éclairé, juste sous la pièce qu'on y a emmenée seule pour l'analyser.
##
## Style (fil « hangar et piste », 06/12/2026, d'après les images de référence de Gwenaël : grand hall
## d'assemblage sombre, tours d'échafaudage jaunes, verrière haute qui laisse entrer le Soleil) :
## - murs en tôle nervurée et toit à fermes dessinés par des programmes de la carte graphique (pas d'image) ;
## - charpentes (tours, passerelles, garde-corps, fermes du toit, pont roulant) en MultiMesh : des centaines de
##   poutres, mais une poignée d'ordres de dessin pour la carte graphique (léger pour le PC) ;
## - une seule lumière avec ombres (le Soleil par la verrière), une lumière douce sans ombres, des rayons de
##   lumière dans la poussière (plaques transparentes), des petites lampes sur les tours.

const LARGEUR := 64.0       # m (x)
const ARRIERE := 26.0       # m : mur du fond à z = +26
const AVANT := -34.0        # m : mur de la porte à z = −34
const HAUTEUR := 30.0       # m
const PORTE_LARGEUR := 34.0
const PORTE_HAUTEUR := 20.0
const FOND_JOUR := Color(0.5, 0.6, 0.74)   # dehors, vu par la porte
const FOND_NEUTRE := Color(0.235, 0.235, 0.24)
const FOND_SALLE := Color(0.055, 0.066, 0.09)
const JAUNE := Color(0.86, 0.62, 0.08)

## Murs : tôle nervurée (une nervure tous les 25 cm), panneaux de 3 × 1,5 m, bas plus sombre et sali,
## bande jaune et noire à 2,4 m. Calculé à partir de la position : un seul programme pour tous les murs.
const SHADER_MUR := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 teinte = vec3(0.20, 0.22, 0.25);
varying vec3 pos_monde;
varying vec3 normale_monde;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hasard(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), u.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	// coordonnée horizontale le long du mur (x ou z selon son orientation)
	float h = abs(normale_monde.x) > 0.5 ? pos_monde.z : pos_monde.x;
	float y = pos_monde.y;
	float nerv = 0.5 + 0.5 * cos(h * 6.2831853 / 0.25);
	float fw = fwidth(h) * 4.0;
	nerv = mix(nerv, 0.5, clamp(fw / 0.25, 0.0, 1.0));   // de loin, les nervures se fondent
	vec2 panneau = floor(vec2(h / 3.0, y / 1.5));
	float var_p = hasard(panneau + 7.0) * 0.16 - 0.08;
	vec3 c = teinte * (0.9 + var_p + 0.12 * nerv);
	// joints des panneaux
	vec2 q = vec2(fract(h / 3.0), fract(y / 1.5));
	float joint = 1.0 - smoothstep(0.0, 0.012, min(min(q.x, 1.0 - q.x) * 3.0, min(q.y, 1.0 - q.y) * 1.5));
	c *= 1.0 - 0.45 * joint;
	// salissures : plus sombre en bas, coulures
	float sale = bruit(vec2(h * 0.35, y * 0.08)) * 0.6 + bruit(vec2(h * 2.0, y * 0.5)) * 0.4;
	c *= mix(0.62, 1.0, smoothstep(0.0, 6.0, y)) * (0.85 + 0.3 * sale);
	// soubassement en béton sombre et bande jaune et noire
	if (y < 2.2) {
		c = vec3(0.16, 0.16, 0.16) * (0.8 + 0.4 * bruit(vec2(h * 1.3, y * 1.3)));
	} else if (y < 2.7) {
		float rayure = step(0.5, fract((h + y) * 0.9));
		c = mix(vec3(0.04), vec3(0.75, 0.52, 0.05), rayure);
	}
	ALBEDO = c;
	ROUGHNESS = 0.62 - 0.15 * nerv;
	METALLIC = y < 2.7 ? 0.0 : 0.45;
	SPECULAR = 0.4;
}
"""

## Verrière haute : vitres un peu dépolies, très lumineuses (le jour dehors), montants sombres.
const SHADER_VITRES := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 maille = vec2(2.5, 2.0);
uniform vec3 jour = vec3(0.82, 0.88, 0.96);
varying vec3 pos_local;

void vertex() {
	pos_local = VERTEX;
}

void fragment() {
	vec2 p = pos_local.xy;
	vec2 q = abs(fract(p / maille + 0.5) - 0.5) * maille;
	float fw = fwidth(p.x) + fwidth(p.y);
	float montant = 1.0 - smoothstep(0.09, 0.09 + fw, min(q.x, q.y));
	float grand = 1.0 - smoothstep(0.22, 0.22 + fw, min(abs(fract(p.x / (maille.x * 4.0) + 0.5) - 0.5) * maille.x * 4.0, 99.0));
	float degrade = 0.85 + 0.15 * fract(sin(dot(floor(p / maille), vec2(3.1, 7.7))) * 437.0);
	vec3 c = jour * degrade * mix(1.0, 0.9, UV.y);
	c = mix(c, vec3(0.05, 0.055, 0.06), max(montant, grand));
	ALBEDO = c;
}
"""

## Rayons de soleil dans la poussière : plaques transparentes, plus claires au milieu, qui s'effacent vers
## le sol et sur les bords (pas de vrai brouillard dans le rendu Compatibilité : c'est le moins cher).
const SHADER_RAYON := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float force = 0.16;
void fragment() {
	float bords = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	float long = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.55, UV.y);
	ALBEDO = vec3(1.0, 0.93, 0.8) * force * bords * long;
}
"""

## Dehors, devant la porte : l'aire en béton puis la piste, peintes comme dans le jeu (scripts/piste.gd et
## la partie C++ : mêmes couleurs, mêmes marques), sur la terre de la planète.
const SHADER_DEHORS := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float porte_z = -34.0;
varying vec3 pos_monde;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hasard(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), u.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), u.x), u.y);
}

float dedans(float x, float a, float b) {
	float fw = fwidth(x);
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

void fragment() {
	// s : distance depuis la porte vers la piste ; t : sur le côté
	float s = porte_z - pos_monde.z;
	float t = pos_monde.x;
	float at = abs(t);
	float n = bruit(pos_monde.xz * 0.05) * 0.5 + bruit(pos_monde.xz * 0.4) * 0.3 + bruit(pos_monde.xz * 3.0) * 0.2;
	vec3 terre = vec3(0.40, 0.37, 0.33) * (0.75 + 0.5 * n);
	vec3 c = terre;
	// l'aire en béton : 120 m depuis la porte, 120 m de large, bord jaune
	float aire = dedans(s, -0.5, 120.0) * dedans(at, -1.0, 60.0);
	vec3 beton = vec3(0.46, 0.455, 0.44) * (0.9 + 0.2 * n);
	beton = mix(beton, vec3(0.78, 0.56, 0.08), max(dedans(at, 58.5, 60.0), dedans(s, -0.5, 1.5)));
	c = mix(c, beton, aire);
	// la piste : 50 m de large, enrobé sombre, lignes blanches
	float sp = s - 120.0;
	float piste = dedans(sp, 0.0, 2000.0) * dedans(at, -1.0, 25.0);
	vec3 enrobe = vec3(0.26, 0.265, 0.28) * (0.88 + 0.24 * n);
	float blanc = dedans(at, 22.75, 24.25);
	blanc = max(blanc, dedans(sp, 6.0, 36.0) * dedans(at, 1.5, 22.0) * step(fract((at - 1.5) / 3.6), 0.5));
	blanc = max(blanc, dedans(sp, 50.0, 1950.0) * dedans(at, -1.0, 0.75) * step(fract((sp - 50.0) / 50.0), 0.6));
	blanc = max(blanc, dedans(sp, 300.0, 345.0) * dedans(at, 6.0, 15.0));
	enrobe = mix(enrobe, vec3(0.83, 0.83, 0.82), blanc);
	c = mix(c, enrobe, piste);
	// ligne jaune de roulage, du hangar à la piste
	c = mix(c, vec3(0.85, 0.62, 0.1), dedans(at, -1.0, 0.5) * dedans(s, 0.0, 170.0));
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
"""

## Le plateau de la salle à part : métal sombre, cercles tous les mètres, rayons tous les 30°, bord lumineux.
const SHADER_PLATEAU := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float rayon = 5.0;
varying vec3 pos_local;

void vertex() {
	pos_local = VERTEX;
}

float trait(float x, float largeur) {
	float fw = fwidth(x) * 0.9;
	return 1.0 - smoothstep(largeur * 0.5, largeur * 0.5 + fw, abs(x));
}

void fragment() {
	vec2 p = pos_local.xz * rayon;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec3 c = vec3(0.13, 0.145, 0.17);
	c = mix(c, vec3(0.24, 0.29, 0.35), 0.8 * trait(fract(r + 0.5) - 0.5, 0.025));
	c = mix(c, vec3(0.22, 0.27, 0.33), 0.6 * trait(fract(a / 0.5235988 + 0.5) - 0.5, 0.03 / max(r, 0.3)) * step(0.6, r));
	float bord = smoothstep(rayon - 0.35, rayon - 0.08, r);
	c = mix(c, vec3(0.3, 0.75, 1.0), bord * 0.85);
	ALBEDO = c;
	EMISSION = vec3(0.3, 0.75, 1.0) * bord * 0.9;
	ROUGHNESS = 0.55;
	METALLIC = 0.4;
}
"""

const SHADER_SOL := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float technique = 0.0;   // 1 = fond neutre (seulement la grille)
varying vec3 pos_monde;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = fract(sin(dot(i, vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 1 sur une ligne tous les « pas » mètres (largeur en mètres), adoucie selon la taille du pixel
float lignes(vec2 p, float pas, float largeur) {
	vec2 q = p / pas;
	vec2 d = abs(fract(q + 0.5) - 0.5) * pas;
	vec2 fw = fwidth(p) * 0.9;
	vec2 l = 1.0 - smoothstep(vec2(largeur * 0.5), vec2(largeur * 0.5) + fw, d);
	return max(l.x, l.y);
}

float bande(float x, float largeur) {
	float fw = fwidth(x) * 0.9;
	return 1.0 - smoothstep(largeur * 0.5, largeur * 0.5 + fw, abs(x));
}

void fragment() {
	vec2 p = pos_monde.xz;
	float n = bruit(p * 0.7) * 0.6 + bruit(p * 3.1) * 0.3 + bruit(p * 13.0) * 0.1;
	vec3 beton = vec3(0.24, 0.25, 0.27) * (0.86 + 0.22 * n);
	vec3 neutre = vec3(0.26, 0.26, 0.27);
	vec3 c = mix(beton, neutre, technique);
	// dalles de béton de 5 m (joints sombres), puis grille façon Blender
	c *= 1.0 - 0.35 * lignes(p, 5.0, 0.05) * (1.0 - technique);
	vec3 trait = mix(vec3(0.42, 0.44, 0.47), vec3(0.36, 0.36, 0.37), technique);
	c = mix(c, trait, 0.55 * lignes(p, 1.0, 0.018));
	c = mix(c, trait * 1.25, 0.75 * lignes(p, 5.0, 0.035));
	// axes : X en rouge, avant-arrière en vert (comme Blender)
	c = mix(c, vec3(0.75, 0.22, 0.22), bande(p.y, 0.06));
	c = mix(c, vec3(0.42, 0.66, 0.18), bande(p.x, 0.06));
	// zone de montage (jaune) et sortie vers la porte (hachures), seulement dans le hangar
	float zone = max(max(bande(abs(p.x) - 11.0, 0.18) * step(abs(p.y), 12.0), bande(abs(p.y) - 12.0, 0.18) * step(abs(p.x), 11.0)), 0.0);
	float sortie = step(abs(p.x), 9.0) * step(p.y, -12.5) * step(-31.0, p.y) * step(0.5, fract((p.x + p.y) * 0.35)) * bande(abs(p.x) - 8.5, 1.0);
	c = mix(c, vec3(0.86, 0.66, 0.12), max(zone, sortie * 0.85) * (1.0 - technique));
	// grand cercle jaune autour de la zone de montage, et chemins verts vers les tours
	float r = length(p);
	float cercle = bande(r - 17.0, 0.5) + bande(r - 17.9, 0.18);
	float vert = bande(abs(p.y + 2.0) - 0.0, 0.3) * step(18.0, abs(p.x)) * step(abs(p.x), 27.0);
	c = mix(c, vec3(0.86, 0.66, 0.12), clamp(cercle, 0.0, 1.0) * (1.0 - technique));
	c = mix(c, vec3(0.2, 0.55, 0.25), vert * (1.0 - technique));
	// béton ciré : un peu brillant, avec des taches (huile, pneus)
	float tache = smoothstep(0.62, 0.8, bruit(p * 0.18 + 3.0));
	c *= 1.0 - 0.25 * tache * (1.0 - technique);
	ALBEDO = c;
	ROUGHNESS = mix(0.42 + 0.25 * n, 0.78, technique);
	SPECULAR = 0.5;
}
"""

var sol: MeshInstance3D
var materiau_sol: ShaderMaterial
var decor: Node3D            # murs, toit, poutres, caisses (cachés en fond neutre)
var dehors: Node3D           # le sol devant la porte
var environnement: Environment
var lumiere_toit: DirectionalLight3D
var lumiere_douce: DirectionalLight3D
var technique := false
var en_salle := false        # la salle à part est montrée (le hangar est caché)
var salle: Node3D            # la salle à part : son plateau
var plateau: MeshInstance3D
var materiau_plateau: ShaderMaterial


## Poutres à dessiner, par matière : [matière, transformations] (réunies en un MultiMesh chacune à la fin)
var _charpentes := {}
var _rayons: Array[MeshInstance3D] = []


func _ready() -> void:
	name = "Hangar"
	_creer_lumieres()
	_creer_sol()
	decor = Node3D.new()
	decor.name = "Decor"
	add_child(decor)
	_creer_murs()
	_creer_toit()
	# murs et toit ne font pas d'ombre (la lumière du Soleil entre par la verrière, au-dessus des murs) :
	# le vaisseau, les tours et les équipements posés au sol en font
	for n in decor.get_children():
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_creer_tours()
	_creer_pont_roulant()
	_creer_equipements()
	_creer_rayons()
	_finir_charpentes()


func _creer_lumieres() -> void:
	environnement = Environment.new()
	environnement.background_mode = Environment.BG_COLOR
	environnement.background_color = FOND_JOUR
	environnement.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environnement.ambient_light_color = Color(0.58, 0.64, 0.76)
	environnement.ambient_light_energy = 0.5
	environnement.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environnement.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = environnement
	add_child(we)
	# le Soleil, qui entre par la verrière du mur de droite (+X) : la seule lumière avec des ombres
	lumiere_toit = DirectionalLight3D.new()
	lumiere_toit.name = "Lumiere_toit"
	lumiere_toit.light_energy = 1.35
	lumiere_toit.light_color = Color(1.0, 0.95, 0.86)
	lumiere_toit.shadow_enabled = true
	lumiere_toit.shadow_bias = 0.04
	lumiere_toit.directional_shadow_max_distance = 90.0
	lumiere_toit.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(lumiere_toit)
	lumiere_toit.basis = Basis.looking_at(DIR_SOLEIL, Vector3.FORWARD)
	# lumière douce d'appoint (les grandes lampes du toit et le jour par la porte), sans ombres
	lumiere_douce = DirectionalLight3D.new()
	lumiere_douce.name = "Lumiere_douce"
	lumiere_douce.light_energy = 0.5
	lumiere_douce.light_color = Color(0.78, 0.86, 1.0)
	lumiere_douce.shadow_enabled = false
	add_child(lumiere_douce)
	lumiere_douce.basis = Basis.looking_at(Vector3(0.3, -0.5, 0.8).normalized(), Vector3.UP)


## Direction de la lumière du Soleil dans le hangar : elle vient de la verrière (en haut à droite).
const DIR_SOLEIL := Vector3(-0.62, -0.72, 0.3)


func _creer_sol() -> void:
	materiau_sol = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_SOL
	materiau_sol.shader = sh
	var m := PlaneMesh.new()
	m.size = Vector2(LARGEUR, ARRIERE - AVANT)
	sol = MeshInstance3D.new()
	sol.name = "Sol"
	sol.mesh = m
	sol.position = Vector3(0, 0, (ARRIERE + AVANT) * 0.5)
	sol.material_override = materiau_sol
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sol)
	# dehors : l'aire en béton et la piste devant la porte, en plein jour
	dehors = Node3D.new()
	dehors.name = "Dehors"
	add_child(dehors)
	var piste := PlaneMesh.new()
	piste.size = Vector2(900.0, 2400.0)
	piste.subdivide_depth = 8
	var mp := MeshInstance3D.new()
	mp.name = "Piste"
	mp.mesh = piste
	mp.position = Vector3(0, -0.02, AVANT - 1200.0)
	var md := ShaderMaterial.new()
	var shd := Shader.new()
	shd.code = SHADER_DEHORS
	md.shader = shd
	md.set_shader_parameter("porte_z", AVANT)
	mp.material_override = md
	mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dehors.add_child(mp)
	# collines au loin (simples boîtes très plates, couleur de roche bleuie par l'air)
	for i in 9:
		var b := BoxMesh.new()
		b.size = Vector3(260.0 + 60.0 * (i % 3), 40.0 + 22.0 * ((i * 5) % 4), 80.0)
		var mi := MeshInstance3D.new()
		mi.mesh = b
		var cote := -1.0 if i % 2 == 0 else 1.0
		mi.position = Vector3(cote * (520.0 + 40.0 * (i % 3)), b.size.y * 0.25, AVANT - 200.0 - i * 260.0)
		mi.rotation = Vector3(0, 0.25 * ((i % 3) - 1), 0)
		mi.material_override = _matiere(Color(0.5, 0.45, 0.4).lerp(Color(0.62, 0.68, 0.78), 0.45), 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dehors.add_child(mi)


func _creer_murs() -> void:
	var mur := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_MUR
	mur.shader = sh
	var jaune := _matiere(JAUNE, 0.55, 0.3)
	var x0 := -LARGEUR * 0.5
	var x1 := LARGEUR * 0.5
	var profondeur := ARRIERE - AVANT
	var zm := (ARRIERE + AVANT) * 0.5
	# mur du fond et mur de gauche (épaisseur 0,6 m)
	_boite(decor, Vector3(LARGEUR, HAUTEUR, 0.6), Vector3(0, HAUTEUR * 0.5, ARRIERE + 0.3), mur)
	_boite(decor, Vector3(0.6, HAUTEUR, profondeur), Vector3(x0 - 0.3, HAUTEUR * 0.5, zm), mur)
	# mur de droite : plein jusqu'à 11 m, puis la verrière jusqu'au toit
	var bas_verriere := 11.0
	_boite(decor, Vector3(0.6, bas_verriere, profondeur), Vector3(x1 + 0.3, bas_verriere * 0.5, zm), mur)
	var vitres := ShaderMaterial.new()
	var shv := Shader.new()
	shv.code = SHADER_VITRES
	vitres.shader = shv
	var q := QuadMesh.new()
	q.size = Vector2(profondeur, HAUTEUR - bas_verriere)
	var v := MeshInstance3D.new()
	v.name = "Verriere"
	v.mesh = q
	v.material_override = vitres
	v.position = Vector3(x1 + 0.35, (HAUTEUR + bas_verriere) * 0.5, zm)
	v.rotation = Vector3(0, -PI * 0.5, 0)
	decor.add_child(v)
	# mur de la porte : deux côtés et le linteau
	var cote := (LARGEUR - PORTE_LARGEUR) * 0.5
	_boite(decor, Vector3(cote, HAUTEUR, 0.6), Vector3(x0 + cote * 0.5, HAUTEUR * 0.5, AVANT - 0.3), mur)
	_boite(decor, Vector3(cote, HAUTEUR, 0.6), Vector3(x1 - cote * 0.5, HAUTEUR * 0.5, AVANT - 0.3), mur)
	_boite(decor, Vector3(PORTE_LARGEUR, HAUTEUR - PORTE_HAUTEUR, 0.6), Vector3(0, (HAUTEUR + PORTE_HAUTEUR) * 0.5, AVANT - 0.3), mur)
	# cadre de la porte (jaune) et grands chiffres peints de la baie (panneaux sombres au-dessus)
	_boite(decor, Vector3(0.9, PORTE_HAUTEUR, 1.2), Vector3(-PORTE_LARGEUR * 0.5, PORTE_HAUTEUR * 0.5, AVANT), jaune)
	_boite(decor, Vector3(0.9, PORTE_HAUTEUR, 1.2), Vector3(PORTE_LARGEUR * 0.5, PORTE_HAUTEUR * 0.5, AVANT), jaune)
	_boite(decor, Vector3(PORTE_LARGEUR + 0.9, 1.0, 1.2), Vector3(0, PORTE_HAUTEUR + 0.5, AVANT), jaune)
	# piliers de l'ossature tous les 7,5 m le long des murs, poutres du haut (sablières)
	var acier := "acier_sombre"
	var z := ARRIERE
	while z > AVANT - 0.1:
		for x in [x0 + 0.45, x1 - 0.45]:
			_poutre(acier, Vector3(x, 0, z), Vector3(x, HAUTEUR, z), 0.8)
		z -= 7.5
	var x := x0 + 8.0
	while x < x1 - 1.0:
		_poutre(acier, Vector3(x, 0, ARRIERE - 0.45), Vector3(x, HAUTEUR, ARRIERE - 0.45), 0.8)
		x += 8.0
	for xx in [x0 + 0.45, x1 - 0.45]:
		_poutre(acier, Vector3(xx, HAUTEUR - 1.0, AVANT), Vector3(xx, HAUTEUR - 1.0, ARRIERE), 0.9)
		_poutre(acier, Vector3(xx, 11.0, AVANT), Vector3(xx, 11.0, ARRIERE), 0.5)


func _creer_toit() -> void:
	var metal_sombre := _matiere(Color(0.12, 0.13, 0.15), 0.7, 0.4)
	var lampe := _matiere(Color(1.0, 0.98, 0.94), 0.5)
	lampe.emission_enabled = true
	lampe.emission = Color(1.0, 0.97, 0.9)
	lampe.emission_energy_multiplier = 2.4
	var profondeur := ARRIERE - AVANT
	_boite(decor, Vector3(LARGEUR + 1.2, 0.5, profondeur + 1.2), Vector3(0, HAUTEUR + 0.25, (ARRIERE + AVANT) * 0.5), metal_sombre)
	# fermes du toit en treillis (membrure basse, membrure haute, montants et diagonales) tous les 7,5 m
	var z := ARRIERE - 3.75
	while z > AVANT + 1.0:
		var bas := HAUTEUR - 3.2
		var haut := HAUTEUR - 0.4
		_poutre("acier_sombre", Vector3(-LARGEUR * 0.5, bas, z), Vector3(LARGEUR * 0.5, bas, z), 0.35)
		_poutre("acier_sombre", Vector3(-LARGEUR * 0.5, haut, z), Vector3(LARGEUR * 0.5, haut, z), 0.35)
		var pas := 4.0
		var xx := -LARGEUR * 0.5
		var k := 0
		while xx < LARGEUR * 0.5 - 0.1:
			_poutre("acier_sombre", Vector3(xx, bas, z), Vector3(xx, haut, z), 0.18)
			var x2 := xx + pas
			if k % 2 == 0:
				_poutre("acier_sombre", Vector3(xx, bas, z), Vector3(x2, haut, z), 0.15)
			else:
				_poutre("acier_sombre", Vector3(xx, haut, z), Vector3(x2, bas, z), 0.15)
			xx = x2
			k += 1
		# rangées de lampes entre les fermes
		for lx in [-20.0, -8.0, 8.0, 20.0]:
			var l := _boite(decor, Vector3(6.0, 0.15, 0.9), Vector3(lx, bas - 0.4, z - 3.75), lampe)
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		z -= 7.5


## Tours d'échafaudage jaunes le long des murs (comme dans un hall d'assemblage) : 4 poteaux, des traverses
## tous les 3 m, des croix de Saint-André sur les faces, un plancher et un garde-corps tous les 6 m, des
## petites lampes. Plus une grande passerelle qui longe le mur de gauche.
func _creer_tours() -> void:
	# [x du centre, z du centre, largeur x, profondeur z, hauteur]
	var tours := [[-27.0, 14.0, 5.0, 6.0, 27.0], [-27.0, -1.0, 5.0, 6.0, 21.0], [-27.0, -18.0, 5.0, 6.0, 24.0],
		[27.0, 16.0, 5.0, 6.0, 18.0], [27.0, -16.0, 5.0, 6.0, 15.0], [-6.0, 22.5, 6.0, 4.0, 24.0], [10.0, 22.5, 6.0, 4.0, 18.0]]
	for t in tours:
		_tour(Vector3(t[0], 0.0, t[1]), t[2], t[3], t[4])
	# passerelle à 12 m le long du mur de gauche, qui relie les tours
	var y := 12.0
	var xg := -LARGEUR * 0.5 + 1.0
	var xd := xg + 2.2
	_poutre("grille", Vector3((xg + xd) * 0.5, y, AVANT + 2.0), Vector3((xg + xd) * 0.5, y, ARRIERE - 2.0), xd - xg, 0.1)
	_poutre("jaune", Vector3(xd, y + 1.1, AVANT + 2.0), Vector3(xd, y + 1.1, ARRIERE - 2.0), 0.07)
	_poutre("jaune", Vector3(xd, y + 0.55, AVANT + 2.0), Vector3(xd, y + 0.55, ARRIERE - 2.0), 0.05)
	var z := AVANT + 2.0
	while z < ARRIERE - 1.9:
		_poutre("jaune", Vector3(xd, y, z), Vector3(xd, y + 1.1, z), 0.06)
		_poutre("jaune", Vector3(xg, y - 0.05, z), Vector3(xd, y - 0.05, z), 0.12)
		z += 2.5


func _tour(pied: Vector3, lx: float, lz: float, h: float) -> void:
	var coins := [Vector3(-lx, 0, -lz) * 0.5, Vector3(lx, 0, -lz) * 0.5, Vector3(lx, 0, lz) * 0.5, Vector3(-lx, 0, lz) * 0.5]
	for c in coins:
		_poutre("jaune", pied + c, pied + c + Vector3(0, h, 0), 0.32)
	var y := 3.0
	var etage := 0
	while y <= h + 0.01:
		for i in 4:
			var a: Vector3 = pied + coins[i] + Vector3(0, y, 0)
			var b: Vector3 = pied + coins[(i + 1) % 4] + Vector3(0, y, 0)
			_poutre("jaune", a, b, 0.2)
			# croix sur les faces (une sur deux pour alléger)
			if (i + etage) % 2 == 0:
				_poutre("jaune", a - Vector3(0, 3.0, 0), b, 0.1)
				_poutre("jaune", b - Vector3(0, 3.0, 0), a, 0.1)
		if etage % 2 == 1 or y >= h - 0.01:
			# plancher en caillebotis et garde-corps
			_poutre("grille", pied + Vector3(0, y, -lz * 0.5), pied + Vector3(0, y, lz * 0.5), lx, 0.1)
			for i in 4:
				var a2: Vector3 = pied + coins[i] + Vector3(0, y + 1.1, 0)
				var b2: Vector3 = pied + coins[(i + 1) % 4] + Vector3(0, y + 1.1, 0)
				_poutre("jaune", a2, b2, 0.07)
			# petites lampes aux coins (comme des guirlandes de chantier)
			for c in coins:
				_poutre("lampe", pied + c * 1.06 + Vector3(0, y + 1.25, 0), pied + c * 1.06 + Vector3(0, y + 1.5, 0), 0.22)
		y += 3.0
		etage += 1


## Pont roulant : deux rails le long des murs à 24 m, une poutre-caisson jaune qui les relie, un chariot
## et son crochet au-dessus de la zone de montage.
func _creer_pont_roulant() -> void:
	var y := 24.0
	var x0 := -LARGEUR * 0.5 + 0.9
	var x1 := LARGEUR * 0.5 - 0.9
	for x in [x0, x1]:
		_poutre("acier_sombre", Vector3(x, y, AVANT + 0.5), Vector3(x, y, ARRIERE - 0.5), 0.7)
	var zp := 6.0
	_poutre("jaune", Vector3(x0, y + 0.9, zp - 1.1), Vector3(x1, y + 0.9, zp - 1.1), 1.4)
	_poutre("jaune", Vector3(x0, y + 0.9, zp + 1.1), Vector3(x1, y + 0.9, zp + 1.1), 1.4)
	for x in [x0, x1]:
		_poutre("acier_sombre", Vector3(x, y + 0.2, zp - 2.0), Vector3(x, y + 0.2, zp + 2.0), 1.0)
	# bande noire et jaune sur la poutre (des blocs alternés)
	var x := x0 + 1.0
	var k := 0
	while x < x1 - 1.0:
		_poutre("noir" if k % 2 == 0 else "jaune", Vector3(x, y + 0.9, zp - 1.85), Vector3(x + 1.0, y + 0.9, zp - 1.85), 0.12)
		x += 1.0
		k += 1
	# chariot, câbles et crochet
	var xc := -4.0
	_poutre("acier_sombre", Vector3(xc - 1.6, y + 1.9, zp), Vector3(xc + 1.6, y + 1.9, zp), 2.6)
	for dz in [-0.3, 0.3]:
		_poutre("cable", Vector3(xc, y + 0.6, zp + dz), Vector3(xc, 13.0, zp + dz), 0.05)
	_poutre("jaune", Vector3(xc, 13.0, zp), Vector3(xc, 12.0, zp), 0.8)
	_poutre("noir", Vector3(xc, 12.0, zp), Vector3(xc, 11.2, zp), 0.35)


func _creer_equipements() -> void:
	var caisse := _matiere(Color(0.42, 0.36, 0.27), 0.9)
	var bleu := _matiere(Color(0.16, 0.3, 0.5), 0.6, 0.3)
	var gris := _matiere(Color(0.46, 0.48, 0.5), 0.6, 0.5)
	var rouge := _matiere(Color(0.6, 0.16, 0.13), 0.6, 0.2)
	var noir := _matiere(Color(0.06, 0.06, 0.07), 0.6, 0.3)
	# caisses empilées le long du mur gauche, entre les tours
	for i in 6:
		var s := 1.0 + 0.25 * (i % 3)
		_boite(decor, Vector3(s, s, s), Vector3(-29.0 + (i % 2) * 1.3, s * 0.5 + (1.05 if i >= 4 else 0.0), 8.0 - i * 1.6), caisse)
	# établis et armoires à outils le long du mur du fond
	for i in 4:
		_boite(decor, Vector3(3.2, 0.9, 1.1), Vector3(-24.0 + i * 5.0 + (8.0 if i >= 2 else 0.0), 0.45, ARRIERE - 1.6), gris)
		_boite(decor, Vector3(1.2, 2.0, 0.6), Vector3(-21.5 + i * 5.0 + (8.0 if i >= 2 else 0.0), 1.0, ARRIERE - 1.2), bleu if i % 2 == 0 else rouge)
	# chariot élévateur, à droite
	_boite(decor, Vector3(1.6, 1.2, 2.6), Vector3(22.0, 0.8, 4.0), _matiere(JAUNE, 0.6))
	_boite(decor, Vector3(1.4, 0.9, 0.9), Vector3(22.0, 1.85, 4.6), noir)
	_boite(decor, Vector3(0.15, 3.0, 0.15), Vector3(21.4, 1.5, 2.6), gris)
	_boite(decor, Vector3(0.15, 3.0, 0.15), Vector3(22.6, 1.5, 2.6), gris)
	for k in 4:
		_boite(decor, Vector3(0.35, 0.35, 0.18), Vector3(21.3 + (k % 2) * 1.4, 0.18, 2.8 + (k / 2) * 2.2), noir)
	# bouteilles de gaz et réservoir sur berceau, près de la porte à droite
	for k in 5:
		var c := CylinderMesh.new()
		c.top_radius = 0.22
		c.bottom_radius = 0.22
		c.height = 1.6
		c.radial_segments = 10
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = _matiere(Color(0.2, 0.45, 0.25) if k % 2 == 0 else Color(0.55, 0.55, 0.58), 0.5, 0.4)
		mi.position = Vector3(28.5 + (k % 2) * 0.55, 0.8, -26.0 + k * 0.5)
		decor.add_child(mi)
	var reservoir := CapsuleMesh.new()
	reservoir.radius = 1.1
	reservoir.height = 5.0
	reservoir.radial_segments = 16
	reservoir.rings = 4
	var r := MeshInstance3D.new()
	r.mesh = reservoir
	r.material_override = _matiere(Color(0.85, 0.85, 0.82), 0.45, 0.3)
	r.position = Vector3(20.0, 1.6, -26.0)
	r.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	decor.add_child(r)
	_boite(decor, Vector3(2.0, 0.5, 4.0), Vector3(20.0, 0.25, -26.0), noir)


## Rayons de soleil dans la poussière : du haut de la verrière vers le sol, dans la direction de la lumière.
func _creer_rayons() -> void:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_RAYON
	mat.shader = sh
	var d := DIR_SOLEIL.normalized()
	var z := ARRIERE - 6.0
	var k := 0
	while z > AVANT + 4.0:
		# un rayon par travée de la verrière, de longueurs un peu différentes
		var depart := Vector3(LARGEUR * 0.5, HAUTEUR - 3.0 - 2.0 * (k % 3), z)
		var longueur := (depart.y - 0.5) / -d.y
		var fin := depart + d * longueur
		var q := QuadMesh.new()
		q.size = Vector2(4.5, longueur)
		var mi := MeshInstance3D.new()
		mi.name = "Rayon_%d" % k
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# la plaque suit le rayon (axe Y du quad) et fait face au milieu du hangar
		var y_axe := (depart - fin).normalized()
		var x_axe := Vector3(0, 0, 1)
		var z_axe := x_axe.cross(y_axe).normalized()
		x_axe = y_axe.cross(z_axe).normalized()
		mi.transform = Transform3D(Basis(x_axe, y_axe, z_axe), (depart + fin) * 0.5)
		decor.add_child(mi)
		_rayons.append(mi)
		z -= 7.5
		k += 1


## Une poutre de section carrée (largeur l, hauteur e si donnée) de a à b, rangée par matière.
func _poutre(matiere: String, a: Vector3, b: Vector3, l: float, e := -1.0) -> void:
	var v := b - a
	var long := v.length()
	if long < 1e-4:
		return
	var y := v / long
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	# poutre couchée : la largeur à plat, l'épaisseur e à la verticale
	var ex := l
	var ez := l if e < 0.0 else e
	if e >= 0.0 and absf(z.y) < absf(x.y):
		var tmp := x
		x = z
		z = tmp
	var t := Transform3D(Basis(x * ex, y * long, z * ez), (a + b) * 0.5)
	if not _charpentes.has(matiere):
		_charpentes[matiere] = []
	(_charpentes[matiere] as Array).append(t)


func _finir_charpentes() -> void:
	var lampe := _matiere(Color(1.0, 0.9, 0.7), 0.5)
	lampe.emission_enabled = true
	lampe.emission = Color(1.0, 0.85, 0.6)
	lampe.emission_energy_multiplier = 3.0
	var matieres := {
		"jaune": _matiere(JAUNE, 0.5, 0.35),
		"acier_sombre": _matiere(Color(0.13, 0.14, 0.16), 0.55, 0.6),
		"grille": _matiere(Color(0.2, 0.21, 0.22), 0.7, 0.5),
		"noir": _matiere(Color(0.05, 0.05, 0.05), 0.6, 0.2),
		"cable": _matiere(Color(0.08, 0.08, 0.08), 0.4, 0.8),
		"lampe": lampe,
	}
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	for nom in _charpentes:
		var liste: Array = _charpentes[nom]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cube
		mm.instance_count = liste.size()
		for i in liste.size():
			mm.set_instance_transform(i, liste[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Charpente_" + String(nom)
		mmi.multimesh = mm
		mmi.material_override = matieres.get(nom, matieres["acier_sombre"])
		if nom == "lampe" or nom == "cable":
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor.add_child(mmi)


## Nombre de poutres dessinées (pour les tests et la mesure).
func nb_poutres() -> int:
	var n := 0
	for nom in _charpentes:
		n += (_charpentes[nom] as Array).size()
	return n


## Fond neutre (vue technique, façon logiciel de dessin) ou hangar.
func vue_technique(oui: bool) -> void:
	technique = oui
	_appliquer()


## La salle à part (oui) ou le hangar (non). centre : sous quoi poser le plateau (repère du monde) ;
## bas : hauteur du dessus du plateau ; rayon : du plateau (m).
func salle_a_part(oui: bool, centre := Vector3.ZERO, bas := 0.0, rayon := 4.0) -> void:
	en_salle = oui
	if oui:
		if salle == null:
			_creer_salle()
		rayon = clampf(rayon, 2.0, 30.0)
		salle.position = Vector3(centre.x, bas, centre.z)
		salle.scale = Vector3(rayon, 1.0, rayon)
		materiau_plateau.set_shader_parameter("rayon", rayon)
	_appliquer()


func _appliquer() -> void:
	sol.visible = not en_salle
	decor.visible = not technique and not en_salle
	dehors.visible = not technique and not en_salle
	if salle != null:
		salle.visible = en_salle
	materiau_sol.set_shader_parameter("technique", 1.0 if technique else 0.0)
	if en_salle:
		environnement.background_color = FOND_SALLE
		environnement.ambient_light_energy = 0.7
	else:
		environnement.background_color = FOND_NEUTRE if technique else FOND_JOUR
		environnement.ambient_light_energy = 0.75 if technique else 0.55


func _creer_salle() -> void:
	salle = Node3D.new()
	salle.name = "Salle_a_part"
	add_child(salle)
	materiau_plateau = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_PLATEAU
	materiau_plateau.shader = sh
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 0.06
	c.radial_segments = 64
	c.rings = 1
	plateau = MeshInstance3D.new()
	plateau.name = "Plateau"
	plateau.mesh = c
	plateau.position = Vector3(0.0, -0.03, 0.0)
	plateau.material_override = materiau_plateau
	plateau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	salle.add_child(plateau)


func _boite(parent: Node3D, taille: Vector3, position: Vector3, matiere: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = taille
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = position
	mi.material_override = matiere
	parent.add_child(mi)
	return mi


static func _matiere(c: Color, rugosite := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugosite
	m.metallic = metal
	return m
