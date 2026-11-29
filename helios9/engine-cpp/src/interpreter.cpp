/* interpreter.cpp — port exécutif de hel.js (simulate). */
#include "interpreter.hpp"
#include "sensors.hpp"
#include "expr.hpp"
#include "commands.hpp"
#include <algorithm>
#include <cmath>

namespace hel {

static const long long WAIT_MAX_TICKS = 5000;
static const int SIM_CYCLES = 3;
static const long long CONFIRM_TICKS = 20;
static const int KEY_PRESS_CYCLES = 4;
static const long long STEPS_LIMIT = 500;

/* ── utilitaires : listes de pointeurs vers nœuds ────────── */
static double clamp1000(double v) { if (!std::isfinite(v)) return 0.0; return std::max(-1000.0, std::min(1000.0, v)); }

static std::vector<const Stmt*> rawOf(const std::vector<StmtPtr>& nodes) {
    std::vector<const Stmt*> out; out.reserve(nodes.size());
    for (auto& p : nodes) out.push_back(p.get());
    return out;
}

/** Corps d'une branche conditionnelle / d'une interruption : thenBranch ∪ children, ordre source. */
static std::vector<const Stmt*> bodyOf(const Stmt* n) {
    std::vector<const Stmt*> out;
    out.reserve(n->thenBranch.size() + n->children.size());
    for (auto& p : n->thenBranch) out.push_back(p.get());
    for (auto& p : n->children)   out.push_back(p.get());
    std::stable_sort(out.begin(), out.end(), [](const Stmt* a, const Stmt* b) { return a->line < b->line; });
    return out;
}

static void execBlock(const std::vector<const Stmt*>& nodes, RuntimeState& st);
static long long execConditional(const Stmt* node, const std::vector<const Stmt*>& siblings, size_t index, RuntimeState& st);
static long long execCall(const Stmt* node, RuntimeState& st);
static long long consumeElseSibling(const std::vector<const Stmt*>& siblings, size_t index);
static long long skipSiblingChain(const std::vector<const Stmt*>& siblings, size_t from);
static long long execNode(const Stmt* node, const std::vector<const Stmt*>& siblings, size_t index, RuntimeState& st);

/* ── collecte des commandes personnalisées (create command) ── */
static void collectCommands(const std::vector<const Stmt*>& nodes, RuntimeState& st) {
    for (const Stmt* n : nodes) {
        if (n->kind == Kind::CreateCommand) st.commands[n->name] = n;
        collectCommands(rawOf(n->children), st);
    }
}

/* ════════════════════ bloc de base ════════════════════ */

static void execBlock(const std::vector<const Stmt*>& nodes, RuntimeState& st) {
    for (size_t i = 0; i < nodes.size(); ++i) {
        if (st.failed) return;
        const Stmt* node = nodes[i];
        ++st.steps;
        st.evt(EngineEvent{ "line", node->line, node->text, 0 });
        if (st.steps > STEPS_LIMIT) {
            int ln = node->line;
            st.emit("err", "Error at line " + std::to_string(ln) + ": Limite de sécurité — 500 opérations simulées");
            st.log.push_back({ st.ticks, "Limite de sécurité atteinte (ligne " + std::to_string(ln) + ")" });
            st.evt(EngineEvent{ "error", ln, "Limite de sécurité : 500 opérations", 0 });
            st.failed = true;
            return;
        }
        if (!node->orphanThen.empty()) {
            int ln = node->line;
            st.emit("err", "Error at line " + std::to_string(ln) + ": « then » sans if / else if / else / while correspondant");
            st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(ln) + " : « then » orphelin" });
            st.evt(EngineEvent{ "error", ln, "« then » orphelin", 0 });
            st.failed = true;
            return;
        }
        try {
            long long skip = execNode(node, nodes, i, st);
            i += (size_t)skip;
        } catch (const ReturnSignal&) {
            throw;   // remonte jusqu'à execCall / racine
        } catch (const BreakSignal&) {
            throw;
        } catch (const ContinueSignal&) {
            throw;
        } catch (const RuntimeError& error) {
            int ln = error.line ? error.line : node->line;
            const std::string& message = error.message;
            st.emit("err", "Error at line " + std::to_string(ln) + ": " + message);
            st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(ln) + " : " + message });
            st.evt(EngineEvent{ "error", ln, message, 0 });
            st.failed = true;
            return;
        } catch (const std::exception& error) {
            int ln = node->line;
            st.emit("err", "Error at line " + std::to_string(ln) + ": " + error.what());
            st.log.push_back({ st.ticks, std::string("Erreur ligne ") + std::to_string(ln) + " : " + error.what() });
            st.evt(EngineEvent{ "error", ln, error.what(), 0 });
            st.failed = true;
            return;
        }
    }
}

