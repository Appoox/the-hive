# tools/tuning_overlay.gd
# Sliders for the values in tuning.json that can only be judged by feel
# (DESIGN.md §12, §15 item 12), for one thumb to move while the other plays. A
# button in the top left corner opens and closes them.
#
# A change is in force at once, and this device remembers it. tuning.json itself
# is packed inside the app, where nothing can write to it, so Copy puts the
# changed values on the clipboard as they would be written there, and Reset goes
# back to the file's.
class_name TuningOverlay
extends CanvasLayer

# The sliders, in groups of pages: the section of tuning.json that has the value, its
# key there, lowest, highest, step and unit. The ranges say what is worth trying,
# not what is valid: the World checks its own values however they reach it. A page
# has room for five.
#
# Not here: values nothing uses yet, and those that need a new World or a new
# picture of the terrain, such as cells_per_tile, what a colony starts with, how large
# the surface is and what lies about on it, and when the first worm comes.
const SLIDERS := {
	"ant": {
		"move": [
			["movement", "crawl_speed", 1.0, 10.0, 0.2, " tiles/s"],
			["movement", "turn_rate", 2.0, 30.0, 0.5, " rad/s"],
			["movement", "perpendicular_deadzone_deg", 0.0, 60.0, 1.0, "°"],
			["movement", "corner_ease", 0.0, 0.6, 0.01, " s"],
			["movement", "step_across_reach", 0.0, 3.0, 0.1, " tiles"],
		],
		"fall": [
			["movement", "lets_go_in", 0.0, 1.5, 0.05, " s"],
			["movement", "gravity", 2.0, 60.0, 1.0, " tiles/s²"],
		],
		"fetch": [
			["foraging", "food_reach", 0.4, 2.0, 0.1, " tiles"],
			["movement", "carry_speed_mult", 0.1, 1.0, 0.05, "x"],
			["movement", "carry_turn_penalty", 0.0, 0.9, 0.05, ""],
			["foraging", "granary_reach", 0.5, 4.0, 0.5, " tiles"],
			["foraging", "take_reach", 0.4, 2.0, 0.1, " tiles"],
		],
		"dig": [
			["terrain", "dig_time_base", 0.2, 5.0, 0.1, " s"],
			["terrain", "dig_bite_radius", 0.3, 1.2, 0.05, " tiles"],
			["terrain", "dig_bite_overlap", 0.0, 0.6, 0.05, ""],
			["terrain", "dig_aim_limit_deg", 0.0, 60.0, 1.0, "°"],
			["terrain", "stroke_dig_time", 0.1, 2.0, 0.05, " s"],
		],
		"thumb": [
			["input", "full_speed_drag", 30.0, 300.0, 5.0, " px"],
			["input", "drag_deadzone", 0.0, 60.0, 1.0, " px"],
			["input", "stroke_length", 15.0, 150.0, 5.0, " px"],
			["input", "stroke_angle_deg", 10.0, 80.0, 5.0, "°"],
			["input", "dig_aim_step_deg", 0.0, 45.0, 1.0, "°"],
		],
		"others": [
			["foraging", "go_on_reach", 0.5, 10.0, 0.5, " tiles"],
			["foods", "your_pull", 0.5, 10.0, 0.5, " ants"],
			["foods", "waits_for_help", 1.0, 120.0, 1.0, " s"],
			["foods", "calls_for_help", 1.0, 10.0, 0.5, "x"],
		],
		"view": [
			["presentation", "default_zoom", 1.0, 8.0, 0.1, "x"],
			["presentation", "camera_smoothing", 0.0, 0.6, 0.01, " s"],
			["presentation", "scent_wisp_opacity", 0.0, 1.0, 0.05, ""],
			["presentation", "scent_heatmap_opacity", 0.0, 1.0, 0.05, ""],
			["presentation", "food_smell_opacity", 0.0, 1.0, 0.05, ""],
		],
	},
	"trails": {
		"scent": [
			["pheromone", "player_trail_strength", 0.0, 20.0, 0.5, ""],
			["pheromone", "ai_trail_strength", 0.0, 5.0, 0.1, ""],
			["pheromone", "diffusion_rate", 0.0, 0.2, 0.005, " /s"],
			["presentation", "wind_opacity", 0.0, 1.0, 0.05, ""],
		],
		"how long": [
			["pheromone", "forage_half_life", 10.0, 900.0, 10.0, " s"],
			["pheromone", "forage_half_life_in_nest", 5.0, 600.0, 5.0, " s"],
			["pheromone", "trail_full", 1.0, 100.0, 1.0, ""],
		],
		"go out": [
			["foraging", "join_scent", 0.5, 50.0, 0.5, ""],
			["foraging", "scout_chance", 0.0, 0.1, 0.005, ""],
			["foraging", "discouraged_time", 0.0, 600.0, 10.0, " s"],
			["foraging", "search_time", 10.0, 300.0, 10.0, " s"],
			["foraging", "crosswind_pull", 0.0, 1.0, 0.05, ""],
		],
		"follow": [
			["foraging", "scent_floor", 0.05, 2.0, 0.05, ""],
			["foraging", "trail_loyalty", 0.0, 6.0, 0.5, ""],
			["foraging", "bend_share", 0.0, 1.0, 0.05, ""],
			["foraging", "homeward_pull", 0.0, 1.0, 0.05, ""],
			["movement", "still_held_deg", 0.0, 180.0, 5.0, "°"],
		],
		"sniff": [
			["foraging", "sniff_angle_deg", 10.0, 90.0, 5.0, "°"],
			["foraging", "trail_turn_deg", 0.0, 90.0, 5.0, "°"],
			["pheromone", "gradient_sample_radius", 0.5, 5.0, 0.5, " tiles"],
			["presentation", "alarm_wisp_opacity", 0.0, 1.0, 0.05, ""],
			["presentation", "worm_scent_opacity", 0.0, 1.0, 0.05, ""],
		],
		"wander": [
			["foraging", "stride", 0.25, 4.0, 0.25, " tiles"],
			["foraging", "wander_noise", 0.0, 1.5, 0.05, " rad"],
			["foraging", "idle_walk", 1.0, 40.0, 1.0, " tiles"],
			["foraging", "idle_rest", 1.0, 60.0, 1.0, " s"],
			["foraging", "idle_speed_mult", 0.1, 1.0, 0.05, "x"],
		],
	},
	"nest": {
		"food": [
			["surface", "food_respawn_interval", 20.0, 600.0, 10.0, " s"],
			["surface", "food_per_source", 0.0, 100.0, 2.0, ""],
			["surface", "food_per_source_far", 0.0, 200.0, 4.0, ""],
			["surface", "food_distance_min", 0.0, 50.0, 5.0, " tiles"],
			["colony", "food_per_crumb", 1.0, 30.0, 1.0, ""],
		],
		"brood": [
			["colony", "egg_interval", 5.0, 120.0, 5.0, " s"],
			["colony", "intake_time", 30.0, 1800.0, 30.0, " s"],
			["colony", "intake_trusted", 0.1, 1.0, 0.05, ""],
			["colony", "food_per_larva", 1.0, 30.0, 1.0, ""],
			["colony", "larva_maturation_time", 10.0, 900.0, 10.0, " s"],
		],
		"spoil": [
			["nestwork", "haul_chance", 0.0, 1.0, 0.05, ""],
			["nestwork", "spoil_load", 0.05, 1.0, 0.05, ""],
			["nestwork", "spoil_haul_time", 0.0, 10.0, 0.5, " s"],
		],
		"heaps": [
			["nestwork", "heap_spread", 0.0, 1.0, 0.05, " tiles"],
			["nestwork", "heap_share", 0.0, 1.0, 0.01, ""],
			["surface", "earth_steepness", 0.1, 1.5, 0.05, ""],
			["presentation", "entrance_glow_scale", 0.0, 3.0, 0.1, "x"],
		],
		"room": [
			["nestwork", "room_per_ant", 0.5, 10.0, 0.5, " tiles²"],
			["nestwork", "dig_chance", 0.0, 1.0, 0.05, ""],
			["nestwork", "worker_dig_speed", 0.05, 1.0, 0.05, "x"],
			["nestwork", "chamber_width_max", 4.0, 20.0, 1.0, " tiles"],
			["nestwork", "chamber_spacing", 3.0, 8.0, 0.2, " tiles"],
		],
		"hunger": [
			["colony", "larva_starve_time", 30.0, 1800.0, 30.0, " s"],
			["colony", "food_upkeep_per_ant", 0.005, 0.1, 0.005, " /s"],
			["colony", "ant_starve_time_min", 30.0, 600.0, 30.0, " s"],
			["colony", "ant_starve_time_max", 30.0, 1200.0, 30.0, " s"],
			["combat", "soldier_heal_time", 5.0, 600.0, 5.0, " s"],
		],
	},
	"food": {
		"eating": [
			["eating", "eats_from", 0.05, 0.95, 0.05, ""],
			["eating", "begs_from", 0.05, 0.95, 0.05, ""],
			["eating", "queen_starve_time", 30.0, 1800.0, 30.0, " s"],
			["eating", "queen_due_from", 0.05, 0.95, 0.05, ""],
			["eating", "eggs_per_crumb", 1, 8, 1, ""],
		],
		"eat": [
			["eating", "yours_lasts", 30.0, 1800.0, 10.0, " s"],
			["eating", "faint_from", 0.0, 0.95, 0.05, ""],
			["eating", "faint_speed", 0.1, 1.0, 0.05, "x"],
			["eating", "meal_time", 0.2, 10.0, 0.2, " s"],
			["eating", "share_time", 0.2, 10.0, 0.2, " s"],
		],
		"starving": [
			["worm", "starve_time", 0.0, 1800.0, 10.0, " s"],
			["worm", "comes_back_after", 0.0, 900.0, 5.0, " s"],
			["worm", "hungry_vigour", 0.1, 1.0, 0.05, "x"],
			["foods", "fresh_lasts", 0.0, 1800.0, 30.0, " s"],
			["foods", "fresh_fills", 0.5, 4.0, 0.1, "x"],
		],
		"drops": [
			["foods", "drop_count", 0, 8, 1, ""],
			["foods", "drop_drinks", 1, 60, 1, " ants"],
			["foods", "drop_interval", 10.0, 900.0, 10.0, " s"],
			["foods", "drink_crumbs", 0.5, 5.0, 0.5, ""],
			["foods", "drink_time", 0.5, 10.0, 0.5, " s"],
		],
		"sips": [
			["foods", "sips", 1, 12, 1, ""],
			["foods", "comes_from", 1.0, 20.0, 0.5, " tiles"],
			["foods", "guests", 0, 8, 1, ""],
		],
		"insects": [
			["foods", "insect_count", 0, 6, 1, ""],
			["foods", "insect_interval", 10.0, 900.0, 10.0, " s"],
			["foods", "insect_pieces", 2, 60, 1, ""],
			["foods", "insect_pieces_far", 2, 120, 1, ""],
			["foods", "pieces_per_ant", 1.0, 20.0, 0.5, ""],
		],
		"meat": [
			["foods", "meat_per_larva", 0.0, 10.0, 0.5, ""],
			["foods", "eggs_per_piece", 1, 6, 1, ""],
			["foods", "enough_meat", 4, 120, 2, ""],
			["foods", "drag_speed", 0.2, 3.0, 0.1, " tiles/s"],
			["foods", "cut_time", 0.5, 10.0, 0.5, " s"],
		],
	},
	"worm": {
		"raid": [
			["worm", "spawn_interval", 30.0, 900.0, 10.0, " s"],
			["worm", "spawn_interval_min", 30.0, 600.0, 10.0, " s"],
			["worm", "move_speed", 0.5, 6.0, 0.1, " tiles/s"],
		],
		"how strong": [
			["worm", "health_first", 10.0, 400.0, 10.0, ""],
			["worm", "first_few", 0, 10, 1, ""],
			["worm", "weakest", 0.1, 1.0, 0.05, "x"],
			["worm", "health_per_ant", 0.0, 50.0, 1.0, ""],
		],
		"meal": [
			["worm", "meal", 0.5, 10.0, 0.5, " larvae"],
			["worm", "bite_time", 0.2, 5.0, 0.1, " s"],
			["worm", "bite_reach", 0.3, 2.0, 0.1, " tiles"],
			["worm", "crumbs_per_bite", 1.0, 30.0, 1.0, ""],
			["worm", "ant_fill", 0.0, 1.0, 0.05, ""],
		],
		"fight": [
			["worm", "damage_per_second", 0.0, 60.0, 1.0, ""],
			["combat", "soldier_health", 5.0, 200.0, 5.0, ""],
			["combat", "soldier_damage_per_second", 0.0, 20.0, 0.5, ""],
			["combat", "soldier_holds", 1.0, 100.0, 1.0, ""],
			["worm", "retreat_health_pct", 0.0, 0.9, 0.05, ""],
		],
		"close": [
			["nestwork", "close_time", 0.0, 4.0, 0.1, " s"],
			["nestwork", "tunnel_width_max", 1.0, 1.6, 0.05, " tiles"],
			["nestwork", "plug_radius", 0.7, 1.5, 0.05, " tiles"],
			["worm", "snap_rest", 0.0, 30.0, 0.5, " s"],
			["worm", "patience", 0.0, 60.0, 1.0, " s"],
		],
		"rest": [
			["worm", "health_most", 50.0, 5000.0, 50.0, ""],
			["worm", "spawn_interval_decay", 0.5, 1.0, 0.01, "x"],
			["worm", "crumbs_fill", 0.1, 2.0, 0.1, ""],
			["worm", "nest_speed_mult", 0.1, 1.5, 0.05, "x"],
			["combat", "worm_sight", 1.0, 8.0, 0.5, " tiles"],
		],
		"smell": [
			["worm", "smell_reach", 0.0, 40.0, 1.0, " tiles"],
			["worm", "scent_strength", 0.0, 30.0, 1.0, " /s"],
			["pheromone", "worm_half_life", 2.0, 60.0, 1.0, " s"],
			["pheromone", "worm_diffusion_rate", 0.0, 4.0, 0.1, " /s"],
			["combat", "dares_from", 0.0, 20.0, 0.5, ""],
		],
	},
	"more": {
		"wind": [
			["surface", "food_smell_reach", 1.0, 30.0, 0.5, " tiles"],
			["surface", "food_smell_widening", 0.0, 1.0, 0.02, ""],
			["surface", "food_smell_near", 0.5, 8.0, 0.1, " tiles"],
			["surface", "wind_turn_interval", 5.0, 900.0, 5.0, " s"],
			["surface", "wind_turn_deg", 0.0, 180.0, 5.0, "°"],
		],
		"alarm": [
			["pheromone", "player_alarm_strength", 0.0, 200.0, 5.0, " /s"],
			["pheromone", "ant_alarm_strength", 0.0, 50.0, 1.0, " /s"],
			["pheromone", "alarm_half_life", 2.0, 60.0, 1.0, " s"],
			["pheromone", "alarm_diffusion_rate", 0.0, 8.0, 0.1, " /s"],
			["pheromone", "alarm_threshold", 0.05, 3.0, 0.05, ""],
		],
		"roused": [
			["pheromone", "alarm_lay_time", 0.5, 15.0, 0.5, " s"],
			["pheromone", "death_alarm_burst", 0.0, 60.0, 1.0, ""],
			["pheromone", "entrance_transfer_rate", 0.0, 0.5, 0.01, ""],
			["combat", "roused_time", 0.5, 20.0, 0.5, " s"],
			["pheromone", "uproar_from", 5.0, 300.0, 5.0, ""],
		],
		"queen": [
			["queen", "stroll_speed", 0.0, 3.0, 0.1, " tiles/s"],
			["queen", "hurry_speed", 0.1, 4.0, 0.1, " tiles/s"],
			["queen", "rest_time", 0.0, 60.0, 1.0, " s"],
			["queen", "sees_worm_from", 0.0, 12.0, 0.5, " tiles"],
			["queen", "sees_crumb_from", 0.0, 10.0, 0.5, " tiles"],
		],
		"raise a queen": [
			["rearing", "pieces", 1, 20, 1, ""],
			["rearing", "piece_lasts", 10.0, 300.0, 10.0, " s"],
			["rearing", "larger_by", 0.0, 0.2, 0.01, ""],
		],
		"chambers": [
			["hoarding", "tips_from", 1, 10, 1, ""],
			["hoarding", "likes_top", 0.0, 100.0, 5.0, ""],
			["hoarding", "movers", 0, 10, 1, ""],
			["queen", "moves_speed", 0.0, 3.0, 0.1, " tiles/s"],
		],
		"castes": [
			["colony", "soldier_ratio_default", 0.0, 1.0, 0.05, ""],
			["colony", "soldier_ratio_most", 0.0, 1.0, 0.05, ""],
			["colony", "alert_alarm", 10.0, 2000.0, 10.0, ""],
			["colony", "alert_time", 30.0, 3600.0, 30.0, " s"],
			["combat", "soldier_attack_range", 0.5, 3.0, 0.1, " tiles"],
		],
		"helpers": [
			["colony", "soldiers_per_worker_most", 0.0, 2.0, 0.05, ""],
			["colony", "soldiers_help_below", 0.0, 3.0, 0.1, ""],
			["colony", "gardener_ratio", 0.0, 1.0, 0.05, ""],
		],
		"other": [
			["movement", "climb_speed", 0.1, 1.0, 0.05, "x"],
			["presentation", "night_opacity", 0.0, 1.0, 0.02, ""],
			["kin", "queens_from", 0, 100, 1, " ants"],
			["kin", "queens", 0, 5, 1, ""],
			["kin", "founding_time", 0.0, 900.0, 10.0, " s"],
		],
	},
	"new": {
		"dirt": [
			["movement", "loose_dirt_speed", 0.05, 1.0, 0.05, "x"],
			["nestwork", "player_load", 0.1, 4.0, 0.1, " tiles²"],
			["nestwork", "tunnel_width_most", 1.5, 5.0, 0.1, " tiles"],
			["nestwork", "dirt_reach", 0.0, 10.0, 0.5, " tiles"],
			["nestwork", "scrape_rate", 0.1, 5.0, 0.1, " tiles²/s"],
		],
		"digger": [
			["worm", "digs_from", 1, 20, 1, ". worm"],
			["worm", "digs_chance", 0.0, 1.0, 0.05, ""],
			["worm", "dig_speed", 0.1, 3.0, 0.1, " tiles/s"],
			["worm", "through_time", 1.0, 120.0, 1.0, " s"],
			["worm", "searches_for", 0.0, 120.0, 2.0, " s"],
		],
		"dead": [
			["worm", "crumbs_most", 0.0, 100.0, 5.0, " crumbs"],
			["colony", "crumbs_per_dead_ant", 0, 5, 1, " crumbs"],
			["colony", "remains_last", 10.0, 900.0, 10.0, " s"],
		],
		"messenger": [
			["combat", "messenger_speed", 0.5, 3.0, 0.1, "x"],
			["combat", "messenger_rest", 0.0, 300.0, 5.0, " s"],
			["combat", "messenger_felt_from", 0.5, 12.0, 0.5, " tiles"],
		],
		"life": [
			["colony", "egg_share", 0.0, 0.45, 0.05, ""],
			["colony", "pupa_share", 0.0, 0.45, 0.05, ""],
			["colony", "fed_lasts", 0.0, 200.0, 5.0, " s"],
			["colony", "life_min", 0.0, 7200.0, 60.0, " s"],
			["colony", "life_max", 0.0, 7200.0, 60.0, " s"],
		],
		"night": [
			["day", "length", 60.0, 1800.0, 30.0, " s"],
			["day", "night_share", 0.0, 0.8, 0.05, ""],
			["day", "outings_at_night", 0.0, 1.0, 0.05, "x"],
			["day", "sight_at_night", 0.1, 1.0, 0.05, "x"],
			["day", "worms_at_night", 0.5, 6.0, 0.1, "x"],
		],
		"thieves": [
			["thieves", "interval", 30.0, 1800.0, 30.0, " s"],
			["thieves", "gallery_speed", 0.1, 3.0, 0.1, " tiles/s"],
			["thieves", "party", 0, 8, 1, ""],
			["thieves", "party_every", 5.0, 120.0, 5.0, " s"],
			["thieves", "takes_most", 0, 12, 1, " larvae"],
		],
	},
	"sky": {
		"rain": [
			["weather", "rain_every", 30.0, 1800.0, 30.0, " s"],
			["weather", "rain_lasts", 5.0, 240.0, 5.0, " s"],
			["weather", "clouds_before", 0.0, 120.0, 5.0, " s"],
			["weather", "scent_in_rain", 1.0, 120.0, 1.0, " s"],
			["weather", "outings_in_rain", 0.0, 1.0, 0.05, "x"],
		],
		"wet ants": [
			["shower", "hurries", 1.0, 2.0, 0.03, "x"],
			["shower", "drops_load", 0.0, 1.0, 0.05, ""],
			["shower", "wet_in", 1.0, 60.0, 1.0, " s"],
			["shower", "wet_pace", 0.2, 1.0, 0.05, "x"],
			["shower", "dry_in", 1.0, 60.0, 1.0, " s"],
		],
		"mud": [
			["weather", "softens", 0.1, 1.0, 0.05, "x"],
			["weather", "soaks_down", 0.0, 60.0, 1.0, " tiles"],
			["weather", "dries_in", 10.0, 600.0, 10.0, " s"],
			["weather", "puddles", 0, 16, 1, ""],
			["weather", "in_puddle", 0.1, 1.0, 0.05, "x"],
		],
		"flood": [
			["weather", "runs_in", 0.0, 2.0, 0.05, " tiles/s"],
			["weather", "wall", 0.05, 0.6, 0.05, " tiles"],
			["weather", "seeps", 0.0, 10.0, 0.25, " t/min"],
			["weather", "drowns_in", 0.0, 120.0, 5.0, " s"],
			["weather", "rots", 0.0, 2.0, 0.05, " /s"],
		],
		"swimming": [
			["swimming", "deep", 0.05, 1.5, 0.05, " tiles"],
			["swimming", "rises", 0.2, 5.0, 0.2, " tiles/s"],
			["swimming", "paddles", 0.1, 3.0, 0.1, " tiles/s"],
			["swimming", "raft_holds", 0.0, 10.0, 0.5, ""],
		],
		"year": [
			["seasons", "days", 0.1, 4.0, 0.1, " days"],
			["seasons", "spring_rain", 0.0, 4.0, 0.1, "x"],
			["seasons", "summer_rain", 0.0, 4.0, 0.1, "x"],
			["seasons", "autumn_rain", 0.0, 4.0, 0.1, "x"],
			["seasons", "winter_snow", 0.0, 4.0, 0.1, "x"],
		],
		"crop": [
			["seasons", "spring_growth", 0.0, 4.0, 0.1, "x"],
			["seasons", "summer_insects", 0.0, 4.0, 0.1, "x"],
			["seasons", "autumn_growth", 0.0, 4.0, 0.1, "x"],
			["litter", "leaves_fall_in", 30.0, 1200.0, 30.0, " s"],
			["litter", "leaves_rot_in", 30.0, 1200.0, 30.0, " s"],
		],
		"winter rest": [
			["fat", "fat_crumbs", 0.1, 5.0, 0.1, " crumbs"],
			["fat", "stay_in_store", 0.0, 2.0, 0.1, " crumbs"],
			["seasons", "winter_growth", 0.0, 1.0, 0.05, "x"],
			["seasons", "winter_ages", 0.0, 1.0, 0.05, "x"],
			["presentation", "rest_speed", 1.0, 60.0, 1.0, "x"],
		],
		"cold": [
			["weather", "washes_off", 0.0, 1.0, 0.02, "x"],
			["weather", "overgrown_in", 0.0, 3600.0, 60.0, " s"],
			["seasons", "winter_hunger", 0.1, 2.0, 0.05, "x"],
			["seasons", "cold_drains", 0.5, 20.0, 0.5, "x"],
			["seasons", "winter_speed", 0.2, 1.0, 0.05, "x"],
		],
		"paths": [
			["litter", "leaves_pace", 0.1, 1.0, 0.05, "x"],
			["litter", "sticks_pace", 0.1, 1.0, 0.05, "x"],
			["litter", "busy", 0.0, 40.0, 0.5, " tiles"],
			["litter", "traffic_lasts", 10.0, 900.0, 10.0, " s"],
			["litter", "tidies", 0.0, 1.0, 0.05, "/tile"],
		],
		"old": [
			["litter", "sticks", 0, 60, 2, ""],
			["litter", "twigs_last", 1.0, 40.0, 1.0, " days"],
			["weather", "falls_in", 0.0, 20.0, 0.5, " rains"],
			["weather", "keeps_bare", 0.0, 12.0, 0.5, " tiles"],
			["combat", "worm_felt", 0.0, 15.0, 0.5, " tiles"],
		],
	},
	"winter": {
		"frost": [
			["frost", "creeps_down", 0.0, 6.0, 0.1, "/min"],
			["frost", "draught_takes", 1.0, 30.0, 0.5, " s/tile"],
			["frost", "draught_loses", 0.0, 0.1, 0.002, "/tile"],
			["frost", "ant_warms", 0.0, 0.1, 0.002, ""],
		],
		"thaw": [
			["frost", "thaws_in", 5.0, 240.0, 5.0, " s"],
			["frost", "gone_in", 5.0, 300.0, 5.0, " s"],
		],
		"stiff": [
			["frost", "larva_dies_in", 10.0, 300.0, 5.0, " s"],
			["frost", "stiff_speed", 0.05, 1.0, 0.05, "x"],
			["frost", "closes_after", 0.0, 300.0, 5.0, " s"],
			["frost", "closes_in", 1.0, 120.0, 1.0, " s"],
			["snow", "burden_speed", 0.2, 1.0, 0.05, "x"],
		],
		"snow": [
			["snow", "lasts_out", 10.0, 300.0, 5.0, " s"],
			["snow", "sun_helps", 1.0, 5.0, 0.1, "x"],
			["snow", "dark_share", 0.1, 1.0, 0.05, "x"],
			["snow", "dies_after", 0.0, 600.0, 10.0, " s"],
			["snow", "wakes_in", 1.0, 60.0, 1.0, " s"],
		],
		"waste": [
			["waste", "tidiers", 0, 8, 1, ""],
			["waste", "heap_from", 3.0, 25.0, 0.5, " tiles"],
			["waste", "rots_in", 60.0, 7200.0, 60.0, " s"],
			["waste", "meat_is_short", 0, 40, 1, ""],
		],
		"sprouts": [
			["waste", "sprouts_in", 0.0, 10000.0, 100.0, " s"],
			["waste", "sprout_keeps", 0.0, 600.0, 10.0, " s"],
		],
		"buried": [
			["snow", "smells_from", 0.0, 12.0, 0.5, " tiles"],
			["snow", "strokes", 1, 12, 1, ""],
			["snow", "covers_in", 5.0, 600.0, 5.0, " s"],
		],
	},
	"plants": {
		"grow": [
			["plants", "roots_in", 0.0, 300.0, 5.0, " s"],
			["plants", "grows_in", 30.0, 3600.0, 30.0, " s"],
			["plants", "widest", 1.0, 8.0, 0.2, " tiles"],
			["plants", "dies_below", 0.0, 1.0, 0.05, ""],
			["plants", "withers_in", 10.0, 900.0, 10.0, " s"],
		],
		"seeds": [
			["plants", "carries", 0, 80, 1, ""],
			["plants", "seeds_differ", 0.0, 1.0, 0.05, ""],
			["plants", "rich_ground", 1.0, 8.0, 0.1, "x"],
			["plants", "enriches", 0.0, 0.5, 0.01, ""],
			["plants", "survives_winter", 0.0, 1.0, 0.05, ""],
		],
		"spread": [
			["plants", "loses", 0.0, 1.0, 0.02, ""],
			["plants", "young_ones", 0.0, 3.0, 0.1, ""],
			["plants", "draws_insects", 0.0, 3.0, 0.1, "x"],
			["plants", "violet_fills", 0.1, 2.0, 0.1, "x"],
		],
		"trees": [
			["trees", "crown", 5.0, 40.0, 1.0, " tiles"],
			["trees", "falls_near", 0.0, 1.0, 0.05, ""],
			["trees", "shade", 0.0, 0.9, 0.05, ""],
			["trees", "leaves_far", 0.0, 1.0, 0.05, "x"],
		],
		"climbing": [
			["climbing", "pace", 0.1, 1.5, 0.05, "x"],
			["climbing", "goes_round_in", 0.05, 1.0, 0.05, " s"],
			["climbing", "fruit_reach", 0.25, 2.0, 0.05, " tiles"],
			["nectar", "back_in", 10.0, 900.0, 10.0, " s"],
		],
		"fetching": [
			["climbing", "fetchers", 0, 12, 1, ""],
			["climbing", "sees_seeds_from", 0.5, 10.0, 0.5, " tiles"],
			["climbing", "lets_fall", 0.0, 1.0, 0.05, ""],
		],
		"aphids": [
			["aphids", "wild", 0, 12, 1, ""],
			["aphids", "doubles_in", 20.0, 900.0, 10.0, " s"],
			["aphids", "drop_in", 5.0, 600.0, 5.0, " s"],
			["aphids", "guards", 0, 6, 1, ""],
			["aphids", "eaten", 0.0, 1.0, 0.05, ""],
		],
		"aphids' harm": [
			["aphids", "bears", 2, 60, 1, ""],
			["aphids", "overrun_in", 30.0, 1200.0, 30.0, " s"],
			["aphids", "costs_seeds", 0.0, 1.0, 0.02, ""],
			["aphids", "hunters_every", 0.0, 600.0, 15.0, " s"],
		],
		"cutting": [
			["cutting", "arc_speed", 40.0, 600.0, 10.0, " °/s"],
			["cutting", "half_moon", 0.1, 1.0, 0.05, " tiles"],
			["cutting", "stem_strokes", 3.0, 120.0, 1.0, ""],
			["presentation", "buzz", 0.0, 1.0, 0.1, "x"],
		],
		"regrows": [
			["cutting", "leaves_back_in", 10.0, 900.0, 10.0, " s"],
			["cutting", "wilts_in", 10.0, 900.0, 10.0, " s"],
			["cutting", "root_costs", 0.0, 1.0, 0.02, ""],
			["cutting", "root_recovers", 0.0, 1.0, 0.02, ""],
		],
		"cut helps": [
			["cutting", "helpers", 0, 8, 1, ""],
			["cutting", "helper_strokes", 0.0, 10.0, 0.25, "/s"],
			["cutting", "sap", 0.0, 12.0, 0.5, " drinks"],
		],
		"falls on worm": [
			["cutting", "crushes", 0.0, 300.0, 5.0, ""],
			["cutting", "pins_for", 0.0, 30.0, 1.0, " s"],
		],
	},
	"build": {
		"stones": [
			["paving", "goes_every", 10.0, 600.0, 10.0, " s"],
			["paving", "fetches_from", 5.0, 60.0, 1.0, " tiles"],
			["paving", "washed_free", 0, 40, 1, ""],
			["paving", "holds", 0.0, 1.0, 0.05, ""],
			["paving", "buried_by", 0.02, 0.6, 0.01, " tiles"],
		],
		"roof": [
			["roof", "roofs_every", 5.0, 300.0, 5.0, " s"],
			["roof", "builders", 0, 6, 1, ""],
			["roof", "roof_reach", 0.8, 4.0, 0.1, " tiles"],
			["roof", "needles_last", 0.2, 8.0, 0.2, " seasons"],
			["roof", "leaves_last", 0.2, 8.0, 0.2, " seasons"],
		],
		"below a roof": [
			["roof", "sheds", 0.0, 1.0, 0.05, ""],
			["roof", "insulates", 0.0, 1.0, 0.05, ""],
			["roof", "warms", 0.0, 1.0, 0.05, ""],
			["roof", "warms_down_to", 2.0, 30.0, 1.0, " tiles"],
		],
		"roof's hole": [
			["roof", "covered_in", 1.0, 30.0, 1.0, " s"],
			["roof", "pushes_through", 0.0, 5.0, 0.1, " s"],
		],
		"earth walls": [
			["walling", "wall_layer", 0.12, 0.8, 0.01, " tiles"],
			["walling", "wall_leaves", 0.5, 3.0, 0.1, " tiles"],
			["walling", "too_wide", 1.0, 6.0, 0.1, " tiles"],
			["walling", "wall_until", 0.8, 3.0, 0.1, " tiles"],
		],
		"filling": [
			["walling", "loads_to_fill", 1, 8, 1, ""],
			["walling", "widest_fill", 2.0, 16.0, 1.0, " tiles"],
		],
		"clay": [
			["clay", "share_of_ground", 0.0, 0.8, 0.02, ""],
			["clay", "pressed", 0.0, 1.0, 0.05, ""],
			["clay", "covers", 0.5, 6.0, 0.5, "x"],
			["clay", "press_speed", 1.0, 20.0, 1.0, " tiles/s"],
		],
		"walls": [
			["clay", "holds_water", 0.0, 1.0, 0.05, ""],
			["clay", "worm_takes", 0.0, 60.0, 1.0, " s"],
			["clay", "next_takes", 0.0, 1.0, 0.05, " times"],
		],
		"resin": [
			["resin", "wounds", 0, 12, 1, ""],
			["resin", "oozes_in", 10.0, 600.0, 10.0, " s"],
			["resin", "bleeds_for", 60.0, 2400.0, 30.0, " s"],
		],
		"stuck": [
			["resin", "lasts", 30.0, 1800.0, 30.0, " s"],
			["resin", "ages_by", 0.0, 1.0, 0.05, "x"],
			["resin", "wanted", 0, 4, 1, ""],
		],
	},
	"flight": {
		"hill": [
			["flight", "after_rain", 10.0, 900.0, 10.0, " s"],
			["flight", "waits_for", 10.0, 600.0, 10.0, " s"],
			["flight", "males", 0, 20, 1, ""],
			["flight", "mates_in", 0.5, 20.0, 0.5, " s"],
		],
		"wings": [
			["flight", "flies_at", 4.0, 25.0, 0.5, " tiles/s"],
			["flight", "flight_turns", 0.5, 8.0, 0.1, " rad/s"],
			["flight", "flies_for", 10.0, 300.0, 5.0, " s"],
		],
		"bird": [
			["flight", "bird_every", 0.0, 60.0, 1.0, " s"],
			["flight", "bird_speed", 5.0, 30.0, 0.5, " tiles/s"],
			["flight", "bird_turns", 0.0, 6.0, 0.1, " rad/s"],
			["flight", "bird_stoops", 0.0, 30.0, 1.0, " tiles"],
			["flight", "bird_catches", 0.0, 3.0, 0.1, " tiles"],
		],
		"hunters": [
			["founding", "hunters", 0, 12, 1, ""],
			["founding", "hunters_after", 0.0, 60.0, 1.0, " s"],
			["founding", "stranger_pace", 0.1, 1.5, 0.05, "x"],
			["founding", "hunters_bite", 0.0, 1.0, 0.02, " a second"],
		],
		"hole": [
			["founding", "breaks_in", 0.5, 20.0, 0.5, " s"],
			["founding", "rich_softer", 0.0, 0.9, 0.05, ""],
		],
		"first brood": [
			["founding", "queen_body", 4, 80, 1, " meals"],
			["founding", "first_eggs_take", 1.0, 120.0, 1.0, " s"],
			["founding", "first_meals", 1, 10, 1, ""],
			["founding", "meal_keeps", 2.0, 120.0, 1.0, " s"],
			["founding", "goes_without", 2.0, 120.0, 1.0, " s"],
		],
		"settled": [
			["founding", "first_pupae_take", 1.0, 120.0, 1.0, " s"],
			["founding", "settled_width", 4.0, 20.0, 0.5, " tiles"],
			["founding", "settled_food", 0.0, 60.0, 1.0, ""],
			["founding", "settled_meat", 0.0, 60.0, 1.0, ""],
			["founding", "settled_brood", 0, 12, 1, ""],
		],
		"her garden": [
			["founding", "settled_garden", 0.0, 10.0, 0.5, " tiles"],
			["founding", "settled_tufts", 0, 14, 1, ""],
		],
	},
	"rivals": {
		"their luck": [
			["rivals", "yields_least", 0.1, 3.0, 0.1, "x"],
			["rivals", "yields_most", 0.1, 3.0, 0.1, "x"],
		],
		"meeting": [
			["rivals", "smelled_from", 0.5, 6.0, 0.1, " tiles"],
			["rivals", "calls_from", 1.0, 20.0, 1.0, " tiles"],
		],
		"daring": [
			["rivals", "brawls_from", 0.0, 3.0, 0.1, ""],
			["rivals", "soldier_counts", 0.5, 8.0, 0.5, "x"],
			["rivals", "bolder_at_home", 0.5, 4.0, 0.1, "x"],
			["rivals", "runs_below", 0.0, 1.0, 0.05, ""],
			["rivals", "dares_inside", 0.2, 5.0, 0.1, "x"],
		],
		"biting": [
			["rivals", "worker_bite", 0.5, 20.0, 0.5, " a second"],
			["rivals", "soldier_bite", 0.5, 20.0, 0.5, " a second"],
			["rivals", "heals_in", 10.0, 600.0, 10.0, " s"],
			["rivals", "queen_lasts", 10.0, 600.0, 10.0, ""],
		],
		"being held": [
			["rivals", "held_speed", 0.05, 1.0, 0.05, "x"],
			["rivals", "tugs_to_free", 1.0, 30.0, 1.0, ""],
			["rivals", "dazed_for", 0.0, 10.0, 0.5, " s"],
		],
		"border": [
			["border", "goes_back_in", 20.0, 2000.0, 20.0, " s"],
			["border", "footprints", 0.0, 0.05, 0.001, ""],
			["border", "won", 0.0, 2.0, 0.05, ""],
			["border", "won_reach", 2.0, 60.0, 1.0, " tiles"],
		],
		"their ground": [
			["border", "turns_from", 0.0, 1.0, 0.05, ""],
			["border", "leaves_trail_from", 0.0, 1.0, 0.05, ""],
		],
	},
	"raids": {
		"their raids": [
			["raiding", "from_day", 0.0, 12.0, 1.0, ""],
			["raiding", "raids_from", 0.5, 5.0, 0.1, "x"],
			["raiding", "raid_share", 0.1, 1.0, 0.05, "x"],
			["raiding", "gathers_for", 10.0, 300.0, 5.0, " s"],
			["raiding", "stays_for", 10.0, 300.0, 5.0, " s"],
		],
		"their scout": [
			["raiding", "counts_for", 5.0, 120.0, 5.0, " s"],
			["raiding", "counts_as", 1.0, 15.0, 0.5, "x"],
			["raiding", "soldier_seen_as", 1.0, 6.0, 0.5, "x"],
			["raiding", "seen_from", 0.5, 10.0, 0.5, " tiles"],
			["raiding", "scared_after", 1.0, 10.0, 1.0, "x"],
		],
		"what for": [
			["raiding", "if_nothing_lacks", 0.5, 4.0, 0.05, "x"],
			["raiding", "at_moment", 0.2, 1.5, 0.05, "x"],
			["raiding", "for_revenge", 0.2, 1.5, 0.05, "x"],
			["raiding", "food_low", 0.0, 6.0, 0.25, ""],
			["raiding", "brood_low", 0.0, 1.0, 0.05, ""],
		],
		"in your nest": [
			["raiding", "gives_up_at", 0.05, 1.0, 0.05, "x"],
			["raiding", "bites_queen_for", 0.0, 60.0, 1.0, " s"],
			["raiding", "fills_from", 0.0, 5.0, 0.1, "x"],
			["raiding", "fills_chance", 0.0, 1.0, 0.05, ""],
		],
		"your patrol": [
			["patrol", "ants", 0.0, 6.0, 1.0, " ants"],
			["patrol", "workers_each", 1.0, 30.0, 1.0, " workers"],
			["patrol", "soldiers_each", 1.0, 30.0, 1.0, " soldiers"],
			["patrol", "apart", 1.0, 120.0, 1.0, " s"],
		],
		"its round": [
			["patrol", "lookout", 4.0, 40.0, 1.0, " tiles"],
			["patrol", "sees_from", 1.0, 40.0, 1.0, " tiles"],
		],
		"in a row": [
			["leading", "touch_reach", 0.5, 4.0, 0.1, " tiles"],
			["leading", "gap", 0.7, 3.0, 0.05, " tiles"],
			["leading", "catches_up", 1.0, 2.0, 0.05, "x"],
			["leading", "leaves_from", 0.1, 1.0, 0.05, ""],
		],
		"your raid": [
			["leading", "grabs_from", 1.0, 15.0, 0.5, " tiles"],
			["leading", "fights_from", 1.0, 15.0, 0.5, " tiles"],
		],
	},
	"nests": {
		"one worm": [
			["rivals", "worms_sooner", 0.1, 2.0, 0.1, "x"],
			["rivals", "trails_smell", 0.0, 0.2, 0.01, ""],
		],
		"settling": [
			["rivals", "settles_in", 10.0, 1200.0, 10.0, " s"],
			["rivals", "settles_without_seasons", 60.0, 3600.0, 60.0, " s"],
		],
		"their hole": [
			["rivals", "fill_time", 1.0, 30.0, 1.0, " s"],
			["rivals", "fill_by_tile", 0.0, 1.0, 0.02, ""],
			["rivals", "fill_slides_in", 5.0, 300.0, 5.0, " s"],
			["rivals", "fill_holds", 1.0, 40.0, 1.0, "x"],
		],
	},
	"garden": {
		"fungus": [
			["garden", "tuft_holds", 0.5, 6.0, 0.5, ""],
			["garden", "keeps", 0.0, 1.0, 0.05, ""],
			["garden", "bits_per_leaf", 0.5, 8.0, 0.5, ""],
			["garden", "bit_grows_in", 5.0, 300.0, 5.0, " s"],
			["garden", "pulp_most", 0.5, 5.0, 0.5, ""],
		],
		"care": [
			["garden", "chew_time", 1.0, 60.0, 1.0, " s"],
			["garden", "chew_rubs", 2, 40, 1, ""],
			["garden", "tenders", 0, 8, 1, ""],
			["garden", "care_lasts", 5.0, 300.0, 5.0, " s"],
			["garden", "weed_time", 1.0, 60.0, 1.0, " s"],
		],
		"mould": [
			["garden", "mould_every", 10.0, 900.0, 10.0, " s"],
			["garden", "mould_grows_in", 5.0, 300.0, 5.0, " s"],
			["garden", "mould_spreads_in", 5.0, 300.0, 5.0, " s"],
			["garden", "mould_eats_in", 5.0, 300.0, 5.0, " s"],
			["garden", "weed_strokes", 1, 20, 1, ""],
		],
		"for leaves": [
			["harvest", "cutters", 0, 40, 1, ""],
			["harvest", "per_plant", 0, 12, 1, ""],
			["harvest", "sees_leaves_from", 0.5, 10.0, 0.5, " tiles"],
			["harvest", "goes_out", 0.0, 1.0, 0.02, ""],
			["harvest", "begins", 0.0, 4.0, 0.01, " a second"],
		],
		"cuts": [
			["harvest", "cuts_in", 1.0, 60.0, 1.0, " s"],
			["harvest", "sap_share", 0.0, 1.0, 0.05, ""],
			["harvest", "leaves_be", 0.0, 1.0, 0.05, ""],
		],
	},
}

