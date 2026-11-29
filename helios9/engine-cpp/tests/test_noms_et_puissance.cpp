/* test_noms_et_puissance.cpp — étape A de HELIOS-9 (29/11/2026).
   Vérifie dans le moteur C++ (qui fait foi) :
   - les noms d'appareils composés (« engine 2 », « thruster left », « roue arrière gauche ») ;
   - la puissance proportionnelle « x% / y% power » (Notion § 13) : X et Y, axe positif,
     négatif et zéro, appareils indépendants, un appareil non visé garde sa puissance ;
   - les comportements « à confirmer » gardés tels quels : + et − donnent la même puissance,
     l'axe à 0 met 0, pas de retour automatique à la puissance nominale ;
   - le passage par l'ABI C (hel_engine_run_ex2) avec des noms à espaces dans la table des nominales. */
#include "../src/interpreter.hpp"
#include "../src/parser.hpp"
#include "../godot/hel_engine.h"
#include <cstdio>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

/* ── petits outils ── */
static const Stmt* firstStmt(const ParsedProgram& p) { return p.program.ordered.empty() ? nullptr : p.program.ordered.front(); }

struct Parsed1 { ParsedProgram parsed; const Stmt* s; };
static Parsed1 parse1(const std::string& line) {
    Parsed1 r{ parseProgram(line + "\n"), nullptr };
    r.s = firstStmt(r.parsed);
    return r;
}

static SimResult run(const std::string& source, SimContext ctx = {}) {
    ParsedProgram parsed = parseProgram(source);
    return Simulate(parsed.program, ctx);
}
static SimContext joy(double x, double y, std::vector<std::pair<std::string, double>> nominals = {}) {
    SimContext c; c.joystickX = x; c.joystickY = y;
    for (auto& [k, v] : nominals) c.nominalPower[k] = v;
    return c;
}
/* dernière puissance envoyée à un appareil ("" si aucune) */
static std::string lastPower(const SimResult& r, const std::string& machine) {
    std::string v;
    for (const auto& e : r.state.events) {
        if (e.type != "machine") continue;
        auto a = e.data.find("action"), m = e.data.find("machine"), val = e.data.find("value");
        if (a != e.data.end() && a->second == "power" && m != e.data.end() && m->second == machine && val != e.data.end()) v = val->second;
    }
    return v;
}
static int powerEventCount(const SimResult& r, const std::string& machine) {
    int n = 0;
    for (const auto& e : r.state.events) {
        if (e.type != "machine") continue;
        auto a = e.data.find("action"), m = e.data.find("machine");
        if (a != e.data.end() && a->second == "power" && m != e.data.end() && m->second == machine) ++n;
    }
    return n;
}
static bool hasLine(const SimResult& r, const std::string& text) {
    for (const auto& [t, s] : r.state.lines) if (s == text) return true;
    return false;
}
static bool machineEvent(const SimResult& r, const std::string& machine, const std::string& action) {
    for (const auto& e : r.state.events) {
        if (e.type != "machine") continue;
        auto a = e.data.find("action"), m = e.data.find("machine");
        if (a != e.data.end() && a->second == action && m != e.data.end() && m->second == machine) return true;
    }
    return false;
}
static double powerState(const SimResult& r, const std::string& machine) {
    auto it = r.state.powers.find(machine);
    return it == r.state.powers.end() ? -1.0 : it->second;
}

