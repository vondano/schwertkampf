class_name Lab
extends Node3D
## Zerstörungslabor: große Gegnergruppen und verschiedene Dinge, die in sie einschlagen.
## Gesteuert wird immer genau ein LabControl: Figur, Fahrzeug, Killstreak oder Editor.
## Als eigene Szene der Sandkasten für einen allein. Startet main.gd sie als Modus,
## ist link gesetzt: Dann gleicht koop alles mit den Mitspielern ab, mission regelt den Ablauf.
##
## Sparsam durch drei Regeln:
## - Gegner stehen in Gruppen, bewegt wird nur die Gruppe, den Rest macht die Grafikkarte.
## - Teile, Staub, Rauch und Weggeschleuderte fliegen nach dem Start auf der Grafikkarte weiter.
## - Echte Ragdolls gibt es nur in begrenzter Zahl. Je mehr los ist, desto mehr wird zu Staub.

enum Tool {BLAST, CATAPULT, GATLING, TREBUCHET}
const TOOLS := ["Explosion", "Katapult", "Explosive Gatling", "Trebuchet"]
## Farben für die eigenen Shader sind linear: gleiches Rot und Blut wie im Spiel
const SKIN := Color(0.62, 0.075, 0.05)
const BLOOD := Color(0.17, 0.004, 0.003)
const EARTH := Color(0.2, 0.15, 0.09, 0.0)
const WAVE_SPEED := 45.0        ## Druckwelle (m/s), verteilt die Arbeit auf mehrere Schritte
const VICTIMS_PER_STEP := 40
const RAGS := 36                ## höchstens so viele echte Ragdolls
const RAG_RANGE := 55.0
const BODIES := 500
const PIECES := 2600
const GATLING_RATE := 14.0
const TICKS := 60
const LAYOUTS := ["Nur Gegner", "Einzelne Mauer", "Haus", "Burgmauer", "Türme", "Alles zusammen", "Großes Gelände", "Festung", "Eigenes Level"]
const WIDE := 6                 ## Nummern in LAYOUTS
const FORT := 7
const OWN := 8
## Was wo steht, je Aufbau
const PLACES := [[],
	[[LabPlan.Kind.WALL, Vector3(0, 0, -11)]],
	[[LabPlan.Kind.HOUSE, Vector3(0, 0, -13)]],
	[[LabPlan.Kind.CASTLE, Vector3(0, 0, -17)]],
	[[LabPlan.Kind.TOWER, Vector3(-9, 0, -14)], [LabPlan.Kind.TOWER, Vector3(9, 0, -18)]],
	[[LabPlan.Kind.WALL, Vector3(14, 0, -9)], [LabPlan.Kind.HOUSE, Vector3(-13, 0, -13)],
		[LabPlan.Kind.CASTLE, Vector3(0, 0, -36)], [LabPlan.Kind.TOWER, Vector3(-18.2, 0, -36)], [LabPlan.Kind.TOWER, Vector3(18.2, 0, -36)]],
	[[LabPlan.Kind.HOUSE, Vector3(-14, 0, -18)], [LabPlan.Kind.WALL, Vector3(14, 0, -14)],
		[LabPlan.Kind.HOUSE, Vector3(-70, 0, -75)], [LabPlan.Kind.HOUSE, Vector3(-88, 0, -60)], [LabPlan.Kind.HOUSE, Vector3(-58, 0, -98)],
		[LabPlan.Kind.CASTLE, Vector3(60, 0, -130)], [LabPlan.Kind.TOWER, Vector3(41.8, 0, -130)], [LabPlan.Kind.TOWER, Vector3(78.2, 0, -130)],
		[LabPlan.Kind.CASTLE, Vector3(-190, 0, -330)], [LabPlan.Kind.TOWER, Vector3(180, 0, -300)], [LabPlan.Kind.HOUSE, Vector3(205, 0, -285)]],
	[[LabPlan.Kind.CASTLE, Vector3(0, 0, -16)], [LabPlan.Kind.TOWER, Vector3(-18.2, 0, -16)], [LabPlan.Kind.TOWER, Vector3(18.2, 0, -16)],
		[LabPlan.Kind.WALL, Vector3(-29.5, 0, -16)], [LabPlan.Kind.WALL, Vector3(29.5, 0, -16)]],
	[]]
const BLOCKS_PER_STEP := 90     ## so viele Steine zerplatzen höchstens pro Schritt
const LUMPS := 60
const GREY_DUST := Color(0.4, 0.37, 0.32)
const MORTAR := Color(0.5, 0.45, 0.37, 0.55)

class Group extends RefCounted:
	var id := 0                 ## auf allen PCs gleich
	var goal_at := Vector3.ZERO ## Mitspieler: wo sie beim Host steht
	var goes := false           ## Mitspieler: läuft sie beim Host gerade
	var node: MultiMeshInstance3D
	var at := Vector3.ZERO
	var radius := 1.0
	var pos := PackedVector3Array()
	var alive := PackedByteArray()
	var left := 0
	var walk := 0.0
	var speed := 1.5
	var stuck := false          ## steht vor einer Mauer
	var fixed := false          ## Besatzung eines Bauwerks, rückt nicht an

class Stone extends RefCounted:
	var node: Node3D
	var vel := Vector3.ZERO
	var radius := 0.6
	var landed := false
	var time := 0.0
	var spray := 0.0
	var id := 0
	var owner := 0              ## 0 = eigener, sonst der Mitspieler, der ihn geworfen hat

## Einstellungen: [Schlüssel, Beschriftung, Standard, [min, max, Schritt]], leere Liste = Schalter
const DEFS := [
	["count", "Gegner", 400, [50, 5000, 50]],
	["size", "Gegner pro Gruppe", 40, [10, 100, 5]],
	["radius", "Größe der Explosion (m)", 8.0, [3.0, 20.0, 0.5]],
	["power", "Wucht", 1.0, [0.4, 2.5, 0.1]],
	["stay", "Teile bleiben liegen (s)", 6.0, [1.0, 20.0, 0.5]],
	["march", "Gruppen rücken an", false, []],
	["defend", "Verteidigung (Wellen)", false, []],
	["wave", "Verteidigung beginnt bei Welle", 1, [1, 60, 1]],
	["invert", "Fliegen: Maus umkehren", false, []],
	["shadows", "Schatten", true, []]]

var opt := {"layout": WIDE}
var link: Node                  ## main.gd, leer im Sandkasten
var koop: LabKoop               ## nur mit link
var mission: LabMission         ## nur bei Belagerung und Helikopter-Mission
var valley := false             ## Gelände der Belagerung, sonst ist alles flach
var tune: LabTunePanel          ## Regler fürs Fliegen
var _next_group := 0
var _next_stone := 0
var who: LabControl             ## was gerade gesteuert wird, leer = freie Kamera
var player := LabPlayer.new()
var guns := LabGuns.new()
var crafts: Array[LabCraft] = []
var gunship := LabGunship.new()
var missile := LabMissile.new()
var editor := LabEditor.new()
var waves := LabWaves.new()
var kills := 0
var who_ready := false
var lifts: Array[Dictionary] = []   ## Aufwinde für den Drachenflieger
var _env := Environment.new()
var _sight := LabSight.new()
var _hum := AudioStreamPlayer.new()
var _say := Label.new()
var _say_until := 0.0
var _paints := {}
var _checks := {}
var tool := Tool.BLAST
var now := 0.0
var groups: Array[Group] = []
var baus: Array[LabBau] = []
var lumps: Array[LabLump] = []
var _breaks: Array[Dictionary] = []  ## Druckwellen, die durch Mauerwerk laufen
var _drops: Array[Dictionary] = []   ## Gegner, denen gleich der Boden wegbricht
var _bricks: LabCloud
var _cube := BoxMesh.new()
var _masonry := ShaderMaterial.new()
var _layout_box := OptionButton.new()
var alive := 0
var thrift := 0.0               ## 0 = volle Pracht, 1 = so sparsam wie möglich
var worst := 0.0                ## längster Schritt seit dem Neustart (ms)
var step_ms := 0.0
var slow := false
var firing := false
var camera := Camera3D.new()
var _yaw := 0.0
var _pitch := -0.28
var _bodies: LabCloud
var _pieces: LabCloud
var _dust: LabCloud
var _puffs: LabCloud
var _rags: Array[LabRag] = []
var _rag_node: MultiMeshInstance3D
var _rag_mesh := MultiMesh.new()
var _lying := {}                ## Platz in _bodies -> Startwerte des Flugs
var _rags_moved := false        ## Reihenfolge geändert, alle neu zeichnen
var _waves: Array[Dictionary] = []
var _falls: Array[Dictionary] = []  ## Umgeworfene, die gleich den Nächsten mitnehmen
var _shots: Array[Dictionary] = []
var _stones: Array[Stone] = []
var _stains := MultiMesh.new()
var _next_stain := 0
var _lights: Array[OmniLight3D] = []
var _next_light := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _sounds := {}
var _reload := 0.0
var _shake := 0.0
var _sun := DirectionalLight3D.new()
var _figure: ArrayMesh
var _info := Label.new()
var _panel := PanelContainer.new()
var _labels := {}
var _controls := {}
var _slow_frames := 0.0


func _ready() -> void:
	for d: Array in DEFS:
		opt[d[0]] = d[2]
	Engine.physics_ticks_per_second = TICKS
	_figure = LabMeshes.figure()
	_build_world()
	_build_sounds()
	if link:
		koop = LabKoop.new(self, link.net)
		opt.layout = FORT
		if link.mode == "verteidigung":
			opt.defend = true
		else:
			mission = LabMission.new(self, link.mode)
			valley = link.mode == "belagerung"
	RenderingServer.global_shader_parameter_set("valley", 1.0 if valley else 0.0)
	_build_hud()
	guns.lab = self
	waves.lab = self
	for c: LabControl in [player, gunship, missile, editor]:
		add_child(c)
		c.setup(self)
	for kind: String in LabCraft.SPECS:
		var craft := LabCraft.new()
		craft.kind = kind
		add_child(craft)
		craft.setup(self)
		crafts.append(craft)
	who_ready = true
	if link == null:
		who = player
		restart()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("thermal", 0.0)
	RenderingServer.global_shader_parameter_set("valley", 0.0)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")


