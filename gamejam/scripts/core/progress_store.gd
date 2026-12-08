class_name ProgressStore
extends RefCounted

const TRIO_ITEM_IDS: Array[String] = ["auto_gimbal", "gardening_kit", "infinite_mirror"]
const ITEM_AUTO_GIMBAL := "auto_gimbal"
const ITEM_GARDENING_KIT := "gardening_kit"
const ITEM_INFINITE_MIRROR := "infinite_mirror"
const ITEM_ESPRESSO := "espresso"
const ITEM_CELESTIAL_RECEIVER := "celestial_receiver"
const ITEM_RED_SCARF := "red_scarf"
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const DEV_GRANT_AMOUNT := 10000
const DEV_SETTINGS_PATH := "user://game_settings.json"

static func get_shop_catalog() -> Array[Dictionary]:
	return [
		{
			"id": ITEM_AUTO_GIMBAL,
			"name": "一次性自动化云台",
			"subtitle": "风信子的二次花期",
			"desc": "仅一次，局内首次转向类型失误被自动纠正。对坠崖无效。",
			"price": 15,
			"requires_trio": false,
			"active_usable": false,
			"glowing": false,
		},
		{
			"id": ITEM_GARDENING_KIT,
			"name": "园艺套装",
			"subtitle": "何必匆忙，不妨停下脚步",
			"desc": "花园路和轨道上出现美丽的玫瑰，提供额外分数增减效果。",
			"price": 35,
			"requires_trio": false,
			"active_usable": false,
			"glowing": false,
		},
		{
			"id": ITEM_INFINITE_MIRROR,
			"name": "无暇化妆镜",
			"subtitle": "裂痕依旧",
			"desc": "自动触发：在局内免疫两次“镜子”期间的任何伤害（坠崖无效）。对分数消减无效。",
			"price": 10,
			"requires_trio": false,
			"active_usable": false,
			"glowing": false,
		},
		{
			"id": ITEM_ESPRESSO,
			"name": "浓缩咖啡",
			"subtitle": "打起精神！",
			"desc": "主动使用，使用后本存档内不再出现睡觉的列车员。",
			"price": 20,
			"requires_trio": false,
			"active_usable": true,
			"glowing": false,
		},
		{
			"id": ITEM_CELESTIAL_RECEIVER,
			"name": "天体接收器模型",
			"subtitle": "微光脉动的信号器",
			"desc": "获得后可以进入开发者模式。",
			"price": 972,
			"requires_trio": false,
			"active_usable": false,
			"glowing": true,
		},
		{
			"id": ITEM_RED_SCARF,
			"name": "红围巾",
			"subtitle": "腐殖质。",
			"desc": "腐殖质。（需先购买前三件道具后方可领取）",
			"price": 0,
			"requires_trio": true,
			"active_usable": false,
			"glowing": false,
		},
	]


static func get_shop_item(item_id: String) -> Dictionary:
	var cleaned := item_id.strip_edges()
	for entry: Dictionary in get_shop_catalog():
		if str(entry.get("id", "")) == cleaned:
			return entry
	return {}

static var current := 0
static var auto_save_listeners: Array[Callable] = []

static func add_auto_save_listener(cb: Callable) -> void:
	if not cb.is_valid():
		return
	if not auto_save_listeners.has(cb):
		auto_save_listeners.append(cb)

static func remove_auto_save_listener(cb: Callable) -> void:
	auto_save_listeners.erase(cb)

static func _notify_auto_save() -> void:
	var valid_listeners: Array[Callable] = []
	for cb: Callable in auto_save_listeners:
		if cb.is_valid():
			valid_listeners.append(cb)
	auto_save_listeners = valid_listeners
	for cb: Callable in auto_save_listeners:
		if cb.is_valid():
			cb.call()

static func path(slot: int) -> String:
	return "user://level_progress.json" if slot == 1 else "user://story_%d.json" % slot

