#!/system/bin/sh
# ColorOS_Sodium install-time overlay generator. No mounts are performed here.
SODIUM_INSTALL_LOG="$SODIUM_STATE_DIR/log/install.log"
SODIUM_MANIFEST="$SODIUM_STATE_DIR/overlay_manifest.txt"
SODIUM_USED_PARTITIONS=""; SODIUM_STAGE_ROOT=""
sodium_install_log() {
  mkdir -p "$SODIUM_LOG_DIR" 2>/dev/null
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$*" >> "$SODIUM_INSTALL_LOG" 2>/dev/null
  ui_print "$*"
}
sodium_install_abort() { ui_print "! $*"; abort "! $*"; }

sodium_detect_metamodule() {
  local meta="" d id name kind layout lower
  if [ -e /data/adb/metamodule/module.prop ]; then
    meta=$(readlink -f /data/adb/metamodule 2>/dev/null); [ -n "$meta" ] || meta=/data/adb/metamodule
  fi
  if [ -z "$meta" ]; then
    for d in /data/adb/modules/*; do
      [ -f "$d/module.prop" ] || continue
      sodium_prop_get metamodule "$d/module.prop" || continue
      case "$REPLY" in 1|true|TRUE|True) if [ ! -f "$d/disable" ] && [ ! -f "$d/remove" ]; then meta="$d"; break; fi ;; esac
    done
  fi
  [ -n "$meta" ] && [ -f "$meta/module.prop" ] || \
    sodium_install_abort "未检测到 KernelSU 元模块。ColorOS_Sodium 不执行任何自挂载，必须安装元模块（推荐 Magic Mount-rs 或 Hybrid Mount）后重试。"
  [ -f "$meta/disable" ] || [ -f "$meta/remove" ] && \
    sodium_install_abort "检测到元模块处于禁用/待移除状态，请先启用元模块并重启后再安装。"
  sodium_prop_get id "$meta/module.prop"; id=$REPLY; sodium_prop_get name "$meta/module.prop"; name=$REPLY
  kind=unknown; layout=top
  case "$id" in
    *magic_mount*|*magic-mount*|magic_mount*) kind=magic; layout=system ;;
    *hybrid_mount*|*hybrid-mount*) kind=hybrid ;;
    *overlayfs*|*meta-overlay*) kind=overlayfs ;;
    *nomount*|*mountify*) kind=other ;;
  esac
  if [ "$kind" = unknown ]; then
    lower=$(printf '%s' "$name" | tr 'A-Z' 'a-z')
    case "$lower" in *magic*mount*) kind=magic; layout=system ;; *hybrid*mount*) kind=hybrid ;; *overlayfs*) kind=overlayfs ;; esac
  fi
  SODIUM_META_DIR="$meta"; SODIUM_META_ID="$id"; SODIUM_META_NAME="$name"
  SODIUM_META_KIND="$kind"; SODIUM_LAYOUT="$layout"
  sodium_install_log "检测到元模块：$id ($name)，挂载布局：$layout"
}

sodium_check_conflicts() {
  local d conflict=""
  for d in /data/adb/modules/* /data/adb/modules_update/*; do
    [ -f "$d/module.prop" ] || continue
    sodium_prop_get id "$d/module.prop" || continue
    case "$REPLY" in IMS_VAROS|IMS|extreme_gt)
      if [ ! -f "$d/disable" ] && [ ! -f "$d/remove" ]; then conflict="$conflict $REPLY"; fi ;; esac
  done
  [ -n "$conflict" ] && sodium_install_abort "检测到仍在启用的旧模块：$conflict。请先卸载或禁用它们，再安装 ColorOS_Sodium，避免自挂载冲突。"
  return 0
}

sodium_detect_device() {
  SODIUM_IS_QCOM=0; [ "$(getprop ro.hardware 2>/dev/null)" = qcom ] && SODIUM_IS_QCOM=1
  SODIUM_SOC=$(getprop ro.board.platform 2>/dev/null)
  local brand model android rom
  brand=$(getprop ro.product.brand 2>/dev/null); model=$(getprop ro.product.model 2>/dev/null)
  android=$(getprop ro.build.version.release 2>/dev/null); rom=$(getprop ro.build.version.oplusrom 2>/dev/null)
  [ -n "$rom" ] || rom=$(getprop ro.build.version.opporom 2>/dev/null)
  [ -n "$rom" ] || rom=$(getprop ro.build.version.rom 2>/dev/null)
  sodium_install_log "设备：$brand $model / Android $android / ROM $rom / SoC $SODIUM_SOC"
  case "$brand" in OPPO*|OnePlus*|realme*) ;;
    *) [ -z "$rom" ] && sodium_install_log "! 未检测到 ColorOS/RealmeUI/OxygenOS 标识，继续安装，但部分功能可能无效" ;; esac
}

sodium_dest_rel() {
  case "$SODIUM_LAYOUT" in system) case "$1" in system/*) REPLY="$1" ;; *) REPLY="system/$1" ;; esac ;; *) REPLY="$1" ;; esac
}
sodium_note_partition() {
  local part="${1%%/*}"
  case " $SODIUM_USED_PARTITIONS " in *" $part "*) ;; *) SODIUM_USED_PARTITIONS="$SODIUM_USED_PARTITIONS $part" ;; esac
}
sodium_record_overlay() {
  [ -d "$SODIUM_STATE_DIR" ] || mkdir -p "$SODIUM_STATE_DIR" 2>/dev/null
  printf '%s|%s\n' "$1" "$2" >> "$SODIUM_MANIFEST"; sodium_note_partition "$1"
}
sodium_install_payload() {
  local dest dest_rel
  sodium_dest_rel "$2"; dest_rel=$REPLY; dest="$SODIUM_STAGE_ROOT/$dest_rel"
  mkdir -p "${dest%/*}" 2>/dev/null; cp -f "$1" "$dest" 2>/dev/null || return 1
  sodium_record_overlay "$2" "$dest_rel"
}

sodium_build_find_expr() {
  local n expr="" patterns="sys_thermal_control_config*.xml sys_thermal_config.xml sys_high_temp_protect*.xml refresh_rate_config.xml thermallevel_to_fps.xml oppo_display_perf_list.xml multimedia_display_perf_list.xml sys_resolution_switch_config.xml game_thermal_config.xml QEGA_Config.txt devices_config.json charging_*txt orms_core_config.xml uahconfig.pb oiface.config perfboostsconfig.xml qapeboostsconfig.xml qapeconfigstore.xml QAPE.xml factorsconfig.xml qapegameconfig.txt QGPE.xml QGPEActionMap.xml PowerFeatureConfig.xml GamePowerOptFeature.xml CameraPowerOptFeature.xml OffScreenPowerOptFeature.xml PSMPowerOptFeature.xml VideoPowerOptFeature.xml power_app_cfg.xml powerscntbl.xml powercontable.xml breakwhiteapplist.xml thermalbreakboostconfig.xml gbe.cfg xgf.cfg fstb.cfg fteh.cfg"
  for n in $patterns; do expr="${expr:+$expr -o }-name '$n'"; done
  SODIUM_FIND_EXPR="$expr"
}

sodium_scan_overlay() {
  local parts="" p base rel dest dest_rel src tdir=/vendor/etc/thermal
  local scan_list="$SODIUM_STATE_DIR/tmp/scan.list"
  mkdir -p "$SODIUM_STATE_DIR/tmp" "$SODIUM_STAGE_ROOT" 2>/dev/null; : > "$scan_list"
  for p in vendor product system_ext odm my_product my_stock my_heytap my_carrier my_region my_preload my_engineering my_manifest my_company my_bigball; do
    if [ -d "/$p" ]; then parts="$parts /$p"
    elif [ -d "/system/$p" ] && [ "$p" = vendor -o "$p" = product -o "$p" = system_ext -o "$p" = odm ]; then parts="$parts /system/$p"; fi
  done
  [ -n "$parts" ] || parts="/vendor"
  eval "find $parts -maxdepth 10 -type f \\( $SODIUM_FIND_EXPR \\) -print" 2>/dev/null >> "$scan_list"
  eval "find /system -maxdepth 10 \\( -path /system/vendor -o -path /system/product -o -path /system/system_ext -o -path /system/odm \\) -prune -o -type f \\( $SODIUM_FIND_EXPR \\) -print" 2>/dev/null >> "$scan_list"
  sort -u "$scan_list" > "$scan_list.sorted" 2>/dev/null
  while IFS= read -r src; do
    [ -n "$src" ] && [ -f "$src" ] || continue
    base=${src##*/}; rel=${src#/}; sodium_dest_rel "$rel"; dest_rel=$REPLY
    dest="$SODIUM_STAGE_ROOT/$dest_rel"; mkdir -p "${dest%/*}" 2>/dev/null
    case "$base" in
      sys_thermal_control_config*.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_thermal_control "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      sys_thermal_config.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_thermal_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      sys_high_temp_protect*.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_high_temp_protect "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      refresh_rate_config.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && cp -fp "$src" "$dest" 2>/dev/null && sodium_patch_refresh_rate_file "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      thermallevel_to_fps.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_thermallevel_fps "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      oppo_display_perf_list.xml|multimedia_display_perf_list.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_display_perf_list "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      sys_resolution_switch_config.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_resolution_switch "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      game_thermal_config.xml) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_game_thermal "$src" "$dest" "$MODPATH/payloads/coloros" && sodium_record_overlay "$rel" "$dest_rel" ;;
      QEGA_Config.txt) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_qega "$src" "$dest" "$MODPATH/payloads/coloros" && sodium_record_overlay "$rel" "$dest_rel" ;;
      devices_config.json) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_devices_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      charging_*txt) [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && sodium_patch_charging_config "$src" "$dest" "${CHARGING_TEMP_OFFSET:-50}" && sodium_record_overlay "$rel" "$dest_rel" ;;
      orms_core_config.xml) [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] && sodium_install_payload "$MODPATH/payloads/orms/orms_core_config.xml" "$rel" ;;
      uahconfig.pb) [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] && sodium_install_payload "$MODPATH/payloads/uah/uahconfig.pb" "$rel" ;;
      oiface.config) [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] && sodium_install_payload "$MODPATH/payloads/oiface/oiface.config" "$rel" ;;
      perfboostsconfig.xml|qapeboostsconfig.xml|qapeconfigstore.xml|factorsconfig.xml|qapegameconfig.txt|QGPE.xml|QGPEActionMap.xml) [ "$SODIUM_IS_QCOM" = 1 ] && [ "$ENABLE_QUALCOMM_MISC" = 1 ] && sodium_install_payload "$MODPATH/payloads/qcom/$base" "$rel" ;;
      PowerFeatureConfig.xml) [ "$SODIUM_IS_QCOM" = 1 ] && [ "$ENABLE_QUALCOMM_MISC" = 1 ] && sodium_patch_power_feature_config "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      QAPE.xml) [ "$SODIUM_IS_QCOM" = 1 ] && [ "$ENABLE_QUALCOMM_MISC" = 1 ] && sodium_patch_true_to_false "$src" "$dest" && sodium_record_overlay "$rel" "$dest_rel" ;;
      GamePowerOptFeature.xml|CameraPowerOptFeature.xml|OffScreenPowerOptFeature.xml|PSMPowerOptFeature.xml|VideoPowerOptFeature.xml) [ "$SODIUM_IS_QCOM" = 1 ] && [ "$ENABLE_QUALCOMM_MISC" = 1 ] && sodium_install_payload "$MODPATH/payloads/qcom/PowerOptFeatureEmpty.xml" "$rel" ;;
      power_app_cfg.xml|powerscntbl.xml|powercontable.xml) [ "$SODIUM_IS_QCOM" = 0 ] && [ "$ENABLE_MTK_MISC" = 1 ] && sodium_install_payload "$MODPATH/payloads/mtk/$base" "$rel" ;;
      breakwhiteapplist.xml|thermalbreakboostconfig.xml|gbe.cfg|xgf.cfg|fstb.cfg|fteh.cfg) [ "$SODIUM_IS_QCOM" = 0 ] && [ "$ENABLE_MTK_MISC" = 1 ] && sodium_install_payload "$MODPATH/payloads/mtk/empty" "$rel" ;;
    esac
  done < "$scan_list.sorted"
  rm -f "$scan_list" "$scan_list.sorted"
  if [ "$SODIUM_IS_QCOM" = 0 ] && [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && [ -d "$tdir" ]; then
    if [ -f "$tdir/fix_ttj_95.conf" ] || [ -f "$tdir/disable_skin_control.conf" ]; then
      for src in "$tdir"/*; do
        [ -f "$src" ] || continue; base=${src##*/}
        case "$base" in
          disable_*|fix_ttj_95.conf) ;;
          fix_ttj_85.conf) [ -f "$tdir/fix_ttj_95.conf" ] && src="$tdir/fix_ttj_95.conf" ;;
          *) if [ -f "$tdir/disable_skin_control.conf" ]; then src="$tdir/disable_skin_control.conf"
             elif [ -f "$tdir/fix_ttj_95.conf" ]; then src="$tdir/fix_ttj_95.conf"; else continue; fi ;;
        esac
        sodium_install_payload "$src" "vendor/etc/thermal/$base"
      done
    fi
  fi
  case "$ENABLE_LEGACY_D1X00:$SODIUM_SOC" in
    1:mt6891|1:mt6893|1:mt6889|auto:mt6891|auto:mt6893|auto:mt6889)
      if [ "$SODIUM_IS_QCOM" = 0 ]; then
        for base in power_app_cfg.xml powercontable.xml powerscntbl.xml; do
          sodium_install_payload "$MODPATH/payloads/d1x00/$base" "vendor/etc/$base"
          [ -d /odm/etc/powerhal ] && sodium_install_payload "$MODPATH/payloads/d1x00/$base" "odm/etc/powerhal/$base"
        done
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/ht120.mtc" "vendor/etc/.tp/.ht120.mtc"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal_policy_08" "vendor/etc/.tp/.thermal_policy_08"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal.conf" "vendor/etc/.tp/thermal.conf"
        sodium_install_payload "$MODPATH/payloads/d1x00/tp/thermal.off.conf" "vendor/etc/.tp/thermal.off.conf"
      fi ;;
  esac
}