# --- Aufbau ------------------------------------------------------------------

func _build_world() -> void:
	var env := _env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.79, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.9)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = env.background_color
	env.fog_density = 0.0011
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	_sun.rotation_degrees = Vector3(-46, 24, 0)
	_sun.light_color = Color(1, 0.95, 0.86)
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 60.0
	_sun.shadow_enabled = true
	add_child(_sun)
	LabWorld.build(self)
	camera.near = 0.1
	camera.far = 5000.0
	camera.fov = 65.0
	add_child(camera)
	camera.make_current()

	_bodies = _cloud(_figure, "flug", BODIES, true)
	_pieces = _cloud(LabMeshes.limb_unit(), "teile", PIECES, true)
	_dust = _cloud(LabMeshes.flakes(80), "staub", 400, false)
	_puffs = _cloud(LabMeshes.quad(), "wolke", 1600, false)
	for cloud: LabCloud in [_dust, _puffs]:
		cloud.custom_aabb = AABB(Vector3(-3000, -50, -3000), Vector3(6000, 1500, 6000))
	_bricks = _cloud(_cube, "ziegel", 1500, true)
	_masonry.shader = load("res://lab/stein.gdshader")

	var paint := ShaderMaterial.new()
	paint.shader = load("res://lab/einfach.gdshader")
	paint.set_shader_parameter("heat", 0.85)
	_rag_node = _plain(_rag_mesh, LabMeshes.limb_unit(), RAGS * LabMeshes.LIMBS.size(), paint, true)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 2.0
	var blotch := ShaderMaterial.new()
	blotch.shader = load("res://lab/fleck.gdshader")
	_plain(_stains, flat, 500, blotch, false).custom_aabb = _puffs.custom_aabb
	for i in 3:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.25)
		light.visible = false
		add_child(light)
		_lights.append(light)


func _cloud(mesh: Mesh, shader: String, capacity: int, shadows: bool) -> LabCloud:
	var cloud := LabCloud.new(mesh, load("res://lab/%s.gdshader" % shader), capacity, shadows)
	add_child(cloud)
	return cloud


func _plain(mm: MultiMesh, mesh: Mesh, capacity: int, mat: Material, shadows: bool) -> MultiMeshInstance3D:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.custom_aabb = _bodies.custom_aabb
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _clear() -> void:
	for g in groups:
		g.node.queue_free()
	groups.clear()
	for s in _stones:
		s.node.queue_free()
	_stones.clear()
	for cloud: LabCloud in [_bodies, _pieces, _dust, _puffs, _bricks]:
		cloud.clear()
	for b in baus:
		b.node.queue_free()
	for l in lumps:
		l.node.queue_free()
	for list: Array in [_rags, _waves, _falls, _shots, baus, lumps, _breaks, _drops]:
		list.clear()
	_lying.clear()
	_stains.visible_instance_count = 0
	_next_stain = 0
	worst = 0.0
	thrift = 0.0
	kills = 0
	lifts.clear()
	guns.clear()
	alive = 0


func _to_start() -> void:
	for c in crafts:
		c.park()
	player.place(Vector3(0, 0, 13), 0.0)


func raise(what: Variant, at: Vector3) -> LabBau:
	var bau := LabBau.new(what if what is LabPlan else LabPlan.of(what), at, _cube, _masonry)
	add_child(bau.node)
	baus.append(bau)
	return bau


## Alles neu aufstellen. Im Koop macht das nur der Host, die anderen bekommen es geschickt.
func restart() -> void:
	if koop and not koop.host():
		return
	_clear()
	if mission:
		mission.build()
		waves.reset()
		_show_shadows()
		koop.publish()
		mission.settle()
		return
	_to_start()
	alive = 0 if opt.defend else int(opt.count)
	var level: Array = editor.places() if opt.layout == OWN else PLACES[opt.layout]
	if opt.layout == OWN:
		alive = 0
	var size := int(opt["size"])
	var left := alive
	for place: Array in level:
		var bau := raise(place[0], place[1])
		var count := mini(bau.plan.spots.size(), left / 2)
		if count > 0:
			var crew := _group(bau.at, bau.plan.spots.slice(0, count))
			crew.fixed = true
			left -= count
			for i in count:
				var under := bau.solid(bau.at + crew.pos[i] + Vector3.DOWN * 0.08)
				if under >= 0:
					if not bau.standing.has(under):
						bau.standing[under] = []
					bau.standing[under].append([crew, i])
	var count := ceili(float(left) / size)
	var side := ceili(sqrt(size * 1.4))
	var deep := ceili(float(size) / side)
	var columns := ceili(sqrt(count * 1.3))
	if baus:
		columns = maxi(columns, 4)
	var cell := Vector2(side * 0.95 + 3.0, deep * 0.95 + 3.0)
	var slot := 0
	while left > 0:
		var row := slot / columns
		var in_row := columns if baus else mini(count - row * columns, columns)
		var at := Vector3((slot % columns - (in_row - 1) * 0.5) * cell.x, 0, -4.0 - row * cell.y)
		slot += 1
		if opt.layout == WIDE and slot % 4 != 0 and slot < 400:
			# Übers Land verteilt, immer in der Nähe eines Bauwerks
			at = baus[slot % baus.size()].at + Vector3(randf_range(-32, 32), 0, randf_range(-24, 30))
			if groups.any(func(g: Group) -> bool: return not g.fixed and absf(g.at.x - at.x) < cell.x and absf(g.at.z - at.z) < cell.y):
				continue
		if _taken(at, cell - Vector2.ONE * 1.6) or (player.position - at).length() < cell.x:
			continue
		var spots := PackedVector3Array()
		for i in mini(size, left):
			spots.append(Vector3((i % side - (side - 1) * 0.5) * 0.95 + randf_range(-0.25, 0.25), 0,
					(i / side - (deep - 1) * 0.5) * 0.95 + randf_range(-0.25, 0.25)))
		left -= spots.size()
		_group(at, spots)
	if opt.layout == OWN and not opt.defend:
		for at: Vector3 in editor.camps():
			_group(at, block_of(size))
			alive += size
	waves.reset()
	_show_shadows()
	if koop:
		koop.publish()
		take(player)
		return
	camera.position = Vector3(0, 6.5, 13.0) if baus else Vector3(0, 4.5, 9.0)
	_yaw = 0.0
	_pitch = -0.22 if baus else -0.28
	if who and who != editor:
		take(player)


## Plätze einer Gruppe im Viereck
func block_of(size: int) -> PackedVector3Array:
	var side := ceili(sqrt(size * 1.4))
	var spots := PackedVector3Array()
	for i in size:
		spots.append(Vector3((i % side - (side - 1) * 0.5) * 0.95 + randf_range(-0.25, 0.25), 0,
				(i / side - (size / side - 1) * 0.5) * 0.95 + randf_range(-0.25, 0.25)))
	return spots


## Steht hier schon ein Bauwerk?
func _taken(at: Vector3, size: Vector2) -> bool:
	for b in baus:
		var box := b.plan.box
		var mid := b.at + box.get_center()
		if absf(at.x - mid.x) < (size.x + box.size.x) * 0.5 and absf(at.z - mid.z) < (size.y + box.size.z) * 0.5:
			return true
	return false


func _group(at: Vector3, spots: PackedVector3Array) -> Group:
	var g := Group.new()
	g.id = _next_group
	_next_group = (_next_group + 1) % 65536
	g.at = at
	g.goal_at = at
	g.pos = spots
	g.left = spots.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _figure
	mm.instance_count = g.left
	for i in g.left:
		g.alive.append(1)
		g.radius = maxf(g.radius, Vector2(spots[i].x, spots[i].z).length() + 0.4)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI + randf_range(-0.3, 0.3)), spots[i]))
		mm.set_instance_color(i, SKIN * randf_range(0.8, 1.15))
		mm.set_instance_custom_data(i, Color(randf(), 0, 0, 0))
	g.node = MultiMeshInstance3D.new()
	g.node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://lab/menge.gdshader")
	g.node.material_override = mat
	g.node.position = g.at
	add_child(g.node)
	groups.append(g)
	return g


# --- Gelände -----------------------------------------------------------------

func ground(at: Vector3) -> float:
	return LabLand.height(at.x, at.z) if valley else 0.0


func on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, ground(at), at.z)


## Dicht über dem Boden?
func low(at: Vector3) -> bool:
	return at.y - ground(at) < 1.0


func slope(at: Vector3) -> Vector3:
	if not valley:
		return Vector3.UP
	return Vector3(ground(at - Vector3.RIGHT) - ground(at + Vector3.RIGHT), 2.0, ground(at - Vector3.BACK) - ground(at + Vector3.BACK)).normalized()


## Wie weit ein Strahl kommt, bevor er den Boden trifft, sonst far
func ground_ray(from: Vector3, way: Vector3, far: float) -> float:
	if not valley:
		return maxf(-from.y / way.y, 0.0) if way.y < -0.0001 and -from.y / way.y < far else far
	var t := 0.0
	while t < far:
		var next := minf(t + 2.0, far)
		var at := from + way * next
		if at.y <= ground(at):
			for i in 9:
				var mid := (t + next) * 0.5
				if (from + way * mid).y <= ground(from + way * mid):
					next = mid
				else:
					t = mid
			return minf(next, far - 0.0001)
		if way.y >= 0.0 and at.y > LabLand.TOP:
			return far
		t = next
	return far


# --- Ablauf ------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if _panel.visible and koop == null or koop and not koop.ready:
		return
	var start := Time.get_ticks_usec()
	now += dt
	_march(dt)
	if firing and tool == Tool.GATLING:
		_reload -= dt
		if _reload <= 0.0:
			_reload = maxf(_reload + 1.0 / GATLING_RATE, 0.0)
			_shoot()
	_tick_shots()
	guns.tick(dt)
	waves.tick(dt)
	if mission:
		mission.tick(dt)
	_tick_stones(dt)
	_tick_breaks(dt)
	_tick_support()
	_tick_lumps(dt)
	_tick_drops()
	_tick_waves(dt)
	_tick_falls()
	_tick_rags(dt)
	if koop:
		koop.tick(dt)
	step_ms = (Time.get_ticks_usec() - start) / 1000.0
	worst = maxf(worst, step_ms)
	_budget(dt)


