/* hel — CLI de simulation HEL-Lang (outil de dev / debug / CI).
   Usage : hel run <fichier.program> [--seed N] [--events] [--quiet]
                   [--joystick x,y] [--nominal machine=watts[;machine=watts][*]...] [--default-nominal watts]
                   (le programme est vérifié d'abord : une erreur → rien ne tourne)
           hel check <fichier.program | -> [--devices "a;b 2"] [--installed "a;b"] [--computer NOM] [--json]
                   (vérification seule ; « - » = lire le programme sur l'entrée standard)
           hel parse <fichier.program>
           hel commandes [--json | --markdown]   (la table des commandes, avec l'aide)
   Codes : 0 = ok · 1 = erreur (vérification ou exécution) · 2 = usage/IO */
#include "../src/interpreter.hpp"
#include "../src/parser.hpp"
#include "../src/sensors.hpp"
#include "../src/analyzer.hpp"
#include "../src/commands.hpp"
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
    std::fprintf(stderr, "usage: hel run <fichier.program> [--seed N] [--events] [--quiet]\n"
                         "       hel check <fichier.program | -> [--devices \"a;b\"] [--installed \"a;b\"] [--computer NOM] [--json]\n"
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

int main(int argc, char** argv) {
    if (argc >= 2 && !std::strcmp(argv[1], "commandes"))
        return printCommands(argc >= 3 ? argv[2] : nullptr);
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
    double joyX = 0.0, joyY = 0.0, defNominal = 2000.0;
    std::unordered_map<std::string, double> nominal;
    for (int i = 3; i < argc; ++i) {
        if (!std::strcmp(argv[i], "--seed") && i + 1 < argc) seed = std::strtoull(argv[++i], nullptr, 10);
        else if (!std::strcmp(argv[i], "--events")) showEvents = true;
        else if (!std::strcmp(argv[i], "--quiet")) quiet = true;
        else if (!std::strcmp(argv[i], "--joystick") && i + 1 < argc) {
            const char* spec = argv[++i];
            double a = 0.0, b = 0.0;
            if (std::sscanf(spec, "%lf,%lf", &a, &b) != 2) { std::fprintf(stderr, "hel: --joystick attend « x,y » (ex. -506,0)\n"); return 2; }
            joyX = a; joyY = b;
        } else if (!std::strcmp(argv[i], "--nominal") && i + 1 < argc) {
            const char* spec = argv[++i];
            std::string item;
            std::istringstream ss(spec);
            while (std::getline(ss, item, ';')) {
                const size_t eq = item.find('=');
                if (eq == std::string::npos) continue;
                std::string key = item.substr(0, eq);
                while (!key.empty() && (key.back() == ' ' || key.back() == '\t')) key.pop_back();
                while (!key.empty() && (key.front() == ' ' || key.front() == '\t')) key.erase(key.begin());
                const char* vs = item.c_str() + eq + 1;
                char* endp = nullptr;
                const double v = std::strtod(vs, &endp);
                if (endp != vs && std::isfinite(v) && v > 0.0 && !key.empty()) nominal[key] = v;
            }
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
    SimResult res = Simulate(parsed.program, ctx);

    if (!quiet) for (const auto& [type, text] : res.state.lines)
        std::printf("[%s] %s\n", type.c_str(), text.c_str());
    if (showEvents) for (const auto& e : res.state.events) {
        std::printf("evt %s line=%d ticks=%lld", e.type.c_str(), e.line, e.ticks);
        for (const auto& [k, v] : e.data) std::printf(" %s=%s", k.c_str(), v.c_str());
        std::printf("\n");
    }
    std::printf("→ ok=%s outputs=%d\n", res.ok ? "true" : "false", res.outputs);
    return res.ok ? 0 : 1;
}
