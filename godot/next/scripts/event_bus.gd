class_name IroncladEventBus
extends RefCounted

signal published(topic:String, payload:Dictionary)

func publish(topic:String, payload:Dictionary = {}):
	if topic.strip_edges().is_empty():
		return
	published.emit(topic, payload)
