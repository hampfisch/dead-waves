extends Node
## Loads every balance file in res://data. Read values with Data.rifle.get_value("sway", "speed").

var rifle := _load("rifle")
var pistol := _load("pistol")
var player := _load("player")
var zombies := _load("zombies")
var wind := _load("wind")
var controls := _load("controls")
var graphics := _load("graphics")
var waves := _load("waves")
var score := _load("score")
var economy := _load("economy")
var tank := _load("tank")
var turrets := _load("turrets")
var building := _load("building")
var daylight := _load("daylight")
var lamps := _load("lamps")
var perks := _load("perks")
var online := _load("online")


## Test runs may change the crowd: -- --window --most=150
func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--most=") and "--window" in OS.get_cmdline_user_args():
			zombies.set_value("crowd", "most_alive", int(a.trim_prefix("--most=")))


func _load(file: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://data/%s.cfg" % file)
	assert(err == OK, "Cannot read data/%s.cfg" % file)
	return cfg
