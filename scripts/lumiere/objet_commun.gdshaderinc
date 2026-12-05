// Corps commun de objet.gdshader et objet_double.gdshader (étape 8) : voir objet.gdshader.
#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/compagnon.gdshaderinc"
#include "res://scripts/lumiere/lampes.gdshaderinc"
#include "res://scripts/lumiere/objets.gdshaderinc"
#include "res://scripts/lumiere/reflets.gdshaderinc"

uniform vec3 albedo_lin = vec3(0.5);            // couleur de la surface (part de lumière renvoyée, linéaire)
uniform sampler2D tex_albedo : source_color, hint_default_white;
uniform float metal = 0.0;
uniform float rugosite = 0.5;
uniform vec3 emission_couleur = vec3(0.0);      // couleur de ce que la surface émet (luminance 1)
uniform sampler2D tex_emission : source_color, hint_default_white;
uniform float emission_luminance = 0.0;         // cd/m² (écran, voyant, tuyère…)
uniform float lux_fond = 2.0e-4;                // étoiles lointaines et fond du ciel
// Atmosphère : surface de la coque, dehors (elle peut rougeoyer de chaleur à la rentrée).
uniform bool exterieur = false;
// Fil « 20 i/s » : pièces immobiles FUSIONNÉES (scripts/fusion_statique.gd du jeu). Plusieurs pièces de
// couleurs différentes sont dessinées d'un seul coup : chaque sommet porte alors la couleur, le métal
// (CUSTOM0 = couleur linéaire, métal) et la rugosité (UV2.x) de sa pièce, au lieu des réglages ci-dessus.
uniform bool par_sommet = false;

// Étape 8 : « trou » dans l'ombre (repère du maillage). Une coque qui passe au-dessus du cockpit sous
// la verrière ne doit pas lui faire d'ombre : dans la passe des ombres, ses points dans cette boîte
// sont ignorés. Boîte vide par défaut (min > max).
uniform vec3 trou_min = vec3(1.0);
uniform vec3 trou_max = vec3(-1.0);

varying vec3 pos_maillage;
varying vec3 reste;          // tout sauf le Soleil (cd/m²), passé de fragment() à light()
varying vec3 alb;
varying vec4 sommet_matiere;   // couleur linéaire, métal (pièces fusionnées)
varying float sommet_rugosite;
varying float met;             // métal et rugosité de ce pixel, passés de fragment() à light()
varying float rug;

void vertex() {
	pos_maillage = VERTEX;
	sommet_matiere = CUSTOM0;
	sommet_rugosite = UV2.x;
	// Fil « 20 i/s » (idée 1, acceptée par Gwenaël le 05/12) : la profondeur logarithmique est calculée
	// ICI, aux coins des triangles, et plus pour chaque pixel. Tant qu'un pixel écrivait lui-même sa
	// profondeur, la carte graphique devait le colorier en entier avant de savoir s'il était caché ;
	// maintenant elle sait d'avance et saute les pixels cachés (comme les jeux depuis les années 2000).
	// Passe des ombres (vue du Soleil, orthographique) : rien ne change.
	vec4 pos_vue = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * pos_vue;
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		POSITION.z = profondeur_log_clip(-pos_vue.z, POSITION.w);
	}
}

void fragment() {
	float m_metal = par_sommet ? sommet_matiere.w : metal;
	float m_rug = par_sommet ? sommet_rugosite : rugosite;
	vec3 a = (par_sommet ? sommet_matiere.rgb : albedo_lin) * texture(tex_albedo, UV).rgb;
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 e = lux_fond + lumiere_planete(p, n) + lampes_eclairement(p, n);
	// Atmosphère : le ciel éclaire tout ce qui le voit (le dessus plus que le dessous).
	if (planete_rayon > 0.0) {
		e += objets_ciel * (0.5 + 0.5 * dot(n, normalize(p - planete_centre)));
	}
	if (compagnon_eclairement > 0.0) {
		e += compagnon_couleur * compagnon_eclairement * objets_compagnon_visible * max(dot(n, compagnon_direction), 0.0);
	}
	// Allègement : en vue pilote (reflets_mode 1), la coque dehors ne calcule ni le rebond du cockpit
	// ni les reflets de ce qui l'entoure (le Soleil sur la coque, lui, reste calculé dans light()).
	bool reflets_ici = !(exterieur && reflets_mode > 0.5 && reflets_mode < 1.5);
	// Étape 9 : la lumière renvoyée par les autres surfaces du cockpit (rebond).
	if (reflets_ici) {
		e += reflets_rebond_cockpit(p, n);
	}
	vec3 emis = emission_couleur * texture(tex_emission, UV).rgb * emission_luminance;
	// Atmosphère : à la rentrée, la coque chauffe et brille comme un corps noir (rouge, orange, puis
	// jaune). Le nez, face à l'air, est le plus chaud ; les faces de côté beaucoup moins.
	if (exterieur && objets_chaleur.x > 0.0) {
		emis += objets_chaleur * pow(max(dot(n, objets_vent), 0.0), 3.0);
	}
	// Étape 9 : reflet de ce qui entoure l'objet (cockpit, planète), flou selon la rugosité. Le Soleil
	// et la compagne n'y sont pas : leur reflet est calculé dans light() (avec l'ombre).
	vec3 vv = normalize(CAMERA_POSITION_WORLD - p);
	float nv = max(dot(n, vv), 1e-4);
	vec3 f0 = mix(vec3(0.04), a, m_metal);
	float rg = clamp(m_rug, 0.03, 1.0);
	vec3 autour = vec3(0.0);
	if (reflets_ici) {
		autour = reflets_part(f0, rg, nv) * reflets_luminance(p, reflect(-vv, n), rg * rg * 1.2,
			objets_soleil_visible, objets_compagnon_visible, 0.0);
	}
	reste = a * (1.0 - m_metal) * e / PI + emis + autour + oeil_voile(normalize(p - CAMERA_POSITION_WORLD), TIME);
	alb = a;
	met = m_metal;
	rug = m_rug;
	// Godot multiplie la lumière par ALBEDO : on lui donne 1, la vraie couleur est dans notre calcul.
	ALBEDO = vec3(1.0);
	METALLIC = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// Passe des ombres (vue du Soleil, projection orthographique) : la profondeur normale.
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		if (all(greaterThan(pos_maillage, trou_min)) && all(lessThan(pos_maillage, trou_max))) {
			discard;
		}
	}
}

void light() {
	// Soleil : éclairement × cos × ombre (ATTENUATION) × part visible du disque.
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 e = soleil_couleur * objets_soleil_filtre * (soleil_eclairement * objets_soleil_visible * ATTENUATION * nl);
	vec3 diffus = alb * (1.0 - met) * e / PI;
	// Reflet du Soleil (loi de Blinn-Phong normalisée, reflet de Schlick) : métal et surfaces lisses.
	vec3 h = normalize(LIGHT + VIEW);
	float r = clamp(rug, 0.03, 1.0);
	float m = clamp(2.0 / (r * r * r * r) - 2.0, 1.0, 4096.0);
	float nh = max(dot(NORMAL, h), 0.0);
	vec3 f0 = mix(vec3(0.04), alb, met);
	vec3 f = f0 + (1.0 - f0) * pow(1.0 - max(dot(h, VIEW), 0.0), 5.0);
	vec3 reflet = f * ((m + 8.0) / (8.0 * PI)) * pow(nh, m) * e;
	DIFFUSE_LIGHT = oeil_vers_lumiere_godot(reste + diffus + reflet, FRAGCOORD.xy, TIME);
	SPECULAR_LIGHT = vec3(0.0);
}
