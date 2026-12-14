local cutils = require("common-utils")
local log = Log.open_topic("s-headphone-volume")
local pending_nodes = {}
local pending_devices = {}
local saved_volumes = {}
local device_keys = {}
local applied_devices = {}

local function get_config_home()
  local config_home = os and os.getenv and os.getenv("XDG_CONFIG_HOME")
  if not config_home or config_home == "" then
    local home = os and os.getenv and os.getenv("HOME")
    config_home = home and (home .. "/.config")
  end
  return config_home
end

local function load_policy()
  local enabled = true
  local volume = 0.5
  local config_home = get_config_home()
  local file = config_home and io and io.open
      and io.open(config_home .. "/myquickshell/headphone-volume-policy.conf", "r")
  if file then
    for line in file:lines() do
      local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
      if key == "enabled" then
        enabled = value == "true"
      elseif key == "max_volume" then
        local parsed = tonumber(value)
        if parsed then
          volume = math.max(0.1, math.min(1, parsed))
        end
      end
    end
    file:close()
  end
  return enabled, volume
end

local function load_applied_devices()
  local config_home = get_config_home()
  local file = config_home and io and io.open
      and io.open(config_home .. "/wireplumber/headphone-volume-applied.conf", "r")
  if not file then
    return
  end
  for line in file:lines() do
    if line ~= "" then
      applied_devices[line] = true
    end
  end
  file:close()
end

local function mark_device_applied(key)
  if applied_devices[key] then
    return
  end
  applied_devices[key] = true
  local config_home = get_config_home()
  local file = config_home and io and io.open
      and io.open(config_home .. "/wireplumber/headphone-volume-applied.conf", "a")
  if not file then
    log:warning("Could not persist first-connection volume setup for " .. key)
    return
  end
  file:write(key, "\n")
  file:close()
end

local rule_enabled, max_volume = load_policy()
load_applied_devices()
-- WirePlumber stores channel volume using a cubic scale.
local max_channel_volume = max_volume ^ 3

local function is_headphone_form_factor(event, node)
  local props = node.properties
  local form_factor = props["device.form-factor"]

  local device_id = tonumber(props["device.id"])
  if not form_factor and device_id then
    local device_om = event:get_source():call("get-object-manager", "device")
    local device = device_om:lookup {
      Constraint {
        "bound-id", "=", device_id, type = "gobject",
      },
    }
    form_factor = device and device.properties["device.form-factor"]
  end

  if not form_factor then
    return false
  end

  form_factor = string.lower(form_factor)
  return form_factor == "headphone" or form_factor == "headphones"
      or form_factor == "headset" or form_factor == "earbud"
      or form_factor == "earbuds"
end

local function is_headphone_route(route)
  if not route or route.direction ~= "Output" then
    return false
  end

  local route_name = string.lower((route.name or "") .. " " .. (route.description or ""))
  return route_name:find("headphone", 1, true) ~= nil
      or route_name:find("headset", 1, true) ~= nil
      or route_name:find("earbud", 1, true) ~= nil
end

local function get_volume_key(properties)
  local stable_id = properties["api.bluez5.address"]
      or properties["device.serial"]
      or properties["device.name"]
      or properties["node.name"]
  return stable_id and tostring(stable_id)
end

local function remember_volume(node)
  local key = get_volume_key(node.properties)
  if not key then
    return
  end

  for param in node:iterate_params("Props") do
    local props = cutils.parseParam(param, "Props")
    if props and props.volume then
      local channels
      if props.channelVolumes then
        channels = {}
        for i, channel_volume in ipairs(props.channelVolumes) do
          channels[i] = channel_volume
        end
      end
      saved_volumes[key] = {
        volume = props.volume,
        channelVolumes = channels,
      }
      return
    end
  end
end

local function has_connected_headphone_route(device)
  for param in device:iterate_params("EnumRoute") do
    local route = cutils.parseParam(param, "EnumRoute")
    if route and route.available == "yes" and is_headphone_route(route) then
      return true
    end
  end
  return false
end

local function get_headphone_route_channels(device)
  for param in device:iterate_params("Route") do
    local route = cutils.parseParam(param, "Route")
    local props = route and route.props and route.props.properties
    if route and is_headphone_route(route) and props and props.channelVolumes then
      return props.channelVolumes
    end
  end
end

