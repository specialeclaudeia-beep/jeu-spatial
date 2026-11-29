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

} // namespace hel
