extends Button

## One play-time price on the arcade's Buy play time list (0.4.0): its name and price; pressing it starts the sale.

signal chosen(product:Dictionary)

var product:Dictionary

func load_product(p:Dictionary) -> void:
	product = p
	text = "%s  %s" % [p.get("name", ""), money(int(p.get("amount", 0)), str(p.get("currency", "usd")))]

## amount (minor units) as money: 500 usd -> "$5.00".
static func money(amount:int, currency:String) -> String:
	var whole = "%d.%02d" % [amount / 100, amount % 100]
	return "$" + whole if currency.to_lower() == "usd" else "%s %s" % [whole, currency.to_upper()]

func _on_pressed() -> void:
	chosen.emit(product)
