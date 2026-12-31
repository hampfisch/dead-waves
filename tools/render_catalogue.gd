extends SceneTree
## Pictures of everything in the game, drawn by the game's own engine, for the stats page.
## tools/run.sh 60 --windowed --resolution 400x300 -s tools/render_catalogue.gd -- --window /absolute/folder

func _initialize() -> void:
	await process_frame  # the autoloads exist from here on
	var shoot: Node = load("res://tools/catalogue/shoot.gd").new()
	root.add_child(shoot)
