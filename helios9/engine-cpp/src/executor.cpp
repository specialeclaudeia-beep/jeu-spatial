/* ═══════════════════════════════════════════════════════════
   executor.cpp — le moteur PAS À PAS (étape C, 29/11/2026)

   Principe : une pile de « cadres ». Chaque cadre sait où il en est :
     Block   : une suite d'instructions et la prochaine à faire ;
     Loop    : always repeat / repeat / while (tour en cours, prochain tour) ;
     Wait    : une attente (depuis quel tick, quelles interruptions déjà parties) ;
     Confirm : l'attente d'une confirmation après approb ;
     Call    : l'appel d'une commande personnalisée (variables de l'appelant mises de côté) ;
     Sleep   : (plus utilisé ; voir « envois répétés » plus bas).
   Envois répétés (Gwenaël, 02/12) : « send … frequency (n) » n'attend pas. Le message part
   tout de suite, puis il est renvoyé tous les n ticks pendant que le programme continue.
   Il s'arrête quand la boucle (ou la commande) qui contient la ligne se termine (fin, break,
   erreur) ; au niveau principal, il continue jusqu'au STOP. Une ligne n'a jamais qu'un seul
   envoi répété à la fois : la relire dans une boucle ne lance pas un deuxième envoi.
   runTick() fait avancer le cadre du dessus jusqu'à ce qu'un cadre dise « j'attends
   le tick suivant » ou que le budget d'instructions du tick soit épuisé. Au tick
   suivant, tout reprend au même endroit. break, continue, return et les erreurs
   défont la pile jusqu'au bon cadre (pas d'exceptions C++).

   Les règles suivies sont celles de la page Notion et du moteur d'avant (même
   messages, même ordre). Les quelques détails que Notion ne tranche pas sont
   notés dans helios9/LISEZMOI.md (points 10 et suivants), pour Gwenaël.
   ═══════════════════════════════════════════════════════════ */
#include "executor.hpp"
#include "commands.hpp"
#include "expr.hpp"
#include "sensors.hpp"
#include <algorithm>
#include <cmath>

namespace hel {

namespace {

enum class FK : unsigned char { Block, Loop, Wait, Confirm, Call, Sleep };
enum class Step { Go, Yield };                       // Go : on continue ce tick ; Yield : on attend le tick suivant
enum class Unwind { Break, Continue, Return, Error };

/* phases des cadres */
constexpr int LOOP_INIT = 0, LOOP_ITER = 1, LOOP_AFTER = 2;
constexpr int WAIT_IDLE = 0, WAIT_INTERRUPTS = 1, WAIT_INT_DONE = 2, WAIT_COND = 3;

struct Frame {
    FK kind = FK::Block;
    /* Block */
    const std::vector<const Stmt*>* nodes = nullptr;
    size_t i = 0;
    /* commun */
    const Stmt* stmt = nullptr;
    int phase = 0;
    long long startTick = 0;     // Wait / Confirm : tick de départ ; Loop : début du tour en cours
    long long lastTick = 0;      // Wait / Confirm : dernier tick traité ; Sleep : tick de reprise
    long long nextStart = 0;     // Loop : premier tick où le tour suivant peut commencer
    long long count = 0;         // Loop : tours déjà commencés
    int loopIdx = -1;            // Loop : place dans st.loopStack (pause / resume)
    const Stmt* elseNode = nullptr;   // while … else, confirm … else
    std::string key;             // while "c" pressed
    /* Wait */
    const std::vector<const Stmt*>* sib = nullptr;
    size_t intBegin = 0, intCount = 0, intIdx = 0;
    std::vector<bool> fired;     // chaque interruption part une seule fois par attente
    long long obsBefore = 0;
    const std::string* cond = nullptr;
    long long durMax = -1;       // wait (n) : n ticks (au moins 1) ; -1 = attente d'une condition
    std::optional<ActiveWait> savedWait;
    /* Confirm */
    size_t approb = 0;
    int limit = -1;              // confirm (n) ; -1 = sans limite
    /* Call */
    int callIdx = -1;
    long long uid = 0;           // Loop / Call : numéro unique (envois répétés)
};

/* Un « send … frequency (n) » qui se répète (Gwenaël, 02/12). */
struct RepeatSend {
    const Stmt* stmt = nullptr;
    long long next = 0;          // tick du prochain envoi
    long long anchorUid = 0;     // la boucle / commande qui le contient ; 0 = niveau principal
};

struct CallSave {
    std::unordered_map<std::string, std::optional<Value>> vars;
    std::optional<std::unordered_map<std::string, Value>> prime;
};

struct Lists {
    std::vector<const Stmt*> children;   // le bloc indenté dessous
    std::vector<const Stmt*> body;       // branche then + bloc dessous, dans l'ordre des lignes
};

double clamp1000(double v) { if (!std::isfinite(v)) return 0.0; return std::max(-1000.0, std::min(1000.0, v)); }

/* & wait(…)+ / wait(…)- : le premier comparateur nu au niveau 0 devient => (resp. =<). */
std::string rewriteWaitSuffix(const std::string& condSrc, const std::string& suffix) {
    const std::string target = suffix == "+" ? "=>" : "=<";
    int depth = 0; bool inString = false;
    for (size_t i = 0; i < condSrc.size(); ++i) {
        char c = condSrc[i];
        if (c == '"') inString = !inString;
        else if (!inString) {
            if (c == '(') ++depth;
            else if (c == ')') --depth;
            else if (c == '=' && depth == 0) {
                char prev = i > 0 ? condSrc[i - 1] : '\0';
                char next = i + 1 < condSrc.size() ? condSrc[i + 1] : '\0';
                if (prev == '!' || prev == '<' || prev == '>' || prev == '=' || next == '=') continue;
                return condSrc.substr(0, i) + target + condSrc.substr(i + 1);
            }
        }
    }
    return condSrc;
}

} // namespace

struct Executor::Impl {
    const Program& prog;
    ExecConfig cfg;
    RuntimeState st;
    ExecStatus status = ExecStatus::Ready;
    long long tick = 0;
    int budget = 0;
    bool inboxFull = false;   // boîte de réception pleine déjà signalée

