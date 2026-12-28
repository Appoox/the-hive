#!/bin/bash
# Every warning of the engine about a script, as the editor would show them: warnings.sh | warnings.sh sim game tools sim_tests
# On a copy of the project in which each of them is an error, so that they turn up without the editor.
source "$(dirname "$0")/env.sh"; copy="$KIT/out/warnings"; log="$KIT/out/warnings.log"; cd "$PROJECT"; rm -rf "$copy"; mkdir -p "$copy"
git ls-files -z -co --exclude-standard | xargs -0 cp --parents -t "$copy"; rm -rf "$copy/tools/checks"
{ echo; echo "[debug]"; echo; for w in unassigned_variable unassigned_variable_op_assign unused_variable unused_local_constant unused_private_class_variable unused_parameter unused_signal shadowed_variable shadowed_variable_base_class \
	shadowed_global_identifier unreachable_code unreachable_pattern standalone_expression standalone_ternary incompatible_ternary unsafe_void_return static_called_on_instance missing_tool redundant_static_unload redundant_await \
	assert_always_true assert_always_false integer_division narrowing_conversion int_as_enum_without_cast int_as_enum_without_match enum_variable_without_default empty_file deprecated_keyword confusable_identifier \
	confusable_local_declaration confusable_local_usage confusable_capture_reassignment confusable_temporary_modification onready_with_cast property_used_as_function constant_used_as_function function_used_as_property; do echo "gdscript/warnings/$w=2"; done; } > "$KIT/out/warnings.cfg"
for i in 1 2; do XDG_DATA_HOME="$(own warnings)" timeout 300 "$GODOT" --headless --path "$copy" --import > /dev/null 2>&1; done; cat "$KIT/out/warnings.cfg" >> "$copy/project.godot"
XDG_DATA_HOME="$(own warnings)" timeout 300 "$GODOT" --headless --path "$copy" -s "$KIT/measure/load_all.gd" -- ${@:-sim game tools} 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$log"
grep -A2 "treated as error" "$log" | grep -o "Parse Error: .*\|res://[a-z_/]*\.gd:[0-9]*" | paste - - | sed 's/ (Warning treated as error.)//; s/Parse Error: //' | sort -u | awk -F'\t' '{print $2": "$1}' | sort
found=$(grep -c 'treated as error' "$log"); echo "$found warnings in $(sed -n 's/^LOADED //p' "$log") scripts"; rm -rf "$copy"; [ "$found" = 0 ]
