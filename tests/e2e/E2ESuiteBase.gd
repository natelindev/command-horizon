extends RefCounted

const E2EHarness = preload("res://tests/e2e/E2EHarness.gd")


func suite_id() -> String:
	return ""


func suite_name() -> String:
	return ""


func register_tests() -> Array[Dictionary]:
	# Each descriptor dictionary must define:
	# {
	#   "id": String,          # Globally unique case ID, e.g. "F01_T1_01_dead_code"
	#   "feature_id": int,     # Primary feature ID (1..27)
	#   "tier": int,           # 1..4
	#   "title": String,       # Concise human-readable title
	#   "method": String,      # Method on this suite taking (h: E2EHarness)
	#   "features": Array[int] # Optional (Tier 3/4): all covered feature IDs
	# }
	return []
