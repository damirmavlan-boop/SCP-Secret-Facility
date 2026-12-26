extends Node3D

const PORT := 24567
const MAX_PLAYERS := 2
var players_root: Node3D
var status_label: Label
var ip_edit: LineEdit
var touch_pad: Control
var local_player: CharacterBody3D
var ui_layer: CanvasLayer

func _ready() -> void:
    _make_world()
    _make_ui()
    _setup_input()
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(func(): _set_status("Подключено к комнате!"))
    multiplayer.connection_failed.connect(func(): _set_status("Не удалось подключиться. Проверь IP и сеть."))
    multiplayer.server_disconnected.connect(func(): _set_status("Соединение с хостом потеряно."))

func _make_world() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.42, 0.48, 0.55)
    env.ambient_light_energy = 0.65
    world_env.environment = env
    add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55, -25, 0)
    sun.light_energy = 0.7
    add_child(sun)

    players_root = Node3D.new()
    players_root.name = "Players"
    add_child(players_root)

    _box("Floor", Vector3(0, -0.25, 0), Vector3(28, 0.5, 28), Color(0.17, 0.2, 0.22))
    _box("BackWall", Vector3(0, 2, -14), Vector3(28, 4, 0.5), Color(0.27, 0.3, 0.32))
    _box("FrontWall", Vector3(0, 2, 14), Vector3(28, 4, 0.5), Color(0.27, 0.3, 0.32))
    _box("LeftWall", Vector3(-14, 2, 0), Vector3(0.5, 4, 28), Color(0.24, 0.28, 0.3))
    _box("RightWall", Vector3(14, 2, 0), Vector3(0.5, 4, 28), Color(0.24, 0.28, 0.3))
    for i in range(-2, 3):
        _box("Pillar_%d" % i, Vector3(i * 5, 1.5, -2), Vector3(0.8, 3, 0.8), Color(0.32, 0.35, 0.36))
    _box("ContainmentDoor", Vector3(0, 1.5, -13.65), Vector3(3.2, 3, 0.25), Color(0.42, 0.12, 0.1))
    var label3d := Label3D.new()
    label3d.text = "SECTOR 03  |  CONTAINMENT"
    label3d.position = Vector3(0, 3.2, -13.3)
    label3d.font_size = 48
    label3d.modulate = Color(0.9, 0.22, 0.16)
    add_child(label3d)

func _box(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mesh.material_override = mat
    body.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)

func _make_ui() -> void:
    ui_layer = CanvasLayer.new()
    add_child(ui_layer)
    var panel := PanelContainer.new()
    panel.position = Vector2(18, 18)
    panel.custom_minimum_size = Vector2(330, 0)
    ui_layer.add_child(panel)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 8)
    panel.add_child(col)
    var title := Label.new()
    title.text = "SCP: SECRET FACILITY"
    title.add_theme_font_size_override("font_size", 22)
    col.add_child(title)
    status_label = Label.new()
    status_label.text = "Создай комнату или подключись к другу"
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(status_label)
    var host_btn := Button.new()
    host_btn.text = "Создать комнату"
    host_btn.pressed.connect(_host_game)
    col.add_child(host_btn)
    ip_edit = LineEdit.new()
    ip_edit.placeholder_text = "IP друга (например, 192.168.1.10)"
    col.add_child(ip_edit)
    var join_btn := Button.new()
    join_btn.text = "Подключиться"
    join_btn.pressed.connect(_join_game)
    col.add_child(join_btn)
    var help := Label.new()
    help.text = "ПК: WASD + пробел. Телефон: кнопки снизу справа."
    help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(help)

    var pad := GridContainer.new()
    pad.columns = 3
    pad.anchor_left = 1
    pad.anchor_top = 1
    pad.anchor_right = 1
    pad.anchor_bottom = 1
    pad.offset_left = -210
    pad.offset_top = -170
    pad.offset_right = -20
    pad.offset_bottom = -20
    ui_layer.add_child(pad)
    _add_move_button(pad, "", Vector2.ZERO)
    _add_move_button(pad, "Вперёд", Vector2(0, -1))
    _add_move_button(pad, "", Vector2.ZERO)
    _add_move_button(pad, "Влево", Vector2(-1, 0))
    _add_move_button(pad, "Назад", Vector2(0, 1))
    _add_move_button(pad, "Вправо", Vector2(1, 0))
    var jump := Button.new()
    jump.text = "ПРЫЖОК"
    jump.custom_minimum_size = Vector2(90, 55)
    jump.pressed.connect(func(): Input.action_press("jump"); get_tree().create_timer(0.15).timeout.connect(func(): Input.action_release("jump")))
    pad.add_child(jump)

