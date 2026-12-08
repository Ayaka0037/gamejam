extends RefCounted

const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const DIRECTORY := "res://assets/audio/sfx/"

static var _streams: Dictionary[String, AudioStream] = {}


static func ensure_bus() -> int:
	var index := AudioServer.get_bus_index(&"SFX")
	if index < 0:
		index = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, &"SFX")
	return index


static func play(owner: Node, id: String, loop := false, pitch := 1.0, volume_db := 0.0) -> AudioStreamPlayer:
	if not owner.is_inside_tree():
		return null
	var key := id + (":loop" if loop else "")
	if not _streams.has(key):
		var stream := AudioClockScript.load_audio_from_any_path(DIRECTORY + id + ".wav")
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
	player.volume_db = volume_db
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
