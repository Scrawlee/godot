class_name ScrawleePage
extends RefCounted
## The Scrawl's page on Scrawlee ([code]Scrawlee.page[/code]), changed by
## the game while it runs: colors, layout, its own blocks and buttons, and
## what shows full screen. Scrawlee draws everything from descriptions.
##
## Descriptions are dictionaries with the keys of the package's
## documentation ([url]https://github.com/Scrawlee/SDK#the-page-around-your-scrawl[/url]);
## colors can be a [Color] or CSS text, images are URLs (a file next to the
## exported page, or a `data:` URL).
## [codeblock]
## Scrawlee.page.theme({"background": Color("17324a"), "accent": Color.TOMATO})
## Scrawlee.page.buttons([{"id": "levels", "label": "Choose a level", "icon": "flag"}])
## Scrawlee.page.pressed.connect(func(id): if id == "levels": open_levels())
## [/codeblock]
## Outside a web export nothing happens, and what gives a [ScrawleeResult]
## fails with the code [code]unavailable[/code].

## Full screen opened or closed, or the bar changed; [member state] holds it.
signal changed(state: Dictionary)
## A button or a row of the game was pressed on the page.
signal pressed(id: String)

## [code]inside[/code] (on its Scrawlee page), [code]fullscreen[/code],
## [code]hud[/code] (`scrawlee`, `custom`, `none`) and [code]device[/code]
## (`desktop`, `mobile`).
var state: Dictionary = {"inside": false, "fullscreen": false, "hud": "scrawlee", "device": "desktop"}

var _sdk: Node


func _init(sdk: Node) -> void:
	_sdk = sdk


## Connects and gives [member state]. Every other call connects too.
func ready() -> ScrawleeResult:
	if not _sdk.is_available():
		return ScrawleeResult.success(state)
	var r: ScrawleeResult = await _sdk._call({"op": "page.ready"})
	if r.ok and r.value is Dictionary:
		state = r.value
	return r


## The whole page's colors: [code]background[/code], and optionally
## [code]text[/code], [code]surface[/code], [code]accent[/code] and
## [code]image[/code]. [code]null[/code] goes back to Scrawlee's.
func theme(value: Variant) -> void:
	_change("theme", value)


## Where things go: [code]view[/code] (`default`, `wide`), [code]ratio[/code]
## (such as `4:3`), [code]description[/code] (`side`, `below`, `folded`),
## [code]comments[/code] (`open`, `folded`), [code]actions[/code] (`below`,
## `above`). [code]null[/code] goes back to Scrawlee's.
func layout(value: Variant) -> void:
	_change("layout", value)


## Shows a block, or replaces the one with this name: [code]title[/code],
## [code]place[/code] (`side`, `below`) and [code]content[/code] (a text, a
## part or an array of parts). [code]null[/code] removes it.
func block(name: String, value: Variant) -> void:
	_sdk._post({"op": "page.block", "name": name, "value": _wire(value)})


## The game's buttons, under it: [code]id[/code], [code]label[/code],
## [code]icon[/code], [code]style[/code] (`primary`), [code]disabled[/code].
func buttons(list: Array) -> void:
	_change("buttons", list)


## The bar shown full screen: a description, [code]false[/code] for none, or
## [code]null[/code] for Scrawlee's.
func hud(value: Variant) -> void:
	_change("hud", value)


## A few words before the page's name in the browser tab.
func title(text: String) -> void:
	_change("title", text)


## Everything back to Scrawlee's page.
func reset() -> void:
	_sdk._post({"op": "page.reset"})


## Full screen. Call it from a click or a key press: browsers refuse it
## otherwise (`not_allowed`). [param show_hud] false hides the bar this time.
func fullscreen(show_hud := true) -> ScrawleeResult:
	return await _sdk._call({"op": "page.fullscreen", "hud": show_hud})


func exit_fullscreen() -> ScrawleeResult:
	return await _sdk._call({"op": "page.exit_fullscreen"})


## Opens Scrawlee's share window with this text, after a click or a key press.
func share(text := "") -> ScrawleeResult:
	return await _sdk._call({"op": "page.share", "text": text})


## Shows the comments, after a click or a key press.
func open_comments() -> ScrawleeResult:
	return await _sdk._call({"op": "page.comments"})


## Suggests a like, once per visit and never to someone who already liked.
func suggest_like() -> ScrawleeResult:
	return await _sdk._call({"op": "page.like"})


## A short message at the bottom of the page.
func toast(text: String) -> ScrawleeResult:
	return await _sdk._call({"op": "page.toast", "text": text})


# ------------------------------------------------------------ inside

func _change(what: String, value: Variant) -> void:
	_sdk._post({"op": "page.set", "what": what, "value": _wire(value)})


func _event(ev: String, m: Dictionary) -> void:
	match ev:
		"change":
			if m.get("state") is Dictionary:
				state = m.state
				changed.emit(state)
		"press":
			pressed.emit(str(m.get("id", "")))


## Colors as the package reads them, at any depth.
static func _wire(v: Variant) -> Variant:
	match typeof(v):
		TYPE_COLOR:
			return "#" + (v as Color).to_html(false)
		TYPE_ARRAY:
			return (v as Array).map(_wire)
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[k] = _wire(v[k])
			return d
	return v