# Where this device remembers the changed values: by section and key, each with
# the value tuning.json had for it at the time.
const MEMORY_PATH := "user://tuning_overlay.json"

# Sizes in design pixels, about 15 to a millimetre on the OnePlus 12, where the
# panel covers the left third of the screen.
const PANEL_WIDTH := 790.0
const MARGIN := 30.0
const GAP := 16
const GROUP_GAP := 4
const BUTTON_SIZE := Vector2(130.0, 90.0)
# Tabs share the width of the panel. This is for six of them side by side.
const NARROWEST_TAB := 100.0
# There are more groups than pages in one, so their tabs are narrower.
const NARROWEST_GROUP := 66.0
# So many groups are shown at once.
const GROUPS_AT_ONCE := 7
# And so little room on either side of their words.
const GROUP_PADDING := 7.0
# A group with more pages than this has such narrow tabs for them too. There is room for eight.
const MOST_WIDE_TABS := 6
const ROW_HEIGHT := 135.0
const PANEL_COLOUR := Color(0.05, 0.04, 0.03, 0.8)
# Seconds for which a button says something other than its name after a tap, and
# for which a Reset waits to be confirmed.
const NOTICE_TIME := 2.0

# The parsed tuning.json. Set by the owning view before this enters the tree,
# and never changed here.
var file_tuning: Dictionary
# Whether this is a game with leaf-cutters. For them some numbers are others (Choice), and then a slider stands for that one. Set by the owning view, too.
var is_for_leaf_cutters := false
# Puts a whole tuning in force, given one like file_tuning, and returns whether
# it was taken. Set by the owning view too. A callable rather than a signal
# because of that answer: a value that is refused must not be shown as in force.
var apply: Callable

