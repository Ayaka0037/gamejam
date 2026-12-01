class_name AudioClock
extends Node

signal track_finished

const _ASSET_PROVIDER = preload("res://scripts/core/asset_provider.gd")

const SAMPLE_RATE: int = 22050
const SFX_SAMPLE_RATE: int = 44100
const BEAT_SAMPLES: int = 11025
const SFX_POOL_SIZE: int = 8
const DEFAULT_BGM_FALLBACK_PATH: String = "res://assets/audio/bgm/leberch-mysterious-626022.mp3"
const AUDIO_CACHE_DIR: String = "user://rail_music"

var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_cursor: int = 0
var _sfx_pending_players: Array[AudioStreamPlayer] = []
var _metronome_player: AudioStreamPlayer
var _sfx_cache: Dictionary[String, AudioStream] = {}
var _metronome_pending: bool = false
var _bgm_duck_db: float = 0.0
var _bgm_duck_hold_left: float = 0.0
var _bgm_duck_release_rate: float = 30.0
var _sfx_rng := RandomNumberGenerator.new()
var _duration_sec: float = 20.0
var _audio_offset_sec: float = 0.0
var _song_time_sec: float = 0.0
var _is_playing: bool = false
var _is_paused: bool = false
var _finished_emitted: bool = false
var _clock_anchor_sec: float = 0.0
var _clock_anchor_usec: int = 0
var _bgm_started: bool = false
var _use_simulated_time: bool = false
var _use_frame_time: bool = false


func _ready() -> void:
	_sfx_rng.randomize()
	_ensure_players()
	_use_frame_time = AudioServer.get_driver_name() == "Dummy"
	if _is_playing and not _is_paused:
		_sync_playback(_song_time_sec)
	if not _sfx_pending_players.is_empty():
		var pending: Array[AudioStreamPlayer] = _sfx_pending_players.duplicate()
		_sfx_pending_players.clear()
		for player: AudioStreamPlayer in pending:
			if is_instance_valid(player) and player.is_inside_tree() and player.stream != null:
				player.play()
	if _metronome_pending:
		_metronome_pending = false
		_metronome_player.play()


func setup(bgm_path: String, fallback_duration_sec: float, audio_offset_sec: float = 0.0) -> void:
	var stream: AudioStream = load_audio_from_any_path(bgm_path)
	if stream != null:
		setup_stream(stream, audio_offset_sec)
		return
	var duration: float = fallback_duration_sec if is_finite(fallback_duration_sec) and fallback_duration_sec > 0.0 else 20.0
	var bundled_stream: AudioStream = load_audio_from_any_path(DEFAULT_BGM_FALLBACK_PATH)
	if bundled_stream != null:
		setup_stream(bundled_stream, audio_offset_sec)
		_duration_sec = minf(duration, bundled_stream.get_length())
		return
	setup_stream(_make_fallback_bgm(maxf(duration, 20.0)), audio_offset_sec)
	_duration_sec = duration


static func cache_external_audio(path: String) -> String:
	var normalized: String = path.strip_edges().replace("\\", "/")
	if normalized.is_empty() or normalized.begins_with("res://") or normalized.begins_with("user://"):
		return normalized
	var abs_path: String = ProjectSettings.globalize_path(normalized)
	if not FileAccess.file_exists(abs_path):
		return normalized
	var ext: String = abs_path.get_extension().to_lower()
	if ext not in ["mp3", "ogg", "wav"]:
		return normalized
	var hash_hex: String = FileAccess.get_sha256(abs_path)
	if hash_hex.is_empty():
		return normalized
	DirAccess.make_dir_recursive_absolute(AUDIO_CACHE_DIR)
	var dest: String = "%s/%s.%s" % [AUDIO_CACHE_DIR, hash_hex, ext]
	if not FileAccess.file_exists(dest):
		if DirAccess.copy_absolute(abs_path, ProjectSettings.globalize_path(dest)) != OK:
			return normalized
	return dest


func setup_stream(stream: AudioStream, audio_offset_sec: float = 0.0) -> void:
	stop_and_reset()
	_audio_offset_sec = audio_offset_sec if is_finite(audio_offset_sec) else 0.0
	_duration_sec = stream.get_length()
	_bgm_player.stream = stream


