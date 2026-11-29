/* capi.cpp — ABI C du moteur HEL-Lang (pont navigateur / GDExtension / WASM).
   Formes d'entrée :
   - source      : programme HEL-Lang (UTF-8)
   - seed        : graine du générateur aléatoire (défaut JS = Math.random — ici, déterministe)
   - localIp     : adresse locale ("" → 166.016.900)
   - fakeInbox   : boîte de réception simulée — entrées séparées par '\n', champs séparés
                   par l'unité-séparateur U+001F (ex. "alert\x1f166.016.016\x1fTEST")
   Sortie : JSON { ok, outputs, lines[], events[], log[] } (chaîne possédée par le moteur,
            à libérer avec hel_engine_free). */
#include "json.hpp"
#include "interpreter.hpp"
#include "parser.hpp"
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>
#include <sstream>

using namespace hel;

static char* dupCString(const std::string& s) {
    char* out = (char*)std::malloc(s.size() + 1);
    std::memcpy(out, s.c_str(), s.size() + 1);
    return out;
}

extern "C" {

const char* hel_engine_version(void) { return "hel-engine 0.10.0-cpp"; }   // 0.10 : noms composés (29/11/2026)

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
    if (fakeInbox && *fakeInbox) {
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

    ParsedProgram parsed = parseProgram(source ? source : "");
    SimResult res = Simulate(parsed.program, ctx);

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
    os << "]}";
    return dupCString(os.str());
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

    if (fakeInbox && *fakeInbox) {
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

    ctx.joystickX = joystickX;
    ctx.joystickY = joystickY;
    if (std::isfinite(defaultNominalPower) && defaultNominalPower > 0.0)
        ctx.defaultNominalPower = defaultNominalPower;
    if (nominalSpec && *nominalSpec) {
        std::istringstream spec(nominalSpec);
        std::string item;
        while (std::getline(spec, item, ';')) {
            const size_t eq = item.find('=');
            if (eq == std::string::npos) continue;
            std::string key = item.substr(0, eq);
            while (!key.empty() && (key.back() == ' ' || key.back() == '\t')) key.pop_back();
            while (!key.empty() && (key.front() == ' ' || key.front() == '\t')) key.erase(key.begin());
            if (key.empty()) continue;
            const char* valueStart = item.c_str() + eq + 1;
            char* endp = nullptr;
            const double v = std::strtod(valueStart, &endp);
            if (endp == valueStart || !std::isfinite(v) || v <= 0.0) continue;
            ctx.nominalPower[key] = v;
        }
    }

    ParsedProgram parsed = parseProgram(source ? source : "");
    SimResult res = Simulate(parsed.program, ctx);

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
    os << "]}";
    return dupCString(os.str());
}

const char* hel_engine_run(const char* source) {
    return hel_engine_run_ex(source, 42, "", "");
}

void hel_engine_free(const char* s) { std::free((void*)s); }

} // extern "C"
