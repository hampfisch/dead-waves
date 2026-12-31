extends TestCase


func _day() -> ConfigFile:
	return cfg("daylight")


func test_noon_first_then_two_hours_a_wave() -> void:
	var d := _day()
	check(DayClock.hour_of(1, d) == 12.0 and DayClock.hour_of(2, d) == 14.0 and DayClock.hour_of(6, d) == 22.0, "12, 14 ... 22")
	check(DayClock.words(12.0) == "High noon" and DayClock.words(24.0) == "Midnight" and DayClock.words(28.0) == "4 am" and DayClock.words(14.0) == "2 pm", "in words")


func test_eighteen_hours_of_light() -> void:
	var d := _day()
	var light := 0
	for i in 2400:
		light += 1 if DayClock.sun_height((i + 0.5) / 100.0, d) > 0.0 else 0
	check(light == 1800, "%d hundredths of an hour" % light)
	for w in range(1, 6):
		check(DayClock.sun_height(DayClock.hour_of(w + 1, d), d) < DayClock.sun_height(DayClock.hour_of(w, d), d), "it sinks until night")
