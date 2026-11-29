/* test_main.cpp — port des cas comportementaux de test/engine.test.mjs
   et test/parity.test.mjs (les tests « analyze » et cache/perf restent
   du côté JS — l'analyse statique n'est pas portée dans ce livrable). */
#include "../src/interpreter.hpp"
#include "../src/expr.hpp"
#include "../src/sensors.hpp"
#include <cstdio>
#include <cstring>
#include <functional>
#include <dirent.h>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

struct RunResult {
    SimResult sim;
    std::vector<std::pair<std::string, std::string>> lines;
    std::vector<EngineEvent> events;
};

static RunResult runSourceCtx(const std::string& source, SimContext ctx) {
    ParsedProgram parsed = parseProgram(source);
    SimResult res = Simulate(parsed.program, std::move(ctx));
    RunResult out;
    out.lines = res.state.lines;
    out.events = res.state.events;
    out.sim = std::move(res);
    return out;
}
static RunResult runSource(const std::string& source, std::vector<Message> inbox = {}) {
    SimContext ctx;
    ctx.fakeInbox = std::move(inbox);
    return runSourceCtx(source, std::move(ctx));
}

static std::vector<std::string> outputs(const RunResult& r) {
    std::vector<std::string> v;
    for (const auto& [t, text] : r.lines) if (t == "out" || t == "tx") v.push_back(text);
    return v;
}
static bool linesContain(const RunResult& r, const std::string& needle) {
    for (const auto& [t, text] : r.lines) if (text.find(needle) != std::string::npos) return true;
    return false;
}
static bool anyLineMatches(const RunResult& r, const char prefix[]) {
    for (const auto& [t, text] : r.lines) if (text.rfind(prefix, 0) == 0) return true;
    return false;
}
static bool eventsContain(const RunResult& r, const std::string& type) {
    for (const auto& e : r.events) if (e.type == type) return true;
    return false;
}
static bool eventDataEquals(const EngineEvent& e, const std::string& key, const std::string& value) {
    auto it = e.data.find(key); return it != e.data.end() && it->second == value;
}
static double evalAsNumber(const std::string& src, std::vector<std::pair<std::string, double>> vars = {}) {
    RuntimeState st;
    for (auto& [k, v] : vars) st.vars[k] = Value{ v };
    return num(evaluate(src, st));
}
static std::vector<std::string> listPrograms(const char* dir) {
    std::vector<std::string> out;
    DIR* d = opendir(dir);
    if (!d) return out;
    struct dirent* e;
    while ((e = readdir(d))) {
        std::string name = e->d_name;
        std::string full = std::string(dir) + "/" + name;
        if (e->d_type == DT_DIR && name != "." && name != "..") {
            auto sub = listPrograms(full.c_str());
            out.insert(out.end(), sub.begin(), sub.end());
        } else if (name.size() >= 8 && name.compare(name.size() - 8, 8, ".program") == 0) out.push_back(full);
    }
    closedir(d);
    return out;
}
static std::string readFile(const std::string& path, bool& ok) {
    FILE* f = std::fopen(path.c_str(), "rb");
    if (!f) { ok = false; return {}; }
    std::string s; char buf[4096]; size_t n;
    while ((n = std::fread(buf, 1, sizeof buf, f)) > 0) s.append(buf, n);
    std::fclose(f); ok = true; return s;
}

