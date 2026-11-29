/* parser.hpp — construction + normalisation de l'AST. */
#pragma once
#include <memory>
#include <vector>
#include <string>
#include "ast.hpp"

namespace hel {

struct ParsedProgram {
    Program program;
};

ParsedProgram parseProgram(const std::string& source);

/** Nom d'appareil (ou de sonde) : un ou plusieurs mots séparés par des espaces,
    comme `engine`, `engine 2`, `thruster left`, `roue arrière gauche`.
    Un mot = lettres (a-z, A-Z et lettres latines accentuées, en UTF-8), chiffres, `_`.
    Le premier mot commence par une lettre ou `_` (comme un nom de variable).
    Le nom est gardé tel qu'il est écrit (espaces compris) : il doit correspondre
    exactement au nom donné par le jeu (page Notion, § 13). */
bool isDeviceName(const std::string& name);

} // namespace hel