static func remember(slot:int):
	current = slot
	var config := ConfigFile.new()
	config.set_value("story","last",slot)
	config.save("user://active_story.cfg")

static func recent() -> int:
	if current == 0:
		var config := ConfigFile.new()
		if config.load("user://active_story.cfg")==OK:
			var i := int(config.get_value("story","last",0))
			if i>=1 and i<=4 and FileAccess.file_exists(path(i)): current = i
	if current == 0:
		for i in range(1,5):
			if FileAccess.file_exists(path(i)) and (current == 0 or FileAccess.get_modified_time(path(i)) > FileAccess.get_modified_time(path(current))):
				current = i
	return current

static func empty() -> int:
	for i in range(1,5):
		if not FileAccess.file_exists(path(i)):
			return i
	return 0



static func default_progress() -> Dictionary:
	return {
		"played": false, "unlocked": 1, "stamp": "",
		"last_level": "",
		"best_score": 0,
		"story_round": 1,
		"opening_seen": false,
		"first_intro_seen": false,
		"pending_return_home": false,
		"currency": 0,
		"owned_items": [],
		"item_usage": {},
		"unlocked_endings": [],
		"espresso_used": false,
		"editor_unlock_code": "",
		"editor_unlocked": false,
		"loop_count": 0,
		"chapter_states": {},
		"dialogue_records": {"first": {}, "replay": {}, "repeatable": {}},
		"ending_flags": {},
		"dev_mode": false,
		"dev_currency_granted": false,
	}


static func load_progress(slot := 0) -> Dictionary:
	var SAVE_PATH := path(slot if slot > 0 else maxi(1,recent()))
	var progress: Dictionary = default_progress()
	if not FileAccess.file_exists(SAVE_PATH):
		return progress

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("读取游戏进度失败：%s" % error_string(FileAccess.get_open_error()))
		return progress

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("游戏进度文件格式无效，已使用默认值")
		return progress

	var data: Dictionary = parsed as Dictionary
	progress["unlocked"] = clampi(int(data.get("unlocked",data.get("story_round",1))),1,4)
	progress["stamp"] = str(data.get("stamp",""))
	progress["played"] = is_same(data.get("played"), true)
	progress["last_level"] = _normalize_level_id(data.get("last_level", ""))
	var best: Variant = data.get("best_score")
	if best is int or best is float:
		progress["best_score"] = maxi(0, int(best))
	progress["story_round"] = _normalize_story_round(data.get("story_round"))
	progress["opening_seen"] = is_same(data.get("opening_seen"), true)
	progress["first_intro_seen"] = is_same(data.get("first_intro_seen"), true)
	progress["pending_return_home"] = is_same(data.get("pending_return_home"), true)
	var money: Variant = data.get("currency", 0)
	if money is int or money is float:
		progress["currency"] = maxi(0, int(money))
	progress["owned_items"] = _normalize_string_array(data.get("owned_items", []))
	progress["item_usage"] = data.get("item_usage", {}).duplicate(true) if data.get("item_usage") is Dictionary else {}
	progress["unlocked_endings"] = _normalize_string_array(data.get("unlocked_endings", []))
	progress["espresso_used"] = is_same(data.get("espresso_used"), true)
	progress["editor_unlock_code"] = _normalize_unlock_code(data.get("editor_unlock_code", ""))
	progress["editor_unlocked"] = is_same(data.get("editor_unlocked"), true)
	var loops: Variant = data.get("loop_count", 0)
	if loops is int or loops is float:
		progress["loop_count"] = maxi(0, int(loops))
	progress["chapter_states"] = data.get("chapter_states", {}).duplicate(true) if data.get("chapter_states") is Dictionary else {}
	progress["dialogue_records"] = _normalize_dialogue_records(data.get("dialogue_records", {}))
	progress["ending_flags"] = data.get("ending_flags", {}).duplicate(true) if data.get("ending_flags") is Dictionary else {}
	progress["dev_mode"] = is_same(data.get("dev_mode"), true)
	progress["dev_currency_granted"] = is_same(data.get("dev_currency_granted"), true)
	return progress


