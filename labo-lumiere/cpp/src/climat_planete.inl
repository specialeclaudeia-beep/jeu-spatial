// ---------------------------------------------------------------------------------------------
// Étape 5 des planètes (08/12/2026) : climat, rivières, ruisseaux, lacs, couleurs du sol
// ---------------------------------------------------------------------------------------------
// (inclus à la fin de arbre_lumiere.cpp : mêmes outils de bruit et de hasard)
//
// Comme dans le plan « Planètes de la galaxie » (Red Blob Games, Cortial 2019, diagramme de Whittaker) :
//  1. Une grille couvre la planète (un cube gonflé en boule, 6 × 80 × 80 cases ; ~100 km sur une Terre).
//  2. Climat de chaque case : température selon la latitude (écart équateur-pôle du vent, vent.gd) et
//     l'altitude (−6,5 °C par km) ; pluie apportée par le vent de surface (alizés, vents d'ouest) : l'air se
//     charge d'eau au-dessus de la mer (plus s'il fait chaud : +6,5 % par degré, loi de Clausius-Clapeyron),
//     la perd en pluie sur la terre, surtout en montant sur une montagne (désert derrière : « ombre de pluie ») ;
//     bande de pluies à l'équateur, déserts vers 30° (l'air redescend), pluies des latitudes moyennes.
//  3. Ce qui ruisselle : pluie moins évaporation réelle (loi de Budyko-Fu, celle des hydrologues).
//  4. L'eau coule de case en case vers la mer (« remplissage par priorité » : un creux se remplit jusqu'à
//     déborder = un lac). Le débit s'additionne vers l'aval.
//  5. La rivière est CREUSÉE dans le sol : un lit (largeur 2,7 √Q, profondeur 0,27 Q^0,39 : lois de Leopold),
//     une plaine, puis une vallée en V qui coupe les collines. La surface de l'eau descend toujours vers la mer.
//     Si le sol est plus bas que la rivière, des berges (levées) la tiennent, comme les vraies rivières qui
//     bâtissent leurs rives.
//  6. Chaque case est recoupée (16 × 16) quand on s'en approche : ruisseaux et étangs, calculés une fois.
//  7. Les couleurs : neige, toundra, forêts, prairies, savanes, déserts, selon la température et la pluie.
// Tout est une fonction de la direction et de la graine : la physique (roues, eau) voit le même sol.

#include <atomic>
#include <chrono>
#include <queue>
#include <thread>

static const double FACE_N[6][3] = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } };
static const double FACE_U[6][3] = { { 0, 0, -1 }, { 0, 0, 1 }, { 1, 0, 0 }, { 1, 0, 0 }, { 1, 0, 0 }, { -1, 0, 0 } };
static const double FACE_V[6][3] = { { 0, 1, 0 }, { 0, 1, 0 }, { 0, 0, -1 }, { 0, 0, 1 }, { 0, 1, 0 }, { 0, 1, 0 } };
static const double QUART_PI = 0.7853981633974483;
static const double SECONDES_AN = 3.15576e7;
static const double Q_MIN_RIVIERE = 0.3;  // m³/s : en dessous, pas de lit creusé par la grande grille
static const double Q_MIN_RUISSEAU = 0.02;

template <class F>
static void en_parallele(int n, F fn) {
	int nt = (int)std::thread::hardware_concurrency();
	nt = std::clamp(nt, 1, 8);
	std::atomic<int> suivant(0);
	auto travail = [&]() {
		int i;
		while ((i = suivant.fetch_add(32)) < n) {
			int fin = std::min(i + 32, n);
			for (int k = i; k < fin; k++) fn(k);
		}
	};
	std::vector<std::thread> fils;
	for (int t = 1; t < nt; t++) fils.emplace_back(travail);
	travail();
	for (std::thread &f : fils) f.join();
}

Vec3d ArbreLumiere::dir_grille(int f, double gi, double gj) {
	double a = std::clamp(((gi + 0.5) / CLIMAT_N) * 2.0 - 1.0, -1.9, 1.9);
	double b = std::clamp(((gj + 0.5) / CLIMAT_N) * 2.0 - 1.0, -1.9, 1.9);
	double ta = std::tan(a * QUART_PI), tb = std::tan(b * QUART_PI);
	return Vec3d(FACE_N[f][0] + FACE_U[f][0] * ta + FACE_V[f][0] * tb,
			FACE_N[f][1] + FACE_U[f][1] * ta + FACE_V[f][1] * tb,
			FACE_N[f][2] + FACE_U[f][2] * ta + FACE_V[f][2] * tb)
			.normalized();
}

int ArbreLumiere::case_de(const Vec3d &d, double *pgi, double *pgj, int *pface) const {
	double ax = std::fabs(d.x), ay = std::fabs(d.y), az = std::fabs(d.z);
	int f;
	if (ax >= ay && ax >= az) f = d.x >= 0 ? 0 : 1;
	else if (ay >= az) f = d.y >= 0 ? 2 : 3;
	else f = d.z >= 0 ? 4 : 5;
	double den = d.x * FACE_N[f][0] + d.y * FACE_N[f][1] + d.z * FACE_N[f][2];
	double x = (d.x * FACE_U[f][0] + d.y * FACE_U[f][1] + d.z * FACE_U[f][2]) / den;
	double y = (d.x * FACE_V[f][0] + d.y * FACE_V[f][1] + d.z * FACE_V[f][2]) / den;
	double gi = (std::atan(x) / QUART_PI + 1.0) * 0.5 * CLIMAT_N - 0.5;
	double gj = (std::atan(y) / QUART_PI + 1.0) * 0.5 * CLIMAT_N - 0.5;
	if (pgi) *pgi = gi;
	if (pgj) *pgj = gj;
	if (pface) *pface = f;
	int i = std::clamp((int)std::lround(gi), 0, CLIMAT_N - 1);
	int j = std::clamp((int)std::lround(gj), 0, CLIMAT_N - 1);
	return f * CLIMAT_N * CLIMAT_N + j * CLIMAT_N + i;
}

double ArbreLumiere::hauteur(const Vec3d &dir, int octaves) const {
	double h = hauteur_nue(dir, octaves);
	if (!climat_actif) {
		return h;
	}
	return eau_lieu(dir, h, 0.0).sol;
}

