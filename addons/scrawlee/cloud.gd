class_name ScrawleeCloud
extends RefCounted
## Cloud data and rooms ([code]Scrawlee.cloud[/code]): values saved and
## shared through Scrawlee, and people connected at the same time.
##
## Every call is a coroutine that gives a [ScrawleeResult]:
## [codeblock]
## var r := await Scrawlee.cloud.data("best").set_value(1200)
## if not r.ok and r.error.code == "rule":
##     print("not a new best")
## [/codeblock]
## Outside a web export, [method ready] gives the mode [code]unavailable[/code]
## and every other call fails with the code [code]unavailable[/code].

## `online`, `offline` (reconnecting by itself), `read-only`, `unavailable`.
signal status_changed(status: String)
## The person changed their choices; [member me] holds them.
signal access_changed(me: Dictionary)
## The person erased their data in this Scrawl.
signal erased
## An error that answers no call (a refused room message, a watch that failed).
signal error(err: ScrawleeError)

const DataScript := preload("res://addons/scrawlee/data.gd")
const RoomScript := preload("res://addons/scrawlee/room.gd")
const WatchScript := preload("res://addons/scrawlee/watch.gd")

## What [method ready] gave, kept up to date: [code]mode[/code]
## (`scrawlee`, `outside`, `local`, `unavailable`), [code]inside[/code],
## [code]signedIn[/code], [code]user[/code] ([code]{id, name}[/code] or
## [code]null[/code]), [code]access[/code] (`write`, `read`, `none` or
## [code]null[/code]) and [code]config[/code] (the checked scrawlee.yml).
var me: Dictionary = {}
var status: String = "connecting"

var _sdk: Node
var _watches := {}
var _rooms := {}
var _data := {}


func _init(sdk: Node) -> void:
	_sdk = sdk


## Who is here and what they allowed ([member me]). Connects on the first
## call; never opens a panel by itself.
func ready() -> ScrawleeResult:
	if not _sdk.is_available():
		me = {"mode": "unavailable", "inside": false, "signedIn": false, "user": null, "access": null, "config": null}
		_set_status("unavailable")
		return ScrawleeResult.success(me)
	var r: ScrawleeResult = await _call({"op": "ready"})
	if r.ok and r.value is Dictionary:
		me = r.value
	return r


## Opens Scrawlee's consent panel now (writing opens it by itself the first time).
func ask() -> ScrawleeResult:
	var r: ScrawleeResult = await _call({"op": "ask"})
	if r.ok and r.value is Dictionary:
		me = r.value
	return r


## A value declared under [code]cloud.data[/code] in scrawlee.yml.
func data(name: String) -> ScrawleeData:
	if not _data.has(name):
		_data[name] = DataScript.new(self, name)
	return _data[name]


## Joins a room of a kind declared under [code]cloud.rooms[/code]: one with
## space left, or the one [param code] names. The result's value is a [ScrawleeRoom].
func join_room(kind: String, code := "") -> ScrawleeResult:
	var cmd := {"op": "join", "kind": kind}
	if code != "":
		cmd["code"] = code
	var r: ScrawleeResult = await _call(cmd)
	if not r.ok:
		return r
	var room: ScrawleeRoom = RoomScript.new(self, r.value)
	_rooms[room._r] = room
	return ScrawleeResult.success(room)


## Local mode only: erases what every tab stored.
func reset_local_data() -> ScrawleeResult:
	return await _call({"op": "reset_local"})


# ------------------------------------------------------------ inside

func _call(cmd: Dictionary) -> ScrawleeResult:
	cmd["op"] = "cloud." + str(cmd["op"])
	return await _sdk._call(cmd)


func _post(cmd: Dictionary) -> void:
	cmd["op"] = "cloud." + str(cmd["op"])
	_sdk._post(cmd)


func _watch(cmd: Dictionary, cb: Callable) -> ScrawleeWatch:
	var w: int = _sdk._handle()
	var watch: ScrawleeWatch = WatchScript.new(self, w)
	cmd["op"] = "watch"
	cmd["w"] = w
	_watches[w] = cb
	_post(cmd)
	if not _sdk.is_available():
		_watches.erase(w)
		error.emit(ScrawleeError.new("unavailable", "Scrawlee works in a web export only."))
	return watch


func _unwatch(w: int) -> void:
	if _watches.erase(w):
		_post({"op": "unwatch", "w": w})


func _forget_room(r: int) -> void:
	_rooms.erase(r)


func _dispose() -> void:
	_data.clear()
	_rooms.clear()
	_watches.clear()


func _set_status(s: String) -> void:
	if status == s:
		return
	status = s
	status_changed.emit(s)


func _event(ev: String, m: Dictionary) -> void:
	match ev:
		"watch":
			var cb: Callable = _watches.get(int(m.get("w", 0)), Callable())
			if cb.is_valid():
				cb.call(m.get("value"), m.get("change"))
		"room":
			var room: ScrawleeRoom = _rooms.get(int(m.get("r", 0)))
			if room != null:
				room._event(m)
		"status":
			_set_status(str(m.get("status")))
		"access":
			if m.get("me") is Dictionary:
				me = m.get("me")
			access_changed.emit(me)
		"erased":
			erased.emit()
		"error":
			error.emit(ScrawleeError.from_wire(m.get("error")))
