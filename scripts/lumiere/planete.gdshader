// Dessin de la planète en rayons (étape 4, temps 4 « dessiner »).
// Chaque copie du morceau type (MultiMesh) est un triangle choisi par la partie C++ (ArbreLumiere).
// - La FORME vient de la texture des coins : pour chaque morceau (une ligne), 45 coins × 2 positions
//   (départ = forme du parent, visée = vrai relief), par rapport au centre du morceau. Juste après une
//   coupe, le morceau glisse en douceur de la forme du parent vers la sienne : pas de saut à l'écran.
// - La LUMIÈRE des rayons vient de la texture des rayons, rangée sur les coins partagés des rayons
//   (doc « couleurs stables ») : 3 texels par coin (couleur de départ, couleur visée, direction moyenne
//   de la surface dont la longueur dit l'étalement). La carte graphique passe en douceur d'un coin à
//   l'autre : pas de mosaïque, et deux morceaux voisins ont les mêmes valeurs sur leur bord commun.
// - La lumière directe du Soleil est calculée ici, à chaque pixel (décision Q43 = version B), en vraies
//   unités (cd/m²), puis passe par l'œil du pilote.
// - Étape 7 : 2 texels de plus par coin, la hauteur de l'HORIZON (départ et visée) vers l'est, le nord,
//   l'ouest et le sud. Elle ne dépend pas du Soleil : on compare ici la hauteur de l'étoile à celle de
//   l'horizon dans sa direction → ombres du relief proche et des cailloux, qui suivent le Soleil.
// - Einstein A2 : à très grande vitesse (oeil_vitesse, fraction de c), chaque coin est vu là où sa lumière
//   arrive vraiment dans l'œil qui bouge (aberration : tout se resserre vers l'avant), à la distance où
//   cette lumière est partie (× D), avec sa couleur et son éclat changés par l'effet Doppler (vers le
//   bleu et plus brillant devant, vers le rouge et plus sombre derrière : l'éclat vers l'avant).
//   L'éclairage (Soleil, ombres, éclipses) reste calculé là où la planète est vraiment : c'est la lumière
//   déjà renvoyée par le sol qui change en chemin vers l'œil. Vitesse nulle : rien ne change.
// Données par copie (INSTANCE_CUSTOM) : x = heure d'arrivée, y = profondeur des jupes, z = taille d'un rayon.
// Suite du programme : l'OMBRE DU VAISSEAU sur le sol. La partie « Soleil direct » de la lumière est
// ajoutée dans light(), où Godot donne l'ombre de sa seule lumière (le Soleil, qui ne sert qu'aux ombres,
// comme pour objet.gdshader) : le vaisseau fait son ombre, à sa vraie forme, sur le sol proche. Tout le
// reste (rebonds, compagne, lampes, fond du ciel) est calculé dans fragment(). Sans lumière de Godot
// dans la scène, light() n'est jamais appelée : le labo a donc aussi son DirectionalLight (sans ombre).
// La planète ne fait pas d'ombre elle-même (son relief a déjà ses ombres, par l'horizon des coins).
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, ambient_light_disabled, fog_disabled, specular_disabled;

#include "res://scripts/lumiere/oeil.gdshaderinc"
#include "res://scripts/lumiere/compagnon.gdshaderinc"
#include "res://scripts/lumiere/lampes.gdshaderinc"
#include "res://scripts/lumiere/etoiles.gdshaderinc"
#include "res://scripts/lumiere/atmosphere.gdshaderinc"
#include "res://scripts/lumiere/nuages.gdshaderinc"

