class_name MeadowStage
extends Node3D


func height_at(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var center_flat := clampf((r - 3.2) / 4.2, 0.0, 1.0)
	var roll := (sin(x * 0.16) * cos(z * 0.14) * 0.34 + sin((x + z) * 0.085) * 0.22) * center_flat
	var rim_rise := clampf((r - 17.0) / 14.0, 0.0, 1.0) * 0.55
	return 0.08 * (1.0 - center_flat) + roll + rim_rise
