class_name ScrawleeError
extends RefCounted
## Why something was refused. [member code] is stable, check it rather than
## the message: `not_signed_in`, `no_access`, `read_only`, `rule`
## ([code]details.rule[/code] says which), `invalid`, `rate_limited`
## ([member retry_after] in seconds), `quota`, `busy`, `full`, `banned`,
## `unknown_variable`, `unknown_room`, `unknown_message`, `room_full`,
## `not_found`, `offline`, `timeout`, `unavailable`.

var code := "unavailable"
var message := ""
var details: Dictionary = {}
## Seconds to wait, for `rate_limited` (-1 when not given).
var retry_after := -1.0


func _init(c := "unavailable", m := "") -> void:
	code = c
	message = m


static func from_wire(e: Variant) -> ScrawleeError:
	var err := ScrawleeError.new()
	if e is Dictionary:
		err.code = str(e.get("code", "unavailable"))
		err.message = str(e.get("message", err.code))
		if e.get("details") is Dictionary:
			err.details = e.get("details")
		var after: Variant = e.get("retry_after")
		if after is int or after is float:
			err.retry_after = float(after)
	return err


func _to_string() -> String:
	return "%s: %s" % [code, message]
