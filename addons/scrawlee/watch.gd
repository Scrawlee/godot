class_name ScrawleeWatch
extends RefCounted
## A value being followed ([method ScrawleeData.watch]): [method stop] ends it.

var _cloud: RefCounted
var _w := 0


func _init(cloud: RefCounted, w: int) -> void:
	_cloud = cloud
	_w = w


func stop() -> void:
	if _cloud != null:
		_cloud._unwatch(_w)
		_cloud = null
