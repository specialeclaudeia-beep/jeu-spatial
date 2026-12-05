/* ═══════════════════════════════════════════════════════════
   commands.cpp — LA table des commandes de HEL-Lang (étape B, 29/11/2026)

   POUR AJOUTER UNE COMMANDE SIMPLE (verbe + appareil + valeurs) :
     1. écrire sa fonction « fill » (ranger les morceaux de la ligne),
        sa fonction « check » (vérifications) et sa fonction « exec » (action),
        à côté des autres plus bas ;
     2. ajouter UNE ligne dans commandTable(), avec Kind::Effect, sa forme,
        ses mots à colorier et son aide.
   Rien d'autre à toucher : le parseur, la vérification, le moteur et l'éditeur
   lisent cette table. Exemple vivant : l'entrée « start-state »
   (« engine = start (state) »), ajoutée ainsi à l'étape B.

   Règle de forme (Gwenaël) : verbe + appareil + valeurs, un mot nouveau par idée
   nouvelle. Ne jamais ajouter une commande que Gwenaël n'a pas validée (Notion fait foi).

   L'ordre des lignes compte : la première forme qui correspond gagne. Une ligne
   qui commence par un mot de commande (« badPrefix ») sans correspondre à
   aucune forme donne une erreur avec « badMessage » : jamais de saut silencieux.
   ═══════════════════════════════════════════════════════════ */
#include "commands.hpp"
#include "analyzer.hpp"
#include "parser.hpp"
#include "runtime.hpp"
#include "expr.hpp"
#include "sensors.hpp"
#include "json.hpp"
#include <algorithm>
#include <climits>
#include <cmath>
#include <unordered_set>

