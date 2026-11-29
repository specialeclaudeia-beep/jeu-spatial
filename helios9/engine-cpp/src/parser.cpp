#include "parser.hpp"
#include "lexer.hpp"
#include <regex>
#include <cctype>
#include <algorithm>
#include <unordered_set>
#include <tuple>
#include <sstream>
#include <functional>
#include <unordered_map>

namespace hel {

struct SourceLine { int line; int indent; std::string text; std::string raw; };

static std::string stripComment(const std::string& text) {
    bool inString = false;
    for (size_t i = 0; i < text.size(); ++i) {
        char c = text[i];
        if (c == '"') inString = !inString;
        else if (c == '#' && !inString) return trimText(text.substr(0, i));
    }
    return text;
}

static std::vector<SourceLine> parseLines(const std::string& source) {
    std::vector<SourceLine> out;
    std::istringstream stream(source);
    std::string raw;
    int index = 0;
    while (std::getline(stream, raw)) {
        std::string expanded;
        for (char c : raw) { if (c == '\t') expanded += "    "; else expanded += c; }
        size_t first = expanded.find_first_not_of(' ');
        int indent = (first == std::string::npos) ? 0 : (int)first;
        std::string text = (first == std::string::npos) ? "" : stripComment(trimText(expanded.substr(first)));
        out.push_back({ index + 1, indent, text, raw });
        ++index;
    }
    return out;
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

static std::pair<std::string, std::string> splitCheckPair(const std::string& src, int line) {
    // découpe check a/b au premier / de niveau 0
    int depth = 0; bool inString = false;
    for (size_t i = 0; i < src.size(); ++i) {
        char c = src[i];
        if (c == '"') inString = !inString;
        else if (!inString) {
            if (c == '(') depth += 1;
            else if (c == ')') depth -= 1;
            else if (c == '/' && depth == 0) {
                std::string left = trimText(src.substr(0, i));
                std::string right = trimText(src.substr(i + 1));
                if (left.empty() || right.empty()) throw RuntimeError{ "check exige deux valeurs non vides séparées par « / »", line };
                return { left, right };
            }
        }
    }
    throw RuntimeError{ "check exige deux valeurs séparées par « / »", line };
}

struct WaitSplit { std::string inner; std::string suffix; };
static WaitSplit splitWait(const std::string& src, int line) {
    std::regex m(R"(^wait\s*\()", std::regex::icase);
    if (!std::regex_search(src, m) || src.find_first_of("w") != 0) throw RuntimeError{ "wait : syntaxe invalide", line };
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
                    WaitSplit ws;
                    ws.inner = trimText(src.substr(start + 1, i - start - 1));
                    ws.suffix = trimText(src.substr(i + 1));
                    if (!ws.suffix.empty() && ws.suffix != "+" && ws.suffix != "-")
                        throw RuntimeError{ "Suffix inattendu après wait : « " + ws.suffix + " » (seuls + et - sont admis)", line };
                    return ws;
                }
            }
        }
    }
    throw RuntimeError{ "wait : parenthèse fermante manquante", line };
}

static std::pair<std::string, std::string> splitApprob(const std::string& rest) {
    std::string s = trimText(rest);
    std::regex tm(R"(\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$)", std::regex::icase);
    std::smatch m;
    if (std::regex_search(s, m, tm)) return { trimText(s.substr(0, m.position(0))), m[1].str() };
    return { s, "network" };
}

static std::tuple<std::string, std::string, int> splitSendTail(const std::string& rest) {
    std::string s = trimText(rest);
    int frequency = 0; bool hasFreq = false;
    std::regex fm(R"(\s+frequency\s*\(\s*(\d+)\s*\)\s*$)", std::regex::icase);
    std::smatch fmm;
    if (std::regex_search(s, fmm, fm)) { frequency = std::stoi(fmm[1].str()); hasFreq = true; s = trimText(s.substr(0, fmm.position(0))); }
    std::string target = "network";
    std::regex tm(R"(\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$)", std::regex::icase);
    std::smatch tmm;
    if (std::regex_search(s, tmm, tm)) { target = tmm[1].str(); s = trimText(s.substr(0, tmm.position(0))); }
    return { trimText(s), target, hasFreq ? frequency : 0 };
}


