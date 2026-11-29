/* test_pas_a_pas.cpp — étape C de HELIOS-9 (29/11/2026).
   - le moteur PAS À PAS (executor.hpp) : always repeat tourne vraiment sans fin, wait attend
     vraiment, tout reprend au tick suivant là où c'était arrêté, budget d'instructions par tick ;
   - le mode réel : les sondes, le joystick et les touches viennent du jeu, rien n'est inventé ;
   - le CHEF D'ORCHESTRE (orchestrator.hpp) : plusieurs ordinateurs, chacun son contexte,
     create / start / update_inputs / tick / pause / resume / stop / destroy ;
   - le TEST : même moteur, appareils simulés, durée bornée ;
   - l'ABI C : hel_engine_run_ex3 et hel_orch_*. */
#include "../src/executor.hpp"
#include "../src/interpreter.hpp"
#include "../src/orchestrator.hpp"
#include "../src/parser.hpp"
#include "../godot/hel_engine.h"
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

/* Un ordinateur seul, avec son moteur pas à pas. */
struct Run {
    ParsedProgram parsed;
    std::unique_ptr<Executor> ex;
    explicit Run(const std::string& src, ExecConfig cfg = {}) : parsed(parseProgram(src)) {
        ex = std::make_unique<Executor>(parsed.program, cfg);
        ex->begin();
    }
    void ticks(long long n) { for (long long i = 0; i < n; ++i) ex->runTick(); }
    RuntimeState& st() { return ex->state(); }
    /* ticks où une ligne contenant « needle » a été écrite */
    std::vector<long long> at(const std::string& needle) {
        std::vector<long long> out;
        for (size_t i = 0; i < st().lines.size(); ++i)
            if (st().lines[i].second.find(needle) != std::string::npos) out.push_back(st().lineTicks[i]);
        return out;
    }
    int count(const std::string& needle) { return (int)at(needle).size(); }
    double var(const std::string& name) {
        auto it = st().vars.find(name);
        return it != st().vars.end() && it->second ? num(*it->second) : -1;
    }
};
static ExecConfig realMode() { ExecConfig c; c.testMode = false; return c; }

static bool outputHas(const Output& o, const std::string& needle) {
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) return true;
    return false;
}
static int outputCount(const Output& o, const std::string& needle) {
    int n = 0;
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) ++n;
    return n;
}
/* valeurs des puissances envoyées à un appareil (événements « machine », action power) */
static std::vector<std::string> powers(const Output& o, const std::string& machine) {
    std::vector<std::string> out;
    for (const auto& e : o.events) {
        if (e.type != "machine") continue;
        auto a = e.data.find("action"), m = e.data.find("machine"), v = e.data.find("value");
        if (a != e.data.end() && a->second == "power" && m != e.data.end() && m->second == machine && v != e.data.end()) out.push_back(v->second);
    }
    return out;
}