// Le vent de surface du climat (même loi que vent.gd) : vers l'est, vers le nord (sans unité).
static inline void vent_surface(const Vec3d &d, int ncell, Vec3d &w) {
	double phi = std::asin(std::clamp(d.y, -1.0, 1.0));
	double x = std::fabs(phi) / (1.5707963267948966 / ncell);
	double s = std::sin(3.141592653589793 * x);
	double u = -s, v = -(phi >= 0 ? 1.0 : -1.0) * 0.3 * s;
	Vec3d est = Vec3d(0, 1, 0).cross(d);
	if (est.length() < 1e-6) {
		w = Vec3d(1, 0, 0);
		return;
	}
	est = est.normalized();
	Vec3d nord = d.cross(est);
	w = est * u + nord * v;
}

PackedFloat64Array ArbreLumiere::regler_climat(const PackedFloat64Array &p) {
	auto t_debut = std::chrono::steady_clock::now();
	climat_actif = false;
	cases.clear();
	{
		std::lock_guard<std::mutex> l(verrou_sous);
		sous_reseaux.clear();
	}
	PackedFloat64Array res;
	if (plaques.empty() || p.size() < 5) {
		tout_oublier();
		return res;
	}
	t_moyenne = p[0];
	double delta = std::clamp((double)p[1], 0.01, 0.4);
	int ncell = std::clamp((int)p[2], 1, 40);
	vie = p[3] > 0.5;
	const int N = CLIMAT_N, NC = 6 * N * N;
	cases.resize(NC);
	aire_case = 4.0 * 3.141592653589793 * rayon * rayon / NC;
	double tc = std::sqrt(aire_case);
	auto oct_pour = [&](double l) {
		int n = 0;
		while (n < 30 && longueur_onde(n + 1) >= l) n++;
		return n + 1;
	};
	oct_grossier = 6 + decalage;
	oct_lit = std::max(oct_grossier, oct_pour(2.0 * tc / PAS_LIT));
	oct_sous = std::max(oct_lit, oct_pour(tc / SOUS_N));
	const bool liquide = genre_mer == 1;
	const double ref = genre_mer > 0 ? niveau_mer : 0.0;

	// 1. La grille : centres, sol moyen, voisines.
	for (int f = 0; f < 6; f++)
		for (int j = 0; j < N; j++)
			for (int i = 0; i < N; i++) cases[f * N * N + j * N + i].dir = dir_grille(f, i, j);
	en_parallele(NC, [&](int c) { cases[c].h = (float)hauteur_nue(cases[c].dir, oct_grossier); });
	for (int f = 0; f < 6; f++) {
		for (int j = 0; j < N; j++) {
			for (int i = 0; i < N; i++) {
				int c = f * N * N + j * N + i;
				int k = 0;
				for (int dj = -1; dj <= 1; dj++) {
					for (int di = -1; di <= 1; di++) {
						if (di == 0 && dj == 0) continue;
						int n = case_de(dir_grille(f, i + di, j + dj));
						if (n == c) continue;
						bool deja = false;
						for (int q = 0; q < k; q++) deja = deja || cases[c].voisins[q] == n;
						if (!deja && k < 8) cases[c].voisins[k++] = n;
					}
				}
			}
		}
	}
	// 2. Mer et température (au niveau de la mer : t = T moyenne − A × P2(sin latitude), moyenne nulle).
	double A = delta * t_moyenne / 1.5;
	for (CaseClimat &c : cases) {
		double s2 = c.dir.y * c.dir.y;
		c.t_mer = (float)(t_moyenne - A * (3.0 * s2 - 1.0) * 0.5);
		c.mer = (genre_mer > 0 && c.h < niveau_mer) ? 1 : 0;
	}
	// 3. Pluie : on remonte le vent sur 30 cases, puis on fait voyager l'air dans le sens du vent.
	auto capacite = [](double t) { return std::clamp(std::exp(0.065 * (t - 288.0)), 0.03, 2.5); };
	auto t_case = [&](const CaseClimat &c) { return c.t_mer - 0.0065 * std::max((double)c.h - ref, 0.0); };
	const double pas_ang = 1.5707963267948966 / N;
	en_parallele(NC, [&](int c) {
		CaseClimat &cc = cases[c];
		int chemin[31];
		chemin[0] = c;
		Vec3d pos = cc.dir;
		for (int k = 1; k <= 30; k++) {
			Vec3d w;
			vent_surface(pos, ncell, w);
			double lw = w.length();
			w = lw > 0.05 ? w * (1.0 / lw) : Vec3d(0, 1, 0).cross(pos).normalized() * -1.0;
			pos = (pos - w * pas_ang).normalized();
			chemin[k] = case_de(pos);
		}
		double w = 0.15, w_arrive = 0.15, lift = 0;
		int prec = chemin[30];
		for (int k = 30; k >= 0; k--) {
			const CaseClimat &x = cases[chemin[k]];
			if (k == 0) {
				w_arrive = w;
				lift = std::max(0.0, (double)x.h - cases[prec].h) / 1000.0;
			}
			if (x.mer) {
				w += (1.0 - w) * 0.35 * capacite(x.t_mer) * (genre_mer == 2 ? 0.1 : 1.0);
				w = std::min(w, 1.0);
			} else {
				double l = std::max(0.0, (double)x.h - cases[prec].h) / 1000.0;
				double rain = w * std::clamp(0.06 + 0.6 * std::min(l, 1.2), 0.0, 0.9);
				w -= rain * 0.75; // un quart revient par l'évaporation des plantes et des sols
			}
			prec = chemin[k];
		}
		double phi = std::asin(std::clamp(cc.dir.y, -1.0, 1.0));
		double xb = std::fabs(phi) / (1.5707963267948966 / ncell);
		double bande = 0.25 + 1.25 * std::exp(-(xb / 0.3) * (xb / 0.3));
		if (ncell >= 2) bande += 0.75 * std::exp(-((xb - 1.65) / 0.45) * ((xb - 1.65) / 0.45));
		double t = t_case(cc);
		double pluie = 2000.0 * w_arrive * (bande * capacite(t) + 0.6 * std::min(lift, 1.0));
		cc.pluie = (float)pluie;
		cc.evap = (float)std::clamp(60.0 * (t - 273.15), 0.0, 2600.0);
		double ec = 0;
		if (pluie > 1e-3) {
			double ph = cc.evap / pluie;
			double e_sur_p = 1.0 + ph - std::pow(1.0 + std::pow(ph, 2.6), 1.0 / 2.6);
			ec = pluie * std::clamp(1.0 - e_sur_p, 0.0, 1.0);
		}
		cc.gele = t < 268.0 ? 1 : 0;
		if (!liquide) ec = 0; // mer gelée : pas de rivières (tout est glace)
		cc.ecoul = (float)ec;
		cc.q_propre = (float)(ec / 1000.0 / SECONDES_AN * aire_case);
	});
	// 4. Remplissage par priorité : depuis la mer, chaque case est atteinte par la plus basse ; un creux est
	// rempli jusqu'à son point de débordement (+ 30 cm par case pour que l'eau coule toujours).
	std::vector<int> ordre;
	ordre.reserve(NC);
	{
		std::priority_queue<std::pair<float, int>, std::vector<std::pair<float, int>>, std::greater<std::pair<float, int>>> file_p;
		std::vector<char> fait(NC, 0);
		int plus_bas = 0;
		for (int c = 0; c < NC; c++) {
			if (cases[c].mer) {
				cases[c].f = (float)niveau_mer;
				file_p.push({ cases[c].f, c });
				fait[c] = 1;
			}
			if (cases[c].h < cases[plus_bas].h) plus_bas = c;
		}
		if (file_p.empty()) {
			cases[plus_bas].f = cases[plus_bas].h;
			file_p.push({ cases[plus_bas].f, plus_bas });
			fait[plus_bas] = 1;
		}
		while (!file_p.empty()) {
			auto [fc, c] = file_p.top();
			file_p.pop();
			ordre.push_back(c);
			for (int n : cases[c].voisins) {
				if (n < 0 || fait[n]) continue;
				fait[n] = 1;
				cases[n].f = std::max(cases[n].h, fc + 0.3f);
				cases[n].aval = c;
				file_p.push({ cases[n].f, n });
			}
		}
	}
	// 5. Débits : des plus hautes vers la mer.
	for (int k = (int)ordre.size() - 1; k >= 0; k--) {
		CaseClimat &c = cases[ordre[k]];
		if (c.mer || c.aval < 0) continue;
		CaseClimat &a = cases[c.aval];
		a.suivant_amont = a.suivant_amont; // (liste chaînée ci-dessous)
		if (!a.mer) a.q_entree += c.q_entree + c.q_propre;
		c.suivant_amont = a.premier_amont;
		a.premier_amont = ordre[k];
	}
	// 6. Lacs : chaque creux (cases reliées sous leur niveau de débordement) reçoit l'eau de son bassin. S'il en
	// reçoit plus qu'il n'en perd par évaporation, il se remplit jusqu'à déborder ; sinon il ne monte que jusqu'au
	// niveau où sa surface évapore tout ce qui arrive (comme la mer Caspienne ou la mer Morte), entouré de sel.
	int nb_lacs = 0;
	if (liquide) {
		std::vector<int> comp(NC, -1);
		int nc_comp = 0;
		auto creux = [&](int c) { return !cases[c].mer && cases[c].f - cases[c].h > 2.0f; };
		for (int c0 = 0; c0 < NC; c0++) {
			if (comp[c0] >= 0 || !creux(c0)) continue;
			std::vector<int> membres{ c0 };
			comp[c0] = nc_comp;
			for (size_t k = 0; k < membres.size(); k++) {
				for (int n : cases[membres[k]].voisins) {
					if (n >= 0 && comp[n] < 0 && creux(n)) {
						comp[n] = nc_comp;
						membres.push_back(n);
					}
				}
			}
			double q_sortie = 0, f_min = 1e30;
			for (int c : membres) {
				const CaseClimat &x = cases[c];
				f_min = std::min(f_min, (double)x.f);
				if (x.aval < 0 || comp[x.aval] != nc_comp) q_sortie = std::max(q_sortie, (double)x.q_entree + x.q_propre);
			}
			std::sort(membres.begin(), membres.end(), [&](int a, int b) { return cases[a].h < cases[b].h; });
			double cumul = 0, niveau = -1.0e30;
			size_t pris = 0;
			for (; pris < membres.size(); pris++) {
				const CaseClimat &x = cases[membres[pris]];
				double perte = std::max((double)x.evap - x.pluie, 0.0) / 1000.0 / SECONDES_AN * aire_case;
				if (cumul + perte > q_sortie) break;
				cumul += perte;
			}
			if (pris == membres.size()) niveau = f_min;
			else if (pris > 0) niveau = cases[membres[pris]].h;
			for (int c : membres) {
				CaseClimat &x = cases[c];
				if (x.h < niveau) {
					x.lac = (float)niveau;
					nb_lacs++;
				} else if ((niveau > -1.0e29 && x.h < niveau + 60.0) || (pris == 0 && x.h < cases[membres[0]].h + 40.0f)) {
					x.sel = 1;
				}
			}
			nc_comp++;
		}
	}
	// 7. Le lit des rivières : 17 points le long de chaque tronçon ; la surface de l'eau reste sous le sol de ces
	// points et descend toujours (elle ne remonte jamais vers l'aval).
	std::vector<int> avec_lit;
	for (int c = 0; c < NC; c++) {
		if (!cases[c].mer && cases[c].aval >= 0) avec_lit.push_back(c);
	}
	en_parallele((int)avec_lit.size(), [&](int k) {
		CaseClimat &c = cases[avec_lit[k]];
		const Vec3d &a = c.dir, &b = cases[c.aval].dir;
		for (int s = 0; s <= PAS_LIT; s++) {
			double t = (double)s / PAS_LIT;
			c.lit[s] = (float)hauteur_nue((a * (1.0 - t) + b * t).normalized(), oct_lit);
		}
	});
	std::vector<float> debut(NC, 1.0e30f);
	for (int k = (int)ordre.size() - 1; k >= 0; k--) {
		CaseClimat &c = cases[ordre[k]];
		if (c.mer || c.aval < 0) continue;
		float w = std::min(c.lit[0] - 0.3f, debut[ordre[k]]);
		c.lit[0] = w;
		for (int s = 1; s <= PAS_LIT; s++) {
			w = std::min(w, c.lit[s] - 0.3f);
			c.lit[s] = w;
		}
		float &d = debut[c.aval];
		d = std::min(d, w);
	}
	for (int c : avec_lit) {
		CaseClimat &cc = cases[c];
		const CaseClimat &a = cases[cc.aval];
		cc.lit[PAS_LIT] = a.mer ? (float)niveau_mer : a.lit[0];
		if (a.mer && liquide) {
			// la rivière arrive à la mer : sa surface ne descend pas sous celle de la mer
			for (int s = 0; s <= PAS_LIT; s++) cc.lit[s] = std::max(cc.lit[s], (float)niveau_mer);
		} else if (!a.mer && a.aval < 0) {
			cc.lit[PAS_LIT] = std::min(cc.lit[PAS_LIT], cc.lit[PAS_LIT - 1]);
		}
		if (liquide) {
			for (int s = 0; s <= PAS_LIT; s++) cc.lit[s] = std::max(cc.lit[s], (float)niveau_mer);
		}
	}
	// Pente : une rivière ne tombe pas de plus de quelques % (moins pour les grosses) ; là où le terrain la
	// ferait tomber plus vite, elle a creusé une gorge. Des confluents vers les sources (l'aval est déjà fixé).
	for (int c : ordre) {
		CaseClimat &cc = cases[c];
		if (cc.mer || cc.aval < 0) continue;
		const CaseClimat &a = cases[cc.aval];
		cc.lit[PAS_LIT] = a.mer ? cc.lit[PAS_LIT] : a.lit[0];
		double q = cc.q_entree + cc.q_propre;
		double smax = std::clamp(0.1 / std::sqrt(1.0 + q / 10.0), 0.003, 0.1);
		double ds = (cc.dir - a.dir).length() * rayon / PAS_LIT;
		for (int s = PAS_LIT - 1; s >= 0; s--) {
			cc.lit[s] = std::min(cc.lit[s], (float)(cc.lit[s + 1] + smax * ds));
		}
	}
	climat_actif = true;
	// Résumé : [cases de rivière (débit > 100 m³/s), cases de lac, part de forêt, de désert, de glace (des terres),
	// plus gros débit (m³/s), durée du calcul (ms)]
	int n_riv = 0, n_terre = 0;
	double s_foret = 0, s_desert = 0, s_glace = 0, q_max = 0;
	for (const CaseClimat &c : cases) {
		if (c.mer) continue;
		n_terre++;
		double q = c.q_entree + c.q_propre;
		if (q > 100.0) n_riv++;
		q_max = std::max(q_max, q);
		int g;
		s_foret += foret(c.dir, c.h, 1.0, &g);
		double t = t_case(c);
		if (c.pluie < 250.0 && t > 273.15) s_desert += 1;
		if (t < 263.0) s_glace += 1;
	}
	double nt = std::max(n_terre, 1);
	tout_oublier();
	double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t_debut).count();
	res.push_back(n_riv);
	res.push_back(nb_lacs);
	res.push_back(s_foret / nt);
	res.push_back(s_desert / nt);
	res.push_back(s_glace / nt);
	res.push_back(q_max);
	res.push_back(ms);
	return res;
}

