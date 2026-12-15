#!/system/bin/sh
# ColorOS_Sodium install-time overlay generator.
# 这里只把要覆盖的文件写进模块目录，由 KernelSU 元模块在启动时挂载；
# 本脚本不会执行任何 mount / bind。

SODIUM_INSTALL_LOG="$SODIUM_STATE_DIR/log/install.log"
SODIUM_MANIFEST="$SODIUM_STATE_DIR/overlay_manifest.txt"
SODIUM_USED_PARTITIONS=""
SODIUM_STAGE_ROOT=""

sodium_install_log() {
  mkdir -p "$SODIUM_STATE_DIR/log" 2>/dev/null
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$*" >> "$SODIUM_INSTALL_LOG" 2>/dev/null
  ui_print "$*"
}

sodium_install_abort() {
  ui_print "! $*"
  abort "! $*"
}

sodium_detect_metamodule() {
  local meta="" d val id name kind layout
  if [ -e /data/adb/metamodule/module.prop ]; then
    meta=$(readlink -f /data/adb/metamodule 2>/dev/null)
    [ -n "$meta" ] || meta="/data/adb/metamodule"
  fi
  if [ -z "$meta" ]; then
    for d in /data/adb/modules/*; do
      [ -f "$d/module.prop" ] || continue
      grep -q '^metamodule=' "$d/module.prop" 2>/dev/null || continue
      val=$(grep '^metamodule=' "$d/module.prop" | head -n 1 | cut -d= -f2)
      case "$val" in
        1|true|TRUE|True)
          if [ ! -f "$d/disable" ] && [ ! -f "$d/remove" ]; then
            meta="$d"
            break
          fi
          ;;
      esac
    done
  fi
  if [ -z "$meta" ] || [ ! -f "$meta/module.prop" ]; then
    sodium_install_abort "未检测到 KernelSU 元模块。ColorOS_Sodium 不执行任何自挂载，必须安装元模块（推荐 Magic Mount-rs 或 Hybrid Mount）后重试。"
  fi
  if [ -f "$meta/disable" ] || [ -f "$meta/remove" ]; then
    sodium_install_abort "检测到元模块处于禁用/待移除状态，请先启用元模块并重启后再安装。"
  fi
  id=$(grep '^id=' "$meta/module.prop" | head -n 1 | cut -d= -f2-)
  name=$(grep '^name=' "$meta/module.prop" | head -n 1 | cut -d= -f2-)
  kind=unknown
  layout=top
  case "$id" in
    *magic_mount*|*magic-mount*|magic_mount*)
      kind=magic; layout=system ;;
    *hybrid_mount*|*hybrid-mount*)
      kind=hybrid; layout=top ;;
    *overlayfs*|*meta-overlay*)
      kind=overlayfs; layout=top ;;
    *nomount*|*mountify*)
      kind=other; layout=top ;;
  esac
  if [ "$kind" = "unknown" ]; then
    local lower
    lower=$(printf '%s' "$name" | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz')
    case "$lower" in
      *magic*mount*) kind=magic; layout=system ;;
      *hybrid*mount*) kind=hybrid; layout=top ;;
      *overlayfs*) kind=overlayfs; layout=top ;;
    esac
  fi
  SODIUM_META_DIR="$meta"
  SODIUM_META_ID="$id"
  SODIUM_META_NAME="$name"
  SODIUM_META_KIND="$kind"
  SODIUM_LAYOUT="$layout"
  sodium_install_log "检测到元模块：$id ($name)，挂载布局：$layout"
}

sodium_check_conflicts() {
  local d id conflict
  conflict=""
  for d in /data/adb/modules/* /data/adb/modules_update/*; do
    [ -f "$d/module.prop" ] || continue
    id=$(grep '^id=' "$d/module.prop" | head -n 1 | cut -d= -f2-)
    case "$id" in
      IMS_VAROS|IMS|extreme_gt)
        if [ ! -f "$d/disable" ] && [ ! -f "$d/remove" ]; then
          conflict="$conflict $id"
        fi
        ;;
    esac
  done
  if [ -n "$conflict" ]; then
    sodium_install_abort "检测到仍在启用的旧模块：$conflict。请先卸载或禁用它们，再安装 ColorOS_Sodium，避免自挂载冲突。"
  fi
}

sodium_detect_device() {
  SODIUM_IS_QCOM=0
  if [ "$(getprop ro.hardware 2>/dev/null)" = "qcom" ]; then
    SODIUM_IS_QCOM=1
  fi
  SODIUM_SOC=$(getprop ro.board.platform 2>/dev/null)
  local brand model android rom
  brand=$(getprop ro.product.brand 2>/dev/null)
  model=$(getprop ro.product.model 2>/dev/null)
  android=$(getprop ro.build.version.release 2>/dev/null)
  rom=$(getprop ro.build.version.oplusrom 2>/dev/null)
  [ -n "$rom" ] || rom=$(getprop ro.build.version.opporom 2>/dev/null)
  [ -n "$rom" ] || rom=$(getprop ro.build.version.rom 2>/dev/null)
  sodium_install_log "设备：$brand $model / Android $android / ROM $rom / SoC $SODIUM_SOC"
  case "$brand" in
    OPPO|OnePlus|realme|OPPO*|OnePlus*|realme*|*)
      case "$brand" in
        OPPO|OnePlus|realme|OPPO*|OnePlus*|realme*) ;;
        *)
          if [ -z "$rom" ]; then
            sodium_install_log "! 未检测到 ColorOS/RealmeUI/OxygenOS 标识，继续安装，但部分功能可能无效"
          fi
          ;;
      esac
      ;;
  esac
}

sodium_note_partition() {
  local part="${1%%/*}"
  case " $SODIUM_USED_PARTITIONS " in
    *" $part "*) ;;
    *) SODIUM_USED_PARTITIONS="$SODIUM_USED_PARTITIONS $part" ;;
  esac
}

sodium_dest_relative() {
  local rel="$1"
  case "$SODIUM_LAYOUT" in
    system)
      case "$rel" in
        system/*) echo "$rel" ;;
        *) echo "system/$rel" ;;
      esac
      ;;
    *) echo "$rel" ;;
  esac
}

sodium_target_path() {
  echo "$SODIUM_STAGE_ROOT/$(sodium_dest_relative "$1")"
}

sodium_record_overlay() {
  local rel="$1"
  local dest_rel="$2"
  mkdir -p "$SODIUM_STATE_DIR" 2>/dev/null
  printf '%s|%s\n' "$rel" "$dest_rel" >> "$SODIUM_MANIFEST"
  sodium_note_partition "$rel"
}

# 直接写入固定负载文件，并登记到挂载清单
sodium_install_payload() {
  local src="$1"
  local rel="$2"
  local dest_rel dest
  dest_rel=$(sodium_dest_relative "$rel")
  dest="$SODIUM_STAGE_ROOT/$dest_rel"
  mkdir -p "${dest%/*}" 2>/dev/null
  cp -f "$src" "$dest" 2>/dev/null || return 1
  sodium_record_overlay "$rel" "$dest_rel"
  return 0
}

sodium_build_find_expr() {
  local n expr=""
  for n in \
    'sys_thermal_control_config*.xml' \
    'sys_thermal_config.xml' \
    'sys_high_temp_protect*.xml' \
    'refresh_rate_config.xml' \
    'thermallevel_to_fps.xml' \
    'oppo_display_perf_list.xml' \
    'multimedia_display_perf_list.xml' \
    'sys_resolution_switch_config.xml' \
    'game_thermal_config.xml' \
    'QEGA_Config.txt' \
    'devices_config.json' \
    'charging_*.txt' \
    'orms_core_config.xml' \
    'uahconfig.pb' \
    'oiface.config' \
    'perfboostsconfig.xml' \
    'qapeboostsconfig.xml' \
    'qapeconfigstore.xml' \
    'QAPE.xml' \
    'factorsconfig.xml' \
    'qapegameconfig.txt' \
    'QGPE.xml' \
    'QGPEActionMap.xml' \
    'PowerFeatureConfig.xml' \
    'GamePowerOptFeature.xml' \
    'CameraPowerOptFeature.xml' \
    'OffScreenPowerOptFeature.xml' \
    'PSMPowerOptFeature.xml' \
    'VideoPowerOptFeature.xml' \
    'power_app_cfg.xml' \
    'powerscntbl.xml' \
    'powercontable.xml' \
    'breakwhiteapplist.xml' \
    'thermalbreakboostconfig.xml' \
    'gbe.cfg' \
    'xgf.cfg' \
    'fstb.cfg' \
    'fteh.cfg' \
  ; do
    if [ -z "$expr" ]; then
      expr="-name '$n'"
    else
      expr="$expr -o -name '$n'"
    fi
  done
  SODIUM_FIND_EXPR="$expr"
}

sodium_scan_overlay() {
  local parts="" p d soc base rel dest dest_rel src
  local scan_list="$SODIUM_STATE_DIR/tmp/scan.list"
  mkdir -p "$SODIUM_STATE_DIR/tmp" "$SODIUM_STAGE_ROOT" 2>/dev/null
  : > "$scan_list"
  for p in vendor product system_ext odm my_product my_stock my_heytap my_carrier my_region my_preload my_engineering my_manifest my_company my_bigball; do
    if [ -d "/$p" ]; then
      parts="$parts /$p"
    elif [ -d "/system/$p" ] && [ "$p" = "vendor" -o "$p" = "product" -o "$p" = "system_ext" -o "$p" = "odm" ]; then
      parts="$parts /system/$p"
    fi
  done
  [ -n "$parts" ] || parts="/vendor"
  eval "find $parts -maxdepth 10 -type f \\( $SODIUM_FIND_EXPR \\) -print" 2>/dev/null >> "$scan_list"
  eval "find /system -maxdepth 10 \\( -path /system/vendor -o -path /system/product -o -path /system/system_ext -o -path /system/odm \\) -prune -o -type f \\( $SODIUM_FIND_EXPR \\) -print" 2>/dev/null >> "$scan_list"
  sort -u "$scan_list" > "$scan_list.sorted" 2>/dev/null
  while IFS= read -r src; do
    [ -n "$src" ] && [ -f "$src" ] || continue
    base=${src##*/}
    rel=${src#/}
    dest_rel=$(sodium_dest_relative "$rel")
    dest="$SODIUM_STAGE_ROOT/$dest_rel"
    mkdir -p "${dest%/*}" 2>/dev/null
    case "$base" in
      sys_thermal_control_config*.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_thermal_control "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      sys_thermal_config.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_thermal_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      sys_high_temp_protect*.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_high_temp_protect "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      refresh_rate_config.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        cp -fp "$src" "$dest" 2>/dev/null && sodium_patch_refresh_rate_file "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      thermallevel_to_fps.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_thermallevel_fps "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      oppo_display_perf_list.xml|multimedia_display_perf_list.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_display_perf_list "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      sys_resolution_switch_config.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_resolution_switch "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      game_thermal_config.xml)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_game_thermal "$src" "$dest" "$MODPATH/payloads/coloros" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      QEGA_Config.txt)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_qega "$src" "$dest" "$MODPATH/payloads/coloros" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      devices_config.json)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_devices_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      charging_*.txt)
        [ "$ENABLE_THERMAL_UNLOCK" = "1" ] || continue
        sodium_patch_charging_config "$src" "$dest" "${CHARGING_TEMP_OFFSET:-50}" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      orms_core_config.xml)
        [ "$ENABLE_SCHEDULER_BLOCK" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/orms/orms_core_config.xml" "$rel"
        ;;
      uahconfig.pb)
        [ "$ENABLE_SCHEDULER_BLOCK" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/uah/uahconfig.pb" "$rel"
        ;;
      oiface.config)
        [ "$ENABLE_SCHEDULER_BLOCK" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/oiface/oiface.config" "$rel"
        ;;
      perfboostsconfig.xml|qapeboostsconfig.xml|qapeconfigstore.xml|factorsconfig.xml|qapegameconfig.txt|QGPE.xml|QGPEActionMap.xml)
        [ "$SODIUM_IS_QCOM" = "1" ] && [ "$ENABLE_QUALCOMM_MISC" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/qcom/$base" "$rel"
        ;;
      PowerFeatureConfig.xml)
        [ "$SODIUM_IS_QCOM" = "1" ] && [ "$ENABLE_QUALCOMM_MISC" = "1" ] || continue
        sodium_patch_power_feature_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      QAPE.xml)
        [ "$SODIUM_IS_QCOM" = "1" ] && [ "$ENABLE_QUALCOMM_MISC" = "1" ] || continue
        sodium_patch_true_to_false "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel"
        ;;
      GamePowerOptFeature.xml|CameraPowerOptFeature.xml|OffScreenPowerOptFeature.xml|PSMPowerOptFeature.xml|VideoPowerOptFeature.xml)
        [ "$SODIUM_IS_QCOM" = "1" ] && [ "$ENABLE_QUALCOMM_MISC" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/qcom/PowerOptFeatureEmpty.xml" "$rel"
        ;;
      power_app_cfg.xml|powerscntbl.xml|powercontable.xml)
        [ "$SODIUM_IS_QCOM" = "0" ] && [ "$ENABLE_MTK_MISC" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/mtk/$base" "$rel"
        ;;
      breakwhiteapplist.xml|thermalbreakboostconfig.xml|gbe.cfg|xgf.cfg|fstb.cfg|fteh.cfg)
        [ "$SODIUM_IS_QCOM" = "0" ] && [ "$ENABLE_MTK_MISC" = "1" ] || continue
        sodium_install_payload "$MODPATH/payloads/mtk/empty" "$rel"
        ;;
    esac
  done < "$scan_list.sorted"
  rm -f "$scan_list" "$scan_list.sorted"

  # MTK /vendor/etc/thermal 通配替换（仅在存在 disable_* 或 fix_ttj_95.conf 的设备上执行）
  if [ "$SODIUM_IS_QCOM" = "0" ] && [ "$ENABLE_THERMAL_UNLOCK" = "1" ] && [ -d /vendor/etc/thermal ]; then
    local tdir=/vendor/etc/thermal
    if [ -f "$tdir/fix_ttj_95.conf" ] || [ -f "$tdir/disable_skin_control.conf" ]; then
      for src in "$tdir"/*; do
        [ -f "$src" ] || continue
        base=${src##*/}
        case "$base" in
          disable_*|fix_ttj_95.conf) ;;
          fix_ttj_85.conf)
            if [ -f "$tdir/fix_ttj_95.conf" ]; then src="$tdir/fix_ttj_95.conf"; fi
            ;;
          *)
            if [ -f "$tdir/disable_skin_control.conf" ]; then
              src="$tdir/disable_skin_control.conf"
            elif [ -f "$tdir/fix_ttj_95.conf" ]; then
              src="$tdir/fix_ttj_95.conf"
            else
              continue
            fi
            ;;
        esac
        sodium_install_payload "$src" "vendor/etc/thermal/$base"
      done
    fi
  fi

  # Dimensity 1100/1200 旧平台静态文件
  soc="$SODIUM_SOC"
  case "$ENABLE_LEGACY_D1X00:$soc" in
    1:mt6891|1:mt6893|1:mt6889|auto:mt6891|auto:mt6893|auto:mt6889)
      if [ "$SODIUM_IS_QCOM" = "0" ]; then
        for base in power_app_cfg.xml powercontable.xml powerscntbl.xml; do
          sodium_install_payload "$MODPATH/payloads/d1x00/$base" "vendor/etc/$base"
          if [ -d /odm/etc/powerhal ]; then
            sodium_install_payload "$MODPATH/payloads/d1x00/$base" "odm/etc/powerhal/$base"
          fi
        done
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/ht120.mtc" "vendor/etc/.tp/.ht120.mtc"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal_policy_08" "vendor/etc/.tp/.thermal_policy_08"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal.conf" "vendor/etc/.tp/thermal.conf"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal.off.conf" "vendor/etc/.tp/thermal.off.conf"
      fi
      ;;
  esac
}

