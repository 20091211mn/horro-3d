class_name Player
extends CharacterBody3D
## First person controller: walking, running, head bob, flashlight, hiding.

const WALK := 2.15
const RUN := 4.1
const EYE := 1.62
const CROUCH_EYE := 1.02
const SNEAK := 1.15
const REFILL := 4.5          # seconds to fill the lungs again

var game: Node
var cam: Camera3D
var torch: SpotLight3D
var spill: OmniLight3D
var torch_holder: Node3D
var has_torch := false
var torch_enabled := false
var battery := 1.0
var stamina := 1.0
var exhausted := false
var yaw := 0.0
var pitch := 0.0
var look_delta := Vector2.ZERO
var touch_move := Vector2.ZERO
var touch_run := false
var auto_move := Vector2.ZERO   # used by the automated tests
var hidden := false
var crouching := false       # low and slow: harder to spot, and furniture covers you
var breath := 1.0            # air left while holding the breath
var gasping := false         # ran out: must recover before holding it again
var touch_breath := false
var _held := false
var _eye := EYE
var locker: Node3D = null
var frozen := false
var downed := false        # co-op: waiting for a friend
var immune_time := 0.0
var noise := 0.0            # how loud you are right now, 0..1
var bottles := 0           # empty bottles in the pocket, ready to throw
const MAX_BOTTLES := 2
var _throw_wait := 0.0
var viewmodel: ViewModel
var sensitivity := 1.0
var shake := 0.0
var target: Interactable = null
var _bob := 0.0
var _outside := Transform3D()
var _step_side := 0
var _t := 0.0

func setup(game_ref: Node) -> void:
	game = game_ref
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.45        # stays on the stairs going down
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	add_child(cs)
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 72.0
	cam.near = 0.04
	cam.far = 60.0
	add_child(cam)
	cam.current = true
	viewmodel = ViewModel.new()
	cam.add_child(viewmodel)
	viewmodel.setup(self)
	torch_holder = Node3D.new()
	cam.add_child(torch_holder)
	torch = SpotLight3D.new()
	torch.position = Vector3(0.22, -0.2, -0.05)
	torch.light_color = Color(1.0, 0.94, 0.82)
	torch.light_energy = 8.0
	if not Gfx.is_compat():
		torch.light_projector = _projector()
	torch.spot_range = 19.0
	torch.spot_angle = 37.0
	torch.spot_angle_attenuation = 0.7
	torch.spot_attenuation = 0.9
	torch.shadow_enabled = true
	torch.shadow_bias = 0.02
	torch.shadow_blur = 1.0
	torch.light_volumetric_fog_energy = 1.1
	torch.visible = false
	torch.light_cull_mask = 0xFFFFF & ~ViewModel.LAYER
	torch_holder.add_child(torch)
	spill = OmniLight3D.new()
	spill.light_color = Color(1.0, 0.9, 0.75)
	spill.light_energy = 0.12
	spill.omni_range = 3.2
	spill.visible = false
	spill.light_cull_mask = 0xFFFFF & ~ViewModel.LAYER
	torch_holder.add_child(spill)

