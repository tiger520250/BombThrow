extends RefCounted

const DESIGN_SIZE := Vector2i(1000, 562)
const BUTTON_HEIGHT := 48
const EDGE := 12.0

static func active() -> bool:
	return OS.has_feature("mobile") or "--mobile-preview" in OS.get_cmdline_user_args()

static func safe_rect(control: Control) -> Rect2:
	var viewport := control.get_viewport()
	var bounds := viewport.get_visible_rect()
	if OS.has_feature("mobile"):
		var display_area := Rect2(DisplayServer.get_display_safe_area())
		var local_area := viewport.get_screen_transform().affine_inverse() * display_area
		if bounds.intersects(local_area):
			bounds = bounds.intersection(local_area)
	return bounds.grow(-EDGE)