static func load_audio_from_any_path(path: String) -> AudioStream:
	if path.strip_edges().is_empty():
		return null
	var resolved: String = ProjectSettings.globalize_path(path)
	var stream: AudioStream = null
	# Read the current source when available, including files the editor has yet to import.
	if FileAccess.file_exists(resolved):
		stream = _load_external_audio(resolved)
	elif path.begins_with("res://") and ResourceLoader.exists(path, "AudioStream"):
		stream = ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
	if stream != null and is_finite(stream.get_length()) and stream.get_length() > 0.0:
		return stream
	return null


static func probe_audio_duration(path: String) -> float:
	var stream: AudioStream = load_audio_from_any_path(path)
	if stream == null:
		return -1.0
	var length_sec: float = stream.get_length()
	return length_sec if is_finite(length_sec) and length_sec > 0.0 else -1.0


static func _load_external_audio(abs_path: String) -> AudioStream:
	var ext: String = abs_path.get_extension().to_lower()
	match ext:
		"ogg":
			return AudioStreamOggVorbis.load_from_file(abs_path)
		"mp3":
			return AudioStreamMP3.load_from_file(abs_path)
		"wav":
			return AudioStreamWAV.load_from_file(abs_path)
	return null


func start() -> void:
	seek_to(0.0, true)


func set_paused(paused: bool) -> void:
	_ensure_players()
	if _is_paused == paused:
		return
	_song_time_sec = get_song_time_sec()
	_is_paused = paused
	if paused:
		_bgm_player.stream_paused = true
		stop_metronome_tick()
	elif _is_playing:
		if _bgm_started:
			_anchor_clock(_song_time_sec, _audio_start_delay_sec() if _bgm_player.playing else 0.0)
			_bgm_player.stream_paused = false
		else:
			_sync_playback(_song_time_sec)


func stop_and_reset() -> void:
	_ensure_players()
	_is_playing = false
	_is_paused = false
	_song_time_sec = 0.0
	_finished_emitted = false
	_use_simulated_time = false
	_bgm_started = false
	_bgm_duck_db = 0.0
	_bgm_duck_hold_left = 0.0
	_bgm_player.volume_db = 0.0
	_bgm_player.stream_paused = false
	_bgm_player.stop()
	for player: AudioStreamPlayer in _sfx_pool:
		if is_instance_valid(player):
			player.stop()
	_sfx_pending_players.clear()
	stop_metronome_tick()


func seek_to(time_sec: float, resume_playing: bool = false) -> void:
	_ensure_players()
	var target: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, _duration_sec)
	_song_time_sec = target
	_use_simulated_time = false
	stop_metronome_tick()
	if target < _duration_sec:
		_finished_emitted = false
	if resume_playing:
		if target >= _duration_sec:
			_finish_track()
			return
		_is_playing = true
		_is_paused = false
		_sync_playback(target)
	else:
		_is_playing = false
		_is_paused = true
		_bgm_started = false
		_bgm_player.stop()


func set_scrub_time(time_sec: float) -> void:
	seek_to(time_sec, false)


func set_audio_offset(offset_sec: float) -> void:
	if not is_finite(offset_sec) or offset_sec == _audio_offset_sec:
		return
	var now: float = get_song_time_sec()
	_audio_offset_sec = offset_sec
	if _is_playing:
		if _is_paused:
			_bgm_started = false
		else:
			_sync_playback(now)


func get_audio_offset() -> float:
	return _audio_offset_sec


func _process(delta: float) -> void:
	_update_bgm_duck(delta)
	if not _is_playing or _is_paused:
		return
	if _use_simulated_time:
		return
	_song_time_sec = _song_time_sec + maxf(delta, 0.0) if _use_frame_time else get_song_time_sec()
	_start_delayed_bgm()
	if _song_time_sec >= _duration_sec:
		_finish_track()


func _update_bgm_duck(delta: float) -> void:
	if _bgm_player == null or _bgm_duck_db >= 0.0:
		return
	var step: float = maxf(delta, 0.0)
	if _bgm_duck_hold_left > 0.0:
		_bgm_duck_hold_left = maxf(0.0, _bgm_duck_hold_left - step)
		return
	_bgm_duck_db = minf(0.0, _bgm_duck_db + _bgm_duck_release_rate * step)
	_bgm_player.volume_db = _bgm_duck_db