    std::vector<Frame> frames;
    std::vector<CallSave> calls;
    std::vector<RepeatSend> repeats;     // envois répétés en cours
    long long nextUid = 1;
    std::vector<long long> waitStarts;   // tick de départ de chaque attente ouverte ; -1 = frontière d'un appel

    std::vector<const Stmt*> root;
    std::unordered_map<const Stmt*, Lists> lists;
    std::unordered_map<const Stmt*, std::string> waitConds;
    const std::vector<const Stmt*> empty;

    Impl(const Program& p, const ExecConfig& c) : prog(p), cfg(c) {
        st.testMode = cfg.testMode;
        st.keepEvents = cfg.keepEvents;
        st.localIp = !cfg.localIp.empty() ? cfg.localIp : "166.016.900";
        if (cfg.testMode) st.sensors = createSensorState();      // TEST : toutes les sondes simulées
        st.sensors.values["x"] = round2(clamp1000(cfg.joystickX));
        st.sensors.values["y"] = round2(clamp1000(cfg.joystickY));
        for (const auto& [name, value] : cfg.sensors) {   // 0.17 : capteurs posés dans l'atelier
            if (isSensorName(name)) continue;               // jamais à la place d'une sonde de base
            st.gameSensors.insert(name);
            st.sensors.values[name] = std::isfinite(value) ? value : 0.0;
        }
        st.nominalPower = cfg.nominalPower;
        st.defaultNominalPower = (std::isfinite(cfg.defaultNominalPower) && cfg.defaultNominalPower > 0.0) ? cfg.defaultNominalPower : 2000.0;
        /* Appareils de cet ordinateur (étape D) : la table du jeu, ou la liste de démonstration d'Arena
           (TEST sans table). Chacun commence éteint ; « start engine » l'allume (spec S12). */
        st.exactDevices = cfg.exactDevices;
        if (cfg.exactDevices) {
            for (const auto& d : cfg.devices) if (d != "*") st.deviceNames.insert(d);
            for (const auto& [name, watts] : cfg.nominalPower) { (void)watts; if (name != "*") st.deviceNames.insert(name); }
        } else {
            for (const auto& m : MACHINES) st.deviceNames.insert(m);
        }
        for (const auto& m : st.deviceNames) st.machines[m] = "off";
        st.inbox = cfg.inbox;
        st.seed = cfg.seed;
        if (cfg.budget < 1) cfg.budget = 1;
    }

    /* ── préparation ── */
    const std::vector<const Stmt*>& childrenOf(const Stmt* n) const {
        auto it = lists.find(n);
        return it != lists.end() ? it->second.children : empty;
    }
    const std::vector<const Stmt*>& bodyOf(const Stmt* n) const {
        auto it = lists.find(n);
        return it != lists.end() ? it->second.body : empty;
    }

    void collectCommands(const std::vector<const Stmt*>& nodes) {
        for (const Stmt* n : nodes) {
            if (n->kind == Kind::CreateCommand) st.commands[n->name] = n;
            collectCommands(childrenOf(n));
        }
    }

    void prepare() {
        for (auto& p : prog.root) root.push_back(p.get());
        for (const Stmt* n : prog.ordered) {
            Lists l;
            for (auto& c : n->children) l.children.push_back(c.get());
            for (auto& c : n->thenBranch) l.body.push_back(c.get());
            for (auto& c : n->children) l.body.push_back(c.get());
            std::stable_sort(l.body.begin(), l.body.end(), [](const Stmt* a, const Stmt* b) { return a->line < b->line; });
            lists.emplace(n, std::move(l));
            /* tous les calculs sont lus maintenant : pendant l'exécution, plus rien n'est relu */
            if (!n->exprSrc.empty()) precompileExpr(n->exprSrc, st);
            if (!n->left.empty()) precompileExpr(n->left, st);
            if (!n->right.empty()) precompileExpr(n->right, st);
            for (const auto& a : n->argsSrc) precompileExpr(a, st);
            if (n->kind == Kind::If || n->kind == Kind::ElseIf || n->kind == Kind::While) {
                if (!n->condSrc.empty()) precompileCond(n->condSrc, st);
            }
            if (n->kind == Kind::Wait) {
                std::string c = n->condSrc;
                if (!c.empty() && !n->suffix.empty()) c = rewriteWaitSuffix(c, n->suffix);
                if (!c.empty()) precompileCond(c, st);
                waitConds.emplace(n, std::move(c));
            }
        }
    }

