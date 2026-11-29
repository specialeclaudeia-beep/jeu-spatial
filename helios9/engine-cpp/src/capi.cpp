/* capi.cpp — ABI C du moteur HEL-Lang (pont navigateur / GDExtension / WASM).
   Formes d'entrée :
   - source      : programme HEL-Lang (UTF-8)
   - seed        : graine du générateur aléatoire (défaut JS = Math.random — ici, déterministe)
   - localIp     : adresse locale ("" → 166.016.900)
   - fakeInbox   : boîte de réception simulée — entrées séparées par '\n', champs séparés
                   par l'unité-séparateur U+001F (ex. "alert\x1f166.016.016\x1fTEST")
   Sortie : JSON { ok, outputs, lines[], events[], log[], errors[], warnings[] } (chaîne possédée
            par le moteur, à libérer avec hel_engine_free).
   Depuis l'étape B (29/11/2026) : le programme est VÉRIFIÉ en C++ avant de tourner. S'il a une
   erreur, il ne tourne pas : ok = false, une ligne « Error at line N: … » par erreur. */
#include "json.hpp"
#include "interpreter.hpp"
#include "parser.hpp"
#include "analyzer.hpp"
#include "commands.hpp"
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>
#include <sstream>
#include <algorithm>
#include <cmath>

using namespace hel;

static char* dupCString(const std::string& s) {
    char* out = (char*)std::malloc(s.size() + 1);
    std::memcpy(out, s.c_str(), s.size() + 1);
    return out;
}


/* ── morceaux communs aux deux formes d'exécution ── */
static void parseInbox(const char* fakeInbox, SimContext& ctx) {
    if (!fakeInbox || !*fakeInbox) return;
    std::istringstream in(fakeInbox);
    std::string entry;
    while (std::getline(in, entry)) {
        if (entry.empty()) continue;
        std::vector<std::string> parts;
        size_t start = 0;
        while (true) {
            size_t sep = entry.find('\x1f', start);
            if (sep == std::string::npos) { parts.push_back(entry.substr(start)); break; }
            parts.push_back(entry.substr(start, sep - start));
            start = sep + 1;
        }
        if (parts.size() >= 3) ctx.fakeInbox.push_back(Message{ parts[0], parts[1], parts[2] });
    }
}

/** "machine=watts;machine 2=watts;*=watts" → nominales + liste ordonnée des appareils déclarés.
    Un nom sans « =watts » est seulement déclaré (sans nominale). */
static void parseDeviceSpec(const char* spec, SimContext* ctx, std::vector<std::string>& devices) {
    if (!spec || !*spec) return;
    std::istringstream in(spec);
    std::string item;
    while (std::getline(in, item, ';')) {
        const size_t eq = item.find('=');
        std::string key = trimText(eq == std::string::npos ? item : item.substr(0, eq));
        if (key.empty()) continue;
        if (eq != std::string::npos && ctx) {
            const char* valueStart = item.c_str() + eq + 1;
            char* endp = nullptr;
            const double v = std::strtod(valueStart, &endp);
            if (endp == valueStart || !std::isfinite(v) || v <= 0.0) continue;
            ctx->nominalPower[key] = v;
        }
        if (key != "*" && std::find(devices.begin(), devices.end(), key) == devices.end()) devices.push_back(key);
    }
}

static std::string resultJson(const SimResult& res, const Analysis& analysis) {
    std::ostringstream os;
    os << "{\"ok\":" << (res.ok ? "true" : "false") << ",\"outputs\":" << res.outputs << ",";
    os << "\"lines\":[";
    bool first = true;
    for (const auto& [type, text] : res.state.lines) {
        if (!first) os << ",";
        first = false;
        os << "{\"type\":" << jsonString(type) << ",\"text\":" << jsonString(text) << "}";
    }
    os << "],\"events\":[";
    first = true;
    for (const auto& e : res.state.events) {
        if (!first) os << ",";
        first = false;
        os << "{\"type\":" << jsonString(e.type) << ",\"line\":" << e.line << ",\"ticks\":" << e.ticks;
        if (!e.detail.empty()) os << ",\"detail\":" << jsonString(e.detail);
        if (!e.data.empty()) {
            os << ",\"data\":{";
            bool f2 = true;
            for (const auto& [k, v] : e.data) {
                if (!f2) os << ",";
                f2 = false;
                os << jsonString(k) << ":" << jsonString(v);
            }
            os << "}";
        }
        os << "}";
    }
    os << "],\"log\":[";
    first = true;
    for (const auto& l : res.state.log) {
        if (!first) os << ",";
        first = false;
        os << "{\"tick\":" << l.tick << ",\"text\":" << jsonString(l.text) << "}";
    }
    os << "]," << analysisJsonFields(analysis) << "}";
    return os.str();
}

