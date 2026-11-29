/* test_mesures.cpp — étape G de HELIOS-9 (29/11/2026) : le moteur plus rapide doit donner EXACTEMENT les mêmes
   résultats qu'avant.
   Les mesures ont montré où partait le temps (voir helios9/LISEZMOI.md, étape G) ; quatre changements :
     1. les champs d'un événement : une petite liste (EventData) au lieu d'une table de hachage ;
     2. les nombres écrits avec snprintf au lieu d'un ostringstream (numberToText) ;
     3. les comparaisons sans fabriquer de texte (compareCode / compareValues) ;
     4. les calculs + − × ÷ % lus directement comme nombres (expr.cpp, evalNumber) ;
   et une possibilité nouvelle : ne pas garder les événements (Orchestrator::setEventsKept), ce que fait le jeu.
   Ce fichier vérifie que chacun garde le comportement d'avant (les « références » ci-dessous sont les anciennes
   façons de faire, recopiées telles quelles), puis donne une borne large au temps du pire cas. */
#include "../src/orchestrator.hpp"
#include "../src/expr.hpp"
#include "../src/version.hpp"
#include "../godot/hel_engine.h"
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <sstream>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

/* ── les anciennes façons de faire (avant l'étape G), pour comparer ── */
static std::string ancienNumberToText(double v) {
    double n = round2(v);
    std::ostringstream oss;
    if (std::floor(n) == n && std::fabs(n) < 1e15) oss << (long long)n;
    else oss << n;
    return oss.str();
}

static int ancienCompareOp(const std::string& opIn, const Value& l, const Value& r) {
    std::string op = lowerText(opIn);
    if (op == "=>") op = ">=";
    else if (op == "=<") op = "<=";
    else if (op == "dif") op = "!=";
    bool bothStrings = isString(l) && isString(r);
    auto isNumStr = [](const std::string& s) {
        if (s.empty()) return false;
        for (char c : s) if (!(std::isdigit((unsigned char)c) || c == '.' || c == '-')) return false;
        return true;
    };
    if (bothStrings && !isNumStr(trimText(asString(l))) && !isNumStr(trimText(asString(r)))) {
        if (op == "=" || op == "==") return asString(l) == asString(r) ? 1 : 0;
        if (op == "!=") return asString(l) != asString(r) ? 1 : 0;
        return 0;
    }
    double a = num(l), b = num(r);
    if (op == ">")  return a > b ? 1 : 0;
    if (op == "<")  return a < b ? 1 : 0;
    if (op == ">=") return a >= b ? 1 : 0;
    if (op == "<=") return a <= b ? 1 : 0;
    if (op == "=" || op == "==") return round2(a) == round2(b) ? 1 : 0;
    if (op == "!=") return round2(a) != round2(b) ? 1 : 0;
    return 0;
}

static ComputerSpec reel(const std::string& name, const std::string& ip) {
    ComputerSpec s;
    s.name = name;
    s.localIp = ip;
    for (const char* d : { "nez bas", "nez haut", "queue bas", "queue haut", "engine" }) {
        s.devices.push_back(d);
        s.nominalPower[d] = 6000.0;
    }
    return s;
}

static std::string lignes(const Output& o) {
    std::string out;
    for (const auto& l : o.lines) out += "[" + l.type + " t=" + std::to_string(l.tick) + "] " + l.text + "\n";
    return out;
}

/** Calcule une expression dans un état neuf (mode TEST), renvoie texte de la valeur ou « ERR:message ». */
static std::string calcul(const std::string& src, RuntimeState& st) {
    st.err.reset();
    const Value v = evaluate(src, st);
    if (st.err) return "ERR:" + st.err->message;
    return (isNumber(v) ? "n:" : "s:") + valueToText(v);
}