## Wie sparsam gerade gearbeitet wird: nach Menge, Rechenzeit und Bildrate
func _budget(dt: float) -> void:
	var crowd := clampf((alive - 500.0) / 2500.0, 0.0, 0.5)
	var work := clampf((step_ms - 3.0) / 6.0, 0.0, 1.0)
	var fps := Engine.get_frames_per_second()
	_slow_frames = clampf(_slow_frames + (0.8 if fps > 5 and fps < 45 else -0.4) * dt, 0.0, 1.0)
	var goal := maxf(crowd, maxf(work, _slow_frames))
	thrift = move_toward(thrift, goal, dt * (6.0 if goal > thrift else 0.4))


func _march(dt: float) -> void:
	for g in groups:
		if g.left == 0:
			continue
		# Weit weg sieht man die Schatten der Menge nicht mehr.
		g.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opt.shadows and g.at.distance_to(camera.position) < 60.0 + g.radius \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var goal := waves.goal if opt.defend else (player.position if who else camera.position)
		var way := (goal - g.at) * Vector3(1, 0, 1)
		var stop := g.radius * 0.4 if opt.defend else g.radius + 7.0
		var go: bool = (opt.march or opt.defend) and not g.fixed and way.length() > stop
		g.stuck = go and _blocked(g, way.normalized())
		go = go and not g.stuck
		if koop and not koop.host():
			# Der Host sagt, wo sie sind. Dazwischen laufen sie hier gleichmäßig weiter.
			go = g.goes
			if go:
				g.goal_at += way.normalized() * g.speed * dt
				g.walk += dt * g.speed / 1.5
			g.at = g.at.lerp(g.goal_at, 1.0 - exp(-6.0 * dt))
			g.node.position = g.at
		elif go:
			g.at += way.normalized() * g.speed * dt
			g.walk += dt * g.speed / 1.5
			g.node.position = g.at
		var mat: ShaderMaterial = g.node.material_override
		mat.set_shader_parameter("now", now)
		mat.set_shader_parameter("walk", g.walk)
		mat.set_shader_parameter("moving", 1.0 if go else 0.0)


## Vor einer Mauer bleiben sie stehen, bis das Loch groß genug ist.
func _blocked(g: Group, way: Vector3) -> bool:
	var side := Vector3(-way.z, 0, way.x)
	for b in baus:
		for x: float in [-0.35, 0.0, 0.35]:
			if b.query(g.at + way * g.radius * 0.75 + side * g.radius * x + Vector3.UP * 0.9, 0.5):
				return true
	return false


## Alle Stehenden in einem Umkreis: [[Abstand, Gruppe, Nummer], ...]
func near(at: Vector3, radius: float) -> Array:
	var out := []
	for g in groups:
		if g.left == 0:
			continue
		var x := at.x - g.at.x
		var z := at.z - g.at.z
		var reach := radius + g.radius
		if x * x + z * z > reach * reach:
			continue
		for i in g.pos.size():
			if g.alive[i]:
				var q := g.pos[i]
				var d := (q.x - x) * (q.x - x) + (q.z - z) * (q.z - z)
				# Höhe zählt erst, wenn es über oder unter der Figur ist
				var high := maxf(absf(g.at.y + q.y + 0.9 - at.y) - 1.1, 0.0)
				d += high * high
				if d < radius * radius:
					out.append([sqrt(d), g, i])
	return out


## Nimmt einen aus der Gruppe und liefert, wo er stand.
func _take(g: Group, i: int) -> Vector3:
	g.alive[i] = 0
	g.left -= 1
	alive -= 1
	kills += 1
	g.node.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN * 50.0))
	if g.left == 0:
		g.node.hide()
	if koop:
		koop.taken(g, i)
	return g.at + g.pos[i]


# --- Was mit den Getroffenen passiert ----------------------------------------

func _tint() -> Color:
	return Color(SKIN * randf_range(0.8, 1.15), 1.0)


## Zerfällt zu Staub und ist weg
func to_dust(at: Vector3, push: Vector3) -> void:
	if koop:
		koop.fate(0, push)
	var life := randf_range(1.6, 2.8)
	_dust.add(push, Vector3(now, life, randf() * TAU), Vector3.ZERO, at, _tint(), now + life)
	if randf() < 1.0 - thrift * 0.7:
		puff(at + Vector3.UP * randf_range(0.6, 1.3), push * 0.5, 1.3, randf_range(0.8, 1.3), Color(0.33, 0.13, 0.11, 0.55), 0.2)


## Fliegt in Einzelteilen auseinander
func to_pieces(at: Vector3, push: Vector3) -> void:
	if koop:
		koop.fate(1, push)
	var count := int(lerpf(LabMeshes.LIMBS.size() - 3, 4, thrift))
	var turn := Basis(Vector3.UP, randf() * TAU)
	var tint := _tint()
	var life: float = opt.stay * lerpf(1.0, 0.35, thrift)
	for k in count:
		var l: Array = LabMeshes.LIMBS[k]
		var a := LabMeshes.REST[l[0]]
		var b := LabMeshes.REST[l[1]]
		var size := maxf(a.distance_to(b), 0.02)
		var dir := (turn * (b - a)).normalized() if k != LabMeshes.HEAD else Vector3.UP
		var v := push * randf_range(0.6, 1.25) + Vector3(randf_range(-1, 1), randf_range(-0.3, 1.2), randf_range(-1, 1)) * (1.5 + push.length() * 0.22)
		var stay := life * randf_range(0.7, 1.2)
		_pieces.add(v, Vector3(now, size, l[2]), dir * stay, at + turn * ((a + b) * 0.5),
				Color(tint, 0.35 if k == LabMeshes.HEAD else 1.0), now + stay)
	puff(at + Vector3.UP, push * 0.35, 0.8, 0.8, Color(0.28, 0.02, 0.02, 0.6), 0.0)
	for k in int(lerpf(5, 1, thrift)):
		var v := push * randf_range(0.4, 1.3) + Vector3(randf_range(-2, 2), randf_range(0, 4), randf_range(-2, 2))
		_pieces.add(v, Vector3(now, 0.03, 0.025), Vector3.UP * 1.6, at + Vector3.UP, BLOOD, now + 1.6)
	if low(at):
		stain(at + push * randf_range(0.0, 0.25), randf_range(0.2, 0.5), BLOOD)


## Fliegt im Ganzen weg, nah an der Kamera als echter Ragdoll
func to_body(at: Vector3, push: Vector3) -> void:
	if koop:
		koop.fate(2, push)
	var limit := int(lerpf(RAGS, 8, thrift))
	if at.distance_to(camera.position) < RAG_RANGE and _rags.size() < limit:
		var rag := LabRag.new(at, randf() * TAU, push, clampf(push.length() * 0.5, 0.5, 5.0) * (1 if randf() < 0.6 else -1), get_physics_process_delta_time(), _tint())
		rag.life = opt.stay * randf_range(0.8, 1.2)
		_rags.append(rag)
	else:
		var spins := 0.0
		if push.y > 5.0:
			spins = 1.0 if push.y < 9.0 else float(randi_range(1, 2))
		var way := (push * Vector3(1, 0, 1)).normalized()
		var tip := fposmod(atan2(-way.x, way.z), TAU) / TAU
		var end := (PI / 2 + TAU * spins) * (-1.0 if randf() < 0.35 else 1.0)
		_launch(at, push, randf(), randi_range(0, 255) + minf(tip, 0.999), 0.0, end, _tint())
	if push.length() > 3.5 and not foreign():
		_falls.append({"time": now + 0.13, "at": at + (push * Vector3(1, 0, 1)).normalized() * 0.9, "push": push * 0.55})


## Umgeworfene nehmen den Nächsten mit, jedes Mal schwächer.
func _tick_falls() -> void:
	var done := 0
	while _falls and _falls[0].time <= now and done < 10:
		done += 1
		var f: Dictionary = _falls.pop_front()
		if randf() < thrift * 0.6:
			continue
		for hit: Array in near(f.at, 0.75).slice(0, 2):
			to_body(_take(hit[1], hit[2]), f.push * randf_range(0.8, 1.1) * Vector3(1, 0.5, 1) + Vector3.UP * 0.8)


func _tick_rags(dt: float) -> void:
	var parts := LabMeshes.LIMBS.size()
	var i := 0
	var changed := _rags_moved
	_rags_moved = false
	var limit := int(lerpf(RAGS, 8, thrift))
	while i < _rags.size():
		var rag := _rags[i]
		# Die ältesten zuerst: zu Staub, wenn die Zeit um ist oder der Platz gebraucht wird
		if rag.age > rag.life or (i == 0 and _rags.size() > limit):
			to_dust(on_ground(rag.pts[0]) - Vector3.UP * 0.7, Vector3.UP * 0.5)
			_rags.remove_at(i)
			changed = true
			continue
		rag.floor_y = ground(rag.pts[0])
		if rag.tick(dt) or changed:
			_draw_rag(rag, i * parts)
		i += 1
	_rag_mesh.visible_instance_count = _rags.size() * parts


func _draw_rag(rag: LabRag, first: int) -> void:
	for k in LabMeshes.LIMBS.size():
		var l: Array = LabMeshes.LIMBS[k]
		var a := rag.pts[l[0]]
		var b := rag.pts[l[1]]
		var r: float = l[2]
		var t := Transform3D(Basis.from_scale(Vector3(r, r * 1.6, r)), a)
		if k != LabMeshes.HEAD:
			t = Transform3D(Parts.along(a, b) * Basis.from_scale(Vector3(r, a.distance_to(b) + r, r)), (a + b) * 0.5)
		_rag_mesh.set_instance_transform(first + k, t)
		_rag_mesh.set_instance_color(first + k, rag.color)


