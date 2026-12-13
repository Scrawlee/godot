# Scrawlee SDK for Godot

Cloud data and rooms for Godot 4 games published on [Scrawlee](https://www.scrawlee.com): values saved and shared through Scrawlee, and people connected at the same time. No server to run, no keys.

It works in **web exports**: the addon loads the [`scrawlee` package](https://github.com/Scrawlee/SDK) in the exported page and talks to it, so everything the package documents applies (the same `scrawlee.yml`, rules, errors and modes).

## Install

1. Copy `addons/scrawlee` into your project's `addons/` folder.
2. Project, Project Settings, Plugins: enable **Scrawlee SDK**. This adds the `Scrawlee` autoload.
3. Put a `scrawlee.yml` at the root of your project (`res://scrawlee.yml`), declaring your data and rooms: see [the package's documentation](https://github.com/Scrawlee/SDK#declare-your-data-scrawleeyml). The addon copies it next to the exported page.
4. Project, Export, Web: turn **Thread Support** off. Scrawlee's player has no cross-origin isolation, so threaded web exports do not start there.

Godot 4.3 or newer.

## Try it

Use **Run in Browser** (the remote debug button with the Web preset): Godot serves the export on `localhost`, where the package runs its local mode. Data stays in that browser, each tab is another person (open two to try a room), the rules of your `scrawlee.yml` apply, and a small panel stands in for Scrawlee's consent panel.

In the editor or a desktop build nothing connects: `Scrawlee.start()` gives the mode `unavailable` and every other call fails with the code `unavailable`.

## Use

Every call is a coroutine that gives a `ScrawleeResult`: `ok`, `value`, and `error` (a `ScrawleeError` with a stable `code`) when refused.

```gdscript
func _ready() -> void:
	var me: Dictionary = (await Scrawlee.start()).value
	# {mode, inside, signedIn, user: {id, name} or null, access, config}

	var best := Scrawlee.data("best")
	var r := await best.set_value(1200)
	if not r.ok and r.error.code == "rule":
		print("not a new best")

	var watch := best.watch(func(value, _change): $Label.text = str(value))
	# watch.stop() to stop following it

	await Scrawlee.data("visits").add(1)
	await Scrawlee.data("grid").set_entry("3,4", "x")
	var top := await best.ranking(10)   # {entries: [{rank, user, value}], me}
```

The first write opens Scrawlee's consent panel. To open it at a moment you choose, call `await Scrawlee.ask()`.

### Values

| Package (JavaScript) | Godot |
|---|---|
| `cloud.ready()` | `Scrawlee.start()` |
| `cloud.ask()` | `Scrawlee.ask()` |
| `data.get()`, `data.get({key, user})` | `get_value()`, `get_value(key, user)` |
| `data.set(v)`, `data.set(key, v)` | `set_value(v)`, `set_entry(key, v)` |
| `data.add(n)`, `data.add(key, n)` | `add(n)`, `add_entry(key, n)` |
| `data.delete()`, `data.delete(key)` | `delete_value()`, `delete_entry(key)` |
| `data.entries({after, limit, user})` | `entries(after, limit, user)` |
| `data.ranking({limit})` | `ranking(limit)` |
| `data.watch(cb, {key, user})` | `watch(cb, key, user)` (gives a `ScrawleeWatch`) |
| `cloud.on('status' \| 'access' \| 'erased' \| 'error')` | signals `status_changed`, `access_changed`, `erased`, `cloud_error` |
| `cloud.resetLocalData()` | `Scrawlee.reset_local_data()` |

Values are numbers, `bool`, `String`, `Dictionary` and `Array`. Whole numbers come back as `int`.

### Rooms

```gdscript
var room: ScrawleeRoom = (await Scrawlee.join_room("match")).value
# or join_room("match", "friends-42"): the room this code names

room.member_joined.connect(func(member): print(member.name, " joined"))
room.message.connect(func(type, data, from): print(type, data, from.id))
room.state_changed.connect(func(name, value): print(name, value))
room.room_error.connect(func(error): print(error))

room.send("move", {"x": 1, "y": 2})                  # to everyone else
room.send("move", {"x": 1, "y": 2}, other_member_id) # to one member
await room.set_state("turn", 2)
room.leave()
```

`room.members`, `room.me`, `room.state`, `room.code` and `room.max_members` stay up to date. After a lost connection the package rejoins by itself and the room emits `reset`.

### Errors

`error.code` is one of `not_signed_in`, `no_access`, `read_only`, `rule` (`error.details.rule` says which), `invalid`, `rate_limited` (`error.retry_after` in seconds), `quota`, `busy`, `full`, `banned`, `unknown_variable`, `unknown_room`, `unknown_message`, `room_full`, `not_found`, `offline`, `timeout`, `unavailable`.

### Options

`Scrawlee.configure({...})`, before any other call: `mode` (`"local"` forces the local mode), `config` (the `scrawlee.yml` text to use in the local mode), `timeout`, `site`, `scrawl`, `sdk` (where to load the package from).

## Rules

Read Scrawlee's terms: a Scrawl must not let people send each other hurtful, hateful or sexual content, harassment or contact details (a free chat is the example of what is not allowed), and may require signing in only if it cannot work without it.

## Development

`addons/scrawlee/bridge_js.gd` is generated from the package's repository: change `engines/bridge.js` there, then run `npm run engines` with this repository checked out next to it.

`GODOT=/path/to/godot node test/run.mjs` exports `test/` for the web and runs it in two Chromium tabs (needs Godot's web export templates and Playwright).

## License

MIT
