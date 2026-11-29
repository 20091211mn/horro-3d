class_name Gfx
## Which renderer is running: "forward_plus" (PC) or "gl_compatibility" (phones).

static func is_compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"
