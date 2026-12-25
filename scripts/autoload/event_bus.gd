extends Node

signal player_hp_changed(current_hp: float, max_hp: float)
signal player_stamina_changed(current_stamina: float, max_stamina: float)
signal player_damaged(amount: float, source_type: String)
signal player_crouch_changed(is_crouching: bool)
signal player_sprint_changed(is_sprinting: bool)
signal thermal_guard_changed(is_active: bool, render_scale: float, particle_scale: float)
signal save_completed(success: bool)
