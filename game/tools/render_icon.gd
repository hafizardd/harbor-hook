extends SceneTree
## Dev-only: icon.svg as the PNG sizes a Windows .ico holds (game/icon.ico).
## godot --headless --path game -s res://tools/render_icon.gd

const SIZES: Array[int] = [16, 24, 32, 48, 64, 128, 256]


func _initialize() -> void:
	var svg := FileAccess.get_file_as_string("res://icon.svg")
	var pngs: Array[PackedByteArray] = []
	for side in SIZES:
		var img := Image.new()
		img.load_svg_from_string(svg, float(side) / 128.0)
		img.resize(side, side)
		pngs.append(img.save_png_to_buffer())
	var out := StreamPeerBuffer.new()
	out.put_u16(0)
	out.put_u16(1) # an icon
	out.put_u16(SIZES.size())
	var at := 6 + 16 * SIZES.size()
	for i in SIZES.size():
		out.put_u8(SIZES[i] % 256) # 0 means 256
		out.put_u8(SIZES[i] % 256)
		out.put_u16(0)
		out.put_u16(1)
		out.put_u16(32)
		out.put_u32(pngs[i].size())
		out.put_u32(at)
		at += pngs[i].size()
	for png in pngs:
		out.put_data(png)
	var file := FileAccess.open("res://icon.ico", FileAccess.WRITE)
	file.store_buffer(out.data_array)
	file.close()
	print("ICON_OK %d bytes" % at)
	quit()
