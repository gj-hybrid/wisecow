#!/usr/bin/env bash
# System health monitor: CPU, memory, disk and running processes.
# Override defaults with environment variables, e.g. CPU_LIMIT=50 ./system_health.sh

CPU_LIMIT=${CPU_LIMIT:-80}      # percent
MEM_LIMIT=${MEM_LIMIT:-80}      # percent
DISK_LIMIT=${DISK_LIMIT:-80}    # percent
PROC_LIMIT=${PROC_LIMIT:-300}   # number of processes
LOG_FILE=${LOG_FILE:-system_health.log}

ALERTS=0

log() {   # level, message
    echo "$(date '+%F %T') [$1] $2" | tee -a "$LOG_FILE"
}

check() { # name, value, limit, unit
    if (( $2 > $3 )); then
        log ALERT "$1 is $2$4 (limit $3$4)"
        ALERTS=$((ALERTS + 1))
    else
        log OK "$1 is $2$4"
    fi
}

cpu_usage() {   # busy share of CPU time over one second
    local _ u n s i w q sq st t1 t2 i1 i2
    read -r _ u n s i w q sq st _ < /proc/stat
    t1=$((u+n+s+i+w+q+sq+st)); i1=$((i+w))
    sleep 1
    read -r _ u n s i w q sq st _ < /proc/stat
    t2=$((u+n+s+i+w+q+sq+st)); i2=$((i+w))
    echo $(( t2 > t1 ? 100 * ((t2-t1) - (i2-i1)) / (t2-t1) : 0 ))
}

check "CPU usage" "$(cpu_usage)" "$CPU_LIMIT" "%"

mem=$(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%d", (t-a)*100/t}' /proc/meminfo)
check "Memory usage" "$mem" "$MEM_LIMIT" "%"

# the root filesystem plus any other real disks
while read -r use mount; do
    check "Disk usage on $mount" "${use%\%}" "$DISK_LIMIT" "%"
done < <({ df -P /; df -P -x tmpfs -x devtmpfs -x squashfs -x overlay -x 9p 2>/dev/null; } |
         awk '$1!="Filesystem" && !seen[$6]++ {print $5, $6}')

check "Running processes" "$(ps -e --no-headers | wc -l)" "$PROC_LIMIT" ""

if (( ALERTS > 0 )); then
    log INFO "Top 5 processes by CPU:"
    ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n 6 | tee -a "$LOG_FILE"
    exit 1
fi