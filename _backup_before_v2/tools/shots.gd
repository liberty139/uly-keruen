extends RefCounted
## Скриншоты для проверки: godot --path . -- --shot  → shots/*.png

var main: Node


func snap(name: String) -> void:
	await main.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = main.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT ", name)


func wait(s: float) -> void:
	await main.get_tree().create_timer(s).timeout


func run(m: Node) -> void:
	main = m
	await wait(1.0)
	await snap("01_menu")
	Game.new_game("short")
	main._choose("new_short", 0)
	await wait(1.2)
	await snap("02_start_cards")
	var h1 = main.halves[0]
	var h2 = main.halves[1]
	for h in [h1, h2]:
		h.cards.clear(); h._close()
	await wait(0.6)
	await snap("03_cities")
	# игрок 1 подходит к ремесленнику, игрок 2 — к кочевнику
	h1.world.player.position = h1.world.MERCH_POS["craft"] + Vector2(0, 12)
	h2.world.player.position = h2.world.MERCH_POS["nomad"] + Vector2(14, 14)
	await wait(0.8)
	await snap("04_prompts")
	h1.merchant = "craft"; h1._open("trade"); h1.qty = 3; h1._render()
	h2._open("map")
	await wait(0.6)
	await snap("05_trade_map")
	h1._trade_do(h1._trade_rows())
	h1._close(); h2._close()
	Game.start_travel(2, "isfijab")
	await wait(1.5)
	await snap("06_travel")
	Game._fire_event(2)
	await wait(0.6)
	await snap("07_event")
	h2.sel = 0
	Game.resolve_event(2, 0); h2._close()
	h1._open("bag")
	await wait(0.5)
	await snap("08_bag")
	h1._close()
	# рост базара
	Game._turnover("taraz", 5000)
	await wait(1.0)
	await snap("09_grown")
	main.screen = "settings"; main._render_menu()
	await wait(0.4)
	await snap("10_settings")
	main.screen = "game"; main._render_menu()
	Game.money = Game.goal + 100
	Game.buy_tandyr(1)
	await wait(3.0)
	await snap("11_final")
	main.get_tree().quit()
