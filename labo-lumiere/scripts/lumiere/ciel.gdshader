// Le ciel du système de lumière : le vrai Soleil, l'étoile compagne, la Voie lactée et la lueur du fond
// du ciel, puis l'œil. Les étoiles du catalogue sont dessinées par-dessus (etoiles.gdshader).
// Étape 6 : à grande vitesse, chaque pixel cherche d'où vient vraiment sa lumière (aberration à
// l'envers) et la change de couleur et d'éclat (Doppler), comme le verrait un vrai œil.
shader_type sky;

#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/etoiles.gdshaderinc"
#include "res://scripts/lumiere/compagnon.gdshaderinc"
#include "res://scripts/lumiere/lentille.gdshaderinc"
#include "res://scripts/lumiere/atmosphere.gdshaderinc"
#include "res://scripts/lumiere/nuages.gdshaderinc"

// Atmosphère : nombre de points de calcul sur chaque chemin de lumière du ciel (qualité).
global uniform int atmo_points_ciel;

const float ASSOMBRISSEMENT_BORD = 0.6;   // le bord du Soleil est plus sombre que son centre
const float T_FOND = 4500.0;              // couleur moyenne de la lumière de la Voie lactée (K)

// Un astre rond de rayon apparent a, direction dir, luminance au centre lum, vu dans la direction n.
// pix = taille d'un pixel (rad) au repos. Plus petit qu'un pixel, il devient un point lumineux qui
// garde exactement sa lumière (tache de 0,6 pixel, comme les étoiles).
float astre_rond(vec3 n, vec3 dir, float a, float lum, float pix) {
	float th = atan(length(cross(n, dir)), dot(n, dir));
	if (a > 0.75 * pix) {
		float couvre = clamp((a - th) / max(pix, 1e-9) + 0.5, 0.0, 1.0);
		float mu = sqrt(max(1.0 - (th * th) / (a * a), 0.0));
		return lum * (1.0 - ASSOMBRISSEMENT_BORD * (1.0 - mu)) * couvre;
	}
	float s = 0.6 * pix;
	float e = lum * (1.0 - ASSOMBRISSEMENT_BORD / 3.0) * PI * a * a;
	return e * exp(-th * th / (2.0 * s * s)) / (2.0 * PI * s * s);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = vec3(0.0);   // le ciel ne sert pas aux reflets pour l'instant
	} else {
		vec3 d = normalize(EYEDIR);
		// D'où vient la lumière de ce pixel, au repos ? (aberration avec la vitesse opposée)
		vec4 ab = aberration(d, -oeil_vitesse);
		vec3 n = ab.xyz;
		float dop = 1.0 / ab.w;
		// Einstein B : près d'un trou noir, d'où vient VRAIMENT cette lumière ? (rayon suivi à l'envers)
		vec4 lo = lentille_origine(n);
		bool ombre_trou_noir = lo.w < 0.5;   // aucune lumière ne vient d'ici : l'ombre du trou noir
		n = ombre_trou_noir ? d : lo.xyz;
		float pix = oeil_pixel_angle * dop;
		float a = soleil_rayon_angle;
		vec3 l = doppler_surface(vec3(1.0), T_FOND, dop) * fond_galaxie(n);
		// Einstein C : ce pixel voit À TRAVERS le trou de ver : le ciel d'en face, avec son étoile
		// (et pas les nôtres).
		bool en_face = lo.w > 1.5;
		if (en_face && trou_soleil_lum.a > 0.0) {
			// la gorge rapetisse le ciel d'en face : un pixel y couvre un plus grand angle (mesuré
			// d'un pixel à l'autre), sinon une étoile plus petite qu'un pixel passerait entre deux pixels
			float pix_face = max(pix, 0.7 * length(fwidth(n)));
			l += doppler_surface(trou_soleil_lum.rgb, trou_soleil_t, dop)
				* astre_rond(n, trou_soleil.xyz, trou_soleil.w, trou_soleil_lum.a, pix_face);
		}
		if (!en_face) {
			// Disque du Soleil à sa vraie taille, bord adouci sur un pixel.
			float disque = astre_rond(n, soleil_direction, a, soleil_luminance, pix);
			// La couronne du Soleil (gaz très chaud autour de lui), un millionième de son éclat :
			// formule de Baumbach. Invisible à côté du disque, elle apparaît quand un astre le cache.
			float th = atan(length(cross(n, soleil_direction)), dot(n, soleil_direction));
			float r = max(th / a, 1.0);
			float couronne = 1e-8 * (0.0532 / pow(r, 2.5) + 1.425 / pow(r, 7.0) + 2.565 / pow(r, 17.0));
			float couvre = clamp((a - th) / max(pix, 1e-9) + 0.5, 0.0, 1.0);
			l += doppler_surface(soleil_couleur, T_SOLEIL, dop) * (disque + soleil_luminance * couronne * (1.0 - couvre));
			// L'étoile compagne : un point orangé (plus petit qu'un pixel à 5 UA).
			if (compagnon_eclairement > 0.0) {
				l += doppler_surface(compagnon_couleur, compagnon_temperature, dop)
					* astre_rond(n, compagnon_direction, compagnon_rayon_angle, compagnon_luminance / (1.0 - ASSOMBRISSEMENT_BORD / 3.0), pix);
			}
		}
		if (ombre_trou_noir) {
			l = vec3(0.0);
		}
		// Atmosphère : ce qui vient de l'espace traverse l'air (atténué, rougi), et l'air renvoie la
		// lumière du Soleil (le ciel bleu, l'aube, le coucher, le liseré bleu de la planète vue d'en haut).
		if (atmo_rayon > 0.0 && !en_face) {
			vec3 tr;
			vec3 ajout = atmo_chemin(vec3(0.0), d, 1.0e12, soleil_direction, atmo_points_ciel, tr);
			l = l * tr + ajout * soleil_couleur * (soleil_eclairement * atmo_soleil_part);
			if (compagnon_eclairement > 0.0) {
				vec3 tr_c;
				l += atmo_chemin(vec3(0.0), d, 1.0e12, compagnon_direction, 4, tr_c) * compagnon_couleur * compagnon_eclairement;
			}
			// Les nuages (07/12/2026) : ils cachent ce qui est derrière eux et renvoient la lumière du Soleil
			// et du ciel ; l'air entre l'œil et eux les voile de bleu au loin.
			float t_nu;
			float hasard = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			vec4 nu = nuages_chemin(vec3(0.0), d, 1.0e12, soleil_direction, hasard, t_nu);
			if (nu.a < 0.999) {
				vec3 tr_n;
				vec3 aj_n = atmo_chemin(vec3(0.0), d, t_nu, soleil_direction, 4, tr_n) * soleil_couleur * (soleil_eclairement * atmo_soleil_part);
				l = l * nu.a + nu.rgb * tr_n + aj_n * (1.0 - nu.a);
			}
		}
		l += oeil_voile(d, TIME);
		COLOR = oeil_vers_ecran(l, FRAGCOORD.xy, TIME);
	}
}
