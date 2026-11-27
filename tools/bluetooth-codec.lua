local utils = require("common-utils")
local args = (...):parse()
local deviceName = tostring(args.device or "")

local manager = ObjectManager {
  Interest {
    type = "device",
    Constraint { "media.class", "=", "Audio/Device", type = "pw-global" },
  }
}

local resolved = false

local function inspectDevice(device)
  if resolved or deviceName == "" then
    return
  end
  if (device.properties["device.name"] or "") ~= deviceName then
    return
  end

  resolved = true
  local activeIndex = nil
  for param in device:iterate_params("Profile") do
    local profile = utils.parseParam(param, "Profile")
    if profile then
      activeIndex = profile.index
    end
  end

  if activeIndex ~= nil then
    for param in device:iterate_params("EnumProfile") do
      local profile = utils.parseParam(param, "EnumProfile")
      if profile and tonumber(profile.index) == tonumber(activeIndex) then
        print(string.format("PROFILE\t%s\t%s",
          tostring(profile.name or ""), tostring(profile.description or "")))
        Core.quit()
        return
      end
    end
  end

  print("NONE")
  Core.quit()
end

manager:connect("object-added", function(_, device)
  inspectDevice(device)
end)

manager:connect("installed", function()
  for device in manager:iterate() do
    inspectDevice(device)
    if resolved then
      return
    end
  end
  if not resolved then
    print("NONE")
    Core.quit()
  end
end)

manager:activate()
Core.timeout_add(3000, function()
  if not resolved then
    resolved = true
    print("NONE")
    Core.quit()
  end
  return false
end)
