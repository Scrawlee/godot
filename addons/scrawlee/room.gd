class_name ScrawleeRoom
extends RefCounted
## People connected to the Scrawl at the same time ([method ScrawleeCloud.join_room]):
## members, typed messages and a shared state, relayed by Scrawlee.

signal member_joined(member: Dictionary)
signal member_left(member: Dictionary)
## A state entry changed (by anyone, you included).
signal state_changed(name: String, value: Variant)
## A message from another member: its type, its data, and who sent it ({id, name}).
signal message(type: String, data: Variant, from: Dictionary)
## Back after a lost connection: [member members] and [member state] may have changed.
signal reset
## A message of yours was refused.
signal room_error(error: ScrawleeError)

var id := ""
var kind := ""
## The invitation code, or "" for a room joined without one.
var code := ""
var max_members := 0
## [code][{id, name}][/code], you included.
var members: Array = []
## You, as the room knows you: [code]{id, name}[/code].
var me: Dictionary = {}
## The room's state as last received (read only: write with [method set_state]).
var state: Dictionary = {}

var _cloud: RefCounted
var _r := 0
var _left := false


func _init(cloud: RefCounted, snapshot: Dictionary) -> void:
	_cloud = cloud
	_load(snapshot)


## Sends a message to everyone else, or to one member ([param to]: their id).
## A refused message arrives on [signal room_error].
func send(type: String, data: Variant = null, to := "") -> void:
	if _left:
		room_error.emit(ScrawleeError.new("not_found", "this room was left"))
		return
	var cmd := {"op": "send", "r": _r, "type": type, "data": data}
	if to != "":
		cmd["to"] = to
	var r: ScrawleeResult = await _cloud._call(cmd)
	if not r.ok:
		room_error.emit(r.error)


func set_state(name: String, value: Variant) -> ScrawleeResult:
	return await _state("set", name, value)


func add_state(name: String, n: float) -> ScrawleeResult:
	return await _state("add", name, n)


func delete_state(name: String) -> ScrawleeResult:
	return await _state("delete", name, null)


func leave() -> void:
	if _left:
		return
	_left = true
	_cloud._forget_room(_r)
	_cloud._post({"op": "leave", "r": _r})


func _state(op: String, name: String, value: Variant) -> ScrawleeResult:
	if _left:
		return ScrawleeResult.failure("not_found", "this room was left")
	return await _cloud._call({"op": "state", "r": _r, "write": op, "name": name, "value": value})


func _load(s: Dictionary) -> void:
	_r = int(s.get("r", 0))
	id = str(s.get("id", ""))
	kind = str(s.get("kind", ""))
	code = str(s.get("code")) if s.get("code") != null else ""
	max_members = int(s.get("max_members", 0))
	members = s.get("members", [])
	me = s.get("me", {})
	state = s.get("state", {})


func _event(m: Dictionary) -> void:
	match m.get("event"):
		"join":
			members = m.get("members", members)
			member_joined.emit(m.get("member", {}))
		"leave":
			members = m.get("members", members)
			member_left.emit(m.get("member", {}))
		"state":
			var n := str(m.get("name"))
			state[n] = m.get("value")
			state_changed.emit(n, m.get("value"))
		"message":
			var from: Variant = m.get("from")
			message.emit(str(m.get("type")), m.get("data"), from if from is Dictionary else {})
		"reset":
			if m.get("room") is Dictionary:
				_load(m.get("room"))
			reset.emit()
		"error":
			room_error.emit(ScrawleeError.from_wire(m.get("error")))
