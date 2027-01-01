# Devices

`s-s` in the menu, then `D`.<br>
Machines that render for you, in the order they get the next render when several are free.<br>
Needs the tachytome daemon on both, without it only this machine renders and opening the list offers to install it for your user.<br>
For a machine without mpv get it from its [releases](https://github.com/nnra6864/tachytome-cli/releases), FFmpeg is all it needs. Android works too, in Termux.

| Key                              | Does                                                             |
|----------------------------------|------------------------------------------------------------------|
| `Tab`                            | Turns the device on or off, one that's off finishes what it has. |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves it.                                                        |
| `n`                              | New device, by its [address](#addresses).                        |
| `Enter`                          | Edits its address.                                               |
| `p`                              | Asks it to [pair](#pairing), or shows an open request again.     |
| `P`                              | Pairs by typing its code.                                        |
| `r`                              | Renames it, only here, empty goes back to its own name.          |
| `d`                              | Deletes and unpairs it, asks first.                              |
| `c`                              | Shows this machine's pairing code.                               |
| `R`                              | Turns [remote](#remote) on or off.                               |
| `/`                              | Searches.                                                        |
| `Esc`                            | Back, everything is saved right away.                            |

- `local` is this machine, turn it off to keep it free, e.g. for a game.
- The hovered device's address and the encoders it can use show below.

| State    | Is                                            |
|----------|-----------------------------------------------|
| idle     | Free.                                         |
| busy     | Rendering.                                    |
| paused   | [Paused](#pausing), the others go on.         |
| offline  | Can't be reached, or tachytome isn't running. |
| unpaired | Needs pairing.                                |

## Pausing

Keeps a machine from rendering for a while, e.g. for a game, for itself and for others. The other devices go on.

| In a terminal on it         | Does                                                                                             |
|-----------------------------|--------------------------------------------------------------------------------------------------|
| `tachytome pause`           | Stops right away. Its own render goes on later, one for another machine goes to the next device. |
| `tachytome pause-when-done` | Finishes the render it has first.                                                                |
| `tachytome resume`          | Goes on.                                                                                         |
| `p` in `tachytome`          | Same as `pause` and `resume`, asks first if it renders for another machine.                      |
| `tachytome pause-queue`     | Starts no new renders on any device until `resume-queue`, running ones finish. Also `P` there.   |

- It stays paused after a restart.
- `P` in the [render queue](render-queue.md) pauses a render or the whole queue instead.

## Remote

Off until you turn it on with `R`, or `tachytome remote on` where mpv isn't open. Each machine has its own switch, both need it on.<br>
While it's off nothing listens or connects, e.g. on public wifi, and only this machine renders.

- Pairings and the list stay.
- Renders a device had go back in the queue.

## Pairing

1. Turn [remote](#remote) on on both.
2. Add the other machine with `n`, it's asked to pair right away, `p` asks again.
3. Both show the same number, say yes on both within 2 minutes.

- The question opens wherever you are in mpv, in every mpv window, if you're typing it waits until you're done.
- Say no if the numbers differ, someone is in between.
- `p` opens it again until both said yes, no takes your yes back.
- After a no that machine can't be asked for 30 seconds.
- Without mpv there, run `tachytome` on it, `y` accepts. In a [container](#containers) that's `./attach.sh`.
- Deleting the device stops the pairing.

By code, when nobody sits at the other machine:

1. Run `tachytome pair` on it, e.g. over SSH, or press `c` here, it shows a code for 2 minutes.
2. On this one press `P` and type the code.

Either way:

- A new device is called by its address until it's paired, then by its hostname, unless you renamed it.
- A name that's already paired asks to rename, overwrite or cancel.
- A device you paired before keeps its name, a new address is added to it.
- A wrong code closes the pairing, `c` shows a new one.
- Keep `tachytome` or mpv running on it, it's offline otherwise. Autostart in the [installer](installation.md#installer) starts it at login.
- mpv starts the daemon if remote is on, it exits a minute after mpv closes if there's nothing to do.
- `tachytome` in a terminal starts it and opens its [panel](#panel), and it stays on after that. On Windows it has its own window.
- `tachytome update` updates it, `tachytome version` prints its version, see [Upgrading](upgrading.md#the-daemon).
- Machines don't need the same version, Devices says so if two are too far apart and which one to update.
- A paused render keeps its memory, on a device that's low on it cancel it instead.

## Panel

`tachytome` in a terminal shows the devices, the renders, the settings and the log, for machines without mpv.

| Key              | Does                                                                                      |
|------------------|-------------------------------------------------------------------------------------------|
| `j`/`k`, Up/Down | Move.                                                                                     |
| Enter, Tab       | Turns a device on or off, changes a setting, pauses a render or tries a failed one again. |
| `d`              | Removes a device or cancels a render, asks first.                                         |
| `a`              | Adds a device by its address and [code](#pairing).                                        |
| `c`              | Shows a pairing code.                                                                     |
| `y`/`n`          | Accepts or refuses a machine that wants to pair.                                          |
| `p`              | [Pauses](#pausing) this machine.                                                          |
| `P`              | Pauses the queue.                                                                         |
| `l`              | Shows only the log.                                                                       |
| `q`              | Leaves, it keeps running.                                                                 |
| Ctrl+C           | Stops it, twice if it renders.                                                            |

Renders of other machines are only shown, pause or cancel them where they came from.

## What gets sent

- Every free device renders one at a time, a [farm](#render-farm) several, the queue and the top right say which has what.
- Renders that use the [same file](render-queue.md#same-file) as one before them wait for it.
- Only the cut is sent, copied from the source next to the output when a device takes the render, and deleted after.
- The whole file is sent instead if it can't be cut exactly, e.g. some phone videos and anything but mkv, mp4 and mov, or if no mpv is open.
- URLs are sent as they are, the device downloads them itself.
- [Edit](render-queue.md#editing) a queued render to pick its device.
- A cut no device in the list can do isn't queued, it says what's missing.
- One only an offline or turned off device can do waits in the queue, which says for which.

## Render farm

One machine takes your renders and spreads them over others, only that one goes in your list. In a terminal on it:

```sh
tachytome remote on
tachytome farm on
tachytome add 192.168.1.21 123456
tachytome
```

- `add` takes the address of a machine that renders and the code `tachytome pair` shows there.
- A name that is taken gets a number, `tachytome add 192.168.1.21 123456 nas` calls it `nas`.
- `tachytome devices` lists them, `tachytome remove` with a name removes one.
- With mpv on it, its own Devices list is the farm's.
- It only hands renders on, `tachytome set farm-renders on` has it render too.
- It gets as many renders at once as it has free machines. Renders from mpv on the farm itself go before the ones it was sent.
- The PC you cut on can be in the farm too. It gets its own render back only if the others are busy.
- A farm can have other farms as devices.
- After a restart it goes on with what it has, `tachytome set on-restart give-back` returns it to the PC it came from instead.
- Files go through it, so it needs the space and a good connection.

## Containers

For a server with Podman or Docker, FFmpeg included. `docker compose` works the same:

```sh
git clone https://git.nnstdios.com/nnra6864/tachytome-cli
cd tachytome-cli/container
podman compose up -d device
./attach.sh pair
```

- `farm` instead of `device` makes it a [farm](#render-farm), then `./attach.sh add 192.168.1.21 123456` adds its devices.
- `./attach.sh` is `tachytome` in there, alone it opens the [panel](#panel), with a command it runs that.
- `TACHYTOME_NAME=nas` in a `.env` file next to `compose.yaml` names it, `TACHYTOME_PORT` changes the port.
- It uses the machine's own network, so names like those of a VPN work and the [firewall](#firewall) has to let it in.
- Hardware encoders need `devices` uncommented in `compose.yaml`.
- `git pull` and `podman compose up -d --build device` update it, without `--build` the old one keeps running.

## Addresses

An IP or a hostname, with a port if it isn't 23800, e.g. `192.168.1.20`, `desktop.lan:23801` or `[fd00::5]:23801`.<br>
Put commas between several, e.g. LAN and VPN, `192.168.1.20, 100.64.0.5`, the first that answers is used.

## Firewall

The machine that renders for others has to let TCP port 23800 in, the one that sends renders needs nothing.<br>
No port forwarding on the router, use a VPN like NetBird to reach it from outside your network.

Turning [remote](#remote) on offers to add the rule when `ufw` or `firewalld` is on, so do Devices while remote is on and, in the terminal, `tachytome remote on` and `tachytome pair`. Uninstalling Tachytome removes it.<br>
After Don't ask again, delete `firewall` in the [state dir](recovery.md#state-dir) to be asked again.<br>
It lets anyone who can reach this machine knock on the port, only paired machines get further.<br>
Changed the port with `TACHYTOME_PORT`? Let that one through by hand, the rule stays on the old one.

By hand with `ufw`:
```sh
printf '%s\n' '[tachytome]' 'title=Tachytome' 'description=Renders for paired machines' 'ports=23800/tcp' | sudo tee /etc/ufw/applications.d/tachytome
sudo ufw allow tachytome
```

For your own network only, say no and add this one, it's yours to remove:
```sh
sudo ufw allow from 192.168.1.0/24 to any port 23800 proto tcp
```

`firewalld`:
```sh
sudo firewall-cmd --permanent --add-port=23800/tcp && sudo firewall-cmd --reload
```

Windows asks when tachytome first listens, allow it on private networks, or in PowerShell as admin:
```powershell
New-NetFirewallRule -DisplayName Tachytome -Direction Inbound -Protocol TCP -LocalPort 23800 -Action Allow
```

macOS asks too if its firewall is on.

## Options

The list, pairings and remote are per machine, kept in the [state dir](recovery.md#state-dir), not in your config.<br>
The daemon logs to `daemon/daemon.log` in there.

`device_grace` and `device_unreachable` set what happens when one drops, see [Options](options.md#devices).<br>
You're told a device can't be reached only when a render needs it.
