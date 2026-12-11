# nixos

One flake for all my NixOS machines: system configuration, home-manager
for user `slash`, and secrets via sops-nix. Tracks `nixos-unstable`.

## Hosts

| Host   | Hardware              | Role    | Notes                                         |
|--------|-----------------------|---------|-----------------------------------------------|
| `kea`  | Framework 16 (AMD)    | desktop | daily driver, Sway, libvirt                   |
| `taz`  | ThinkPad P53          | desktop | kea's predecessor                             |
| `hare` | Hetzner root server   | server  | k3s, WireGuard hub, Gitea, users ming/eggert  |

## Layout

```
flake.nix            inputs, host definitions, home-manager wiring
hosts/<host>/        hardware config, host-specific settings, secrets.yaml
modules/             NixOS modules, shared via common-desktop / common-server
  overlay-fixes.nix  temporary workarounds for nixpkgs regressions
  kubernetes/        k3s stack on hare: cilium, traefik, cert-manager, gitea
  network/           WireGuard debugging (wg-debug); wg-peers lives in hosts/hare
home/                home-manager
  modules/           one module per tool or topic
  roles/             desktop.nix / server.nix: which modules a role pulls in
  hosts/             per-host home-manager overrides
users/               system users
Justfile             debug recipes (see Debugging.md)
Debugging.md         runbook for failing switches
```

A user's home configuration is composed in `flake.nix` from three layers:
the shared base (`hmBase`), a role (`home/roles/<role>.nix`) and the host
(`home/hosts/<host>.nix`).

## Inputs

| Input                 | Purpose                                       |
|-----------------------|-----------------------------------------------|
| `nixpkgs`             | `nixos-unstable`                              |
| `home-manager`        | `master`, follows nixpkgs                     |
| `nixvim`              | Neovim configuration                          |
| `nur`                 | Nix User Repository overlay                   |
| `sops-nix`            | secrets                                       |
| `nix-index-database`  | prebuilt index for `,` (comma)                |
| `slaxor-editor`       | own tool, installed system-wide               |
| `slaxor-replace`      | own tool, installed system-wide               |
| `kai`                 | fork of Kai with NixOS packaging (kea only)   |

## Usage

Switch the current host:

```sh
nh os switch
```

Build without activating, log kept in `build.log`:

```sh
just dbg-build
```

Update inputs, one at a time when something breaks:

```sh
nix flake update            # all
nix flake update nixpkgs    # one
git checkout -- flake.lock  # undo
```

New files must be `git add`ed before building; flakes ignore untracked files.

## Invite

An invite is an installer image that dials into hare over WireGuard, so a machine anywhere can
be installed from kea with `nixos-anywhere`. Targets are defined once in `inviteTargets`
(`flake.nix`):

| target        | for                                   | write with             |
|---------------|---------------------------------------|------------------------|
| `x86_64-iso`  | PCs and laptops                       | balenaEtcher, Rufus DD |
| `aarch64-iso` | ARM machines with UEFI                | balenaEtcher           |
| `aarch64-sd`  | Raspberry Pi 3, 4 and 400             | balenaEtcher, `dd`     |

```sh
just invite anna x86_64-iso ["WiFi SSID"]    # writes invite-anna-x86_64-iso.iso
just invite-install anna <host>              # once the machine is online
just invite-done anna
```

`just invite` generates the WireGuard key on kea and registers only the public key on hare
(`wg-peers add invite anna --pubkey …`); the private key goes straight into the image, next to
an optional NetworkManager profile for the given SSID (it asks for the passphrase). One peer per
name: run `invite-done` before building another image for the same person. Without a target it
lists the valid ones.

`invite-install` needs a host in the flake like `raven`, with a committed placeholder
`hosts/<host>/hardware-configuration.nix` for nixos-anywhere to overwrite.

An `aarch64-sd` invite is already an installed system on the card, so a Pi is not reinstalled
but switched: `just invite-switch anna ant`. The host imports `sd-image-aarch64.nix` (same
partitions and bootloader as the card) and `modules/invite-tunnel.nix` with
`invite.dir = "/boot/firmware"`, so the tunnel keeps working with the key from the card; see
`hosts/ant`. Keep the peer as long as the machine should stay reachable.

Invite peers live in `hub.invite.subnet` (`hosts/hare/wg-hub.nix`). hare lets only
`hub.invite.admins` reach them and drops everything they start themselves. Once, on hare:

```sh
sudo wg-peers useradd invite 10.13.0.240/28
```

An image holds a private key and maybe a WiFi passphrase: whoever has it is a peer until
`invite-done`. Test a new target in a VM first:

```sh
qemu-system-x86_64 -enable-kvm -m 4G -nic user \
  -bios "$(nix build --print-out-paths nixpkgs#OVMF.fd)/FV/OVMF.fd" \
  -cdrom invite-anna-x86_64-iso.iso
```

### Instructions to send along

> **Before you start:** installing Linux erases the whole disk of this computer. Back up
> everything you want to keep. You need a USB stick (or SD card for a Raspberry Pi) of at least
> 4 GB, which gets erased too, and ideally a network cable.
>
> 1. **Write the file to the stick.** Install [balenaEtcher](https://etcher.balena.io/), choose
>    *Flash from file*, pick the file I sent you, select the stick and click *Flash*. On Windows,
>    [Rufus](https://rufus.ie/) works as well; confirm *DD mode* if it asks.
> 2. **Turn off Secure Boot** (not needed on a Raspberry Pi). Switch the computer on and press
>    the setup key straight away (usually F2, Del or Esc). Find *Secure Boot*, set it to
>    *Disabled*, save and exit.
> 3. **Start from the stick.** Plug in the stick and the network cable, switch on, press the
>    boot menu key (usually F12, F8 or Esc) and pick the USB stick.
> 4. **Wait.** After a minute a black screen with white text appears. Leave it alone and let me
>    know; I take it from there. No cable and no WiFi set up by me? Type `nmtui`, press Enter
>    and choose your WiFi.

## Secrets

Secrets live in `hosts/<host>/secrets.yaml` (and `home/modules/pico8/`),
encrypted with age keys listed in `.sops.yaml`. Each host decrypts with its
SSH host key.

Add a host key:

```sh
nix run nixpkgs#ssh-to-age -- -i /etc/ssh/ssh_host_ed25519_key.pub
```

Put the result into `.sops.yaml`, add it to the matching `creation_rules`,
then re-encrypt:

```sh
sops updatekeys hosts/<host>/secrets.yaml
```

Edit a secret:

```sh
sops hosts/<host>/secrets.yaml
```

## Temporary fixes

`modules/overlay-fixes.nix` holds overrides for packages that currently fail
to build on unstable. Each entry is meant to be removed once nixpkgs has
caught up; try deleting it after every `nix flake update`.

## Debugging

See [Debugging.md](Debugging.md). Short version: decide whether the failure
is in evaluation, build or activation, then use the matching `just dbg-*`
recipe:

```sh
just --list
```