# --- Explosionen -------------------------------------------------------------

## Wird gerade nur nachgespielt, was ein Mitspieler getan hat? Dann richtet es hier nichts an:
## Wen und was es trifft, rechnet sein PC und schickt es.
func foreign() -> bool:
	return koop != null and koop.replay


func explode(at: Vector3, radius: float, power: float) -> void:
	at.y = maxf(at.y, 0.0)
	if not foreign():
		var hits := near(at, radius * 1.25)
		hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_waves.append({"at": at, "radius": radius, "power": power, "way": 0.0, "hits": hits, "next": 0})
		_crack(at, radius, power)
		player.blown(at, radius, power)
		if koop:
			koop.note(["E", at, radius, power])
		if mission:
			mission.struck(at, radius * 0.7)
	_stir(at, radius, power)
	if radius >= 5.0:
		lifts.append({"at": at, "until": now + 14.0})
	_show_blast(at, radius)


## Schickt eine ganze Figur auf ihre Bahn und merkt sich die Startwerte,
## damit eine spätere Explosion sie mitten im Flug umlenken kann.
func _launch(at: Vector3, push: Vector3, chance: float, facing: float, from: float, to: float, tint: Color) -> void:
	var life: float = opt.stay * lerpf(1.0, 0.45, thrift) * randf_range(0.8, 1.2) + 1.5
	var i := _bodies.add(push, Vector3(now, life, chance), Vector3(facing, to, from), at, tint, now + life)
	# Gleiche Rechnung wie im Shader: Boden dort, wo es ungefähr landet
	var deep := ground(at)
	if valley:
		deep = ground(at + push * _fall_time(at.y, push.y, deep))
	var land := _fall_time(at.y, push.y, deep)
	_lying[i] = {"at": at, "push": push, "start": now, "land": land, "end": now + life,
		"chance": chance, "facing": facing, "from": from, "to": to, "tint": tint, "deep": deep}


func _fall_time(high: float, up: float, deep: float) -> float:
	return (up + sqrt(maxf(up * up + 2.0 * 9.8 * maxf(0.77 + high - deep, 0.0), 0.0))) / 9.8


## Wo eine fliegende oder liegende Figur gerade ist. Gleiche Rechnung wie fly() im Shader.
func _where(b: Dictionary) -> Vector3:
	var t: float = now - b.start
	var land: float = b.land
	var push: Vector3 = b.push
	var q := maxf(t - land, 0.0)
	var way := minf(t, land) + 0.55 * (1.0 - exp(-q * 2.6)) / 2.6
	var y: float = maxf(b.at.y + push.y * t - 4.9 * t * t, b.deep - 0.77) if t < land else b.deep - 0.77
	return Vector3(b.at.x + push.x * way, y, b.at.z + push.z * way)


## Auch wer schon fliegt oder liegt, bekommt die nächste Explosion ab.
func _stir(at: Vector3, radius: float, power: float) -> void:
	var reach := radius * 1.15 + 0.5
	var moved := 0
	for i: int in _lying.keys():
		var b: Dictionary = _lying[i]
		if now > b.end:
			_lying.erase(i)
			continue
		if moved >= 60:
			continue
		var spot := _where(b)
		var away := spot + Vector3.UP * 0.9 - at
		if away.length_squared() > reach * reach:
			continue
		moved += 1
		var share := away.length() / reach
		var t: float = now - b.start
		var flying: bool = t < b.land
		_lying.erase(i)
		_bodies.remove(i)
		spot.y = maxf(spot.y, ground(spot)) if not flying else spot.y
		if share < 0.55:
			_scatter(spot, away, share, power)
			continue
		_deflect_body(b, spot, _air_push(away, share, power))
	var k := 0
	while k < _rags.size():
		var rag := _rags[k]
		var away := rag.pts[0] - at
		var share := away.length() / reach
		if share < 0.45:
			_rags.remove_at(k)
			_rags_moved = true
			_scatter((rag.pts[0] - Vector3.UP * 0.9).max(Vector3(-INF, 0, -INF)), away, share, power)
			continue
		if share < 1.0:
			rag.push(_air_push(away, share, power), get_physics_process_delta_time())
			rag.age = minf(rag.age, rag.life * 0.5)
		k += 1


## Weiterfliegen aus der jetzigen Lage und mit dem jetzigen Schwung
func _deflect_body(b: Dictionary, spot: Vector3, push: Vector3) -> void:
	var t: float = now - b.start
	var speed: Vector3 = b.push + Vector3.DOWN * 9.8 * t if t < b.land else Vector3.ZERO
	var turned := lerpf(b.from, b.to, minf(t / maxf(b.land, 0.15), 1.0))
	var side := -1.0 if b.to < 0.0 else 1.0
	var end := side * (PI / 2 + PI * ceilf((absf(turned) + 0.6 - PI / 2) / PI))
	if turned == 0.0:
		turned = 0.001
	_launch(spot, speed + push, b.chance, b.facing, turned, end, b.tint)


## Wer in der Luft ist, wird wirklich vom Knall weggedrückt, auch nach oben.
func _air_push(away: Vector3, share: float, power: float) -> Vector3:
	var push := _blast_push(away, share, power)
	return push.lerp(away.normalized() * push.length() * 1.2, clampf(away.y / 3.0, 0.0, 0.8))


func _blast_push(away: Vector3, share: float, power: float) -> Vector3:
	var flat := away * Vector3(1, 0, 1)
	var dir := flat.normalized() if flat.length() > 0.05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	var force := lerpf(12.0, 3.0, clampf(share, 0.0, 1.0)) * power * randf_range(0.8, 1.2)
	return dir * force * 0.8 + Vector3.UP * force * lerpf(0.95, 0.6, share)


## Innen Staub, in der Mitte Einzelteile, außen fliegen sie im Ganzen.
func _scatter(at: Vector3, away: Vector3, share: float, power: float) -> void:
	var push := _blast_push(away, share, power)
	share += randf_range(-0.08, 0.08)
	if share < lerpf(0.3, 0.6, thrift):
		to_dust(at, push)
	elif share < 0.68:
		to_pieces(at, push)
	else:
		to_body(at, push)


func _tick_waves(dt: float) -> void:
	var budget := VICTIMS_PER_STEP
	for w in _waves:
		w.way += WAVE_SPEED * dt
		while w.next < w.hits.size() and w.hits[w.next][0] <= w.way and budget > 0:
			var hit: Array = w.hits[w.next]
			w.next += 1
			var g: Group = hit[1]
			if not g.alive[hit[2]]:
				continue
			budget -= 1
			var at := _take(g, hit[2])
			_scatter(at, at - w.at, hit[0] / w.radius, w.power)
	_waves = _waves.filter(func(w: Dictionary) -> bool: return w.next < w.hits.size())


func _show_blast(at: Vector3, radius: float) -> void:
	var big := clampf(radius / 8.0, 0.15, 2.5)
	var small := radius < 3.0
	var fewer := lerpf(1.0, 0.45, thrift)
	for i in int((4 if small else 14) * fewer) + 1:
		var out := Vector3(randfn(0, 1), absf(randfn(0, 0.8)), randfn(0, 1)) * radius * 0.42
		_puff(1, at + out * 0.25 + Vector3.UP * radius * 0.12, out * 2.4, randf_range(0.45, 0.9) * (0.6 if small else 1.0), radius * randf_range(0.2, 0.36), Color.WHITE, 0.8)
	for i in int((2 if small else 12) * fewer) + 1:
		var out := Vector3(randfn(0, 1), absf(randfn(0, 0.5)), randfn(0, 1)) * radius * 0.4
		var grey := randf_range(0.2, 0.42)
		puff(at + out * 0.4 + Vector3.UP * 0.4, out * 1.3, radius * randf_range(0.25, 0.42), randf_range(1.2, 2.8) * (0.5 if small else 1.0), Color(grey, grey * 0.93, grey * 0.85, 0.6), 0.9)
	for i in int((4 if small else 26) * fewer):
		var v := Vector3(randfn(0, 1), absf(randfn(0.6, 0.8)), randfn(0, 1)) * (4.0 + radius * 1.1)
		_puffs.add(v, Vector3(now, randf_range(0.3, 0.8), 0.035), Vector3(2, randf(), 9.8), at + Vector3.UP * 0.3, Color(1.0, 0.75, 0.35), now + 0.8)
	for i in int((3 if small else 22) * fewer) if low(at) else 0:
		var v := Vector3(randfn(0, 1), absf(randfn(1.2, 0.8)), randfn(0, 1)) * (2.0 + radius * 0.55)
		var r := randf_range(0.03, 0.11)
		_pieces.add(v, Vector3(now, r * 1.2, r), Vector3(randfn(0, 1), 1, randfn(0, 1)).normalized() * 2.2, at + Vector3.UP * 0.1, EARTH * randf_range(0.6, 1.3), now + 2.2)
	if low(at):
		stain(at, radius * 0.5, Color(0.05, 0.04, 0.035, 0.0))
	var light := _lights[_next_light]
	_next_light = (_next_light + 1) % _lights.size()
	light.position = at + Vector3.UP * (1.0 + radius * 0.2)
	light.omni_range = radius * 3.0 + 3.0
	light.light_energy = 3.0 + 3.0 * big
	light.visible = true
	var dist := camera.position.distance_to(at)
	_shake = maxf(_shake, minf(big * 14.0 / (dist + 6.0), 1.2))
	sound("boom", at, 0.35 if small else 1.0, 1.7 if small else lerpf(1.15, 0.75, clampf(big - 0.3, 0.0, 1.0)))


func puff(at: Vector3, v: Vector3, size: float, life: float, color: Color, rise: float) -> void:
	_puff(0, at, v, life, size, color, rise)


func _puff(kind: int, at: Vector3, v: Vector3, life: float, size: float, color: Color, rise: float) -> void:
	_puffs.add(v, Vector3(now, life, size), Vector3(kind, randf(), rise), at, color, now + life)


