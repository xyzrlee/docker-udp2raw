#!/bin/sh
# entrypoint.sh
#
# Behavior:
#   1. Select binary (auto or forced by env)
#   2. Run once with -g to print the iptables rule, then exit that invocation
#   3. exec the real command with the same arguments
#
# Environment variables (x86_64 only):
#   UDP2RAW_FORCE_BIN=auto     (default)  – use hw_aes if AES-NI is available, otherwise default
#   UDP2RAW_FORCE_BIN=default  – always use the default binary
#   UDP2RAW_FORCE_BIN=hw_aes   – always use the AES-NI binary (fails if not present)

set -e

# ---------------------------------------------------------------------------
# Binary selection
# ---------------------------------------------------------------------------
BIN=/usr/local/bin/udp2raw
FORCE_BIN="${UDP2RAW_FORCE_BIN:-auto}"

if [ "$(uname -m)" = "x86_64" ]; then
    case "$FORCE_BIN" in
        default)
            BIN=/usr/local/bin/udp2raw
            ;;
        hw_aes)
            if [ ! -x /usr/local/bin/udp2raw_hw_aes ]; then
                echo "ERROR: UDP2RAW_FORCE_BIN=hw_aes but /usr/local/bin/udp2raw_hw_aes is not available" >&2
                exit 1
            fi
            BIN=/usr/local/bin/udp2raw_hw_aes
            ;;
        auto|"")
            if [ -x /usr/local/bin/udp2raw_hw_aes ] && grep -q -w aes /proc/cpuinfo 2>/dev/null; then
                BIN=/usr/local/bin/udp2raw_hw_aes
            fi
            ;;
        *)
            echo "ERROR: invalid UDP2RAW_FORCE_BIN='$FORCE_BIN' (allowed: auto|default|hw_aes)" >&2
            exit 1
            ;;
    esac
fi

# ---------------------------------------------------------------------------
# Original -g behavior: print iptables rule once, then start for real
# ---------------------------------------------------------------------------
# First invocation with -g (generates rule and exits)
"$BIN" "$@" -g

# Real long-running process
exec "$BIN" "$@"
