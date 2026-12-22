# Guild chat client (`guild-chat` 0.1.0)

The CHAT tab of the Guild panel: the latest 40 lines and a box with SEND. Incoming lines are also
published as `chat.line` on the `Guild` channel so the HUD chat shows them. Uses only the
panel's contracts (`guild.tab.chat`, `guild.message`, `guild.send`).
