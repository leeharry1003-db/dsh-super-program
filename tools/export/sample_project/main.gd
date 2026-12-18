extends Control

func _ready() -> void:
	$Label.text = "Godot %s\n%s" % [Engine.get_version_info()["string"], OS.get_name()]
