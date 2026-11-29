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
   erreur, il ne tourne pas : ok = false, une ligne « Error at line N: … » par erreur.
   Depuis l'étape C (29/11/2026) : le moteur tourne PAS À PAS (60 ticks par seconde de jeu).
     - hel_engine_run* = le TEST (même moteur, appareils simulés, durée bornée : 600 ticks par
       défaut, hel_engine_run_ex3 pour en choisir une autre) ;
     - hel_orch_* = le CHEF D'ORCHESTRE des ordinateurs du jeu (exécution continue, plusieurs
       ordinateurs, entrées du jeu à chaque tick). Voir orchestrator.hpp. */
#include "json.hpp"
#include "interpreter.hpp"
#include "parser.hpp"
#include "analyzer.hpp"
#include "commands.hpp"
#include "orchestrator.hpp"
#include <map>
#include <memory>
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

static void eventsJson(std::ostringstream& os, const std::vector<EngineEvent>& events) {
    os << "[";
    bool first = true;
    for (const auto& e : events) {
        if (!first) os << ",";
        first = false;
        os << "{\"type\":" << jsonString(e.type) << ",\"line\":" << e.line << ",\"ticks\":" << e.ticks << ",\"tick\":" << e.tick;
        if (!e.detail.empty()) os << ",\"detail\":" << jsonString(e.detail);
        if (!e.data.empty()) {
            /* ordre fixe (unordered_map) : même JSON d'une fois sur l'autre */
            std::vector<std::pair<std::string, std::string>> kv(e.data.begin(), e.data.end());
            std::sort(kv.begin(), kv.end());
            os << ",\"data\":{";
            bool f2 = true;
            for (const auto& [k, v] : kv) {
                if (!f2) os << ",";
                f2 = false;
                os << jsonString(k) << ":" << jsonString(v);
            }
            os << "}";
        }
        os << "}";
    }
    os << "]";
}

