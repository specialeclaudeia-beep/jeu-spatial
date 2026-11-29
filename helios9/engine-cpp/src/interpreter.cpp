/* interpreter.cpp — le TEST, sur le moteur pas à pas (étape C, 29/11/2026). */
#include "interpreter.hpp"

namespace hel {

SimResult Simulate(const Program& program, const SimContext& ctx) {
    ExecConfig cfg;
    cfg.testMode = true;
    cfg.localIp = ctx.localIp;
    cfg.seed = ctx.seed;
    cfg.budget = ctx.budget;
    cfg.traceLines = true;
    cfg.nominalPower = ctx.nominalPower;
    cfg.defaultNominalPower = ctx.defaultNominalPower;
    cfg.inbox = ctx.fakeInbox;
    cfg.joystickX = ctx.joystickX;
    cfg.joystickY = ctx.joystickY;

    Executor ex(program, cfg);
    RuntimeState& st = ex.state();
    if (ctx.onEmit) st.emitFn = ctx.onEmit;
    if (ctx.onEvent) st.evtFn = ctx.onEvent;
    st.onClearScreen = ctx.onClearScreen;

    ex.begin();
    const long long maxTicks = ctx.maxTicks > 0 ? ctx.maxTicks : TEST_DEFAULT_TICKS;
    bool testLimit = false;
    while (ex.status() == ExecStatus::Running) {
        if (ex.tick() >= maxTicks) {
            testLimit = true;
            st.emit("dim", "TEST arrêté après " + std::to_string(ex.tick()) + " ticks (" + numberToText((double)ex.tick() / TICKS_PER_SECOND)
                + " s de jeu) : la durée du TEST est bornée, le programme tournait encore.");
            break;
        }
        if (ctx.maxLines > 0 && st.lines.size() >= ctx.maxLines) {
            testLimit = true;
            st.emit("dim", "TEST arrêté après " + std::to_string(ex.tick()) + " ticks : plus de " + std::to_string(ctx.maxLines) + " lignes à l'écran.");
            break;
        }
        ex.runTick();
    }
    if (testLimit) {
        ex.endNow();
        /* endNow a écrit « done » (ok) ; on y ajoute que le TEST a été borné */
        if (!st.events.empty() && st.events.back().type == "done") st.events.back().data["testLimit"] = "1";
    }

    SimResult res;
    res.ok = ex.status() != ExecStatus::Failed;
    res.outputs = st.outputs;
    res.aborted = false;
    res.testLimit = testLimit;
    res.ticks = ex.tick();
    res.state = std::move(st);
    return res;
}

} // namespace hel
