/* test_branchement.cpp — étape E de HELIOS-9 (29/11/2026) : ce dont le JEU a besoin pour brancher le moteur.
   - programDevices : la liste des appareils qu'un programme commande (le jeu sort ces propulseurs de sa
     répartition automatique des poussées : aucune compensation automatique) ;
   - le chemin complet du jeu : machine décrite par le jeu, UPLOAD, joystick à chaque tick, état des
     appareils lu après chaque tick (comme scripts/helios9/ordinateurs_bord.gd) ;
   - l'ABI C hel_orch_program_devices et la version (0.16.0-cpp depuis l'étape G). */
#include "../src/orchestrator.hpp"
#include "../src/analyzer.hpp"
#include "../godot/hel_engine.h"
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

static ComputerSpec reel(const std::vector<std::string>& devices, double nominal = 6000.0) {
    ComputerSpec s;
    s.name = "ordinateur de bord";
    s.devices = devices;
    for (const auto& d : devices) s.nominalPower[d] = nominal;
    return s;
}

using Names = std::vector<std::string>;

/* « "name":"X","state":"on","power":3000 » → vrai si on trouve ce morceau dans devicesJson. */
static bool deviceIs(const std::string& json, const std::string& name, const std::string& state, const std::string& power) {
    const std::string want = "{\"name\":\"" + name + "\",\"state\":\"" + state + "\",\"power\":" + power;
    return json.find(want) != std::string::npos;
}

