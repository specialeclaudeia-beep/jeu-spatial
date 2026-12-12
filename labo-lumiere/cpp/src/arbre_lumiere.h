// Système de décomposition fractale de la lumière (idée de Gwenaël) : la partie en C++.
// Étape 4 du programme : les deux temps lourds de la boucle d'une image,
//   1. CHOISIR : quels triangles de la planète afficher (couper ceux qui sont trop gros à l'écran,
//      fusionner ceux qui sont devenus trop petits, oublier ceux qu'on ne voit pas) ;
//   2. ÉCLAIRER : calculer les rayons des nouveaux triangles (relief, couleur du sol, direction
//      moyenne de la surface et son étalement).
// L'envoi vers la carte graphique et le dessin restent en GDScript et dans le shader.
//
// Un seul arbre de triangles : les 20 faces d'un icosaèdre, chacune coupée en 4 à chaque niveau.
// L'adresse d'un triangle est un entier de 64 bits : un 1 de tête, 5 bits pour la face de départ,
// puis 2 bits par niveau. Elle sert aussi de graine : tout ce qui est calculé pour un triangle
// est refait à l'identique à partir de son adresse et de la graine de la planète.
//
// Un triangle affiché = un « morceau » : le triangle coupé 3 fois en 4 (64 petits triangles,
// 45 coins). Chaque petit triangle est un RAYON (sa couleur, sa direction moyenne).
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>

#include <cstdint>
#include <memory>
#include <mutex>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace lumiere {

constexpr int COUPES = 8;              // 8 petits triangles par côté du morceau
constexpr int NB_COINS = 45;           // (8+1)(8+2)/2
constexpr int NB_RAYONS = 64;          // 8 × 8
constexpr int NIVEAU_MAX = 26;         // morceau de niveau 26 : côté ≈ 9 mm, rayons ≈ 1,2 mm sur la planète d'essai
// Vraie taille (06/12/2026) : une planète plus grande que celle d'essai (600 km) descend plus loin dans
// l'arbre pour garder des détails de la même taille en mètres (Terre : 2 niveaux de plus). L'adresse
// d'un morceau de niveau 28 tient sur 62 bits : on ne va jamais au-delà (elle doit rester positive).
constexpr int NIVEAU_PLAFOND = 28;
constexpr double RAYON_ESSAI = 600000.0; // m : la planète d'essai, pour laquelle le relief a été réglé
// Étape 7 : couleur de départ, couleur visée, direction, horizon de départ, horizon visé.
constexpr int TEXELS_PAR_COIN_LUMIERE = 5;
constexpr int NB_AZIMUTS = 4;          // horizon mesuré vers l'est, le nord, l'ouest et le sud du coin
// Étape 7 : cailloux (des blocs de 1,5 m aux graviers de 1 cm) pour ces détails du relief.
constexpr int OCTAVE_CAILLOUX_MIN = 17;
constexpr int OCTAVE_CAILLOUX_MAX = 25;
// 12/12/2026 : sur la piste, la droite des détails du relief à partir de celui-ci (+ décalage) est reportée sur
// le détail d'avant (130 m de long sur la Terre) : tout coin de morceau plus fin que ~800 m a toute la piste.
constexpr int PISTE_REPORT = 12;
// Zone fine sous le vaisseau : morceaux calculés au plus par passe (le temps permis est vérifié entre deux passes).
constexpr int ZONE_PAR_PASSE = 32;
constexpr int TEXELS_PAR_COIN = 2;     // position de départ, position visée

struct Vec3d {
	double x = 0, y = 0, z = 0;
	Vec3d() {}
	Vec3d(double a, double b, double c) : x(a), y(b), z(c) {}
	Vec3d operator+(const Vec3d &o) const { return Vec3d(x + o.x, y + o.y, z + o.z); }
	Vec3d operator-(const Vec3d &o) const { return Vec3d(x - o.x, y - o.y, z - o.z); }
	Vec3d operator*(double k) const { return Vec3d(x * k, y * k, z * k); }
	double dot(const Vec3d &o) const { return x * o.x + y * o.y + z * o.z; }
	Vec3d cross(const Vec3d &o) const { return Vec3d(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); }
	double length() const;
	Vec3d normalized() const;
};

