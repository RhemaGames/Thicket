extends "res://addons/thicket_design/components/dialog.gd"

## Buying play time on an arcade from the player's balance with the location's company (547). They're logged in, but still say yes on
## their phone or with their password: anybody can stand at an arcade somebody forgot to log out of.

signal by_phone(product:Dictionary)  # they'd rather pay by card
signal paid(product:Dictionary, after:int)

const Funds = preload("res://addons/thicket_sdk/network/funds.gd")
const CheckoutPanel = preload("res://addons/thicket_sdk/UI/checkout_panel.gd")
const PriceButton = preload("res://elements/price_button.gd")

var product := {}
var location := ""
var currency := "usd"
var info := {}   # what the server waits for a yes to
var _turn := 0

func _ready() -> void:
	super()
	Service.funds.answered.connect(_on_answered)
	dismissed.connect(_forget)

## balance: one of Service.funds.mine's, with this location's company.
func open(p:Dictionary, location_uuid:String, balance:Dictionary) -> void:
	_turn += 1
	product = p
	location = location_uuid
	currency = str(balance.currency)
	info = {}
	title = "%s, %s" % [p.get("name", ""), PriceButton.money(int(p.get("amount", 0)), str(p.get("currency", "usd")))]
	about = "How do you want to pay?"
	%UseBalance.text = "Use my balance (%s)" % PriceButton.money(int(balance.amount), currency)
	%UseBalance.disabled = int(balance.amount) < int(p.get("amount", 0))
	%Choose.visible = true
	%Confirm.visible = false
	_say("There isn't enough on your balance. Add to it at the counter." if %UseBalance.disabled else "")
	pop_up(%ByPhone if %UseBalance.disabled else %UseBalance)

func _say(text:String) -> void:
	%Note.text = text
	%Note.visible = text != ""

func _on_by_phone_pressed() -> void:
	put_away()
	by_phone.emit(product)

func _on_use_balance_pressed() -> void:
	%UseBalance.disabled = true
	_say("One moment…")
	var turn = _turn
	Service.funds.buy_time(str(product.uuid), location, "", func(ok, r):  # on their account: any arcade here plays it
		if !is_inside_tree() or turn != _turn:
			if ok:
				Service.funds.cancel(str(r.request))
			return
		%UseBalance.disabled = false
		if ok:
			show_confirm(r)
		else:
			_say(str(r)))

func show_confirm(r:Dictionary) -> void:
	info = r
	about = "%s, tax included. Say yes on your phone, in the Thicket app, or scan this with it." % PriceButton.money(int(r.amount), str(r.currency))
	%QR.texture = CheckoutPanel.qr_texture(Funds.text_of(str(r.request)))
	%Choose.visible = false
	%Confirm.visible = true
	_password_ready()
	_say("")
	var turn = _turn
	get_tree().create_timer(maxf(1.0, int(r.expires_at) - Time.get_unix_time_from_system())).timeout.connect(func():
		if turn == _turn and visible and !info.is_empty():
			dismiss())

func _password_ready() -> void:
	%Password.text = ""
	%Password.editable = true
	%Yes.disabled = false
	%Password.grab_focus()

func _on_password_text_submitted(_text:String) -> void:
	_on_yes_pressed()

func _on_yes_pressed() -> void:
	if %Yes.disabled or %Password.text == "" or info.is_empty():
		return
	var password = %Password.text
	%Password.text = ""
	%Password.editable = false
	%Yes.disabled = true
	_say("One moment…")
	var turn = _turn
	Service.funds.prove(info, str(Service.network_data.get("username", "")), password, func(ok, r):
		if is_inside_tree() and turn == _turn and !ok and !info.is_empty():
			_password_ready()
			_say("That password isn't right." if str(r) == "Invalid credentials" else str(r)))

func _on_answered(a:Dictionary) -> void:
	if info.is_empty() or str(a.get("request", "")) != str(info.request):
		return
	info = {}
	_turn += 1
	if a.approved:
		put_away()
		paid.emit(product, int(a.get("after", 0)))
		return
	%Confirm.visible = false
	%Choose.visible = true
	about = "How do you want to pay?"
	_say(str(a.error) if str(a.get("error", "")) != "" else "Nothing was paid.")

func _forget() -> void:
	_turn += 1
	if !info.is_empty():
		Service.funds.cancel(str(info.request))
	info = {}
