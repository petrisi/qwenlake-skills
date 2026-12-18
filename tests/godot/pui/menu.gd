extends Control

@onready var status: Label = %Status


func _ready() -> void:
	%Start.pressed.connect(func(): status.text = "Started")
	%Options.pressed.connect(func(): status.text = "Options")
	%Start.grab_focus()
