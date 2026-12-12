extends GutTest
# SceneSim tests (DESIGN.md §2.5, §3.3): ants are kept in id order, whatever
# order they arrive in, because that is the order they update in. Moving them
# is covered through World in test_world.gd.

const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0}
const SOIL_MAP := {"width_tiles": 4, "height_tiles": 2}


func _scene() -> SceneSim:
	return SceneSim.new(SceneSim.SceneId.NEST, Terrain.from_dict(SOIL_MAP, TERRAIN_TUNING))


func test_ants_are_kept_in_id_order_whatever_order_they_arrive_in():
	var scene := _scene()
	for ant_id in [3, 0, 2, 5, 1]:
		scene.add_ant(Ant.new(ant_id))
	var ids := []
	for ant in scene.ants:
		ids.append(ant.id)
	assert_eq(ids, [0, 1, 2, 3, 5])


func test_find_ant_by_id():
	var scene := _scene()
	scene.add_ant(Ant.new(4))
	assert_eq(scene.find_ant(4).id, 4)
	assert_null(scene.find_ant(7), "an ant not in this scene is not found")
