extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	var match_scene = preload("res://scenes/match/match.tscn").instantiate()
	match_scene.pace = 0.01
	root.add_child(match_scene)
	current_scene = match_scene
	while match_scene._locked:
		await process_frame
	var stage = match_scene._stage
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.godot/workshop-lighting.png"))
	await stage.focus_holder(3, 0.25)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.godot/workshop-lighting-opponent.png"))
	await stage.restore_camera(0.25)
	root.size = Vector2i(1280, 576)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.godot/workshop-lighting-wide.png"))
	quit()