sodium_write_system_prop() {
  local out="$MODPATH/system.prop"
  {
    echo "# Generated by ColorOS_Sodium at install time"
    [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] && printf '%b\n' 'persist.sys.orms.name=\nro.oplus.osense.uaf_enable=false\nro.oplus.osense.uaf_vip_binder_enable=false\npersist.oplus.osense.uaf_key_thread_enable=false\nro.oplus.osense.uaf_key_thread_enable=false\nro.oplus.osense.uaf_qos_enable=false\nro.oplus.osense.uaf_scene_enable=false\nsys.osense.enable_cpu_limit_kill=false\npersist.sys.oiface.feature=\npersist.sys.hardcoder.name=\npersist.sys.oiface.control=0\npersist.vendor.enable.cpulimit=false'
    [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && printf '%b\n' 'persist.sys.horae.enable=0\npersist.sys.environment.temp=25\npersist.sys.oplus.wifi.sla.game_high_temperature=50'
    [ "$SODIUM_IS_QCOM" = 1 ] && [ "$ENABLE_QUALCOMM_MISC" = 1 ] && printf '%b\n' 'ro.vendor.perf.qape=false\nro.vendor.perf.qgpe=false\npersist.debug.coresight.config=\nvendor.bluetooth.startbtlogger=false\npersist.logd.diag.tcpdump=0\npersist.sys.qseelogd=false\npersist.sys.ssr.enable_debug=false'
    [ "$SODIUM_IS_QCOM" = 0 ] && [ "$ENABLE_MTK_MISC" = 1 ] && printf '%b\n' 'persist.vendor.powerhal.enable=0\nvendor.performance.gbe=0\nvendor.performance.frs.tz_name=\nvendor.performance.frs.temp_src=\nro.vendor.magt.mtk_magt_support=0'
  } > "$out"
  set_perm "$out" 0 0 0644 2>/dev/null
}

sodium_backup_props() {
  local f="$MODPATH/system.prop" b="$SODIUM_STATE_DIR/backup/props.bak" line key val keys=" " k rest
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null; [ -f "$b" ] || : > "$b"
  while IFS='=' read -r k rest; do case "$k" in ''|'#'*) continue ;; esac; keys="${keys}${k} "; done 2>/dev/null < "$b"
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    key=${line%%=*}; [ -n "$key" ] || continue
    case "$keys" in *" $key "*) continue ;; esac
    keys="${keys}${key} "; val=$(getprop "$key" 2>/dev/null); printf '%s=%s\n' "$key" "$val" >> "$b"
  done < "$f"
}

