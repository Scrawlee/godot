class_name ScrawleeResult
extends RefCounted
## What every Scrawlee call gives: [member ok] and [member value], or the
## [member error] that refused it.

var ok := false
var value: Variant = null
var error: ScrawleeError


static func success(v: Variant) -> ScrawleeResult:
	var r := ScrawleeResult.new()
	r.ok = true
	r.value = v
	return r


static func failure(code: String, message: String) -> ScrawleeResult:
	var r := ScrawleeResult.new()
	r.error = ScrawleeError.new(code, message)
	return r


static func from_wire(e: Variant) -> ScrawleeResult:
	var r := ScrawleeResult.new()
	r.error = ScrawleeError.from_wire(e)
	return r
