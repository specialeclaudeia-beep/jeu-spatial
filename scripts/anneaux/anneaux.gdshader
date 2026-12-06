// LES ANNEAUX D'UNE GÉANTE (étape C du chantier des astéroïdes, 06/12/2026). Données : scripts/galaxie/anneaux.gd.
// Un seul rectangle qui couvre l'écran : pour chaque pixel, on suit le rayon de l'œil jusqu'au plan de
// l'anneau (calcul exact, sans maillage : pas de facettes ni de tremblement à 100 000 km), on lit
// l'épaisseur optique τ à cette distance du centre (texture d'une ligne), puis on calcule la vraie lumière :
//  - côté éclairé : I/F = ϖ P(α) / 4 × μ0 / (μ0 + μ) × (1 − e^(−τ(1/μ0 + 1/μ)))  (diffusion simple, Cuzzi 1984)
//  - côté nuit : la lumière qui traverse, I/F = ϖ P(α) / 4 × μ0 / (μ0 − μ) × (e^(−τ/μ0) − e^(−τ/μ))
//    (l'anneau B, trop épais, devient noir vu de dessous ; l'anneau C, clair, s'allume)
//  - L = I/F × E / π (E = éclairement de l'étoile, lux) ; l'ombre de la planète sur l'anneau ;
//  - ce qui est derrière passe à travers : il en reste e^(−τ/μ).
// Dans l'anneau même (épaisseur ~10 m), les blocs proches sont dessinés un par un (blocs.gdshader) ; plus
// loin, la couche de blocs est vue comme un brouillard, qui se referme d'autant plus vite que τ est grand.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/objets.gdshaderinc"

uniform sampler2D profil : filter_linear_mipmap, repeat_disable;   // R = épaisseur optique, de r_int à r_ext
uniform vec3 centre = vec3(0.0);          // centre de la planète moins position de la caméra (affichage, m)
uniform vec3 normale = vec3(0.0, 1.0, 0.0);
uniform float r_int = 1.0;
uniform float r_ext = 2.0;
uniform float rayon_planete = 1.0;
uniform float albedo = 0.6;
uniform vec3 couleur = vec3(1.0);
uniform float phase_g = -0.3;
uniform float epaisseur = 10.0;           // m
uniform float pres_blocs = 0.0;           // m : en deçà, les blocs sont dessinés un par un (0 : aucun)

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

float hg(float g, float cos_diff) {
	return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cos_diff, 1.5);
}

// Épaisseur optique à la distance r du centre, moyennée sur la largeur l (m) que couvre un pixel : un anneau
// plus fin qu'un pixel n'est pas « en pointillés », il fait une ligne pâle (comme dans une vraie photo).
float tau_a(float r, float l) {
	if (r <= r_int || r >= r_ext) return 0.0;
	float n = float(textureSize(profil, 0).x);
	float lod = log2(max(l / (r_ext - r_int) * n, 1.0));
	return textureLod(profil, vec2((r - r_int) / (r_ext - r_int), 0.5), lod).r;
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(v.xyz / v.w, 0.0)).xyz);
	vec3 q0 = CAMERA_POSITION_WORLD - centre;      // œil par rapport au centre de la planète
	float h = dot(q0, normale);                    // hauteur de l'œil au-dessus du plan
	float dn = dot(dir, normale);
	float mu = max(abs(dn), 1e-4);
	float demi = 0.5 * epaisseur;
	float t_plan;
	float tau_vu;
	vec3 hit;
	if (abs(h) > demi) {
		// au-dessus ou au-dessous : le rayon traverse le plan une fois
		t_plan = -h / dn;
		if (dn * h >= 0.0 || t_plan <= 0.0) discard;
		hit = q0 + dir * t_plan;
		// largeur couverte par le pixel dans l'anneau (vu de biais, elle s'allonge de 1/μ)
		float l_pix = t_plan * oeil_pixel_angle / mu;
		tau_vu = tau_a(length(hit), l_pix);
		if (tau_vu <= 0.0) discard;
		tau_vu /= mu;
		// tout près, les blocs sont dessinés un par un : la couche vue « en gros » s'efface devant eux
		if (pres_blocs > 0.0) tau_vu *= smoothstep(0.5 * pres_blocs, pres_blocs, t_plan);
	} else {
		// dans la couche : chemin dans la couche au-delà des blocs dessinés
		float t_sortie = abs(dn) > 1e-6 ? (sign(dn) * demi - h) / dn : 1.0e12;
		float t0 = pres_blocs;
		if (t_sortie <= t0) discard;
		float t_mi = 0.5 * (t0 + min(t_sortie, t0 + 2.0e5));
		hit = q0 + dir * t_mi;
		float tl = tau_a(length(hit), t_mi * oeil_pixel_angle / mu);
		if (tl <= 0.0) discard;
		tau_vu = tl / epaisseur * (min(t_sortie, 1.0e8) - t0);
		t_plan = t0 + min(epaisseur / max(tl, 1e-3), t_sortie - t0);   // profondeur : là où le brouillard se ferme
		mu = max(mu, 0.05);
	}
	float r = length(hit);
	float tau = tau_vu * mu;                      // épaisseur verticale à cet endroit
	vec3 s = soleil_direction;
	float sn = dot(s, normale);
	float mu0 = max(abs(sn), 1e-3);
	bool meme_cote = (sn * (abs(h) > demi ? h : -dn)) > 0.0;
	float cos_diff = dot(s, dir);                 // cosinus de l'angle de diffusion (lumière → œil)
	float p = hg(phase_g, cos_diff);
	float k = albedo * p * 0.25;
	float ifs;
	if (meme_cote) {
		ifs = k * mu0 / (mu0 + mu) * (1.0 - exp(-tau * (1.0 / mu0 + 1.0 / mu)));
	} else if (abs(mu0 - mu) < 1e-3) {
		ifs = k * tau / mu * exp(-tau / mu);
	} else {
		ifs = k * mu0 / (mu0 - mu) * (exp(-tau / mu0) - exp(-tau / mu));
	}
	// ombre de la planète (pénombre : la taille apparente de l'étoile)
	float b = dot(hit, s);
	if (b < 0.0) {
		float d_axe = sqrt(max(dot(hit, hit) - b * b, 0.0));
		float pen = max(-b * soleil_rayon_angle, 1.0);
		ifs *= smoothstep(rayon_planete - pen, rayon_planete + pen, d_axe);
	}
	vec3 l = couleur * soleil_couleur * (ifs * soleil_eclairement / PI);
	float alpha = 1.0 - exp(-tau_vu);
	float a = max(alpha, 1e-4);
	ALBEDO = oeil_vers_ecran(l / a + oeil_voile(dir, TIME), FRAGCOORD.xy, TIME);
	ALPHA = alpha;
	DEPTH = profondeur_log(t_plan);   // la même profondeur que la planète et le vaisseau
}
