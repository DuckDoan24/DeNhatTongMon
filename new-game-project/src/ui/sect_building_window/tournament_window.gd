class_name TournamentWindow
extends BaseWindow

signal fight_requested(round_index: int)     # 0 = tứ kết, 1 = bán kết, 2 = chung kết

var info_label: Label
var match_label: Label
var bracket: BracketView
var fight_button: Button


func _init() -> void:
	window_size = Vector2(1120, 760)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Đại Hội Võ Lâm"

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(info_label)

	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(center)
	bracket = BracketView.new()
	center.add_child(bracket)

	match_label = Label.new()
	match_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match_label.add_theme_font_size_override("font_size", 22)
	match_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(match_label)

	# Nút Chiến đấu nằm ở hàng dưới cùng, trước nút Đóng
	fight_button = Button.new()
	fight_button.text = "Chiến đấu"
	fight_button.custom_minimum_size = Vector2(240, 56)
	fight_button.focus_mode = Control.FOCUS_NONE
	fight_button.add_theme_font_size_override("font_size", 26)
	UiStyle.apply_button(fight_button)
	fight_button.add_theme_stylebox_override("normal", UiStyle.flat(Color("#EBD98F"), UiStyle.GOLD, 5))
	fight_button.add_theme_stylebox_override("hover", UiStyle.flat(Color("#F6E7A8"), UiStyle.GOLD, 5))
	fight_button.pressed.connect(_on_fight_pressed)
	footer.add_child(fight_button)
	footer.move_child(fight_button, close_button.get_index())

	GameState.stats_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	GameState.start_tournament_if_needed()
	_refresh()


func _refresh() -> void:
	if bracket == null:
		return
	var t: Tournament = GameState.tournament
	if t == null:
		info_label.text = "Chưa đến kỳ Đại Hội. Còn %d tháng." % GameState.tournament_counter
		match_label.text = ""
		fight_button.disabled = true
		return

	bracket.show_tournament(t)
	var edition := floori(GameState.month / float(GameState.TOURNAMENT_INTERVAL))
	if t.finished:
		info_label.text = "Kỳ Đại Hội lần %d   ·   Đã kết thúc" % edition
		if t.eliminated:
			match_label.text = "%s bị loại. Nhà vô địch: %s." % [t.player_name, t.champion]
		else:
			match_label.text = "%s vô địch Đại Hội Võ Lâm!" % t.player_name
		fight_button.disabled = true
	else:
		info_label.text = "Kỳ Đại Hội lần %d   ·   Vòng hiện tại: %s" % [edition, t.round_name()]
		match_label.text = "Trận kế tiếp (%s):  %s  đấu với  %s" % [
			t.round_name(), t.player_name, t.opponent()]
		fight_button.disabled = false


func _on_fight_pressed() -> void:
	var t: Tournament = GameState.tournament
	if t == null or t.finished:
		return
	var round_index := t.current_level
	close()
	fight_requested.emit(round_index)


# TẠM ĐỂ THỬ: F1 = thắng trận kế tiếp, F2 = thua. Xóa khi đã có kết quả trận thật.
func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			GameState.report_tournament_match(true)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F2:
			GameState.report_tournament_match(false)
			get_viewport().set_input_as_handled()
			return
	super(event)
