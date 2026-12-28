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


func _load(file: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://data/%s.cfg" % file)
	assert(err == OK, "Cannot read data/%s.cfg" % file)
	return cfg