// Une piste d'atterrissage (et son aire devant le hangar) : une zone où le sol est aplani. Repère de la
// planète. s = distance le long de la piste (m), t = distance sur le côté (m), depuis le point « centre ».
struct Piste {
	Vec3d centre;             // direction (longueur 1) du point s = 0
	Vec3d axe, cote;          // directions (longueur 1) le long de la piste et vers sa droite
	double s0 = 0, s1 = 0, demi_largeur = 0;            // la piste
	double a0 = 0, a1 = 0, a_demi_largeur = 0;          // l'aire (béton) devant le hangar
	double marge = 0;         // m : bande où le sol naturel rejoint le sol aplani
	double rayon_lim = 0;     // m : au-delà, la piste ne change rien (calcul rapide)
	double v0[40], v1[40];    // chaque détail du relief : sa hauteur moyenne (m) et sa pente (m/m) le long de la piste
	double s_milieu = 0;      // m : milieu de la piste et de l'aire (là où la hauteur vaut la moyenne)
	double k_pente = 1;       // pente gardée (1 = celle du terrain d'un bout à l'autre)
};

// Étape 4 des planètes (continents et mers, 06/12/2026) : une plaque de la croûte. Les plaques se partagent
// la surface (cellules de Voronoï « pesées » autour de leur centre) ; chacune tourne sur la sphère autour
// de son propre axe (omega : vitesse d'un point = omega × position). Continentale = légère et haute,
// océanique = lourde et basse. « vieille » : entre deux plaques océaniques qui se heurtent, la plus vieille
// (la plus lourde) plonge sous l'autre.
struct Plaque {
	Vec3d centre;
	Vec3d omega;
	double poids = 0;         // rad : une plaque de poids plus fort s'étend plus loin
	bool continentale = false;
	double vieille = 0;
};
// Un point chaud (Hawaï) : une chaîne d'îles volcaniques, la plus jeune au-dessus du point chaud, les autres
// emportées par la plaque (et usées : plus basses).
struct PointChaud {
	Vec3d dir;
	Vec3d pas;                // direction (unitaire, tangente) où la plaque emporte les vieux volcans
	double hauteur = 0;       // m (avant facteur du relief)
};

// Étape 5 des planètes (08/12/2026) : climat, rivières, lacs. La planète est couverte d'une grille (un cube
// gonflé en boule : 6 faces de CLIMAT_N × CLIMAT_N cases). Chaque case a son climat, et l'eau qui y tombe
// coule vers la case voisine la plus basse (rivières), ou remplit un creux (lacs).
constexpr int CLIMAT_N = 80;
constexpr int SOUS_N = 16;     // ruisseaux et étangs : chaque case est recoupée en 16 × 16
constexpr int PAS_LIT = 16;    // le lit d'une rivière : 17 points le long de son tronçon

struct CaseClimat {
	Vec3d dir;
	float h = 0;            // m : sol moyen de la case
	float f = 0;            // m : niveau « rempli » (l'eau d'un creux monte jusqu'à déborder)
	float t_mer = 288;      // K : température moyenne ramenée au niveau de la mer
	float pluie = 0;        // mm par an
	float evap = 0;         // mm par an : évaporation possible (chaleur)
	float ecoul = 0;        // mm par an : ce qui ruisselle (pluie − évaporation réelle)
	float q_entree = 0;     // m³/s : arrive des cases plus hautes
	float q_propre = 0;     // m³/s : tombe sur la case elle-même
	float lac = -1.0e30f;   // m : niveau d'un lac (sinon -1e30)
	float sel = 0;          // 1 : creux à sec (lac évaporé : croûte de sel)
	int aval = -1;          // case où part l'eau (-1 : mer, ou aucune)
	int voisins[8] = { -1, -1, -1, -1, -1, -1, -1, -1 };
	int premier_amont = -1, suivant_amont = -1; // cases qui se jettent ici (liste chaînée)
	uint8_t mer = 0, gele = 0;
	float lit[PAS_LIT + 1];  // m : surface de la rivière le long du tronçon vers l'aval (toujours en descente)
};

