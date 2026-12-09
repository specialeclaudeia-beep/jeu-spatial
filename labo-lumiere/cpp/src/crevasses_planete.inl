// ---------------------------------------------------------------------------------------------
// Étape 7 des planètes (09/12/2026) : les CREVASSES des glaciers, vraiment creusées dans le sol
// ---------------------------------------------------------------------------------------------
// Là où il gèle toute l'année et où il neige assez, la neige devient un glacier qui coule lentement vers le bas.
// Quand la pente augmente, la glace (cassante en surface) s'étire et se fend : des crevasses en rangs, en travers
// de l'écoulement, larges de 0,5 à 4 m, profondes de 10 à 30 m (plus bas, la glace devient pâteuse et se
// referme). Plus la pente est forte, plus il y en a (« séracs » des chutes de glace). Le sens de l'écoulement
// vient de la grille du climat (la case voisine où part l'eau). Le sol de la planète (dessin, physique, roues)
// suit ce creux : on peut y tomber.
static const double CREVASSE_ESPACE = 22.0;   // m entre deux rangs
static const double CREVASSE_SEGMENT = 70.0;  // m : longueur moyenne d'une fente

double ArbreLumiere::crevasse(const Vec3d &d, int c, double h, double flou, float &bleu) const {
	bleu = 0;
	if (genre_mer > 0 && h < niveau_mer + 2.0) return 0.0;
	double t, p, ev;
	climat_lieu(d, h, t, p, ev);
	double tc = t - 273.15;
	double glacier = std::clamp((-tc - 3.0) / 5.0, 0.0, 1.0) * std::clamp(p / 120.0, 0.0, 1.0);
	if (glacier <= 0.0) return 0.0;
	const CaseClimat &cc = cases[c];
	// sens de l'écoulement de la glace : vers la case où part l'eau, sinon vers la voisine la plus basse
	int av = cc.aval;
	if (av < 0) {
		double hb = cc.h;
		for (int k = 0; k < 8; k++) {
			int vk = cc.voisins[k];
			if (vk >= 0 && cases[vk].h < hb) {
				hb = cases[vk].h;
				av = vk;
			}
		}
	}
	if (av < 0) return 0.0;
	const CaseClimat &ca = cases[av];
	Vec3d fl = ca.dir - cc.dir;
	fl = fl - cc.dir * fl.dot(cc.dir); // (tangente au centre de la case : les rangs restent droits dans la case)
	double L = fl.length();
	if (L < 1e-12) return 0.0;
	fl = fl * (1.0 / L);
	double pente = std::max((double)cc.h - (double)ca.h, 0.0) / (L * rayon);
	Vec3d q = d * rayon;
	// zones de crevasses : là où la pente change et sur les bords (bruit de ~1 km)
	double zone = bruit(q.x / 900.0 + 3.1, q.y / 900.0 - 1.7, q.z / 900.0 + 0.4, graine ^ 0xC5E7A1ULL);
	// (pente moyenne sur 100 km : 0,1 % pour une calotte plate, plusieurs % pour un glacier de montagne ; toutes les
	// langues de glace ont des champs de crevasses, plus nombreux quand ça descend)
	double force = glacier * std::clamp(pente / 0.01, 0.2, 1.0) * std::clamp(0.3 + 1.6 * zone, 0.0, 1.0);
	if (force <= 0.02) return 0.0;
	// rangs en travers de l'écoulement, tordus (les crevasses s'arquent)
	Vec3d cote = cc.dir.cross(fl);
	Vec3d q0 = q - cc.dir * rayon; // position par rapport au centre de la case (sinon q · fl serait toujours ~0)
	double u = q0.dot(fl) / CREVASSE_ESPACE
			+ 1.1 * bruit(q.x / 160.0, q.y / 160.0, q.z / 160.0, graine ^ 0xC5E7A2ULL)
			+ 0.25 * bruit(q.x / 35.0, q.y / 35.0, q.z / 35.0, graine ^ 0xC5E7A3ULL);
	double k = std::floor(u);
	uint64_t hk = melanger(graine ^ 0xC2E7A5ULL ^ ((uint64_t)(int64_t)k * 0x9E3779B97F4A7C15ULL));
	double decal = (double)(hk & 0xFFFF) / 65536.0;
	double v = q0.dot(cote) / CREVASSE_SEGMENT + decal * 7.0;
	double kv = std::floor(v);
	uint64_t hs = melanger(hk ^ ((uint64_t)(int64_t)kv * 0xC2B2AE3D27D4EB4FULL));
	double tirage = (double)(hs & 0xFFFF) / 65536.0;
	if (tirage > 0.25 + 0.6 * force) return 0.0;
	double largeur = (0.5 + 3.5 * (double)((hs >> 16) & 0xFFFF) / 65536.0) * (0.4 + 0.6 * force);
	double fv = v - kv;
	double bout = std::sin(3.14159265358979 * fv); // les fentes se referment à leurs deux bouts
	double demi = 0.5 * largeur * std::sqrt(std::max(bout, 0.0));
	double dist = std::abs(u - k - 0.5) * CREVASSE_ESPACE;
	double hw = std::max(demi, 0.5 * flou);
	if (dist >= hw || demi <= 0.02) return 0.0;
	double prof = std::min(30.0, 10.0 + 6.0 * largeur) * std::max(bout, 0.0);
	double x = dist / hw;
	// parois presque droites, fond en coin ; vue de loin (flou), un creux moins profond et plus large
	double pe = prof * std::min(demi / hw, 1.0);
	bleu = (float)std::clamp(demi / hw, 0.0, 1.0);
	return pe * (1.0 - std::pow(x, 6.0)) * (1.0 - 0.6 * x);
}