// Les ruisseaux et étangs d'une case : sa grille de 16 × 16 sous-cases, remplie et parcourue comme la grande.
// L'eau va vers la rivière de la case (ou la mer, ou le lac). Calculé une fois, gardé en mémoire.
std::shared_ptr<const SousReseau> ArbreLumiere::sous_reseau(int c) const {
	{
		std::lock_guard<std::mutex> l(verrou_sous);
		auto it = sous_reseaux.find(c);
		if (it != sous_reseaux.end()) return it->second;
	}
	const int N = CLIMAT_N, S = SOUS_N, NS = S * S;
	auto sr = std::make_shared<SousReseau>();
	const CaseClimat &cc = cases[c];
	int f = c / (N * N), j = (c % (N * N)) / N, i = c % N;
	double tc = std::sqrt(aire_case), ts = tc / S;
	for (int b = 0; b < S; b++) {
		for (int a = 0; a < S; a++) {
			int k = b * S + a;
			sr->dir[k] = dir_grille(f, i - 0.5 + (a + 0.5) / S, j - 0.5 + (b + 0.5) / S);
			sr->h[k] = (float)hauteur_nue(sr->dir[k], oct_sous);
			sr->q_entree[k] = 0;
			sr->lac[k] = -1.0e30f;
			sr->aval[k] = -1;
		}
	}
	sr->q0 = (float)(cc.ecoul / 1000.0 / SECONDES_AN * aire_case / NS);
	// Départs : les sous-cases que traverse la rivière de la case (ou qui sont sous la mer, ou sous le lac).
	std::priority_queue<std::pair<float, int>, std::vector<std::pair<float, int>>, std::greater<std::pair<float, int>>> file_p;
	std::vector<char> fait(NS, 0);
	auto troncon = [&](int s, int k, float &surf) {
		const CaseClimat &x = cases[s];
		Vec3d P = sr->dir[k] * rayon, A = x.dir * rayon, B = cases[x.aval].dir * rayon;
		const Vec3d &d = sr->dir[k];
		Vec3d a = A - P, bb = B - P;
		a = a - d * a.dot(d);
		bb = bb - d * bb.dot(d);
		Vec3d ab = bb - a;
		double l2 = ab.dot(ab);
		double t = l2 > 0 ? std::clamp(-a.dot(ab) / l2, 0.0, 1.0) : 0.0;
		double dist = (a + ab * t).length();
		double u = t * PAS_LIT;
		int q = std::min((int)u, PAS_LIT - 1);
		surf = x.lit[q] + (x.lit[q + 1] - x.lit[q]) * (float)(u - q);
		return dist;
	};
	for (int k = 0; k < NS; k++) {
		float meilleur = 1.0e30f;
		if (!cc.mer && cc.aval >= 0) {
			float s;
			if (troncon(c, k, s) < 0.75 * ts) meilleur = std::min(meilleur, s);
		}
		for (int s = cc.premier_amont; s >= 0; s = cases[s].suivant_amont) {
			float sv;
			if (cases[s].q_entree + cases[s].q_propre >= Q_MIN_RIVIERE && troncon(s, k, sv) < 0.75 * ts) {
				meilleur = std::min(meilleur, sv);
			}
		}
		if (genre_mer > 0 && sr->h[k] < niveau_mer) meilleur = std::min(meilleur, (float)niveau_mer);
		if (cc.lac > -1.0e29f && sr->h[k] < cc.lac) meilleur = std::min(meilleur, cc.lac);
		if (meilleur < 1.0e29f) {
			sr->f[k] = meilleur;
			fait[k] = 1;
			file_p.push({ meilleur, k });
		}
	}
	if (file_p.empty()) {
		int bas = 0;
		for (int k = 1; k < NS; k++)
			if (sr->h[k] < sr->h[bas]) bas = k;
		sr->f[bas] = sr->h[bas];
		fait[bas] = 1;
		file_p.push({ sr->f[bas], bas });
	}
	std::vector<int> ordre;
	ordre.reserve(NS);
	while (!file_p.empty()) {
		auto [fk, k] = file_p.top();
		file_p.pop();
		ordre.push_back(k);
		int a = k % S, b = k / S;
		for (int db = -1; db <= 1; db++) {
			for (int da = -1; da <= 1; da++) {
				int a2 = a + da, b2 = b + db;
				if ((da == 0 && db == 0) || a2 < 0 || b2 < 0 || a2 >= S || b2 >= S) continue;
				int n = b2 * S + a2;
				if (fait[n]) continue;
				fait[n] = 1;
				sr->f[n] = std::max(sr->h[n], fk + 0.05f);
				sr->aval[n] = (int16_t)k;
				file_p.push({ sr->f[n], n });
			}
		}
	}
	for (int q = (int)ordre.size() - 1; q >= 0; q--) {
		int k = ordre[q];
		if (sr->aval[k] >= 0) sr->q_entree[sr->aval[k]] += sr->q_entree[k] + sr->q0;
	}
	// Étangs : un petit creux, dans un pays assez humide.
	if (genre_mer == 1 && cc.pluie > 0.7 * cc.evap && !cc.gele) {
		for (int k = 0; k < NS; k++) {
			if (sr->aval[k] >= 0 && sr->f[k] - sr->h[k] > 2.0f) sr->lac[k] = sr->f[k];
		}
	}
	std::lock_guard<std::mutex> l(verrou_sous);
	if (sous_reseaux.size() > 3000) sous_reseaux.clear();
	auto it = sous_reseaux.find(c);
	if (it != sous_reseaux.end()) return it->second;
	sous_reseaux[c] = sr;
	return sr;
}

