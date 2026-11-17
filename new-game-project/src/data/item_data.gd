class_name ItemData
extends RefCounted

# Vật phẩm tiêu hao bán ở Bách Bảo Điện (giá và chức năng theo GDD).
# weight: tỉ lệ xuất hiện trong cửa hàng (TẠM, GDD chưa quy định)
const CATALOG := {
	"tu_khi_dan": {"name": "Tụ Khí Đan", "short": "TK", "price": 50, "weight": 30,
		"use": "tu_vi", "value": 150,
		"desc": "Tăng 150 điểm tu vi cho đệ tử được chọn. Giảm 5% hiệu quả sử dụng đan dược trong tháng."},
	"dai_tu_khi_dan": {"name": "Đại Tụ Khí Đan", "short": "ĐTK", "price": 160, "weight": 15,
		"use": "tu_vi", "value": 500,
		"desc": "Tăng 500 điểm tu vi cho đệ tử được chọn. Giảm 5% hiệu quả sử dụng đan dược trong tháng."},
	"quyen_thanh_thuc": {"name": "Quyển Thành Thục", "short": "QTT", "price": 60, "weight": 25,
		"use": "mastery", "value": 120,
		"desc": "Tăng 120 điểm thành thục cho đệ tử với công pháp được chọn. Giảm 5% hiệu quả sử dụng quyển trục trong tháng."},
	"dot_pha_dan": {"name": "Đột Phá Đan", "short": "ĐP", "price": 100, "weight": 15,
		"use": "breakthrough",
		"desc": "Đột phá đệ tử lên tiểu cảnh giới tiếp theo của Luyện Khí."},
	"truc_co_dan": {"name": "Trúc Cơ Đan", "short": "TC", "price": 400, "weight": 5,
		"use": "breakthrough",
		"desc": "Đột phá đệ tử ở Luyện Khí Hậu kỳ lên Trúc Cơ Sơ kỳ."},
}


# Thông tin hiển thị của một mục trong cửa hàng. kind: "item" hoặc "technique".
static func describe(kind: String, id: String) -> Dictionary:
	if kind == "technique":
		var tech: TechniqueData = Db.technique(id)
		return {
			"name": tech.display_name,
			"short": tech.short_name,
			"price": tech.base_price,
			"desc": "Công pháp hệ %s. Mở khóa để tập luyện trong Diễn Võ Trường, không tiêu hao khi sử dụng."
				% tech.school.name,
		}
	var info: Dictionary = CATALOG.get(id, {})
	return {
		"name": info.get("name", id),
		"short": info.get("short", id.left(2)),
		"price": info.get("price", 0),
		"desc": info.get("desc", ""),
	}


# Chọn ngẫu nhiên một chỉ số theo trọng số
static func pick_index(weights: Array) -> int:
	var total := 0
	for w in weights:
		total += int(w)
	if total <= 0:
		return 0
	var r := randi() % total
	var acc := 0
	for i in weights.size():
		acc += int(weights[i])
		if r < acc:
			return i
	return weights.size() - 1
