extends RefCounted
const Shell=preload("shell.gd")
const Activity=preload("activity_view.gd")
const Model=preload("activity_model.gd")
var model=Model.new()

func module_enable(manager) -> bool:
	return manager.register_ui("community-dashboard","social.shell",build_shell) and manager.register_ui("community-dashboard","social.activity",build_activity) and manager.register_ui("community-dashboard","social.preferences",build_preferences)

func module_disable(_manager) -> bool:
	model.disconnect_transport()
	return true

func build_shell(context:Dictionary):
	var shell=Shell.new(); shell.context=context; return shell

func build_activity(context:Dictionary):
	model.configure(context)
	var view=Activity.new(); view.context=context; view.model=model; return view

func build_preferences(context:Dictionary):
	model.configure(context)
	var box=VBoxContainer.new()
	var title=Label.new(); title.text="Activity sharing"; box.add_child(title)
	var automatic=CheckBox.new(); automatic.text="Automatically share game milestones"; automatic.button_pressed=model.automatic_sharing; box.add_child(automatic)
	var visibility=OptionButton.new(); visibility.name="SharingVisibility"
	for choice in ["Friends only","Public","Only me"]: visibility.add_item(choice)
	visibility.selected=maxi(Activity.VISIBILITIES.find(model.sharing),0); box.add_child(visibility)
	var save=Button.new(); save.text="SAVE SHARING PREFERENCES"; save.pressed.connect(func(): model.preferences(Activity.VISIBILITIES[visibility.selected],automatic.button_pressed)); box.add_child(save)
	return box
