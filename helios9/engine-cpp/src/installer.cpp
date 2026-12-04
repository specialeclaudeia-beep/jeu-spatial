/* ═══════════════════════════════════════════════════════════
   installer.cpp — les machines du vaisseau et UPLOAD (étape D, 29/11/2026)

   Ce que dit la page Notion « Interface de programmation du vaisseau » :
     - TEST vérifie le programme sans remplacer le programme installé ;
     - UPLOAD met à jour le programme installé sur les machines concernées ;
     - un programme local concerne uniquement son ordinateur ; un programme partagé
       est utilisé par plusieurs ordinateurs, et son upload met à jour les machines
       qui l'utilisent.
   Le reste suit l'outil UPLOAD de la page web d'Arena (js/sim/uploader.js), qui sert de
   modèle : numéro de version + 1 à chaque UPLOAD réussi ; local refusé si sa machine est
   hors ligne ; partagé = les machines qui le font déjà tourner, ou toutes au premier
   UPLOAD ; une machine hors ligne est ignorée et garde sa version.
   Pas repris (ce n'était pas vrai) : les délais de connexion inventés et la fausse
   « vérification d'intégrité SHA-256 ».
   Ajouté (règle de l'étape B : un programme qui a une erreur ne tourne pas) : le programme
   est vérifié sur CHAQUE machine visée, avec SES appareils ; une seule erreur et rien n'est
   changé (le programme installé reste en place). Point 29 du LISEZMOI.
   ═══════════════════════════════════════════════════════════ */
#include "orchestrator_internal.hpp"
#include "json.hpp"
#include <algorithm>