static func save_progress(progress: Dictionary, slot: int = 0) -> Error:
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var SAVE_PATH := path(target_slot)
	var unlock_code := _normalize_unlock_code(progress.get("editor_unlock_code", ""))
	if unlock_code.is_empty():
		unlock_code = _generate_unlock_code()
	var normalized: Dictionary = {
		"stamp": Time.get_datetime_string_from_system(false,true),
		"unlocked": clampi(int(progress.get("unlocked",1)),1,4),
		"played": bool(progress.get("played", false)),
		"last_level": _normalize_level_id(progress.get("last_level", "")),
		"best_score": maxi(0, int(progress.get("best_score", 0))),
		"story_round": _normalize_story_round(progress.get("story_round")),
		"opening_seen": is_same(progress.get("opening_seen"), true),
		"first_intro_seen": is_same(progress.get("first_intro_seen"), true),
		"pending_return_home": is_same(progress.get("pending_return_home"), true),
		"currency": maxi(0, int(progress.get("currency", 0))),
		"owned_items": _normalize_string_array(progress.get("owned_items", [])),
		"item_usage": progress.get("item_usage", {}).duplicate(true) if progress.get("item_usage") is Dictionary else {},
		"unlocked_endings": _normalize_string_array(progress.get("unlocked_endings", [])),
		"espresso_used": is_same(progress.get("espresso_used"), true),
		"editor_unlock_code": unlock_code,
		"editor_unlocked": is_same(progress.get("editor_unlocked"), true),
		"loop_count": maxi(0, int(progress.get("loop_count", 0))),
		"chapter_states": progress.get("chapter_states", {}).duplicate(true) if progress.get("chapter_states") is Dictionary else {},
		"dialogue_records": _normalize_dialogue_records(progress.get("dialogue_records", {})),
		"ending_flags": progress.get("ending_flags", {}).duplicate(true) if progress.get("ending_flags") is Dictionary else {},
		"dev_mode": is_same(progress.get("dev_mode"), true),
		"dev_currency_granted": is_same(progress.get("dev_currency_granted"), true),
	}
	var temporary := SAVE_PATH + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(normalized, "\t")):
		file.close()
		return ERR_FILE_CANT_WRITE
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	var abs_tmp := ProjectSettings.globalize_path(temporary)
	var abs_dst := ProjectSettings.globalize_path(SAVE_PATH)
	var renamed := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if renamed != OK and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(abs_dst)
		renamed = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if renamed == OK:
		remember(target_slot if slot > 0 else maxi(1, current))
		_notify_auto_save()
	return renamed


static func mark_level_started(level_id: String) -> Error:
	var progress: Dictionary = load_progress()
	progress["played"] = true
	progress["last_level"] = _normalize_level_id(level_id)
	return save_progress(progress)


static func record_level_finished(level_id: String, score: int) -> Error:
	var progress: Dictionary = load_progress()
	progress["played"] = true
	progress["last_level"] = _normalize_level_id(level_id)
	progress["best_score"] = maxi(int(progress["best_score"]), score)
	progress["currency"] = int(progress.get("currency", 0)) + maxi(20, int(round(float(maxi(0, score)) * 0.25)))
	progress["story_round"] = mini(4, int(progress["story_round"])+1)
	progress["unlocked"] = maxi(progress["story_round"], progress["unlocked"])
	progress["pending_return_home"] = true
	return save_progress(progress)


static func mark_opening_seen() -> Error:
	var progress := load_progress()
	if progress["opening_seen"]:
		return OK
	progress["opening_seen"] = true
	return save_progress(progress)


static func consume_return_home() -> Error:
	var progress := load_progress()
	if not progress["pending_return_home"]:
		return OK
	progress["pending_return_home"] = false
	return save_progress(progress)


static func _normalize_story_round(value: Variant) -> int:
	return clampi(int(value),1,4) if value is int or value is float else 1


