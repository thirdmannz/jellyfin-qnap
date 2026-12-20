#!/bin/bash
CONF=/etc/config/qpkg.conf
QPKG_NAME="jellyfin"
QPKG_ROOT=`/sbin/getcfg $QPKG_NAME Install_Path -f ${CONF}`
CMD_SETCFG="/sbin/setcfg"
PID_FILE="/var/run/$QPKG_NAME.pid"
export JELLYFIN_QPKG_ROOT=$QPKG_ROOT

PDULVP_STORE="https://pdulvp.github.io/qnap-store/repos.xml"
PDULVP_PRE_STORE="https://pdulvp.github.io/qnap-store/repos-prereleases.xml"

export PATH=$QPKG_ROOT/jellyfin:$QPKG_ROOT/jellyfin-ffmpeg:$PATH

source $QPKG_ROOT/jellyfin-config.sh

# True if $1 is a live jellyfin server process (guards against PID reuse)
is_jellyfin_pid(){
  [ -n "$1" ] && kill -0 "$1" 2>/dev/null && grep -q jellyfin2 "/proc/$1/cmdline" 2>/dev/null
}

jellyfin_pid(){
  local pid=""
  [ -f "$PID_FILE" ] && read -r pid < "$PID_FILE"
  echo "$pid"
}

jellyfin_start(){
  if is_jellyfin_pid "$(jellyfin_pid)"; then
    echo "$QPKG_NAME is already running."
    return 0
  fi

  /bin/ln -sf $QPKG_ROOT /opt/$QPKG_NAME
  /bin/ln -sf $QPKG_ROOT/jellyfin-ffmpeg /usr/lib/jellyfin-ffmpeg

  load_config
  link_fonts

  mkdir -p $QPKG_ROOT/logs
  # One diagnostic file each, overwritten on start (older versions left a new timestamped pair on every start)
  rm -f $QPKG_ROOT/logs/fc-list-[0-9]*.log $QPKG_ROOT/logs/vainfo-[0-9]*.log
  $QPKG_ROOT/fonts/usr/bin/fc-list > $QPKG_ROOT/logs/fc-list-last-start.log
  $QPKG_ROOT/jellyfin-ffmpeg/vainfo > $QPKG_ROOT/logs/vainfo-last-start.log 2>&1
  # Run from the install dir: App Center starts us from a temp dir it deletes later,
  # which makes Jellyfin's in-app restart crash (GetCwd fails)
  cd "$QPKG_ROOT" || return 1
  $QPKG_ROOT/jellyfin/jellyfin --datadir=$QPKG_ROOT/database --cachedir=$QPKG_ROOT/cache --webdir=$QPKG_ROOT/jellyfin/jellyfin-web --configdir=$QPKG_ROOT/conf --logdir=$QPKG_ROOT/logs --ffmpeg=$QPKG_ROOT/jellyfin-ffmpeg/ffmpeg --package-name=pdulvp &
  echo $! > "$PID_FILE"
  echo "$QPKG_NAME is started."
  sleep 10
}

jellyfin_stop(){
  # Ask the server to shut down cleanly first, so the SQLite database is closed properly
  local pid=$(jellyfin_pid)
  if is_jellyfin_pid "$pid"; then
    kill -TERM "$pid"
    local i=0
    while is_jellyfin_pid "$pid" && [ $i -lt 20 ]; do
      sleep 1
      i=$((i+1))
    done
  fi
  rm -f "$PID_FILE"

  # Force-kill anything left (hung server, orphaned ffmpeg, instances started by older versions)
  ps aux | grep -ie jellyfin/bin/ld-linux | grep -v grep | awk '{print $1}' | xargs kill -9 2>/dev/null
  ps aux | grep -ie jellyfin/ld-linux | grep -v grep | awk '{print $1}' | xargs kill -9 2>/dev/null
  rm -rf /opt/$QPKG_NAME
  rm -rf /usr/lib/jellyfin-ffmpeg

  echo "$QPKG_NAME is stopped."
}

link_to_store(){
  store=$(find_store $1)
  ${CMD_SETCFG} "${QPKG_NAME}" "store" "$store" -f "${CONF}"
} 

link_fonts(){
  mkdir -p $QPKG_ROOT/cache/fontconfig
  cat >"$QPKG_ROOT/fonts/etc/fonts/local.conf" <<EOL
<fontconfig>
  <include ignore_missing="true">$QPKG_ROOT/fonts/etc/fonts/conf.d</include>
  <dir>$QPKG_ROOT/fonts/usr/share/fonts</dir>
  <cachedir>$QPKG_ROOT/cache/fontconfig</cachedir>
</fontconfig>
EOL
}

case "$1" in
  start)
    ENABLED=$(/sbin/getcfg $QPKG_NAME Enable -u -d FALSE -f $CONF)
    if [ "$ENABLED" != "TRUE" ]; then
        echo "$QPKG_NAME is disabled."
        exit 1
    fi
    jellyfin_start
    ;;

  stop)
    jellyfin_stop
    ;;

  restart)
    $0 stop
    $0 start
    ;;

  link_to_default_store)
    link_to_store "$PDULVP_STORE"
    ;;

  link_to_prerelease_store)
    link_to_store "$PDULVP_PRE_STORE"
    ;;

  *)
    echo "Usage: $0 {start|stop|restart|link_to_default_store|link_to_prerelease_store}"
    exit 1
esac

exit 0
