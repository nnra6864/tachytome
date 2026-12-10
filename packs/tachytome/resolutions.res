# Resolution presets that come with Tachytome
# Yours go in `.res` files in `~~/script-opts/tachytome/`, e.g. `user.res`, `m` in the Presets list manages them
# `<name> = <chain>`, `disabled` in front turns one off, the `#` lines above are its description
# See Resolution Presets in the README for the details

# @desc_res_autocrop Crops black bars
autocrop = auto

# @desc_res_midres 3/4 the size, e.g. 2560x1440 to 1920x1080
midres = 0.75x

# @desc_res_halfres 1/2 size, e.g. 2560x1440 to 1280x720
halfres = 0.5x

# Examples, turn them on in the Preset Manager

# @desc_res_sizes Common sizes, on the short side so vertical works too, 2k is 1440p
disabled hd  = 720p
disabled fhd = 1080p
disabled qhd = 1440p
disabled 2k  = 1440p
disabled uhd = 2160p
disabled 4k  = 2160p
disabled 8k  = 4320p

# @desc_res_vertical Vertical 9:16, cuts the sides off
disabled vertical = 1080x1920 cover

# @desc_res_cs Stretched 1280x1024 games back to their own frame
disabled cs = 1280x1024 stretch
