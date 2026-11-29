#include "expr.hpp"
#include "lexer.hpp"
#include "sensors.hpp"
#include <regex>
#include <cmath>
#include <limits>
#include <cctype>

namespace hel {

static const Value TIME = Value{ std::string("\x01time\x01") };   // sentinel : unique, jamais issu d'un token source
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

static Value getVar(const std::string& name, RuntimeState& st) {
    auto it = st.vars.find(name);
    if (it != st.vars.end()) {
        if (!it->second.has_value())
            throw RuntimeError{ "Variable « " + name + " » supprimée par sup (affectez-la de nouveau)", 0 };
        return *it->second;
    }
    if (st.primeScope.has_value()) {
        auto& sc = *st.primeScope;
        auto p = sc.find(name);
        if (p != sc.end()) return p->second;
    }
    auto m = st.machines.find(name);
    if (m != st.machines.end()) return Value{ m->second };
    if (isSensorName(name) && name != "time") {
        for (const auto& d : SENSORS) if (d.name == name) return Value{ round2(d.baseline) };
    }
    if (name == "result") return st.lastReturn.has_value() ? *st.lastReturn : Value{ 0.0 };
    if (name == "time")   return Value{ (double)st.elapsedTicks };
    if (name == "on")     return Value{ std::string("on") };
    if (name == "off")    return Value{ std::string("off") };
    if (name == "true")   return Value{ 1.0 };
    if (name == "false")  return Value{ 0.0 };
    throw RuntimeError{ "Variable « " + name + " » non définie", 0 };
}

/* ── Évaluateur d'expressions (descente récursive) ───── */
class Expr {
public:
    Expr(const std::string& src, RuntimeState& st) : st_(st) {
        auto t = tokenizeExpr(src);
        if (!t.bad.empty()) throw RuntimeError{ "Caractère invalide « " + t.bad.front() + " » dans l'expression", 0 };
        tokens_ = std::move(t.tokens);
    }
    Value run() {
        Value v = parseOr();
        if (pos_ < tokens_.size()) throw RuntimeError{ "Élément inattendu « " + tokens_[pos_].value + " »", 0 };
        return v;
    }
private:
    RuntimeState& st_;
    std::vector<Token> tokens_;
    size_t pos_ = 0;
    const Token* peek() const { return pos_ < tokens_.size() ? &tokens_[pos_] : nullptr; }
    const Token* eat() { return pos_ < tokens_.size() ? &tokens_[pos_++] : nullptr; }
    bool eatValue(const std::string& v) {
        if (peek() && lowerText(peek()->value) == lowerText(v)) { ++pos_; return true; }
        return false;
    }

    Value toNumber(const Value& v) const { return isTime(v) ? Value{ (double)st_.elapsedTicks } : Value{ num(v) }; }

    Value parsePrimary() {
        const Token* t = peek();
        if (!t) throw RuntimeError{ "Expression tronquée", 0 };
        if (t->isNumber) { eat(); return Value{ std::stod(t->value) }; }
        if (t->isString) { eat(); return Value{ unquote(t->value) }; }
        if (t->value == "(") {
            eat();
            Value v = parseExpr();
            if (!eatValue(")")) throw RuntimeError{ "Parenthèse « ) » manquante", 0 };
            return v;
        }
        if (t->isPrime) {
            eat();
            const std::string name = t->value;
            if (!st_.primeScope.has_value()) throw RuntimeError{ "« " + name + "' » sans commande personnalisée précédente", 0 };
            auto& sc = *st_.primeScope;
            auto p = sc.find(name);
            if (p == sc.end()) throw RuntimeError{ "Variable « " + name + "' » absente de la commande personnalisée", 0 };
            return p->second;
        }
        std::string name = t->value;
        eat();
        if (name == "time") return TIME;
        if (peek() && peek()->value == "(") {
            eat(); // (
            return parseCall(name);
        }
        return getVar(name, st_);
    }