/* ── Noms d'appareils composés (« engine 2 », « thruster left », « roue arrière gauche ») ──
   Lu à la main plutôt qu'avec std::regex : std::regex travaille octet par octet et ne
   reconnaît pas les lettres accentuées écrites en UTF-8. */
static size_t letterLength(const std::string& s, size_t i) {
    const unsigned char c = (unsigned char)s[i];
    if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_') return 1;
    if (c < 0x80) return 0;
    // décodage UTF-8 (2 ou 3 octets) ; seules les lettres latines sont acceptées
    unsigned cp = 0; size_t len = 0;
    if ((c & 0xE0) == 0xC0) { cp = c & 0x1F; len = 2; }
    else if ((c & 0xF0) == 0xE0) { cp = c & 0x0F; len = 3; }
    else return 0;
    if (i + len > s.size()) return 0;
    for (size_t k = 1; k < len; ++k) {
        const unsigned char cc = (unsigned char)s[i + k];
        if ((cc & 0xC0) != 0x80) return 0;
        cp = (cp << 6) | (cc & 0x3F);
    }
    const bool latin = (cp >= 0x00C0 && cp <= 0x024F && cp != 0x00D7 && cp != 0x00F7)
                    || (cp >= 0x1E00 && cp <= 0x1EFF);
    return latin ? len : 0;
}

bool isDeviceName(const std::string& name) {
    if (name.empty() || name.front() == ' ' || name.back() == ' ') return false;
    size_t i = 0;
    bool firstWord = true;
    while (i < name.size()) {
        // un mot
        size_t start = i;
        while (i < name.size()) {
            size_t l = letterLength(name, i);
            if (l == 0 && std::isdigit((unsigned char)name[i])) {
                if (firstWord && i == start) return false;   // le nom ne commence pas par un chiffre
                l = 1;
            }
            if (l == 0) break;
            i += l;
        }
        if (i == start) return false;
        firstWord = false;
        if (i == name.size()) return true;
        if (name[i] != ' ') return false;                   // seul l'espace sépare les mots
        while (i < name.size() && name[i] == ' ') ++i;
    }
    return true;
}

/* ── Classification d'une ligne (port table classifieuse) ── */

static std::unique_ptr<Stmt> makeStmt(Kind kind) { auto s = std::make_unique<Stmt>(); s->kind = kind; return s; }