namespace hel {

/* ════════════════════ petits outils ════════════════════ */

int safeInt(const std::string& digits) {
    long long v = 0;
    for (char c : digits) {
        if (c < '0' || c > '9') break;
        v = v * 10 + (c - '0');
        if (v > INT_MAX) return INT_MAX;
    }
    return (int)v;
}

static std::string upperText(const std::string& s) { std::string r; r.reserve(s.size()); for (char c : s) r += (char)std::toupper((unsigned char)c); return r; }

/** Puissance nominale d'un appareil (donnée par le jeu). En TEST seulement, un appareil sans
    nominale prend la valeur par défaut (2000) ; en vrai, rien n'est inventé : renvoie false. */
static bool nominalOf(const RuntimeState& st, const std::string& machine, double& out) {
    auto it = st.nominalPower.find(machine);
    if (it == st.nominalPower.end()) it = st.nominalPower.find("*");
    if (it == st.nominalPower.end() && !st.testMode) return false;
    double v = (it != st.nominalPower.end()) ? it->second : st.defaultNominalPower;
    if (!std::isfinite(v) || v <= 0.0) v = 2000.0;
    out = v;
    return true;
}

static std::vector<std::string> splitArgsVec(const std::string& src) {
    std::vector<std::string> out;
    std::string cur;
    int depth = 0;
    bool inString = false;
    for (char c : src) {
        if (c == '"') inString = !inString;
        if (!inString) {
            if (c == '(') { depth += 1; cur += c; continue; }
            if (c == ')') { depth -= 1; cur += c; continue; }
            if (c == ',' && depth == 0) { out.push_back(trimText(cur)); cur.clear(); continue; }
        }
        cur += c;
    }
    if (!trimText(cur).empty()) out.push_back(trimText(cur));
    return out;
}

/** check a/b : découpe au premier « / » de niveau 0. Renvoie false + message si mal écrit. */
static bool splitCheckPair(const std::string& src, std::string& left, std::string& right, std::string& bad) {
    int depth = 0; bool inString = false;
    for (size_t i = 0; i < src.size(); ++i) {
        char c = src[i];
        if (c == '"') inString = !inString;
        else if (!inString) {
            if (c == '(') depth += 1;
            else if (c == ')') depth -= 1;
            else if (c == '/' && depth == 0) {
                left = trimText(src.substr(0, i));
                right = trimText(src.substr(i + 1));
                if (left.empty() || right.empty()) { bad = "check exige deux valeurs non vides séparées par « / »"; return false; }
                return true;
            }
        }
    }
    bad = "check exige deux valeurs séparées par « / »";
    return false;
}

/** wait(…) : argument entre parenthèses équilibrées, puis suffixe + ou -. */
static bool splitWait(const std::string& src, std::string& inner, std::string& suffix, std::string& bad) {
    static const std::regex head(R"(^wait\s*\()", std::regex::icase);
    if (!std::regex_search(src, head) || src.find_first_of("w") != 0) { bad = "wait : syntaxe invalide"; return false; }
    size_t start = src.find('(');
    int depth = 0; bool inString = false;
    for (size_t i = start; i < src.size(); ++i) {
        char c = src[i];
        if (c == '"') inString = !inString;
        else if (!inString) {
            if (c == '(') depth += 1;
            else if (c == ')') {
                depth -= 1;
                if (depth == 0) {
                    inner = trimText(src.substr(start + 1, i - start - 1));
                    suffix = trimText(src.substr(i + 1));
                    if (!suffix.empty() && suffix != "+" && suffix != "-") {
                        bad = "Suffix inattendu après wait : « " + suffix + " » (seuls + et - sont admis)";
                        return false;
                    }
                    return true;
                }
            }
        }
    }
    bad = "wait : parenthèse fermante manquante";
    return false;
}

static const char* IP_TAIL = R"(\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$)";

static void splitApprob(const std::string& rest, std::string& action, std::string& target) {
    static const std::regex tm(IP_TAIL, std::regex::icase);
    std::string s = trimText(rest);
    std::smatch m;
    if (std::regex_search(s, m, tm)) { action = trimText(s.substr(0, m.position(0))); target = m[1].str(); return; }
    action = s; target = "network";
}

static void splitSendTail(const std::string& rest, std::string& text, std::string& target, int& frequency) {
    static const std::regex fm(R"(\s+frequency\s*\(\s*(\d+)\s*\)\s*$)", std::regex::icase);
    static const std::regex tm(IP_TAIL, std::regex::icase);
    std::string s = trimText(rest);
    frequency = 0;
    std::smatch fmm;
    if (std::regex_search(s, fmm, fm)) { frequency = safeInt(fmm[1].str()); s = trimText(s.substr(0, fmm.position(0))); }
    target = "network";
    std::smatch tmm;
    if (std::regex_search(s, tmm, tm)) { target = tmm[1].str(); s = trimText(s.substr(0, tmm.position(0))); }
    text = trimText(s);
}

/** Un appareil de cet ordinateur (table du jeu, ou liste de démonstration d'Arena en TEST sans table). */
static bool isMachineName(const RuntimeState& st, const std::string& name) {
    return st.deviceNames.count(name) != 0;
}

/** Mode « table du jeu » (étape D) : un appareil que le jeu ne donne pas n'existe pas.
    Jamais atteint si la vérification a été faite ; c'est une sécurité. */
static bool deviceGiven(const Stmt& s, RuntimeState& st, const std::string& name) {
    if (!st.exactDevices || st.deviceNames.count(name)) return true;
    st.fail("Appareil « " + name + " » inconnu : le jeu ne donne pas cet appareil à cet ordinateur", s.line);
    return false;
}

static std::string sensorList() {
    std::string out;
    for (size_t i = 0; i < SENSORS.size(); ++i) { if (i) out += ", "; out += SENSORS[i].name; }
    return out;
}

/* 0.17 : la liste, avec les capteurs posés dans l'atelier (triés, pour un message stable). */
static const std::string& sensorKey(const std::string& k) { return k; }
template <class V> static const std::string& sensorKey(const std::pair<const std::string, V>& kv) { return kv.first; }
template <class Map>
static std::string sensorList(const Map& game) {
    std::vector<std::string> names;
    for (const auto& kv : game) names.push_back(sensorKey(kv));
    std::sort(names.begin(), names.end());
    std::string out = sensorList();
    for (const auto& n : names) out += ", " + n;
    return out;
}

static bool isIpLike(const std::string& s) {
    static const std::regex ip(R"(^[\d]+(\.[\d]+){0,2}$)");
    return s == "computer" || std::regex_match(s, ip);
}

/* ════════════════════ fill : ranger les morceaux d'une ligne ════════════════════ */

static Fill fillAlwaysFreq(Stmt& s, const std::smatch& m, std::string&) { s.freq = safeInt(m[1].str()); return Fill::Ok; }
static Fill fillRepeat(Stmt& s, const std::smatch& m, std::string&) { s.n = safeInt(m[1].str()); return Fill::Ok; }
static Fill fillWhileKey(Stmt& s, const std::smatch& m, std::string&) { s.key = m[1].str(); return Fill::Ok; }
static Fill fillCond(Stmt& s, const std::smatch& m, std::string&) { s.condSrc = trimText(m[1].str()); return Fill::Ok; }

static Fill fillCheck(Stmt& s, const std::smatch& m, std::string& bad) {
    return splitCheckPair(m[1].str(), s.left, s.right, bad) ? Fill::Ok : Fill::Bad;
}
/* ask / start / stop <nom> : le nom est tout ce qui suit le mot de commande (noms composés admis) */
static Fill fillAskName(Stmt& s, const std::smatch& m, std::string&) {
    const std::string name = trimText(m[1].str());
    if (!isDeviceName(name)) return Fill::NoMatch;
    s.name = name; return Fill::Ok;
}
static Fill fillMachine(Stmt& s, const std::smatch& m, std::string&) {
    const std::string name = trimText(m[1].str());
    if (!isDeviceName(name)) return Fill::NoMatch;
    s.machine = name; return Fill::Ok;
}
static Fill fillPutProp(Stmt& s, const std::smatch& m, std::string&) {
    s.name = m[1].str(); s.machine = trimText(m[2].str()); s.exprSrc = trimText(m[3].str()); return Fill::Ok;
}
static Fill fillPower(Stmt& s, const std::smatch& m, std::string&) {
    const std::string name = trimText(m[2].str());
    if (!isDeviceName(name)) return Fill::NoMatch;
    s.axis = lowerText(m[1].str());
    s.machine = name;
    s.name = m[3].str();
    s.outPrime = m[4].matched;
    return Fill::Ok;
}
static Fill fillPutGeneric(Stmt& s, const std::smatch& m, std::string&) {
    s.machine = trimText(m[1].str()); s.exprSrc = trimText(m[2].str()); return Fill::Ok;
}
static Fill fillName(Stmt& s, const std::smatch& m, std::string&) { s.name = m[1].str(); return Fill::Ok; }
static Fill fillAlertTo(Stmt& s, const std::smatch& m, std::string&) {
    s.type = "alert"; s.exprSrc = "\"\""; s.target = m[1].str(); s.freqTicks = 0; return Fill::Ok;
}
static Fill fillSend(Stmt& s, const std::smatch& m, std::string&) {
    const std::string word = lowerText(m[1].str());
    std::string text, target; int freq = 0;
    splitSendTail(m[2].str(), text, target, freq);
    s.type = (word == "send") ? "message" : word;
    s.exprSrc = text; s.target = target; s.freqTicks = freq;
    return Fill::Ok;
}
static Fill fillSendEmpty(Stmt&, const std::smatch& m, std::string& bad) { bad = m[0].str() + " exige un texte ou une valeur"; return Fill::Bad; }
static Fill fillSendBad(Stmt&, const std::smatch& m, std::string& bad) {
    const std::string body = m[0].str();
    bad = body.substr(0, body.find(' ')) + " : syntaxe invalide";
    return Fill::Bad;
}
static Fill fillReplyText(Stmt& s, const std::smatch& m, std::string&) {
    s.exprSrc = trimText(m[1].str()); if (s.exprSrc.empty()) s.exprSrc = "\"\""; return Fill::Ok;
}
static Fill fillReceiveOnly(Stmt& s, const std::smatch& m, std::string&) {
    for (auto& x : splitArgsVec(m[1].str())) s.types.push_back(lowerText(x));
    if (m[2].matched) s.from = m[2].str();
    return Fill::Ok;
}
static Fill fillWaitTicks(Stmt& s, const std::smatch& m, std::string&) {
    const double v = std::strtod(m[1].str().c_str(), nullptr);   // pas de std::stod : il lance des exceptions
    s.durTicks = std::isfinite(v) ? std::min(v, 1e15) : 1e15;
    return Fill::Ok;
}
static Fill fillWaitCond(Stmt& s, const std::smatch& m, std::string& bad) {
    std::string inner, suffix;
    if (!splitWait(m[0].str(), inner, suffix, bad)) return Fill::Bad;
    s.durTicks = -1; s.condSrc = inner; s.suffix = suffix; return Fill::Ok;
}
static Fill fillUnwaitN(Stmt& s, const std::smatch& m, std::string&) { s.index = safeInt(m[1].str()); return Fill::Ok; }
static Fill fillUnwaitCurrent(Stmt& s, const std::smatch&, std::string&) { s.index = 0; return Fill::Ok; }
static Fill fillReturn(Stmt& s, const std::smatch& m, std::string&) { s.exprSrc = trimText(m[1].str()); return Fill::Ok; }
static Fill fillReturnBare(Stmt& s, const std::smatch&, std::string&) { s.exprSrc = "0"; return Fill::Ok; }
static Fill fillCreate(Stmt& s, const std::smatch& m, std::string&) { s.name = m[1].str(); s.params = splitArgsVec(m[2].str()); return Fill::Ok; }
static Fill fillApprob(Stmt& s, const std::smatch& m, std::string&) { splitApprob(m[1].str(), s.action, s.target); return Fill::Ok; }
static Fill fillConfirmN(Stmt& s, const std::smatch& m, std::string&) { s.ticks = safeInt(m[1].str()); return Fill::Ok; }
static Fill fillConfirmBare(Stmt& s, const std::smatch&, std::string&) { s.ticks = -1; return Fill::Ok; }
static Fill fillExpr(Stmt& s, const std::smatch& m, std::string&) { s.exprSrc = trimText(m[1].str()); return Fill::Ok; }
/* <appareil> = start (<état>) — Notion § 4 « engine = start (state) » ; état = on ou off (Gwenaël, 29/11) */
static Fill fillStartState(Stmt& s, const std::smatch& m, std::string& bad) {
    const std::string name = trimText(m[1].str());
    if (!isDeviceName(name)) return Fill::NoMatch;
    s.machine = name;
    s.exprSrc = trimText(m[2].str());
    if (s.exprSrc.empty()) { bad = "Syntaxe : <appareil> = start (<état>) — l'état est on ou off"; return Fill::Bad; }
    return Fill::Ok;
}
static Fill fillAssign(Stmt& s, const std::smatch& m, std::string&) { s.name = m[1].str(); s.exprSrc = trimText(m[2].str()); return Fill::Ok; }
static Fill fillCall(Stmt& s, const std::smatch& m, std::string&) { s.name = m[1].str(); s.argsSrc = splitArgsVec(m[2].str()); return Fill::Ok; }

/* ════════════════════ check : vérifications (mêmes messages que l'ancien éditeur web) ════════════════════ */

static void pushFrame(CheckCtx& c, const Stmt& s, FrameKind k) { c.frames.push_back(Frame{ s.indent, k }); }

static void checkAlways(const Stmt& s, CheckCtx& c) { pushFrame(c, s, FrameKind::Always); }

static void checkRepeat(const Stmt& s, CheckCtx& c) {
    if (s.n < 1) c.error(s.line, "repeat (n) exige n ≥ 1");
    if (s.n > 1000) c.error(s.line, "repeat borné à 1000 itérations");
    pushFrame(c, s, FrameKind::Repeat);
}

static void checkWhile(const Stmt& s, CheckCtx& c) {
    if (!s.condSrc.empty()) c.checkCond(s.condSrc, s.line);
    pushFrame(c, s, FrameKind::While);
}

static bool isBareComparator(const std::string& v) {
    static const std::unordered_set<std::string> bare = { "=", "==", "dif", "!=", "<", ">", "<=", ">=", "=>", "=<" };
    return bare.count(v) != 0;
}

static void checkIf(const Stmt& s, CheckCtx& c) {
    if (s.kind == Kind::ElseIf) {
        const bool ok = !c.frames.empty()
            && (c.frames.back().kind == FrameKind::If || c.frames.back().kind == FrameKind::ElseIf)
            && c.frames.back().indent == s.indent;
        if (!ok) c.error(s.line, "else if sans if correspondant");
    }
    const std::string cond = trimText(s.condSrc);
    if (isBareComparator(cond)) {
        if (!c.pendingCheck) c.error(s.line, "if « " + cond + " » sans « check » immédiatement avant");
    } else {
        c.checkCond(s.condSrc, s.line);
    }
    pushFrame(c, s, s.kind == Kind::ElseIf ? FrameKind::ElseIf : FrameKind::If);
}

static void checkElse(const Stmt& s, CheckCtx& c) {
    if (!c.frames.empty()) {
        Frame& eff = c.frames.back();
        const bool host = eff.kind == FrameKind::If || eff.kind == FrameKind::ElseIf
                       || eff.kind == FrameKind::While || eff.kind == FrameKind::Confirm;
        if (host && eff.indent == s.indent) eff.kind = FrameKind::Else;   // if/else if consommé ; while/confirm + else (§ 12)
        else if (eff.kind == FrameKind::Else && eff.indent == s.indent) c.error(s.line, "else déjà présent pour ce if");
        else c.error(s.line, "else sans if correspondant");
    } else {
        c.error(s.line, "else sans if correspondant");
    }
    pushFrame(c, s, FrameKind::Else);
}

static void checkCheck(const Stmt& s, CheckCtx& c) {
    c.checkExpr(s.left, s.line);
    c.checkExpr(s.right, s.line);
    c.pendingCheck = true;
}

/** Mot du langage (commande ou mot d'une commande : start, stop, put, to…), lu dans la table. */
static bool isCommandWord(const std::string& w) {
    static const std::unordered_set<std::string> words = [] {
        std::unordered_set<std::string> out;
        for (const auto& d : commandTable()) {
            std::string cur;
            for (const char* p = d.words; ; ++p) {
                if (*p == ' ' || *p == '\0') { if (!cur.empty()) out.insert(cur); cur.clear(); if (!*p) break; }
                else cur += *p;
            }
        }
        return out;
    }();
    return words.count(w) != 0;
}

static void checkAsk(const Stmt& s, CheckCtx& c) {
    if (c.sensor(s.name)) { c.defined.insert(s.name); c.defined.insert("last_" + s.name); return; }
    /* « ask start » (exemple Notion § 6) : Gwenaël ne l'a pas défini → erreur claire, rien d'inventé */
    if (isCommandWord(s.name))
        c.error(s.line, "« ask " + s.name + " » n'est pas défini : « " + s.name + " » est un mot du langage, pas un composant à lire — composants lisibles : " + sensorList(c.ctx.sensors));
    else
        c.error(s.line, "Composant « " + s.name + " » inconnu — composants lisibles : " + sensorList(c.ctx.sensors));
}

static void checkAssign(const Stmt& s, CheckCtx& c) {
    c.checkCond(s.exprSrc, s.line);
    c.defined.insert(s.name);
}

/** Table du jeu (étape D) : seuls les appareils donnés par le jeu existent. */
static bool checkGivenDevice(const std::string& name, int line, CheckCtx& c) {
    if (c.knownMachineSet.count(name)) return true;
    std::string where = c.ctx.computerName.empty() ? std::string() : " sur " + c.ctx.computerName;
    if (c.knownMachines.empty()) {
        c.error(line, "Appareil « " + name + " » inconnu" + where + " — le jeu ne donne aucun appareil à cet ordinateur");
        return false;
    }
    std::string list;
    for (size_t i = 0; i < c.knownMachines.size(); ++i) { if (i) list += ", "; list += c.knownMachines[i]; }
    c.error(line, "Appareil « " + name + " » inconnu" + where + " — appareils donnés par le jeu : " + list);
    return false;
}

static void checkKnownMachine(const Stmt& s, CheckCtx& c) {
    if (c.ctx.exactDevices) { checkGivenDevice(s.machine, s.line, c); return; }
    if (!c.knownMachineSet.count(s.machine)) {
        std::string list;
        for (size_t i = 0; i < c.knownMachines.size(); ++i) { if (i) list += ", "; list += c.knownMachines[i]; }
        c.error(s.line, "Machine « " + s.machine + " » inconnue — connues : " + list);
        return;
    }
    if (c.ctx.hasInstalled
        && std::find(c.ctx.installed.begin(), c.ctx.installed.end(), s.machine) == c.ctx.installed.end())
        c.warn(s.line, "« " + s.machine + " » n'est pas installé sur " + c.ctx.computerName + " (commande inerte en simulation)");
}

static void checkStartState(const Stmt& s, CheckCtx& c) {
    checkKnownMachine(s, c);
    /* Une valeur écrite en dur doit être on ou off ; une variable (paramètre « state ») se vérifie à l'exécution. */
    const std::string v = trimText(s.exprSrc);
    static const std::regex number(R"(^-?\d+(?:\.\d+)?$)");
    static const std::regex quoted(R"re(^"(.*)"$)re");
    std::smatch m;
    if (std::regex_match(v, number)) { c.error(s.line, "start (état) attend on ou off, pas « " + v + " »"); return; }
    if (std::regex_match(v, m, quoted) && m[1].str() != "on" && m[1].str() != "off") { c.error(s.line, "start (état) attend on ou off, pas « " + v + " »"); return; }
    c.checkCond(s.exprSrc, s.line);
}

static void checkExprOnly(const Stmt& s, CheckCtx& c) { c.checkCond(s.exprSrc, s.line); }

/* put … to (…) : avec la table du jeu, l'appareil visé doit exister (étape D) */
static void checkPut(const Stmt& s, CheckCtx& c) {
    if (c.ctx.exactDevices) checkGivenDevice(s.machine, s.line, c);
    c.checkCond(s.exprSrc, s.line);
}

static void checkPower(const Stmt& s, CheckCtx& c) {
    /* x%/y% power <cible> (<sortie'>) — la nominale vient de l'appareil (hôte) ;
       avec la table du jeu, l'appareil doit exister (étape D) */
    if (c.ctx.exactDevices) checkGivenDevice(s.machine, s.line, c);
    c.defined.insert(s.outPrime ? s.name + "'" : s.name);
}

static void checkSup(const Stmt& s, CheckCtx& c) {
    if (!c.defined.empty() && !c.defined.count(s.name))
        c.warn(s.line, "sup « " + s.name + " » : variable jamais affectée dans ce code");
}

static void checkSend(const Stmt& s, CheckCtx& c) {
    /* Gwenaël, 02/12 : « to network » n'existe pas (erreur de la page Notion) :
       send sans « to » envoie déjà à tout le réseau. */
    static const std::regex toNetwork(R"(\s+to\s+network\s*$)", std::regex::icase);
    if (std::regex_search(s.exprSrc, toNetwork)) {
        c.error(s.line, "« to network » n'existe pas : écris send sans « to » pour envoyer à tout le réseau");
        return;
    }
    c.checkCond(s.exprSrc, s.line);
    if (s.target != "network" && !isIpLike(s.target))
        c.error(s.line, "Destinataire « " + s.target + " » invalide (attendu : computer ou une adresse chiffrée)");
}

static void checkReceiveOnly(const Stmt& s, CheckCtx& c) {
    for (const auto& type : s.types)
        if (type != "message" && type != "alert" && type != "approb")
            c.warn(s.line, "Type de message « " + type + " » inconnu — attendus : message, alert, approb");
}

/* Découpe une condition d'attente sur and / or (niveau 0, mots entiers). */
static std::vector<std::string> splitBoolAtoms(const std::string& src) {
    std::vector<std::string> parts;
    std::string cur;
    int depth = 0; bool inString = false;
    auto isWordChar = [](char ch) { return std::isalnum((unsigned char)ch) || ch == '_'; };
    for (size_t i = 0; i < src.size(); ++i) {
        const char ch = src[i];
        if (ch == '"') inString = !inString;
        else if (!inString) {
            if (ch == '(') depth += 1;
            else if (ch == ')') depth -= 1;
            if (depth == 0 && std::isalpha((unsigned char)ch) && (i == 0 || !isWordChar(src[i - 1]))) {
                size_t len = 0;
                if (src.compare(i, 3, "and") == 0) len = 3;
                else if (src.compare(i, 2, "or") == 0) len = 2;
                if (len && (i + len >= src.size() || !isWordChar(src[i + len]))) {
                    parts.push_back(trimText(cur));
                    cur.clear();
                    i += len - 1;
                    continue;
                }
            }
        }
        cur += ch;
    }
    parts.push_back(trimText(cur));
    return parts;
}

/* Retire UNE paire de parenthèses qui entoure tout l'atome : « (temp=650) » → « temp=650 ». */
static std::string stripOuterParens(const std::string& t) {
    if (t.size() < 2 || t.front() != '(' || t.back() != ')') return t;
    int depth = 0; bool inString = false;
    for (size_t i = 0; i < t.size(); ++i) {
        const char ch = t[i];
        if (ch == '"') inString = !inString;
        else if (!inString) {
            if (ch == '(') ++depth;
            else if (ch == ')') { --depth; if (depth == 0 && i + 1 < t.size()) return t; }
        }
    }
    return t.substr(1, t.size() - 2);
}

static void checkWait(const Stmt& s, CheckCtx& c) {
    if (s.durTicks >= 0.0 || s.condSrc.empty()) return;
    static const std::regex timeAtom(R"(^time\s*(=>|>=|<=|=<|=|==|!=|<|>)\s*(?:\(\s*([\d.]+)\s*\)|([\d.]+))$)");
    static const std::regex alertAtom(R"(^(alert|message)\s+from\s+([\d.]+)$)", std::regex::icase);
    for (const auto& atom : splitBoolAtoms(s.condSrc)) {
        const std::string t = trimText(atom);
        if (std::regex_match(t, timeAtom) || std::regex_match(t, alertAtom)) continue;
        if (isBareComparator(t)) {
            c.error(s.line, "wait(…) avec un comparateur nu : écrivez la comparaison complète (wait(temp=650))");
            continue;
        }
        c.checkCond(stripOuterParens(t), s.line);
    }
    if (!s.suffix.empty() && s.condSrc.find('=') == std::string::npos)
        c.warn(s.line, "Suffix « " + s.suffix + " » sans égalité — comparateur inchangé");
}

static void checkInLoop(const Stmt& s, CheckCtx& c) {
    if (c.insideLoop()) return;
    const char* word = s.kind == Kind::Continue ? "continue" : s.kind == Kind::Pause ? "pause" : s.kind == Kind::Resume ? "resume" : "break";
    c.error(s.line, std::string(word) + " en dehors d’une boucle");
}

static void checkReturn(const Stmt& s, CheckCtx& c) {
    if (!c.insideCommand()) c.error(s.line, "return en dehors d’une commande personnalisée");
    if (!s.exprSrc.empty()) c.checkCond(s.exprSrc, s.line);
}

static void checkCreate(const Stmt& s, CheckCtx& c) {
    auto it = c.commandDefs.find(s.name);
    const std::vector<std::string>& params = it != c.commandDefs.end() ? it->second : s.params;
    for (const auto& p : params) c.defined.insert(p);
    pushFrame(c, s, FrameKind::Command);
}

static void checkCall(const Stmt& s, CheckCtx& c) {
    auto it = c.commandDefs.find(s.name);
    if (it == c.commandDefs.end()) {
        c.error(s.line, "Commande personnalisée « " + s.name + " » inconnue (create command attendu)");
        return;
    }
    const auto& params = it->second;
    if (s.argsSrc.size() != params.size()) {
        const long missing = std::max(0L, (long)params.size() - (long)s.argsSrc.size());
        const long extra = std::max(0L, (long)s.argsSrc.size() - (long)params.size());
        if (missing) c.error(s.line, "Commande « " + s.name + " » : " + std::to_string(missing) + " paramètre(s) obligatoire(s) manquant(s)");
        if (extra) c.error(s.line, "Commande « " + s.name + " » : " + std::to_string(extra) + " paramètre(s) en trop (aucun défaut)");
    }
    for (const auto& arg : s.argsSrc) c.checkExpr(arg, s.line);
}

static void checkApprob(const Stmt& s, CheckCtx& c) {
    if (s.action.empty()) c.error(s.line, "approb exige une action à transmettre");
}

static void checkConfirm(const Stmt& s, CheckCtx& c) { pushFrame(c, s, FrameKind::Confirm); }

/* ════════════════════ exec : actions des commandes simples ════════════════════
   Les structures (boucles, if, wait, confirm, appels…) sont exécutées par le cœur
   du moteur (interpreter.cpp) ; leur « exec » vaut nullptr dans la table. */

static void execCheck(const Stmt& s, RuntimeState& st) {
    st.pendingCheck = std::make_pair(s.left, s.right);
    if (st.wantsEvents()) st.evt(EngineEvent{ "check", s.line, "", 0, { { "left", s.left }, { "right", s.right } } });
}

static void execAssign(const Stmt& s, RuntimeState& st) {
    Value value = evaluate(s.exprSrc, st);
    if (st.err) return;
    st.vars[s.name] = value;
    if (isMachineName(st, s.name)) st.machines[s.name] = valueToText(value);   // moteur lisible comme variable (spec S12)
    ++st.effectCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "set", s.line, "", 0, { { "name", s.name }, { "value", valueToText(value) } } });
}