    Value parseCall(const std::string& name) {
        auto callArgs = [&](int count) {
            std::vector<Value> args;
            if (peek() && peek()->value == ")") { eat(); return args; }
            for (;;) {
                args.push_back(parseExpr());
                if (peek() && peek()->value == ",") { eat(); continue; }
                if (peek() && peek()->value == ")") { eat(); break; }
                const Token* p = peek();
                if (!p) throw RuntimeError{ "Parenthèse « ) » manquante", 0 };
                throw RuntimeError{ "Parenthèse « ) » manquante dans l'appel (trouvé « " + p->value + " »)", 0 };
            }
            if (count >= 0 && (int)args.size() != count)
                throw RuntimeError{ "Argument(s) attendus : " + std::to_string(count) + ", reçus : " + std::to_string(args.size()), 0 };
            return args;
        };

        auto numArg = [&](const Value& v) { return num(v); };

        if (name == "btwn") {
            auto a = callArgs(3);
            double x = num(a[0]), lo = num(a[1]), hi = num(a[2]);
            return Value{ (x > lo && x < hi) ? 1.0 : 0.0 };
        }
        if (name == "min") { auto a = callArgs(2); return Value{ round2(std::min(num(a[0]), num(a[1]))) }; }
        if (name == "max") { auto a = callArgs(2); return Value{ round2(std::max(num(a[0]), num(a[1]))) }; }
        if (name == "abs") { auto a = callArgs(1); return Value{ round2(std::fabs(num(a[0]))) }; }
        if (name == "simp") {
            auto a = callArgs(1);
            if (eatValue("+")) return Value{ std::ceil(num(a[0])) };
            if (eatValue("-")) return Value{ std::floor(num(a[0])) };
            throw RuntimeError{ "simp(x) exige un suffixe : simp(x)+ (arrondi supérieur) ou simp(x)- (arrondi inférieur)", 0 };
        }
        if (name == "random") {
            auto a = callArgs(2);
            int decimals = 0;
            const Token* suffix = peek();
            if (suffix && !suffix->isNumber && !suffix->isString && !suffix->isPrime) {
                if (suffix->value == "d") { decimals = 1; eat(); }
                else if (suffix->value == "c") { decimals = 2; eat(); }
            }
            double lo = num(a[0]), hi = num(a[1]);
            if (hi < lo) throw RuntimeError{ "random(x,y) : x doit être ≤ y", 0 };
            uint64_t s = st_.seed ^ (st_.ticks * 2654435761ULL + 0x9E3779B97F4A7C15ULL);
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27;
            double raw = lo + ((double)(s * 0x2545F4914F6CDD1DULL >> 11) / (double)(1ULL << 53)) * (hi - lo);
            double scale = std::pow(10.0, (double)decimals);
            return Value{ std::round(raw * scale) / scale };
        }
        throw RuntimeError{ "Fonction « " + name + " » inconnue (attendues : btwn, min, max, abs, simp, random)", 0 };
    }

    Value parseUnary() {
        if (eatValue("-")) return Value{ -num(parseUnary()) };
        if (eatValue("+")) return num(parseUnary());
        if (eatValue("!")) return Value{ truthy(parseUnary()) ? 0.0 : 1.0 };
        const Token* p = peek();
        if (p && !p->isNumber && !p->isString && p->value == "not") { eat(); return Value{ truthy(parseUnary()) ? 0.0 : 1.0 }; }
        return parsePrimary();
    }

    Value parseMulDiv() {
        Value v = parseUnary();
        for (;;) {
            const Token* p = peek();
            if (!p || (p->value != "*" && p->value != "/" && p->value != "%")) break;
            std::string op = eat()->value;
            Value r = parseUnary();
            double a = num(toNumber(v)), b = num(toNumber(r));
            if (b == 0.0 && (op == "/" || op == "%")) throw RuntimeError{ "Division par zéro", 0 };
            v = Value{ op == "*" ? round2(a * b) : op == "/" ? round2(a / b) : round2(std::fmod(a, b)) };
        }
        return v;
    }

    Value parseAddSub() {
        Value v = parseMulDiv();
        for (;;) {
            const Token* p = peek();
            if (!p || (p->value != "+" && p->value != "-")) break;
            std::string op = eat()->value;
            Value r = parseMulDiv();
            double a = num(toNumber(v)), b = num(toNumber(r));
            v = Value{ op == "+" ? round2(a + b) : round2(a - b) };
        }
        return v;
    }

