extends RefCounted

const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const DIRECTORY := "res://assets/audio/sfx/"
const HARD_CLICK_ID := "ui_click_soft"
const SOURCE_ALIASES := {
	"book_page2": "book_page",
}

# Measured source peaks range from -30.9 to -1.0 dBFS. Keep per-source trims
# together here so callers only choose intent, not track-specific levels.
const DEFAULT_VOLUME_DB := {
	"book_page": 3.0,
	"book_page2": -4.0,
	"cat1": -10.0,
	"cat2": -10.0,
	"cat3": -10.0,
	"cat4": -10.0,
	"cat5": -10.0,
	"cliff": -8.0,
	"dialogue_type": -9.0,
	"element_trigger": -10.0,
	"hit": -8.0,
	"lever": -8.0,
	"light_bg2": 12.0,
	"light_fx": -10.0,
	"mirror": -8.0,
	"mirror_pass": -8.0,
	"pause": -8.0,
	"pet_head": -14.0,
	"phone_hint": -8.0,
	"phone_ring": -6.0,
	"result": -10.0,
	"rose": -2.0,
	"score_add": -10.0,
	"sfx_lever_switch": 4.0,
	"sfx_result_popup": -2.0,
	"start": -8.0,
	"train_pass": -8.0,
	"ui_click_soft": -6.0,
	"weed": -10.0,
}
const FALLBACK_VOLUME_DB := -6.0

static var _streams: Dictionary[String, AudioStream] = {}


static func ensure_bus() -> int:
	var index := AudioServer.get_bus_index(&"SFX")
	if index < 0:
		index = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, &"SFX")
	return index


static func default_volume_db(id: String) -> float:
	return float(DEFAULT_VOLUME_DB.get(id, FALLBACK_VOLUME_DB))


static func play(
	owner: Node,
	id: String,
	loop := false,
	pitch := 1.0,
	volume_db: float = NAN
) -> AudioStreamPlayer:
	if not owner.is_inside_tree():
		return null
	var resolved_volume_db := default_volume_db(id) if is_nan(volume_db) else volume_db
	var source_id := str(SOURCE_ALIASES.get(id, id))
	var key := source_id + (":loop" if loop else "")
	if not _streams.has(key):
		var stream := AudioClockScript.load_audio_from_any_path(DIRECTORY + source_id + ".wav")
		if stream == null:
			return null
		if loop and stream is AudioStreamWAV:
			var wav := stream.duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
			stream = wav
		_streams[key] = stream
	var player := AudioStreamPlayer.new()
	player.stream = _streams[key]
	player.pitch_scale = pitch
	player.volume_db = resolved_volume_db
	ensure_bus()
	player.bus = &"SFX"
	owner.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player


static func stop(player: Variant) -> void:
	if is_instance_valid(player):
		player.stop()
		player.queue_free()


static func play_soft_click(owner: Node, volume_db: float = NAN) -> AudioStreamPlayer:
	return play_hard_click(owner, volume_db)


static func play_hard_click(owner: Node, volume_db: float = NAN) -> AudioStreamPlayer:
	return play(owner, HARD_CLICK_ID, false, 1.0, volume_db)


static func play_settings_open(owner: Node) -> AudioStreamPlayer:
	return play(owner, "sfx_lever_switch", false, 1.0, -4.0)


static func play_popup(owner: Node, volume_db: float = NAN) -> AudioStreamPlayer:
	return play(owner, "sfx_result_popup", false, 1.0, volume_db)


static func play_page_turn(owner: Node, volume_db: float = NAN, alternate := false) -> AudioStreamPlayer:
	return play(owner, "book_page", false, 1.04 if alternate else 1.0, volume_db)


static func play_typewriter(owner: Node, pitch := 1.5, volume_db: float = NAN) -> AudioStreamPlayer:
	return play(owner, "dialogue_type", true, pitch, volume_db)


static func play_pet_head(owner: Node, volume_db: float = NAN) -> AudioStreamPlayer:
	return play(owner, "pet_head", false, 1.0, volume_db)


static func play_phone_ring(owner: Node, pitch := 1.0, volume_db := -6.0) -> AudioStreamPlayer:
	return play(owner, "phone_ring", false, pitch, volume_db)


static func play_train_pass(owner: Node, loop := true, volume_db: float = NAN) -> AudioStreamPlayer:
	return play(owner, "train_pass", loop, 1.0, volume_db)
