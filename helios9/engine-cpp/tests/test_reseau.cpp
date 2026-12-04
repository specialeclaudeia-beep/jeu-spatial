/* test_reseau.cpp — étape D de HELIOS-9 (29/11/2026).
   - LA TABLE DES APPAREILS donnée par le jeu : en vrai, un appareil hors table est une erreur ;
     la liste de démonstration d'Arena (engine, cooler…) ne sert plus qu'au TEST sans table ;
   - LE RÉSEAU entre ordinateurs : send / alert / respond / reply / approb remis après le tick,
     lus au tick suivant ; jamais à soi-même ; TEST à part ; destinataire injoignable = erreur
     chez l'expéditeur, qui continue ;
   - confirm : une vraie réponse de l'ordinateur visé, rien n'est confirmé tout seul ;
   - un bloc sous confirm est refusé (avant, il était sauté en silence) ;
   - UPLOAD : machines, versions, local / partagé, hors ligne, programme faux refusé ;
   - l'ABI C de l'étape D. */
#include "../src/executor.hpp"
#include "../src/interpreter.hpp"
#include "../src/orchestrator.hpp"
#include "../src/analyzer.hpp"
#include "../src/parser.hpp"
#include "../godot/hel_engine.h"
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

using namespace hel;

static int g_checks = 0, g_failures = 0;
#define CHECK(cond) do { ++g_checks; if (!(cond)) { ++g_failures; \
    std::printf("ÉCHEC %s:%d — %s\n", __FILE__, __LINE__, #cond); } } while (0)

static bool outputHas(const Output& o, const std::string& needle) {
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) return true;
    return false;
}
static int outputCount(const Output& o, const std::string& needle) {
    int n = 0;
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) ++n;
    return n;
}
static std::vector<long long> outputTicks(const Output& o, const std::string& needle) {
    std::vector<long long> out;
    for (const auto& l : o.lines) if (l.text.find(needle) != std::string::npos) out.push_back(l.tick);
    return out;
}
static bool eventHas(const Output& o, const std::string& type, const std::string& key, const std::string& value) {
    for (const auto& e : o.events) {
        if (e.type != type) continue;
        auto it = e.data.find(key);
        if (it != e.data.end() && it->second == value) return true;
    }
    return false;
}
static bool hasError(const Analysis& a, const std::string& needle) {
    for (const auto& e : a.errors) if (e.msg.find(needle) != std::string::npos) return true;
    return false;
}
static Analysis checkExact(const std::string& src, std::vector<std::string> devices, const std::string& computer = "") {
    AnalyzeContext c;
    c.devices = std::move(devices);
    c.exactDevices = true;
    c.computerName = computer;
    return analyzeSource(src, c);
}
static Analysis checkDemo(const std::string& src, std::vector<std::string> devices = {}) {
    AnalyzeContext c;
    c.devices = std::move(devices);
    return analyzeSource(src, c);
}
/* Un ordinateur en mode réel avec son adresse et sa table d'appareils. */
static ComputerSpec real(const std::string& name, const std::string& ip, std::vector<std::string> devices = {}) {
    ComputerSpec s;
    s.name = name;
    s.localIp = ip;
    s.devices = std::move(devices);
    return s;
}
static ComputerSpec testSpec(const std::string& name, const std::string& ip) {
    ComputerSpec s = real(name, ip);
    s.testMode = true;
    s.testTicks = 0;   // sans limite (les tests avancent eux-mêmes)
    return s;
}
static void ticks(Orchestrator& o, int n) { for (int i = 0; i < n; ++i) o.tick(); }
static bool contains(const std::string& hay, const std::string& needle) { return hay.find(needle) != std::string::npos; }

