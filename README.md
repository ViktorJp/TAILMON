# TAILMON v1.4.7
Asus-Merlin Tailscale Installer, Configurator and Monitor

Modified: Jan-01-2027

> **License:** GPLv3 with additional terms (§7c/§7e) — see [`NOTICE.md`](./NOTICE.md). The code is free to fork and modify; the name **TAILMON** is reserved for this project — see [`TRADEMARK.md`](./TRADEMARK.md) before publishing a rebrand or fork.

![The TAILMON main screen in an SSH window](screenshots/tailmon-dashboard.png)

This guide describes TAILMON v1.4.7. Every screenshot shows a made-up router: the devices, accounts, addresses and login links in them
are invented.

## Contents

- [What is TAILMON?](#what-is-tailmon)
- [Getting started](#getting-started): [what you need](#what-you-need) · [install](#1-install-tailmon) · [first run](#2-first-run) ·
  [Express Install](#3-express-install) · [the Tailscale website](#4-finish-on-the-tailscale-website) ·
  [recommended settings](#5-recommended-settings) · [running in the background](#6-run-it-in-the-background)
- [The main screen](#the-main-screen): [hotkeys](#hotkeys) · [leaving TAILMON](#leaving-tailmon)
- [The Setup Menu](#the-setup-menu)
  - [Starting, stopping and connecting](#starting-stopping-and-connecting)
  - [1 and 2: Install or uninstall Tailscale](#1-and-2-install-or-uninstall-tailscale)
  - [3: Operating mode](#3-operating-mode) · [Custom mode](#custom-mode)
  - [4: Exit node](#4-exit-node) · [5: Advertise routes](#5-advertise-routes) · [6: Site-to-site](#6-site-to-site) ·
    [7: Tailscale SSH](#7-tailscale-ssh)
  - [How changed settings are applied](#how-changed-settings-are-applied)
- [Configuration options](#configuration-options): [Keep Alive](#1-keep-tailscale-service-alive) · [timer](#2-timer-check-loop-interval) ·
  [log size](#3-event-log-size) · [emails](#4-amtm-email-notifications) · [keep settings](#5-keep-settings-on-tailscale-entware-updates) ·
  [autostart](#6-autostart-on-reboot) · [autoupdate](#7-scheduled-autoupdate)
- [Updating Tailscale](#updating-tailscale)
- [Updating TAILMON](#updating-tailmon) · [TAILMON Authenticity](#tailmon-authenticity)
- [Uninstalling](#uninstalling)
- [Troubleshooting](#troubleshooting)
- [Reference](#reference): [commands](#commands) · [files](#files) · [changes to your router](#changes-to-your-routers-own-files) ·
  [older routers](#older-routers)
- [Thanks and support](#thanks-and-support)

---

## What is TAILMON?

[Tailscale](https://tailscale.com) is a service based on WireGuard® that joins your devices into one private network, called a *tailnet*, without
opening ports on your router. Once a device is on your tailnet, you can reach it securely from anywhere.

**TAILMON** installs Tailscale on your Asus-Merlin router, sets it up, and watches over it. With your router on the tailnet you can:

- **Reach your home network from anywhere:** your NAS, cameras, printers, servers and TVs, without installing Tailscale on each of them.
- **Use your router as an exit node:** send a phone's or laptop's internet traffic through your home connection while you travel.
- **Link two locations** that each have a Tailscale router.

| TAILMON does | How |
|---|---|
| **Installs** | Downloads Tailscale through Entware, updates it, starts it and connects it, in one guided step |
| **Configures** | Menus for the operating mode, exit node, routes, site-to-site and SSH, instead of command-line switches |
| **Monitors** | Checks the connection every minute and, if you want, restarts Tailscale when it goes down |
| **Keeps your settings** | Puts them back after an Entware update resets them |
| **Keeps up to date** | Updates itself and Tailscale on a schedule, or goes back to an older Tailscale version |
| **Tells you** | Sends an email when it had to step in, through AMTM's email settings |
| **Protects itself** | Checks that its own script and every update are genuine releases |

---

## Getting started

### What you need

- An Asus router running **Asuswrt-Merlin**, with *JFFS custom scripts and configs* enabled (Administration → System).
- **Entware** on a USB drive, installed through AMTM.
- **SSH access** to your router, on the LAN side.
- A **Tailscale account**. Create one at [tailscale.com](https://tailscale.com); the [Personal plan](https://tailscale.com/pricing) is free.
- For email notifications: AMTM's email settings filled in and tested.

The router needs a 64-bit ARM or ARMv7 processor. For the RT-AC68U and similar models, see [Older routers](#older-routers) first.

### 1. Install TAILMON

Install it from AMTM's list of scripts, or paste this command into an SSH window:

```
curl --retry 3 "https://raw.githubusercontent.com/ViktorJp/TAILMON/main/tailmon.sh" -o "/jffs/scripts/tailmon.sh" && chmod 755 "/jffs/scripts/tailmon.sh"
```

### 2. First run

```
sh /jffs/scripts/tailmon.sh
```

TAILMON first says that Monitoring Mode isn't available yet, because Tailscale isn't installed, and then opens its setup.

**Dependencies.** TAILMON needs two small Entware packages: `coreutils-timeout`, which stops router commands that hang, and `screen`, which lets
it run in the background. If either is missing, answer `y` to install both.

<details>
<summary>Show screenshot</summary>

![Installing the two dependencies](screenshots/tailmon-dependencies.png)

</details>

**Express or Advanced.** Next, choose how to install Tailscale:

![Choosing Express or Advanced Install](screenshots/tailmon-initial-setup.png)

| Choice | What it does |
|---|---|
| **1: Express Install** | Recommended if you're new to Tailscale. Installs and connects everything in Userspace mode, and shares your router's own network (for example `192.168.50.0/24`) with your tailnet |
| **2: Advanced Install** | Opens the [Setup Menu](#the-setup-menu), where you do each step yourself |

### 3. Express Install

After one `y`, TAILMON downloads Tailscale, updates it to the latest version, starts it and connects. The last step shows a login link:

![The login link during Express Install](screenshots/tailmon-express-install.png)

1. Copy the link into your browser.
2. Sign in to Tailscale and approve your router.
3. Go back to the SSH window. TAILMON continues by itself. **Don't paste the link back into TAILMON.**

Then press any key, and the [main screen](#the-main-screen) opens. If a step fails, TAILMON says which one, writes it to the log, and takes you to the
Setup Menu.

<details>
<summary>Doing it yourself with Advanced Install</summary>

In the Setup Menu:

1. Press `1` to install Tailscale, and answer `y` when it offers the latest version.
2. Choose the [operating mode](#3-operating-mode) (3), then items 4 to 7 as you need them. Answer `n` each time it asks to restart Tailscale.
3. Press `S` to start the service, then `U` to connect. Open the login link it shows in your browser.
4. Press `M` to start monitoring in the background.

</details>

### 4. Finish on the Tailscale website

Two things can only be done in Tailscale's [admin console](https://login.tailscale.com/admin/machines). Find your router in the **Machines** list:

1. **Approve what the router offers.** Advertised routes and the exit node do nothing until you approve them. Open the router's menu (`...`), choose
   **Edit route settings**, and tick your subnet and, if you use it, the exit node.
2. **Disable key expiry.** By default, a device has to sign in again after 180 days. When that day comes, your router drops off the tailnet, and you
   may not be at home to fix it. In the same menu, choose **Disable key expiry**.
   See [Tailscale's explanation](https://tailscale.com/docs/features/access-control/key-expiry).

### 5. Recommended settings

These are off after a new install. On the main screen press `C`, then `8`:

| Item | Set to | Why |
|---|---|---|
| (1) | Yes | Restarts Tailscale when it goes down |
| (5) | Yes | Puts your settings back after an Entware update |
| (6) | 1 | Starts TAILMON after a reboot |
| (4) | Failure events | Emails you when TAILMON had to step in |
| (7) | As you prefer | Updates TAILMON and Tailscale every night |

Each one is explained under [Configuration options](#configuration-options).

### 6. Run it in the background

Monitoring only works while TAILMON runs. Log out of SSH and back in once, so that your router knows the new command, and then type:

```
tailmon
```

This opens TAILMON in a **SCREEN session**, which keeps running after you close the SSH window. Type `tailmon` again at any time to return to it.

- **To leave it running,** press **CTRL-A**, then **D**.
- **To stop it,** press `e` and Enter on the main screen.

---

## The main screen

![The main screen](screenshots/tailmon-dashboard.png)

| Part | What it shows |
|---|---|
| **Top line** | The TAILMON version, whether this copy is [genuine](#tailmon-authenticity), and the date and time |
| **Operations Menu** | The [hotkeys](#hotkeys), with the current setting of Keep Alive, emails, timer and log size. `RL` is the [email rate limit](#4-amtm-email-notifications) |
| **Tailscale Service** | The installed Tailscale version, and whether its service is running (`alive`) or not (`dead`) |
| **Tailscale Connection Status** | Every device on your tailnet: its address, name, owner, system, and whether it's connected. This is Tailscale's own list, with extra details on versions that offer them (`hybrid-pq` marks a connection protected against future quantum computers) |
| **Tailscale Service Options** | The [operating mode](#3-operating-mode), and the settings the service starts with |
| **Tailscale Connection Commandline** | The switches TAILMON uses to connect, from items 4 to 7 of the Setup Menu |
| **Bottom line** | The time since the last check, and the prompt for a hotkey |

In the connection list, `direct` means two devices talk to each other without a detour, and `relay` means the traffic goes through one of Tailscale's
servers, which is slower but just as private.

When a new version of TAILMON is out, a line with a yellow marker appears above the top line:

![The notice of a new version](screenshots/tailmon-update-banner.png)

### Hotkeys

Type the letter and press **Enter**. TAILMON ignores anything longer than one character, so pasted text can't start something by accident.

| Key | Action |
|---|---|
| `R` | Restart the service and the connection, and apply your settings again |
| `S` `T` | Start or stop the Tailscale service |
| `U` `D` | Bring the connection up or down |
| `C` | Open the [Setup Menu](#the-setup-menu) |
| `K` `A` | Open the [Configuration options](#configuration-options), for Keep Alive and emails |
| `M` | Change the time between checks |
| `L` | Open the log, in the `nano` editor (CTRL-X closes it), and trim it to its set size |
| `O` | Edit the [Custom mode](#custom-mode) settings. Dimmed in the other modes |
| `W` | Hide the warning about a [replaced copy](#tailmon-authenticity). Only needed while that warning shows |
| `e` | Exit TAILMON |

> **Careful when you're away from home.** If you reach your router through Tailscale itself, `T`, `D` or a failed restart cuts you off. Use `R`
> rather than `T` followed by `S`, and have another way in.

> **Keep Alive undoes `T` and `D`.** With it on, TAILMON sees that Tailscale is down and starts it again. Turn it off first if you want Tailscale to
> stay stopped.

### Leaving TAILMON

| You do | What happens |
|---|---|
| **CTRL-A**, then **D** | Back to the prompt. TAILMON keeps monitoring in the background |
| `e` on the main screen | TAILMON stops, and so does the monitoring. Tailscale itself keeps running |
| Close the SSH window | A SCREEN session keeps running. A TAILMON started without one stops |

---

## The Setup Menu

Press `C` on the main screen, or type `tailmon -setup`.

![The Setup Menu](screenshots/tailmon-setup-menu.png)

The block at the top is explained under [TAILMON Authenticity](#tailmon-authenticity).

| Item | Does |
|---|---|
| `R` `S` `T` `U` `D` | [Restarts, starts, stops and connects](#starting-stopping-and-connecting) Tailscale |
| `P` `B` `F` | [Updates Tailscale](#updating-tailscale), or goes back to an older version |
| `I` | [Resets the connection](#resetting-the-connection) |
| (1) (2) | [Installs or uninstalls](#1-and-2-install-or-uninstall-tailscale) Tailscale |
| (3) | Sets the [operating mode](#3-operating-mode) |
| (4) to (7) | [Exit node](#4-exit-node), [routes](#5-advertise-routes), [site-to-site](#6-site-to-site) and [SSH](#7-tailscale-ssh) |
| (8) | [Configuration options](#configuration-options) for TAILMON itself |
| (9) | Installs `coreutils-timeout` and `screen` again, in case they are damaged |
| (10) | [Updates TAILMON](#updating-tailmon) |
| (11) | [Uninstalls TAILMON](#uninstalling) |
| `L` `M` | Starts monitoring in this window, or in a SCREEN session |
| `e` | Leaves the menu. Inside TAILMON's own SCREEN session this takes you to the main screen |

### Starting, stopping and connecting

Tailscale has two parts, and TAILMON shows and controls them separately:

- The **service** (`tailscaled`) is the program that runs on your router. `S` starts it, `T` stops it.
- The **connection** joins your router to your tailnet. `U` brings it up, `D` takes it down.

`R` does everything in the right order: disconnect, stop, apply your settings, start, connect.

### 1 and 2: Install or uninstall Tailscale

**(1)** installs Tailscale from Entware and applies the operating mode you chose. It then offers to update Tailscale to the latest version, as Entware's
is often a little behind. Your TAILMON settings are kept, so you can also use it to repair an installation.

**(2)** signs the router out of your tailnet, removes Tailscale and deletes its files. TAILMON stays. Your router may still be listed in Tailscale's
[admin console](https://login.tailscale.com/admin/machines); remove it there.

### 3: Operating mode

![Choosing the operating mode](screenshots/tailmon-operating-mode.png)

| Mode | How it works | Choose it when |
|---|---|---|
| **Userspace** (default) | Tailscale runs beside the router's system and doesn't touch the firewall | You want the safest choice. It's enough for most homes |
| **Kernel** | Tailscale gets its own network interface in the system. More efficient, but it can get in the way of other add-ons | Many users or a lot of traffic go through the router, or you need [site-to-site](#6-site-to-site) |
| **Custom** | You write all the settings yourself | You need switches that TAILMON has no menu for |

In Userspace mode, devices on your tailnet can reach your home network, but programs on the router itself can't open connections to the tailnet.

Choose a mode, then press `e` to apply it. TAILMON asks before it restarts Tailscale; if you answer `n`, press `R` later to apply it. Kernel and Custom
mode also add a line to `firewall-start`, which reconnects Tailscale whenever the router's firewall restarts.

### Custom mode

Press `O` to edit these settings. In this mode, items 4 to 7 of the Setup Menu are dimmed, because you set them yourself in (4).

![The Custom mode settings](screenshots/tailmon-custom-mode.png)

| Item | Setting |
|---|---|
| (1) ARGS | The switches the `tailscaled` service starts with |
| (2) PREARGS | What goes before the service's command, normally `nohup` |
| (3) PRECMD | A command to run before the service starts, such as `modprobe tun` for Kernel mode |
| (4) CMD | The switches for `tailscale up`, for example `--advertise-exit-node --advertise-routes=192.168.50.0/24 --accept-dns=false` |

- Custom mode starts with the Kernel settings, plus your exit node and routes. Accept Routes and SSH aren't carried over; add `--accept-routes` or
  `--ssh` to (4) if you use them.
- Don't type quotes around a value. Other special characters are kept exactly as you type them.
- Pressing Enter without typing anything **empties** that setting.
- Switching to Userspace or Kernel mode clears (4), so copy it first if you want to keep it.
- All of Tailscale's switches are listed [here](https://tailscale.com/kb/1241/tailscale-up).

### 4: Exit node

![Making the router an exit node](screenshots/tailmon-exit-node.png)

An exit node lets your other devices send **all** their internet traffic through your home connection, for example on a hotel's Wi-Fi.

1. Answer `y` to turn it on and `y` again to restart Tailscale.
2. [Approve the exit node](#4-finish-on-the-tailscale-website) in the admin console.
3. On your phone or laptop, choose your router as the exit node in the Tailscale app.

More in [Tailscale's guide](https://tailscale.com/docs/features/exit-nodes).

### 5: Advertise routes

Shares your home network with your tailnet, so you can reach devices that don't run Tailscale, such as a NAS at `192.168.50.20`. Express Install turns
this on for your router's own network.

<details>
<summary>Show screenshot</summary>

![Entering the networks to share](screenshots/tailmon-routes.png)

</details>

- Press Enter to use your router's own network, or type the network yourself: `192.168.50.0/24`.
- For several networks, separate them with commas and no spaces: `192.168.50.0/24,192.168.87.0/24`.
- [Approve the routes](#4-finish-on-the-tailscale-website) in the admin console.
- If the place you're visiting uses the same addresses as your home, its devices can get in the way of yours. An unusual home network, such as
  `192.168.87.0/24`, avoids this.

More in [Tailscale's guide](https://tailscale.com/docs/features/subnet-routers).

### 6: Site-to-site

Lets your router use the routes that **another** Tailscale router advertises, so that devices at both locations can reach each other. Phones and Windows
or Mac computers pick up routes by themselves; Linux devices, such as your router, need this option (`--accept-routes`).

<details>
<summary>Show screenshot</summary>

![Turning on site-to-site](screenshots/tailmon-site-to-site.png)

</details>

- Turn on (5) and (6) on **both** routers, and approve the routes of both.
- The two networks must be different, for example `192.168.50.0/24` and `192.168.87.0/24`.
- Use **Kernel mode**. In Userspace mode the router has no Tailscale network interface to send your network's traffic to.
- This is an advanced setup. Read [Tailscale's guide](https://tailscale.com/docs/features/site-to-site) first.

### 7: Tailscale SSH

Lets you open an SSH session to your router from other devices on your tailnet, using your Tailscale login instead of a password or key. Your
tailnet's access rules decide who may do so.

<details>
<summary>Show screenshot</summary>

![Turning on Tailscale SSH](screenshots/tailmon-ssh.png)

</details>

If you turned on SSH for your router in another way, turn it on here too, or TAILMON can't connect. More in
[Tailscale's guide](https://tailscale.com/docs/features/tailscale-ssh).

### How changed settings are applied

When you change items 4 to 7, TAILMON asks to restart Tailscale.

- **Yes:** TAILMON restarts Tailscale and sends all your settings in one command, so your router is never connected with half of them.
- **No:** the change is saved and applied the next time Tailscale connects, whether you, Keep Alive or an update restarts it.

Applying a change also clears settings you made **outside** TAILMON, such as `--accept-dns=false`. To keep a switch like that, use
[Custom mode](#custom-mode). An ordinary restart leaves them alone.

---

## Configuration options

Press `K` or `A` on the main screen, or item `8` in the Setup Menu.

![Configuration options](screenshots/tailmon-options.png)

### (1) Keep Tailscale Service Alive

With this on, TAILMON restarts Tailscale as soon as a check finds it down:

![TAILMON restarting Tailscale after it stopped](screenshots/tailmon-keep-alive.png)

If Tailscale is still down afterwards, TAILMON waits for the timer before it tries again. You get one email for each outage, not one for every try.

### (2) Timer Check Loop Interval

The seconds between two checks: 1 to 999, 60 by default.

### (3) Event Log size

How many rows to keep in TAILMON's log: 2000 by default, up to 9999, or 0 to never trim it. The log is trimmed when you open it with `L`.

### (4) AMTM Email Notifications

![Email notifications](screenshots/tailmon-email.png)

Emails use AMTM's settings, so set up and test email in AMTM first (its `em` option). Then press `t` here to send a test from TAILMON, and `e` to save
your choices.

| Type | You get an email when |
|---|---|
| (1) **Success** | The autoupdate installed a new version of Tailscale or TAILMON |
| (2) **Failure** | Keep Alive restarted Tailscale · the service's settings were lost and put back · the router restarted · the autoupdate couldn't reach TAILMON's or Tailscale's server · an update was refused, or TAILMON's own script [couldn't be authenticated](#tailmon-authenticity) |
| (r) **Rate limit** | The most emails to send per hour, or 0 for no limit. Emails above the limit are not sent later |

<details>
<summary>Show an example email</summary>

![The email after a restart by Keep Alive](screenshots/tailmon-email-alert.png)

</details>

### (5) Keep settings on Tailscale Entware updates

When Entware updates its Tailscale package, it replaces the service's file with a fresh one, and your operating mode is lost. Your router may then drop
off your tailnet. With this on, TAILMON compares the file with your settings at each check, puts them back, and restarts Tailscale.

### (6) Autostart on reboot

Starts TAILMON in a SCREEN session about 30 seconds after your USB drive is ready. If TAILMON starts within 10 minutes of a reboot, it also sends the
*router restarted* email.

<details>
<summary>Show screenshot</summary>

![Reboot Protection](screenshots/tailmon-autostart.png)

</details>

### (7) Scheduled Autoupdate

![The autoupdate scheduler](screenshots/tailmon-autoupdate.png)

Choose what to update, and then turn on the schedule:

| Item | Choices |
|---|---|
| (1) **TAILMON** | On or off. Follows the track, Stable or Beta, that you chose under [Updating TAILMON](#updating-tailmon) |
| (2) **Tailscale** | Press it again to change it: *Disabled*, *Current track* (the releases you already follow), or *Beta* (never goes back to an older version) |
| (y) (n) | Turns the daily schedule on or off. `y` asks for the hour (0-23) and minute (0-59) |

While an update runs, the main screen shows *Maintenance Mode*. After a new version of TAILMON, the monitor restarts by itself; after a new version of
Tailscale, TAILMON restarts Tailscale with your settings.

---

## Updating Tailscale

In the Setup Menu:

| Key | Does |
|---|---|
| `P` | Updates to the latest version |
| `B` | Updates to the latest **Beta** version |
| `F` | Installs an older version, if a new one gives you trouble |

Each one asks whether to restart Tailscale afterwards. The new version only runs after that restart.

**Going back to an older version.** Type the version number. TAILMON checks that it exists for your router before it changes anything.

<details>
<summary>Show screenshot</summary>

![Going back to an older version of Tailscale](screenshots/tailmon-downgrade.png)

</details>

These versions come straight from Tailscale. The Merlin wiki advises staying with Entware's own version, as the newest one may not be fully
compatible with the firmware. If a new version doesn't work well, `F` takes you back. Also turn off the Tailscale autoupdate, or it will install the new
version again.

### Resetting the connection

`I` sends `tailscale up --reset` and connects again with your TAILMON settings. Use it when Tailscale refuses to connect because of a setting made
outside TAILMON, often with a message that the command *"requires mentioning all non-default flags"*.

<details>
<summary>Show screenshot</summary>

![Resetting the connection](screenshots/tailmon-reset.png)

</details>

---

## Updating TAILMON

Press `10` in the Setup Menu. Press `0` or `1` to follow the **Stable** or **Beta** track, and `y` to install.

![Installing a new version](screenshots/tailmon-update.png)

After a key press, TAILMON restarts on its main screen with the new version. Other ways to update:

- every night, with the [scheduled autoupdate](#7-scheduled-autoupdate);
- through AMTM, which installs Stable releases only.

Every download is checked before it's installed. TAILMON refuses a copy that:

- was changed after its release, or isn't signed by the author;
- is older than your version, unless you chose to go back to it in the update menu;
- can't be checked on this router, because it has no `openssl`.

Your current version then stays as it is, and the screen and the log say why. The scheduled autoupdate also sends an email.

### TAILMON Authenticity

Each release carries a digital signature made with the author's private key. TAILMON checks its own script while it runs, and shows the result in the
top line of the main screen and at the top of the Setup Menu:

| Word | Meaning |
|---|---|
| `ok` (green) | The script is exactly as the author released it |
| `invalid` (red) | It was changed after release, and couldn't be replaced with a verified copy |
| `unsigned` (red) | It has no signature, for example a fork or your own version |
| `restored` (red) | An altered script was found and replaced with the last verified copy |
| `unchecked` (yellow) | This router can't check it, for example because it has no `openssl` |

![The warning after an altered copy was replaced](screenshots/tailmon-dashboard-restored.png)

- **An altered script is put back.** TAILMON keeps a copy of the last version that passed the check. If the installed script is changed, TAILMON
  replaces it with that copy and restarts, so **your own edits to a signed `tailmon.sh` are undone**. Press `W` to hide the warning; `[restored]` stays
  until TAILMON is restarted.
- **A copy with no signature isn't replaced.** It runs, with a warning that can't be hidden.
- With failure emails on, you get one email for each altered or unsigned copy.
- **Methods** names the signatures that were checked, for example `ML-DSA-87 + ECDSA P-384`: a normal one, and a post-quantum one made to resist future
  quantum computers. The second needs OpenSSL 3.5 or later; with an older version only the first is checked, and the line says so.

---

## Uninstalling

Press `11` in the Setup Menu and confirm twice. This removes TAILMON with its settings and log, its autostart and autoupdate entries, and the `tailmon`
command. It then asks whether to remove Tailscale too.

<details>
<summary>Show screenshot</summary>

![Uninstalling TAILMON](screenshots/tailmon-uninstall.png)

</details>

- If you keep Tailscale, it goes on running with its current settings.
- If you remove it, also delete your router from Tailscale's [admin console](https://login.tailscale.com/admin/machines).
- Any line with `tailmon.sh` in `post-mount` and `services-start` is removed, including ones you added yourself.
- The Entware packages `screen` and `coreutils-timeout` stay, as other scripts may use them.

To remove only Tailscale and keep TAILMON, use item `2`.

---

## Troubleshooting

| Problem | What to do |
|---|---|
| `tailmon: not found` | Log out of SSH and back in. The command is added the first time the main screen opens |
| *Monitoring Mode is unavailable* | Tailscale isn't fully installed. Use item `1` in the Setup Menu |
| You can reach the router, but not the devices behind it | [Approve the routes](#4-finish-on-the-tailscale-website) in the admin console. On a Linux computer, also run `tailscale set --accept-routes` |
| You can't choose the router as exit node | Turn on [item 4](#4-exit-node) and approve the exit node in the admin console |
| The router dropped off the tailnet after months | Its key expired. Press `R`, open the login link, and then [disable key expiry](#4-finish-on-the-tailscale-website) |
| *requires mentioning all non-default flags* | A setting was made outside TAILMON. [Reset the connection](#resetting-the-connection) with `I` |
| Tailscale starts again after you stop it | [Keep Alive](#1-keep-tailscale-service-alive) does that. Turn it off first |
| The settings are gone after an Entware update | Press `R`, and turn on [item 5](#5-keep-settings-on-tailscale-entware-updates) of the configuration options |
| A new Tailscale version gives trouble | Go back with `F`, and turn off its [autoupdate](#7-scheduled-autoupdate) |
| No emails arrive | Test email in AMTM first, then with `t` in TAILMON. Check that the right type is on, and the rate limit |
| An update is refused | The screen and log give the reason. Install the latest release by hand with the [install command](#1-install-tailmon) |
| `invalid` or `unsigned` in the top line | Install the latest release with the [install command](#1-install-tailmon) |

The log (`L` on the main screen) shows what TAILMON did and when. This is Keep Alive at work:

```
Jan 03 2027 10:24:36 HomeRouter TAILMON[21734] - ERROR: Tailscale Status producing errors. Restarting services.
Jan 03 2027 10:24:37 HomeRouter TAILMON[21734] - INFO: Tailscale Connection stopped.
Jan 03 2027 10:24:38 HomeRouter TAILMON[21734] - INFO: Tailscale Service stopped.
Jan 03 2027 10:24:39 HomeRouter TAILMON[21734] - INFO: Tailscale Service started.
Jan 03 2027 10:24:42 HomeRouter TAILMON[21734] - INFO: Tailscale Connection started.
```

---

## Reference

### Commands

| Type | Does |
|---|---|
| `tailmon` | Opens the running TAILMON in its SCREEN session, or starts one |
| `tailmon -setup` | Opens the Setup Menu |
| `tailmon -bw` | Runs TAILMON in this window without colors |
| `tailmon -h` | Lists the options |
| `tailmon -email` | Sends the *Router Has Unexpectedly Restarted* email, for use in your own startup scripts. To test your email settings, use `t` under [emails](#4-amtm-email-notifications) instead |
| `tailmon -autoupdate` | Runs the autoupdate now, with your choices under (7) |
| `tailmon -noswitch` | Runs TAILMON in this window, without a SCREEN session |

In scripts and cron jobs, write `sh /jffs/scripts/tailmon.sh` instead of `tailmon`. There, `-screen` starts the SCREEN session after a short notice, and
`-screen -now` right away.

### Files

| Where | What |
|---|---|
| `/jffs/scripts/tailmon.sh` | TAILMON |
| `/jffs/addons/tailmon.d/tailmon.cfg` | Your settings |
| `/jffs/addons/tailmon.d/tailmon.log` | The log |
| `/jffs/addons/tailmon.d/tailmon.sh.verified` | The last copy of TAILMON that passed its signature check |
| `/opt/etc/init.d/S06tailscaled` | The Tailscale service, from Entware, with your operating mode |
| `/opt/var/tailscaled.state`, `/opt/var/lib/tailscale/` | Tailscale's own data, with your router's login |
| `/jffs/addons/shared-libs/` | The email library, shared with other scripts |

### Changes to your router's own files

| File | Line | When |
|---|---|---|
| `/jffs/configs/profile.add` | The `tailmon` command | Always |
| `/jffs/scripts/post-mount` | Starts TAILMON | Autostart is on |
| `/jffs/scripts/services-start` | The autoupdate's cron job (`RunTAILMONcheck`) | The schedule is on |
| `/jffs/scripts/firewall-start` | Reconnects Tailscale when the firewall restarts | Kernel or Custom mode |
| `/jffs/scripts/init-start` | Turns on IP forwarding | Only if your router had it off, for example in repeater mode |

Everything else in these files is left as it is.

### Older routers

Routers with a 32-bit ARMv7 processor and kernel 2.6, such as the RT-AC68U, need another Tailscale package, `tailscale_nohf`. TAILMON recognizes them and
installs it by itself.

The normal Entware for these routers only has an old Tailscale version (1.46). To get current ones, use @garycnew's backports repository: choose
**backports-mirror** when you install Entware (the question only appears on these routers), or point an existing Entware to it. Thanks to @jksmurf and
@ColinTaylor for working this out.

---

## Thanks and support

TAILMON is made by Viktor Jaep. Huge thanks to @jksmurf, whose idea this was, and to @Aiadi, @kuki68ster and @ColinTaylor for testing Tailscale's
abilities, limits and stability on these routers. Thanks also to @Martinski, @ExtremeFiretop, @rung, @nuTTeLLo, @rangermix, Mike Beaton and everyone who
reported a problem or contributed code.

- **Questions and help:** the
  [TAILMON thread on SNBForums](https://www.snbforums.com/threads/tailmon-v1-4-2-2026-sep-16-wireguard-based-tailscale-installer-configurator-and-monitor-available-in-amtm.97556/)
- **Source, releases and changelog:** [github.com/ViktorJp/TAILMON](https://github.com/ViktorJp/TAILMON)
- **Tailscale on Merlin by hand:** @ColinTaylor's [wiki page](https://github.com/Asuswrt-Merlin/asuswrt-merlin.ng/wiki/Installing-Tailscale-through-Entware)
  explains the parts that TAILMON manages for you
- **Tailscale's documentation:** [tailscale.com/docs](https://tailscale.com/docs)