func duck_bgm(target_db: float = -5.5, hold_sec: float = 0.03, release_sec: float = 0.18) -> void:
	_ensure_players()
	var clamped_db: float = clampf(target_db if is_finite(target_db) else -5.5, -18.0, 0.0)
	_bgm_duck_db = minf(_bgm_duck_db, clamped_db)
	_bgm_duck_hold_left = maxf(_bgm_duck_hold_left, maxf(hold_sec, 0.0))
	var safe_release: float = maxf(release_sec, 0.04)
	_bgm_duck_release_rate = absf(_bgm_duck_db) / safe_release
	_bgm_player.volume_db = _bgm_duck_db


func get_song_time_sec() -> float:
	if _is_playing and not _is_paused and not _use_frame_time and not _use_simulated_time:
		var elapsed_sec: float = float(Time.get_ticks_usec() - _clock_anchor_usec) / 1000000.0
		return minf(_duration_sec, maxf(_song_time_sec, _clock_anchor_sec + elapsed_sec))
	return _song_time_sec


func get_duration_sec() -> float:
	return _duration_sec


func is_playing() -> bool:
	return _is_playing


func is_paused() -> bool:
	return _is_paused


func play_sfx(
	sfx_id: String,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	pan: float = 0.0,
	jitter_pitch: float = 0.0
) -> void:
	_ensure_players()
	var stream: AudioStream = _get_or_create_sfx(sfx_id, pan)
	if stream == null:
		return
	var player: AudioStreamPlayer = _acquire_sfx_player()
	if player == null:
		return
	var safe_vol: float = clampf(volume_db if is_finite(volume_db) else 0.0, -36.0, 6.0)
	var base_pitch: float = clampf(pitch_scale if is_finite(pitch_scale) else 1.0, 0.5, 2.0)
	var jitter: float = clampf(jitter_pitch if is_finite(jitter_pitch) else 0.0, 0.0, 0.15)
	if jitter > 0.0001:
		base_pitch = clampf(base_pitch + _sfx_rng.randf_range(-jitter, jitter), 0.5, 2.0)
	player.stream = stream
	player.volume_db = safe_vol
	player.pitch_scale = base_pitch
	if player.is_inside_tree():
		player.play()
	else:
		if not _sfx_pending_players.has(player):
			_sfx_pending_players.append(player)


func play_sfx_layers(layers: Array) -> void:
	for entry: Variant in layers:
		if not (entry is Dictionary):
			continue
		var layer: Dictionary = entry as Dictionary
		var sfx_id: String = str(layer.get("id", ""))
		if sfx_id.is_empty():
			continue
		var vol: float = float(layer.get("volume_db", 0.0))
		var pitch: float = float(layer.get("pitch", 1.0))
		var pan: float = float(layer.get("pan", 0.0))
		var jitter: float = float(layer.get("jitter", 0.0))
		play_sfx(sfx_id, vol, pitch, pan, jitter)


func get_sfx_pool_size() -> int:
	return _sfx_pool.size()


func get_active_sfx_count() -> int:
	var active: int = 0
	for player: AudioStreamPlayer in _sfx_pool:
		if is_instance_valid(player) and player.playing:
			active += 1
	return active


func _acquire_sfx_player() -> AudioStreamPlayer:
	if _sfx_pool.is_empty():
		return null
	var count: int = _sfx_pool.size()
	for i: int in range(count):
		var idx: int = (_sfx_pool_cursor + i) % count
		var candidate: AudioStreamPlayer = _sfx_pool[idx]
		if is_instance_valid(candidate) and not candidate.playing:
			_sfx_pool_cursor = (idx + 1) % count
			return candidate
	var fallback: AudioStreamPlayer = _sfx_pool[_sfx_pool_cursor]
	_sfx_pool_cursor = (_sfx_pool_cursor + 1) % count
	return fallback


func play_metronome_tick(is_accent: bool, volume_db: float = -4.0) -> void:
	_ensure_players()
	var sfx_id: String = "metronome_accent" if is_accent else "metronome_tick"
	var stream: AudioStream = _get_or_create_sfx(sfx_id, 0.0)
	if stream == null:
		return
	_metronome_player.stream = stream
	_metronome_player.volume_db = volume_db if is_finite(volume_db) else -4.0
	if _metronome_player.is_inside_tree():
		_metronome_player.play()
	else:
		_metronome_pending = true


func stop_metronome_tick() -> void:
	_metronome_pending = false
	if _metronome_player != null:
		_metronome_player.stop()


