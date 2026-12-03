
# Development Plan

## Project: Raspberry Pi Reverse SSH

Goal: provide reliable SSH access to pi5home from the Internet
through an Ubuntu VPS.

Keep the project minimal. One Bash script is the primary deliverable.

## Configuration

| Parameter | Value |
|---|---|
| Raspberry Pi | pi5home |
| Pi user | bliss |
| VPS | vdsn2 |
| VPS IP | 185.157.212.47 |
| VPS user | root |
| VPS port | 22 |
| Pi SSH port | 22 |
| Reverse port | 2222 |
| Boot delay | 60 seconds |
| Tunnel key | Ed25519 |

## Stage 1: Installation

- [ ] Check/install OpenSSH client.
- [ ] Check/install OpenSSH server.
- [ ] Enable SSH server on Pi.
- [ ] Verify existing SSH authentication to VPS.
- [ ] Generate dedicated tunnel key if missing.
- [ ] Install restricted public key on VPS.
- [ ] Verify VPS forwarding configuration.

Acceptance criteria:
- Installation works on a fresh Raspberry Pi OS installation.
- Existing SSH keys remain untouched.
- Running installation again does not duplicate configuration.

## Stage 2: Automatic Tunnel

- [ ] Create systemd service.
- [ ] Create systemd timer.
- [ ] Delay startup by 60 seconds after boot.
- [ ] Configure SSH keepalive.
- [ ] Restart service after connection failure.

Acceptance criteria:
- VPS listens on 127.0.0.1:2222.
- Tunnel connects to Pi SSH port 22.
- Port 2222 is not publicly exposed.

## Stage 3: Testing

- [ ] Check local SSH server.
- [ ] Check VPS authentication.
- [ ] Check dedicated tunnel key.
- [ ] Check systemd service.
- [ ] Check systemd timer.
- [ ] Check VPS tunnel listener.
- [ ] Verify external SSH access.

Acceptance criteria:
From an external computer:

ssh -J root@185.157.212.47 -p 2222 bliss@127.0.0.1

Must open an SSH session on pi5home.

## Stage 4: Uninstallation

- [ ] Stop and disable systemd service.
- [ ] Remove systemd timer and service files.
- [ ] Remove dedicated key from VPS.
- [ ] Remove dedicated local tunnel key.
- [ ] Preserve unrelated SSH keys and configuration.

Acceptance criteria:
No project-specific service, timer or tunnel key remains.

## Stage 5: Final Verification

- [ ] Test installation on Raspberry Pi 5.
- [ ] Reboot and verify 60-second delay.
- [ ] Test reconnection after network interruption.
- [ ] Test access from an external network.
- [ ] Test uninstall.
- [ ] Test installation again.

## Current Status

Initial implementation prepared.

Pending real-device testing.

## Future Changes

Only add features when there is a concrete need.

Keep the project small.