static std::unique_ptr<Stmt> classify(const SourceLine& ln) {
    const std::string& t = ln.text;
    std::smatch m;
    std::unique_ptr<Stmt> s;

    auto setThen = [&](Kind k, bool thenWord) {
        s = makeStmt(k); s->thenWord = thenWord; return std::move(s);
    };

    // ── Boucles ──
    if (std::regex_match(t, std::regex(R"(always\s+repeat)", std::regex::icase))) { auto r = makeStmt(Kind::Always); return r; }
    if (std::regex_match(t, m, std::regex(R"(^always\s+repeat\s+frequency\s*\(\s*(\d+)\s*\)$)", std::regex::icase))) { auto r = makeStmt(Kind::Always); r->freq = std::stoi(m[1].str()); return r; }
    if (std::regex_search(t, std::regex(R"(^always\b)", std::regex::icase))) return makeStmt(Kind::AlwaysBad);
    if (std::regex_match(t, m, std::regex(R"(^repeat\s*\(\s*(\d+)\s*\)$)", std::regex::icase))) { auto r = makeStmt(Kind::Repeat); r->n = std::stoi(m[1].str()); return r; }
    if (std::regex_search(t, std::regex(R"(^repeat\b)", std::regex::icase))) return makeStmt(Kind::RepeatBad);
    if (std::regex_match(t, m, std::regex(R"(^while\s+\"([^\"]+)\"\s+pressed$)", std::regex::icase))) { auto r = makeStmt(Kind::While); r->key = m[1].str(); return r; }
    if (std::regex_match(t, m, std::regex(R"(^while\s+(.+)$)", std::regex::icase))) { auto r = makeStmt(Kind::While); r->condSrc = trimText(m[1].str()); return r; }
    if (std::regex_search(t, std::regex(R"(^while\b)", std::regex::icase))) return makeStmt(Kind::WhileBad);

    // ── Conditions ──
    if (std::regex_match(t, m, std::regex(R"(^if\s+(.+)$)", std::regex::icase))) { auto r = makeStmt(Kind::If); r->condSrc = trimText(m[1].str()); return r; }
    if (std::regex_match(t, m, std::regex(R"(^else\s+if\s+(.+)$)", std::regex::icase))) { auto r = makeStmt(Kind::ElseIf); r->condSrc = trimText(m[1].str()); return r; }
    if (std::regex_match(t, std::regex(R"(^else$)", std::regex::icase))) return makeStmt(Kind::Else);
    if (std::regex_match(t, std::regex(R"(^then$)", std::regex::icase))) return makeStmt(Kind::Then);

    // ── Préfixe optionnel « then … » ──
    std::string body = t;
    bool thenWord = false;
    if (std::regex_match(t, m, std::regex(R"(^then\s+(.+)$)", std::regex::icase))) { body = trimText(m[1].str()); thenWord = true; }

    if (std::regex_match(body, m, std::regex(R"(^check\s+(.+)$)", std::regex::icase))) {
        try {
            auto [l, r] = splitCheckPair(m[1].str(), ln.line);
            s = setThen(Kind::Check, thenWord); s->left = l; s->right = r; return s;
        } catch (const RuntimeError& e) {
            s = setThen(Kind::CheckBad, thenWord); s->condSrc = e.message; return s;
        }
    }
    if (std::regex_match(body, std::regex(R"(^stop\s+repeat$)", std::regex::icase))) return setThen(Kind::Break, thenWord);

    /* ask / start / stop <nom> : le nom est tout ce qui suit le mot de commande (noms composés admis) */
    if (std::regex_match(body, m, std::regex(R"(^ask\s+(.+)$)")) && isDeviceName(trimText(m[1].str()))) { s = setThen(Kind::Ask, thenWord); s->name = trimText(m[1].str()); return s; }
    if (std::regex_search(body, std::regex(R"(^ask\b)"))) return setThen(Kind::AskBad, thenWord);
    if (std::regex_match(body, m, std::regex(R"(^start\s+(.+)$)")) && isDeviceName(trimText(m[1].str()))) { s = setThen(Kind::Start, thenWord); s->machine = trimText(m[1].str()); return s; }
    if (std::regex_match(body, m, std::regex(R"(^stop\s+(.+)$)")) && isDeviceName(trimText(m[1].str()))) { s = setThen(Kind::Stop, thenWord); s->machine = trimText(m[1].str()); return s; }
    if (std::regex_search(body, std::regex(R"(^(start|stop)\b)"))) return setThen(Kind::MachineBad, thenWord);

    /* put <propriété>(<appareil>) to (<valeur>) — espace admise avant la parenthèse : put power (engine 2) to (50) */
    if (std::regex_match(body, m, std::regex(R"(^put\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s+to\s+\(([^)]*)\)\s*$)"))) { s = setThen(Kind::Put, thenWord); s->name = m[1].str(); s->machine = trimText(m[2].str()); s->exprSrc = trimText(m[3].str()); return s; }
    /* x% / y% power <appareil> (<sortie'>) — l'appareil est le texte entre « power » et la parenthèse (Notion § 13) */
    if (std::regex_match(body, m, std::regex(R"(^([xXyY])%\s+power\s+(.+?)\s*\(\s*([A-Za-z_]\w*)(')?\s*\)\s*$)", std::regex::icase))
        && isDeviceName(trimText(m[2].str()))) {
        s = setThen(Kind::Power, thenWord);
        s->axis = lowerText(m[1].str());
        s->machine = trimText(m[2].str());
        s->name = m[3].str();
        s->outPrime = m[4].matched;
        return s;
    }
    if (std::regex_search(body, std::regex(R"(^[xXyY]\s*%\s*power\b)", std::regex::icase))) return setThen(Kind::PowerBad, thenWord);
    if (std::regex_match(body, m, std::regex(R"(^put\s+(.+?)\s+to\s+\(([^)]*)\)\s*$)"))) { s = setThen(Kind::Put, thenWord); s->machine = trimText(m[1].str()); s->exprSrc = trimText(m[2].str()); return s; }
    if (std::regex_search(body, std::regex(R"(^put\b)"))) return setThen(Kind::PutBad, thenWord);

    if (std::regex_match(body, m, std::regex(R"(^sup\s+([A-Za-z_]\w*)$)"))) { s = setThen(Kind::Sup, thenWord); s->name = m[1].str(); return s; }
    if (std::regex_search(body, std::regex(R"(^sup\b)"))) return setThen(Kind::SupBad, thenWord);

    // ── Communication réseau ──
    if (std::regex_match(body, m, std::regex(R"(^alert\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$)", std::regex::icase))) {
        s = setThen(Kind::Send, thenWord); s->type = "alert"; s->exprSrc = "\"\""; s->target = m[1].str(); s->freqTicks = 0; return s;
    }
    if (std::regex_match(body, m, std::regex(R"(^(send|message|alert)\s+(.+)$)", std::regex::icase))) {
        std::string word = lowerText(m[1].str());
        auto [text, target, freq] = splitSendTail(m[2].str());
        s = setThen(Kind::Send, thenWord);
        s->type = (word == "send") ? "message" : word;
        s->exprSrc = text; s->target = target; s->freqTicks = freq;
        return s;
    }
    if (std::regex_match(body, std::regex(R"(^(send|message|alert)$)", std::regex::icase))) { s = setThen(Kind::SendBad, thenWord); s->condSrc = body + " exige un texte ou une valeur"; return s; }
    if (std::regex_search(body, std::regex(R"(^(send|message|alert)\b)", std::regex::icase))) { s = setThen(Kind::SendBad, thenWord); s->condSrc = body.substr(0, body.find(' ')) + " : syntaxe invalide"; return s; }

    if (std::regex_match(body, m, std::regex(R"(^respond\s*(.*)$)", std::regex::icase))) { s = setThen(Kind::Respond, thenWord); s->exprSrc = trimText(m[1].str()); if (s->exprSrc.empty()) s->exprSrc = "\"\""; return s; }
    if (std::regex_match(body, m, std::regex(R"(^reply\s*(.*)$)", std::regex::icase))) { s = setThen(Kind::Reply, thenWord); s->exprSrc = trimText(m[1].str()); if (s->exprSrc.empty()) s->exprSrc = "\"\""; return s; }

    if (std::regex_match(body, std::regex(R"(^receive$)", std::regex::icase))) { s = setThen(Kind::Receive, thenWord); return s; }
    if (std::regex_match(body, m, std::regex(R"(^receive\s+only\s+wtd\s*\(\s*([^)]*)\s*\)(?:\s+from\s*\(\s*([\d.]+)\s*\))?\s*$)", std::regex::icase))) {
        s = setThen(Kind::ReceiveOnly, thenWord);
        for (auto& x : splitArgsVec(m[1].str())) s->types.push_back(lowerText(x));
        if (m[2].matched) s->from = m[2].str();
        return s;
    }
    if (std::regex_search(body, std::regex(R"(^receive\b)", std::regex::icase))) return setThen(Kind::ReceiveBad, thenWord);


    // ── Attentes ──
    if (std::regex_match(body, m, std::regex(R"(^wait\s*\(\s*(\d+(?:\.\d+)?)\s*\)\s*$)", std::regex::icase))) {
        s = setThen(Kind::Wait, thenWord); s->durTicks = std::stod(m[1].str()); return s;
    }
    if (std::regex_search(body, std::regex(R"(^wait\b)", std::regex::icase))) {
        try {
            auto ws = splitWait(body, ln.line);
            s = setThen(Kind::Wait, thenWord); s->durTicks = -1; s->condSrc = ws.inner; s->suffix = ws.suffix; return s;
        } catch (const RuntimeError& e) {
            s = setThen(Kind::WaitBad, thenWord); s->condSrc = e.message; return s;
        }
    }
    if (std::regex_match(body, m, std::regex(R"(^unwait\s+\"(\d+)\"$)"))) { s = setThen(Kind::Unwait, thenWord); s->index = std::stoi(m[1].str()); return s; }
    if (std::regex_search(body, std::regex(R"(^unwait\b)"))) return setThen(Kind::UnwaitBad, thenWord);

    // ── Contrôle de flot ──
    if (std::regex_match(body, std::regex(R"(^break$)", std::regex::icase))) return setThen(Kind::Break, thenWord);
    if (std::regex_match(body, std::regex(R"(^continue$)", std::regex::icase))) return setThen(Kind::Continue, thenWord);
    if (std::regex_match(body, std::regex(R"(^pause$)", std::regex::icase))) return setThen(Kind::Pause, thenWord);
    if (std::regex_match(body, std::regex(R"(^resume$)", std::regex::icase))) return setThen(Kind::Resume, thenWord);
    if (std::regex_match(body, m, std::regex(R"(^return\s+(.+)$)", std::regex::icase))) { s = setThen(Kind::Return, thenWord); s->exprSrc = trimText(m[1].str()); return s; }
    if (std::regex_match(body, std::regex(R"(^return$)", std::regex::icase))) { s = setThen(Kind::Return, thenWord); s->exprSrc = "0"; return s; }

    if (std::regex_match(body, m, std::regex(R"(^create\s+command\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s*$)", std::regex::icase))) {
        s = setThen(Kind::CreateCommand, thenWord); s->name = m[1].str(); s->params = splitArgsVec(m[2].str()); return s;
    }
    if (std::regex_search(body, std::regex(R"(^create\b)", std::regex::icase))) return setThen(Kind::Unknown, thenWord); // « create-bad » → unknown explicite (message d'erreur dédié via analyseur)

    if (std::regex_match(body, m, std::regex(R"(^approb\s+(.+)$)", std::regex::icase))) {
        auto [action, target] = splitApprob(m[1].str());
        s = setThen(Kind::Approb, thenWord); s->action = action; s->target = target; return s;
    }
    if (std::regex_search(body, std::regex(R"(^approb\b)", std::regex::icase))) return setThen(Kind::ApprobBad, thenWord);

    if (std::regex_match(body, m, std::regex(R"(^confirm\s*\(\s*(\d+)\s*\)\s*$)", std::regex::icase))) { s = setThen(Kind::Confirm, thenWord); s->ticks = std::stoi(m[1].str()); return s; }
    if (std::regex_match(body, std::regex(R"(^confirm$)", std::regex::icase))) { s = setThen(Kind::Confirm, thenWord); s->ticks = -1; return s; }
    if (std::regex_search(body, std::regex(R"(^confirm\b)", std::regex::icase))) return setThen(Kind::ConfirmBad, thenWord);

    // ── Terminal / journal ──
    if (std::regex_match(body, std::regex(R"(^show\s+log$)", std::regex::icase))) return setThen(Kind::ShowLog, thenWord);
    if (std::regex_match(body, std::regex(R"(^clear\s+log$)", std::regex::icase))) return setThen(Kind::ClearLog, thenWord);
    if (std::regex_match(body, std::regex(R"(^clear\s+screen$)", std::regex::icase))) return setThen(Kind::ClearScreen, thenWord);
    if (std::regex_match(body, m, std::regex(R"(^log\s+(.+)$)", std::regex::icase))) { s = setThen(Kind::Log, thenWord); s->exprSrc = trimText(m[1].str()); return s; }
    if (std::regex_match(body, std::regex(R"(^log$)", std::regex::icase))) return setThen(Kind::LogBad, thenWord);
    if (std::regex_match(body, m, std::regex(R"(^show\s+(.+)$)", std::regex::icase))) { s = setThen(Kind::Show, thenWord); s->exprSrc = trimText(m[1].str()); return s; }

    // ── Affectation  nom = valeur ──
    if (std::regex_match(body, m, std::regex(R"(^([A-Za-z_]\w*)\s*=\s*(.+)$)"))) { s = setThen(Kind::Assign, thenWord); s->name = m[1].str(); s->exprSrc = trimText(m[2].str()); return s; }

    // ── Appel de commande personnalisée ──
    if (std::regex_match(body, m, std::regex(R"(^([A-Za-z_]\w*)\s*\((.*)\)$)"))) { s = setThen(Kind::Call, thenWord); s->name = m[1].str(); s->argsSrc = splitArgsVec(m[2].str()); return s; }

    s = setThen(Kind::Unknown, thenWord); s->condSrc = body; return s;
}