static func _quantize_pan(pan: float) -> float:
	if not is_finite(pan) or absf(pan) < 0.12:
		return 0.0
	return -0.38 if pan < 0.0 else 0.38


func _get_or_create_sfx(sfx_id: String, pan: float = 0.0) -> AudioStream:
	var pan_q: float = _quantize_pan(pan)
	var cache_key: String = "%s@%.2f" % [sfx_id, pan_q]
	if _sfx_cache.has(cache_key):
		return _sfx_cache[cache_key]

	var base_path := "res://assets/audio/sfx/%s" % sfx_id
	var external: AudioStream = _ASSET_PROVIDER.load_audio(base_path + ".wav")
	if external == null:
		external = _ASSET_PROVIDER.load_audio(base_path + ".ogg")
	if external != null:
		_sfx_cache[cache_key] = external
		return external

	var stream: AudioStream = _synthesize_sfx(sfx_id, pan_q)
	if stream != null:
		_sfx_cache[cache_key] = stream
	return stream


func _synthesize_sfx(sfx_id: String, pan: float) -> AudioStream:
	match sfx_id:
		"metronome_accent":
			return _make_metronome_sfx(980.0, 0.055, 1.0)
		"metronome_tick":
			return _make_metronome_sfx(680.0, 0.045, 0.78)
		"lever_click", "lever":
			return _make_lever_click_sfx(pan)
		"lever_thud":
			return _make_lever_thud_sfx(pan)
		"hit_latch", "hit":
			return _make_hit_latch_sfx(pan)
		"hit_chime":
			return _make_hit_chime_sfx(pan)
		"hit_accent":
			return _make_hit_accent_sfx(pan)
		"miss_clank", "miss":
			return _make_miss_clank_sfx(pan)
		"combo_break":
			return _make_combo_break_sfx(pan)
		"prop_weed_crush", "prop_good":
			return _make_weed_crush_sfx(pan)
		"prop_bat_hit", "prop_bad":
			return _make_bat_hit_sfx(pan)
		"mirror_shift":
			return _make_mirror_shift_sfx(pan)
		"start_gate", "start":
			return _make_start_gate_sfx()
		"result_fanfare", "result":
			return _make_result_fanfare_sfx()
		_:
			return null


func advance_for_test(delta_sec: float) -> void:
	if not _is_playing or _is_paused or not is_finite(delta_sec) or delta_sec <= 0.0:
		return
	_song_time_sec = get_song_time_sec() + delta_sec
	_use_simulated_time = true
	_start_delayed_bgm()
	if _song_time_sec >= _duration_sec:
		_finish_track()


func _ensure_players() -> void:
	if _bgm_player != null:
		return
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGM"
	add_child(_bgm_player)

	_sfx_pool.clear()
	for i: int in range(SFX_POOL_SIZE):
		var sfx_player := AudioStreamPlayer.new()
		sfx_player.name = "SFX_%d" % i
		add_child(sfx_player)
		_sfx_pool.append(sfx_player)

	_metronome_player = AudioStreamPlayer.new()
	_metronome_player.name = "Metronome"
	add_child(_metronome_player)


func _sync_playback(chart_time_sec: float) -> void:
	_song_time_sec = chart_time_sec
	_bgm_player.stop()
	_bgm_player.stream_paused = false
	_bgm_started = false
	_anchor_clock(chart_time_sec)
	if _bgm_player.stream == null or not _bgm_player.is_inside_tree():
		return
	# 正偏移让音频领先谱面，负偏移在音频起点前保留静音。
	var stream_time: float = chart_time_sec + _audio_offset_sec
	if stream_time >= 0.0:
		_anchor_clock(chart_time_sec, _audio_start_delay_sec())
		_play_bgm(stream_time)
	else:
		_start_delayed_bgm()


func _anchor_clock(chart_time_sec: float, delay_sec: float = 0.0) -> void:
	_clock_anchor_sec = chart_time_sec
	_clock_anchor_usec = Time.get_ticks_usec() + roundi(delay_sec * 1000000.0)


func _audio_start_delay_sec() -> float:
	if _use_frame_time or _use_simulated_time:
		return 0.0
	# 混音等待和设备输出延迟仅计入起播锚点，输入和画面共用此时钟。
	return AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()