sodium_write_system_prop() {
  local out="$MODPATH/system.prop"
  {
    echo "# Generated by ColorOS_Sodium at install time"
    if [ "$ENABLE_SCHEDULER_BLOCK" = "1" ]; then
      cat <<'PROPS'
persist.sys.orms.name=
ro.oplus.osense.uaf_enable=false
ro.oplus.osense.uaf_vip_binder_enable=false
persist.oplus.osense.uaf_key_thread_enable=false
ro.oplus.osense.uaf_key_thread_enable=false
ro.oplus.osense.uaf_qos_enable=false
ro.oplus.osense.uaf_scene_enable=false
sys.osense.enable_cpu_limit_kill=false
persist.sys.oiface.feature=
persist.sys.hardcoder.name=
persist.sys.oiface.control=0
persist.vendor.enable.cpulimit=false
PROPS
    fi
    if [ "$ENABLE_THERMAL_UNLOCK" = "1" ]; then
      cat <<'PROPS'
persist.sys.horae.enable=0
persist.sys.environment.temp=25
persist.sys.oplus.wifi.sla.game_high_temperature=50
PROPS
    fi
    if [ "$SODIUM_IS_QCOM" = "1" ] && [ "$ENABLE_QUALCOMM_MISC" = "1" ]; then
      cat <<'PROPS'
ro.vendor.perf.qape=false
ro.vendor.perf.qgpe=false
persist.debug.coresight.config=
vendor.bluetooth.startbtlogger=false
persist.logd.diag.tcpdump=0
persist.sys.qseelogd=false
persist.sys.ssr.enable_debug=false
PROPS
    fi
    if [ "$SODIUM_IS_QCOM" = "0" ] && [ "$ENABLE_MTK_MISC" = "1" ]; then
      cat <<'PROPS'
persist.vendor.powerhal.enable=0
vendor.performance.gbe=0
vendor.performance.frs.tz_name=
vendor.performance.frs.temp_src=
ro.vendor.magt.mtk_magt_support=0
PROPS
    fi
  } > "$out"
  set_perm "$out" 0 0 0644 2>/dev/null
}