func stain(at: Vector3, radius: float, color: Color) -> void:
	var i := _next_stain
	_next_stain = (_next_stain + 1) % _stains.instance_count
	_stains.visible_instance_count = maxi(_stains.visible_instance_count, i + 1)
	var turn := Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(radius, 1, radius * randf_range(0.6, 1.0)))
	_stains.set_instance_transform(i, Transform3D(turn, Vector3(at.x, ground(at) + 0.015 + i * 0.00005 + (0.05 if valley else 0.0), at.z)))
	_stains.set_instance_color(i, color)


# --- Steine ------------------------------------------------------------------

func throw_stone(target: Vector3, radius: float) -> void:
	var ahead := (target - camera.position) * Vector3(1, 0, 1)
	var from := camera.position - ahead.normalized() * 5.0 + Vector3.UP * 1.0
	var way := target + Vector3.UP * radius - from
	var time := clampf(way.length() / (24.0 if radius < 1.0 else 19.0), 0.9, 3.0)
	hurl(from, way / time + Vector3.UP * 4.9 * time, radius)


func hurl(from: Vector3, vel: Vector3, radius: float) -> Stone:
	if _stones.size() >= (10 if koop == null else 24):
		_stones[0].node.queue_free()
		_stones.remove_at(0)
	var s := Stone.new()
	s.radius = radius
	s.vel = vel
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 9
	mesh.rings = 5
	s.node = Parts.node(self, mesh, Parts.paint(Color(0.36, 0.35, 0.33), 0.95))
	s.node.position = from
	_stones.append(s)
	sound("thud", from, 0.7, 0.6)
	if koop and not foreign():
		_next_stone += 1
		s.id = _next_stone
		koop.note(["K", s.id, from, vel, radius])
	return s


func _tick_stones(dt: float) -> void:
	for s: Stone in _stones.duplicate():
		s.time += dt
		var rest := s.radius
		s.vel.y -= 9.8 * dt
		s.node.position += s.vel * dt
		var at := s.node.position
		var speed := (s.vel * Vector3(1, 0, 1)).length()
		var deep := ground(at)
		if at.y < deep + rest:
			s.node.position.y = deep + rest
			# Am Hang bleibt der Schwung bergab erhalten, dadurch rollt er weiter.
			var up := slope(at)
			var into := -s.vel.dot(up)
			if into > 4.0:
				_impact(s, at, into)
				if mission and s.owner == 0:
					mission.struck(at, 4.0)
			s.vel += up * maxf(into, 0.0) * (1.2 if into > 2.5 else 1.0)
			var drag := exp(-0.35 * dt) if s.landed else 0.9
			s.vel.x *= drag
			s.vel.z *= drag
			s.landed = true
		if speed > 0.05:
			var axis := Vector3.UP.cross(s.vel * Vector3(1, 0, 1)).normalized()
			s.node.rotate(axis, speed / rest * dt)
		if s.owner == 0:
			_ram(s, dt)
			if mission and speed > 3.0:
				mission.struck(at, s.radius + 1.5)
		if speed > 0.8 and s.owner == 0:
			_mow(s, speed)
		if s.landed and speed > 3.0 and randf() < 0.25:
			puff(on_ground(at) + Vector3.UP * 0.3, Vector3.UP, rest * 1.1, 1.2, Color(0.42, 0.36, 0.28, 0.4), 0.2)
		if s.landed and speed < 0.8 and slope(at).y > 0.985:
			s.vel = Vector3.ZERO
		if s.time > 14.0:
			_stones.erase(s)
			s.node.queue_free()


func _impact(s: Stone, at: Vector3, speed: float) -> void:
	var big := s.radius * minf(speed / 12.0, 1.5)
	for i in int(6 + 8 * big):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.25, sin(a))
		puff(on_ground(at) + Vector3.UP * 0.3 + out * s.radius, out * 5.0 * big, 1.4 * big, randf_range(0.8, 1.6), Color(0.42, 0.36, 0.28, 0.5), 0.2)
	for i in int(14 * big):
		var r := randf_range(0.03, 0.1)
		var v := Vector3(randfn(0, 1), absf(randfn(1.6, 0.7)), randfn(0, 1)) * 3.5 * big
		_pieces.add(v, Vector3(now, r, r), Vector3.UP * 2.0, on_ground(at) + Vector3.UP * 0.1, EARTH * randf_range(0.6, 1.3), now + 2.0)
	stain(at, s.radius * 1.2, Color(0.12, 0.09, 0.06, 0.0))
	_shake = maxf(_shake, minf(big * 9.0 / (camera.position.distance_to(at) + 6.0), 1.0))
	sound("boom", at, clampf(big * 0.6, 0.2, 0.9), 0.62)
	if s.owner != 0:
		return
	# Wer dicht am Einschlag steht, wird umgeworfen.
	for hit: Array in near(at, s.radius * 2.4):
		if hit[0] > s.radius + 0.3:
			var stood := _take(hit[1], hit[2])
			to_body(stood, _blast_push(stood - at, 0.75, big))


## Der Stein zieht eine Schneise und wird mit jedem Treffer langsamer.
func _mow(s: Stone, speed: float) -> void:
	var at := s.node.position
	var way := s.vel * Vector3(1, 0, 1) / speed
	var side := Vector3(-way.z, 0, way.x)
	var power: float = opt.power
	for hit: Array in near(at, s.radius + 0.5):
		var stood := _take(hit[1], hit[2])
		var off := (stood - at).dot(side)
		var push := way * speed * randf_range(0.55, 0.95) + side * signf(off) * speed * 0.3 + Vector3.UP * randf_range(0.2, 0.55) * speed
		push = (push * power).limit_length(22.0)
		if speed > 7.0 and absf(off) < s.radius * 0.7:
			if randf() < 0.25 + thrift * 0.5:
				to_dust(stood, push)
			else:
				to_pieces(stood, push)
			if low(stood):
				stain(stood, 0.5, BLOOD)
		else:
			to_body(stood, push)
		s.vel *= 1.0 - 0.012 / (s.radius * s.radius * s.radius + 0.25)
	if randf() < 0.3 and speed > 4.0:
		sound("thud", at, 0.5, 0.9)


# --- Mauerwerk ---------------------------------------------------------------

## Eine Explosion frisst sich durchs Mauerwerk: innen Staub, am Rand fliegende Steine.
func _crack(at: Vector3, radius: float, power: float) -> void:
	for b in baus:
		var size := radius * 0.62 * b.plan.tough * sqrt(power)
		var hits := b.query(at, size)
		if hits.is_empty():
			continue
		hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		_breaks.append({"bau": b, "at": at, "size": size, "power": power, "way": 0.0, "hits": hits, "next": 0})
		var mid := b.at + b.plan.pos[hits[0][1]] - at
		b.hit_way = _flat(mid, b.at + b.plan.box.get_center() - at)


func _flat(v: Vector3, other: Vector3) -> Vector3:
	v.y = 0.0
	other.y = 0.0
	return v.normalized() if v.length() > 0.2 else (other.normalized() if other.length() > 0.2 else Vector3.FORWARD)


func _tick_breaks(dt: float) -> void:
	var budget := BLOCKS_PER_STEP
	for w in _breaks:
		w.way += WAVE_SPEED * 0.6 * dt
		var b: LabBau = w.bau
		while w.next < w.hits.size() and w.hits[w.next][0] <= w.way and budget > 0:
			var hit: Array = w.hits[w.next]
			w.next += 1
			var i: int = hit[1]
			var share: float = hit[0] / w.size
			# Zum Rand hin bleibt immer öfter ein Stein stehen, das gibt den zackigen Rand.
			if not b.alive[i] or randf() < (share - 0.7) * 2.6:
				continue
			budget -= 1
			var at := b.at + b.plan.pos[i]
			var away: Vector3 = at - w.at
			var push: Vector3 = (away.normalized() * lerpf(13.0, 4.0, share) + Vector3.UP * randf_range(0.0, 4.0)) * w.power
			_shatter(b, i, push, share < lerpf(0.4, 0.75, thrift))
	_breaks = _breaks.filter(func(w: Dictionary) -> bool: return w.next < w.hits.size())


## Ein Stein verschwindet aus dem Bauwerk und wird zu Staub oder fliegt.
func _shatter(b: LabBau, i: int, push: Vector3, dust: bool) -> void:
	if koop:
		koop.broken(b, i, push, dust)
	b.remove(i)
	_unseat(b, i, push * 0.4, 0.0)
	_debris(b.at + b.plan.pos[i], b.plan.half[i], b.plan.tint[i], push, dust)


func _debris(at: Vector3, half: Vector3, tint: Color, push: Vector3, dust: bool) -> void:
	var size := (half * 2.0).min(Vector3.ONE * 1.3)
	var bits := 1
	if dust:
		size = size.min(Vector3.ONE * 0.4) * randf_range(0.25, 0.45)
		bits = 1 if randf() > thrift else 0
		if randf() < lerpf(0.4, 0.15, thrift):
			puff(at, push * 0.3 + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)), randf_range(0.9, 1.8), randf_range(1.2, 2.6), _dusty(tint), 0.15)
	elif randf() < thrift * 0.6:
		return
	for k in bits:
		var life := randf_range(1.8, 3.4) * lerpf(1.0, 0.6, thrift)
		var v := push * randf_range(0.6, 1.2) + Vector3(randf_range(-1.5, 1.5), randf_range(-0.5, 1.5), randf_range(-1.5, 1.5))
		life += maxf(at.y, 0.0) * 0.15
		_bricks.add(v, Vector3(now, life, randf()), size, at, tint, now + life)


func _dusty(tint: Color) -> Color:
	var c := MORTAR.lerp(Color(tint, MORTAR.a), 0.3)
	return Color(c.r, c.g, c.b, MORTAR.a) * Color(1, 1, 1) * randf_range(0.85, 1.1)


## Wer auf diesem Stein stand, verliert den Boden unter den Füßen.
func _unseat(b: LabBau, i: int, push: Vector3, delay: float) -> void:
	if b.standing.has(i):
		for who: Array in b.standing[i]:
			_drops.append({"time": now + delay, "group": who[0], "who": who[1], "push": push})
		b.standing.erase(i)


