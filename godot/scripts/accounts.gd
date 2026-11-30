extends RefCounted
## Профилите на играчите (само на сървъра). Пазят се в <data>/accounts.json.
## Паролите са хеширани с PBKDF2-HMAC-SHA256 и случайна сол.

const ITERATIONS := 50000
const FOUNDERS := ["angelov"]      # тези профили винаги са основатели (ниво 5)
const RANKS := ["Шофьор", "Модератор", "Администратор", "Старши админ", "Главен админ", "Основател"]
const START_MONEY := 500

var path := ""
var accounts := {}        # име с малки букви -> профил
var crypto := Crypto.new()
var name_re := RegEx.new()


func _init(data_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(data_dir)
	path = data_dir.path_join("accounts.json")
	name_re.compile("^[\\p{L}\\p{N}_ ]{3,20}$")
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			accounts = parsed
	for key in accounts:
		_ensure_rank(key)
	print("Профили: %d (%s)" % [accounts.size(), path])


func _ensure_rank(key: String) -> void:
	var acc: Dictionary = accounts[key]
	if not acc.has("admin"):
		acc["admin"] = 0
	if key in FOUNDERS:
		acc["admin"] = 5


func admin_level(key: String) -> int:
	return int(accounts.get(key, {}).get("admin", 0))


static func rank_name(level: int) -> String:
	return RANKS[clampi(level, 0, RANKS.size() - 1)]


func save() -> void:
	# Първо във временен файл, после преименуване – файлът никога не остава наполовина записан
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		printerr("Не мога да запиша ", tmp)
		return
	f.store_string(JSON.stringify(accounts, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, path)


func _hash(password: String, salt: PackedByteArray) -> String:
	var pw := password.to_utf8_buffer()
	var u := crypto.hmac_digest(HashingContext.HASH_SHA256, pw, salt + PackedByteArray([0, 0, 0, 1]))
	var out := u.duplicate()
	for i in ITERATIONS - 1:
		u = crypto.hmac_digest(HashingContext.HASH_SHA256, pw, u)
		for j in 32:
			out[j] = out[j] ^ u[j]
	return out.hex_encode()


func _same(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff := 0
	for i in a.length():
		diff |= a.unicode_at(i) ^ b.unicode_at(i)
	return diff == 0


## Връща "" при успех или текст на грешката
func register(nick: String, password: String) -> String:
	nick = nick.strip_edges()
	if name_re.search(nick) == null:
		return "Името трябва да е от 3 до 20 букви, цифри, интервал или _"
	if password.length() < 6:
		return "Паролата трябва да е поне 6 знака"
	var key := nick.to_lower()
	if accounts.has(key):
		return "Това име е заето"
	var salt := crypto.generate_random_bytes(16)
	accounts[key] = {
		"name": nick,
		"salt": salt.hex_encode(),
		"hash": _hash(password, salt),
		"iter": ITERATIONS,
		"money": START_MONEY,
		"deliveries": 0,
		"fuel": 400.0,
		"damage": 0.0,
		"created": Time.get_datetime_string_from_system(true),
		"admin": 0,
	}
	_ensure_rank(key)
	save()
	return ""


func login(nick: String, password: String) -> String:
	var key := nick.strip_edges().to_lower()
	if not accounts.has(key):
		return "Грешно име или парола"
	var acc: Dictionary = accounts[key]
	if not _same(_hash(password, (acc["salt"] as String).hex_decode()), acc["hash"]):
		return "Грешно име или парола"
	acc["last_login"] = Time.get_datetime_string_from_system(true)
	save()
	return ""


func get_account(nick: String) -> Dictionary:
	return accounts.get(nick.strip_edges().to_lower(), {})
