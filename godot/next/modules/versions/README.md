# Game versions client (`versions` 0.1.0)

Shows the round a Seasonal or Blitz character plays in, under the place name at the top right,
for example `SEASON 1  •  89d left` or `ROUND 2  •  13d left  •  XP x3  •  DROPS x2`, and says it
once in the chat on entering. Eternal characters see nothing. It only reads the server's
`versions` channel (`{"op":"round", ...}`); the server's `versions`, `versions-seasonal` and
`versions-blitz` modules decide every rule. Switched off, the line is simply gone.
Test: `tests/versions_client_test.gd`.