func _tick_drops() -> void:
	if _drops.is_empty():
		return
	if koop and not koop.host():
		_drops.clear()          # wer herunterfällt, entscheidet der Host
		return
	var open: Array[Dictionary] = []
	for d in _drops:
		if d.time > now:
			open.append(d)
		elif d.group.alive[d.who]:
			to_body(_take(d.group, d.who), d.push + Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)))
	_drops = open


## Prüft reihum, was noch Halt hat, und lässt den Rest einstürzen.
func _tick_support() -> void:
	for b in baus:
		var loose := b.solve(260)
		if loose:
			_collapse(b, loose)


## Gleicht ein Bauwerk an den Stand des Hosts an: Was dort fehlt, stürzt auch hier ein.
func follow(b: LabBau, packed: PackedByteArray) -> void:
	var gone := b.missing(packed)
	if gone:
		_collapse(b, gone)


func _collapse(b: LabBau, loose: PackedInt32Array) -> void:
	# Einstürzen rechnet jeder PC selbst, das muss niemand melden.
	if koop:
		koop.quiet = true
	_bring_down(b, loose)
	if koop:
		koop.quiet = false


func _bring_down(b: LabBau, loose: PackedInt32Array) -> void:
	var low := INF
	for i in loose:
		low = minf(low, b.plan.pos[i].y)
	# Je mehr auf einmal kommt, desto größer die Brocken
	var room := maxf(LUMPS * lerpf(1.0, 0.5, thrift) - lumps.size(), 6.0)
	var parts := b.lumps(loose, maxi(b.plan.lump, ceili(loose.size() / room * 1.3)))
	for blocks: Array in parts:
		if blocks.size() < 3 or lumps.size() >= LUMPS:
			for i: int in blocks:
				_shatter(b, i, Vector3.DOWN * 0.5, randf() < 0.3)
			continue
		var l := LabLump.new(b, blocks, _cube, _masonry)
		var height := l.node.position.y - low
		l.start = now + 0.28 + height * 0.05 + randf_range(0.0, 0.18)
		l.lean = (b.lean + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.25).normalized()
		l.tumble = randf_range(0.25, 0.7)
		l.node.cast_shadow = b.node.cast_shadow
		add_child(l.node)
		lumps.append(l)
		for i: int in blocks:
			b.remove(i)
			_unseat(b, i, l.lean * 0.8, l.start - now + 0.1)
		if randf() < 0.7:
			puff(l.node.position, Vector3.DOWN * 0.6, randf_range(0.8, 1.6), 1.4, _dusty(b.plan.tint[blocks[0]]), -0.3)
	b._dirty = false
	if loose.size() > 25:
		sound("boom", b.at + b.plan.pos[loose[0]], 0.4, 0.55)


func _tick_lumps(dt: float) -> void:
	var crushed := 0
	var i := 0
	while i < lumps.size():
		var l := lumps[i]
		var hits := l.tick(now, dt)
		if hits:
			if not l.touched:
				l.touched = true
				var heavy := clampf(l.which.size() / 60.0, 0.2, 1.0)
				var dist := camera.position.distance_to(l.node.position)
				_shake = maxf(_shake, minf(heavy * 10.0 / (dist + 6.0), 0.7))
				sound("boom", l.node.position, 0.3 + heavy * 0.5, randf_range(0.6, 0.8))
			for k in hits.size():
				var at: Vector3 = hits[k][0]
				var n: int = hits[k][1]
				at.y = maxf(at.y, ground(at) + 0.1)
				var out := Vector3(randfn(0, 1), 0, randfn(0, 1)) * 2.0
				_debris(at, l.plan.half[n], l.plan.tint[n], out + l.vel * Vector3(0.6, 0, 0.6) + Vector3.UP * randf_range(0.5, 2.8), randf() < 0.55)
				if randf() < lerpf(0.35, 0.1, thrift):
					puff(at + Vector3.UP * 0.5, out * 2.4 + Vector3.UP * 0.8, randf_range(2.0, 3.8), randf_range(1.8, 3.6), _dusty(l.plan.tint[n]), 0.25)
				# Wer darunter steht, wird erschlagen.
				if k % 3 == 0 and crushed < 6 and (koop == null or koop.host()):
					crushed += 1
					for hit: Array in near(at, 0.9).slice(0, 3):
						var stood := _take(hit[1], hit[2])
						if randf() < 0.4:
							to_pieces(stood, out)
						else:
							to_body(stood, out + l.lean * 2.0 + Vector3.UP)
		if l.empty():
			l.node.queue_free()
			lumps[i] = lumps[-1]
			lumps.pop_back()
		else:
			i += 1


## Der Stein vom Katapult schlägt durch Mauerwerk und verliert dabei Schwung.
func _ram(s: Stone, dt: float) -> void:
	var speed := s.vel.length()
	if speed < 1.0:
		return
	var way := s.vel / speed
	var at := s.node.position
	var weight := s.radius * s.radius * s.radius * 4.2 * sqrt(opt.power)
	s.spray -= dt
	for b in baus:
		var hits := b.query(at, s.radius * 1.35)
		if hits.is_empty():
			continue
		b.hit_way = _flat(way, way)
		var broke := 0
		for hit: Array in hits:
			var i: int = hit[1]
			if hit[0] > s.radius and randf() > 0.12:
				continue
			if speed < 4.0:
				break
			var half := b.plan.half[i]
			speed *= exp(-half.x * half.y * half.z * 8.0 * (0.75 if b.plan.tint[i].a > 0.5 else 0.2) / weight)
			broke += 1
			var off := b.at + b.plan.pos[i] - at
			_shatter(b, i, way * speed * randf_range(0.3, 0.8) + off.normalized() * 2.5 + Vector3.UP * randf_range(0, 2), randf() < 0.45)
		s.vel = way * speed
		# Was stehen bleibt, hält ihn auf: herausschieben und abprallen lassen
		for hit: Array in hits:
			if hit[0] > s.radius or not b.alive[hit[1]]:
				continue
			var out := s.node.position - b.at - b.plan.closest(hit[1], s.node.position - b.at)
			var gap := s.radius - out.length()
			if gap <= 0.0:
				continue
			var normal := out.normalized() if out.length() > 0.02 else -b.hit_way
			s.node.position += normal * minf(gap, 0.15)
			s.vel -= normal * minf(s.vel.dot(normal), 0.0) * 1.25
		speed = s.vel.length()
		if broke > 0 and s.spray <= 0.0:
			s.spray = 0.12
			puff(at, way * 3.0, s.radius * 2.0, 2.0, _dusty(GREY_DUST), 0.2)
			_shake = maxf(_shake, minf(s.radius * 8.0 / (camera.position.distance_to(at) + 6.0), 0.8))
			sound("boom", at, 0.6, 0.8)
			# Splitter treffen, wer dicht dahinter steht.
			for hit: Array in near(at + way * (s.radius + 1.5), 1.6):
				if randf() < 0.5:
					to_body(_take(hit[1], hit[2]), way * speed * 0.35 + Vector3.UP * randf_range(1, 3))


# --- Gatling -----------------------------------------------------------------

func _shoot() -> void:
	var from := camera.position + camera.basis * Vector3(0.7, -0.7, -1.2)
	var way := -camera.basis.z + camera.basis * Vector3(randfn(0, 0.012), randfn(0, 0.012), 0)
	var goal := aim_point(way.normalized())
	var time := from.distance_to(goal) / 95.0
	_shots.append({"time": now + time, "at": goal})
	_puffs.add((goal - from) / maxf(time, 0.01), Vector3(now, time + 0.02, 0.05), Vector3(2, 0, 0), from, Color(1.0, 0.8, 0.3), now + time)
	_puff(1, from, -camera.basis.z * 6.0, 0.07, 0.13, Color.WHITE, 0.0)
	_shake = maxf(_shake, 0.06)
	sound("thud", from, 0.35, 1.6)


func _tick_shots() -> void:
	var open: Array[Dictionary] = []
	for s in _shots:
		if s.time <= now:
			explode(s.at, s.get("radius", 1.9), s.get("power", 0.75) * opt.power)
		else:
			open.append(s)
	_shots = open


## Worauf man zielt: der erste Gegner in Blickrichtung, eine Mauer oder der Boden
func aim_point(way: Vector3) -> Vector3:
	return camera.position + way * trace(camera.position, way, 160.0).far


## Verfolgt einen Strahl. what: "" = nichts, "boden", "gegner", "luft", "puppe", "wand"
func trace(from: Vector3, way: Vector3, far: float) -> Dictionary:
	var hit := {"far": far, "what": ""}
	var down := ground_ray(from, way, far)
	if down < far:
		hit.far = down
		hit.what = "boden"
	for g in groups:
		if g.left == 0:
			continue
		var to := g.at - from
		var along := to.dot(way)
		var reach := g.radius + 1.5
		if g.fixed:
			reach += 10.0
		if along < -reach or along > hit.far + reach or (to - way * along).length_squared() > reach * reach:
			continue
		for i in g.pos.size():
			if not g.alive[i]:
				continue
			var q := to + g.pos[i]
			var t := q.dot(way) + 0.9 * way.y
			if t < -0.02 or t > hit.far:
				continue
			var off := way * t - q
			if off.x * off.x + off.z * off.z < 0.07 and off.y > -0.1 and off.y < 1.85:
				hit = {"far": t, "what": "gegner", "group": g, "who": i}
	for i: int in _airborne():
		var off: Vector3 = _air[i] - from
		var t: float = off.dot(way)
		if t > -0.02 and t < hit.far and (off - way * t).length_squared() < 0.36:
			hit = {"far": t, "what": "luft", "body": i}
	for rag in _rags:
		var off: Vector3 = rag.pts[0] - from
		var t: float = off.dot(way)
		if t > 0.3 and t < hit.far and (off - way * t).length_squared() < 0.25:
			hit = {"far": t, "what": "puppe", "rag": rag}
	for b in baus:
		var t := b.ray(from, way, hit.far)
		if t < hit.far:
			hit = {"far": t, "what": "wand", "bau": b}
	return hit


