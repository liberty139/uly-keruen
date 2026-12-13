extends RefCounted
## Скриншоты всех городов: godot --path . -- --cities

var main: Node


func run(m: Node) -> void:
	main = m
	Game.new_game("short")
	main._choose("new_short", 0)
	await main.get_tree().create_timer(0.8).timeout
	var pairs := [["isfijab", "talkhiz"], ["kayalyk", "taraz"]]
	var spotsets := [[Vector2(120, 170), Vector2(300, 170)], [Vector2(256, 300), Vector2(200, 160)]]
	for i in pairs.size():
		for n in [0, 1]:
			var h = main.halves[n]
			h.cards.clear(); h._close()
			Game.p(n + 1)["city"] = pairs[i][n]
			Game.p(n + 1)["pos"] = spotsets[i][n]
			h._built = ""
			h._sync_view()
		await main.get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/c%d.png" % i))
		print("SHOT c", i)
	main.get_tree().quit()