static void execSup(const Stmt& s, RuntimeState& st) {
    st.vars[s.name] = std::nullopt;   // la variable existe toujours
    st.emit("dim", "[variable] " + s.name + " — valeur supprimée (la variable existe toujours)");
    if (st.wantsEvents()) st.evt(EngineEvent{ "sup", s.line, "", 0, { { "name", s.name } } });
}

static void execAsk(const Stmt& s, RuntimeState& st) {
    const bool game = st.gameSensors.count(s.name) != 0;   // 0.17 : capteur posé dans l'atelier
    if (!isSensorName(s.name) && !game) {   // la vérification l'a déjà refusé ; jamais de valeur inventée
        st.fail("Composant « " + s.name + " » inconnu — composants lisibles : " + sensorList(st.gameSensors), s.line);
        return;
    }
    double value = 0.0;
    if (st.testMode && !game) value = readSensor(st.sensors, s.name, st.seed);   // TEST : sonde simulée (dérive)
    else if (st.testMode) value = round2(st.sensors.values[s.name]);   // TEST : la valeur au hangar, donnée par le jeu
    else {
        /* En vrai : la valeur donnée par le jeu (update_inputs), sans rien inventer. */
        auto it = st.sensors.values.find(s.name);
        if (it == st.sensors.values.end()) {
            st.fail("Composant « " + s.name + " » indisponible : le jeu ne donne pas sa valeur", s.line);
            return;
        }
        value = round2(it->second);
    }
    auto old = st.vars.find(s.name);
    if (old != st.vars.end() && old->second.has_value()) st.vars["last_" + s.name] = *old->second;
    else st.vars["last_" + s.name] = Value{ value };   // premier ask : pas de fausse alerte
    st.vars[s.name] = Value{ value };
    ++st.effectCount;
    /* En TEST, une sonde est simulée : l'écran le dit (étape D). Le joystick (x, y) vient toujours de l'hôte. */
    const bool simulated = st.testMode && !game && s.name != "x" && s.name != "y";
    st.emit("dim", "[sonde] " + s.name + " ← " + formatSensor(s.name, value) + (simulated ? " (simulée)" : (st.testMode && game ? " (au hangar)" : "")));
    if (st.wantsEvents()) st.evt(EngineEvent{ "ask", s.line, "", 0, { { "name", s.name }, { "value", valueToText(Value{ value }) } } });
}

