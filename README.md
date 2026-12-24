# Scrawlee SDK for Godot

Talk to [Scrawlee](https://www.scrawlee.com) from a Godot 4 game published there. It is the [Scrawlee SDK](https://github.com/Scrawlee/SDK) for Godot: each part of the SDK is its own object under the `Scrawlee` autoload. Today: **`Scrawlee.cloud`**, values saved and shared through Scrawlee, and rooms, people connected at the same time; and **`Scrawlee.page`**, the page around your game, changed while it runs. More will come next to them.

It works in **web exports**: the addon loads the SDK's `scrawlee` package in the exported page and talks to it, so everything the package documents applies (for cloud data: the same `scrawlee.yml`, rules, errors and modes).

## Install

1. Copy `addons/scrawlee` into your project's `addons/` folder.
2. Project, Project Settings, Plugins: enable **Scrawlee SDK**. This adds the `Scrawlee` autoload.
3. For cloud data: put a `scrawlee.yml` at the root of your project (`res://scrawlee.yml`), declaring your data and rooms: see [the package's documentation](https://github.com/Scrawlee/SDK#declare-your-data-scrawleeyml). The addon copies it next to the exported page.
4. Project, Export, Web: turn **Thread Support** off. Scrawlee's player has no cross-origin isolation, so threaded web exports do not start there.

Godot 4.3 or newer.

## Try it

Use **Run in Browser** (the remote debug button with the Web preset): Godot serves the export on `localhost`, where cloud data runs in its local mode. Data stays in that browser, each tab is another person (open two to try a room), the rules of your `scrawlee.yml` apply, and a small panel stands in for Scrawlee's consent panel.

In the editor or a desktop build nothing connects: `Scrawlee.cloud.ready()` gives the mode `unavailable` and every other call fails with the code `unavailable`.

## The page around your game

Colors, layout, your own blocks and buttons, and what shows full screen. No file to write and no sign-in; Scrawlee draws it from your descriptions.

```gdscript
func _ready() -> void:
	Scrawlee.page.theme({"background": Color("17324a"), "accent": Color("ff6547")})
	Scrawlee.page.layout({"view": "wide", "description": "folded"})
	Scrawlee.page.block("scores", {
		"title": "Best scores",
		"content": {"type": "list", "numbered": true, "items": [{"label": "Kenji", "value": 48}]},
	})
	Scrawlee.page.buttons([{"id": "levels", "label": "Choose a level", "icon": "flag"}])
	Scrawlee.page.hud({   # the bar shown full screen; false: none
		"left": [{"type": "text", "text": "Level 3", "style": "badge"}, {"type": "meter", "value": 2, "max": 3, "icon": "heart"}],
		"right": [{"type": "button", "id": "pause", "label": "Pause", "icon": "pause"}],
		"like": true,
	})
	Scrawlee.page.pressed.connect(func(id): print(id, " pressed"))
	Scrawlee.page.changed.connect(func(state): print(state.fullscreen))

func _on_play_pressed() -> void:
	await Scrawlee.page.fullscreen()   # from a click or a key press
```

The dictionaries take the keys of [the package's documentation](https://github.com/Scrawlee/SDK#the-page-around-your-scrawl), with an `id` instead of `onPress`. Images are URLs: a file you put next to the exported page, or a `data:` URL. It shows on the game's Scrawlee page only: elsewhere, only full screen works.

| Package (JavaScript) | Godot |
|---|---|
| `page.theme()`, `layout()`, `block()`, `buttons()`, `hud()`, `title()`, `reset()` | the same on `Scrawlee.page` |
| `page.fullscreen({hud})`, `page.exitFullscreen()` | `fullscreen(show_hud)`, `exit_fullscreen()` |
| `page.share({text})`, `page.openComments()` | `share(text)`, `open_comments()` |
| `page.suggestLike()`, `page.toast(text)` | `suggest_like()`, `toast(text)` |
| `page.state`, `page.on('change' \| 'press')` | `state`, signals `changed` and `pressed` |

## Cloud data

Every call is a coroutine that gives a `ScrawleeResult`: `ok`, `value`, and `error` (a `ScrawleeError` with a stable `code`) when refused.

```gdscript
func _ready() -> void:
	var me: Dictionary = (await Scrawlee.cloud.ready()).value
	# {mode, inside, signedIn, user: {id, name} or null, access, config}

	var best := Scrawlee.cloud.data("best")
	var r := await best.set_value(1200)
	if not r.ok and r.error.code == "rule":
		print("not a new best")

	var watch := best.watch(func(value, _change): $Label.text = str(value))
	# watch.stop() to stop following it

	await Scrawlee.cloud.data("visits").add(1)
	await Scrawlee.cloud.data("grid").set_entry("3,4", "x")
	var top := await best.ranking(10)   # {entries: [{rank, user, value}], me}
```

The first write opens Scrawlee's consent panel. To open it at a moment you choose, call `await Scrawlee.cloud.ask()`.

### Names

| Package (JavaScript) | Godot |
|---|---|
| `cloud.ready()` | `Scrawlee.cloud.ready()` |
| `cloud.ask()` | `Scrawlee.cloud.ask()` |
| `cloud.data(name)` | `Scrawlee.cloud.data(name)` |
| `data.get()`, `data.get({key, user})` | `get_value()`, `get_value(key, user)` |
| `data.set(v)`, `data.set(key, v)` | `set_value(v)`, `set_entry(key, v)` |
| `data.add(n)`, `data.add(key, n)` | `add(n)`, `add_entry(key, n)` |
| `data.delete()`, `data.delete(key)` | `delete_value()`, `delete_entry(key)` |
| `data.entries({after, limit, user})` | `entries(after, limit, user)` |
| `data.ranking({limit})` | `ranking(limit)` |
| `data.watch(cb, {key, user})` | `watch(cb, key, user)` (gives a `ScrawleeWatch`) |
| `cloud.on('status' \| 'access' \| 'erased' \| 'error')` | signals of `Scrawlee.cloud`: `status_changed`, `access_changed`, `erased`, `error` |
| `cloud.resetLocalData()` | `Scrawlee.cloud.reset_local_data()` |

Values are numbers, `bool`, `String`, `Dictionary` and `Array`. Whole numbers come back as `int`.

### Rooms

```gdscript
var room: ScrawleeRoom = (await Scrawlee.cloud.join_room("match")).value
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

## Options

`Scrawlee.configure({...})`, before any other call: `mode` (`"local"` forces the cloud's local mode), `config` (the `scrawlee.yml` text to use in that mode), `timeout`, `site`, `scrawl`, `sdk` (where to load the package from).

## Terms

Read Scrawlee's terms: a Scrawl must not let people send each other hurtful, hateful or sexual content, harassment or contact details (a free chat is the example of what is not allowed), and may require signing in only if it cannot work without it.

## Development

`addons/scrawlee/bridge_js.gd` is generated from the package's repository: change `engines/bridge.js` there, then run `npm run engines` with this repository checked out next to it.

`GODOT=/path/to/godot node test/run.mjs` exports `test/` for the web and runs it in two Chromium tabs (needs Godot's web export templates and Playwright).

## License

MIT