/* ── Normalisation then/else (port normalizeBranches) ── */
static bool isBranchHost(Kind k) {
    return k == Kind::If || k == Kind::ElseIf || k == Kind::Else || k == Kind::While || k == Kind::Confirm;
}

static std::pair<Stmt*, std::string> findBranchHost(std::vector<StmtPtr>& siblings, size_t i, Stmt* parent) {
    for (size_t j = i; j-- > 0; ) {
        Stmt* c = siblings[j].get();
        if (isBranchHost(c->kind)) {
            if (c->thenBranch.empty()) return { c, {} };
            return { nullptr, "double" };
        }
    }
    if (parent && isBranchHost(parent->kind)) {
        if (parent->thenBranch.empty()) return { parent, {} };
        return { nullptr, "double" };
    }
    return { nullptr, "orphan" };
}

static void normalizeBranches(std::vector<StmtPtr>& siblings, Stmt* parent) {
    for (auto& n : siblings) if (!n->children.empty()) normalizeBranches(n->children, n.get());
    for (size_t i = 0; i < siblings.size(); ) {
        Stmt* n = siblings[i].get();
        bool inlineThen = n->thenWord;
        bool thenWordNode = n->kind == Kind::Then;
        if (!inlineThen && !thenWordNode) { ++i; continue; }
        auto [host, reason] = findBranchHost(siblings, i, parent);
        if (!host) { n->orphanThen = reason.empty() ? "orphan" : reason; ++i; continue; }
        if (host->kind == Kind::While || host->kind == Kind::Confirm) {
            n->orphanThen = host->kind == Kind::While ? "while" : "confirm"; ++i; continue;
        }
        std::vector<StmtPtr> stmts;
        if (thenWordNode) stmts = std::move(n->children);
        else stmts.push_back(std::move(siblings[i]));
        siblings.erase(siblings.begin() + i);
        for (auto& s : stmts) { s->branchAction = true; host->thenBranch.push_back(std::move(s)); }
        // i inchangé : le nouveau siblings[i] doit être examiné
    }
    for (size_t i = 0; i < siblings.size(); ++i) {
        Stmt* n = siblings[i].get();
        if (n->kind == Kind::Else && n->children.empty() && i + 1 < siblings.size()) {
            n->inlinePopped = true;
            siblings[i + 1]->branchAction = true;
            n->children.push_back(std::move(siblings[i + 1]));
            siblings.erase(siblings.begin() + i + 1);
        }
    }
}

