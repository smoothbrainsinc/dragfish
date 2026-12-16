@tool
extends EditorScript
# In the script editor with this file open: File > Run (Ctrl+Shift+X).
# Generates the class files and car setup files. Prints results in Output.

func _run() -> void:
	CarDataBuilder.run()
