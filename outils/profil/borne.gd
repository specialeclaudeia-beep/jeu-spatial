extends Node
## Borne de chronométrage : une au début (priorité -10000), une à la fin (+10000) des _process et _physics_process.
var debut := true
var t_proc := 0
var t_phys := 0
var cumul_proc := 0.0
var cumul_phys := 0.0
var pas_phys := 0
var autre: Node

func _process(_d: float) -> void:
	if debut:
		t_proc = Time.get_ticks_usec()
	else:
		autre_cumul_proc(Time.get_ticks_usec() - autre.t_proc)

func _physics_process(_d: float) -> void:
	if debut:
		t_phys = Time.get_ticks_usec()
	else:
		autre.cumul_phys += (Time.get_ticks_usec() - autre.t_phys) / 1000.0
		autre.pas_phys += 1

func autre_cumul_proc(us: int) -> void:
	autre.cumul_proc += us / 1000.0
