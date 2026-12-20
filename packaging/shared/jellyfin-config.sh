#!/bin/bash
CONF=/etc/config/qpkg.conf
QPKG_NAME="jellyfin"
# Reuse the install path exported by jellyfin.sh so ffmpeg/ffprobe wrappers don't call getcfg on every run
[ -n "$JELLYFIN_QPKG_ROOT" ] || JELLYFIN_QPKG_ROOT=`/sbin/getcfg $QPKG_NAME Install_Path -f ${CONF}`
export JELLYFIN_QPKG_ROOT
QPKG_ROOT=$JELLYFIN_QPKG_ROOT
CMD_SETCFG="/sbin/setcfg"

set_qpkg_field(){
  qpkg_field=$1
  value=$2
  current_value=`/sbin/getcfg ${QPKG_NAME} ${qpkg_field} -f ${CONF}`
  [ ! -z "${value}" ] && [ "${current_value}" != "${value}" ] && ${CMD_SETCFG} "${QPKG_NAME}" "${qpkg_field}" "${value}" -f "${CONF}"
}

get_from_config(){
  config_file=$1
  config_field=$2
  if [ -f "$QPKG_ROOT/${config_file}" ]; then
    value=$(cat "$QPKG_ROOT/${config_file}" | grep "${config_field}" | cut -f2 -d\> | cut -f1 -d\< )
    echo "${value}"
  else
    echo ""
  fi
}

set_from_config(){
  config_file=$1
  config_field=$2
  qpkg_field=$3
  default_value=$4
  value=$(get_from_config "${config_file}" "${config_field}")
  [ -z "${value}" ] && value="${default_value}"
  set_qpkg_field "${qpkg_field}" "${value}"
}

default_config(){
  set_from_config "conf/network.xml" "InternalHttpPort" "Web_Port" "8096"

  https_enabled=$(get_from_config "conf/network.xml" "EnableHttps")
  if [ "$https_enabled" == "True" ]; then
    set_from_config "conf/network.xml" "InternalHttpsPort" "Web_SSL_Port" "8920"
  else
    set_qpkg_field "Web_SSL_Port" "-1"
  fi
  
  export TMPDIR="$QPKG_ROOT/cache/tmp"
  QPKGS_PATHS=""
  if [ -d "/opt/NVIDIA_GPU_DRV/usr/nvidia" ]; then
    QPKGS_PATHS="$QPKGS_PATHS:/opt/NVIDIA_GPU_DRV/usr/nvidia"
  fi
  
  QPKG_OPENCL_ROOT=$(/sbin/getcfg jellyfin-opencl Install_Path -f ${CONF})
  if [ -d "$QPKG_OPENCL_ROOT" ]; then
    OPENCL_ENABLED=$(/sbin/getcfg jellyfin-opencl Enable -u -d FALSE -f ${CONF})
    if [ "$OPENCL_ENABLED" = "TRUE" ]; then
      QPKGS_PATHS="$QPKGS_PATHS:$QPKG_OPENCL_ROOT/lib"
      export OCL_ICD_VENDORS="$QPKG_OPENCL_ROOT/etc/OpenCL/vendors"
    fi
  fi

  export QPKGS_PATHS="$QPKGS_PATHS"
  
  QPKG_LD_PRELOAD=""
  if [ -f "$QPKG_ROOT/jellyfin/libjemalloc.so.2" ]; then
    QPKG_LD_PRELOAD="$QPKG_ROOT/jellyfin/libjemalloc.so.2"
  fi
  export QPKG_LD_PRELOAD="$QPKG_LD_PRELOAD"
}

load_config(){
  default_config
  if [ -f "$QPKG_ROOT/user-config.sh" ]; then 
    source "$QPKG_ROOT/user-config.sh";
    user_config
  fi
}

read_ini_file() {
  local ini_file=$1
  local section=$2
  local key=$3

  value=$(awk -F ' = ' -v section="$section" -v key="$key" '
  $0 ~ "\\[" section "\\]" { in_section=1; next }
  $0 ~ "^\\[" { in_section=0 }
  in_section && $1 == key { print $2; exit }
  ' "$ini_file")
  echo "$value"
}

find_store() {
  local ini_file="/etc/config/3rd_pkg_v2.conf"
  local url=$1
	
	SECTIONS=`cat $ini_file | grep "\[.*\]"`
	for section in ${SECTIONS//[\[\]]}; do 
		store_url=$(read_ini_file "$ini_file" "$section" "u")
		if [ $store_url == "$url" ]; then
			echo $section
			exit
		fi
	done
}

jellyfin_server_start() {
  export XDG_CACHE_HOME="$QPKG_ROOT/cache"
  export MALLOC_TRIM_THRESHOLD_=131072
  return 0
}

## Use the VaapiDriver chosen in Jellyfin.Plugin.QnapConfiguration, if any.
## Read with bash builtins only: this runs on every ffmpeg/ffprobe call (library scans spawn thousands).
load_vaapi_driver() {
  local xml_file="$QPKG_ROOT/database/plugins/configurations/Jellyfin.Plugin.QnapConfiguration.xml"
  local xml
  [ -f "$xml_file" ] || return 0
  read -r -d '' xml < "$xml_file"
  if [[ $xml =~ \<VaapiDriver\>([^<]+)\</VaapiDriver\> ]] && [ "${BASH_REMATCH[1]}" != "defaultValue" ]; then
    export LIBVA_DRIVER_NAME_JELLYFIN="${BASH_REMATCH[1]}"
    export LIBVA_DRIVER_NAME="${BASH_REMATCH[1]}"
  fi
  return 0
}

jellyfin_ffmpeg_start() {
  load_vaapi_driver
}

jellyfin_ffprobe_start() {
  load_vaapi_driver
}

jellyfin_vainfo_start() {
  return 0
}