int main() {
    /* ═══ 1. EventData : se lit comme l'ancienne table ═══ */
    {
        EventData d{ { "name", "n" }, { "value", "3" } };
        CHECK(d.size() == 2);
        CHECK(d.count("name") == 1 && d.count("rien") == 0);
        CHECK(d.find("value") != d.end() && d.find("value")->second == "3");
        CHECK(d.at("name") == "n");
        CHECK(d.at("absent").empty());          // pas d'exception : un texte vide
        d["testLimit"] = "1";                    // ajout (comme interpreter.cpp et orchestrator.cpp)
        CHECK(d.size() == 3 && d.at("testLimit") == "1");
        d["value"] = "4";                        // remplacement, pas de doublon
        CHECK(d.size() == 3 && d.at("value") == "4");
        EventData doublon{ { "k", "premier" }, { "k", "second" } };   // comme une table : le premier gagne
        CHECK(doublon.size() == 1 && doublon.at("k") == "premier");
        std::string ordre;
        for (const auto& [k, v] : d) ordre += k + "=" + v + ";";
        CHECK(ordre == "name=n;value=4;testLimit=1;");   // l'ordre d'écriture (le JSON les trie de toute façon)
        EventData vide;
        CHECK(vide.empty() && vide.begin() == vide.end());
    }

    /* ═══ 2. numberToText : exactement comme l'ostringstream d'avant ═══ */
    {
        const double valeurs[] = { 0, -0.0, 1, -1, 0.1 + 0.2, 10.0 / 3, 2.5, -2.5, 1e6, 123456, 1234567, 12345678.9,
                                   1e14, 1e15, 1e15 + 1, 1e16, 1e20, -1e20, 1e300, 0.004, 0.005, 0.015, 0.125, -0.005,
                                   999999.995, 1e-7, 3.14159, 299792458, 6.674e-11, 1.0 / 0.0, -1.0 / 0.0,
                                   std::nan(""), 7.5e5, 65535.5, 0.01, 99.99, 100.001 };
        int differences = 0;
        for (double v : valeurs) if (numberToText(v) != ancienNumberToText(v)) {
            ++differences;
            std::printf("  numberToText(%.17g) : « %s » au lieu de « %s »\n", v, numberToText(v).c_str(), ancienNumberToText(v).c_str());
        }
        /* et 20 000 nombres au hasard, de toutes les tailles */
        uint64_t s = 12345;
        for (int i = 0; i < 20000; ++i) {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17;
            const double mant = (double)(s % 2000001) / 1000.0 - 1000.0;
            const int expo = (int)((s >> 32) % 31) - 12;
            const double v = mant * std::pow(10.0, expo);
            if (numberToText(v) != ancienNumberToText(v)) ++differences;
        }
        CHECK(differences == 0);
        CHECK(numberToText(0.1 + 0.2) == "0.3");
        CHECK(numberToText(1e20) == "1e+20");
    }

    /* ═══ 3. compareOp : mêmes réponses pour tous les comparateurs et toutes sortes de valeurs ═══ */
    {
        const char* ops[] = { ">", "<", ">=", "<=", "=", "==", "!=", "dif", "DIF", "Dif", "=>", "=<", "<>", "", "≥", "=!" };
        const Value vals[] = { Value{ 0.0 }, Value{ 1.0 }, Value{ -1.0 }, Value{ 2.004 }, Value{ 2.001 }, Value{ std::string("2") },
                               Value{ std::string(" 2 ") }, Value{ std::string("abc") }, Value{ std::string("abd") },
                               Value{ std::string("on") }, Value{ std::string("off") }, Value{ std::string("") },
                               Value{ std::string("-3.5") }, Value{ std::string("1e3") } };
        int differences = 0, total = 0;
        for (const char* op : ops)
            for (const auto& a : vals)
                for (const auto& b : vals) {
                    ++total;
                    if (compareOp(op, a, b) != ancienCompareOp(op, a, b)) ++differences;
                }
        CHECK(total == 16 * 14 * 14);
        CHECK(differences == 0);
        CHECK(compareCode("=>") == CMP_GE && compareCode("DIF") == CMP_NE && compareCode("<>") == CMP_NONE);
    }

    /* ═══ 4. calculs : chemin rapide = mêmes valeurs, même première erreur, mêmes messages ═══ */
    {
        RuntimeState st;
        st.testMode = true;
        st.vars["n"] = Value{ 4.0 };
        st.vars["t"] = Value{ std::string("12") };
        st.vars["mot"] = Value{ std::string("abc") };
        st.vars["s"] = std::nullopt;   // supprimée par sup
        st.elapsedTicks = 90;
        CHECK(calcul("n + 1", st) == "n:5");
        CHECK(calcul("n * 3 - 2", st) == "n:10");
        CHECK(calcul("(1 + 2) * (3 - 4) / 7", st) == "n:-0.43");
        CHECK(calcul("10 - 2 - 3", st) == "n:5");                 // de gauche à droite
        CHECK(calcul("0.1 + 0.2", st) == "n:0.3");
        CHECK(calcul("t + 1", st) == "n:13");                     // texte numérique dans un calcul
        CHECK(calcul("mot * 2", st) == "n:0");                    // texte non numérique = 0 (comme avant)
        CHECK(calcul("time + 1", st) == "n:91");                  // ticks écoulés
        CHECK(calcul("5 / 0", st) == "ERR:Division par zéro");
        CHECK(calcul("5 % 0", st) == "ERR:Division par zéro");
        CHECK(calcul("s + 1", st).rfind("ERR:Variable « s » supprimée", 0) == 0);
        CHECK(calcul("inconnue + 1", st) == "ERR:Variable « inconnue » non définie");
        CHECK(calcul("1 + inconnue", st) == "ERR:Variable « inconnue » non définie");
        CHECK(calcul("a1 / 0 + b2", st) == "ERR:Variable « a1 » non définie");   // la première erreur gagne (gauche)
        CHECK(calcul("1 / 0 + b2", st) == "ERR:Division par zéro");
        CHECK(calcul("7.5 % 2", st) == "n:1.5");
        CHECK(calcul("-5 % 3", st) == "n:-2");
        CHECK(calcul("1 = 1", st) == "n:1");
        CHECK(calcul("2 = 2.001", st) == "n:1");                  // arrondi à 2 décimales, comme avant
        CHECK(calcul("\"a\" = \"a\"", st) == "n:1");
        CHECK(calcul("n > 3 and n < 5", st) == "n:1");
    }

    /* ═══ 5. setEventsKept(false) : plus d'événements, et RIEN d'autre ne change ═══ */
    {
        const std::string prog =
            "n = 0\n"
            "always repeat\n"
            "    ask y\n"
            "    n = n + 1\n"
            "    if y > 0\n"
            "        start nez bas\n"
            "        y% power nez bas (y')\n"
            "    else\n"
            "        stop nez bas\n"
            "    if n = 3\n"
            "        show \"trois\"\n"
            "    send \"RAS\" to 166.016.002\n";
        const std::string ecoute = "always repeat\n    receive\n";
        std::string sorties[2], appareils[2];
        size_t evenements[2] = { 0, 0 };
        for (int k = 0; k < 2; ++k) {
            Orchestrator o;
            o.setEventsKept(k == 0);
            CHECK(o.eventsKept() == (k == 0));
            const int a = o.create(prog, reel("A", "166.016.001"));
            const int b = o.create(ecoute, reel("B", "166.016.002"));
            CHECK(o.start(a) && o.start(b));
            for (int t = 0; t < 12; ++t) {
                Inputs in;
                in.joystickY = t % 4 < 2 ? 500.0 : -300.0;
                o.updateInputs(0, in);
                o.tick();
                Output oa = o.takeOutput(a), ob = o.takeOutput(b);
                sorties[k] += lignes(oa) + lignes(ob);
                evenements[k] += oa.events.size() + ob.events.size();
                appareils[k] += o.devicesJson(a) + "\n";
            }
        }
        std::printf("  événements gardés : %zu (puis 0 sans)\n", evenements[0]);
        CHECK(evenements[0] > 50);
        CHECK(evenements[1] == 0);
        CHECK(sorties[0] == sorties[1]);       // mêmes lignes, au même tick
        CHECK(appareils[0] == appareils[1]);   // mêmes appareils, mêmes puissances
        CHECK(sorties[0].find("trois") != std::string::npos && sorties[0].find("← message de 166.016.001") != std::string::npos);
    }
    /* ── 5b. couper les événements pendant que ça tourne, puis les remettre ── */
    {
        Orchestrator o;
        const int a = o.create("always repeat\n    n = 1\n", reel("A", "166.016.001"));
        CHECK(o.start(a));
        o.tick();
        o.setEventsKept(false);                 // les événements pas encore lus sont jetés
        CHECK(o.takeOutput(a).events.empty());
        o.tick();
        CHECK(o.takeOutput(a).events.empty());
        o.setEventsKept(true);
        o.tick();
        CHECK(!o.takeOutput(a).events.empty());
        CHECK(o.status(a) == ComputerStatus::Running);
    }
    /* ── 5c. le TEST d'un programme refusé garde ses lignes d'erreur, même sans événements ── */
    {
        Orchestrator o;
        o.setEventsKept(false);
        const int a = o.create("start moteur imaginaire\n", reel("A", "166.016.001"));
        CHECK(!o.start(a));
        const std::string l = lignes(o.takeOutput(a));
        CHECK(l.find("moteur imaginaire") != std::string::npos && l.find("Programme refusé") != std::string::npos);
    }

    /* ═══ 6. budget : un calcul sans fin prend son budget, pas plus, et reprend au tick suivant ═══ */
    {
        Orchestrator o;
        o.setEventsKept(false);
        ComputerSpec s = reel("A", "166.016.001");
        const int a = o.create("n = 0\nwhile 1 = 1\n    n = n + 1\n    x = n * 3 - 2\n", s);
        CHECK(o.start(a));
        o.tick();
        const long long apres1 = o.state(a)->steps;
        o.tick();
        const long long apres2 = o.state(a)->steps;
        /* 1000 = budget : 1 pour « n = 0 », puis 3 par tour (le tour de boucle + 2 lignes) */
        CHECK(apres1 > 600 && apres1 <= DEFAULT_BUDGET);
        CHECK(apres2 - apres1 > 600 && apres2 - apres1 <= DEFAULT_BUDGET);
        CHECK(o.status(a) == ComputerStatus::Running);
    }

    /* ═══ 7. le pire cas mesuré à l'étape C (100 ordinateurs qui calculent sans fin) tient dans un tick ═══
       Avant l'étape G : 25,6 ms par tick dans le cloud (événements gardés), plus que les 16,7 ms d'un tick.
       Borne large (le cloud a des à-coups) : la moyenne sur 30 ticks doit rester sous 16,7 ms. */
    {
        Orchestrator o;
        o.setEventsKept(false);
        std::vector<int> ids;
        for (int k = 0; k < 100; ++k) {
            char ip[32];
            std::snprintf(ip, sizeof ip, "166.016.%03d", k + 1);
            const int id = o.create("n = 0\nwhile 1 = 1\n    n = n + 1\n    x = n * 3 - 2\n", reel("ordi", ip));
            o.start(id);
            ids.push_back(id);
        }
        o.tick();   // premier tick à part (mise en route)
        const auto t0 = std::chrono::steady_clock::now();
        for (int t = 0; t < 30; ++t) { o.tick(); for (int id : ids) o.takeOutput(id); }
        const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count() / 30.0;
        std::printf("  pire cas (100 ordinateurs qui calculent sans fin) : %.2f ms par tick\n", ms);
        CHECK(ms < 16.7);
    }

    /* ═══ 8. version ═══ */
    CHECK(std::string(hel_engine_version()) == HEL_ENGINE_VERSION);
    CHECK(std::string(HEL_ENGINE_VERSION) == "hel-engine 0.15.0-cpp");

    std::printf("test_mesures : %d vérifications, %d échec(s)\n", g_checks, g_failures);
    return g_failures == 0 ? 0 : 1;
}
