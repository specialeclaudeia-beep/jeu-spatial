# HELIOS-9 · moteur HEL-Lang en C++
CXX      ?= g++
CXXFLAGS ?= -std=c++17 -O2 -Wall -Wextra -Isrc
# Chemin vers l'Emscripten « deb-extract » utilisé ici, ou un emcc du PATH (Debian : apt-get install emscripten).
# Voir README.md, section « Construire le module WASM », pour la recette exacte validée sur cette machine.
EMCC         ?= emcc
EM_CONFIG    ?=
LD_BINARYEN  ?=

SRC := src/ast.cpp src/lexer.cpp src/sensors.cpp src/expr.cpp src/commands.cpp src/parser.cpp src/analyzer.cpp src/interpreter.cpp src/capi.cpp
OBJ := $(SRC:src/%.cpp=build/%.o)

.PHONY: all test cli wasm clean

all: cli test

build:
	mkdir -p build

build/%.o: src/%.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

cli: $(OBJ) build/hel.o
	$(CXX) $(CXXFLAGS) build/hel.o $(filter-out build/capi.o,$(OBJ)) -o build/hel

build/hel.o: cli/hel.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

# Trois programmes de tests : test_main (les vérifications d'Arena), test_noms_et_puissance
# (étape A du 29/11 : noms composés, puissance proportionnelle, ABI C) et test_verification
# (étape B du 29/11 : vérification en C++, table des commandes, start (état), unwait seul).
test: $(filter-out build/capi.o,$(OBJ)) build/test_hel.o build/test_noms.o build/test_verif.o build/capi.o
	$(CXX) $(CXXFLAGS) $(filter-out build/capi.o,$(OBJ)) build/test_hel.o -o build/test_hel
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_noms.o -o build/test_noms
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_verif.o -o build/test_verif
	./build/test_hel
	./build/test_noms
	./build/test_verif

build/test_hel.o: tests/test_main.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_noms.o: tests/test_noms_et_puissance.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_verif.o: tests/test_verification.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

# WASM pour le pont navigateur — nécessite la décharge Emscripten (voir README, section « Emscripten »)
# dir de sortie du pont web (défaut : js/bridge/wasm du repo racine starship-ide)
WEB_BRIDGE_DIR ?= ../js/bridge/wasm
wasm: $(SRC)
	mkdir -p $(WEB_BRIDGE_DIR)
	$(EMCC) $(SRC) -O2 -I. \
	  -s MODULARIZE=1 -s EXPORT_ES6=1 -s EXPORT_NAME=HelEngineModule -s ENVIRONMENT=web,node \
	  -s ALLOW_MEMORY_GROWTH=1 -s EXPORTED_FUNCTIONS=_hel_engine_run,_hel_engine_run_ex,_hel_engine_run_ex2,_hel_engine_check,_hel_engine_commands,_hel_engine_version,_hel_engine_free,_malloc,_free \
	  -s EXPORTED_RUNTIME_METHODS=ccall,cwrap \
	  -o $(WEB_BRIDGE_DIR)/hel_engine.js

clean:
	rm -rf build
