extends RefCounted

## Dates and times in this device's own time, the way people say them.

const DAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

static func _local(unix:int) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().bias) * 60)

static func _now() -> int:
	return int(Time.get_unix_time_from_system())

## The local day unix falls on, as "2026-12-28".
static func day_key(unix:int) -> String:
	var d = _local(unix)
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]

## "Dec 27", with the year when it isn't this one.
static func day(unix:int) -> String:
	var d = _local(unix)
	return "%s %d%s" % [MONTHS[d.month - 1], d.day, "" if d.year == _local(_now()).year else ", %d" % d.year]

## "Today", "Yesterday", or "Saturday, Dec 26".
static func heading(unix:int) -> String:
	var key = day_key(unix)
	if key == day_key(_now()):
		return "Today"
	if key == day_key(_now() - 86400):
		return "Yesterday"
	return "%s, %s" % [DAYS[_local(unix).weekday], day(unix)]

## "16:14"
static func clock(unix:int) -> String:
	var d = _local(unix)
	return "%02d:%02d" % [d.hour, d.minute]

## The time for today, "Yesterday", or the day.
static func short(unix:int) -> String:
	var head = heading(unix)
	return clock(unix) if head == "Today" else head if head == "Yesterday" else day(unix)
