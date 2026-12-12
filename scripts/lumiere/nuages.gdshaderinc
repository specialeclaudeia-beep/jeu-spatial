// LES NUAGES (07/12/2026, doc « Vent et nuages », choix C de Gwenaël : une seule couche de nuages en
// volume, vue de loin avec peu de détails et de près avec tous ses détails).
// À inclure APRÈS atmosphere.gdshaderinc (il se sert de son centre, de son rayon et de la lumière du Soleil
// filtrée par l'air).
//
// Comme les jeux récents (Horizon « Nubis », Flight Simulator, Kerbal 2) : pour chaque pixel, on avance pas à
// pas dans la couche de nuages et on demande « combien de nuage ici ? ». La réponse vient de deux choses :
//  1. LA CARTE MÉTÉO (vue du dessus), qui vient du VENT (scripts/physique/vent.gd) : il y a des nuages là où
//     l'air monte (l'équateur, le bord des cellules vers 60°, les dépressions, qui font des spirales), et
//     presque pas là où il descend (vers 30° : les grands déserts ; les anticyclones) ;
//  2. LA FORME, d'un bruit en 3D (boules de Perlin-Worley, bords effilochés) emporté par le vent.
// La lumière du Soleil est suivie vers lui à travers le nuage (bords clairs, cœur sombre, ombre sur le sol,
// lumière dorée au couchant : le Soleil a déjà traversé l'air) ; plusieurs diffusions sont imitées par
// la méthode de Wrenninge (3 « octaves » de plus en plus douces). Plus le ciel bleu tout autour.
// Sans réglage (nuages_reglage.y = 0, labo) : aucun nuage, aucun calcul.

global uniform vec4 nuages_reglage;   // x = cellules du climat par moitié de planète, y = humidité (0 = aucun
                                      // nuage, > 1 = ciel couvert partout), z = base (m), w = sommet (m)
global uniform vec4 nuages_matiere;   // rgb = couleur des gouttes (blanc : eau ; jaune : acide ; …),
                                      // a = extinction au cœur d'un nuage (1/m ; ~0,04 pour un cumulus)
global uniform vec3 nuages_rot_x;     // repère d'affichage → repère de la planète (qui tourne avec elle) :
global uniform vec3 nuages_rot_y;     // les trois lignes de la rotation (Y = axe de rotation)
global uniform vec3 nuages_rot_z;
global uniform vec4 nuages_vent;      // x = vent du climat au sol (m/s), y = largeur d'une cellule (rad),
                                      // z = rayon d'un tourbillon (m), w = nombre de tourbillons
global uniform float nuages_temps;    // s (temps de l'univers, modulo un grand cycle)
global uniform int nuages_pas;        // points de calcul le long d'un regard (qualité ; 0 = pas de nuages)
global uniform sampler3D nuages_perlin : filter_linear_mipmap, repeat_enable;   // bruit doux (64³)
global uniform sampler3D nuages_worley : filter_linear_mipmap, repeat_enable;   // bruit en boules (64³)
global uniform sampler2D nuages_tourbillons : filter_nearest;   // 1 texel par tourbillon : xyz = centre
                                                                 // (repère de la planète), w = force signée

const float NUAGES_ECHELLE = 9000.0;      // m : taille d'un motif de bruit (un « paquet » de cumulus)
const float NUAGES_CYCLE = 21600.0;       // s : le bruit emporté par le vent est repris toutes les 6 h

vec3 nuages_vers_planete(vec3 v) {
	return vec3(dot(nuages_rot_x, v), dot(nuages_rot_y, v), dot(nuages_rot_z, v));
}

float nuages_remap(float x, float a, float b, float c, float d) {
	return c + (x - a) / max(b - a, 1e-5) * (d - c);
}