// Un tronçon de cours d'eau : projection du point (déjà tordu) dans le plan du sol. Rend la distance au
// tronçon (sinueux : méandres) et t (0 au départ, 1 à l'arrivée).
static inline double distance_troncon(const Vec3d &d, const Vec3d &P, const Vec3d &A, const Vec3d &B, double w,
		uint64_t g, double &t) {
	Vec3d a = A - P, b = B - P;
	a = a - d * a.dot(d);
	b = b - d * b.dot(d);
	Vec3d ab = b - a;
	double l2 = ab.dot(ab);
	if (l2 <= 0) {
		t = 0;
		return a.length();
	}
	double l = std::sqrt(l2);
	double tl = -a.dot(ab) / l2;
	t = std::clamp(tl, 0.0, 1.0);
	if (tl <= 0.0 || tl >= 1.0) {
		return (a + ab * t).length();
	}
	// méandres : la ligne du milieu ondule (amplitude ~4 largeurs, longueur d'onde ~30 largeurs), sans bouger
	// aux deux bouts (les confluents restent attachés)
	double lat = ab.cross(a * -1.0).dot(d) / l;
	double lambda = std::max(30.0 * w, 120.0);
	double amp = std::min(4.0 * w, 0.08 * l) * std::sin(3.141592653589793 * tl);
	double decal = amp * 2.0 * bruit(tl * l / lambda, 0.37, 0.71, g);
	return std::fabs(lat - decal);
}

