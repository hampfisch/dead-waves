extends Node
## Loads every balance file in res://data. Read values with Data.rifle.get_value("sway", "speed").

var rifle := _load("rifle")
var player := _load("player")
var wind := _load("wind")
var controls := _load("controls")
var graphics := _load("graphics")
var shooting_range := _load("range")


func _load(file: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://data/%s.cfg" % file)
	assert(err == OK, "Cannot read data/%s.cfg" % file)
	return cfg
