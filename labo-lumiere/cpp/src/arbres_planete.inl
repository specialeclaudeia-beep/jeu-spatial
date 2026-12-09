// ---------------------------------------------------------------------------------------------
// Étape 6 des planètes (08/12/2026) : les arbres, vraiment posés dans le monde
// ---------------------------------------------------------------------------------------------
// Une grille fixe sur la planète (cases de ESPACE_ARBRES m, sur les faces du cube) : dans chaque case, au plus
// un arbre, placé et taillé au hasard (toujours le même pour la même case). Il pousse si la forêt du lieu
// (climat, pente, clairières : foret()) le permet, pas dans l'eau. Son pied est posé sur le vrai sol (rivières
// comprises). Ainsi le dessin et la physique (chocs contre les troncs) voient les mêmes arbres.
static const double ESPACE_ARBRES = 7.0; // m : une forêt dense a ~200 arbres par hectare

// [x, y, z (m, repère de la planète, par rapport à « autour »), hauteur, rayon du tronc, rayon de la couronne,
// genre (0 conifère, 1 feuillu, 2 tropical), graine (0-1)] × n, les plus proches d'abord.
PackedFloat64Array ArbreLumiere::arbres_autour(const PackedFloat64Array &p_autour, double p_rayon, int p_max) const {
	PackedFloat64Array r;
	if (!climat_actif || !vie || genre_mer != 1) return r;
	Vec3d A(p_autour[0], p_autour[1], p_autour[2]);
	Vec3d d0 = A.normalized();
	double tc = std::sqrt(aire_case);
	double K = std::max(1.0, std::round(tc / ESPACE_ARBRES)); // cases d'arbre par case de climat
	struct Arbre {
		double dist;
		Vec3d pos;
		double h, rt, rc, g, s;
	};
	std::vector<Arbre> trouves;
	const int oct_pied = std::min(28 + decalage, std::max(oct_sous, (int)std::ceil(std::log2(longueur_onde(0) / 2.0))));
	for (int f = 0; f < 6; f++) {
		double den = d0.x * FACE_N[f][0] + d0.y * FACE_N[f][1] + d0.z * FACE_N[f][2];
		if (den < 0.3) continue;
		double x = (d0.x * FACE_U[f][0] + d0.y * FACE_U[f][1] + d0.z * FACE_U[f][2]) / den;
		double y = (d0.x * FACE_V[f][0] + d0.y * FACE_V[f][1] + d0.z * FACE_V[f][2]) / den;
		double gi = (std::atan(x) / QUART_PI + 1.0) * 0.5 * CLIMAT_N - 0.5;
		double gj = (std::atan(y) / QUART_PI + 1.0) * 0.5 * CLIMAT_N - 0.5;
		// taille d'une case d'arbre ici (m) : la grille est un peu étirée selon le lieu de la face
		Vec3d e1 = dir_grille(f, gi + 1.0 / K, gj) - dir_grille(f, gi, gj);
		Vec3d e2 = dir_grille(f, gi, gj + 1.0 / K) - dir_grille(f, gi, gj);
		double l1 = std::max(e1.length() * rayon, 0.5), l2 = std::max(e2.length() * rayon, 0.5);
		int64_t iu0 = (int64_t)std::floor((gi + 0.5) * K), iv0 = (int64_t)std::floor((gj + 0.5) * K);
		int n1 = (int)std::ceil(p_rayon / l1) + 1, n2 = (int)std::ceil(p_rayon / l2) + 1;
		if ((double)n1 * n2 > 4.0e6) continue;
		for (int b = -n2; b <= n2; b++) {
			for (int a = -n1; a <= n1; a++) {
				int64_t iu = iu0 + a, iv = iv0 + b;
				if (iu < 0 || iv < 0 || iu >= (int64_t)(K * CLIMAT_N) || iv >= (int64_t)(K * CLIMAT_N)) continue;
				uint64_t h = melanger(graine ^ 0xA4B4E5ULL ^ ((uint64_t)f << 58) ^ ((uint64_t)iu * 0x9E3779B97F4A7C15ULL));
				h = melanger(h ^ ((uint64_t)iv * 0xC2B2AE3D27D4EB4FULL));
				double ju = (double)(h & 0xFFFF) / 65536.0, jv = (double)((h >> 16) & 0xFFFF) / 65536.0;
				double tirage = (double)((h >> 32) & 0xFFFF) / 65536.0;
				Vec3d d = dir_grille(f, (iu + ju) / K - 0.5, (iv + jv) / K - 0.5);
				Vec3d off = d * rayon - A;
				double dist = (off - d0 * off.dot(d0)).length();
				if (dist > p_rayon) continue;
				int fd;
				int ic = case_de(d, nullptr, nullptr, &fd);
				if (fd != f) continue; // cet endroit appartient à une autre face (on le prend là-bas)
				int genre = 1;
				// avant de calculer le vrai sol (cher) : la forêt à la hauteur moyenne de la case de climat, avec
				// de la marge (le froid ou la chaleur de l'altitude changent la forêt)
				double part = foret(d, cases[ic].h, 1.0, &genre);
				if (tirage >= std::min(1.0, part * 0.95 + 0.25)) continue;
				double hn = hauteur_nue(d, oct_pied);
				EauLieu e = eau_lieu(d, hn, 0.0);
				if (e.eau > e.sol - 0.3 || e.glace > 0 || e.riviere > 0.6) continue;
				// pente : le sol 3 m plus loin, de deux côtés
				Vec3d t1, t2;
				repere_lieu(d, t1, t2);
				double k = 3.0 / rayon;
				double h1 = eau_lieu((d + t1 * k).normalized(), hauteur_nue((d + t1 * k).normalized(), oct_pied), 0.0).sol;
				double h2 = eau_lieu((d + t2 * k).normalized(), hauteur_nue((d + t2 * k).normalized(), oct_pied), 0.0).sol;
				double g1 = (h1 - e.sol) / 3.0, g2 = (h2 - e.sol) / 3.0;
				double cos_p = 1.0 / std::sqrt(1.0 + g1 * g1 + g2 * g2);
				double part2 = foret(d, e.sol, cos_p, &genre);
				if (tirage >= part2 * 0.95) continue;
				double s = (double)((h >> 48) & 0xFFFF) / 65536.0;
				double H, rt, rc;
				if (genre == 0) { H = 18.0 + 17.0 * s; rc = 0.2 * H; rt = 0.012 * H + 0.08; }
				else if (genre == 2) { H = 24.0 + 20.0 * s; rc = 0.28 * H; rt = 0.012 * H + 0.1; }
				else { H = 14.0 + 16.0 * s; rc = 0.3 * H; rt = 0.011 * H + 0.08; }
				// plus petits à la lisière et en haut des montagnes (moins de forêt = arbres plus bas)
				double vigueur = 0.55 + 0.45 * std::clamp(part2 * 1.5, 0.0, 1.0);
				H *= vigueur;
				rc *= vigueur;
				Arbre ar;
				ar.dist = dist;
				ar.pos = d * (rayon + e.sol) - A;
				ar.h = H;
				ar.rt = rt;
				ar.rc = rc;
				ar.g = genre;
				ar.s = s;
				trouves.push_back(ar);
			}
		}
	}
	std::sort(trouves.begin(), trouves.end(), [](const Arbre &a, const Arbre &b) { return a.dist < b.dist; });
	int n = std::min((int)trouves.size(), std::max(p_max, 0));
	r.resize((int64_t)n * 8);
	double *w = r.ptrw();
	for (int i = 0; i < n; i++) {
		const Arbre &a = trouves[i];
		w[i * 8 + 0] = a.pos.x;
		w[i * 8 + 1] = a.pos.y;
		w[i * 8 + 2] = a.pos.z;
		w[i * 8 + 3] = a.h;
		w[i * 8 + 4] = a.rt;
		w[i * 8 + 5] = a.rc;
		w[i * 8 + 6] = a.g;
		w[i * 8 + 7] = a.s;
	}
	return r;
}
