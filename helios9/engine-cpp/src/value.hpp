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

inline std::string numberToText(double v) {
    double n = round2(v);
    std::ostringstream oss;
    if (std::floor(n) == n && std::fabs(n) < 1e15) oss << (long long)n;
    else oss << n;
    return oss.str();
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

/** compare() de la page. > < >= <= = == dif ; => et =< acceptés (→ >= <=). */
inline int compareOp(const std::string& opIn, const Value& l, const Value& r) {
    std::string op = lowerText(opIn);
    if (op == "=>") op = ">=";
    else if (op == "=<") op = "<=";
    else if (op == "dif") op = "!=";
    bool bothStrings = isString(l) && isString(r);
    auto isNumStr = [](const std::string& s) {
        if (s.empty()) return false;
        for (char c : s) if (!(std::isdigit((unsigned char)c) || c == '.' || c == '-')) return false;
        return true;
    };
    if (bothStrings && !isNumStr(trimText(asString(l))) && !isNumStr(trimText(asString(r)))) {
        if (op == "=" || op == "==") return asString(l) == asString(r) ? 1 : 0;
        if (op == "!=") return asString(l) != asString(r) ? 1 : 0;
        return 0;
    }
    double a = num(l), b = num(r);
    if (op == ">")  return a > b ? 1 : 0;
    if (op == "<")  return a < b ? 1 : 0;
    if (op == ">=") return a >= b ? 1 : 0;
    if (op == "<=") return a <= b ? 1 : 0;
    if (op == "=" || op == "==") return round2(a) == round2(b) ? 1 : 0;
    if (op == "!=") return round2(a) != round2(b) ? 1 : 0;
    return 0;
}

/** Erreur d'exécution : message + ligne (0 = la ligne de l'instruction en cours).
    Depuis l'étape C (29/11/2026), le moteur n'utilise PLUS d'exceptions C++ : une erreur est
    rangée dans RuntimeState::err (voir runtime.hpp), puis le moteur pas à pas la traite. */
struct RuntimeError {
    std::string message;
    int line = 0;
};

} // namespace hel