func _start_delayed_bgm() -> void:
	if _bgm_started or _bgm_player.stream == null or not _bgm_player.is_inside_tree():
		return
	var audible_chart_time: float = get_song_time_sec() + _audio_start_delay_sec()
	if audible_chart_time >= -_audio_offset_sec:
		_play_bgm(audible_chart_time + _audio_offset_sec)


func _play_bgm(stream_time_sec: float) -> void:
	_bgm_started = true
	if stream_time_sec < minf(_duration_sec, _bgm_player.stream.get_length()):
		_bgm_player.play(stream_time_sec)


func _finish_track() -> void:
	_song_time_sec = _duration_sec
	_is_playing = false
	if _bgm_player != null:
		_bgm_player.stop()
	if not _finished_emitted:
		_finished_emitted = true
		track_finished.emit()


func _make_fallback_bgm(duration: float) -> AudioStreamWAV:
	var beat := PackedByteArray()
	beat.resize(BEAT_SAMPLES * 2)
	for i in range(BEAT_SAMPLES):
		var t := float(i) / SAMPLE_RATE
		var envelope := minf(t / 0.012, 1.0) * exp(-11.0 * t) * (1.0 - 2.0 * t)
		var wave := 0.8 * sin(TAU * 54.0 * t) + 0.2 * sin(TAU * 81.0 * t)
		beat.encode_s16(i * 2, roundi(wave * envelope * 5200.0))

	var sample_count := roundi(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var byte_offset := i * 2
		var beat_offset := (i % BEAT_SAMPLES) * 2
		data[byte_offset] = beat[beat_offset]
		data[byte_offset + 1] = beat[beat_offset + 1]
	return _make_wav(data)


func _make_lever_click_sfx(pan: float) -> AudioStreamWAV:
	# 机械拨档“咔哒”瞬态：短促高通噪声 + 弹簧下扫金属音
	var duration := 0.055
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var noise_state: int = 0x13579BDF
	var prev_noise: float = 0.0
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7FFFFFFF)
		var raw_noise := (float(noise_state) / 1073741823.5) - 1.0
		var hp_noise := raw_noise - prev_noise * 0.72
		prev_noise = raw_noise
		var click_env := exp(-150.0 * t)
		var body_env := minf(t / 0.0012, 1.0) * exp(-68.0 * t)
		var freq := 520.0 - 290.0 * (t / duration)
		var spring := sin(TAU * freq * t) + 0.35 * sin(TAU * (freq * 2.41) * t)
		mono[i] = clampf(hp_noise * click_env * 0.65 + spring * body_env * 0.55, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 14500.0)


func _make_lever_thud_sfx(pan: float) -> AudioStreamWAV:
	# 底座阻尼低频：厚重的铁质手把回弹底噪
	var duration := 0.095
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var env := minf(t / 0.003, 1.0) * exp(-36.0 * t) * (1.0 - progress)
		var phase := TAU * t * (145.0 - 42.0 * progress)
		var sample := sin(phase) * 0.85 + sin(phase * 1.98) * 0.25
		mono[i] = clampf(sample * env, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 13000.0)


func _make_hit_latch_sfx(pan: float) -> AudioStreamWAV:
	# 铁轨道岔咬合基底（类似 osu! hitnormal）：锤击噪声瞬态 + 金属非谐泛音 + 扎实的低中频躯干
	var duration := 0.115
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var noise_state: int = 0x2468ACE1
	var prev_noise: float = 0.0
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7FFFFFFF)
		var raw_noise := (float(noise_state) / 1073741823.5) - 1.0
		var bp_noise := (raw_noise - prev_noise * 0.55) * 0.75
		prev_noise = raw_noise
		var transient := bp_noise * exp(-180.0 * t) * 0.78
		var punch := sin(TAU * t * (210.0 - 75.0 * (t / duration))) * exp(-42.0 * t) * 0.65
		var clang := (
			0.55 * sin(TAU * 680.0 * t)
			+ 0.35 * sin(TAU * 1190.0 * t)
			+ 0.22 * sin(TAU * 1930.0 * t)
		) * minf(t / 0.001, 1.0) * exp(-34.0 * t) * 0.55
		mono[i] = clampf(transient + punch + clang, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 16500.0)