# The tuning in force: the file's, with the sliders' values in place.
var _tuning: Dictionary
# The sliders of each page, and what holds them and picks them.
var _sliders: Dictionary[String, Array] = {}
var _pages: Dictionary[String, VBoxContainer] = {}
var _tabs: Dictionary[String, TouchButton] = {}
# The same for the groups of pages: the row of tabs of each, what picks it, and the
# page that was open in it last.
var _tab_rows: Dictionary[String, HBoxContainer] = {}
var _group_tabs: Dictionary[String, TouchButton] = {}
var _next_tab: TouchButton
# In a group with more pages than there is room for tabs: which of them are shown together, by a number, and the tab that goes on to the others.
var _part_of: Dictionary[String, int] = {}
var _next_pages: Dictionary[String, TouchButton] = {}
var _shown_group := ""
var _last_page: Dictionary[String, String] = {}
var _corner_button: TouchButton
var _panel: PanelContainer
var _panel_box: StyleBoxFlat
var _copy_button: TouchButton
var _reset_button: TouchButton
var _notice_timer: Timer
# Whether Reset has been tapped once and now asks to be sure.
var _is_reset_waiting := false
# What this device remembers for the other kind of game, where a slider stands for another number. It stays as it is.
var _of_others := {}


func _ready() -> void:
	_tuning = file_tuning.duplicate(true)
	_build_panel()
	_corner_button = _new_button("Tune", _toggle_panel)
	_corner_button.size = BUTTON_SIZE
	_corner_button.is_on_game = true
	add_child(_corner_button)  # After the panel, so it stays on top as Close.
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.timeout.connect(_end_notice)
	add_child(_notice_timer)

	_show_group(SLIDERS.keys()[0])
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	_recall()
	_mark_changes()


