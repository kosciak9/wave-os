{ pkgs, ... }:

let
  interface = "wlp1s0";

  # The MT7922 firmware sometimes stops passing data while the station stays
  # associated, with nothing in the kernel log. Reconnecting through
  # NetworkManager does not clear it; reloading mt7921e (which reloads the
  # firmware) does. ARP to the gateway is the probe because every router
  # answers it, also where ICMP is filtered.
  watchdog = pkgs.writeShellApplication {
    name = "wifi-watchdog";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      iproute2
      iputils
      iw
      kmod
      systemd
    ];
    text = ''
      failures=0
      while true; do
        sleep 15
        gateway=$(ip -4 route show default | awk '$5 == "${interface}" { print $3; exit }')
        if [[ -z $gateway || $(iw dev ${interface} link) != Connected* ]]; then
          failures=0
          continue
        fi
        if arping -q -f -c 3 -w 3 -I ${interface} "$gateway"; then
          failures=0
          continue
        fi
        failures=$((failures + 1))
        echo "Gateway $gateway did not answer ARP ($failures/4)"
        if ((failures < 4)); then
          continue
        fi

        echo "Gateway $gateway unreachable over associated ${interface} for a minute; reloading mt7921e"
        iw dev ${interface} link || true
        iw dev ${interface} station dump || true
        debugfs=/sys/kernel/debug/ieee80211/$(cat /sys/class/net/${interface}/phy80211/name)/mt76
        # Power-state files first: reading the queues wakes the chip.
        for file in runtime-pm deep-sleep runtime_pm_stats tx_stats xmit-queues rx-queues acq; do
          echo "== $file"
          cat "$debugfs/$file" || true
        done

        # A failed reload must still bring NetworkManager back.
        systemctl stop NetworkManager
        modprobe -r mt7921e || true
        modprobe mt7921e || true
        systemctl start NetworkManager
        failures=0
      done
    '';
  };
in
{
  systemd.services.wifi-watchdog = {
    description = "Reload mt7921e when Wi-Fi stays associated but passes no traffic";
    wantedBy = [ "multi-user.target" ];
    after = [ "NetworkManager.service" ];
    serviceConfig = {
      ExecStart = "${watchdog}/bin/wifi-watchdog";
      Restart = "always";
    };
  };
}
