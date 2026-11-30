extends SceneTree
## Photographs the 3D torch and bottle for the on-screen controls:
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/render_icons.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1200, 800)
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	we.environment.ambient_light_energy = 0.9
	we.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	view.add_child(we)
	var torch := Node3D.new()
	view.add_child(torch)
	TorchModel.build(torch)
	torch.rotation = Vector3(0, deg_to_rad(-68), 0)
	var holder := Node3D.new()
	view.add_child(holder)
	torch.reparent(holder)
	holder.rotation.z = deg_to_rad(28)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.15
	cam.position = Vector3(0, 0, 0.6)
	view.add_child(cam)
	for d in [[Vector3(-45, -35, 0), 2.6], [Vector3(-10, 60, 0), 1.4], [Vector3(35, 150, 0), 2.0]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = d[0]
		light.light_energy = d[1]
		view.add_child(light)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img = img.get_region(img.get_used_rect().grow(6))
	img.resize(360, img.get_height() * 360 / img.get_width(), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("res://assets/ui")
	img.save_png("res://assets/ui/flashlight.png")
	print("icon ", img.get_size())
	# the bottle, tilted a little as if held
	holder.queue_free()
	var bottle := Node3D.new()
	view.add_child(bottle)
	var upright := Node3D.new()
	upright.position.y = -0.137
	bottle.add_child(upright)
	Bottle.model(upright)
	bottle.rotation = Vector3(deg_to_rad(8), 0, deg_to_rad(-20))
	cam.size = 0.34
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	img = view.get_texture().get_image()
	img = img.get_region(img.get_used_rect().grow(6))
	img.resize(img.get_width() * 300 / img.get_height(), 300, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/ui/bottle.png")
	print("icon ", img.get_size())
	quit()
