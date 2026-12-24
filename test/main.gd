# The scene test/run.mjs exports and runs in two tabs ("a" and "b"),
# against the local mode of the built package, and in a page that stands in
# for the Scrawl's ("page"). Each check prints
# "SCRAWLEE_TEST <name> ok|FAIL <details>".

extends Node

var _role := "a"


func _log(name: String, ok: bool, extra: Variant = "") -> void:
	print("SCRAWLEE_TEST %s %s %s" % [name, "ok" if ok else "FAIL", str(extra)])


func _ready() -> void:
	if OS.has_feature("web"):
		_role = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('role') || 'a'"))
		var options := {"sdk": "/sdk/v1.js"}
		if _role == "page":
			options["site"] = str(JavaScriptBridge.eval("location.origin"))
		Scrawlee.configure(options)
	if _role == "page":
		await _role_page()
		_log("done", true)
		return
	var r := await Scrawlee.cloud.ready()
	_log("start", r.ok, r.value.get("mode") if r.ok else r.error)
	if not OS.has_feature("web"):
		r = await Scrawlee.cloud.data("counter").add(1)
		_log("unavailable", not r.ok and r.error.code == "unavailable", r.error)
		Scrawlee.page.theme({"background": Color.RED})
		r = await Scrawlee.page.toast("x")
		_log("page_unavailable", not r.ok and r.error.code == "unavailable", r.error)
		get_tree().quit()
		return
	if _role == "b":
		await _role_b()
	else:
		await _role_a()
	_log("done", true)


func _role_b() -> void:
	var r := await Scrawlee.cloud.join_room("match", "friends-42")
	_log("b_join", r.ok, r.error if not r.ok else r.value.members.size())
	var room: ScrawleeRoom = r.value
	var got: Array = await room.message
	_log("b_message", got[0] == "update" and got[1].a == 1 and typeof(got[1].a) == TYPE_INT and got[1].b == 2.5 and got[2].has("id"), got)
	room.send("update", {"a": 7, "b": 0.5})


# In a stand-in for the Scrawl page (test/run.mjs), which answers and presses.
func _role_page() -> void:
	var page := Scrawlee.page
	var presses := []
	page.pressed.connect(func(id): presses.append(id))
	var r := await page.ready()
	_log("page_ready", r.ok and r.value.inside == true and page.state.device == "desktop", r.value)
	page.theme({"background": Color("17324a"), "accent": "tomato"})
	page.layout({"view": "wide"})
	page.block("scores", {"title": "Scores", "content": [{"type": "list", "items": [{"id": "me", "label": "Lucas", "value": 37}]}]})
	page.buttons([{"id": "levels", "label": "Levels"}])
	page.hud(false)
	page.title("Your turn")
	var s: Dictionary = await page.changed
	_log("page_changed", s.fullscreen == true and s.hud == "none", s)
	_log("page_pressed", presses == ["levels", "me"], presses)
	r = await page.fullscreen(false)
	_log("page_fullscreen", r.ok, r.error)
	r = await page.share("hello")
	_log("page_refused", not r.ok and r.error.code == "not_allowed", r.error)


func _role_a() -> void:
	var seen := []
	var counter := Scrawlee.cloud.data("counter")
	var w := counter.watch(func(v, _c): seen.append(v))
	var r := await counter.add(1)
	_log("add", r.ok and r.value == 1 and typeof(r.value) == TYPE_INT, r.error if not r.ok else r.value)
	_log("access", Scrawlee.cloud.me.get("access") == "write", Scrawlee.cloud.me.get("access"))
	r = await counter.add(2)
	_log("step_max", not r.ok and r.error.code == "rule" and r.error.details.get("rule") == "step_max", r.error)
	await get_tree().create_timer(0.3).timeout
	_log("watch", seen.has(1), seen)
	w.stop()

	var grid := Scrawlee.cloud.data("grid")
	r = await grid.set_entry("1,2", "x")
	_log("set_entry", r.ok and r.value == "x", r.error)
	r = await grid.set_entry("1,2", "q")
	_log("invalid", not r.ok and r.error.code == "invalid", r.error)
	r = await grid.get_value("1,2")
	_log("get_entry", r.ok and r.value == "x", r.value)
	r = await grid.entries()
	_log("entries", r.ok and r.value.entries.size() == 1 and r.value.entries[0].key == "1,2" and r.value.next == null, r.value)
	r = await grid.delete_entry("1,2")
	_log("delete_entry", r.ok, r.error)

	r = await Scrawlee.cloud.data("profile").set_value({"level": 3, "items": ["a", "b"]})
	_log("set_object", r.ok and r.value.level == 3 and typeof(r.value.level) == TYPE_INT and r.value.items == ["a", "b"], r.value)
	r = await Scrawlee.cloud.data("profile").get_value()
	_log("get_object", r.ok and r.value.items.size() == 2, r.value)

	r = await Scrawlee.cloud.data("score").set_value(50.5)
	_log("set_number", r.ok and is_equal_approx(r.value, 50.5), r.value)
	r = await Scrawlee.cloud.data("score").ranking(10)
	_log("ranking", r.ok and r.value.entries.size() == 1 and r.value.me.rank == 1, r.value)
	r = await Scrawlee.cloud.data("score").set_value(10)
	_log("increase", not r.ok and r.error.details.get("rule") == "increase", r.error)
	r = await Scrawlee.cloud.data("nope").get_value()
	_log("unknown", not r.ok and r.error.code == "unknown_variable", r.error)

	r = await Scrawlee.cloud.join_room("match", "friends-42")
	_log("a_join", r.ok, r.error)
	var room: ScrawleeRoom = r.value
	_log("room_fields", room.code == "friends-42" and room.max_members == 4 and room.state.get("phase") == 0, [room.code, room.max_members, room.state])
	r = await room.set_state("phase", 2)
	_log("set_state", r.ok and room.state.get("phase") == 2, room.state)
	r = await room.set_state("phase", 11)
	_log("state_invalid", not r.ok and r.error.code == "invalid", r.error)
	print("SCRAWLEE_TEST waiting_for_b")
	if room.members.size() < 2:
		await room.member_joined
	_log("member_joined", room.members.size() == 2, room.members)
	room.send("update", {"a": 1, "b": 2.5})
	var got: Array = await room.message
	_log("a_message", got[0] == "update" and got[1].a == 7, got)
	room.send("nope")
	var err: ScrawleeError = await room.room_error
	_log("room_error", err.code == "unknown_message", err)
	room.leave()
	r = await room.set_state("phase", 1)
	_log("left", not r.ok and r.error.code == "not_found", r.error)
