#!/system/bin/sh
# Install-time / runtime config patchers. POSIX sh.

# 用 sed 在保持目标文件 inode/属主/权限不变的前提下改写内容。
sodium_sed_inplace() {
  local f="$1"
  shift
  local tmp="${f}.sodium.tmp"
  sed "$@" "$f" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$f" 2>/dev/null
  local rc=$?
  rm -f "$tmp"
  return $rc
}

# 逐个替换 &lt;key&gt;value&lt;/key&gt; 的文本值。
# 用法：sodium_xml_replace_values <src> <dest> "key=value" ...
sodium_xml_replace_values() {
  local src="$1"
  local dest="$2"
  shift 2
  mkdir -p "${dest%/*}" 2>/dev/null
  cp -fp "$src" "$dest" 2>/dev/null || return 1
  while [ $# -gt 0 ]; do
    local kv="$1"
    local key="${kv%%=*}"
    local val="${kv#*=}"
    sed -i "s|<${key}>[^<]*<|<${key}>${val}<|g" "$dest" 2>/dev/null
    shift
  done
  return 0
}

sodium_patch_thermal_control() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  grep -vE '(<gear_config|cpu=|fps=|<scene_|</scene_|<category_|</category_|<subitem|<level|\.)' "$src" 2>/dev/null \
    | sed -E 's#<(feature_enable_item|feature_safety_test_enable_item|aging_thermal_control_enable_item)[^>]*/>#<\1 booleanVal="false" />#g' \
    | sed -E 's#<(aging_cpu_level_item|high_temp_safety_level_item|game_high_perf_mode_item|normal_mode_item|ota_mode_item|racing_mode_item)[^>]*/>#<\1 intVal="-1" />#g' \
    | tr -s '\n' > "$dest"
  return 0
}

sodium_patch_thermal_config() {
  sodium_xml_replace_values "$1" "$2" \
    'isOpen=0' \
    'more_heat_threshold=550' \
    'heat_threshold=530' \
    'less_heat_threshold=500' \
    'preheat_threshold=480' \
    'preheat_dex_oat_threshold=460' \
    'thermal_battery_temp=0' \
    'is_feature_on=0' \
    'is_upload_log=0' \
    'is_upload_errlog=0'
}

sodium_patch_high_temp_protect() {
  sodium_xml_replace_values "$1" "$2" \
    'isOpen=0' \
    'HighTemperatureProtectSwitch=false' \
    'HighTemperatureShutdownSwitch=false' \
    'HighTemperatureFirstStepSwitch=false' \
    'HighTemperatureProtectFirstStepIn=550' \
    'HighTemperatureProtectFirstStepOut=530' \
    'HighTemperatureProtectThresholdIn=570' \
    'HighTemperatureProtectThresholdOut=550' \
    'HighTemperatureProtectShutDown=750' \
    'MediumTemperatureProtectThreshold=10000' \
    'HighTemperatureDisableFlashSwitch=false' \
    'HighTemperatureDisableFlashLimit=480' \
    'HighTemperatureEnableFlashLimit=470' \
    'HighTemperatureDisableFlashChargeSwitch=false' \
    'HighTemperatureDisableFlashChargeLimit=480' \
    'HighTemperatureEnableFlashChargeLimit=470' \
    'camera_temperature_limit=520' \
    'HighTemperatureControlVideoRecordSwitch=false' \
    'HighTemperatureDisableVideoRecordLimit=550' \
    'HighTemperatureEnableVideoRecordLimit=520' \
    'ToleranceThreshold=50' \
    'ToleranceStart=480' \
    'ToleranceStop=460'
}

sodium_patch_refresh_rate_file() {
  local f="$1"
  local tmp="${f}.sodium.tmp"
  sed -e 's/<!--.*-->//' \
      -e '/<item.*2-2-2-2.*\/>/d' \
      -e 's/2-2-2-2/0-0-0-0/g' \
      -e '/<record/d' "$f" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$f" 2>/dev/null
  local rc=$?
  rm -f "$tmp"
  return $rc
}

sodium_patch_thermallevel_fps() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  cp -fp "$src" "$dest" 2>/dev/null || return 1
  sodium_sed_inplace "$dest" -e 's/fps="[^"]*"/fps="144"/g'
}

