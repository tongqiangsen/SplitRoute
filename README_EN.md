# SplitRoute

**Keep ordinary traffic on Ethernet or Wi-Fi and route a v2rayN proxy endpoint through a USB connection.**

Windows x64 · IPv4 · Windows PowerShell 5.1 · **2.0.0-beta.1**

[简体中文](README.md) · [Operations guide in Chinese](docs/operations.md) · [Security](SECURITY.md)

v2rayN selects direct or proxied traffic. SplitRoute maintains Windows IPv4 host routes for the active proxy destination. It leaves application routing rules and EasyTier configuration alone. Existing overlays and third-party VPNs can still affect routing.

## Requirements

- A local administrator on 64-bit Windows, Windows PowerShell 5.1 and enabled Windows Firewall profiles.
- An online Ethernet or Wi-Fi connection, plus a USB adapter with an IPv4 DHCP gateway.
- A running v2rayN installation with Xray, sing-box, an active `singbox_tun` interface and a readable `proxy` outbound in `binConfigs/config.json`. Bring your own service and credentials. The test expects TCP connections.

## Try it locally

1. Set up your v2rayN routing rules. Verify that both networks work. Save open work. Use a local console because routing can change mid-session.
2. Verify the Windows ZIP against the published SHA-256 and extract the whole folder. Review [the permissions](SECURITY.md). The console currently uses Simplified Chinese.
3. Run **Start.cmd** as administrator. Choose the USB adapter first, then Ethernet and Wi-Fi. Enter zero for an absent domestic adapter. Check the preview.
4. Type `INSTALL` to save a local snapshot and begin a ten-minute trial. Setup contacts Baidu and Google for HTTPS checks. Type `KEEP` before the deadline only if the results look right. Enter cancels. The scheduled fallback attempts to restore the previous settings on timeout.
5. Open **SplitRoute** on the desktop. Press **1** for status, **2** for live tests, **3** to repair an existing installation, **4** to roll back, or **0** to close. Rollback requires typing `RESTORE`. Keep the original adapters attached.

## Limits

The monitor uses a SYSTEM task and an outbound firewall rule for known endpoint IPs on the selected non-USB interfaces. Host routes also affect unrelated services sharing the same IP. No IPv6 isolation, fail-closed guarantee, upstream health checks or support for UDP-only endpoints. A link can remain up during an ISP outage. This beta has not had a complete installation test on a second physical computer.

Legacy SplitRouteUSB installations are detected and left intact. Never copy another computer’s ProgramData backup. To recover an interrupted installation, reconnect the original adapters and review the local log. Run `Restore.ps1` from the installed SplitRouteUSB directory in an elevated Windows PowerShell session if necessary.

[MIT license](LICENSE) · [Contributing](CONTRIBUTING.md)