sodium_backup_props() {
  local f="$MODPATH/system.prop"
  local b="$SODIUM_STATE_DIR/backup/props.bak"
  local line key val
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null
  [ -f "$b" ] || : > "$b"
  while IFS= read -r line; do
    case "$line" in
      ''|'#'*) continue ;;
    esac
    key=${line%%=*}
    [ -n "$key" ] || continue
    if grep -q "^${key}=" "$b" 2>/dev/null; then
      continue
    fi
    val=$(getprop "$key" 2>/dev/null)
    printf '%s=%s\n' "$key" "$val" >> "$b"
  done < "$f"
}

sodium_install_data_patch() {
  local f=/data/system/refresh_rate_config.xml
  local b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  [ "$ENABLE_THERMAL_UNLOCK" = "1" ] && [ "$ENABLE_DATA_PATCH" = "1" ] || return 0
  [ -f "$f" ] || return 0
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null
  if [ ! -f "$b" ]; then
    cp -fp "$f" "$b" 2>/dev/null
  fi
  sodium_patch_refresh_rate_file "$f" && sodium_install_log "已修正 /data/system/refresh_rate_config.xml（安装时）"
}

sodium_toml_add_array_entries() {
  local file="$1"
  local key="$2"
  local add="$3"
  local tmp="${file}.sodium.tmp"
  awk -v key="$key" -v add="$add" '
    function addquoted(s,    rest, q) {
      rest = s
      while (match(rest, /"[^"]*"/)) {
        q = substr(rest, RSTART + 1, RLENGTH - 2)
        if (!(q in seen)) { seen[q] = 1; cnt++; arr[cnt] = q }
        rest = substr(rest, RSTART + RLENGTH)
      }
    }
    function emit(    i, out) {
      for (i = 1; i <= nadd; i++) {
        if (addarr[i] != "" && !(addarr[i] in seen)) { seen[addarr[i]] = 1; cnt++; arr[cnt] = addarr[i] }
      }
      out = ""
      for (i = 1; i <= cnt; i++) {
        out = out (i > 1 ? ", " : "") "\"" arr[i] "\""
      }
      print key " = [" out "]"
    }
    BEGIN { nadd = split(add, addarr, /[ \t]+/); found = 0; collecting = 0 }
    {
      if (!found && $0 ~ ("^[ \t]*" key "[ \t]*=")) {
        found = 1
        addquoted($0)
        if ($0 ~ /\[/ && $0 !~ /\]/) {
          collecting = 1
        } else {
          emit()
        }
        next
      }
      if (collecting) {
        addquoted($0)
        if ($0 ~ /\]/) { emit(); collecting = 0 }
        next
      }
      print
    }
    END { if (!found) emit() }
  ' "$file" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  [ -s "$tmp" ] || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$file" 2>/dev/null
  local rc=$?
  rm -f "$tmp"
  return $rc
}