uniform sampler2D coins : filter_nearest;      // RGBA 32 bits flottants, 90 × places
uniform sampler2D rayons : filter_nearest;     // RGBA 8 bits, 225 × places (5 texels par coin)
// Vitesse : loin du sol, l'ombre du vaisseau ne peut pas l'atteindre. Le jeu retire alors l'astre de la
// lumière de Godot (une passe de dessin en moins) et la couleur passe par EMISSION.
uniform bool sans_lumiere_godot = false;
uniform float maintenant = 0.0;                // horloge du labo (s), la même que la partie C++
uniform float duree_glissement = 0.5;          // s
uniform float lux_fond = 2.0e-4;               // lumière des étoiles et du fond du ciel (lux)
uniform vec3 centre_planete = vec3(0.0);       // centre de la planète dans le monde (repère de l'affichage)
// Étape 5, éclipses : un astre (centre dans le repère de l'affichage, rayon en w) qui peut cacher
// le Soleil. w = 0 : aucun. Chaque coin reçoit la part du disque solaire qu'il voit encore :
// ombre (rien), pénombre (une partie), comme dans une vraie éclipse.
uniform vec4 occulteur = vec4(0.0);
// Étape 6 : rayon de l'astre lui-même (niveau 0). Il cache le Soleil et l'étoile compagne quand elles
// sont sous l'horizon : sans cela, une pente tournée vers elles s'éclairait en pleine nuit.
uniform float rayon_corps = 0.0;
// Anneaux d'une géante (chantier des astéroïdes, étape C) : leur ombre sur la planète. Épaisseur optique
// de r_int (x) à r_ext (y) dans la texture ; y = 0 : pas d'anneau.
uniform sampler2D anneau_profil : filter_linear, repeat_disable;
uniform vec3 anneau_normale = vec3(0.0, 1.0, 0.0);
uniform vec2 anneau_bords = vec2(0.0);

varying vec3 albedo_v;
varying vec3 direction_v;
varying float glisse;
varying vec3 pos_monde;
varying float profondeur;
varying vec3 voile_v;
varying vec3 soleil_visible;     // part du disque visible (éclipse) × ce que l'air laisse passer (rouge au couchant)
varying vec3 atmo_tr_v;          // atmosphère : part de la lumière du sol qui arrive à l'œil
varying vec3 atmo_ajout_v;       // atmosphère : lumière de l'air entre le sol et l'œil (cd/m²)
varying float compagnon_visible;
varying vec4 horizon_v;          // hauteur de l'horizon (rad) vers l'est, le nord, l'ouest, le sud
varying vec3 soleil_lieu;        // Soleil dans le repère du lieu : (sinus de sa hauteur, vers l'est, vers le nord)
varying vec3 compagnon_lieu;
varying vec3 doppler_v;          // Einstein A2 : facteur Doppler sur la lumière renvoyée (rouge, vert, bleu)
varying vec3 reste_v;           // luminance sans le Soleil direct (cd/m²), de fragment() à light()
varying vec3 soleil_direct_v;   // luminance due au Soleil direct, avant l'ombre du vaisseau
// Étape 4 des planètes (continents et mers) : part d'eau du coin (alpha du texel de direction : 1 = terre,
// 0 = mer liquide) et lumière du ciel vue dans le miroir de la mer (cd/m², calculée aux coins).
varying float eau_v;
varying vec3 ciel_reflet_v;

// Part d'un disque de rayon a cachée par un disque de rayon b dont le centre est à e
// (même formule que soleil.gd et la partie C++).
float recouvrement(float a, float b, float e) {
	if (e >= a + b) return 0.0;
	if (e <= b - a) return 1.0;
	if (e <= a - b) return (b * b) / (a * a);
	float a2 = a * a;
	float b2 = b * b;
	float u = clamp((e * e + a2 - b2) / (2.0 * e * a), -1.0, 1.0);
	float w = clamp((e * e + b2 - a2) / (2.0 * e * b), -1.0, 1.0);
	float aire = a2 * acos(u) + b2 * acos(w)
		- 0.5 * sqrt(max((-e + a + b) * (e + a - b) * (e - a + b) * (e + a + b), 0.0));
	return clamp(aire / (PI * a2), 0.0, 1.0);
}

// Part visible du disque d'une étoile (direction dir, rayon apparent a) depuis le point p, derrière
// une boule (centre c, rayon r).
float part_derriere(vec3 p, vec3 dir, float a, vec3 c, float r) {
	vec3 v = c - p;
	float dc = length(v);
	if (dc <= r) return 0.0;
	vec3 vn = v / dc;
	// Angle entre l'astre et le Soleil, calculé par atan2 : précis même pour de tout petits angles.
	float e = atan(length(cross(vn, dir)), dot(vn, dir));
	float b = asin(min(r / dc, 1.0));
	if (e >= a + b) return 1.0;
	return 1.0 - recouvrement(a, b, e);
}

