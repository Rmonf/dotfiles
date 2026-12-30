-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/Configuring/Basics/Autostart/

-- Autostart necessary processes (like notifications daemons, status bars, etc.)
-- Or execute your favorite apps at launch like this:
--
-- hl.on("hyprland.start", function ()
--   hl.exec_cmd(terminal)
--   hl.exec_cmd("nm-applet")
--   hl.exec_cmd("waybar & hyprpaper & firefox")
-- end)

hl.on("hyprland.start", function ()
  local is_laptop = os.execute("ls /sys/class/power_supply/BAT* >/dev/null 2>&1") == true -- Laptop check (if there's a battery)
  
  if is_laptop then                                                                       -- Laptop-specific config paths
    hl.exec_cmd("uwsm app -- hypridle -c ~/.config/hypr/hypridle-laptop.conf")
  else                                                                                    -- Regular config paths
    hl.exec_cmd("uwsm app -- hypridle")
  end

  hl.exec_cmd("uwsm app -- /usr/lib/hyprpolkitagent/hyprpolkitagent")                     -- Auth Agent
  hl.exec_cmd("uwsm app -- awww-daemon")                                                  -- Wallpaper Daemon
  -- Clipboard persistence
  hl.exec_cmd("uwsm app -- wl-paste --type text --watch cliphist -max-items 100 store")
  hl.exec_cmd("uwsm app -- wl-paste --type image --watch cliphist -max-items 100 store")
  hl.exec_cmd("uwsm app -- wl-clip-persist --clipboard regular")
  -- Quickshell (optimized for desktop/laptop)
  hl.exec_cmd("uwsm app -a qs -- sh -c 'export MALLOC_CONF=background_thread:true,dirty_decay_ms:5000,muzzy_decay_ms:5000,narenas:2,thp:never; [ \"${__GLX_VENDOR_LIBRARY_NAME:-}\" = nvidia ] && [ -r /usr/share/glvnd/egl_vendor.d/10_nvidia.json ] && export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json; exec qs'")
  --hl.exec_cmd("uwsm app -- noctalia")
  

end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
