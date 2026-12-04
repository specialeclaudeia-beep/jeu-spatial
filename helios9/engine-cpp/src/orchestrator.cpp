/* orchestrator.cpp — le chef d'orchestre (étape C, 29/11/2026). Voir orchestrator.hpp.
   Étape D : le réseau est dans network.cpp, les machines et UPLOAD dans installer.cpp. */
#include "orchestrator_internal.hpp"
#include "json.hpp"
#include <algorithm>
#include <unordered_set>

namespace hel {

const char* computerStatusName(ComputerStatus s) {
    switch (s) {
        case ComputerStatus::Created:  return "créé";
        case ComputerStatus::Running:  return "en marche";
        case ComputerStatus::Paused:   return "en pause";
        case ComputerStatus::Finished: return "fini";
        case ComputerStatus::Failed:   return "en erreur";
        case ComputerStatus::Stopped:  return "arrêté";
        case ComputerStatus::Refused:  return "refusé";
    }
    return "?";
}

AnalyzeContext analyzeContextFor(const ComputerSpec& spec, bool exactDevices) {
    AnalyzeContext actx;
    actx.devices = spec.devices;
    for (const auto& [name, watts] : spec.nominalPower) {
        (void)watts;
        if (name != "*" && std::find(actx.devices.begin(), actx.devices.end(), name) == actx.devices.end()) actx.devices.push_back(name);
    }
    actx.exactDevices = exactDevices;
    actx.computerName = spec.name;
    actx.sensors = spec.sensors;
    return actx;
}

Orchestrator::Orchestrator() = default;
Orchestrator::~Orchestrator() = default;

Orchestrator::Computer* Orchestrator::find(int id) {
    auto it = computers_.find(id);
    return it == computers_.end() ? nullptr : it->second.get();
}
const Orchestrator::Computer* Orchestrator::find(int id) const {
    auto it = computers_.find(id);
    return it == computers_.end() ? nullptr : it->second.get();
}

int Orchestrator::create(const std::string& source, const ComputerSpec& spec) {
    auto c = std::make_unique<Computer>();
    c->id = nextId_++;
    c->spec = spec;
    c->parsed = parseProgram(source);
    c->analysis = analyze(c->parsed, analyzeContextFor(spec, c->exactDevices()));   // vérifié avant tout lancement
    const int id = c->id;
    computers_.emplace(id, std::move(c));
    return id;
}

bool Orchestrator::start(int id) {
    Computer* c = find(id);
    if (!c) return false;
    if (c->status == ComputerStatus::Running || c->status == ComputerStatus::Paused) return false;
    if (!c->analysis.ok()) {
        /* Un programme qui a une erreur ne tourne pas (étape B) : on le dit, ligne par ligne. */
        c->status = ComputerStatus::Refused;
        c->pending.events.push_back(EngineEvent{ "program-start", 0, "", 0, {} });
        for (const auto& e : c->analysis.errors) {
            c->pending.lines.push_back({ "err", "Error at line " + std::to_string(e.line) + ": " + e.msg, 0 });
            c->pending.events.push_back(EngineEvent{ "error", e.line, e.msg, 0, {} });
        }
        c->pending.lines.push_back({ "err", "✘ Programme refusé — " + std::to_string(c->analysis.errors.size()) + " erreur(s) : rien n'a été exécuté.", 0 });
        c->pending.events.push_back(EngineEvent{ "done", 0, "", 0, { { "ok", "0" }, { "outputs", "0" }, { "aborted", "0" } } });
        return false;
    }
    /* Ce qui n'a pas été lu de l'exécution précédente est gardé avant de repartir de zéro. */
    if (c->exec) {
        Output old = takeOutput(id);
        for (auto& l : old.lines) c->pending.lines.push_back(std::move(l));
        for (auto& e : old.events) c->pending.events.push_back(std::move(e));
    }
    ExecConfig cfg;
    cfg.testMode = c->spec.testMode;
    cfg.localIp = c->spec.localIp;
    cfg.seed = c->spec.seed;
    cfg.budget = c->spec.budget;
    cfg.traceLines = c->spec.traceLines;
    cfg.keepEvents = keepEvents_;
    cfg.nominalPower = c->spec.nominalPower;
    cfg.defaultNominalPower = c->spec.defaultNominalPower;
    cfg.devices = c->spec.devices;
    cfg.exactDevices = c->exactDevices();
    cfg.sensors = c->spec.sensors;
    cfg.localIp = c->ip();
    c->exec = std::make_unique<Executor>(c->parsed.program, cfg);
    c->testLimit = false;
    c->applyInputs();
    c->exec->begin();
    c->status = c->exec->status() == ExecStatus::Running ? ComputerStatus::Running : ComputerStatus::Failed;
    return true;
}

bool Orchestrator::updateInputs(int id, const Inputs& inputs) {
    if (id == 0) {
        for (auto& [k, c] : computers_) { (void)k; c->inputs = inputs; c->hasInputs = true; c->applyInputs(); }
        return true;
    }
    Computer* c = find(id);
    if (!c) return false;
    c->inputs = inputs;
    c->hasInputs = true;
    c->applyInputs();
    return true;
}

bool Orchestrator::deliver(int id, const Message& message) {
    Computer* c = find(id);
    if (!c || !c->exec) return false;
    if (c->status != ComputerStatus::Running && c->status != ComputerStatus::Paused) return false;
    Message m = message;
    m.arrived = ticks_ + 1;   // lu au tick suivant ; compte comme une réponse à un approb déjà parti
    c->exec->deliver(m);
    return true;
}

void Orchestrator::tick() {
    ++ticks_;
    for (auto& [id, c] : computers_) {
        (void)id;
        if (c->status != ComputerStatus::Running || !c->exec) continue;
        c->exec->runTick();
        c->syncStatus();
        if (c->status == ComputerStatus::Running && c->spec.testMode && c->spec.testTicks > 0 && c->exec->tick() >= c->spec.testTicks) {
            RuntimeState& st = c->exec->state();
            st.emit("dim", "TEST arrêté après " + std::to_string(c->exec->tick()) + " ticks (" + numberToText((double)c->exec->tick() / TICKS_PER_SECOND)
                + " s de jeu) : la durée du TEST est bornée, le programme tournait encore.");
            c->exec->endNow();
            if (!st.events.empty() && st.events.back().type == "done") st.events.back().data["testLimit"] = "1";
            c->testLimit = true;
            c->status = ComputerStatus::Finished;
        }
        c->trimOutput();
    }
    routeNetwork();   // étape D : les messages de ce tick partent (lus au tick suivant)
}

void Orchestrator::setEventsKept(bool keep) {
    keepEvents_ = keep;
    for (auto& [id, c] : computers_) {
        (void)id;
        if (!c->exec) continue;
        RuntimeState& st = c->exec->state();
        st.keepEvents = keep;
        if (!keep) st.events.clear();
    }
}

bool Orchestrator::eventsKept() const { return keepEvents_; }

bool Orchestrator::pause(int id) {
    Computer* c = find(id);
    if (!c || c->status != ComputerStatus::Running) return false;
    c->status = ComputerStatus::Paused;
    return true;
}

bool Orchestrator::resume(int id) {
    Computer* c = find(id);
    if (!c || c->status != ComputerStatus::Paused) return false;
    c->status = ComputerStatus::Running;
    c->syncStatus();
    return true;
}

bool Orchestrator::stop(int id) {
    Computer* c = find(id);
    if (!c || (c->status != ComputerStatus::Running && c->status != ComputerStatus::Paused)) return false;
    c->status = ComputerStatus::Stopped;   // plus rien ne tourne ni ne sort ensuite (étape A : STOP arrête tout)
    return true;
}

bool Orchestrator::destroy(int id) {
    Computer* c = find(id);
    if (!c) return false;
    if (c->machineId) {   // programme installé par UPLOAD : la machine ne le fait plus tourner
        auto f = files_.find(c->file);
        if (f != files_.end()) {
            auto it = f->second->computerOf.find(c->machineId);
            if (it != f->second->computerOf.end() && it->second == id) f->second->computerOf.erase(it);
        }
    }
    computers_.erase(id);
    return true;
}

Output Orchestrator::takeOutput(int id) {
    Output out;
    Computer* c = find(id);
    if (!c) return out;
    out = std::move(c->pending);
    c->pending = Output{};
    if (c->droppedLines) {
        out.lines.push_back({ "dim", "… " + std::to_string(c->droppedLines) + " ligne(s) non lue(s) effacée(s)", c->exec ? c->exec->tick() : 0 });
        c->droppedLines = 0;
    }
    if (c->exec) {
        RuntimeState& st = c->exec->state();
        out.lines.reserve(out.lines.size() + st.lines.size());
        for (size_t i = 0; i < st.lines.size(); ++i)
            out.lines.push_back({ std::move(st.lines[i].first), std::move(st.lines[i].second), i < st.lineTicks.size() ? st.lineTicks[i] : 0 });
        st.lines.clear();
        st.lineTicks.clear();
        for (auto& e : st.events) out.events.push_back(std::move(e));
        st.events.clear();
    }
    return out;
}

bool Orchestrator::exists(int id) const { return find(id) != nullptr; }
ComputerStatus Orchestrator::status(int id) const { const Computer* c = find(id); return c ? c->status : ComputerStatus::Stopped; }
const Analysis* Orchestrator::analysis(int id) const { const Computer* c = find(id); return c ? &c->analysis : nullptr; }
const RuntimeState* Orchestrator::state(int id) const { const Computer* c = find(id); return c && c->exec ? &c->exec->state() : nullptr; }
long long Orchestrator::computerTicks(int id) const { const Computer* c = find(id); return c && c->exec ? c->exec->tick() : 0; }
long long Orchestrator::ticks() const { return ticks_; }
size_t Orchestrator::count() const { return computers_.size(); }

std::vector<int> Orchestrator::ids() const {
    std::vector<int> out;
    for (const auto& [id, c] : computers_) { (void)c; out.push_back(id); }
    return out;
}

std::vector<std::string> Orchestrator::programDevices(int id) const {
    std::vector<std::string> out;
    const Computer* c = find(id);
    if (!c) return out;
    const bool exact = c->exactDevices();
    const AnalyzeContext actx = analyzeContextFor(c->spec, exact);
    const std::unordered_set<std::string> table(actx.devices.begin(), actx.devices.end());
    std::unordered_set<std::string> seen;
    auto add = [&](const std::string& name) {
        if (name.empty() || name == "*") return;
        if (exact && !table.count(name)) return;   // hors table : la vérification l'a déjà refusé
        if (seen.insert(name).second) out.push_back(name);
    };
    for (const Stmt* s : c->parsed.program.ordered) {
        if (!s) continue;
        if (!s->machine.empty()) add(s->machine);
        else if (s->kind == Kind::Assign && table.count(s->name)) add(s->name);   // « engine = on »
    }
    return out;
}

std::string Orchestrator::statusJson(int id) const {
    const Computer* c = find(id);
    if (!c) return "{\"id\":" + std::to_string(id) + ",\"exists\":false}";
    std::string out = "{\"id\":" + std::to_string(id)
        + ",\"exists\":true"
        + ",\"name\":" + jsonString(c->spec.name)
        + ",\"status\":" + jsonString(computerStatusName(c->status))
        + ",\"test\":" + (c->spec.testMode ? "true" : "false")
        + ",\"ticks\":" + std::to_string(c->exec ? c->exec->tick() : 0)
        + ",\"steps\":" + std::to_string(c->exec ? c->exec->state().steps : 0)
        + ",\"testLimit\":" + (c->testLimit ? "true" : "false")
        + ",\"ip\":" + jsonString(c->ip())
        + ",\"online\":" + (c->online ? "true" : "false")
        + ",\"machine\":" + std::to_string(c->machineId)
        + ",\"file\":" + jsonString(c->file)
        + ",\"version\":" + std::to_string(c->version)
        + "," + analysisJsonFields(c->analysis) + "}";
    return out;
}

} // namespace hel
