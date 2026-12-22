extends RefCounted
## Identifiers of the top-level screens, shared by the app shell and the screen scripts.
## GAME_SELECT (the old games list) and SERVER (the old world list) are no longer shown: the game
## starts at character select and a character's game version is picked when it is made. They
## stay in the list so the other screens keep their numbers.

enum Screen { TITLE, LOGIN, HOME, GAME_SELECT, SERVER, CHARACTER, GAME }
