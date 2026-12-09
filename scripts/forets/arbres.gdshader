// LES ARBRES des planètes (étape 6, 08/12/2026). Chaque copie (MultiMesh) est un arbre : tronc et couronne
// (cônes d'un conifère, boule d'un feuillu, parasol d'un arbre tropical), taillé à sa hauteur. Lumière : la
// même que le reste du monde (étoile filtrée par l'air, lumière du ciel, lumière renvoyée par le sol, air entre
// l'arbre et l'œil), passée par l'œil.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/objets.gdshaderinc"
#include "res://scripts/lumiere/atmosphere.gdshaderinc"

varying vec3 pos_monde;
varying vec3 couleur_v;
varying float haut_v;          // 0 au pied, 1 à la cime (ombre au cœur de la couronne)
varying float feuilles_v;
varying vec3 atmo_tr_v;
varying vec3 atmo_ajout_v;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// albédo (lumière linéaire) : feuilles selon le genre (INSTANCE_CUSTOM.z : 0 conifère, 1 feuillu, 2 tropical),
	// tronc brun ; teinte propre à chaque arbre (plus clair, plus jaune…) : INSTANCE_CUSTOM.x
	float t = INSTANCE_CUSTOM.x;
	int genre = int(INSTANCE_CUSTOM.z + 0.5);
	feuilles_v = UV.x;
	vec3 f = genre == 0 ? vec3(0.035, 0.065, 0.04) : (genre == 2 ? vec3(0.035, 0.08, 0.025) : vec3(0.045, 0.09, 0.03));
	couleur_v = UV.x > 0.5 ? f * mix(vec3(0.8, 0.85, 0.9), vec3(1.2, 1.15, 1.0), t) : vec3(0.09, 0.06, 0.035);
	haut_v = clamp(VERTEX.y, 0.0, 1.0);
	atmo_tr_v = vec3(1.0);
	atmo_ajout_v = vec3(0.0);
	if (atmo_rayon > 0.0) {
		vec3 dv = pos_monde - CAMERA_POSITION_WORLD;
		float dist = length(dv);
		if (dist > 1.0) {
			atmo_ajout_v = atmo_chemin(CAMERA_POSITION_WORLD, dv / dist, dist, soleil_direction, 3, atmo_tr_v)
				* soleil_couleur * (soleil_eclairement * atmo_soleil_part);
		}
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
	vec3 up = normalize(pos_monde - planete_centre);
	vec3 filtre = atmo_rayon > 0.0 ? atmo_transmission_soleil(pos_monde, s) : vec3(1.0);
	// les feuilles laissent passer un peu de lumière (éclairage « enveloppé ») ; le tronc non
	float ns = dot(n, s);
	float direct = feuilles_v > 0.5 ? max((ns + 0.35) / 1.35, 0.0) : max(ns, 0.0);
	vec3 e = soleil_couleur * filtre * (soleil_eclairement * objets_soleil_visible * direct);
	// ciel (plus sur ce qui regarde vers le haut) et sol éclairé (sur ce qui regarde vers le bas)
	vec3 ciel = atmo_eclairement_ciel(pos_monde, s) * soleil_couleur * soleil_eclairement;
	e += ciel * (0.55 + 0.45 * dot(n, up));
	e += soleil_couleur * filtre * (soleil_eclairement * objets_soleil_visible * max(dot(up, s), 0.0) * 0.08 * (0.5 - 0.5 * dot(n, up)));
	// au cœur de la couronne, les autres feuilles font de l'ombre
	float ombre = feuilles_v > 0.5 ? mix(0.45, 1.0, haut_v) : 0.6;
	vec3 l = couleur_v * e * ombre / PI;
	l = l * atmo_tr_v + atmo_ajout_v;
	ALBEDO = oeil_vers_ecran(l + oeil_voile(-vers_oeil, TIME), FRAGCOORD.xy, TIME);
}
