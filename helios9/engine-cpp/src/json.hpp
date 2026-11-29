/* json.hpp — échappement JSON minimal (la sortie du moteur est construite à la main). */
#pragma once
#include <cstdio>
#include <string>

namespace hel {

inline std::string jsonEscape(const std::string& in) {
    std::string out;
    out.reserve(in.size() + 8);
    for (unsigned char c : in) {
        switch (c) {
            case '"':  out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b";  break;
            case '\f': out += "\\f";  break;
            case '\n': out += "\\n";  break;
            case '\r': out += "\\r";  break;
            case '\t': out += "\\t";  break;
            default:
                if (c < 0x20) { char buf[8]; std::snprintf(buf, sizeof buf, "\\u%04x", (unsigned)c); out += buf; }
                else out += (char)c;
        }
    }
    return out;
}
inline std::string jsonString(const std::string& s) { return "\"" + jsonEscape(s) + "\""; }

} // namespace hel
