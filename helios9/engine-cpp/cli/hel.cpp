/* hel — CLI de simulation HEL-Lang (outil de dev / debug / CI).
   Usage : hel run <fichier.program> [--seed N] [--events] [--quiet]
                   [--joystick x,y] [--nominal machine=watts[;machine=watts][*]...] [--default-nominal watts]
                   [--ticks N] [--budget N]
                   (le TEST : le programme est vérifié d'abord, une erreur → rien ne tourne ;
                    puis il tourne pas à pas, en mode TEST, pendant N ticks au plus — 600 par défaut)
           hel orchestre <a.program> [<b.program> …] [--test] [--ticks N] [--joystick x,y]
                   [--nominal "engine=4000;*=2000"] [--appareils "alarm;lights"] [--ip "166.016.001,166.016.002"]
                   [--sensors "temp=650"] [--keys "c"] [--budget N] [--quiet] [--mesure]
                   (plusieurs ordinateurs ensemble, avec le chef d'orchestre, pendant N ticks — 600 par
                    défaut ; sans --test, c'est le mode réel : les sondes et les nominales viennent des
                    options, rien n'est inventé ; --mesure affiche le temps de calcul par tick.
                    Étape D : les ordinateurs se parlent par le réseau ; --ip donne leurs adresses dans
                    l'ordre des fichiers ; en mode réel, seuls les appareils de --nominal et --appareils existent)
           hel check <fichier.program | -> [--devices "a;b 2"] [--appareils "a;b 2"] [--installed "a;b"] [--computer NOM] [--json]
                   (--devices : appareils EN PLUS de la liste de démonstration ; --appareils : LA table du jeu,
                    rien d'autre n'existe — comme dans le jeu, étape D)
                   (vérification seule ; « - » = lire le programme sur l'entrée standard)
           hel parse <fichier.program>
           hel commandes [--json | --markdown]   (la table des commandes, avec l'aide)
   Codes : 0 = ok · 1 = erreur (vérification ou exécution) · 2 = usage/IO */
#include "../src/interpreter.hpp"
#include "../src/parser.hpp"
#include "../src/sensors.hpp"
#include "../src/analyzer.hpp"
#include "../src/commands.hpp"
#include "../src/orchestrator.hpp"
#include <chrono>
#include <iostream>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <cstring>
#include <cstdlib>
#include <cmath>
#include <unordered_map>
#include <algorithm>
#include <vector>

using namespace hel;

static int usage() {
    std::fprintf(stderr, "usage: hel run <fichier.program> [--seed N] [--events] [--quiet] [--ticks N] [--budget N]\n"
                         "       hel orchestre <a.program> [<b.program> ...] [--test] [--ticks N] [--joystick x,y] [--nominal \"a=w;*=w\"] [--appareils \"a;b\"] [--ip \"ip1,ip2\"] [--sensors \"temp=650\"] [--keys \"c\"] [--quiet] [--mesure]\n"
                         "       hel check <fichier.program | -> [--devices \"a;b\"] [--appareils \"a;b\"] [--installed \"a;b\"] [--computer NOM] [--json]\n"
                         "       hel parse <fichier.program>\n"
                         "       hel commandes [--json | --markdown]\n");
    return 2;
}
static bool readFile(const char* path, std::string& out) {
    if (!std::strcmp(path, "-")) { std::ostringstream ss; ss << std::cin.rdbuf(); out = ss.str(); return true; }
    std::ifstream f(path, std::ios::binary); if (!f) return false; std::ostringstream ss; ss << f.rdbuf(); out = ss.str(); return true;
}
static std::vector<std::string> splitList(const char* spec) {
    std::vector<std::string> out;
    std::istringstream ss(spec);
    std::string item;
    while (std::getline(ss, item, ';')) {
        const size_t eq = item.find('=');
        std::string key = trimText(eq == std::string::npos ? item : item.substr(0, eq));
        if (!key.empty()) out.push_back(key);
    }
    return out;
}

static void markdownExample(const char* ex) {
    std::printf("\n```\n%s\n```\n", ex);
}