// Couverture du ciel (0 à 1) au-dessus du point de direction q (repère de la planète, longueur 1).
float nuages_couverture(vec3 q) {
	float lat = asin(clamp(q.y, -1.0, 1.0));
	float x = abs(lat) / max(nuages_vent.y, 1e-3);
	// air qui monte (+1) ou qui descend (−1) selon la cellule
	float monte = cos(PI * x);
	vec3 qs = q;
	int nb = int(nuages_vent.w);
	for (int k = 0; k < nb; k++) {
		vec4 t = texelFetch(nuages_tourbillons, ivec2(k, 0), 0);
		float ang = acos(clamp(dot(q, t.xyz), -1.0, 1.0)) * atmo_rayon / max(nuages_vent.z, 1.0);
		if (ang < 3.0) {
			float e = exp(-ang * ang);
			monte += 1.4 * t.w * e;
			// les bras en spirale : le bruit est enroulé autour du centre (plus au cœur qu'au bord)
			float tour = 2.5 * t.w * e * sign(t.y);
			qs = mix(qs, normalize(qs * cos(tour) + cross(t.xyz, qs) * sin(tour) + t.xyz * dot(t.xyz, qs) * (1.0 - cos(tour))), 1.0);
		}
	}
	// grands paquets de nuages et trouées (bruit à l'échelle de 1 000 km)
	float grand = texture(nuages_perlin, qs * (atmo_rayon / 1.2e6) * 0.125).r;
	float moyen = texture(nuages_perlin, qs * (atmo_rayon / 2.5e5) * 0.125).r;
	float c = nuages_reglage.y * (0.36 + 0.3 * monte + 2.0 * (grand - 0.5) + 0.9 * (moyen - 0.5));
	return clamp(c, 0.0, 1.0);
}

// Décalage du bruit par le vent : deux copies décalées d'un demi-cycle, l'une remplace l'autre en douceur.
vec3 nuages_flux(vec3 x, float phase) {
	float lat = asin(clamp(x.y / max(length(x), 1.0), -1.0, 1.0));
	float u = -nuages_vent.x * sin(PI * abs(lat) / max(nuages_vent.y, 1e-3));   // vent vers l'est (m/s)
	float t = fract(nuages_temps / NUAGES_CYCLE + phase) * NUAGES_CYCLE;
	float ang = u * t / max(length(x.xz), 1.0);
	float c = cos(ang);
	float s = sin(ang);
	// vers l'est = rotation autour de Y dans le sens de la planète ; les nuages montent et changent un peu
	return vec3(c * x.x + s * x.z, x.y + 0.3 * t, -s * x.x + c * x.z);
}

