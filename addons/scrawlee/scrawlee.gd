extends Node
## The `Scrawlee` autoload: cloud data and rooms, through the `scrawlee`
## package of the page the web export runs in.
##
## Every call is a coroutine that gives a [ScrawleeResult]:
## [codeblock]
## var r := await Scrawlee.data("best").set_value(1200)
## if not r.ok and r.error.code == "rule":
##     print("not a new best")
## [/codeblock]
## Outside a web export (the editor, a desktop build) nothing connects:
## [method start] gives the mode [code]unavailable[/code] and every other call
## fails with the code [code]unavailable[/code].

## `online`, `offline` (reconnecting by itself), `read-only`, `unavailable`.
signal status_changed(status: String)
## The person changed their choices; [member me] holds them.
signal access_changed(me: Dictionary)
## The person erased their data in this Scrawl.
signal erased
## An error that answers no call (a refused room message, a watch that failed).
signal cloud_error(error: ScrawleeError)

const BridgeJs := preload("res://addons/scrawlee/bridge_js.gd")
const ScrawleeDataScript := preload("res://addons/scrawlee/data.gd")
const ScrawleeRoomScript := preload("res://addons/scrawlee/room.gd")
const ScrawleeWatchScript := preload("res://addons/scrawlee/watch.gd")
const _MAX_SAFE := 9007199254740991.0

## What [method start] gave, kept up to date: [code]mode[/code]
## (`scrawlee`, `outside`, `local`, `unavailable`), [code]inside[/code],
## [code]signedIn[/code], [code]user[/code] ([code]{id, name}[/code] or
## [code]null[/code]), [code]access[/code] (`write`, `read`, `none` or
## [code]null[/code]) and [code]config[/code] (the checked scrawlee.yml).
var me: Dictionary = {}
var status: String = "connecting"

var _engine: JavaScriptObject
var _callback: JavaScriptObject
var _options := {}
var _next := 1
var _pending := {}
var _watches := {}
var _rooms := {}
var _data := {}


class _Call:
	extends RefCounted
	signal done(result: ScrawleeResult)
	var result: ScrawleeResult


## Changes how the package connects, before any other call. Keys:
## [code]mode[/code] (`auto` or `local`), [code]site[/code],
## [code]scrawl[/code], [code]config[/code] (local mode: the scrawlee.yml text),
## [code]timeout[/code], [code]sdk[/code] (where to load the package from).
func configure(options: Dictionary) -> void:
	if _engine != null:
		push_error("Scrawlee.configure() must come before the first call")
		return
	_options = options.duplicate(true)


## True in a web export, where the package can run.
func is_available() -> bool:
	return OS.has_feature("web")


## Who is here and what they allowed ([member me]). Connects on the first
## call; never opens a panel by itself.
func start() -> ScrawleeResult:
	if not is_available():
		me = {"mode": "unavailable", "inside": false, "signedIn": false, "user": null, "access": null, "config": null}
		_set_status("unavailable")
		return ScrawleeResult.success(me)
	var r := await _call({"op": "ready"})
	if r.ok and r.value is Dictionary:
		me = r.value
	return r


## Opens Scrawlee's consent panel now (writing opens it by itself the first time).
func ask() -> ScrawleeResult:
	var r := await _call({"op": "ask"})
	if r.ok and r.value is Dictionary:
		me = r.value
	return r


## A value declared under [code]cloud.data[/code] in scrawlee.yml.
func data(name: String) -> ScrawleeData:
	if not _data.has(name):
		_data[name] = ScrawleeDataScript.new(self, name)
	return _data[name]


## Joins a room of a kind declared under [code]cloud.rooms[/code]: one with
## space left, or the one [param code] names. The result's value is a [ScrawleeRoom].
func join_room(kind: String, code := "") -> ScrawleeResult:
	var cmd := {"op": "join", "kind": kind}
	if code != "":
		cmd["code"] = code
	var r := await _call(cmd)
	if not r.ok:
		return r
	var room: ScrawleeRoom = ScrawleeRoomScript.new(self, r.value)
	_rooms[room._r] = room
	return ScrawleeResult.success(room)


## Local mode only: erases what every tab stored.
func reset_local_data() -> ScrawleeResult:
	return await _call({"op": "reset_local"})


# ------------------------------------------------------------ inside

func _bridge() -> bool:
	if _engine != null:
		return true
	if not is_available():
		return false
	JavaScriptBridge.eval(BridgeJs.SOURCE, true)
	_engine = JavaScriptBridge.get_interface("__scrawleeEngine")
	if _engine == null:
		return false
	_callback = JavaScriptBridge.create_callback(_on_js)
	_engine.start(_callback)
	if not _options.is_empty():
		_engine.post(JSON.stringify({"id": 0, "op": "configure", "options": _options}))
	return true


func _call(cmd: Dictionary) -> ScrawleeResult:
	if not _bridge():
		return ScrawleeResult.failure("unavailable", "Cloud data works in a web export only: open the Scrawl on Scrawlee, or use Run in Browser.")
	var id := _next
	_next += 1
	cmd["id"] = id
	var c := _Call.new()
	_pending[id] = c
	_engine.post(JSON.stringify(cmd))
	if c.result == null:
		await c.done
	return c.result


func _post(cmd: Dictionary) -> void:
	if _bridge():
		cmd["id"] = 0
		_engine.post(JSON.stringify(cmd))


func _watch(cmd: Dictionary, cb: Callable) -> ScrawleeWatch:
	var w := _next
	_next += 1
	var watch: ScrawleeWatch = ScrawleeWatchScript.new(self, w)
	if not _bridge():
		cloud_error.emit(ScrawleeError.new("unavailable", "Cloud data works in a web export only."))
		return watch
	_watches[w] = cb
	cmd["op"] = "watch"
	cmd["w"] = w
	_post(cmd)
	return watch


func _unwatch(w: int) -> void:
	if _watches.erase(w):
		_post({"op": "unwatch", "w": w})


func _forget_room(r: int) -> void:
	_rooms.erase(r)


func _set_status(s: String) -> void:
	if status == s:
		return
	status = s
	status_changed.emit(s)


func _on_js(args: Array) -> void:
	if args.is_empty():
		return
	var m: Variant = _ints(JSON.parse_string(str(args[0])))
	if not m is Dictionary:
		return
	match m.get("ev"):
		"result":
			var id := int(m.get("id", 0))
			var c: _Call = _pending.get(id)
			if c == null:
				return
			_pending.erase(id)
			if m.get("ok"):
				c.result = ScrawleeResult.success(m.get("value"))
			else:
				c.result = ScrawleeResult.from_wire(m.get("error"))
			c.done.emit(c.result)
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
			cloud_error.emit(ScrawleeError.from_wire(m.get("error")))


## JSON gives every number as a float: whole numbers come back as ints, so
## an `int` variable reads as an int. A `number` that happens to be whole
## reads as an int too, which GDScript mixes with floats without trouble.
static func _ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			if is_finite(v) and v == floorf(v) and absf(v) <= _MAX_SAFE:
				return int(v)
			return v
		TYPE_ARRAY:
			var a: Array = []
			for x in v:
				a.append(_ints(x))
			return a
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[k] = _ints(v[k])
			return d
	return v
