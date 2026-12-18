extends RefCounted
## Messenger part "reports": report a message from a private chat. It adds a reason picker
## and REPORT LAST under each chat window and shows the server's answer there. The staff
## review queue is the staff console's; this part only sends the report.
## Without this part chat windows have no report controls.

const MessengerHub = preload("res://modules/messenger/provider.gd")
const ID := "messenger-reports"
## What the reporter can pick as the reason. The chosen text is saved with the report.
const REPORT_REASONS := ["Harassment", "Spam", "Scam or phishing", "Inappropriate content", "Other"]


## Joins the messenger. Does nothing when the messenger is off.
func module_enable(_manager) -> bool:
	var hub = MessengerHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the messenger. Chat windows opened from now on have no report controls.
func module_disable(_manager) -> bool:
	var hub = MessengerHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true


## Adds the reason picker and REPORT LAST to a new chat window.
func messenger_chat_tools(window, desktop) -> void:
	var picker := OptionButton.new()
	for reason in REPORT_REASONS:
		picker.add_item(reason)
	window.tools.add_child(picker)
	window.tools.add_child(window.style.button("REPORT LAST", report_last.bind(window, picker, desktop)))


## The answer to a report, shown in every open chat window.
func messenger_reply(result: Dictionary, desktop) -> void:
	if str(result.get("path", "")) == "/v1/messages/report":
		desktop.notice_chats("Report sent. A moderator can review it." if result.get("ok", false) else str(result.get("message", "The report was not sent.")))


## Reports the newest message from the other player that still exists, with the reason chosen
## in the picker. The answer arrives later as a reply.
func report_last(window, picker: OptionButton, desktop) -> void:
	var message: Dictionary = window.newest_from_peer()
	if message.is_empty():
		window.show_notice("There is no message from %s to report." % window.peer)
		return
	desktop.app.remote_auth.report_chat_message(window.peer, int(message.get("id", 0)), REPORT_REASONS[picker.selected])
	window.show_notice("Sending report…")