func _make_hit_chime_sfx(pan: float) -> AudioStreamWAV:
	# 音高确认层（类似 osu! hitwhistle）：清亮五度泛音，配合 Combo 升调越打越爽
	var duration := 0.16
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var env := minf(t / 0.002, 1.0) * exp(-21.0 * t) * (1.0 - progress * 0.35)
		var tone := (
			0.68 * sin(TAU * 660.0 * t)
			+ 0.26 * sin(TAU * 990.0 * t)
			+ 0.14 * sin(TAU * 1980.0 * t)
		)
		mono[i] = clampf(tone * env, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 13000.0)


func _make_hit_accent_sfx(pan: float) -> AudioStreamWAV:
	# 重拍/悬崖接轨爆发层（类似 osu! hitfinish）：深沉低频重击 + 金属镲片尾音
	var duration := 0.26
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var noise_state: int = 0x55AA33CC
	var prev_noise: float = 0.0
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7FFFFFFF)
		var raw_noise := (float(noise_state) / 1073741823.5) - 1.0
		var shimmer := (raw_noise - prev_noise * 0.85) * exp(-16.0 * t) * 0.36
		prev_noise = raw_noise
		var sub := sin(TAU * t * (120.0 - 52.0 * progress)) * minf(t / 0.002, 1.0) * exp(-14.0 * t) * 0.75
		var ring := (
			0.55 * sin(TAU * 1320.0 * t)
			+ 0.45 * sin(TAU * 2010.0 * t)
		) * exp(-18.0 * t) * 0.28
		mono[i] = clampf(sub + shimmer + ring, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 15500.0)


func _make_miss_clank_sfx(pan: float) -> AudioStreamWAV:
	# 脱轨/失误刮擦：失谐双低频拍频 + 粗糙金属摩擦噪
	var duration := 0.24
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var noise_state: int = 0x7F4A7C15
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7FFFFFFF)
		var raw_noise := (float(noise_state) / 1073741823.5) - 1.0
		var env := minf(t / 0.004, 1.0) * exp(-11.0 * t) * (1.0 - progress * 0.5)
		var f1 := 148.0 - 46.0 * progress
		var f2 := 167.0 - 55.0 * progress
		var clash := 0.52 * sin(TAU * f1 * t) + 0.48 * sin(TAU * f2 * t)
		# 轻微削波增加粗糙铁器感
		var grit := clampf(clash * 1.35, -0.9, 0.9)
		var scrape := raw_noise * exp(-22.0 * t) * 0.42
		mono[i] = clampf((grit * 0.72 + scrape) * env, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 16000.0)


func _make_combo_break_sfx(pan: float) -> AudioStreamWAV:
	# 断连警示（类似 osu! combobreak）：下行失谐双音
	var duration := 0.28
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var env := minf(t / 0.005, 1.0) * pow(1.0 - progress, 1.6)
		var f1 := 330.0 - 155.0 * progress
		var f2 := 311.0 - 140.0 * progress
		var sample := 0.55 * sin(TAU * f1 * t) + 0.45 * sin(TAU * f2 * t)
		mono[i] = clampf(sample * env * 0.85, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 12500.0)


func _make_weed_crush_sfx(pan: float) -> AudioStreamWAV:
	# 碾碎杂草：酥脆高频撕裂噪 + 轻快上行双音点缀
	var duration := 0.13
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var noise_state: int = 0x31415926
	var prev_noise: float = 0.0
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7FFFFFFF)
		var raw_noise := (float(noise_state) / 1073741823.5) - 1.0
		var crisp := (raw_noise - prev_noise * 0.65) * exp(-34.0 * t) * 0.58
		prev_noise = raw_noise
		var chime_freq := 760.0 + 320.0 * progress
		var chime := sin(TAU * chime_freq * t) * minf(t / 0.003, 1.0) * exp(-24.0 * t) * 0.46
		mono[i] = clampf(crisp + chime, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 14500.0)


func _make_bat_hit_sfx(pan: float) -> AudioStreamWAV:
	# 撞到蝙蝠：低频闷撞 + 尖锐下行惊叫泛音
	var duration := 0.19
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var thud := sin(TAU * t * (140.0 - 65.0 * progress)) * exp(-24.0 * t) * 0.68
		var screech_freq := 1420.0 - 780.0 * progress + 65.0 * sin(TAU * 38.0 * t)
		var screech := sin(TAU * screech_freq * t) * minf(t / 0.004, 1.0) * exp(-18.0 * t) * 0.36
		mono[i] = clampf(thud + screech, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 15000.0)