sodium_meta_backup_path() {
  local safe
  safe=$(printf '%s' "$1" | sed 's|/|_|g')
  echo "$SODIUM_STATE_DIR/backup/meta_${safe}.orig"
}

sodium_meta_add_partitions() {
  local file="$1"
  local key="$2"
  local parts="$3"
  local b tmp
  [ -n "$parts" ] || return 0
  if [ ! -f "$file" ]; then
    mkdir -p "${file%/*}" 2>/dev/null
    case "$key" in
      partitions)
        printf 'mountsource = "KSU"\numount = false\npartitions = []\n' > "$file"
        ;;
      *)
        printf '%s = []\n' "$key" > "$file"
        ;;
    esac
    sodium_install_log "已创建元模块配置：$file"
  fi
  b=$(sodium_meta_backup_path "$file")
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null
  [ -f "$b" ] || cp -fp "$file" "$b" 2>/dev/null
  tmp="${file}.sodium.tmp"
  if sodium_toml_add_array_entries "$file" "$key" "$parts"; then
    sodium_install_log "已把额外分区写入 $file 的 $key：$parts"
    return 0
  fi
  sodium_install_log "! 写入元模块配置失败：$file"
  return 1
}

sodium_configure_metamodule() {
  local p extras="" need="" cfg lower
  for p in $SODIUM_USED_PARTITIONS; do
    case "$p" in
      system|vendor|product|system_ext|odm|oem) ;;
      *) extras="$extras $p" ;;
    esac
  done
  extras=$(echo $extras)
  case "$SODIUM_META_KIND" in
    magic)
      if [ -n "$extras" ]; then
        cfg=/data/adb/magic_mount/config.toml
        sodium_meta_add_partitions "$cfg" partitions "$extras" || \
          sodium_install_log "! 无法自动配置 Magic Mount，请手动把下面分区加入 $cfg 的 partitions：$extras"
      fi
      ;;
    hybrid)
      for p in $extras; do
        case " odm product system_ext vendor mi_ext my_bigball my_carrier my_company my_engineering my_heytap my_manifest my_preload my_product my_region my_reserve my_stock oem optics prism " in
          *" $p "*) ;;
          *) need="$need $p" ;;
        esac
      done
      need=$(echo $need)
      if [ -n "$need" ]; then
        cfg=/data/adb/hybrid-mount/config.toml
        if [ -f "$cfg" ]; then
          sodium_meta_add_partitions "$cfg" extra_mount "$need" || \
            sodium_install_log "! 请手动把 $need 加入 $cfg 的 extra_mount"
        else
          sodium_install_log "! Hybrid Mount 配置不存在，无法加入额外分区：$need"
        fi
      fi
      ;;
    overlayfs)
      if [ -n "$extras" ]; then
        sodium_install_abort "当前元模块为 meta-overlayfs，仅支持 system/vendor/product/system_ext/odm/oem，无法挂载本模块必需的 OPPO 专有分区：$extras。请改用 Magic Mount-rs 或 Hybrid Mount 元模块后再安装。"
      fi
      ;;
    other)
      if [ -n "$extras" ]; then
        sodium_install_log "! 当前元模块可能不支持额外分区：$extras"
      fi
      ;;
    *)
      if [ -n "$extras" ]; then
        sodium_install_log "! 无法识别元模块 $SODIUM_META_ID，若挂载不完整请换用 Magic Mount-rs / Hybrid Mount。额外分区：$extras"
      fi
      ;;
  esac
}

