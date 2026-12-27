extends PanelContainer
## A game in someone's history, and when it was last played.

func show_item(title:String, at:int) -> void:
	%title.text = title
	%date.text = when(at)

## A unix time as this computer's date and time, as the original wrote them.
static func when(at:int) -> String:
	if at <= 0:
		return ""
	return Time.get_datetime_string_from_unix_time(at + int(Time.get_time_zone_from_system().bias) * 60, true).left(16)