local function adjust_device_route_volume(device, volume_key)
  if not rule_enabled then
    return
  end
  local id = device["bound-id"]
  local key = volume_key or (id and device_keys[id])
  if key and applied_devices[key] then
    return
  end
  local saved = key and saved_volumes[key]
  for param in device:iterate_params("Route") do
    local route = cutils.parseParam(param, "Route")
    local route_props = route and route.props and route.props.properties
    local channels = route_props and route_props.channelVolumes
    if route and is_headphone_route(route) and channels then
      local capped_channels = {}
      local changed = false
      for i, channel_volume in ipairs(channels) do
        capped_channels[i] = math.min(channel_volume, max_channel_volume)
        if saved then
          local saved_channel = saved.channelVolumes
              and (saved.channelVolumes[i] or saved.channelVolumes[1])
          local saved_volume = saved_channel
              or (saved.volume and saved.volume ^ 3)
          if saved_volume then
            capped_channels[i] = math.min(capped_channels[i], saved_volume)
          end
        end
        changed = changed or capped_channels[i] < channel_volume
      end

      if changed then
        table.insert(capped_channels, 1, "Spa:Float")
        device:set_param("Route", Pod.Object({
          "Spa:Pod:Object:Param:Route", "Route",
          index = route.index,
          device = route.device,
          props = Pod.Object({
            "Spa:Pod:Object:Param:Props", "Route",
            mute = route_props.mute,
            channelVolumes = Pod.Array(capped_channels),
          }),
          save = true,
        }))
      end
    end
  end
end

local function extend_device_window(id, entry)
  if entry.timeout then
    return
  end

  entry.timeout = Core.timeout_add(1000, function()
    if pending_devices[id] == entry then
      pending_devices[id] = nil
      entry.timeout = nil
    end
  end)
end

local function begin_device_route_adjustment(device)
  local id = device["bound-id"]
  if not id then
    return
  end

  local entry = pending_devices[id] or { device = device }
  entry.device = device
  pending_devices[id] = entry
  extend_device_window(id, entry)
end

local function handle_pending_device_route_change(device)
  local id = device["bound-id"]
  local entry = id and pending_devices[id]
  if entry then
    entry.device = device
    extend_device_window(id, entry)
  end
end

