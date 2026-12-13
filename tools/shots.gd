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
	main._choose("new_short", 0)
	for tt in [9.0, 18.0, 23.5, 31.5]:
		main.intro.t = tt
		await wait(0.3)
		await snap("02_intro_%02d" % int(tt))
	main.intro._finish()
	await wait(1.2)
	await snap("03_start_cards")
	var h1 = main.halves[0]
	var h2 = main.halves[1]
	for h in [h1, h2]:
		h.cards.clear(); h._close()
	await wait(0.6)
	await snap("04_cities")
	# игрок 1 подходит к ремесленнику, игрок 2 — к чайхане
	h1.world.player.position = h1.world.merch_pos["craft"] + Vector2(0, 12)
	h2.world.player.position = h2.world.TAVERN + Vector2(0, 20)
	await wait(0.8)
	await snap("05_prompts")
	h1.merchant = "craft"; h1._open("trade"); h1.qty = 3; h1._render()
	Game.next_rumor = 0.0
	Game.tick_clock(0.1)
	h2._interact({"kind": "tavern"})
	await wait(0.6)
	await snap("06_trade_tavern")
	h1._haggle_start(h1._trade_rows())
	h1.hag["pct"] = 90
	h1._render()
	h2.cards.clear(); h2._close()
	h2._open("diary")
	await wait(0.5)
	await snap("07_haggle_diary")
	h1._haggle_input(0, true, false)
	await wait(0.4)
	await snap("08_haggle_answer")
	h1._close(); h2._close()
	h1._open("map")
	await wait(0.5)
	await snap("08b_map_window")
	h1._close()
	h1._open("caravan")
	Game.p(2)["money"] = 900
	h2._open("swap")
	Game.offer_edit(2, 2, "money", 100)
	Game.offer_edit(2, 1, "silk", 1) if Game.p(1)["cargo"]["silk"] > 0 else Game.offer_edit(2, 1, "money", 50)
	h2._render(); h1._dirty = true
	await wait(0.5)
	await snap("09_caravan_swap")
	h1._close(); h2._close()
	Game.offer_cancel(2)
	Game.start_travel(1, "otrar")
	Game.start_travel(2, "isfijab")
	await wait(1.2)
	await snap("10_travel")
	Game.start_raid(2)
	await wait(2.6)
	await snap("11_raid_aim")
	await wait(1.4)
	await snap("12_raid_more")
	Game._fire_event(1)
	await wait(0.6)
	await snap("13_event")
	main.get_tree().quit()