static void setMachine(const Stmt& s, RuntimeState& st, bool on) {
    if (!deviceGiven(s, st, s.machine)) return;
    st.machines[s.machine] = on ? "on" : "off";
    st.emit("machine", upperText(s.machine) + (on ? " → START" : " → STOP"));
    ++st.effectCount; ++st.obsCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "machine", s.line, "", 0, { { "machine", s.machine }, { "action", on ? "start" : "stop" } } });
}
static void execStart(const Stmt& s, RuntimeState& st) { setMachine(s, st, true); }
static void execStop(const Stmt& s, RuntimeState& st) { setMachine(s, st, false); }

static void execStartState(const Stmt& s, RuntimeState& st) {
    const Value v = evaluate(s.exprSrc, st);
    if (st.err) return;
    const std::string state = valueToText(v);
    if (state != "on" && state != "off") {
        st.fail("start (état) attend on ou off, reçu « " + state + " »", s.line);
        return;
    }
    setMachine(s, st, state == "on");
}

static void execPut(const Stmt& s, RuntimeState& st) {
    if (!deviceGiven(s, st, s.machine)) return;
    Value value = evaluate(s.exprSrc, st);
    if (st.err) return;
    /* put power(<appareil>) to (<n>) : la puissance demandée devient celle de l'appareil (lue par le jeu comme
       x% power) — 05/12/2026 : avant, elle n'était qu'écrite au journal et le jeu poussait toujours à fond. */
    if (lowerText(s.name) == "power" && isNumber(value)) {
        double w = asNumber(value);
        if (!(w >= 0.0)) w = 0.0;   /* négatif ou NaN : 0 (un moteur ne tire pas) */
        st.powers[s.machine] = round2(w);
    }
    st.emit("machine", "PUT " + s.machine + " ← " + valueToText(value));
    ++st.effectCount; ++st.obsCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "machine", s.line, "", 0, { { "machine", s.machine }, { "action", "put" }, { "value", valueToText(value) } } });
}

