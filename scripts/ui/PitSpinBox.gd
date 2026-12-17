# PitSpinBox.gd
# A pit spinbox that edits one tune key. Set tune_key in the Inspector,
# e.g. "downforce_coefficient" or "front.suspension_travel".
# Limits come from the car's class file. A key the class doesn't allow is locked.

class_name PitSpinBox
extends SpinBox

@export var tune_key: String = ""
