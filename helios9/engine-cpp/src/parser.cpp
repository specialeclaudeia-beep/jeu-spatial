#include "parser.hpp"
#include "lexer.hpp"
#include "commands.hpp"
#include <regex>
#include <cctype>
#include <algorithm>
#include <unordered_set>
#include <tuple>
#include <sstream>
#include <functional>
#include <unordered_map>

namespace hel {


static std::string stripComment(const std::string& text) {
    bool inString = false;
    for (size_t i = 0; i < text.size(); ++i) {
        char c = text[i];
        if (c == '"') inString = !inString;
        else if (c == '#' && !inString) return trimText(text.substr(0, i));
    }
    return text;
}

std::vector<SourceLine> parseLines(const std::string& source) {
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

/* ── Classification d'une ligne : faite par la table des commandes (commands.cpp, classifyLine) ── */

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
        auto node = classifyLine(ln.text, ln.line);
        node->indent = ln.indent;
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

    ParsedProgram out;
    out.program = std::move(prog);
    out.lines = std::move(lines);
    return out;
}

} // namespace hel