static void execPower(const Stmt& s, RuntimeState& st) {
    /* x% / y% power <cible> (<sortie'>) — proportionnelle : |axe|/1000 × nominale */
    if (!deviceGiven(s, st, s.machine)) return;
    double axis = 0.0;
    auto it = st.sensors.values.find(s.axis);
    if (it != st.sensors.values.end()) axis = it->second;
    double nominal = 0.0;
    if (!nominalOf(st, s.machine, nominal)) {
        st.fail("Appareil « " + s.machine + " » : sa puissance nominale n'est pas donnée par le jeu", s.line);
        return;
    }
    /* TEST sans nominale du jeu : 2000 par défaut — l'écran le dit une fois par appareil (étape D) */
    if (st.testMode && !st.nominalPower.count(s.machine) && !st.nominalPower.count("*")
        && st.defaultNominalNoticed.insert(s.machine).second)
        st.emit("dim", "[TEST] « " + s.machine + " » : puissance nominale du jeu absente, " + numberToText(nominal) + " prise par défaut (TEST seulement)");
    const double eff = round2(nominal * std::fabs(axis) / 1000.0);
    st.powers[s.machine] = eff;
    st.emit("machine", upperText(s.machine) + " → POWER " + numberToText(eff));
    ++st.effectCount; ++st.obsCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "machine", s.line, "", 0, { { "machine", s.machine }, { "action", "power" }, { "value", numberToText(eff) } } });
    /* portée prime : x′ = valeur calculée (lisible ensuite, comme après une commande) */
    std::unordered_map<std::string, Value> prime;
    if (st.primeScope.has_value()) prime = *st.primeScope;
    prime[s.name] = Value{ eff };
    st.primeScope = std::move(prime);
    if (!s.outPrime) st.vars[s.name] = Value{ eff };
}

static void execSend(const Stmt& s, RuntimeState& st) {
    const bool isRespond = s.kind == Kind::Respond;
    const bool isReply   = s.kind == Kind::Reply;
    const Value v = evaluate(s.exprSrc, st);
    if (st.err) return;
    const std::string text = valueToText(v);
    std::string target = isRespond ? "network" : (!s.target.empty() ? s.target : "network");
    if (isReply) {
        if (st.lastReceived.has_value() && !st.lastReceived->from.empty()) target = st.lastReceived->from;
        else st.emit("warn", "reply sans message reçu — diffusion à tout le réseau");
    }
    const std::string type = (isRespond || isReply) ? "message" : (s.type.empty() ? "message" : s.type);
    const std::string targetLabel = target == "network" ? "réseau (diffusion)" : target;
    st.emit("tx", st.localIp + " → " + targetLabel + " : « " + text + " » (" + type + ")");
    ++st.outputs; ++st.effectCount; ++st.obsCount;
    /* « frequency (n) » : le moteur pas à pas renvoie ce message tous les n ticks (executor.cpp). */
    if (st.wantsEvents()) st.evt(EngineEvent{ "send", s.line, text, 0, { { "message", text }, { "to", target }, { "messageType", type } } });
    st.outbox.push_back(OutMessage{ type, target, text, s.line, 0 });   // le réseau le remet après le tick (étape D)
}

static void execReceive(const Stmt& s, RuntimeState& st) {
    std::vector<std::string> types;
    if (s.kind == Kind::ReceiveOnly) types = s.types;
    const std::string from = s.kind == Kind::ReceiveOnly ? s.from : std::string();
    std::vector<Message> matches, discardedList;
    for (const auto& m : st.inbox) {
        bool typeOk = types.empty();
        if (!typeOk) for (const auto& t : types) if (t == m.type) { typeOk = true; break; }
        bool fromOk = from.empty() || m.from == from;
        if (typeOk && fromOk) matches.push_back(m); else discardedList.push_back(m);
    }
    const size_t discarded = discardedList.size();
    if (discarded) st.emit("dim", "[réseau] " + std::to_string(discarded) + " message(s) hors filtre ignoré(s) (non conservés)");
    st.inbox.clear();   // reçoit = consomme (spec §5)
    if (matches.empty()) {
        if (!discarded) {
            std::string suffix;
            if (!types.empty()) { suffix = " (filtre : "; for (size_t k = 0; k < types.size(); ++k) { if (k) suffix += ", "; suffix += types[k]; } suffix += ")"; }
            st.emit("dim", "[réseau] aucun message" + suffix + " — boîte de réception vide");
        }
        return;
    }
    st.lastReceived = matches.back();
    st.lastReceivedUsed = false;   // un nouveau message : if message approb peut y répondre une fois
    std::string suffix = matches.size() > 1 ? " (+" + std::to_string(matches.size() - 1) + " omis)" : "";
    st.emit("tx", "[réseau] ← " + st.lastReceived->type + " de " + st.lastReceived->from + " : « " + st.lastReceived->text + " »" + suffix);
    if (st.wantsEvents()) st.evt(EngineEvent{ "recv", s.line, st.lastReceived->text, 0,
        { { "message", st.lastReceived->text }, { "from", st.lastReceived->from }, { "messageType", st.lastReceived->type } } });
}

static void execUnwait(const Stmt& s, RuntimeState& st) {
    if (s.index == 0) {   /* unwait seul : annule l'attente en cours (Gwenaël, 29/11) */
        if (st.activeWait && !st.activeWait->cancelled) {
            ++st.obsCount;   // une annulation effective EST l'effet recherché
            st.activeWait->cancelled = true;
            st.emit("dim", "[attente] unwait — attente en cours annulée");
        } else {
            st.emit("dim", "[attente] unwait — aucune attente en cours (aucun effet)");
        }
        return;
    }
    if (st.activeWait && st.activeWait->pos == s.index && !st.activeWait->cancelled) ++st.obsCount;
    if (st.activeWait && st.activeWait->pos == s.index) {
        st.activeWait->cancelled = true;
        st.emit("dim", "[attente] unwait \"" + std::to_string(s.index) + "\" — attente annulée");
    } else {
        st.emit("dim", "[attente] unwait \"" + std::to_string(s.index) + "\" — aucun effet (attente terminée ou numéro inexistant)");
    }
}

static void execPause(const Stmt&, RuntimeState& st) {
    for (auto it = st.loopStack.rbegin(); it != st.loopStack.rend(); ++it) if (!it->paused) { it->paused = true; break; }
}
static void execResume(const Stmt&, RuntimeState& st) {
    for (auto it = st.loopStack.rbegin(); it != st.loopStack.rend(); ++it) if (it->paused) { it->paused = false; break; }
}

static void execApprob(const Stmt& s, RuntimeState& st) {
    const std::string action = normalizeText(s.action);
    ApprobRecord record;
    record.id = (int)st.approbs.size() + 1;
    record.action = action; record.target = s.target; record.tick = st.ticks; record.resolved = false;
    record.sentAt = -1;   // posé par le réseau quand la demande part (étape D) ; seul, toute réponse compte
    st.approbs.push_back(record);
    st.pendingApprobs.push_back(record);
    st.log.push_back({ st.ticks, "demande approb envoyée : " + action });
    const std::string targetLabel = s.target == "network" ? "réseau (diffusion)" : s.target;
    st.emit("tx", st.localIp + " → " + targetLabel + " : « approb " + action + " » (message)");
    ++st.outputs; ++st.effectCount; ++st.obsCount;
    /* La demande est transmise comme un message (§12) : le destinataire filtre sur « message » */
    if (st.wantsEvents()) st.evt(EngineEvent{ "send", s.line, "approb " + action, 0,
        { { "message", "approb " + action }, { "to", s.target }, { "messageType", "message" }, { "approb", std::to_string(record.id) } } });
    st.outbox.push_back(OutMessage{ "message", s.target, "approb " + action, s.line, record.id });
}

static void execLog(const Stmt& s, RuntimeState& st) {
    const Value v = evaluate(s.exprSrc, st);
    if (st.err) return;
    const std::string text = valueToText(v);
    st.log.push_back({ st.ticks, text });
    ++st.effectCount; ++st.obsCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "log", s.line, text, 0, { { "text", text } } });
}

static void execShowLog(const Stmt&, RuntimeState& st) {
    if (st.log.empty()) { st.emit("out", "[journal] vide"); return; }
    int i = 0;
    for (const auto& entry : st.log)
        st.emit("out", "[log #" + std::to_string(++i) + "] (tick " + std::to_string(entry.tick) + ") " + entry.text);
}

static void execClearLog(const Stmt&, RuntimeState& st) {
    st.log.clear();
    st.emit("dim", "[journal] activité effacée");
}

