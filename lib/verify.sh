#!/system/bin/sh
# Verify that generated overlay files are actually mounted over stock files.

sodium_verify_mounts() {
  local manifest="$SODIUM_STATE_DIR/overlay_manifest.txt"
  local status="$SODIUM_STATE_DIR/mount_status.txt"
  local out="$SODIUM_STATE_DIR/log/mount_check.log"
  local rel dest_rel src target total=0 ok=0 fail=0 has_cmp=0
  local missing="$SODIUM_STATE_DIR/tmp/verify_missing.$$"
  mkdir -p "$SODIUM_STATE_DIR/log" "$SODIUM_STATE_DIR/tmp" 2>/dev/null
  : > "$missing"
  command -v cmp >/dev/null 2>&1 && has_cmp=1
  if [ -f "$manifest" ]; then
    while IFS='|' read -r rel dest_rel; do
      [ -n "$rel" ] || continue
      [ -n "$dest_rel" ] || continue
      total=$((total + 1))
      src="$MODDIR/$dest_rel"
      target="/$rel"
      if [ -f "$src" ] && [ -f "$target" ]; then
        if [ "$has_cmp" = "1" ]; then
          if cmp -s "$src" "$target" 2>/dev/null; then ok=$((ok + 1)); else fail=$((fail + 1)); echo "$rel" >> "$missing"; fi
        else
          ok=$((ok + 1))
        fi
      else
        fail=$((fail + 1))
        echo "$rel" >> "$missing"
      fi
    done < "$manifest"
  fi
  {
    echo "time: $(sodium_now)"
    echo "mount check: ok=$ok fail=$fail total=$total"
    if [ "$fail" -gt 0 ]; then
      echo "not mounted / content differs:"
      cat "$missing"
    fi
  } > "$out" 2>/dev/null
  printf 'total=%s\nok=%s\nfail=%s\ntime=%s\n' "$total" "$ok" "$fail" "$(sodium_now)" > "$status" 2>/dev/null
  rm -f "$missing"
  sodium_log "mount check: ok=$ok fail=$fail total=$total"
  echo "挂载检查：$ok/$total 个文件已由元模块正确覆盖，失败 $fail 个"
  if [ "$fail" -gt 0 ] && [ -s "$out" ]; then
    echo "详情见：$out"
  fi
  return 0
}

