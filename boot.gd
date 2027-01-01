extends Node
# Atualizador: baixa o pacote novo do GitHub e abre o jogo.

const BASE := "https://raw.githubusercontent.com/danrley4k/antes-que-anoiteca/main/update/"
const PCK := "user://game.pck"
const TMP := "user://game.tmp"
const INFO := "user://version.txt"
const TRYING := "user://trying"
const BUILTIN := 1

var label: Label

func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.08, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 34)
	layer.add_child(label)
	# Se o último pacote travou antes de abrir, volta para o jogo do APK.
	if FileAccess.file_exists(TRYING):
		_remove(PCK)
		_remove(INFO)
		_remove(TRYING)
	label.text = "Procurando atualização..."
	await _update()
	_start()

func _local_version() -> int:
	if FileAccess.file_exists(PCK) and FileAccess.file_exists(INFO):
		return max(BUILTIN, int(FileAccess.get_file_as_string(INFO)))
	return BUILTIN

func _fetch(url: String, file := "") -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = 120.0 if file != "" else 8.0
	http.download_file = file
	add_child(http)
	var ok := PackedByteArray()
	if http.request(url) == OK:
		var r: Array = await http.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			ok = r[3] if file == "" else PackedByteArray([1])
	http.queue_free()
	return ok

func _update() -> void:
	var body := await _fetch(BASE + "version.json?t=%d" % Time.get_unix_time_from_system())
	if body.is_empty():
		return
	var info = JSON.parse_string(body.get_string_from_utf8())
	if not (info is Dictionary) or int(info.get("version", 0)) <= _local_version():
		return
	label.text = "Baixando versão %d..." % int(info.version)
	if (await _fetch(BASE + "game.pck?v=%d" % int(info.version), TMP)).is_empty():
		return
	if FileAccess.get_sha256(TMP) != str(info.get("sha256", "")):
		_remove(TMP)
		return
	_remove(PCK)
	DirAccess.rename_absolute(TMP, PCK)
	var f := FileAccess.open(INFO, FileAccess.WRITE)
	f.store_string(str(int(info.version)))

func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func _start() -> void:
	# Um APK mais novo que o pacote salvo usa o jogo que já vem nele.
	if _local_version() > BUILTIN:
		FileAccess.open(TRYING, FileAccess.WRITE).store_string("1")
		ProjectSettings.load_resource_pack(PCK, true)
	label.text = "Entrando na mata..."
	await get_tree().process_frame
	var scene: PackedScene = load("res://game/main.tscn")
	add_child(scene.instantiate())
	await get_tree().create_timer(2.0).timeout
	_remove(TRYING)
	label.get_parent().queue_free()