static void execClearScreen(const Stmt& s, RuntimeState& st) {
    if (st.onClearScreen) st.onClearScreen();
    if (st.wantsEvents()) st.evt(EngineEvent{ "clear-screen", s.line, "", 0, {} });
    st.emit("dim", "(écran effacé)");
    ++st.obsCount;
}

static void execShow(const Stmt& s, RuntimeState& st) {
    Value raw = evaluate(s.exprSrc, st);
    if (st.err) return;
    ++st.outputs;
    const std::string text = formatShow(s.exprSrc, raw);
    st.emit("out", "[sortie] " + text);
    ++st.effectCount; ++st.obsCount;
    if (st.wantsEvents()) st.evt(EngineEvent{ "show", s.line, text, 0, { { "expr", s.exprSrc }, { "value", valueToText(raw) }, { "text", text } } });
}

/* ════════════════════ LA TABLE ════════════════════
   Colonnes : id, sorte, forme, majuscules indifférentes, structure (avant « then »), fill,
              début de ligne fautive, message d'erreur, groupe, mots colorés, forme d'aide,
              aide, exemple, bloc attendu dessous, check, exec. */

#define CD CommandDef
const std::vector<CommandDef>& commandTable() {
    using F = Family;
    static const std::vector<CommandDef> T = {
    /* ── Boucles (lues avant le « then » de tête) ── */
    CD{ "always", Kind::Always, R"(always\s+repeat)", true, true, nullptr, nullptr, nullptr,
        F::Boucle, "always repeat", "always repeat", "Répète le bloc indenté dessous sans fin, à la cadence des ticks du jeu.",
        "always repeat\n    ask temp\n    show temp", true, checkAlways, nullptr },
    CD{ "always-frequency", Kind::Always, R"(^always\s+repeat\s+frequency\s*\(\s*(\d+)\s*\)$)", true, true, fillAlwaysFreq,
        R"(^always\b)", "Syntaxe : always repeat [frequency(n)]",
        F::Boucle, "always repeat frequency", "always repeat frequency (n)", "Répète le bloc dessous tous les n ticks.",
        "always repeat frequency (12)\n    ask temp", true, checkAlways, nullptr },
    CD{ "repeat", Kind::Repeat, R"(^repeat\s*\(\s*(\d+)\s*\)$)", true, true, fillRepeat,
        R"(^repeat\b)", "Syntaxe : repeat (10)",
        F::Boucle, "repeat", "repeat (n)", "Répète le bloc dessous exactement n fois (1 à 1000), puis continue après.",
        "repeat (10)\n    ask temp", true, checkRepeat, nullptr },
    CD{ "while-pressed", Kind::While, R"(^while\s+\"([^\"]+)\"\s+pressed$)", true, true, fillWhileKey, nullptr, nullptr,
        F::Boucle, "while pressed", "while \"c\" pressed", "Répète le bloc dessous tant que la touche est maintenue.",
        "while \"c\" pressed\n    ask temp\n    show temp", true, checkWhile, nullptr },
    CD{ "while", Kind::While, R"(^while\s+(.+)$)", true, true, fillCond,
        R"(^while\b)", "Syntaxe : while <condition>  ou  while \"c\" pressed",
        F::Boucle, "while", "while <condition>", "Répète le bloc dessous tant que la condition est vraie ; un else après s'exécute une fois à la sortie.",
        "while temp =< 650\n    wait (12)", true, checkWhile, nullptr },
    /* ── Conditions ── */
    CD{ "if", Kind::If, R"(^if\s+(.+)$)", true, true, fillCond, nullptr, nullptr,
        F::Condition, "if", "if <condition>", "Évalue une condition ; l'action suit sur la ligne then ou dans le bloc dessous.",
        "if temp > 650\nthen stop engine", true, checkIf, nullptr },
    CD{ "else-if", Kind::ElseIf, R"(^else\s+if\s+(.+)$)", true, true, fillCond, nullptr, nullptr,
        F::Condition, "else if", "else if <condition>", "Condition suivante, essayée si la précédente est fausse.",
        "else if temp > 640\nthen start cooler", true, checkIf, nullptr },
    CD{ "else", Kind::Else, R"(^else$)", true, true, nullptr, nullptr, nullptr,
        F::Condition, "else", "else", "Branche exécutée si la condition est fausse (aussi après while et confirm).",
        "else\n    send \"SAME\"", true, checkElse, nullptr },
    CD{ "then", Kind::Then, R"(^then$)", true, true, nullptr, nullptr, nullptr,
        F::Condition, "then", "then <action>", "Introduit l'action à faire quand la condition est vraie.",
        "if dif\nthen send temp to computer", false, nullptr, nullptr },
    /* ── Lignes qui peuvent commencer par « then » ── */
    CD{ "check", Kind::Check, R"(^check\s+(.+)$)", true, false, fillCheck, nullptr, nullptr,
        F::Condition, "check dif", "check a/b", "Compare deux valeurs ; le if juste après utilise le résultat (if dif, if =, if >…).",
        "check temp/last_temp\nif dif\nthen send temp to computer", false, checkCheck, execCheck },
    CD{ "stop-repeat", Kind::Break, R"(^stop\s+repeat$)", true, false, nullptr, nullptr, nullptr,
        F::Boucle, "stop repeat", "stop repeat", "Arrête uniquement la boucle où se trouve la ligne.",
        "stop repeat", false, checkInLoop, nullptr },
    CD{ "ask", Kind::Ask, R"(^ask\s+(.+)$)", false, false, fillAskName,
        R"(^ask\b)", "Syntaxe : ask <composant>",
        F::Donnee, "ask", "ask <composant>", "Lit un composant (temp, pressure, fuel, hull, o2, motion, voltage, x, y, et les capteurs posés dans l'atelier : radar1, accel1_x…) ; garde aussi l'ancienne valeur dans last_<nom>.",
        "ask temp", false, checkAsk, execAsk },
    CD{ "start", Kind::Start, R"(^start\s+(.+)$)", false, false, fillMachine, nullptr, nullptr,
        F::Appareil, "start", "start <appareil>", "Démarre (allume) un appareil. Le nom peut avoir plusieurs mots : start engine 2.",
        "start engine 2", false, checkKnownMachine, execStart },
    CD{ "stop", Kind::Stop, R"(^stop\s+(.+)$)", false, false, fillMachine,
        R"(^(start|stop)\b)", "Syntaxe : start <machine> | stop <machine>",
        F::Appareil, "stop", "stop <appareil>", "Arrête (éteint) un appareil.",
        "stop engine 2", false, checkKnownMachine, execStop },
    CD{ "put", Kind::Put, R"(^put\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s+to\s+\(([^)]*)\)\s*$)", false, false, fillPutProp, nullptr, nullptr,
        F::Appareil, "put to", "put <propriété>(<appareil>) to (<valeur>)", "Donne une valeur à une propriété d'un appareil.",
        "put power(engine) to (3000)", false, checkPut, execPut },
    CD{ "x% power", Kind::Power, R"(^([xXyY])%\s+power\s+(.+?)\s*\(\s*([A-Za-z_]\w*)(')?\s*\)\s*$)", true, false, fillPower,
        R"(^[xXyY]\s*%\s*power\b)", "Syntaxe : x% power <appareil> (<sortie′>) — ex. x% power engine(x′)",
        F::Appareil, "power", "x% power <appareil> (x') / y% power <appareil> (y')",
        "Règle la puissance de l'appareil nommé selon le joystick : nominale × |axe| / 1000 ; x' reçoit la puissance calculée. Les autres appareils ne bougent pas.",
        "ask x\nif x < 0\nthen x% power engine 2 (x')", false, checkPower, execPower },
    CD{ "put-target", Kind::Put, R"(^put\s+(.+?)\s+to\s+\(([^)]*)\)\s*$)", false, false, fillPutGeneric,
        R"(^put\b)", "Syntaxe : put <prop>(<cible>) to (<valeur>)",
        F::Appareil, "put to", "put <cible> to (<valeur>)", "Donne une valeur à une cible.",
        "put engine to (3000)", false, checkPut, execPut },
    CD{ "sup", Kind::Sup, R"(^sup\s+([A-Za-z_]\w*)$)", false, false, fillName,
        R"(^sup\b)", "Syntaxe : sup <variable>",
        F::Donnee, "sup", "sup <variable>", "Efface la valeur d'une variable ; la variable existe toujours.",
        "sup last_temp", false, checkSup, execSup },
    /* ── Réseau ── */
    CD{ "alert-to", Kind::Send, R"(^alert\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$)", true, false, fillAlertTo, nullptr, nullptr,
        F::Reseau, "alert to", "alert to <ip>", "Envoie une alerte vide à une adresse.",
        "alert to 166.016.016", false, checkSend, execSend },
    CD{ "send", Kind::Send, R"(^(send|message|alert)\s+(.+)$)", true, false, fillSend, nullptr, nullptr,
        F::Reseau, "send message alert to frequency computer", "send <valeur> [to <ip>] [frequency (n)]",
        "Envoie une donnée (message normal) ; message = normal, alert = prioritaire. Sans « to », tout le réseau la voit. Avec frequency (n), le message est renvoyé tous les n ticks pendant que le programme continue, tant que la boucle qui contient la ligne tourne (jusqu'au STOP au niveau principal).",
        "send \"RAS\" to 166.016.016 frequency(12)", false, checkSend, execSend },
    CD{ "send-empty", Kind::Bad, R"(^(send|message|alert)$)", true, false, fillSendEmpty, nullptr, nullptr,
        F::Reseau, "send message alert", "send <valeur>", "Un envoi a toujours besoin d'un texte ou d'une valeur.",
        "send temp", false, nullptr, nullptr },
    CD{ "send-bad", Kind::Bad, R"(^(send|message|alert)\b.*$)", true, false, fillSendBad, nullptr, nullptr,
        F::Reseau, "send message alert", "send <valeur> [to <ip>]", "Forme d'envoi mal écrite.",
        "send \"RAS\"", false, nullptr, nullptr },
    CD{ "respond", Kind::Respond, R"(^respond\s*(.*)$)", true, false, fillReplyText, nullptr, nullptr,
        F::Reseau, "respond", "respond <valeur>", "Envoie à tout le monde sur le réseau.",
        "respond \"BALISE\"", false, checkExprOnly, execSend },
    CD{ "reply", Kind::Reply, R"(^reply\s*(.*)$)", true, false, fillReplyText, nullptr, nullptr,
        F::Reseau, "reply", "reply <valeur>", "Répond seulement à l'expéditeur du dernier message reçu.",
        "reply \"DONE\"", false, checkExprOnly, execSend },
    CD{ "receive", Kind::Receive, R"(^receive$)", true, false, nullptr, nullptr, nullptr,
        F::Reseau, "receive", "receive", "Reçoit les messages arrivés.",
        "receive", false, nullptr, execReceive },
    CD{ "receive-only", Kind::ReceiveOnly, R"(^receive\s+only\s+wtd\s*\(\s*([^)]*)\s*\)(?:\s+from\s*\(\s*([\d.]+)\s*\))?\s*$)", true, false, fillReceiveOnly,
        R"(^receive\b)", "Syntaxe : receive [only wtd (message, alert) [from (ip)]]",
        F::Reseau, "receive only wtd from", "receive only wtd (<types>) [from (<ip>)]",
        "Ne garde que les types demandés (message, alert, approb) ; les autres sont jetés.",
        "receive only wtd (alert, message) from (192.168.1.10)", false, checkReceiveOnly, execReceive },
    /* ── Attentes ── */
    CD{ "wait-ticks", Kind::Wait, R"(^wait\s*\(\s*(\d+(?:\.\d+)?)\s*\)\s*$)", true, false, fillWaitTicks, nullptr, nullptr,
        F::Attente, "wait", "wait (n)", "Attend n ticks.",
        "wait (120)", false, checkWait, nullptr },
    CD{ "wait", Kind::Wait, R"(^wait\b.*$)", true, false, fillWaitCond, nullptr, nullptr,
        F::Attente, "wait", "wait (<condition>) [+ ou -]",
        "Attend que la condition soit vraie (= exact, + : au moins, - : au plus) ; les if juste dessous peuvent l'interrompre.",
        "wait(temp=650)+\nif alert from 166.016.016\nthen unwait", false, checkWait, nullptr },
    CD{ "unwait-n", Kind::Unwait, R"(^unwait\s+\"(\d+)\"$)", false, false, fillUnwaitN, nullptr, nullptr,
        F::Attente, "unwait", "unwait \"n\"", "Annule le n-ième wait de la boucle (compté de haut en bas) ; sans effet s'il est fini.",
        "unwait \"2\"", false, nullptr, execUnwait },
    CD{ "unwait", Kind::Unwait, R"(^unwait$)", false, false, fillUnwaitCurrent,
        R"(^unwait\b)", "Syntaxe : unwait  ou  unwait \"2\"",
        F::Attente, "unwait", "unwait", "Annule l'attente en cours.",
        "wait(temp=650)\nif time =< (152)\nthen unwait", false, nullptr, execUnwait },
    /* ── Boucles : sortie, pause ── */
    CD{ "break", Kind::Break, R"(^break$)", true, false, nullptr, nullptr, nullptr,
        F::Boucle, "break", "break", "Quitte tout de suite la boucle actuelle (pas les boucles parentes).",
        "break", false, checkInLoop, nullptr },
    CD{ "continue", Kind::Continue, R"(^continue$)", true, false, nullptr, nullptr, nullptr,
        F::Boucle, "continue", "continue", "Passe tout de suite au tour suivant de la boucle.",
        "continue", false, checkInLoop, nullptr },
    CD{ "pause", Kind::Pause, R"(^pause$)", true, false, nullptr, nullptr, nullptr,
        F::Boucle, "pause", "pause", "Met en pause la boucle concernée.",
        "pause", false, checkInLoop, execPause },
    CD{ "resume", Kind::Resume, R"(^resume$)", true, false, nullptr, nullptr, nullptr,
        F::Boucle, "resume", "resume", "Reprend une boucle mise en pause.",
        "resume", false, checkInLoop, execResume },
    /* ── Commandes personnalisées ── */
    CD{ "return", Kind::Return, R"(^return\s+(.+)$)", true, false, fillReturn, nullptr, nullptr,
        F::Commande, "return", "return <valeur>", "Renvoie une valeur depuis une commande personnalisée vers l'endroit de l'appel.",
        "return temp", false, checkReturn, nullptr },
    CD{ "return-bare", Kind::Return, R"(^return$)", true, false, fillReturnBare, nullptr, nullptr,
        F::Commande, "return", "return", "Quitte la commande personnalisée (renvoie 0).",
        "return", false, checkReturn, nullptr },
    CD{ "create-command", Kind::CreateCommand, R"(^create\s+command\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s*$)", true, false, fillCreate,
        R"(^create\b)", "Syntaxe : create command nom (paramètres)",
        F::Commande, "create command", "create command <nom> (<paramètres>)",
        "Définit un groupe d'instructions réutilisable ; tous les paramètres sont obligatoires, sans valeur par défaut.",
        "create command start_engine (state, power)\n    engine = start (state)\n    put power(engine) to (power)", true, checkCreate, nullptr },
    /* ── Demandes à un autre ordinateur ── */
    CD{ "approb", Kind::Approb, R"(^approb\s+(.+)$)", true, false, fillApprob,
        R"(^approb\b)", "Syntaxe : approb <action> [to <ip>]",
        F::Reseau, "approb to", "approb <action> [to <ip>]", "Demande à un ordinateur distant de faire une action ; la demande part comme un message.",
        "approb engine = on to 166.016.002", false, checkApprob, execApprob },
    CD{ "confirm-n", Kind::Confirm, R"(^confirm\s*\(\s*(\d+)\s*\)\s*$)", true, false, fillConfirmN, nullptr, nullptr,
        F::Reseau, "confirm", "confirm (n)", "Attend au plus n ticks la confirmation du dernier approb (la réponse de l'ordinateur à qui la demande a été envoyée) ; un else au même niveau s'exécute si rien n'arrive. La suite du programme s'écrit au même niveau que confirm.",
        "confirm (150)\nelse\n    send \"NO RESPONSE\"", false, checkConfirm, nullptr },
    CD{ "confirm", Kind::Confirm, R"(^confirm$)", true, false, fillConfirmBare,
        R"(^confirm\b)", "Syntaxe : confirm [(150)]",
        F::Reseau, "confirm", "confirm", "Attend sans limite la confirmation du dernier approb (la réponse de l'ordinateur à qui la demande a été envoyée).",
        "confirm", false, checkConfirm, nullptr },
    /* ── Écran et journal ── */
    CD{ "show-log", Kind::ShowLog, R"(^show\s+log$)", true, false, nullptr, nullptr, nullptr,
        F::Ecran, "show log", "show log", "Affiche le journal d'activité (sans l'effacer).",
        "show log", false, nullptr, execShowLog },
    CD{ "clear-log", Kind::ClearLog, R"(^clear\s+log$)", true, false, nullptr, nullptr, nullptr,
        F::Ecran, "clear log", "clear log", "Efface le journal d'activité.",
        "clear log", false, nullptr, execClearLog },
    CD{ "clear-screen", Kind::ClearScreen, R"(^clear\s+screen$)", true, false, nullptr, nullptr, nullptr,
        F::Ecran, "clear screen", "clear screen", "Efface l'écran du PC (pas les variables, pas le journal).",
        "clear screen", false, nullptr, execClearScreen },
    CD{ "log", Kind::Log, R"(^log\s+(.+)$)", true, false, fillExpr,
        R"(^log$)", "Syntaxe : log \"texte\" | log <variable>",
        F::Ecran, "log", "log <texte ou valeur>", "Écrit un événement ou une valeur dans le journal du PC.",
        "log \"Moteur arrêté\"", false, checkExprOnly, execLog },
    CD{ "show", Kind::Show, R"(^show\s+(.+)$)", true, false, fillExpr, nullptr, nullptr,
        F::Ecran, "show", "show <texte ou valeur>", "Affiche sur l'écran du PC qui exécute le programme (rien n'est envoyé).",
        "show \"temperature exterieur\"\nshow temp", false, checkExprOnly, execShow },
    /* ── Appareil allumé ou éteint selon une valeur (étape B : exemple Notion § 4) ── */
    CD{ "start-state", Kind::Effect, R"(^(.+?)\s*=\s*start\s*\(\s*(.*?)\s*\)\s*$)", false, false, fillStartState, nullptr, nullptr,
        F::Appareil, "start", "<appareil> = start (<état>)", "Allume (on) ou éteint (off) l'appareil selon l'état donné.",
        "create command start_engine (state, power)\n    engine = start (state)", false, checkStartState, execStartState },
    /* ── Variables et appels (sans mot de commande : en dernier) ── */
    CD{ "assign", Kind::Assign, R"(^([A-Za-z_]\w*)\s*=\s*(.+)$)", false, false, fillAssign, nullptr, nullptr,
        F::Donnee, "", "<nom> = <valeur>", "Donne une valeur à une variable (créée à la première affectation).",
        "seuil = 650", false, checkAssign, execAssign },
    CD{ "call", Kind::Call, R"(^([A-Za-z_]\w*)\s*\((.*)\)$)", false, false, fillCall, nullptr, nullptr,
        F::Commande, "", "<nom> (<valeurs>)", "Appelle une commande personnalisée avec tous ses paramètres.",
        "start_engine (on, 3000)", false, checkCall, nullptr },
    };
    return T;
}
#undef CD

