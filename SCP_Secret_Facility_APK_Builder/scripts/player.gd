extends CharacterBody3D

const SPEED := 5.2
const JUMP_VELOCITY := 4.5
const GRAVITY := 12.0

var move_input := Vector2.ZERO
var touch_move := Vector2.ZERO
var is_local := false
var net_timer := 0.0
var remote_target := Vector3.ZERO
var remote_yaw := 0.0

func _ready() -> void:
    _build_body()
    if is_local:
        var cam := Camera3D.new()
        cam.name = "Camera3D"
        cam.position = Vector3(0, 3.2, 6.5)
        cam.rotation_degrees = Vector3(-17, 0, 0)
        add_child(cam)
        cam.current = true

func _build_body() -> void:
    var mesh := MeshInstance3D.new()
    var capsule := CapsuleMesh.new()
    capsule.radius = 0.42
    capsule.height = 1.8
    mesh.mesh = capsule
    mesh.position.y = 0.9
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.22, 0.42, 0.58) if is_local else Color(0.55, 0.32, 0.22)
    mesh.material_override = mat
    add_child(mesh)

    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.42
    shape.height = 1.8
    collision.shape = shape
    collision.position.y = 0.9
    add_child(collision)

func _physics_process(delta: float) -> void:
    if is_local:
        var input_vec := Vector2(
            Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
            Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
        )
        if touch_move.length() > 0.05:
            input_vec = touch_move
        input_vec = input_vec.limit_length()
        var direction := Vector3(input_vec.x, 0, input_vec.y)
        if direction.length() > 0.01:
            direction = direction.normalized()
            velocity.x = direction.x * SPEED
            velocity.z = direction.z * SPEED
            rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), delta * 10.0)
        else:
            velocity.x = move_toward(velocity.x, 0, SPEED * delta * 5)
            velocity.z = move_toward(velocity.z, 0, SPEED * delta * 5)
        if not is_on_floor():
            velocity.y -= GRAVITY * delta
        elif Input.is_action_just_pressed("jump"):
            velocity.y = JUMP_VELOCITY
        move_and_slide()
        net_timer += delta
        if net_timer >= 0.05 and multiplayer.multiplayer_peer != null:
            net_timer = 0.0
            rpc_id(1, "receive_position", global_position, rotation.y)
            if multiplayer.is_server():
                rpc("sync_position", global_position, rotation.y)
    else:
        global_position = global_position.lerp(remote_target, min(delta * 12.0, 1.0))
        rotation.y = lerp_angle(rotation.y, remote_yaw, min(delta * 12.0, 1.0))

@rpc("any_peer", "unreliable")
func receive_position(pos: Vector3, yaw: float) -> void:
    if not multiplayer.is_server():
        return
    var sender := multiplayer.get_remote_sender_id()
    var node := get_parent().get_node_or_null("Player_%d" % sender)
    if node != null:
        node.remote_target = pos
        node.remote_yaw = yaw
        rpc("set_remote_position", sender, pos, yaw)

@rpc("authority", "call_remote", "unreliable")
func set_remote_position(peer_id: int, pos: Vector3, yaw: float) -> void:
    var node := get_parent().get_node_or_null("Player_%d" % peer_id)
    if node != null and not node.is_local:
        node.remote_target = pos
        node.remote_yaw = yaw

@rpc("authority", "call_remote", "unreliable")
func sync_position(pos: Vector3, yaw: float) -> void:
    if not is_local:
        remote_target = pos
        remote_yaw = yaw
