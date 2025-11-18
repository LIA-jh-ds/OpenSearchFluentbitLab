-- flb_docker_meta.lua: Enrich logs with container_name and service
-- Reads /var/lib/docker/containers/<container_id>/config.v2.json to extract
-- container_name and the service (prefer Docker Compose labels when available).

-- Simple in-memory cache to avoid re-reading config on every log line
local cache = {}

local function read_file(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  return content
end

local function trim_leading_slash(name)
  if not name then return nil end
  if string.sub(name, 1, 1) == "/" then
    return string.sub(name, 2)
  end
  return name
end

local function extract_name_field(cfg_json)
  -- Try to extract the Name field from the JSON using pattern matching
  -- Looks for "Name":"/container_name"
  local name = string.match(cfg_json, '"Name"%s*:%s*"([^"]+)"')
  return trim_leading_slash(name)
end

local function strip_suffix_index(name)
  if not name then return nil end
  -- Remove trailing _<digits> or -<digits>
  name = string.gsub(name, "[_-]%d+$", "")
  return name
end

local function derive_service_from_name(name)
  if not name then return nil end
  -- Strip trailing instance index, e.g., -1 or _1
  local base = strip_suffix_index(name)
  -- Remove known project prefix if present and return the rest
  local s = string.gsub(base, "^prorenatajournal[-_]", "")
  return s
end

local function extract_meta(cfg_json)
  -- Returns container_name, service
  local container_name = extract_name_field(cfg_json)

  -- Hardcode project name and always derive service from container_name
  local project = "prorenatajournal"

  local service = derive_service_from_name(container_name)

  return container_name, service, project
end

local function extract_container_id_from_path(path)
  -- Path examples:
  -- /var/lib/docker/containers/<container_id>/<container_id>-json.log
  if not path then return nil end
  local id = string.match(path, "/var/lib/docker/containers/([%w]+)")
  return id
end

function enrich(tag, timestamp, record)
  -- Try container_id from record; if missing, derive from file path
  local container_id = record["container_id"] or extract_container_id_from_path(record["path"])
  if not container_id then
    return 1, timestamp, record
  end

  -- Check cache first
  local cached = cache[container_id]
  if cached then
    if cached.container_name and record["container_name"] == nil then
      record["container_name"] = cached.container_name
    end
    if cached.service and record["service"] == nil then
      record["service"] = cached.service
    end
    if cached.project and record["project"] == nil then
      record["project"] = cached.project
    end
    return 1, timestamp, record
  end

  local cfg_path = "/var/lib/docker/containers/" .. container_id .. "/config.v2.json"
  local cfg_json = read_file(cfg_path)
  if not cfg_json then
    -- Cache a negative lookup to avoid repeated IO
    cache[container_id] = { container_name = nil, service = nil }
    return 1, timestamp, record
  end

  local container_name, service, project = extract_meta(cfg_json)

  if container_name then
    record["container_name"] = container_name
  end
  if service then
    record["service"] = service
  end
  if project then
    record["project"] = project
  end

  cache[container_id] = { container_name = container_name, service = service, project = project }

  return 1, timestamp, record
end