## Light projectors must be uncompressed with mipmaps, so build it at runtime.
func _projector() -> Texture2D:
	var img: Image = (load("res://assets/textures/flashlight.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func immune() -> bool:
	return immune_time > 0.0

func eye_position() -> Vector3:
	return cam.global_position

func flashlight_on() -> bool:
	return torch_enabled and battery > 0.0

func give_torch() -> void:
	has_torch = true
	torch_enabled = true

func toggle_torch() -> void:
	if has_torch:
		torch_enabled = not torch_enabled
		viewmodel.click()
		game.audio.play("click", -6.0)

func face(point: Vector3) -> void:
	var d := point - (global_position + Vector3(0, EYE, 0))
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())

func toggle_crouch() -> void:
	if hidden or downed or frozen:
		return
	crouching = not crouching
	game.audio.play("step2", -22.0, 0.7)

func holding_breath() -> bool:
	return _held

## Only while hidden. Running out of air ends in a gasp that can be heard.
func _update_breath(delta: float) -> void:
	var wants := hidden and not downed and (touch_breath or Input.is_physical_key_pressed(KEY_SPACE))
	if gasping and breath >= 0.6:
		gasping = false
	_held = wants and not gasping
	if _held:
		breath = maxf(breath - delta / float(game.rules.breath), 0.0)
		if breath <= 0.0:
			_held = false
			gasping = true
			game.audio.play("breath", -2.0, 1.7)
			game.gasped()
	else:
		breath = minf(breath + delta / REFILL, 1.0)

func can_throw() -> bool:
	return bottles > 0 and _throw_wait <= 0.0 and not (hidden or frozen or downed)

func throw_bottle() -> void:
	if not can_throw() or game.state != "play":
		return
	bottles -= 1
	viewmodel.throw_motion()
	_throw_wait = 0.8
	var aim := -cam.global_transform.basis.z
	var from := cam.global_position + cam.global_transform.basis * Vector3(-0.16, -0.06, 0.0)
	# never let it start on the far side of a wall
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, from + aim * 0.35, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		from = cam.global_position
	game.throw_bottle(from, aim * Bottle.SPEED + Vector3(0, 2.1, 0) + velocity * 0.5)

func enter_locker(node: Node3D) -> void:
	if hidden:
		return
	game.report_hid(node)
	hidden = true
	crouching = false
	locker = node
	_outside = global_transform
	global_position = node.global_position + node.global_transform.basis.z * 0.02
	var body: CollisionObject3D = node.get_meta("body")
	body.collision_layer = 0
	yaw = node.global_rotation.y + PI
	pitch = -0.04
	velocity = Vector3.ZERO
	torch_enabled = false
	game.audio.play("door", -9.0, 1.5)

func leave_locker() -> void:
	var node := locker
	hidden = false
	locker = null
	global_position = node.global_position + node.global_transform.basis.z * 0.72
	global_position.y = node.global_position.y
	(node.get_meta("body") as CollisionObject3D).collision_layer = 5
	game.audio.play("door", -9.0, 1.4)

func interact() -> void:
	if frozen or downed:
		return
	if hidden:
		leave_locker()
	elif target:
		viewmodel.reach(str(target.get_meta("kind", "")) if target is Node else "")
		target.use()

func _physics_process(delta: float) -> void:
	_t += delta
	immune_time = maxf(immune_time - delta, 0.0)
	_throw_wait = maxf(_throw_wait - delta, 0.0)
	if game.state != "play" or frozen:
		velocity = Vector3.ZERO
		return
	yaw -= look_delta.x * sensitivity
	pitch = clampf(pitch - look_delta.y * sensitivity, -1.45, 1.45)
	look_delta = Vector2.ZERO
	if hidden:
		var base: float = locker.global_rotation.y + PI
		yaw = base + clampf(wrapf(yaw - base, -PI, PI), -0.65, 0.65)
		pitch = clampf(pitch, -0.45, 0.35)
	rotation.y = yaw

	var move := touch_move + auto_move
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): move.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): move.x += 1.0
	move = move.limit_length(1.0)
	if hidden or downed:
		move = Vector2.ZERO
	var wants_run := (Input.is_physical_key_pressed(KEY_SHIFT) or touch_run) and move.y < -0.2
	if wants_run and crouching and not exhausted:
		crouching = false        # running means standing up
	_update_breath(delta)
	if exhausted and stamina > 0.35:
		exhausted = false
	var running := wants_run and not exhausted
	if running:
		stamina = maxf(stamina - delta / 6.5, 0.0)
		if stamina <= 0.0:
			exhausted = true
	else:
		stamina = minf(stamina + delta / 8.0, 1.0)
	var dir := (global_transform.basis * Vector3(move.x, 0, move.y))
	var want := dir * (RUN if running else (SNEAK if crouching else WALK))
	velocity.x = move_toward(velocity.x, want.x, delta * 16.0)
	velocity.z = move_toward(velocity.z, want.z, delta * 16.0)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	if not hidden:
		move_and_slide()
		global_position.y = maxf(global_position.y, 0.0)

	# head bob + footsteps
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var prev := sin(_bob)
	_bob += delta * hspeed * 3.1
	if hspeed > 0.5 and prev > -0.92 and sin(_bob) <= -0.92:
		_step_side += 1
		game.audio.play("step%d" % (_step_side % 4), -8.0 if running else (-27.0 if crouching else -16.0), randf_range(0.92, 1.08))
		if running:
			game.emit_noise(global_position, 11.0)
	var amp := clampf(hspeed / RUN, 0.0, 1.0)
	var loud := 1.0 if running and hspeed > 3.0 else (0.45 if hspeed > 0.5 and not crouching else (0.15 if hspeed > 0.3 else 0.0))
	noise = move_toward(noise, loud, delta * 2.5)
	var breathing := sin(_t * (5.0 if exhausted else 1.6)) * (0.012 if exhausted else 0.004)
	_eye = move_toward(_eye, CROUCH_EYE if crouching else EYE, delta * 3.2)
	cam.position = Vector3(cos(_bob * 0.5) * 0.035 * amp, (0.42 if downed else (1.69 if hidden else _eye)) + sin(_bob) * 0.05 * amp + (0.0 if _held else breathing), 0)
	if hidden:
		cam.position.z = -0.17   # eyes just behind the louvres
	shake = move_toward(shake, 0.0, delta * 1.4)
	cam.rotation = Vector3(pitch + randf_range(-1, 1) * 0.025 * shake, randf_range(-1, 1) * 0.025 * shake, cos(_bob * 0.5) * 0.006 * amp + (0.32 if downed else 0.0))
	cam.fov = lerpf(cam.fov, 78.0 if running and hspeed > 3.0 else 72.0, delta * 5.0)

	_update_torch(delta)
	viewmodel.update(delta, _bob, amp)
	_update_target()