struct SousReseau {
	float h[SOUS_N * SOUS_N];
	float f[SOUS_N * SOUS_N];
	float q_entree[SOUS_N * SOUS_N];
	float lac[SOUS_N * SOUS_N];
	int16_t aval[SOUS_N * SOUS_N];
	Vec3d dir[SOUS_N * SOUS_N];
	float q0 = 0;            // m³/s tombant sur chaque sous-case
};

// Ce que les rivières, les lacs et la glace font à un lieu (voir ArbreLumiere::eau_lieu).
struct EauLieu {
	double sol = 0;          // m : le sol, creusé (lit, vallée) ou relevé (berges)
	double eau = -1.0e30;    // m : surface de l'eau liquide (rivière, lac, étang ; la mer à part)
	float riviere = 0;       // 0 → 1 : près d'une rivière (berges plus vertes)
	float glace = 0;         // 1 : eau gelée (on marche dessus)
	float sel = 0;           // 1 : lac à sec, croûte de sel
	float debit = 0;         // m³/s de la rivière la plus proche
	float crevasse = 0;      // 0 → 1 : dans une crevasse de glacier (glace bleue)
};

// Un triangle de l'arbre, calculé et gardé en mémoire (cache).
struct Morceau {
	uint64_t adresse = 0;
	int niveau = 0;
	Vec3d coins[3];               // directions (longueur 1) des 3 coins
	int naissance_coins[3] = {0, 0, 0}; // niveau où chaque coin est apparu dans l'arbre
	Vec3d centre;                 // m, repère de la planète (64 bits)
	double rayon_englobant = 0;   // m : boule qui contient tout le morceau et ses détails plus fins
	double cote = 0;              // m : longueur d'un côté du morceau
	float taille_rayon = 0;       // m : côté d'un petit triangle (un rayon)
	float jupe = 0;               // m : profondeur de la « jupe » qui cache les fentes entre morceaux
	float cible[NB_COINS][3];     // positions des coins, m, par rapport au centre
	float depart[NB_COINS][3];    // positions de départ du glissement (forme du parent)
	float centres[NB_RAYONS][3];  // centre de chaque rayon, par rapport au centre du morceau
	// La lumière des rayons est rangée sur leurs COINS partagés (doc « couleurs stables ») : deux
	// morceaux voisins ont exactement les mêmes valeurs sur leur bord commun, et la carte graphique
	// passe en douceur d'un coin à l'autre (pas de mosaïque).
	float albedo[NB_COINS][3];    // couleur du sol (part de lumière renvoyée), lumière linéaire
	float albedo_depart[NB_COINS][3];
	float direction[NB_COINS][3]; // direction moyenne de la surface, longueur = (1 + cos b) / 2
	// Étape 7 : hauteur de l'horizon (rad au-dessus de l'horizontale du lieu) vers l'est, le nord,
	// l'ouest et le sud. Ne dépend pas du Soleil : la carte graphique compare seulement la hauteur de
	// l'étoile à celle de l'horizon dans sa direction → ombres du relief proche et des cailloux,
	// qui suivent le Soleil sans rien recalculer.
	float horizon[NB_COINS][NB_AZIMUTS];
	float horizon_depart[NB_COINS][NB_AZIMUTS];
	// Étape 4 des planètes : part d'eau du coin (0 = terre ou glace, 1 = mer liquide). Le dessin y ajoute
	// le reflet du ciel et du Soleil.
	float eau[NB_COINS];
	uint64_t derniere_image = 0;  // pour oublier les morceaux inutiles les plus anciens
};

} // namespace lumiere

namespace godot {

class ArbreLumiere : public RefCounted {
	GDCLASS(ArbreLumiere, RefCounted)

public:
	ArbreLumiere();
	~ArbreLumiere();