const CommandDef* findCommand(const std::string& id) {
    for (const auto& d : commandTable()) if (id == d.id) return &d;
    return nullptr;
}

/* Expressions compilées une seule fois (std::regex coûte cher à construire). */
struct CompiledEntry { std::regex form; bool hasBad = false; std::regex bad; };
static const std::vector<CompiledEntry>& compiledTable() {
    static const std::vector<CompiledEntry> C = [] {
        std::vector<CompiledEntry> out;
        for (const auto& d : commandTable()) {
            const auto flags = d.icase ? (std::regex::ECMAScript | std::regex::icase) : std::regex::ECMAScript;
            CompiledEntry e{ std::regex(d.pattern, flags), d.badPrefix != nullptr, std::regex() };
            if (e.hasBad) e.bad = std::regex(d.badPrefix, flags);
            out.push_back(std::move(e));
        }
        return out;
    }();
    return C;
}

std::unique_ptr<Stmt> classifyLine(const std::string& text, int line) {
    static const std::regex thenPrefix(R"(^then\s+(.+)$)", std::regex::icase);
    const auto& table = commandTable();
    const auto& compiled = compiledTable();
    auto s = std::make_unique<Stmt>();
    s->line = line;
    s->text = text;

    std::string body = text;
    bool thenStripped = false;
    for (size_t i = 0; i < table.size(); ++i) {
        const CommandDef& d = table[i];
        if (!d.wholeLine && !thenStripped) {
            /* préfixe optionnel « then … » : les lignes suivantes se lisent sans lui */
            std::smatch tm;
            if (std::regex_match(text, tm, thenPrefix)) { body = trimText(tm[1].str()); s->thenWord = true; }
            thenStripped = true;
        }
        const std::string& subject = d.wholeLine ? text : body;
        std::smatch m;
        if (std::regex_match(subject, m, compiled[i].form)) {
            std::string bad;
            const Fill r = d.fill ? d.fill(*s, m, bad) : Fill::Ok;
            if (r == Fill::Ok) { s->kind = d.kind; s->cmd = &d; return s; }
            if (r == Fill::Bad) {
                s->kind = Kind::Bad; s->cmd = &d;
                s->badMessage = !bad.empty() ? bad : (d.badMessage ? d.badMessage : "Syntaxe invalide");
                return s;
            }
        }
        if (compiled[i].hasBad && std::regex_search(subject, compiled[i].bad)) {
            s->kind = Kind::Bad; s->cmd = &d; s->badMessage = d.badMessage;
            return s;
        }
    }
    s->kind = Kind::Unknown;
    s->condSrc = body;
    return s;
}