static func _normalize_level_id(value: Variant) -> String:
	return value.strip_edges() if value is String else ""


static func _normalize_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if not value is Array:
		return result
	for entry: Variant in value:
		if entry is String:
			var cleaned := (entry as String).strip_edges()
			if not cleaned.is_empty() and not result.has(cleaned):
				result.append(cleaned)
	return result


static func has_item(item_id: String, slot := 0) -> bool:
	var progress := load_progress(slot)
	return (progress.get("owned_items", []) as Array).has(item_id.strip_edges())


static func has_all_trio_items(slot := 0) -> bool:
	var progress := load_progress(slot)
	var owned: Array = progress.get("owned_items", [])
	for id: String in TRIO_ITEM_IDS:
		if not owned.has(id):
			return false
	return true


static func has_heliocentric_notes(slot := 0) -> bool:
	return has_all_trio_items(slot)


static func can_purchase_item(item_id: String, slot := 0) -> Dictionary:
	var cleaned := item_id.strip_edges()
	var item := get_shop_item(cleaned)
	var progress := load_progress(slot)
	var owned: Array[String] = _normalize_string_array(progress.get("owned_items", []))
	if owned.has(cleaned):
		return {"ok": false, "reason": "already_owned"}
	if bool(item.get("requires_trio", false)) and not has_all_trio_items(slot):
		return {"ok": false, "reason": "requires_trio"}
	var price := int(item.get("price", 0))
	if int(progress.get("currency", 0)) < price:
		return {"ok": false, "reason": "insufficient_currency"}
	return {"ok": true, "reason": "ok"}


static func purchase_item(item_id: String, price: int) -> Dictionary:
	var cleaned := item_id.strip_edges()
	if cleaned.is_empty() or price < 0:
		return {"ok": false, "reason": "invalid_args"}
	var item := get_shop_item(cleaned)
	var progress := load_progress()
	var owned: Array[String] = _normalize_string_array(progress.get("owned_items", []))
	if owned.has(cleaned):
		return {"ok": false, "reason": "already_owned"}
	if bool(item.get("requires_trio", false)):
		for req_id: String in TRIO_ITEM_IDS:
			if not owned.has(req_id):
				return {"ok": false, "reason": "requires_trio"}
	var money := int(progress.get("currency", 0))
	if money < price:
		return {"ok": false, "reason": "insufficient_currency"}
	progress["currency"] = money - price
	owned.append(cleaned)
	progress["owned_items"] = owned
	if cleaned == ITEM_CELESTIAL_RECEIVER and _normalize_unlock_code(progress.get("editor_unlock_code", "")).is_empty():
		progress["editor_unlock_code"] = _generate_unlock_code()
	var err := save_progress(progress)
	return {
		"ok": err == OK,
		"reason": "ok" if err == OK else error_string(err),
		"trio_completed": has_all_trio_items(),
		"unlock_code": str(progress.get("editor_unlock_code", "")),
	}


static func use_espresso() -> Dictionary:
	var progress := load_progress()
	var owned: Array[String] = _normalize_string_array(progress.get("owned_items", []))
	if not owned.has(ITEM_ESPRESSO):
		return {"ok": false, "reason": "not_owned"}
	if is_same(progress.get("espresso_used"), true):
		return {"ok": false, "reason": "already_used"}
	progress["espresso_used"] = true
	var usage: Dictionary = progress.get("item_usage", {}).duplicate(true)
	var bucket: Dictionary = usage.get("save", {}).duplicate(true) if usage.get("save") is Dictionary else {}
	bucket[ITEM_ESPRESSO] = int(bucket.get(ITEM_ESPRESSO, 0)) + 1
	usage["save"] = bucket
	progress["item_usage"] = usage
	var err := save_progress(progress)
	return {"ok": err == OK, "reason": "ok" if err == OK else error_string(err)}