var _air := {}
var _air_time := -1.0
## Wer gerade fliegt, einmal pro Schritt ausgerechnet
func _airborne() -> Dictionary:
	if _air_time != now:
		_air_time = now
		_air.clear()
		for i: int in _lying:
			var b: Dictionary = _lying[i]
			# Gerade erst Getroffene kurz auslassen, sonst trifft derselbe Speer sie gleich noch einmal.
			if now - b.start < b.land and now - b.start > 0.12:
				_air[i] = _where(b) + Vector3.UP * 0.9
	return _air


## Ein Geschoss trifft, was trace() gefunden hat. rip = Chance zu zerreißen
func strike(hit: Dictionary, at: Vector3, push: Vector3, rip: float) -> void:
	if foreign():
		return
	match hit.what:
		"gegner":
			var stood := _take(hit.group, hit.who)
			puff(at, push * 0.15, 0.35, 0.4, Color(0.3, 0.02, 0.02, 0.7), 0.0)
			if randf() < rip:
				to_pieces(stood, push)
			else:
				to_body(stood, push + Vector3.UP * minf(push.length() * 0.25, 3.0))
		"luft":
			if _lying.has(hit.body):
				var b: Dictionary = _lying[hit.body]
				var spot := _where(b)
				_lying.erase(hit.body)
				_air.erase(hit.body)
				_bodies.remove(hit.body)
				puff(at, push * 0.15, 0.35, 0.4, Color(0.3, 0.02, 0.02, 0.7), 0.0)
				if randf() < rip:
					to_pieces(spot, push)
				else:
					_deflect_body(b, spot, push * 0.7 + Vector3.UP * 1.5)
		"puppe":
			puff(at, push * 0.15, 0.35, 0.4, Color(0.3, 0.02, 0.02, 0.7), 0.0)
			hit.rag.push(push * 0.6 + Vector3.UP, get_physics_process_delta_time())


# --- Eingabe, Kamera, Anzeige ------------------------------------------------

func fire(which: Tool, at: Vector3) -> void:
	match which:
		Tool.BLAST:
			explode(at, opt.radius, opt.power)
		Tool.CATAPULT:
			throw_stone(at, 0.6)
		Tool.TREBUCHET:
			throw_stone(at, 1.3)


## Gibt die Steuerung weiter. null = freie Kamera
func take(what: LabControl) -> void:
	if who:
		who.leave()
	who = what
	firing = false
	thermal(false)
	camera.fov = 65.0
	camera.near = 0.1
	hum("")
	if who:
		who.enter()
	_show_info()


func thermal(on: bool) -> void:
	RenderingServer.global_shader_parameter_set("thermal", 1.0 if on else 0.0)
	_env.background_color = Color(0.07, 0.07, 0.07) if on else Color(0.72, 0.79, 0.85)
	_env.fog_light_color = _env.background_color
	_sight.bright = on
	_sight.queue_redraw()


## Meldung des Hosts an alle
func tell(text: String, seconds := 3.0) -> void:
	say(text, seconds)
	if koop:
		koop.note(["M", text, seconds])


func say(text: String, seconds := 3.0) -> void:
	_say.text = text
	_say_until = Time.get_ticks_msec() / 1000.0 + seconds


## Material für Figur, Waffen und Fahrzeuge, das auch im Wärmebild stimmt
func paint_of(color: Color, heat := 0.3) -> ShaderMaterial:
	var key := [color, heat]
	if not _paints.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://lab/einfach.gdshader")
		mat.set_shader_parameter("color", color)
		mat.set_shader_parameter("heat", heat)
		_paints[key] = mat
	return _paints[key]


## Direkt in ein Fahrzeug oder einen Killstreak, für den Knopf im Menü
func jump_into(what: String) -> void:
	show_panel(false)
	take(null)      # erst aussteigen, sonst räumt das Aussteigen das neue Fluggerät weg
	for c in crafts:
		if c.kind == what:
			c.airborne_start()
			take(c)
	match what:
		"ac130": take(gunship)
		"rakete": take(missile)
		"editor": take(editor)
		"frei": take(null)
		"zufuss": take(player)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if who:
			who.look(event.relative)
		else:
			_yaw -= event.relative.x * 0.0025
			_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.5, 1.0)
	elif event is InputEventMouseButton and not _panel.visible and not tune.visible:
		if who:
			who.button(event.button_index, event.pressed)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			firing = event.pressed
			if event.pressed:
				fire(tool, aim_point(-camera.basis.z))
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if koop == null:
				set_slow(not slow)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			tool = posmod(tool + 1, TOOLS.size()) as Tool
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			tool = posmod(tool - 1, TOOLS.size()) as Tool
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode
		if code == KEY_TAB or code == KEY_ESCAPE:
			if tune.visible:
				tune.close()
			else:
				show_panel(not _panel.visible)
		elif _panel.visible or (who and who.key(code)):
			return
		elif mission or (koop and code in [KEY_B, KEY_X]):
			# In den Missionen bleibt man an seinem Platz, Umbauen und Zeitlupe gibt es nur allein.
			match code:
				KEY_R: restart()
				KEY_H: _info.visible = not _info.visible
		elif not who and code >= KEY_1 and code <= KEY_4:
			tool = (code - KEY_1) as Tool
		else:
			match code:
				KEY_B: edit("layout", posmod(opt.layout + 1, LAYOUTS.size()))
				KEY_R: restart()
				KEY_X: set_slow(not slow)
				KEY_H: _info.visible = not _info.visible
				KEY_F:
					if who == null or who == player:
						_yaw = player.yaw if who else _yaw
						take(null if who else player)
				KEY_M:
					if (who == null or who == player) and waves.spend("rakete"):
						take(missile)
				KEY_N:
					if (who == null or who == player) and waves.spend("ac130"):
						take(gunship)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var full := get_window().mode == Window.MODE_FULLSCREEN
		get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()


## Zeitlupe. Es wird gleich oft gerechnet, nur in kleineren Schritten, damit es weich bleibt.
func set_slow(on: bool) -> void:
	if on == slow:
		return
	slow = on
	Engine.time_scale = 0.25 if on else 1.0
	Engine.physics_ticks_per_second = TICKS * 4 if on else TICKS
	for rag in _rags:
		rag.rescale(0.25 if on else 4.0)


func _process(dt: float) -> void:
	var real := dt / Engine.time_scale
	for cloud: LabCloud in [_bodies, _pieces, _dust, _puffs, _bricks]:
		cloud.update(now)
	for light in _lights:
		if light.visible:
			light.light_energy *= exp(-9.0 * dt)
			light.visible = light.light_energy > 0.1
	if koop:
		koop.show(dt)
	if _panel.visible or (koop and not koop.ready):
		pass
	elif who:
		who.tick(minf(dt, 0.05))
	else:
		camera.basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
		var move := Vector3(_key(KEY_D) - _key(KEY_A), 0, _key(KEY_S) - _key(KEY_W))
		var fast := 28.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 11.0
		camera.position += (camera.basis * move + Vector3.UP * (_key(KEY_SPACE) - _key(KEY_CTRL))) * fast * real
		camera.position = camera.position.clamp(Vector3(-900, 0.6, -900), Vector3(900, 300, 900))
	# Die Schattenwerfer brauchen einen begrenzten Kasten, der mit der Kamera wandert.
	var mid := (camera.position / 50.0).round() * 50.0
	for node: GeometryInstance3D in [_bodies, _pieces, _bricks, _rag_node]:
		node.custom_aabb = AABB(Vector3(mid.x - 450, -20, mid.z - 450), Vector3(900, 400, 900))
	_say.visible = Time.get_ticks_msec() / 1000.0 < _say_until
	var aim := who.sight() if who else "punkt"
	_sight.show_kind(aim, player._zoom())
	_info.modulate.a = 0.0 if aim in ["acog", "fernrohr"] else 1.0     # verdeckt sonst die Sicht
	_shake = maxf(_shake - real * 1.6, 0.0)
	camera.h_offset = randf_range(-1, 1) * _shake * 0.35
	camera.v_offset = randf_range(-1, 1) * _shake * 0.35
	if Engine.get_process_frames() % 12 == 0:
		_show_info()


