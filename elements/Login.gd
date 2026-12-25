extends Control
## The login page (410): a username and password, or a code to scan with a phone. It also makes accounts, takes a
## recovery code when the password is lost, and asks for the password when something needs the account's key.

const UserKey = preload("res://addons/thicket_sdk/network/user_key.gd")

## "login", "create", "recover", "saved" (the new account's recovery code) or "unlock".
var mode := "login"
var pending := false

const TITLES = {"login": "Log in", "create": "New account", "recover": "Recover your account", "saved": "Your recovery code",
	"unlock": "Your password"}
const GO = {"login": "Log in", "create": "Create account", "recover": "Set the new password", "saved": "I've saved it", "unlock": "Continue"}
const NOTES = {"login": "", "create": "Your password needs %d or more characters." % UserKey.MIN_PASSWORD,
	"recover": "Your recovery code was shown when the account was made.",
	"saved": "This is the only way back in if you lose your password or your phone. Keep it somewhere safe: it isn't shown again.",
	"unlock": "Your private details are locked with your password. Enter it to go on."}

func _ready() -> void:
	Service.auth.connect(_on_auth)

func open(which := "login") -> void:
	mode = which
	show()
	_show()
	if mode == "unlock":
		%Password.grab_focus()
	elif mode != "saved":
		%Username.grab_focus()

func _show() -> void:
	%Title.text = TITLES[mode]
	%Go.text = GO[mode]
	%Username.visible = mode in ["login", "create", "recover"]
	%UsernameLabel.visible = %Username.visible
	%Password.visible = mode != "saved"
	%PasswordLabel.visible = mode != "saved"
	%PasswordLabel.text = "New password:" if mode == "recover" else "Password:"
	%Code.visible = mode == "recover"
	%CodeLabel.visible = mode == "recover"
	%NewCode.visible = mode == "saved"
	%Copy.visible = mode == "saved"
	%Phone.visible = mode == "login"
	%Create.visible = mode == "login"
	%Lost.visible = mode == "login"
	%Back.visible = mode in ["create", "recover"]
	%Later.visible = mode in ["login", "create", "recover", "unlock"]
	%Later.text = "Cancel" if mode == "unlock" else "Not now"
	_waited()
	say(NOTES[mode])

func say(text:String) -> void:
	%Note.text = text

func _wait(text:String) -> void:
	pending = true
	%Go.disabled = true
	say(text)

func _waited() -> void:
	pending = false
	%Go.disabled = false
	%CancelPhone.hide()

func _name() -> String:
	return %Username.text.strip_edges()

func _on_go_pressed() -> void:
	if pending:
		return
	if mode == "saved":
		var secret = %Password.text
		%NewCode.text = ""
		open("login")
		_wait("Logging in…")
		Service.account_login(_name(), secret, true)
		return
	if Service.connection.state != "connected":
		say("There's no connection to Thicket yet.")
		return
	if %Password.text == "" or (%Username.visible and _name() == ""):
		say("Your password." if mode == "unlock" else "Your username and password.")
		return
	if mode in ["create", "recover"] and %Password.text.length() < UserKey.MIN_PASSWORD:
		say("The password needs %d or more characters." % UserKey.MIN_PASSWORD)
		return
	if mode == "recover" and %Code.text.strip_edges() == "":
		say("Your recovery code.")
		return
	match mode:
		"login":
			_wait("Logging in…")
			Service.account_login(_name(), %Password.text, true)
		"create":
			_wait("Making your account…")
			Service.account_create(_name(), %Password.text, "guest")
		"recover":
			_wait("Setting your new password…")
			Service.account_recover(_name(), %Code.text.strip_edges(), %Password.text)
		"unlock":
			_wait("Checking…")
			Service.unlock_key(%Password.text)

func _on_submitted(_text:String) -> void:
	_on_go_pressed()

func _on_create_pressed() -> void:
	open("create")

func _on_lost_pressed() -> void:
	open("recover")

func _on_back_pressed() -> void:
	open("login")

func _on_later_pressed() -> void:
	if pending and %CancelPhone.visible:
		Service.cancel_approval()
	_close()

func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(%NewCode.text)
	say("Copied. Paste it somewhere safe.")

func _on_cancel_phone_pressed() -> void:
	Service.cancel_approval()

func _close() -> void:
	hide()
	%Password.text = ""
	%Code.text = ""
	%NewCode.text = ""

func _on_auth(type, data) -> void:
	match type:
		"login":
			if mode != "saved":
				_close()
		"key_needed":
			open("unlock")
		"key_unlocked":
			if mode == "unlock":
				_close()
		"created":
			if visible and mode == "create":
				%NewCode.text = str(data.get("recovery_code", ""))
				open("saved")
		"approval_needed":
			if visible and pending:
				say("Approve this login on the phone you use for two-factor login.")
				%CancelPhone.show()
		"auth_error":
			if visible and pending:
				_waited()
				say(str(data))
