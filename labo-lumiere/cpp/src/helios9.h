// HELIOS-9 dans Godot (étape E, 29/11/2026) : la classe Helios9 enveloppe le CHEF D'ORCHESTRE du moteur
// HEL-Lang (helios9/engine-cpp/src/orchestrator.hpp), compilé dans la même extension « lumiere » (pas de
// deuxième extension, règle de Gwenaël). Le moteur C++ est la seule source de vérité du langage : cette
// classe ne fait que traduire les types (String, Dictionary, Array de Godot ↔ std::string du moteur).
//
// Les noms des fonctions sont ceux du cahier des charges : create, start, update_inputs, tick, pause,
// resume, stop, destroy (puis l'étape D : appareils, réseau, machines et UPLOAD).
//
// GDScript :
//   var h = ClassDB.instantiate("Helios9")
//   var m = h.add_machine({"name": "ordinateur de bord", "devices": ["nez bas"], "nominal": {"nez bas": 6000.0}})
//   var r = h.upload("tangage.program", texte, false, m)      # installe ET lance (vérifié d'abord)
//   h.update_inputs(0, {"joystick": Vector2(0, 500)})          # stick gauche, −1000…1000
//   h.tick(1)                                                  # 1 tick = 1/60 s de jeu
//   for d in h.devices(r["computers"][0]): print(d["name"], d["state"], d["power"])
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <memory>

namespace hel {
class Orchestrator;
}

namespace godot {

class Helios9 : public RefCounted {
	GDCLASS(Helios9, RefCounted)

public:
	Helios9();
	~Helios9();

	// ── le moteur ──
	static String version();
	// Vérifie un programme sans le lancer : {"ok", "errors": [{"line", "message"}], "warnings": [...]}.
	// devices = la table des appareils du jeu ; exact = rien d'autre n'existe (mode réel).
	static Dictionary check(const String &source, const PackedStringArray &devices, bool exact, const String &computer_name, const Dictionary &sensors = Dictionary());
	// LA table des commandes (forme, aide, mots colorés), pour l'éditeur (étape F) : texte JSON.
	static String commands_json();

	// ── un ordinateur ──
	// spec : {"name", "ip", "test" (bool), "test_ticks", "seed", "budget", "trace_lines" (bool),
	//         "devices" (noms), "nominal" ({nom: poussée max en N}), "default_nominal", "exact_devices" (bool)}
	int create(const String &source, const Dictionary &spec);
	bool start(int id);
	// inputs : {"joystick": Vector2 (−1000…1000), "sensors": {nom: valeur}, "keys": [touches tenues]}.
	// id = 0 : tous les ordinateurs.
	bool update_inputs(int id, const Dictionary &inputs);
	// message : {"type": "message" | "alert" | "approb", "from": adresse, "text"} (lu au tick suivant).
	bool deliver(int id, const Dictionary &message);
	// Avance tous les ordinateurs en marche de « count » ticks (1 tick = 1/60 s de jeu).
	void tick(int count);
	bool pause(int id);
	bool resume(int id);
	bool stop(int id);
	bool destroy(int id);
	bool set_online(int id, bool online);
	bool is_online(int id) const;

	// Ce que l'ordinateur a écrit depuis le dernier appel (puis c'est vidé) :
	// {"lines": [{"type", "text", "tick"}], "events": [{"type", "line", "detail", "ticks", "tick", "data"}]}.
	// with_events = false : seulement les lignes (plus léger, pour le jeu). hidden_types : lignes de ces types
	// jetées sans être converties (le jeu n'affiche pas les « machine » de chaque tick).
	// Étape G : event_types non vide = seuls les événements de ces types sont convertis (l'éditeur ne lit que « done » :
	// un programme qui calcule sans arrêt en fabrique des milliers par image).
	Dictionary take_output(int id, bool with_events, const PackedStringArray &hidden_types, const PackedStringArray &event_types);
	// Étape G (29/11/2026) : garder les événements ? (vrai au départ). Le jeu ne lit que les lignes de ses ordinateurs :
	// il les coupe, et le moteur ne les fabrique plus du tout (mesuré : c'était la moitié du temps d'un programme).
	void set_events_kept(bool keep);
	bool events_kept() const;
	// L'état de ses appareils, à appliquer dans le jeu : [{"name", "state": "on"|"off", "power": N|null, "nominal": N|null}]
	Array devices(int id) const;
	// Les appareils que son programme commande (le jeu les sort de la répartition automatique).
	PackedStringArray program_devices(int id) const;
	// Pour le jeu, à chaque tick (léger, sans JSON) : pour chaque nom, 2 nombres : allumé (1) ou non (0), puis la
	// puissance réglée par le programme (−1 s'il n'en a réglé aucune).
	PackedFloat64Array device_states(int id, const PackedStringArray &names) const;
	bool exists(int id) const;
	String status_name(int id) const;   // « créé », « en marche », « en pause », « fini », « en erreur », « arrêté », « refusé »
	Dictionary status(int id) const;    // {"id", "name", "status", "test", "ticks", "ip", "machine", "file", "version", "errors", "warnings"…}
	int computer_ticks(int id) const;
	int ticks() const;
	PackedInt32Array ids() const;
	int count() const;

	// ── machines et UPLOAD (étape D) ──
	// spec : {"name", "ip", "devices" (noms), "nominal" ({nom: N}), "budget", "seed"}
	int add_machine(const Dictionary &spec);
	bool remove_machine(int machine_id);
	bool set_machine_online(int machine_id, bool online);
	bool machine_exists(int machine_id) const;
	// Installe le programme (vérifié d'abord sur chaque machine visée) et le lance :
	// {"ok", "version", "lines": [{"type", "text", "tick"}], "updated", "skipped", "computers"}.
	Dictionary upload(const String &file, const String &source, bool shared, int owner_machine);
	int installed_computer(int machine_id, const String &file) const;
	int installed_version(int machine_id, const String &file) const;
	Dictionary installations() const;

protected:
	static void _bind_methods();

private:
	std::unique_ptr<hel::Orchestrator> orch_;
};

} // namespace godot