func _key(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0


func _show_info() -> void:
	if koop and not koop.ready:
		_info.text = "Warte auf den Host ..."
		return
	var top := who.info() if who else "Freie Kamera: %s   (1 bis 4 oder Mausrad)\nLinksklick: auslösen, Gatling gedrückt halten\nWASD: fliegen, Leertaste/Strg: hoch/runter, Umschalt: schneller\nF: zu Fuß" % TOOLS[tool]
	var fight := waves.info() + "\n" if opt.defend else ""
	if koop:
		if mission:
			fight = mission.info() + "\n"
		_info.text = "%s\n\n%s\nTab: Menü%s   H: Text aus\n%d FPS   Gegner: %d   besiegt: %d" % [
			fight, top, "   R: neu starten" if koop.host() else "", Engine.get_frames_per_second(), alive, kills]
		return
	_info.text = "%s\nTab: Menü   R: neu aufstellen   B: Aufbau (%s)   X: Zeitlupe%s   H: Text aus\n\n%s%d FPS   Gegner: %d   besiegt: %d\nRechnen: %.1f ms, längster Schritt %.1f ms   Sparstufe %d %%" % [
		top, LAYOUTS[opt.layout], " AN" if slow else "", fight, Engine.get_frames_per_second(), alive, kills, step_ms, worst, roundi(thrift * 100)]


func show_panel(on: bool) -> void:
	_panel.visible = on
	firing = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or who == editor else Input.MOUSE_MODE_CAPTURED
	if on and who:
		who.button(MOUSE_BUTTON_LEFT, false)
		who.button(MOUSE_BUTTON_RIGHT, false)


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	_info.position = Vector2(24, 20)
	for label: Label in [_info, _say]:
		label.add_theme_color_override("font_color", Color(0.96, 0.96, 0.93))
		label.add_theme_color_override("font_outline_color", Color(0.08, 0.09, 0.1))
		label.add_theme_constant_override("outline_size", 5)
	hud.add_child(_info)
	tune = LabTunePanel.new()
	tune.lab = self
	_say.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_say.offset_left = -400
	_say.offset_right = 400
	_say.offset_top = 170
	_say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say.add_theme_font_size_override("font_size", 26)
	hud.add_child(_say)
	_sight.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_sight)
	add_child(_hum)
	_hum.volume_db = -20.0
	editor.build(hud)
	hud.add_child(_panel)
	hud.add_child(tune)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	if koop:
		_koop_panel()
		return
	_panel.offset_left = -660
	_panel.offset_right = -20
	_panel.offset_top = 20
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	# Links einsteigen und schalten, rechts Aufbau und Regler: sonst wird das Menü höher als der Bildschirm.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	margin.add_child(columns)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2
	left.add_child(grid)
	for entry: Array in [["Zu Fuß", "zufuss"], ["Freie Kamera", "frei"], ["Level-Editor", "editor"], ["Helikopter", "heli"], ["Düsenjäger", "jet"],
			["Doppeldecker", "doppel"], ["Drachenflieger", "drache"], ["Drohne", "drohne"], ["AC-130", "ac130"], ["Cruise Missile", "rakete"]]:
		var go := Button.new()
		go.text = entry[0]
		go.focus_mode = Control.FOCUS_NONE
		go.custom_minimum_size = Vector2(140, 34)
		go.pressed.connect(jump_into.bind(entry[1]))
		grid.add_child(go)
	_panel_button(left, "Flugverhalten einstellen", tune.open)
	var title := Label.new()
	title.text = "Aufbau"
	box.add_child(title)
	for what: String in LAYOUTS:
		_layout_box.add_item(what)
	_layout_box.focus_mode = Control.FOCUS_NONE
	_layout_box.select(opt.layout)
	_layout_box.item_selected.connect(func(i: int) -> void: edit("layout", i))
	box.add_child(_layout_box)
	for d: Array in DEFS:
		var key: String = d[0]
		if d[3].is_empty():
			var check := CheckBox.new()
			check.text = d[1]
			check.button_pressed = d[2]
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on: bool) -> void: edit(key, on))
			left.add_child(check)
			_checks[key] = check
			continue
		var label := Label.new()
		box.add_child(label)
		_labels[key] = [label, d[1]]
		var slider := HSlider.new()
		slider.min_value = d[3][0]
		slider.max_value = d[3][1]
		slider.step = d[3][2]
		slider.value = d[2]
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(v: float) -> void: edit(key, v))
		box.add_child(slider)
		edit(key, d[2])
	for entry: Array in [["Weiter (Tab)", show_panel.bind(false)],
			["Neu aufstellen (R)", func() -> void:
				restart()
				show_panel(false)],
			["Zum Hauptmenü", func() -> void: get_tree().change_scene_to_file("res://main.tscn")]]:
		var button := Button.new()
		button.text = entry[0]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.y = 30
		button.pressed.connect(entry[1])
		box.add_child(button)
	_panel.hide()
	_show_info()


## Kleines Menü für die Modi: Was nur im Sandkasten geht, fehlt hier.
func _koop_panel() -> void:
	_panel.offset_left = -360
	_panel.offset_right = -20
	_panel.offset_top = 20
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	if link._host_info:
		var label := Label.new()
		label.text = link._host_info
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)
	var buttons := [["Weiter (Tab)", show_panel.bind(false)]]
	if mission == null:
		for entry: Array in [["Zu Fuß", "zufuss"], ["Freie Kamera mit Katapult und Co.", "frei"], ["Helikopter", "heli"], ["Düsenjäger", "jet"],
				["Doppeldecker", "doppel"], ["Drachenflieger", "drache"], ["Drohne", "drohne"]]:
			buttons.append([entry[0], jump_into.bind(entry[1])])
	if mission == null or mission.kind == "heli":
		buttons.append(["Flugverhalten einstellen (G)", tune.open])
	if koop.host():
		buttons.append(["Neu starten (R)", func() -> void:
			restart()
			show_panel(false)])
	for entry: Array in buttons:
		_panel_button(box, entry[0], entry[1])
	for d: Array in DEFS:
		if d[0] in ["invert", "shadows"]:
			var key: String = d[0]
			var check := CheckBox.new()
			check.text = d[1]
			check.button_pressed = d[2]
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on: bool) -> void: edit(key, on))
			box.add_child(check)
	if koop.host():
		link.menu.mode = link.mode
		box.add_child(link.menu.picker())
		_panel_button(box, "Diesen Modus starten", func() -> void: link.start_mode.call_deferred(link.menu.mode))
	_panel_button(box, "Zum Hauptmenü", func() -> void: link.to_menu.call_deferred())
	_panel.hide()


func _panel_button(box: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.pressed.connect(action)
	box.add_child(button)


## Nur die Schattenwerfer abschalten: Ohne Schatten am Licht selbst würde der Boden dunkel.
func _show_shadows() -> void:
	var casting := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opt.shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for b in baus:
		b.node.cast_shadow = casting
	for node: GeometryInstance3D in [_bodies, _pieces, _bricks, _rag_node]:
		node.cast_shadow = casting


func edit(key: String, v: Variant) -> void:
	opt[key] = v
	if _checks.has(key):
		_checks[key].set_pressed_no_signal(v)
	if key == "defend" and who_ready:
		if v and opt.layout == WIDE:
			edit("layout", FORT)
		_restart_soon()
	if _labels.has(key):
		_labels[key][0].text = "%s: %s" % [_labels[key][1], str(snappedf(v, 0.1)) if key in ["radius", "power", "stay"] else str(int(v))]
	if key == "layout":
		_layout_box.select(v)
	if key == "wave" and opt.defend and who_ready:
		_restart_soon()
	if key in ["count", "size", "layout"] and _bodies and is_inside_tree() and who_ready:
		_restart_soon()
	if key == "shadows":
		_show_shadows()


var _waiting := false
## Beim Schieben des Reglers nur einmal pro Bild neu aufstellen
func _restart_soon() -> void:
	if _waiting:
		return
	_waiting = true
	await get_tree().process_frame
	_waiting = false
	restart()


# --- Ton ---------------------------------------------------------------------

func _build_sounds() -> void:
	var sfx := Sfx.new()
	add_child(sfx)
	_sounds["thud"] = sfx._sounds["thud"]
	var low := [0.0]
	_sounds["boom"] = sfx._make(1.3, func(t: float) -> float:
		low[0] = lerpf(low[0], randf_range(-1, 1), 0.04 + 0.35 * exp(-t * 14.0))
		var deep := sin(TAU * (62.0 - 18.0 * t) * t) * 0.55 * exp(-t * 5.0)
		return clampf(deep + low[0] * 2.6 * exp(-t * 3.6), -1.0, 1.0))
	# Schuss, Sehne, Summen der Railgun, das Brummen der Bordkanone
	_sounds["shot"] = sfx._make(0.28, func(t: float) -> float:
		return clampf(randf_range(-1, 1) * exp(-t * 26.0) + sin(TAU * 130.0 * exp(-t * 9.0) * t) * exp(-t * 16.0) * 0.8, -1.0, 1.0))
	_sounds["twang"] = sfx._make(0.3, func(t: float) -> float: return sin(TAU * (210.0 - 200.0 * t) * t) * exp(-t * 18.0) * 0.8 + randf_range(-1, 1) * exp(-t * 60.0) * 0.4)
	_sounds["zap"] = sfx._make(0.6, func(t: float) -> float: return (fposmod(t * (1500.0 - 1800.0 * t), 1.0) - 0.5) * exp(-t * 7.0) + randf_range(-1, 1) * exp(-t * 20.0) * 0.6)
	_sounds["fauch"] = sfx._make(0.5, func(t: float) -> float: return randf_range(-1, 1) * minf(t * 12.0, 1.0) * exp(-t * 5.0) * 0.7)
	_sounds["brrt"] = sfx._make(1.1, func(t: float) -> float:
		return (fposmod(t * 65.0, 1.0) * 1.2 - 0.6 + randf_range(-0.35, 0.35)) * minf(t * 25.0, 1.0) * minf((1.1 - t) * 4.0, 1.0))
	var hiss := [0.0]
	for entry: Array in [["rotor", func(t: float) -> float: return pow(absf(sin(PI * 11.0 * t)), 6.0) * (randf_range(-1, 1) * 0.5 + sin(TAU * 55.0 * t) * 0.5)],
			["duese", func(t: float) -> float:
				hiss[0] = lerpf(hiss[0], randf_range(-1, 1), 0.25)
				return hiss[0] * 0.8 + sin(TAU * 440.0 * t) * 0.05],
			["propeller", func(t: float) -> float: return (fposmod(t * 42.0, 1.0) - 0.5) * 0.7 + (fposmod(t * 84.0, 1.0) - 0.5) * 0.3],
			["surren", func(t: float) -> float: return sin(TAU * 220.0 * t) * 0.25 + sin(TAU * 331.0 * t) * 0.2],
			["wind", func(_t: float) -> float:
				hiss[0] = lerpf(hiss[0], randf_range(-1, 1), 0.05)
				return hiss[0] * 1.5]]:
		var wav := sfx._make(1.0, entry[1])
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = wav.data.size() / 2
		_sounds[entry[0]] = wav
	for i in 24:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 25.0
		add_child(voice)
		_voices.append(voice)


func sound(what: String, at: Vector3, volume: float, pitch: float) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sounds[what]
	voice.position = at
	voice.volume_db = linear_to_db(volume)
	voice.pitch_scale = pitch * randf_range(0.9, 1.1)
	voice.play()


## Dauergeräusch des Fahrzeugs, leer = aus
func hum(what: String, pitch := 1.0) -> void:
	if what == "":
		_hum.stop()
		return
	if _hum.stream != _sounds[what] or not _hum.playing:
		_hum.stream = _sounds[what]
		_hum.play()
	_hum.pitch_scale = clampf(pitch, 0.3, 3.0)