// Part visible du disque d'une étoile depuis le point p : cachée par l'astre lui-même (sous l'horizon)
// et par l'occulteur (éclipse).
float part_etoile(vec3 p, vec3 dir, float a) {
	float part = 1.0;
	if (rayon_corps > 0.0) {
		vec3 q = p - centre_planete;
		float dq = length(q);
		if (dot(q, dir) < 0.3 * dq) {
			part = part_derriere(p, dir, a, centre_planete, min(rayon_corps, dq * 0.9999));
		}
	}
	if (occulteur.w > 0.0 && part > 0.0) {
		part *= part_derriere(p, dir, a, occulteur.xyz, occulteur.w);
	}
	return part;
}

// Étape 7 : hauteur codée de l'horizon → radians (même code que la partie C++).
vec4 decode_horizon(vec4 c) {
	vec4 x = c * 2.0 - 1.0;
	return sign(x) * x * x * (PI * 0.5);
}

// Étoile dans le repère du lieu (up = verticale, t1 = est, t2 = nord ; le même que la partie C++).
vec3 vers_lieu(vec3 s, vec3 up, vec3 t1, vec3 t2) {
	return vec3(dot(s, up), dot(s, t1), dot(s, t2));
}

// Part du disque d'une étoile au-dessus de l'horizon proche (même formule que la partie C++).
float part_horizon(vec4 h, vec3 l, float a) {
	float n = length(l.yz);
	float hz = -PI * 0.5;
	if (n > 1e-6) {
		vec2 c = l.yz / n;
		vec2 p = max(c, 0.0);
		vec2 m = max(-c, 0.0);
		hz = h.x * p.x * p.x + h.y * p.y * p.y + h.z * m.x * m.x + h.w * m.y * m.y;
	}
	float el = asin(clamp(l.x, -1.0, 1.0));
	return clamp((el - hz) / (2.0 * (a + 0.005)) + 0.5, 0.0, 1.0);
}

// Profondeur « logarithmique » : de 5 cm à des milliers de km sans que les montagnes lointaines se
// mélangent (la profondeur normale n'a pas assez de précision si loin).
uniform float profondeur_pres = 0.05;
uniform float profondeur_loin = 1.0e7;

