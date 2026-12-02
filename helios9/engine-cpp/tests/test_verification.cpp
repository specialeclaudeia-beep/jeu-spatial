/* test_verification.cpp — étape B de HELIOS-9 (29/11/2026).
   - la table des commandes (une entrée par commande : forme, vérifications, action, aide) ;
   - la vérification en C++ (mêmes messages que l'ancien éditeur web ; la comparaison complète
     avec hel.js est dans test/verification-parite.test.mjs) ;
   - plus aucune ligne invalide sautée en silence ;
   - engine = start (state) (on / off), ask start (erreur claire), unwait seul ;
   - l'ABI C : hel_engine_check, hel_engine_commands, et run qui refuse un programme faux. */
#include "../src/analyzer.hpp"
#include "../src/commands.hpp"
#include "../src/interpreter.hpp"
#include "../src/lexer.hpp"
#include "../godot/hel_engine.h"
#include <climits>
#include <cstdio>
#include <cstring>
#include <set>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

/* « ligne: message » pour comparer facilement */
static std::vector<std::string> fmt(const std::vector<Diagnostic>& v) {
    std::vector<std::string> out;
    for (const auto& d : v) out.push_back(std::to_string(d.line) + ": " + d.msg);
    return out;
}
static void show(const char* what, const std::vector<std::string>& v) {
    std::printf("    %s :", what);
    for (const auto& s : v) std::printf(" [%s]", s.c_str());
    std::printf("\n");
}
static void expectDiag(int line, const std::string& src, const AnalyzeContext& ctx,
                       const std::vector<std::string>& errs, const std::vector<std::string>& warns) {
    const Analysis a = analyzeSource(src, ctx);
    ++g_checks;
    if (fmt(a.errors) != errs || fmt(a.warnings) != warns) {
        ++g_failures;
        std::printf("ÉCHEC %s:%d — vérification de « %s »\n", __FILE__, line, src.c_str());
        show("erreurs obtenues", fmt(a.errors)); show("erreurs attendues", errs);
        show("avertissements obtenus", fmt(a.warnings)); show("avertissements attendus", warns);
    }
}
#define EXPECT_DIAG(...) expectDiag(__LINE__, __VA_ARGS__)

static const char* MACHINES_TXT = "engine, cooler, alarm, generator, airlock, lights, shields, reactor";
static const char* SONDES_TXT = "temp, pressure, fuel, hull, o2, motion, voltage, x, y";

static SimResult runRaw(const std::string& src) {   // exécute SANS vérifier (pour prouver l'absence de saut silencieux)
    ParsedProgram p = parseProgram(src);
    return Simulate(p.program, SimContext{});
}
static bool hasLine(const SimResult& r, const std::string& needle) {
    for (const auto& [t, text] : r.state.lines) if (text.find(needle) != std::string::npos) return true;
    return false;
}