func _add_move_button(parent: GridContainer, caption: String, dir: Vector2) -> void:
    var b := Button.new()
    b.text = caption
    b.custom_minimum_size = Vector2(60, 55)
    if caption != "":
        b.button_down.connect(func(): _set_touch_dir(dir))
        b.button_up.connect(func(): _set_touch_dir(Vector2.ZERO))
    parent.add_child(b)

func _set_touch_dir(dir: Vector2) -> void:
    if local_player != null:
        local_player.touch_move = dir

func _setup_input() -> void:
    _key("move_forward", KEY_W)
    _key("move_back", KEY_S)
    _key("move_left", KEY_A)
    _key("move_right", KEY_D)
    if not InputMap.has_action("jump"):
        InputMap.add_action("jump")
    var ev := InputEventKey.new()
    ev.physical_keycode = KEY_SPACE
    InputMap.action_add_event("jump", ev)

func _key(action: String, keycode: Key) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var ev := InputEventKey.new()
    ev.physical_keycode = keycode
    InputMap.action_add_event(action, ev)

func _host_game() -> void:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_server(PORT, MAX_PLAYERS - 1)
    if err != OK:
        _set_status("Не удалось создать комнату: %s" % error_string(err))
        return
    multiplayer.multiplayer_peer = peer
    _spawn_player(multiplayer.get_unique_id(), true)
    _set_status("Комната создана. Отправь другу свой IP. Порт: %d" % PORT)

func _join_game() -> void:
    var address := ip_edit.text.strip_edges()
    if address.is_empty():
        _set_status("Введи IP компьютера/телефона друга.")
        return
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(address, PORT)
    if err != OK:
        _set_status("Ошибка подключения: %s" % error_string(err))
        return
    multiplayer.multiplayer_peer = peer
    _set_status("Подключаемся...")

func _on_peer_connected(id: int) -> void:
    _spawn_player(id, false)
    if multiplayer.is_server():
        rpc("request_spawn", id)
        rpc("announce_existing", id)

@rpc("authority", "call_local", "reliable")
func request_spawn(id: int) -> void:
    if players_root.get_node_or_null("Player_%d" % id) == null:
        _spawn_player(id, false)

@rpc("authority", "call_remote", "reliable")
func announce_existing(new_id: int) -> void:
    for child in players_root.get_children():
        rpc_id(new_id, "request_spawn", int(child.name.get_slice("_", 1)))

func _on_peer_disconnected(id: int) -> void:
    var p := players_root.get_node_or_null("Player_%d" % id)
    if p:
        p.queue_free()
    _set_status("Игрок отключился.")

func _spawn_player(id: int, local: bool) -> void:
    var node_name := "Player_%d" % id
    if players_root.get_node_or_null(node_name) != null:
        return
    var p := CharacterBody3D.new()
    p.set_script(load("res://scripts/player.gd"))
    p.name = node_name
    p.is_local = local
    p.position = Vector3(-2 if id == 1 else 2, 0.2, 4)
    players_root.add_child(p)
    if local:
        local_player = p

func _set_status(message: String) -> void:
    if status_label:
        status_label.text = message
