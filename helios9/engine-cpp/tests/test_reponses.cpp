/* test_reponses.cpp — réponses de Gwenaël aux points HELIOS-9 (02/12/2026).
   - point 12 : « send … frequency (n) » n'attend pas ; le message repart tous les n ticks,
     tant que la boucle qui contient la ligne tourne (au niveau principal : jusqu'au STOP) ;
     relire la ligne dans une boucle ne lance pas un deuxième envoi ;
   - point 25 : « if message approb » répond une seule fois à un message ;
   - point 54 : « send … to network » est refusé à la vérification. */
#include "../src/orchestrator.hpp"
#include "../src/analyzer.hpp"
#include <cstdio>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

static std::vector<long long> ticksOf(const Output& o, const std::string& needle) {
    std::vector<long long> out;
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) out.push_back(l.tick);
    return out;
}
static ComputerSpec real(const std::string& name, const std::string& ip, std::vector<std::string> devices = {}) {
    ComputerSpec s; s.name = name; s.localIp = ip; s.devices = std::move(devices); return s;
}
static void ticks(Orchestrator& o, int n) { for (int i = 0; i < n; ++i) o.tick(); }
static const std::string TX = "166.016.001 → réseau (diffusion) : « a »";

int main() {
    /* ── 12a. la ligne suivante passe tout de suite ; envois à 0, 10, 20… ; le programme reste en marche ── */
    {
        Orchestrator o;
        const int a = o.create("send \"a\" frequency (10)\nshow \"suite\"\n", real("A", "166.016.001"));
        CHECK(o.analysis(a)->ok());
        CHECK(o.start(a));
        ticks(o, 35);
        const Output out = o.takeOutput(a);
        CHECK(ticksOf(out, "suite") == std::vector<long long>({ 0 }));
        CHECK(ticksOf(out, TX) == std::vector<long long>({ 0, 10, 20, 30 }));
        CHECK(o.status(a) == ComputerStatus::Running);
        o.stop(a);
        ticks(o, 20);
        CHECK(ticksOf(o.takeOutput(a), TX).empty());   // STOP : plus rien
    }
    /* ── 12b. dans always repeat : un seul envoi répété (pas un nouveau à chaque tour) ── */
    {
        Orchestrator o;
        const int a = o.create("always repeat\n    send \"a\" frequency (10)\n", real("A", "166.016.001"));
        CHECK(o.start(a));
        ticks(o, 60);
        CHECK(ticksOf(o.takeOutput(a), TX) == std::vector<long long>({ 0, 10, 20, 30, 40, 50 }));
    }
    /* ── 12c. la boucle se termine : l'envoi s'arrête ; le reste du programme continue ── */
    {
        Orchestrator o;
        const int a = o.create("n = 0\nwhile n < 20\n    send \"a\" frequency (5)\n    n = n + 1\n    wait (1)\nshow \"fin\"\nwait (30)\n",
                               real("A", "166.016.001"));
        CHECK(o.analysis(a)->ok());
        CHECK(o.start(a));
        ticks(o, 60);
        const Output out = o.takeOutput(a);
        CHECK(ticksOf(out, TX) == std::vector<long long>({ 0, 5, 10, 15, 20 }));
        CHECK(ticksOf(out, "fin") == std::vector<long long>({ 20 }));   // la boucle finit au tick 20 : plus d envoi après
    }
    /* ── 12d. break arrête l'envoi de la boucle ── */
    {
        Orchestrator o;
        const int a = o.create("n = 0\nalways repeat\n    send \"a\" frequency (4)\n    n = n + 1\n    if n = 9\n        break\nwait (40)\n",
                               real("A", "166.016.001"));
        CHECK(o.analysis(a)->ok());
        CHECK(o.start(a));
        ticks(o, 50);
        CHECK(ticksOf(o.takeOutput(a), TX) == std::vector<long long>({ 0, 4, 8 }));
    }
    /* ── 25. le récepteur de la page répond « DONE » une seule fois par demande ── */
    {
        Orchestrator o;
        const std::string asker = "approb engine = on to 166.016.002\nconfirm (150)\nelse\n    show \"PAS DE RÉPONSE\"\nshow \"suite\"\n";
        const std::string receiver = "always repeat\n    receive only wtd (message)\n    if message approb engine = on\n        then engine = on\n        reply \"DONE\"\n";
        const int a = o.create(asker, real("A", "166.016.001"));
        const int b = o.create(receiver, real("B", "166.016.002", { "engine" }));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 60);
        const Output ob = o.takeOutput(b);
        CHECK(ticksOf(ob, "« DONE »").size() == 1);   // avant : « DONE » à chaque tour
        CHECK(ticksOf(o.takeOutput(a), "confirmation reçue de 166.016.002").size() == 1);
    }
    /* ── 54. « send … to network » est refusé dès la vérification ── */
    {
        AnalyzeContext c;
        const Analysis an = analyzeSource("send \"salut\" to network\n", c);
        bool found = false;
        for (const auto& e : an.errors) if (e.msg.find("« to network » n'existe pas") != std::string::npos) found = true;
        CHECK(found);
        CHECK(analyzeSource("send \"salut\"\n", c).ok());
        CHECK(analyzeSource("send \"salut\" to 166.016.016\n", c).ok());
    }
    std::printf("test_reponses : %d vérifications, %d échec(s)\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}
