extends RefCounted

var id = "ledger"
var requires = []

func start(bus):
	bus.event.connect(record)

func record(topic, payload):
	if topic == "salvage":
		print("Salvage recovered by ", payload)

func stop(bus):
	bus.event.disconnect(record)
