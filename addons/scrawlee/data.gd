class_name ScrawleeData
extends RefCounted
## A value of scrawlee.yml ([code]Scrawlee.cloud.data("name")[/code]). Its scope
## decides whose it is: `shared` (one for everyone), `own` (each person's,
## only them) or `public` (each person's, everyone may read it). A `map` is
## read and written by key, with the [code]_entry[/code] methods.

var name := ""
var _cloud: RefCounted


func _init(cloud: RefCounted, n: String) -> void:
	_cloud = cloud
	name = n


## The value now: yours, or someone else's public value ([param user]: their
## id). A map: one entry with [param key].
func get_value(key := "", user := "") -> ScrawleeResult:
	var o := {}
	if key != "":
		o["key"] = key
	if user != "":
		o["user"] = user
	return await _cloud._call({"op": "get", "name": name, "args": [o] if not o.is_empty() else []})


## Sets the value; resolves once Scrawlee stored it (the value as stored).
func set_value(value: Variant) -> ScrawleeResult:
	return await _write("set", [value])


## A map: sets one entry.
func set_entry(key: String, value: Variant) -> ScrawleeResult:
	return await _write("set", [key, value])


## Adds to a number (negative to take away); the value is the new total.
func add(n: float) -> ScrawleeResult:
	return await _write("add", [n])


## A map: adds to one entry's number.
func add_entry(key: String, n: float) -> ScrawleeResult:
	return await _write("add", [key, n])


## Deletes the value, back to its default.
func delete_value() -> ScrawleeResult:
	return await _write("delete", [])


## A map: deletes one entry.
func delete_entry(key: String) -> ScrawleeResult:
	return await _write("delete", [key])


## A map's entries, sorted by key, 100 at most per page. The value is
## [code]{entries: [{key, value}], next}[/code] ([code]next[/code]: the key to
## pass as [param after], or null).
func entries(after := "", limit := 0, user := "") -> ScrawleeResult:
	var o := {}
	if after != "":
		o["after"] = after
	if limit > 0:
		o["limit"] = limit
	if user != "":
		o["user"] = user
	return await _cloud._call({"op": "entries", "name": name, "options": o})


## A ranked public number ([code]rank[/code] in scrawlee.yml). The value is
## [code]{entries: [{rank, user: {id, name}, value}], me: {rank, value} or null}[/code].
func ranking(limit := 0) -> ScrawleeResult:
	var o := {}
	if limit > 0:
		o["limit"] = limit
	return await _cloud._call({"op": "ranking", "name": name, "options": o})


## Follows the value: [param cb] runs with [code](value, change)[/code] now,
## then on every change anyone makes. A whole map gives its entries (a
## Dictionary) and [code]change[/code] [code]{key, value}[/code]; otherwise
## [code]change[/code] is null.
func watch(cb: Callable, key := "", user := "") -> ScrawleeWatch:
	var o := {}
	if key != "":
		o["key"] = key
	if user != "":
		o["user"] = user
	return _cloud._watch({"name": name, "options": o}, cb)


func _write(op: String, args: Array) -> ScrawleeResult:
	return await _cloud._call({"op": "write", "name": name, "write": op, "args": args})
