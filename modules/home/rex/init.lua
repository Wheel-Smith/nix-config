-- Migrated from ~/.config/tmux/tmux.conf (prefix ctrl+a)

-- tmux.conf:89 bind C-a send-prefix
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- tmux.conf:105 bind-key -T root C-l send-keys C-l
rex.bind("ctrl+l", "pane.send_key", { key = "ctrl+l" })

-- tmux.conf:108 reload config
rex.bind("ctrl+a>r", "client.config.reload")

-- tmux.conf:111-112 splits
rex.bind("ctrl+a>\\", "pane.split", { direction = "right" })
rex.bind("ctrl+a>-", "pane.split", { direction = "down" })

-- tmux.conf:115 new window
rex.bind("ctrl+a>c", "client.tab.new")

-- tmux.conf:118 break pane
rex.bind("ctrl+a>b", "pane.move_to_new_tab")

-- tmux.conf:121-124 pane navigation
rex.bind("ctrl+a>up", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>down", "pane.focus", { direction = "down" })
rex.bind("ctrl+a>left", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>right", "pane.focus", { direction = "right" })

-- Remote Rex servers (installed by homelab's Ansible `rex` role, or by hand on
-- the PhishOps hosts). Labels and endpoints are the ssh aliases, so ssh's own
-- config (keys, users, Tailscale SSH) decides how each is reached.
rex.host{ label = "thinkcentre",  endpoints = { "ssh://thinkcentre" } }
rex.host{ label = "proxmox",      endpoints = { "ssh://proxmox" } }
rex.host{ label = "pi-home",      endpoints = { "ssh://pi-home" } }
rex.host{ label = "phishops-mta", endpoints = { "ssh://phishops-mta" } }
rex.host{ label = "PhishOps_VPS", endpoints = { "ssh://PhishOps_VPS" } }

-- Homelab layout: one session per host, named after the host, with the
-- tabs below. Missing sessions and tabs are created; existing ones are
-- reused, so running it again only fills gaps. Ends in the session picker.
local terminal = "com.superlogical.terminal.shell"

-- Each tab is a login shell with `run` typed into it, so quitting the tool
-- leaves a prompt instead of closing the tab (and, with the last tab, the
-- session). Up-arrow and Enter start it again.
local homelab = {
  { host = "thinkcentre", tabs = {
    { label = "docker",  run = "lazydocker" },
    { label = "monitor", run = "btop" },
  } },
  { host = "proxmox", tabs = {
    { label = "monitor", run = "btop" },
  } },
  { host = "pi-home", tabs = {
    { label = "monitor", run = "btop" },
  } },
}
local focus_host = "thinkcentre"

local function window_for(tab)
  return {
    window_label = tab.label,
    layout = { block = { flavor = terminal, label = tab.label,
                         options = { initial_input = tab.run .. "\n" } } },
  }
end

-- Returns the session ID of the host's session, creating it or its missing
-- tabs as needed.
local function ensure_host(spec)
  local server = rex.server(spec.host)
  local listed = assert(server.call("session.list", {}))
  local session_id
  for _, s in ipairs(listed.sessions or {}) do
    if s.label == spec.host then session_id = s.session_id end
  end

  if not session_id then
    local windows = {}
    for _, tab in ipairs(spec.tabs) do windows[#windows + 1] = window_for(tab) end
    local created = assert(server.call("session.create",
      { label = spec.host, initial_windows = windows }))
    return created.session_id or (created.session and created.session.session_id)
  end

  -- Reading a session's windows needs the connection attached to it. That
  -- connection to the host is shared with Rex.app, so never detach afterwards:
  -- a detach here knocks the app's open tabs off the session ("stream is not
  -- attached", 2026-12-04).
  local attached = assert(server.call("session.attach", { session_id = session_id }))
  local have = {}
  for _, w in ipairs((attached.view or {}).windows or {}) do
    if w.label then have[w.label] = true end
  end
  for _, tab in ipairs(spec.tabs) do
    if not have[tab.label] then
      local w = window_for(tab)
      assert(server.call("session.new_window", {
        session_id = session_id, window_label = w.window_label,
        layout = w.layout, focus = false,
      }))
    end
  end
  return session_id
end

rex.action{
  name = "homelab",
  title = "Homelab",
  description = "Open or refresh the per-host homelab sessions (docker and monitor tabs)",
  keywords = "thinkcentre proxmox pi-home btop lazydocker",
  run = function(ctx)
    local focus_session
    for _, spec in ipairs(homelab) do
      local ok, id = pcall(ensure_host, spec)
      if not ok then
        rex.log("warn", "homelab: " .. spec.host .. ": " .. tostring(id))
      elseif spec.host == focus_host then
        focus_session = id
      end
    end
    -- The app resolves "Go to Session" only against the Mac's own server, and
    -- selecting a remote session through that host's server needs Rex.app's
    -- Remote Control, which stays off. So: open the session picker instead.
    if ctx.client_id then
      rex.client.queue("session.switch")
    end
    return { session_id = focus_session }
  end,
}

-- Homelab layout: palette "Homelab", or prefix then H.
rex.bind("ctrl+a>shift+h", "homelab")