sodium_patch_display_perf_list() {
  local src="$1"
  local dest="$2"
  local line skip
  mkdir -p "${dest%/*}" 2>/dev/null
  : > "$dest"
  skip=0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      *'<name>'*)
        skip=0
        case "$line" in
          *'sf.dps.feature'*|*'com.android'*|*'system_server'*|*'/system'*|*'com.color'*|*'com.oppo'*|*'com.oplus'*SmartVolume*)
            skip=0
            echo "  $line" >> "$dest"
            ;;
          *)
            skip=1
            ;;
        esac
        ;;
      '<?xml version="1.0" encoding="UTF-8"?>'|'<filter-conf>'|'</filter-conf>')
        echo "$line" >> "$dest"
        ;;
      *)
        if [ "$skip" = "0" ]; then
          echo "  $line" >> "$dest"
        fi
        ;;
    esac
  done < "$src"
  return 0
}

sodium_patch_resolution_switch() {
  local src="$1"
  local dest="$2"
  [ -r "$src" ] || return 1
  mkdir -p "${dest%/*}" 2>/dev/null
  grep -vE '<item package=|<switchop package=' "$src" > "$dest" 2>/dev/null
  return 0
}

sodium_patch_game_thermal() {
  local src="$1"
  local dest="$2"
  local payload_root="$3"
  mkdir -p "${dest%/*}" 2>/dev/null
  if grep -q 'cluster3' "$src" 2>/dev/null; then
    cp -f "$payload_root/game_thermal_config_4cluster.xml" "$dest"
  else
    cp -f "$payload_root/game_thermal_config_3cluster.xml" "$dest"
  fi
}

sodium_patch_qega() {
  cp -f "$3/QEGA_Config.txt" "$2"
}

sodium_patch_devices_config() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  sed -E \
    -e 's/("battery\.temperate\.range"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"[100,500]"/g' \
    -e 's/("high\.capacity\.battery\.temperate\.range"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"[100,500]"/g' \
    -e 's/("high\.capacity\.threshold"[[:space:]]*:[[:space:]]*)100([,[:space:]]|$)/\185\2/g' \
    "$src" > "$dest" 2>/dev/null
  return $?
}

sodium_patch_charging_config() {
  local src="$1"
  local dest="$2"
  local offset="${3:-50}"
  mkdir -p "${dest%/*}" 2>/dev/null
  awk -F, -v off="$offset" 'BEGIN { OFS="," }
    /:=/ { print; next }
    /^[[:space:]]*[0-9]+,[^,]+,[^,]+/ { $1 = $1 + off; print; next }
    { print }' "$src" > "$dest" 2>/dev/null
  return $?
}

# 只关闭 PowerFeatureConfig.xml 中 IMS 指定的五个特性，保留原文件里的其它特性。
sodium_patch_power_feature_config() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  awk '
    BEGIN {
      off["PSMPowerOptFeature"]=1; off["VideoPowerOptFeature"]=1; off["GamePowerOptFeature"]=1;
      off["OffScreenPowerOptFeature"]=1; off["CameraPowerOptFeature"]=1;
      cur=""
    }
    {
      line=$0
      if (match(line, /<Name>[^<]*<\/Name>/)) {
        name=substr(line, RSTART+6, RLENGTH-13)
        cur=name
        print line
        next
      }
      if (cur in off && line ~ /<Enable>[^<]*<\/Enable>/) {
        gsub(/<Enable>[^<]*<\/Enable>/, "<Enable>0</Enable>", line)
        print line
        next
      }
      print line
    }
  ' "$src" > "$dest" 2>/dev/null
  return $?
}

# 把源文件中的 true 整体替换为 false（用于 QAPE.xml 等未知结构配置）。
sodium_patch_true_to_false() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  sed -E 's/(^|[^[:alnum:]_])true([^[:alnum:]_]|$)/\1false\2/g' "$src" > "$dest" 2>/dev/null
  return $?
}

# 启动/安装期通用空配置复制。
sodium_copy_file() {
  local src="$1"
  local dest="$2"
  mkdir -p "${dest%/*}" 2>/dev/null
  cp -f "$src" "$dest" 2>/dev/null
  return $?
}