static func is_espresso_used(slot := 0) -> bool:
	var progress := load_progress(slot)
	return is_same(progress.get("espresso_used"), true)


static func get_or_create_editor_unlock_code(slot := 0) -> String:
	var progress := load_progress(slot)
	var code := _normalize_unlock_code(progress.get("editor_unlock_code", ""))
	if code.is_empty():
		code = _generate_unlock_code()
		if slot == 0 or slot == maxi(1, recent()):
			progress["editor_unlock_code"] = code
			save_progress(progress)
	return code


static func is_chart_editor_unlocked(slot := 0) -> bool:
	var progress := load_progress(slot)
	return is_same(progress.get("editor_unlocked"), true)


static func unlock_chart_editor_with_code(input_code: String) -> Dictionary:
	var cleaned := _normalize_unlock_code(input_code)
	if cleaned.is_empty():
		return {"ok": false, "reason": "empty"}
	var progress := load_progress()
	var expected := _normalize_unlock_code(progress.get("editor_unlock_code", ""))
	if expected.is_empty():
		expected = _generate_unlock_code()
		progress["editor_unlock_code"] = expected
		save_progress(progress)
	if cleaned != expected:
		return {"ok": false, "reason": "mismatch"}
	progress["editor_unlocked"] = true
	var err := save_progress(progress)
	return {"ok": err == OK, "reason": "ok" if err == OK else error_string(err)}


static func _normalize_unlock_code(value: Variant) -> String:
	if not value is String:
		return ""
	return (value as String).strip_edges().to_upper()


static func _generate_unlock_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars := ""
	for _i in range(6):
		chars += CODE_ALPHABET[rng.randi_range(0, CODE_ALPHABET.length() - 1)]
	return "B1-" + chars


static func mark_item_used(item_id: String, scope_key: String = "save") -> Error:
	var cleaned := item_id.strip_edges()
	if cleaned.is_empty():
		return ERR_INVALID_PARAMETER
	var progress := load_progress()
	var usage: Dictionary = progress.get("item_usage", {}).duplicate(true)
	var bucket: Dictionary = usage.get(scope_key, {}).duplicate(true) if usage.get(scope_key) is Dictionary else {}
	bucket[cleaned] = int(bucket.get(cleaned, 0)) + 1
	usage[scope_key] = bucket
	progress["item_usage"] = usage
	return save_progress(progress)


static func record_ending(ending_id: String) -> Error:
	var cleaned := ending_id.strip_edges()
	if cleaned.is_empty():
		return ERR_INVALID_PARAMETER
	var progress := load_progress()
	var endings: Array[String] = _normalize_string_array(progress.get("unlocked_endings", []))
	if not endings.has(cleaned):
		endings.append(cleaned)
		progress["unlocked_endings"] = endings
		return save_progress(progress)
	return OK


static func _normalize_dialogue_records(value: Variant) -> Dictionary:
	var out: Dictionary = {"first": {}, "replay": {}, "repeatable": {}}
	if not value is Dictionary:
		return out
	var raw: Dictionary = value as Dictionary
	for key: Variant in raw:
		var cat := str(key).strip_edges()
		if cat.is_empty():
			continue
		var bucket: Variant = raw[key]
		if bucket is Dictionary:
			out[cat] = (bucket as Dictionary).duplicate(true)
	for req_cat: String in ["first", "replay", "repeatable"]:
		if not (out.get(req_cat) is Dictionary):
			out[req_cat] = {}
	return out


static func has_chapter_grade(chapter: int, slot: int = 0) -> bool:
	var state: Variant = load_progress(slot).get("chapter_states", {}).get("chapter_%d" % chapter)
	if not state is Dictionary:
		return false
	var grade: Variant = state.get("last_grade")
	return grade is String and not grade.strip_edges().is_empty()