	// Réglages de la planète.
	void configurer(double p_rayon, int64_t p_graine, int p_places);
	double get_rayon() const { return rayon; }
	double get_relief_max() const { return relief_max; }
	// Taille d'un rayon à l'écran (pixels) au-delà de laquelle on coupe, et en dessous de laquelle on
	// refusionne (programme : couper à 8 px, fusionner à 6 px ; l'écart évite les clignotements).
	void regler_seuils(double p_couper, double p_fusion);
	// 11/12/2026 : zone fine sous le vaisseau. Tout morceau visible qui touche la boule (centre, rayon) est
	// coupé en priorité jusqu'à ce que son côté soit au plus cote_max (m) : le sol dessiné sous les roues
	// a alors presque tous les détails du relief, comme le sol de la physique (avant : jusqu'à 30 cm plus
	// haut quand il était dessiné en gros morceaux, les roues s'y enfonçaient). rayon <= 0 : pas de zone.
	void regler_zone_fine(const PackedFloat64Array &p_centre, double p_rayon, double p_cote_max);
	// Étape 3 des planètes (06/12/2026) : l'aspect d'une planète inventée. facteur_relief multiplie toutes
	// les hauteurs (1 = comme la Terre ; plus fort si la gravité est faible ; 0 = boule lisse, géantes) ;
	// couleurs = 8 nombres : albédo (lumière linéaire) des hauts plateaux puis des plaines (r, v, b chacun),
	// puis clarté des hauts et des plaines. Vide = la couleur grise d'origine. À appeler après configurer().
	void regler_aspect(double p_facteur_relief, const PackedFloat64Array &couleurs);
	// Étape 4 des planètes (continents et mers) : nb_plaques plaques de croûte (0 = relief d'avant, sans
	// plaques), dont une part part_continents (de la surface) est continentale ; volume_eau (m³) d'eau en
	// surface, qui remplit les creux jusqu'au niveau de la mer ; genre_mer : 0 = pas de mer, 1 = mer liquide,
	// 2 = mer gelée (banquise). Rend [niveau de la mer (m, comme le relief), part de la surface couverte].
	// À appeler après regler_aspect().
	PackedFloat64Array regler_mers(int p_nb_plaques, double p_part_continents, double p_volume_eau, int p_genre);
	double get_niveau_mer() const { return genre_mer > 0 ? niveau_mer : -1.0e30; }
	int get_genre_mer() const { return genre_mer; }
	// [hauteur des plaques (m), rugosité, numéro de la plaque, 1 si continentale, profondeur d'eau (m)]
	PackedFloat64Array lieu_plaques(const PackedFloat64Array &p_direction) const;
	// Étape 5 des planètes : climat, rivières, lacs, couleurs du sol. p = [température moyenne (K), écart
	// équateur-pôle (fraction), nombre de cellules de vent par moitié, vie (0/1), pression (bar)]. Rend un
	// résumé (voir climat_planete.inl). Appeler après regler_mers.
	PackedFloat64Array regler_climat(const PackedFloat64Array &p);
	bool a_un_climat() const { return climat_actif; }
	// Surface de l'eau liquide (mer, lac, rivière) dans cette direction, m au-dessus du rayon ; -1e30 : rien.
	double niveau_eau(const PackedFloat64Array &p_direction) const;
	// [température (K), pluie (mm/an), sol (m), eau (m), débit (m³/s), glace, sel, forêt (0-1), biome]
	PackedFloat64Array lieu_climat(const PackedFloat64Array &p_direction) const;
	// Points sur les rivières de débit >= q_min : [x, y, z, débit, surface de l'eau] × n (les plus grosses d'abord)
	PackedFloat64Array points_rivieres(double p_q_min, int p_max) const;
	// Centres des cases de lac : [x, y, z, niveau] × n
	PackedFloat64Array points_lacs(int p_max) const;
	PackedFloat64Array verifier_rivieres() const;
	PackedFloat64Array points_ruisseaux(const PackedFloat64Array &p_direction, int p_max) const;
	PackedFloat64Array arbres_autour(const PackedFloat64Array &p_autour, double p_rayon, int p_max) const;
	// Sol sans rivières (le relief des plaques et des détails seuls).
	double hauteur_nue(const lumiere::Vec3d &dir, int octaves) const;
	lumiere::EauLieu eau_lieu(const lumiere::Vec3d &d, double h_nat, double flou) const;
	// Couleur du climat (biome) posée sur l'albédo du sol. cos_pente = verticale · normale.
	void couleur_climat(const lumiere::Vec3d &d, double h, double cos_pente, const lumiere::EauLieu &e,
			float albedo[3]) const;
	// Part de forêt (0-1) et genre d'arbres (0 conifères, 1 feuillus, 2 tropicaux) : pour l'étape 6.
	double foret(const lumiere::Vec3d &d, double h, double cos_pente, int *genre) const;
	double crevasse(const lumiere::Vec3d &d, int c, double h, double flou, float &bleu) const;