sodium_install_data_patch() {
  local f=/data/system/refresh_rate_config.xml b="$SODIUM_STATE_DIR/backup/refresh_rate_config.xml.orig"
  [ "$ENABLE_THERMAL_UNLOCK" = 1 ] && [ "$ENABLE_DATA_PATCH" = 1 ] || return 0
  [ -f "$f" ] || return 0
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null; [ -f "$b" ] || cp -fp "$f" "$b" 2>/dev/null
  sodium_patch_refresh_rate_file "$f" && sodium_install_log "已修正 /data/system/refresh_rate_config.xml（安装时）"
}

sodium_toml_add_array_entries() {
  local file="$1" key="$2" add="$3" tmp="$1.sodium.tmp" rc
  awk -v key="$key" -v add="$add" '
    function scan(s,   rest,q) { rest=s
      while (match(rest, /"[^"]*"/)) { q=substr(rest,RSTART+1,RLENGTH-2); if (!(q in seen)) { seen[q]=1; arr[++cnt]=q }; rest=substr(rest,RSTART+RLENGTH) } }
    function emit(   i,out,n,a) { n=split(add,a,/[ \t]+/)
      for (i=1;i<=n;i++) if (a[i]!="" && !(a[i] in seen)) { seen[a[i]]=1; arr[++cnt]=a[i] }
      out=""; for (i=1;i<=cnt;i++) out=out (i>1?", ":"") "\"" arr[i] "\""
      print key " = [" out "]" }
    BEGIN { found=0; collecting=0 }
    { if (!found && $0 ~ "^[ \t]*" key "[ \t]*=") { found=1; scan($0); if ($0 ~ /\[/ && $0 !~ /\]/) collecting=1; else emit(); next }
      if (collecting) { scan($0); if ($0 ~ /\]/) { emit(); collecting=0 }; next }
      print }
    END { if (!found) emit() }
  ' "$file" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  [ -s "$tmp" ] || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$file" 2>/dev/null; rc=$?; rm -f "$tmp"; return $rc
}

sodium_meta_add_partitions() {
  local file="$1" key="$2" parts="$3" b
  [ -n "$parts" ] || return 0
  if [ ! -f "$file" ]; then
    mkdir -p "${file%/*}" 2>/dev/null
    if [ "$key" = partitions ]; then printf 'mountsource = "KSU"\numount = false\npartitions = []\n' > "$file"
    else printf '%s = []\n' "$key" > "$file"; fi
    sodium_install_log "已创建元模块配置：$file"
  fi
  b="$SODIUM_STATE_DIR/backup/meta_$(printf '%s' "$file" | tr '/' '_').orig"
  mkdir -p "$SODIUM_STATE_DIR/backup" 2>/dev/null; [ -f "$b" ] || cp -fp "$file" "$b" 2>/dev/null
  if sodium_toml_add_array_entries "$file" "$key" "$parts"; then sodium_install_log "已把额外分区写入 $file 的 $key：$parts"; return 0; fi
  sodium_install_log "! 写入元模块配置失败：$file"; return 1
}

sodium_configure_metamodule() {
  local p extras="" need="" cfg
  for p in $SODIUM_USED_PARTITIONS; do case "$p" in system|vendor|product|system_ext|odm|oem) ;; *) extras="$extras $p" ;; esac; done
  extras=$(echo $extras)
  case "$SODIUM_META_KIND" in
    magic) if [ -n "$extras" ]; then cfg=/data/adb/magic_mount/config.toml
        sodium_meta_add_partitions "$cfg" partitions "$extras" || \
          sodium_install_log "! 无法自动配置 Magic Mount，请手动把下面分区加入 $cfg 的 partitions：$extras"
      fi ;;
    hybrid)
      for p in $extras; do case " odm product system_ext vendor mi_ext my_bigball my_carrier my_company my_engineering my_heytap my_manifest my_preload my_product my_region my_reserve my_stock oem optics prism " in *" $p "*) ;; *) need="$need $p" ;; esac; done
      need=$(echo $need)
      if [ -n "$need" ]; then cfg=/data/adb/hybrid-mount/config.toml
        if [ -f "$cfg" ]; then sodium_meta_add_partitions "$cfg" extra_mount "$need" || sodium_install_log "! 请手动把 $need 加入 $cfg 的 extra_mount"
        else sodium_install_log "! Hybrid Mount 配置不存在，无法加入额外分区：$need"; fi
      fi ;;
    overlayfs) [ -n "$extras" ] && sodium_install_abort "当前元模块为 meta-overlayfs，仅支持 system/vendor/product/system_ext/odm/oem，无法挂载本模块必需的 OPPO 专有分区：$extras。请改用 Magic Mount-rs 或 Hybrid Mount 元模块后再安装。" ;;
    other) [ -n "$extras" ] && sodium_install_log "! 当前元模块可能不支持额外分区：$extras" ;;
    *) [ -n "$extras" ] && sodium_install_log "! 无法识别元模块 $SODIUM_META_ID，若挂载不完整请换用 Magic Mount-rs / Hybrid Mount。额外分区：$extras" ;;
  esac
  return 0
}

