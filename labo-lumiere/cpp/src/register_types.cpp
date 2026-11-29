// Enregistre les classes C++ auprès de Godot : lumière (ArbreLumiere, TrouDeVer), son (SyntheSon, phase 2)
// et HELIOS-9 (Helios9 : le moteur HEL-Lang des ordinateurs du vaisseau, étape E du 29/11/2026).
#include "arbre_lumiere.h"
#include "chocs_son.h"
#include "helios9.h"
#include "synthe_son.h"
#include "trou_de_ver.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void initialiser(ModuleInitializationLevel p_niveau) {
	if (p_niveau != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(ArbreLumiere);
	GDREGISTER_CLASS(TrouDeVer);   // Einstein C
	GDREGISTER_CLASS(SyntheSon);   // son, phase 2 : sons continus fabriqués en direct
	GDREGISTER_INTERNAL_CLASS(LectureSyntheSon);
	GDREGISTER_CLASS(ChocsSon);    // son, phase 3 : sons brefs fabriqués en direct
	GDREGISTER_INTERNAL_CLASS(LectureChocsSon);
	GDREGISTER_CLASS(AnalyseSon);  // son : outil des tests
	GDREGISTER_CLASS(Helios9);     // HELIOS-9 : le chef d'orchestre des ordinateurs du vaisseau (étape E)
}

static void terminer(ModuleInitializationLevel p_niveau) {}

extern "C" {
GDExtensionBool GDE_EXPORT lumiere_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialiser);
	init_obj.register_terminator(terminer);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