// Le point tordu par un bruit doux (amplitude amp, taille l) : les cours d'eau font de grands détours.
static inline Vec3d tordre(const Vec3d &d, const Vec3d &P, double l, double amp, uint64_t g) {
	double x = P.x / l, y = P.y / l, z = P.z / l;
	Vec3d w(bruit(x + 3.1, y - 1.7, z + 0.3, g), bruit(x - 5.2, y + 2.9, z - 4.4, g + 1),
			bruit(x + 0.7, y + 6.1, z - 2.2, g + 2));
	w = w - d * w.dot(d);
	return P + w * amp;
}

EauLieu ArbreLumiere::eau_lieu(const Vec3d &d, double h_nat, double flou) const {
	EauLieu e;
	e.sol = h_nat;
	if (!climat_actif) return e;
	const int N = CLIMAT_N, S = SOUS_N;
	double gi, gj;
	int f;
	int c = case_de(d, &gi, &gj, &f);
	const CaseClimat &cc = cases[c];
	const double tc = std::sqrt(aire_case), ts = tc / S;
	const Vec3d P = d * rayon;
	double creuse = 1.0e30, berge = -1.0e30, lit = 1.0e30, eau_lit = -1.0e30;
	float debit_lit = 0;
	bool dans_lit = false;
	// Sous le niveau de la mer : c'est le fond de la mer, les rivières n'y changent rien.
	if (genre_mer > 0 && h_nat < niveau_mer) return e;

	auto profil = [&](double dist, double q, double surf, double hw_max) {
		double w = 2.7 * std::sqrt(q);
		double hw = std::min(0.5 * w, hw_max);
		double prof = std::min(0.27 * std::pow(q, 0.39), 40.0);
		double hwe = std::max(hw, flou);
		double pe = prof * hw / hwe;
		double plaine = hwe * 4.0;
		if (dist > hwe + plaine + 0.25 * tc) return;
		e.riviere = std::max(e.riviere, (float)std::clamp(1.0 - dist / (hwe * 6.0 + 30.0), 0.0, 1.0));
		if (dist < hwe) {
			double cible = surf - pe * (1.0 - (dist / hwe) * (dist / hwe));
			if (cible < lit) {
				// deux lits qui se touchent (confluent) : on garde le plus bas, et SON eau
				lit = cible;
				eau_lit = flou < hw ? surf : -1.0e30;
				debit_lit = (float)q;
			}
			dans_lit = true;
			return;
		}
		double x = dist - hwe;
		double b = surf + 0.5 + (x < plaine ? 0.5 * x / plaine : 0.5 + (x - plaine) * 0.35);
		creuse = std::min(creuse, b);
		berge = std::max(berge, surf + 0.5 - x * 0.35);
	};

	// 1. Les rivières de la grande grille (tronçons qui partent de cette case ou de ses voisines, ou y arrivent).
	if (genre_mer == 1) {
		Vec3d Pw = tordre(d, P, 1.2 * tc, 0.1 * tc, graine ^ 0x7121E5ULL);
		int vus[96];
		int nv = 0;
		auto ajouter = [&](int s) {
			for (int q = 0; q < nv; q++)
				if (vus[q] == s) return;
			if (nv < 96) vus[nv++] = s;
		};
		int autour[9] = { c, cc.voisins[0], cc.voisins[1], cc.voisins[2], cc.voisins[3], cc.voisins[4], cc.voisins[5],
			cc.voisins[6], cc.voisins[7] };
		for (int x : autour) {
			if (x < 0) continue;
			if (!cases[x].mer && cases[x].aval >= 0) ajouter(x);
			for (int s = cases[x].premier_amont; s >= 0; s = cases[s].suivant_amont) ajouter(s);
		}
		for (int q = 0; q < nv; q++) {
			const CaseClimat &x = cases[vus[q]];
			if (x.q_entree + x.q_propre < Q_MIN_RIVIERE) continue;
			double t;
			double w0 = 2.7 * std::sqrt((double)x.q_entree + 0.5 * x.q_propre);
			double dist = distance_troncon(d, Pw, x.dir * rayon, cases[x.aval].dir * rayon, w0,
					graine ^ ((uint64_t)vus[q] * 0x9E37ULL), t);
			if (dist > 0.12 * tc + 0.3 * tc) continue;
			double qq = x.q_entree + t * x.q_propre;
			if (qq < Q_MIN_RIVIERE) continue;
			double u = t * PAS_LIT;
			int k = std::min((int)u, PAS_LIT - 1);
			double surf = x.lit[k] + (x.lit[k + 1] - x.lit[k]) * (u - k);
			profil(dist, qq, surf, 0.12 * tc);
		}
	}
	// 2. Les ruisseaux de la case (seulement de près : ils font quelques mètres de large).
	if (genre_mer == 1 && !cc.mer && cc.ecoul > 0 && flou < 0.25 * ts) {
		std::shared_ptr<const SousReseau> sr = sous_reseau(c);
		int ci = c % N, cj = (c % (N * N)) / N;
		int a0 = std::clamp((int)std::floor((gi - (ci - 0.5)) * S), 0, S - 1);
		int b0 = std::clamp((int)std::floor((gj - (cj - 0.5)) * S), 0, S - 1);
		Vec3d Pw = tordre(d, P, 1.2 * ts, 0.1 * ts, graine ^ 0x5E15ULL);
		for (int db = -2; db <= 2; db++) {
			for (int da = -2; da <= 2; da++) {
				int a = a0 + da, b = b0 + db;
				if (a < 0 || b < 0 || a >= S || b >= S) continue;
				int k = b * S + a;
				int av = sr->aval[k];
				if (av < 0) continue;
				double qk = sr->q_entree[k];
				if (qk + sr->q0 < Q_MIN_RUISSEAU) continue;
				double t;
				double dist = distance_troncon(d, Pw, sr->dir[k] * rayon, sr->dir[av] * rayon, 2.7 * std::sqrt(qk + 0.5 * sr->q0),
						graine ^ ((uint64_t)(c * 512 + k) * 0x51ULL), t);
				if (dist > 0.6 * ts) continue;
				double qq = qk + t * sr->q0;
				if (qq < Q_MIN_RUISSEAU) continue;
				double surf = sr->f[k] + (sr->f[av] - sr->f[k]) * t;
				profil(dist, qq, surf, 0.15 * ts);
			}
		}
		int k0 = b0 * S + a0;
		if (sr->lac[k0] > -1.0e29f && flou < ts) {
			double hc = std::min(dans_lit ? lit : h_nat, creuse);
			if (hc < sr->lac[k0]) e.eau = std::max(e.eau, (double)sr->lac[k0]);
		}
	}
	// 3. Le sol creusé (lit, plaine, vallée) ou relevé (berges).
	double h = h_nat;
	if (dans_lit) {
		h = lit;
		if (eau_lit > -1.0e29) {
			e.eau = std::max(e.eau, eau_lit);
			e.debit = debit_lit;
		}
	} else {
		h = std::min(h, creuse);
		if (berge > h) h = berge;
	}
	// 4. Les lacs de la grande grille : niveau mélangé entre les 4 cases les plus proches (surface plate et douce).
	if (genre_mer == 1) {
		int i0 = (int)std::floor(gi), j0 = (int)std::floor(gj);
		double fx = gi - i0, fy = gj - j0;
		double p_lac = 0, niv = 0, p_sel = 0;
		for (int q = 0; q < 4; q++) {
			int ii = std::clamp(i0 + (q & 1), 0, N - 1), jj = std::clamp(j0 + (q >> 1), 0, N - 1);
			double w = ((q & 1) ? fx : 1.0 - fx) * ((q >> 1) ? fy : 1.0 - fy);
			const CaseClimat &x = cases[f * N * N + jj * N + ii];
			if (x.lac > -1.0e29f) {
				p_lac += w;
				niv += w * x.lac;
			}
			p_sel += w * x.sel;
		}
		e.sel = (float)std::clamp((p_sel - 0.3) / 0.3, 0.0, 1.0);
		if (p_lac > 0.0) {
			double L = niv / p_lac;
			if (p_lac >= 0.5) {
				if (h < L) e.eau = std::max(e.eau, L);
			} else if (p_lac > 0.25 && h < L + 0.5) {
				// le bord du bassin : un seuil naturel retient le lac
				h = h + (L + 0.5 - h) * std::clamp((p_lac - 0.25) / 0.15, 0.0, 1.0);
			}
		}
	}
	e.sol = h;
	// 5. Eau gelée : on marche dessus.
	if (cc.gele && e.eau > e.sol) {
		e.sol = e.eau;
		e.eau = -1.0e30;
		e.glace = 1;
	}
	// 6. Étape 7 : les crevasses des glaciers (sur la terre ferme, hors de l'eau)
	if (e.eau < e.sol && e.glace == 0) {
		float bleu = 0;
		double cr = crevasse(d, c, e.sol, flou, bleu);
		if (cr > 0.0) {
			e.sol -= cr;
			e.crevasse = bleu;
		}
	}
	return e;
}

