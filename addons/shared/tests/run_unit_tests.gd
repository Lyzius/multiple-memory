## Runs every unit test suite an app has, wherever it lies - the app's own
## (tests/unit/) and those of every package it hangs in (addons/*/tests/
## unit/: the frame's, the game's):
##   godot --headless --path . --script res://addons/shared/tests/run_unit_tests.gd
## A suite is any test_*.gd there (see TestFramework); a new one only has
## to be put into such a folder.
extends SceneTree

func _initialize() -> void:
	var framework := TestFramework.new()
	for path in _suite_paths():
		framework.run_suite(path.get_file().get_basename(), load(path).new())
	quit(0 if framework.report() else 1)

func _suite_paths() -> Array:
	var folders: Array = ["res://tests/unit"]
	for package in DirAccess.get_directories_at("res://addons"):
		folders.append("res://addons/%s/tests/unit" % package)
	var paths: Array = []
	for folder in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			if file.begins_with("test_") and file.ends_with(".gd"):
				paths.append(folder.path_join(file))
	paths.sort()
	return paths
