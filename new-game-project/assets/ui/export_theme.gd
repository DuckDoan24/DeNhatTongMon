@tool
extends EditorScript
# Cách dùng: mở file này trong Script Editor, chọn File > Run (Ctrl+Shift+X).
# Chạy lại mỗi khi sửa ui_style.gd / ui_theme.gd hoặc thêm ảnh mới vào assets/ui/.

const OUT := "res://assets/ui/ui_theme.tres"


func _run() -> void:
	var err := ResourceSaver.save(UiTheme.build(), OUT)
	print("Lưu theme: ", OUT, " -> ", "OK" if err == OK else "LỖI %d" % err)
