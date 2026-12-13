extends RefCounted
## Скриншоты всех девяти городов: godot --path . -- --cities  → shots/c*.png

var main: Node


func run(m: Node) -> void:
	main = m
	Game.new_game("short")
	main._start_game()
	await main.get_tree().create_timer(0.8).timeout
	var pairs := [["samarkand", "sauran"], ["yasy", "otrar"], ["isfijab", "taraz"], ["balasagun", "talkhiz"], ["kayalyk", "yasy"]]
	var views := [[Vector2(140, 170), Vector2(300, 170)], [Vector2(256, 300), Vector2(256, 300)]]
	var k := 0
	for v in views.size():
		for i in pairs.size():
			for n in [0, 1]:
				var h = main.halves[n]
				h.cards.clear(); h._close()
				Game.p(n + 1)["city"] = pairs[i][n]
				Game.p(n + 1)["pos"] = views[v][n]
				h._built = ""
				h._sync_view()
				h.cards.clear(); h._close()
			if v == 1 and i == 0:
				Game._turnover("samarkand", 5000)
				main.halves[0]._built = ""
				main.halves[0]._sync_view()
			await main.get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			main.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/c%d.png" % k))
			print("SHOT c", k)
			k += 1
	main.get_tree().quit()