/* ════════════════════ pour l'éditeur ════════════════════ */

const char* familyName(Family f) {
    switch (f) {
        case Family::Condition: return "conditions";
        case Family::Boucle:    return "boucles";
        case Family::Donnee:    return "donnees";
        case Family::Appareil:  return "appareils";
        case Family::Reseau:    return "reseau";
        case Family::Attente:   return "attentes";
        case Family::Commande:  return "commandes";
        case Family::Ecran:     return "ecran";
    }
    return "?";
}
const char* familyLabel(Family f) {
    switch (f) {
        case Family::Condition: return "Conditions";
        case Family::Boucle:    return "Boucles et répétitions";
        case Family::Donnee:    return "Variables et composants";
        case Family::Appareil:  return "Appareils";
        case Family::Reseau:    return "Communication réseau";
        case Family::Attente:   return "Attentes et interruptions";
        case Family::Commande:  return "Commandes personnalisées";
        case Family::Ecran:     return "Écran et journal";
    }
    return "?";
}

const std::vector<std::string>& expressionKeywords() {
    static const std::vector<std::string> K = { "and", "or", "not", "btwn", "min", "max", "abs", "simp", "random", "time", "result" };
    return K;
}

static std::string jsonWords(const char* words) {
    std::string out = "[";
    std::string cur;
    bool first = true;
    for (const char* p = words; ; ++p) {
        if (*p == ' ' || *p == '\0') {
            if (!cur.empty()) { if (!first) out += ","; out += jsonString(cur); first = false; cur.clear(); }
            if (!*p) break;
        } else cur += *p;
    }
    return out + "]";
}

std::string commandsJson() {
    std::string out = "{\"commands\":[";
    bool first = true;
    for (const auto& d : commandTable()) {
        if (!first) out += ",";
        first = false;
        out += "{\"id\":" + jsonString(d.id)
            + ",\"family\":" + jsonString(familyName(d.family))
            + ",\"familyLabel\":" + jsonString(familyLabel(d.family))
            + ",\"words\":" + jsonWords(d.words)
            + ",\"syntax\":" + jsonString(d.syntax)
            + ",\"help\":" + jsonString(d.help)
            + ",\"example\":" + jsonString(d.example)
            + ",\"block\":" + (d.needsBody ? "true" : "false")
            + ",\"error\":" + (d.kind == Kind::Bad ? "true" : "false")
            + "}";
    }
    out += "],\"sensors\":[";
    for (size_t i = 0; i < SENSORS.size(); ++i) {
        if (i) out += ",";
        out += "{\"name\":" + jsonString(SENSORS[i].name) + ",\"unit\":" + jsonString(SENSORS[i].unit) + ",\"note\":" + jsonString(SENSORS[i].note) + "}";
    }
    out += "],\"machines\":[";
    for (size_t i = 0; i < MACHINES.size(); ++i) { if (i) out += ","; out += jsonString(MACHINES[i]); }
    out += "],\"keywords\":[";
    const auto& k = expressionKeywords();
    for (size_t i = 0; i < k.size(); ++i) { if (i) out += ","; out += jsonString(k[i]); }
    out += "],\"constants\":[\"on\",\"off\",\"true\",\"false\"]";
    out += ",\"comparators\":[\"=\",\"==\",\"dif\",\"!=\",\"<\",\">\",\"<=\",\">=\",\"=>\",\"=<\"]}";
    return out;
}

} // namespace hel
