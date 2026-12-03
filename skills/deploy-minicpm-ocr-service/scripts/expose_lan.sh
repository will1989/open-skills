#!/usr/bin/env bash
# Publish this WSL2 instance's gateway to the office LAN.
#
# Why this exists: WSL2 runs behind a NAT on its own subnet, so nothing binds to
# the host's LAN address directly and colleagues cannot reach :8000 no matter
# what the gateway binds to. Windows portproxy is the bridge: it listens on the
# host LAN address and forwards into the VM.
#
# Two things this does NOT survive:
#   - A reboot of the WSL VM. The VM's IP is reassigned, so the rule points at a
#     dead address. Re-run this script after `wsl --shutdown`.
#   - A change of host LAN address.
#
# Run it once per boot, or from a Scheduled Task at logon.
set -euo pipefail

PORT="${PORT:-8000}"
LAN_IP="${LAN_IP:-}"          # host NIC address; auto-detected when empty
SUBNET="${SUBNET:-}"          # derived from LAN_IP when empty; set to widen

WSL_IP="$(hostname -I | awk '{print $1}')"
[ -n "$WSL_IP" ] || { echo "could not determine the WSL address" >&2; exit 1; }

# Pick the host address that is not the WSL vSwitch and not loopback or APIPA.
# The vSwitch is identified by its adapter name rather than a fixed address: WSL
# renumbers its own subnet, so hardcoding a private literal here would silently
# stop matching on the next box and publish the service on the wrong NIC.
if [ -z "$LAN_IP" ]; then
  LAN_IP="$(powershell.exe -NoProfile -Command \
    "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { \$_.InterfaceAlias -notlike 'vEthernet*' -and \$_.IPAddress -notlike '127.*' -and \$_.IPAddress -notlike '169.254.*' } | Sort-Object InterfaceIndex | Select-Object -First 1 -ExpandProperty IPAddress" \
    2>/dev/null | tr -d '\r')"
fi
[ -n "$LAN_IP" ] || { echo "could not determine the host LAN address - set LAN_IP=..." >&2; exit 1; }

# Default the allowed source range to the host's own /24 so the rule is useful
# out of the box without naming anyone's network. Wider reach is a deliberate
# choice: pass SUBNET explicitly.
[ -n "$SUBNET" ] || SUBNET="$(printf '%s' "$LAN_IP" | awk -F. '{print $1"."$2"."$3".0/24"}')"

echo "host $LAN_IP:$PORT -> wsl $WSL_IP:$PORT"

# Delete first: adding a rule that already exists for the same listen address
# and port is rejected, and re-running this after the VM IP changes is exactly
# the situation that needs to succeed.
netsh.exe interface portproxy delete v4tov4 \
  listenaddress="$LAN_IP" listenport="$PORT" >/dev/null 2>&1 || true
netsh.exe interface portproxy add v4tov4 \
  listenaddress="$LAN_IP" listenport="$PORT" \
  connectaddress="$WSL_IP" connectport="$PORT"

# Portproxy accepts the connection but the firewall still drops it unless the
# port is opened, and it is opened only for the office subnet - this is an
# internal service with no auth enabled by default.
#
# The existing rule is UPDATED, not skipped. Creating it once and leaving it
# alone meant a colleague on a different subnet got "connection refused" from a
# box whose own doctor.sh said everything was fine: portproxy was correct, the
# gateway was bound correctly, and the only thing wrong was a RemoteAddress
# frozen from a year earlier. Scope follows $SUBNET on every run.
powershell.exe -NoProfile -Command \
  "\$n = 'MiniCPM-OCR Gateway (TCP $PORT)'
   if (Get-NetFirewallRule -DisplayName \$n -ErrorAction SilentlyContinue) {
     Set-NetFirewallRule -DisplayName \$n -RemoteAddress $SUBNET
   } else {
     New-NetFirewallRule -DisplayName \$n -Direction Inbound -Protocol TCP \
       -LocalPort $PORT -RemoteAddress $SUBNET -Action Allow -Profile Any | Out-Null
   }
   Write-Host ('firewall scope ' + (Get-NetFirewallRule -DisplayName \$n |
     Get-NetFirewallAddressFilter | Select-Object -ExpandProperty RemoteAddress))" || true

echo "checking http://$LAN_IP:$PORT/ready"
curl -fsS -m 10 "http://$LAN_IP:$PORT/ready" || {
  echo "no answer - the gateway is bound to 127.0.0.1. Restart it with HOST=0.0.0.0" >&2
  exit 1
}
echo
echo "reachable from any host inside $SUBNET at http://$LAN_IP:$PORT/"
echo "colleagues outside that subnet are dropped by the firewall rule above -"
echo "re-run with SUBNET=<their subnet>/<bits> if that is not what you want"
