#include "lexer.hpp"
#include <cctype>
#include <unordered_set>

namespace hel {

static const std::unordered_set<std::string> COMPARATORS = {
    ">", "<", ">=", "<=", "=", "==", "!=", "dif", "=>", "=<"
};
bool isComparatorToken(const std::string& v) { return COMPARATORS.count(lowerText(v)) != 0; }

/* Reconnaît UN mot de calcul qui commence exactement en q (même ordre que l'ancien TOKEN_RE de
   l'éditeur web : nombre, texte entre guillemets fermé, nom avec ' éventuel, opérateurs).
   Renvoie la longueur lue, 0 si aucun mot ne commence ici. */
static size_t tokenAt(const std::string& src, size_t q, Token& tok) {
    const size_t n = src.size();
    const char c = src[q];
    auto digit = [&](size_t k) { return k < n && std::isdigit((unsigned char)src[k]); };
    if (digit(q)) {                                   // \d+(?:\.\d+)?
        size_t j = q;
        while (digit(j)) ++j;
        if (j < n && src[j] == '.' && digit(j + 1)) { ++j; while (digit(j)) ++j; }
        tok = { src.substr(q, j - q), true, false, false };
        return j - q;
    }
    if (c == '"') {                                   // "(?:[^"\\]|\\.)*" — doit être fermé
        size_t j = q + 1;
        while (j < n) {
            if (src[j] == '\\') { if (j + 1 < n) { j += 2; continue; } return 0; }
            if (src[j] == '"') { tok = { src.substr(q, j + 1 - q), false, true, false }; return j + 1 - q; }
            ++j;
        }
        return 0;
    }
    if (std::isalpha((unsigned char)c) || c == '_') { // [A-Za-z_]\w*'?
        size_t j = q;
        while (j < n && (std::isalnum((unsigned char)src[j]) || src[j] == '_')) ++j;
        const bool prime = j < n && src[j] == '\'';
        tok = { src.substr(q, j - q), false, false, prime };
        return j - q + (prime ? 1 : 0);
    }
    static const char* const twoChars[] = { "=>", ">=", "<=", "=<", "==", "!=" };
    for (const char* op : twoChars)
        if (q + 1 < n && src[q] == op[0] && src[q + 1] == op[1]) { tok = { op, false, false, false }; return 2; }
    if (std::string("><=+-*/%(),!").find(c) != std::string::npos) { tok = { std::string(1, c), false, false, false }; return 1; }
    return 0;
}

/* Découpe une expression en mots. Ce qui ne forme aucun mot est rangé dans « bad », par
   morceaux (le texte entre deux mots, sans les espaces autour), comme l'ancien éditeur web. */
Tokenized tokenizeExpr(const std::string& src) {
    Tokenized out;
    const size_t n = src.size();
    size_t last = 0;   // fin du dernier mot lu
    size_t q = 0;
    while (q < n) {
        Token tok;
        const size_t len = std::isspace((unsigned char)src[q]) ? 0 : tokenAt(src, q, tok);
        if (len == 0) { ++q; continue; }
        const std::string gap = trimText(src.substr(last, q - last));
        if (!gap.empty()) out.bad.push_back(gap);
        out.tokens.push_back(std::move(tok));
        q += len;
        last = q;
    }
    const std::string tail = trimText(src.substr(last));
    if (!tail.empty()) out.bad.push_back(tail);
    return out;
}

std::string unquote(const std::string& raw) {
    // raw = chaîne token brute "…" — retire les guillemets et déséchappe \" et \#
    if (raw.size() >= 2 && raw.front() == '"' && raw.back() == '"') {
        std::string body = raw.substr(1, raw.size() - 2);
        std::string out; out.reserve(body.size());
        for (size_t i = 0; i < body.size(); ++i) {
            if (body[i] == '\\' && i + 1 < body.size()) {
                char n = body[++i];
                if (n == '"' || n == '#' || n == '\\') { out += n; continue; }
                out += '\\'; out += n; continue;
            }
            out += body[i];
        }
        return out;
    }
    return raw;
}

} // namespace hel