static std::string resultJson(const SimResult& res, const Analysis& analysis) {
    std::ostringstream os;
    os << "{\"ok\":" << (res.ok ? "true" : "false") << ",\"outputs\":" << res.outputs
       << ",\"ticks\":" << res.ticks << ",\"testLimit\":" << (res.testLimit ? "true" : "false") << ",";
    os << "\"lines\":[";
    for (size_t i = 0; i < res.state.lines.size(); ++i) {
        if (i) os << ",";
        os << "{\"type\":" << jsonString(res.state.lines[i].first) << ",\"text\":" << jsonString(res.state.lines[i].second)
           << ",\"tick\":" << (i < res.state.lineTicks.size() ? res.state.lineTicks[i] : 0) << "}";
    }
    os << "],\"events\":";
    eventsJson(os, res.state.events);
    os << ",\"log\":[";
    bool first = true;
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

const char* hel_engine_version(void) { return "hel-engine 0.14.0-cpp"; }   // 0.10 : noms composés ; 0.11 : vérification en C++ + table des commandes ; 0.12 : moteur pas à pas + chef d'orchestre ; 0.13 : appareils du jeu, réseau, UPLOAD ; 0.14 : branché dans le jeu, extension « lumiere » (29/11/2026)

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

/* Variante « durée du TEST » (0.12, étape C) — SUR-ENSEMBLE de ex2 :
   - maxTicks : durée du TEST en ticks (60 = 1 seconde de jeu) ; ≤ 0 → 600 (10 s).
   Le TEST s'arrête aussi si l'écran dépasse 5000 lignes. La sortie dit "testLimit":true
   quand le programme tournait encore à la fin du TEST. */
const char* hel_engine_run_ex3(const char* source,
                               unsigned int seed,
                               const char* localIp,
                               const char* fakeInbox,
                               double joystickX,
                               double joystickY,
                               double defaultNominalPower,
                               const char* nominalSpec,
                               int maxTicks) {
    SimContext ctx;
    ctx.seed = seed ? seed64(seed) : seed64(42);
    ctx.localIp = localIp ? localIp : "";
    parseInbox(fakeInbox, ctx);
    ctx.joystickX = joystickX;
    ctx.joystickY = joystickY;
    if (std::isfinite(defaultNominalPower) && defaultNominalPower > 0.0)
        ctx.defaultNominalPower = defaultNominalPower;
    if (maxTicks > 0) ctx.maxTicks = maxTicks;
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

/* 0.13 (étape D) : vérifie avec LA table des appareils du jeu (exactDevices = 1 : seuls les
   appareils de deviceSpec existent, comme en vrai) et le nom de l'ordinateur (pour les messages). */
const char* hel_engine_check_ex(const char* source, const char* deviceSpec, int exactDevices, const char* computerName) {
    AnalyzeContext actx;
    parseDeviceSpec(deviceSpec, nullptr, actx.devices);
    actx.exactDevices = exactDevices != 0;
    actx.computerName = computerName ? computerName : "";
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

/* ═══ Chef d'orchestre (0.12, étape C) ═══════════════════════════════════════
   Les ordinateurs du jeu tournent EN CONTINU : le jeu appelle hel_orch_tick 60 fois par
   seconde de jeu, et donne ses entrées (joystick, sondes, touches) avec hel_orch_update_inputs.
   Un chef d'orchestre est désigné par un numéro (> 0) ; chaque ordinateur aussi.
   Tout se fait dans UN SEUL fil (celui du jeu) : ces fonctions ne sont pas faites pour être
   appelées depuis plusieurs fils à la fois. */

static std::map<int, std::unique_ptr<Orchestrator>>& orchestras() {
    static std::map<int, std::unique_ptr<Orchestrator>> all;
    return all;
}
static int nextOrchestra = 1;
static Orchestrator* orchestra(int handle) {
    auto it = orchestras().find(handle);
    return it == orchestras().end() ? nullptr : it->second.get();
}

/** "temp=650;pression=1.2" → valeurs des sondes (une valeur qui n'est pas un nombre fini est ignorée). */
static void parseSensorSpec(const char* spec, std::unordered_map<std::string, double>& out) {
    if (!spec || !*spec) return;
    std::istringstream in(spec);
    std::string item;
    while (std::getline(in, item, ';')) {
        const size_t eq = item.find('=');
        if (eq == std::string::npos) continue;
        const std::string key = trimText(item.substr(0, eq));
        if (key.empty()) continue;
        const char* valueStart = item.c_str() + eq + 1;
        char* endp = nullptr;
        const double v = std::strtod(valueStart, &endp);
        if (endp == valueStart || !std::isfinite(v)) continue;
        out[key] = v;
    }
}

static std::string outputJson(int id, const Orchestrator& o, const Output& out) {
    std::ostringstream os;
    os << "{\"id\":" << id << ",\"status\":" << jsonString(o.exists(id) ? computerStatusName(o.status(id)) : "inconnu")
       << ",\"ticks\":" << o.computerTicks(id) << ",\"lines\":[";
    for (size_t i = 0; i < out.lines.size(); ++i) {
        if (i) os << ",";
        os << "{\"type\":" << jsonString(out.lines[i].type) << ",\"text\":" << jsonString(out.lines[i].text) << ",\"tick\":" << out.lines[i].tick << "}";
    }
    os << "],\"events\":";
    eventsJson(os, out.events);
    os << "}";
    return os.str();
}

int hel_orch_new(void) {
    const int handle = nextOrchestra++;
    orchestras().emplace(handle, std::make_unique<Orchestrator>());
    return handle;
}

void hel_orch_free(int orch) { orchestras().erase(orch); }

int hel_orch_create(int orch, const char* source, const char* name, const char* localIp,
                    int testMode, int testTicks, unsigned int seed,
                    double defaultNominalPower, const char* nominalSpec) {
    Orchestrator* o = orchestra(orch);
    if (!o) return 0;
    ComputerSpec spec;
    spec.name = name ? name : "";
    spec.localIp = localIp ? localIp : "";
    spec.testMode = testMode != 0;
    spec.testTicks = testTicks > 0 ? testTicks : (testTicks == 0 ? 600 : 0);   // < 0 : TEST sans limite
    spec.seed = seed ? seed64(seed) : seed64(42);
    spec.traceLines = spec.testMode;
    if (std::isfinite(defaultNominalPower) && defaultNominalPower > 0.0) spec.defaultNominalPower = defaultNominalPower;
    SimContext tmp;
    parseDeviceSpec(nominalSpec, &tmp, spec.devices);
    spec.nominalPower = tmp.nominalPower;
    return o->create(source ? source : "", spec);
}

int hel_orch_start(int orch, int id)   { Orchestrator* o = orchestra(orch); return o && o->start(id) ? 1 : 0; }
int hel_orch_pause(int orch, int id)   { Orchestrator* o = orchestra(orch); return o && o->pause(id) ? 1 : 0; }
int hel_orch_resume(int orch, int id)  { Orchestrator* o = orchestra(orch); return o && o->resume(id) ? 1 : 0; }
int hel_orch_stop(int orch, int id)    { Orchestrator* o = orchestra(orch); return o && o->stop(id) ? 1 : 0; }
int hel_orch_destroy(int orch, int id) { Orchestrator* o = orchestra(orch); return o && o->destroy(id) ? 1 : 0; }

int hel_orch_update_inputs(int orch, int id, double joystickX, double joystickY,
                           const char* sensorSpec, const char* keysDown) {
    Orchestrator* o = orchestra(orch);
    if (!o) return 0;
    Inputs in;
    in.joystickX = joystickX;
    in.joystickY = joystickY;
    parseSensorSpec(sensorSpec, in.sensors);
    if (keysDown && *keysDown) {
        std::istringstream ks(keysDown);
        std::string key;
        while (std::getline(ks, key, ';')) { key = trimText(key); if (!key.empty()) in.keysDown.push_back(key); }
    }
    return o->updateInputs(id, in) ? 1 : 0;
}

int hel_orch_deliver(int orch, int id, const char* type, const char* from, const char* text) {
    Orchestrator* o = orchestra(orch);
    if (!o) return 0;
    return o->deliver(id, Message{ type ? type : "message", from ? from : "", text ? text : "" }) ? 1 : 0;
}

void hel_orch_tick(int orch, int count) {
    Orchestrator* o = orchestra(orch);
    if (!o) return;
    for (int i = 0; i < (count > 0 ? count : 1); ++i) o->tick();
}

const char* hel_orch_output(int orch, int id) {
    Orchestrator* o = orchestra(orch);
    if (!o) return dupCString("{\"id\":" + std::to_string(id) + ",\"status\":\"inconnu\",\"ticks\":0,\"lines\":[],\"events\":[]}");
    const Output out = o->takeOutput(id);
    return dupCString(outputJson(id, *o, out));
}

const char* hel_orch_status(int orch, int id) {
    Orchestrator* o = orchestra(orch);
    if (!o) return dupCString("{\"id\":" + std::to_string(id) + ",\"exists\":false}");
    return dupCString(o->statusJson(id));
}

/* ═══ Étape D (0.13) : table des appareils, réseau, machines, UPLOAD ═══ */

int hel_orch_create_ex(int orch, const char* source, const char* name, const char* localIp,
                       int testMode, int testTicks, unsigned int seed,
                       double defaultNominalPower, const char* nominalSpec, int exactDevices) {
    Orchestrator* o = orchestra(orch);
    if (!o) return 0;
    ComputerSpec spec;
    spec.name = name ? name : "";
    spec.localIp = localIp ? localIp : "";
    spec.testMode = testMode != 0;
    spec.testTicks = testTicks > 0 ? testTicks : (testTicks == 0 ? 600 : 0);
    spec.seed = seed ? seed64(seed) : seed64(42);
    spec.traceLines = spec.testMode;
    spec.exactDevices = exactDevices != 0;
    if (std::isfinite(defaultNominalPower) && defaultNominalPower > 0.0) spec.defaultNominalPower = defaultNominalPower;
    SimContext tmp;
    parseDeviceSpec(nominalSpec, &tmp, spec.devices);
    spec.nominalPower = tmp.nominalPower;
    return o->create(source ? source : "", spec);
}

int hel_orch_set_online(int orch, int id, int online) {
    Orchestrator* o = orchestra(orch);
    return o && o->setOnline(id, online != 0) ? 1 : 0;
}

const char* hel_orch_devices(int orch, int id) {
    Orchestrator* o = orchestra(orch);
    if (!o) return dupCString("{\"id\":" + std::to_string(id) + ",\"exists\":false,\"devices\":[]}");
    return dupCString(o->devicesJson(id));
}

const char* hel_orch_program_devices(int orch, int id) {
    Orchestrator* o = orchestra(orch);
    std::string out = "[";
    if (o) {
        const std::vector<std::string> names = o->programDevices(id);
        for (size_t i = 0; i < names.size(); ++i) out += (i ? "," : "") + jsonString(names[i]);
    }
    return dupCString(out + "]");
}

int hel_orch_add_machine(int orch, const char* name, const char* ip, const char* nominalSpec) {
    Orchestrator* o = orchestra(orch);
    if (!o) return 0;
    MachineSpec m;
    m.name = name ? name : "";
    m.ip = ip ? ip : "";
    SimContext tmp;
    parseDeviceSpec(nominalSpec, &tmp, m.devices);
    m.nominalPower = tmp.nominalPower;
    return o->addMachine(m);
}

int hel_orch_remove_machine(int orch, int machine) {
    Orchestrator* o = orchestra(orch);
    return o && o->removeMachine(machine) ? 1 : 0;
}

int hel_orch_set_machine_online(int orch, int machine, int online) {
    Orchestrator* o = orchestra(orch);
    return o && o->setMachineOnline(machine, online != 0) ? 1 : 0;
}

const char* hel_orch_upload(int orch, const char* file, const char* source, int shared, int ownerMachine) {
    Orchestrator* o = orchestra(orch);
    UploadReport rep;
    if (o) {
        UploadRequest r;
        r.file = file ? file : "";
        r.source = source ? source : "";
        r.shared = shared != 0;
        r.owner = ownerMachine;
        rep = o->upload(r);
    } else {
        rep.lines.push_back({ "err", "UPLOAD refusé — chef d'orchestre inconnu.", 0 });
    }
    std::ostringstream os;
    auto ids = [&](const std::vector<int>& v) { os << "["; for (size_t i = 0; i < v.size(); ++i) { if (i) os << ","; os << v[i]; } os << "]"; };
    os << "{\"ok\":" << (rep.ok ? "true" : "false") << ",\"version\":" << rep.version << ",\"lines\":[";
    for (size_t i = 0; i < rep.lines.size(); ++i) {
        if (i) os << ",";
        os << "{\"type\":" << jsonString(rep.lines[i].type) << ",\"text\":" << jsonString(rep.lines[i].text) << "}";
    }
    os << "],\"updated\":"; ids(rep.updated);
    os << ",\"skipped\":"; ids(rep.skipped);
    os << ",\"computers\":"; ids(rep.computers);
    os << "}";
    return dupCString(os.str());
}

int hel_orch_installed(int orch, int machine, const char* file) {
    Orchestrator* o = orchestra(orch);
    return o ? o->installedComputer(machine, file ? file : "") : 0;
}

const char* hel_orch_installations(int orch) {
    Orchestrator* o = orchestra(orch);
    if (!o) return dupCString("{\"machines\":[],\"files\":[]}");
    return dupCString(o->installationsJson());
}

} // extern "C"