static int printCommands(const char* mode) {
    if (mode && !std::strcmp(mode, "--json")) { std::printf("%s\n", commandsJson().c_str()); return 0; }
    const bool md = mode && !std::strcmp(mode, "--markdown");
    const Family order[] = { Family::Condition, Family::Boucle, Family::Donnee, Family::Appareil,
                             Family::Reseau, Family::Attente, Family::Commande, Family::Ecran };
    if (md) std::printf("# Les commandes de HEL-Lang\n\n"
                        "Ce fichier est fabriqué à partir de la table des commandes du moteur C++\n"
                        "(`engine-cpp/src/commands.cpp`), avec `engine-cpp/build/hel commandes --markdown`.\n"
                        "Ne pas le modifier à la main : changer la table, puis refaire le fichier\n"
                        "(un test vérifie qu'il est à jour). Les règles du langage sont dans Notion, qui fait foi.\n");
    for (Family f : order) {
        std::printf(md ? "\n## %s\n" : "\n== %s ==\n", familyLabel(f));
        for (const auto& d : commandTable()) {
            if (d.family != f || d.kind == Kind::Bad) continue;   // formes fautives : seulement pour les messages d'erreur
            if (md) { std::printf("\n### `%s`\n\n%s\n", d.syntax, d.help); markdownExample(d.example); }
            else std::printf("  %s\n      %s\n", d.syntax, d.help);
        }
    }
    return 0;
}

static bool parseJoystick(const char* spec, double& x, double& y) {
    double a = 0.0, b = 0.0;
    if (std::sscanf(spec, "%lf,%lf", &a, &b) != 2) { std::fprintf(stderr, "hel: --joystick attend « x,y » (ex. -506,0)\n"); return false; }
    x = a; y = b;
    return true;
}

/** "a=1;b 2=3.5" → table (les valeurs qui ne sont pas des nombres finis sont ignorées ; positive : > 0 exigé). */
static void parseValues(const char* spec, std::unordered_map<std::string, double>& out, bool positive) {
    std::string item;
    std::istringstream ss(spec);
    while (std::getline(ss, item, ';')) {
        const size_t eq = item.find('=');
        if (eq == std::string::npos) continue;
        const std::string key = trimText(item.substr(0, eq));
        const char* vs = item.c_str() + eq + 1;
        char* endp = nullptr;
        const double v = std::strtod(vs, &endp);
        if (endp != vs && std::isfinite(v) && (!positive || v > 0.0) && !key.empty()) out[key] = v;
    }
}

