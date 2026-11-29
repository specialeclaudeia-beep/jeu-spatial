/* lexer.hpp — tokenisation des expressions (noms, nombres, chaînes, opérateurs). */
#pragma once
#include <string>
#include <vector>
#include <optional>
#include "value.hpp"

namespace hel {

struct Token {
    std::string value;
    bool isNumber = false;
    bool isString = false;
    bool isPrime = false;   // suffixe prime '
};

struct Tokenized {
    std::vector<Token> tokens;
    std::vector<std::string> bad;  // caractères invalides rencontrés
};

Tokenized tokenizeExpr(const std::string& src);
std::string unquote(const std::string& raw);   // strip "…" + déséchapper \" et \#
bool isComparatorToken(const std::string& v);

} // namespace hel