// Densité du nuage (0 à 1) au point x (repère de la planète, m depuis le centre), d'altitude h, sous une
// couverture cov. pied = taille (m) que couvre un pixel à cette distance : de loin, les petits cumulus se
// fondent en grands paquets (sinon ils scintilleraient : un pixel plus grand qu'eux tomberait au hasard dedans
// ou à côté) ; de près, ils ont leurs bords effilochés.
float nuages_densite(vec3 x, float h, float cov, float pied) {
	float base = nuages_reglage.z;
	float haut = base + (nuages_reglage.w - base) * (0.3 + 0.7 * cov);   // là où l'air monte, ils montent plus haut
	float hn = (h - base) / max(haut - base, 1.0);
	if (hn <= 0.0 || hn >= 1.0 || cov <= 0.001) return 0.0;
	// fond plat et sommet arrondi (cumulus)
	float profil = clamp(hn * 8.0, 0.0, 1.0) * clamp((1.0 - hn) * 2.5, 0.0, 1.0);
	float w = fract(nuages_temps / NUAGES_CYCLE);
	float poids = abs(2.0 * w - 1.0);   // 1 au début du cycle (copie A), 0 au milieu (copie B)
	vec3 a = nuages_flux(x, 0.0);
	vec3 b = nuages_flux(x, 0.5) + vec3(3700.0, 1100.0, 7300.0);
	// grands paquets (60 km)
	float forme = mix(texture(nuages_perlin, b / 60000.0).r, texture(nuages_perlin, a / 60000.0).r, poids);
	float fin = 1.0 - smoothstep(0.08 * NUAGES_ECHELLE, 0.35 * NUAGES_ECHELLE, pied);
	if (fin > 0.0) {
		vec3 an = a / NUAGES_ECHELLE;
		vec3 bn = b / NUAGES_ECHELLE;
		float p = mix(texture(nuages_perlin, bn).r, texture(nuages_perlin, an).r, poids);
		float wo = mix(texture(nuages_worley, bn * 1.7).r, texture(nuages_worley, an * 1.7).r, poids);
		float cumulus = clamp(nuages_remap(p, wo - 1.0, 1.0, 0.0, 1.0), 0.0, 1.0);
		forme = mix(forme, 0.35 * forme + 0.65 * cumulus, fin);
	}
	float d = clamp(nuages_remap(forme * profil, 1.0 - cov, 1.0, 0.0, 1.0), 0.0, 1.0);
	if (pied < 60.0 && d > 0.0) {
		float effiloche = texture(nuages_worley, a / NUAGES_ECHELLE * 7.0).r;
		d = clamp(nuages_remap(d, 0.35 * effiloche * (1.0 - pied / 60.0), 1.0, 0.0, 1.0), 0.0, 1.0);
	}
	return d * cov;
}

// La même chose en gros (un seul bruit, sans les détails) : pour la lumière qui va vers le Soleil.
float nuages_densite_gros(vec3 x, float h, float cov) {
	float base = nuages_reglage.z;
	float haut = base + (nuages_reglage.w - base) * (0.3 + 0.7 * cov);
	float hn = (h - base) / max(haut - base, 1.0);
	if (hn <= 0.0 || hn >= 1.0 || cov <= 0.001) return 0.0;
	float profil = clamp(hn * 8.0, 0.0, 1.0) * clamp((1.0 - hn) * 2.5, 0.0, 1.0);
	float p = texture(nuages_perlin, nuages_flux(x, 0.0) / 60000.0).r;
	return clamp(nuages_remap(p * profil, 1.0 - cov, 1.0, 0.0, 1.0), 0.0, 1.0) * cov;
}

// Entrée et sortie (t) d'un regard o + d·t dans la sphère de rayon r (centre de la planète). (-1, -1) : manquée.
vec2 nuages_sphere(vec3 q, vec3 d, float r) {
	float b = dot(q, d);
	float c = dot(q, q) - r * r;
	float delta = b * b - c;
	if (delta < 0.0) return vec2(-1.0);
	float sq = sqrt(delta);
	return vec2(-b - sq, -b + sq);
}