	// Hauteur des plaques (grande forme : continents, fonds, chaînes, fosses, arcs d'îles, points chauds) et
	// rugosité (force des détails : forte dans les montagnes, faible au fond des mers).
	double continent(const lumiere::Vec3d &dir, double *rugueux) const;
	// Force du détail n selon la rugosité du lieu (1 sans plaques).
	double facteur_octave(int n, double rugueux) const;
	// Astéroïdes (06/12/2026) : la grande forme d'un petit corps, ajoutée au relief (m). forme = [genre (0 aucune,
	// 1 patate, 2 toupie, 3 double), axes a, b, c (ellipsoïde, axe Y = axe de rotation), bosses (part du
	// rayon), rapport des deux lobes (double), graine]. À appeler après configurer().
	void regler_forme(const PackedFloat64Array &p_forme);
	double forme(const lumiere::Vec3d &dir) const;

	// 1. CHOISIR. camera = position de l'œil dans le repère de la planète (m, 64 bits) ;
	// axes = devant, droite, haut (9 nombres, repère de la planète) ; tan_h / tan_v = demi-champ ;
	// hauteur_px = hauteur de l'écran ; temps = horloge du labo (s), pour le glissement.
	int choisir(const PackedFloat64Array &p_camera, const PackedFloat32Array &p_axes, double p_tan_h,
			double p_tan_v, double p_hauteur_px, double p_temps);
	// 2. ÉCLAIRER : calcule jusqu'à max_morceaux nouveaux morceaux demandés (sur plusieurs fils),
	// en s'arrêtant quand le temps donné (ms) est dépassé.
	int eclairer(int p_max_morceaux, double p_budget_ms = 3.0);

	// Envoi (préparé ici, fait par GDScript).
	PackedFloat32Array tampon_instances(const Basis &p_rotation, const PackedFloat64Array &p_decalage) const;
	PackedByteArray donnees_rayons() const { return tampon_rayons; }
	PackedByteArray donnees_coins() const { return tampon_coins; }
	bool a_change();

	// Le « posemètre » de l'œil : luminance moyenne (cd/m²) de 16 × 9 cases de l'écran.
	// Étape 5 : occulteur = [x, y, z, rayon] d'un astre qui peut cacher le Soleil (repère de cette
	// planète, m ; vide = aucun) et soleil_angle = rayon apparent du Soleil (rad) : chaque rayon
	// reçoit seulement la part du disque solaire qu'il voit (ombre et pénombre d'une éclipse).
	PackedFloat32Array posemetre(const PackedFloat64Array &p_camera, const PackedFloat32Array &p_axes,
			double p_tan_h, double p_tan_v, const Vector3 &p_soleil, double p_eclairement, double p_fond,
			const PackedFloat64Array &p_occulteur = PackedFloat64Array(), double p_soleil_angle = 0.004652) const;
	// Part de chaque case (0 à 1) couverte par cette planète au dernier posemètre : sert à mettre
	// deux astres l'un devant l'autre (la lune devant la planète, par exemple).
	PackedFloat32Array couverture() const { return derniere_couverture; }
	// Étape 9 (reflets) : « carte du ciel » vue de l'œil, tirée des mêmes rayons que le posemètre, mais
	// dans TOUTES les directions (pas seulement l'écran). Carte en longitude-latitude de largeur × hauteur
	// cases, dans le repère d'affichage (rotation = repère de l'astre → affichage, comme
	// tampon_instances). Direction d → u = atan2(d.x, −d.z) / 2π + 0,5 ; v = acos(d.y) / π.
	// Rend 4 nombres par case : luminance rouge, verte, bleue (cd/m², moyenne des rayons de la case) et
	// la part de la case couverte par l'astre (0 à 1, calculée par la géométrie de la boule). Une case
	// de l'astre sans rayon (rayon trop gros près de l'œil, morceau grossier hors de l'écran) prend la
	// moyenne de ses voisines, sinon la loi de Lambert. Les vitres et les métaux s'en servent pour
	// refléter la planète (verrière, visière, coque).
	PackedFloat32Array carte_ciel(const PackedFloat64Array &p_camera, const Basis &p_rotation, int p_largeur,
			int p_hauteur, const Vector3 &p_soleil, double p_eclairement,
			const PackedFloat64Array &p_occulteur = PackedFloat64Array(), double p_soleil_angle = 0.004652) const;
	// Part du disque du Soleil (0 à 1) vue depuis le point p quand une sphère (centre c, rayon r) peut
	// le cacher. s = direction du Soleil, a = son rayon apparent (rad). Recouvrement de deux disques.
	static double part_soleil_visible(const lumiere::Vec3d &p, const lumiere::Vec3d &c, double r,
			const lumiere::Vec3d &s, double a);
	static double recouvrement(double a, double b, double e);
	double part_visible(const PackedFloat64Array &p_point, const PackedFloat64Array &p_occulteur,
			const Vector3 &p_soleil, double p_soleil_angle) const;