static func complete_chapter(level_slot: int, score: int = 0, options: Dictionary = {}) -> Dictionary:
	var slot := int(options.get("slot", -1))
	var progress := load_progress(slot)
	var chapter := clampi(level_slot, 1, 4)
	var chapter_key := "chapter_%d" % chapter
	var chapter_states: Dictionary = progress.get("chapter_states", {}).duplicate(true)
	var state: Dictionary = chapter_states.get(chapter_key, {}).duplicate(true) if chapter_states.get(chapter_key) is Dictionary else {}
	var was_cleared := is_same(state.get("cleared"), true)
	var is_first_clear := not was_cleared
	state["cleared"] = true
	state["clear_count"] = int(state.get("clear_count", 0)) + 1
	state["replayed"] = was_cleared
	state["best_score"] = maxi(int(state.get("best_score", 0)), maxi(0, score))
	if options.has("grade"):
		state["last_grade"] = str(options.get("grade", ""))
	if options.has("repeatable_state") and options["repeatable_state"] is Dictionary:
		var rep: Dictionary = state.get("repeatable", {}).duplicate(true) if state.get("repeatable") is Dictionary else {}
		for k: Variant in (options["repeatable_state"] as Dictionary):
			rep[k] = options["repeatable_state"][k]
		state["repeatable"] = rep
	chapter_states[chapter_key] = state
	progress["chapter_states"] = chapter_states
	progress["played"] = true
	if options.has("level_id"):
		progress["last_level"] = _normalize_level_id(options.get("level_id", ""))
	if score > 0:
		progress["best_score"] = maxi(int(progress.get("best_score", 0)), score)
	if options.has("currency_delta"):
		progress["currency"] = maxi(0, int(progress.get("currency", 0)) + int(options.get("currency_delta", 0)))
	elif bool(options.get("award_currency", false)):
		progress["currency"] = int(progress.get("currency", 0)) + maxi(20, int(round(float(maxi(0, score)) * 0.25)))

	var current_unlocked := clampi(int(progress.get("unlocked", 1)), 1, 4)
	var current_round := _normalize_story_round(progress.get("story_round", 1))
	match chapter:
		1:
			progress["unlocked"] = maxi(current_unlocked, 2)
			progress["story_round"] = maxi(current_round, 2)
			progress["first_intro_seen"] = true
			if options.has("pending_return_home"):
				progress["pending_return_home"] = bool(options.get("pending_return_home"))
		2:
			progress["unlocked"] = maxi(current_unlocked, 3)
			progress["story_round"] = maxi(current_round, 3)
			if options.has("pending_return_home"):
				progress["pending_return_home"] = bool(options.get("pending_return_home"))
		3:
			progress["unlocked"] = maxi(current_unlocked, 4)
			progress["story_round"] = maxi(current_round, 4)
			if options.has("pending_return_home"):
				progress["pending_return_home"] = bool(options.get("pending_return_home"))
		4:
			progress["unlocked"] = 4
			progress["story_round"] = 4
			if options.has("ending_id"):
				var eid := str(options.get("ending_id", "")).strip_edges()
				if not eid.is_empty():
					var endings: Array[String] = _normalize_string_array(progress.get("unlocked_endings", []))
					if not endings.has(eid):
						endings.append(eid)
					progress["unlocked_endings"] = endings
			if bool(options.get("increment_loop", false)):
				progress["loop_count"] = maxi(0, int(progress.get("loop_count", 0))) + 1
			if options.has("pending_return_home"):
				progress["pending_return_home"] = bool(options.get("pending_return_home"))

	if options.has("ending_flags") and options["ending_flags"] is Dictionary:
		var flags: Dictionary = progress.get("ending_flags", {}).duplicate(true)
		for fk: Variant in (options["ending_flags"] as Dictionary):
			flags[fk] = options["ending_flags"][fk]
		progress["ending_flags"] = flags

	var err := save_progress(progress, slot if slot > 0 else 0)
	return {
		"ok": err == OK,
		"error": err,
		"chapter": chapter,
		"first_clear": is_first_clear,
		"unlocked": progress["unlocked"],
		"story_round": progress["story_round"],
		"first_intro_seen": progress["first_intro_seen"],
		"loop_count": progress["loop_count"],
		"progress": progress,
	}