// LE CHEMIN DE LA LUMIÈRE à travers les nuages, de o vers o + d·t, t de 0 à t_max (repère d'affichage,
// d de longueur 1), s = vers le Soleil. Renvoie (luminance ajoutée en cd/m² avant l'air entre l'œil et le
// nuage, transmission). t_nuage = distance moyenne de ce qu'on voit du nuage.
// hasard = nombre de 0 à 1 propre au pixel (décale les points d'un pixel à l'autre).
vec4 nuages_chemin(vec3 o, vec3 d, float t_max, vec3 s, float hasard, out float t_nuage) {
	t_nuage = 0.0;
	if (nuages_reglage.y <= 0.0 || atmo_rayon <= 0.0 || nuages_pas <= 0) return vec4(0.0, 0.0, 0.0, 1.0);
	vec3 q = o - atmo_centre;
	float r_bas = atmo_rayon + nuages_reglage.z;
	float r_haut = atmo_rayon + nuages_reglage.w;
	vec2 dehors = nuages_sphere(q, d, r_haut);
	if (dehors.y <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
	vec2 dedans = nuages_sphere(q, d, r_bas);
	float rq = length(q);
	float t0;
	float t1;
	if (rq < r_bas) {
		t0 = dedans.y;          // sous les nuages : on y entre en traversant leur base
		t1 = dehors.y;
	} else {
		t0 = max(dehors.x, 0.0);
		t1 = (dedans.x > 0.0) ? dedans.x : dehors.y;   // on s'arrête à la base, ou on ressort par le haut
	}
	// le sol de la planète (sphère) coupe aussi le regard
	vec2 sol = nuages_sphere(q, d, atmo_rayon);
	if (sol.x > 0.0) t1 = min(t1, sol.x);
	t1 = min(t1, t_max);
	if (t1 <= t0) return vec4(0.0, 0.0, 0.0, 1.0);
	// carte météo : au début, au milieu et au bout du regard (elle change sur des centaines de km)
	vec3 pa = nuages_vers_planete(q + d * t0);
	vec3 pb = nuages_vers_planete(q + d * (0.5 * (t0 + t1)));
	vec3 pc = nuages_vers_planete(q + d * t1);
	float ca = nuages_couverture(normalize(pa));
	float cb = nuages_couverture(normalize(pb));
	float cc = nuages_couverture(normalize(pc));
	if (max(ca, max(cb, cc)) < 0.01) return vec4(0.0, 0.0, 0.0, 1.0);
	vec3 dp = nuages_vers_planete(d);
	vec3 sp = nuages_vers_planete(s);
	float sigma_max = nuages_matiere.a;
	// lumière : Soleil filtré par l'air au milieu du chemin, ciel tout autour
	vec3 pm = q + d * (0.5 * (t0 + t1)) + atmo_centre;
	vec3 e_soleil = soleil_couleur * soleil_eclairement * atmo_soleil_part * atmo_transmission_soleil(pm, s);
	vec3 e_ciel = atmo_eclairement_ciel(pm, s) * soleil_couleur * (soleil_eclairement * atmo_soleil_part);
	float mu = dot(d, s);
	// deux lobes de Henyey-Greenstein : vers l'avant (liseré argenté autour du Soleil) et un peu vers l'arrière
	float g1 = 0.6;
	float g2 = -0.25;
	float ph1 = (1.0 - g1 * g1) / (4.0 * PI * pow(1.0 + g1 * g1 - 2.0 * g1 * mu, 1.5));
	float ph2 = (1.0 - g2 * g2) / (4.0 * PI * pow(1.0 + g2 * g2 - 2.0 * g2 * mu, 1.5));
	float phase = mix(ph2, ph1, 0.7);
	float phase_doux = mix(phase, 1.0 / (4.0 * PI), 0.6);
	// pas plus serrés près de l'œil, plus larges au loin ; décalés d'un pixel à l'autre (moins de marches)
	int n = nuages_pas;
	float l = t1 - t0;
	float tr = 1.0;
	vec3 somme = vec3(0.0);
	float t_poids = 0.0;
	float poids_total = 0.0;
	for (int i = 0; i < n; i++) {
		float k0 = float(i) / float(n);
		float k1 = float(i + 1) / float(n);
		float km = (float(i) + 0.25 + 0.5 * hasard) / float(n);
		float ta = t0 + l * k0 * k0;
		float tb = t0 + l * k1 * k1;
		float t = t0 + l * km * km;
		float pas = tb - ta;
		vec3 x = nuages_vers_planete(q + d * t);
		float rx = length(x);
		float cov = km < 0.5 ? mix(ca, cb, 2.0 * km) : mix(cb, cc, 2.0 * km - 1.0);
		float pied = max(t * oeil_pixel_angle, 0.3 * pas);
		float dens = nuages_densite(x, rx - atmo_rayon, cov, pied);
		if (dens > 0.0) {
			float sigma = dens * sigma_max;
			// vers le Soleil : 3 points (200 m, 700 m, 1 800 m) ; de près, les deux premiers voient la forme des
			// cumulus (leur côté à l'ombre est gris), de loin seulement les grands paquets
			float od = 0.0;
			vec3 x1 = x + sp * 200.0;
			vec3 x2 = x + sp * 700.0;
			vec3 x3 = x + sp * 1800.0;
			if (pied < 0.35 * NUAGES_ECHELLE) {
				od += nuages_densite(x1, length(x1) - atmo_rayon, cov, max(pied, 300.0)) * 200.0;
				od += nuages_densite(x2, length(x2) - atmo_rayon, cov, max(pied, 600.0)) * 500.0;
			} else {
				od += nuages_densite_gros(x1, length(x1) - atmo_rayon, cov) * 200.0;
				od += nuages_densite_gros(x2, length(x2) - atmo_rayon, cov) * 500.0;
			}
			od += nuages_densite_gros(x3, length(x3) - atmo_rayon, cov) * 1100.0;
			od *= sigma_max;
			// plusieurs diffusions (Wrenninge 2015) : chaque « octave » perce plus loin, plus doucement
			float soleil = exp(-od) * phase + 0.5 * exp(-0.5 * od) * phase_doux + 0.25 * exp(-0.25 * od) / (4.0 * PI);
			// le ciel éclaire plus le haut du nuage que son ventre
			float hn = clamp((rx - atmo_rayon - nuages_reglage.z) / max(nuages_reglage.w - nuages_reglage.z, 1.0), 0.0, 1.0);
			vec3 lum = (e_soleil * soleil + e_ciel * ((0.3 + 0.7 * hn) / PI)) * nuages_matiere.rgb;
			// morceau intégré exactement (la lumière ne « déborde » pas d'un gros pas)
			float t_morceau = exp(-sigma * pas);
			somme += tr * lum * (1.0 - t_morceau);
			t_poids += tr * (1.0 - t_morceau) * t;
			poids_total += tr * (1.0 - t_morceau);
			tr *= t_morceau;
			if (tr < 0.01) break;
		}
	}
	t_nuage = poids_total > 0.0 ? t_poids / poids_total : t1;
	return vec4(somme, tr);
}

// Ombre des nuages sur le sol au point p (repère d'affichage) : part de la lumière du Soleil qui passe.
float nuages_ombre(vec3 p, vec3 s) {
	if (nuages_reglage.y <= 0.0 || atmo_rayon <= 0.0 || nuages_pas <= 0) return 1.0;
	vec3 q = p - atmo_centre;
	vec3 sp = nuages_vers_planete(s);
	float cs = dot(normalize(q), s);
	if (cs <= 0.0) return 1.0;
	vec3 x0 = nuages_vers_planete(q);
	float base = nuages_reglage.z;
	float ep = nuages_reglage.w - base;
	float od = 0.0;
	// (11/12/2026, paramètres « nuages légers » : moins de 12 points par regard → un seul point pour l'ombre au sol ;
	// mesuré sur le PC de Gwenaël : c'est cette ombre, calculée sur chaque point du sol, qui coûte le plus)
	int n_o = nuages_pas >= 12 ? 4 : 1;
	for (int i = 0; i < n_o; i++) {
		float h = base + ep * (float(i) + 0.5) / float(n_o);
		vec3 x = x0 + sp * ((h - (length(q) - atmo_rayon)) / cs);
		float rx = length(x);
		float cov = nuages_couverture(x / rx);
		// Soleil bas : le chemin en biais est plus long (au plus ×4 : au-delà, la lumière du ciel l'emporte)
		od += nuages_densite_gros(x, rx - atmo_rayon, cov) * (ep / float(n_o)) / max(cs, 0.25);
	}
	// la lumière diffusée vers l'avant traverse mieux qu'un faisceau : ombre adoucie
	return mix(exp(-od * nuages_matiere.a), 1.0, 0.15);
}