/* hel orchestre : plusieurs ordinateurs ensemble, tick après tick (étape C). */
static int runOrchestra(int argc, char** argv) {
    std::vector<std::string> files;
    ComputerSpec base;
    long long ticks = 600;
    bool quiet = false, measure = false;
    Inputs inputs;
    std::vector<std::string> ips, extraDevices;
    for (int i = 2; i < argc; ++i) {
        if (!std::strcmp(argv[i], "--test")) base.testMode = true;
        else if (!std::strcmp(argv[i], "--quiet")) quiet = true;
        else if (!std::strcmp(argv[i], "--mesure")) measure = true;
        else if (!std::strcmp(argv[i], "--ticks") && i + 1 < argc) ticks = std::max(1LL, std::atoll(argv[++i]));
        else if (!std::strcmp(argv[i], "--budget") && i + 1 < argc) base.budget = std::max(1, std::atoi(argv[++i]));
        else if (!std::strcmp(argv[i], "--joystick") && i + 1 < argc) { if (!parseJoystick(argv[++i], inputs.joystickX, inputs.joystickY)) return 2; }
        else if (!std::strcmp(argv[i], "--nominal") && i + 1 < argc) parseValues(argv[++i], base.nominalPower, true);
        else if (!std::strcmp(argv[i], "--sensors") && i + 1 < argc) parseValues(argv[++i], inputs.sensors, false);
        else if (!std::strcmp(argv[i], "--keys") && i + 1 < argc) inputs.keysDown = splitList(argv[++i]);
        else if (!std::strcmp(argv[i], "--appareils") && i + 1 < argc) extraDevices = splitList(argv[++i]);
        else if (!std::strcmp(argv[i], "--ip") && i + 1 < argc) {
            std::istringstream ss(argv[++i]);
            std::string ip;
            while (std::getline(ss, ip, ',')) { ip = trimText(ip); if (!ip.empty()) ips.push_back(ip); }
        }
        else if (argv[i][0] == '-' && argv[i][1] == '-') return usage();
        else files.push_back(argv[i]);
    }
    if (files.empty()) return usage();
    base.testTicks = 0;   // la durée est celle de --ticks, pour tout le monde
    Orchestrator orch;
    std::vector<int> ids;
    std::vector<std::string> names;
    for (size_t k = 0; k < files.size(); ++k) {
        std::string source;
        if (!readFile(files[k].c_str(), source)) { std::fprintf(stderr, "hel: impossible de lire %s\n", files[k].c_str()); return 2; }
        ComputerSpec spec = base;
        std::string name = files[k];
        const size_t slash = name.find_last_of('/');
        if (slash != std::string::npos) name = name.substr(slash + 1);
        spec.name = name;
        spec.seed = base.seed + k;
        for (const auto& [dev, w] : base.nominalPower) { (void)w; if (dev != "*") spec.devices.push_back(dev); }
        for (const auto& dev : extraDevices) if (std::find(spec.devices.begin(), spec.devices.end(), dev) == spec.devices.end()) spec.devices.push_back(dev);
        std::sort(spec.devices.begin(), spec.devices.end());
        if (k < ips.size()) spec.localIp = ips[k];
        const int id = orch.create(source, spec);
        ids.push_back(id);
        names.push_back(name);
    }
    orch.updateInputs(0, inputs);
    bool anyRefused = false;
    for (size_t k = 0; k < ids.size(); ++k) if (!orch.start(ids[k])) anyRefused = true;

    auto flush = [&](size_t k) {
        Output out = orch.takeOutput(ids[k]);
        if (quiet) return;
        for (const auto& l : out.lines) std::printf("[%s t=%lld] [%s] %s\n", names[k].c_str(), l.tick, l.type.c_str(), l.text.c_str());
    };
    for (size_t k = 0; k < ids.size(); ++k) flush(k);

    double worstMs = 0.0, totalMs = 0.0;
    long long played = 0;
    for (long long t = 0; t < ticks; ++t) {
        bool anyRunning = false;
        for (int id : ids) if (orch.status(id) == ComputerStatus::Running || orch.status(id) == ComputerStatus::Paused) anyRunning = true;
        if (!anyRunning) break;
        const auto t0 = std::chrono::steady_clock::now();
        orch.tick();
        const auto t1 = std::chrono::steady_clock::now();
        const double ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
        worstMs = std::max(worstMs, ms);
        totalMs += ms;
        ++played;
        for (size_t k = 0; k < ids.size(); ++k) flush(k);
    }
    bool anyFailed = anyRefused;
    for (size_t k = 0; k < ids.size(); ++k) {
        const ComputerStatus st = orch.status(ids[k]);
        if (st == ComputerStatus::Failed || st == ComputerStatus::Refused) anyFailed = true;
        std::printf("→ %s : %s après %lld tick(s)\n", names[k].c_str(), computerStatusName(st), orch.computerTicks(ids[k]));
    }
    if (measure && played > 0)
        std::printf("→ mesure : %lld tick(s), %.4f ms par tick en moyenne, %.4f ms au pire (un tick dure 16,7 ms à 60 ticks/s)\n",
                    played, totalMs / (double)played, worstMs);
    return anyFailed ? 1 : 0;
}