void vertex() {
	int k = int(UV.y);
	bool jupe = k >= 64;
	if (jupe) {
		k -= 64;
	}
	int place = INSTANCE_ID;
	vec3 depart = texelFetch(coins, ivec2(k * 2, place), 0).xyz;
	vec3 cible = texelFetch(coins, ivec2(k * 2 + 1, place), 0).xyz;
	glisse = smoothstep(0.0, 1.0, clamp((maintenant - INSTANCE_CUSTOM.x) / duree_glissement, 0.0, 1.0));
	vec3 local = mix(depart, cible, glisse);
	mat3 rotation = mat3(MODEL_MATRIX);
	vec3 p = (MODEL_MATRIX * vec4(local, 1.0)).xyz;
	if (jupe) {
		// Le mur descend vers le centre de la planète.
		p -= normalize(p - centre_planete) * INSTANCE_CUSTOM.y;
	}
	pos_monde = p;
	vec3 c0 = texelFetch(rayons, ivec2(k * 5, place), 0).rgb;
	vec3 c1 = texelFetch(rayons, ivec2(k * 5 + 1, place), 0).rgb;
	albedo_v = mix(c0 * c0, c1 * c1, glisse);   // couleurs rangées par leur racine carrée
	vec4 tex_dir = texelFetch(rayons, ivec2(k * 5 + 2, place), 0);
	direction_v = rotation * (tex_dir.xyz * 2.0 - 1.0);
	eau_v = 1.0 - tex_dir.a;
	// Étape 7 : horizon du coin et étoiles dans le repère du lieu (axe Y de l'astre = rotation[1]).
	vec4 h0 = decode_horizon(texelFetch(rayons, ivec2(k * 5 + 3, place), 0));
	vec4 h1 = decode_horizon(texelFetch(rayons, ivec2(k * 5 + 4, place), 0));
	horizon_v = mix(h0, h1, glisse);
	vec3 up = normalize(p - centre_planete);
	vec3 t1 = cross(rotation[1], up);
	t1 = length(t1) > 1e-6 ? normalize(t1) : normalize(cross(rotation[0], up));
	vec3 t2 = cross(up, t1);
	soleil_lieu = vers_lieu(soleil_direction, up, t1, t2);
	compagnon_lieu = vers_lieu(compagnon_direction, up, t1, t2);
	// L'ombre d'une éclipse varie lentement à l'échelle d'un rayon : calculée aux coins.
	soleil_visible = part_etoile(p, soleil_direction, soleil_rayon_angle) * atmo_transmission_soleil(p, soleil_direction);
	// L'ombre des nuages (07/12/2026) : elle varie sur des centaines de mètres, calculée aux coins.
	soleil_visible *= nuages_ombre(p, soleil_direction);
	// L'ombre des anneaux : la lumière de l'étoile traverse le plan de l'anneau avant d'arriver ici.
	if (anneau_bords.y > 0.0) {
		vec3 qa = p - centre_planete;
		float ha = dot(qa, anneau_normale);
		float sa = dot(soleil_direction, anneau_normale);
		if (ha * sa < 0.0) {
			float ra = length(qa + soleil_direction * (-ha / sa));
			if (ra > anneau_bords.x && ra < anneau_bords.y) {
				float ta = textureLod(anneau_profil, vec2((ra - anneau_bords.x) / (anneau_bords.y - anneau_bords.x), 0.5), 0.0).r;
				soleil_visible *= exp(-ta / max(abs(sa), 1e-3));
			}
		}
	}
	// Atmosphère : entre le sol et l'œil, l'air atténue la lumière et ajoute la sienne (brume bleue
	// au loin, liseré bleu de la planète vue de l'espace). Varie lentement : calculé aux coins.
	atmo_tr_v = vec3(1.0);
	atmo_ajout_v = vec3(0.0);
	if (atmo_rayon > 0.0) {
		vec3 dv = p - CAMERA_POSITION_WORLD;
		float dist = length(dv);
		if (dist > 1.0) {
			atmo_ajout_v = atmo_chemin(CAMERA_POSITION_WORLD, dv / dist, dist, soleil_direction, 5, atmo_tr_v)
				* soleil_couleur * (soleil_eclairement * atmo_soleil_part);
		}
	}
	// Étape 4 : le ciel que la mer reflète (direction miroir du regard). Le ciel varie lentement : aux coins.
	ciel_reflet_v = vec3(lux_fond / PI);
	if (eau_v > 0.0 && atmo_rayon > 0.0) {
		vec3 vers_oeil = normalize(CAMERA_POSITION_WORLD - p);
		vec3 miroir = reflect(-vers_oeil, up);
		if (dot(miroir, up) < 0.01) miroir = normalize(miroir + up * (0.01 - dot(miroir, up)));
		vec3 tr_ciel;
		ciel_reflet_v += atmo_chemin(p + up * 2.0, miroir, 1.0e9, soleil_direction, 4, tr_ciel)
			* soleil_couleur * (soleil_eclairement * atmo_soleil_part);
	}
	compagnon_visible = compagnon_eclairement > 0.0 ? part_etoile(p, compagnon_direction, compagnon_rayon_angle) : 0.0;
	// Einstein A2 : où l'œil qui va très vite voit ce coin, et le Doppler de sa lumière (reflet du Soleil,
	// corps noir à 5 772 K).
	vec3 vu = p;
	doppler_v = vec3(1.0);
	if (dot(oeil_vitesse, oeil_vitesse) > 0.0) {
		vec3 r = p - CAMERA_POSITION_WORLD;
		float dist = length(r);
		if (dist > 0.0) {
			vec4 ab = aberration(r / dist, oeil_vitesse);
			vu = CAMERA_POSITION_WORLD + ab.xyz * (dist * ab.w);
			doppler_v = doppler_surface(vec3(1.0), T_SOLEIL, ab.w);
		}
	}
	// Halo de l'œil calculé aux coins (il varie lentement à l'échelle d'un rayon de 8 pixels) :
	// beaucoup moins de calcul par pixel pour la petite carte graphique du PC.
	voile_v = oeil_voile(normalize(vu - CAMERA_POSITION_WORLD), TIME);
	vec4 vue = VIEW_MATRIX * vec4(vu, 1.0);
	profondeur = -vue.z;
	// Pour l'ombre du vaisseau (Godot la cherche à partir de VERTEX et NORMAL, repère de la vue). L'ombre
	// tombe sur le vrai sol : on donne la vraie position (sans l'aberration).
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * up;
	POSITION = PROJECTION_MATRIX * vue;
	// Étape 7 : la profondeur est écrite par le fragment (logarithmique) ; ici on met chaque point au
	// milieu de la boîte de vue, pour que la carte graphique ne coupe jamais le sol aux plans proche et
	// lointain de la caméra (l'œil peut être à 5 mm du sol et voir à 300 km). Seuls les points derrière
	// l'œil sont coupés (w < 0).
	POSITION.z = 0.0;
}

