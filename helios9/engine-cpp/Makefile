# HELIOS-9 · moteur HEL-Lang en C++
CXX      ?= g++
CXXFLAGS ?= -std=c++17 -O2 -Wall -Wextra -Isrc
# Chemin vers l'Emscripten « deb-extract » utilisé ici, ou un emcc du PATH (Debian : apt-get install emscripten).
# Voir README.md, section « Construire le module WASM », pour la recette exacte validée sur cette machine.
EMCC         ?= emcc
EM_CONFIG    ?=
LD_BINARYEN  ?=

SRC := src/ast.cpp src/lexer.cpp src/sensors.cpp src/expr.cpp src/commands.cpp src/parser.cpp src/analyzer.cpp src/executor.cpp src/orchestrator.cpp src/network.cpp src/installer.cpp src/interpreter.cpp src/capi.cpp
OBJ := $(SRC:src/%.cpp=build/%.o)

.PHONY: all test cli wasm clean sans-exceptions mesure

all: cli test

build:
	mkdir -p build

build/%.o: src/%.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

cli: $(OBJ) build/hel.o
	$(CXX) $(CXXFLAGS) build/hel.o $(filter-out build/capi.o,$(OBJ)) -o build/hel

build/hel.o: cli/hel.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

# Quatre programmes de tests : test_main (les vérifications d'Arena), test_noms_et_puissance
# (étape A du 29/11 : noms composés, puissance proportionnelle, ABI C), test_verification
# (étape B du 29/11 : vérification en C++, table des commandes, start (état), unwait seul) et
# test_pas_a_pas (étape C du 29/11 : moteur pas à pas, chef d'orchestre, mode réel, TEST borné) et
# test_reseau (étape D du 29/11 : table des appareils du jeu, réseau entre ordinateurs, confirm, UPLOAD) et
# test_branchement (étape E du 29/11 : ce dont le jeu a besoin, appareils commandés par un programme).
# test_mesures (étape G du 29/11 : le moteur plus rapide donne exactement les mêmes résultats ; pire cas borné).
# test_reponses (02/12 : réponses de Gwenaël, points 12, 25 et 54).
# « sans-exceptions » : tout le moteur doit compiler sans exceptions C++, comme godot-cpp par défaut.
test: $(filter-out build/capi.o,$(OBJ)) build/test_hel.o build/test_noms.o build/test_verif.o build/test_pas.o build/test_reseau.o build/test_branchement.o build/test_mesures.o build/test_reponses.o build/capi.o sans-exceptions
	$(CXX) $(CXXFLAGS) $(filter-out build/capi.o,$(OBJ)) build/test_hel.o -o build/test_hel
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_noms.o -o build/test_noms
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_verif.o -o build/test_verif
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_pas.o -o build/test_pas
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_reseau.o -o build/test_reseau
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_branchement.o -o build/test_branchement
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_mesures.o -o build/test_mesures
	$(CXX) $(CXXFLAGS) $(OBJ) build/test_reponses.o -o build/test_reponses
	./build/test_hel
	./build/test_noms
	./build/test_verif
	./build/test_pas
	./build/test_reseau
	./build/test_branchement
	./build/test_mesures
	./build/test_reponses

NOEXCEPT_OBJ := $(SRC:src/%.cpp=build/noexcept/%.o)
sans-exceptions: $(NOEXCEPT_OBJ)
	@echo "moteur compilé sans exceptions C++ : OK"

build/noexcept/%.o: src/%.cpp $(wildcard src/*.hpp) | build
	mkdir -p build/noexcept
	$(CXX) $(CXXFLAGS) -fno-exceptions -c $< -o $@

build/test_hel.o: tests/test_main.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_noms.o: tests/test_noms_et_puissance.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_verif.o: tests/test_verification.cpp build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_pas.o: tests/test_pas_a_pas.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_reseau.o: tests/test_reseau.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_branchement.o: tests/test_branchement.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_mesures.o: tests/test_mesures.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_reponses.o: tests/test_reponses.cpp $(wildcard src/*.hpp) | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

# Étape G : les mesures du moteur (1, 10, 50, 100 ordinateurs ; programmes de scripts/helios9/mesures/).
mesure: cli
	./build/hel mesure

# WASM pour le pont navigateur — nécessite la décharge Emscripten (voir README, section « Emscripten »)
# dir de sortie du pont web (défaut : js/bridge/wasm du repo racine starship-ide)
WEB_BRIDGE_DIR ?= ../js/bridge/wasm
wasm: $(SRC)
	mkdir -p $(WEB_BRIDGE_DIR)
	$(EMCC) $(SRC) -O2 -I. \
	  -s MODULARIZE=1 -s EXPORT_ES6=1 -s EXPORT_NAME=HelEngineModule -s ENVIRONMENT=web,node \
	  -s ALLOW_MEMORY_GROWTH=1 -s EXPORTED_FUNCTIONS=_hel_engine_run,_hel_engine_run_ex,_hel_engine_run_ex2,_hel_engine_run_ex3,_hel_engine_check,_hel_engine_commands,_hel_engine_version,_hel_engine_free,_hel_orch_new,_hel_orch_free,_hel_orch_create,_hel_orch_start,_hel_orch_update_inputs,_hel_orch_deliver,_hel_orch_tick,_hel_orch_pause,_hel_orch_resume,_hel_orch_stop,_hel_orch_destroy,_hel_orch_output,_hel_orch_status,_hel_engine_check_ex,_hel_orch_create_ex,_hel_orch_set_online,_hel_orch_devices,_hel_orch_add_machine,_hel_orch_remove_machine,_hel_orch_set_machine_online,_hel_orch_upload,_hel_orch_installed,_hel_orch_installations,_hel_orch_program_devices,_malloc,_free \
	  -s EXPORTED_RUNTIME_METHODS=ccall,cwrap \
	  -o $(WEB_BRIDGE_DIR)/hel_engine.js

clean:
	rm -rf build
