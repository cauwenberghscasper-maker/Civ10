extends Node
## Geluidjes (CC0, Kenney) en de veldslagmuziek (CC0, cynicmusic).

var _players: Array = []
var _cache := {}
var music: AudioStreamPlayer


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6
		add_child(p)
		_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -12
	add_child(music)


func play(name: String, vol := 0.0) -> void:
	if not _cache.has(name):
		var path := "res://assets/audio/%s.ogg" % name
		_cache[name] = load(path) if ResourceLoader.exists(path) else null
	var st = _cache[name]
	if st == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = st
			p.volume_db = -6 + vol
			p.pitch_scale = randf_range(0.94, 1.06)
			p.play()
			return


func battle_music(on: bool) -> void:
	if on:
		if music.stream == null:
			music.stream = load("res://assets/audio/battle_theme_a.mp3")
			if music.stream is AudioStreamMP3:
				(music.stream as AudioStreamMP3).loop = true
		if not music.playing:
			music.play()
	else:
		music.stop()