	// Relief (m au-dessus du rayon de la planète) sous une direction, au détail le plus fin.
	double hauteur_sol(const PackedFloat64Array &p_direction) const;
	// Piste d'atterrissage (fil « hangar et piste », 06/12/2026) : le sol est aplani dans une zone en
	// forme de piste + aire devant le hangar. centre = direction du point de départ (repère de la planète),
	// axe = direction de la piste. Les longueurs sont en m. Tous les morceaux déjà calculés sont oubliés.
	void definir_piste(const PackedFloat64Array &p_centre, const PackedFloat64Array &p_axe, double p_s0,
			double p_s1, double p_demi_largeur, double p_a0, double p_a1, double p_a_demi_largeur, double p_marge,
			double p_pente_max);
	// 0 hors de la piste, 1 dessus (le sol est tout à fait plat), entre les deux dans la marge.
	// Renvoie aussi s, t (m, voir Piste) et la distance au bord (m, 0 dedans).
	double poids_piste(const lumiere::Vec3d &p, double &s, double &t, double &dist) const;
	// [s, t, poids, distance au bord] du point de direction p (pour les tests et le jeu).
	PackedFloat64Array lieu_piste(const PackedFloat64Array &p_direction) const;
	bool a_une_piste() const { return !pistes.empty(); }

	// Compteurs.
	int nb_morceaux() const { return (int)affiches.size(); }
	int nb_rayons() const { return (int)affiches.size() * lumiere::NB_RAYONS; }
	int nb_en_cache() const { return (int)cache.size(); }
	int nb_demandes() const { return (int)demandes.size(); }
	int get_places() const { return places; }
	int largeur_rayons() const { return lumiere::NB_COINS * lumiere::TEXELS_PAR_COIN_LUMIERE; }
	int hauteur_rayons() const { return places; }
	int largeur_coins() const { return lumiere::NB_COINS * lumiere::TEXELS_PAR_COIN; }
	int niveau_max_affiche() const;

