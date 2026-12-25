extends RefCounted
## The music in a folder of this computer (0.4.5, 412: G5): OGG Vorbis, MP3 and WAV files, with the title, artist, album
## and genre their tags give, else what their names and folders say. Everything here is static and touches no nodes, so
## it runs on a thread; it only ever reads the files.

const TYPES = ["ogg", "mp3", "wav"]
const MAX_SONGS = 20000
const MAX_DEPTH = 12
const MAX_TAG = 16 * 1024 * 1024  # a tag with its picture in it
const COVERS = ["cover", "folder", "front", "album"]
## ID3v1's genres, which ID3v2 tags name by number: "(17)" or "17".
const GENRES = ["Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop", "Jazz", "Metal", "New Age",
	"Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock", "Techno", "Industrial", "Alternative", "Ska", "Death Metal", "Pranks",
	"Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance", "Classical", "Instrumental",
	"Acid", "House", "Game", "Sound Clip", "Gospel", "Noise", "Alternative Rock", "Bass", "Soul", "Punk", "Space", "Meditative",
	"Instrumental Pop", "Instrumental Rock", "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk",
	"Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta", "Top 40", "Christian Rap", "Pop/Funk", "Jungle",
	"Native American", "Cabaret", "New Wave", "Psychedelic", "Rave", "Showtunes", "Trailer", "Lo-Fi", "Tribal", "Acid Punk",
	"Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock"]

## [{path, title, artist, album, genre, length, added}] of folder and the folders in it, newest first. stop.on true ends it
## early.
static func scan(folder:String, stop := {}) -> Array:
	var out = []
	if folder != "":
		_scan(folder, folder, 0, out, stop)
	out.sort_custom(func(a, b): return a.added > b.added if a.added != b.added else a.path.naturalnocasecmp_to(b.path) < 0)
	return out

static func _scan(root:String, dir:String, depth:int, out:Array, stop:Dictionary) -> void:
	var d = DirAccess.open(dir)
	if d == null or depth > MAX_DEPTH:
		return
	for f in d.get_files():
		if stop.get("on") == true or out.size() >= MAX_SONGS:
			return
		if f.get_extension().to_lower() in TYPES:
			out.append(song(dir.path_join(f), root))
	for sub in d.get_directories():
		if !d.is_link(sub):  # a link could lead back up here
			_scan(root, dir.path_join(sub), depth + 1, out, stop)

## One file as a song. root: the music folder, whose folders are taken for artists.
static func song(path:String, root := "") -> Dictionary:
	var out = {"path": path, "title": "", "artist": "", "album": "", "genre": "", "length": 0.0, "added": FileAccess.get_modified_time(path)}
	var f = FileAccess.open(path, FileAccess.READ)
	if f != null:
		var t = {}
		match path.get_extension().to_lower():
			"ogg":
				t = _ogg(f)
			"mp3":
				t = _mp3(f, false)
			"wav":
				t = _wav(f)
		for k in ["title", "artist", "album", "genre"]:
			out[k] = str(t.get(k, "")).strip_edges()
		out.length = float(t.get("length", 0.0))
	_from_name(out, root)
	return out

## Fills in what the tags didn't: "Artist - Title.ogg", else the file's name and the folder it's in.
static func _from_name(out:Dictionary, root:String) -> void:
	var name = out.path.get_file().get_basename()
	if out.title == "":
		var at = name.find(" - ")
		if at > 0:
			if out.artist == "" and !name.left(at).strip_edges().is_valid_int():
				out.artist = name.left(at).strip_edges()
			name = name.substr(at + 3)
		out.title = name.strip_edges()
	if out.artist == "":
		var under = out.path.get_base_dir().trim_prefix(root).trim_prefix("/")
		out.artist = under.get_slice("/", 0) if under != "" and root != "" else "Unknown Artist"
	if out.genre == "":
		out.genre = "Other"

#### OGG Vorbis

static func _u32(b:PackedByteArray, at:int) -> int:
	return b.decode_u32(at) if at >= 0 and at + 4 <= b.size() else 0

## The packets an Ogg file starts with, joined over its pages: want of them, or fewer.
static func _ogg_packets(f:FileAccess, want:int) -> Array:
	var out = []
	var packet = PackedByteArray()
	var total = 0
	while out.size() < want and total < MAX_TAG:
		var head = f.get_buffer(27)
		if head.size() < 27 or head.slice(0, 4).get_string_from_ascii() != "OggS":
			break
		var sizes = f.get_buffer(head[26])
		for i in sizes.size():
			var part = f.get_buffer(sizes[i])
			packet.append_array(part)
			total += part.size()
			if sizes[i] < 255:
				out.append(packet)
				packet = PackedByteArray()
				if out.size() >= want:
					break
	return out

