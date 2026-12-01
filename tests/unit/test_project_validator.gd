extends FcTestCase
## The project validator (tools/validate_project.gd, run in CI): each check is proven to catch the breakage it claims to, on fixture folders.

const DIR := "user://validator_fixture"


func before_each() -> void:
	super.before_each()
	FcSafeFile.remove_tree(DIR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))


func after_each() -> void:
	FcSafeFile.remove_tree(DIR)
	super.after_each()


func _write(name: String, text: String) -> String:
	var path := DIR.path_join(name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return path


func _contains(problems: Array[String], text: String) -> bool:
	for p in problems:
		if p.contains(text):
			return true
	return false


## Runs tools/validate_project.gd in a SEPARATE Godot process on a fixture folder (a script with an error makes the test harness abort the test that
## loads it, so the proof that a broken script is caught runs outside it). Returns {"code": exit code, "text": its output}.
func _run_validator_on(folder: String) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/validate_project.gd", "--", "root=" + ProjectSettings.globalize_path(folder)], output, true)
	return {"code": code, "text": "
".join(PackedStringArray(output))}


func test_scripts_that_do_not_compile_are_found_by_the_validator_tool() -> void:
	_write("good.gd", "extends RefCounted
func ok() -> int:
	return 1
")
	var clean := _run_validator_on(DIR)
	assert_eq(clean["code"], 0, "a folder with only good scripts passes: %s" % clean["text"])
	assert_true(FcProjectValidator.compiles(DIR.path_join("good.gd")), "a good script compiles")
	_write("bad.gd", "extends RefCounted
func broken( -> int:
	return
")
	var broken := _run_validator_on(DIR)
	assert_eq(broken["code"], 1, "a folder with a broken script fails (exit code 1)")
	assert_true(str(broken["text"]).contains("bad.gd does not compile"), "and names the script: %s" % broken["text"])
	assert_true(not str(broken["text"]).contains("good.gd does not compile"), "but not the good one")


func test_invalid_json_is_found_with_its_line() -> void:
	_write("good.json", "{\"a\": 1}")
	_write("bad.json", "{\n\"a\": 1,\n\"b\": \n}")
	var problems := FcProjectValidator.check_json(DIR)
	assert_eq(problems.size(), 1)
	assert_true(_contains(problems, "bad.json") and _contains(problems, "line"))


func test_a_resource_that_needs_a_missing_file_is_found() -> void:
	_write("ok.tres", "[gd_resource type=\"Resource\" format=3]\n\n[resource]\n")
	_write("broken.tres", "[gd_resource type=\"Resource\" load_steps=2 format=3]\n\n[ext_resource type=\"Texture2D\" path=\"res://assets/definitely_not_here.png\" id=\"1_a\"]\n\n[resource]\n")
	var problems := FcProjectValidator.check_resources(DIR)
	assert_true(_contains(problems, "broken.tres"), "the resource with a missing dependency is reported: %s" % str(problems))
	assert_true(not _contains(problems, "ok.tres"), "the good one is not")


func test_assets_that_are_not_imported_are_found_and_gdignore_hides_a_folder() -> void:
	_write("pic.png", "not really a png")
	_write("hidden/.gdignore", "")
	_write("hidden/secret.png", "x")
	_write("clip.ogg", "x")
	_write("clip.ogg.import", "[remap]\nimporter=\"oggvorbisstr\"\n")
	var problems := FcProjectValidator.check_assets(DIR)
	assert_true(_contains(problems, "pic.png has no .import file"), "an asset with no .import file is reported: %s" % str(problems))
	assert_true(_contains(problems, "clip.ogg is not imported"), "an asset whose import is not loadable is reported")
	assert_true(not _contains(problems, "secret.png"), "a folder with .gdignore is skipped, as Godot skips it")


func test_the_audio_data_is_valid_and_each_kind_of_mistake_is_caught() -> void:
	assert_eq(FcProjectValidator.check_audio("res://data/ui/audio.json"), [], "the real audio data passes")
	var good := {"buses": ["UI", "SFX"], "sounds": {"click": {"bus": "UI", "gain_db": -6.0, "synth": {"layers": [{"wave": "sine", "freq": 440, "ms": 50}]}}}}
	assert_eq(FcProjectValidator.check_audio(_write("good_audio.json", JSON.stringify(good))), [])
	var bad_bus := {"buses": ["UI"], "sounds": {"x": {"bus": "Nowhere", "gain_db": 0.0, "synth": {"layers": [{"wave": "sine", "ms": 10}]}}}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a1.json", JSON.stringify(bad_bus))), "not in the bus list"), "a sound on an unknown bus")
	var loud := {"buses": ["SFX"], "sounds": {"x": {"bus": "SFX", "gain_db": 20.0, "synth": {"layers": [{"wave": "sine", "ms": 10}]}}}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a2.json", JSON.stringify(loud))), "allowed -40 to 6"), "a gain that would blow the speakers")
	var empty_sound := {"buses": ["SFX"], "sounds": {"x": {"bus": "SFX", "gain_db": 0.0}}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a3.json", JSON.stringify(empty_sound))), "neither a synth recipe nor a file"), "a sound with nothing to play")
	var missing_file := {"buses": ["SFX"], "sounds": {"x": {"bus": "SFX", "gain_db": 0.0, "file": "res://assets/audio/not_there.ogg"}}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a4.json", JSON.stringify(missing_file))), "does not exist"), "a missing file with no synth fallback")
	var loop_on_sfx := {"buses": ["SFX"], "sounds": {"x": {"bus": "SFX", "gain_db": 0.0, "loop": true, "synth": {"layers": [{"wave": "sine", "ms": 10}]}}}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a5.json", JSON.stringify(loop_on_sfx))), "only Ambience and Music loop"), "a looping effect")
	var no_setting := {"buses": ["Foghorn"], "sounds": {}}
	assert_true(_contains(FcProjectValidator.check_audio(_write("a6.json", JSON.stringify(no_setting))), "no volume setting"), "a bus that has no volume setting")
	assert_true(_contains(FcProjectValidator.check_audio(_write("a7.json", "[1, 2]")), "must be a JSON object"), "not even an object")


func test_every_bus_can_be_turned_down() -> void:
	var audio := FcAudio.new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/audio.json"))
	assert_eq((data["buses"] as Array).size(), 7, "seven buses: UI, SFX, Music, Crowd, Ambience, Commentary, Announcer")
	for bus in data["buses"]:
		assert_true(audio.bus_percent(str(bus)) >= 0, "%s has a volume" % bus)
	audio.free()
