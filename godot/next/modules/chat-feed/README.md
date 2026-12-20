# chat-feed (client) 0.1.0

A chat log that stays almost invisible and lights up when a new line arrives, bottom-left above
the action bar. It holds the last six lines.

- Send a line from any module: event bus topic `chat.line`, payload `{"channel": "World", "text": "..."}`.
  Channels `World`, `System`, `Party` and `Combat` have colours; others are plain.
- At rest the text is about 15% visible with no background. A new line shows fully for 6 seconds,
  then fades over 2 seconds.
- Display only. There is no server world chat yet; this is where it will show when it exists.
- Test: `godot/next/tests/chat_feed_test.gd`.
