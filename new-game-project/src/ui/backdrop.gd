extends CanvasLayer

var _tex: TextureRect
var _dim: ColorRect
var _tween: Tween

func _ready() -> void:
	layer = -100
	_tex = TextureRect.new()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED   # phủ kín, cắt phần thừa
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE               # không chặn click xuống dưới
	add_child(_tex)
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dim = ColorRect.new()                                         # lớp phủ tối để UI dễ đọc
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.color = Color(0, 0, 0, 0.0)
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_background(tex: Texture2D, dim := 0.0, fade := 0.25) -> void:
	if tex == _tex.texture:
		_dim.color.a = dim
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if _tex.texture != null and fade > 0.0:
		_tween.tween_property(_tex, "modulate:a", 0.0, fade)     # mờ đi, đổi ảnh, hiện lại
	_tween.tween_callback(func():
		_tex.texture = tex
		_dim.color.a = dim)
	_tween.tween_property(_tex, "modulate:a", 1.0, fade)


func clear() -> void:
	_tex.texture = null
