/* analyzer.cpp — vérification d'un programme HEL-Lang (voir analyzer.hpp). */
#include "analyzer.hpp"
#include "commands.hpp"
#include "lexer.hpp"
#include "sensors.hpp"
#include "json.hpp"
#include <algorithm>
#include <regex>

namespace hel {

static bool frameIs(const Frame& f, std::initializer_list<FrameKind> kinds) {
    for (FrameKind k : kinds) if (f.kind == k) return true;
    return false;
}

bool CheckCtx::insideLoop() const {
    for (const auto& f : frames) if (frameIs(f, { FrameKind::Always, FrameKind::Repeat, FrameKind::While })) return true;
    return false;
}
bool CheckCtx::insideCommand() const {
    for (const auto& f : frames) if (f.kind == FrameKind::Command) return true;
    return false;
}

void CheckCtx::checkExpr(const std::string& expr, int line) {
    static const std::vector<std::string> constants = { "on", "off", "true", "false" };
    const Tokenized t = tokenizeExpr(expr);
    for (const auto& gap : t.bad) error(line, "Caractère invalide « " + gap + " » dans l'expression");
    const auto& keywords = expressionKeywords();
    for (const auto& tok : t.tokens) {
        if (tok.isNumber || tok.isString || tok.isPrime) continue;
        const char c = tok.value.empty() ? '\0' : tok.value[0];
        if (!(std::isalpha((unsigned char)c) || c == '_')) continue;   // opérateur
        const std::string& v = tok.value;
        if (std::find(keywords.begin(), keywords.end(), v) != keywords.end()) continue;
        if (std::find(constants.begin(), constants.end(), v) != constants.end()) continue;   // valeurs écrites en dur
        const bool isSensor = isSensorName(v);
        const bool isDefined = defined.count(v) != 0 || knownMachineSet.count(v) != 0;
        if (!isDefined && !isSensor && v != "dif")
            warn(line, "Variable « " + v + " » utilisée avant d'être définie");
        else if (isSensor && !isDefined)
            warn(line, "Sonde « " + v + " » lue sans « ask » préalable (valeur nominale en simulation)");
    }
    int depth = 0;
    for (const auto& tok : t.tokens) {
        if (tok.isString || tok.isNumber) continue;
        if (tok.value == "(") depth += 1;
        if (tok.value == ")") depth -= 1;
        if (depth < 0) { error(line, "Parenthèse « ) » en trop"); return; }
    }
    if (depth > 0) error(line, "Parenthèse « ( » non fermée");
}

void CheckCtx::checkCond(const std::string& cond, int line) {
    static const std::regex alertAtom(R"(^(alert|message)\s+from\s+([\d.]+)$)", std::regex::icase);
    static const std::regex approbAtom(R"(^message\s+approb\b)", std::regex::icase);
    const std::string t = trimText(cond);
    if (std::regex_match(t, alertAtom) || std::regex_search(t, approbAtom)) return;
    checkExpr(cond, line);
}

static std::string firstTwoWords(const std::string& text) {
    /* comme text.split(' ').slice(0, 2).join(' ') de l'ancien éditeur */
    size_t a = text.find(' ');
    if (a == std::string::npos) return text;
    size_t b = text.find(' ', a + 1);
    return b == std::string::npos ? text : text.substr(0, b);
}

static bool isBlank(const std::string& s) {
    for (char c : s) if (!std::isspace((unsigned char)c)) return false;
    return true;
}

Analysis analyze(const ParsedProgram& parsed, const AnalyzeContext& actx) {
    Analysis out;
    CheckCtx c(actx, out);

    /* Appareils connus : la liste de base + ceux que l'hôte déclare (noms de l'atelier). */
    if (!actx.exactDevices)
        for (const auto& m : MACHINES) if (c.knownMachineSet.insert(m).second) c.knownMachines.push_back(m);
    for (const auto& d : actx.devices)
        if (d != "*" && isDeviceName(d) && c.knownMachineSet.insert(d).second) c.knownMachines.push_back(d);

    bool empty = true;
    for (const auto& l : parsed.lines) if (!isBlank(l.raw)) { empty = false; break; }
    if (empty) c.warn(1, "Programme vide — rien à tester");

    for (const auto& l : parsed.lines)
        if (l.raw.find('\t') != std::string::npos) c.error(l.line, "Tabulation détectée — continuez avec 4 espaces");

    const auto& ordered = parsed.program.ordered;

    /* Passe 1 : commandes personnalisées (un appel peut venir avant la ligne de définition). */
    for (const Stmt* n : ordered) {
        if (n->kind != Kind::CreateCommand) continue;
        if (c.commandDefs.count(n->name)) c.error(n->line, "Commande personnalisée « " + n->name + " » déjà définie");
        std::vector<std::string> seen;
        for (const auto& p : n->params) {
            if (std::find(seen.begin(), seen.end(), p) != seen.end())
                c.error(n->line, "Paramètre « " + p + " » déclaré deux fois dans « " + n->name + " »");
            seen.push_back(p);
        }
        c.commandDefs[n->name] = n->params;
    }

    /* Passe 2 : chaque ligne, dans l'ordre du fichier. */
    for (const Stmt* n : ordered) {
        if (!n->orphanThen.empty()) {
            const std::string& r = n->orphanThen;
            c.error(n->line, r == "double" ? "« then » en double — une seule branche then par condition"
                           : (r == "while" || r == "confirm") ? "« then … » après " + r + " — la page ne définit pas cette construction"
                           : "« then … » sans if / else if / else correspondant");
        }
        if (n->indent % 4 != 0) c.error(n->line, "Indentation par multiples de 4 espaces attendue");
        if (std::count(n->text.begin(), n->text.end(), '"') % 2 == 1)
            c.error(n->line, "Chaîne non terminée (guillemet ouvrant sans fermeture)");

        if (!n->branchAction) {
            const bool strict = n->kind == Kind::Else || n->kind == Kind::ElseIf;
            while (!c.frames.empty() && (strict ? c.frames.back().indent > n->indent : c.frames.back().indent >= n->indent))
                c.frames.pop_back();
        }

        const bool keepPending = n->kind == Kind::Check || n->kind == Kind::If || n->kind == Kind::ElseIf || n->kind == Kind::Else;
        if (!keepPending) c.pendingCheck = false;

        if (n->kind == Kind::Bad) c.error(n->line, n->badMessage);
        else if (n->kind == Kind::Unknown) c.error(n->line, "Syntax unknown and undefined.");
        else if (n->cmd && n->cmd->check) n->cmd->check(*n, c);
    }

    /* Étape D : des lignes indentées SOUS confirm ne seraient jamais exécutées (avant, elles étaient
       sautées en silence). La page (§ 12) dit seulement : « Après confirm, le programme expéditeur
       continue selon les instructions qui suivent » et prévoit un else au même niveau. Un bloc sous
       confirm n'est pas défini : c'est une erreur claire, rien n'est inventé. */
    for (const Stmt* n : ordered) {
        if (n->kind != Kind::Confirm || n->children.empty()) continue;
        c.error(n->children.front()->line, "Lignes indentées sous « confirm » : la page ne définit pas ce bloc — "
                "la suite s'écrit au même niveau que confirm (seul un else, au même niveau, est prévu si la confirmation n'arrive pas)");
    }

    /* Bloc attendu sous une boucle, un if, un else ou une commande personnalisée. */
    for (size_t i = 0; i + 1 < ordered.size(); ++i) {
        const Stmt* n = ordered[i];
        const bool opener = n->kind != Kind::Bad && n->cmd && n->cmd->needsBody;
        if (!opener) continue;
        if (!n->thenBranch.empty()) continue;   // corps « then » (sur la ligne ou en bloc) déjà présent
        if (n->inlinePopped) continue;          // « else » qui a pris l'instruction suivante
        const Stmt* next = ordered[i + 1];
        if (next->indent <= n->indent)
            c.error(next->line, "Bloc attendu après « " + firstTwoWords(n->text) + " … » — indenter de 4 espaces");
    }
    return out;
}

Analysis analyzeSource(const std::string& source, const AnalyzeContext& ctx) {
    ParsedProgram parsed = parseProgram(source);
    return analyze(parsed, ctx);
}

static std::string diagList(const std::vector<Diagnostic>& v) {
    std::string out = "[";
    for (size_t i = 0; i < v.size(); ++i) {
        if (i) out += ",";
        out += "{\"line\":" + std::to_string(v[i].line) + ",\"message\":" + jsonString(v[i].msg) + "}";
    }
    return out + "]";
}

std::string analysisJsonFields(const Analysis& a) {
    return "\"errors\":" + diagList(a.errors) + ",\"warnings\":" + diagList(a.warnings);
}

std::string analysisJson(const Analysis& a) {
    return std::string("{\"ok\":") + (a.ok() ? "true" : "false") + "," + analysisJsonFields(a) + "}";
}

} // namespace hel
