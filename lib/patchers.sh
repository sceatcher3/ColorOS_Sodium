#!/system/bin/sh
# Install-time / runtime config patchers.
sodium_xml_replace_values() {
  local src="$1" dest="$2" expr="" kv key val; shift 2
  for kv in "$@"; do key=${kv%%=*}; val=${kv#*=}; expr="${expr}s|<${key}>[^<]*<|<${key}>${val}<|g;"; done
  mkdir -p "${dest%/*}" 2>/dev/null; cp -fp "$src" "$dest" 2>/dev/null || return 1
  [ -n "$expr" ] && sed -i "$expr" "$dest" 2>/dev/null; return 0
}
sodium_patch_thermal_control() {
  mkdir -p "${2%/*}" 2>/dev/null
  grep -vE '(<gear_config|cpu=|fps=|<scene_|</scene_|<category_|</category_|<subitem|<level|\.)' "$1" 2>/dev/null \
    | sed -E -e 's#<(feature_enable_item|feature_safety_test_enable_item|aging_thermal_control_enable_item)[^>]*/>#<\1 booleanVal="false" />#g' \
             -e 's#<(aging_cpu_level_item|high_temp_safety_level_item|game_high_perf_mode_item|normal_mode_item|ota_mode_item|racing_mode_item)[^>]*/>#<\1 intVal="-1" />#g' \
    | tr -s '\n' > "$2"; return 0
}
sodium_patch_thermal_config() {
  sodium_xml_replace_values "$1" "$2" 'isOpen=0' 'more_heat_threshold=550' 'heat_threshold=530' \
    'less_heat_threshold=500' 'preheat_threshold=480' 'preheat_dex_oat_threshold=460' \
    'thermal_battery_temp=0' 'is_feature_on=0' 'is_upload_log=0' 'is_upload_errlog=0'
}
sodium_patch_high_temp_protect() {
  sodium_xml_replace_values "$1" "$2" 'isOpen=0' 'HighTemperatureProtectSwitch=false' \
    'HighTemperatureShutdownSwitch=false' 'HighTemperatureFirstStepSwitch=false' 'HighTemperatureProtectFirstStepIn=550' \
    'HighTemperatureProtectFirstStepOut=530' 'HighTemperatureProtectThresholdIn=570' 'HighTemperatureProtectThresholdOut=550' \
    'HighTemperatureProtectShutDown=750' 'MediumTemperatureProtectThreshold=10000' 'HighTemperatureDisableFlashSwitch=false' \
    'HighTemperatureDisableFlashLimit=480' 'HighTemperatureEnableFlashLimit=470' 'HighTemperatureDisableFlashChargeSwitch=false' \
    'HighTemperatureDisableFlashChargeLimit=480' 'HighTemperatureEnableFlashChargeLimit=470' 'camera_temperature_limit=520' \
    'HighTemperatureControlVideoRecordSwitch=false' 'HighTemperatureDisableVideoRecordLimit=550' 'HighTemperatureEnableVideoRecordLimit=520' \
    'ToleranceThreshold=50' 'ToleranceStart=480' 'ToleranceStop=460'
}
sodium_patch_refresh_rate_file() {
  local f="$1" tmp="$1.sodium.tmp" rc
  sed -e 's/<!--.*-->//' -e '/<item.*2-2-2-2.*\/>/d' -e 's/2-2-2-2/0-0-0-0/g' -e '/<record/d' "$f" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$f" 2>/dev/null; rc=$?; rm -f "$tmp"; return $rc
}
sodium_patch_thermallevel_fps() { mkdir -p "${2%/*}" 2>/dev/null; sed 's/fps="[^"]*"/fps="144"/g' "$1" > "$2" 2>/dev/null; }
sodium_patch_display_perf_list() {
  mkdir -p "${2%/*}" 2>/dev/null
  awk '
    /^<\?xml version="1.0" encoding="UTF-8"\?>$|^<filter-conf>$|^<\/filter-conf>$/ { print; next }
    /<name>/ { if ($0 ~ /sf\.dps\.feature|com\.android|system_server|\/system|com\.color|com\.oppo|com\.oplus.*SmartVolume/) { skip=0; print "  " $0 } else skip=1; next }
    { if (!skip) print "  " $0 }
  ' "$1" > "$2" 2>/dev/null; return 0
}
sodium_patch_resolution_switch() { [ -r "$1" ] || return 1; mkdir -p "${2%/*}" 2>/dev/null; grep -vE '<item package=|<switchop package=' "$1" > "$2" 2>/dev/null; return 0; }
sodium_patch_game_thermal() {
  mkdir -p "${2%/*}" 2>/dev/null
  if grep -q 'cluster3' "$1" 2>/dev/null; then cp -f "$3/game_thermal_config_4cluster.xml" "$2"; else cp -f "$3/game_thermal_config_3cluster.xml" "$2"; fi
}
sodium_patch_qega() { cp -f "$3/QEGA_Config.txt" "$2"; }
sodium_patch_devices_config() {
  mkdir -p "${2%/*}" 2>/dev/null
  sed -E -e 's/("battery\.temperate\.range"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"[100,500]"/g' \
    -e 's/("high\.capacity\.battery\.temperate\.range"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"[100,500]"/g' \
    -e 's/("high\.capacity\.threshold"[[:space:]]*:[[:space:]]*)100([,[:space:]]|$)/\185\2/g' "$1" > "$2" 2>/dev/null; return $?
}
sodium_patch_charging_config() {
  mkdir -p "${2%/*}" 2>/dev/null
  awk -F, -v off="${3:-50}" 'BEGIN { OFS="," } /:=/ { print; next }
    /^[[:space:]]*[0-9]+,[^,]+,[^,]+/ { $1 = $1 + off; print; next } { print }' "$1" > "$2" 2>/dev/null; return $?
}
sodium_patch_power_feature_config() {
  mkdir -p "${2%/*}" 2>/dev/null
  awk 'BEGIN { off["PSMPowerOptFeature"]=1; off["VideoPowerOptFeature"]=1; off["GamePowerOptFeature"]=1; off["OffScreenPowerOptFeature"]=1; off["CameraPowerOptFeature"]=1; cur="" }
    { if (match($0, /<Name>[^<]*<\/Name>/)) { cur=substr($0, RSTART+6, RLENGTH-13); print; next }
      if (cur in off && $0 ~ /<Enable>[^<]*<\/Enable>/) gsub(/<Enable>[^<]*<\/Enable>/, "<Enable>0</Enable>"); print }' "$1" > "$2" 2>/dev/null; return $?
}
sodium_patch_true_to_false() { mkdir -p "${2%/*}" 2>/dev/null; sed -E 's/(^|[^[:alnum:]_])true([^[:alnum:]_]|$)/\1false\2/g' "$1" > "$2" 2>/dev/null; return $?; }