sodium_install_finalize() {
  local count=0 rel dest_rel final_manifest="$SODIUM_STATE_DIR/overlay_manifest.final"
  if [ -f "$SODIUM_MANIFEST" ]; then
    sort -u "$SODIUM_MANIFEST" > "$SODIUM_MANIFEST.sorted" 2>/dev/null && mv -f "$SODIUM_MANIFEST.sorted" "$SODIUM_MANIFEST"
    : > "$final_manifest"
    while IFS='|' read -r rel dest_rel; do
      [ -n "$rel" ] && [ -n "$dest_rel" ] || continue
      case "$dest_rel" in */*) mkdir -p "$MODPATH/${dest_rel%/*}" 2>/dev/null ;; esac
      if [ -f "$SODIUM_STAGE_ROOT/$dest_rel" ] && cp -fp "$SODIUM_STAGE_ROOT/$dest_rel" "$MODPATH/$dest_rel" 2>/dev/null; then
        printf '%s|%s\n' "$rel" "$dest_rel" >> "$final_manifest"; count=$((count + 1))
      else sodium_install_log "! 生成结果缺失，跳过覆盖：$rel"; fi
    done < "$SODIUM_MANIFEST"
    mv -f "$final_manifest" "$SODIUM_MANIFEST" 2>/dev/null
  fi
  rm -rf "$SODIUM_STAGE_ROOT" 2>/dev/null; mkdir -p "$MODPATH/system" 2>/dev/null
  sodium_install_log "已生成 $count 个覆盖文件"
  sodium_configure_metamodule; sodium_install_data_patch
  { echo "SODIUM_META_ID=$SODIUM_META_ID"; echo "SODIUM_META_KIND=$SODIUM_META_KIND"
    echo "SODIUM_LAYOUT=$SODIUM_LAYOUT"; echo "SODIUM_SOC=$SODIUM_SOC"; echo "SODIUM_IS_QCOM=$SODIUM_IS_QCOM"; } > "$SODIUM_STATE_DIR/meta.env"
  sodium_backup_props
  [ -x "$MODPATH/bin/sqlite3" ] && sodium_install_log "sqlite3 已随模块携带（用于 COSA 清理）"
  [ "$count" = 0 ] && sodium_install_log "! 未找到可覆盖的系统配置文件；调度节点屏蔽与温控伪装仍会在启动后生效"
  sodium_install_log "安装完成，重启后生效。配置覆盖情况记录在 $SODIUM_STATE_DIR/install.log"
}

sodium_install_main() {
  MODDIR="$MODPATH"
  mkdir -p "$SODIUM_LOG_DIR" "$SODIUM_STATE_DIR/backup" "$SODIUM_STATE_DIR/tmp" 2>/dev/null
  ui_print "────────────────────────────────"; ui_print " ColorOS_Sodium 安装器"
  ui_print " 调度屏蔽 + 温控解除 · 元模块挂载"; ui_print "────────────────────────────────"
  sodium_detect_metamodule; sodium_check_conflicts; sodium_detect_device
  rm -f "$SODIUM_MANIFEST" "$SODIUM_MANIFEST.final" "$SODIUM_STATE_DIR/tmp/scan.list" "$SODIUM_STATE_DIR/tmp/scan.list.sorted" 2>/dev/null
  rm -rf "$MODPATH/.sodium_stage" 2>/dev/null; : > "$SODIUM_MANIFEST"
  SODIUM_STAGE_ROOT="$MODPATH/.sodium_stage"
  . "$MODPATH/config/default.conf"; [ -f "$SODIUM_USER_CONFIG" ] && . "$SODIUM_USER_CONFIG"
  SODIUM_PLATFORM_READY=1
  sodium_build_find_expr; sodium_scan_overlay; sodium_write_system_prop; sodium_install_finalize
}
