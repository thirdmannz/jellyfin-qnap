#!/bin/bash
ARCH=$1

#Create redirection for fc-*

case "$ARCH" in
    arm64) LD_LIB="ld-linux-aarch64.so.1" ;;
    *) LD_LIB="ld-linux-x86-64.so.2" ;;
esac

cd /output/shared/fonts/usr/bin
for file in fc-*; do
  mv "$file" "$file"2
  cat >"$file" <<EOL
#!/bin/bash

[ -n "\$JELLYFIN_QPKG_ROOT" ] || JELLYFIN_QPKG_ROOT=\`/sbin/getcfg jellyfin Install_Path -f /etc/config/qpkg.conf\`
QPKG_ROOT=\$JELLYFIN_QPKG_ROOT

export FONTCONFIG_FILE=\$QPKG_ROOT/fonts/etc/fonts/local.conf

source \$QPKG_ROOT/jellyfin-config.sh

PRELOAD=""
if [ ! -z "\$QPKG_LD_PRELOAD" ]; then
  PRELOAD="--preload \$QPKG_LD_PRELOAD"
fi
exec \$QPKG_ROOT/jellyfin/$LD_LIB --library-path \$QPKG_ROOT/jellyfin\$QPKGS_PATHS \$PRELOAD \$QPKG_ROOT/fonts/usr/bin/${file}2 "\$@"
EOL
  chmod +x $file
done