/* ════════════ interruptions après wait (spec §6) ═══════ */
static bool execInterrupt(const Stmt* interruptNode, RuntimeState& st) {
    long long before = st.obsCount;
    auto body = bodyOf(interruptNode);
    execBlock(body, st);
    if (st.failed) return true;
    if (st.obsCount <= before) {
        int ln = interruptNode->line;
        st.emit("warn", "Command useless at line " + std::to_string(ln) + ".");
        st.log.push_back({ st.ticks, "Command useless at line " + std::to_string(ln) + "." });
        st.evt(EngineEvent{ "warn", ln, "Command useless", 0 });
    }
    return true;
}

/* & wait(…)+ / wait(…)− : le premier comparateur nu au niveau 0 devient => (resp. =<). */
static std::string rewriteWaitSuffix(const std::string& condSrc, const std::string& suffix) {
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

static long long execWait(const Stmt* node, const std::vector<const Stmt*>& siblings, size_t index, RuntimeState& st) {
    std::vector<const Stmt*> interrupts;
    long long consumed = 0;
    for (size_t j = index + 1; j < siblings.size(); ++j) {
        if (siblings[j]->kind == Kind::If) { interrupts.push_back(siblings[j]); ++consumed; }
        else break;
    }

    long long pos = node->loopPos;
    if (pos == 0) { pos = 0; for (size_t j = 0; j <= index; ++j) if (siblings[j]->kind == Kind::Wait) ++pos; }

    const long long prevElapsed = st.elapsedTicks;
    st.elapsedTicks = 0;
    st.activeWait = ActiveWait{ (int)pos, false, {} };

    std::string condSrc = node->condSrc;
    if (!condSrc.empty() && !node->suffix.empty()) condSrc = rewriteWaitSuffix(condSrc, node->suffix);
    const long long maxTicks = node->durTicks >= 0.0 ? std::max(1LL, (long long)std::ceil(node->durTicks)) : WAIT_MAX_TICKS;

    bool satisfied = false;
    for (long long tick = 1; tick <= maxTicks; ++tick) {
        ++st.ticks; ++st.elapsedTicks;
        hiddenDrift(st.sensors, st.seed);
        for (const auto& sensor : SENSORS) {
            auto old = st.vars.find(sensor.name);
            if (old != st.vars.end() && old->second.has_value()) {
                st.vars["last_" + sensor.name] = old->second;
                st.vars[sensor.name] = Value{ round2(st.sensors.values.at(sensor.name)) };
            }
        }
        if (st.failed) break;

        /* Déclencheurs d'interruption (spec §6/§12) — déclenchement unique par wait */
        for (const Stmt* in : interrupts) {
            auto& fired = st.activeWait->fired;
            if (std::find(fired.begin(), fired.end(), in) != fired.end()) continue;
            double value = 0.0;
            try { value = evalCondition(in->condSrc, st) != 0 ? 1.0 : 0.0; } catch (...) { value = 0.0; }
            if (value) { fired.push_back(in); execInterrupt(in, st); }
        }
        if (st.failed) break;

        if (node->durTicks >= 0.0) {
            if ((double)tick >= node->durTicks) satisfied = true;
        } else if (!condSrc.empty()) {
            try { satisfied = evalCondition(condSrc, st) != 0; }
            catch (const RuntimeError& error) {
                int ln = node->line;
                const std::string& message = error.message;
                st.emit("err", "Error at line " + std::to_string(ln) + ": " + message);
                st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(ln) + " : " + message });
                st.evt(EngineEvent{ "error", ln, message, 0 });
                st.failed = true;
                break;
            }
        } else satisfied = true;

        if (satisfied || (st.activeWait && st.activeWait->cancelled)) break;
    }

    const bool wasCancelled = st.activeWait.has_value() && st.activeWait->cancelled;
    const long long effective = st.elapsedTicks;
    st.activeWait.reset();
    st.elapsedTicks = prevElapsed;
    if (!satisfied && node->durTicks < 0.0 && !st.failed && !wasCancelled) {
        st.emit("dim", "wait non résolue après " + std::to_string(WAIT_MAX_TICKS) + " ticks (simulation limitée) — le programme continue");
        st.log.push_back({ st.ticks, "wait ligne " + std::to_string(node->line) + " : borne de simulation atteinte" });
    }
    st.evt(EngineEvent{ "wait", node->line, "", effective });
    return consumed;
}

