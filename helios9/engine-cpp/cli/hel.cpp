/* hel — CLI de simulation HEL-Lang (outil de dev / debug / CI).
   Usage : hel run <fichier.program> [--seed N] [--events] [--quiet]
                   [--joystick x,y] [--nominal machine=watts[;machine=watts][*]...] [--default-nominal watts]
           hel parse <fichier.program>
   Codes : 0 = ok · 1 = erreur d'exécution · 2 = usage/IO */
#include "../src/interpreter.hpp"
#include "../src/parser.hpp"
#include "../src/sensors.hpp"
#include <cstdio>
#include <fstream>
#include <sstream>
#include <cstring>
#include <cstdlib>
#include <cmath>
#include <unordered_map>

using namespace hel;

static int usage() { std::fprintf(stderr, "usage: hel run <fichier.program> [--seed N] [--events] [--quiet]\n       hel parse <fichier.program>\n"); return 2; }
static bool readFile(const char* path, std::string& out) { std::ifstream f(path); if (!f) return false; std::ostringstream ss; ss << f.rdbuf(); out = ss.str(); return true; }

int main(int argc, char** argv) {
    if (argc < 3) return usage();
    const std::string cmd = argv[1];
    const char* path = argv[2];
    std::string source;
    if (!readFile(path, source)) { std::fprintf(stderr, "hel: impossible de lire %s\n", path); return 2; }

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
