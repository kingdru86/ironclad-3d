extends RefCounted
## Identifiers of the top-level screens, shared by the app shell and the screen scripts.
## SERVER (the old world list) is no longer shown: a character's game version is picked when it
## is made. It stays in the list so the other screens keep their numbers.

enum Screen { TITLE, LOGIN, HOME, GAME_SELECT, SERVER, CHARACTER, GAME }