    /* ── outils ── */
    void syncElapsed() {
        const long long s = waitStarts.empty() ? -1 : waitStarts.back();
        st.elapsedTicks = s < 0 ? 0 : tick - s;
    }

    void pushBlock(const std::vector<const Stmt*>& nodes) {
        /* Étape G : le cadre est fabriqué directement dans la pile (avant : fabriqué à part puis
           déplacé, ce qui coûtait cher à chaque tour de boucle, mesuré). */
        Frame& f = frames.emplace_back();
        f.kind = FK::Block; f.nodes = &nodes; f.i = 0;
    }

    void finishOk() {
        status = ExecStatus::Finished;
        st.evt(EngineEvent{ "done", 0, "", 0,
            { { "ok", "1" }, { "outputs", std::to_string(st.outputs) }, { "aborted", "0" } } });
    }
    void finishFailed() {
        status = ExecStatus::Failed;
        st.failed = true;
        frames.clear();
        repeats.clear();
        st.evt(EngineEvent{ "done", 0, "", 0,
            { { "ok", "0" }, { "outputs", std::to_string(st.outputs) }, { "aborted", "0" } } });
    }

    /** Une erreur : elle s'affiche avec son numéro de ligne, va dans le journal, puis la pile se
        défait jusqu'à la commande personnalisée en cours (qui s'arrête, Notion § 4) ou jusqu'en bas
        (le programme s'arrête). */
    Step raise(int line, const std::string& message) {
        st.err.reset();
        st.emit("err", "Error at line " + std::to_string(line) + ": " + message);
        st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(line) + " : " + message });
        st.evt(EngineEvent{ "error", line, message, 0 });
        return unwind(Unwind::Error, std::nullopt);
    }
    Step raiseFromState(int fallbackLine) {
        const RuntimeError e = *st.err;
        return raise(e.line ? e.line : fallbackLine, e.message);
    }

    void endLoop(bool broke) {
        Frame& L = frames.back();
        if (L.loopIdx >= 0 && (size_t)L.loopIdx <= st.loopStack.size()) st.loopStack.resize((size_t)L.loopIdx);
        const Stmt* elseNode = broke ? nullptr : L.elseNode;
        frames.pop_back();
        /* « else » après while : une seule fois quand la condition devient fausse — jamais après break */
        if (elseNode) pushBlock(childrenOf(elseNode));
    }

    void endWait(bool emitEvent) {
        Frame& w = frames.back();
        const long long effective = tick - w.startTick;
        st.activeWait = w.savedWait;
        if (!waitStarts.empty()) waitStarts.pop_back();
        const int line = w.stmt->line;
        frames.pop_back();
        if (emitEvent && st.wantsEvents()) st.evt(EngineEvent{ "wait", line, "", effective });
    }

    void finishCall(const std::optional<Value>& returnValue) {
        const Frame& c = frames.back();
        const Stmt* node = c.stmt;
        std::unordered_map<std::string, Value> snapshot;   // valeurs internes exposées via nom'
        snapshot.reserve(st.vars.size());
        for (auto& [k, v] : st.vars) if (v.has_value()) snapshot[k] = *v;
        CallSave& save = calls.back();
        st.vars = std::move(save.vars);
        st.primeScope = std::move(snapshot);
        calls.pop_back();
        if (!waitStarts.empty()) waitStarts.pop_back();
        st.lastReturn = returnValue;
        st.vars["result"] = std::optional<Value>(returnValue.has_value() ? *returnValue : Value{ 0.0 });
        frames.pop_back();
        st.evt(EngineEvent{ "call", node->line, node->name, 0,
            { { "name", node->name }, { "value", returnValue.has_value() ? valueToText(*returnValue) : "" } } });
    }

    /** Défait la pile : break / continue jusqu'à la boucle, return jusqu'à la commande,
        erreur jusqu'à la commande ou jusqu'en bas. */
    Step unwind(Unwind why, const std::optional<Value>& value) {
        while (!frames.empty()) {
            Frame& f = frames.back();
            switch (f.kind) {
            case FK::Loop:
                if (why == Unwind::Break) { endLoop(true); return Step::Go; }
                if (why == Unwind::Continue) { f.phase = LOOP_AFTER; return Step::Go; }
                if (f.loopIdx >= 0 && (size_t)f.loopIdx <= st.loopStack.size()) st.loopStack.resize((size_t)f.loopIdx);
                frames.pop_back();
                break;
            case FK::Call:
                /* return : la valeur ; erreur : la commande s'arrête, l'appelant continue (Notion § 4) ;
                   break / continue ne sortent pas d'une commande */
                finishCall(why == Unwind::Return ? value : std::nullopt);
                return Step::Go;
            case FK::Wait:
                endWait(why == Unwind::Error);
                break;
            default:
                frames.pop_back();
                break;
            }
        }
        switch (why) {
        case Unwind::Break:    st.emit("dim", "break hors boucle — ignoré"); finishOk(); break;
        case Unwind::Continue: st.emit("dim", "continue hors boucle — ignoré"); finishOk(); break;
        case Unwind::Return:   st.emit("dim", "return hors commande — ignoré"); finishOk(); break;
        case Unwind::Error:    finishFailed(); break;
        }
        return Step::Yield;
    }

    static size_t skipSiblingChain(const std::vector<const Stmt*>& sib, size_t from) {
        size_t n = 0;
        while (from + n < sib.size()) {
            const Kind k = sib[from + n]->kind;
            if (k == Kind::Then || k == Kind::ElseIf || k == Kind::Else) ++n;
            else break;
        }
        return n;
    }

    /* ════════════════════ un pas du cadre Block ════════════════════ */
    Step stepBlock() {
        const size_t fi = frames.size() - 1;
        const std::vector<const Stmt*>& sib = *frames[fi].nodes;
        const size_t idx = frames[fi].i;
        if (idx >= sib.size()) { frames.pop_back(); return Step::Go; }
        if (budget <= 0) return Step::Yield;   // budget du tick épuisé : on reprend ici au tick suivant
        --budget;
        ++st.steps;
        const Stmt* node = sib[idx];
        if (cfg.traceLines && st.wantsEvents()) st.evt(EngineEvent{ "line", node->line, node->text, 0 });
        frames[fi].i = idx + 1;

        if (!node->orphanThen.empty())
            return raise(node->line, "« then » sans if / else if / else / while correspondant");

        /* commande simple : son action est dans la table des commandes */
        if (node->kind != Kind::Bad && node->cmd && node->cmd->exec) {
            if (node->kind == Kind::Send && node->freqTicks > 0) {
                /* send … frequency (n) : envoi répété, le programme passe tout de suite à la suite */
                const long long anchor = currentAnchor();
                for (const auto& r : repeats)
                    if (r.stmt == node && r.anchorUid == anchor) return Step::Go;   // déjà en cours : rien de plus
                node->cmd->exec(*node, st);
                if (st.err) return raiseFromState(node->line);
                repeats.push_back(RepeatSend{ node, tick + node->freqTicks, anchor });
                return Step::Go;
            }
            node->cmd->exec(*node, st);
            if (st.err) return raiseFromState(node->line);
            return Step::Go;
        }

        switch (node->kind) {
        case Kind::Always: case Kind::Repeat: case Kind::While: {
            const bool hasElse = node->kind == Kind::While && node->key.empty()
                && idx + 1 < sib.size() && sib[idx + 1]->kind == Kind::Else;
            if (hasElse) frames[fi].i = idx + 2;
            Frame L; L.kind = FK::Loop; L.stmt = node; L.phase = LOOP_INIT; L.elseNode = hasElse ? sib[idx + 1] : nullptr; L.uid = nextUid++;
            frames.push_back(std::move(L));
            return Step::Go;
        }
        case Kind::If:
            return stepIf(fi, sib, idx, node);
        case Kind::ElseIf: case Kind::Else: case Kind::Then: case Kind::CreateCommand:
            return Step::Go;   // consommés par leur hôte, ou déclaration déjà rangée
        case Kind::Wait:
            return startWait(fi, sib, idx, node);
        case Kind::Break:
            return unwind(Unwind::Break, std::nullopt);
        case Kind::Continue:
            return unwind(Unwind::Continue, std::nullopt);
        case Kind::Return: {
            const Value v = !node->exprSrc.empty() ? evaluate(node->exprSrc, st) : Value{ 0.0 };
            if (st.err) return raiseFromState(node->line);
            return unwind(Unwind::Return, v);
        }
        case Kind::Call:
            return startCall(node);
        case Kind::Confirm:
            return startConfirm(fi, sib, idx, node);
        case Kind::Bad:
            /* ligne mal écrite : la vérification l'a déjà refusée ; si on exécute quand même, erreur */
            return raise(node->line, node->badMessage.empty() ? std::string("Syntaxe invalide") : node->badMessage);
        default:
            return raise(node->line, "Syntax unknown and undefined.");
        }
    }

    Step stepIf(size_t fi, const std::vector<const Stmt*>& sib, size_t idx, const Stmt* node) {
        const int cond = evalCondition(node->condSrc, st);
        if (st.err) return raiseFromState(node->line);
        if (cond) {
            frames[fi].i = idx + 1 + skipSiblingChain(sib, idx + 1);
            pushBlock(bodyOf(node));
            return Step::Go;
        }
        size_t k = idx + 1;
        while (k < sib.size() && (sib[k]->kind == Kind::ElseIf || sib[k]->kind == Kind::Else)) {
            const Stmt* cand = sib[k];
            if (cand->kind == Kind::Else) {
                frames[fi].i = k + 1;
                pushBlock(childrenOf(cand));
                return Step::Go;
            }
            const int c = evalCondition(cand->condSrc, st);
            if (st.err) return raiseFromState(node->line);   // comme avant : l'erreur porte le numéro du if
            if (c) {
                frames[fi].i = k + 1 + skipSiblingChain(sib, k + 1);
                pushBlock(bodyOf(cand));
                return Step::Go;
            }
            ++k;
        }
        frames[fi].i = k;
        return Step::Go;
    }

    /* ════════════════════ boucles ════════════════════ */
    Step stepLoop() {
        Frame& L = frames.back();
        const Stmt* node = L.stmt;
        if (L.phase == LOOP_INIT) {
            const char* kindName = node->kind == Kind::Always ? "always" : node->kind == Kind::Repeat ? "repeat" : "while";
            st.loopStack.push_back(LoopRecord{ kindName, false });
            L.loopIdx = (int)st.loopStack.size() - 1;
            if (node->kind == Kind::While && !node->key.empty()) {
                L.key = lowerText(node->key);
                if (cfg.testMode && !st.keyPresses.count(L.key)) st.keyPresses[L.key] = TEST_KEY_PRESS_TICKS;
            }
            L.nextStart = tick;
            L.phase = LOOP_ITER;
        }
        if (L.phase == LOOP_AFTER) {
            /* Cadence : always repeat = un tour par tick au plus (frequency (n) : un tour tous les n ticks) ;
               while "c" pressed = un tour par tick ; repeat et while = tour suivant tout de suite.
               Si un tour a duré plus longtemps que la cadence, le suivant commence dès la fin du tour. */
            long long period = 0;
            if (node->kind == Kind::Always) period = node->freq > 0 ? node->freq : 1;
            else if (node->kind == Kind::While && !node->key.empty()) period = 1;
            L.nextStart = period > 0 ? L.startTick + period : tick;
            L.phase = LOOP_ITER;
        }
        /* LOOP_ITER : début d'un tour */
        if (tick < L.nextStart) return Step::Yield;
        if (budget <= 0) return Step::Yield;
        --budget;
        const bool paused = L.loopIdx >= 0 && (size_t)L.loopIdx < st.loopStack.size() && st.loopStack[(size_t)L.loopIdx].paused;
        switch (node->kind) {
        case Kind::Always:
            ++L.count;
            if (st.wantsEvents()) st.evt(EngineEvent{ "cycle", node->line, "cycle", 0, { { "cycle", std::to_string(L.count) } } });
            if (paused) { L.startTick = tick; L.phase = LOOP_AFTER; return Step::Go; }   // boucle en pause : ce tour est sauté
            break;
        case Kind::Repeat: {
            const long long n = std::min(std::max(1, node->n), 1000);
            if (++L.count > n) { endLoop(false); return Step::Go; }
            if (paused) { L.startTick = tick; L.nextStart = tick + 1; return Step::Go; }   // le tour compte, il prend un tick
            break;
        }
        case Kind::While:
            if (paused) { L.nextStart = tick + 1; return Step::Go; }
            ++L.count;
            if (!node->key.empty()) {
                bool held = false;
                if (cfg.testMode) {
                    const int left = st.keyPresses.count(L.key) ? st.keyPresses[L.key] : 0;
                    if (left > 0) { st.keyPresses[L.key] = left - 1; held = true; }
                } else {
                    held = st.keysDown.count(L.key) != 0;
                }
                if (!held) { endLoop(false); return Step::Go; }
            } else {
                const int c = evalCondition(node->condSrc, st);
                if (st.err) return raiseFromState(node->line);
                if (!c) { endLoop(false); return Step::Go; }
            }
            break;
        default:
            endLoop(false);
            return Step::Go;
        }
        Frame& L2 = frames.back();
        L2.startTick = tick;
        L2.phase = LOOP_AFTER;
        pushBlock(childrenOf(node));
        return Step::Go;
    }

    /* ════════════════════ wait et ses interruptions (Notion § 6 et § 12) ════════════════════ */
    Step startWait(size_t fi, const std::vector<const Stmt*>& sib, size_t idx, const Stmt* node) {
        size_t count = 0;   // les « if » juste après le wait sont ses interruptions
        while (idx + 1 + count < sib.size() && sib[idx + 1 + count]->kind == Kind::If) ++count;
        frames[fi].i = idx + 1 + count;

        long long pos = node->loopPos;
        if (pos == 0) for (size_t j = 0; j <= idx; ++j) if (sib[j]->kind == Kind::Wait) ++pos;

        Frame w;
        w.kind = FK::Wait;
        w.stmt = node;
        w.sib = &sib;
        w.intBegin = idx + 1;
        w.intCount = count;
        w.fired.assign(count, false);
        w.savedWait = st.activeWait;
        w.startTick = tick;
        w.lastTick = tick;
        w.phase = WAIT_IDLE;
        auto it = waitConds.find(node);
        w.cond = it != waitConds.end() ? &it->second : &node->condSrc;
        w.durMax = node->durTicks >= 0.0 ? std::max(1LL, (long long)std::ceil(node->durTicks)) : -1;
        st.activeWait = ActiveWait{ (int)pos, false, {} };
        waitStarts.push_back(tick);
        frames.push_back(std::move(w));
        return Step::Go;
    }

    void refreshSensorVars() {
        /* les variables qui portent le nom d'une sonde suivent la sonde pendant l'attente (last_… gardé) */
        for (const auto& sensor : SENSORS) {
            auto old = st.vars.find(sensor.name);
            if (old == st.vars.end() || !old->second.has_value()) continue;
            auto sv = st.sensors.values.find(sensor.name);
            if (sv == st.sensors.values.end()) continue;
            const Value previous = *old->second;
            st.vars["last_" + sensor.name] = previous;
            st.vars[sensor.name] = Value{ round2(sv->second) };
        }
    }

    Step stepWait() {
        Frame& w = frames.back();
        if (w.phase == WAIT_IDLE) {
            if (tick <= w.lastTick) return Step::Yield;
            w.lastTick = tick;
            if (cfg.testMode) hiddenDrift(st.sensors, st.seed);   // TEST : les sondes simulées bougent
            refreshSensorVars();
            w.phase = WAIT_INTERRUPTS;
            w.intIdx = 0;
        }
        if (w.phase == WAIT_INT_DONE) {
            const Stmt* in = (*w.sib)[w.intBegin + w.intIdx];
            if (st.obsCount <= w.obsBefore) {   // l'interruption n'a rien fait d'utile (Notion § 6)
                st.emit("warn", "Command useless at line " + std::to_string(in->line) + ".");
                st.log.push_back({ st.ticks, "Command useless at line " + std::to_string(in->line) + "." });
                st.evt(EngineEvent{ "warn", in->line, "Command useless", 0 });
            }
            ++w.intIdx;
            w.phase = WAIT_INTERRUPTS;
        }
        if (w.phase == WAIT_INTERRUPTS) {
            while (w.intIdx < w.intCount) {
                if (w.fired[w.intIdx]) { ++w.intIdx; continue; }
                const Stmt* in = (*w.sib)[w.intBegin + w.intIdx];
                int c = evalCondition(in->condSrc, st);
                if (st.err) { st.err.reset(); c = 0; }   // comme avant : une interruption qui ne se calcule pas ne part pas
                if (c) {
                    w.fired[w.intIdx] = true;
                    w.obsBefore = st.obsCount;
                    w.phase = WAIT_INT_DONE;
                    pushBlock(bodyOf(in));
                    return Step::Go;
                }
                ++w.intIdx;
            }
            w.phase = WAIT_COND;
        }
        /* WAIT_COND */
        Frame& w2 = frames.back();
        bool satisfied = false;
        if (w2.durMax >= 0) satisfied = (tick - w2.startTick) >= w2.durMax;
        else if (!w2.cond->empty()) {
            satisfied = evalCondition(*w2.cond, st) != 0;
            if (st.err) return raiseFromState(w2.stmt->line);
        } else satisfied = true;
        const bool cancelled = st.activeWait.has_value() && st.activeWait->cancelled;
        if (satisfied || cancelled) { endWait(true); return Step::Go; }
        w2.phase = WAIT_IDLE;
        return Step::Yield;
    }

    /* ════════════════════ confirm (Notion § 12) ════════════════════ */
    Step startConfirm(size_t fi, const std::vector<const Stmt*>& sib, size_t idx, const Stmt* node) {
        const bool hasElse = idx + 1 < sib.size() && sib[idx + 1]->kind == Kind::Else;
        if (hasElse) frames[fi].i = idx + 2;
        size_t found = st.pendingApprobs.size();
        for (size_t k = st.pendingApprobs.size(); k-- > 0; ) if (!st.pendingApprobs[k].resolved) { found = k; break; }
        if (found == st.pendingApprobs.size()) {
            st.emit("warn", "confirm sans approb préalable — ignorée");
            return Step::Go;
        }
        st.pendingApprobs[found].resolved = true;
        Frame k;
        k.kind = FK::Confirm;
        k.stmt = node;
        k.approb = found;
        k.limit = node->ticks;
        k.elseNode = hasElse ? sib[idx + 1] : nullptr;
        k.startTick = tick;
        k.lastTick = tick;
        frames.push_back(std::move(k));
        if (node->ticks == 0) return confirmTimeout();   // confirm (0) : aucune attente
        return Step::Go;
    }

    Step confirmTimeout() {
        Frame& k = frames.back();
        const std::string action = st.pendingApprobs[k.approb].action;
        const int line = k.stmt->line;
        const int limit = k.limit;
        const Stmt* elseNode = k.elseNode;
        frames.pop_back();
        st.log.push_back({ st.ticks, "confirmation absente — délai de " + std::to_string(limit) + " ticks expiré (" + action + ")" });
        st.emit("warn", "confirm(" + std::to_string(limit) + ") — aucune confirmation dans le délai");
        st.evt(EngineEvent{ "confirm", line, action, 0, { { "action", action }, { "ok", "0" } } });
        if (elseNode) pushBlock(childrenOf(elseNode));
        return Step::Go;
    }

    /** La confirmation (Notion § 12 : « le programme destinataire doit explicitement répondre ») :
        le premier message venu de l'ordinateur à qui la demande a été envoyée, arrivé après la
        demande. approb sans « to » (diffusion) : une réponse de n'importe quel ordinateur compte.
        Le message est pris par confirm (étape D, point 24 du LISEZMOI). */
    bool takeConfirmation(const ApprobRecord& pending, Message& out) {
        for (size_t i = 0; i < st.inbox.size(); ++i) {
            const Message& m = st.inbox[i];
            if (pending.sentAt >= 0 && m.arrived <= pending.sentAt) continue;
            if (pending.target != "network" && m.from != pending.target) continue;
            out = m;
            st.inbox.erase(st.inbox.begin() + (long)i);
            return true;
        }
        return false;
    }

    Step stepConfirm() {
        Frame& k = frames.back();
        if (tick <= k.lastTick) return Step::Yield;
        k.lastTick = tick;
        const long long waited = tick - k.startTick;
        {
            Message reply;
            if (takeConfirmation(st.pendingApprobs[k.approb], reply)) {
                /* Une vraie réponse, arrivée par le réseau (étape D). */
                const std::string action = st.pendingApprobs[k.approb].action;
                const int line = k.stmt->line;
                frames.pop_back();
                st.lastReceived = reply;
                st.lastReceivedUsed = false;
                st.log.push_back({ st.ticks, "confirmation reçue : " + action });
                st.emit("ok", "[réseau] confirmation reçue de " + reply.from + " — " + action + " (« " + reply.text + " »)");
                ++st.effectCount; ++st.obsCount;
                st.evt(EngineEvent{ "confirm", line, action, 0, { { "action", action }, { "ok", "1" }, { "from", reply.from }, { "message", reply.text } } });
                return Step::Go;
            }
        }
        if (cfg.testMode && !st.pendingApprobs[k.approb].peerPresent && waited >= TEST_CONFIRM_TICKS) {
            /* TEST seulement, et seulement si l'ordinateur visé n'est pas dans le TEST : sa réponse est
               simulée (l'écran le dit). En vrai, rien n'est confirmé tout seul (Notion § 12). */
            const ApprobRecord& pending = st.pendingApprobs[k.approb];
            const std::string action = pending.action;
            const std::string from = pending.target == "network" ? "166.016.900" : pending.target;
            const int line = k.stmt->line;
            frames.pop_back();
            st.lastReceived = Message{ "message", from, "DONE" };
            st.lastReceivedUsed = false;
            st.log.push_back({ st.ticks, "confirmation reçue : " + action });
            st.emit("ok", "[réseau] confirmation reçue (simulée) — " + action);
            ++st.effectCount; ++st.obsCount;
            st.evt(EngineEvent{ "confirm", line, action, 0, { { "action", action }, { "ok", "1" } } });
            return Step::Go;
        }
        if (k.limit >= 0 && waited >= k.limit) return confirmTimeout();
        return Step::Yield;
    }

    /* ════════════════════ commandes personnalisées (Notion § 4) ════════════════════ */
    Step startCall(const Stmt* node) {
        auto it = st.commands.find(node->name);
        if (it == st.commands.end())
            return raise(node->line, "Commande personnalisée « " + node->name + " » inconnue");
        const Stmt* cmd = it->second;
        std::vector<Value> values;
        values.reserve(node->argsSrc.size());
        for (const auto& arg : node->argsSrc) {
            values.push_back(evaluate(arg, st));
            if (st.err) return raiseFromState(node->line);
        }
        std::unordered_map<std::string, std::optional<Value>> childScope;
        for (size_t i = 0; i < cmd->params.size(); ++i)
            childScope[cmd->params[i]] = i < values.size() ? std::optional<Value>(values[i]) : std::optional<Value>(std::nullopt);
        CallSave save;
        save.vars = std::move(st.vars);
        save.prime = std::move(st.primeScope);
        calls.push_back(std::move(save));
        st.vars = std::move(childScope);
        st.primeScope.reset();
        waitStarts.push_back(-1);   // « time » repart de 0 dans la commande
        Frame c; c.kind = FK::Call; c.stmt = node; c.callIdx = (int)calls.size() - 1; c.uid = nextUid++;
        frames.push_back(std::move(c));
        pushBlock(childrenOf(cmd));
        return Step::Go;
    }

    /* ════════════════════ envois répétés ════════════════════ */
    /** La boucle ou la commande la plus proche qui contient l'instruction en cours (0 = niveau principal). */
    long long currentAnchor() const {
        for (size_t k = frames.size(); k-- > 0;)
            if (frames[k].kind == FK::Loop || frames[k].kind == FK::Call) return frames[k].uid;
        return 0;
    }
    /** Enlève les envois dont la boucle ou la commande est terminée. */
    void pruneRepeats() {
        if (repeats.empty()) return;
        std::vector<RepeatSend> kept;
        for (const auto& r : repeats) {
            bool alive = r.anchorUid == 0;
            for (size_t k = 0; !alive && k < frames.size(); ++k) alive = frames[k].uid == r.anchorUid;
            if (alive) kept.push_back(r);
        }
        repeats.swap(kept);
    }
    /** Renvoie les messages dont c'est le tour. Faux si une erreur a arrêté le programme. */
    bool fireRepeats() {
        pruneRepeats();
        for (auto& r : repeats) {
            if (tick < r.next) continue;
            r.stmt->cmd->exec(*r.stmt, st);
            if (st.err) { raiseFromState(r.stmt->line); pruneRepeats(); return status == ExecStatus::Running; }
            r.next += r.stmt->freqTicks;
            if (r.next <= tick) r.next = tick + r.stmt->freqTicks;
        }
        return true;
    }

    /* ════════════════════ un tick ════════════════════ */
    void runTick() {
        if (status != ExecStatus::Running) return;
        ++tick;
        st.ticks = tick - 1;   // numéro affiché (lignes, journal, événements) : le premier tick est le tick 0, comme avant
        budget = cfg.budget;
        if (!fireRepeats()) return;
        for (;;) {
            if (status != ExecStatus::Running) return;
            if (frames.empty()) {
                /* au niveau principal, un envoi répété garde le programme en marche jusqu'au STOP */
                pruneRepeats();
                if (repeats.empty()) finishOk();
                return;
            }
            syncElapsed();
            Step r = Step::Go;
            switch (frames.back().kind) {
            case FK::Block:   r = stepBlock(); break;
            case FK::Loop:    r = stepLoop(); break;
            case FK::Wait:    r = stepWait(); break;
            case FK::Confirm: r = stepConfirm(); break;
            case FK::Call:    finishCall(std::nullopt); break;   // fin du bloc de la commande, sans return
            case FK::Sleep:
                if (tick < frames.back().lastTick) r = Step::Yield;
                else frames.pop_back();
                break;
            }
            if (r == Step::Yield) return;
        }
    }

    void begin() {
        if (status != ExecStatus::Ready) return;
        prepare();
        collectCommands(root);
        st.evt(EngineEvent{ "program-start", 0, "", 0, {} });
        /* Pré-vol : un « then » sans hôte rend le programme invalide — rien n'est exécuté */
        for (const Stmt* n : prog.ordered) {
            if (n->orphanThen.empty()) continue;
            std::string message;
            if (n->orphanThen == "double") message = "« then » en double — une seule branche then par condition";
            else if (n->orphanThen == "while" || n->orphanThen == "confirm") message = "« then … » après " + n->orphanThen + " — construction non définie";
            else message = "« then … » sans if / else if / else correspondant";
            st.emit("err", "Error at line " + std::to_string(n->line) + ": " + message);
            st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(n->line) + " : " + message });
            st.evt(EngineEvent{ "error", n->line, message, 0, {} });
            status = ExecStatus::Failed;
            st.failed = true;
            st.evt(EngineEvent{ "done", 0, "", 0, { { "ok", "0" }, { "outputs", "0" }, { "aborted", "0" } } });
            return;
        }
        if (root.empty()) st.emit("warn", "Rien à exécuter — le programme est vide.");
        pushBlock(root);
        status = ExecStatus::Running;
    }
};