# --- The panel --------------------------------------------------------------

func _build_panel() -> void:
	_panel_box = StyleBoxFlat.new()
	_panel_box.bg_color = PANEL_COLOUR
	_panel_box.set_content_margin_all(MARGIN)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _panel_box)
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.gui_input.connect(_keep_press)
	_panel.visible = false
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP)
	_panel.add_child(column)

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	top.add_theme_constant_override("separation", GAP)
	column.add_child(top)
	_copy_button = _new_button("Copy", _copy)
	top.add_child(_copy_button)
	_reset_button = _new_button("Reset", _reset)
	top.add_child(_reset_button)

	var group_row := _new_row(column)
	group_row.add_theme_constant_override("separation", GROUP_GAP)
	for group: String in SLIDERS:
		_group_tabs[group] = _add_tab(group_row, group, _show_group.bind(group), NARROWEST_GROUP)
		_group_tabs[group].padding = GROUP_PADDING
		_last_page[group] = SLIDERS[group].keys()[0]
		_tab_rows[group] = _new_row(column)
	_next_tab = _add_tab(group_row, ">", _show_next_groups, NARROWEST_GROUP / 2.0)
	_next_tab.padding = GROUP_PADDING
	for group: String in SLIDERS:
		var is_full: bool = SLIDERS[group].size() > MOST_WIDE_TABS
		if is_full:
			_tab_rows[group].add_theme_constant_override("separation", GROUP_GAP)
		for page_name: String in SLIDERS[group]:
			if _tabs.has(page_name):
				# The first of the two would be shown all the time, on top of every other.
				push_error("TuningOverlay: two pages are called \"%s\"." % page_name)
			_tabs[page_name] = _add_tab(_tab_rows[group], page_name, _show_page.bind(group, page_name), NARROWEST_GROUP if is_full else NARROWEST_TAB)
			if is_full:
				_tabs[page_name].padding = GROUP_PADDING
			var page := VBoxContainer.new()
			page.add_theme_constant_override("separation", 0)
			column.add_child(page)
			_pages[page_name] = page
			_sliders[page_name] = []
			for spec: Array in SLIDERS[group][page_name]:
				var slider := _new_slider(spec)
				page.add_child(slider)
				_sliders[page_name].append(slider)
		_share_out_tabs(group)