void ArbreLumiere::climat_lieu(const Vec3d &d, double h, double &t, double &pluie, double &evap) const {
	const int N = CLIMAT_N;
	double gi, gj;
	int f;
	case_de(d, &gi, &gj, &f);
	int i0 = (int)std::floor(gi), j0 = (int)std::floor(gj);
	double fx = gi - i0, fy = gj - j0;
	double tm = 0, p = 0;
	for (int q = 0; q < 4; q++) {
		int ii = std::clamp(i0 + (q & 1), 0, N - 1), jj = std::clamp(j0 + (q >> 1), 0, N - 1);
		double w = ((q & 1) ? fx : 1.0 - fx) * ((q >> 1) ? fy : 1.0 - fy);
		const CaseClimat &x = cases[f * N * N + jj * N + ii];
		tm += w * x.t_mer;
		p += w * x.pluie;
	}
	double ref = genre_mer > 0 ? niveau_mer : 0.0;
	t = tm - 0.0065 * std::max(h - ref, 0.0);
	pluie = p;
	evap = std::clamp(60.0 * (t - 273.15), 0.0, 2600.0);
}

double ArbreLumiere::foret(const Vec3d &d, double h, double cos_pente, int *genre) const {
	if (genre) *genre = 1;
	if (!climat_actif || !vie || genre_mer != 1) return 0.0;
	double t, p, ev;
	climat_lieu(d, h, t, p, ev);
	double tc = t - 273.15;
	if (genre) *genre = tc < 4.0 ? 0 : ((tc > 20.0 && p > 1500.0) ? 2 : 1);
	// Whittaker : il faut plus de pluie pour une forêt quand il fait chaud (l'eau s'évapore plus vite)
	double seuil = 350.0 + 22.0 * std::max(tc, 0.0);
	double part = std::clamp((p - seuil) / 300.0, 0.0, 1.0) * std::clamp((tc + 7.0) / 5.0, 0.0, 1.0);
	part *= std::clamp((cos_pente - 0.7) / 0.12, 0.0, 1.0);
	if (part <= 0.0) return 0.0;
	// clairières et lisières (bruit de ~2 km)
	Vec3d q = d * (rayon / 2500.0);
	double n = bruit(q.x + 1.3, q.y - 7.1, q.z + 2.2, graine ^ 0xF0EE57ULL) + 0.5 * bruit(q.x * 3.1, q.y * 3.1, q.z * 3.1, graine ^ 0xF0EE58ULL);
	return std::clamp(part * 1.4 + 0.7 * n - 0.2, 0.0, 1.0);
}