	// Pour les tests.
	PackedInt64Array racines() const;
	PackedInt64Array morceaux_affiches() const;
	static int64_t adresse_enfant(int64_t p_adresse, int p_i) { return (p_adresse << 2) | (p_i & 3); }
	static int niveau_de(int64_t p_adresse);
	PackedFloat64Array coins_morceau(int64_t p_adresse);       // 45 × 3, positions visées (m, planète)
	PackedFloat64Array coins_depart_morceau(int64_t p_adresse); // 45 × 3, positions de départ
	PackedFloat32Array couleurs_morceau(int64_t p_adresse);    // 64 × 3, albédo
	PackedFloat32Array directions_morceau(int64_t p_adresse);  // 64 × 3
	PackedFloat32Array horizons_morceau(int64_t p_adresse);    // 45 × 4 (rad)
	// Étape 7 : part du disque d'une étoile (direction s, rayon apparent a) au-dessus de l'horizon du
	// relief proche, au coin de direction d né au niveau nais (même loi que planete.gdshader).
	double part_horizon(const PackedFloat64Array &p_direction, int p_naissance, const Vector3 &p_etoile, double p_a) const;
	PackedFloat32Array horizon_point(const PackedFloat64Array &p_direction, int p_naissance) const;
	// Repère du lieu : t1 = « est », t2 = « nord » (le même dans le shader).
	static void repere_lieu(const lumiere::Vec3d &d, lumiere::Vec3d &t1, lumiere::Vec3d &t2);
	// Lumière reçue par le rayon t du morceau m (point p, repère de l'astre) : part de l'étoile vue
	// (cône de petites faces, ombre de l'astre, horizon proche, occulteur) ; rend aussi la direction
	// moyenne n (non normée) et l'albédo moyen. Commun au posemètre et à la carte du ciel.
	double eclairage_rayon(const lumiere::Morceau &m, int t, const lumiere::Vec3d &p, const lumiere::Vec3d &s,
			bool avec_occ, const lumiere::Vec3d &occ_c, double occ_r, double angle, lumiere::Vec3d &n,
			float al[3]) const;
	// Rebonds de la lumière sur le sol (Q38) : voir arbre_lumiere.cpp.
	static double rebond_lieu(double cos_penche, double longueur, const float hz[lumiere::NB_AZIMUTS],
			double haut_soleil, double albedo);
	static double rebond_test(double p_cos_penche, double p_longueur, const PackedFloat32Array &p_horizons,
			double p_haut_soleil, double p_albedo);
	static double part_sous_horizon(const lumiere::Vec3d &up, const lumiere::Vec3d &t1, const lumiere::Vec3d &t2,
			const float h[lumiere::NB_AZIMUTS], const lumiere::Vec3d &s, double a);
	PackedFloat64Array centre_morceau(int64_t p_adresse);      // 3 nombres + rayon englobant

protected:
	static void _bind_methods();

private:
	// Planète.
	double rayon = 600000.0;
	uint64_t graine = 1;
	int places = 1024;
	double relief_max = 0;
	// Vraie taille (06/12/2026) : niveaux (et octaves) ajoutés à ceux de la planète d'essai, pour que les
	// montagnes, les cailloux et le grain gardent leur taille en mètres sur une grande planète (0 si ≤ 600 km).
	int decalage = 0;
	double facteur_relief = 1.0;
	double couleur_haut[3] = { 1.0, 0.96, 0.90 };
	double couleur_bas[3] = { 0.92, 0.94, 1.0 };
	double clarte_haut = 0.17;
	double clarte_bas = 0.075;
	int niveau_max = lumiere::NIVEAU_MAX;
	lumiere::Vec3d zone_centre;
	double zone_rayon = 0;
	double zone_cote_max = 0;
	int cail_min = lumiere::OCTAVE_CAILLOUX_MIN;
	int cail_max = lumiere::OCTAVE_CAILLOUX_MAX;
	std::vector<lumiere::Piste> pistes;
	std::vector<lumiere::Plaque> plaques;
	std::vector<lumiere::PointChaud> points_chauds;
	double niveau_mer = -1.0e30;
	int genre_mer = 0;
	int genre_forme = 0;
	double forme_axes[3] = { 1.0, 1.0, 1.0 };
	double forme_bosses = 0;
	double forme_lobes = 0.7;
	double forme_max = 0;
	uint64_t graine_forme = 0;
	double part_mer = 0;
	// Étape 5 : le climat (grille de cases), les ruisseaux de chaque case (calculés à la demande).
	bool climat_actif = false;
	bool vie = false;
	double t_moyenne = 288.0;
	std::vector<lumiere::CaseClimat> cases;
	mutable std::mutex verrou_sous;
	mutable std::unordered_map<int, std::shared_ptr<const lumiere::SousReseau>> sous_reseaux;
	double aire_case = 1;
	int oct_grossier = 6, oct_lit = 9, oct_sous = 11;
	int case_de(const lumiere::Vec3d &d, double *gi = nullptr, double *gj = nullptr, int *face = nullptr) const;
	static lumiere::Vec3d dir_grille(int face, double gi, double gj);
	std::shared_ptr<const lumiere::SousReseau> sous_reseau(int c) const;
	void climat_lieu(const lumiere::Vec3d &d, double h, double &t, double &pluie, double &evap) const;
	void tout_oublier(); // vide le cache et recalcule les 20 racines
	void calculer_relief_max();
	double seuil_couper = 8.0;
	double seuil_fusion = 6.0;
	mutable PackedFloat32Array derniere_couverture;

