/* ═══════════════════════════════════════════════════════════
   value.hpp — valeurs HEL-Lang : variant<num, texte>
   Port 1:1 de la sémantique JS (hel.js), sans comportement JS.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <variant>
#include <string>
#include <cmath>
#include <cctype>
#include <limits>
#include <sstream>
#include <cstdlib>
#include <cerrno>
#include <cstdio>

namespace hel {

using Value = std::variant<double, std::string>;

inline double round2(double v) {
    return std::round((v + std::numeric_limits<double>::epsilon()) * 100.0) / 100.0;
}
inline bool isNumber(const Value& v) { return std::holds_alternative<double>(v); }
inline bool isString(const Value& v) { return std::holds_alternative<std::string>(v); }
inline const std::string& asString(const Value& v) { return std::get<std::string>(v); }
inline double asNumber(const Value& v) { return std::get<double>(v); }

/** Lecture d'un nombre au début d'un texte, comme std::stod mais SANS exception
    (le moteur doit compiler sans exceptions C++ pour l'extension Godot) :
    rien de lisible ou nombre hors limites → 0 (c'était déjà le résultat avec stod). */
inline double parseNumberPrefix(const std::string& t) {
    if (t.empty()) return 0;
    const char* start = t.c_str();
    char* end = nullptr;
    errno = 0;
    const double v = std::strtod(start, &end);
    if (end == start || errno == ERANGE) return 0;
    return v;
}

/** num() de la page : chaîne numérique acceptée ; on/true→1, off/false→0 ; sinon 0. */
inline double num(const Value& v) {
    if (isNumber(v)) return asNumber(v);
    const std::string& s0 = asString(v);
    std::string t; t.reserve(s0.size());
    for (char c : s0) { if (!std::isspace((unsigned char)c)) t += c; }
    if (t.empty()) return 0;
    if (t == "on" || t == "true") return 1;
    if (t == "off" || t == "false") return 0;
    return parseNumberPrefix(t);
}

/** truthy() de la page : faux pour 0, "", "off", "false", "0". */
inline bool truthy(const Value& v) {
    if (isString(v)) {
        const std::string& s = asString(v);
        if (s.empty() || s == "off" || s == "false" || s == "0") return false;
        return true;
    }
    return num(v) != 0.0;
}

inline std::string normalizeText(const std::string& s) {
    std::string out; out.reserve(s.size());
    bool inSpace = false;
    for (char c : s) {
        if (std::isspace((unsigned char)c)) { inSpace = true; continue; }
        if (inSpace && !out.empty()) out += ' ';
        inSpace = false;
        out += c;
    }
    return out;
}

inline std::string trimText(const std::string& s) {
    size_t b = s.find_first_not_of(" \t\r\n");
    if (b == std::string::npos) return "";
    size_t e = s.find_last_not_of(" \t\r\n");
    return s.substr(b, e - b + 1);
}

/** Un nombre écrit comme à l'écran : arrondi à 2 décimales, entier sans « .0 ».
    Étape G (29/11/2026) : écrit avec snprintf au lieu d'un ostringstream (c'était un des plus gros
    coûts du moteur). Le résultat est EXACTEMENT le même : « os << double » est défini par la norme
    C++ comme la conversion %g de printf avec 6 chiffres, et « os << long long » comme %lld. */
inline std::string numberToText(double v) {
    double n = round2(v);
    char buf[40];
    int len;
    if (std::floor(n) == n && std::fabs(n) < 1e15) len = std::snprintf(buf, sizeof buf, "%lld", (long long)n);
    else len = std::snprintf(buf, sizeof buf, "%g", n);
    if (len < 0) len = 0;
    if (len >= (int)sizeof buf) len = (int)sizeof buf - 1;
    for (int i = 0; i < len; ++i) if (buf[i] == ',') buf[i] = '.';   // au cas où la langue du système écrirait « 0,5 »
    return std::string(buf, (size_t)len);
}

inline std::string valueToText(const Value& v) {
    if (isNumber(v)) return numberToText(asNumber(v));
    return asString(v);
}

inline std::string lowerText(const std::string& s) {
    std::string r = s;
    for (auto& c : r) c = (char)std::tolower((unsigned char)c);
    return r;
}

/** Les comparateurs, lus une fois (étape G : sans fabriquer de texte à chaque comparaison). */
enum CompareCode : int { CMP_NONE = 0, CMP_GT, CMP_LT, CMP_GE, CMP_LE, CMP_EQ, CMP_NE };

/** > < >= <= = == dif != ; => et =< acceptés (→ >= <=) ; majuscules acceptées (comme lowerText avant). */
inline int compareCode(const std::string& op) {
    const size_t n = op.size();
    if (n == 1) {
        if (op[0] == '>') return CMP_GT;
        if (op[0] == '<') return CMP_LT;
        if (op[0] == '=') return CMP_EQ;
        return CMP_NONE;
    }
    if (n == 2) {
        const char a = op[0], b = op[1];
        if ((a == '>' && b == '=') || (a == '=' && b == '>')) return CMP_GE;
        if ((a == '<' && b == '=') || (a == '=' && b == '<')) return CMP_LE;
        if (a == '=' && b == '=') return CMP_EQ;
        if (a == '!' && b == '=') return CMP_NE;
        return CMP_NONE;
    }
    if (n == 3 && std::tolower((unsigned char)op[0]) == 'd' && std::tolower((unsigned char)op[1]) == 'i'
        && std::tolower((unsigned char)op[2]) == 'f') return CMP_NE;
    return CMP_NONE;
}

/** compare() de la page, avec un comparateur déjà lu (compareCode). */
inline int compareValues(int code, const Value& l, const Value& r) {
    const bool bothStrings = isString(l) && isString(r);
    auto isNumStr = [](const std::string& s) {
        if (s.empty()) return false;
        for (char c : s) if (!(std::isdigit((unsigned char)c) || c == '.' || c == '-')) return false;
        return true;
    };
    if (bothStrings && !isNumStr(trimText(asString(l))) && !isNumStr(trimText(asString(r)))) {
        if (code == CMP_EQ) return asString(l) == asString(r) ? 1 : 0;
        if (code == CMP_NE) return asString(l) != asString(r) ? 1 : 0;
        return 0;
    }
    const double a = num(l), b = num(r);
    switch (code) {
    case CMP_GT: return a > b ? 1 : 0;
    case CMP_LT: return a < b ? 1 : 0;
    case CMP_GE: return a >= b ? 1 : 0;
    case CMP_LE: return a <= b ? 1 : 0;
    case CMP_EQ: return round2(a) == round2(b) ? 1 : 0;
    case CMP_NE: return round2(a) != round2(b) ? 1 : 0;
    default: return 0;
    }
}

/** compare() de la page. > < >= <= = == dif ; => et =< acceptés (→ >= <=). */
inline int compareOp(const std::string& op, const Value& l, const Value& r) {
    return compareValues(compareCode(op), l, r);
}

/** Erreur d'exécution : message + ligne (0 = la ligne de l'instruction en cours).
    Depuis l'étape C (29/11/2026), le moteur n'utilise PLUS d'exceptions C++ : une erreur est
    rangée dans RuntimeState::err (voir runtime.hpp), puis le moteur pas à pas la traite. */
struct RuntimeError {
    std::string message;
    int line = 0;
};

} // namespace hel
