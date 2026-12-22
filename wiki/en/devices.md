# Devices

`s-s` in the menu, then `D`.<br>
Machines that render for you, in the order they get the next render when several are free.<br>
Needs the tachytome daemon on both, without it only this machine renders and the list says so.

| Key                              | Does                                                             |
|----------------------------------|------------------------------------------------------------------|
| `Tab`                            | Turns the device on or off, one that's off finishes what it has. |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves it.                                                        |
| `n`                              | New device, by its [address](#addresses).                        |
| `Enter`                          | Edits its address.                                               |
| `p`                              | [Pairs](#pairing) with it.                                       |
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
| offline  | Can't be reached, or tachytome isn't running. |
| unpaired | Needs pairing.                                |

## Remote

Off until you turn it on with `R`, or `tachytome remote on` where mpv isn't open. Each machine has its own switch, both need it on.<br>
While it's off nothing listens or connects, e.g. on public wifi, and only this machine renders.

- Pairings and the list stay.
- Renders a device had go back in the queue.

## Pairing

1. On the other machine press `c` here, or run `tachytome pair`, it shows a code for 2 minutes.
2. On this one add it with `n`, press `p` and type the code.

- A new device is called by its address until it's paired, then by its hostname, unless you renamed it.
- A name that's already paired asks to rename, overwrite or cancel.
- A device you paired before keeps its name, a new address is added to it.
- A wrong code closes the pairing, `c` shows a new one.
- Keep `tachytome` or mpv running on it, it's offline otherwise.

## Addresses

An IP or a hostname, with a port if it isn't 23800, e.g. `192.168.1.20`, `desktop.lan:23801` or `[fe80::1]:23801`.<br>
Put commas between several, e.g. LAN and VPN, `192.168.1.20, 100.64.0.5`, the first that answers is used.

## Firewall

The machine that renders for others has to let TCP port 23800 in, the one that sends renders needs nothing.<br>
No port forwarding on the router, use a VPN like NetBird to reach it from outside your network.

Turning [remote](#remote) on offers to add the rule when `ufw` or `firewalld` is on, uninstalling Tachytome removes it.<br>
After Don't ask again, delete `firewall` in the [state dir](recovery.md#state-dir) to be asked again.<br>
It lets anyone who can reach this machine knock on the port, only paired machines get further.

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

The list, pairings and remote are per machine, kept in the [state dir](recovery.md#state-dir), not in your config.

`device_grace` and `device_unreachable` set what happens when one drops, see [Options](options.md#devices).
