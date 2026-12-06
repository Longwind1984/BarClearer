# Security & Privacy Policy

## Privacy Guarantees

BarClearer is designed to be auditable and minimal:

- **Zero network access**: BarClearer makes no outbound HTTP/socket connections, sends no analytics, and performs no update pings.
- **Zero Screen Recording**: BarClearer never captures screen pixels or window titles.
- **Zero Input Monitoring**: BarClearer never logs keystrokes; optional global shortcuts are registered exclusively through Carbon `RegisterEventHotKey`.
- **Fail-safe teardown**: Visibility assertions are invalidated synchronously on quit / `SIGINT` / `SIGTERM` / `SIGHUP`, and automatically released by `MenuBarAgent` if the process disconnects unexpectedly.

## Supported Versions

| Version | Supported |
| :--- | :---: |
| `1.0.x` (macOS 27+) | Yes |

## Reporting a Vulnerability

If you discover a security or privacy issue, please report it privately via **GitHub Security Advisories** on this repository rather than opening a public issue. Include reproduction steps, macOS build number (`sw_vers`), and impact details.