/* ── boucle générique (repeat / while / always) ── */
static std::string execLoop(const Stmt* node, RuntimeState& st, const std::function<bool()>& test, int maxIterations) {
    LoopRecord record{ node->kind == Kind::Always ? "always" : node->kind == Kind::Repeat ? "repeat" : "while", false };
    st.loopStack.push_back(record);
    const size_t idx = st.loopStack.size() - 1;
    int iterations = 0;
    std::string outcome = "end";
    for (;;) {
        if (st.failed) { outcome = "end"; break; }
        if (++iterations > maxIterations) { outcome = "limit"; break; }
        if (st.loopStack[idx].paused) { st.ticks += 1; continue; }
        if (test && !test()) { outcome = "end"; break; }
        try {
            execBlock(rawOf(node->children), st);
        } catch (const ContinueSignal&) {
            /* itération suivante */
        } catch (const BreakSignal&) {
            outcome = "break"; break;
        }
        /* ReturnSignal remonte */
    }
    st.loopStack.pop_back();
    return outcome;
}

/* ════════════════════ execNode ════════════════════
   Les commandes simples (start, stop, put, power, ask, send, show, log…) ont leur action
   dans la table des commandes (commands.cpp, champ « exec ») : on l'appelle directement.
   Ici ne restent que les structures (boucles, conditions, attentes, appels). */