// Rebonds de la lumière sur le sol (Q38) : même loi que la partie C++ (ArbreLumiere::rebond_lieu).
// Le sol qui entoure le lieu, plat et éclairé, reçoit E × sin(hauteur de l'étoile) et en renvoie la
// part albédo. Le lieu en voit une part F : le sol plus bas quand il est penché ((1 − cos) / 2), ses
// propres petites faces quand il est rugueux (1 − longueur), les montagnes au-dessus de son horizon
// (à moitié éclairées). Rebonds suivants : somme 1 / (1 − ρF). Renvoie une part de E.
float rebond(float cos_penche, float longueur, vec4 h, float haut_etoile, float albedo) {
	if (haut_etoile <= 0.0) return 0.0;
	float f = clamp((1.0 - cos_penche) * 0.5, 0.0, 1.0) + clamp(1.0 - longueur, 0.0, 0.5);
	vec4 sh = sin(max(h, vec4(0.0)));
	f = min(f + 0.5 * dot(sh, sh) * 0.25, 1.0);
	float rf = albedo * f;
	return haut_etoile * rf / (1.0 - rf);
}

// Lumière moyenne d'un cône de petites faces (direction moyenne n, sinus du demi-angle sb) éclairé par
// une étoile dans la direction s.
float eclairage(vec3 n, float sb, vec3 s) {
	float cs = dot(n, s);
	return cs > sb ? cs : (cs < -sb ? 0.0 : (cs + sb) * (cs + sb) / (4.0 * sb + 1e-6));
}

