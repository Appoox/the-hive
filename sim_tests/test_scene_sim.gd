extends GutTest
# SceneSim tests (DESIGN.md §2.5, §3.3): ants are kept in id order, whatever
# order they arrive in, because that is the order they update in. Moving them
# is covered through World in test_world.gd.

func test_ants_are_kept_in_id_order_whatever_order_they_arrive_in():
	var scene := SceneSim.new(SceneSim.SceneId.NEST)
	for ant_id in [3, 0, 2, 5, 1]:
		scene.add_ant(Ant.new(ant_id))
	var ids := []
	for ant in scene.ants:
		ids.append(ant.id)
	assert_eq(ids, [0, 1, 2, 3, 5])


func test_find_ant_by_id():
	var scene := SceneSim.new(SceneSim.SceneId.NEST)
	scene.add_ant(Ant.new(4))
	assert_eq(scene.find_ant(4).id, 4)
	assert_null(scene.find_ant(7), "an ant not in this scene is not found")