    /** Comparaison, avec prise en charge spéciale de time (parenthèses = secondes). */
    Value parseComparison() {
        Value left = parseAddSub();
        for (;;) {
            const Token* p = peek();
            if (!p || !isComparatorToken(p->value)) break;
            std::string op = lowerText(eat()->value);
            bool leftIsTime = isTime(left);
            Value right;
            bool unitSeconds = false;
            if (leftIsTime && eatValue("(")) {
                Value inner = parseAddSub();
                if (!eatValue(")")) throw RuntimeError{ "Parenthèse « ) » manquante après time (…)", 0 };
                right = inner;
                unitSeconds = true; // parenthèses = secondes (60 ticks = 1 s simulée)
            } else {
                right = parseAddSub();
            }
            Value av = leftIsTime
                ? Value{ (double)(unitSeconds ? st_.elapsedTicks / 60 : st_.elapsedTicks) }
                : left;
            left = Value{ (double)compareOp(op, av, right) };
        }
        return isTime(left) ? Value{ (double)st_.elapsedTicks } : left;
    }

    Value parseAnd() {
        Value v = parseComparison();
        for (;;) {
            const Token* p = peek();
            if (p && !p->isNumber && !p->isString && p->value == "and") { eat(); Value r = parseComparison(); v = Value{ (truthy(v) && truthy(r)) ? 1.0 : 0.0 }; continue; }
            break;
        }
        return v;
    }

    Value parseOr() {
        Value v = parseAnd();
        for (;;) {
            const Token* p = peek();
            if (p && !p->isNumber && !p->isString && p->value == "or") { eat(); Value r = parseAnd(); v = Value{ (truthy(v) || truthy(r)) ? 1.0 : 0.0 }; continue; }
            break;
        }
        return v;
    }

    Value parseExpr() { return parseOr(); }
};

Value evaluate(const std::string& src, RuntimeState& st) {
    Expr e(src, st);
    return e.run();
}

/* ── Conditions : alert / message approb / check nu, and/or/not ── */

static bool inboxHas(const RuntimeState& st, const std::string& type, const std::string& from) {
    for (const auto& m : st.inbox) if (m.type == type && (from.empty() || m.from == from)) return true;
    return false;
}

static int evalAtom(const std::string& src, RuntimeState& st) {
    std::string t = trimText(src);
    // alert from ip / message from ip
    {
        std::smatch m;
        static const std::regex ALERT(R"(^(alert|message)\s+from\s+([\d.]+)$)", std::regex::icase);
        if (std::regex_match(t, m, ALERT)) return inboxHas(st, lowerText(m[1].str()), m[2].str()) ? 1 : 0;
    }
    // message approb <action>
    {
        static const std::regex APPROB(R"(^message\s+approb\s+(.+)$)", std::regex::icase);
        std::smatch m;
        if (std::regex_match(t, m, APPROB)) {
            const auto& lr = st.lastReceived;
            if (!lr.has_value()) return 0;
            std::string want = normalizeText(m[1].str());
            if (lr->type == "message" && normalizeText(lr->text) == normalizeText("approb " + want)) return 1;
            return (lr->type == "approb" && normalizeText(lr->text) == want) ? 1 : 0;
        }
    }
    // check nu (dif / = / …)
    static const std::regex BARE(R"(^(=|==|dif|!=|<|>|<=|>=|=>|=<)$)", std::regex::icase);
    if (std::regex_match(t, BARE)) {
        if (!st.pendingCheck.has_value())
            throw RuntimeError{ "« if " + t + " » sans « check » immédiatement avant", 0 };
        auto chk = *st.pendingCheck;
        st.pendingCheck.reset();
        Value l = evaluate(chk.first, st);
        Value r = evaluate(chk.second, st);
        return compareOp(t, l, r);
    }
    return truthy(evaluate(t, st)) ? 1 : 0;
}

static int evalBool(const std::string& src, RuntimeState& st) {
    auto orParts = splitTopLevel(src, "or");
    if (orParts.size() > 1) {
        for (const auto& p : orParts) if (truthy(Value{ (double)evalBool(p, st) })) return 1;
        return 0;
    }
    auto andParts = splitTopLevel(src, "and");
    if (andParts.size() > 1) {
        for (const auto& p : andParts) if (!truthy(Value{ (double)evalBool(p, st) })) return 0;
        return 1;
    }
    std::string t = trimText(src);
    if (startsWithWord(t, 0, "not")) {
        return truthy(Value{ (double)evalBool(t.substr(3), st) }) ? 0 : 1;
    }
    return evalAtom(t, st);
}

int evalCondition(const std::string& src, RuntimeState& st) {
    return evalBool(trimText(src), st);
}

int comparePublic(const std::string& op, const Value& l, const Value& r) { return compareOp(op, l, r); }

} // namespace hel