namespace hel {

static ComputerSpec specForMachine(const MachineSpec& m) {
    ComputerSpec spec;
    spec.name = m.name;
    spec.localIp = m.ip;
    spec.testMode = false;          // un programme installé tourne pour de vrai
    spec.exactDevices = true;
    spec.devices = m.devices;
    spec.nominalPower = m.nominalPower;
    spec.sensors = m.sensors;
    spec.budget = m.budget;
    spec.seed = m.seed;
    return spec;
}

int Orchestrator::addMachine(const MachineSpec& spec) {
    auto m = std::make_unique<Machine>();
    m->id = nextMachine_++;
    m->spec = spec;
    const int id = m->id;
    machines_.emplace(id, std::move(m));
    return id;
}

bool Orchestrator::machineExists(int machineId) const { return machines_.count(machineId) != 0; }

bool Orchestrator::removeMachine(int machineId) {
    if (!machines_.count(machineId)) return false;
    std::vector<int> toDestroy;
    for (const auto& [id, c] : computers_) if (c->machineId == machineId) toDestroy.push_back(id);
    for (int id : toDestroy) destroy(id);
    for (auto& [name, f] : files_) {
        (void)name;
        f->installedOn.erase(std::remove(f->installedOn.begin(), f->installedOn.end(), machineId), f->installedOn.end());
        f->machineVersion.erase(machineId);
        f->computerOf.erase(machineId);
    }
    machines_.erase(machineId);
    return true;
}

bool Orchestrator::setMachineOnline(int machineId, bool isOnline) {
    auto it = machines_.find(machineId);
    if (it == machines_.end()) return false;
    it->second->online = isOnline;
    for (auto& [id, c] : computers_) { (void)id; if (c->machineId == machineId) c->online = isOnline; }
    return true;
}

int Orchestrator::installedComputer(int machineId, const std::string& file) const {
    auto f = files_.find(file);
    if (f == files_.end()) return 0;
    auto it = f->second->computerOf.find(machineId);
    return it == f->second->computerOf.end() ? 0 : it->second;
}

int Orchestrator::installedVersion(int machineId, const std::string& file) const {
    auto f = files_.find(file);
    if (f == files_.end()) return 0;
    auto it = f->second->machineVersion.find(machineId);
    return it == f->second->machineVersion.end() ? 0 : it->second;
}

/** Met la version « version » de « file » sur la machine et la lance (depuis le début).
    S'il y tournait déjà, c'est le MÊME ordinateur (même numéro) qui repart avec le nouveau programme. */
int Orchestrator::install(Machine& m, const std::string& file, const std::string& source, int version) {
    const ComputerSpec spec = specForMachine(m.spec);
    int id = installedComputer(m.id, file);
    Computer* c = id ? find(id) : nullptr;
    if (c) {
        /* Ce qui n'a pas été lu de l'ancienne version est gardé, puis l'ancienne s'arrête. */
        Output old = takeOutput(id);
        c->exec.reset();
        c->spec = spec;
        c->parsed = parseProgram(source);
        c->analysis = analyze(c->parsed, analyzeContextFor(spec, true));
        c->status = ComputerStatus::Created;
        c->pending = std::move(old);
    } else {
        id = create(source, spec);
        c = find(id);
    }
    c->machineId = m.id;
    c->file = file;
    c->version = version;
    c->online = m.online;
    c->pending.lines.push_back({ "dim", "— " + file + " v" + std::to_string(version) + " installé : le programme part du début —", 0 });
    start(id);
    return id;
}

UploadReport Orchestrator::upload(const UploadRequest& r) {
    UploadReport rep;
    auto say = [&](const char* type, const std::string& text) { rep.lines.push_back({ type, text, ticks_ }); };
    if (r.file.empty()) { say("err", "UPLOAD refusé — le fichier n'a pas de nom."); return rep; }

    auto fit = files_.find(r.file);
    ProgramFile* f = fit != files_.end() ? fit->second.get() : nullptr;
    const int next = (f ? f->version : 0) + 1;

    /* Les machines visées. */
    std::vector<Machine*> targets;
    if (!r.shared) {
        auto o = machines_.find(r.owner);
        if (o == machines_.end()) { say("err", "UPLOAD refusé — la machine de ce programme local est inconnue."); return rep; }
        Machine& owner = *o->second;
        if (!owner.online) {
            say("err", "UPLOAD refusé — " + owner.spec.name + " est hors ligne. Le canal de déploiement est indisponible.");
            say("info", "TEST reste disponible. Le programme installé n'a pas été modifié.");
            return rep;
        }
        targets.push_back(&owner);
    } else {
        /* Programme partagé : les machines qui le font déjà tourner ; s'il n'est installé nulle part,
           c'est la première diffusion (toutes les machines). */
        if (f && !f->installedOn.empty()) {
            for (int mid : f->installedOn) { auto it = machines_.find(mid); if (it != machines_.end()) targets.push_back(it->second.get()); }
        }
        if (targets.empty()) for (auto& [mid, m] : machines_) { (void)mid; targets.push_back(m.get()); }
        if (targets.empty()) { say("err", "UPLOAD refusé — le jeu n'a décrit aucune machine."); return rep; }
    }
    std::vector<Machine*> online, offline;
    for (Machine* m : targets) (m->online ? online : offline).push_back(m);
    if (r.shared && online.empty()) {
        say("err", "UPLOAD refusé — aucune machine qui exécute ce programme partagé n'est en ligne.");
        return rep;
    }

    /* Vérification sur chaque machine visée, avec SES appareils (règle de l'étape B). */
    const ParsedProgram parsed = parseProgram(r.source);
    size_t errors = 0;
    for (Machine* m : online) {
        const Analysis a = analyze(parsed, analyzeContextFor(specForMachine(m->spec), true));
        for (const auto& e : a.errors)
            say("err", "Error at line " + std::to_string(e.line) + " (" + m->spec.name + "): " + e.msg);
        errors += a.errors.size();
    }
    if (errors) {
        say("err", "✘ UPLOAD refusé — " + std::to_string(errors) + " erreur(s) : aucune machine n'a été modifiée (le programme installé reste en place).");
        return rep;
    }

    std::string names;
    for (size_t i = 0; i < online.size(); ++i) { if (i) names += ", "; names += online[i]->spec.name; }
    say("cmd", "upload " + r.file + " → v" + std::to_string(next) + " · "
        + (r.shared ? "diffusion réseau (" + names + ")" : "installation locale " + online.front()->spec.name));

    if (!f) {
        auto nf = std::make_unique<ProgramFile>();
        nf->name = r.file;
        f = nf.get();
        files_.emplace(r.file, std::move(nf));
    }
    f->shared = r.shared;
    f->owner = r.shared ? 0 : r.owner;
    for (Machine* m : online) {
        const int id = install(*m, r.file, r.source, next);
        f->computerOf[m->id] = id;
        f->machineVersion[m->id] = next;
        if (std::find(f->installedOn.begin(), f->installedOn.end(), m->id) == f->installedOn.end()) f->installedOn.push_back(m->id);
        rep.updated.push_back(m->id);
        rep.computers.push_back(id);
        say("ok", r.file + " v" + std::to_string(next) + " installé sur " + m->spec.name + " (" + m->ip() + ") : il tourne.");
    }
    for (Machine* m : offline) {
        auto v = f->machineVersion.find(m->id);
        const int kept = v == f->machineVersion.end() ? 0 : v->second;
        say("warn", m->spec.name + " (" + m->ip() + ") injoignable — ignorée, garde v" + std::to_string(kept) + ".");
        rep.skipped.push_back(m->id);
    }
    f->version = next;
    say("ok", r.shared ? "✔ UPLOAD réussi — diffusion terminée : " + std::to_string(online.size()) + " machine(s) à jour (v" + std::to_string(next) + ")."
                       : "✔ UPLOAD réussi — programme installé sur " + online.front()->spec.name + " : v" + std::to_string(next) + ".");
    if (r.shared) say("info", "Les machines mises à jour exécutent maintenant la nouvelle version.");
    if (!offline.empty()) say("info", "Les machines hors ligne gardent leur version ; relancez UPLOAD quand elles reviennent.");
    rep.ok = true;
    rep.version = next;
    return rep;
}

std::string Orchestrator::installationsJson() const {
    std::string out = "{\"machines\":[";
    bool first = true;
    for (const auto& [mid, m] : machines_) {
        if (!first) out += ",";
        first = false;
        out += "{\"id\":" + std::to_string(mid) + ",\"name\":" + jsonString(m->spec.name) + ",\"ip\":" + jsonString(m->ip())
             + ",\"online\":" + (m->online ? "true" : "false") + ",\"programs\":[";
        bool f2 = true;
        for (const auto& [fname, f] : files_) {
            auto v = f->machineVersion.find(mid);
            if (v == f->machineVersion.end()) continue;
            auto co = f->computerOf.find(mid);
            const int cid = co == f->computerOf.end() ? 0 : co->second;
            if (!f2) out += ",";
            f2 = false;
            out += "{\"file\":" + jsonString(fname) + ",\"version\":" + std::to_string(v->second) + ",\"computer\":" + std::to_string(cid)
                 + ",\"status\":" + jsonString(cid && exists(cid) ? computerStatusName(status(cid)) : "absent") + "}";
        }
        out += "]}";
    }
    out += "],\"files\":[";
    first = true;
    for (const auto& [fname, f] : files_) {
        if (!first) out += ",";
        first = false;
        out += "{\"file\":" + jsonString(fname) + ",\"shared\":" + (f->shared ? "true" : "false") + ",\"version\":" + std::to_string(f->version)
             + ",\"owner\":" + std::to_string(f->owner) + ",\"installedOn\":[";
        for (size_t i = 0; i < f->installedOn.size(); ++i) { if (i) out += ","; out += std::to_string(f->installedOn[i]); }
        out += "]}";
    }
    out += "]}";
    return out;
}

} // namespace hel
