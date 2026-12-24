extends Node
## The `Scrawlee` autoload: what a Scrawl uses to talk to Scrawlee, through
## the `scrawlee` package of the page the web export runs in. Each part is
## its own object, as in the package: [member cloud] and [member page].
##
## Outside a web export (the editor, a desktop build) nothing connects.

const BridgeJs := preload("res://addons/scrawlee/bridge_js.gd")
const CloudScript := preload("res://addons/scrawlee/cloud.gd")
const PageScript := preload("res://addons/scrawlee/page.gd")

## Cloud data and rooms: values saved and shared through Scrawlee, and people
## connected at the same time.
var cloud: ScrawleeCloud = CloudScript.new(self)
## The Scrawl's page on Scrawlee: its colors, layout, blocks, buttons and
## full screen, changed by the game while it runs.
var page: ScrawleePage = PageScript.new(self)

var _engine: JavaScriptObject
var _callback: JavaScriptObject
var _options := {}
var _next := 1
var _pending := {}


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


# ------------------------------------------------------------ inside

func _exit_tree() -> void:
	# Values and rooms point back at their part: break the cycles on exit.
	cloud._dispose()
	_pending.clear()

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
		return ScrawleeResult.failure("unavailable", "Scrawlee works in a web export only: open the Scrawl on Scrawlee, or use Run in Browser.")
	var id := _next
	_next += 1
	cmd["id"] = id
	var c := _Call.new()
	_pending[id] = c
	_engine.post(JSON.stringify(cmd))
	if c.result == null:
		await c.done
	return c.result


func _post(cmd: Dictionary) -> bool:
	if not _bridge():
		return false
	cmd["id"] = 0
	_engine.post(JSON.stringify(cmd))
	return true


## A number for handles (watches, rooms), unique in this run.
func _handle() -> int:
	var n := _next
	_next += 1
	return n


func _on_js(args: Array) -> void:
	if args.is_empty():
		return
	var m: Variant = _ints(JSON.parse_string(str(args[0])))
	if not m is Dictionary:
		return
	var ev := str(m.get("ev", ""))
	if ev == "result":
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
	elif ev.begins_with("cloud."):
		cloud._event(ev.substr(6), m)
	elif ev.begins_with("page."):
		page._event(ev.substr(5), m)


## JSON gives every number as a float: whole numbers come back as ints, so
## an `int` value reads as an int. A `number` that happens to be whole reads
## as an int too, which GDScript mixes with floats without trouble.
static func _ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			if is_finite(v) and v == floorf(v) and absf(v) <= 9007199254740991.0:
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
