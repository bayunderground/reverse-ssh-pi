
# Project Instructions

## Project

Simple reverse SSH tunnel setup for Raspberry Pi 5 (`pi5home`).

Purpose: access the Raspberry Pi's SSH server from the Internet through
an Ubuntu VPS (`vdsn2`) when the Pi is behind NAT.

This is a personal pet project. Keep everything as simple as possible.

## Environment

- Raspberry Pi 5
- Raspberry Pi OS / Debian-based Linux
- Pi hostname: pi5home
- Pi user: bliss
- VPS: Ubuntu
- VPS hostname: vdsn2
- VPS IP: 185.157.212.47
- VPS SSH user: root
- Existing SSH key on Pi authenticates to VPS

## Architecture

The Pi initiates an outbound SSH connection to the VPS.

Reverse tunnel:

127.0.0.1:2222 on VPS -> 127.0.0.1:22 on Pi

The VPS tunnel port must remain bound to localhost.
Do not expose port 2222 publicly.

## Main Script

reverse_ssh_pi_setup.sh

Supported commands:

- install
- test
- uninstall

Default command: install.

The script must:

- Check for required packages before installing.
- Preserve existing SSH keys.
- Generate a dedicated Ed25519 tunnel key if missing.
- Use the existing Pi SSH key for initial VPS authentication.
- Install the dedicated public key on the VPS.
- Configure restricted SSH key permissions.
- Install a systemd service.
- Start the service 60 seconds after boot.
- Restart the tunnel after connection failures.
- Provide basic installation and diagnostic output.
- Remove only project-specific configuration when uninstalling.

## Development Rules

1. Prefer Bash and standard Linux utilities.
2. Avoid unnecessary dependencies.
3. No Node.js, Python frameworks, Docker or databases.
4. No unnecessary configuration files.
5. Keep everything in one installation script.
6. Make installation safe to repeat.
7. Do not overwrite existing user SSH keys.
8. Do not modify unrelated SSH configuration.
9. Do not introduce unnecessary abstractions.
10. Keep the script readable and easy to debug.

## Testing

Test on an actual Raspberry Pi 5.

Verify:

- SSH authentication to VPS.
- Reverse tunnel establishment.
- VPS listener bound to 127.0.0.1.
- SSH connectivity through VPS.
- Automatic startup after reboot (60 seconds).
- Automatic reconnection.
- Clean uninstall.

## Scope Restrictions

Do not add:

- WireGuard or VPN functionality.
- Web interfaces.
- Monitoring dashboards.
- Cloud services.
- Multi-device management.
- Complex configuration systems.

Only implement features directly related to reverse SSH access.

## Claude's Responsibilities

Before changing anything:

1. Read DEVELOPMENT_PLAN.md.
2. Read the existing installation script.
3. Understand the current implementation.
4. Keep changes minimal.
5. Update DEVELOPMENT_PLAN.md when a development stage is completed.

Do not rewrite working code just to make it more sophisticated.
