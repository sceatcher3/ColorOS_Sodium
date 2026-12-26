#!/system/bin/sh
# Thermal spoofing and Horae-adjacent nodes.
sodium_spoof_thermal_zones() {
  local tz type val
  for tz in /sys/class/thermal/thermal_zone*; do
    [ -r "$tz/type" ] && [ -e "$tz/emul_temp" ] || continue
    type=""; IFS= read -r type 2>/dev/null < "$tz/type"
    case "$type" in
      pm8550_gpio03_usr|pm8550vs_g_tz|pm8550b_tz|pm8550vs_c_tz|pa-therm2-sys3) val="$1" ;;
      rear-tof-therm|cam-flash-therm) val="$4" ;; batt-therm|usb-therm) val="$2" ;;
      wlan-therm|xo-therm|oplus_thermal_ipa) val="$5" ;; board_temp|ap_ntc|ltepa_ntc|nrpa_ntc|wcn_temp) val="$6" ;;
      shell*) val="$3" ;; cpu-hw-trip*) val="$7" ;; *) val="" ;;
    esac
    [ -n "$val" ] && sodium_set "$val" "$tz/emul_temp"
  done
}
sodium_apply_thermal() {
  local cpu batt shellz cam wifi board shellp hwtrip i exp cur line gu
  [ "$ENABLE_THERMAL_UNLOCK" = 1 ] || return 0
  case "$THERMAL_MODE" in
    off) return 0 ;;
    extreme) cpu=29500; batt=29500; shellz=33000; shellp=29500; cam=29500; wifi=29500; board=29500 ;;
    balanced) cpu=38000; batt=35000; shellz=42000; shellp=32000; cam=36000; wifi=36000; board=36000 ;;
    *)
      [ "$THERMAL_MODE" = custom ] || sodium_log "unknown THERMAL_MODE=$THERMAL_MODE, using config values"
      cpu=${CPU_ZONE_TEMP:-29500}; batt=${BATTERY_ZONE_TEMP:-29500}; shellz=${SHELL_ZONE_TEMP:-33000}
      shellp=${SHELL_PROC_TEMP:-29500}; cam=${CAMERA_ZONE_TEMP:-29500}; wifi=${WIFI_ZONE_TEMP:-29500}; board=${BOARD_ZONE_TEMP:-29500} ;;
  esac
  hwtrip=${CPU_HW_TRIP_TEMP:-105000}
  if [ "$SPOOF_THERMAL_ZONES" = 1 ]; then
    sodium_spoof_thermal_zones "$cpu" "$batt" "$shellz" "$cam" "$wifi" "$board" "$hwtrip"
    [ "$SODIUM_LOOP" = 0 ] && command -v dumpsys >/dev/null 2>&1 && dumpsys horae testmode >/dev/null 2>&1
    if [ -e /proc/shell-temp ]; then
      exp=""; cur=""; i=0; while [ "$i" -le 9 ]; do exp="${exp}${i} ${shellp}
"; i=$((i + 1)); done
      while IFS= read -r line || [ -n "$line" ]; do cur="${cur}${line}
"; done 2>/dev/null < /proc/shell-temp
      if [ "$cur" != "$exp" ]; then i=0; while [ "$i" -le 9 ]; do sodium_set "$i $shellp" /proc/shell-temp 1; i=$((i + 1)); done; fi
    fi
    if [ "$GAUGE_UPDATE" = 1 ] && [ -d /proc/oplus-votable/GAUGE_UPDATE ]; then
      gu=/proc/oplus-votable/GAUGE_UPDATE
      [ "$SODIUM_LOOP" = 0 ] && chmod 0666 "$gu/force_val" "$gu/force_active" 2>/dev/null
      sodium_set 1000 "$gu/force_val"; sodium_set 1 "$gu/force_active"
    fi
  fi
  [ "$DISABLE_IPA_LIMIT" = 1 ] && [ -f /sys/devices/platform/oplus-thermal/clt_state_limit ] && sodium_set "0 0 0 0 0 0" /sys/devices/platform/oplus-thermal/clt_state_limit
  return 0
}
sodium_patch_refresh_rate_runtime() {
  local f=/data/system/refresh_rate_config.xml b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && [ "$ENABLE_DATA_PATCH" = 1 ] && [ "$PATCH_REFRESH_RATE_DATA" = 1 ] || return 0
  [ -f "$f" ] || return 0; [ -d "${b%/*}" ] || mkdir -p "${b%/*}" 2>/dev/null
  [ -f "$b" ] || cp -fp "$f" "$b" 2>/dev/null; sodium_patch_refresh_rate_file "$f"
}
sodium_restore_refresh_rate_runtime() {
  local f=/data/system/refresh_rate_config.xml b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  [ -f "$b" ] && [ -f "$f" ] && cat "$b" > "$f" 2>/dev/null; return 0
}
