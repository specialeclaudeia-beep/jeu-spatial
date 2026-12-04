/* ═══════════════════════════════════════════════════════════
   expr.cpp — calculs et conditions de HEL-Lang (précompilés, sans exceptions)

   Étape C (29/11/2026) : l'ancien évaluateur relisait le texte à chaque calcul
   et signalait les erreurs par des exceptions C++. Ici :
     1. compileExpr / compileCond lisent le texte UNE fois et rangent un arbre
        (exprtree.hpp) ; le cache de RuntimeState garde ces arbres ;
     2. evalNode / evalCNode calculent l'arbre ; une erreur est rangée dans
        st.err (première erreur seulement) et le calcul s'arrête.
   L'ordre de calcul et les messages sont ceux de l'ancien évaluateur : un test
   (tests/test_pas_a_pas.cpp) compare les deux sur une longue liste de calculs.
   ═══════════════════════════════════════════════════════════ */
#include "expr.hpp"
#include "lexer.hpp"
#include "sensors.hpp"
#include <regex>
#include <cmath>
#include <cerrno>
#include <cstdlib>
#include <limits>
#include <cctype>

namespace hel {

static const Value TIME = Value{ std::string("\x01time\x01") };   // valeur spéciale : unique, jamais issue d'un mot du programme
static bool isTime(const Value& v) { return isString(v) && asString(v) == asString(TIME); }

static bool startsWithWord(const std::string& src, size_t i, const std::string& word) {
    if (src.compare(i, word.size(), word) != 0) return false;
    auto edgeBefore = [&]() { return i == 0 || !(std::isalnum((unsigned char)src[i - 1]) || src[i - 1] == '_'); };
    size_t after = i + word.size();
    auto edgeAfter = [&]() { return after >= src.size() || !(std::isalnum((unsigned char)src[after]) || src[after] == '_'); };
    return edgeBefore() && edgeAfter();
}

/** Découpe au niveau 0 sur and/or (port splitTopLevel). */
static std::vector<std::string> splitTopLevel(const std::string& src, const std::string& word) {
    std::vector<std::string> parts;
    std::string cur;
    int depth = 0;
    bool inString = false;
    for (size_t i = 0; i < src.size(); ) {
        char c = src[i];
        if (c == '"') { inString = !inString; cur += c; ++i; continue; }
        if (!inString) {
            if (c == '(') { depth += 1; cur += c; ++i; continue; }
            if (c == ')') { depth -= 1; cur += c; ++i; continue; }
            if (std::isalpha((unsigned char)c) && depth == 0 && startsWithWord(src, i, word)) {
                parts.push_back(trimText(cur));
                cur.clear();
                i += word.size();
                continue;
            }
        }
        cur += c;
        ++i;
    }
    if (!trimText(cur).empty()) parts.push_back(trimText(cur));
    return parts;
}

/* ════════════════════ lecture d'un calcul → arbre ════════════════════
   Même grammaire que l'ancien évaluateur (descente récursive). Dès qu'une faute est
   trouvée, un nœud Err est posé et la lecture s'arrête (failed_) : l'ancien
   évaluateur s'arrêtait au même endroit. */
class ExprCompiler {
public:
    explicit ExprCompiler(const std::string& src) {
        auto t = tokenizeExpr(src);
        if (!t.bad.empty()) { out_.root = err("Caractère invalide « " + t.bad.front() + " » dans l'expression", {}); return; }
        tokens_ = std::move(t.tokens);
        int v = parseOr();
        if (!failed_ && pos_ < tokens_.size()) v = err("Élément inattendu « " + tokens_[pos_].value + " »", { v });
        out_.root = v;
    }
    CompiledExpr take() { return std::move(out_); }

private:
    CompiledExpr out_;
    std::vector<Token> tokens_;
    size_t pos_ = 0;
    bool failed_ = false;