static func _comments(b:PackedByteArray) -> Dictionary:
	var out = {}
	var at = 7
	at += 4 + _u32(b, at)
	var n = _u32(b, at)
	at += 4
	for i in mini(n, 500):
		var size = _u32(b, at)
		at += 4
		if at + size > b.size():
			break
		var line = b.slice(at, at + size)
		at += size
		var eq = line.find(0x3d)
		if eq > 0:
			var key = line.slice(0, eq).get_string_from_ascii().to_lower()
			if !out.has(key):
				out[key] = line.slice(eq + 1).get_string_from_utf8()
	return out

static func _ogg(f:FileAccess) -> Dictionary:
	var packets = _ogg_packets(f, 2)
	if packets.size() < 2 or packets[0].size() < 16:
		return {}
	var out = _comments(packets[1])
	var rate = _u32(packets[0], 12)
	# the last page's position is how many samples there are
	var tail = mini(f.get_length(), 65536)
	f.seek(f.get_length() - tail)
	var b = f.get_buffer(tail)
	for i in range(b.size() - 14, -1, -1):
		if b[i] == 0x4f and b[i + 1] == 0x67 and b[i + 2] == 0x67 and b[i + 3] == 0x53:
			if rate > 0:
				out.length = maxf(float(b.decode_s64(i + 6)) / rate, 0.0)
			break
	return out

#### MP3

static func _syncsafe(b:PackedByteArray, at:int) -> int:
	return (b[at] & 0x7f) << 21 | (b[at + 1] & 0x7f) << 14 | (b[at + 2] & 0x7f) << 7 | (b[at + 3] & 0x7f)

static func _be32(b:PackedByteArray, at:int) -> int:
	return b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3]

## b up to its first NUL character, of width bytes: tags often end with one, or have several values.
static func _to_nul(b:PackedByteArray, width:int) -> PackedByteArray:
	for i in range(0, b.size() - width + 1, width):
		if b[i] == 0 and (width == 1 or b[i + 1] == 0):
			return b.slice(0, i)
	return b

static func _text(b:PackedByteArray) -> String:
	if b.is_empty():
		return ""
	var body = b.slice(1)
	match b[0]:
		1:
			return _to_nul(body, 2).get_string_from_utf16()
		2:  # UTF-16, most significant byte first
			var swapped = PackedByteArray()
			body = _to_nul(body, 2)
			for i in range(0, body.size() - 1, 2):
				swapped.append(body[i + 1])
				swapped.append(body[i])
			return swapped.get_string_from_utf16()
		3:
			return _to_nul(body, 1).get_string_from_utf8()
	var s = ""  # Latin-1: each byte is its character
	for c in body:
		if c == 0:
			break
		s += char(c)
	return s

## The ID3v2 tag's text frames, and with want_art its picture's bytes as "art". Leaves f after the tag.
static func _mp3(f:FileAccess, want_art:bool) -> Dictionary:
	var out = {}
	var start = 0
	var head = f.get_buffer(10)
	if head.size() == 10 and head.slice(0, 3).get_string_from_ascii() == "ID3":
		var size = _syncsafe(head, 6)
		start = 10 + size
		if size <= MAX_TAG:
			_id3(f.get_buffer(size), head[3], out, want_art)
	if want_art:
		return out
	f.seek(start)
	var length = _mp3_length(f.get_buffer(4096), f.get_length() - start)
	if length > 0.0:
		out.length = length
	return out

static func _id3(b:PackedByteArray, version:int, out:Dictionary, want_art:bool) -> void:
	const NAMES = {"TIT2": "title", "TPE1": "artist", "TALB": "album", "TCON": "genre", "TT2": "title", "TP1": "artist", "TAL": "album", "TCO": "genre"}
	var old = version == 2  # ids and sizes of three bytes
	var at = 0
	while at + (6 if old else 10) <= b.size() and b[at] != 0:
		var id = b.slice(at, at + (3 if old else 4)).get_string_from_ascii()
		var size = b[at + 3] << 16 | b[at + 4] << 8 | b[at + 5] if old else (_syncsafe(b, at + 4) if version == 4 else _be32(b, at + 4))
		at += 6 if old else 10
		if size <= 0 or at + size > b.size():
			break
		if NAMES.has(id) and !want_art:
			var text = _text(b.slice(at, at + size))
			out[NAMES[id]] = _genre(text) if NAMES[id] == "genre" else text
		elif want_art and id in ["APIC", "PIC"] and !out.has("art"):
			out.art = _picture(b.slice(at, at + size))
		at += size