void ArbreLumiere::couleur_climat(const Vec3d &d, double h, double cos_pente, const EauLieu &e, float albedo[3]) const {
	if (!climat_actif) return;
	double t, p, ev;
	climat_lieu(d, h, t, p, ev);
	double tc = t - 273.15;
	double lum = (albedo[0] + albedo[1] + albedo[2]) / 3.0;
	double var = std::clamp(lum / 0.12, 0.55, 1.6); // garder les taches et les cailloux du sol
	double c[3] = { albedo[0], albedo[1], albedo[2] };
	auto vers = [&](const double col[3], double k, double v) {
		k = std::clamp(k, 0.0, 1.0);
		for (int i = 0; i < 3; i++) c[i] += (col[i] * v - c[i]) * k;
	};
	// déserts : sable là où il fait sec et chaud, sur le plat
	Vec3d q = d * (rayon / 4000.0);
	double tache = bruit(q.x - 2.4, q.y + 5.5, q.z + 1.9, graine ^ 0x5AB1EULL);
	double sable = std::clamp((300.0 - p) / 200.0, 0.0, 1.0) * std::clamp((tc - 2.0) / 6.0, 0.0, 1.0)
			* std::clamp((cos_pente - 0.85) / 0.08, 0.0, 1.0) * std::clamp(0.7 + 1.5 * tache, 0.0, 1.0);
	const double SABLE[3] = { 0.36, 0.28, 0.17 };
	vers(SABLE, sable, var);
	if (vie && genre_mer == 1) {
		double humide = std::clamp((p / std::max(ev, 50.0) - 0.3) / 0.7, 0.0, 1.0);
		const double HERBE_VERTE[3] = { 0.05, 0.09, 0.03 }, HERBE_SECHE[3] = { 0.17, 0.15, 0.08 },
				TOUNDRA[3] = { 0.09, 0.085, 0.06 };
		double herbe[3], arbres[3];
		for (int i = 0; i < 3; i++) herbe[i] = HERBE_SECHE[i] + (HERBE_VERTE[i] - HERBE_SECHE[i]) * humide;
		double kt = std::clamp(-tc / 4.0, 0.0, 1.0);
		for (int i = 0; i < 3; i++) herbe[i] += (TOUNDRA[i] - herbe[i]) * kt;
		int genre = 1;
		double fo = foret(d, h, cos_pente, &genre);
		const double CONIFERES[3] = { 0.022, 0.04, 0.024 }, FEUILLUS[3] = { 0.035, 0.065, 0.025 },
				TROPICAUX[3] = { 0.028, 0.058, 0.02 };
		const double *ar = genre == 0 ? CONIFERES : (genre == 2 ? TROPICAUX : FEUILLUS);
		for (int i = 0; i < 3; i++) arbres[i] = ar[i];
		double couvert = std::clamp((p - 120.0) / 350.0, 0.0, 1.0) * std::clamp((tc + 6.0) / 8.0, 0.0, 1.0);
		couvert = std::max(couvert, e.riviere * std::clamp((tc + 3.0) / 6.0, 0.0, 1.0)); // berges vertes
		couvert *= std::clamp((cos_pente - 0.6) / 0.15, 0.0, 1.0); // falaises nues
		vers(herbe, couvert, std::sqrt(var));
		vers(arbres, fo, std::sqrt(var));
	}
	const double SEL[3] = { 0.62, 0.6, 0.56 };
	vers(SEL, e.sel, 1.0);
	// neige : là où il fait froid toute l'année, pas sur les pentes trop raides
	double neige = std::clamp((-tc - 1.0) / 5.0, 0.0, 1.0) * std::clamp(p / 150.0, 0.2, 1.0)
			* std::clamp((cos_pente - 0.55) / 0.2, 0.0, 1.0);
	const double NEIGE[3] = { 0.78, 0.8, 0.85 }, GLACE[3] = { 0.55, 0.64, 0.72 };
	vers(NEIGE, neige, 1.0);
	if (e.glace > 0) vers(GLACE, 1.0, 1.0);
	// parois des crevasses : glace bleue (la neige tassée a perdu son air, elle absorbe le rouge)
	const double BLEU[3] = { 0.12, 0.32, 0.48 };
	vers(BLEU, e.crevasse, 1.0);
	for (int i = 0; i < 3; i++) albedo[i] = (float)std::clamp(c[i], 0.0, 0.9);
}

double ArbreLumiere::niveau_eau(const PackedFloat64Array &p) const {
	Vec3d d = Vec3d(p[0], p[1], p[2]).normalized();
	double niv = genre_mer == 1 ? niveau_mer : -1.0e30;
	if (climat_actif) {
		EauLieu e = eau_lieu(d, hauteur_nue(d, 28 + decalage), 0.0);
		niv = std::max(niv, e.eau);
	}
	return niv;
}

PackedFloat64Array ArbreLumiere::lieu_climat(const PackedFloat64Array &p) const {
	PackedFloat64Array r;
	if (!climat_actif) return r;
	Vec3d d = Vec3d(p[0], p[1], p[2]).normalized();
	double hn = hauteur_nue(d, 28 + decalage);
	EauLieu e = eau_lieu(d, hn, 0.0);
	double t, pl, ev;
	climat_lieu(d, e.sol, t, pl, ev);
	int g = 1;
	double fo = (e.eau > e.sol) ? 0.0 : foret(d, e.sol, 1.0, &g);
	r.push_back(t);
	r.push_back(pl);
	r.push_back(e.sol);
	r.push_back(e.eau);
	r.push_back(e.debit);
	r.push_back(e.glace);
	r.push_back(e.sel);
	r.push_back(fo);
	r.push_back(e.riviere);
	r.push_back(hn);
	r.push_back(e.crevasse);
	return r;
}