    int node(ENode::Op op, std::vector<int> kids = {}, std::string text = {}, double num = 0) {
        ENode n; n.op = op; n.kids = std::move(kids); n.text = std::move(text); n.num = num;
        out_.nodes.push_back(std::move(n));
        return (int)out_.nodes.size() - 1;
    }
    int err(std::string message, std::vector<int> before) {
        failed_ = true;
        return node(ENode::Err, std::move(before), std::move(message));
    }
    const Token* peek() const { return pos_ < tokens_.size() ? &tokens_[pos_] : nullptr; }
    const Token* eat() { return pos_ < tokens_.size() ? &tokens_[pos_++] : nullptr; }
    bool eatValue(const std::string& v) {
        if (peek() && lowerText(peek()->value) == lowerText(v)) { ++pos_; return true; }
        return false;
    }
    bool isWord(const Token* p, const char* w) const { return p && !p->isNumber && !p->isString && p->value == w; }

    int parsePrimary() {
        const Token* t = peek();
        if (!t) return err("Expression tronquée", {});
        if (t->isNumber) {
            eat();
            errno = 0;
            char* end = nullptr;
            const double v = std::strtod(t->value.c_str(), &end);
            if (errno == ERANGE) return err("Nombre hors limites « " + t->value + " »", {});
            return node(ENode::Num, {}, {}, v);
        }
        if (t->isString) { eat(); return node(ENode::Str, {}, unquote(t->value)); }
        if (t->value == "(") {
            eat();
            int v = parseOr();
            if (failed_) return v;
            if (!eatValue(")")) return err("Parenthèse « ) » manquante", { v });
            return v;
        }
        if (t->isPrime) { eat(); return node(ENode::Prime, {}, t->value); }
        std::string name = t->value;
        eat();
        if (name == "time") return node(ENode::Time);
        if (peek() && peek()->value == "(") { eat(); return parseCall(name); }
        return node(ENode::Var, {}, name);
    }

    /* Arguments d'une fonction. Renvoie -1 si tout va bien ; sinon le nœud d'erreur à rendre
       (les arguments déjà lus y sont calculés d'abord, comme dans l'ancien évaluateur). */
    int callArgs(int count, std::vector<int>& args) {
        if (peek() && peek()->value == ")") { eat(); }
        else for (;;) {
            args.push_back(parseOr());
            if (failed_) return node(ENode::Err, args, "");   // la faute est dans le dernier argument
            if (peek() && peek()->value == ",") { eat(); continue; }
            if (peek() && peek()->value == ")") { eat(); break; }
            const Token* p = peek();
            if (!p) return err("Parenthèse « ) » manquante", args);
            return err("Parenthèse « ) » manquante dans l'appel (trouvé « " + p->value + " »)", args);
        }
        if (count >= 0 && (int)args.size() != count)
            return err("Argument(s) attendus : " + std::to_string(count) + ", reçus : " + std::to_string(args.size()), args);
        return -1;
    }

    int parseCall(const std::string& name) {
        int count = -1;
        if (name == "btwn") count = 3;
        else if (name == "min" || name == "max" || name == "random") count = 2;
        else if (name == "abs" || name == "simp") count = 1;
        else return err("Fonction « " + name + " » inconnue (attendues : btwn, min, max, abs, simp, random)", {});
        std::vector<int> args;
        const int bad = callArgs(count, args);
        if (bad >= 0) return bad;
        if (name == "btwn") return node(ENode::Btwn, args);
        if (name == "min") return node(ENode::Min, args);
        if (name == "max") return node(ENode::Max, args);
        if (name == "abs") return node(ENode::Abs, args);
        if (name == "simp") {
            if (eatValue("+")) return node(ENode::SimpUp, args);
            if (eatValue("-")) return node(ENode::SimpDown, args);
            return err("simp(x) exige un suffixe : simp(x)+ (arrondi supérieur) ou simp(x)- (arrondi inférieur)", args);
        }
        /* random(x,y)[d|c] */
        int decimals = 0;
        const Token* suffix = peek();
        if (suffix && !suffix->isNumber && !suffix->isString && !suffix->isPrime) {
            if (suffix->value == "d") { decimals = 1; eat(); }
            else if (suffix->value == "c") { decimals = 2; eat(); }
        }
        return node(ENode::Random, args, {}, decimals);
    }