int main(int argc, char** argv) {
    if (argc >= 2 && !std::strcmp(argv[1], "commandes"))
        return printCommands(argc >= 3 ? argv[2] : nullptr);
    if (argc >= 3 && !std::strcmp(argv[1], "orchestre"))
        return runOrchestra(argc, argv);
    if (argc < 3) return usage();
    const std::string cmd = argv[1];
    const char* path = argv[2];
    std::string source;
    if (!readFile(path, source)) { std::fprintf(stderr, "hel: impossible de lire %s\n", path); return 2; }

    if (cmd == "check") {
        AnalyzeContext actx;
        bool json = false;
        for (int i = 3; i < argc; ++i) {
            if (!std::strcmp(argv[i], "--json")) json = true;
            else if (!std::strcmp(argv[i], "--devices") && i + 1 < argc) actx.devices = splitList(argv[++i]);
            else if (!std::strcmp(argv[i], "--appareils") && i + 1 < argc) { actx.devices = splitList(argv[++i]); actx.exactDevices = true; }
            else if (!std::strcmp(argv[i], "--installed") && i + 1 < argc) { actx.hasInstalled = true; actx.installed = splitList(argv[++i]); }
            else if (!std::strcmp(argv[i], "--computer") && i + 1 < argc) actx.computerName = argv[++i];
            else return usage();
        }
        const Analysis a = analyzeSource(source, actx);
        if (json) { std::printf("%s\n", analysisJson(a).c_str()); return a.ok() ? 0 : 1; }
        for (const auto& w : a.warnings) std::printf("[warn] Ligne %d — %s\n", w.line, w.msg.c_str());
        for (const auto& e : a.errors) std::printf("[err] Error at line %d: %s\n", e.line, e.msg.c_str());
        std::printf("→ %s (%zu erreur(s), %zu avertissement(s))\n", a.ok() ? "programme correct" : "programme refusé", a.errors.size(), a.warnings.size());
        return a.ok() ? 0 : 1;
    }

    uint64_t seed = 42; bool showEvents = false; bool quiet = false;
    long long maxTicks = TEST_DEFAULT_TICKS; int budget = DEFAULT_BUDGET;
    double joyX = 0.0, joyY = 0.0, defNominal = 2000.0;
    std::unordered_map<std::string, double> nominal;
    for (int i = 3; i < argc; ++i) {
        if (!std::strcmp(argv[i], "--seed") && i + 1 < argc) seed = std::strtoull(argv[++i], nullptr, 10);
        else if (!std::strcmp(argv[i], "--events")) showEvents = true;
        else if (!std::strcmp(argv[i], "--quiet")) quiet = true;
        else if (!std::strcmp(argv[i], "--ticks") && i + 1 < argc) maxTicks = std::max(1LL, std::atoll(argv[++i]));
        else if (!std::strcmp(argv[i], "--budget") && i + 1 < argc) budget = std::max(1, std::atoi(argv[++i]));
        else if (!std::strcmp(argv[i], "--joystick") && i + 1 < argc) {
            if (!parseJoystick(argv[++i], joyX, joyY)) return 2;
        } else if (!std::strcmp(argv[i], "--nominal") && i + 1 < argc) {
            parseValues(argv[++i], nominal, true);
        } else if (!std::strcmp(argv[i], "--default-nominal") && i + 1 < argc) {
            defNominal = std::strtod(argv[++i], nullptr);
            if (!std::isfinite(defNominal) || defNominal <= 0.0) { std::fprintf(stderr, "hel: --default-nominal attend un nombre > 0\n"); return 2; }
        } else return usage();
    }

    ParsedProgram parsed = parseProgram(source);

    if (cmd == "parse") {
        std::printf("instructions: %zu\n", parsed.program.ordered.size());
        for (const Stmt* n : parsed.program.ordered)
            std::printf("  L%d\t%s\t%s\n", n->line, n->kindName(), n->text.c_str());
        return 0;
    }
    if (cmd != "run") return usage();

    AnalyzeContext actx;
    for (const auto& [k, v] : nominal) if (k != "*") actx.devices.push_back(k);
    std::sort(actx.devices.begin(), actx.devices.end());
    const Analysis analysis = analyze(parsed, actx);
    for (const auto& w : analysis.warnings) if (!quiet) std::printf("[warn] Ligne %d — %s\n", w.line, w.msg.c_str());
    if (!analysis.ok()) {
        for (const auto& e : analysis.errors) std::printf("[err] Error at line %d: %s\n", e.line, e.msg.c_str());
        std::printf("→ programme refusé : %zu erreur(s), rien n'a été exécuté\n", analysis.errors.size());
        return 1;
    }

    SimContext ctx;
    ctx.seed = seed;
    ctx.joystickX = joyX;
    ctx.joystickY = joyY;
    ctx.nominalPower = std::move(nominal);
    ctx.defaultNominalPower = defNominal;
    ctx.maxTicks = maxTicks;
    ctx.budget = budget;
    SimResult res = Simulate(parsed.program, ctx);

    if (!quiet) for (const auto& [type, text] : res.state.lines)
        std::printf("[%s] %s\n", type.c_str(), text.c_str());
    if (showEvents) for (const auto& e : res.state.events) {
        std::printf("evt %s line=%d tick=%lld ticks=%lld", e.type.c_str(), e.line, e.tick, e.ticks);
        for (const auto& [k, v] : e.data) std::printf(" %s=%s", k.c_str(), v.c_str());
        std::printf("\n");
    }
    std::printf("→ ok=%s outputs=%d ticks=%lld%s\n", res.ok ? "true" : "false", res.outputs, res.ticks,
                res.testLimit ? " (durée du TEST atteinte : le programme tournait encore)" : "");
    return res.ok ? 0 : 1;
}
