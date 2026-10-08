## Entry point for headless test execution:
##   godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

func _initialize() -> void:
	var framework := TestFramework.new()

	framework.run_suite("GameSetup", preload("res://tests/rules/test_game_setup.gd").new())
	framework.run_suite("TurnFlow", preload("res://tests/rules/test_turn_flow.gd").new())
	framework.run_suite("Scoring", preload("res://tests/rules/test_scoring.gd").new())
	framework.run_suite("Serialization", preload("res://tests/rules/test_serialization.gd").new())
	framework.run_suite("ContentLoader", preload("res://tests/rules/test_content_loader.gd").new())
	framework.run_suite("Room", preload("res://tests/server/test_room.gd").new())
	framework.run_suite("RoomManager", preload("res://tests/server/test_room_manager.gd").new())

	var success: bool = framework.report()
	quit(0 if success else 1)