## The bytes of the picture in an APIC frame: whatever its text says, they start as a PNG or JPEG does.
static func _picture(b:PackedByteArray) -> PackedByteArray:
	for i in mini(b.size() - 4, 1024):
		if (b[i] == 0xff and b[i + 1] == 0xd8 and b[i + 2] == 0xff) or (b[i] == 0x89 and b[i + 1] == 0x50 and b[i + 2] == 0x4e and b[i + 3] == 0x47):
			return b.slice(i)
	return PackedByteArray()

static func _genre(text:String) -> String:
	var t = text.strip_edges()
	var n = t.trim_prefix("(").get_slice(")", 0)
	if n.is_valid_int() and int(n) >= 0 and int(n) < GENRES.size():
		return GENRES[int(n)]
	return t

## Seconds, from the first frame: its count of frames if it has one (a Xing header), else its bit rate.
static func _mp3_length(b:PackedByteArray, bytes:int) -> float:
	const V1 = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0]
	const V2 = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0]
	const RATES = {3: [44100, 48000, 32000, 0], 2: [22050, 24000, 16000, 0], 0: [11025, 12000, 8000, 0]}
	for i in b.size() - 4:
		if b[i] != 0xff or b[i + 1] & 0xe0 != 0xe0:
			continue
		var version = (b[i + 1] >> 3) & 3
		if (b[i + 1] >> 1) & 3 != 1 or !RATES.has(version):  # layer III
			continue
		var kbps = (V1 if version == 3 else V2)[b[i + 2] >> 4]
		var rate = RATES[version][(b[i + 2] >> 2) & 3]
		if kbps == 0 or rate == 0:
			continue
		for x in range(i + 4, mini(i + 44, b.size() - 12)):
			var tag = b.slice(x, x + 4).get_string_from_ascii()
			if tag in ["Xing", "Info"] and b[x + 7] & 1:
				return float(_be32(b, x + 8)) * (1152 if version == 3 else 576) / rate
		return bytes * 8.0 / (kbps * 1000.0)
	return 0.0

#### WAV

static func _wav(f:FileAccess) -> Dictionary:
	var out = {}
	var head = f.get_buffer(12)
	if head.size() < 12 or head.slice(8, 12).get_string_from_ascii() != "WAVE":
		return out
	var per_second = 0
	while f.get_position() + 8 <= f.get_length():
		var id = f.get_buffer(4).get_string_from_ascii()
		var size = f.get_32()
		var next = f.get_position() + size + (size & 1)
		if id == "fmt ":
			f.seek(f.get_position() + 8)
			per_second = f.get_32()
		elif id == "data":
			if per_second > 0:
				out.length = float(size) / per_second
			break
		f.seek(next)
	return out

#### Playing and pictures

## The file as a stream to play, or null.
static func stream(path:String) -> AudioStream:
	if !FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null

## A song's picture: the one in its tags, else a cover beside it, at most 512 pixels wide. null without one.
static func art(path:String) -> Image:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var bytes = PackedByteArray()
	match path.get_extension().to_lower():
		"mp3":
			bytes = _mp3(f, true).get("art", PackedByteArray())
		"ogg":
			var packets = _ogg_packets(f, 2)
			if packets.size() == 2:
				var block = Marshalls.base64_to_raw(str(_comments(packets[1]).get("metadata_block_picture", "")))
				bytes = _picture(block)
	var img = _image(bytes)
	if img == null:
		var dir = path.get_base_dir()
		for name in DirAccess.get_files_at(dir):
			if name.get_basename().to_lower() in COVERS and name.get_extension().to_lower() in ["png", "jpg", "jpeg"]:
				img = _image(FileAccess.get_file_as_bytes(dir.path_join(name)))
				if img != null:
					break
	if img != null and img.get_width() > 512:
		img.resize(512, maxi(1, img.get_height() * 512 / img.get_width()))
	return img

static func _image(b:PackedByteArray) -> Image:
	if b.size() < 8:
		return null
	var img = Image.new()
	var err = img.load_jpg_from_buffer(b) if b[0] == 0xff else img.load_png_from_buffer(b) if b[0] == 0x89 else ERR_FILE_UNRECOGNIZED
	return img if err == OK and !img.is_empty() else null

#### Lists

static func artists(songs:Array) -> Array:
	var seen = {}
	for s in songs:
		seen[s.artist] = true
	var out = seen.keys()
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out

static func genres(songs:Array) -> Array:
	var seen = {}
	for s in songs:
		seen[s.genre] = true
	var out = seen.keys()
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out

## The songs whose title, artist or album has text in it.
static func find(songs:Array, text:String) -> Array:
	text = text.strip_edges().to_lower()
	return songs.filter(func(s): return text in s.title.to_lower() or text in s.artist.to_lower() or text in s.album.to_lower())

static func time(seconds:float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60] if seconds > 0.0 else "--:--"