int main() {
    /* ═══════════ 1. La table des appareils ═══════════ */
    /* ── 1a. en mode « table du jeu », seuls ses appareils existent ── */
    {
        const std::vector<std::string> table = { "moteur central", "haut gauche" };
        CHECK(checkExact("start moteur central\nstop haut gauche\n", table).ok());
        CHECK(checkExact("ask x\nx% power moteur central (x')\n", table).ok());
        CHECK(checkExact("moteur central = start (on)\n", table).ok());
        CHECK(checkExact("put power(moteur central) to (3000)\n", table).ok());
        CHECK(checkExact("put haut gauche to (5)\n", table).ok());
        /* la liste de démonstration d'Arena n'existe pas dans le jeu */
        const Analysis a = checkExact("start engine\n", table, "bord");
        CHECK(!a.ok());
        CHECK(hasError(a, "Appareil « engine » inconnu sur bord — appareils donnés par le jeu : moteur central, haut gauche"));
        CHECK(hasError(checkExact("ask x\nx% power engine 2 (x')\n", table), "Appareil « engine 2 » inconnu"));
        CHECK(hasError(checkExact("y% power truc (y')\n", table), "Appareil « truc » inconnu"));
        CHECK(hasError(checkExact("engine = start (on)\n", table), "Appareil « engine » inconnu"));
        CHECK(hasError(checkExact("put power(engine) to (3000)\n", table), "Appareil « engine » inconnu"));
        CHECK(hasError(checkExact("put cooler to (3)\n", table), "Appareil « cooler » inconnu"));
        CHECK(hasError(checkExact("stop haut droite\n", table), "Appareil « haut droite » inconnu"));
        /* casse et espaces : le nom doit correspondre exactement (Notion § 13) */
        CHECK(hasError(checkExact("start Moteur central\n", table), "Appareil « Moteur central » inconnu"));
        /* aucun appareil donné */
        CHECK(hasError(checkExact("start engine\n", {}), "le jeu ne donne aucun appareil à cet ordinateur"));
        CHECK(hasError(checkExact("ask x\nx% power engine (x')\n", {}), "le jeu ne donne aucun appareil"));
        /* un programme sans appareil passe toujours */
        CHECK(checkExact("seuil = 650\nshow seuil\n", {}).ok());
    }
    /* ── 1b. sans table (TEST de démonstration) : rien ne change par rapport à l'étape C ── */
    {
        CHECK(checkDemo("start engine\nstop cooler\n").ok());
        CHECK(checkDemo("ask x\nx% power thruster left (x')\n").ok());   // TEST : 2000 par défaut
        CHECK(hasError(checkDemo("start engine 3\n", { "engine 2" }), "Machine « engine 3 » inconnue — connues : engine"));
        CHECK(checkDemo("put power(engine) to (3000)\nput truc to (3)\n").ok());
    }
    /* ── 1c. mode réel dans le chef d'orchestre : la table est TOUJOURS exacte ── */
    {
        Orchestrator o;
        const int a = o.create("start engine\n", real("bord", "166.016.001", { "engine 2" }));
        CHECK(!o.analysis(a)->ok());
        CHECK(!o.start(a) && o.status(a) == ComputerStatus::Refused);
        CHECK(outputHas(o.takeOutput(a), "Appareil « engine » inconnu sur bord"));
        ComputerSpec spec = real("bord", "166.016.001");
        spec.nominalPower["engine 2"] = 4000;   // un nom de nominale est un appareil de la table
        const int b = o.create("start engine 2\nengine 2 = start (off)\n", spec);
        CHECK(o.analysis(b)->ok());
        /* TEST avec la table du jeu (l'éditeur, étape F) : exacte aussi */
        ComputerSpec t = testSpec("bord", "166.016.001");
        t.devices = { "engine 2" };
        t.exactDevices = true;
        CHECK(!o.analysis(o.create("start cooler\n", t))->ok());
        /* TEST sans table : la liste de démonstration reste */
        CHECK(o.analysis(o.create("start cooler\n", testSpec("demo", "")))->ok());
    }
    /* ── 1d. état des appareils pour le jeu (devicesJson) ── */
    {
        Orchestrator o;
        ComputerSpec spec = real("bord", "166.016.001", { "alarm" });
        spec.nominalPower["engine 2"] = 4000;
        const int id = o.create("start engine 2\nask x\nx% power engine 2 (x')\n", spec);
        CHECK(o.start(id));
        Inputs in; in.joystickX = -250; o.updateInputs(id, in);
        o.tick();
        const std::string j = o.devicesJson(id);
        CHECK(contains(j, "\"exact\":true"));
        CHECK(contains(j, "{\"name\":\"alarm\",\"state\":\"off\",\"power\":null,\"nominal\":null}"));
        CHECK(contains(j, "{\"name\":\"engine 2\",\"state\":\"on\",\"power\":1000,\"nominal\":4000}"));
        CHECK(!contains(j, "\"cooler\""));   // pas d'appareil inventé
        CHECK(contains(o.devicesJson(999), "\"exists\":false"));
    }
    /* ── 1e. l'affectation « engine = on » allume l'appareil de la table (exemple approb, Notion § 12) ── */
    {
        Orchestrator o;
        const int id = o.create("engine = on\nif engine = on\nthen show \"allumé\"\n", real("bord", "1", { "engine" }));
        CHECK(o.start(id));
        o.tick();
        CHECK(outputHas(o.takeOutput(id), "allumé"));
        CHECK(contains(o.devicesJson(id), "{\"name\":\"engine\",\"state\":\"on\""));
    }
    /* ── 1f. TEST : la sonde simulée et la nominale par défaut sont annoncées à l'écran ── */
    {
        ParsedProgram p = parseProgram("ask temp\nask x\nx% power engine (x')\nx% power engine (x')\n");
        SimContext c; c.maxTicks = 5; c.joystickX = 500;
        const SimResult r = Simulate(p.program, c);
        int simulee = 0, joystickPlain = 0, defaults = 0;
        for (const auto& l : r.state.lines) {
            if (contains(l.second, "[sonde] temp") && contains(l.second, "(simulée)")) ++simulee;
            if (l.second == "[sonde] x ← 500") ++joystickPlain;   // le joystick vient de l'hôte, même en TEST
            if (contains(l.second, "[TEST] « engine » : puissance nominale du jeu absente, 2000 prise par défaut")) ++defaults;
        }
        CHECK(simulee == 1);
        CHECK(joystickPlain == 1);
        CHECK(defaults == 1);   // une seule fois par appareil
        /* nominale donnée : pas d'annonce */
        SimContext c2 = c; c2.nominalPower["engine"] = 3000;
        const SimResult r2 = Simulate(p.program, c2);
        bool any = false;
        for (const auto& l : r2.state.lines) if (contains(l.second, "prise par défaut")) any = true;
        CHECK(!any);
    }
    /* ── 1g. mode réel : la sonde donnée par le jeu n'est PAS marquée simulée ── */
    {
        Orchestrator o;
        const int id = o.create("ask temp\n", real("bord", "1"));
        CHECK(o.start(id));
        Inputs in; in.sensors["temp"] = 640; o.updateInputs(id, in);
        o.tick();
        const Output out = o.takeOutput(id);
        CHECK(outputHas(out, "[sonde] temp ← 640"));
        CHECK(!outputHas(out, "simulée"));
    }

    /* ═══════════ 2. Le réseau ═══════════ */
    /* ── 2a. send … to <ip> : remis à cet ordinateur, lu au tick suivant ── */
    {
        Orchestrator o;
        const int a = o.create("send \"RAS\" to 166.016.002\n", real("A", "166.016.001"));
        const int b = o.create("always repeat\n    receive\n    if message from 166.016.001\n    then show \"reçu\"\n", real("B", "166.016.002"));
        const int c = o.create("always repeat\n    receive\n", real("C", "166.016.003"));
        CHECK(o.start(a) && o.start(b) && o.start(c));
        o.tick();                                     // tick 0 : A envoie
        Output ob = o.takeOutput(b);
        CHECK(!outputHas(ob, "← message de 166.016.001"));   // pas encore : lu au tick suivant
        o.tick();                                     // tick 1 : B le lit
        ob = o.takeOutput(b);
        CHECK(outputHas(ob, "[réseau] ← message de 166.016.001 : « RAS »"));
        CHECK(outputTicks(ob, "← message de 166.016.001") == std::vector<long long>({ 1 }));
        CHECK(!outputHas(o.takeOutput(c), "RAS"));   // C n'était pas visé
        CHECK(o.state(b)->lastReceived.has_value() && o.state(b)->lastReceived->from == "166.016.001");
    }
    /* ── 2b. diffusion (sans « to ») : tout le réseau sauf l'expéditeur ; respond pareil ── */
    {
        Orchestrator o;
        const int a = o.create("send \"BALISE\"\nrespond \"ICI\"\n", real("A", "166.016.001"));
        const int b = o.create("wait (1)\nreceive\nwait (1)\nreceive\n", real("B", "166.016.002"));
        const int c = o.create("wait (1)\nreceive\n", real("C", "166.016.003"));
        CHECK(o.start(a) && o.start(b) && o.start(c));
        ticks(o, 4);
        const Output ob = o.takeOutput(b), oc = o.takeOutput(c), oa = o.takeOutput(a);
        CHECK(outputHas(ob, "« ICI »") && outputHas(ob, "(+1 omis)"));   // deux messages reçus d'un coup
        CHECK(outputHas(oc, "« ICI »"));
        CHECK(!outputHas(oa, "← message"));                               // jamais à soi-même
        CHECK(!outputHas(oa, "injoignable"));                             // une diffusion n'est jamais une erreur
    }
    /* ── 2c. reply répond à l'expéditeur ; alert garde son type ── */
    {
        Orchestrator o;
        const int a = o.create("alert \"FEU\" to 166.016.002\nwait (3)\nreceive\nshow \"fin\"\n", real("A", "166.016.001"));
        const int b = o.create("wait (1)\nreceive only wtd (alert)\nreply \"VU\"\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 5);
        const Output ob = o.takeOutput(b), oa = o.takeOutput(a);
        CHECK(outputHas(ob, "[réseau] ← alert de 166.016.001 : « FEU »"));
        CHECK(outputHas(ob, "166.016.002 → 166.016.001 : « VU » (message)"));
        CHECK(outputHas(oa, "[réseau] ← message de 166.016.002 : « VU »"));
        CHECK(outputHas(oa, "fin"));
    }
    /* ── 2d. wait (alert from <ip>) s'arrête quand l'alerte arrive pour de vrai (Notion § 6) ── */
    {
        Orchestrator o;
        const int a = o.create("wait (60)\nalert \"STOP\" to 166.016.002\n", real("A", "166.016.001"));
        const int b = o.create("wait (alert from 166.016.001)\nshow \"alerte vue\"\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 70);
        const Output ob = o.takeOutput(b);
        CHECK(outputTicks(ob, "alerte vue") == std::vector<long long>({ 61 }));   // envoyée au tick 60, vue au tick 61
    }
    /* ── 2e. if alert from … interrompt un wait (Notion § 6) ── */
    {
        Orchestrator o;
        const int a = o.create("wait (10)\nalert to 166.016.002\n", real("A", "166.016.001"));
        Inputs in; in.sensors["temp"] = 20;
        const int b = o.create("wait (temp = 650)\nif alert from 166.016.001\nthen unwait\nshow \"interrompu\"\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        o.updateInputs(b, in);
        ticks(o, 15);
        CHECK(outputTicks(o.takeOutput(b), "interrompu") == std::vector<long long>({ 11 }));
    }
    /* ── 2f. destinataire absent : erreur chez l'expéditeur (Notion § 12), le programme continue ── */
    {
        Orchestrator o;
        const int a = o.create("send \"RAS\" to 166.016.099\nshow \"suite\"\nwait (2)\nshow \"toujours là\"\n", real("A", "166.016.001"));
        CHECK(o.start(a));
        ticks(o, 4);
        const Output oa = o.takeOutput(a);
        CHECK(outputHas(oa, "Error at line 1: Ordinateur 166.016.099 injoignable (aucun ordinateur à cette adresse) — message « RAS » non remis"));
        CHECK(outputHas(oa, "toujours là"));
        CHECK(o.status(a) == ComputerStatus::Finished);   // pas « en erreur »
        CHECK(eventHas(oa, "undelivered", "to", "166.016.099"));
        bool logged = false;
        for (const auto& l : o.state(a)->log) if (contains(l.text, "injoignable")) logged = true;
        CHECK(logged);   // les erreurs vont aussi dans le journal (Notion § 12)
    }
    /* ── 2g. hors ligne, ou programme qui ne tourne pas : injoignable aussi ── */
    {
        Orchestrator o;
        const int a = o.create("always repeat frequency (10)\n    send \"P\" to 166.016.002\n", real("A", "166.016.001"));
        const int b = o.create("always repeat\n    receive\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        CHECK(o.setOnline(b, false) && !o.online(b));
        ticks(o, 1);
        CHECK(outputHas(o.takeOutput(a), "injoignable (hors ligne)"));
        CHECK(!outputHas(o.takeOutput(b), "« P »"));
        o.setOnline(b, true);
        ticks(o, 11);
        CHECK(!outputHas(o.takeOutput(a), "injoignable"));
        CHECK(outputHas(o.takeOutput(b), "« P »"));
        o.stop(b);
        ticks(o, 10);
        CHECK(outputHas(o.takeOutput(a), "injoignable (son programme ne tourne pas)"));
        /* en pause : la machine est là, les messages l'attendent dans la boîte */
        CHECK(o.start(b));
        o.pause(b);
        ticks(o, 10);
        CHECK(!outputHas(o.takeOutput(a), "injoignable"));
        CHECK(!o.state(b)->inbox.empty());
    }
    /* ── 2h. « to computer » : la page ne dit pas quelle adresse c'est → non remis, sans inventer ── */
    {
        Orchestrator o;
        const int a = o.create("send \"T\" to computer\nshow \"suite\"\n", real("A", "166.016.001"));
        const int b = o.create("always repeat\n    receive\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 3);
        const Output oa = o.takeOutput(a);
        CHECK(outputHas(oa, "« to computer » n'est pas une adresse définie — message « T » non remis"));
        CHECK(outputHas(oa, "suite") && o.status(a) == ComputerStatus::Finished);
        CHECK(!outputHas(o.takeOutput(b), "« T »"));
    }
    /* ── 2i. TEST et vrai réseau ne se mélangent jamais ── */
    {
        Orchestrator o;
        const int realA = o.create("send \"VRAI\"\n", real("A", "166.016.001"));
        const int testB = o.create("wait (1)\nreceive\nsend \"ESSAI\" to 166.016.001\n", testSpec("B", "166.016.002"));
        const int realC = o.create("wait (1)\nreceive\n", real("C", "166.016.003"));
        CHECK(o.start(realA) && o.start(testB) && o.start(realC));
        ticks(o, 4);
        const Output ob = o.takeOutput(testB), oc = o.takeOutput(realC);
        CHECK(!outputHas(ob, "« VRAI »"));
        CHECK(outputHas(ob, "[réseau TEST] 166.016.001 n'est pas dans ce TEST : message « ESSAI » non remis (simulation)"));
        CHECK(outputHas(oc, "« VRAI »"));
        CHECK(!outputHas(o.takeOutput(realA), "ESSAI"));
    }
    /* ── 2j. plusieurs programmes à la même adresse : chacun sa copie ── */
    {
        Orchestrator o;
        const int a = o.create("send \"X\" to 166.016.002\n", real("A", "166.016.001"));
        const int b1 = o.create("wait (1)\nreceive\n", real("B", "166.016.002"));
        const int b2 = o.create("wait (1)\nreceive\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b1) && o.start(b2));
        ticks(o, 3);
        CHECK(outputHas(o.takeOutput(b1), "« X »"));
        CHECK(outputHas(o.takeOutput(b2), "« X »"));
    }
    /* ── 2k. ordre fixe et rejouable ── */
    {
        auto play = [] {
            Orchestrator o;
            std::vector<int> ids;
            for (int k = 0; k < 4; ++k) {
                const std::string ip = "10.0." + std::to_string(k);
                ids.push_back(o.create("always repeat\n    send \"" + std::to_string(k) + "\"\n    receive\n", real("P" + std::to_string(k), ip)));
            }
            for (int id : ids) o.start(id);
            ticks(o, 20);
            std::string all;
            for (int id : ids) for (const auto& l : o.takeOutput(id).lines) all += l.text + "\n";
            return all;
        };
        const std::string one = play(), two = play();
        CHECK(one == two && !one.empty());
        CHECK(contains(one, "[réseau] ← message de 10.0.3 : « 3 » (+2 omis)"));
    }
    /* ── 2l. boîte de réception bornée : un ordinateur qui ne lit jamais ne fait pas exploser la mémoire ── */
    {
        Orchestrator o;
        const int a = o.create("always repeat\n    repeat (50)\n        send \"spam\" to 166.016.002\n", real("A", "166.016.001"));
        const int b = o.create("always repeat\n    show \"je ne lis rien\"\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 30);   // 1500 messages
        CHECK(o.state(b)->inbox.size() == MAX_INBOX);
        CHECK(outputCount(o.takeOutput(b), "boîte de réception pleine") == 1);
    }
    /* ── 2m. le jeu peut toujours déposer un message lui-même (hel_orch_deliver) ── */
    {
        Orchestrator o;
        const int b = o.create("always repeat\n    receive\n", real("B", "166.016.002"));
        CHECK(o.start(b));
        o.tick();
        CHECK(o.deliver(b, Message{ "alert", "166.016.050", "DEPUIS LE JEU" }));
        o.tick();
        CHECK(outputHas(o.takeOutput(b), "← alert de 166.016.050 : « DEPUIS LE JEU »"));
    }

    /* ═══════════ 3. approb et confirm (Notion § 12) ═══════════ */
    const std::string asker = "approb engine = on to 166.016.002\nconfirm (150)\nelse\n    show \"PAS DE RÉPONSE\"\nshow \"suite\"\n";
    const std::string notionReceiver = "always repeat\n    receive only wtd (message)\n    if message approb engine = on\n        then engine = on\n        reply \"DONE\"\n";
    /* ── 3a. l'exemple de la page : l'autre ordinateur reçoit, allume, répond ; confirm le voit ── */
    {
        Orchestrator o;
        const int a = o.create(asker, real("A", "166.016.001"));
        const int b = o.create(notionReceiver, real("B", "166.016.002", { "engine" }));
        CHECK(o.analysis(b)->ok());
        CHECK(o.start(a) && o.start(b));
        ticks(o, 5);
        const Output oa = o.takeOutput(a), ob = o.takeOutput(b);
        CHECK(outputHas(ob, "[réseau] ← message de 166.016.001 : « approb engine = on »"));
        CHECK(contains(o.devicesJson(b), "{\"name\":\"engine\",\"state\":\"on\""));
        CHECK(outputTicks(oa, "[réseau] confirmation reçue de 166.016.002 — engine = on (« DONE »)") == std::vector<long long>({ 2 }));
        CHECK(!outputHas(oa, "PAS DE RÉPONSE"));
        CHECK(!outputHas(oa, "simulée"));
        CHECK(outputHas(oa, "suite"));
        CHECK(eventHas(oa, "confirm", "ok", "1") && eventHas(oa, "confirm", "from", "166.016.002"));
        bool logged = false;
        for (const auto& l : o.state(a)->log) if (l.text == "confirmation reçue : engine = on") logged = true;
        CHECK(logged);
        CHECK(o.state(a)->lastReceived.has_value() && o.state(a)->lastReceived->text == "DONE");
        CHECK(o.state(a)->inbox.empty());   // la réponse est prise par confirm
    }
    /* ── 3b. personne ne répond : jamais de confirmation automatique, le else part à 150 ticks ── */
    {
        Orchestrator o;
        const int a = o.create(asker, real("A", "166.016.001"));
        const int b = o.create("always repeat\n    receive\n", real("B", "166.016.002"));   // reçoit mais ne répond pas
        CHECK(o.start(a) && o.start(b));
        ticks(o, 200);
        const Output oa = o.takeOutput(a);
        CHECK(outputTicks(oa, "PAS DE RÉPONSE") == std::vector<long long>({ 150 }));
        CHECK(outputHas(oa, "confirm(150) — aucune confirmation dans le délai"));
        CHECK(!outputHas(oa, "confirmation reçue"));
        CHECK(eventHas(oa, "confirm", "ok", "0"));
    }
    /* ── 3c. confirm sans limite : attend vraiment, aussi longtemps qu'il faut ── */
    {
        Orchestrator o;
        const int a = o.create("approb lights = on to 166.016.002\nconfirm\nshow \"confirmé\"\n", real("A", "166.016.001"));
        const int b = o.create("wait (5000)\nreply \"OK\"\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 4000);
        CHECK(!outputHas(o.takeOutput(a), "confirmé"));
        CHECK(o.status(a) == ComputerStatus::Running);
        CHECK(o.start(b) == false);   // B tourne encore
        o.stop(b);
        CHECK(o.start(b));            // relancé : son wait repart de zéro (5000 ticks)
        ticks(o, 5002);
        /* B répond à l'expéditeur de son dernier message… qu'il n'a pas lu (pas de receive) :
           reply sans message reçu = diffusion, A la reçoit et c'est bien l'ordinateur visé */
        const Output oa = o.takeOutput(a);
        CHECK(outputHas(oa, "confirmé"));
        CHECK(outputHas(oa, "confirmation reçue de 166.016.002"));
    }
    /* ── 3d. une réponse d'un AUTRE ordinateur ne confirme pas ── */
    {
        Orchestrator o;
        const int a = o.create("approb engine = on to 166.016.002\nconfirm (30)\nelse\n    show \"rien\"\n", real("A", "166.016.001"));
        const int c = o.create("wait (2)\nsend \"DONE\" to 166.016.001\n", real("C", "166.016.003"));
        const int b = o.create("always repeat\n    receive\n", real("B", "166.016.002"));
        CHECK(o.start(a) && o.start(c) && o.start(b));
        ticks(o, 40);
        const Output oa = o.takeOutput(a);
        CHECK(outputHas(oa, "rien"));
        CHECK(!outputHas(oa, "confirmation reçue"));
        CHECK(o.state(a)->inbox.size() == 1);   // le message de C reste dans la boîte
    }
    /* ── 3e. un message de l'ordinateur visé, envoyé AU MÊME tick que la demande, ne confirme pas ── */
    {
        Orchestrator o;
        const int a = o.create("approb engine = on to 166.016.002\nconfirm (10)\nelse\n    show \"rien\"\n", real("A", "166.016.001"));
        const int b = o.create("send \"BONJOUR\" to 166.016.001\n", real("B", "166.016.002"));   // ne sait rien de la demande
        CHECK(o.start(a) && o.start(b));
        ticks(o, 12);
        CHECK(outputHas(o.takeOutput(a), "rien"));
    }
    /* ── 3f. approb sans « to » (diffusion) : une réponse de n'importe quel ordinateur confirme ── */
    {
        Orchestrator o;
        const int a = o.create("approb alarm = on\nconfirm (20)\nshow \"ok\"\n", real("A", "166.016.001"));
        const int b = o.create("wait (1)\nreceive\nreply \"DONE\"\n", real("B", "166.016.007"));
        CHECK(o.start(a) && o.start(b));
        ticks(o, 5);
        CHECK(outputHas(o.takeOutput(a), "confirmation reçue de 166.016.007"));
    }
    /* ── 3g. le jeu peut répondre lui-même juste après la demande : ça compte ── */
    {
        Orchestrator o;
        const int a = o.create("approb engine = on to 166.016.002\nconfirm (10)\nshow \"fin\"\n", real("A", "166.016.001"));
        CHECK(o.start(a));
        o.tick();
        CHECK(o.deliver(a, Message{ "message", "166.016.002", "DONE" }));
        o.tick();
        CHECK(outputHas(o.takeOutput(a), "confirmation reçue de 166.016.002"));
    }
    /* ── 3h. TEST : l'ordinateur visé absent → confirmation simulée (et dite simulée) ;
              présent dans le TEST → on attend sa vraie réponse ── */
    {
        Orchestrator o;
        const int a = o.create("approb engine = on to 166.016.002\nconfirm (150)\nelse\n    show \"rien\"\n", testSpec("A", "166.016.001"));
        CHECK(o.start(a));
        ticks(o, 30);
        const Output oa = o.takeOutput(a);
        CHECK(outputHas(oa, "confirmation reçue (simulée)"));
        CHECK(outputHas(oa, "[réseau TEST] 166.016.002 n'est pas dans ce TEST"));

        Orchestrator o2;
        const int a2 = o2.create("approb engine = on to 166.016.002\nconfirm (150)\nelse\n    show \"rien\"\n", testSpec("A", "166.016.001"));
        const int b2 = o2.create("always repeat\n    receive\n", testSpec("B", "166.016.002"));   // présent, ne répond pas
        CHECK(o2.start(a2) && o2.start(b2));
        ticks(o2, 160);
        const Output oa2 = o2.takeOutput(a2);
        CHECK(!outputHas(oa2, "simulée"));
        CHECK(outputTicks(oa2, "rien") == std::vector<long long>({ 150 }));
    }
    /* ── 3i. le TEST seul (bouton TEST, Simulate) garde la confirmation simulée de l'étape C ── */
    {
        ParsedProgram p = parseProgram("approb engine = on to 166.016.002\nconfirm (150)\nelse\n    send \"NO RESPONSE\"\n");
        SimContext c;
        const SimResult r = Simulate(p.program, c);
        bool simulated = false, noResponse = false;
        for (const auto& l : r.state.lines) { if (contains(l.second, "(simulée)")) simulated = true; if (contains(l.second, "NO RESPONSE")) noResponse = true; }
        CHECK(simulated && !noResponse);
        CHECK(r.ticks == 21);
    }
    /* ── 3j. la demande approb part avec son numéro (événement « send ») ── */
    {
        Orchestrator o;
        const int a = o.create("approb engine = on to 166.016.002\napprob cooler = off to 166.016.002\n", real("A", "166.016.001"));
        CHECK(o.start(a));
        o.tick();
        const Output oa = o.takeOutput(a);
        CHECK(eventHas(oa, "send", "approb", "1") && eventHas(oa, "send", "approb", "2"));
    }

    /* ═══════════ 4. Des lignes sous confirm : refusées (avant : sautées en silence) ═══════════ */
    {
        const Analysis a = analyzeSource("approb engine = on to 166.016.002\nconfirm (150)\n    show \"ok\"\nelse\n    send \"NO RESPONSE\"\n");
        CHECK(!a.ok());
        CHECK(a.errors.size() == 1 && a.errors[0].line == 3);
        CHECK(hasError(a, "Lignes indentées sous « confirm » : la page ne définit pas ce bloc"));
        CHECK(!analyzeSource("approb x to 1\nconfirm\n    show \"a\"\n").ok());
        /* la forme de la page reste correcte */
        CHECK(analyzeSource("approb engine = on to 166.016.002\nconfirm (150)\nelse\n    send \"NO RESPONSE\"\nshow \"suite\"\n").ok());
        CHECK(analyzeSource("approb engine = on to 166.016.002\nconfirm\nshow \"suite\"\n").ok());
    }

    /* ═══════════ 5. UPLOAD ═══════════ */
    /* ── 5a. programme local : version 1, puis 2 ; le même ordinateur repart du début ── */
    {
        Orchestrator o;
        MachineSpec ms; ms.name = "PROPULSION-1"; ms.ip = "166.016.001"; ms.devices = { "engine" }; ms.nominalPower["engine"] = 4000;
        const int m = o.addMachine(ms);
        CHECK(m > 0 && o.machineExists(m));
        UploadRequest r; r.file = "main.program"; r.owner = m;
        r.source = "n = 0\nalways repeat\n    n = n + 1\n";
        UploadReport rep = o.upload(r);
        CHECK(rep.ok && rep.version == 1);
        CHECK(rep.updated == std::vector<int>({ m }) && rep.computers.size() == 1);
        const int id = rep.computers[0];
        CHECK(o.installedComputer(m, "main.program") == id && o.installedVersion(m, "main.program") == 1);
        CHECK(o.status(id) == ComputerStatus::Running);
        bool said = false;
        for (const auto& l : rep.lines) if (l.text == "✔ UPLOAD réussi — programme installé sur PROPULSION-1 : v1.") said = true;
        CHECK(said);
        ticks(o, 10);
        CHECK(num(*o.state(id)->vars.at("n")) == 10);
        /* v2 : même numéro d'ordinateur, nouveau programme, repart du début */
        r.source = "m = 100\nalways repeat\n    m = m + 1\n";
        rep = o.upload(r);
        CHECK(rep.ok && rep.version == 2 && rep.computers == std::vector<int>({ id }));
        CHECK(o.installedVersion(m, "main.program") == 2);
        ticks(o, 3);
        CHECK(num(*o.state(id)->vars.at("m")) == 103);
        CHECK(o.state(id)->vars.count("n") == 0);
        const Output out = o.takeOutput(id);
        CHECK(outputHas(out, "main.program v2 installé : le programme part du début"));
        CHECK(contains(o.statusJson(id), "\"version\":2") && contains(o.statusJson(id), "\"file\":\"main.program\""));
        /* aucune fausse vérification ni faux délai */
        for (const auto& l : rep.lines) CHECK(!contains(l.text, "SHA") && !contains(l.text, " ms"));
    }
    /* ── 5b. local : machine hors ligne ou inconnue → refusé, rien ne change ── */
    {
        Orchestrator o;
        MachineSpec ms; ms.name = "NAV"; ms.ip = "166.016.003";
        const int m = o.addMachine(ms);
        UploadRequest r; r.file = "nav.program"; r.owner = m; r.source = "show \"v1\"\n";
        CHECK(o.upload(r).ok);
        CHECK(o.setMachineOnline(m, false));
        r.source = "show \"v2\"\n";
        const UploadReport rep = o.upload(r);
        CHECK(!rep.ok && rep.version == 0);
        CHECK(!rep.lines.empty() && contains(rep.lines[0].text, "UPLOAD refusé — NAV est hors ligne"));
        CHECK(o.installedVersion(m, "nav.program") == 1);
        UploadRequest bad = r; bad.owner = 77;
        CHECK(!o.upload(bad).ok);
        UploadRequest noName = r; noName.file = "";
        CHECK(!o.upload(noName).ok);
    }
    /* ── 5c. un programme faux n'est PAS installé ; l'ancien continue de tourner ── */
    {
        Orchestrator o;
        MachineSpec ms; ms.name = "SÉCURITÉ-1"; ms.ip = "166.016.002"; ms.devices = { "alarm" };
        const int m = o.addMachine(ms);
        UploadRequest r; r.file = "alarm.program"; r.owner = m; r.source = "always repeat\n    start alarm\n";
        UploadReport rep = o.upload(r);
        CHECK(rep.ok);
        const int id = rep.computers[0];
        r.source = "always repeat\n    start engine\n";   // « engine » n'est pas un appareil de cette machine
        rep = o.upload(r);
        CHECK(!rep.ok && rep.version == 0);
        bool err = false, refused = false;
        for (const auto& l : rep.lines) {
            if (l.text == "Error at line 2 (SÉCURITÉ-1): Appareil « engine » inconnu sur SÉCURITÉ-1 — appareils donnés par le jeu : alarm") err = true;
            if (contains(l.text, "✘ UPLOAD refusé — 1 erreur(s) : aucune machine n'a été modifiée")) refused = true;
        }
        CHECK(err && refused);
        CHECK(o.installedVersion(m, "alarm.program") == 1);
        CHECK(o.status(id) == ComputerStatus::Running);
        r.source = "blabla\n";
        CHECK(!o.upload(r).ok);
        CHECK(o.status(id) == ComputerStatus::Running);
    }
    /* ── 5d. programme partagé : 1er UPLOAD = toutes les machines ; hors ligne = gardent leur version ── */
    {
        Orchestrator o;
        MachineSpec a; a.name = "A"; a.ip = "166.016.001";
        MachineSpec b; b.name = "B"; b.ip = "166.016.002";
        MachineSpec c; c.name = "C"; c.ip = "166.016.003";
        const int ma = o.addMachine(a), mb = o.addMachine(b), mc = o.addMachine(c);
        UploadRequest r; r.file = "commun.program"; r.shared = true; r.source = "always repeat\n    show \"v1\"\n";
        UploadReport rep = o.upload(r);
        CHECK(rep.ok && rep.version == 1 && rep.updated == std::vector<int>({ ma, mb, mc }) && rep.computers.size() == 3);
        CHECK(rep.lines.front().text == "upload commun.program → v1 · diffusion réseau (A, B, C)");
        o.setMachineOnline(mc, false);
        r.source = "always repeat\n    show \"v2\"\n";
        rep = o.upload(r);
        CHECK(rep.ok && rep.version == 2);
        CHECK(rep.updated == std::vector<int>({ ma, mb }) && rep.skipped == std::vector<int>({ mc }));
        bool kept = false;
        for (const auto& l : rep.lines) if (l.text == "C (166.016.003) injoignable — ignorée, garde v1.") kept = true;
        CHECK(kept);
        CHECK(o.installedVersion(ma, "commun.program") == 2 && o.installedVersion(mc, "commun.program") == 1);
        /* C revient : il tourne encore la v1 ; le prochain UPLOAD le met à jour */
        o.setMachineOnline(mc, true);
        ticks(o, 1);
        CHECK(outputHas(o.takeOutput(o.installedComputer(mc, "commun.program")), "v1"));
        rep = o.upload(r);
        CHECK(rep.ok && rep.version == 3 && rep.updated.size() == 3);
        /* tout hors ligne : refusé */
        o.setMachineOnline(ma, false); o.setMachineOnline(mb, false); o.setMachineOnline(mc, false);
        CHECK(!o.upload(r).ok);
        /* une machine ajoutée plus tard n'est pas visée (comme l'outil d'Arena) */
        o.setMachineOnline(ma, true);
        MachineSpec d; d.name = "D"; d.ip = "166.016.004";
        const int md = o.addMachine(d);
        rep = o.upload(r);
        CHECK(rep.ok && rep.updated == std::vector<int>({ ma }));
        CHECK(o.installedVersion(md, "commun.program") == 0);
        const std::string j = o.installationsJson();
        CHECK(contains(j, "{\"file\":\"commun.program\",\"shared\":true,\"version\":4,\"owner\":0,\"installedOn\":[1,2,3]}"));
        CHECK(contains(j, "\"name\":\"D\",\"ip\":\"166.016.004\",\"online\":true,\"programs\":[]"));
    }
    /* ── 5e. partagé : vérifié sur CHAQUE machine avec ses appareils ── */
    {
        Orchestrator o;
        MachineSpec a; a.name = "A"; a.ip = "1"; a.devices = { "engine" };
        MachineSpec b; b.name = "B"; b.ip = "2"; b.devices = { "lights" };
        o.addMachine(a); o.addMachine(b);
        UploadRequest r; r.file = "x.program"; r.shared = true; r.source = "start engine\n";
        const UploadReport rep = o.upload(r);
        CHECK(!rep.ok);
        bool onB = false;
        for (const auto& l : rep.lines) if (contains(l.text, "Error at line 1 (B): Appareil « engine » inconnu sur B")) onB = true;
        CHECK(onB);
        CHECK(o.count() == 0);   // rien n'a été installé nulle part
    }
    /* ── 5f. les programmes installés se parlent par le réseau ── */
    {
        Orchestrator o;
        MachineSpec a; a.name = "PONT"; a.ip = "166.016.001";
        MachineSpec b; b.name = "MOTEUR"; b.ip = "166.016.002"; b.devices = { "engine" };
        const int ma = o.addMachine(a), mb = o.addMachine(b);
        UploadRequest rb; rb.file = "moteur.program"; rb.owner = mb; rb.source = notionReceiver;
        UploadRequest ra; ra.file = "pont.program"; ra.owner = ma; ra.source = asker;
        CHECK(o.upload(rb).ok);
        CHECK(o.upload(ra).ok);
        ticks(o, 5);
        const int ia = o.installedComputer(ma, "pont.program"), ib = o.installedComputer(mb, "moteur.program");
        CHECK(outputHas(o.takeOutput(ia), "confirmation reçue de 166.016.002"));
        CHECK(contains(o.devicesJson(ib), "{\"name\":\"engine\",\"state\":\"on\""));
        /* une machine hors ligne ne reçoit plus rien */
        o.setMachineOnline(mb, false);
        CHECK(!o.online(ib));
        CHECK(o.upload(ra).ok);   // pont v2 : repart, redemande
        ticks(o, 3);
        CHECK(outputHas(o.takeOutput(ia), "injoignable (hors ligne)"));
        /* enlever une machine arrête ses programmes */
        CHECK(o.removeMachine(mb) && !o.exists(ib) && !o.machineExists(mb));
        CHECK(o.installedComputer(mb, "moteur.program") == 0);
        CHECK(!o.removeMachine(mb));
    }
    /* ── 5g. TEST ne remplace pas le programme installé (page « Interface ») ── */
    {
        Orchestrator o;
        MachineSpec a; a.name = "A"; a.ip = "1";
        const int m = o.addMachine(a);
        UploadRequest r; r.file = "p.program"; r.owner = m; r.source = "always repeat\n    show \"installé\"\n";
        CHECK(o.upload(r).ok);
        const int installed = o.installedComputer(m, "p.program");
        ComputerSpec t = testSpec("A", "1"); t.testTicks = 10;
        const int test = o.create("always repeat\n    show \"essai\"\n", t);
        CHECK(o.start(test));
        ticks(o, 20);
        CHECK(o.status(test) == ComputerStatus::Finished && o.status(installed) == ComputerStatus::Running);
        CHECK(o.installedComputer(m, "p.program") == installed && o.installedVersion(m, "p.program") == 1);
        CHECK(!outputHas(o.takeOutput(installed), "essai"));
        /* le jeu enlève à la main un programme installé : la machine ne le fait plus tourner */
        CHECK(o.destroy(installed) && o.installedComputer(m, "p.program") == 0);
    }

    /* ═══════════ 6. L'ABI C de l'étape D ═══════════ */
    {
        const char* v = hel_engine_version();
        CHECK(std::string(v) == "hel-engine 0.17.0-cpp");
        const char* j = hel_engine_check_ex("start engine\n", "engine 2=4000;alarm", 1, "bord");
        CHECK(contains(j, "Appareil « engine » inconnu sur bord — appareils donnés par le jeu : engine 2, alarm"));
        hel_engine_free(j);
        j = hel_engine_check_ex("start alarm\n", "engine 2=4000;alarm", 1, "bord");
        CHECK(contains(j, "\"ok\":true"));
        hel_engine_free(j);
        j = hel_engine_check_ex("start engine\n", "", 0, "");
        CHECK(contains(j, "\"ok\":true"));   // sans table : liste de démonstration
        hel_engine_free(j);

        const int orch = hel_orch_new();
        const int a = hel_orch_create_ex(orch, "send \"RAS\" to 166.016.002\n", "A", "166.016.001", 0, 0, 0, 0, "", 0);
        const int b = hel_orch_create_ex(orch, "always repeat\n    receive\n", "B", "166.016.002", 0, 0, 0, 0, "", 0);
        CHECK(a > 0 && b > 0 && hel_orch_start(orch, a) && hel_orch_start(orch, b));
        hel_orch_tick(orch, 2);
        const char* ob = hel_orch_output(orch, b);
        CHECK(contains(ob, "« RAS »"));
        hel_engine_free(ob);
        CHECK(hel_orch_set_online(orch, b, 0) == 1 && hel_orch_set_online(orch, 999, 0) == 0);
        const char* st = hel_orch_status(orch, b);
        CHECK(contains(st, "\"online\":false") && contains(st, "\"ip\":\"166.016.002\""));
        hel_engine_free(st);
        /* TEST avec la table exacte */
        const int t = hel_orch_create_ex(orch, "start cooler\n", "T", "", 1, 10, 0, 0, "engine 2=4000", 1);
        CHECK(t > 0 && hel_orch_start(orch, t) == 0);
        const int t2 = hel_orch_create_ex(orch, "start engine 2\n", "T", "", 1, 10, 0, 0, "engine 2=4000", 1);
        CHECK(hel_orch_start(orch, t2) == 1);
        hel_orch_tick(orch, 1);
        const char* dv = hel_orch_devices(orch, t2);
        CHECK(contains(dv, "{\"name\":\"engine 2\",\"state\":\"on\",\"power\":null,\"nominal\":4000}"));
        hel_engine_free(dv);

        const int m = hel_orch_add_machine(orch, "MOTEUR", "166.016.005", "engine=4000");
        CHECK(m > 0);
        const char* up = hel_orch_upload(orch, "m.program", "ask x\nx% power engine (x')\n", 0, m);
        CHECK(contains(up, "\"ok\":true") && contains(up, "\"version\":1") && contains(up, "\"updated\":[1]"));
        hel_engine_free(up);
        const int installed = hel_orch_installed(orch, m, "m.program");
        CHECK(installed > 0);
        CHECK(hel_orch_update_inputs(orch, installed, -1000, 0, "", "") == 1);
        hel_orch_tick(orch, 1);
        const char* oi = hel_orch_output(orch, installed);
        CHECK(contains(oi, "ENGINE → POWER 4000"));
        hel_engine_free(oi);
        const char* ins = hel_orch_installations(orch);
        CHECK(contains(ins, "\"name\":\"MOTEUR\"") && contains(ins, "\"file\":\"m.program\",\"version\":1"));
        hel_engine_free(ins);
        CHECK(hel_orch_set_machine_online(orch, m, 0) == 1);
        up = hel_orch_upload(orch, "m.program", "show 1\n", 0, m);
        CHECK(contains(up, "\"ok\":false") && contains(up, "hors ligne"));
        hel_engine_free(up);
        CHECK(hel_orch_remove_machine(orch, m) == 1 && hel_orch_installed(orch, m, "m.program") == 0);
        hel_orch_free(orch);
        up = hel_orch_upload(orch, "m.program", "show 1\n", 0, m);
        CHECK(contains(up, "\"ok\":false"));
        hel_engine_free(up);
        CHECK(hel_orch_add_machine(orch, "X", "", "") == 0 && hel_orch_installed(orch, 1, "m.program") == 0);
    }

    /* 0.17 (04/12/2026) : les capteurs posés dans l'atelier sont des sondes données par le jeu. */
    {
        AnalyzeContext c;
        c.exactDevices = true;
        c.sensors = { { "radar1", 2.4 }, { "accel1_y", 9.81 } };
        CHECK(analyzeSource("ask radar1\nif radar1 < 10\n    show radar1\n", c).ok());
        CHECK(hasError(analyzeSource("ask radar2\n", c), "radar1"));          // inconnu : la liste donne les capteurs
        CHECK(!analyzeSource("ask radar1\n", AnalyzeContext{}).ok());         // sans le jeu, il n'existe pas
        Orchestrator o;
        o.setEventsKept(false);
        MachineSpec m;
        m.name = "bord";
        m.ip = "166.016.900";
        m.sensors = c.sensors;
        const int mid = o.addMachine(m);
        UploadRequest r;
        r.file = "c.program";
        r.source = "ask radar1\nshow radar1\nwait (1)\nask radar1\nshow radar1\nshow last_radar1\n";
        r.owner = mid;
        const UploadReport rep = o.upload(r);
        CHECK(rep.ok && rep.computers.size() == 1);
        const int id = rep.computers.empty() ? 0 : rep.computers[0];
        o.start(id);   // UPLOAD le lance déjà (start renvoie alors faux)
        o.tick();
        Inputs in;
        in.sensors["radar1"] = 812.5;
        CHECK(o.updateInputs(0, in));
        for (int k = 0; k < 4; ++k) o.tick();
        const Output out = o.takeOutput(id);
        CHECK(outputHas(out, "radar1 = 2.4"));       // départ : la valeur au hangar
        CHECK(outputHas(out, "radar1 = 812.5"));     // puis celle du jeu
        CHECK(outputCount(out, "= 2.4") == 2);       // last_radar1 garde l'ancienne
        /* TEST avec la table du jeu : la valeur au hangar, jamais une dérive inventée. */
        ComputerSpec t;
        t.testMode = true;
        t.testTicks = 10;
        t.exactDevices = true;
        t.sensors = c.sensors;
        const int tid = o.create("ask accel1_y\nshow accel1_y\n", t);
        CHECK(o.start(tid));
        for (int k = 0; k < 3; ++k) o.tick();
        const Output tout = o.takeOutput(tid);
        CHECK(outputHas(tout, "accel1_y = 9.81"));
        CHECK(outputHas(tout, "(au hangar)"));
        /* une sonde de base n'est jamais remplacée par un capteur du même nom */
        ComputerSpec t2 = t;
        t2.sensors = { { "temp", 1.0 } };
        const int tid2 = o.create("ask temp\nshow temp\n", t2);
        CHECK(o.start(tid2));
        for (int k = 0; k < 3; ++k) o.tick();
        CHECK(outputHas(o.takeOutput(tid2), "(simulée)"));
    }

    std::printf("\n%d vérifications (appareils du jeu, réseau, confirm, UPLOAD, capteurs), %d échec(s)\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}