static func is_multi_loop(slot: int = -1) -> bool:
	var progress := load_progress(slot)
	return int(progress.get("loop_count", 0)) > 0


static func start_next_loop(slot: int = -1) -> Dictionary:
	var progress := load_progress(slot)
	progress["loop_count"] = maxi(0, int(progress.get("loop_count", 0))) + 1
	progress["story_round"] = 1
	progress["pending_return_home"] = false
	progress["first_intro_seen"] = true
	var err := save_progress(progress, slot if slot > 0 else 0)
	return {
		"ok": err == OK,
		"error": err,
		"loop_count": progress["loop_count"],
		"unlocked": progress["unlocked"],
		"story_round": progress["story_round"],
		"progress": progress,
	}


static func mark_dialogue_seen(category: String, key: String, slot: int = -1) -> Error:
	var cat := category.strip_edges()
	var cleaned_key := key.strip_edges()
	if cat.is_empty() or cleaned_key.is_empty():
		return ERR_INVALID_PARAMETER
	var progress := load_progress(slot)
	var records := _normalize_dialogue_records(progress.get("dialogue_records", {}))
	var bucket: Dictionary = records.get(cat, {}).duplicate(true) if records.get(cat) is Dictionary else {}
	bucket[cleaned_key] = true
	records[cat] = bucket
	progress["dialogue_records"] = records
	return save_progress(progress, slot if slot > 0 else 0)


static func has_dialogue_seen(category: String, key: String, slot: int = -1) -> bool:
	var cat := category.strip_edges()
	var cleaned_key := key.strip_edges()
	if cat.is_empty() or cleaned_key.is_empty():
		return false
	var progress := load_progress(slot)
	var records := _normalize_dialogue_records(progress.get("dialogue_records", {}))
	var bucket: Variant = records.get(cat, {})
	if not bucket is Dictionary:
		return false
	return is_same((bucket as Dictionary).get(cleaned_key), true)


