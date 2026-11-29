extends SceneTree
# godot --headless -s raster.gd -- in.svg out.png size
func _initialize():
	var a := OS.get_cmdline_user_args()
	var svg := FileAccess.get_file_as_string(a[0])
	var img := Image.new()
	img.load_svg_from_string(svg, float(a[2]) / 512.0)
	img.save_png(a[1])
	quit()