int main() {
    const AnalyzeContext none;

    /* ══ 1. La table des commandes ══ */
    {
        const auto& T = commandTable();
        CHECK(T.size() >= 45);
        std::set<std::string> ids;
        std::set<Kind> kinds;
        for (const auto& d : T) {
            if (!ids.insert(d.id).second) std::printf("ÉCHEC id en double : %s\n", d.id);
            CHECK(d.pattern && *d.pattern);
            CHECK(d.syntax && *d.syntax);
            CHECK(d.help && *d.help);
            CHECK(d.example && *d.example);
            CHECK(d.words != nullptr);
            if ((d.badPrefix == nullptr) != (d.badMessage == nullptr)) std::printf("ÉCHEC %s : badPrefix sans badMessage\n", d.id);
            CHECK((d.badPrefix == nullptr) == (d.badMessage == nullptr));
            /* une commande simple (Kind::Effect) a tout dans sa ligne : vérification ET action */
            if (d.kind == Kind::Effect) { CHECK(d.check != nullptr); CHECK(d.exec != nullptr); }
            kinds.insert(d.kind);
            /* l'exemple de l'aide est écrit correctement : aucune ligne fautive ni inconnue */
            if (d.kind != Kind::Bad) {
                ParsedProgram p = parseProgram(d.example);
                bool clean = true, used = false;
                for (const Stmt* s : p.program.ordered) {
                    if (s->kind == Kind::Bad || s->kind == Kind::Unknown) clean = false;
                    if (s->cmd == &d) used = true;
                }
                if (!clean) std::printf("ÉCHEC exemple de « %s » mal écrit : %s\n", d.id, d.example);
                CHECK(clean);
                if (std::string(d.id) != "then") {   // « then » de l'exemple est sur la ligne de l'action
                    if (!used) std::printf("ÉCHEC l'exemple de « %s » n'utilise pas cette commande\n", d.id);
                    CHECK(used);
                }
            }
        }
        CHECK(ids.size() == T.size());
        /* chaque sorte d'instruction est décrite dans la table (sauf « inconnue ») */
        const Kind all[] = { Kind::Always, Kind::Repeat, Kind::While, Kind::If, Kind::ElseIf, Kind::Else, Kind::Then,
            Kind::CreateCommand, Kind::Check, Kind::Ask, Kind::Start, Kind::Stop, Kind::Put, Kind::Sup, Kind::Send,
            Kind::Receive, Kind::ReceiveOnly, Kind::Respond, Kind::Reply, Kind::Wait, Kind::Unwait, Kind::Break,
            Kind::Continue, Kind::Pause, Kind::Resume, Kind::Return, Kind::Assign, Kind::Call, Kind::Power,
            Kind::Approb, Kind::Confirm, Kind::Log, Kind::Show, Kind::ShowLog, Kind::ClearLog, Kind::ClearScreen,
            Kind::Effect, Kind::Bad };
        for (Kind k : all) CHECK(kinds.count(k) == 1);
        CHECK(findCommand("start-state") != nullptr);
        CHECK(findCommand("start-state")->kind == Kind::Effect);
        CHECK(findCommand("n'existe pas") == nullptr);

        const std::string json = commandsJson();
        CHECK(json.rfind("{\"commands\":[", 0) == 0);
        for (const auto& d : T) CHECK(json.find(std::string("\"id\":\"") + d.id + "\"") != std::string::npos);
        CHECK(json.find("\"sensors\":[") != std::string::npos);
        CHECK(json.find("\"keywords\":[") != std::string::npos);
        CHECK(json.find("Allume (on) ou éteint (off)") != std::string::npos);
    }

    /* ══ 2. Lecture d'une ligne par la table (l'ordre compte) ══ */
    {
        CHECK(classifyLine("stop repeat", 1)->kind == Kind::Break);
        CHECK(classifyLine("stop engine", 1)->kind == Kind::Stop);
        auto t = classifyLine("then stop engine 2", 1);
        CHECK(t->kind == Kind::Stop && t->thenWord && t->machine == "engine 2");
        CHECK(classifyLine("put power(engine) to (3)", 1)->cmd == findCommand("put"));
        CHECK(classifyLine("put engine to (3)", 1)->cmd == findCommand("put-target"));
        auto s = classifyLine("engine 2 = start (on)", 1);
        CHECK(s->kind == Kind::Effect && s->cmd == findCommand("start-state") && s->machine == "engine 2" && s->exprSrc == "on");
        CHECK(classifyLine("engine = on", 1)->kind == Kind::Assign);
        auto u = classifyLine("unwait", 1);
        CHECK(u->kind == Kind::Unwait && u->index == 0);
        auto u2 = classifyLine("unwait \"2\"", 1);
        CHECK(u2->kind == Kind::Unwait && u2->index == 2);
        auto b = classifyLine("start 2", 3);
        CHECK(b->kind == Kind::Bad && b->badMessage == "Syntaxe : start <machine> | stop <machine>" && b->line == 3);
        auto w = classifyLine("wait(temp=650", 1);
        CHECK(w->kind == Kind::Bad && w->badMessage == "wait : parenthèse fermante manquante");
        CHECK(classifyLine("bonjour", 1)->kind == Kind::Unknown);
        /* nombre trop grand : pas de plantage (avant : std::stoi levait une exception) */
        auto r = classifyLine("repeat (99999999999999)", 1);
        CHECK(r->kind == Kind::Repeat && r->n == INT_MAX);
        CHECK(safeInt("12") == 12 && safeInt("99999999999999999999") == INT_MAX && safeInt("") == 0);
    }

    /* ══ 3. Mots d'un calcul (même découpage que l'ancien éditeur) ══ */
    {
        auto a = tokenizeExpr("x = 3 @ 4");
        CHECK(a.bad.size() == 1 && a.bad[0] == "@");
        auto b = tokenizeExpr("2 @@ $ 3");
        CHECK(b.bad.size() == 1 && b.bad[0] == "@@ $");
        auto c = tokenizeExpr("1.2.3");
        CHECK(c.tokens.size() == 2 && c.tokens[0].value == "1.2" && c.tokens[1].value == "3" && c.bad.size() == 1 && c.bad[0] == ".");
        auto d = tokenizeExpr("\"abc");
        CHECK(d.bad.size() == 1 && d.bad[0] == "\"" && d.tokens.size() == 1 && d.tokens[0].value == "abc");
        auto e = tokenizeExpr("temp' => 3 =< 4");
        CHECK(e.tokens.size() == 5 && e.tokens[0].isPrime && e.tokens[1].value == "=>" && e.tokens[3].value == "=<");
    }

    /* ══ 4. Vérification : messages (mêmes textes que l'ancien éditeur web) ══ */
    EXPECT_DIAG("", none, {}, { "1: Programme vide — rien à tester" });
    EXPECT_DIAG("always repeat\n\task temp\n", none, { "2: Tabulation détectée — continuez avec 4 espaces" }, {});
    EXPECT_DIAG("always repeat\n  ask temp\n", none, { "2: Indentation par multiples de 4 espaces attendue" }, {});
    EXPECT_DIAG("show \"abc\n", none, { "1: Chaîne non terminée (guillemet ouvrant sans fermeture)", "1: Caractère invalide « \" » dans l'expression" },
                { "1: Variable « abc » utilisée avant d'être définie" });
    EXPECT_DIAG("then stop engine\n", none, { "1: « then … » sans if / else if / else correspondant" }, {});
    EXPECT_DIAG("ask temp\nif temp > 3\nthen stop engine\nthen start engine\n", none, { "4: « then » en double — une seule branche then par condition" }, {});
    EXPECT_DIAG("ask temp\nwhile temp > 3\nthen stop engine\n", none,
                { "3: « then … » après while — la page ne définit pas cette construction", "3: Bloc attendu après « while temp … » — indenter de 4 espaces" }, {});
    EXPECT_DIAG("always foo\n    ask temp\n", none, { "1: Syntaxe : always repeat [frequency(n)]" }, {});
    EXPECT_DIAG("repeat 10\n    ask temp\n", none, { "1: Syntaxe : repeat (10)" }, {});
    EXPECT_DIAG("repeat (0)\n    ask temp\n", none, { "1: repeat (n) exige n ≥ 1" }, {});
    EXPECT_DIAG("repeat (2000)\n    ask temp\n", none, { "1: repeat borné à 1000 itérations" }, {});
    EXPECT_DIAG("while\n    ask temp\n", none, { "1: Syntaxe : while <condition>  ou  while \"c\" pressed" }, {});
    EXPECT_DIAG("else if temp > 3\n    stop engine\n", none, { "1: else if sans if correspondant" },
                { "1: Sonde « temp » lue sans « ask » préalable (valeur nominale en simulation)" });
    EXPECT_DIAG("if dif\n    stop engine\n", none, { "1: if « dif » sans « check » immédiatement avant" }, {});
    EXPECT_DIAG("a = 1\nb = 2\ncheck a/b\nif dif\nthen show a\n", none, {}, {});
    EXPECT_DIAG("else\n    stop engine\n", none, { "1: else sans if correspondant" }, {});
    EXPECT_DIAG("ask temp\nif temp > 3\n    stop engine\nelse\n    start engine\nelse\n    stop cooler\n", none, { "6: else déjà présent pour ce if" }, {});
    EXPECT_DIAG("check temp\n", none, { "1: check exige deux valeurs séparées par « / »" }, {});
    EXPECT_DIAG("check /temp\n", none, { "1: check exige deux valeurs non vides séparées par « / »" }, {});
    EXPECT_DIAG("ask truc\n", none, { std::string("1: Composant « truc » inconnu — composants lisibles : ") + SONDES_TXT }, {});
    EXPECT_DIAG("ask temp-2\n", none, { "1: Syntaxe : ask <composant>" }, {});
    EXPECT_DIAG("start truc\n", none, { std::string("1: Machine « truc » inconnue — connues : ") + MACHINES_TXT }, {});
    EXPECT_DIAG("start 2\nstop\n", none, { "1: Syntaxe : start <machine> | stop <machine>", "2: Syntaxe : start <machine> | stop <machine>" }, {});
    EXPECT_DIAG("put engine\n", none, { "1: Syntaxe : put <prop>(<cible>) to (<valeur>)" }, {});
    EXPECT_DIAG("x% power (x')\n", none, { "1: Syntaxe : x% power <appareil> (<sortie′>) — ex. x% power engine(x′)" }, {});
    EXPECT_DIAG("sup\n", none, { "1: Syntaxe : sup <variable>" }, {});
    EXPECT_DIAG("a = 1\nsup b\n", none, {}, { "2: sup « b » : variable jamais affectée dans ce code" });
    EXPECT_DIAG("send\n", none, { "1: send exige un texte ou une valeur" }, {});
    EXPECT_DIAG("message(x)\n", none, { "1: message(x) : syntaxe invalide" }, {});
    EXPECT_DIAG("receive foo\n", none, { "1: Syntaxe : receive [only wtd (message, alert) [from (ip)]]" }, {});
    EXPECT_DIAG("receive only wtd (truc, alert)\n", none, {}, { "1: Type de message « truc » inconnu — attendus : message, alert, approb" });
    EXPECT_DIAG("wait(temp=650)x\n", none, { "1: Suffix inattendu après wait : « x » (seuls + et - sont admis)" }, {});
    EXPECT_DIAG("wait(=)\n", none, { "1: wait(…) avec un comparateur nu : écrivez la comparaison complète (wait(temp=650))" }, {});
    EXPECT_DIAG("ask temp\nwait(temp > 5)+\n", none, {}, { "2: Suffix « + » sans égalité — comparateur inchangé" });
    EXPECT_DIAG("break\nstop repeat\ncontinue\npause\nresume\n", none,
                { "1: break en dehors d’une boucle", "2: break en dehors d’une boucle", "3: continue en dehors d’une boucle",
                  "4: pause en dehors d’une boucle", "5: resume en dehors d’une boucle" }, {});
    EXPECT_DIAG("return 5\n", none, { "1: return en dehors d’une commande personnalisée" }, {});
    EXPECT_DIAG("create foo\n", none, { "1: Syntaxe : create command nom (paramètres)" }, {});
    EXPECT_DIAG("create command a (x, x)\n    show x\ncreate command a (y)\n    show y\n", none,
                { "1: Paramètre « x » déclaré deux fois dans « a »", "3: Commande personnalisée « a » déjà définie" },
                /* comme hel.js : la 2e définition remplace la 1re, donc x n'est plus un paramètre (x = la sonde du joystick) */
                { "2: Sonde « x » lue sans « ask » préalable (valeur nominale en simulation)" });
    EXPECT_DIAG("foo (1)\n", none, { "1: Commande personnalisée « foo » inconnue (create command attendu)" }, {});
    EXPECT_DIAG("create command a (x, y)\n    show x\na (1)\na (1, 2, 3)\n", none,
                { "3: Commande « a » : 1 paramètre(s) obligatoire(s) manquant(s)", "4: Commande « a » : 1 paramètre(s) en trop (aucun défaut)" }, {});
    EXPECT_DIAG("approb\n", none, { "1: Syntaxe : approb <action> [to <ip>]" }, {});
    EXPECT_DIAG("confirm 5\n", none, { "1: Syntaxe : confirm [(150)]" }, {});
    EXPECT_DIAG("log\n", none, { "1: Syntaxe : log \"texte\" | log <variable>" }, {});
    EXPECT_DIAG("bonjour tout le monde\n", none, { "1: Syntax unknown and undefined." }, {});
    EXPECT_DIAG("always repeat\nask temp\n", none, { "2: Bloc attendu après « always repeat … » — indenter de 4 espaces" }, {});
    EXPECT_DIAG("x = 3 @ 4\n", none, { "1: Caractère invalide « @ » dans l'expression" }, {});
    EXPECT_DIAG("x = (3 + 4\ny = 3 + 4)\n", none, { "1: Parenthèse « ( » non fermée", "2: Parenthèse « ) » en trop" }, {});
    EXPECT_DIAG("show y2\n", none, {}, { "1: Variable « y2 » utilisée avant d'être définie" });
    EXPECT_DIAG("show temp\n", none, {}, { "1: Sonde « temp » lue sans « ask » préalable (valeur nominale en simulation)" });
    /* on / off / true / false sont des valeurs écrites en dur, pas des variables (écart voulu avec hel.js) */
    EXPECT_DIAG("if not engine = on\nthen start engine\n", none, {}, {});
    {   /* appareils de l'hôte (noms de l'atelier) et appareils installés */
        AnalyzeContext host;
        host.devices = { "engine 2", "roue arrière gauche", "*" };
        EXPECT_DIAG("start engine 2\nstop roue arrière gauche\nx% power engine 2 (x')\n", host, {}, {});
        EXPECT_DIAG("start engine 3\n", host, { std::string("1: Machine « engine 3 » inconnue — connues : ") + MACHINES_TXT + ", engine 2, roue arrière gauche" }, {});
        EXPECT_DIAG("start engine 2\n", none, { std::string("1: Machine « engine 2 » inconnue — connues : ") + MACHINES_TXT }, {});
        AnalyzeContext pc;
        pc.hasInstalled = true; pc.installed = { "engine" }; pc.computerName = "PROPULSION-1";
        EXPECT_DIAG("start engine\nstart cooler\n", pc, {}, { "2: « cooler » n'est pas installé sur PROPULSION-1 (commande inerte en simulation)" });
    }

    /* ══ 5. Les trois corrections demandées ══ */
    /* engine = start (state) : exemple Notion § 4 */
    const char* NOTION4 = "create command start_engine (state, power)\n    engine = start (state)\n    put power(engine) to (power)\nstart_engine (on, 3000)\n";
    EXPECT_DIAG(NOTION4, none, {}, {});
    {
        SimResult r = runRaw(NOTION4);
        CHECK(r.ok);
        CHECK(hasLine(r, "ENGINE → START"));
        CHECK(hasLine(r, "PUT engine ← 3000"));
        CHECK(!hasLine(r, "Fonction start inconnue"));
        CHECK(r.state.machines["engine"] == "on");
        bool evt = false;
        for (const auto& e : r.state.events)
            if (e.type == "machine" && e.data.count("action") && e.data.at("action") == "start" && e.data.at("machine") == "engine") evt = true;
        CHECK(evt);
    }
    {
        SimResult r = runRaw("start engine\nengine = start (off)\n");
        CHECK(r.ok && hasLine(r, "ENGINE → STOP") && r.state.machines["engine"] == "off");
    }
    {   /* état ni on ni off : erreur dans la commande, le programme principal continue (Notion § 4) */
        SimResult r = runRaw("create command go (state)\n    engine = start (state)\ngo (\"peut-être\")\nshow \"suite\"\n");
        CHECK(hasLine(r, "Error at line 2: start (état) attend on ou off, reçu « peut-être »"));
        CHECK(hasLine(r, "[sortie] suite"));
        CHECK(r.state.machines["engine"] == "off");
    }
    EXPECT_DIAG("engine = start (3)\n", none, { "1: start (état) attend on ou off, pas « 3 »" }, {});
    EXPECT_DIAG("engine = start ()\n", none, { "1: Syntaxe : <appareil> = start (<état>) — l'état est on ou off" }, {});
    EXPECT_DIAG("truc = start (on)\n", none, { std::string("1: Machine « truc » inconnue — connues : ") + MACHINES_TXT }, {});

    /* ask start : Gwenaël ne l'a pas défini → erreur claire */
    EXPECT_DIAG("ask start\n", none,
                { std::string("1: « ask start » n'est pas défini : « start » est un mot du langage, pas un composant à lire — composants lisibles : ") + SONDES_TXT }, {});
    {   /* même sans vérification, aucune valeur inventée */
        SimResult r = runRaw("ask start\nshow \"jamais\"\n");
        CHECK(!r.ok);
        CHECK(hasLine(r, "Error at line 1: Composant « start » inconnu"));
        CHECK(!hasLine(r, "[sortie] jamais"));
    }

    /* unwait seul : annule l'attente en cours */
    EXPECT_DIAG("wait(temp=650)\nif time =< (152)\nthen unwait\n", none, {},
                { "1: Sonde « temp » lue sans « ask » préalable (valeur nominale en simulation)" });
    {
        SimResult r = runRaw("ask temp\nwait(temp=99999)\nif time => 5\nthen unwait\nshow \"après\"\n");
        CHECK(r.ok);
        CHECK(hasLine(r, "[attente] unwait — attente en cours annulée"));
        CHECK(!hasLine(r, "wait non résolue"));
        CHECK(!hasLine(r, "Command useless"));
        CHECK(hasLine(r, "[sortie] après"));
        long long waited = -1;
        for (const auto& e : r.state.events) if (e.type == "wait") waited = e.ticks;
        CHECK(waited == 5);
    }
    {
        SimResult r = runRaw("unwait\nshow 1\n");
        CHECK(r.ok && hasLine(r, "[attente] unwait — aucune attente en cours (aucun effet)"));
    }
    {   /* unwait "1" garde son sens : le 1er wait de la boucle */
        SimResult r = runRaw("ask temp\nwait(temp=99999)\nif time => 3\nthen unwait \"1\"\n");
        CHECK(r.ok && hasLine(r, "[attente] unwait \"1\" — attente annulée"));
    }
    EXPECT_DIAG("unwait 2\n", none, { "1: Syntaxe : unwait  ou  unwait \"2\"" }, {});

    /* ══ 6. Plus aucune ligne invalide sautée en silence ══ */
    {
        SimResult r = runRaw("show 1\nstart 2\nshow 2\n");
        CHECK(!r.ok);
        CHECK(hasLine(r, "[sortie] 1"));
        CHECK(hasLine(r, "Error at line 2: Syntaxe : start <machine> | stop <machine>"));
        CHECK(!hasLine(r, "[sortie] 2"));
    }
    {   /* chaque forme fautive arrête à sa ligne */
        const char* bads[] = { "always foo", "repeat 10", "while", "check temp", "ask temp-2", "put engine", "x% power (x')",
                               "sup", "send", "receive foo", "wait(temp=650", "unwait 2", "approb", "confirm 5", "log", "create foo" };
        for (const char* b : bads) {
            SimResult r = runRaw(std::string("show 0\n") + b + "\nshow 9\n");
            const bool ok = !r.ok && hasLine(r, "Error at line 2: ") && !hasLine(r, "[sortie] 9");
            if (!ok) std::printf("ÉCHEC ligne fautive sautée : « %s »\n", b);
            CHECK(ok);
        }
    }

    /* ══ 7. ABI C ══ */
    {
        const char* j = hel_engine_run_ex("show 1\nstart truc\nshow 2\n", 42, "", "");
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s.find("\"ok\":false") != std::string::npos);
        CHECK(s.find("Error at line 2: Machine « truc » inconnue") != std::string::npos);
        CHECK(s.find("[sortie]") == std::string::npos);   // rien n'a tourné
        CHECK(s.find("\"errors\":[{\"line\":2,") != std::string::npos);
        CHECK(s.find("rien n'a été exécuté") != std::string::npos);
    }
    {
        const char* j = hel_engine_run_ex("show 1\n", 42, "", "");
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s.find("\"ok\":true") != std::string::npos);
        CHECK(s.find("\"errors\":[],\"warnings\":[]") != std::string::npos);
    }
    {   /* run_ex2 : les appareils de la table des nominales sont connus de la vérification */
        const char* j = hel_engine_run_ex2("start engine 2\nx% power engine 2 (x')\nshow x'\n", 42, "", "", 500, 0, 2000, "engine 2=4000");
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s.find("\"ok\":true") != std::string::npos);
        CHECK(s.find("ENGINE 2 → POWER 2000") != std::string::npos);
    }
    {
        const char* j = hel_engine_check("start engine 2\nask start\n", "engine 2;thruster left=1500");
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s.rfind("{\"ok\":false,\"errors\":[{\"line\":2,\"message\":\"« ask start » n'est pas défini", 0) == 0);
        CHECK(s.find("\"warnings\":[]") != std::string::npos);
    }
    {
        const char* j = hel_engine_check("", nullptr);
        CHECK(std::string(j) == "{\"ok\":true,\"errors\":[],\"warnings\":[{\"line\":1,\"message\":\"Programme vide — rien à tester\"}]}");
        hel_engine_free(j);
    }
    {
        const char* j = hel_engine_commands();
        const std::string s = j;
        hel_engine_free(j);
        CHECK(s == commandsJson());
        CHECK(std::string(hel_engine_version()) == "hel-engine 0.16.0-cpp");
    }

    std::printf("\n%d vérifications (vérification en C++ et table des commandes), %d échec(s)\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}