int main() {
    const Names table = { "nez bas", "queue haut", "nez haut", "queue bas", "central", "lateral gauche" };

    /* ═══ 1. programDevices : les appareils nommés par le programme ═══ */
    /* ── 1a. dans l'ordre du texte, sans doublon, dans les blocs et les branches ── */
    {
        Orchestrator o;
        const int id = o.create(
            "start nez bas\n"
            "always repeat\n"
            "    ask y\n"
            "    if y > 0\n"
            "        y% power queue haut (y')\n"
            "        start nez bas\n"
            "    else\n"
            "        stop nez haut\n"
            "        y% power queue bas (y')\n",
            reel(table));
        CHECK(o.analysis(id)->ok());
        CHECK(o.programDevices(id) == Names({ "nez bas", "queue haut", "nez haut", "queue bas" }));
    }
    /* ── 1b. toutes les formes qui commandent un appareil ── */
    {
        Orchestrator o;
        const int id = o.create(
            "central = start (on)\n"
            "put power(lateral gauche) to (3000)\n"
            "x% power nez bas (x')\n", reel(table));
        CHECK(o.analysis(id)->ok());
        CHECK(o.programDevices(id) == Names({ "central", "lateral gauche", "nez bas" }));
    }
    /* ── 1c. « appareil = valeur » (exemple Notion « then engine = on ») ; une variable ordinaire n'y est pas ── */
    {
        Orchestrator o;
        const int id = o.create("seuil = 650\ncentral = on\n", reel(table));
        CHECK(o.analysis(id)->ok());
        CHECK(o.programDevices(id) == Names({ "central" }));
    }
    /* ── 1d. dans une commande personnalisée ── */
    {
        Orchestrator o;
        const int id = o.create(
            "create command allumer (etat)\n"
            "    central = start (etat)\n"
            "allumer (on)\n", reel(table));
        CHECK(o.analysis(id)->ok());
        CHECK(o.programDevices(id) == Names({ "central" }));
    }
    /* ── 1e. ce qui ne commande pas un appareil de CET ordinateur : sondes, messages, approb (demande à un autre) ── */
    {
        Orchestrator o;
        const int id = o.create(
            "ask x\n"
            "show x\n"
            "send \"RAS\" to 166.016.016\n"
            "approb central = on to 166.016.002\n", reel(table));
        CHECK(o.analysis(id)->ok());
        CHECK(o.programDevices(id).empty());
    }
    /* ── 1f. un appareil hors table (programme refusé) n'est jamais rendu en mode réel ── */
    {
        Orchestrator o;
        const int id = o.create("start central\nstart truc\n", reel(table));
        CHECK(!o.analysis(id)->ok());
        CHECK(o.programDevices(id) == Names({ "central" }));
    }
    /* ── 1g. ordinateur inconnu : liste vide ── */
    {
        Orchestrator o;
        CHECK(o.programDevices(42).empty());
    }
    /* ── 1h. TEST sans table : le nom est rendu tel quel ── */
    {
        Orchestrator o;
        ComputerSpec t;
        t.testMode = true;
        const int id = o.create("start engine 2\nstop cooler\n", t);
        CHECK(o.programDevices(id) == Names({ "engine 2", "cooler" }));
    }

    /* ═══ 2. Le chemin du jeu : machine, UPLOAD, joystick à chaque tick, état des appareils ═══ */
    {
        const std::string tangage =
            "start nez bas\n"
            "always repeat\n"
            "    ask y\n"
            "    if y > 0\n"
            "        start nez bas\n"
            "        start queue haut\n"
            "        stop nez haut\n"
            "        stop queue bas\n"
            "        y% power nez bas (y')\n"
            "        y% power queue haut (y')\n"
            "    else\n"
            "        start nez haut\n"
            "        start queue bas\n"
            "        stop nez bas\n"
            "        stop queue haut\n"
            "        y% power nez haut (y')\n"
            "        y% power queue bas (y')\n";
        Orchestrator o;
        MachineSpec m;
        m.name = "ordinateur de bord";
        m.devices = table;
        for (const auto& d : table) m.nominalPower[d] = 6000.0;
        const int machine = o.addMachine(m);
        const UploadReport rep = o.upload(UploadRequest{ "tangage.program", tangage, false, machine });
        CHECK(rep.ok);
        CHECK(rep.version == 1);
        CHECK(rep.computers.size() == 1);
        const int id = rep.computers.empty() ? 0 : rep.computers[0];
        CHECK(o.status(id) == ComputerStatus::Running);
        CHECK(o.programDevices(id) == Names({ "nez bas", "queue haut", "nez haut", "queue bas" }));
        /* avant le premier tick : tout est éteint, aucune puissance */
        CHECK(deviceIs(o.devicesJson(id), "nez bas", "off", "null"));
        /* stick poussé à moitié vers le haut */
        Inputs in;
        in.joystickY = 500;
        o.updateInputs(0, in);
        o.tick();
        std::string j = o.devicesJson(id);
        CHECK(deviceIs(j, "nez bas", "on", "3000"));
        CHECK(deviceIs(j, "queue haut", "on", "3000"));
        CHECK(deviceIs(j, "nez haut", "off", "null"));
        CHECK(deviceIs(j, "central", "off", "null"));          // pas nommé : il ne bouge pas
        /* stick à fond vers le bas, au tick suivant */
        in.joystickY = -1000;
        o.updateInputs(0, in);
        o.tick();
        j = o.devicesJson(id);
        CHECK(deviceIs(j, "nez haut", "on", "6000"));
        CHECK(deviceIs(j, "queue bas", "on", "6000"));
        CHECK(deviceIs(j, "nez bas", "off", "3000"));          // éteint ; sa dernière puissance reste (pas de retour automatique)
        /* stick au centre : axe 0 met 0 (comportement à confirmer, gardé tel quel) */
        in.joystickY = 0;
        o.updateInputs(0, in);
        o.tick();
        j = o.devicesJson(id);
        CHECK(deviceIs(j, "nez haut", "on", "0"));
        /* au-delà de 1000, le joystick est borné */
        in.joystickY = 4000;
        o.updateInputs(0, in);
        o.tick();
        CHECK(deviceIs(o.devicesJson(id), "nez bas", "on", "6000"));
        /* STOP : l'ordinateur est arrêté (le jeu rend alors ses propulseurs à la répartition automatique) */
        CHECK(o.stop(id));
        CHECK(o.status(id) == ComputerStatus::Stopped);
        /* nouvel UPLOAD : version 2, le même ordinateur repart du début */
        const UploadReport rep2 = o.upload(UploadRequest{ "tangage.program", tangage, false, machine });
        CHECK(rep2.ok);
        CHECK(rep2.version == 2);
        CHECK(!rep2.computers.empty() && rep2.computers[0] == id);
        CHECK(o.status(id) == ComputerStatus::Running);
        /* un programme faux n'est pas installé, l'ancien continue */
        const UploadReport rep3 = o.upload(UploadRequest{ "tangage.program", "start moteur imaginaire\n", false, machine });
        CHECK(!rep3.ok);
        CHECK(o.installedVersion(machine, "tangage.program") == 2);
        CHECK(o.status(id) == ComputerStatus::Running);
    }

    /* ═══ 3. ABI C ═══ */
    {
        CHECK(std::string(hel_engine_version()) == "hel-engine 0.16.0-cpp");
        const int orch = hel_orch_new();
        const int id = hel_orch_create_ex(orch, "start nez bas\ny% power queue haut (y')\n", "ordinateur de bord", "",
                                          0, 0, 42, 2000.0, "nez bas=6000;queue haut=6000", 1);
        const char* s = hel_orch_program_devices(orch, id);
        CHECK(std::string(s) == "[\"nez bas\",\"queue haut\"]");
        hel_engine_free(s);
        const char* vide = hel_orch_program_devices(orch, 999);
        CHECK(std::string(vide) == "[]");
        hel_engine_free(vide);
        const char* sans = hel_orch_program_devices(12345, 1);
        CHECK(std::string(sans) == "[]");
        hel_engine_free(sans);
        hel_orch_free(orch);
    }

    std::printf("test_branchement : %d vérifications, %d échec(s)\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}
