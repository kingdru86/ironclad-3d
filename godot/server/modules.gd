extends RefCounted
## The 2.5D arena server's plugin bus: registers plugins, starts them in order and relays events.

signal event(topic, payload)
var registry := {}
var active := []

func register(plugin) -> bool:
	if registry.has(plugin.id):
		return false
	registry[plugin.id] = plugin
	return true

func start() -> bool:
	var order = []
	while order.size() < registry.size():
		var before = order.size()
		for id in registry:
			if id not in order and registry[id].requires.all(func(dep): return dep in order):
				order.append(id)
		if before == order.size():
			return false
	for id in order:
		registry[id].start(self)
		active.append(id)
	return true

func stop():
	while active:
		registry[active.pop_back()].stop(self)