    int parseUnary() {
        if (eatValue("-")) { int k = parseUnary(); return node(ENode::Neg, { k }); }
        if (eatValue("+")) { int k = parseUnary(); return node(ENode::Plus, { k }); }
        if (eatValue("!")) { int k = parseUnary(); return node(ENode::Not, { k }); }
        if (isWord(peek(), "not")) { eat(); int k = parseUnary(); return node(ENode::Not, { k }); }
        return parsePrimary();
    }

    int parseMulDiv() {
        int v = parseUnary();
        while (!failed_) {
            const Token* p = peek();
            if (!p || (p->value != "*" && p->value != "/" && p->value != "%")) break;
            const std::string op = eat()->value;
            int r = parseUnary();
            v = node(op == "*" ? ENode::Mul : op == "/" ? ENode::Div : ENode::Mod, { v, r });
        }
        return v;
    }

    int parseAddSub() {
        int v = parseMulDiv();
        while (!failed_) {
            const Token* p = peek();
            if (!p || (p->value != "+" && p->value != "-")) break;
            const std::string op = eat()->value;
            int r = parseMulDiv();
            v = node(op == "+" ? ENode::Add : ENode::Sub, { v, r });
        }
        return v;
    }

    /* Comparaison ; « time <op> (n) » compte en secondes (60 ticks = 1 s). */
    int parseComparison() {
        int left = parseAddSub();
        bool compared = false;
        while (!failed_) {
            const Token* p = peek();
            if (!p || !isComparatorToken(p->value)) break;
            const std::string op = lowerText(eat()->value);
            const bool leftIsTime = !compared && out_.nodes[left].op == ENode::Time;
            int right;
            bool seconds = false;
            if (leftIsTime && eatValue("(")) {
                int inner = parseAddSub();
                if (failed_) { right = inner; }
                else if (!eatValue(")")) right = err("Parenthèse « ) » manquante après time (…)", { inner });
                else { right = inner; seconds = true; }
            } else {
                right = parseAddSub();
            }
            left = node(ENode::Cmp, { left, right }, op, seconds ? 1.0 : 0.0);
            compared = true;
        }
        if (!compared && out_.nodes[left].op == ENode::Time) out_.nodes[left].op = ENode::Elapsed;
        return left;
    }

    int parseAnd() {
        int v = parseComparison();
        while (!failed_ && isWord(peek(), "and")) { eat(); int r = parseComparison(); v = node(ENode::And, { v, r }); }
        return v;
    }