Executor::Executor(const Program& program, const ExecConfig& cfg) : impl_(std::make_unique<Impl>(program, cfg)) {}
Executor::~Executor() = default;
void Executor::begin() { impl_->begin(); }
void Executor::runTick() { impl_->runTick(); }
ExecStatus Executor::status() const { return impl_->status; }
long long Executor::tick() const { return impl_->tick; }
size_t Executor::frameCount() const { return impl_->frames.size(); }
RuntimeState& Executor::state() { return impl_->st; }
const RuntimeState& Executor::state() const { return impl_->st; }

void Executor::setJoystick(double x, double y) {
    impl_->st.sensors.values["x"] = round2(clamp1000(x));
    impl_->st.sensors.values["y"] = round2(clamp1000(y));
}
void Executor::setSensor(const std::string& name, double value) {
    if (impl_->cfg.testMode) return;   // TEST : les sondes restent simulées
    if (name == "x" || name == "y") return;   // le joystick passe par setJoystick
    if (!std::isfinite(value)) return;
    impl_->st.sensors.values[name] = value;
}
void Executor::setKeysDown(const std::vector<std::string>& keys) {
    impl_->st.keysDown.clear();
    for (const auto& k : keys) impl_->st.keysDown.insert(lowerText(k));
}
void Executor::deliver(const Message& message) {
    RuntimeState& st = impl_->st;
    if (st.inbox.size() >= MAX_INBOX) {
        /* Boîte pleine (personne ne lit) : le plus ancien message part, et l'écran le dit une fois. */
        st.inbox.erase(st.inbox.begin());
        if (!impl_->inboxFull) st.emit("warn", "[réseau] boîte de réception pleine (" + std::to_string(MAX_INBOX) + " messages non lus) : les plus anciens sont effacés");
        impl_->inboxFull = true;
    } else if (st.inbox.size() < MAX_INBOX / 2) {
        impl_->inboxFull = false;
    }
    st.inbox.push_back(message);
}

std::vector<OutMessage> Executor::takeOutbox() {
    std::vector<OutMessage> out;
    out.swap(impl_->st.outbox);
    return out;
}

void Executor::markApprobSent(int approbId, long long round, bool delivered) {
    RuntimeState& st = impl_->st;
    for (auto& r : st.pendingApprobs) if (r.id == approbId) { r.sentAt = round; r.peerPresent = delivered; }
    for (auto& r : st.approbs) if (r.id == approbId) { r.sentAt = round; r.peerPresent = delivered; }
}
void Executor::endNow() {
    if (impl_->status != ExecStatus::Running) return;
    impl_->frames.clear();
    impl_->repeats.clear();
    impl_->finishOk();
}

} // namespace hel