void fragment() {
	vec3 albedo = albedo_v;
	vec3 dir = direction_v;
	float longueur = clamp(length(dir), 1e-4, 1.0);
	vec3 n = dir / longueur;
	// Direction moyenne non normalisée : plus elle est courte, plus la surface est rugueuse plus
	// finement qu'un rayon (ses petites faces regardent dans un cône autour de la direction moyenne).
	// Un cône de demi-angle b donne une moyenne de longueur (1 + cos b) / 2. Une petite face reçoit
	// cos(angle avec le Soleil) si elle le voit, 0 sinon : en moyenne sur le cône, la lumière déborde
	// un peu au-delà de la ligne jour/nuit, mais jamais jusqu'au côté nuit.
	float sb = sqrt(max(1.0 - pow(2.0 * longueur - 1.0, 2.0), 0.0));   // sinus de b
	// Sol mat : luminance = albédo × éclairement × cos / π. Étape 6 : deux étoiles proches, leurs
	// lumières s'additionnent ; tout le reste du ciel (étoiles lointaines, Voie lactée) est regroupé
	// dans lux_fond.
	// Étape 7 : l'ombre du relief proche et des cailloux (horizon), à chaque pixel.
	// Rebonds (Q38) : la lumière renvoyée par le sol éclairé tout autour (pas d'ombre du relief : elle
	// vient de partout). Les ombres ne sont plus noires, surtout sur les pentes et les falaises.
	vec3 up = normalize(pos_monde - centre_planete);
	float penche = dot(n, up);
	float y_al = dot(albedo, vec3(0.2126, 0.7152, 0.0722));
	vec3 e_soleil = soleil_couleur * soleil_eclairement * soleil_visible;
	// Atmosphère : la lumière du ciel lui-même (bleue), qui éclaire aussi les ombres.
	vec3 e_ciel = atmo_eclairement_ciel(pos_monde, soleil_direction) * soleil_couleur * (soleil_eclairement * atmo_soleil_part)
		* (0.5 + 0.5 * dot(n, up));
	vec3 direct = e_soleil * eclairage(n, sb, soleil_direction) * part_horizon(horizon_v, soleil_lieu, soleil_rayon_angle);
	vec3 e = e_soleil * rebond(penche, longueur, horizon_v, soleil_lieu.x, y_al);
	if (compagnon_eclairement > 0.0) {
		e += compagnon_couleur * compagnon_eclairement * compagnon_visible * (eclairage(n, sb, compagnon_direction)
			* part_horizon(horizon_v, compagnon_lieu, compagnon_rayon_angle)
			+ rebond(penche, longueur, horizon_v, compagnon_lieu.x, y_al));
	}
	// Étape 8 : les lampes du vaisseau (projecteur) éclairent aussi le sol.
	e += lampes_eclairement(pos_monde, n);
	// Einstein A2 : toute la lumière renvoyée par le sol passe par l'effet Doppler (pas le halo de l'œil).
	vec3 reste = albedo * (e + e_ciel + lux_fond) / PI;
	vec3 soleil_sol = albedo * direct / PI;
	// Étape 4 des planètes : la MER. Une surface d'eau est un miroir (Fresnel : 2 % de face, presque tout en
	// rasant) qui reflète le ciel ; le reste entre dans l'eau et en ressort avec sa couleur (albedo, calculé
	// par la partie C++ selon la profondeur). Le reflet du Soleil est étalé par les vaguelettes : loi de
	// Cox et Munk (1954), pentes des vagues de variance 0,003 + 0,00512 × vent (m/s) ; ici un vent de 4 m/s.
	if (eau_v > 0.001) {
		vec3 vers_oeil = normalize(CAMERA_POSITION_WORLD - pos_monde);
		float cv = max(dot(vers_oeil, up), 0.02);
		float fr = 0.02 + 0.98 * pow(1.0 - cv, 5.0);
		vec3 reste_eau = (1.0 - fr) * reste + fr * ciel_reflet_v;
		vec3 soleil_eau = (1.0 - fr) * soleil_sol;
		if (soleil_lieu.x > 0.0) {
			vec3 hm = normalize(vers_oeil + soleil_direction);
			float cb = max(dot(hm, up), 1e-3);
			float t2 = (1.0 - cb * cb) / (cb * cb);
			const float S2 = 0.0235;
			float pente = exp(-t2 / S2) / (PI * S2);
			float fh = 0.02 + 0.98 * pow(1.0 - clamp(dot(hm, vers_oeil), 0.0, 1.0), 5.0);
			soleil_eau += e_soleil * part_horizon(horizon_v, soleil_lieu, soleil_rayon_angle)
				* fh * pente / (4.0 * cv * cb * cb * cb * cb);
		}
		reste = mix(reste, reste_eau, eau_v);
		soleil_sol = mix(soleil_sol, soleil_eau, eau_v);
	}
	reste_v = reste * doppler_v * atmo_tr_v + atmo_ajout_v + voile_v;
	soleil_direct_v = soleil_sol * doppler_v * atmo_tr_v;
	// Les nuages entre l'œil et le sol (07/12/2026) : vus d'en haut, ou quand on vole dedans.
	{
		vec3 dv = pos_monde - CAMERA_POSITION_WORLD;
		float dist = length(dv);
		float t_nu;
		float hasard = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec4 nu = nuages_chemin(CAMERA_POSITION_WORLD, dv / max(dist, 1e-3), dist, soleil_direction, hasard, t_nu);
		if (nu.a < 0.999) {
			vec3 tr_n;
			vec3 aj_n = atmo_chemin(CAMERA_POSITION_WORLD, dv / max(dist, 1e-3), t_nu, soleil_direction, 4, tr_n)
				* soleil_couleur * (soleil_eclairement * atmo_soleil_part);
			reste_v = reste_v * nu.a + nu.rgb * tr_n + aj_n * (1.0 - nu.a);
			soleil_direct_v *= nu.a;
		}
	}
	// Godot multiplie la lumière par ALBEDO : on lui donne 1, la vraie couleur est dans notre calcul.
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
	if (sans_lumiere_godot) {
		EMISSION = oeil_vers_ecran(reste_v + soleil_direct_v, FRAGCOORD.xy, TIME);   // EMISSION n'est pas reconvertie par Godot (vérifié)
	}
	DEPTH = 1.0 - clamp(log2(max(profondeur, profondeur_pres) / profondeur_pres) / log2(profondeur_loin / profondeur_pres), 0.0, 1.0);
}

void light() {
	// ATTENUATION = ombre du vaisseau (1 hors de l'ombre, et au-delà de la distance des ombres).
	DIFFUSE_LIGHT = oeil_vers_lumiere_godot(reste_v + soleil_direct_v * ATTENUATION, FRAGCOORD.xy, TIME);
	SPECULAR_LIGHT = vec3(0.0);
}
