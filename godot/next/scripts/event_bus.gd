class_name IroncladEventBus
extends RefCounted
## The event bus: modules publish topics with a payload; anyone may listen to `published`.

signal published(topic:String, payload:Dictionary)

func publish(topic:String, payload:Dictionary = {}):
	if topic.strip_edges().is_empty():
		return
	published.emit(topic, payload)