static func _read_dev_mode_setting() -> bool:
	if not FileAccess.file_exists(DEV_SETTINGS_PATH):
		return false
	var file := FileAccess.open(DEV_SETTINGS_PATH, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return is_same((parsed as Dictionary).get("dev_mode"), true)
	return false


static func _write_dev_mode_setting(enabled: bool) -> void:
	var data: Dictionary = {}
	if FileAccess.file_exists(DEV_SETTINGS_PATH):
		var rfile := FileAccess.open(DEV_SETTINGS_PATH, FileAccess.READ)
		if rfile != null:
			var parsed: Variant = JSON.parse_string(rfile.get_as_text())
			rfile.close()
			if parsed is Dictionary:
				data = (parsed as Dictionary).duplicate(true)
	data["dev_mode"] = enabled
	var wfile := FileAccess.open(DEV_SETTINGS_PATH, FileAccess.WRITE)
	if wfile != null:
		wfile.store_string(JSON.stringify(data, "  ", true))
		wfile.flush()
		wfile.close()


static func is_dev_mode(slot: int = 0) -> bool:
	if _read_dev_mode_setting():
		return true
	var target_slot := slot if slot > 0 else recent()
	if target_slot > 0 and FileAccess.file_exists(path(target_slot)):
		var progress := load_progress(target_slot)
		return is_same(progress.get("dev_mode"), true)
	return false


static func apply_dev_mode_currency_if_needed(progress: Dictionary) -> bool:
	if not is_same(progress.get("dev_mode"), true):
		return false
	if is_same(progress.get("dev_currency_granted"), true):
		return false
	progress["currency"] = maxi(DEV_GRANT_AMOUNT, int(progress.get("currency", 0)) + DEV_GRANT_AMOUNT)
	progress["dev_currency_granted"] = true
	return true


static func set_dev_mode(enabled: bool, slot: int = 0) -> Error:
	_write_dev_mode_setting(enabled)
	var target_slot := slot if slot > 0 else recent()
	if target_slot <= 0:
		return OK
	var progress := load_progress(target_slot)
	progress["dev_mode"] = enabled
	if enabled:
		apply_dev_mode_currency_if_needed(progress)
	return save_progress(progress, target_slot)


static func grant_dev_currency(amount: int = DEV_GRANT_AMOUNT, slot: int = 0) -> Dictionary:
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	var next_currency := maxi(0, int(progress.get("currency", 0)) + amount)
	progress["currency"] = next_currency
	progress["dev_currency_granted"] = true
	var err := save_progress(progress, target_slot)
	return {"ok": err == OK, "currency": next_currency, "slot": target_slot}


static func get_dev_item_catalog() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for entry: Dictionary in get_shop_catalog():
		items.append({
			"id": str(entry.get("id", "")),
			"name": str(entry.get("name", "")),
			"category": "shop",
			"category_label": "商店道具",
			"desc": str(entry.get("desc", "")),
		})
	var badges: Array[Dictionary] = [
		{
			"id": "escape",
			"name": "出逃结局徽章 (B1)",
			"category": "badge",
			"category_label": "徽章 / 结局",
			"desc": "解锁「出逃结局」与存档 B1 徽章标记。",
		},
		{
			"id": "control",
			"name": "掌控结局徽章 (B1)",
			"category": "badge",
			"category_label": "徽章 / 结局",
			"desc": "解锁「掌控结局」与存档 B1 徽章标记。",
		},
		{
			"id": "normal_stop",
			"name": "常态停靠结局徽章 (B1)",
			"category": "badge",
			"category_label": "徽章 / 结局",
			"desc": "解锁「常态停靠结局」与存档 B1 徽章标记。",
		},
	]
	items.append_array(badges)
	return items


static func toggle_owned_item(item_id: String, slot: int = 0) -> Dictionary:
	var cleaned := item_id.strip_edges()
	if cleaned.is_empty():
		return {"ok": false, "owned": false}
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	var owned: Array[String] = _normalize_string_array(progress.get("owned_items", []))
	var now_owned := false
	if owned.has(cleaned):
		owned.erase(cleaned)
		now_owned = false
	else:
		owned.append(cleaned)
		now_owned = true
		if cleaned == ITEM_CELESTIAL_RECEIVER and _normalize_unlock_code(progress.get("editor_unlock_code", "")).is_empty():
			progress["editor_unlock_code"] = _generate_unlock_code()
	progress["owned_items"] = owned
	var err := save_progress(progress, target_slot)
	return {"ok": err == OK, "owned": now_owned, "slot": target_slot}


static func toggle_unlocked_ending(ending_id: String, slot: int = 0) -> Dictionary:
	var cleaned := ending_id.strip_edges()
	if cleaned.is_empty():
		return {"ok": false, "unlocked": false}
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	var endings: Array[String] = _normalize_string_array(progress.get("unlocked_endings", []))
	var now_unlocked := false
	if endings.has(cleaned):
		endings.erase(cleaned)
		now_unlocked = false
	else:
		endings.append(cleaned)
		now_unlocked = true
	progress["unlocked_endings"] = endings
	var err := save_progress(progress, target_slot)
	return {"ok": err == OK, "unlocked": now_unlocked, "slot": target_slot}


static func set_espresso_used(used: bool, slot: int = 0) -> Error:
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	progress["espresso_used"] = used
	return save_progress(progress, target_slot)


static func set_editor_unlocked(unlocked: bool, slot: int = 0) -> Error:
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	progress["editor_unlocked"] = unlocked
	return save_progress(progress, target_slot)


static func unlock_all_chapters(slot: int = 0) -> Error:
	var target_slot := slot if slot > 0 else maxi(1, recent())
	var progress := load_progress(target_slot)
	progress["unlocked"] = 4
	progress["story_round"] = 4
	return save_progress(progress, target_slot)