	// Arbre.
	std::unordered_map<uint64_t, std::unique_ptr<lumiere::Morceau>> cache;
	std::unordered_set<uint64_t> interieurs_prec; // triangles coupés à l'image d'avant
	std::unordered_set<uint64_t> interieurs;
	std::vector<lumiere::Morceau *> affiches;     // morceaux affichés (feuilles)
	std::unordered_set<uint64_t> affiches_prec;
	std::unordered_map<uint64_t, int> place_de;   // adresse → place (ligne des textures)
	std::vector<uint64_t> occupant;               // place → adresse (0 = libre)
	std::vector<float> naissance;                 // place → heure d'arrivée (glissement)
	std::vector<int> places_libres;
	std::vector<std::pair<double, uint64_t>> demandes; // (taille à l'écran, adresse) à calculer
	std::unordered_set<uint64_t> deja_demande;
	uint64_t image = 0;
	bool change = true;

	// Tampons envoyés à la carte graphique.
	PackedByteArray tampon_rayons;
	PackedByteArray tampon_coins;

	// Œil pendant le choix.
	lumiere::Vec3d cam;
	lumiere::Vec3d devant, droite, haut;
	double tan_h = 1, tan_v = 1, px_par_radian = 1;
	int budget_coupes = 0;

	// Calcul.
	void calculer(lumiere::Morceau &m, const lumiere::Morceau *parent, int quel_enfant) const;
	void calculer_racine(lumiere::Morceau &m, int face) const;
	void finir_calcul(lumiere::Morceau &m, const lumiere::Morceau *parent, int quel_enfant) const;
	lumiere::Morceau *assurer(uint64_t adresse);
	void visiter(lumiere::Morceau *m);
	void considerer(lumiere::Morceau *m);
	double taille_ecran(const lumiere::Morceau &m) const;
	std::vector<std::pair<double, lumiere::Morceau *>> file; // morceaux à couper, le plus gros d'abord
	bool visible(const lumiere::Morceau &m) const;
	void ecrire_place(int place, const lumiere::Morceau &m);
	void vider_place(int place);
	void oublier_anciens();

public:
	// Relief et couleurs (fonctions déterministes de la position et de la graine).
	double hauteur(const lumiere::Vec3d &dir, int octaves) const;
	// Un seul détail (octave n) du relief au point p (m, repère de la planète), en m.
	double octave(const lumiere::Vec3d &p, int n) const;
	double octave_brut(const lumiere::Vec3d &p, int n) const; // sans la piste
	// Cailloux de l'octave n autour de q (coordonnées en tailles de cellule) : 0 hors d'un caillou,
	// jusqu'à 1 au sommet ; teinte = de -1 à 1 (pierre plus claire ou plus sombre).
	double caillou(const lumiere::Vec3d &q, int n, double *teinte) const;
	void couleur_sol(const lumiere::Vec3d &dir, int octaves, float out[3]) const;
	void peindre_piste(const lumiere::Vec3d &p, int octaves, float out[3]) const;
	double amplitude(int octave) const;
	// Renvoie la hauteur du coin (m) ; remplit couleur, direction moyenne et horizon (4 azimuts).
	double lumiere_coin(const lumiere::Vec3d &dir, int naissance, float albedo[3], float direction[3],
			float horizon[lumiere::NB_AZIMUTS], float *eau = nullptr) const;
	double longueur_onde(int octave) const;

	// Pour la tâche des fils de calcul.
	struct Travail {
		ArbreLumiere *arbre;
		std::vector<lumiere::Morceau *> sortie;
		std::vector<const lumiere::Morceau *> parents;
		std::vector<int> enfants;
	};
	static void tache_eclairer(void *p_travail, uint32_t p_i);
	bool dans_zone(const lumiere::Morceau &m) const;
	void chercher_zone(lumiere::Morceau *m, std::vector<std::pair<lumiere::Morceau *, int>> &manque, int max);
	int preparer_zone(double p_budget_ms);
};

} // namespace godot