PackedFloat64Array ArbreLumiere::points_rivieres(double q_min, int n_max) const {
	PackedFloat64Array r;
	if (!climat_actif || genre_mer != 1) return r;
	std::vector<std::pair<double, int>> l;
	for (int c = 0; c < (int)cases.size(); c++) {
		const CaseClimat &x = cases[c];
		if (x.mer || x.aval < 0 || cases[x.aval].mer || x.lac > -1.0e29f || cases[x.aval].lac > -1.0e29f) continue;
		double q = x.q_entree + 0.5 * x.q_propre;
		if (q >= q_min) l.push_back({ q, c });
	}
	std::sort(l.begin(), l.end(), [](auto &a, auto &b) { return a.first > b.first; });
	double tc = std::sqrt(aire_case);
	int n = 0;
	for (auto &[q, c] : l) {
		if (n >= n_max) break;
		const CaseClimat &x = cases[c];
		// On cherche le vrai lit (tordu, sinueux) sur une ligne en travers, au milieu du tronçon.
		Vec3d m = (x.dir + cases[x.aval].dir).normalized();
		Vec3d along = (cases[x.aval].dir - x.dir);
		along = (along - m * along.dot(m)).normalized();
		Vec3d travers = m.cross(along).normalized();
		double w = 2.7 * std::sqrt(q);
		double pas = std::max(0.25 * w, 0.5);
		double meilleur = -1;
		Vec3d trouve;
		double niv = 0, sol = 0;
		for (double s = -0.3 * tc; s <= 0.3 * tc; s += pas) {
			Vec3d d = (m + travers * (s / rayon)).normalized();
			EauLieu e = eau_lieu(d, hauteur_nue(d, 28 + decalage), 0.0);
			double prof = e.eau - e.sol;
			if (prof > meilleur && e.debit > 0.5 * q && prof < 3.0 * 0.27 * std::pow(q, 0.39) + 1.0) {
				meilleur = prof;
				trouve = d;
				niv = e.eau;
				sol = e.sol;
			}
		}
		if (meilleur <= 0) continue;
		r.push_back(trouve.x);
		r.push_back(trouve.y);
		r.push_back(trouve.z);
		r.push_back(q);
		r.push_back(niv);
		r.push_back(sol);
		n++;
	}
	return r;
}

PackedFloat64Array ArbreLumiere::points_lacs(int n_max) const {
	PackedFloat64Array r;
	if (!climat_actif) return r;
	std::vector<std::pair<double, int>> l;
	for (int c = 0; c < (int)cases.size(); c++) {
		const CaseClimat &x = cases[c];
		if (x.lac > -1.0e29f) l.push_back({ x.lac - x.h, c });
	}
	std::sort(l.begin(), l.end(), [](auto &a, auto &b) { return a.first > b.first; });
	for (int k = 0; k < (int)l.size() && k < n_max; k++) {
		const CaseClimat &x = cases[l[k].second];
		r.push_back(x.dir.x);
		r.push_back(x.dir.y);
		r.push_back(x.dir.z);
		r.push_back(x.lac);
	}
	return r;
}

// Petits cours d'eau (ruisseaux) de la case sous la direction : [x, y, z, débit, surface, sol] × n.
PackedFloat64Array ArbreLumiere::points_ruisseaux(const PackedFloat64Array &p, int n_max) const {
	PackedFloat64Array r;
	if (!climat_actif || genre_mer != 1) return r;
	Vec3d d0 = Vec3d(p[0], p[1], p[2]).normalized();
	int c = case_de(d0);
	if (cases[c].mer || cases[c].ecoul <= 0) return r;
	std::shared_ptr<const SousReseau> sr = sous_reseau(c);
	double ts = std::sqrt(aire_case) / SOUS_N;
	int n = 0;
	for (int k = 0; k < SOUS_N * SOUS_N && n < n_max; k++) {
		int av = sr->aval[k];
		if (av < 0) continue;
		double q = sr->q_entree[k] + 0.5 * sr->q0;
		if (q < 0.1 || q > 30.0) continue;
		Vec3d m = (sr->dir[k] + sr->dir[av]).normalized();
		Vec3d along = sr->dir[av] - sr->dir[k];
		along = (along - m * along.dot(m)).normalized();
		Vec3d travers = m.cross(along).normalized();
		double pas = std::max(0.25 * 2.7 * std::sqrt(q), 0.3);
		double meilleur = -1, niv = 0, sol = 0;
		Vec3d trouve;
		for (double s = -0.3 * ts; s <= 0.3 * ts; s += pas) {
			Vec3d d = (m + travers * (s / rayon)).normalized();
			EauLieu e = eau_lieu(d, hauteur_nue(d, 28 + decalage), 0.0);
			double prof = e.eau - e.sol;
			if (prof > meilleur && e.debit > 0.3 * q && e.debit < 3.0 * q + 1.0) {
				meilleur = prof;
				trouve = d;
				niv = e.eau;
				sol = e.sol;
			}
		}
		if (meilleur <= 0) continue;
		r.push_back(trouve.x);
		r.push_back(trouve.y);
		r.push_back(trouve.z);
		r.push_back(q);
		r.push_back(niv);
		r.push_back(sol);
		n++;
	}
	return r;
}

// Contrôle (tests) : [tronçons, tronçons qui remontent, raccords cassés, plus grande montée (m)].
PackedFloat64Array ArbreLumiere::verifier_rivieres() const {
	PackedFloat64Array r;
	int n = 0, monte = 0, casse = 0;
	double pire = 0;
	for (const CaseClimat &c : cases) {
		if (c.mer || c.aval < 0) continue;
		n++;
		bool m = false;
		for (int s = 0; s < PAS_LIT; s++) {
			double dm = c.lit[s + 1] - c.lit[s];
			pire = std::max(pire, dm);
			m = m || dm > 0.01;
		}
		monte += m;
		const CaseClimat &a = cases[c.aval];
		if (!a.mer && std::fabs(c.lit[PAS_LIT] - a.lit[0]) > 0.01) casse++;
	}
	r.push_back(n);
	r.push_back(monte);
	r.push_back(casse);
	r.push_back(pire);
	return r;
}
