// HELIOS-9 dans Godot (étape E, 29/11/2026) : voir helios9.h.
#include "helios9.h"

#include "analyzer.hpp"
#include "commands.hpp"
#include "orchestrator.hpp"
#include "runtime.hpp"

#include "../../../helios9/engine-cpp/godot/hel_engine.h"

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <algorithm>
#include <string>
#include <unordered_map>
#include <vector>

using namespace godot;

namespace {

std::string texte(const String &s) {
	const CharString c = s.utf8();
	return std::string(c.get_data(), static_cast<size_t>(c.length()));
}

String vers_godot(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

// Une liste de noms : PackedStringArray ou Array (de String).
std::vector<std::string> noms(const Variant &v) {
	std::vector<std::string> out;
	if (v.get_type() == Variant::PACKED_STRING_ARRAY) {
		const PackedStringArray a = v;
		for (int64_t i = 0; i < a.size(); ++i) {
			out.push_back(texte(a[i]));
		}
	} else if (v.get_type() == Variant::ARRAY) {
		const Array a = v;
		for (int64_t i = 0; i < a.size(); ++i) {
			out.push_back(texte(String(a[i])));
		}
	}
	return out;
}

// {nom: nombre} → table du moteur (les valeurs non numériques sont ignorées).
std::unordered_map<std::string, double> nombres(const Variant &v) {
	std::unordered_map<std::string, double> out;
	if (v.get_type() != Variant::DICTIONARY) {
		return out;
	}
	const Dictionary d = v;
	const Array cles = d.keys();
	for (int64_t i = 0; i < cles.size(); ++i) {
		const Variant valeur = d[cles[i]];
		if (valeur.get_type() == Variant::FLOAT || valeur.get_type() == Variant::INT) {
			out[texte(String(cles[i]))] = static_cast<double>(valeur);
		}
	}
	return out;
}

PackedInt32Array entiers(const std::vector<int> &v) {
	PackedInt32Array out;
	for (int n : v) {
		out.push_back(n);
	}
	return out;
}

Array lignes(const std::vector<hel::OutputLine> &v) {
	Array out;
	for (const auto &l : v) {
		Dictionary d;
		d["type"] = vers_godot(l.type);
		d["text"] = vers_godot(l.text);
		d["tick"] = static_cast<int64_t>(l.tick);
		out.push_back(d);
	}
	return out;
}

Array diagnostics(const std::vector<hel::Diagnostic> &v) {
	Array out;
	for (const auto &e : v) {
		Dictionary d;
		d["line"] = e.line;
		d["message"] = vers_godot(e.msg);
		out.push_back(d);
	}
	return out;
}

// Les textes JSON du moteur (statusJson, devicesJson, installationsJson) lus par le JSON de Godot.
Variant lire_json(const std::string &s) {
	return JSON::parse_string(vers_godot(s));
}

} // namespace

Helios9::Helios9() :
		orch_(std::make_unique<hel::Orchestrator>()) {}

Helios9::~Helios9() = default;

String Helios9::version() {
	return String::utf8(hel_engine_version());
}

Dictionary Helios9::check(const String &source, const PackedStringArray &devices, bool exact, const String &computer_name, const Dictionary &sensors) {
	hel::AnalyzeContext ctx;
	ctx.devices = noms(devices);
	ctx.exactDevices = exact;
	ctx.computerName = texte(computer_name);
	ctx.sensors = nombres(sensors);   // 0.17 : capteurs posés dans l'atelier
	const hel::Analysis a = hel::analyzeSource(texte(source), ctx);
	Dictionary d;
	d["ok"] = a.ok();
	d["errors"] = diagnostics(a.errors);
	d["warnings"] = diagnostics(a.warnings);
	return d;
}

String Helios9::commands_json() {
	return vers_godot(hel::commandsJson());
}

int Helios9::create(const String &source, const Dictionary &spec) {
	hel::ComputerSpec s;
	s.name = texte(String(spec.get("name", "")));
	s.localIp = texte(String(spec.get("ip", "")));
	s.testMode = bool(spec.get("test", false));
	s.testTicks = static_cast<long long>(int64_t(spec.get("test_ticks", 600)));
	s.seed = static_cast<uint64_t>(int64_t(spec.get("seed", 42)));
	s.budget = int(spec.get("budget", hel::DEFAULT_BUDGET));
	s.traceLines = bool(spec.get("trace_lines", false));
	s.devices = noms(spec.get("devices", Variant()));
	s.nominalPower = nombres(spec.get("nominal", Variant()));
	s.defaultNominalPower = double(spec.get("default_nominal", 2000.0));
	s.exactDevices = bool(spec.get("exact_devices", false));
	s.sensors = nombres(spec.get("sensors", Variant()));   // 0.17 : capteurs (nom → valeur au hangar)
	return orch_->create(texte(source), s);
}

bool Helios9::start(int id) { return orch_->start(id); }

bool Helios9::update_inputs(int id, const Dictionary &inputs) {
	hel::Inputs in;
	const Variant joy = inputs.get("joystick", Variant());
	if (joy.get_type() == Variant::VECTOR2) {
		const Vector2 j = joy;
		in.joystickX = j.x;
		in.joystickY = j.y;
	}
	in.sensors = nombres(inputs.get("sensors", Variant()));
	in.keysDown = noms(inputs.get("keys", Variant()));
	return orch_->updateInputs(id, in);
}

bool Helios9::deliver(int id, const Dictionary &message) {
	hel::Message m;
	m.type = texte(String(message.get("type", "message")));
	m.from = texte(String(message.get("from", "")));
	m.text = texte(String(message.get("text", "")));
	return orch_->deliver(id, m);
}

void Helios9::tick(int count) {
	for (int i = 0; i < count; ++i) {
		orch_->tick();
	}
}

bool Helios9::pause(int id) { return orch_->pause(id); }
bool Helios9::resume(int id) { return orch_->resume(id); }
bool Helios9::stop(int id) { return orch_->stop(id); }
bool Helios9::destroy(int id) { return orch_->destroy(id); }
bool Helios9::set_online(int id, bool online) { return orch_->setOnline(id, online); }
bool Helios9::is_online(int id) const { return orch_->online(id); }

void Helios9::set_events_kept(bool keep) { orch_->setEventsKept(keep); }
bool Helios9::events_kept() const { return orch_->eventsKept(); }

Dictionary Helios9::take_output(int id, bool with_events, const PackedStringArray &hidden_types, const PackedStringArray &event_types) {
	hel::Output o = orch_->takeOutput(id);
	Dictionary d;
	if (hidden_types.is_empty()) {
		d["lines"] = lignes(o.lines);
	} else {
		const std::vector<std::string> caches = noms(hidden_types);
		std::vector<hel::OutputLine> gardees;
		for (auto &l : o.lines) {
			bool cache = false;
			for (const auto &t : caches) {
				cache = cache || l.type == t;
			}
			if (!cache) {
				gardees.push_back(std::move(l));
			}
		}
		d["lines"] = lignes(gardees);
	}
	Array evts;
	if (with_events) {
		const std::vector<std::string> types = noms(event_types);
		for (const auto &e : o.events) {
			if (!types.empty() && std::find(types.begin(), types.end(), e.type) == types.end()) {
				continue;   // pas demandé : jeté sans être converti
			}
			Dictionary de;
			de["type"] = vers_godot(e.type);
			de["line"] = e.line;
			de["detail"] = vers_godot(e.detail);
			de["ticks"] = static_cast<int64_t>(e.ticks);
			de["tick"] = static_cast<int64_t>(e.tick);
			Dictionary data;
			for (const auto &[k, v] : e.data) {
				data[vers_godot(k)] = vers_godot(v);
			}
			de["data"] = data;
			evts.push_back(de);
		}
	}
	d["events"] = evts;
	return d;
}

Array Helios9::devices(int id) const {
	const Variant v = lire_json(orch_->devicesJson(id));
	if (v.get_type() != Variant::DICTIONARY) {
		return Array();
	}
	const Dictionary d = v;
	return d.get("devices", Array());
}

PackedStringArray Helios9::program_devices(int id) const {
	PackedStringArray out;
	for (const auto &n : orch_->programDevices(id)) {
		out.push_back(vers_godot(n));
	}
	return out;
}

PackedFloat64Array Helios9::device_states(int id, const PackedStringArray &names) const {
	PackedFloat64Array out;
	out.resize(names.size() * 2);
	const hel::RuntimeState *st = orch_->state(id);
	for (int64_t i = 0; i < names.size(); ++i) {
		double allume = 0.0;
		double puissance = -1.0;
		if (st) {
			const std::string n = texte(names[i]);
			const auto m = st->machines.find(n);
			if (m != st->machines.end() && m->second == "on") {
				allume = 1.0;
			}
			const auto p = st->powers.find(n);
			if (p != st->powers.end()) {
				puissance = p->second;
			}
		}
		out.set(2 * i, allume);
		out.set(2 * i + 1, puissance);
	}
	return out;
}

bool Helios9::exists(int id) const { return orch_->exists(id); }

String Helios9::status_name(int id) const {
	if (!orch_->exists(id)) {
		return String();
	}
	return String::utf8(hel::computerStatusName(orch_->status(id)));
}

Dictionary Helios9::status(int id) const {
	const Variant v = lire_json(orch_->statusJson(id));
	return v.get_type() == Variant::DICTIONARY ? Dictionary(v) : Dictionary();
}

int Helios9::computer_ticks(int id) const { return static_cast<int>(orch_->computerTicks(id)); }
int Helios9::ticks() const { return static_cast<int>(orch_->ticks()); }
PackedInt32Array Helios9::ids() const { return entiers(orch_->ids()); }
int Helios9::count() const { return static_cast<int>(orch_->count()); }

int Helios9::add_machine(const Dictionary &spec) {
	hel::MachineSpec m;
	m.name = texte(String(spec.get("name", "")));
	m.ip = texte(String(spec.get("ip", "")));
	m.devices = noms(spec.get("devices", Variant()));
	m.nominalPower = nombres(spec.get("nominal", Variant()));
	m.sensors = nombres(spec.get("sensors", Variant()));   // 0.17 : capteurs posés dans l'atelier
	m.budget = int(spec.get("budget", hel::DEFAULT_BUDGET));
	m.seed = static_cast<uint64_t>(int64_t(spec.get("seed", 42)));
	return orch_->addMachine(m);
}

bool Helios9::remove_machine(int machine_id) { return orch_->removeMachine(machine_id); }
bool Helios9::set_machine_online(int machine_id, bool online) { return orch_->setMachineOnline(machine_id, online); }
bool Helios9::machine_exists(int machine_id) const { return orch_->machineExists(machine_id); }

Dictionary Helios9::upload(const String &file, const String &source, bool shared, int owner_machine) {
	hel::UploadRequest r;
	r.file = texte(file);
	r.source = texte(source);
	r.shared = shared;
	r.owner = owner_machine;
	const hel::UploadReport rep = orch_->upload(r);
	Dictionary d;
	d["ok"] = rep.ok;
	d["version"] = rep.version;
	d["lines"] = lignes(rep.lines);
	d["updated"] = entiers(rep.updated);
	d["skipped"] = entiers(rep.skipped);
	d["computers"] = entiers(rep.computers);
	return d;
}

int Helios9::installed_computer(int machine_id, const String &file) const { return orch_->installedComputer(machine_id, texte(file)); }
int Helios9::installed_version(int machine_id, const String &file) const { return orch_->installedVersion(machine_id, texte(file)); }

Dictionary Helios9::installations() const {
	const Variant v = lire_json(orch_->installationsJson());
	return v.get_type() == Variant::DICTIONARY ? Dictionary(v) : Dictionary();
}

void Helios9::_bind_methods() {
	ClassDB::bind_static_method("Helios9", D_METHOD("version"), &Helios9::version);
	ClassDB::bind_static_method("Helios9", D_METHOD("check", "source", "devices", "exact", "computer_name", "sensors"), &Helios9::check, DEFVAL(Dictionary()));
	ClassDB::bind_static_method("Helios9", D_METHOD("commands_json"), &Helios9::commands_json);
	ClassDB::bind_method(D_METHOD("create", "source", "spec"), &Helios9::create);
	ClassDB::bind_method(D_METHOD("start", "id"), &Helios9::start);
	ClassDB::bind_method(D_METHOD("update_inputs", "id", "inputs"), &Helios9::update_inputs);
	ClassDB::bind_method(D_METHOD("deliver", "id", "message"), &Helios9::deliver);
	ClassDB::bind_method(D_METHOD("tick", "count"), &Helios9::tick, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("pause", "id"), &Helios9::pause);
	ClassDB::bind_method(D_METHOD("resume", "id"), &Helios9::resume);
	ClassDB::bind_method(D_METHOD("stop", "id"), &Helios9::stop);
	ClassDB::bind_method(D_METHOD("destroy", "id"), &Helios9::destroy);
	ClassDB::bind_method(D_METHOD("set_online", "id", "online"), &Helios9::set_online);
	ClassDB::bind_method(D_METHOD("is_online", "id"), &Helios9::is_online);
	ClassDB::bind_method(D_METHOD("take_output", "id", "with_events", "hidden_types", "event_types"), &Helios9::take_output, DEFVAL(true), DEFVAL(PackedStringArray()), DEFVAL(PackedStringArray()));
	ClassDB::bind_method(D_METHOD("set_events_kept", "keep"), &Helios9::set_events_kept);
	ClassDB::bind_method(D_METHOD("events_kept"), &Helios9::events_kept);
	ClassDB::bind_method(D_METHOD("device_states", "id", "names"), &Helios9::device_states);
	ClassDB::bind_method(D_METHOD("devices", "id"), &Helios9::devices);
	ClassDB::bind_method(D_METHOD("program_devices", "id"), &Helios9::program_devices);
	ClassDB::bind_method(D_METHOD("exists", "id"), &Helios9::exists);
	ClassDB::bind_method(D_METHOD("status_name", "id"), &Helios9::status_name);
	ClassDB::bind_method(D_METHOD("status", "id"), &Helios9::status);
	ClassDB::bind_method(D_METHOD("computer_ticks", "id"), &Helios9::computer_ticks);
	ClassDB::bind_method(D_METHOD("ticks"), &Helios9::ticks);
	ClassDB::bind_method(D_METHOD("ids"), &Helios9::ids);
	ClassDB::bind_method(D_METHOD("count"), &Helios9::count);
	ClassDB::bind_method(D_METHOD("add_machine", "spec"), &Helios9::add_machine);
	ClassDB::bind_method(D_METHOD("remove_machine", "machine_id"), &Helios9::remove_machine);
	ClassDB::bind_method(D_METHOD("set_machine_online", "machine_id", "online"), &Helios9::set_machine_online);
	ClassDB::bind_method(D_METHOD("machine_exists", "machine_id"), &Helios9::machine_exists);
	ClassDB::bind_method(D_METHOD("upload", "file", "source", "shared", "owner_machine"), &Helios9::upload);
	ClassDB::bind_method(D_METHOD("installed_computer", "machine_id", "file"), &Helios9::installed_computer);
	ClassDB::bind_method(D_METHOD("installed_version", "machine_id", "file"), &Helios9::installed_version);
	ClassDB::bind_method(D_METHOD("installations"), &Helios9::installations);
}
