#!/system/bin/sh
# Thermal spoofing + Horae-adjacent nodes

sodium_spoof_thermal_zones() {
  local cpu="$1" batt="$2" shellz="$3" cam="$4" wifi="$5" board="$6" hwtrip="$7"
  local tz type val
  for tz in /sys/class/thermal/thermal_zone*; do
    [ -r "$tz/type" ] || continue
    [ -e "$tz/emul_temp" ] || continue
    type=$(cat "$tz/type" 2>/dev/null)
    val=""
    case "$type" in
      pm8550_gpio03_usr|pm8550vs_g_tz|pm8550b_tz|pm8550vs_c_tz|pa-therm2-sys3)
        val="$cpu" ;;
      rear-tof-therm|cam-flash-therm)
        val="$cam" ;;
      batt-therm|usb-therm)
        val="$batt" ;;
      wlan-therm|xo-therm|oplus_thermal_ipa)
        val="$wifi" ;;
      board_temp|ap_ntc|ltepa_ntc|nrpa_ntc|wcn_temp)
        val="$board" ;;
      shell*)
        val="$shellz" ;;
      cpu-hw-trip*)
        val="$hwtrip" ;;
    esac
    [ -n "$val" ] && sodium_set "$val" "$tz/emul_temp"
  done
}

sodium_apply_thermal() {
  local cpu batt shellz cam wifi board shellp hwtrip
  [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || return 0
  case "$THERMAL_MODE" in
    off)
      return 0
      ;;
    extreme)
      cpu=29500; batt=29500; shellz=33000; shellp=29500; cam=29500; wifi=29500; board=29500
      ;;
    balanced)
      cpu=38000; batt=35000; shellz=42000; shellp=32000; cam=36000; wifi=36000; board=36000
      ;;
    custom)
      cpu=${CPU_ZONE_TEMP:-29500}
      batt=${BATTERY_ZONE_TEMP:-29500}
      shellz=${SHELL_ZONE_TEMP:-33000}
      shellp=${SHELL_PROC_TEMP:-29500}
      cam=${CAMERA_ZONE_TEMP:-29500}
      wifi=${WIFI_ZONE_TEMP:-29500}
      board=${BOARD_ZONE_TEMP:-29500}
      ;;
    *)
      sodium_log "unknown THERMAL_MODE=$THERMAL_MODE, using config values"
      cpu=${CPU_ZONE_TEMP:-29500}
      batt=${BATTERY_ZONE_TEMP:-29500}
      shellz=${SHELL_ZONE_TEMP:-33000}
      shellp=${SHELL_PROC_TEMP:-29500}
      cam=${CAMERA_ZONE_TEMP:-29500}
      wifi=${WIFI_ZONE_TEMP:-29500}
      board=${BOARD_ZONE_TEMP:-29500}
      ;;
  esac
  hwtrip=${CPU_HW_TRIP_TEMP:-105000}

  if [ "$SPOOF_THERMAL_ZONES" = "1" ]; then
    sodium_spoof_thermal_zones "$cpu" "$batt" "$shellz" "$cam" "$wifi" "$board" "$hwtrip"
    if [ "$SODIUM_LOOP" = "0" ] && command -v dumpsys >/dev/null 2>&1; then
      dumpsys horae testmode >/dev/null 2>&1
    fi
    if [ -e /proc/shell-temp ]; then
      local i=0
      while [ "$i" -le 9 ]; do
        sodium_set "$i $shellp" /proc/shell-temp 1
        i=$((i + 1))
      done
    fi
    if [ "$GAUGE_UPDATE" = "1" ] && [ -d /proc/oplus-votable/GAUGE_UPDATE ]; then
      local gu=/proc/oplus-votable/GAUGE_UPDATE
      chmod 0666 "$gu/force_val" "$gu/force_active" 2>/dev/null
      sodium_set 1000 "$gu/force_val"
      sodium_set 1 "$gu/force_active"
    fi
  fi
  if [ "$DISABLE_IPA_LIMIT" = "1" ] && [ -f /sys/devices/platform/oplus-thermal/clt_state_limit ]; then
    sodium_set "0 0 0 0 0 0" /sys/devices/platform/oplus-thermal/clt_state_limit
  fi
  return 0
}

sodium_patch_refresh_rate_runtime() {
  local f=/data/system/refresh_rate_config.xml
  local b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || return 0
  [ "$ENABLE_DATA_PATCH" = "1" ] || return 0
  [ "$PATCH_REFRESH_RATE_DATA" = "1" ] || return 0
  [ -f "$f" ] || return 0
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null
  if [ ! -f "$b" ]; then
    cp -fp "$f" "$b" 2>/dev/null
  fi
  sodium_patch_refresh_rate_file "$f"
}

# 反向：卸载时把安装前的数据文件写回。
sodium_restore_refresh_rate_runtime() {
  local f=/data/system/refresh_rate_config.xml
  local b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  if [ -f "$b" ] && [ -f "$f" ]; then
    cat "$b" > "$f" 2>/dev/null
  fi
}