static long long execNode(const Stmt* node, const std::vector<const Stmt*>& siblings, size_t index, RuntimeState& st) {
    const int ln = node->line;

    if (node->kind != Kind::Bad && node->cmd && node->cmd->exec) {
        node->cmd->exec(*node, st);
        return 0;
    }

    switch (node->kind) {

    case Kind::Always: {
        LoopRecord record{ "always", false };
        st.loopStack.push_back(record);
        const size_t idx = st.loopStack.size() - 1;
        for (int c = 1; c <= SIM_CYCLES && !st.failed; ++c) {
            st.emit("dim", "──── cycle simulé " + std::to_string(c) + "/" + std::to_string(SIM_CYCLES) + " (cadence nominale, temps accéléré) ────");
            st.evt(EngineEvent{ "cycle", 0, "cycle", 0, { { "cycle", std::to_string(c) } } });
            if (st.loopStack[idx].paused) continue;
            try {
                execBlock(rawOf(node->children), st);
            } catch (const ContinueSignal&) {
                /* cycle suivant */
            } catch (const BreakSignal&) {
                break;
            } /* ReturnSignal remonte */
        }
        st.loopStack.pop_back();
        return 0;
    }

    case Kind::Repeat:
        execLoop(node, st, []() { return true; }, std::min(std::max(1, node->n), 1000));
        return 0;

    case Kind::While:
        if (!node->key.empty()) {
            std::string key;
            key.reserve(node->key.size());
            for (char c : node->key) key += (char)std::tolower((unsigned char)c);
            if (!st.keyPresses.count(key)) st.keyPresses[key] = KEY_PRESS_CYCLES;
            execLoop(node, st, [&st, key]() {
                int left = st.keyPresses.count(key) ? st.keyPresses[key] : 0;
                if (left <= 0) return false;
                st.keyPresses[key] = left - 1;
                st.ticks += 1;
                return true;
            }, 1000);
        } else {
            std::string condSrc = node->condSrc;
            std::string outcome = execLoop(node, st, [&st, condSrc]() -> bool { return evalCondition(condSrc, st) != 0; }, 500);
            /* « else » après while : exécuté une seule fois si la condition devient fausse — jamais après break */
            if (outcome != "break") {
                const Stmt* next = index + 1 < siblings.size() ? siblings[index + 1] : nullptr;
                if (next && next->kind == Kind::Else) {
                    execBlock(rawOf(next->children), st);
                    return 1;
                }
            }
        }
        return 0;

    case Kind::If:
        return execConditional(node, siblings, index, st);

    case Kind::ElseIf:
        return 0;   // consommé par la chaîne du if parent

    case Kind::Else:
        return 0;   // consommé par le if/elseIf/while/confirm frère

    case Kind::Wait:
        return execWait(node, siblings, index, st);

    case Kind::Break:    throw BreakSignal{};
    case Kind::Continue: throw ContinueSignal{};

    case Kind::Return: {
        Value value = !node->exprSrc.empty() ? evaluate(node->exprSrc, st) : Value{ 0.0 };
        throw ReturnSignal{ value };
    }

    case Kind::CreateCommand:
        return 0;   // déclaration consommée par collectCommands

    case Kind::Call:
        return execCall(node, st);

    case Kind::Confirm: {
        ApprobRecord* pending = nullptr;
        for (auto it = st.pendingApprobs.rbegin(); it != st.pendingApprobs.rend(); ++it) if (!it->resolved) { pending = &*it; break; }
        if (!pending) {
            st.emit("warn", "confirm sans approb préalable — ignorée");
            return consumeElseSibling(siblings, index);
        }
        pending->resolved = true;
        st.ticks += CONFIRM_TICKS;
        st.elapsedTicks = st.elapsedTicks + CONFIRM_TICKS;
        const bool ok = node->ticks == -1 || (long long)node->ticks >= CONFIRM_TICKS;
        const std::string action = pending->action;
        if (ok) {
            const std::string from = pending->target == "network" ? "166.016.900" : pending->target;
            st.lastReceived = Message{ "message", from, "DONE" };
            st.log.push_back({ st.ticks, "confirmation reçue : " + action });
            st.emit("ok", "[réseau] confirmation reçue (simulée) — " + action);
            ++st.effectCount; ++st.obsCount;
            st.evt(EngineEvent{ "confirm", ln, action, 0, { { "action", action }, { "ok", "1" } } });
        } else {
            st.log.push_back({ st.ticks, "confirmation absente — délai de " + std::to_string(node->ticks) + " ticks expiré (" + action + ")" });
            st.emit("warn", "confirm(" + std::to_string(node->ticks) + ") — aucune confirmation dans le délai");
            st.evt(EngineEvent{ "confirm", ln, action, 0, { { "action", action }, { "ok", "0" } } });
        }
        const long long skipped = consumeElseSibling(siblings, index);
        if (!ok) {
            const Stmt* next = index + 1 < siblings.size() ? siblings[index + 1] : nullptr;
            if (next && next->kind == Kind::Else) execBlock(rawOf(next->children), st);
        }
        return skipped;
    }

    /* Ligne mal écrite : jamais sautée en silence (étape B). La vérification l'a déjà refusée ;
       si on exécute quand même sans vérifier, c'est une erreur à cette ligne. */
    case Kind::Bad:
        throw RuntimeError{ node->badMessage.empty() ? std::string("Syntaxe invalide") : node->badMessage, ln };

    case Kind::Then:
        return 0;   // « then » seul résiduel — normalisation déjà passée ; inerte

    default:
        throw RuntimeError{ "Syntax unknown and undefined.", ln };
    }
}

