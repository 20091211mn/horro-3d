@tool
extends EditorPlugin
## Only an editor/export helper: it never ships in the game.

var _exporter := StartioExport.new()

func _enter_tree() -> void:
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)

class StartioExport extends EditorExportPlugin:
	const AAR := "res://addons/startio/bin/StartioRewarded.aar"

	func _get_name() -> String:
		return "StartioRewarded"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([AAR]) if FileAccess.file_exists(AAR) else PackedStringArray()

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.startapp:inapp-sdk:5.5.2"]) if FileAccess.file_exists(AAR) else PackedStringArray()
