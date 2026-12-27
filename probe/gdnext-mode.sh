#!/bin/sh
# 真机验证 gdnext.lua 的播放模式（全离线，用本地文件，不碰网络）：
#   order   顺序播放：到队尾播完即停（旧行为）
#   loop    列表循环：播完最后一首回第 1 首；上一首/下一首环绕
#   single  单曲循环：播完重播当前首；手动下一首仍往后走
#   shuffle 随机播放：避开最近 5 首，不立刻重复；上一首沿历史往回走
#
# 用法：
#   adb push probe/gdnext-mode.sh /tmp/
#   adb shell "sh /tmp/gdnext-mode.sh"

IPC=/userdisk/PenMods/plugins/gdmusic/bin/gdipc.pl
LUA=/userdisk/PenMods/plugins/gdmusic/bin/gdnext.lua
SOCK=/tmp/gdnext-mode.sock        # 与常驻播放器隔离
DIR=/tmp/gdmusic
LF=/tmp/gdmusic-mode
LOCK=/tmp/audio_wakelocks/gdmusic.lock

PASS=0; FAIL=0
pass() { PASS=$((PASS+1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL+1)); echo "  [FAIL] $1"; }
nf()   { cat $DIR/now.json 2>/dev/null | sed -n "s/.*\"$1\":\([-0-9.]*\).*/\1/p" | cut -d. -f1; }
sf()   { cat $DIR/now.json 2>/dev/null | sed -n "s/.*\"$1\":\"\([^\"]*\)\".*/\1/p"; }
msg()  { LC_ALL=C $IPC $SOCK cmd script-message "$1" 2>&1 | head -1; }
snap() { echo "     index=$(nf index) status=$(sf status) reason=$(sf reason) mode=$(sf mode)"; }

# wait_playing <index> <秒>
wait_playing() {
  _w=0
  while [ $_w -lt "$2" ]; do
    [ "$(nf index)" = "$1" ] && [ "$(sf status)" = "playing" ] && return 0
    sleep 1; _w=$((_w+1))
  done
  return 1
}
wait_stopped() {
  _w=0
  while [ $_w -lt "$1" ]; do
    [ "$(sf status)" = "stopped" ] && return 0
    sleep 1; _w=$((_w+1))
  done
  return 1
}
# 等到 index 变成 $1（不等 playing —— 本地文件切换很快）
wait_index() {
  _w=0
  while [ $_w -lt "$2" ]; do
    [ "$(nf index)" = "$1" ] && return 0
    sleep 1; _w=$((_w+1))
  done
  return 1
}
restart_mpv() {
  pkill -f "[i]nput-ipc-server=$SOCK" 2>/dev/null
  rm -f $SOCK $LOCK $DIR/now.json $DIR/lua.log; sleep 1
  nohup /userdisk/mpv/mpv --no-video --force-window=no --keep-open=no --idle=yes \
        --volume=50 --input-ipc-server=$SOCK --script=$LUA \
        >/tmp/gdnext_mode.log 2>&1 &
  i=0; while [ $i -lt 40 ]; do [ -S $SOCK ] && break; i=$((i+1)); sleep 0.25; done
  [ -S $SOCK ] || { fail "mpv socket 未就绪"; exit 1; }
  sleep 1
}
# 写 8 首本地短音频的队列（同一份 2 秒素材复用，靠 index 区分曲目）
write_queue() {   # $1=mode  $2=startIndex  $3=trackCount
  printf '{"list":[' > $DIR/queue.json
  _i=1
  while [ $_i -le "$3" ]; do
    [ $_i -gt 1 ] && printf ',' >> $DIR/queue.json
    printf '{"id":"m%s","name":"曲%s","artist":"本地","file":"%s"}' "$_i" "$_i" "$LF/s.mp3" >> $DIR/queue.json
    _i=$((_i+1))
  done
  printf '],"index":%s,"source":"netease","quality":"320","ips":[],"autoNext":true,"playMode":"%s","apiBase":""}\n' \
    "$2" "$1" >> $DIR/queue.json
}

echo "=== 0. 准备素材 ==="
mkdir -p $LF $DIR /tmp/audio_wakelocks
rm -f $DIR/lua.log $DIR/now.json
ffmpeg -hide_banner -loglevel error -f lavfi -i 'sine=frequency=440:duration=2' \
       -y $LF/s.mp3 2>/dev/null
[ -s "$LF/s.mp3" ] && pass "2 秒短音频素材就绪" || { fail "ffmpeg 造不出短音频"; exit 1; }

echo
echo "=== 1. order：队尾不环绕，��完即停 ==="
restart_mpv
write_queue order 2 2
msg gd-load >/dev/null
if wait_playing 2 15; then pass "order 从第 2 首（队尾）起播"; else fail "order 起播失败"; snap; fi
[ "$(sf mode)" = "order" ] && pass "now.json mode=order" || fail "now.json mode=$(sf mode)"
msg gd-next >/dev/null; sleep 0.5
[ "$(nf index)" = "2" ] && [ "$(sf status)" = "playing" ] \
  && pass "order 队尾按下一首不动（仍在第 2 首）" || { fail "order 队尾被错误推进"; snap; }