/* Consomme l'éventuel « else » qui suit un confirm (les deux branches le réclament). */
static long long consumeElseSibling(const std::vector<const Stmt*>& siblings, size_t index) {
    if (index + 1 < siblings.size() && siblings[index + 1]->kind == Kind::Else) return 1;
    return 0;
}

/* Compte les « then / elseIf / else » consécutifs à partir de `from`. */
static long long skipSiblingChain(const std::vector<const Stmt*>& siblings, size_t from) {
    long long n = 0;
    while (from + (size_t)n < siblings.size()) {
        Kind k = siblings[from + (size_t)n]->kind;
        if (k == Kind::Then || k == Kind::ElseIf || k == Kind::Else) ++n;
        else break;
    }
    return n;
}

static long long execConditional(const Stmt* node, const std::vector<const Stmt*>& siblings, size_t index, RuntimeState& st) {
    const bool cond = evalCondition(node->condSrc, st) != 0;
    if (cond) {
        execBlock(bodyOf(node), st);
        return skipSiblingChain(siblings, index + 1);
    }
    size_t k = index + 1;
    long long consumed = 0;
    while (k < siblings.size() && (siblings[k]->kind == Kind::ElseIf || siblings[k]->kind == Kind::Else)) {
        const Stmt* candidate = siblings[k];
        if (candidate->kind == Kind::Else) {
            execBlock(rawOf(candidate->children), st);
            return (long long)(k - index);
        }
        if (evalCondition(candidate->condSrc, st) != 0) {
            execBlock(bodyOf(candidate), st);
            return (long long)(k - index) + skipSiblingChain(siblings, k + 1);
        }
        ++k; ++consumed;
    }
    return consumed;
}

/* Appel de commande personnalisée : contexte de variables séparé (spec §4). */
static long long execCall(const Stmt* node, RuntimeState& st) {
    auto it = st.commands.find(node->name);
    if (it == st.commands.end())
        throw RuntimeError{ "Commande personnalisée « " + node->name + " » inconnue", node->line };

    const Stmt* cmd = it->second;
    std::vector<Value> values;
    values.reserve(node->argsSrc.size());
    for (const auto& arg : node->argsSrc) values.push_back(evaluate(arg, st));

    std::unordered_map<std::string, std::optional<Value>> childScope;
    for (size_t i = 0; i < cmd->params.size(); ++i)
        childScope[cmd->params[i]] = i < values.size() ? std::optional<Value>(values[i]) : std::optional<Value>(std::nullopt);

    auto prevVars = std::move(st.vars);
    auto prevPrime = std::move(st.primeScope);
    const long long prevElapsed = st.elapsedTicks;
    const bool failedBefore = st.failed;

    st.vars = std::move(childScope);
    st.primeScope.reset();
    st.elapsedTicks = 0;

    std::optional<Value> returnValue;
    try {
        execBlock(rawOf(cmd->children), st);
    } catch (const ReturnSignal& sig) {
        returnValue = sig.value;
    } catch (const BreakSignal&) {
        returnValue = std::nullopt;   // Break/Continue ne remontent pas dans l'appelant
    } catch (const ContinueSignal&) {
        returnValue = std::nullopt;
    }

    auto snapshotMap = st.vars;   // valeurs internes exposées via temp'
    std::unordered_map<std::string, Value> snapshot;
    snapshot.reserve(snapshotMap.size());
    for (auto& [k, v] : snapshotMap) if (v.has_value()) snapshot[k] = *v;

    st.vars = std::move(prevVars);
    st.primeScope = std::move(snapshot);
    st.elapsedTicks = prevElapsed;
    st.lastReturn = returnValue;
    st.vars["result"] = std::optional<Value>(returnValue.has_value() ? *returnValue : Value{ 0.0 });

    /* Spec §4 : l'erreur d'une commande arrête LA COMMANDE, pas le programme principal */
    if (st.failed && !failedBefore) st.failed = false;

    st.evt(EngineEvent{ "call", node->line, node->name, 0,
        { { "name", node->name }, { "value", returnValue.has_value() ? valueToText(*returnValue) : "" } } });
    return 0;
}

