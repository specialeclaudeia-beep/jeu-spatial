#include "lexer.hpp"
#include <cctype>
#include <unordered_set>

namespace hel {

static const std::unordered_set<std::string> COMPARATORS = {
    ">", "<", ">=", "<=", "=", "==", "!=", "dif", "=>", "=<"
};
bool isComparatorToken(const std::string& v) { return COMPARATORS.count(lowerText(v)) != 0; }

/* Ordre de reconnaissance identique au TOKEN_RE JS. */
Tokenized tokenizeExpr(const std::string& src) {
    Tokenized out;
    const size_t n = src.size();
    size_t i = 0;
    auto two = [&](const char* a, const char* b) {
        return i + 1 < n && src[i] == a[0] && src[i + 1] == b[0];
    };
    while (i < n) {
        char c = src[i];
        if (std::isspace((unsigned char)c)) { ++i; continue; }
        // nombre
        if (std::isdigit((unsigned char)c)) {
            size_t j = i;
            while (j < n && (std::isdigit((unsigned char)src[j]) || src[j] == '.')) ++j;
            out.tokens.push_back({ src.substr(i, j - i), true, false, false });
            i = j;
            continue;
        }
        // chaîne
        if (c == '"') {
            size_t j = i + 1;
            bool closed = false;
            while (j < n) {
                if (src[j] == '\\') { j += 2; continue; }
                if (src[j] == '"') { closed = true; ++j; break; }
                ++j;
            }
            if (!closed) { /* chaîne non terminée : garder telle quelle ; l'analyseur la signalera */ }
            out.tokens.push_back({ src.substr(i, j - i), false, true, false });
            i = j;
            continue;
        }
        // identifiants (avec éventuel prime terminal)
        if (std::isalpha((unsigned char)c) || c == '_') {
            size_t j = i;
            while (j < n && (std::isalnum((unsigned char)src[j]) || src[j] == '_')) ++j;
            bool prime = (j < n && src[j] == '\'');
            out.tokens.push_back({ src.substr(i, j - i), false, false, prime });
            if (prime) ++j;
            i = j;
            continue;
        }
        // opérateurs multi-caractères
        if (two("=", ">")) { out.tokens.push_back({ "=>", false, false, false }); i += 2; continue; }
        if (two("=", "<")) { out.tokens.push_back({ "=<", false, false, false }); i += 2; continue; }
        if (two(">", "=")) { out.tokens.push_back({ ">=", false, false, false }); i += 2; continue; }
        if (two("<", "=")) { out.tokens.push_back({ "<=", false, false, false }); i += 2; continue; }
        if (two("=", "=")) { out.tokens.push_back({ "==", false, false, false }); i += 2; continue; }
        if (two("!", "=")) { out.tokens.push_back({ "!=", false, false, false }); i += 2; continue; }
        // mono-caractères
        if (std::string("><=+-*/%(),!").find(c) != std::string::npos) {
            out.tokens.push_back({ std::string(1, c), false, false, false });
            ++i;
            continue;
        }
        // « dif » est déjà capturé comme identifiant
        // caractère inconnu
        out.bad.emplace_back(1, c);
        ++i;
    }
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