if wait_stopped 12; then
  pass "order 最后一首播完自动停止"
  [ "$(sf reason)" = "end" ] && pass "停止原因=end" || fail "停止原因=$(sf reason)"
else
  fail "order 播完没有停止"; snap
fi

echo
echo "=== 2. loop：列表循环（播完队尾回第 1 首 + 上一首/下一首环绕）==="
restart_mpv
write_queue loop 2 2
msg gd-load >/dev/null
if wait_playing 2 15; then pass "loop 从第 2 首起播"; else fail "loop 起播失败"; snap; fi
msg gd-next >/dev/null
if wait_playing 1 12; then pass "loop 队尾按下一首回第 1 首"; else fail "loop 队尾未回绕"; snap; fi
msg gd-prev >/dev/null
if wait_playing 2 12; then pass "loop 第 1 首按上一首到队尾第 2 首"; else fail "loop 队首未回绕"; snap; fi
# 让队尾那首自然播完（2 秒）⇒ 应回到第 1 首继续播，而不是 stopped
if wait_playing 1 15; then pass "loop 最后一首播完自动回第 1 首"; else fail "loop 播完未回绕（$(sf status)）"; snap; fi

echo
echo "=== 3. single：单曲循环（播完重播当前首；手动下一首仍往后走）==="
restart_mpv
write_queue single 1 2
msg gd-load >/dev/null
if wait_playing 1 15; then pass "single 起播第 1 首"; else fail "single 起播失败"; snap; fi
sleep 6
_n=$(grep -c "play_index: i=1" $DIR/lua.log 2>/dev/null)
[ "$_n" -ge 2 ] 2>/dev/null && pass "single 播完后重播第 1 首（play_index 次数=$_n）" \
  || fail "single 没有重播（play_index 次数=$_n）"
[ "$(sf status)" = "playing" ] && [ "$(nf index)" = "1" ] \
  && pass "single 重播后仍在第 1 首 playing" || { fail "single 重播状态不对"; snap; }
msg gd-next >/dev/null
if wait_playing 2 12; then pass "single 手动下一首仍切到第 2 首"; else fail "single 手动下一首没切"; snap; fi

echo
echo "=== 4. shuffle：随机（避开最近 5 首）+ 上一首沿历史回退 ==="
restart_mpv
write_queue shuffle 1 8
msg gd-load >/dev/null
if wait_playing 1 15; then pass "shuffle 起播第 1 首"; else fail "shuffle 起播失败"; snap; fi
[ "$(sf mode)" = "shuffle" ] && pass "now.json mode=shuffle" || fail "now.json mode=$(sf mode)"
# 连续按 8 次下一首，记下每首的 index。每次新 index 不得落在最近 5 首（含当前）里。
HIST="1"; PREV=""; BAD=0; CUR=1; SEQ="1"
_k=1
while [ $_k -le 8 ]; do
  msg gd-next >/dev/null
  # 等 index 变化（最多 3 秒）
  _w=0; NEW=""
  while [ $_w -lt 6 ]; do
    _x=$(nf index)
    if [ -n "$_x" ] && [ "$_x" != "$CUR" ]; then NEW="$_x"; break; fi
    sleep 0.5; _w=$((_w+1))
  done
  if [ -z "$NEW" ]; then fail "shuffle 第 $_k 次下一首没有换歌（仍 index=$CUR）"; break; fi
  # 取最近 5 条历史（HIST 以空格分隔）里是否已有 NEW
  CASE=" $(echo "$HIST" | awk '{n=NF; s=""; for(i=n-4;i<=n;i++) if(i>=1) s=s $i " "; printf "%s", s}') "
  case "$CASE" in
    *" $NEW "*) BAD=$((BAD+1)); echo "    第 $_k 次选中了最近 5 首里的 $NEW（历史:$CASE）";;
  esac
  HIST="$HIST $NEW"
  PREV=$CUR; CUR=$NEW; SEQ="$SEQ->$NEW"
  # 等本地文件加载完（playing）再继续，避免取流/加载被打断
  _w=0; while [ $_w -lt 8 ]; do [ "$(sf status)" = "playing" ] && break; sleep 0.5; _w=$((_w+1)); done
  _k=$((_k+1))
done
echo "     随机序列: $SEQ"
[ "$BAD" = "0" ] && pass "连续 8 次随机都没有命中最近 5 首（无短期重复）" \
  || fail "有 $BAD 次随机命中了最近 5 首"
# 上一首应回到刚播过的那首（PREV 是 CUR 之前的那一首）
msg gd-prev >/dev/null
if wait_index "$PREV" 5; then pass "shuffle 上一首沿历史回到 $PREV"; else fail "shuffle 上一首没有回到 $PREV（index=$(nf index)）"; snap; fi

echo
echo "================ 结果: PASS=$PASS FAIL=$FAIL ================"
echo "--- lua.log 末尾节选 ---"
tail -12 $DIR/lua.log 2>/dev/null

echo
echo "=== 清理 ==="
pkill -f "[i]nput-ipc-server=$SOCK" 2>/dev/null
rm -f $SOCK $LOCK $DIR/now.json $DIR/lua.log; rm -rf $LF; true
