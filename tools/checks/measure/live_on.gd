# Takes up the colony whose file lies in the user folder, as the game does, and lets it live on for a quarter of an hour. old_colony.sh runs this after keep.gd.
extends SceneTree
func _initialize() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); var kin := ColonyFile.read()
	if kin == null: print("ERROR: it could not be read"); quit(1); return
	print("taken up: ants ", kin.worlds.map(func(one): return one.living_ants().size()), ", its numbers fit: ", kin.retune(tuning))
	for i in range(15 * 1200): kin.tick(TickInput.away())
	var alive: Array = kin.worlds.map(func(one): return one.living_ants().size()); print("it goes on" if alive.all(func(ants): return ants > 0) else "ERROR: it has died", ": after 15 minutes ants ", alive, " food ",
		kin.worlds.map(func(one): return one.colony.food), " queens dead ", kin.worlds.map(func(one): return one.colony.is_queen_dead)); quit()