/* ════════════════════ entrée principale ════════════════════ */
SimResult Simulate(const Program& program, const SimContext& ctx) {
    RuntimeState st;
    st.localIp = !ctx.localIp.empty() ? ctx.localIp : "166.016.900";
    st.sensors = createSensorState();
    st.sensors.values["x"] = round2(clamp1000(ctx.joystickX));
    st.sensors.values["y"] = round2(clamp1000(ctx.joystickY));
    st.nominalPower = ctx.nominalPower;
    st.defaultNominalPower = (std::isfinite(ctx.defaultNominalPower) && ctx.defaultNominalPower > 0.0) ? ctx.defaultNominalPower : 2000.0;
    for (const auto& m : MACHINES) st.machines[m] = "off";   // engine → on/off via `start engine` (spec S12)
    st.inbox = ctx.fakeInbox;
    st.seed = ctx.seed;
    if (ctx.onEmit) st.emitFn = ctx.onEmit;
    if (ctx.onEvent) st.evtFn = ctx.onEvent;
    st.onClearScreen = ctx.onClearScreen;

    std::vector<const Stmt*> topLevel = rawOf(program.root);
    collectCommands(topLevel, st);

    st.evt(EngineEvent{ "program-start", 0, "", 0, {} });

    /* Pré-vol : un « then » sans hôte rend le programme invalide — rien n'est exécuté */
    for (const Stmt* n : program.ordered) {
        if (n->orphanThen.empty()) continue;
        std::string message;
        if (n->orphanThen == "double") message = "« then » en double — une seule branche then par condition";
        else if (n->orphanThen == "while" || n->orphanThen == "confirm") message = "« then … » après " + n->orphanThen + " — construction non définie";
        else message = "« then … » sans if / else if / else correspondant";
        st.emit("err", "Error at line " + std::to_string(n->line) + ": " + message);
        st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(n->line) + " : " + message });
        st.evt(EngineEvent{ "error", n->line, message, 0, {} });
        st.evt(EngineEvent{ "done", 0, "", 0, { { "ok", "0" }, { "outputs", "0" }, { "aborted", "0" } } });
        SimResult res;
        res.ok = false; res.outputs = 0; res.aborted = false; res.state = std::move(st);
        return res;
    }

    if (topLevel.empty()) st.emit("warn", "Rien à exécuter — le programme est vide.");

    try {
        execBlock(topLevel, st);
    } catch (const BreakSignal&) {
        st.emit("dim", "break hors boucle — ignoré");
    } catch (const ContinueSignal&) {
        st.emit("dim", "continue hors boucle — ignoré");
    } catch (const ReturnSignal&) {
        st.emit("dim", "return hors commande — ignoré");
    }

    st.evt(EngineEvent{ "done", 0, "", 0,
        { { "ok", st.failed ? "0" : "1" }, { "outputs", std::to_string(st.outputs) }, { "aborted", "0" } } });

    SimResult res;
    res.ok = !st.failed;
    res.outputs = st.outputs;
    res.aborted = false;
    res.state = std::move(st);
    return res;
}

} // namespace hel