func _update_torch(delta: float) -> void:
	# the beam lags a little behind the camera, like a hand-held light
	var q := Quaternion.from_euler(Vector3(sin(_t * 1.3) * 0.008 + sin(_bob) * 0.012, cos(_t * 0.9) * 0.008, 0))
	torch_holder.quaternion = torch_holder.quaternion.slerp(q, minf(delta * 8.0, 1.0))
	if torch_enabled:
		battery = maxf(battery - delta / float(game.rules.battery), 0.0)
	var on := flashlight_on()
	torch.visible = on
	spill.visible = on
	if on:
		var k := 1.0
		if battery < 0.18:
			k = (0.15 if randf() < 0.06 else 1.0) * (0.35 + battery * 3.6)
		var m: Monster = game.monster
		if m.visible and m.global_position.distance_to(global_position) < 4.0 and randf() < 0.05:
			k *= 0.25
		torch.light_energy = (5.4 if Gfx.is_compat() else 8.0) * k

func _update_target() -> void:
	target = null
	if hidden or downed:
		return
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * 2.3
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider is Interactable:
		target = hit.collider
		return
	# forgiving pick: small items lying on furniture
	var best := 0.965
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.9
	query.shape = sphere
	query.transform = Transform3D(Basis(), from)
	query.collision_mask = 4
	for r in get_world_3d().direct_space_state.intersect_shape(query, 24):
		var it := r.collider as Interactable
		if it == null or not it.has_meta("kind"):
			continue
		var d := (it.global_position - from)
		var dot := d.normalized().dot(-cam.global_transform.basis.z)
		if dot > best and d.length() < 1.9:
			best = dot
			target = it
	if target == null:
		target = _door_nearby()

## Nobody should have to hunt for the door itself: standing at a doorway (or by the open
## leaf) and facing roughly that way is enough to open or close it.
func _door_nearby() -> Interactable:
	if game.level == null:
		return null
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	if ahead.length() < 0.35:       # looking at the floor or the ceiling
		return null
	ahead = ahead.normalized()
	var found: Interactable = null
	var best := -10.0
	var space := get_world_3d().direct_space_state
	for door in game.level.doors:
		var points: Array = [door.center()]
		if door.is_open:
			points.append(door.leaf.global_position)
		for point in points:
			var flat: Vector3 = point - global_position
			flat.y = 0.0
			var dist := flat.length()
			if dist > 1.9:
				continue
			var facing := ahead.dot(flat / dist) if dist > 0.05 else 1.0
			if facing < (0.57 if dist > 0.8 else -0.25):
				continue
			var score := facing - dist * 0.25
			if score <= best:
				continue
			# not through a wall
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, Vector3(point.x, door.global_position.y + 1.3, point.z), 1, [door.leaf.get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.position.distance_to(q.to) > 0.3:
				continue
			best = score
			found = door.leaf
	return found
