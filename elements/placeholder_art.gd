extends PanelContainer
## What a game without art of its own shows (405): an icon for its genre on that genre's card. A game always gets the
## same icon of its genre's, picked by its id; set avoid to keep two neighbours of one genre apart.

const ICONS = {
	"Fighting": [preload("res://Img/genres/hand-fist.svg"), preload("res://Img/genres/user-ninja.svg"), preload("res://Img/genres/khanda.svg")],
	"Racing": [preload("res://Img/genres/flag-checkered.svg"), preload("res://Img/genres/car-side.svg"), preload("res://Img/genres/stopwatch.svg")],
	"Platformer": [preload("res://Img/genres/stairs.svg"), preload("res://Img/genres/person-running.svg"), preload("res://Img/genres/mountain.svg")],
	"Puzzle": [preload("res://Img/genres/puzzle-piece.svg"), preload("res://Img/genres/shapes.svg"), preload("res://Img/genres/cubes.svg")],
	"Side Scroller": [preload("res://Img/genres/person-running.svg"), preload("res://Img/genres/ghost.svg"), preload("res://Img/genres/dragon.svg")],
	"Bullet Hell": [preload("res://Img/genres/jet-fighter-up.svg"), preload("res://Img/genres/rocket.svg"), preload("res://Img/genres/shuttle-space.svg")],
	"Boomer Shooter": [preload("res://Img/genres/gun.svg"), preload("res://Img/genres/skull.svg"), preload("res://Img/genres/bomb.svg")],
	"First Person": [preload("res://Img/genres/crosshairs.svg"), preload("res://Img/genres/user-astronaut.svg"), preload("res://Img/genres/gun.svg")],
	"Third Person": [preload("res://Img/genres/user-ninja.svg"), preload("res://Img/genres/hat-cowboy.svg"), preload("res://Img/genres/shield-halved.svg")],
	"Board Game": [preload("res://Img/genres/chess-knight.svg"), preload("res://Img/genres/dice.svg"), preload("res://Img/genres/chess-board.svg")],
	"": [preload("res://Img/genres/gamepad.svg"), preload("res://Img/genres/dice-d20.svg"), preload("res://Img/genres/trophy.svg"), preload("res://Img/genres/robot.svg")],
}
## The theme's coloured cards, one for each genre.
const TILES = {
	"Fighting": "Settings", "Racing": "Social", "Platformer": "Apps", "Puzzle": "Music", "Side Scroller": "Sky",
	"Bullet Hell": "Music", "Boomer Shooter": "Social", "First Person": "Games", "Third Person": "Leaf", "Board Game": "Teal",
	"": "Deep",
}

## The first of a game's genres this knows, "" for none.
static func genre_of(g:Dictionary) -> String:
	var cfg = g.get("config") if g.get("config") is Dictionary else {}
	var project = cfg.get("project") if cfg.get("project") is Dictionary else {}
	var genres = project.get("genre", [])
	for x in genres if genres is Array else [genres]:
		for known in ICONS:
			if known != "" and known.to_lower() == str(x).strip_edges().to_lower():
				return known
	return ""

## Which of its genre's icons a game gets, by its id. avoid: one its neighbour of the same genre has, or -1.
static func pick(g:Dictionary, avoid := -1) -> int:
	var count = ICONS[genre_of(g)].size()
	var at = str(g.get("rdns", "")).md5_text().left(6).hex_to_int() % count
	return (at + 1) % count if at == avoid else at

## For games in the order they're shown: {rdns: the icon the game before it has}, where the two are of one genre.
static func avoiding(games:Array) -> Dictionary:
	var out = {}
	var last = -1
	var genre = null
	for g in games:
		if genre_of(g) != genre:
			last = -1
		genre = genre_of(g)
		out[str(g.get("rdns", ""))] = last
		last = pick(g, last)
	return out

func show_game(g:Dictionary, avoid := -1) -> void:
	var genre = genre_of(g)
	theme_type_variation = TILES[genre] + "Tile"
	%Mark.theme_type_variation = TILES[genre] + "Art"
	%Icon.theme_type_variation = TILES[genre] + "Icon"
	%Icon.texture = ICONS[genre][pick(g, avoid)]