sodium_install_finalize() {
  local count rel dest_rel
  local final_manifest="$SODIUM_STATE_DIR/overlay_manifest.final"
  # 只把逐项生成成功的文件搬到最终覆盖层；失败产物留在暂存目录，最后整体删除。
  if [ -f "$SODIUM_MANIFEST" ]; then
    sort -u "$SODIUM_MANIFEST" > "$SODIUM_MANIFEST.sorted" 2>/dev/null && mv -f "$SODIUM_MANIFEST.sorted" "$SODIUM_MANIFEST"
    : > "$final_manifest"
    while IFS='|' read -r rel dest_rel; do
      [ -n "$rel" ] || continue
      [ -n "$dest_rel" ] || continue
      case "$dest_rel" in
        */*) mkdir -p "$MODPATH/${dest_rel%/*}" 2>/dev/null ;;
      esac
      if [ -f "$SODIUM_STAGE_ROOT/$dest_rel" ] && cp -fp "$SODIUM_STAGE_ROOT/$dest_rel" "$MODPATH/$dest_rel" 2>/dev/null; then
        printf '%s|%s\n' "$rel" "$dest_rel" >> "$final_manifest"
      else
        sodium_install_log "! 生成结果缺失，跳过覆盖：$rel"
      fi
    done < "$SODIUM_MANIFEST"
    mv -f "$final_manifest" "$SODIUM_MANIFEST" 2>/dev/null
  fi
  rm -rf "$SODIUM_STAGE_ROOT" 2>/dev/null
  # 确保存在 system 目录，供检查 system 的元模块识别并挂载
  mkdir -p "$MODPATH/system" 2>/dev/null
  count=$(wc -l < "$SODIUM_MANIFEST" 2>/dev/null | tr -d ' ')
  [ -n "$count" ] || count=0
  sodium_install_log "已生成 $count 个覆盖文件"
  sodium_configure_metamodule
  sodium_install_data_patch
  {
    echo "SODIUM_META_ID=$SODIUM_META_ID"
    echo "SODIUM_META_KIND=$SODIUM_META_KIND"
    echo "SODIUM_LAYOUT=$SODIUM_LAYOUT"
    echo "SODIUM_SOC=$SODIUM_SOC"
    echo "SODIUM_IS_QCOM=$SODIUM_IS_QCOM"
  } > "$SODIUM_STATE_DIR/meta.env"
  sodium_backup_props
  if [ -x "$MODPATH/bin/sqlite3" ]; then
    sodium_install_log "sqlite3 已随模块携带（用于 COSA 清理）"
  fi
  if [ "$count" = "0" ]; then
    sodium_install_log "! 未找到可覆盖的系统配置文件；调度节点屏蔽与温控伪装仍会在启动后生效"
  fi
  sodium_install_log "安装完成，重启后生效。配置覆盖情况记录在 $SODIUM_STATE_DIR/install.log"
}

sodium_install_main() {
  MODDIR="$MODPATH"
  SODIUM_STATE_DIR=/data/adb/ColorOS_Sodium
  SODIUM_USER_CONFIG="$SODIUM_STATE_DIR/config.conf"
  mkdir -p "$SODIUM_STATE_DIR/log" "$SODIUM_STATE_DIR/backup" "$SODIUM_STATE_DIR/tmp" 2>/dev/null
  ui_print "────────────────────────────────"
  ui_print " ColorOS_Sodium 安装器"
  ui_print " 调度屏蔽 + 温控解除 · 元模块挂载"
  ui_print "────────────────────────────────"
  sodium_detect_metamodule
  sodium_check_conflicts
  sodium_detect_device
  rm -f "$SODIUM_STATE_DIR/overlay_manifest.txt" "$SODIUM_STATE_DIR/overlay_manifest.final" "$SODIUM_STATE_DIR/tmp/scan.list" "$SODIUM_STATE_DIR/tmp/scan.list.sorted" 2>/dev/null
  rm -rf "$MODPATH/.sodium_stage" 2>/dev/null
  : > "$SODIUM_STATE_DIR/overlay_manifest.txt"
  SODIUM_STAGE_ROOT="$MODPATH/.sodium_stage"
  . "$MODPATH/config/default.conf"
  if [ -f "$SODIUM_USER_CONFIG" ]; then
    . "$SODIUM_USER_CONFIG"
  fi
  sodium_build_find_expr
  sodium_scan_overlay
  sodium_write_system_prop
  sodium_install_finalize
}

