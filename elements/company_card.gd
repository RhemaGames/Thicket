extends PanelContainer
## One of the account's companies on Settings, Network (464): the role here, its locations, and what this account may do.

const WORDS = {"read": "see its games and numbers", "write": "upload builds", "publish": "publish builds", "delete": "delete files",
	"members": "look after its people", "company": "change its details and locations", "news": "write news", "media": "change pictures",
	"comments": "look after comments", "apps": "add and change games", "payments": "set prices and take payments", "review": "review builds"}

var company:Dictionary = {}

func load_company(c:Dictionary) -> void:
	company = c
	%Name.text = str(c.get("company_name", ""))
	%Role.text = "Your company" if is_owner() else ""
	%Role.visible = %Role.text != ""
	if is_owner():
		%Rights.text = "Do everything"

func is_owner() -> bool:
	return str(company.get("owner_id", "")) == Thicket.user_id()

func show_locations(list:Array) -> void:
	%Locations.text = "\n".join(list.map(func(l): return str(l.get("location_name", "")) + (" · " + str(l.address) if str(l.get("address", "")) != "" else "")))
	if list.is_empty():
		%Locations.text = "None yet"

func show_members(list:Array) -> void:
	for m in list:
		if str(m.get("user_uuid", "")) == Thicket.user_id() and !is_owner():
			%Role.text = "Your role: " + str(m.get("role", "")).capitalize()
			%Role.show()
			%Rights.text = words_of(m.get("rights", Service.ROLE_RIGHTS.get(str(m.get("role", "")), [])))

static func words_of(rights:Array) -> String:
	var said = rights.map(func(r): return WORDS.get(str(r), str(r)))
	return ", ".join(said).capitalize().left(1) + ", ".join(said).substr(1) if !said.is_empty() else "Nothing yet"