local function adjust_connection_volume(node, source)
  if not rule_enabled then
    return
  end
  local device_id = tonumber(node.properties["device.id"])
  local device
  if device_id then
    local device_om = source:call("get-object-manager", "device")
    device = device_om:lookup {
      Constraint {
        "bound-id", "=", device_id, type = "gobject",
      },
    }
  end
  local route_channels = device and get_headphone_route_channels(device)
  local key = get_volume_key(node.properties)
  if not key then
    log:warning("Skipping first-connection volume setup; headphone has no stable device identifier")
    return
  end
  if applied_devices[key] then
    return
  end
  local saved = key and saved_volumes[key]
  if device and key then
    local bound_id = device["bound-id"]
    if bound_id then
      device_keys[bound_id] = key
    end
  end
  local props_to_set = nil
  local found_props = false

  for param in node:iterate_params("Props") do
    local props = cutils.parseParam(param, "Props")
    if props then
      found_props = true
      local volume = props.volume
      local channels = props.channelVolumes
      local changed = false

      if saved and saved.volume and (not volume or saved.volume < volume) then
        volume = saved.volume
        changed = true
      end

      if route_channels then
        local route_volume = 0
        for _, channel_volume in ipairs(route_channels) do
          route_volume = math.max(route_volume, channel_volume)
        end
        route_volume = route_volume ^ (1 / 3)
        if not volume or route_volume < volume then
          volume = route_volume
          changed = true
        end
      end

      if volume and volume > max_volume then
        volume = max_volume
        changed = true
      end

      if channels or route_channels or (saved and saved.channelVolumes) then
        local capped_channels = {}
        changed = changed or (channels == nil and route_channels ~= nil)
        local channel_count = math.max(
            channels and #channels or 0,
            route_channels and #route_channels or 0,
            saved and saved.channelVolumes and #saved.channelVolumes or 0)
        for i = 1, channel_count do
          local channel_volume = channels and channels[i]
              or (route_channels and (route_channels[i] or route_channels[1]))
              or (saved and saved.channelVolumes
                  and (saved.channelVolumes[i] or saved.channelVolumes[1]))
          capped_channels[i] = math.min(channel_volume, max_channel_volume)
          if route_channels then
            local route_channel = route_channels[i] or route_channels[1]
            capped_channels[i] = math.min(capped_channels[i], route_channel)
          end
          if saved then
            local saved_channel = saved.channelVolumes
                and (saved.channelVolumes[i] or saved.channelVolumes[1])
            local saved_volume = saved_channel
                or (saved.volume and saved.volume ^ 3)
            if saved_volume then
              capped_channels[i] = math.min(capped_channels[i], saved_volume)
            end
          end
          changed = changed or capped_channels[i] < (channels and channels[i] or channel_volume)
        end
        if changed then
          table.insert(capped_channels, 1, "Spa:Float")
          channels = Pod.Array(capped_channels)
        end
      end

      if changed then
        props_to_set = Pod.Object({
          "Spa:Pod:Object:Param:Props", "Props",
          volume = volume,
          channelVolumes = channels,
        })
        break
      end
    end
  end

  if props_to_set then
    node:set_param("Props", props_to_set)
  end

  if device then
    adjust_device_route_volume(device, key)
  end
  if found_props then
    mark_device_applied(key)
  end
end

local function extend_connection_window(id, entry)
  if entry.timeout then
    entry.timeout:destroy()
    entry.timeout = nil
  end

  entry.timeout = Core.timeout_add(1000, function()
    if pending_nodes[id] == entry then
      pending_nodes[id] = nil
      entry.timeout = nil
      adjust_connection_volume(entry.node, entry.source)
      remember_volume(entry.node)
    end
  end)
end

local function await_node_binding(id, entry)
  entry.bind_timeout = Core.timeout_add(25, function()
    entry.bind_timeout = nil
    if pending_nodes[id] ~= entry then
      return
    end
    if not entry.node["bound-id"] then
      await_node_binding(id, entry)
      return
    end

    extend_connection_window(id, entry)
  end)
end

local function begin_connection_adjustment(node, event)
  local id = node.id
  local entry = pending_nodes[id] or { node = node }
  entry.node = node
  entry.source = event:get_source()
  pending_nodes[id] = entry

  if entry.bind_timeout then
    entry.bind_timeout:destroy()
  end
  await_node_binding(id, entry)
end

local function handle_initial_volume_change(node, event)
  local id = node.id
  local entry = pending_nodes[id]
  if entry then
    entry.source = event:get_source()
    if not entry.bind_timeout then
      extend_connection_window(id, entry)
    end
  else
    remember_volume(node)
  end
end

local function clear_pending_adjustment(node)
  local id = node.id
  local entry = pending_nodes[id]
  if entry then
    if entry.timeout then
      entry.timeout:destroy()
    end
    if entry.bind_timeout then
      entry.bind_timeout:destroy()
    end
    pending_nodes[id] = nil
  end
end

local function begin_device_connection_adjustment(event, device)
  local source = event:get_source()
  local node_om = source:call("get-object-manager", "node")
  local device_id = tostring(device["bound-id"])

  for node in node_om:iterate {
    type = "node",
    Constraint { "media.class", "=", "Audio/Sink", type = "pw-global" },
    Constraint { "device.id", "=", device_id, type = "pw-global" },
  } do
    begin_connection_adjustment(node, event)
  end
end

SimpleEventHook {
  name = "node/headphone-volume-on-connect",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-added" },
      Constraint { "media.class", "=", "Audio/Sink" },
    },
  },
  execute = function(event)
    local node = event:get_subject()
    if is_headphone_form_factor(event, node) then
      begin_connection_adjustment(node, event)
    end
  end,
}:register()

SimpleEventHook {
  name = "node/headphone-volume-initial-props",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-params-changed" },
      Constraint { "event.subject.param-id", "=", "Props" },
      Constraint { "media.class", "=", "Audio/Sink" },
    },
  },
  execute = function(event)
    handle_initial_volume_change(event:get_subject(), event)
  end,
}:register()

SimpleEventHook {
  name = "node/headphone-volume-cleanup",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-removed" },
      Constraint { "media.class", "=", "Audio/Sink" },
    },
  },
  execute = function(event)
    clear_pending_adjustment(event:get_subject())
  end,
}:register()

SimpleEventHook {
  name = "device/headphone-volume-on-connect",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "device-params-changed" },
      Constraint { "event.subject.param-id", "=", "EnumRoute" },
    },
  },
  execute = function(event)
    local device = event:get_subject()
    if has_connected_headphone_route(device) then
      begin_device_route_adjustment(device)
      begin_device_connection_adjustment(event, device)
    end
  end,
}:register()

SimpleEventHook {
  name = "device/headphone-volume-initial-route",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "device-params-changed" },
      Constraint { "event.subject.param-id", "=", "Route" },
    },
  },
  execute = function(event)
    local device = event:get_subject()
    local id = device["bound-id"]
    if id and pending_devices[id] then
      handle_pending_device_route_change(device)
      begin_device_connection_adjustment(event, device)
    end
  end,
}:register()
