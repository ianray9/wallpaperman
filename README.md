# wallpaperman

Really simple wallpaper manager that works for both hyprpaper and hyprlock I built for personal use and to share with friends. Can make pull requests but can't promise how soon I will get to them.

## Features

Browse your wallpaper collection with live terminal previews, assign wallpapers to individual monitors, and automatically update Hyprpaper using symbolic links.

- Automatically detects connected monitors.
- Select one or multiple monitors.
- Interactive wallpaper selection with FZF.
- Live image previews powered by Chafa.
- Automatically creates and updates symbolic links.
- Applies wallpapers through Hyprpaper.
- First-run setup wizard.
- Persistent configuration stored in `~/.config/wallpaperman/config`.

## Requirements

- Linux running Hyprland
- Hyprpaper
- Bash
- fzf
- chafa
- jq

Install dependencies on Arch:

```bash
sudo pacman -S hyprland hyprpaper fzf chafa jq
```

## Installation

Clone repo into your local bins:

```bash
git clone https://github.com/ianray9/wallpaperman.git ~/.local/share/wallpaperman
```

Create a user binary directory:

```bash
mkdir -p ~/.local/bin
```

Make the script executable:

```bash
chmod +x ~/.local/share/wallpaperman/wallpaper-manager.sh
```

Create a command symlink:

```bash
ln -sf ~/.local/share/wallpaperman/wallpaper-manager.sh ~/.local/bin/wallpaperman
```

Make sure `~/.local/bin` is included in your PATH.

## First-Time Setup

Launch wallpaperman:

```bash
wallpaperman
```

On first launch, a setup wizard will ask for a few settings:

- Wallpaper directory
- Symlink directory
- Preview dimensions

Your settings are saved automatically to:

```text
~/.config/wallpaperman/config
```

You won't need to configure these settings again unless you run the setup command.

## Wallpaper Storage

Place your wallpaper images in your configured wallpaper directory.

Default location:

```text
~/Pictures/wallpapers/
```

Supported formats:

- JPG / JPEG
- PNG
- WEBP
- AVIF
- GIF

## Finding Your Monitor Names

Wallpaperman automatically detects connected monitors using Hyprland.

To see your connected monitors, run:

```bash
hyprctl monitors
```

For a simpler list containing only monitor names:

```bash
hyprctl monitors -j | jq -r '.[].name'
```

Use these exact names when configuring Hyprpaper and Hyprlock.

## Usage

Launch the manager:

```bash
wallpaperman
```

Select the monitors you want to configure using TAB.

- Press ENTER to confirm.
- Browse your wallpaper collection.
- Preview images while navigating.
- Press ENTER to assign a wallpaper to each monitor.
- Press ESC to cancel.

Only the monitors selected during that session will be updated.

## Configuration

Wallpaperman creates symbolic links in your configured output directory.

Default location:

`~/.config/hypr/wallpapers/`

- `<monitor-name-1>.png` -> `/path/to/wallpaper.jpg`
- `<monitor-name-2>.png` -> `/path/to/wallpaper.png`

These links provide consistent paths for Hyprpaper and Hyprlock.

## Hyprpaper

Add a wallpaper block for each monitor in your `hyprpaper.conf`:

```ini
wallpaper {
    monitor = <monitor-name-1>
    path = ~/.config/hypr/wallpapers/<monitor-name-1>.png
    fit_mode = cover
}

wallpaper {
    monitor = <monitor-name-2>
    path = ~/.config/hypr/wallpapers/<monitor-name-2>.png
    fit_mode = cover
}
```

## Hyprlock

Use the same symbolic links in your `hyprlock.conf`:

```ini
background {
    monitor = <monitor-name-1>
    path = ~/.config/hypr/wallpapers/<monitor-name-1>.png
    blur_passes = 2
    brightness = 0.5
}

background {
    monitor = <monitor-name-2>
    path = ~/.config/hypr/wallpapers/<monitor-name-2>.png
    blur_passes = 2
    brightness = 0.5
}
```

Configure a background block for every monitor you want to display a lock-screen wallpaper on.

## Commands

```bash
wallpaperman           # Launch wallpaper selector
wallpaperman --setup   # Reconfigure settings
wallpaperman --help    # Display help
wallpaperman --version # Display version
```

## Uninstallation
```bash
rm ~/.local/bin/wallpaperman
rm -rf ~/.local/share/wallpaperman
rm -rf ~/.config/wallpaperman
```

Optionally, remove the wallpaper symlinks
```bash
rm -rf ~/.config/hypr/wallpapers
```