int main() {
    /* ── expressions ── */
    CHECK(evalAsNumber("2 + 3 * 4") == 14);
    CHECK(evalAsNumber("(2 + 3) * 4") == 20);
    CHECK(evalAsNumber("fuel >= 60", {{"fuel", 61.9}}) != 0);
    CHECK(evalAsNumber("temp > 650", {{"temp", 644}}) == 0);
    CHECK(evalAsNumber("10 / 3") == 3.33);
    CHECK(evalAsNumber("simp(12.7)+") == 13);
    CHECK(evalAsNumber("simp(12.7)-") == 12);
    CHECK(evalAsNumber("abs(-15)") == 15);
    CHECK(evalAsNumber("min(3, 7)") == 3);
    CHECK(evalAsNumber("max(3, 7)") == 7);
    CHECK(evalAsNumber("btwn(630, 600, 700)") != 0);
    CHECK(evalAsNumber("btwn(650, 650, 700)") == 0);
    CHECK(evalAsNumber("random(2, 2)") == 2);
    CHECK(evalAsNumber("10 % 3") == 1);

    /* ── conditions ── */
    {
        auto r = runSource("temp = 400\nif temp > 700\n    show \"a\"\nelse if temp > 100\n    show \"b\"\nelse\n    show \"c\"\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] b" }));
    }
    {
        auto r = runSource("engine = off\nif not engine = on\n    then start engine\n");
        CHECK(r.sim.ok);
        int machines = 0;
        for (const auto& e : r.events) if (e.type == "machine" && eventDataEquals(e, "action", "start")) ++machines;
        CHECK(machines == 1);
    }
    {
        auto r = runSource("ask temp\ncheck temp/last_temp\nif dif\n    then log \"delta\"\n");
        CHECK(r.sim.ok);
    }

    /* ── boucles ── */
    {
        auto r = runSource("x = 0\nrepeat (3)\n    x = x + 1\nshow x\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] x = 3" }));
    }
    {
        auto r = runSource("x = 0\nwhile x < 3\n    x = x + 1\nelse\n    show \"fini\"\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] fini" }));
    }
    {
        auto r = runSource("x = 10\nwhile x < 3\n    x = x + 1\nelse\n    show \"fini\"\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] fini" }));
    }
    {
        auto r = runSource("x = 0\nengine = on\nwhile x < 2 and engine = on\n    x = x + 1\nshow x\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] x = 2" }));
    }
    {
        auto r = runSource("x = 0\nalways repeat\n    repeat (5)\n        x = x + 1\n        if x >= 2\n            break\n    stop repeat\nshow x\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] x = 2" }));
    }
    {
        auto r = runSource("x = 0\nsomme = 0\nrepeat (4)\n    x = x + 1\n    if x = 2\n        continue\n    somme = somme + x\nshow somme\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] somme = 8" }));
    }

    /* ── commandes personnalisées ── */
    {
        auto r = runSource("create command carre (n)\n    y = n * n\n    return y\ncarre (4)\nshow result\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] result = 16" }));
    }
    {
        auto r = runSource("create command loi (n)\n    n2 = n * 10\n    return n2\nloi (7)\nshow n2'\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] 70" }));
    }
    {
        auto r = runSource("create command fragile (a)\n    x = 1 / 0\n    show \"jamais affichée\"\nfragile (1)\nshow \"toujours affichée\"\n");
        CHECK(r.sim.ok);
        CHECK(linesContain(r, "toujours affichée"));
    }

    /* ── réseau : approb / confirm / receive / reply ── */
    {
        auto r = runSource("approb engine = on to 166.016.002\nconfirm (5)\nelse\n    send \"NO RESPONSE\"\n");
        CHECK(r.sim.ok);
        CHECK(linesContain(r, "NO RESPONSE"));
    }
    {
        auto r = runSource("approb engine = on to 166.016.002\nconfirm (150)\nelse\n    send \"NO RESPONSE\"\n");
        CHECK(r.sim.ok);
        CHECK(!linesContain(r, "NO RESPONSE"));
    }
    {
        auto r = runSource("receive only wtd (alert) from (166.016.016)\nreply \"DONE\"\n",
            { { "alert", "166.016.016", "TEST ALERTE" } });
        CHECK(r.sim.ok);
        CHECK(linesContain(r, "166.016.016"));
    }

    /* ── attentes & interruptions ── */
    {
        auto r = runSource("wait (30)\nif time => 2\n    then unwait\n");
        CHECK(r.sim.ok);
        CHECK(eventsContain(r, "wait"));
    }
    {
        auto r = runSource("wait (50)\nif alert from 166.016.016\n    ask hull\n",
            { { "alert", "166.016.016", "TEST" } });
        CHECK(linesContain(r, "Command useless at line"));
    }

    /* ── journal ── */
    {
        auto r = runSource("log \"Moteur arrêté\"\nshow log\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r).size() == 1 && outputs(r)[0].find("Moteur arrêté") != std::string::npos);
    }
    {
        auto r = runSource("log \"temp\"\nclear log\nshow log\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r).size() == 1 && outputs(r)[0].find("journal] vide") != std::string::npos);
    }

    /* ── erreurs d'exécution ── */
    {
        auto r = runSource("x = 1\ny = x + variable_absente\n");
        CHECK(!r.sim.ok);
        CHECK(anyLineMatches(r, "Error at line "));
    }

    /* ── parité Notion : ligne plate ── */
    {
        auto r = runSource("a = 4\nb = 5\ncheck a/b\nif dif\nthen send \"DIF\" to 166.016.016\nelse\nsend \"SAME\" to 166.016.016\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "166.016.900 → 166.016.016 : « DIF » (message)" }));
    }
    {
        auto r = runSource("a = 4\nb = 4\ncheck a/b\nif dif\nthen send \"DIF\" to 166.016.016\nelse\nsend \"SAME\" to 166.016.016\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "166.016.900 → 166.016.016 : « SAME » (message)" }));
    }
    {
        auto r = runSource("ask temp\ncheck temp/last_temp\nif dif\nthen send \"DIF\" to 166.016.016\nelse\nsup last_temp\n");
        CHECK(r.sim.ok);
    }
    {
        auto r = runSource("a = 4\nb = 5\ncheck a/b\nif dif\nthen\n    send \"DIF\" to 166.016.016\n");
        CHECK(r.sim.ok);
        CHECK(outputs(r) == (std::vector<std::string>{ "166.016.900 → 166.016.016 : « DIF » (message)" }));
    }
    {
        auto r = runSource("receive only wtd (message)\nif message approb engine = on\n    then engine = on\n    reply \"DONE\"\nif engine = on\n    send \"ONLINE\" to 166.016.002\n",
            { { "message", "166.016.002", "approb engine = on" } });
        CHECK(r.sim.ok);
        bool done = linesContain(r, "« DONE » (message)"), online = linesContain(r, "« ONLINE »");
        CHECK(done);
        CHECK(online);
    }
    {
        auto r = runSource("a = 4\nb = 5\ncheck a/b\nif dif\nthen send \"A\" to 166.016.016\nthen send \"B\" to 166.016.016\n");
        CHECK(!r.sim.ok);                    // pré-vol : « then » en double
        CHECK(outputs(r).empty());
    }
    {
        auto r = runSource("then send \"X\" to 166.016.016\n");
        CHECK(!r.sim.ok);                    // pré-vol : « then » sans hôte
        CHECK(outputs(r).empty());
    }

    /* ── §6/§12 attentes et interruptions temporelles ── */
    {
        auto r = runSource("wait(temp=650)\nif alert from 166.016.016\nthen unwait \"1\"\n",
            { { "alert", "166.016.016", "T" } });
        CHECK(r.sim.ok);
    }
    {
        auto r = runSource("wait(temp=650)\nif time => (2)\nthen stop engine\n");
        CHECK(r.sim.ok);
        bool stop = false;
        for (const auto& e : r.events) if (e.type == "machine" && eventDataEquals(e, "action", "stop")) stop = true;
        CHECK(stop);
    }
    {
        auto r = runSource("engine = off\nwhile engine = on\n    send \"LOOP\" to 166.016.016\nelse\n    send \"DANGER\" to 166.016.016\n");
        int danger = 0;
        for (const auto& [t, text] : r.lines) if (t == "tx" && text.find("DANGER") != std::string::npos) ++danger;
        CHECK(danger == 1);
        (void)r;
    }
    {
        auto r = runSource("if not engine = on\nthen start engine\n");
        CHECK(r.sim.ok);
        bool start = false;
        for (const auto& e : r.events) if (e.type == "machine" && eventDataEquals(e, "action", "start")) start = true;
        CHECK(start);
    }

    /* ── x%/y% power : proportion joystick → puissance ── */
    auto powerEvent = [](const RunResult& r, const std::string& machine) -> std::string {
        for (const auto& e : r.events)
            if (e.type == "machine" && eventDataEquals(e, "action", "power") && eventDataEquals(e, "machine", machine)) {
                auto it = e.data.find("value"); return it != e.data.end() ? it->second : std::string{};
            }
        return {};
    };
    auto joyCtx = [](double x, double y) { SimContext c; c.joystickX = x; c.joystickY = y; return c; };
    {
        auto r = runSourceCtx("ask x\nx% power engine(x')\nshow x'\n", joyCtx(-506, 0));
        CHECK(r.sim.ok);
        CHECK(powerEvent(r, "engine") == "1012");
        CHECK(outputs(r) == (std::vector<std::string>{ "[sortie] 1012" }));
    }
    {
        auto r = runSourceCtx("ask y\ny% power cooler(y')\n", joyCtx(0, 750));
        CHECK(r.sim.ok);
        CHECK(powerEvent(r, "cooler") == "1500");
    }
    {
        auto r = runSourceCtx("y% power engine(y')\n", joyCtx(-506, 0));
        CHECK(powerEvent(r, "engine") == "0");
    }
    {
        auto r = runSourceCtx("x% power engine(x')\n", joyCtx(1000, 0));
        CHECK(r.sim.ok);
        CHECK(powerEvent(r, "engine") == "2000");   // nominale par défaut
    }
    {
        SimContext c = joyCtx(-506, 0); c.nominalPower["engine"] = 4000.0;
        auto r = runSourceCtx("x% power engine(x')\n", std::move(c));
        CHECK(powerEvent(r, "engine") == "2024");   // 4000 × 0.506
    }
    {
        SimContext c = joyCtx(-506, 0); c.nominalPower["*"] = 3000.0;
        auto r = runSourceCtx("x% power cooler(x')\n", std::move(c));
        CHECK(powerEvent(r, "cooler") == "1518");
    }
    {
        SimContext c = joyCtx(-506, 0); c.defaultNominalPower = 1000.0;
        auto r = runSourceCtx("x% power engine(x')\n", std::move(c));
        CHECK(powerEvent(r, "engine") == "506");
    }
    {
        SimContext c = joyCtx(1000, 0); c.nominalPower["shields"] = 800.0;
        auto r = runSourceCtx("x% power shields(s')\n", std::move(c));
        CHECK(powerEvent(r, "shields") == "800");
    }
    {
        /* le capteur x sans drift : lit la position joystick du contexte */
        auto r = runSourceCtx("ask x\nask y\n", joyCtx(-500, 333));
        CHECK(r.sim.ok);
        CHECK(linesContain(r, "[sonde] x ← -500"));
        CHECK(linesContain(r, "[sonde] y ← 333"));
    }

    /* ── grand-finale.program : simulation complète + événements Atelier 3D ── */
    {
        bool okFile = false;
        std::string src = readFile("tests/fixtures/PROPULSION-1/Showcase/grand-finale.program", okFile);
        CHECK(okFile);
        if (okFile) {
            auto r = runSource(src);
            CHECK(r.sim.ok);
            const char* required[] = { "program-start", "cycle", "line", "set", "ask", "machine", "show", "send", "done" };
            for (const char* t : required) CHECK(eventsContain(r, t));
            CHECK(!r.events.empty() && r.events.back().type == "done" && eventDataEquals(r.events.back(), "ok", "1"));
        }
    }

    /* ── les 13 fixtures du seed : parse + simulate sains ── */
    {
        auto files = listPrograms("tests/fixtures");
        CHECK(files.size() == 13);
        for (const auto& f : files) {
            bool okFile = false;
            std::string src = readFile(f, okFile);
            CHECK(okFile);
            if (!okFile) continue;
            auto r = runSource(src);
            if (!r.sim.ok) std::printf("ÉCHEC fixture %s — simulation en échec\n", f.c_str());
            CHECK(r.sim.ok);
        }
    }

    std::printf("\n%d vérifications, %d échec(s)\n", g_checks, g_failures);
    return g_failures == 0 ? 0 : 1;
}
