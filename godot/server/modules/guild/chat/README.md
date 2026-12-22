# Guild chat (`guild-chat` 0.1.0)

A part of [`guild`](../). `{"op":"chat","text"}` on the guild channel sends the line (up to 160
characters, one a second) to every member online as `{"op":"chat","from","rank","text"}`.
Nothing is stored. Switched off, guilds work as before without chat.
