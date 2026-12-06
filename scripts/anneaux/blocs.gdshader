// Les BLOCS DE GLACE d'un anneau, vus de près (étape C du chantier des astéroïdes, 06/12/2026).
// Chaque copie (MultiMesh) est un bloc : une boule bosselée (bosses tirées par son numéro), aux faces
// nettes comme de la glace cassée. Lumière : l'étoile (cachée par la planète, et en partie par la couche de
// blocs entre le bloc et l'étoile), plus la lumière renvoyée par les autres blocs de l'anneau tout autour.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/objets.gdshaderinc"

uniform vec3 centre = vec3(0.0);            // centre de la planète moins position de la caméra (affichage, m)
uniform vec3 normale = vec3(0.0, 1.0, 0.0);
uniform float rayon_planete = 1.0;
uniform float albedo = 0.6;
uniform vec3 couleur = vec3(1.0);
uniform float tau_ici = 1.0;                 // épaisseur optique de l'anneau autour de l'œil
uniform float epaisseur = 10.0;
uniform float eclairement_anneau = 0.0;      // lux reçus de l'anneau tout autour (lumière renvoyée)
uniform float place_libre = 12.0;            // m : autour du vaisseau, pas de bloc dessiné (pas encore de chocs)

varying vec3 pos_monde;

float hasard(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 v = VERTEX;
	// bosses : trois ondes tirées par le numéro du bloc
	vec3 k1 = vec3(hasard(id + 1.0), hasard(id + 2.0), hasard(id + 3.0)) * 2.0 - 1.0;
	vec3 k2 = vec3(hasard(id + 4.0), hasard(id + 5.0), hasard(id + 6.0)) * 2.0 - 1.0;
	float b = 0.22 * sin(dot(v, k1) * 4.0 + id) + 0.12 * sin(dot(v, k2) * 8.0 + 2.0 * id);
	v *= 1.0 + b;
	pos_monde = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	if (length(MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD) < place_libre) {
		pos_monde = CAMERA_POSITION_WORLD - vec3(0.0, 0.0, 1.0e7);   // caché (derrière l'œil, très loin)
	}
	vec4 pos_vue = VIEW_MATRIX * vec4(pos_monde, 1.0);
	VERTEX = pos_vue.xyz;
	POSITION = PROJECTION_MATRIX * pos_vue;
	POSITION.z = profondeur_log_clip(-pos_vue.z, POSITION.w);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(pos_monde), dFdy(pos_monde)));
	vec3 vers_oeil = normalize(CAMERA_POSITION_WORLD - pos_monde);
	if (dot(n, vers_oeil) < 0.0) n = -n;
	vec3 s = soleil_direction;
	vec3 q = pos_monde - centre;
	// ombre de la planète
	float vis = 1.0;
	float b = dot(q, s);
	if (b < 0.0) {
		float d_axe = sqrt(max(dot(q, q) - b * b, 0.0));
		float pen = max(-b * soleil_rayon_angle, 1.0);
		vis = smoothstep(rayon_planete - pen, rayon_planete + pen, d_axe);
	}
	// la couche de blocs entre ce bloc et l'étoile
	float sn = dot(s, normale);
	float hb = dot(q, normale);
	float chemin = max(0.5 * epaisseur - hb * sign(sn), 0.0) / max(abs(sn), 0.02);
	vis *= exp(-tau_ici * chemin / epaisseur);
	float e = soleil_eclairement * vis * max(dot(n, s), 0.0) + eclairement_anneau * (0.6 + 0.4 * abs(dot(n, normale)));
	vec3 l = couleur * soleil_couleur * (albedo * e / PI);
	ALBEDO = oeil_vers_ecran(l + oeil_voile(-vers_oeil, TIME), FRAGCOORD.xy, TIME);
}