# There is only room for so many tabs in a row. A group with more pages than that shows a part of them at once, and has a tab at the end that goes on to the others, as the groups have.
func _share_out_tabs(group: String) -> void:
	var gap := _tab_rows[group].get_theme_constant("separation") as int
	var wide := func(page_name: String) -> float: return _tabs[page_name].get_combined_minimum_size().x + gap
	var room := PANEL_WIDTH - MARGIN * 2.0 + gap
	var needed: float = SLIDERS[group].keys().reduce(func(sum: float, page_name: String) -> float: return sum + wide.call(page_name), 0.0)
	if needed > room:
		_next_pages[group] = _add_tab(_tab_rows[group], ">", _show_next_pages.bind(group), NARROWEST_GROUP / 2.0)
		_next_pages[group].padding = GROUP_PADDING
		room -= _next_pages[group].get_combined_minimum_size().x + gap
	var part := 0
	var at := 0.0
	for page_name: String in SLIDERS[group]:
		var more: float = wide.call(page_name)
		if at > 0.0 and at + more > room:
			part += 1
			at = 0.0
		at += more
		_part_of[page_name] = part


func _new_row(column: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	column.add_child(row)
	return row


func _add_tab(row: HBoxContainer, text: String, on_tap: Callable, narrowest := NARROWEST_TAB) -> TouchButton:
	var tab := _new_button(text, on_tap)
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.custom_minimum_size.x = narrowest
	row.add_child(tab)
	return tab


func _new_button(text: String, on_tap: Callable) -> TouchButton:
	var button := TouchButton.new()
	button.text = text
	button.custom_minimum_size = BUTTON_SIZE
	button.tapped.connect(on_tap)
	return button


func _new_slider(spec: Array) -> TouchSlider:
	var slider := TouchSlider.new()
	slider.value_name = spec[1]
	slider.section = _place_of(spec[0], slider.value_name, is_for_leaf_cutters)
	slider.file_value = _values_in(file_tuning, slider.section)[slider.value_name]
	slider.value = slider.file_value
	# Stretched if need be, so that the file's value is always on the track.
	slider.lowest = minf(spec[2], slider.file_value)
	slider.highest = maxf(spec[3], slider.file_value)
	slider.step = spec[4]
	slider.unit = spec[5]
	slider.custom_minimum_size.y = ROW_HEIGHT
	slider.asked.connect(_change.bind(slider))
	slider.let_go.connect(_remember)
	return slider


# Keeps a finger that lands on the panel but on none of its controls from
# steering the ant. Anything else goes on to the game: a drag that started there
# may wander over the panel.
func _keep_press(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		_panel.accept_event()


# On a phone held sideways the hole for its camera can be at the left edge, so
# everything starts to the right of that.
func _fit_to_screen() -> void:
	var inset := TouchControl.safe_area(get_viewport()).position.x
	_corner_button.position = Vector2(inset + MARGIN, MARGIN)
	_panel_box.content_margin_left = inset + MARGIN
	_panel.custom_minimum_size.x = inset + PANEL_WIDTH


func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_corner_button.text = "Close" if _panel.visible else "Tune"
	_corner_button.is_on_game = not _panel.visible
	_end_notice()


# There is only room for so many groups at once. The last tab goes on to the others, and back to the first.
func _show_next_groups() -> void:
	var names := SLIDERS.keys()
	var next := (floori(names.find(_shown_group) / float(GROUPS_AT_ONCE)) + 1) * GROUPS_AT_ONCE
	_show_group(names[next if next < names.size() else 0])


func _show_group(group: String) -> void:
	_shown_group = group
	var names := SLIDERS.keys()
	for i in range(names.size()):
		_group_tabs[names[i]].visible = floori(i / float(GROUPS_AT_ONCE)) == floori(names.find(group) / float(GROUPS_AT_ONCE))
	for other in _tab_rows:
		_tab_rows[other].visible = other == group
		_group_tabs[other].is_chosen = other == group
	_next_tab.is_marked = _group_tabs.values().any(func(tab: TouchButton) -> bool: return tab.is_marked and not tab.visible)
	_show_page(group, _last_page[group])


# To the first page that comes after those whose tabs are shown now, or back to the very first.
func _show_next_pages(group: String) -> void:
	var names: Array = SLIDERS[group].keys()
	var next := names.filter(func(page_name: String) -> bool: return _part_of[page_name] == _part_of[_last_page[group]] + 1)
	_show_page(group, next[0] if not next.is_empty() else names[0])


func _mark_next_pages(group: String) -> void:
	if _next_pages.has(group):
		_next_pages[group].is_marked = SLIDERS[group].keys().any(func(page_name: String) -> bool: return _tabs[page_name].is_marked and not _tabs[page_name].visible)


func _show_page(group: String, page_name: String) -> void:
	_last_page[group] = page_name
	for other: String in SLIDERS[group]:
		_tabs[other].visible = _part_of[other] == _part_of[page_name]
	_mark_next_pages(group)
	for other in _pages:
		_pages[other].visible = other == page_name
		_tabs[other].is_chosen = other == page_name


# --- Values -----------------------------------------------------------------

# Where a value is: in a section of tuning.json, or for leaf-cutters in what takes its place, such as "leafcutters_start/harvest".
func _place_of(section: String, value_name: String, for_leaf_cutters: bool) -> String:
	var own := "%s/%s" % [Choice.LEAF_CUTTERS_START, section]
	return own if for_leaf_cutters and _values_in(file_tuning, own).has(value_name) else section


static func _values_in(tuning: Dictionary, place: String) -> Dictionary:
	var found := tuning
	for part in place.split("/"):
		var next: Variant = found.get(part)
		if not next is Dictionary:
			return {}
		found = next
	return found


# Puts one value in force, unless whatever uses it refuses it.
func _change(new_value: float, slider: TouchSlider) -> void:
	var values := _values_in(_tuning, slider.section)
	var old_value: float = values[slider.value_name]
	values[slider.value_name] = new_value
	if not apply.call(_tuning):
		values[slider.value_name] = old_value
		return
	slider.value = new_value
	_mark_changes()


# Shows where values differ from tuning.json, even while the panel is closed: a
# value left changed long ago should not be mistaken for the file's.
func _mark_changes() -> void:
	var changes := _changes()
	for tab_name in _tabs:
		_tabs[tab_name].is_marked = _sliders[tab_name].any(func(slider: TouchSlider) -> bool: return slider.is_changed())
	for group in _group_tabs:
		_group_tabs[group].is_marked = SLIDERS[group].keys().any(func(page_name: String) -> bool: return _tabs[page_name].is_marked)
	_next_tab.is_marked = _group_tabs.values().any(func(tab: TouchButton) -> bool: return tab.is_marked and not tab.visible)
	for group in _next_pages:
		_mark_next_pages(group)
	_corner_button.is_marked = not changes.is_empty()
	_copy_button.is_enabled = not changes.is_empty()
	_reset_button.is_enabled = not changes.is_empty()


# The values that differ from tuning.json, laid out as they are there.
func _changes() -> Dictionary:
	var changes := {}
	for tab_name in _sliders:
		for slider: TouchSlider in _sliders[tab_name]:
			if slider.is_changed():
				var there := changes
				for part in slider.section.split("/"):
					there = there.get_or_add(part, {})
				there[slider.value_name] = slider.value
	return changes


func _copy() -> void:
	DisplayServer.clipboard_set(JSON.stringify(_changes(), "  ", false))
	_end_notice()
	_copy_button.text = "Copied"
	_notice_timer.start(NOTICE_TIME)


# Takes a second tap, because there is no way back.
func _reset() -> void:
	if not _is_reset_waiting:
		_end_notice()
		_is_reset_waiting = true
		_reset_button.text = "Sure?"
		_notice_timer.start(NOTICE_TIME)
		return
	_end_notice()
	_tuning = file_tuning.duplicate(true)
	apply.call(_tuning)  # Never refused: the game started on these.
	for tab_name in _sliders:
		for slider: TouchSlider in _sliders[tab_name]:
			slider.value = slider.file_value
	_mark_changes()
	_remember()


func _end_notice() -> void:
	_notice_timer.stop()
	_copy_button.text = "Copy"
	_reset_button.text = "Reset"
	_is_reset_waiting = false


# --- Memory -----------------------------------------------------------------

# Writes down what the sliders are set to.
func _remember() -> void:
	var memory := _of_others.duplicate(true)
	for tab_name in _sliders:
		for slider: TouchSlider in _sliders[tab_name]:
			if slider.is_changed():
				memory.get_or_add(slider.section, {})[slider.value_name] = {
					"value": slider.value,
					"file_value": slider.file_value,
				}
	var file := FileAccess.open(MEMORY_PATH, FileAccess.WRITE)
	if file == null:
		push_error("TuningOverlay: cannot write %s: %s." % [MEMORY_PATH, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(memory, "  ", false))


# Puts the values remembered on this device back in force.
func _recall() -> void:
	var memory := _memory()
	_of_others = _for_other_game(memory)
	for tab_name in _sliders:
		for slider: TouchSlider in _sliders[tab_name]:
			var remembered = memory.get(slider.section, {}).get(slider.value_name)
			# The range may have changed too, in a newer version of this overlay.
			if remembered != null and remembered["value"] >= slider.lowest and remembered["value"] <= slider.highest:
				_change(remembered["value"], slider)
	_remember()


# What of this the sliders of this game do not stand for, but those of the other kind.
func _for_other_game(memory: Dictionary) -> Dictionary:
	var found := {}
	for group: String in SLIDERS:
		for page_name: String in SLIDERS[group]:
			for spec: Array in SLIDERS[group][page_name]:
				var there := _place_of(spec[0], spec[1], not is_for_leaf_cutters)
				if there != _place_of(spec[0], spec[1], is_for_leaf_cutters) and memory.get(there, {}).has(spec[1]):
					found.get_or_add(there, {})[spec[1]] = memory[there][spec[1]]
	return found


# What this device remembers, by section and key. One whose value in tuning.json has
# changed since is forgotten instead: the file is newer.
func _memory() -> Dictionary:
	if not FileAccess.file_exists(MEMORY_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MEMORY_PATH))
	# Not a dictionary if the app was stopped half way through writing it.
	var written: Dictionary = parsed if parsed is Dictionary else {}
	var memory := {}
	for section: String in written:
		for key: String in written[section]:
			var remembered = written[section][key]
			if remembered is Dictionary and remembered["file_value"] == _values_in(file_tuning, section).get(key):
				memory.get_or_add(section, {})[key] = remembered
	return memory