func _make_mirror_shift_sfx(pan: float) -> AudioStreamWAV:
	# 穿过镜子门：空灵镜面和弦扫频 + 轻颤音
	var duration := 0.28
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var env := minf(t / 0.012, 1.0) * exp(-10.5 * t) * (1.0 - progress * 0.3)
		var shimmer := 1.0 + 0.14 * sin(TAU * 26.0 * t)
		var f_base := 520.0 + 260.0 * progress
		var glass := (
			0.50 * sin(TAU * f_base * t)
			+ 0.32 * sin(TAU * (f_base * 1.5) * t)
			+ 0.24 * sin(TAU * (f_base * 2.02) * t)
		) * shimmer
		mono[i] = clampf(glass * env, -1.0, 1.0)
	return _encode_stereo_wav(mono, pan, 13500.0)


func _make_start_gate_sfx() -> AudioStreamWAV:
	# 启动抬杆：机械继电器“咔”+ 上行液压音
	var duration := 0.26
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var progress := t / duration
		var relay := sin(TAU * 420.0 * t) * exp(-90.0 * t) * 0.65
		var lift_env := minf(t / 0.015, 1.0) * pow(1.0 - progress, 1.4)
		var lift_freq := 260.0 + 280.0 * progress
		var lift := (0.72 * sin(TAU * lift_freq * t) + 0.28 * sin(TAU * (lift_freq * 1.5) * t)) * lift_env * 0.65
		mono[i] = clampf(relay + lift, -1.0, 1.0)
	return _encode_stereo_wav(mono, 0.0, 13500.0)


func _make_result_fanfare_sfx() -> AudioStreamWAV:
	# 结算提示：干净温暖的三音短琶音
	var duration := 0.46
	var n := maxi(1, roundi(duration * SFX_SAMPLE_RATE))
	var mono := PackedFloat32Array()
	mono.resize(n)
	var notes: PackedFloat32Array = [440.0, 554.37, 659.25]
	var offsets: PackedFloat32Array = [0.0, 0.09, 0.18]
	for i in range(n):
		var t := float(i) / SFX_SAMPLE_RATE
		var acc := 0.0
		for k in range(notes.size()):
			var local_t := t - offsets[k]
			if local_t < 0.0:
				continue
			var env := minf(local_t / 0.008, 1.0) * exp(-9.5 * local_t)
			var f := notes[k]
			acc += (0.72 * sin(TAU * f * local_t) + 0.28 * sin(TAU * f * 2.0 * local_t)) * env * 0.42
		mono[i] = clampf(acc, -1.0, 1.0)
	return _encode_stereo_wav(mono, 0.0, 13500.0)


func _encode_stereo_wav(mono: PackedFloat32Array, pan: float, peak_amplitude: float) -> AudioStreamWAV:
	var clamped_pan: float = clampf(pan if is_finite(pan) else 0.0, -1.0, 1.0)
	# 等功率声像分配（pan = -1 全左，0 居中，+1 全右）
	var angle: float = (clamped_pan + 1.0) * PI * 0.25
	var left_gain: float = cos(angle) * 1.41421356 * peak_amplitude
	var right_gain: float = sin(angle) * 1.41421356 * peak_amplitude
	var sample_count: int = mono.size()
	var data := PackedByteArray()
	data.resize(sample_count * 4)
	for i in range(sample_count):
		var s: float = mono[i]
		var l_val: int = clampi(roundi(s * left_gain), -32767, 32767)
		var r_val: int = clampi(roundi(s * right_gain), -32767, 32767)
		var off := i * 4
		data.encode_s16(off, l_val)
		data.encode_s16(off + 2, r_val)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_SAMPLE_RATE
	wav.stereo = true
	wav.data = data
	return wav


func _make_metronome_sfx(frequency: float, duration: float, gain: float) -> AudioStreamWAV:
	var sample_count := maxi(1, roundi(duration * SAMPLE_RATE))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / SAMPLE_RATE
		var progress := t / duration
		var attack := minf(t / 0.0015, 1.0)
		var decay := exp(-62.0 * t) * (1.0 - progress)
		var body := 0.78 * sin(TAU * frequency * t) + 0.22 * sin(TAU * (frequency * 2.05) * t)
		var sample := clampi(roundi(body * attack * decay * gain * 11500.0), -32767, 32767)
		data.encode_s16(i * 2, sample)
	return _make_wav(data)


func _make_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