    int parseOr() {
        int v = parseAnd();
        while (!failed_ && isWord(peek(), "or")) { eat(); int r = parseAnd(); v = node(ENode::Or, { v, r }); }
        return v;
    }
};

/* ════════════════════ calcul d'un arbre ════════════════════ */

static Value getVar(const std::string& name, RuntimeState& st) {
    auto it = st.vars.find(name);
    if (it != st.vars.end()) {
        if (!it->second.has_value()) { st.fail("Variable « " + name + " » supprimée par sup (affectez-la de nouveau)"); return Value{ 0.0 }; }
        return *it->second;
    }
    if (st.primeScope.has_value()) {
        auto& sc = *st.primeScope;
        auto p = sc.find(name);
        if (p != sc.end()) return p->second;
    }
    auto m = st.machines.find(name);
    if (m != st.machines.end()) return Value{ m->second };
    const bool gameSensor = st.gameSensors.count(name) != 0;   // 0.17 : capteur posé dans l'atelier
    if ((isSensorName(name) || gameSensor) && name != "time") {
        if (st.testMode && !gameSensor) {
            for (const auto& d : SENSORS) if (d.name == name) return Value{ round2(d.baseline) };
        } else {
            /* Mode réel : la valeur donnée par le jeu, jamais une valeur inventée. */
            auto sv = st.sensors.values.find(name);
            if (sv != st.sensors.values.end()) return Value{ round2(sv->second) };
            st.fail("Composant « " + name + " » indisponible : le jeu ne donne pas sa valeur");
            return Value{ 0.0 };
        }
    }
    if (name == "result") return st.lastReturn.has_value() ? *st.lastReturn : Value{ 0.0 };
    if (name == "time")   return Value{ (double)st.elapsedTicks };
    if (name == "on")     return Value{ std::string("on") };
    if (name == "off")    return Value{ std::string("off") };
    if (name == "true")   return Value{ 1.0 };
    if (name == "false")  return Value{ 0.0 };
    st.fail("Variable « " + name + " » non définie");
    return Value{ 0.0 };
}

static Value toNumber(const Value& v, const RuntimeState& st) { return isTime(v) ? Value{ (double)st.elapsedTicks } : Value{ num(v) }; }

static Value evalNode(const CompiledExpr& e, int idx, RuntimeState& st);

/* ── Étape G (29/11/2026) : chemins rapides, mêmes résultats ──
   Mesuré : la plus grosse part du temps d'un calcul partait à fabriquer et défaire des valeurs
   (texte ou nombre) qui ne servaient qu'à être relues comme nombres. Pour + − × ÷ %, les deux
   côtés sont lus directement comme nombres (evalNumber), dans le même ordre (gauche puis droite),
   avec la même première erreur et les mêmes arrondis. Tout le reste passe par le chemin d'avant.
   Un test (tests/test_mesures.cpp) et la comparaison de plus de 1 100 sorties avec le moteur
   d'avant le vérifient. */

/** = num(toNumber(evalNode(e, idx, st), st)), sans fabriquer de valeur quand c'est possible. */
static double evalNumber(const CompiledExpr& e, int idx, RuntimeState& st);

static double evalArith(const CompiledExpr& e, const ENode& n, RuntimeState& st) {
    const double a = evalNumber(e, n.kids[0], st);
    if (st.err) return 0.0;
    const double b = evalNumber(e, n.kids[1], st);
    if (st.err) return 0.0;
    switch (n.op) {
    case ENode::Mul: return round2(a * b);
    case ENode::Div: if (b == 0.0) { st.fail("Division par zéro"); return 0.0; } return round2(a / b);
    case ENode::Mod: if (b == 0.0) { st.fail("Division par zéro"); return 0.0; } return round2(std::fmod(a, b));
    case ENode::Add: return round2(a + b);
    default:         return round2(a - b);   // Sub
    }
}

static bool isArith(const ENode& n) {
    return (n.op == ENode::Mul || n.op == ENode::Div || n.op == ENode::Mod || n.op == ENode::Add || n.op == ENode::Sub)
        && n.kids.size() == 2;
}

static double evalNumber(const CompiledExpr& e, int idx, RuntimeState& st) {
    const ENode& n = e.nodes[(size_t)idx];
    switch (n.op) {
    case ENode::Num:     return n.num;                       // num(nombre) = le nombre
    case ENode::Time:    return (double)st.elapsedTicks;     // toNumber(TIME) = les ticks écoulés
    case ENode::Elapsed: return (double)st.elapsedTicks;
    case ENode::Var: {
        auto it = st.vars.find(n.text);
        if (it != st.vars.end() && it->second.has_value() && isNumber(*it->second)) return asNumber(*it->second);
        break;   // variable absente, supprimée ou texte : le chemin d'avant (mêmes messages)
    }
    default:
        if (isArith(n)) return evalArith(e, n, st);
        break;
    }
    const Value v = evalNode(e, idx, st);
    if (st.err) return 0.0;
    return num(toNumber(v, st));
}

static Value evalNode(const CompiledExpr& e, int idx, RuntimeState& st) {
    const ENode& n = e.nodes[(size_t)idx];
    switch (n.op) {   // étape G : les cas les plus fréquents, sans tableau de valeurs
    case ENode::Num: return Value{ n.num };
    case ENode::Var: return getVar(n.text, st);
    case ENode::Cmp:
        if (n.kids.size() == 2) {
            Value a = evalNode(e, n.kids[0], st);
            if (st.err) return Value{ 0.0 };
            const Value b = evalNode(e, n.kids[1], st);
            if (st.err) return Value{ 0.0 };
            if (isTime(a)) a = Value{ (double)(n.num != 0.0 ? st.elapsedTicks / 60 : st.elapsedTicks) };
            return Value{ (double)compareOp(n.text, a, b) };
        }
        break;
    default:
        if (isArith(n)) {
            const double r = evalArith(e, n, st);
            return Value{ st.err ? 0.0 : r };
        }
        break;
    }
    const Value ZERO{ 0.0 };
    /* enfants d'abord, de gauche à droite ; la première erreur arrête tout */
    Value k[3];
    const size_t nk = n.op == ENode::Err ? 0 : std::min<size_t>(n.kids.size(), 3);
    for (size_t i = 0; i < nk; ++i) {
        k[i] = evalNode(e, n.kids[i], st);
        if (st.err) return ZERO;
    }
    switch (n.op) {
    case ENode::Num:     return Value{ n.num };
    case ENode::Str:     return Value{ n.text };
    case ENode::Time:    return TIME;
    case ENode::Elapsed: return Value{ (double)st.elapsedTicks };
    case ENode::Var:     return getVar(n.text, st);
    case ENode::Prime: {
        if (!st.primeScope.has_value()) { st.fail("« " + n.text + "' » sans commande personnalisée précédente"); return ZERO; }
        auto& sc = *st.primeScope;
        auto p = sc.find(n.text);
        if (p == sc.end()) { st.fail("Variable « " + n.text + "' » absente de la commande personnalisée"); return ZERO; }
        return p->second;
    }
    case ENode::Neg:  return Value{ -num(k[0]) };
    case ENode::Plus: return Value{ num(k[0]) };
    case ENode::Not:  return Value{ truthy(k[0]) ? 0.0 : 1.0 };
    case ENode::Mul: case ENode::Div: case ENode::Mod: {
        const double a = num(toNumber(k[0], st)), b = num(toNumber(k[1], st));
        if (b == 0.0 && n.op != ENode::Mul) { st.fail("Division par zéro"); return ZERO; }
        return Value{ n.op == ENode::Mul ? round2(a * b) : n.op == ENode::Div ? round2(a / b) : round2(std::fmod(a, b)) };
    }
    case ENode::Add: case ENode::Sub: {
        const double a = num(toNumber(k[0], st)), b = num(toNumber(k[1], st));
        return Value{ n.op == ENode::Add ? round2(a + b) : round2(a - b) };
    }
    case ENode::Cmp: {
        const bool leftIsTime = isTime(k[0]);
        const Value av = leftIsTime ? Value{ (double)(n.num != 0.0 ? st.elapsedTicks / 60 : st.elapsedTicks) } : k[0];
        return Value{ (double)compareOp(n.text, av, k[1]) };
    }
    case ENode::And: return Value{ (truthy(k[0]) && truthy(k[1])) ? 1.0 : 0.0 };
    case ENode::Or:  return Value{ (truthy(k[0]) || truthy(k[1])) ? 1.0 : 0.0 };
    case ENode::Btwn: {
        const double x = num(k[0]), lo = num(k[1]), hi = num(k[2]);
        return Value{ (x > lo && x < hi) ? 1.0 : 0.0 };
    }
    case ENode::Min: return Value{ round2(std::min(num(k[0]), num(k[1]))) };
    case ENode::Max: return Value{ round2(std::max(num(k[0]), num(k[1]))) };
    case ENode::Abs: return Value{ round2(std::fabs(num(k[0]))) };
    case ENode::SimpUp:   return Value{ std::ceil(num(k[0])) };
    case ENode::SimpDown: return Value{ std::floor(num(k[0])) };
    case ENode::Random: {
        const double lo = num(k[0]), hi = num(k[1]);
        if (hi < lo) { st.fail("random(x,y) : x doit être ≤ y"); return ZERO; }
        uint64_t s = st.seed ^ (st.ticks * 2654435761ULL + 0x9E3779B97F4A7C15ULL);
        s ^= s >> 12; s ^= s << 25; s ^= s >> 27;
        const double raw = lo + ((double)(s * 0x2545F4914F6CDD1DULL >> 11) / (double)(1ULL << 53)) * (hi - lo);
        const double scale = std::pow(10.0, n.num);
        return Value{ std::round(raw * scale) / scale };
    }
    case ENode::Err: {
        /* les calculs faits avant la faute (ils peuvent avoir leur propre erreur, qui passe d'abord) */
        for (int kid : n.kids) { evalNode(e, kid, st); if (st.err) return ZERO; }
        if (!n.text.empty()) st.fail(n.text);
        return ZERO;
    }
    }
    return ZERO;
}

/* ════════════════════ conditions (and / or / not, formes spéciales) ════════════════════ */

static int compileBool(CompiledCond& c, const std::string& src, ExprCache& cache);

static int addCNode(CompiledCond& c, CNode n) { c.nodes.push_back(std::move(n)); return (int)c.nodes.size() - 1; }

static int compileAtom(CompiledCond& c, const std::string& src, ExprCache& cache) {
    static const std::regex ALERT(R"(^(alert|message)\s+from\s+([\d.]+)$)", std::regex::icase);
    static const std::regex APPROB(R"(^message\s+approb\s+(.+)$)", std::regex::icase);
    static const std::regex BARE(R"(^(=|==|dif|!=|<|>|<=|>=|=>|=<)$)", std::regex::icase);
    const std::string t = trimText(src);
    std::smatch m;
    CNode n;
    if (std::regex_match(t, m, ALERT)) { n.op = CNode::AlertFrom; n.a = lowerText(m[1].str()); n.b = m[2].str(); return addCNode(c, std::move(n)); }
    if (std::regex_match(t, m, APPROB)) {
        n.op = CNode::MessageApprob;
        n.a = normalizeText(m[1].str());
        n.b = normalizeText("approb " + n.a);
        return addCNode(c, std::move(n));
    }
    if (std::regex_match(t, BARE)) { n.op = CNode::Bare; n.a = t; return addCNode(c, std::move(n)); }
    n.op = CNode::Expr;
    n.expr = &cache.expr(t);
    return addCNode(c, std::move(n));
}

static int compileBool(CompiledCond& c, const std::string& src, ExprCache& cache) {
    auto orParts = splitTopLevel(src, "or");
    if (orParts.size() > 1) {
        std::vector<int> kids;
        for (const auto& p : orParts) kids.push_back(compileBool(c, p, cache));
        CNode n; n.op = CNode::Or; n.kids = std::move(kids);
        return addCNode(c, std::move(n));
    }
    auto andParts = splitTopLevel(src, "and");
    if (andParts.size() > 1) {
        std::vector<int> kids;
        for (const auto& p : andParts) kids.push_back(compileBool(c, p, cache));
        CNode n; n.op = CNode::And; n.kids = std::move(kids);
        return addCNode(c, std::move(n));
    }
    const std::string t = trimText(src);
    if (startsWithWord(t, 0, "not")) {
        CNode n; n.op = CNode::Not; n.kids = { compileBool(c, t.substr(3), cache) };
        return addCNode(c, std::move(n));
    }
    return compileAtom(c, t, cache);
}

static bool inboxHas(const RuntimeState& st, const std::string& type, const std::string& from) {
    for (const auto& m : st.inbox) if (m.type == type && (from.empty() || m.from == from)) return true;
    return false;
}

static int evalCNode(const CompiledCond& c, int idx, RuntimeState& st) {
    const CNode& n = c.nodes[(size_t)idx];
    switch (n.op) {
    case CNode::Or:
        for (int k : n.kids) { const int v = evalCNode(c, k, st); if (st.err) return 0; if (v) return 1; }
        return 0;
    case CNode::And:
        for (int k : n.kids) { const int v = evalCNode(c, k, st); if (st.err) return 0; if (!v) return 0; }
        return 1;
    case CNode::Not: {
        const int v = evalCNode(c, n.kids[0], st);
        if (st.err) return 0;
        return v ? 0 : 1;
    }
    case CNode::AlertFrom: return inboxHas(st, n.a, n.b) ? 1 : 0;
    case CNode::MessageApprob: {
        /* Gwenaël, 02/12 : le message est lu une seule fois ; il est remplacé par le prochain qui
           arrive (avant, le même vieux message répondait « DONE » à chaque tour de boucle). */
        const auto& lr = st.lastReceived;
        if (!lr.has_value() || st.lastReceivedUsed) return 0;
        const bool hit = (lr->type == "message" && normalizeText(lr->text) == n.b)
                      || (lr->type == "approb" && normalizeText(lr->text) == n.a);
        if (hit) st.lastReceivedUsed = true;
        return hit ? 1 : 0;
    }
    case CNode::Bare: {
        if (!st.pendingCheck.has_value()) { st.fail("« if " + n.a + " » sans « check » immédiatement avant"); return 0; }
        auto chk = *st.pendingCheck;
        st.pendingCheck.reset();
        const Value l = evaluate(chk.first, st);
        if (st.err) return 0;
        const Value r = evaluate(chk.second, st);
        if (st.err) return 0;
        return compareOp(n.a, l, r);
    }
    case CNode::Expr: {
        const Value v = evalNode(*n.expr, n.expr->root, st);
        if (st.err) return 0;
        return truthy(v) ? 1 : 0;
    }
    }
    return 0;
}

/* ════════════════════ cache ════════════════════ */

const CompiledExpr& ExprCache::expr(const std::string& src) {
    auto it = exprs_.find(src);
    if (it != exprs_.end()) return *it->second;
    ExprCompiler compiler(src);
    auto made = std::make_unique<CompiledExpr>(compiler.take());
    const CompiledExpr& ref = *made;
    exprs_.emplace(src, std::move(made));
    return ref;
}

const CompiledCond& ExprCache::cond(const std::string& src) {
    auto it = conds_.find(src);
    if (it != conds_.end()) return *it->second;
    auto made = std::make_unique<CompiledCond>();
    made->root = compileBool(*made, trimText(src), *this);
    const CompiledCond& ref = *made;
    conds_.emplace(src, std::move(made));
    return ref;
}

/* ════════════════════ entrées publiques ════════════════════ */

Value evaluate(const std::string& src, RuntimeState& st) {
    if (st.err) return Value{ 0.0 };
    const CompiledExpr& e = st.cache.expr(src);
    return evalNode(e, e.root, st);
}

int evalCondition(const std::string& src, RuntimeState& st) {
    if (st.err) return 0;
    const CompiledCond& c = st.cache.cond(src);
    return evalCNode(c, c.root, st);
}

void precompileExpr(const std::string& src, RuntimeState& st) { st.cache.expr(src); }
void precompileCond(const std::string& src, RuntimeState& st) { st.cache.cond(src); }

int comparePublic(const std::string& op, const Value& l, const Value& r) { return compareOp(op, l, r); }

} // namespace hel
