class_name SimModule
extends RefCounted
## Base for the plain-data modules owned by the HarborSim facade.
## Modules keep a weak reference to the facade so the facade <-> module link
## never forms a RefCounted cycle (cycles are never freed and leak at exit).

var _sim_ref: WeakRef
## Harbor this module belongs to. Company-wide modules stay on the home harbor.
var harbor_id: String = SimHarbor.HOME


func _init(p_sim: RefCounted = null) -> void:
	if p_sim != null:
		_sim_ref = weakref(p_sim)


## The owning facade. Modules reach siblings and signals through it.
func sim() -> HarborSim:
	return _sim_ref.get_ref() as HarborSim if _sim_ref != null else null


## Offset that gives each branch its own hiring board and boat listings.
func harbor_seed() -> int:
	return 0 if harbor_id == SimHarbor.HOME else absi(harbor_id.hash()) % 100003


## Save key for this module inside the v2 save's "modules" dictionary.
func module_id() -> String:
	return ""


func to_dict() -> Dictionary:
	return {}


func from_dict(_data: Dictionary) -> void:
	pass


static func load_json_list(path: String, key: String, out_list: Array[Dictionary], out_map: Dictionary) -> void:
	out_list.clear()
	out_map.clear()
	if not FileAccess.file_exists(path):
		push_error("HarborSim: missing data file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has(key):
		push_error("HarborSim: invalid JSON in %s" % path)
		return
	for item in parsed[key]:
		if typeof(item) == TYPE_DICTIONARY and item.has("id"):
			out_list.append(item)
			out_map[str(item["id"])] = item


static func copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			if typeof(item) == TYPE_DICTIONARY:
				out.append((item as Dictionary).duplicate(true))
	return out


static func copy_dict(raw: Variant) -> Dictionary:
	return (raw as Dictionary).duplicate(true) if typeof(raw) == TYPE_DICTIONARY else {}
