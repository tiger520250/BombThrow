extends Resource

@export var id: StringName
@export var label: String
@export var token: String
@export var icon: Texture2D
@export var description: String
@export var stacking_note: String
@export_multiline var detailed_description: String
@export var color: Color = Color.WHITE

func short_description(message := "") -> String:
	var copy := description if message.is_empty() else message
	return copy + ("　" + stacking_note if not stacking_note.is_empty() else "")