/** Vérifie puis, seulement si tout est correct, exécute. */
static std::string checkAndRun(const char* source, const SimContext& ctx, const std::vector<std::string>& devices) {
    ParsedProgram parsed = parseProgram(source ? source : "");
    AnalyzeContext actx;
    actx.devices = devices;
    const Analysis analysis = analyze(parsed, actx);
    if (!analysis.ok()) {
        SimResult res;
        res.ok = false;
        res.outputs = 0;
        res.state.evt(EngineEvent{ "program-start", 0, "", 0, {} });
        for (const auto& e : analysis.errors) {
            res.state.emit("err", "Error at line " + std::to_string(e.line) + ": " + e.msg);
            res.state.evt(EngineEvent{ "error", e.line, e.msg, 0, {} });
        }
        res.state.emit("err", "✘ Programme refusé — " + std::to_string(analysis.errors.size()) + " erreur(s) : rien n'a été exécuté.");
        res.state.evt(EngineEvent{ "done", 0, "", 0, { { "ok", "0" }, { "outputs", "0" }, { "aborted", "0" } } });
        return resultJson(res, analysis);
    }
    SimResult res = Simulate(parsed.program, ctx);
    return resultJson(res, analysis);
}

extern "C" {

const char* hel_engine_version(void) { return "hel-engine 0.11.0-cpp"; }   // 0.10 : noms composés ; 0.11 : vérification en C++ + table des commandes (29/11/2026)

/* élargissement fmix32 — graine 32 bits → état 64 bits déterministe */
static uint64_t seed64(uint32_t s) {
    uint64_t z = (uint64_t)s + 0x9E3779B97F4A7C15ULL;
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

const char* hel_engine_run_ex(const char* source,
                              unsigned int seed,
                              const char* localIp,
                              const char* fakeInbox) {
    SimContext ctx;
    ctx.seed = seed ? seed64(seed) : seed64(42);
    ctx.localIp = localIp ? localIp : "";
    parseInbox(fakeInbox, ctx);
    return dupCString(checkAndRun(source, ctx, {}));
}

/* Variante complète « manette + nominal » (phase 2 moteur) :
   - joystickX / joystickY : position de l'axe −1000…1000 (bornée, NaN → 0)
   - defaultNominalPower   : repli pour tout appareil sans nominal explicite
                             (≤ 0 ou non fini → 2000)
   - nominalSpec           : "machine=watts;machine2=watts;*=watts"
   joystick/nominal ne modifient en rien l'ABI existante : hel_engine_run_ex
   reste inchangée ; hel_engine_run_ex2 est un simple SUR-ENSEMBLE additif. */
const char* hel_engine_run_ex2(const char* source,
                               unsigned int seed,
                               const char* localIp,
                               const char* fakeInbox,
                               double joystickX,
                               double joystickY,
                               double defaultNominalPower,
                               const char* nominalSpec) {
    SimContext ctx;
    ctx.seed = seed ? seed64(seed) : seed64(42);
    ctx.localIp = localIp ? localIp : "";
    parseInbox(fakeInbox, ctx);
    ctx.joystickX = joystickX;
    ctx.joystickY = joystickY;
    if (std::isfinite(defaultNominalPower) && defaultNominalPower > 0.0)
        ctx.defaultNominalPower = defaultNominalPower;
    std::vector<std::string> devices;
    parseDeviceSpec(nominalSpec, &ctx, devices);
    return dupCString(checkAndRun(source, ctx, devices));
}

/* Vérifie un programme sans l'exécuter (ce que l'éditeur appelle à chaque frappe).
   deviceSpec : appareils déclarés par le jeu, "engine 2;thruster left" (un « =watts » est accepté et ignoré).
   Sortie : {"ok":bool,"errors":[{"line","message"}],"warnings":[…]} — à libérer avec hel_engine_free. */
const char* hel_engine_check(const char* source, const char* deviceSpec) {
    AnalyzeContext actx;
    parseDeviceSpec(deviceSpec, nullptr, actx.devices);
    return dupCString(analysisJson(analyzeSource(source ? source : "", actx)));
}

/* La table des commandes pour l'éditeur (coloration, aide) :
   {"commands":[{"id","family","familyLabel","words","syntax","help","example","block","error"}],
    "sensors":[…],"machines":[…],"keywords":[…],"constants":[…],"comparators":[…]} — à libérer avec hel_engine_free. */
const char* hel_engine_commands(void) {
    return dupCString(commandsJson());
}

const char* hel_engine_run(const char* source) {
    return hel_engine_run_ex(source, 42, "", "");
}

void hel_engine_free(const char* s) { std::free((void*)s); }

} // extern "C"
