extends Node

const MUSIC := {
	"menu": preload("res://assets/audio/music/menu.ogg"),
	"sect": preload("res://assets/audio/music/menu.ogg"),
	"combat": preload("res://assets/audio/music/combat.mp3"),
}

const SFX := {
	"sword": preload("res://assets/audio/sfx/sword_sfx.wav"),
	"fire": preload("res://assets/audio/sfx/fire_sfx.wav"),
	"monster": preload("res://assets/audio/sfx/monster_sfx.wav"),
}

var _music: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _current_music := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _make_player("Music")
	_jingle = _make_player("SFX")
	AudioManager.set_volume("Music", 0.5)
	AudioManager.set_volume("SFX", 0.8)
	for i in 12:                       # pool để phát nhiều SFX cùng lúc
		_sfx_pool.append(_make_player("SFX"))

func _make_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

func play_music(name: String, fade := 0.6) -> void:
	if name == _current_music:
		return                         # tránh phát lại từ đầu khi đổi scene cùng nhạc
	_current_music = name
	var tw := create_tween()
	if _music.playing:
		tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(func():
		_music.stream = MUSIC[name]
		_music.volume_db = -40.0
		_music.play())
	tw.tween_property(_music, "volume_db", 0.0, fade)

func play_sfx(name: String, pitch_jitter := 0.05) -> void:
	for p in _sfx_pool:
		if not p.playing:
			p.stream = SFX[name]
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return

func set_volume(bus: String, linear: float) -> void:   # linear: 0.0 – 1.0
	var idx := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(linear))
	AudioServer.set_bus_mute(idx, linear <= 0.001)
