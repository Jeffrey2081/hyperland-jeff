#!/usr/bin/env bash
# Waybar custom script for tracking active libvirt domains & Windows VM containers

set -euo pipefail

ACTIVE_VMS=()

# 1. Check libvirt domains if virsh is available
if command -v virsh >/dev/null 2>&1; then
    while IFS= read -r vm; do
        if [[ -n "$vm" ]]; then
            ACTIVE_VMS+=("KVM: $vm")
        fi
    done < <(virsh -c qemu:///system list --name 2>/dev/null || true)
fi

# 2. Check docker Windows VM containers
if command -v docker >/dev/null 2>&1; then
    while IFS= read -r container; do
        if [[ -n "$container" ]]; then
            ACTIVE_VMS+=("Docker: $container")
        fi
    done < <(docker ps --filter "name=windows" --format "{{.Names}}" 2>/dev/null || true)
fi

COUNT=${#ACTIVE_VMS[@]}

if [[ "$COUNT" -gt 0 ]]; then
    TOOLTIP=$(printf "%s\\n" "${ACTIVE_VMS[@]}")
    # Escape quotes and newlines for JSON
    TOOLTIP_ESCAPED=$(echo "$TOOLTIP" | sed ':a;N;$!ba;s/\n/\\n/g' | sed 's/"/\\"/g')
    echo "{\"text\": \"󰍹 VM: $COUNT\", \"alt\": \"running\", \"tooltip\": \"$TOOLTIP_ESCAPED\", \"class\": \"running\"}"
else
    echo "{\"text\": \"󰍹 VM: 0\", \"alt\": \"idle\", \"tooltip\": \"No active virtual machines (click to open virt-manager)\", \"class\": \"idle\"}"
fi