/* ── parseProgram : arbre → normalisation → ordre source → numérotation des waits ── */
static const std::unordered_set<Kind> WAIT_SCOPES = { Kind::Always, Kind::Repeat, Kind::While, Kind::CreateCommand };

ParsedProgram parseProgram(const std::string& source) {
    auto lines = parseLines(source);

    auto rootNode = std::make_unique<Stmt>();
    rootNode->kind = Kind::Unknown;   // racine virtuelle
    std::vector<Stmt*> stack{ rootNode.get() };

    for (const auto& ln : lines) {
        if (ln.text.empty()) continue;
        auto node = classify(ln);
        node->line = ln.line; node->indent = ln.indent; node->text = ln.text;
        Stmt* raw = node.get();
        while (stack.size() > 1 && ln.indent <= stack.back()->indent) stack.pop_back();
        stack.back()->children.push_back(std::move(node));
        stack.push_back(raw);
    }

    normalizeBranches(rootNode->children, nullptr);

    Program prog;
    prog.root = std::move(rootNode->children);

    // ordered = parcours source des nœuds restants, trié par ligne
    std::vector<Stmt*> ordered;
    std::function<void(Stmt*)> flatten = [&](Stmt* n) {
        ordered.push_back(n);
        for (auto& c : n->thenBranch) flatten(c.get());
        for (auto& c : n->children) flatten(c.get());
    };
    for (auto& c : prog.root) flatten(c.get());
    std::stable_sort(ordered.begin(), ordered.end(), [](const Stmt* a, const Stmt* b) { return a->line < b->line; });
    prog.ordered = std::move(ordered);

    // numérotation des waits par portée de boucle, de haut en bas (spec §6)
    std::unordered_map<int, int> counters;
    int scopeSeq = 0;
    std::function<void(Stmt*, int)> assignLoopPos = [&](Stmt* n, int scopeId) {
        if (n->kind == Kind::Wait) n->loopPos = ++counters[scopeId];
        int inside = scopeId;
        if (WAIT_SCOPES.count(n->kind)) inside = ++scopeSeq;
        for (auto& c : n->children) assignLoopPos(c.get(), inside);
        for (auto& c : n->thenBranch) assignLoopPos(c.get(), inside);
    };
    for (auto& c : prog.root) assignLoopPos(c.get(), 0);

    return ParsedProgram{ std::move(prog) };
}

} // namespace hel