int main() {
    /* ── 1. always repeat tourne vraiment sans fin, un tour par tick ── */
    {
        Run r("always repeat\n    show \"tour\"\n");
        r.ticks(10);
        const size_t depth = r.ex->frameCount();
        r.ticks(990);
        CHECK(r.count("tour") == 1000);
        CHECK(r.at("tour").front() == 0 && r.at("tour").back() == 999);   // le premier tick est le tick 0
        CHECK(r.ex->status() == ExecStatus::Running);
        CHECK(r.ex->frameCount() == depth);          // la pile ne grandit pas : rien ne s'accumule
        CHECK(r.ex->tick() == 1000);
    }
    /* ── 2. always repeat frequency (n) : un tour tous les n ticks ── */
    {
        Run r("always repeat frequency (30)\n    show \"tour\"\n");
        r.ticks(120);
        const std::vector<long long> expected = { 0, 30, 60, 90 };
        CHECK(r.at("tour") == expected);
    }
    /* ── 3. wait (n) attend vraiment, sans limite de 5000 ticks ── */
    {
        Run r("show \"avant\"\nwait (120)\nshow \"après\"\n");
        r.ticks(100);
        CHECK(r.count("avant") == 1 && r.count("après") == 0);
        CHECK(r.ex->status() == ExecStatus::Running);
        r.ticks(30);
        CHECK(r.at("après") == std::vector<long long>{ 120 });
        CHECK(r.ex->status() == ExecStatus::Finished);
    }
    {
        Run r("wait (20000)\nshow \"enfin\"\n");
        r.ticks(20000);
        CHECK(r.count("enfin") == 0);
        r.ticks(1);
        CHECK(r.at("enfin") == std::vector<long long>{ 20000 });
    }
    /* ── 4. une boucle repeat avec un wait dedans : les tours s'étalent dans le temps ── */
    {
        Run r("n = 0\nrepeat (3)\n    n = n + 1\n    wait (60)\nshow n\n");
        r.ticks(61);
        CHECK(r.var("n") == 2);
        r.ticks(200);
        CHECK(r.at("n = 3") == std::vector<long long>{ 180 });
    }
    /* ── 5. mode réel : wait (condition) suit la sonde donnée par le jeu à chaque tick ── */
    {
        Run r("wait (temp > 600)\nshow \"chaud\"\n", realMode());
        r.ex->setSensor("temp", 500);
        r.ticks(50);
        CHECK(r.count("chaud") == 0 && r.ex->status() == ExecStatus::Running);
        r.ex->setSensor("temp", 650);
        r.ticks(1);
        CHECK(r.at("chaud") == std::vector<long long>{ 50 });
    }
    /* ── 6. interruption : un message arrive pendant l'attente → unwait ── */
    {
        Run r("wait (temp > 600)\nif alert from 166.016.016\nthen unwait\nshow \"fin\"\n", realMode());
        r.ex->setSensor("temp", 20);
        r.ticks(30);
        CHECK(r.count("fin") == 0);
        r.ex->deliver(Message{ "alert", "166.016.016", "" });
        r.ticks(2);
        CHECK(r.count("fin") == 1);
        CHECK(r.ex->status() == ExecStatus::Finished);
    }
    /* ── 7. break dans always repeat, sur plusieurs ticks ── */
    {
        Run r("n = 0\nalways repeat\n    n = n + 1\n    if n = 5\n    then break\nshow n\n");
        r.ticks(10);
        CHECK(r.at("n = 5") == std::vector<long long>{ 4 });
        CHECK(r.ex->status() == ExecStatus::Finished);
    }
    /* ── 8. commande personnalisée qui attend : l'appel reprend au bon endroit ── */
    {
        Run r("create command clignote (t)\n    show \"on\"\n    wait (10)\n    show \"off\"\nclignote (1)\nshow \"fini\"\n");
        r.ticks(20);
        CHECK(r.at("on") == std::vector<long long>{ 0 });
        CHECK(r.at("off") == std::vector<long long>{ 10 });
        CHECK(r.at("fini") == std::vector<long long>{ 10 });
    }
    /* ── 9. erreur pendant une commande personnalisée : la commande s'arrête, le programme continue ── */
    {
        Run r("create command lire ()\n    ask temp\n    show \"jamais\"\nlire ()\nshow \"après\"\n", realMode());
        r.ticks(3);
        CHECK(r.count("Error at line 2: Composant « temp » indisponible") == 1);
        CHECK(r.count("jamais") == 0);
        CHECK(r.count("après") == 1);
    }
    /* ── 10. erreur hors commande : le programme s'arrête (mode réel, sonde absente) ── */
    {
        Run r("always repeat\n    ask temp\n    show temp\n", realMode());
        r.ticks(5);
        CHECK(r.count("Error at line 2") == 1);
        CHECK(r.ex->status() == ExecStatus::Failed);
        CHECK(r.ex->tick() == 1);   // plus aucun tick joué ensuite
    }
    /* ── 11. budget : une boucle sans attente ne bloque pas le jeu, elle continue au tick suivant ── */
    {
        ExecConfig c; c.budget = 100;
        Run r("n = 0\nwhile 1 = 1\n    n = n + 1\n", c);
        r.ticks(1);
        const double n1 = r.var("n");
        CHECK(n1 > 0 && n1 <= 100);
        r.ticks(1);
        CHECK(r.var("n") > n1 && r.var("n") <= 2 * n1 + 1);
        CHECK(r.ex->status() == ExecStatus::Running);
    }
    /* ── 12. mode réel : touche tenue (while "c" pressed), donnée par le jeu ── */
    {
        Run r("while \"c\" pressed\n    show \"c tenu\"\nshow \"lâché\"\n", realMode());
        r.ex->setKeysDown({ "c" });
        r.ticks(5);
        CHECK(r.count("c tenu") == 5 && r.count("lâché") == 0);
        r.ex->setKeysDown({});
        r.ticks(2);
        CHECK(r.count("c tenu") == 5 && r.count("lâché") == 1);
    }
    /* ── 13. mode réel : puissance sans nominale donnée par le jeu = erreur (rien d'inventé) ── */
    {
        Run r("ask x\nx% power engine (x')\n", realMode());
        r.ex->setJoystick(300, 0);
        r.ticks(1);
        CHECK(r.count("Error at line 2: Appareil « engine » : sa puissance nominale n'est pas donnée par le jeu") == 1);
    }
    {
        ExecConfig c = realMode(); c.nominalPower["engine"] = 4000;
        Run r("ask x\nx% power engine (x')\nshow x'\n", c);
        r.ex->setJoystick(300, 0);
        r.ticks(1);
        CHECK(r.count("1200") >= 1);
    }

    /* ═══ le chef d'orchestre ═══ */
    /* ── 14. cycle de vie complet ── */
    {
        Orchestrator o;
        ComputerSpec spec; spec.name = "bord";
        const int id = o.create("always repeat\n    show \"bip\"\n", spec);
        CHECK(id > 0 && o.exists(id) && o.status(id) == ComputerStatus::Created);
        o.tick();
        CHECK(outputCount(o.takeOutput(id), "bip") == 0);        // pas lancé : rien ne tourne
        CHECK(o.start(id));
        CHECK(!o.start(id));                                     // déjà en marche
        for (int i = 0; i < 10; ++i) o.tick();
        CHECK(outputCount(o.takeOutput(id), "bip") == 10);
        CHECK(o.pause(id) && o.status(id) == ComputerStatus::Paused);
        for (int i = 0; i < 20; ++i) o.tick();
        CHECK(outputCount(o.takeOutput(id), "bip") == 0);        // en pause : figé
        CHECK(o.computerTicks(id) == 10);
        CHECK(o.resume(id) && o.status(id) == ComputerStatus::Running);
        for (int i = 0; i < 5; ++i) o.tick();
        Output out = o.takeOutput(id);
        CHECK(outputCount(out, "bip") == 5);
        CHECK(!out.lines.empty() && out.lines.back().tick == 14);
        CHECK(o.stop(id) && o.status(id) == ComputerStatus::Stopped);
        for (int i = 0; i < 5; ++i) o.tick();
        CHECK(o.takeOutput(id).lines.empty());                    // STOP : plus rien ne sort
        CHECK(o.start(id));                                       // relancé depuis le début
        o.tick();
        out = o.takeOutput(id);
        CHECK(outputCount(out, "bip") == 1 && out.lines.back().tick == 0);
        CHECK(o.destroy(id) && !o.exists(id) && o.count() == 0);
        CHECK(!o.start(id) && !o.pause(id) && !o.destroy(id));
        CHECK(o.ticks() == 42);
    }
    /* ── 15. un programme faux est refusé : rien ne tourne ── */
    {
        Orchestrator o;
        const int id = o.create("always repeat\n    blabla\n", ComputerSpec{});
        CHECK(!o.analysis(id)->ok());
        CHECK(!o.start(id) && o.status(id) == ComputerStatus::Refused);
        o.tick();
        const Output out = o.takeOutput(id);
        CHECK(outputHas(out, "Error at line 2"));
        CHECK(outputHas(out, "Programme refusé"));
        CHECK(o.statusJson(id).find("\"status\":\"refusé\"") != std::string::npos);
    }
    /* ── 16. plusieurs ordinateurs, chacun son contexte ; une erreur chez l'un n'arrête pas l'autre ── */
    {
        Orchestrator o;
        ComputerSpec a; a.name = "A";
        ComputerSpec b; b.name = "B";
        const int ia = o.create("n = 0\nalways repeat\n    n = n + 1\n", a);
        const int ib = o.create("n = 100\nalways repeat frequency (2)\n    n = n + 1\n    ask temp\n", b);
        CHECK(o.start(ia) && o.start(ib));
        for (int i = 0; i < 10; ++i) o.tick();
        CHECK(num(*o.state(ia)->vars.at("n")) == 10);
        CHECK(o.status(ib) == ComputerStatus::Failed);             // mode réel : pas de sonde temp → erreur
        CHECK(num(*o.state(ib)->vars.at("n")) == 101);
        CHECK(o.status(ia) == ComputerStatus::Running);
        CHECK(outputHas(o.takeOutput(ib), "Composant « temp » indisponible"));
        CHECK(o.ids() == std::vector<int>({ ia, ib }));
    }
    /* ── 17. le joystick change à chaque tick : la puissance suit ── */
    {
        Orchestrator o;
        ComputerSpec spec; spec.nominalPower["engine 2"] = 4000; spec.devices = { "engine 2" };
        const int id = o.create("always repeat\n    ask x\n    x% power engine 2 (x')\n", spec);
        CHECK(o.analysis(id)->ok());
        CHECK(o.start(id));
        const double sticks[] = { 250, 1000, -500, 0 };
        for (double s : sticks) { Inputs in; in.joystickX = s; o.updateInputs(id, in); o.tick(); }
        const std::vector<std::string> expected = { "1000", "4000", "2000", "0" };
        CHECK(powers(o.takeOutput(id), "engine 2") == expected);
    }
    /* ── 18. sondes et touches données par le jeu (update_inputs, id 0 = tous) ── */
    {
        Orchestrator o;
        const int id = o.create("always repeat\n    ask temp\n    if temp > 600\n    then show \"chaud\"\n", ComputerSpec{});
        CHECK(o.start(id));
        Inputs in; in.sensors["temp"] = 20;
        o.updateInputs(0, in);
        o.tick(); o.tick();
        CHECK(outputCount(o.takeOutput(id), "chaud") == 0);
        in.sensors["temp"] = 700;
        o.updateInputs(0, in);
        o.tick();
        CHECK(outputCount(o.takeOutput(id), "chaud") == 1);
    }
    /* ── 19. TEST : même moteur, sondes simulées, durée bornée ── */
    {
        Orchestrator o;
        ComputerSpec spec; spec.testMode = true; spec.testTicks = 100; spec.traceLines = true;
        const int id = o.create("always repeat\n    ask temp\n    show temp\n", spec);
        CHECK(o.start(id));
        Inputs in; in.sensors["temp"] = 9999;                       // ignoré en TEST : les sondes restent simulées
        o.updateInputs(id, in);
        for (int i = 0; i < 150; ++i) o.tick();
        CHECK(o.status(id) == ComputerStatus::Finished);
        CHECK(o.computerTicks(id) == 100);
        const Output out = o.takeOutput(id);
        CHECK(outputHas(out, "TEST arrêté après 100 ticks"));
        CHECK(!outputHas(out, "9999"));
        CHECK(o.statusJson(id).find("\"testLimit\":true") != std::string::npos);
    }
    /* ── 20. Simulate (bouton TEST) : always repeat tourne pendant toute la durée du TEST ── */
    {
        ParsedProgram p = parseProgram("always repeat\n    show \"tour\"\n");
        SimContext c; c.maxTicks = 120;
        const SimResult r = Simulate(p.program, c);
        int tours = 0;
        for (const auto& l : r.state.lines) if (l.second == "[sortie] tour") ++tours;
        CHECK(tours == 120);
        CHECK(r.ok && r.testLimit && r.ticks == 120);
    }
    /* ── 21. le TEST est rejouable (même graine → même sortie) ── */
    {
        ParsedProgram p = parseProgram("always repeat frequency (5)\n    ask temp\n    show temp\n");
        const SimResult r1 = Simulate(p.program, SimContext{});
        const SimResult r2 = Simulate(p.program, SimContext{});
        CHECK(r1.state.lines == r2.state.lines);
        CHECK(r1.state.lines.size() > 100);
    }
    /* ── 22. ABI C ── */
    {
        const char* j = hel_engine_run_ex3("always repeat\n    show \"t\"\n", 42, "", "", 0, 0, 0, "", 60);
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s.find("\"ticks\":60") != std::string::npos);
        CHECK(s.find("\"testLimit\":true") != std::string::npos);
        CHECK(s.find("\"tick\":59") != std::string::npos);

        const int orch = hel_orch_new();
        CHECK(orch > 0);
        const int id = hel_orch_create(orch, "always repeat\n    ask x\n    x% power engine 2 (x')\n", "bord", "", 0, 0, 0, 0, "engine 2=3000");
        CHECK(id > 0);
        CHECK(hel_orch_start(orch, id) == 1);
        CHECK(hel_orch_update_inputs(orch, id, 500, 0, "temp=20", "") == 1);
        hel_orch_tick(orch, 3);
        const char* out = hel_orch_output(orch, id);
        const std::string so = out;
        hel_engine_free(out);
        CHECK(so.find("\"status\":\"en marche\"") != std::string::npos);
        CHECK(so.find("\"ticks\":3") != std::string::npos);
        CHECK(so.find("ENGINE 2 → POWER 1500") != std::string::npos);
        const char* st = hel_orch_status(orch, id);
        CHECK(std::string(st).find("\"name\":\"bord\"") != std::string::npos);
        hel_engine_free(st);
        CHECK(hel_orch_pause(orch, id) == 1 && hel_orch_resume(orch, id) == 1);
        CHECK(hel_orch_stop(orch, id) == 1 && hel_orch_destroy(orch, id) == 1);
        CHECK(hel_orch_start(orch, id) == 0);
        hel_orch_free(orch);
        CHECK(hel_orch_start(orch, 1) == 0 && hel_orch_create(orch, "", "", "", 0, 0, 0, 0, "") == 0);
    }

    std::printf("\n%d vérifications (moteur pas à pas et chef d'orchestre), %d échec(s)\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}