int main() {
    /* ══ 1. Règle des noms : isDeviceName ══ */
    {
        const char* bons[] = { "engine", "engine 2", "engine 3", "thruster left", "haut gauche", "nez bas",
                               "roue arrière gauche", "tuyère orientable du moteur central",
                               "vérin du moteur de levage droit", "_aux", "moteur_2 b", "Engine 2", "engine  2" };
        for (const char* n : bons) { if (!isDeviceName(n)) std::printf("ÉCHEC nom refusé à tort : « %s »\n", n); CHECK(isDeviceName(n)); }
        const char* mauvais[] = { "", " ", "2 engine", "2", " engine", "engine ", "engine-2", "engine(2)",
                                  "engine\t2", "x'", "engine = on", "\"engine\"", "engine,cooler", "engine;2", "(state)" };
        for (const char* n : mauvais) { if (isDeviceName(n)) std::printf("ÉCHEC nom accepté à tort : « %s »\n", n); CHECK(!isDeviceName(n)); }
    }

    /* ══ 2. Lecture des lignes (parseur) ══ */
    {
        auto p = parse1("start engine 2");
        CHECK(p.s && p.s->kind == Kind::Start && p.s->machine == "engine 2");
    }
    {
        auto p = parse1("stop thruster left");
        CHECK(p.s && p.s->kind == Kind::Stop && p.s->machine == "thruster left");
    }
    {
        auto p = parse1("start roue arrière gauche");
        CHECK(p.s && p.s->kind == Kind::Start && p.s->machine == "roue arrière gauche");
    }
    {   /* le nom est gardé exactement (deux espaces = deux espaces) */
        auto p = parse1("start engine  2");
        CHECK(p.s && p.s->kind == Kind::Start && p.s->machine == "engine  2");
    }
    {   /* espaces en fin de ligne et commentaire ignorés */
        auto p = parse1("stop engine 2    # coupe le moteur 2");
        CHECK(p.s && p.s->kind == Kind::Stop && p.s->machine == "engine 2");
    }
    {   /* « then » devant */
        auto p = parse1("then start engine 2");
        CHECK(p.s && p.s->kind == Kind::Start && p.s->machine == "engine 2");
    }
    {   /* les anciennes formes d'un seul mot marchent toujours */
        auto p = parse1("start engine");
        CHECK(p.s && p.s->kind == Kind::Start && p.s->machine == "engine");
    }
    {   /* stop repeat reste l'arrêt de boucle */
        auto p = parse1("stop repeat");
        CHECK(p.s && p.s->kind == Kind::Break);
    }
    {   /* formes invalides : jamais prises pour un nom */
        CHECK(parse1("start 2").s->kind == Kind::MachineBad);
        CHECK(parse1("start engine-2").s->kind == Kind::MachineBad);
        CHECK(parse1("start (state)").s->kind == Kind::MachineBad);
        CHECK(parse1("stop").s->kind == Kind::MachineBad);
        CHECK(parse1("ask temp-2").s->kind == Kind::AskBad);
    }
    {
        auto p = parse1("ask temp");
        CHECK(p.s && p.s->kind == Kind::Ask && p.s->name == "temp");
        auto q = parse1("ask capteur 2");
        CHECK(q.s && q.s->kind == Kind::Ask && q.s->name == "capteur 2");
    }
    {   /* power : le nom est le texte entre « power » et la parenthèse */
        auto p = parse1("x% power engine 2 (x')");
        CHECK(p.s && p.s->kind == Kind::Power && p.s->machine == "engine 2" && p.s->axis == "x" && p.s->name == "x" && p.s->outPrime);
        auto q = parse1("y% power thruster left(y')");
        CHECK(q.s && q.s->kind == Kind::Power && q.s->machine == "thruster left" && q.s->axis == "y" && q.s->outPrime);
        auto r = parse1("x% power engine(x')");
        CHECK(r.s && r.s->kind == Kind::Power && r.s->machine == "engine");
        auto t = parse1("x% power roue arrière gauche (puissance)");
        CHECK(t.s && t.s->kind == Kind::Power && t.s->machine == "roue arrière gauche" && t.s->name == "puissance" && !t.s->outPrime);
        CHECK(parse1("x% power (x')").s->kind == Kind::PowerBad);
        CHECK(parse1("x% power engine-2 (x')").s->kind == Kind::PowerBad);
        CHECK(parse1("x% power 2 (x')").s->kind == Kind::PowerBad);
    }
    {   /* put : noms composés dans les deux formes, espace admise avant la parenthèse */
        auto a = parse1("put power(engine 2) to (50)");
        CHECK(a.s && a.s->kind == Kind::Put && a.s->name == "power" && a.s->machine == "engine 2" && a.s->exprSrc == "50");
        auto b = parse1("put power (engine 2) to (50)");
        CHECK(b.s && b.s->kind == Kind::Put && b.s->name == "power" && b.s->machine == "engine 2" && b.s->exprSrc == "50");
        auto c = parse1("put engine 2 to (50)");
        CHECK(c.s && c.s->kind == Kind::Put && c.s->machine == "engine 2" && c.s->exprSrc == "50");
    }

    /* ══ 3. Exécution avec des noms composés ══ */
    {
        auto r = run("start engine 2\nstop thruster left\n");
        CHECK(r.ok);
        CHECK(machineEvent(r, "engine 2", "start"));
        CHECK(machineEvent(r, "thruster left", "stop"));
        CHECK(hasLine(r, "ENGINE 2 → START"));
        CHECK(r.state.machines["engine 2"] == "on");
        CHECK(r.state.machines["thruster left"] == "off");
        /* « engine » (sans numéro) n'est pas touché par « start engine 2 » */
        CHECK(r.state.machines["engine"] == "off");
    }
    {
        auto r = run("put power(engine 2) to (50)\n");
        CHECK(r.ok);
        CHECK(machineEvent(r, "engine 2", "put"));
    }

    /* ══ 4. Puissance proportionnelle : nominal × |axe| / 1000 ══ */
    {   /* X positif */
        auto r = run("x% power engine 2 (x')\nshow x'\n", joy(500, 0, { { "engine 2", 4000 } }));
        CHECK(r.ok);
        CHECK(lastPower(r, "engine 2") == "2000");
        CHECK(hasLine(r, "[sortie] 2000"));   // x' = puissance calculée
    }
    {   /* X négatif : même puissance que le positif (comportement « à confirmer », gardé) */
        auto r = run("x% power engine 2 (x')\n", joy(-500, 0, { { "engine 2", 4000 } }));
        CHECK(lastPower(r, "engine 2") == "2000");
    }
    {   /* exemple Notion : x = −562, nominale 1000 → 562 */
        auto r = run("x% power engine (x')\n", joy(-562, 0, { { "engine", 1000 } }));
        CHECK(lastPower(r, "engine") == "562");
    }
    {   /* axe à 0 → 0 (comportement « à confirmer », gardé) */
        auto r = run("x% power engine 2 (x')\n", joy(0, 900, { { "engine 2", 4000 } }));
        CHECK(lastPower(r, "engine 2") == "0");
        CHECK(powerState(r, "engine 2") == 0.0);
    }
    {   /* bouts de course */
        auto a = run("x% power engine 2 (x')\n", joy(1000, 0, { { "engine 2", 4000 } }));
        CHECK(lastPower(a, "engine 2") == "4000");
        auto b = run("x% power engine 2 (x')\n", joy(-1000, 0, { { "engine 2", 4000 } }));
        CHECK(lastPower(b, "engine 2") == "4000");
        /* au-delà de ±1000 : l'axe est borné */
        auto c = run("x% power engine 2 (x')\n", joy(1500, 0, { { "engine 2", 4000 } }));
        CHECK(lastPower(c, "engine 2") == "4000");
    }
    {   /* Y, proportionnel lui aussi */
        auto r = run("y% power thruster left (y')\nshow y'\n", joy(0, 250, { { "thruster left", 1000 } }));
        CHECK(lastPower(r, "thruster left") == "250");
        CHECK(hasLine(r, "[sortie] 250"));
        auto s = run("y% power thruster left (y')\n", joy(0, -750, { { "thruster left", 1000 } }));
        CHECK(lastPower(s, "thruster left") == "750");
    }
    {   /* proportionnalité : doubler l'axe double la puissance */
        auto a = run("x% power engine 2 (x')\n", joy(200, 0, { { "engine 2", 3000 } }));
        auto b = run("x% power engine 2 (x')\n", joy(400, 0, { { "engine 2", 3000 } }));
        CHECK(lastPower(a, "engine 2") == "600");
        CHECK(lastPower(b, "engine 2") == "1200");
    }
    {   /* X et Y sur deux appareils : chacun suit son axe et sa nominale (indépendants) */
        auto r = run("x% power engine 1 (x')\ny% power engine 2 (y')\n",
                     joy(300, 800, { { "engine 1", 1000 }, { "engine 2", 2000 } }));
        CHECK(r.ok);
        CHECK(lastPower(r, "engine 1") == "300");
        CHECK(lastPower(r, "engine 2") == "1600");
    }
    {   /* les noms proches ne se mélangent pas : « engine », « engine 2 », « engine 3 » */
        auto r = run("x% power engine (x')\nx% power engine 2 (x')\nx% power engine 3 (x')\n",
                     joy(500, 0, { { "engine", 1000 }, { "engine 2", 2000 }, { "engine 3", 3000 } }));
        CHECK(lastPower(r, "engine") == "500");
        CHECK(lastPower(r, "engine 2") == "1000");
        CHECK(lastPower(r, "engine 3") == "1500");
    }
    {   /* un appareil non visé garde sa puissance (Notion § 13 : 562 et 1000, écart 438) */
        auto r = run("x% power engine 1 (x')\nx% power engine 2 (x')\ny% power engine 1 (y')\n",
                     joy(1000, 562, { { "engine 1", 1000 }, { "engine 2", 1000 } }));
        CHECK(r.ok);
        CHECK(lastPower(r, "engine 1") == "562");
        CHECK(lastPower(r, "engine 2") == "1000");
        CHECK(powerEventCount(r, "engine 2") == 1);       // aucune compensation automatique
        CHECK(powerState(r, "engine 1") == 562.0);
        CHECK(powerState(r, "engine 2") == 1000.0);
    }
    {   /* seul l'appareil nommé reçoit une puissance */
        auto r = run("x% power engine 2 (x')\n", joy(700, 0, { { "engine", 1000 }, { "engine 2", 1000 }, { "engine 3", 1000 } }));
        CHECK(r.state.powers.size() == 1);
        CHECK(powerEventCount(r, "engine") == 0);
        CHECK(powerEventCount(r, "engine 3") == 0);
    }
    {   /* pas de retour automatique à la nominale : à 0, l'appareil reste à 0 jusqu'à la fin */
        auto r = run("x% power engine 2 (x')\nwait (10)\nshow \"fin\"\n", joy(0, 0, { { "engine 2", 4000 } }));
        CHECK(r.ok);
        CHECK(powerEventCount(r, "engine 2") == 1);
        CHECK(powerState(r, "engine 2") == 0.0);
    }
    {   /* noms accentués du jeu */
        auto r = run("x% power roue arrière gauche (x')\n", joy(100, 0, { { "roue arrière gauche", 1000 } }));
        CHECK(lastPower(r, "roue arrière gauche") == "100");
    }

    /* ══ 5. Par l'ABI C (comme Godot le fera) : noms à espaces dans la table des nominales ══ */
    {
        const char* json = hel_engine_run_ex2("x% power engine 2 (x')\ny% power thruster left (y')\n", 42, "", "",
                                              500, -250, 2000, "engine 2=4000;thruster left=1000");
        std::string out = json ? json : "";
        hel_engine_free(json);
        CHECK(out.find("\"ok\":true") != std::string::npos);
        CHECK(out.find("\"machine\":\"engine 2\"") != std::string::npos);
        CHECK(out.find("ENGINE 2 → POWER 2000") != std::string::npos);
        CHECK(out.find("THRUSTER LEFT → POWER 250") != std::string::npos);
    }
    {
        const char* v = hel_engine_version();
        CHECK(std::string(v) == "hel-engine 0.10.0-cpp");
    }

    std::printf("\n%d vérifications (noms composés et puissance), %d échec(s)\n", g_checks, g_failures);
    return g_failures == 0 ? 0 : 1;
}
